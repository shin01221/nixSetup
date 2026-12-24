{ ... }:
{
  flake.modules.homeManager.calibre =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      homeDir = config.home.homeDirectory;
      fonts = import ../lib/fonts.nix { inherit pkgs; };
      configDir = "${config.xdg.configHome}/calibre";
      rawDir = ../config/calibre;
      calibreZhTts = pkgs.callPackage ../pkgs/calibre-zh-tts { };
      # calibre's wrapper does not include Qt Multimedia's plugin directory,
      # so QMediaPlayer has no FFmpeg backend. Add it without rebuilding calibre.
      calibre = pkgs.symlinkJoin {
        name = "calibre-qtmultimedia-${pkgs.calibre.version}";
        paths = [ pkgs.calibre ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        postBuild = ''
          for prog in "$out"/bin/*; do
            if [ -L "$prog" ]; then
              target=$(readlink -f "$prog")
              rm "$prog"
              makeWrapper "$target" "$prog" \
                --prefix QT_PLUGIN_PATH : "${pkgs.qt6.qtmultimedia}/${pkgs.qt6.qtbase.qtPluginPrefix}" \
                --inherit-argv0
            fi
          done
        '';
      };

      configFiles = [
        "customize.py.json"
        "global.py.json"
        "gui.json"
        "mtp_devices.json"
        "tts.json"
        "viewer-webengine.json"
        "conversion/page_setup.py"
      ];

      renderConfig = rel:
        pkgs.writeText "calibre-${lib.replaceStrings [ "/" ] [ "-" ] rel}" (
          lib.replaceStrings
            [ "@HOME@" "@SERIF@" "@SANS@" "@MONO@" "@CALIBRE_CONFIG@" ]
            [ homeDir fonts.serif.family fonts.sans.family fonts.mono.family configDir ]
            (builtins.readFile (rawDir + "/${rel}"))
        );

      seedCommands = lib.concatMapStringsSep "\n" (rel: ''
        if [ ! -e "${configDir}/${rel}" ]; then
          run install -Dm644 ${renderConfig rel} "${configDir}/${rel}"
        fi
      '') configFiles;
    in
    {
      programs.calibre = {
        enable = true;
        package = calibre;
        plugins = [ calibreZhTts ];
      };

      # Calibre atomically rewrites its config files, so seed writable copies
      # once and preserve later changes made in Calibre.
      home.activation.seedCalibreConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] seedCommands;
    };
}
