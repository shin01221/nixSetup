{ ... }:
{
  flake.modules.homeManager.opencode =
    {
      inputs,
      pkgs,
      ...
    }:
    let
      # Match the `apps` NixOS feature, which installs `unstable.opencode`.
      unstable = pkgs.unstable or pkgs;
    in
    {
      programs.opencode = {
        enable = true;
        package = unstable.opencode;

        # OpenCode 2 rewrites cli.json from the TUI, so keep the declarative
        # settings in home-manager.json / home-manager-cli.json and let the app
        # own opencode.jsonc and cli.json. Home Manager loads the layers via
        # OPENCODE_CONFIG and OPENCODE_CLI_CONFIG_CONTENT session variables.
        mutableSettings = true;

        settings = {
          # Both NixOS servers start disabled. config/opencode/plugins/nix-mcp.js
          # enables `nixos` in any directory holding .nix files and `nix-agent`
          # only inside this flake, which its wrapper is pinned to.
          mcp.servers = {
            nix-agent = {
              type = "local";
              command = [
                "nix-agent"
              ];
              disabled = true;
            };

            nixos = {
              type = "local";
              command = [
                "bash"
                "-lc"
                "if command -v uvx >/dev/null 2>&1; then exec uvx mcp-nixos; else exec nix run nixpkgs#uv -- tool run mcp-nixos; fi"
              ];
              # The ISP blackholes the Netlify edge IPs that search.nixos.org
              # resolves to. Privoxy (services.privoxy) forwards those domains
              # through Tor and everything else directly.
              environment = {
                HTTPS_PROXY = "http://127.0.0.1:8118";
                HTTP_PROXY = "http://127.0.0.1:8118";
                ALL_PROXY = "http://127.0.0.1:8118";
                NO_PROXY = "localhost,127.0.0.1,::1";
              };
              # First run downloads the package from PyPI through uv.
              timeout.startup = 180000;
              # mcp-nixos predates the 2026-07-28 protocol revision and answers
              # `server/discover` with "Method not found". Skip the probe.
              protocol = "legacy";
              disabled = true;
            };
          };

          # Read/build/inspect stay unprompted. `switch` is hard-denied: this
          # repo only switches on explicit request (see AGENTS.md).
          permissions = [
            {
              action = "nix-agent_build";
              resource = "*";
              effect = "allow";
            }
            {
              action = "nix-agent_diff";
              resource = "*";
              effect = "allow";
            }
            {
              action = "nix-agent_eval_config";
              resource = "*";
              effect = "allow";
            }
            {
              action = "nix-agent_locate_option";
              resource = "*";
              effect = "allow";
            }
            {
              action = "nix-agent_check";
              resource = "*";
              effect = "allow";
            }
            {
              action = "nix-agent_switch";
              resource = "*";
              effect = "deny";
            }
            {
              action = "nix-agent_generations";
              resource = "*";
              effect = "allow";
            }
          ];
        };

        cli = {
          theme.name = "system";
          diffs.wrap = "word";
          session = {
            sidebar = "auto";
            scrollbar = false;
            thinking = "show";
          };
          animations = true;
        };

        # Companion skills ship inside the nix-agent flake source.
        skills = {
          nix-agent = "${inputs.nix-agent}/skills/nix-agent";
          nix-agent-init = "${inputs.nix-agent}/skills/nix-agent-init";
        };

        themes.matugen = ../config/opencode/themes/matugen.json;
      };

      xdg.configFile."opencode/plugins/nix-mcp.js".source =
        ../config/opencode/plugins/nix-mcp.js;
    }
  ;
}
