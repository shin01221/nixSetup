{ pkgs, homeDir, userName, ... }:
let
  greeterWallpaper = "${../../../config/noctalia-greeter/wallpaper.png}";
in
{
  hardware.cpu.amd.updateMicrocode = true;

  workstation = {
    nvidia.prime = {
      amdgpuBusId = "PCI:5:0:0";
      nvidiaBusId = "PCI:1:0:0";
    };
    network.torProxy.enable = true;
  };

  # Legion 5 15ARH05 (BOE 0x08E8 / NV156FHM-NX1 panel): the panel advertises
  # AUX backlight support (spurious DPCD OLED bit) but is physically wired for
  # PWM, so force PWM (amdgpu.backlight=0, set in modules/hardware/nvidia.nix).
  # Kernel 7.3 also gates the PWM ABM path on panel_type, so the bogus OLED
  # detection makes it drop every backlight update and the panel stays at max.
  # DC_DISABLE_CUSTOM_BRIGHTNESS_CURVE (0x40000) keeps the mapping linear.
  boot.kernelParams = [
    "amdgpu.dcdebugmask=0x40000"
  ];

  # amdgpu_bl* (currently amdgpu_bl1) must be writable by the video group.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="backlight", KERNEL=="amdgpu_bl*", RUN+="${pkgs.coreutils}/bin/chgrp video /sys/class/backlight/%k/brightness"
    ACTION=="add", SUBSYSTEM=="backlight", KERNEL=="amdgpu_bl*", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys/class/backlight/%k/brightness"
  '';

  # The greeter compositor sees the internal panel as eDP-2 (the desktop
  # session sees it as eDP-1), so pin it by its EDID identity instead. Without
  # this, the greeter auto-scales the ~141 DPI panel to 1.5 while the desktop
  # runs at 1.0, which makes the login screen look zoomed. The connector is a
  # fallback in case the EDID identity changes. The semicolon is required:
  # without it the compositor splits the value on whitespace and reads the
  # identity as just "BOE".
  services.displayManager.noctalia-greeter.settings.output.scales = "BOE 0x08E8:1;eDP-2:1";

  # Noctalia syncs a wallpaper per output into sync.toml, and the greeter
  # prefers those per-output entries over the global appearance.wallpaper. So
  # the fixed login wallpaper has to be declared per connector too, otherwise
  # every wallpaper change on the desktop overwrites the login screen. The
  # greeter sees the internal panel as eDP-2; eDP-1 is listed because the
  # synced map also carries the desktop session's connector name.
  services.displayManager.noctalia-greeter.settings.appearance.wallpapers = {
    eDP-1 = {
      path = greeterWallpaper;
      fill_mode = "crop";
    };
    eDP-2 = {
      path = greeterWallpaper;
      fill_mode = "crop";
    };
  };

  age.identityPaths = [ "${homeDir}/.ssh/agenix_shin" ];

  age.secrets."router-password.age" = {
    file = ../../../secrets/router-password.age;
    owner = userName;
    group = "users";
    mode = "0400";
  };

  age.secrets."git.age" = {
    file = ../../../secrets/git.age;
    path = "${homeDir}/.ssh/git";
    owner = userName;
    group = "users";
    mode = "0400";
  };

  systemd.services.micmute-led-off = {
    description = "Turn off micmute LED at boot";
    wantedBy = [ "multi-user.target" ];
    after = [ "sysinit.target" ];

    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.bash}/bin/bash -c 'echo 0 > /sys/class/leds/platform::micmute/brightness || true'";
    };
  };
}
