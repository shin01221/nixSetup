# Operator notes

Durable, non-obvious knowledge for this repository. `/learn` appends new
sections here; `/evolve` reviews them. Keep secrets out of this file.

## 2026-11-27 — Flake-parts + import-tree migration

- **Finding:** The repo was migrated from `mkWorkstation`/`mkServer` and central
  import lists to flake-parts + `import-tree`. NixOS features are
  `flake.modules.nixos.<name>`, Home Manager features are
  `flake.modules.homeManager.<name>`, and hosts select them by name.
- **Why it matters:** There is no `modules/default.nix`, `home/default.nix`, or
  `modules/home-options.nix`; adding a file is not enough unless its feature name
  is in the host's `nixosFeatures`/`homeFeatures` list.
- **Prescription:** Follow `.opencode/skills/nix-module-patterns/SKILL.md`. Use
  the `neolectron-nixfiles` reference for ideas, but this repo's paths and
  feature-list selection are authoritative.

## 2026-11-27 — Flake attribute vs hostname

- **Finding:** The laptop builds as `.#shin` but sets
  `networking.hostName = "nixos"`.
- **Why it matters:** `nixos-rebuild --flake .#nixos` fails even though the
  running hostname is `nixos`.
- **Prescription:** Use `.#shin` for the laptop and `.#node1` for the server.

## 2026-11-27 — Two nixpkgs channels

- **Finding:** Both hosts build on nixpkgs-stable via `mkHost` and
  `mkHome`. `shin` sets `withUnstable = true` and receives an extra
  `pkgsUnstable` exposed as `pkgs.unstable`; `node1` leaves it false.
- **Why it matters:** Referencing `pkgsUnstable` in a server module fails
  evaluation, and assuming `shin` uses unstable `pkgs` is wrong.
- **Prescription:** Check `withUnstable` in the host's `default.nix` before using
  `pkgsUnstable`. Add new inputs with `inputs.<name>.inputs.nixpkgs.follows` set
  to the channel the module actually consumes.

## 2026-11-27 — Features are selected by name

- **Finding:** `devices/<type>/<host>/default.nix` defines separate
  `nixosFeatures` and `homeFeatures` lists and passes them to `mkHost` and
  `mkHome`. A name present in both namespaces is not enabled twice by accident;
  add it to both lists only when both halves should apply. `hostFeatures` is the
  union used for conditional checks. `homeModules.common` is always imported by
  `mkHome`. Both builders pass `hostFeatures` and `isServer` to their module
  systems.
- **Why it matters:** Adding a feature file without listing its name does
  nothing. Feature modules apply their config directly, so there is no
  `featureEnablePaths` mapping to update. The nixvim wrapper
  (`modules/dev/nixvim.nix`) sets `workstation.nixvim.enable = true` when its
  feature is selected.
- **Prescription:** Add the file and add the name to `nixosFeatures` or
  `homeFeatures` (or both). Use `hostFeatures` in Home Manager modules and
  `isServer` for server defaults.

## 2026-11-27 — Stage new files before evaluating

- **Finding:** Nix flakes evaluate the git tree, so untracked new files are
  invisible. The first `nix flake check` after the migration failed until the
  new modules were `git add`ed.
- **Why it matters:** `nix flake check`/`nixos-rebuild build` can fail with
  "path does not exist" even though the file is on disk.
- **Prescription:** Run `git add -A` (staging is not committing) before
  evaluating. Use `git status` to confirm the new files are staged.

## 2026-11-27 — import-tree ignores underscore paths

- **Finding:** `import-tree` skips any path containing a `_` component.
  `modules/flake/_mk-host.nix`, `modules/flake/_mk-home.nix`,
  `modules/dev/_nixvim/`, and `home/_zen/` are therefore imported explicitly or
  via wrappers, not by the tree walk.
- **Why it matters:** Moving a file under a `_` directory silently removes it
  from the flake unless a wrapper imports it.
- **Prescription:** Keep implementation details under `_`; expose them through a
  non-underscore wrapper (`modules/dev/nixvim.nix`, `home/zen.nix`) or an
  explicit import.

