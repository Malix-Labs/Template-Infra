# Template-Infra

Reusable [Terranix](https://terranix.org) + [OpenTofu](https://opentofu.org) modules and a stateless single-repo bootstrapper implementing the GitHub repository settings and rulesets from [Malix-Labs/Template](https://github.com/Malix-Labs/Template).

## Option 1: Declarative multi-repo IaC (recommended)

Import `Template-Infra` in your own infrastructure flake to manage repositories and rulesets with OpenTofu, overrides, and encrypted Cloudflare R2 state:

```nix
{
	inputs = {
		nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";
		flake-parts.url = "github:hercules-ci/flake-parts";
		template-infra.url = "github:Malix-Labs/Template-Infra";
	};

	outputs = inputs@{ flake-parts, ... }:
		flake-parts.lib.mkFlake { inherit inputs; } {
			imports = [ inputs.template-infra.flakeModules.default ];
			systems = [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ];

			perSystem.templateInfra.configurations.my-org.modules = [
				{
					templateInfra.github = {
						owner = "my-org";
						# Organization-level resources (workflow permissions, org settings,
						# paid-org rulesets, org Actions variables/secrets) are auto-detected
						# from `owner` via the GitHub API.
						organization = {
							settings.billing_email = "billing@example.com";
							actions.variables.EXAMPLE_VAR.value = "hello";
						};
						repos = {
							my-repo.description = "Managed by Template-Infra";
							my-fork.rulesets.enable = false;
						};
					};
				}
			];
		};
}
```

Required environment variables (set in `.envrc.local` or CI secrets):

- `GITHUB_TOKEN`: GitHub PAT or App token with repository administration permissions
- `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`: Cloudflare R2 S3 API token credentials (when `enableR2Backend = true`, the default)
- `TF_VAR_r2_endpoint`: `https://<cloudflare_account_id>.r2.cloudflarestorage.com`
- `TF_VAR_state_passphrase`: passphrase for OpenTofu native client-side state & plan encryption

Run plan/apply:

```sh
nix run .#my-org-plan
nix run .#my-org-apply
```

## Option 2: Stateless single-repo bootstrap

Apply the exact same Nix-defined repository settings and 6 rulesets to a single repository via `gh api` (idempotent, no OpenTofu state or R2 bucket needed):

```sh
nix run github:Malix-Labs/Template-Infra -- owner/repo --dry-run
nix run github:Malix-Labs/Template-Infra -- owner/repo
```
