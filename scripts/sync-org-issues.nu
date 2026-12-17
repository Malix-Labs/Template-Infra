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
    org: string # Target GitHub organization login
    --spec-file: path # Path to JSON file containing { issue_types, issue_fields }
    --dry-run # Print planned org issue types and issue fields without calling GitHub API
] {
    let spec = open $spec_file
    let issue_types = $spec.issue_types? | default []
    let issue_fields = $spec.issue_fields? | default []

    if $dry_run {
        print (
            {
                org: $org
                issue_types: ($issue_types | get name)
                issue_fields: ($issue_fields | get name)
            }
            | to json
        )
        return
    }

    if not ($issue_types | is-empty) {
        let existing_types = gh-api $"orgs/($org)/issue-types" | from json
        for item in $issue_types {
            let match = $existing_types | where {|t| $t.name == $item.name }
            let payload = $item | to json --raw
            if ($match | is-empty) {
                gh-api $"orgs/($org)/issue-types" --method POST --input-json $payload | ignore
                print $"Created issue type: ($item.name)"
            } else {
                let id = $match | first | get id
                gh-api $"orgs/($org)/issue-types/($id)" --method PUT --input-json $payload | ignore
                print $"Updated issue type: ($item.name) \(#($id)\)"
            }
        }
    }

    if not ($issue_fields | is-empty) {
        let existing_fields = gh-api $"orgs/($org)/issue-fields" | from json
        for field in $issue_fields {
            let match = $existing_fields | where {|f| $f.name == $field.name }
            if ($match | is-empty) {
                let payload = $field | to json --raw
                gh-api $"orgs/($org)/issue-fields" --method POST --input-json $payload | ignore
                print $"Created issue field: ($field.name)"
            } else {
                let existing = $match | first
                let id = $existing.id
                let existing_opts = $existing.options? | default []
                let merged_opts = ($field.options? | default []) | each {|opt|
                    let opt_match = $existing_opts | where {|eo| $eo.name == $opt.name }
                    if ($opt_match | is-empty) {
                        $opt
                    } else {
                        $opt | upsert id ($opt_match | first | get id)
                    }
                }
                let payload = (
                    $field
                    | reject -o data_type
                    | upsert options $merged_opts
                    | to json --raw
                )
                gh-api $"orgs/($org)/issue-fields/($id)" --method PATCH --input-json $payload | ignore
                print $"Updated issue field: ($field.name) \(#($id)\)"
            }
        }
    }
}
