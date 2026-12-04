# NixOS configuration

Personal NixOS configuration for two hosts:

- `shin` — laptop/workstation, nixpkgs-stable with an `unstable` overlay.
- `node1` — server, nixpkgs-stable with disko and agenix.

The flake attribute is the host key (`.#shin`, `.#node1`). This is not always the
same as `networking.hostName`; for example, `shin` sets `hostName = "nixos"`.

## Repo structure

- `flake.nix` — flake-parts entry point. It imports
  `flake-parts.flakeModules.modules`,
  `home-managerS.flakeModules.home-manager`, and uses `import-tree` over
  `./modules`, `./home`, and `./devices`.
- `modules/<domain>/<name>.nix` — NixOS features, defined as
  `flake.modules.nixos.<name>`.
- `home/<name>.nix` — Home Manager features, defined as
  `flake.modules.homeManager.<name>`.
- `devices/<type>/<host>/default.nix` — host entry point. It defines separate
  `nixosFeatures` and `homeFeatures` lists and passes them to `mkHost` and
  `mkHome`.
- `devices/<type>/<host>/host.nix` — host-specific plain NixOS module.
- `config/` — raw dotfiles deployed by Home Manager.
- Files and directories prefixed with `_` are ignored by `import-tree` and are
  implementation details.

## How the host builders work

`modules/flake/_mk-host.nix` builds `flake.nixosConfigurations.<host>`, and
`modules/flake/_mk-home.nix` builds `flake.homeConfigurations.<host>`. A host
defines separate lists and passes the union as `hostFeatures`:

```nix
let
  mkHost = import ../../../modules/flake/_mk-host.nix { inherit inputs; };
  mkHome = import ../../../modules/flake/_mk-home.nix { inherit inputs; };

  nixosFeatures = [ "baseline" "tools" "dev" "nixvim" ];
  homeFeatures = [ "fish" "tmux" ];
  hostFeatures = nixosFeatures ++ homeFeatures;
in
{
  flake.nixosConfigurations.shin = mkHost {
    hostName = "nixos";
    userName = "shin";
    withUnstable = true;
    nixosModules = config.flake.modules.nixos;
    inherit nixosFeatures hostFeatures;
    extraModules = [ ./hardware-configuration.nix ./host.nix ];
  };

  flake.homeConfigurations.shin = mkHome {
    hostName = "nixos";
    userName = "shin";
    withUnstable = true;
    homeModules = config.flake.modules.homeManager;
    inherit homeFeatures hostFeatures;
  };
}
```

`mkHost` selects only `nixosFeatures`; `mkHome` selects only `homeFeatures`.
A name that exists in both attrsets is not enabled twice by accident. Add a
name to both lists only when both halves should apply. `hostFeatures` is the
union used for conditional checks, such as a Home Manager module checking for a
NixOS-only feature.

`mkHost` calls `inputs.nixpkgs-stable.lib.nixosSystem` with the selected NixOS
modules plus `extraModules`. `mkHome` calls
`inputs.home-managerS.lib.homeManagerConfiguration` with a stable `pkgs` (plus
the `unstable` overlay when `withUnstable = true`), always imports
`homeModules.common`, and adds the selected Home Manager features plus
`extraModules`.

Both builders pass `inputs`, `userName`, `homeDir`, `hostName`, `self`,
`hostFeatures`, and `isServer` to their modules. `isServer` is true when
`"server-baseline"` is in `hostFeatures`.

Home Manager is standalone: apply NixOS with `nh os switch .#shin` and Home
Manager with `nh home switch . -c shin`.

## Adding a new module and feature

### NixOS module

Create `modules/<domain>/<name>.nix`:

```nix
{ ... }:
{
  flake.modules.nixos.example =
    { pkgs, ... }:
    {
      environment.systemPackages = [ pkgs.hello ];
    };
}
```

Then add `"example"` to `nixosFeatures` in
`devices/<type>/<host>/default.nix`:

```nix
nixosFeatures = [
  "baseline"
  "example"
];
```

### Home Manager module

Create `home/<name>.nix`:

```nix
{ ... }:
{
  flake.modules.homeManager.example =
    { pkgs, ... }:
    {
      home.packages = [ pkgs.hello ];
    };
}
```

Add the name to `homeFeatures` in the host's `default.nix`. If a NixOS module and
a Home Manager module share the name `example`, add it to both lists when both
halves should apply.

