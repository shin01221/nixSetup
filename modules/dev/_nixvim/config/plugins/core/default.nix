{
  imports = [
    ../editor/lz-n.nix
    ../util/plenary.nix
    # which-key is essential on every profile; the editor group is disabled by
    # the server preset, but the key hints should still work there.
    ../editor/whichkey.nix
  ];
}
