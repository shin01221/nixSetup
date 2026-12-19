{ ... }:
{
  flake.modules.homeManager.wlr-which-key =
    {
      config,
      pkgs,
      lib,
      hostFeatures,
      ...
    }:
    {
      # wlr-which-key needs a writable config file, so seed the repository
      # YAML once and leave existing copies untouched on later activations.
      home.activation.installWlrWhichKeyConfigs = lib.mkIf (
        builtins.elem "niri" hostFeatures || builtins.elem "umbriel" hostFeatures
      ) (
        lib.hm.dag.entryAfter [ "writeBoundary" ] (
          lib.concatStringsSep "\n" (
            lib.optional (builtins.elem "niri" hostFeatures) ''
              if [ ! -e "${config.xdg.configHome}/wlr-which-key/niri.yaml" ]; then
                run install -Dm644 ${../config/wlr-which-key/niri.yaml} "${config.xdg.configHome}/wlr-which-key/niri.yaml"
              fi
            ''
            ++ lib.optional (builtins.elem "umbriel" hostFeatures) ''
              if [ ! -e "${config.xdg.configHome}/wlr-which-key/umbriel.yaml" ]; then
                run install -Dm644 ${../config/wlr-which-key/umbriel.yaml} "${config.xdg.configHome}/wlr-which-key/umbriel.yaml"
              fi
            ''
          )
        )
      );
    }
  ;
}
