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
          type = lib.types.nullOr lib.types.str;
          default = null;
        };
        homepage_url = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
        };
        visibility = lib.mkOption {
          type = lib.types.nullOr (
            lib.types.enum [
              "public"
              "private"
              "internal"
            ]
          );
          default = null;
        };
        is_template = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = null;
        };
        archived = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = null;
        };
        has_issues = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = null;
        };
        has_discussions = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = defaults.has_discussions;
        };
        has_projects = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = null;
        };
        has_wiki = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = defaults.has_wiki;
        };
        allow_merge_commit = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = null;
        };
        allow_squash_merge = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = null;
        };
        allow_rebase_merge = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = null;
        };
        allow_auto_merge = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = defaults.allow_auto_merge;
        };
        allow_update_branch = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = defaults.allow_update_branch;
        };
        delete_branch_on_merge = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = defaults.delete_branch_on_merge;
        };
        merge_commit_title = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = defaults.merge_commit_title;
        };
        merge_commit_message = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = defaults.merge_commit_message;
        };
        squash_merge_commit_title = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
        };
        squash_merge_commit_message = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
        };
        vulnerability_alerts = lib.mkOption {
          type = lib.types.bool;
          default = true;
        };
        can_approve_pull_request_reviews = lib.mkOption {
          type = lib.types.bool;
          default = true;
        };
        topics = lib.mkOption {
          type = lib.types.nullOr (lib.types.listOf lib.types.str);
          default = null;
        };
        rulesets = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = cfg.defaultRulesets;
          };
          bypassDependabot = lib.mkOption {
            type = lib.types.bool;
            default = cfg.bypassDependabot;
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

    defaultRulesets = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Apply the standard 6 Template repository rulesets by default.";
    };

    bypassDependabot = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Add Dependabot (integration 29110) as a ruleset bypass actor (requires Dependabot enabled on the org/repo).";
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
        lib.nameValuePair (sanitize repo.name) (
          lib.filterAttrs (_: v: v != null) {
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
              allow_update_branch
              delete_branch_on_merge
              merge_commit_title
              merge_commit_message
              squash_merge_commit_title
              squash_merge_commit_message
              topics
              ;
          }
        )
      ) cfg.repos;

      github_repository_vulnerability_alerts = lib.mapAttrs' (
        _: repo:
        let
          key = sanitize repo.name;
        in
        lib.nameValuePair key {
          repository = "\${github_repository.${key}.name}";
        }
      ) (lib.filterAttrs (_: repo: repo.vulnerability_alerts) cfg.repos);

      github_workflow_repository_permissions = lib.mapAttrs' (
        _: repo:
        let
          key = sanitize repo.name;
        in
        lib.nameValuePair key {
          repository = "\${github_repository.${key}.name}";
          default_workflow_permissions = "read";
          inherit (repo) can_approve_pull_request_reviews;
        }
      ) (lib.filterAttrs (_: repo: repo.can_approve_pull_request_reviews) cfg.repos);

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
              inherit (repo.rulesets) bypassDependabot;
            }
          else
            { }
        ) cfg.repos
      );
    };
  };
}
