{
  lib,
  config,
  ...
}:
let
  cfg = config.templateInfra.backend;
in
{
  options.templateInfra.backend = {
    bucket = lib.mkOption {
      type = lib.types.str;
      default = "template-infra-state";
      description = "Cloudflare R2 bucket name for OpenTofu state.";
    };

    key = lib.mkOption {
      type = lib.types.str;
      default = "terraform.tfstate";
      description = "State object key inside the R2 bucket.";
    };
  };

  config = {
    variable = {
      r2_endpoint = {
        type = "string";
        description = "Cloudflare R2 S3-compatible endpoint (https://<account_id>.r2.cloudflarestorage.com)";
      };

      state_passphrase = {
        type = "string";
        sensitive = true;
        description = "Passphrase for OpenTofu native client-side state & plan encryption (TF_VAR_state_passphrase)";
      };
    };

    terraform = {
      backend.s3 = {
        inherit (cfg) bucket key;
        region = "auto";
        endpoints.s3 = "\${var.r2_endpoint}";
        use_lockfile = true;
        skip_credentials_validation = true;
        skip_metadata_api_check = true;
        skip_region_validation = true;
        skip_requesting_account_id = true;
        use_path_style = true;
      };

      encryption = {
        key_provider.pbkdf2.state_key = {
          passphrase = "\${var.state_passphrase}";
        };

        method.aes_gcm.state_aes = {
          keys = "\${key_provider.pbkdf2.state_key}";
        };

        state = {
          method = "\${method.aes_gcm.state_aes}";
          enforced = true;
        };

        plan = {
          method = "\${method.aes_gcm.state_aes}";
          enforced = true;
        };
      };
    };
  };
}