Home Manager is standalone and cannot read NixOS config. Modules receive
`hostFeatures`, `isServer`, `userName`, `homeDir`, `hostName`, `inputs`, and
`self`; use those instead. Host-only Home Manager modules can be passed through
`extraModules` in the `mkHome` call.

## Nixvim and server hosts

Nixvim is wrapped by `modules/dev/nixvim.nix`, which imports
`modules/dev/_nixvim` and sets `workstation.nixvim.enable = true` when the
`"nixvim"` feature is selected.

The useful options are:

- `workstation.nixvim.groups` — enable or disable whole plugin groups.
- `workstation.nixvim.plugins` — per-plugin overrides.
- `workstation.nixvim.lspServers` — per-LSP overrides.
- `workstation.nixvim.server` — use the server preset.
- `workstation.nixvim.minimal` — strip heavy UI, most LSPs, and non-essential
  plugins.
- `workstation.nixvim.servers.ansiblels` — enable the Ansible LSP.

On a host with `"server-baseline"` in `hostFeatures`:

- `isServer` is `true`.
- `workstation.nixvim.server` defaults to `isServer`.
- `workstation.nixvim.minimal` defaults to `server`.

So a server host gets the minimal nvim configuration automatically. To force the
minimal preset on a non-server host, set `workstation.nixvim.server = true;` or
`workstation.nixvim.minimal = true;`.

## Example server host

Create `devices/server/example/default.nix`:

```nix
{ inputs, config, ... }:
let
  mkHost = import ../../../modules/flake/_mk-host.nix { inherit inputs; };
  mkHome = import ../../../modules/flake/_mk-home.nix { inherit inputs; };

  nixosFeatures = [
    "server-baseline"
    "nixvim"
  ];

  homeFeatures = [
    "tmux"
    "fish"
  ];

  hostFeatures = nixosFeatures ++ homeFeatures;
in
{
  flake.nixosConfigurations.example = mkHost {
    hostName = "example";
    userName = "example";
    nixosModules = config.flake.modules.nixos;
    inherit nixosFeatures hostFeatures;
    extraModules = [
      ./hardware-configuration.nix
      ./host.nix
    ];
  };

  flake.homeConfigurations.example = mkHome {
    hostName = "example";
    userName = "example";
    homeModules = config.flake.modules.homeManager;
    inherit homeFeatures hostFeatures;
  };
}
```

Create `devices/server/example/host.nix`:

```nix
{ ... }:
{
  server.baseline.userName = "example";

  # Minimal nvim is automatic because "server-baseline" is selected.
  # Optional extras:
  workstation.nixvim.servers.ansiblels = true;

  system.stateVersion = "25.05";
}
```

## Commands

```bash
# Evaluate the flake
nix flake check

# Build a host without activating it
nixos-rebuild build --flake .#shin
nixos-rebuild build --flake .#node1

# Apply NixOS — these need root
nh os switch .#shin
nh os switch .#node1

# Build Home Manager without activating
nix build .#homeConfigurations.shin.activationPackage
nix build .#homeConfigurations.node1.activationPackage

# Apply Home Manager
nh home switch . -c shin
nh home switch . -c node1
```

Without `nh`, use `sudo nixos-rebuild switch --flake .#shin` and
`home-manager switch --flake .#shin`.

If `home-manager` is not on `PATH`, bootstrap with
`nix run github:nix-community/home-manager/release-26.11 -- switch --flake .#shin`.
Conflicting files are renamed with a `.backup` suffix automatically: the host
builder sets `HOME_MANAGER_BACKUP_EXT=backup`, which standalone Home Manager
reads during activation. Pass `-b backup` for a one-off override. Home Manager
26.11 exposes a declarative `home.backupFileExtension` option, but the host
builder still sets the environment variable for standalone activation.

## Known issues

### Laptop backlight on kernel 7.3+ (Lenovo Legion 5 15ARH05)

Kernels 7.3 and newer drop PWM backlight updates on this laptop. The BOE
0x08E8 panel (NV156FHM-NX1) reports a spurious OLED type, and the new AMD ABM
code only enables the PWM path for LCD/MiniLED panels. Writing
`/sys/class/backlight/amdgpu_bl*/brightness` succeeds, but the panel stays at
full brightness and `actual_brightness` does not follow the writes.

