{ ... }:
{
  flake.modules.homeManager.ghostty =
    {
      config,
      pkgs,
      lib,
      hostFeatures,
      ...
    }:
    {
      home.packages = [ pkgs.ghostty ];

      xdg.configFile."ghostty/config" = {
        source = pkgs.writeText "ghostty-config" (
          ''
            font-family = DejaVu Sans Mono
            font-size = 11
            window-padding-x = 0
            window-padding-y = 0
            confirm-close-surface = false
          ''
          + lib.optionalString (builtins.elem "niri" hostFeatures) "\ntheme = noctalia\n"
          + lib.optionalString (builtins.elem "umbriel" hostFeatures) "\ntheme = noctalia\n"
        );
        force = true;
      };
    }
  ;
}
