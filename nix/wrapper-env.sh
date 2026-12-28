# Sourced by the omnigent/omni wrappers at startup.
#
# Omnigent installs harness CLIs (claude-code, codex, opencode, pi, ...) with
# `npm install -g`. On NixOS the default npm prefix is inside the read-only
# Nix store, so unless the user already set a prefix, point it at a writable
# per-user directory and put its bin/ on PATH.
if [ -z "${NPM_CONFIG_PREFIX:-}" ] && [ -z "${npm_config_prefix:-}" ]; then
  export NPM_CONFIG_PREFIX="${XDG_DATA_HOME:-$HOME/.local/share}/omnigent/npm-global"
fi
_omnigent_npm_prefix="${NPM_CONFIG_PREFIX:-$npm_config_prefix}"
mkdir -p "$_omnigent_npm_prefix/bin" 2>/dev/null || true
export PATH="$PATH:$_omnigent_npm_prefix/bin"
unset _omnigent_npm_prefix

# omnigent checks PyPI for updates; Nix manages upgrades instead.
export OMNIGENT_NO_UPDATE_CHECK="${OMNIGENT_NO_UPDATE_CHECK:-1}"
