{ ... }:
{
  flake.modules.homeManager.noctalia =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (builtins) readFile;

      noctaliaConfig = pkgs.writeText "noctalia-config" (
        readFile ../config/noctalia/noctalia-config.toml
      );
    in
    {
      xdg.configFile."noctalia/palettes".source = ../config/noctalia/palettes;
      xdg.configFile."noctalia/templates".source = ../config/noctalia/templates;
      xdg.configFile."noctalia/user-templates.toml".source = ../config/noctalia/user-templates.toml;

      # Noctalia rewrites this file itself when settings change, so the live
      # copy in ~/.config is the source of truth. Seed it only on a fresh
      # install; config/noctalia/noctalia-config.toml is a snapshot to copy
      # changes back into, never something that overwrites the live file.
      home.activation.ensureNoctaliaConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        if [ ! -f "$HOME/.config/noctalia/noctalia-config.toml" ]; then
          install -Dm644 ${noctaliaConfig} "$HOME/.config/noctalia/noctalia-config.toml"
        fi
      '';
    }
  ;
}
