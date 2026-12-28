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

## Home Manager

```nix
imports = [ inputs.omnigent.homeManagerModules.default ];
programs.omnigent.enable = true;
```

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
