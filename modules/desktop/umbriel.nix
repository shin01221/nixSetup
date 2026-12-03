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

      xdg.portal = {
        enable = lib.mkDefault true;
        extraPortals = [
          pkgs.xdg-desktop-portal-gtk
          umbrielPortal
        ];
        config = {
          common.default = "gtk";
          umbriel.default = [
            "umbriel"
            "gtk"
          ];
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

      systemd.user.services.polkit-gnome-authentication-agent-1 = {
        description = "polkit-gnome-authentication-agent-1";
        wantedBy = [ "graphical-session.target" ];
        wants = [ "graphical-session.target" ];
        after = [ "graphical-session.target" ];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
          Restart = "on-failure";
          RestartSec = 1;
          TimeoutStopSec = 10;
        };
      };

      environment.systemPackages = with pkgs; [
        inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default
        papirus-icon-theme
        gpu-screen-recorder
        wl-clipboard
        libsForQt5.qt5ct
        qt6Packages.qt6ct
        mpvpaper
        polkit_gnome
      ];
    };
}
