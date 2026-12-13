{
  description = "Reusable Terranix + OpenTofu modules and bootstrapper for Malix-Labs/Template principles";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    systems.url = "github:nix-systems/default";

    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    terranix = {
      url = "github:terranix/terranix";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-parts.follows = "flake-parts";
        systems.follows = "systems";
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
        inputs.git-hooks.flakeModule
      ];

      systems = import inputs.systems;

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
          pre-commit.settings.hooks = {
            nixfmt.enable = true;
            deadnix.enable = true;
            statix.enable = true;
            nufmt.enable = true;
            nu-check.enable = true;
            nu-lint.enable = true;
            actionlint.enable = true;
            zizmor = {
              enable = true;
              args = [
                "--config"
                "${(pkgs.formats.yaml { }).generate "zizmor.yml" {
                  rules.unpinned-uses.config.policies = {
                    "Malix-Labs/*" = "ref-pin";
                    "*" = "hash-pin";
                  };
                }}"
              ];
            };
            gitleaks.enable = true;
            editorconfig-checker = {
              enable = true;
              excludes = [
                "\\.lock$"
                "^LICENSE\\.md$"
                "\\.nix$"
                "\\.nu$"
              ];
            };
            rumdl = {
              enable = true;
              excludes = [
                "^LICENSE\\.md$"
                "^\\.github/.*"
              ];
              settings.configuration = {
                global = {
                  # git-hooks.nix passes --config from read-only /nix/store
                  cache = false;
                  disable = [
                    "MD005" # rumdl counts tabs as 1 char here vs 4 cols in MD007
                    "MD010"
                    "MD013"
                    "MD041"
                    "MD077" # CommonMark expands tabs to 4 columns
                  ];
                };
                MD007 = {
                  # CommonMark expands tabs to 4 columns (1 tab per nesting level)
                  indent = 4;
                };
                MD009 = {
                  hard-break-style = "backslash";
                };
                MD024 = {
                  siblings-only = true;
                };
                MD033 = {
                  allowed-elements = [
                    "a"
                    "abbr"
                    "br"
                    "dd"
                    "details"
                    "div"
                    "dl"
                    "dt"
                    "img"
                    "ins"
                    "kbd"
                    "li"
                    "mark"
                    "ol"
                    "p"
                    "picture"
                    "source"
                    "sub"
                    "summary"
                    "sup"
                    "table"
                    "tbody"
                    "td"
                    "th"
                    "thead"
                    "tr"
                    "ul"
                  ];
                };
              };
            };
          };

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