As a workaround, `boot.kernelPackages` is pinned to the 6.18 LTS in
`modules/system/baseline.nix`, with the matching NVIDIA driver in
`modules/hardware/nvidia.nix`. Kernel 7.3.7 and 7.4-rc5 are still affected.

Upstream regression:
[drm/amd#6111](https://gitlab.freedesktop.org/drm/amd/-/issues/6111). As of
2026-12-03 no fix is merged; the issue contains a diagnostic revert but no
accepted patch.

**When to revert:** switch both back to `linuxPackages_latest` once a newer
kernel fixes the ABM panel-type gate. Check the upstream issue first, then test
by booting with `amdgpu.backlight=0` and confirming that
`brightnesscontrol.sh d` actually dims the panel. Background:
`.opencode/operator-notes.md` (2026-12-03).

### `rm_acpi_notify` oops with the proprietary NVIDIA module

The proprietary module gives every ACPI `Notify()` handler one shared RM stack.
Since Linux 6.8 (`e2ffcda16290`) those handlers can run in parallel on the
`kacpi_notify` workqueue, so a burst of charger/power notifies overwrites the
stack and oopses inside `rm_acpi_notify [nvidia]`. On this laptop it shows up as
a freeze while the dGPU is runtime-suspended: with `panic_on_oops` the machine
hangs, otherwise the driver stays wedged and the next suspend hangs in
`nvidia-suspend`.

`hardware.nvidia.open = true` in `modules/hardware/nvidia.nix` avoids it: the
open module does not use alternate RM stacks (`sp` is `NULL` there). The open
module supports Turing and newer, which covers this laptop's GTX 1650 Ti. This
is a driver race, so a newer kernel does not fix it.

Upstream:
[NVIDIA/open-gpu-kernel-modules#1627](https://github.com/NVIDIA/open-gpu-kernel-modules/pull/1627).
As of 2026-12-04 the only fix is that open, unmerged PR (allocate an RM stack per
handler call); no released proprietary driver includes it. It reproduces on
620.85.02 (current production branch, released 2026-12-01) and was also seen on
580.178.04, 610.57.04 and 620.73.04.

**When to revisit:** only if a future GPU or feature needs the proprietary
module. Once the PR is merged and shipped in a release, check the R620/R630
changelog, set `open = false`, rebuild, then toggle AC power (or write
`/sys/firmware/acpi/platform_profile` on machines that expose it) a few times
with the dGPU suspended while watching `dmesg` for `rm_acpi_notify`. Until then
the escape hatches are the mutex workaround in forum thread
[385856](https://forums.developer.nvidia.com/t/385856) or applying commit
`de928e1` to `nv-acpi.c` through an `.overrideAttrs` patch. Background:
`.opencode/operator-notes.md` (2026-12-03).

## Cleaning Home Manager and the Nix store

Automatic cleanup is configured already:

- NixOS generations: `nix.gc` runs weekly and deletes generations older than
  7 days on `shin` and 14 days on `node1`.
- Home Manager generations: `services.home-manager.autoExpire` runs weekly and
  deletes Home Manager generations older than 14 days.
- Both hosts run `nix.optimise.automatic` weekly and have
  `auto-optimise-store` enabled.

Remove old Home Manager generations as your user:

```bash
# List Home Manager generations
home-manager generations

# Remove Home Manager generations older than 14 days
home-manager expire-generations '-14 days'

# Remove specific generations by ID
home-manager remove-generations 12 13
```

Then clean NixOS generations and unreachable store paths:

```bash
# Delete system generations older than 14 days, then garbage-collect
sudo nix-collect-garbage --delete-older-than 14d

# More aggressive: delete all old generations, then garbage-collect
sudo nix-collect-garbage -d

# Deduplicate identical files in the store
sudo nix store optimise
```

`home-manager expire-generations` removes the old Home Manager profile entries;
after that, garbage collection can reclaim their store paths. `nix-collect-garbage`
only deletes store paths that are no longer reachable from a profile or GC root.

If `nh` is available, it can combine profile cleanup, garbage collection, and
optimisation:

```bash
# Keep at least 3 generations, run GC, and optimise the store
nh clean all --keep 3 --optimise
```

See `nh clean all --help` for the available retention and GC options. It needs
root for system profiles.
