{ ... }:
{
  # Disk layout for nixos-anywhere on a QEMU VM. The disk is attached as
  # virtio, so it shows up as /dev/vda. GPT with a 1 MiB BIOS boot partition
  # lets GRUB install without UEFI/OVMF.
  disko.devices = {
    disk.main = {
      type = "disk";
      device = "/dev/vda";
      content = {
        type = "gpt";
        partitions = {
          bios = {
            size = "1M";
            type = "EF02";
          };
          root = {
            size = "100%";
            content = {
              type = "filesystem";
              format = "ext4";
              mountpoint = "/";
            };
          };
        };
      };
    };
  };
}
