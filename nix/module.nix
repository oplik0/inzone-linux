{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.inzone-linux;
in
{
  options.programs.inzone-linux = {
    enable = lib.mkEnableOption "Sony INZONE H9 II desktop controls and PipeWire DSP";
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ./package.nix { }";
      description = "INZONE package to install.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = with config.services.pipewire; enable && pulse.enable && wireplumber.enable;
        message = "INZONE requires PipeWire with PulseAudio compatibility and WirePlumber.";
      }
    ];
    environment.systemPackages = [ cfg.package ];
    services.udev.packages = [ cfg.package ];
    services.dbus.packages = [ cfg.package ];
    systemd.packages = [ cfg.package ];
  };
}
