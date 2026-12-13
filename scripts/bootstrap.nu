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
        error make {msg: $"gh api ($method) ($endpoint) failed: ($res.stderr | str trim)"}
    }
    $res.stdout | str trim
}

export def main [
    repo: string # Target GitHub repository in owner/name format
    --no-code-scanning # Omit the CodeQL code scanning rule from Production - Constructive
    --dry-run # Print planned repo settings and rulesets without calling GitHub API
] {
    if not ($repo | str contains "/") {
        error make {msg: $"Expected owner/repo format, got: ($repo)"}
    }

    let settings_file = $env.TEMPLATE_INFRA_REPO_SETTINGS
    let rulesets_file = if $no_code_scanning {
        $env.TEMPLATE_INFRA_RULESETS_NO_CS
    } else {
        $env.TEMPLATE_INFRA_RULESETS
    }

    let settings = open $settings_file
    let rulesets = open $rulesets_file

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
    print $"Updated repository settings on ($repo)"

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
