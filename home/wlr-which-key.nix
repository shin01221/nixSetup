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
    let
      fonts = import ../lib/fonts.nix { inherit pkgs; };
      font = "${fonts.mono.family} ${toString fonts.mono.size}";

      renderConfig = rel:
        pkgs.writeText "wlr-which-key-${lib.replaceStrings [ "/" ] [ "-" ] rel}" (
          lib.replaceStrings
            [ "@FONT@" ]
            [ font ]
            (builtins.readFile (../config/wlr-which-key + "/${rel}"))
        );

      installConfig = rel: ''
        config="${config.xdg.configHome}/wlr-which-key/${rel}"
        if [ -L "$config" ] || [ ! -e "$config" ]; then
          run rm -f "$config"
          run install -Dm644 ${renderConfig rel} "$config"
        else
          run chmod u+w "$config"
          if grep -q '^font:' "$config"; then
            run ${pkgs.sd}/bin/sd '^font: .*' 'font: ${font}' "$config"
          else
            run ${pkgs.gnused}/bin/sed -i '1i font: ${font}' "$config"
          fi
        fi
      '';
    in
    {
      # wlr-which-key needs writable config files (which-key.sh updates colors
      # in place), so seed them once and keep existing user changes. The font
      # line is refreshed on every activation from lib/fonts.nix.
      home.activation.installWlrWhichKeyConfigs = lib.mkIf (
        builtins.elem "niri" hostFeatures || builtins.elem "umbriel" hostFeatures
      ) (
        lib.hm.dag.entryAfter [ "writeBoundary" ] (
          lib.concatStringsSep "\n" (
            lib.optional (builtins.elem "niri" hostFeatures) (installConfig "niri.yaml")
            ++ lib.optional (builtins.elem "umbriel" hostFeatures) (installConfig "umbriel.yaml")
          )
        )
      );
    }
  ;
}
