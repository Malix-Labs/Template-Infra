{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.templateInfra.github;
  rulesetsLib = import ./rulesets.nix;
  orgIssuesLib = import ./org-issues.nix;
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
            type = lib.types.nullOr lib.types.bool;
            default = null;
            description = "Apply the 6 Template rulesets to this repo (null = auto: enabled when defaultRulesets is true and org-level rulesets are not active).";
          };
          bypassDependabot = lib.mkOption {
            type = lib.types.bool;
            default = cfg.bypassDependabot;
          };
        };
      };
    };

  orgVariableModule =
    { name, ... }:
    {
      options = {
        variable_name = lib.mkOption {
          type = lib.types.str;
          default = name;
        };
        value = lib.mkOption {
          type = lib.types.str;
        };
        visibility = lib.mkOption {
          type = lib.types.enum [
            "all"
            "private"
            "selected"
          ];
          default = "all";
        };
        selected_repository_ids = lib.mkOption {
          type = lib.types.nullOr (lib.types.listOf lib.types.int);
          default = null;
        };
      };
    };

  orgSecretModule =
    { name, ... }:
    {
      options = {
        secret_name = lib.mkOption {
          type = lib.types.str;
          default = name;
        };
        value = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Plaintext value or OpenTofu expression (e.g. \"\${var.my_secret}\").";
        };
        value_encrypted = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
        };
        key_id = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
        };
        visibility = lib.mkOption {
          type = lib.types.enum [
            "all"
            "private"
            "selected"
          ];
          default = "all";
        };
      };
    };

  org = cfg.organization;
  orgSettings = lib.filterAttrs (_: v: v != null) org.settings;
  hasOrgWorkflowPerms =
    org.can_approve_pull_request_reviews || org.default_workflow_permissions != null;

  hasOrgIssues = org.issueTypes != [ ] || org.issueFields != [ ];

  orgIssuesSpec = (pkgs.formats.json { }).generate "org-issues-spec.json" {
    issue_types = org.issueTypes;
    issue_fields = org.issueFields;
  };

  syncOrgIssues = pkgs.writers.writeNuBin "template-infra-sync-org-issues" {
    makeWrapperArgs = [
      "--prefix"
      "PATH"
      ":"
      (lib.makeBinPath [ pkgs.gh ])
    ];
  } (lib.readFile ../../scripts/sync-org-issues.nu);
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

    organization = {
      enable = lib.mkOption {
        type = lib.types.nullOr lib.types.bool;
        default = null;
        description = "Manage organization-level resources (null = auto-detect from owner account via GitHub API).";
      };

      can_approve_pull_request_reviews = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Allow GitHub Actions to create and approve pull requests at the organization level (non-default GitHub setting required for repo-level workflow PR creation).";
      };

      default_workflow_permissions = lib.mkOption {
        type = lib.types.nullOr (
          lib.types.enum [
            "read"
            "write"
          ]
        );
        default = null;
        description = "Default GITHUB_TOKEN permissions for organization workflows (null = leave GitHub default untouched).";
      };

      rulesets = {
        enable = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = null;
          description = "Apply the 6 Template rulesets at the organization level (null = auto: enabled when owner is a paid organization).";
        };
        bypassDependabot = lib.mkOption {
          type = lib.types.bool;
          default = cfg.bypassDependabot;
        };
      };

      settings = {
        billing_email = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Organization billing email (required by github_organization_settings; leave null to skip managing org settings).";
        };
        name = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
        };
        description = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
        };
        email = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
        };
        blog = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
        };
        company = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
        };
        location = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
        };
        default_repository_permission = lib.mkOption {
          type = lib.types.nullOr (
            lib.types.enum [
              "read"
              "write"
              "admin"
              "none"
            ]
          );
          default = null;
        };
        dependabot_alerts_enabled_for_new_repositories = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = true;
          description = "Enable Dependabot vulnerability alerts on new repositories (non-default GitHub setting).";
        };
        dependabot_security_updates_enabled_for_new_repositories = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = null;
        };
        dependency_graph_enabled_for_new_repositories = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = null;
        };
        secret_scanning_enabled_for_new_repositories = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = null;
        };
        secret_scanning_push_protection_enabled_for_new_repositories = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = null;
        };
        web_commit_signoff_required = lib.mkOption {
          type = lib.types.nullOr lib.types.bool;
          default = null;
        };
      };

      actions = {
        variables = lib.mkOption {
          type = lib.types.attrsOf (lib.types.submodule orgVariableModule);
          default = { };
          description = "Organization-level GitHub Actions variables.";
        };
        secrets = lib.mkOption {
          type = lib.types.attrsOf (lib.types.submodule orgSecretModule);
          default = { };
          description = "Organization-level GitHub Actions secrets.";
        };
      };

      issueTypes = lib.mkOption {
        type = lib.types.listOf lib.types.attrs;
        default = orgIssuesLib.defaultIssueTypes;
        description = "Organization-level GitHub Issue Types (synced via REST API until integrations/github supports them natively; see Template-Infra#6).";
      };

      issueFields = lib.mkOption {
        type = lib.types.listOf lib.types.attrs;
        default = orgIssuesLib.defaultIssueFields;
        description = "Organization-level GitHub Issue Fields (synced via REST API until integrations/github supports them natively; see Template-Infra#6).";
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

    data = {
      # Workaround until data.github_user exposes `type` directly:
      # https://github.com/Malix-Labs/Template-Infra/issues/5
      github_user.owner = {
        username = cfg.owner;
      };

      github_organization.this = {
        count = "\${local.is_org ? 1 : 0}";
        name = cfg.owner;
        summary_only = true;
      };
    };

    locals = {
      is_org =
        if org.enable != null then
          org.enable
        else
          "\${startswith(data.github_user.owner.node_id, \"O_\") || startswith(try(base64decode(data.github_user.owner.node_id), \"\"), \"012:Organization\")}";

      is_paid_org = "\${local.is_org ? try(data.github_organization.this[0].plan, \"free\") != \"free\" : false}";

      use_org_rulesets =
        if org.rulesets.enable != null then org.rulesets.enable else "\${local.is_paid_org}";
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
            autoEnable = repo.rulesets.enable == null && cfg.defaultRulesets;
          in
          if repo.rulesets.enable == true || autoEnable then
            rulesetsLib.toTerranix {
              repoKey = key;
              repoRef = "\${github_repository.${key}.name}";
              inherit (repo.rulesets) bypassDependabot;
              countExpr = if autoEnable then "\${local.use_org_rulesets ? 0 : 1}" else null;
            }
          else
            { }
        ) cfg.repos
      );
    }
    // lib.optionalAttrs hasOrgWorkflowPerms {
      github_actions_organization_workflow_permissions.this = lib.filterAttrs (_: v: v != null) {
        count = "\${local.is_org ? 1 : 0}";
        organization_slug = cfg.owner;
        inherit (org) can_approve_pull_request_reviews default_workflow_permissions;
      };
    }
    // lib.optionalAttrs (org.settings.billing_email != null) {
      github_organization_settings.this = orgSettings // {
        count = "\${local.is_org ? 1 : 0}";
      };
    }
    // lib.optionalAttrs (org.rulesets.enable != false) {
      github_organization_ruleset = rulesetsLib.toOrgTerranix {
        inherit (org.rulesets) bypassDependabot;
        countExpr = "\${local.use_org_rulesets ? 1 : 0}";
      };
    }
    // lib.optionalAttrs (org.actions.variables != { }) {
      github_actions_organization_variable = lib.mapAttrs' (
        _: v:
        lib.nameValuePair (sanitize v.variable_name) (
          lib.filterAttrs (_: x: x != null) {
            count = "\${local.is_org ? 1 : 0}";
            inherit (v)
              variable_name
              value
              visibility
              selected_repository_ids
              ;
          }
        )
      ) org.actions.variables;
    }
    // lib.optionalAttrs (org.actions.secrets != { }) {
      github_actions_organization_secret = lib.mapAttrs' (
        _: s:
        lib.nameValuePair (sanitize s.secret_name) (
          lib.filterAttrs (_: x: x != null) {
            count = "\${local.is_org ? 1 : 0}";
            inherit (s)
              secret_name
              value
              value_encrypted
              key_id
              visibility
              ;
          }
        )
      ) org.actions.secrets;
    }
    // lib.optionalAttrs hasOrgIssues {
      # REST API workaround until native integrations/github resources exist:
      # https://github.com/Malix-Labs/Template-Infra/issues/6
      terraform_data.org_issues = {
        count = "\${local.is_org ? 1 : 0}";
        triggers_replace = [
          cfg.owner
          (builtins.toJSON {
            issue_types = org.issueTypes;
            issue_fields = org.issueFields;
          })
        ];
        provisioner.local-exec = {
          command = "${syncOrgIssues}/bin/template-infra-sync-org-issues ${lib.escapeShellArg cfg.owner} --spec-file ${orgIssuesSpec}";
        };
      };
    };
  };
}
