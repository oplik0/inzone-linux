{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
  makeBinaryWrapper,
  dotnet-runtime_10,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "ilspycmd";
  version = "11.0.0.9375";

  src = fetchurl {
    url = "https://api.nuget.org/v3-flatcontainer/ilspycmd/${finalAttrs.version}/ilspycmd.${finalAttrs.version}.nupkg";
    hash = "sha256-j1VbP8qQodelkFDXhTnGne7arUIXVr1P5HjRNb2sLeo=";
  };

  nativeBuildInputs = [
    unzip
    makeBinaryWrapper
  ];
  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    unzip -q "$src" 'tools/net10.0/any/*'
    mkdir -p "$out/bin" "$out/lib"
    mv tools/net10.0/any "$out/lib/ilspycmd"

    # AssetFetcher opens a regular ELF executable and runs it via /proc/<pid>/fd.
    makeBinaryWrapper ${dotnet-runtime_10}/bin/dotnet "$out/bin/ilspycmd" \
      --add-flags "$out/lib/ilspycmd/ilspycmd.dll"
    runHook postInstall
  '';

  meta = {
    description = "Command-line .NET decompiler";
    homepage = "https://github.com/icsharpcode/ILSpy";
    license = with lib.licenses; [
      mit
      mspl
      asl20
    ];
    sourceProvenance = [ lib.sourceTypes.binaryBytecode ];
    mainProgram = "ilspycmd";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
})
