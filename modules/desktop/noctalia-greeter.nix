{ ... }:
{
  flake.modules.nixos.noctalia-greeter =
    {
      config,
      pkgs,
      ...
    }:
    let
      userName =
        if config.workstation ? baseline && config.workstation.baseline ? userName then
          config.workstation.baseline.userName
        else
          "shin";
      greeterWallpaper = "${../../config/noctalia-greeter/wallpaper.png}";
    in
    {
      # Noctalia Greeter is a greetd greeter, so it lives at the system level.
      # Home Manager only owns the Noctalia Shell side that syncs appearance.
      services.displayManager.noctalia-greeter = {
        enable = true;

        cursorTheme = {
          package = pkgs.bibata-cursors;
          name = "Bibata-Modern-Classic";
        };

        # Allow the desktop user to sync Noctalia's palette and other
        # appearance values without a Polkit prompt. The fixed wallpaper below
        # still wins over anything Sync writes. Remove this to require
        # authentication.
        passwordlessSyncUsers = [ userName ];

        settings = {
          cursor.size = 24;

          keyboard = {
            layout = "us,ara";
            options = "caps:super";
          };

          session.default = "Umbriel";
          user.default = userName;

          # The greeter compositor sees the internal panel as eDP-2 (the desktop
          # session sees it as eDP-1), so pin it by its EDID identity instead.
          # Without this, the greeter auto-scales the ~141 DPI panel to 1.5
          # while the desktop runs at 1.0, which makes the login screen look
          # zoomed. The connector is a fallback in case the EDID identity
          # changes. The semicolon is required: without it the compositor
          # splits the value on whitespace and reads the identity as just
          # "BOE".
          output.scales = "BOE 0x08E8:1;eDP-2:1";

          # Hide the Noctalia brand logo on the login screen.
          appearance.hide_logo = true;

          # Hide the power controls entirely. Upstream has no option to drop
          # only the "reboot to UEFI firmware setup" button (it is created
          # whenever /sys/firmware/efi exists), so this removes shutdown and
          # restart along with it.
          appearance.power_buttons_position = "hidden";

          # Fixed login wallpaper (global fallback). Noctalia also syncs a
          # per-output wallpaper, which wins over this one for every output it
          # knows, so declare the per-connector entries as well. The greeter
          # sees the internal panel as eDP-2; eDP-1 is listed because the
          # synced map also carries the desktop session's connector name.
          appearance.wallpaper = {
            path = greeterWallpaper;
            fill_mode = "crop";
          };
          appearance.wallpapers = {
            eDP-1 = {
              path = greeterWallpaper;
              fill_mode = "crop";
            };
            eDP-2 = {
              path = greeterWallpaper;
              fill_mode = "crop";
            };
          };
        };
      };

      # The greeter draws the avatar from AccountsService. Its default
      # IconFile is ~/.face, which the greeter user cannot read because home
      # directories are 0700. Push the same image Noctalia uses into
      # AccountsService as the user themselves: the daemon copies it to
      # /var/lib/AccountsService/icons/<user>, which the greeter can read.
      # change-own-user-data is allowed without authentication, so no Polkit
      # prompt is involved. AccountsService rejects icons over 1 MiB, hence
      # the small repo copy.
      systemd.services.noctalia-greeter-avatar = {
        description = "Set the AccountsService avatar used by the greeter";
        wantedBy = [ "graphical.target" ];
        before = [ "greetd.service" ];
        after = [ "accounts-daemon.service" ];
        requires = [ "accounts-daemon.service" ];
        serviceConfig = {
          Type = "oneshot";
          User = userName;
          RemainAfterExit = true;
        };
        script = ''
          busctl="${config.systemd.package}/bin/busctl"
          userPath="$("$busctl" --system call \
            org.freedesktop.Accounts /org/freedesktop/Accounts \
            org.freedesktop.Accounts FindUserByName s "${userName}" \
            | "${pkgs.coreutils}/bin/cut" -d'"' -f2)"
          "$busctl" --system call org.freedesktop.Accounts "$userPath" \
            org.freedesktop.Accounts.User SetIconFile s \
            "${../../config/noctalia-greeter/avatar.png}"
        '';
      };
    };
}
