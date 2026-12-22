{ ... }:
{
  flake.modules.homeManager.theming =
    {
      config,
      pkgs,
      ...
    }:
    let
      fonts = import ../lib/fonts.nix { inherit pkgs; };

      # Qt UI font size, kept separate from fonts.mono.size.
      qtFontSize = 10;

      qtInterface = {
        activate_item_on_single_click = 1;
        buttonbox_layout = 0;
        cursor_flash_time = 1000;
        dialog_buttons_have_icons = 1;
        double_click_interval = 400;
        gui_effects = "@Invalid()";
        keyboard_scheme = 2;
        menus_have_icons = true;
        show_shortcuts_in_context_menus = true;
        toolbutton_style = 4;
        underline_shortcut = 1;
        wheel_scroll_lines = 3;
      };

      qtTroubleshooting = {
        force_raster_widgets = 1;
      };
    in
    {
      gtk = {
        enable = true;

        theme = {
          name = "adw-gtk3-dark";
          package = pkgs.adw-gtk3;
        };

        gtk4.theme = null;
      };

      qt = {
        enable = true;
        platformTheme.name = "qtct";

        # Main qt5ct/qt6ct configs are generated from these HM options. The
        # color scheme files are rendered by Noctalia's builtin qt template
        # into ~/.config/{qt5ct,qt6ct}/colors/noctalia.conf.
        qt5ctSettings = {
          Appearance = {
            color_scheme_path = "${config.xdg.configHome}/qt5ct/colors/noctalia.conf";
            custom_palette = true;
            icon_theme = "Colloid";
            standard_dialogs = "default";
            style = "Fusion";
          };
          Fonts = {
            fixed = "\"${fonts.mono.family},${toString qtFontSize},-1,5,75,0,0,0,0,0,Bold\"";
            general = "\"${fonts.mono.family},${toString qtFontSize},-1,5,50,0,0,0,0,0,Regular\"";
          };
          Interface = qtInterface // {
            stylesheets = [
              "${pkgs.libsForQt5.qt5ct}/share/qt5ct/qss/fusion-fixes.qss"
              "${pkgs.libsForQt5.qt5ct}/share/qt5ct/qss/scrollbar-simple.qss"
              "${pkgs.libsForQt5.qt5ct}/share/qt5ct/qss/sliders-simple.qss"
              "${pkgs.libsForQt5.qt5ct}/share/qt5ct/qss/tooltip-simple.qss"
            ];
          };
          Troubleshooting = qtTroubleshooting;
        };

        qt6ctSettings = {
          Appearance = {
            color_scheme_path = "${config.xdg.configHome}/qt6ct/colors/noctalia.conf";
            custom_palette = true;
            icon_theme = "Papirus";
            standard_dialogs = "gtk3";
            style = "Darkly";
          };
          Fonts = {
            fixed = "\"${fonts.mono.family},${toString qtFontSize},-1,5,700,0,0,0,0,0,0,0,0,0,0,1,Bold,0,0\"";
            general = "\"${fonts.mono.family},${toString qtFontSize},-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0\"";
          };
          Interface = qtInterface // {
            stylesheets = "@Invalid()";
          };
          Troubleshooting = qtTroubleshooting;
        };
      };

      xdg.configFile."gtk-4.0/settings.ini".force = true;

      home.packages = with pkgs; [
        darkly
        colloid-icon-theme
        matugen
        nwg-look
      ];
    }
  ;
}
