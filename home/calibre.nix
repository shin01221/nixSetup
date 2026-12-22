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

      configFiles = [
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
            [ "@HOME@" "@SERIF@" "@SANS@" "@MONO@" ]
            [ homeDir fonts.serif.family fonts.sans.family fonts.mono.family ]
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
        package = pkgs.calibre;
      };

      # Calibre atomically rewrites its config files, so seed writable copies
      # once and preserve later changes made in Calibre.
      home.activation.seedCalibreConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] seedCommands;
    };
}
