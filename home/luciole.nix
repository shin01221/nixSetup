{ ... }:
{
  flake.modules.homeManager.luciole =
    { inputs, ... }:
    {
      imports = [ inputs.luciole.homeModules.default ];

      programs.luciole.enable = true;

      # Luciole has no option for custom context-menu scripts. It lists
      # executable files in $XDG_DATA_HOME/luciole/scripts and accepts
      # read-only symlinks to Nix-store scripts (owned by root, not group/world
      # writable).
      xdg.dataFile = {
        "luciole/scripts/kdeconnect.send.sh" = {
          source = ../config/luciole/scripts/kdeconnect.send.sh;
          force = true;
        };
        "luciole/scripts/open-in-handbrake.sh" = {
          source = ../config/luciole/scripts/open-in-handbrake.sh;
          force = true;
        };
        "luciole/scripts/resize-bal.sh" = {
          source = ../config/luciole/scripts/resize-bal.sh;
          force = true;
        };
        "luciole/scripts/set-wallpaper.sh" = {
          source = ../config/luciole/scripts/set-wallpaper.sh;
          force = true;
        };
      };
    }
  ;
}
