# Central font source of truth.
#
# Change a role's `family`, `size`, and `package` here and every consumer
# (fontconfig defaults, terminals, Noctalia, Neovim, Zen, ...) follows on the
# next Home Manager / NixOS activation.
#
# `package` is the nixpkgs package that provides the font. It is added to the
# NixOS `fonts.packages` list automatically, so a font that is not installed
# yet gets installed on rebuild. Set `package = null` only for a font that is
# supplied some other way.
{ pkgs }:
let
  lib = pkgs.lib;

  fonts = {
    mono = {
      family = "Maple Mono NF CN";
      size = 11;
      package = pkgs.maple-mono.NF-CN;
    };

    sans = {
      family = "Inter";
      size = 11;
      package = pkgs.inter;
    };

    serif = {
      family = "Noto Serif";
      size = 12;
      package = pkgs.noto-fonts;
    };

    # Arabic UI/body fallback for Zen and other apps.
    arabic = {
      family = "Noto Sans Arabic";
      size = 11;
      package = pkgs.noto-fonts;
    };
  };

  extraPackages = [
    # Keep a Nerd Font available for icon/glyph fallback (Neovim signs, etc.)
    # even when `mono` is set to a regular font.
    pkgs.nerd-fonts.jetbrains-mono

    # CJK + emoji fallback coverage for terminals and browsers.
    pkgs.noto-fonts-cjk-sans
    pkgs.noto-fonts-cjk-serif
    pkgs.noto-fonts-color-emoji
  ];
in
fonts
// {
  # Every package named by a role plus any extras. NixOS installs this list via
  # `fonts.packages`.
  packages = lib.unique (
    lib.filter (p: p != null) (lib.mapAttrsToList (_: font: font.package or null) fonts)
    ++ extraPackages
  );
}
