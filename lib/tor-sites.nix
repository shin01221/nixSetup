# Destinations the ISP blackholes. Shared by every consumer of
# `workstation.network.torProxy`: Privoxy forwards these domains through Tor for
# CLI tools (mcp-nixos, nix, curl, ...), and the Zen PAC sends the browser to
# Tor's SOCKS port for the same domains. Everything else goes out directly.
[
  "search.nixos.org"
  "nixos-search.nixos.org"
  "flakehub.com"
  "nix.dev"
  "protondb.com"
  "protonvpn.com"
  "proton.me"
  "protonmail.com"
  "protonstatus.com"
]
