{ pkgs, homeDir, userName, ... }:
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
