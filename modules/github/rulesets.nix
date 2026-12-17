let
  dependabotActor = {
    actor_id = 29110;
    actor_type = "Integration";
    bypass_mode = "always";
  };

  maintainerAndAdmin =
    bypassDependabot:
    [
      {
        actor_id = 2;
        actor_type = "RepositoryRole";
        bypass_mode = "always";
      }
      {
        actor_id = 5;
        actor_type = "RepositoryRole";
        bypass_mode = "always";
      }
    ]
    ++ (if bypassDependabot then [ dependabotActor ] else [ ]);

  adminOnly = [
    {
      actor_id = 5;
      actor_type = "RepositoryRole";
      bypass_mode = "always";
    }
  ];

  productionBypass =
    bypassDependabot:
    [
      {
        actor_id = 2;
        actor_type = "RepositoryRole";
        bypass_mode = "pull_request";
      }
      {
        actor_id = 5;
        actor_type = "RepositoryRole";
        bypass_mode = "always";
      }
    ]
    ++ (if bypassDependabot then [ dependabotActor ] else [ ]);

  defaultRepoSettings = {
    has_discussions = true;
    has_wiki = false;
    allow_auto_merge = true;
    allow_update_branch = true;
    delete_branch_on_merge = true;
    merge_commit_title = "PR_TITLE";
    merge_commit_message = "BLANK";
  };

  mkSpecs = bypassDependabot: {
    archives = {
      name = "Archives";
      target = "branch";
      enforcement = "active";
      bypass_actors = maintainerAndAdmin bypassDependabot;
      include = [
        "refs/heads/archive/**/*"
        "refs/heads/release/*/archive/**/*"
      ];
      exclude = [ ];
      deletion = true;
      update = true;
      non_fast_forward = true;
    };

    issues = {
      name = "Issues";
      target = "branch";
      enforcement = "active";
      bypass_actors = maintainerAndAdmin bypassDependabot;
      include = [
        "refs/heads/issue/*"
        "refs/heads/release/*/issue/*"
      ];
      exclude = [ ];
      creation = true;
      deletion = true;
      non_fast_forward = true;
    };

    production_constructive = {
      name = "Production - Constructive";
      target = "branch";
      enforcement = "active";
      bypass_actors = productionBypass bypassDependabot;
      include = [
        "~DEFAULT_BRANCH"
        "refs/heads/release/*"
      ];
      exclude = [ ];
      creation = true;
      required_signatures = true;
      pull_request = {
        required_approving_review_count = 0;
        dismiss_stale_reviews_on_push = true;
        require_code_owner_review = true;
        require_last_push_approval = true;
        required_review_thread_resolution = true;
      };
      code_scanning = {
        tool = "CodeQL";
        security_alerts_threshold = "high_or_higher";
        alerts_threshold = "errors";
      };
    };

    production_destructive = {
      name = "Production - Destructive";
      target = "branch";
      enforcement = "active";
      bypass_actors = adminOnly;
      include = [
        "~DEFAULT_BRANCH"
        "refs/heads/release/*"
      ];
      exclude = [ ];
      deletion = true;
      non_fast_forward = true;
    };

    semver_constructive = {
      name = "Semantic Versioning - Constructive";
      target = "tag";
      enforcement = "active";
      bypass_actors = maintainerAndAdmin bypassDependabot;
      include = [ "refs/tags/v[0-9]*" ];
      exclude = [ ];
      creation = true;
      update = true;
      required_signatures = true;
    };

    semver_destructive = {
      name = "Semantic Versioning - Destructive";
      target = "tag";
      enforcement = "active";
      bypass_actors = adminOnly;
      include = [ "refs/tags/v[0-9]*" ];
      exclude = [ ];
      deletion = true;
      non_fast_forward = true;
    };
  };

  toTerranixRule =
    spec:
    (if spec.creation or false then { creation = true; } else { })
    // (if spec.update or false then { update = true; } else { })
    // (if spec.deletion or false then { deletion = true; } else { })
    // (if spec.non_fast_forward or false then { non_fast_forward = true; } else { })
    // (if spec.required_signatures or false then { required_signatures = true; } else { })
    // (if spec ? pull_request then { inherit (spec) pull_request; } else { })
    // (
      if spec ? code_scanning then
        {
          required_code_scanning.required_code_scanning_tool = [ spec.code_scanning ];
        }
      else
        { }
    );

  toApiRules =
    spec:
    (if spec.creation or false then [ { type = "creation"; } ] else [ ])
    ++ (if spec.update or false then [ { type = "update"; } ] else [ ])
    ++ (if spec.deletion or false then [ { type = "deletion"; } ] else [ ])
    ++ (if spec.non_fast_forward or false then [ { type = "non_fast_forward"; } ] else [ ])
    ++ (if spec.required_signatures or false then [ { type = "required_signatures"; } ] else [ ])
    ++ (
      if spec ? pull_request then
        [
          {
            type = "pull_request";
            parameters = spec.pull_request;
          }
        ]
      else
        [ ]
    )
    ++ (
      if spec ? code_scanning then
        [
          {
            type = "code_scanning";
            parameters.code_scanning_tools = [ spec.code_scanning ];
          }
        ]
      else
        [ ]
    );
in
{
  inherit defaultRepoSettings;

  toTerranix =
    {
      repoKey,
      repoRef,
      bypassDependabot ? false,
      countExpr ? null,
    }:
    let
      specs = mkSpecs bypassDependabot;
    in
    builtins.listToAttrs (
      map (key: {
        name = "${repoKey}_${key}";
        value =
          let
            spec = specs.${key};
          in
          (if countExpr != null then { count = countExpr; } else { })
          // {
            inherit (spec)
              name
              target
              enforcement
              bypass_actors
              ;
            repository = repoRef;
            conditions.ref_name = {
              inherit (spec) include exclude;
            };
            rules = toTerranixRule spec;
          };
      }) (builtins.attrNames specs)
    );

  toOrgTerranix =
    {
      bypassDependabot ? false,
      countExpr ? null,
    }:
    let
      specs = mkSpecs bypassDependabot;
    in
    builtins.listToAttrs (
      map (key: {
        name = "org_${key}";
        value =
          let
            spec = specs.${key};
          in
          (if countExpr != null then { count = countExpr; } else { })
          // {
            inherit (spec)
              name
              target
              enforcement
              bypass_actors
              ;
            conditions = {
              ref_name = {
                inherit (spec) include exclude;
              };
              repository_name = {
                include = [ "~ALL" ];
                exclude = [ ];
              };
            };
            rules = toTerranixRule spec;
          };
      }) (builtins.attrNames specs)
    );

  toGitHubApi =
    {
      bypassDependabot ? false,
    }:
    let
      specs = mkSpecs bypassDependabot;
    in
    map (
      key:
      let
        spec = specs.${key};
      in
      {
        inherit (spec)
          name
          target
          enforcement
          bypass_actors
          ;
        conditions.ref_name = {
          inherit (spec) include exclude;
        };
        rules = toApiRules spec;
      }
    ) (builtins.attrNames specs);
}
