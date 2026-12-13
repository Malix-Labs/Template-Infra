{
  terranix,
  terranixModules,
}:
{
  lib,
  flake-parts-lib,
  ...
}:
{
  options.perSystem = flake-parts-lib.mkPerSystemOption (
    {
      config,
      pkgs,
      system,
      ...
    }:
    let
      cfg = config.templateInfra;

      configSubmodule = {
        options = {
          modules = lib.mkOption {
            type = lib.types.listOf lib.types.unspecified;
            default = [ ];
            description = "Terranix modules for this configuration.";
          };

          extraPlugins = lib.mkOption {
            type = lib.types.functionTo (lib.types.listOf lib.types.package);
            default = _: [ ];
            description = "Extra OpenTofu provider plugins beyond integrations_github.";
          };

          enableR2Backend = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Include the Cloudflare R2 + OpenTofu native encryption backend module.";
          };
        };
      };

      mkConfigOutputs =
        name: item:
        let
          tofu = pkgs.opentofu.withPlugins (
            p:
            [
              p.integrations_github
            ]
            ++ (item.extraPlugins p)
          );

          tfConfig = terranix.lib.terranixConfiguration {
            inherit system;
            modules = [
              terranixModules.github
            ]
            ++ lib.optional item.enableR2Backend terranixModules.r2-backend
            ++ item.modules;
          };

          mkRunner =
            cmd:
            pkgs.writers.writeBashBin "template-infra-${name}-${cmd}" ''
              set -euo pipefail
              cp -f ${tfConfig} config.tf.json
              chmod u+w config.tf.json
              ${tofu}/bin/tofu init
              exec ${tofu}/bin/tofu ${cmd} "$@"
            '';
        in
        {
          packages = {
            "${name}-config" = tfConfig;
            "${name}-plan" = mkRunner "plan";
            "${name}-apply" = mkRunner "apply";
          };

          checks = {
            "${name}-tofu-validate" =
              pkgs.runCommand "template-infra-${name}-tofu-validate"
                {
                  nativeBuildInputs = [ tofu ];
                }
                ''
                  cp ${tfConfig} config.tf.json
                  tofu init -backend=false
                  tofu validate
                  touch $out
                '';
          };
        };

      rendered = lib.mapAttrsToList mkConfigOutputs cfg.configurations;
    in
    {
      options.templateInfra = {
        configurations = lib.mkOption {
          type = lib.types.attrsOf (lib.types.submodule configSubmodule);
          default = { };
          description = "Named Terranix + OpenTofu configurations.";
        };
      };

      config = lib.mkIf (cfg.configurations != { }) {
        packages = lib.foldl' (a: b: a // b.packages) { } rendered;
        checks = lib.foldl' (a: b: a // b.checks) { } rendered;
      };
    }
  );
}
