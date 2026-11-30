{ ... }:
{
  flake.modules.nixos.apps =
    { pkgs, inputs, ... }:
    let
      unstable = pkgs.unstable or pkgs;
    in
    {
      environment.systemPackages = with pkgs; [
        telegram-desktop
        vesktop
        evtest
        kdePackages.dolphin.out
        kdePackages.qtsvg
        thunar
        vlc
        pear-desktop
        ff2mpv-rust
        upscayl
        inputs.wlr-which-key-patched.packages.${pkgs.stdenv.hostPlatform.system}.default
        libreoffice
        gnome-calculator
        kdePackages.okular
        kdePackages.gwenview
        kdePackages.ark
        p7zip
        _7zz
        unrar
        unstable.opencode
        wayscriber
        gparted
        calibre
        qbittorrent
        kdePackages.kio-extras
        libmtp
        neovide
        tesseract
        wl-screenrec
        handbrake
      ];

      services.udev.packages = [ pkgs.libmtp ];
    };
}
