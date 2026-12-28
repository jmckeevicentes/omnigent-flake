{
  description = "Omnigent (Databricks' AI agent meta-harness) packaged for Nix/NixOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    pyproject-nix = {
      url = "github:pyproject-nix/pyproject.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    uv2nix = {
      url = "github:pyproject-nix/uv2nix";
      inputs.pyproject-nix.follows = "pyproject-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    pyproject-build-systems = {
      url = "github:pyproject-nix/build-system-pkgs";
      inputs.pyproject-nix.follows = "pyproject-nix";
      inputs.uv2nix.follows = "uv2nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      pyproject-nix,
      uv2nix,
      pyproject-build-systems,
      ...
    }:
    let
      inherit (nixpkgs) lib;

      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = f: lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      # uv.lock pins omnigent and its whole dependency tree from PyPI.
      workspace = uv2nix.lib.workspace.loadWorkspace { workspaceRoot = ./.; };

      # Prefer prebuilt wheels: omnigent's own wheel bundles the web UI, and
      # cel-python's google-re2 dependency would otherwise need bazel.
      overlay = workspace.mkPyprojectOverlay { sourcePreference = "wheel"; };

      mkOmnigent =
        pkgs:
        let
          python = pkgs.python312;

          pythonSet = (pkgs.callPackage pyproject-nix.build.packages { inherit python; }).overrideScope (
            lib.composeManyExtensions [
              pyproject-build-systems.overlays.wheel
              overlay
              (import ./nix/overrides.nix { inherit pkgs; })
            ]
          );

          venv = pythonSet.mkVirtualEnv "omnigent-env" workspace.deps.default;

          # Tools omnigent shells out to (see omnigent/install_ledger.py and
          # the shutil.which() calls throughout the codebase).
          runtimeDeps =
            with pkgs;
            [
              git
              tmux
              nodejs_22
              uv
              ripgrep
              bashInteractive
              coreutils
              lsof
            ]
            ++ lib.optionals stdenv.hostPlatform.isLinux [
              bubblewrap
              strace
            ];
        in
        pkgs.stdenvNoCC.mkDerivation {
          pname = "omnigent";
          version = (lib.importTOML ./pyproject.toml).project.version;

          dontUnpack = true;
          nativeBuildInputs = [ pkgs.makeWrapper ];

          installPhase = ''
            runHook preInstall
            mkdir -p $out/bin
            for exe in omnigent omni; do
              makeWrapper ${venv}/bin/$exe $out/bin/$exe \
                --suffix PATH : ${lib.makeBinPath runtimeDeps} \
                --run ${lib.escapeShellArg (builtins.readFile ./nix/wrapper-env.sh)}
            done
            runHook postInstall
          '';

          passthru = { inherit venv pythonSet; };

          meta = {
            description = "Declarative agent authoring and runtime framework (meta-harness for AI agents)";
            homepage = "https://github.com/omnigent-ai/omnigent";
            license = lib.licenses.asl20;
            mainProgram = "omnigent";
            platforms = systems;
          };
        };
    in
    {
      packages = forAllSystems (pkgs: rec {
        omnigent = mkOmnigent pkgs;
        default = omnigent;
      });

      apps = forAllSystems (pkgs: {
        default = {
          type = "app";
          program = lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.omnigent;
          meta.description = "Run the omnigent CLI";
        };
        # Regenerate uv.lock after bumping the version in pyproject.toml.
        lock = {
          type = "app";
          program = toString (
            pkgs.writeShellScript "omnigent-lock" ''
              exec ${lib.getExe pkgs.uv} lock --python ${lib.getExe pkgs.python312} "$@"
            ''
          );
          meta.description = "Regenerate uv.lock after bumping the omnigent version";
        };
      });

      overlays.default = final: _prev: {
        omnigent = mkOmnigent final;
      };

      nixosModules.default = import ./nix/nixos-module.nix self;
      homeManagerModules.default = import ./nix/hm-module.nix self;

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = [
            self.packages.${pkgs.stdenv.hostPlatform.system}.omnigent
            pkgs.uv
            pkgs.python312
          ];
        };
      });

      checks = lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (system: {
        nixos-service = import ./nix/test.nix self { pkgs = nixpkgs.legacyPackages.${system}; };
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt);
    };
}
