{
  lib,
  stdenv,
  callPackage,
  fetchzip,
  cmake,
  ninja,
  pkg-config,
  wayland-scanner,
  wayland,
  qt6,
  ladspa-header,
  systemd,
  curl,
  zlib,
  libxml2_13,
  pipewire,
  pulseaudio,
  coreutils,
  _7zz,
  dbus,
  desktop-file-utils,
}:
let
  swift = callPackage ./swift.nix { };
  ilspycmd = callPackage ./ilspycmd.nix { };
  github =
    repo: rev: hash:
    fetchzip {
      url = "https://codeload.github.com/${repo}/tar.gz/${rev}";
      extension = "tar.gz";
      inherit hash;
    };
  qtbridge =
    github "qt/qtbridge-swift" "407714006dd21107b70db6547ce75e43df0c8a75"
      "sha256-IJHImGgpRljqSkP9WVnSH1GCuTJ3vsRph+rKDsfLkAc=";
  swiftSyntax =
    github "swiftlang/swift-syntax" "600.0.0"
      "sha256-rZJWIPGwxItK+MUZ7ciet7Z7a0MZsuYkJKGgztMqkx4=";
  hashes = {
    swift-numerics = "sha256-bRkiRuxb4O3SmpsGZ5YaUR4cV3IQoES+u3xZTCzaQ+c=";
    swift-system = "sha256-IyGic7fJRPZtMpyr0qqd/PrArPrrtfO9jLQ2TmIKaiY=";
    swift-termios = "sha256-q/398V82lDrPlquZ2UoFswLQbAq3F5vZpIBYF81i4kQ=";
    swift-tui = "sha256-gLTAKk6DC9drkt3SEJTxfDkUlHUv3Yt4h+U4WiwM0jc=";
  };
  inherit (lib.importJSON ../Package.resolved) pins;
  swiftLibs = [
    systemd
    curl
    libxml2_13
    zlib
  ];
  vendor =
    pin:
    let
      repo = lib.removePrefix "https://github.com/" pin.location;
      src = github repo pin.state.revision hashes.${pin.identity};
    in
    ''
      cp -R ${src} Vendor/${pin.identity}
    '';
  runtimePath = lib.makeBinPath [
    pipewire
    pulseaudio
    systemd
    coreutils
  ];
