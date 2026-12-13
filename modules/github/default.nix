{
  lib,
  config,
  ...
}:
let
  cfg = config.templateInfra.github;
  rulesetsLib = import ./rulesets.nix;
  defaults = rulesetsLib.defaultRepoSettings;

  sanitize = name: lib.replaceStrings [ "." "-" ] [ "_" "_" ] (lib.toLower name);

  repoModule =
    { name, ... }:
    {
      options = {
        name = lib.mkOption {
          type = lib.types.str;
          default = name;
        };
        description = lib.mkOption {
          type = lib.types.str;
          default = "";
        };
        homepage_url = lib.mkOption {
          type = lib.types.str;
          default = "";
        };
        visibility = lib.mkOption {
          type = lib.types.enum [
            "public"
            "private"
            "internal"
          ];
          default = "public";
        };
        is_template = lib.mkOption {
          type = lib.types.bool;
          default = false;
        };
        archived = lib.mkOption {
          type = lib.types.bool;
          default = false;
        };
        has_issues = lib.mkOption {
          type = lib.types.bool;
          default = defaults.has_issues;
        };
        has_discussions = lib.mkOption {
          type = lib.types.bool;
          default = defaults.has_discussions;
        };
        has_projects = lib.mkOption {
          type = lib.types.bool;
          default = defaults.has_projects;
        };
        has_wiki = lib.mkOption {
          type = lib.types.bool;
          default = defaults.has_wiki;
        };
        allow_merge_commit = lib.mkOption {
          type = lib.types.bool;
          default = defaults.allow_merge_commit;
        };
        allow_squash_merge = lib.mkOption {
          type = lib.types.bool;
          default = defaults.allow_squash_merge;
        };
        allow_rebase_merge = lib.mkOption {
          type = lib.types.bool;
          default = defaults.allow_rebase_merge;
        };
        allow_auto_merge = lib.mkOption {
          type = lib.types.bool;
          default = defaults.allow_auto_merge;
        };
        delete_branch_on_merge = lib.mkOption {
          type = lib.types.bool;
          default = defaults.delete_branch_on_merge;
        };
        vulnerability_alerts = lib.mkOption {
          type = lib.types.bool;
          default = true;
        };
        topics = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
        };
        rulesets = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = cfg.defaultRulesets.enable;
          };
          codeScanning = lib.mkOption {
            type = lib.types.bool;
            default = cfg.defaultRulesets.codeScanning;
          };
        };
      };
    };
in
{
  options.templateInfra.github = {
    owner = lib.mkOption {
      type = lib.types.str;
      description = "GitHub user or organization name.";
    };

    defaultRulesets = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Apply the standard 6 Template repository rulesets by default.";
      };

      codeScanning = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Include the CodeQL code scanning rule in Production - Constructive by default.";
      };
    };

    repos = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule repoModule);
      default = { };
      description = "Managed GitHub repositories.";
    };
  };

  config = {
    terraform.required_providers.github = {
      source = "integrations/github";
      version = "~> 6.0";
    };

    provider.github = {
      inherit (cfg) owner;
    };

    resource = {
      github_repository = lib.mapAttrs' (
        _: repo:
        lib.nameValuePair (sanitize repo.name) {
          inherit (repo)
            name
            description
            homepage_url
            visibility
            is_template
            archived
            has_issues
            has_discussions
            has_projects
            has_wiki
            allow_merge_commit
            allow_squash_merge
            allow_rebase_merge
            allow_auto_merge
            delete_branch_on_merge
            vulnerability_alerts
            topics
            ;
        }
      ) cfg.repos;

      github_repository_ruleset = lib.foldl' (a: b: a // b) { } (
        lib.mapAttrsToList (
          _: repo:
          let
            key = sanitize repo.name;
          in
          if repo.rulesets.enable then
            rulesetsLib.toTerranix {
              repoKey = key;
              repoRef = "\${github_repository.${key}.name}";
              inherit (repo.rulesets) codeScanning;
            }
          else
            { }
        ) cfg.repos
      );
    };
  };
}
