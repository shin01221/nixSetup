# node2 — QEMU server

A minimal NixOS server installed into a QEMU image with
[nixos-anywhere](https://github.com/nix-community/nixos-anywhere). The disk is
60 GiB; run QEMU with 3 GiB of RAM.

## Features

- `server-baseline` — user, flakes, NetworkManager, qemu-guest, Tailscale,
  weekly GC. No zsh, no agenix.
- `ssh` — OpenSSH, key-only login for `node2`.
- `cli-tools` — ripgrep, fd, bat, fzf, btop, zoxide, yq, unzip, tmux, tuios,
  plus Nix learning tools: git, gh, direnv, nixfmt, nix-output-monitor,
  nix-tree, nvd, man-pages.
- `nixvim` — the repository's Neovim config (nixd, statix, deadnix, nixfmt).
- Home Manager: `fish` and `tuios`.

The disk layout is `disko.nix`: GPT, 1 MiB BIOS boot partition, ext4 root on
`/dev/vda`, GRUB. Login only works with the public key in `host.nix`.

## 1. Validate the config

```bash
cd /home/shin/nixos
nixos-rebuild build --flake .#node2
nix build .#homeConfigurations.node2.activationPackage
```

Optionally run nixos-anywhere's disk test in a throwaway VM (no target needed):

```bash
nix run github:nix-community/nixos-anywhere -- --flake .#node2 --vm-test
```

## 2. Create the disk and build the installer

The 60 GiB disk is already at `/Media/Vms/node2.qcow2`. Recreate it only if you
intend to wipe the install:

```bash
qemu-img create -f qcow2 /Media/Vms/node2.qcow2 60G
```

Build a minimal installer ISO with the client SSH key baked in, so the
installer is key-only and needs no console password:

```bash
nix build --impure --no-link --print-out-paths \
  --expr '(import ./devices/server/node2/installer-iso.nix).config.system.build.isoImage'
# -> /nix/store/...-x86_64-linux.iso
# The actual image is one level down: <output>/iso/nixos-minimal-*.iso
ISO=$(echo /nix/store/*-x86_64-linux.iso/iso/nixos-minimal-*.iso)
```

## 3. Boot the installer VM

3 GiB RAM, two vCPUs, the 60 GiB disk as virtio, and SSH forwarded to host port
2222:

```bash
qemu-system-x86_64 -enable-kvm -m 3G -smp 2 -boot order=d \
  -drive file=/Media/Vms/node2.qcow2,if=virtio,format=qcow2 \
  -cdrom "$ISO" \
  -nic user,model=virtio-net-pci,hostfwd=tcp::2222-:22 \
  -nographic
```

`-boot order=d` is required once the disk has a bootloader, otherwise SeaBIOS
boots the disk instead of the ISO. No console login is needed; SSH as root with
the key above.

## 4. Install with nixos-anywhere

```bash
nix run github:nix-community/nixos-anywhere -- \
  -i ~/.ssh/id_ed25519 \
  --ssh-option IdentitiesOnly=yes \
  --flake .#node2 \
  --target-host root@127.0.0.1 \
  --ssh-port 2222
```

`IdentitiesOnly=yes` stops the SSH agent from offering unrelated keys and
hitting `Too many authentication failures`. nixos-anywhere runs disko against
`/dev/vda`, installs the closure, and reboots the VM. Shut QEMU down after it
finishes (`Ctrl-a x` in the console).

## 5. Boot the installed server

The same VM without the installer ISO:

```bash
qemu-system-x86_64 -enable-kvm -m 3G -smp 2 -boot order=c \
  -drive file=/Media/Vms/node2.qcow2,if=virtio,format=qcow2 \
  -nic user,model=virtio-net-pci,hostfwd=tcp::2222-:22 \
  -nographic
```

Then connect:

```bash
ssh -p 2222 node2@127.0.0.1
```

The login shell is bash; `fish` is enabled for the user through Home Manager, so
start it with `fish` (or set it as the login shell later).

## 6. Apply Home Manager

`nixos-anywhere` installs the NixOS system only; standalone Home Manager has to
be activated separately. node2 is a `trusted-user`, so the normal flow is to
copy the flake source and run `home-manager` on the VM. Only `config/fish` and
`config/tuios` end up in the Home Manager closure, but the flake still needs the
rest of the repo to evaluate.

```bash
tar -czf - --exclude=./.git --exclude=./secrets --exclude=./.opencode --exclude=./terra . |
  ssh -p 2222 node2@127.0.0.1 \
    'rm -rf ~/nixos && mkdir -p ~/nixos && tar -xzf - -C ~/nixos'

# First time only: home-manager is not on PATH until a generation is active.
ssh -p 2222 node2@127.0.0.1 \
  'nix run github:nix-community/home-manager/release-26.11 -- \
     switch --flake ~/nixos#node2 -b backup'

# Afterwards:
ssh -p 2222 node2@127.0.0.1 'home-manager switch --flake ~/nixos#node2'
```

The activation path needs `curl`, `git`, and `tar` for fisher; `home/fish.nix`
adds them to the activation `PATH`.

## Login and console access

Both `root` and `node2` have **no password** (`passwd -S` shows `L`, locked) and
SSH uses keys only, so there is nothing to type at a password prompt.

- SSH: `ssh node2` from the host (see `~/.ssh/config`: `192.168.122.50`, user
  `node2`, `~/.ssh/id_ed25519`).
- `sudo` is passwordless (`security.sudo.extraRules`), so `sudo -i` gives root.
- The login shell is **fish** (`users.users.node2.shell`) with NixOS
  `programs.fish.enable`, plus the Home Manager `fish` config from
  `home/fish.nix`.
- Text console / virt-manager VNC: `services.getty.autologinUser = "node2"`
  logs in automatically on tty1 and ttyS0, so the console opens at a shell.
  To pick a password instead, drop the autologin line and set
  `users.users.node2.initialPassword`.

## Learning Nix on node2

- Flakes are enabled system-wide: `server-baseline` sets
  `nix.settings.experimental-features = [ "nix-command" "flakes" ]`. Check with
  `nix config show experimental-features`.
- `node2` is a `trusted-user`, so `nix copy`, remote builders, and
  `nixos-rebuild --target-host` work without sudo.
- `sudo` is passwordless for `node2` (`security.sudo.extraRules`), so
  `sudo nixos-rebuild switch --flake ~/nixos#node2` works on the VM.
- `home-manager` is installed by `homeModules.common`; once Home Manager has
  been activated, run `home-manager switch --flake ~/nixos#node2`.
- Handy binaries: `nixfmt` (format), `nom` (`nix build | nom`), `nix-tree`,
  `nvd` (diff generations), `direnv`, `gh`.
- nvim is the **nixvim** wrapper, not vanilla neovim: `nvim`/`vim` resolve to
  the wrapper with `nixd`, `statix`, `deadnix`, and `nixfmt` wired up. Selected
  groups/plugins come from `modules/dev/_nixvim`; the `server` preset enables
  `minimal`. `server-baseline` no longer installs plain `neovim`/`vim` when
  `workstation.nixvim.enable` is on, since that shadowed the wrapper.
- `nixd` gets `pkgs.` completion from the host's nixpkgs (`nixpkgs.expr`).
  Option completion (`services.`, `workstation.*`, Home Manager `programs.*`)
  needs nixd to evaluate the whole options tree (~1 GiB+), which does not fit in
  the VM's 3 GiB with no swap, so the `minimal` preset leaves it out. It is
  enabled on the laptop.

## Notes

- `host.nix` puts `virtio_pci`, `virtio_blk`, `virtio_net`, and `virtio_scsi` in
  `boot.initrd.availableKernelModules`. Without them stage 1 cannot see
  `/dev/vda` and hangs waiting for the root filesystem (visible only on the VGA
  console when using `-nographic`).
- GRUB's menu is drawn on VGA, so with `-nographic` the serial console shows
  `Welcome to GRUB!` and then nothing until the kernel starts. `host.nix` adds
  `console=ttyS0,115200`, so kernel and boot messages do appear on serial.
- `#!/usr/bin/env` style scripts in `config/` are not used here; the host only
  imports `default.nix`, `disko.nix`, and `host.nix`.
- To rebuild after installation, from the host:
  `nixos-rebuild switch --flake .#node2 --target-host node2@<vm-ip>`.
- Tailscale comes from `server-baseline` and stays logged out until you run
  `tailscale up`.
