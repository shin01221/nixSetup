{ inputs, config, ... }:
let
  mkHost = import ../../../modules/flake/_mk-host.nix { inherit inputs; };
  mkHome = import ../../../modules/flake/_mk-home.nix { inherit inputs; };

  nixosFeatures =
    [
      "baseline"
      "adblock"
      "tools"
      "dev"
      "apps"
      "luciole"
      "nixvim"
      "umbriel"
      "yazi"
      "virtualization"
      "nvidia"
      "games"
      "network"
      "security"
      "services"
      "system"
      "memory"
      "touchpad"
      "sound"
      "tlp"
      "nix-agent"
    ]
    # The Noctalia greeter is the login screen for the Noctalia desktop.
    ++ (if builtins.elem "noctalia" homeFeatures then [ "noctalia-greeter" ] else [ ]);

  homeFeatures = [
    "umbriel"
    "games"
    "media"
    "audio"
    "zen"
    "fish"
    "scripts"
    "theming"
    "tuios"
    "spotify"
    "xdg"
    "obs-studio"
    "obsidian"
    "zapfast"
    "foot"
    "ghostty"
    "dolphin"
    "luciole"
    "noctalia"
    "wlr-which-key"
    "opencode"
    "calibre"
    "neovide"
    "technicalPostingTrigger"
  ];

  hostFeatures = nixosFeatures ++ homeFeatures;
in
{
  flake.nixosConfigurations.shin = mkHost {
    hostName = "nixos";
    hostAttr = "shin";
    userName = "shin";
    withUnstable = true;
    nixosModules = config.flake.modules.nixos;
    inherit nixosFeatures hostFeatures;
    extraModules = [
      inputs.nix-agent.nixosModules.default
      ./hardware-configuration.nix
      ./host.nix
    ];
  };

  flake.homeConfigurations.shin = mkHome {
    hostName = "nixos";
    hostAttr = "shin";
    userName = "shin";
    withUnstable = true;
    homeModules = config.flake.modules.homeManager;
    inherit homeFeatures hostFeatures;
  };
}
