# Minimal NixOS installer with the client's SSH key baked in. Used for headless
# nixos-anywhere bootstrapping so the installer never needs a console password.
#
# Build the ISO:
#   nix build --impure --no-link --print-out-paths \
#     --expr '(import ./devices/server/node2/installer-iso.nix).config.system.build.isoImage'
#
# `builtins.getFlake` needs --impure because it reads this dirty working tree.
let
  flake = builtins.getFlake (toString ../../..);
  nixpkgs = flake.inputs.nixpkgs-stable;
  lib = nixpkgs.lib;
  key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAnU8Xy/qbxa4cDYxcxoTx2zsz4gBJBi6sXcfpcDnRbe shin@shin";
in
lib.nixosSystem {
  system = "x86_64-linux";
  modules = [
    "${nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
    {
      users.users.root.openssh.authorizedKeys.keys = [ key ];
      users.users.nixos.openssh.authorizedKeys.keys = [ key ];
      services.openssh.settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
      };
    }
  ];
}
