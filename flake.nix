{
  description = "Sony INZONE H9 II controls and PipeWire DSP for Linux";
  inputs.nixpkgs.url = "https://releases.nixos.org/nixos/26.05/nixos-26.05.15995.30b364446a7a/nixexprs.tar.xz";

  outputs =
    { nixpkgs, ... }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
    in
    {
      packages.x86_64-linux = rec {
        inzone-linux = pkgs.callPackage ./nix/package.nix { };
        default = inzone-linux;
      };
      nixosModules.default = import ./nix/module.nix;
    };
}
