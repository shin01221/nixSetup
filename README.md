# NixOS configuration

Personal NixOS and standalone Home Manager configuration, built as a
[flake-parts](https://flake.parts) flake with feature modules discovered by
[import-tree](https://github.com/denful/import-tree).

<p align="center">
  <img src="demo2.png" alt="Noctalia desktop with monochrome theme" width="49%" />
  <img src="demo3.png" alt="Noctalia desktop with a colorful wallpaper" width="49%" />
</p>

## Hosts

| Attribute | Machine | Notes |
| --- | --- | --- |
| `shin` | Laptop / workstation | nixpkgs-stable + unstable overlay, niri, Noctalia, nixvim |
| `node1` | Server | nixpkgs-stable, disko, agenix |
| `node2` | QEMU server | nixpkgs-stable, disko, nixos-anywhere |

Home Manager is standalone on all hosts. The flake attribute is the host key;
it can differ from `networking.hostName` (`shin` uses `nixos`).

For the `node2` QEMU install flow, see
[`devices/server/node2/README.md`](devices/server/node2/README.md).

## Layout

```text
flake.nix     # flake-parts entry point
modules/      # NixOS feature modules (flake.modules.nixos.<name>)
home/         # Home Manager feature modules (flake.modules.homeManager.<name>)
devices/      # per-host configs, hardware, and disk layouts
config/       # dotfiles managed by Home Manager
pkgs/         # custom packages and scripts
secrets/      # agenix secrets
```

Files/directories prefixed with `_` are implementation details ignored by
`import-tree`.

## Build and apply

```bash
# Validate the flake (the "unknown flake output 'modules'" warning is harmless)
nix flake check

# Build a host without activating it
nixos-rebuild build --flake .#shin    # also .#node1, .#node2

# Build standalone Home Manager without activating it
nix build .#homeConfigurations.shin.activationPackage   # also node1, node2

# Apply NixOS (requires root)
sudo nixos-rebuild switch --flake .#shin

# Apply Home Manager (normal user, standalone)
home-manager switch --flake .#shin
```

`nh` works too: `nh os switch .#shin` and `nh home switch . -c shin`.
`nixos-rebuild` does not update standalone Home Manager. If `home-manager` is
not on `PATH` yet:

```bash
nix run github:nix-community/home-manager/release-26.11 -- switch --flake .#shin
```

Conflicting existing files are renamed with a `.backup` suffix.

## Adding a host

Create `devices/<type>/<name>/default.nix`:

```nix
{ inputs, config, ... }:
let
  mkHost = import ../../../modules/flake/_mk-host.nix { inherit inputs; };
  mkHome = import ../../../modules/flake/_mk-home.nix { inherit inputs; };

  nixosFeatures = [ "server-baseline" "nixvim" ];
  homeFeatures = [ "fish" "tmux" ];
  hostFeatures = nixosFeatures ++ homeFeatures;
in
{
  flake.nixosConfigurations.example = mkHost {
    hostName = "example";
    userName = "example";
    nixosModules = config.flake.modules.nixos;
    inherit nixosFeatures hostFeatures;
    extraModules = [ ./hardware-configuration.nix ./host.nix ];
  };

  flake.homeConfigurations.example = mkHome {
    hostName = "example";
    userName = "example";
    homeModules = config.flake.modules.homeManager;
    inherit homeFeatures hostFeatures;
  };
}
```

Then add:

- `host.nix` for host-specific system settings and
  `hardware-configuration.nix` (or `disko.nix`).
- `withUnstable = true;` to both builders if the host needs the `unstable`
  overlay.
- `hostAttr = "<flake-key>";` to both builders when the attribute name differs
  from `hostName` (as on `shin`).

`nixosFeatures` selects modules from `modules/`, `homeFeatures` selects modules
from `home/`, and `hostFeatures` is their union for conditional checks. To add
a feature, create `modules/<domain>/<name>.nix` exporting
`flake.modules.nixos.<name>` or `home/<name>.nix` exporting
`flake.modules.homeManager.<name>`, then add its name to the host's feature
list.

Stage new files before evaluating (`git add -A`), then build:

```bash
nixos-rebuild build --flake .#example
nix build .#homeConfigurations.example.activationPackage
```
