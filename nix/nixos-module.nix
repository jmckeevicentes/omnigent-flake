# NixOS module:
#   programs.omnigent.enable = true;   # the omnigent CLI for interactive use
#   services.omnigent.enable = true;   # web UI + host as a dedicated system user
self:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.omnigent;
  svc = config.services.omnigent;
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
      description = ''
        Harness CLIs to install from nixpkgs. Anything not listed here can
        still be installed by omnigent itself via npm into
        ~/.local/share/omnigent/npm-global.
      '';
    };
  };

  options.services.omnigent = {
    enable = lib.mkEnableOption ''
      the Omnigent web UI and host as a system service. The local server
      listens on http://127.0.0.1:6767 and agents run as {option}`services.omnigent.user`,
      with no access to /home beyond {option}`services.omnigent.paths`
    '';

    package = lib.mkOption {
      type = lib.types.package;
      default = cfg.package;
      defaultText = lib.literalExpression "config.programs.omnigent.package";
      description = "The omnigent package the service runs.";
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = "omnigent";
      description = "User the server and agents run as. Created when left at the default.";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "omnigent";
      description = ''
        Group of {option}`services.omnigent.user`. Created when left at the
        default. Add yourself to it to share project directories with agents.
      '';
    };

    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/omnigent";
      readOnly = true;
      description = ''
        Home directory of the service user: Omnigent's database and logs
        (`.omnigent/`), harness logins, and npm-installed harnesses.
      '';
    };

    harnesses = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = cfg.harnesses;
      defaultText = lib.literalExpression "config.programs.omnigent.harnesses";
      example = lib.literalExpression "with pkgs; [ claude-code codex ]";
      description = "Harness CLIs on the service's PATH.";
    };

    paths = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [
        "/home/alice/src/my-project"
        "/srv/projects"
      ];
      description = ''
        Directories outside the data dir that agents may read and write.
        Everything else in /home is hidden from the service, and the rest of
        the filesystem is read-only. The service user still needs ordinary
        permissions on these (e.g. group ownership by
        {option}`services.omnigent.group`, or an ACL).
      '';
    };

    server = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "https://omnigent.example.com";
      description = ''
        Remote Omnigent server to host on instead of running a local one.
        If it needs sign-in, run `sudo -u omnigent -H omnigent login <url>` once.
      '';
    };

    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = "Extra environment variables for the service.";
    };

    environmentFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      example = "/run/secrets/omnigent.env";
      description = ''
        File of `NAME=value` lines (e.g. `ANTHROPIC_API_KEY=...`) loaded into
        the service environment, kept out of the Nix store.
      '';
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      environment.systemPackages = [ cfg.package ] ++ cfg.harnesses;
    })

    (lib.mkIf svc.enable {
      users.users = lib.mkIf (svc.user == "omnigent") {
        omnigent = {
          isSystemUser = true;
          group = svc.group;
          home = svc.dataDir;
          description = "Omnigent service user";
        };
      };
      users.groups = lib.mkIf (svc.group == "omnigent") { omnigent = { }; };

      systemd.services.omnigent = {
        description = "Omnigent server and host";
        wantedBy = [ "multi-user.target" ];
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];

        environment = {
          HOME = svc.dataDir;
          OMNIGENT_HOST_NO_OPEN = "1";
          PATH = lib.mkForce (
            lib.concatStringsSep ":" (
              map (pkg: "${lib.getBin pkg}/bin") svc.harnesses
              ++ [
                "${svc.dataDir}/.local/share/omnigent/npm-global/bin"
                "/run/current-system/sw/bin"
              ]
            )
          );
        }
        // svc.environment;

        serviceConfig = service.serviceConfig // {
          ExecStart = service.execStart svc.package svc;
          User = svc.user;
          Group = svc.group;
          StateDirectory = "omnigent";
          StateDirectoryMode = "0750";
          WorkingDirectory = svc.dataDir;
          EnvironmentFile = lib.mkIf (svc.environmentFile != null) svc.environmentFile;

          # Filesystem: read-only system, private /tmp, /home replaced by an
          # empty tmpfs with only `paths` bound back in.
          ProtectSystem = "strict";
          ProtectHome = "tmpfs";
          PrivateTmp = true;
          BindPaths = svc.paths;
          ReadWritePaths = svc.paths;

          # No setuid escalation (sudo etc.); bubblewrap still works because
          # it uses unprivileged user namespaces, so those stay allowed.
          # ProtectKernelTunables, ProtectKernelLogs and ProtectHostname are
          # deliberately off: their read-only overmounts in /proc make the
          # kernel refuse bwrap's fresh procfs mount ("Mount too revealing"),
          # breaking agent sandboxes.
          NoNewPrivileges = true;
          RestrictSUIDSGID = true;
          ProtectKernelModules = true;
          ProtectControlGroups = true;
          ProtectClock = true;
          LockPersonality = true;
          RestrictRealtime = true;
        };
      };
    })
  ];
}