in
stdenv.mkDerivation {
  pname = "inzone-linux";
  version = "0.1.0";

  # Never include local downloads, extracted assets, recordings or build trees.
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../CMakeLists.txt
      ../Makefile
      ../Package.swift
      ../Package.resolved
      ../Sources
      ../Tests
      ../Vendor/swift-terminal
      ../native/Makefile
      ../native/debug.c
      ../native/exports.map
      ../cmake
      ../configs
      ../docs
      ../gui
      ../evidence/installer.json
      ../README.md
      ../LICENSE
    ];
  };

  nativeBuildInputs = [
    cmake
    ninja
    pkg-config
    wayland-scanner
    qt6.wrapQtAppsHook
    swift
  ];
  buildInputs = [
    qt6.qtbase
    qt6.qtdeclarative
    qt6.qtwayland
    qt6.qtsvg
    wayland
    systemd
    ladspa-header
    curl
    zlib
    libxml2_13
  ];

  postPatch = ''
    ${lib.concatMapStrings vendor pins}
    # SwiftPM gives root filesystem dependencies precedence over transitive URLs.
    substituteInPlace Package.swift --replace-fail \
      '.package(url: "https://github.com/minacle/swift-tui", exact: "0.12.0"),' \
      '${lib.concatMapStringsSep " " (pin: ''.package(path: "Vendor/${pin.identity}"),'') pins}'
    # The pins above are now local. Do not have SwiftPM fetch the same revisions again.
    echo '{"version":2,"pins":[]}' > Package.resolved

    # QtBridge builds its compiler plugin in a separate CMake invocation.
    cp -R ${qtbridge} qtbridge
    chmod u+w qtbridge/CMakeLists.txt qtbridge/Sources/QtBridgeCpp/qappcpp.cpp
    # The CMake bridge has no bundled plugins. Preserve wrapQtAppsHook's SVG and Wayland paths.
    substituteInPlace qtbridge/Sources/QtBridgeCpp/qappcpp.cpp --replace-fail \
      'qputenv("QT_PLUGIN_PATH", m_pluginsPath.toUtf8());' \
      'if (!m_pluginsPath.isEmpty()) qputenv("QT_PLUGIN_PATH", m_pluginsPath.toUtf8());'
    substituteInPlace qtbridge/CMakeLists.txt --replace-fail \
      '-DBUILD_SHARED_LIBS=YES' '-DBUILD_SHARED_LIBS=YES -DFETCHCONTENT_SOURCE_DIR_SWIFTSYNTAX=${swiftSyntax}'
  '';

  preConfigure = ''
    export HOME="$TMPDIR/home"
    mkdir -p "$HOME"
    export CC=${stdenv.cc}/bin/cc CXX=${stdenv.cc}/bin/c++
    export CPATH=${ladspa-header}/include:${systemd.dev}/include
    cmakeFlagsArray+=("-DFETCHCONTENT_SOURCE_DIR_QTBRIDGE=$PWD/qtbridge")
    # The SDK ships the two static C++ interop archives only in its shared library tree.
    mkdir -p swift-cxx
    ln -sf ${swift}/lib/swift/linux/libswiftCxx*.a swift-cxx/
    cmakeFlagsArray+=("-DCMAKE_Swift_FLAGS=-static-stdlib -L$PWD/swift-cxx -Xlinker --gc-sections")
  '';
  cmakeFlags = [
    "-DCMAKE_Swift_COMPILER=${swift}/bin/swiftc"
    "-DCMAKE_INSTALL_RPATH_USE_LINK_PATH=ON"
    "-DBUILD_TESTING=OFF"
    "-DBUILD_SHARED_LIBS=OFF"
    "-DINZONE_SWIFTPM_FLAGS=${
      lib.concatMapStrings (p: "-Xswiftc;-L${lib.getLib p}/lib;") swiftLibs
    }-Xlinker;-rpath;-Xlinker;${lib.makeLibraryPath swiftLibs}"
  ];

  disallowedReferences = [ swift ];

  # Keep the actual executables together: setup and GUI launch siblings via /proc/self/exe.
  dontWrapQtApps = true;
  dontMoveSystemdUserUnits = true;
  postInstall = ''
    install -Dm644 ../configs/udev/70-inzone-h9-ii.rules -t "$out/lib/udev/rules.d"
    mkdir -p "$out/lib/systemd" "$out/lib/ladspa"
    ln -s ../../share/systemd/user "$out/lib/systemd/user"
    ln -s ../../share/inzone-linux/setup/native/inzone_dsp.so "$out/lib/ladspa/inzone_dsp.so"
  '';
  preFixup = ''
    wrapQtApp "$out/bin/inzone-gui"
    wrapProgram "$out/bin/inzone-service" --prefix PATH : ${runtimePath}
    wrapProgram "$out/bin/inzone-profile" --prefix PATH : ${runtimePath} --prefix LADSPA_PATH : "$out/lib/ladspa"
    wrapProgram "$out/bin/inzone-tools" --prefix PATH : ${_7zz}/bin:${runtimePath} \
      --set INZONE_ILSPYCMD ${ilspycmd}/bin/ilspycmd
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    dbus
    desktop-file-utils
  ];
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/inzone-tools" --help >/dev/null
    "$out/bin/inzone-profile" --help >/dev/null
    desktop-file-validate "$out/share/applications/dev.zeroday0619.desktop"
    QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software dbus-run-session -- \
      "$out/bin/inzone-gui" --smoke-test --diagnostics "$TMPDIR/gui.json"
    grep -q '"windowIconAvailable": true' "$TMPDIR/gui.json"
    runHook postInstallCheck
  '';

  meta = {
    description = "Sony INZONE H9 II desktop controls, CLI and PipeWire LADSPA processor";
    homepage = "https://github.com/oplik0/inzone-linux";
    license = lib.licenses.mit;
    mainProgram = "inzone-gui";
    platforms = [ "x86_64-linux" ];
  };
}
