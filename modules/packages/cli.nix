{ ... }:
{
  flake.modules.nixos.cli-tools =
    { pkgs, inputs, ... }:
    {
      environment.systemPackages = with pkgs; [
        ripgrep
        fd
        bat
        fzf
        btop
        zoxide
        yq
        unzip
        tmux
        # Nix/flake learning and remote workflows.
        git
        gh
        direnv
        nixfmt
        nix-output-monitor
        nix-tree
        nvd
        man-pages
        inputs.tuios.packages.${pkgs.stdenv.hostPlatform.system}.default
      ];
    };
}
