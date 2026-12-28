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
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ] ++ cfg.harnesses;
  };
}