## 2026-11-27 — Standalone Home Manager

- **Finding:** Home Manager is no longer embedded in NixOS. `mkHome` builds
  `flake.homeConfigurations.<host>`; `mkHost` builds NixOS only.
- **Why it matters:** `nixos-rebuild switch` no longer updates the user
  environment. Apply HM with `home-manager switch --flake .#<host>` after the
  NixOS side, or build the standalone activation package for validation.
- **Prescription:** Build with
  `nix build .#homeConfigurations.<host>.activationPackage`. Hand
  `home-manager switch` to the user. `useGlobalPkgs`, `useUserPackages`, and
  `backupFileExtension` are NixOS-side options and no longer apply. Home Manager
  26.11 does expose the standalone `home.backupFileExtension` option, but
  `mkHost` still sets `HOME_MANAGER_BACKUP_EXT=backup` system-wide; standalone
  activation then renames conflicting files with a `.backup` suffix.
  `home-manager switch -b backup` still works as a one-off override.

## 2026-11-27 — nixvim plugin groups and server preset

- **Finding:** `modules/dev/_nixvim/default.nix` exposes
  `workstation.nixvim.groups` (one toggle per
  `config/plugins/<group>/default.nix`), `workstation.nixvim.plugins`, and
  `workstation.nixvim.lspServers` for per-item overrides.
  `workstation.nixvim.server` defaults to `isServer` and makes `minimal` default
  to true; `minimal` disables heavy groups, extra blink sources, and
  non-essential LSPs.
- **Why it matters:** Adding a plugin file does nothing unless its group index
  imports it, and adding a new group requires updating both `groupPaths` and
  `groupDefaults` in the main module.
- **Prescription:** Put new plugin files in the right
  `config/plugins/<group>/` and add them to that group's `default.nix`. Use
  `groups` for whole features and `plugins`/`lspServers` for one-off overrides.
  Server hosts can rely on `server = true` (or set `minimal = true` directly).

## 2026-12-03 — hadolint disabled after 26.11

- **Finding:** After moving to nixpkgs 26.11 (GHC 9.12), `hadolint` 2.15.1 no
  longer builds. `spdx` 1.1.0.1 rejects Cabal-syntax 3.14, and
  `language-docker` 16.0.0 rejects `time` 1.12. Both stable and unstable are
  affected.
- **Why it matters:** nixvim's docker linter pulled `pkgs.hadolint` into the
  system closure, so `nh os switch` failed on an unrelated transitive Haskell
  package.
- **Prescription:** hadolint is disabled in
  `modules/dev/_nixvim/config/plugins/lang/docker.nix` (rest of the lint block
  commented out). Re-enable it once nixpkgs bumps the broken dependencies.

## 2026-12-03 — Legion 5 brightness broken on kernel 7.3 (real root cause)

- **Finding:** On `shin` (Lenovo Legion 5 15ARH05, BOE 0x08E8 /
  NV156FHM-NX1 panel) the panel reports a spurious DPCD OLED bit, so
  `amdgpu_dm_set_panel_type()` sets `link->panel_type = PANEL_TYPE_OLED`
  (visible via `drm_info` connector property `panel_type = OLED`). Kernel
  7.3's new `abm_feature_support()` only returns `ABM_LCD_SUPPORT` for
  `PANEL_TYPE_LCD`/`PANEL_TYPE_MINILED`; on a forced-PWM link it returns
  `ABM_FEATURE_NO_SUPPORT`, so `dmub_abm_set_backlight_level_pwm_ex()`
  silently drops every update. `brightness` accepts writes,
  `actual_brightness` sticks at the maximum, and the panel stays at max. This
  is independent of the custom brightness curve that 7.3 also introduced:
  `dcdebugmask=0x40000` alone does not fix it.
- **Why it matters:** There is no module parameter or `dcdebugmask` bit to
  override `panel_type`; `amdgpu.backlight=0` only forces the PWM control type,
  not the ABM feature gate. 7.2.x always returned `ABM_LCD_SUPPORT`, which is
  why 7.2.9 worked. 7.4-rc5 still has the gate.
