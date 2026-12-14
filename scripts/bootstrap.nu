def gh-api [endpoint: string, --method: string = "GET", --input-json: string = ""] {
    let args = if $input_json != "" {
        [
            "api"
            "--method" $method
            "-H" "Accept: application/vnd.github+json"
            $endpoint
            "--input"
            "-"
        ]
    } else {
        [
            "api"
            "--method" $method
            "-H" "Accept: application/vnd.github+json"
            $endpoint
        ]
    }
    let res = if $input_json != "" {
        do {
            $input_json | ^gh ...$args
        } | complete
    } else {
        do { ^gh ...$args } | complete
    }
    if $res.exit_code != 0 {
        let details = [$res.stderr $res.stdout] | each {|s| $s | str trim } | where {|s| $s != "" } | str join "\n"
        error make {msg: $"gh api ($method) ($endpoint) failed:\n($details)"}
    }
    $res.stdout | str trim
}

export def main [
    repo: string # Target GitHub repository in owner/name format
    --bypass-dependabot # Add Dependabot (integration 29110) as a ruleset bypass actor
    --dry-run # Print planned repo settings and rulesets without calling GitHub API
] {
    if not ($repo | str contains "/") {
        error make {msg: $"Expected owner/repo format, got: ($repo)"}
    }

    let settings = open $env.TEMPLATE_INFRA_REPO_SETTINGS
    let rulesets = open (
        if $bypass_dependabot {
            $env.TEMPLATE_INFRA_RULESETS_DEPENDABOT
        } else {
            $env.TEMPLATE_INFRA_RULESETS
        }
    )

    if $dry_run {
        print (
            {
                repo: $repo
                settings: $settings
                rulesets: ($rulesets | get name)
            }
            | to json
        )
        return
    }

    gh-api $"repos/($repo)" --method PATCH --input-json ($settings | to json --raw) | ignore
    gh-api $"repos/($repo)/vulnerability-alerts" --method PUT | ignore
    gh-api $"repos/($repo)/actions/permissions/workflow" --method PUT --input-json (
        {
            default_workflow_permissions: "read"
            can_approve_pull_request_reviews: true
        }
        | to json --raw
    ) | ignore
    print $"Updated repository settings, vulnerability alerts, and workflow permissions on ($repo)"

    let existing = gh-api $"repos/($repo)/rulesets" | from json
    for ruleset in $rulesets {
        let match = $existing | where {|r| $r.name == $ruleset.name }
        let payload = $ruleset | to json --raw
        if ($match | is-empty) {
            gh-api $"repos/($repo)/rulesets" --method POST --input-json $payload | ignore
            print $"Created ruleset: ($ruleset.name)"
        } else {
            let id = $match | first | get id
            gh-api $"repos/($repo)/rulesets/($id)" --method PUT --input-json $payload | ignore
            print $"Updated ruleset: ($ruleset.name) \(#($id)\)"
        }
    }
}
