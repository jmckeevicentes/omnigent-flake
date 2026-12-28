# Home Manager module: `programs.omnigent.enable = true;`
self:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.omnigent;
  service = import ./service.nix { inherit lib; };
in
{
  options.programs.omnigent = {
    enable = lib.mkEnableOption "Omnigent, the AI agent meta-harness";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.omnigent;
      defaultText = lib.literalExpression "omnigent-flake.packages.\${system}.omnigent";
      description = "The omnigent package to install.";
    };

    harnesses = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      example = lib.literalExpression "with pkgs; [ claude-code codex opencode ]";
      description = "Harness CLIs to install from nixpkgs alongside omnigent.";
    };

    # UNTESTED: this service has never been run, only evaluated; bugs are likely.
    # Starts at login; for start-at-boot also enable lingering for the user
    # (NixOS: `users.users.<name>.linger = true`).
    service = service.options;
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ] ++ cfg.harnesses;

    systemd.user.services.omnigent-host = lib.mkIf cfg.service.enable {
      Unit.Description = "Omnigent host";
      Install.WantedBy = [ "default.target" ];
      Service = service.serviceConfig // {
        ExecStart = service.execStart cfg.package cfg.service;
        Environment = lib.mapAttrsToList (name: value: "\"${name}=${value}\"") (
          service.baseEnvironment
          // {
            PATH = service.path cfg.harnesses;
          }
          // cfg.service.environment
        );
      };
    };
  };
}
