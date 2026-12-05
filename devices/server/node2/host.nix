{ pkgs, ... }:
{
  server.baseline.userName = "node2";

  # The disko GPT layout has an EF02 partition, so it registers
  # boot.loader.grub.devices = [ "/dev/vda" ] itself. Setting
  # boot.loader.grub.device here too would add the same device twice and trip
  # the "duplicated devices in mirroredBoots" assertion.

  # The disk is virtio-blk. Without these the stage-1 initrd cannot see
  # /dev/vda and hangs waiting for the root filesystem.
  boot.initrd.availableKernelModules = [
    "virtio_pci"
    "virtio_blk"
    "virtio_net"
    "virtio_scsi"
    "virtio_console"
  ];

  # Also show boot output on the serial console used by `qemu -nographic`.
  boot.kernelParams = [ "console=ttyS0,115200" ];

  # Public key only; the private half stays on the client.
  users.users.node2.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAnU8Xy/qbxa4cDYxcxoTx2zsz4gBJBi6sXcfpcDnRbe shin@shin"
  ];

  # fish as the login shell for SSH sessions and the console. Home Manager's
  # programs.fish provides the config; this makes fish the passwd shell too.
  # The NixOS-side enable is required so /etc/fish adds the Nix paths to PATH.
  programs.fish.enable = true;
  users.users.node2.shell = pkgs.fish;

  # Log straight into the admin user on the text consoles (tty1 is what the
  # libvirt/VNC "graphical" console shows). Both accounts are password-less and
  # SSH is key-only, so without this the console has no way to log in at all.
  # Set an initialPassword instead if you would rather type one.
  services.getty.autologinUser = "node2";

  # Passwordless sudo for the admin user. Login itself stays key-only; the
  # account has no password, so wheel alone would make sudo unusable.
  security.sudo.extraRules = [
    {
      users = [ "node2" ];
      commands = [
        {
          command = "ALL";
          options = [ "NOPASSWD" ];
        }
      ];
    }
  ];

  # Let node2 push/build unsigned store paths (nix copy, remote builders,
  # nixos-rebuild --target-host) instead of only root. The default list
  # already contains root.
  nix.settings.trusted-users = [ "node2" ];

  # networking.firewall already defaults to enabled in this nixpkgs, and the
  # ssh feature opens port 22. The workstation `network` feature would add a
  # GTK applet and the optional Tor/Privoxy proxy, which a headless VM does
  # not need. Kept explicit so the intent is visible.
  networking.firewall.enable = true;

  system.stateVersion = "25.05";
}
