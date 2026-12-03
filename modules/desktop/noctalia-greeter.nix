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
    };
}
