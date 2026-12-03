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

          # Hide the Noctalia brand logo on the login screen.
          appearance.hide_logo = true;

          # Hide the power controls entirely. Upstream has no option to drop
          # only the "reboot to UEFI firmware setup" button (it is created
          # whenever /sys/firmware/efi exists), so this removes shutdown and
          # restart along with it.
          appearance.power_buttons_position = "hidden";

          # Fixed login wallpaper (global fallback). Noctalia also syncs a
          # per-output wallpaper, which wins over this one for every output it
          # knows, so devices declare the per-connector entries as well.
          appearance.wallpaper = {
            path = "${../../config/noctalia-greeter/wallpaper.png}";
            fill_mode = "crop";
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
