{ inputs, config, ... }:
let
  mkHost = import ../../../modules/flake/_mk-host.nix { inherit inputs; };
  mkHome = import ../../../modules/flake/_mk-home.nix { inherit inputs; };

  nixosFeatures = [
    "server-baseline"
    "ssh"
    "cli-tools"
    "nixvim"
  ];

  homeFeatures = [
    "fish"
    "tuios"
  ];

  hostFeatures = nixosFeatures ++ homeFeatures;
in
{
  flake.nixosConfigurations.node2 = mkHost {
    hostName = "node2";
    userName = "node2";
    nixosModules = config.flake.modules.nixos;
    inherit nixosFeatures hostFeatures;
    extraModules = [
      inputs.disko.nixosModules.disko
      ./disko.nix
      ./host.nix
    ];
  };

  flake.homeConfigurations.node2 = mkHome {
    hostName = "node2";
    userName = "node2";
    homeModules = config.flake.modules.homeManager;
    inherit homeFeatures hostFeatures;
  };
}
