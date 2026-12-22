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
    let
      fonts = import ../lib/fonts.nix { inherit pkgs; };
    in
    {
      home.packages = [ pkgs.ghostty ];

      xdg.configFile."ghostty/config" = {
        source = pkgs.writeText "ghostty-config" (
          ''
            font-family = ${fonts.mono.family}
            font-size = ${toString fonts.mono.size}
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
