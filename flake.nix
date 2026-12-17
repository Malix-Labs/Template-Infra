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
        systems.follows = "template-nix/systems";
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
    inputs@{ flake-parts, template-nix, ... }:
    let
      terranixModules = {
        github = ./modules/github;
        r2-backend = ./modules/backend.nix;
        default = ./modules/github;
      };

      flakeModule = flake-parts.lib.importApply ./modules/flake-module.nix {
        inherit (inputs) terranix;
        inherit terranixModules;
      };
    in
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        template-nix.flakeModules.default
        template-nix.flakeModules.nushell
      ];

      flake = {
        inherit terranixModules;
        flakeModules.default = flakeModule;
      };

      perSystem =
        {
          pkgs,
          system,
          ...
        }:
        let
          inherit (pkgs) lib;
          rulesetsLib = import ./modules/github/rulesets.nix;
          orgIssuesLib = import ./modules/github/org-issues.nix;
          jsonFormat = pkgs.formats.json { };

          repoSettingsJson = jsonFormat.generate "repo-settings.json" rulesetsLib.defaultRepoSettings;
          rulesetsJson = jsonFormat.generate "rulesets.json" (rulesetsLib.toGitHubApi { });
          rulesetsDependabotJson = jsonFormat.generate "rulesets-dependabot.json" (
            rulesetsLib.toGitHubApi { bypassDependabot = true; }
          );
          orgIssuesSpecJson = jsonFormat.generate "org-issues-spec.json" {
            issue_types = orgIssuesLib.defaultIssueTypes;
            issue_fields = orgIssuesLib.defaultIssueFields;
          };

          syncOrgIssues = pkgs.writers.writeNuBin "template-infra-sync-org-issues" {
            makeWrapperArgs = [
              "--prefix"
              "PATH"
              ":"
              (lib.makeBinPath [ pkgs.gh ])
            ];
          } (lib.readFile ./scripts/sync-org-issues.nu);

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
            perSystem.templateInfra.configurations = {
              example = {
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

              example-org-full = {
                modules = [
                  {
                    variable.example_secret = {
                      type = "string";
                      sensitive = true;
                    };
                    templateInfra.github = {
                      owner = "example-org";
                      organization = {
                        settings.billing_email = "billing@example.com";
                        actions = {
                          variables.EXAMPLE_VAR.value = "hello";
                          secrets.EXAMPLE_SECRET.value = "\${var.example_secret}";
                        };
                      };
                      repos.example = { };
                    };
                  }
                ];
              };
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
          templateNix.devShell.packages = [ tofu ];

          packages = {
            inherit bootstrap;
            default = bootstrap;
          };

          checks = {
            tofu-validate = exampleFlake.checks.${system}.example-tofu-validate;
            tofu-validate-org = exampleFlake.checks.${system}.example-org-full-tofu-validate;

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

            sync-org-issues-dry-run =
              pkgs.runCommand "template-infra-sync-org-issues-dry-run"
                {
                  nativeBuildInputs = [ syncOrgIssues ];
                }
                ''
                  template-infra-sync-org-issues example-org --spec-file ${orgIssuesSpecJson} --dry-run > /dev/null
                  touch $out
                '';
          };
        };
    };
}
