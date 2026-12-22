{ ... }:
{
  flake.modules.homeManager.neovide =
    { ... }:
    {
      xdg.configFile."neovide/config.toml".text = ''
        # Neovide 0.17 temporarily advertises ext_messages/ext_cmdline during
        # startup, which makes noice.nvim refuse to initialize.
        startup-message-capture = false
      '';
    };
}
