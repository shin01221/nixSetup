{ pkgs, ... }:
let
  tuios-nvim-navigator = pkgs.vimUtils.buildVimPlugin {
    name = "tuios-nvim-navigator";
    src = pkgs.fetchFromGitHub {
      owner = "Tim4c";
      repo = "tuios-nvim-navigator";
      rev = "2a0f95a07ce93c9f1f24aaaea7700a4f586c8c68";
      sha256 = "sha256-5LkQcOZzqcNKkRdJ6txuIueq5CCf0XwQe8KRE9Tou/Y=";
    };
  };

  navigateKeymap =
    direction: key:
    {
      mode = "n";
      inherit key;
      action.__raw = ''function() require("tuios-nvim-navigator").navigate("${direction}") end'';
      options = {
        silent = true;
        desc = "Navigate ${direction} through TUIOS";
      };
    };
in
{
  extraPlugins = [ tuios-nvim-navigator ];

  extraConfigLua = ''
    require("tuios-nvim-navigator").setup()
  '';

  keymaps = [
    (navigateKeymap "left" "<C-h>")
    (navigateKeymap "down" "<C-j>")
    (navigateKeymap "up" "<C-k>")
    (navigateKeymap "right" "<C-l>")
  ];
}
