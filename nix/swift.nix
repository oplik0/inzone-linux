{
  pkgs,
  lib,
  stdenv,
  libxml2_13,
  makeWrapper,
}:
let
  # Match scripts/ci/install-swift.sh, including the Ubuntu 24.04 distribution.
  swiftix = builtins.fetchTarball {
    url = "https://codeload.github.com/stillwind-ai/swiftix/tar.gz/7445ad1e15fb4f62af985549110f2241ad4194a3";
    sha256 = "sha256-OVW34Pw6Kb1rMhyWXvgkW32PHvapHzBT2B9/slGbjEw=";
  };
  releases = builtins.fromJSON (builtins.readFile "${swiftix}/data/releases.json");
  release = lib.findSingle (r: r.version == "6.3.3") null null releases;
  swift = import "${swiftix}/lib/mkToolchain.nix" {
    # The Ubuntu binaries link against libxml2.so.2, not libxml2.so.16.
    pkgs = pkgs // {
      libxml2 = libxml2_13;
    };
    system = stdenv.hostPlatform.system;
    inherit (release) version tag;
    sha256 = release.hashes.linux-x86_64;
  };
in
swift.overrideAttrs (old: {
  dontStrip = true;
  nativeBuildInputs = old.nativeBuildInputs ++ [ makeWrapper ];
  postFixup = old.postFixup + ''
    # Use the same SDK for scripts and swiftc, including static SwiftPM links.
    ln -s "$out/lib/swift_static" "$out/sysroot/usr/lib/swift_static"
    rm "$out/bin/swift"
    makeWrapper "$out/bin/swift-driver" "$out/bin/swift" \
      --argv0 "$out/bin/swift" --set-default SDKROOT "$out/sysroot"

    # Leave the native CMake compiler to stdenv. SwiftPM invokes the bundled
    # clang for C targets, which need the same sysroot as the Swift importer.
    rm "$out/nix-support/setup-hook"
    cat > "$out/bin/clang.cfg" <<EOF
    --sysroot=$out/sysroot
    --gcc-toolchain=${stdenv.cc.cc}
    \$-Wl,-L,${stdenv.cc.cc.lib}/lib,-rpath,${stdenv.cc.cc.lib}/lib
    \$-Wl,--dynamic-linker=${stdenv.cc.bintools.dynamicLinker}
    EOF
    ln -s clang.cfg "$out/bin/clang++.cfg"

    # Let Swift autolink its own runtime. The upstream wrapper forces shared
    # dispatch even for Embedded Swift and --static-swift-stdlib builds.
    sed -i -E '/-Xlinker -l(stdc\+\+|m|dispatch) /d' "$out/bin/swiftc"
  '';
  meta = old.meta // {
    platforms = [ "x86_64-linux" ];
  };
})
