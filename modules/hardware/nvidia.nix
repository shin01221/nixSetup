{ ... }:
{
  flake.modules.nixos.nvidia =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      # Driver must come from the same kernel package set as boot.kernelPackages
      # (currently the 6.18 LTS, see modules/system/baseline.nix). Kernel and
      # driver must share a store hash or the module fails to load with a
      # vermagic mismatch.
      nvidiaDriverChannel = pkgs.unstable.linuxPackages.nvidiaPackages.latest;
    in
    {
      options.workstation.nvidia = {
        prime = {
          amdgpuBusId = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "AMD iGPU PCI Bus ID (e.g. \"PCI:6:0:0\"). Find with `lspci | grep VGA`.";
          };
          nvidiaBusId = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "NVIDIA dGPU PCI Bus ID (e.g. \"PCI:1:0:0\"). Find with `lspci | grep VGA`.";
          };
        };
      };

      config = {
        services.xserver.videoDrivers = [
          "amdgpu"
          "nvidia"
        ];

        boot.kernelParams = [
          "nvidia-drm.modeset=1"
          "nvidia_drm.fbdev=1"
          "amdgpu.backlight=0"
        ];

        hardware = {
          nvidia = {
            # The proprietary module shares one RM stack across ACPI notify
            # handlers. Since Linux 6.8 those handlers can run in parallel, so a
            # charger/power event can corrupt the stack and oops in
            # rm_acpi_notify (NVIDIA/open-gpu-kernel-modules#1627). The open
            # module does not use alternate RM stacks and is not affected.
            #
            # Still unfixed as of 620.85.02 (2026-12-04): the fix exists only as
            # unmerged PR #1627, and no released proprietary driver has it. This
            # is a driver race, not a kernel-version problem. See "Known issues"
            # in README.md before switching back to the proprietary module.
            open = true;
            nvidiaSettings = false;
            powerManagement.enable = true;
            modesetting.enable = true;
            package = nvidiaDriverChannel;
            prime =
              if
                config.workstation.nvidia.prime.amdgpuBusId != null
                && config.workstation.nvidia.prime.nvidiaBusId != null
              then
                {
                  amdgpuBusId = config.workstation.nvidia.prime.amdgpuBusId;
                  nvidiaBusId = config.workstation.nvidia.prime.nvidiaBusId;
                  offload.enable = true;
                }
              else
                { };
          };
          graphics = {
            enable = true;
            enable32Bit = true;
            extraPackages = with pkgs; [
              libva-vdpau-driver
              libvdpau-va-gl
            ];
          };
        };

        nixpkgs.config.nvidia.acceptLicense = true;

        services.udev.extraRules = ''
          ACTION=="add", SUBSYSTEM=="backlight", KERNEL=="amdgpu_bl0", RUN+="${pkgs.coreutils}/bin/chgrp video /sys/class/backlight/amdgpu_bl0/brightness"
          ACTION=="add", SUBSYSTEM=="backlight", KERNEL=="amdgpu_bl0", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys/class/backlight/amdgpu_bl0/brightness"
        '';
      };
    };
}
