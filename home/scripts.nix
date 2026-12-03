{ ... }:
{
  flake.modules.homeManager.scripts =
    { pkgs, hostFeatures, ... }:
    let
      wm =
        if builtins.elem "umbriel" hostFeatures then
          "umbriel"
        else if builtins.elem "niri" hostFeatures then
          "niri"
        else
          "auto";

      enablePowerToggle =
        builtins.elem "noctalia" hostFeatures
        && (builtins.elem "umbriel" hostFeatures || builtins.elem "niri" hostFeatures);

      enableFocusLast = builtins.elem "umbriel" hostFeatures;

      scripts = pkgs.callPackage ../pkgs/scripts {
        inherit wm enablePowerToggle enableFocusLast;
      };
    in
    {
      # No systemd unit: power-toggle is run manually (`power-toggle
      # on|off|auto|toggle`). It is installed whenever the compositor supports
      # the toggles, but nothing applies them automatically.
      home.packages = [ scripts ];
    }
  ;
}
