{ ... }:
let
  # Domains the ISP blackholes; see lib/tor-sites.nix.
  torSites = import ../../lib/tor-sites.nix;
in
{
  flake.modules.nixos.network =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      torProxy = config.workstation.network.torProxy.enable;
    in
    {
      options.workstation.network = {
        torProxy = {
          enable = lib.mkEnableOption "Tor SOCKS5 proxy for proxying select sites";
        };
      };

      config = {
        networking.firewall = {
          enable = true;
          allowedTCPPorts = [
            22
            80
            443
            8080
          ];
        };

        environment.systemPackages = with pkgs; [ networkmanagerapplet ];

        services.tor = lib.mkIf torProxy {
          enable = true;
          client.enable = true;
        };

        # Tor only speaks SOCKS, but most CLI tools (mcp-nixos, nix, curl)
        # expect an HTTP proxy. Privoxy forwards only the blackholed domains
        # through Tor; everything else is fetched directly. Requests that
        # match no forward rule are not forwarded.
        services.privoxy = lib.mkIf torProxy {
          enable = true;
          settings.forward-socks5t =
            lib.concatMap (site: [ "${site} 127.0.0.1:9050 ." ".${site} 127.0.0.1:9050 ." ]) torSites;
        };

        systemd.services.privoxy = lib.mkIf torProxy {
          after = [ "tor.service" ];
          wants = [ "tor.service" ];
        };
      };
    };
}
