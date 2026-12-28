# Shared pieces of the Omnigent systemd units: the Home Manager user service
# and the NixOS system service. Mirrors the unit `omnigent host enable`
# writes (omnigent/host/service.py), but managed declaratively.
{ lib }:
{
  options = {
    enable = lib.mkEnableOption ''
      a systemd user service running the Omnigent host. In local mode it also
      starts the local server, so the web UI is served on http://127.0.0.1:6767.
      Don't combine with `omnigent host enable`, which installs its own unit
    '';

    server = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "https://omnigent.example.com";
      description = ''
        Remote Omnigent server to host on. `null` runs a local server instead.
        Remote servers that need sign-in require running `omnigent login` once
        interactively first.
      '';
    };

    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        OMNIGENT_FRAME_ANCESTORS = "https://example.com";
      };
      description = "Extra environment variables for the service.";
    };
  };

  # systemd's default PATH for user units is FHS-only, so give the host (and
  # the agents it launches) the usual NixOS / Nix profile bin directories.
  # The omnigent wrapper appends its own runtime tools after these.
  path =
    harnesses:
    lib.concatStringsSep ":" (
      map (pkg: "${lib.getBin pkg}/bin") harnesses
      ++ [
        "/run/wrappers/bin"
        "%h/.nix-profile/bin"
        "/etc/profiles/per-user/%u/bin"
        "/nix/var/nix/profiles/default/bin"
        "/run/current-system/sw/bin"
        "/usr/local/bin"
        "/usr/bin"
        "/bin"
      ]
    );

  execStart =
    package: svc:
    "${lib.getExe package} host-service-entry "
    + (if svc.server == null then "--local" else "--server ${lib.escapeShellArg svc.server}");

  # Same restart policy as upstream: 78 is a permanent config error and 143 is
  # SIGTERM (e.g. `omnigent stop`), neither of which should loop.
  serviceConfig = {
    Type = "simple";
    Restart = "on-failure";
    RestartPreventExitStatus = "78 143";
    RestartSec = "10s";
  };

  baseEnvironment = {
    OMNIGENT_HOST_NO_OPEN = "1";
  };
}
