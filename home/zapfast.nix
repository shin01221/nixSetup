{ ... }:
{
  flake.modules.homeManager.zapfast =
    { inputs, pkgs, ... }:

    let
      system = pkgs.stdenv.hostPlatform.system;
      unstable = inputs.nixpkgs-unstable.legacyPackages.${system};
      zapfast = inputs.zapfast.packages.${system}.default;
      # rfd's xdg-desktop-portal backend dlopens libdbus-1.so. The upstream
      # wrapper only puts Wayland/X11/GL libs on LD_LIBRARY_PATH, so without
      # this every file picker falls back to zenity (not installed) and
      # silently fails to open. Wrap the existing package instead of
      # overriding its postFixup so the Rust binary is not rebuilt.
      zapfastWithPortal = pkgs.symlinkJoin {
        name = "zapfast-${zapfast.version}-with-portal";
        paths = [ zapfast ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        postBuild = ''
          wrapProgram $out/bin/zapfast \
            --prefix LD_LIBRARY_PATH : ${unstable.lib.makeLibraryPath [ unstable.dbus ]}
        '';
      };
    in
    {
      imports = [ inputs.zapfast.homeManagerModules.default ];

      programs.zapfast.enable = true;
      programs.zapfast.package = zapfastWithPortal;
    }
  ;
}
