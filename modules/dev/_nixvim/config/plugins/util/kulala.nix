{ pkgs, ... }:
let

  kulala = pkgs.vimUtils.buildVimPlugin {
    name = "kulala-nvim";
    src = pkgs.fetchFromGitHub {
      owner = "mistweaverco";
      repo = "kulala.nvim";
      rev = "0ed96c85dd6f43ded4735eaaa8f6fd1239bca8c0";
      hash = "sha256-NHYbTrKANeHI6Pjv4/1Iy3PfDWX8eppkO5Fk37DYh6M=";
    };
    dependencies = with pkgs; [
      libxml2
      jq
    ];
  };

in
{
  lsp.servers = {
    kulala_lsp.enable = true;
  };

  extraPlugins = [ kulala ];

  extraConfigLua = ''
    require("kulala").setup({})
  '';
}
