{ pkgs, ... }:
let
  markdowny = pkgs.vimUtils.buildVimPlugin {
    name = "markdowny-nvim";
    src = pkgs.fetchFromGitHub {
      owner = "antonk52";
      repo = "markdowny.nvim";
      rev = "37a76495638554949e41d21cadc5c8c77c6bb2f5";
      sha256 = "sha256-f0cmEi68q4aB42WIm7nKMMwcc6KH3PXmdB3U53FdahI=";
    };
  };
in
{
  extraPlugins = [ markdowny ];
}