- **Prescription:** Kernel is pinned to the prebuilt 6.18 LTS in
  `modules/system/baseline.nix` (`pkgs.unstable.linuxPackages`, not
  `linuxPackages_latest`), with NVIDIA from the same package set in
  `modules/hardware/nvidia.nix` (vermagic must match). Keep
  `amdgpu.backlight=0`; `dcdebugmask=0x40000` is harmless and keeps the mapping
  linear. `brightnesscontrol.sh` and `power-toggle` auto-detect `amdgpu_bl*`
  instead of hardcoding `amdgpu_bl1`. Revisit once a 7.3.y/7.4 kernel carries
  the ABM fix. Upstream tracking:
  https://gitlab.freedesktop.org/drm/amd/-/issues/6111 (no fix merged as of
  2026-12-03; 7.3.7 and 7.4-rc5 still affected).

## 2026-12-03 — `rm_acpi_notify` hard-locks: use the open NVIDIA modules

- **Finding:** On `shin` the freezes were an oops in `rm_acpi_notify [nvidia]`
  (`Workqueue: kacpi_notify acpi_os_execute_deferred`, `Trying to vfree() bad
  address`), fired by charger/ACPI power events. Since Linux 6.8
  (`e2ffcda16290`) ACPI `Notify()` handlers can run in parallel, but the
  proprietary module gives all of them one shared RM stack with no lock. The
  crash appeared with NVIDIA 620.73.04 on both 7.3.7 and 6.18.66; 615.71.09 on
  7.2.9 had been stable for days.
- **Why it matters:** It is a driver race, not a hardware fault or a kernel age
  problem, so changing the kernel version does not help. The open kernel
  modules do not use the alternate RM stack and are not affected
  (NVIDIA/open-gpu-kernel-modules#1627).
- **Prescription:** `hardware.nvidia.open = true` in
  `modules/hardware/nvidia.nix`, keeping the 6.18 LTS pin for the AMD ABM
  backlight regression. Turing+ (GTX 1650 Ti) is supported; NixOS enables GSP
  automatically and the 620.73.04 open build matches kernel 6.18.66. If the
  oops ever returns, check for a newer `nvidiaPackages` first instead of
  downgrading the kernel.
- **Status (2026-12-04):** still unfixed in 620.85.02, the current production
  branch. The fix exists only as unmerged PR #1627 (per-call RM stack, commit
  `de928e1`, 40/40 D3cold profile changes clean on 620.85.02 proprietary).
  Re-check that PR and the driver changelog before ever setting `open = false`.
  Durable write-up lives in README.md, "Known issues" → `rm_acpi_notify` oops.

## 2026-12-05 — mcp-nixos, blocked Nix sites, and the Tor/Privoxy split

- **Finding:** The repo already declared the `nixos` MCP server, but under the
  V1 shape `mcp.nixos`. V2 only reads `mcp.servers.<name>`, so OpenCode
  silently skipped it ("skipped malformed recognized value") and
  `opencode mcp list` reported no servers. mcp-nixos 3.x also predates the
  2026-07-28 MCP revision (it answers `server/discover` with "Method not
  found"), so it needs `"protocol": "legacy"`.
- **Why it matters:** `search.nixos.org` resolves to Netlify edge IPs the ISP
  blackholes (both `35.157.26.135` and `63.176.8.218` time out; the same site
  via Tor returns 200). NixHub (`search.devbox.sh`) rejects Tor exits with
  403, so proxying *everything* through Tor breaks `nix(action="cache")` and
  `nix_versions`.
- **Prescription:** `lib/tor-sites.nix` is the single list of blackholed
  domains. `modules/services/network.nix` enables `services.privoxy` when
  `workstation.network.torProxy` is on and emits `forward-socks5t` rules for
  that list (everything else stays direct); `home/_zen/policies.nix` feeds the
  same list to the Zen PAC. `opencode.jsonc` points the MCP at
  `http://127.0.0.1:8118` (`services.privoxy`). Add newly blocked hosts to
  `lib/tor-sites.nix` only. Privoxy needs a system rebuild; the PAC needs a
  Home Manager switch.
