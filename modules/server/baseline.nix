{ ... }:
{
  flake.modules.nixos.server-baseline =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      userName = config.server.baseline.userName;

      # When the nixvim feature is selected it installs the wrapped nvim (and
      # vim/vi aliases). Installing plain neovim/vim here as well makes
      # buildEnv pick whichever collides last, which left hosts with a vanilla
      # nvim and no plugins.
      nixvimEnabled = config.workstation.nixvim.enable or false;
    in
    {
      options.server.baseline = {
        userName = lib.mkOption {
          type = lib.types.str;
          description = "Primary user account name";
        };
      };

      config = {
        users.users.${userName} = {
          isNormalUser = true;
          extraGroups = [ "wheel" ];
        };

        nix.settings.experimental-features = [
          "nix-command"
          "flakes"
        ];

        nixpkgs.config.allowUnfree = true;

        networking.networkmanager.enable = true;

        nix.gc = {
          automatic = true;
          dates = "weekly";
          options = "--delete-older-than 14d";
        };

        nix.optimise = {
          automatic = true;
          dates = [ "weekly" ];
        };

        services.journald.settings.Journal = {
          SystemMaxUse = "500M";
        };

        time.timeZone = "Africa/Cairo";

        i18n.defaultLocale = "en_US.UTF-8";
        console = {
          font = "Lat2-Terminus16";
          keyMap = "us";
        };

        environment.systemPackages = with pkgs; [
          # tools/etc
          wget
          htop
          curl
          tree
          fastfetch
          ffmpeg
          whois
          parted
          usbutils
          smartmontools
          pciutils
          file
          dig
          compose2nix
          jq
          eza
          python3
          zoxide
        ] ++ lib.optionals (!nixvimEnabled) [ neovim vim ];

        services = {
          tailscale.enable = true;
          qemuGuest.enable = true;
        };

        system.stateVersion = "25.05";
      };
    };
}
