{ ... }:
{
  flake.modules.nixos.umbriel =
    {
      lib,
      pkgs,
      inputs,
      ...
    }:
    let
      umbriel = inputs.umbriel.packages.${pkgs.stdenv.hostPlatform.system}.default;
      umbrielPortal =
        inputs.umbriel.packages.${pkgs.stdenv.hostPlatform.system}.xdg-desktop-portal-umbriel;
    in
    {
      hardware.graphics.enable = lib.mkDefault true;

      # The compositor is installed through Home Manager. These register the
      # display-manager session, user units, and portal integration.
      services.displayManager.sessionPackages = [ umbriel ];
      systemd.packages = [ umbriel ];

      # umbriel.service is the graphical session. If its unit changes (e.g. an
      # input update moves the package path), switch-to-configuration restarts
      # it, which ends the session and logs the user out. NixOS has no
      # `restartIfChanged` option for user services, so add the directive the
      # switch tool reads as a drop-in.
      systemd.user.services.umbriel = {
        # Defining the unit here makes NixOS append `systemd.defaultPath`
        # (coreutils/findutils/grep/sed/systemd) to the unit's PATH. That
        # overrides the login-session PATH start-umbriel imports, so every
        # `spawn` in config.toml fails with "command not found" (no noctalia,
        # no terminal, no keybind actions) and the session looks frozen.
        # Inherit the session PATH instead.
        enableDefaultPath = false;

        serviceConfig."X-RestartIfChanged" = "false";
      };

      xdg.portal = {
        enable = lib.mkDefault true;
        extraPortals = [
          pkgs.xdg-desktop-portal-gtk
          umbrielPortal
        ];
        config = {
          common.default = "gtk";
          umbriel = {
            default = [
              "umbriel"
              "gtk"
            ];
            # Matching desktop-specific config takes precedence over the
            # generic portals.conf generated from config.common.
            "org.freedesktop.impl.portal.FileChooser" = [
              "luciole"
              "gtk"
            ];
          };
        };
      };

      qt = {
        enable = true;
      };

      security.polkit.enable = true;

      security.polkit.extraConfig = ''
        polkit.addRule(function(action, subject) {
          if (action.id == "net.reactivated.fprint.device.enroll" &&
              subject.isInGroup("wheel")) {
            return polkit.Result.YES;
          }
        });
      '';

      # Noctalia Shell's built-in polkit agent (noctalia.toml polkit_agent = true)
      # handles authorization. Installing polkit_gnome would ship an XDG autostart
      # entry that races with it, so the GNOME agent is intentionally not enabled.

      environment.systemPackages = with pkgs; [
        inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default
        papirus-icon-theme
        gpu-screen-recorder
        wl-clipboard
        mpvpaper
      ];
    };
}
