{ ... }:
{
  flake.modules.homeManager.tuios =
    {
      pkgs,
      ...
    }:
    let
      fonts = import ../lib/fonts.nix { inherit pkgs; };
      tuiosConfig = pkgs.writeText "tuios-config.toml" (
        builtins.replaceStrings
          [ "font_family = 'JetBrains Mono, monospace'" ]
          [ "font_family = '${fonts.mono.family}, monospace'" ]
          (builtins.readFile ../config/tuios/config.toml)
      );
    in
    {
      # Symlink tuios config into place entry by entry.
      # themes/ is intentionally unmanaged: noctalia renders noctalia.json
      # (plus timestamped variants) there at runtime, which cannot target a
      # read-only nix store path.
      xdg.configFile = {
        "tuios/config.toml".source = tuiosConfig;
        "tuios/dock".source = ../config/tuios/dock;
        "tuios/layouts".source = ../config/tuios/layouts;
      };
    }
  ;
}
