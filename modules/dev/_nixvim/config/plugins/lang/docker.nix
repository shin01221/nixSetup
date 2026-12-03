{ ... }:
{
  lsp.servers = {
    dockerls.enable = true;
  };

  # TODO: re-enable hadolint once nixpkgs fixes it on GHC 9.12. hadolint 2.15.1
  # cannot build: spdx 1.1.0.1 rejects Cabal-syntax 3.14 and language-docker
  # rejects `time` 1.12. Remove this note and restore the lint config after the
  # fix lands upstream.
  #
  # plugins.lint = {
  #   lintersByFt.docker = [ "hadolint" ];
  #   linters.hadolint.cmd = lib.getExe pkgs.hadolint;
  # };
}
