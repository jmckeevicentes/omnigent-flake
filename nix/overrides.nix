# Per-package fixups for the uv2nix-built Python set.
{ pkgs }:
final: prev:
let
  inherit (pkgs) lib stdenv;
in
{
  # Nothing needed yet; most packages install from prebuilt wheels.
}
