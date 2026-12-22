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

      enableTmux = builtins.elem "tmux" hostFeatures;

      scripts = pkgs.callPackage ../pkgs/scripts {
        inherit wm enablePowerToggle enableFocusLast enableTmux;
      };
    in
    {
      # No systemd unit: power-toggle is run manually (`power-toggle
      # on|off|auto|toggle`). It is installed whenever the compositor supports
      # the toggles, but nothing applies them automatically.
      #
      # Home Manager is standalone, so power-toggle's refresh switch needs its
      # own tools here: wlr-randr applies the 60 Hz custom mode and jq parses
      # the current output state.
      home.packages =
        [ scripts ]
        ++ pkgs.lib.optionals enablePowerToggle [
          pkgs.wlr-randr
          pkgs.jq
        ];
    }
  ;
}
