{ ... }:
{
  flake.modules.homeManager.noctalia =
    {
      config,
      inputs,
      pkgs,
      lib,
      isServer ? false,
      hostFeatures,
      ...
    }:
    let
      paletteDir = ../config/noctalia/palettes;
      paletteFiles = lib.filterAttrs (
        name: type: type == "regular" && lib.hasSuffix ".json" name
      ) (builtins.readDir paletteDir);

      customPalettes = lib.mapAttrs' (
        file: _:
        lib.nameValuePair (lib.removeSuffix ".json" file) (
          lib.importJSON (paletteDir + "/${file}")
        )
      ) paletteFiles;

      # Pinned plugin repositories. Path sources make Noctalia read the
      # flake-locked checkouts directly instead of cloning and auto-updating
      # git sources itself.
      pluginSources = [
        {
          name = "official";
          kind = "path";
          location = "${inputs.noctalia-plugins-official}";
          enabled = true;
        }
        {
          name = "community";
          kind = "path";
          location = "${inputs.noctalia-plugins-community}";
          enabled = true;
        }
        {
          name = "shin-local";
          kind = "path";
          location = "${../config/noctalia/local-plugins}";
          enabled = true;
        }
      ];

      homeDir = config.home.homeDirectory;
      templateDir = ../config/noctalia/templates;

      configDir = "${config.xdg.configHome}/noctalia";
      stateDir = "${config.xdg.stateHome}/noctalia";
      fonts = import ../lib/fonts.nix { inherit pkgs; };

      # The qt5ct/qt6ct main configs are generated from Home Manager's
      # qt.qt5ctSettings/qt.qt6ctSettings options in home/theming.nix.
      # Noctalia's builtin qt template still renders the two color scheme
      # files referenced by color_scheme_path.
    in
    {
      programs.noctalia = {
        enable = true;
        package = inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default;
        inherit customPalettes;
        settings = {
          accessibility = {
            ui_scale = 0.9500000067055225;
          };
          audio = {
            enable_overdrive = true;
            enable_sounds = true;
            sound_volume = 0.5999999865889549;
          };
          backdrop = {
            blur_intensity = 0.5;
            enabled = false;
            tint_intensity = 0.30000001192092896;
          };
          bar = {
            bottom = {
              auto_hide = true;
              background_opacity = 0.95;
              center = [ "widget_2" "gamermode" "bar_2" ];
              enabled = true;
              end = [ "recorder_2" "badge" "indicator" ];
              font_family = fonts.mono.family;
              margin_ends = 600;
              position = "bottom";
              reserve_space = false;
              show_on_workspace_switch = false;
              start = [ "theme_mode" "caffeine" "widget_5" ];
            };
            main = {
              auto_hide = false;
              background_opacity = 0.95;
              border = "outline_variant";
              border_width = 0.0;
              capsule = true;
              capsule_fill = "surface_container";
              capsule_group = [
                {
                  accordion = false;
                  accordion_direction = "end";
                  border = "";
                  border_width = 0.0;
                  enabled = true;
                  fill = "tertiary_container";
                  foreground = "on_tertiary_container";
                  id = "g3";
                  members = [ "media" "lrc_2" "cat" ];
                  opacity = 1.0;
                  padding = 8.0;
                  radius = 0.0;
                }
                {
                  accordion = false;
                  accordion_direction = "end";
                  border = "";
                  border_width = 0.0;
                  enabled = true;
                  fill = "surface_container_high";
                  foreground = "on_surface";
                  id = "g2";
                  members = [ "workspaces" "audio_visualizer" "cat_2" ];
                  opacity = 1.0;
                  padding = 8.0;
                  radius = 0.0;
                }
                {
                  accordion = false;
                  accordion_direction = "end";
                  border = "";
                  border_width = 0.0;
                  enabled = true;
                  fill = "surface_container";
                  foreground = "on_surface";
                  id = "g1";
                  members = [ "ram" "spacer_2" "cpu" "battery" ];
                  opacity = 1.0;
                  padding = 6.0;
                  radius = 0.0;
                }
              ];
              capsule_opacity = 1.0;
              capsule_padding = 8.0;
              capsule_radius = 0.0;
              capsule_thickness = 0.92;
              center = [ "pixel_cap_center_left" "group:g3" "pixel_cap_center_right" ];
              color = "on_surface";
              concave_edge_corners = false;
              contact_shadow = false;
              dead_zone = { };
              enabled = true;
              end = [
                "pixel_cap_end_left"
                "tray"
                "pixel_seam_end_tray_clock"
                "clock-12h"
                "pixel_seam_end_clock_g1"
                "group:g1"
                "pixel_seam_end_g1_status"
                "status"
                "pixel_cap_end_right"
              ];
              font_weight = 700;
              layer = "top";
              margin_edge = 0;
              margin_ends = 0;
              margin_opposite_edge = 0;
              padding = 6;
              panel_overlap = 1;
              position = "top";
              radius = 0;
              radius_bottom_left = 0;
              radius_bottom_right = 0;
              radius_top_left = 0;
              radius_top_right = 0;
              reserve_space = true;
              scale = 0.8999999761581421;
              shadow = false;
              show_on_workspace_switch = true;
              start = [
                "pixel_cap_start_left"
                "Shin"
                "pixel_seam_start_shin_g2"
                "group:g2"
                "segment"
                "bar"
                "pixel_seam_start_g2_bar"
              ];
              thickness = 25;
              widget_spacing = 0;
            };
            order = [ "main" "bottom" ];
          };
          battery = {
            warning_threshold = 10;
          };
          brightness = {
            enable_ddcutil = false;
            ignore_mmids = [ ];
            minimum_brightness = 0.0;
            sync_all_monitors = false;
          };
          calendar = {
            enabled = false;
            refresh_minutes = 15;
          };
          control_center = {
            calendar = {
              show_events_card = false;
            };
            hidden_tabs = [ ];
            shortcuts = [
              {
                type = "wifi";
              }
              {
                type = "bluetooth";
              }
              {
                type = "caffeine";
              }
              {
                type = "nightlight";
              }
              {
                type = "notification";
              }
              {
                type = "power_profile";
              }
            ];
            sidebar = "compact";
            sidebar_section = "compact";
            width = 700;
          };
          desktop_widgets = {
            enabled = true;
            grid = {
              cell_size = 16;
              major_interval = 4;
              visible = true;
            };
            schema_version = 1;
            widget = {
              "desktop-widget-0000000000000003" = {
                box_height = 0.0;
                box_width = 0.0;
                cx = 976.0;
                cy = 1080.0;
                enabled = true;
                output = "eDP-2";
                rotation = 0.0;
                settings = {
                  background = false;
                  bands = 96.0;
                  centered = true;
                  mirrored = true;
                  show_when_idle = false;
                };
                type = "audio_visualizer";
              };
              "desktop-widget-0000000000000005" = {
                box_height = 0.0;
                box_width = 0.0;
                cx = 151.0;
                cy = 275.0;
                enabled = true;
                output = "eDP-1";
                placement_height = 1080.0;
                placement_width = 1920.0;
                rotation = 0.0;
                settings = {
                  background = false;
                  background_opacity = 0.92;
                  bloom_intensity = 0.5;
                  inner_diameter = 0.7000000000000001;
                  primary_color = "primary";
                  ring_opacity = 0.8;
                  rotation_speed = 0.8;
                  secondary_color = "surface_container";
                  sensitivity = 0.9;
                  visualization_mode = "wave_rings";
                  wave_thickness = 0.8;
                };
                type = "fancy_audio_visualizer";
              };
              "desktop-widget-0000000000000006" = {
                box_height = 128.0;
                box_width = 304.0;
                cx = 1752.0;
                cy = 1004.0;
                enabled = true;
                output = "eDP-1";
                placement_height = 1080.0;
                placement_width = 1920.0;
                rotation = 0.0;
                settings = {
                  background = true;
                  background_color = "surface";
                  background_opacity = 0.92;
                  background_padding = 10;
                  background_radius = 6;
                  color = "on_surface";
                  font_family = "";
                  hide_when_no_media = false;
                  layout = "horizontal";
                  shadow = true;
                };
                type = "media_player";
              };
              "desktop-widget-0000000000000007" = {
                box_height = 304.0;
                box_width = 336.0;
                cx = 168.0;
                cy = 268.0;
                output = "eDP-2";
                placement_height = 1080.0;
                placement_width = 1920.0;
                rotation = 0.0;
                settings = {
                  background = false;
                  background_opacity = 0.92;
                  bloom_intensity = 0.45;
                  inner_diameter = 0.75;
                  ring_opacity = 0.8;
                  rotation_speed = 0.6000000000000001;
                  sensitivity = 1.6;
                  visualization_mode = "bars_rings";
                  wave_thickness = 1.0;
                };
                type = "fancy_audio_visualizer";
              };
              "desktop-widget-0000000000000008" = {
                box_height = 0.0;
                box_width = 0.0;
                cx = 1755.35009765625;
                cy = 1004.0;
                output = "eDP-2";
                placement_height = 1080.0;
                placement_width = 1920.0;
                rotation = 0.0;
                settings = {
                  background_opacity = 0.92;
                };
                type = "media_player";
              };
              "desktop-widget-0000000000000009" = {
                box_height = 0.0;
                box_width = 0.0;
                cx = 135.25;
                cy = 947.25;
                output = "eDP-2";
                placement_height = 1080.0;
                placement_width = 1920.0;
                rotation = 0.0;
                settings = {
                  background = false;
                  background_opacity = 0.92;
                  dateStyle = "rect";
                  dialStyle = "dots";
                  hourHandStyle = "classic";
                  sides = 9;
                };
                type = "imkruma/cookie-clock:clock";
              };
            };
            widget_order = [
              "desktop-widget-0000000000000005"
              "desktop-widget-0000000000000006"
              "desktop-widget-0000000000000007"
              "desktop-widget-0000000000000008"
              "desktop-widget-0000000000000009"
            ];
          };
          dock = {
            active_monitor_only = false;
            active_opacity = 1.0;
            active_scale = 1.0;
            auto_hide = true;
            background_opacity = 0.95;
            colorize_icons = true;
            cross_axis_padding = 8;
            enabled = true;
            icon_size = 30;
            inactive_opacity = 0.8500000238418579;
            inactive_scale = 0.8500000238418579;
            item_spacing = 6;
            launcher_custom_image = "";
            launcher_custom_image_colorize = false;
            launcher_icon = "grid-dots";
            launcher_position = "none";
            magnification = true;
            magnification_scale = 1.4500000476837158;
            main_axis_padding = 16;
            margin_edge = 8;
            margin_ends = 0;
            pinned = [ ];
            position = "right";
            radius = 5;
            radius_bottom_left = 5;
            radius_bottom_right = 5;
            radius_top_left = 5;
            radius_top_right = 5;
            reserve_space = false;
            shadow = true;
            show_dots = false;
            show_instance_count = true;
            show_running = true;
          };
          hooks = {
            battery_charging = [ ];
            battery_discharging = [ ];
            battery_percentage_changed = [ ];
            battery_plugged = [ ];
            bluetooth_disabled = [ ];
            bluetooth_enabled = [ ];
            colors_changed = [ ];
            logging_out = [ ];
            power_profile_changed = [ ];
            rebooting = [ ];
            session_locked = [ ];
            session_unlocked = [ ];
            shutting_down = [ ];
            started = [ ];
            theme_mode_changed = [ ];
            wallpaper_changed = [ ];
            wifi_disabled = [ ];
            wifi_enabled = [ ];
          };
          idle = {
            behavior = {
              lock = {
                action = "lock";
                command = "";
                enabled = true;
                resume_command = "";
                timeout = 600.0;
              };
              "lock-and-suspend" = {
                action = "lock_and_suspend";
                command = "";
                enabled = false;
                resume_command = "";
                timeout = 900.0;
              };
              "screen-off" = {
                action = "screen_off";
                command = "";
                enabled = true;
                resume_command = "";
                timeout = 660.0;
              };
            };
            behavior_order = [ "lock" "screen-off" "lock-and-suspend" ];
            pre_action_fade_seconds = 2.0;
          };
          keybinds = {
            cancel = [ "Escape" ];
            down = [ "Ctrl+n" "Down" ];
            left = [ "Left" ];
            right = [ "Right" ];
            tab_next = [ "Tab" ];
            tab_previous = [ "Shift+ISO_Left_Tab" ];
            up = [ "Ctrl+p" "Up" ];
            validate = [ "Ctrl+y" "Return" ];
          };
          location = {
            address = "Cairo, Egypt";
            auto_locate = false;
            sunrise = "08:00";
            sunset = "21:00";
          };
          lockscreen = {
            allow_empty_password = false;
            blur_intensity = 0.6999999843537807;
            blurred_desktop = true;
            enabled = true;
            fingerprint = false;
            monitors = [ ];
            tint_intensity = 0.30000001192092896;
            transition = [ "melt" "vortex" "zoom" ];
            wallpaper = "${homeDir}/Pictures/Wallpapers/loock.webp";
          };
          lockscreen_widgets = {
            enabled = true;
            grid = {
              cell_size = 8;
              major_interval = 4;
              visible = true;
            };
            schema_version = 1;
            widget = {
              "lockscreen-login-box@WL-1" = {
                box_height = 196.0;
                box_width = 810.0;
                cx = 480.0;
                cy = 873.0;
                output = "WL-1";
                placement_height = 1055.0;
                placement_width = 960.0;
                rotation = 0.0;
                settings = {
                  background_color = "surface_container";
                  background_opacity = 0.88;
                  background_radius = 12.0;
                  center_password_text = false;
                  input_opacity = 1.0;
                  input_radius = 6.0;
                  layout = "regular";
                  show_caps_lock = true;
                  show_keyboard_layout = true;
                  show_login_button = true;
                  show_media = true;
                  show_media_controls = true;
                  show_password_reveal = true;
                  show_session_buttons = true;
                  show_unlock_hint = true;
                  show_weather = true;
                };
                type = "login_box";
              };
              "lockscreen-login-box@eDP-1" = {
                box_height = 196.0;
                box_width = 810.0;
                cx = 968.0;
                cy = 948.0;
                enabled = true;
                output = "eDP-1";
                placement_height = 1080.0;
                placement_width = 1920.0;
                rotation = 0.0;
                settings = {
                  background_color = "surface_container";
                  background_opacity = 1.0;
                  background_radius = 12.0;
                  center_password_text = false;
                  input_opacity = 1.0;
                  input_radius = 6.0;
                  layout = "regular";
                  show_caps_lock = false;
                  show_keyboard_layout = true;
                  show_login_button = true;
                  show_media = true;
                  show_media_controls = true;
                  show_password_reveal = true;
                  show_session_buttons = true;
                  show_unlock_hint = false;
                  show_weather = false;
                };
                type = "login_box";
              };
              "lockscreen-login-box@eDP-2" = {
                box_height = 196.0;
                box_width = 810.0;
                cx = 960.0000610351562;
                cy = 898.0000610351562;
                output = "eDP-2";
                placement_height = 1080.0;
                placement_width = 1920.0;
                rotation = 0.0;
                settings = {
                  background_color = "surface_container";
                  background_opacity = 0.88;
                  background_radius = 12.0;
                  center_password_text = false;
                  input_opacity = 1.0;
                  input_radius = 6.0;
                  layout = "regular";
                  show_caps_lock = true;
                  show_keyboard_layout = true;
                  show_login_button = true;
                  show_media = true;
                  show_media_controls = true;
                  show_password_reveal = true;
                  show_session_buttons = true;
                  show_unlock_hint = false;
                  show_weather = false;
                };
                type = "login_box";
              };
            };
            widget_order = [ "lockscreen-login-box@eDP-1" "lockscreen-login-box@WL-1" "lockscreen-login-box@eDP-2" ];
          };
          nightlight = {
            enabled = true;
            force = false;
            temperature_day = 6500;
            temperature_night = 4000;
          };
          notification = {
            background_opacity = 0.95;
            collapse_on_dismiss = true;
            enable_daemon = true;
            layer = "top";
            monitors = [ ];
            offset_x = 20;
            offset_y = 8;
            position = "top_right";
            scale = 1.0;
            show_actions = true;
            show_app_name = true;
          };
          osd = {
            background_opacity = 0.95;
            border = false;
            kinds = {
              bluetooth = true;
              brightness = true;
              caffeine = true;
              dnd = true;
              keyboard_layout = true;
              lock_keys = true;
              media = false;
              nightlight = true;
              power_profile = true;
              privacy = true;
              volume = true;
              volume_input = true;
              volume_output = true;
              wifi = true;
            };
            monitors = [ ];
            offset_x = 20;
            offset_y = 8;
            orientation = "vertical";
            position = "bottom_right";
            position_vertical = "bottom_right";
            scale = 1.0;
          };
          plugin_settings = {
            "alexander/screen-toolkit" = {
              "panel-mode" = "legacy";
              "record-audio-out" = true;
              "video-path" = "/Media/Records/screencast";
            };
            "ezio-noir/umbriel-submap" = {
              enable_osd = true;
            };
            "fel/quill" = {
              ai_backend = "off";
            };
            "liamwh/emoji-picker" = {
              compact_placement = "attached";
              desktop_placement = "attached";
              wide_placement = "attached";
            };
            "noctalia/screen_recorder" = {
              audio_codec = "aac";
              color_range = "full";
              directory = "/Media/Records/screencast";
              video_codec = "h264";
            };
            "remo/noctes" = {
              panel_placement = "attached";
              paper_opacity = 1.0;
            };
            "thepunkoff/pomodoro" = {
              "auto-start-breaks" = true;
              "auto-start-work" = true;
              "use-bundled-alarm-sound" = true;
            };
          };
          plugins = {
            enabled = [
              "noctalia/screen_recorder"
              "noctalia/timer"
              "noctalia/translator"
              "noctalia/bongocat"
              "nightwatch75/todo"
              "dotnetrob/cat"
              "rxtsel/portctl"
              "yocraft/web-launcher"
              "thepunkoff/pomodoro"
              "nomadcxx/gamer-mode"
              "alexander/screen-toolkit"
              "nilsonlinux/rss-notifier"
              "shin/lrc"
              "liamwh/emoji-picker"
              "baizhu/input-echo-bar"
              "fel/quill"
              "remo/noctes"
              "teagar/niri-workspace-preview"
              "noctalia/umbriel-companion"
              "samxu29/umbriel-scratchpad"
              "ezio-noir/umbriel-submap"
              "darulqutni-q/github-contributions-desktop"
              "imkruma/cookie-clock"
              "shin/pixel-segments"
            ];
            source = pluginSources;
          };
          shell = {
            animation = {
              enabled = true;
              speed = 1.0;
            };
            avatar_path = "${homeDir}/Pictures/pfp/JD1f.png";
            clipboard_auto_paste = "off";
            clipboard_confirm_clear_history = true;
            clipboard_enabled = true;
            clipboard_history_max_entries = 100;
            clipboard_image_action_command = "";
            corner_radius_scale = 0.699999988079071;
            date_format = "%A, %x";
            disable_mipmaps = false;
            external_ip_enabled = true;
            font_family = fonts.mono.family;
            greeter_sync = {
              auto_sync = true;
            };
            launch_apps_as_systemd_services = true;
            launch_apps_custom_command = "";
            launcher = {
              app_grid = false;
              categories = true;
              compact = false;
              dmenu = { };
              fetch_exchange_rates = false;
              show_icons = true;
              show_navigation_labels = false;
              show_session_button = false;
              sort_by_usage = true;
              width = 620;
            };
            mpris = {
              blacklist = [ "mpv" "firefox.*" ];
            };
            niri_overview_type_to_launch_enabled = false;
            offline_mode = false;
            panel = {
              borders = true;
              clipboard_placement = "attached";
              clipboard_position = "center";
              control_center_placement = "attached";
              control_center_position = "auto";
              floating_offset = 8;
              launcher_placement = "attached";
              launcher_position = "center";
              open_near_click_clipboard = false;
              open_near_click_control_center = false;
              open_near_click_launcher = false;
              open_near_click_session = false;
              open_near_click_wallpaper = false;
              polkit_placement = "floating";
              polkit_position = "center";
              session_placement = "attached";
              session_position = "auto";
              shadow = true;
              transparency_mode = "solid";
              wallpaper_placement = "attached";
              wallpaper_position = "auto";
            };
            password_style = "random";
            polkit_agent = true;
            privacy = {
              cam_filter_regex = "";
              mic_filter_regex = "";
              screen_filter_regex = "";
            };
            screen_corners = {
              enabled = true;
              size = 1;
            };
            screen_time_enabled = true;
            screenshot = {
              annotate = true;
              confirm_region = true;
              copy_to_clipboard = true;
              directory = "${homeDir}/Pictures/Screenshots";
              filename_pattern = "";
              freeze_screen = true;
              pipe_command = "";
              pipe_to_command = false;
              save_to_file = true;
            };
            session = {
              actions = [
                {
                  action = "lock";
                  command = "";
                  countdown_seconds = 0.0;
                  enabled = true;
                  glyph = "";
                  label = "";
                  shortcut = "1";
                  variant = "default";
                }
                {
                  action = "logout";
                  command = "";
                  countdown_seconds = 0.0;
                  enabled = true;
                  glyph = "";
                  label = "";
                  shortcut = "2";
                  variant = "default";
                }
                {
                  action = "lock_and_suspend";
                  command = "";
                  countdown_seconds = 0.0;
                  enabled = true;
                  glyph = "";
                  label = "Suspend";
                  shortcut = "3";
                  variant = "default";
                }
                {
                  action = "reboot";
                  command = "";
                  countdown_seconds = 0.0;
                  enabled = true;
                  glyph = "";
                  label = "";
                  shortcut = "4";
                  variant = "default";
                }
                {
                  action = "shutdown";
                  command = "";
                  countdown_seconds = 0.0;
                  enabled = true;
                  glyph = "";
                  label = "";
                  shortcut = "5";
                  variant = "destructive";
                }
              ];
              power = { };
            };
            settings_expand_all_groups = true;
            settings_show_advanced = true;
            setup_wizard_enabled = true;
            shadow = {
              alpha = 0.0;
              direction = "center";
            };
            shared_gl_context = true;
            show_location = true;
            telemetry_enabled = false;
            time_format = "{:%H:%M}";
            umbriel_audio_provider_enabled = true;
            umbriel_overview_close_on_launch_enabled = true;
            window_switcher = {
              mru = true;
            };
          };
          system = {
            monitor = {
              cpu_poll_seconds = 2.0;
              cpu_temp_activity_threshold = 60.0;
              cpu_temp_critical_threshold = 85.0;
              cpu_temp_sensor_path = "";
              cpu_usage_activity_threshold = 50.0;
              cpu_usage_critical_threshold = 90.0;
              disk_poll_seconds = 10.0;
              enabled = true;
              gpu_poll_seconds = 0.0;
              gpu_temp_activity_threshold = 60.0;
              gpu_temp_critical_threshold = 85.0;
              gpu_usage_activity_threshold = 50.0;
              gpu_usage_critical_threshold = 95.0;
              gpu_vram_activity_threshold = 50.0;
              gpu_vram_critical_threshold = 90.0;
              memory_poll_seconds = 2.0;
              net_rx_activity_threshold = 1.0;
              net_rx_critical_threshold = 50.0;
              net_tx_activity_threshold = 1.0;
              net_tx_critical_threshold = 1.0;
              network_poll_seconds = 3.0;
              ram_pct_activity_threshold = 60.0;
              ram_pct_critical_threshold = 90.0;
              swap_pct_activity_threshold = 20.0;
              swap_pct_critical_threshold = 80.0;
            };
          };
          theme = {
            builtin = "Gruvbox";
            community_palette = "Shien";
            custom_palette = "Miasma";
            mode = "light";
            source = "community";
            templates = {
              builtin_ids = [ "btop" "cava" "foot" "gtk3" "gtk4" "ghostty" "kcolorscheme" "luciole" "qt" "umbriel" ];
              community_ids = [
                "opencode"
                "spicetify"
                "zen-browser"
                "discord"
                "telegram"
                "zapfast"
                "libreoffice"
                "obsidian"
                "heroiclauncher"
                "fastfetch"
                "obs"
                "bat"
                "lazygit"
                "tuios"
                "yazi"
                "neovim"
              ];
              enable_builtin_templates = true;
              enable_community_templates = true;
              user = {
                fzf = {
                  compare_to = "";
                  enabled = true;
                  index = 0;
                  input_path = "${templateDir}/fzf-colors.fish";
                  output_path = "~/.config/fzf/fzf-colors.fish";
                  output_path_dynamic = "";
                  post_hook = "fish -c 'set -U _fzf_colors_reload (date +%s)'";
                  pre_hook = "";
                };
                kopuz = {
                  enabled = true;
                  input_path = "${templateDir}/kopuz.json";
                  output_path = "~/.config/kopuz/matugen.json";
                };
                obsidian_extra = {
                  enabled = true;
                  input_path = "${templateDir}/obsidian.css";
                  output_path = "/Media/Docs/notes/.obsidian/snippets/noctalia.css";
                };
                starship = {
                  compare_to = "";
                  enabled = true;
                  index = 0;
                  input_path = "${templateDir}/starship-colors.toml";
                  output_path = "~/.config/starship.toml";
                  output_path_dynamic = "";
                  post_hook = "theme-switch-hook.bash";
                  pre_hook = "";
                };
                tmux = {
                  compare_to = "";
                  enabled = !isServer && builtins.elem "tmux" hostFeatures;
                  index = 0;
                  input_path = "${templateDir}/tmux-colors.conf";
                  output_path = "~/.config/tmux/theme.conf";
                  output_path_dynamic = "";
                  post_hook = "tmux-hook.bash";
                  pre_hook = "";
                };
                tuios = {
                  enabled = true;
                  input_path = "${templateDir}/tuios-noctalia.json";
                  output_path = "~/.config/tuios/themes/noctalia.json";
                  post_hook = "tuios-theme-hook.bash";
                };
                "which-key" = {
                  compare_to = "";
                  enabled = true;
                  index = 0;
                  input_path = "${templateDir}/which-key-colors.json";
                  output_path = "~/.config/wlr-which-key/colors.json";
                  output_path_dynamic = "";
                  post_hook = "which-key.sh";
                  pre_hook = "";
                };
              };
            };
            wallpaper_scheme = "m3-tonal-spot";
          };
          wallpaper = {
            automation = {
              enabled = false;
              interval_seconds = 1800;
              order = "random";
              recursive = false;
            };
            default = {
              path = "${homeDir}/Pictures/Wallpapers/Wallhaven/wallhaven-jerxop.png";
            };
            directory = "${homeDir}/Pictures";
            directory_dark = "";
            directory_light = "";
            edge_smoothness = 0.30000001192092896;
            enabled = true;
            fill_color = "#111111";
            fill_mode = "stretch";
            last = {
              path = "${homeDir}/Pictures/Wallpapers/Wallhaven/wallhaven-jerxop.png";
            };
            monitors = {
              "eDP-1" = {
                path = "${homeDir}/Pictures/Wallpapers/Wallhaven/wallhaven-jerqqw.png";
              };
              "eDP-2" = {
                path = "${homeDir}/Pictures/Wallpapers/Wallhaven/wallhaven-jerxop.png";
              };
            };
            per_monitor_directories = false;
            transition = [ "fade" ];
            transition_duration = 1500.0;
            transition_on_startup = false;
          };
          weather = {
            effects = true;
            enabled = true;
            refresh_minutes = 30;
            unit = "metric";
          };
          widget = {
            Shin = {
              actions = {
                scroll_down = "exec noctalia msg volume-down 5";
                scroll_up = "exec noctalia msg volume-up 5";
              };
              anchor = true;
              capsule = true;
              capsule_fill = "secondary_container";
              capsule_opacity = 1.0;
              capsule_padding = 10.0;
              capsule_radius = 0.0;
              color = "on_secondary_container";
              font_weight = 700;
              glyph = "";
              label = "死Shin  ";
              scale = 1.05;
              type = "custom_button";
            };
            active_window = {
              icon_size = 14.0;
              max_length = 260.0;
              min_length = 80.0;
              title_scroll = "none";
              type = "active_window";
            };
            audio_visualizer = {
              type = "audio_visualizer";
              width = 100.0;
            };
            badge = {
              type = "nilsonlinux/rss-notifier:badge";
            };
            bar = {
              capsule_fill = "surface_container";
              capsule_opacity = 1.0;
              capsule_radius = 0.0;
              color = "on_surface";
              group_by_scratchpad = false;
              group_capsule = false;
              group_content = "dots";
              show_label = false;
              type = "samxu29/umbriel-scratchpad:bar";
            };
            bar_2 = {
              type = "noctalia/umbriel-companion:bar";
            };
            bar_3 = {
              group_capsule = false;
              show_label = false;
              type = "samxu29/umbriel-scratchpad:bar";
            };
            battery = {
              capsule = true;
              capsule_radius = 0;
              hide_when_full = true;
              hide_when_plugged = true;
              type = "battery";
            };
            cat = {
              audio_spectrum = true;
              input_devices = [ "/dev/input/by-id/usb-SINO_WEALTH_Gaming_KB-event-kbd" ];
              rave_mode = true;
              tappy_mode = true;
              type = "noctalia/bongocat:cat";
            };
            cat_2 = {
              cat_size = 28;
              enabled = false;
              type = "dotnetrob/cat:cat";
            };
            clock = {
              format = "{:%H:%M}\n{:%d/%m}";
              tooltip_format = "{:%A, %B %d, %Y}";
              type = "clock";
              vertical_format = "{:%H\n%M}";
            };
            "clock-12h" = {
              capsule = true;
              capsule_fill = "surface_container_high";
              capsule_opacity = 1.0;
              capsule_radius = 0.0;
              color = "on_primary_container";
              format = "{:%-I:%M %p} {:%d/%m}";
              tooltip_format = "{:%A, %B %d, %Y}";
              type = "clock";
            };
            "clock-seconds" = {
              format = "{:%H:%M:%S}";
              type = "clock";
            };
            "control-center" = {
              capsule = true;
              capsule_padding = 14.0;
              glyph = "navigation-filled";
              scale = 0.9000000000000001;
              type = "control-center";
            };
            cpu = {
              capsule = true;
              color = "on_primary_container";
              icon_color = "on_primary_container";
              scale = 1.05;
              show_value = false;
              stat = "cpu_usage";
              type = "sysmon";
            };
            custom_button_2 = {
              capsule = true;
              capsule_padding = 4.0;
              glyph = "";
              label = "死Shin";
              type = "custom_button";
            };
            custom_button_3 = {
              glyph = "";
              label = "|";
              type = "custom_button";
            };
            date = {
              format = "{:%a %d %b}";
              type = "clock";
            };
            gamermode = {
              type = "nomadcxx/gamer-mode:gamermode";
            };
            indicator = {
              type = "rxtsel/portctl:indicator";
            };
            input_volume = {
              device = "input";
              type = "volume";
            };
            keyboard_layout = {
              hide_when_single_layout = false;
              type = "keyboard_layout";
            };
            lock_keys = {
              display = "short";
              hide_when_off = false;
              show_caps_lock = true;
              show_num_lock = true;
              show_scroll_lock = false;
              type = "lock_keys";
            };
            lrc = {
              type = "shin/lrc:lrc";
            };
            lrc_2 = {
              enabled = false;
              type = "shin/lrc:lrc";
            };
            media = {
              art_size = 20.0;
              capsule_radius = 0;
              circular_album_art = true;
              max_length = 350;
              min_length = 80.0;
              rotate_album_art = true;
              title_scroll = "on_hover";
              type = "media";
            };
            network_rx = {
              stat = "net_rx";
              type = "sysmon";
            };
            network_tx = {
              stat = "net_tx";
              type = "sysmon";
            };
            output_volume = {
              device = "output";
              type = "volume";
            };
            pixel_cap_center_left = {
              capsule = false;
              interactive = false;
              fg = "tertiary_container";
              glyph = "";
              segments = "first";
              type = "shin/pixel-segments:segment";
            };
            pixel_cap_center_right = {
              capsule = false;
              interactive = false;
              fg = "tertiary_container";
              glyph = "";
              segments = "first";
              type = "shin/pixel-segments:segment";
            };
            pixel_cap_end_left = {
              capsule = false;
              interactive = false;
              fg = "surface_container_highest";
              glyph = "";
              segments = "first";
              type = "shin/pixel-segments:segment";
            };
            pixel_cap_end_right = {
              capsule = false;
              interactive = false;
              fg = "surface_container_highest";
              glyph = "";
              segments = "first";
              type = "shin/pixel-segments:segment";
            };
            pixel_cap_start_left = {
              capsule = false;
              interactive = false;
              fg = "secondary_container";
              glyph = "";
              segments = "first";
              type = "shin/pixel-segments:segment";
            };
            pixel_seam_end_clock_g1 = {
              bg = "surface_container";
              capsule = false;
              interactive = false;
              fg = "surface_container_high";
              glyph = "";
              segments = "both";
              type = "shin/pixel-segments:segment";
            };
            pixel_seam_end_g1_status = {
              bg = "surface_container";
              capsule = false;
              interactive = false;
              fg = "surface_container_highest";
              glyph = "";
              segments = "both";
              type = "shin/pixel-segments:segment";
            };
            pixel_seam_end_tray_clock = {
              bg = "surface_container_high";
              capsule = false;
              interactive = false;
              fg = "surface_container_highest";
              glyph = "";
              segments = "both";
              type = "shin/pixel-segments:segment";
            };
            pixel_seam_start_g2_bar = {
              capsule = false;
              interactive = false;
              fg = "surface_container_high";
              glyph = "";
              segments = "first";
              type = "shin/pixel-segments:segment";
            };
            pixel_seam_start_shin_g2 = {
              bg = "surface_container_high";
              capsule = false;
              interactive = false;
              fg = "secondary_container";
              glyph = "";
              segments = "both";
              type = "shin/pixel-segments:segment";
            };
            ram = {
              color = "on_primary_container";
              icon_color = "on_primary_container";
              scale = 1.05;
              show_value = false;
              stat = "ram_used";
              type = "sysmon";
            };
            recorder = {
              type = "noctalia/screen_recorder:recorder";
            };
            recorder_2 = {
              type = "noctalia/screen_recorder:recorder";
            };
            segment = {
              bg = "surface_container_high";
              capsule = false;
              fg = "on_tertiary";
              glyph = "";
              type = "shin/pixel-segments:segment";
            };
            spacer = {
              type = "spacer";
            };
            spacer_2 = {
              length = 9;
              type = "spacer";
            };
            status = {
              capsule_fill = "surface_container_highest";
              capsule_opacity = 1.0;
              capsule_radius = 0.0;
              color = "on_surface";
              type = "fel/quill:status";
            };
            temp = {
              stat = "cpu_temp";
              type = "sysmon";
            };
            todo = {
              type = "nightwatch75/todo:todo";
            };
            tray = {
              capsule = true;
              capsule_fill = "surface_container_highest";
              capsule_opacity = 1.0;
              capsule_radius = 0.0;
              color = "on_primary_container";
              drawer = true;
              hidden = [ "wayscriber" "blueman" "network" ];
              match_adjacent_spacing = true;
              type = "tray";
            };
            volume = {
              capsule = true;
              show_label = false;
              type = "volume";
            };
            widget_2 = {
              type = "thepunkoff/pomodoro:widget";
            };
            widget_3 = {
              type = "alexander/screen-toolkit:widget";
            };
            widget_5 = {
              type = "alexander/screen-toolkit:widget";
            };
            workspaces = {
              change_color_on_hover = false;
              empty_color = "outline_variant";
              focused_color = "tertiary";
              hide_when_empty = true;
              label_source = "name";
              labels_only_when_occupied = true;
              max_label_chars = 3;
              occupied_color = "on_surface_variant";
              pill_scale = 0.85;
              scale = 1.1;
              separator = " ";
              separator_color = "outline_variant";
              style = "minimal";
              type = "workspaces";
            };
          };
        };
      };

      # Symlink each template individually so the templates directory stays a
      # real directory and individual templates can be updated independently.
      xdg.configFile =
        lib.mapAttrs' (
          name: _:
          lib.nameValuePair "noctalia/templates/${name}" {
            source = templateDir + "/${name}";
          }
        ) (lib.filterAttrs (_: type: type == "regular") (builtins.readDir templateDir));

      home.activation.replaceNoctaliaTemplatesDir = lib.hm.dag.entryBefore [ "linkGeneration" ] ''
        if [ -L "${configDir}/templates" ]; then
          run rm -f "${configDir}/templates"
        fi
      '';

      # The old module linked the whole palettes directory to the Nix store.
      # customPalettes now links individual files, so drop that legacy
      # directory symlink before linkGeneration tries to traverse it.
      home.activation.removeLegacyNoctaliaPalettes = lib.hm.dag.entryBefore [ "linkGeneration" ] ''
        if [ -L "${configDir}/palettes" ]; then
          run rm -f "${configDir}/palettes"
        fi
      '';

      # One-time migration from the old writable noctalia-config.toml and
      # settings.toml overlay into the declarative config.toml. Backups stay
      # outside the config-dir *.toml merge.
      home.activation.migrateNoctaliaConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        if [ -e "${configDir}/noctalia-config.toml" ]; then
          run mv -f "${configDir}/noctalia-config.toml" "${configDir}/noctalia-config.toml.pre-hm"
        fi

        migrationMarker="${stateDir}/.hm-config-migrated"
        if [ ! -e "$migrationMarker" ]; then
          if [ -f "${stateDir}/settings.toml" ]; then
            run mv -f "${stateDir}/settings.toml" "${stateDir}/settings.toml.pre-hm"
          fi
          run mkdir -p "${stateDir}"
          run touch "$migrationMarker"
        fi
      '';
    }
  ;
}
