# nixos

Personal NixOS configuration for two hosts:

- `shin` — laptop/workstation (`devices/laptop/shin/`), nixpkgs-stable (26.11)
  plus an `unstable` overlay (`pkgsUnstable`), standalone Home Manager.
- `node1` — server (`devices/server/node1/`), nixpkgs-stable, disko + agenix.

The flake attribute is the host key (`.#shin`, `.#node1`). Do not confuse it with
`networking.hostName`; the laptop sets `networking.hostName = "nixos"`.

## Architecture

- `flake.nix` is a flake-parts flake. It imports
  `flake-parts.flakeModules.modules` and
  `home-managerS.flakeModules.home-manager`, then uses `import-tree` over
  `./modules`, `./home`, and `./devices` (filtered to `default.nix`).
- Every feature is a flake module:
  - NixOS features are `flake.modules.nixos.<name>` in
    `modules/<domain>/<name>.nix`.
  - Home Manager features are `flake.modules.homeManager.<name>` in
    `home/<name>.nix`.
  - `modules/flake/_mk-host.nix` builds `flake.nixosConfigurations.<host>`;
    `modules/flake/_mk-home.nix` builds `flake.homeConfigurations.<host>`. Both
    are ignored by `import-tree` (the `_` prefix) and imported explicitly from
    each host file.
- `devices/<type>/<host>/default.nix` defines separate `nixosFeatures` and
  `homeFeatures` lists, plus `hostFeatures = nixosFeatures ++ homeFeatures`.
  `mkHost` selects only `nixosFeatures`; `mkHome` selects only `homeFeatures`.
  A name that exists on both sides is not enabled twice by accident; add it to
  both lists only when both halves should apply. `hostFeatures` is the union
  used for conditional checks such as Home Manager modules testing for a NixOS
  feature. Both builders also pass `isServer`.
- `homeModules.common` is always imported by `mkHome`. Other Home Manager
  features come from the host's `homeFeatures` list.
- `devices/<type>/<host>/host.nix` and `hardware-configuration.nix` are plain
  NixOS modules passed through `extraModules`; only `default.nix` is picked up by
  `import-tree`.
- Directories/files prefixed with `_` are ignored by `import-tree` and hold
  implementation details (`modules/dev/_nixvim/`, `home/_zen/`,
  `modules/flake/_mk-host.nix`, `modules/flake/_mk-home.nix`).
- `config/` holds raw dotfiles deployed by Home Manager.
- nixvim is wrapped by `modules/dev/nixvim.nix` and implemented in
  `modules/dev/_nixvim/`. Toggle whole plugin groups with
  `workstation.nixvim.groups`, individual plugins with `.plugins`, LSP servers
  with `.lspServers`, and use `.server`/`.minimal` for the server preset.

## Commands

```bash
# Evaluate the flake without building (fastest Nix-level check)
nix flake check

# Build a host without activating it (safe, no root needed)
nixos-rebuild build --flake .#shin
nixos-rebuild build --flake .#node1

# Apply. Only run when the user explicitly asks to switch.
# The nix-agent NOPASSWD rules match the resolved nixos-rebuild store path,
# so this form runs without a password prompt. Do not use `nh` for
# agent-driven switches: it invokes the /run/current-system wrapper path,
# which the narrowed rules do not match.
NIXOS_REBUILD="$(realpath "$(command -v nixos-rebuild)")"
sudo -n "$NIXOS_REBUILD" switch --flake /home/shin/nixos#shin
sudo -n "$NIXOS_REBUILD" dry-activate --flake /home/shin/nixos#shin
sudo -n "$NIXOS_REBUILD" switch --flake /home/shin/nixos#node1

# Boot is not covered by the NOPASSWD rules; hand it to the user.
sudo nixos-rebuild boot --flake .#shin
```

Home Manager is standalone. Build it with:

```bash
nix build .#homeConfigurations.shin.activationPackage
nix build .#homeConfigurations.node1.activationPackage
```

Activate it only when the user explicitly asks. Standalone Home Manager runs
as the normal user, so no sudo is involved:

```bash
home-manager switch --flake /home/shin/nixos#shin
home-manager switch --flake /home/shin/nixos#node1
```

`nixos-rebuild` does not build standalone Home Manager. Use
`home-manager switch` for the user environment.

If `home-manager` is not on `PATH`, bootstrap with
`nix run github:nix-community/home-manager/release-26.11 -- switch --flake /home/shin/nixos#shin`.
Use `-b backup` (or `HOME_MANAGER_BACKUP_EXT=backup`) when existing files block
activation.

Agents may run `nix flake check`, `nix build`, `nix eval`, `nix-instantiate`, and
`nixos-rebuild build`/`dry-build` as the normal user. With the nix-agent
NOPASSWD rules, the agent may also run the resolved `nixos-rebuild`
`dry-activate`/`switch` when the user explicitly asks. Do not type a sudo
password, ask the user for one, or pipe credentials through stdin. `boot` and
anything outside the narrowed rules are handed to the user.

## Editing rules

- One feature per module. A NixOS feature file wraps the module as
  `flake.modules.nixos.<name> = { config, lib, pkgs, ... }: { ... };`; a Home
  Manager feature file wraps it as `flake.modules.homeManager.<name> = ...`.
