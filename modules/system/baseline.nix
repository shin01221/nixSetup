{ ... }:
{
  flake.modules.nixos.baseline =
    # Baseline packages live in modules/packages/*.nix and are selected as separate features.
    {
      config,
      lib,
      pkgs,
      inputs,
      hostFeatures,
      ...
    }:
    let
      userName = config.workstation.baseline.userName;
      fonts = import ../../lib/fonts.nix { inherit pkgs; };
      hasFeature = name: builtins.elem name hostFeatures;
      usesKopuz = hasFeature "audio";
      usesNoctalia = builtins.any hasFeature [ "umbriel" "niri" "hypr" "luciole" ];
    in
    {
      options.workstation.baseline = {
        userName = lib.mkOption {
          type = lib.types.str;
          default = "shin";
          description = "Primary user account name";
        };
      };

      config = {
        nix.settings = {
          experimental-features = [
            "nix-command"
            "flakes"
          ];
          auto-optimise-store = true;
          # zapfast's cargoLock fetches its git deps with builtins.fetchGit
          # at eval time; with the default 1h TTL every expiry risks a
          # 135s-per-repo stall when GitHub's git endpoint blackholes.
          # Cached refs are fine for 30 days.
          tarball-ttl = 2592000;
          connect-timeout = 10;
          extra-substituters =
            lib.optionals usesKopuz [ "https://kopuz.cachix.org" ]
            ++ lib.optionals usesNoctalia [ "https://noctalia.cachix.org" ];
          extra-trusted-public-keys =
            lib.optionals usesKopuz [
              "kopuz.cachix.org-1:J2X3AnAYhKTJW5S3aCLoA1ckonQXVNZMQvhZA0YAufw="
            ]
            ++ lib.optionals usesNoctalia [
              "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
            ];
          # REMOVED niri.cachix.org — we don't trust it
        };

        nixpkgs.config.allowUnfree = true;
        nixpkgs.config.permittedInsecurePackages = [
          "electron-39.8.10"
        ];

        boot = {
          tmp.cleanOnBoot = true;

          kernel.sysctl."vm.swappiness" = 100;

          kernelParams = [ "preempt=full" ];

          loader = {
            systemd-boot.enable = true;
            systemd-boot.consoleMode = "auto";
            efi.canTouchEfiVariables = true;
            efi.efiSysMountPoint = "/boot";
            timeout = 10;
          };
          # kernel + nvidia must come from the same nixpkgs to avoid a vermagic
          # mismatch (see hardware/nvidia.nix). Stay on the 6.18 LTS instead of
          # linuxPackages_latest: 7.3 regressed PWM backlight on the Legion 5
          # panel by gating the ABM path on its misdetected OLED panel type.
          # TODO: drop this pin (and the matching driver in hardware/nvidia.nix)
          # once a newer kernel fixes the ABM panel-type gate; 7.4-rc5 is still
          # affected. See "Known issues" in README.md and
          # https://gitlab.freedesktop.org/drm/amd/-/issues/6111.
          kernelPackages = pkgs.unstable.linuxPackages;
          kernelModules = [ "uvcvideo" ];
        };

        hardware.enableAllFirmware = true;

        networking.networkmanager.enable = true;

        nix.gc = {
          automatic = true;
          dates = "weekly";
          options = "--delete-older-than 7d";
        };

        nix.optimise = {
          automatic = true;
          dates = [ "weekly" ];
        };

        time.timeZone = "Africa/Cairo";

        i18n.defaultLocale = "en_US.UTF-8";
        console = {
          font = "Lat2-Terminus16";
          keyMap = "us";
        };

        users.users.${userName} = {
          isNormalUser = true;
          shell = pkgs.fish;
          extraGroups = [
            "wheel"
            "networkmanager"
            "input"
            "sound"
            "video"
            "render"
            "audio"
            "libvirtd"
            # "borg"
          ];
        };

        hardware.bluetooth = {
          enable = true;
          powerOnBoot = true;
          settings = {
            General = {
              Experimental = true;
              FastConnectable = false;
            };
            Policy = {
              AutoEnable = true;
            };
          };
        };

        fonts = {
          enableDefaultPackages = true;
          # Install whatever lib/fonts.nix names, including fonts not already on
          # the system.
          packages = fonts.packages;
          fontconfig = {
            enable = true;
            defaultFonts = {
              sansSerif = [
                fonts.sans.family
                fonts.arabic.family
                "Noto Sans"
              ];
              serif = [
                fonts.serif.family
                "Noto Naskh Arabic"
              ];
              monospace = [ fonts.mono.family ];
            };
          };
          fontDir.enable = true;
        };

        programs.dconf.enable = true;

        programs.fish.enable = true;

        services = {
          tailscale.enable = false;
          # pcscd.enable = true; # yubikey dep
          libinput.enable = true;
          upower.enable = true;
          # power-profiles-daemon.enable = true;
        };

        xdg.portal.extraPortals = [ pkgs.xdg-desktop-portal-gtk ];

        system.stateVersion = "25.05";
      };
    };
}
