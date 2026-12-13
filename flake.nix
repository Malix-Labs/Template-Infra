{
  description = "Reusable Terranix + OpenTofu modules and bootstrapper for Malix-Labs/Template principles";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    template-nix = {
      url = "github:Malix-Labs/Template-Nix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
      };
    };

    terranix = {
      url = "github:terranix/terranix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
      };
    };
  };

  nixConfig = {
    extra-experimental-features = [
      "nix-command"
      "flakes"
      "pipe-operators"
    ];
    lint-url-literals = "warn";
    log-lines = 50;
  };

  outputs =
    inputs@{ flake-parts, ... }:
    let
      terranixModules = {
        github = ./modules/github;
        r2-backend = ./modules/backend.nix;
        default = ./modules/github;
      };

      flakeModule = import ./modules/flake-module.nix {
        inherit (inputs) terranix;
        inherit terranixModules;
      };
    in
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.template-nix.flakeModules.default
        inputs.template-nix.flakeModules.github-actions
        inputs.template-nix.flakeModules.nushell
      ];

      flake = {
        inherit terranixModules;
        flakeModules.default = flakeModule;
      };

      perSystem =
        {
          config,
          pkgs,
          system,
          ...
        }:
        let
          inherit (pkgs) lib;
          rulesetsLib = import ./modules/github/rulesets.nix;
          jsonFormat = pkgs.formats.json { };

          repoSettingsJson = jsonFormat.generate "repo-settings.json" rulesetsLib.defaultRepoSettings;
          rulesetsJson = jsonFormat.generate "rulesets.json" (rulesetsLib.toGitHubApi { });
          rulesetsDependabotJson = jsonFormat.generate "rulesets-dependabot.json" (
            rulesetsLib.toGitHubApi { bypassDependabot = true; }
          );

          bootstrap = pkgs.writers.writeNuBin "template-infra-bootstrap" {
            makeWrapperArgs = [
              "--prefix"
              "PATH"
              ":"
              (lib.makeBinPath [ pkgs.gh ])
              "--set"
              "TEMPLATE_INFRA_REPO_SETTINGS"
              (toString repoSettingsJson)
              "--set"
              "TEMPLATE_INFRA_RULESETS"
              (toString rulesetsJson)
              "--set"
              "TEMPLATE_INFRA_RULESETS_DEPENDABOT"
              (toString rulesetsDependabotJson)
            ];
          } (lib.readFile ./scripts/bootstrap.nu);

          tofu = pkgs.opentofu.withPlugins (p: [
            p.integrations_github
          ]);

          exampleFlake = flake-parts.lib.mkFlake { inherit inputs; } {
            imports = [ flakeModule ];
            systems = [ system ];
            perSystem.templateInfra.configurations.example = {
              modules = [
                {
                  templateInfra.github = {
                    owner = "example-org";
                    repos.example = {
                      description = "Example repository";
                    };
                  };
                }
              ];
            };
          };

          encryptionOnlyConfig = inputs.terranix.lib.terranixConfiguration {
            inherit system;
            modules = [
              terranixModules.github
              terranixModules.r2-backend
              {
                terraform.backend = lib.mkForce { local = { }; };
                templateInfra.github = {
                  owner = "example-org";
                  repos.example = { };
                };
              }
            ];
          };
        in
        {
          templateNix.zizmor.policies."Malix-Labs/*" = "ref-pin";

          packages = {
            inherit bootstrap;
            default = bootstrap;
          };

          checks = {
            tofu-validate = exampleFlake.checks.${system}.example-tofu-validate;

            tofu-encryption-init =
              pkgs.runCommand "template-infra-tofu-encryption-init"
                {
                  nativeBuildInputs = [ tofu ];
                }
                ''
                  cp ${encryptionOnlyConfig} config.tf.json
                  TF_VAR_state_passphrase="test-passphrase-at-least-16-chars" tofu init -input=false
                  touch $out
                '';

            bootstrap-dry-run =
              pkgs.runCommand "template-infra-bootstrap-dry-run"
                {
                  nativeBuildInputs = [ bootstrap ];
                }
                ''
                  template-infra-bootstrap example-org/example --dry-run > /dev/null
                  template-infra-bootstrap example-org/example --bypass-dependabot --dry-run > /dev/null
                  touch $out
                '';
          };

          devShells.default = pkgs.mkShell {
            inputsFrom = [ config.pre-commit.devShell ];
            packages = [
              pkgs.gh
              pkgs.nushell
              tofu
            ];
          };
        };
    };
}