- Selecting a feature applies its config directly; do not gate the whole module
  behind a `workstation.*.enable`/`server.*.enable` option. Add NixOS feature
  names to `nixosFeatures` and Home Manager names to `homeFeatures`. Add a name
  to both only when both halves should apply. Keep sub-options that configure
  behavior (e.g. `mount.games.enable`, `network.torProxy.enable`) and the nixvim
  toggles (`workstation.nixvim.*`); `modules/dev/nixvim.nix` enables nixvim when
  the feature is selected.
- Home Manager is standalone and cannot read NixOS config. Use the
  `hostFeatures`/`isServer` special args instead of `osConfig`.
- Use `lib.mkDefault` on leaf values (gaps, fonts, keybinds) so a device can
  override one value without redefining the rest. Never wrap a whole parent
  attrset in `mkDefault`.
- Never hardcode a home directory. Derive it from `homeDir`/`userName` (passed
  via NixOS `specialArgs` and Home Manager `extraSpecialArgs`) or
  `config.home.homeDirectory`.
- Do not include desktop wallpaper paths in the Noctalia Home Manager module;
  desktop wallpaper is GUI/state-managed.
- Hardware values (disks, UUIDs, monitor names, device workarounds) belong in
  `devices/`, never in `modules/`.
- NixOS cannot read Home Manager config, and standalone Home Manager cannot read
  NixOS config. Keep shared behavior in the feature list or special args.
- When adding a flake input, make it follow the channel whose package set the
  module actually uses: `nixpkgs-stable` for the default host `pkgs`,
  `nixpkgs-unstable` only when the module uses `pkgsUnstable`/`pkgs.unstable`.
  The existing inputs are mixed, so match the neighbouring input rather than
  applying one rule everywhere.
- This laptop is hybrid-GPU (AMD + NVIDIA Prime). Do not give an app a private
  Mesa or `__EGL_VENDOR_LIBRARY_FILENAMES`; Chrome/Electron GPU processes then
  load conflicting Mesa versions and fall back to software rendering.

## Validation

Run the narrowest check that proves the change:

0. Stage new or renamed files (`git add -A`) before evaluating; flakes only see
   files in the git tree. Staging is not committing.
1. `nix flake check` (`unknown flake output 'modules'` is expected with
   flake-parts and is harmless)
2. `nixos-rebuild build --flake .#<host>`
3. For Home Manager changes, build `.#homeConfigurations.<host>.activationPackage`.
4. For generated Nix expressions, use
   `nix-instantiate --parse --expr '<expr>'` first, then
   `nix-instantiate --eval --json --strict --expr '<expr>'` when JSON-compatible.
5. Clean up build outputs when finished: `rm -f result result-*` so the repo is
   not left with generated build links.

## Secrets

Secrets are managed with agenix. The laptop identity is
`/home/shin/.ssh/agenix_shin` (`age.identityPaths` in
`devices/laptop/shin/host.nix`). Never print, commit, or copy decrypted
secrets, and do not weaken `.gitignore` entries for `secrets.fish`.

## Agent tooling

- Use the `nixos` MCP server to look up NixOS/Home Manager option types and
  defaults before setting them.
- Project OpenCode config is `opencode.jsonc`; reusable instructions live in
  `.opencode/`.
- Record durable, non-obvious repo knowledge in `.opencode/operator-notes.md`
  (via `/learn`). Keep it free of secrets.
- The agent tooling here is adapted from `neolectron/nixfiles`; that repo is
  available as the `neolectron-nixfiles` reference for comparison.

### nix-agent

- Home Manager is standalone (`flake.homeConfigurations.<host>`), not integrated
  into NixOS. For anything under `home/` or any `home-manager.users.*` option,
  call nix-agent with `mode="home-manager"`. Use the default `mode="nixos"` only
  for `modules/`, `devices/`, and NixOS options.
- Switching is user-initiated only. Never call the nix-agent MCP `switch` tool.
  When the user explicitly asks for a switch, use the resolved nix command from
  the Commands section:
  - NixOS: `sudo -n "$(realpath "$(command -v nixos-rebuild)")" switch --flake /home/shin/nixos#shin`
  - Home Manager: `home-manager switch --flake /home/shin/nixos#shin`
    `nh` is not used for agent-driven switches: it invokes the
    `/run/current-system` wrapper path, which the narrowed NOPASSWD rules do not
    match, so it falls back to a password prompt.
- `#` starts a comment in sudoers, so a rule ending in
  `--flake /home/shin/nixos#shin` would be truncated at the `#`. The feature
  module re-adds the two flake rules with `\#` escaped; do not remove that
  `security.sudo.extraRules` block.
- The upstream nix-agent skill says to switch after `diff()` by default. That
  does not apply in this repo: stop at `diff()` and wait for an explicit
  request. `build`, `diff`, `check`, `eval_config`, `locate_option`, and
  `generations(action="list")` stay unprompted.
- `generations(action="rollback")` activates a generation, so treat it like a
  switch: only on an explicit request.
- The wrapper pins `NIX_AGENT_FLAKE` to this flake with the host attribute
  (`/home/shin/nixos#shin`); the flake key is the host name (`shin`/`node1`),
  not `networking.hostName` (`nixos`).

## Commits

Only commit when the user asks. Prefer clear, imperative subjects; Conventional
Commits (`feat:`, `fix:`, `docs:`, `refactor:`, `chore:`) are welcome.
