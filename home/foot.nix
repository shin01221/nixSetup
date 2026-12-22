{ ... }:
{
  flake.modules.homeManager.foot =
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
      programs.foot = {
        enable = true;
        settings = {
          main = {
            font = "${fonts.mono.family}:size=${toString fonts.mono.size}";
            pad = "0x0";
          } // lib.optionalAttrs (builtins.elem "niri" hostFeatures) {
            include = "~/.config/foot/themes/noctalia";
          } // lib.optionalAttrs (builtins.elem "umbriel" hostFeatures) {
            include = "~/.config/foot/themes/noctalia";
          };
        };
      };
    }
  ;
}
