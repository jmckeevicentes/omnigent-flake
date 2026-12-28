# omnigent-flake

Nix flake packaging [Omnigent](https://github.com/omnigent-ai/omnigent), the AI
agent meta-harness, for NixOS, Home Manager, and plain Nix.

Omnigent and its full Python dependency tree are pinned from PyPI via
`uv.lock` and built with [uv2nix](https://github.com/pyproject-nix/uv2nix).

## Try it

```sh
nix run github:jmckeevicentes/omnigent-flake -- --version
```

## NixOS

```nix
{
  inputs.omnigent.url = "github:jmckeevicentes/omnigent-flake";

  outputs = { nixpkgs, omnigent, ... }: {
    nixosConfigurations.my-host = nixpkgs.lib.nixosSystem {
      modules = [
        omnigent.nixosModules.default
        ({ pkgs, ... }: {
          programs.omnigent.enable = true;
          # Optional: harness CLIs from nixpkgs (unfree ones need allowUnfree).
          programs.omnigent.harnesses = with pkgs; [ claude-code codex ];
        })
      ];
    };
  };
}
```

### Web UI at boot

```nix
services.omnigent = {
  enable = true;
  harnesses = with pkgs; [ claude-code ];
  # Directories agents may work in (the service user needs normal permissions on them).
  paths = [ "/home/alice/src/my-project" ];
  # environmentFile = "/run/secrets/omnigent.env";  # e.g. ANTHROPIC_API_KEY=...
  # server = "https://omnigent.example.com";        # host on a remote server instead
};
```

This adds an `omnigent` systemd system service, started at boot, running as a
dedicated `omnigent` user with its data in `/var/lib/omnigent`. In local mode
it runs the local server, with the web UI at <http://127.0.0.1:6767>, and
registers the machine as a host.

The service is hardened: the rest of the filesystem is read-only, `/home` is
hidden except for `paths`, and it can't gain privileges (no `sudo`). To share a
project, give the `omnigent` group access to it, e.g.
`chgrp -R omnigent ~/src/my-project && chmod -R g+rwX ~/src/my-project`,
and add yourself to the group.

Log harnesses in as the service user, e.g. `sudo -u omnigent -H claude`, or
use `environmentFile` for API keys. Manage it with
`systemctl status|restart omnigent` and `journalctl -u omnigent`. Don't also
run `omnigent host enable`.

## Home Manager

```nix
imports = [ inputs.omnigent.homeManagerModules.default ];
programs.omnigent.enable = true;
programs.omnigent.service.enable = true;  # optional: web UI service (starts at login)
```

> **Untested:** `programs.omnigent.service` (the Home Manager user service) has
> never been run, only evaluated. Bugs are likely; please report any you hit.
> The NixOS `services.omnigent` service is covered by a VM test.

## Overlay

```nix
nixpkgs.overlays = [ inputs.omnigent.overlays.default ];
environment.systemPackages = [ pkgs.omnigent ];
```

## NixOS-specific behavior

The `omnigent` / `omni` wrappers:

- put `git`, `tmux`, `node`/`npm`, `uv`, `ripgrep`, `bubblewrap`, etc. on `PATH`;
- point `npm install -g` (used by Omnigent to install harnesses it isn't given)
  at `~/.local/share/omnigent/npm-global` instead of the read-only Nix store,
  unless `NPM_CONFIG_PREFIX` is already set;
- set `OMNIGENT_NO_UPDATE_CHECK=1`, since upgrades come from this flake.
  `omnigent upgrade` / `uninstall` don't apply to a Nix install.

## Updating Omnigent

1. Bump the version in `pyproject.toml` (both `version` and the `omnigent==` pin).
2. `nix run .#lock` to regenerate `uv.lock`.
3. `nix build` and commit.
