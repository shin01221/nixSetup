// Connect the NixOS MCP servers only where they are meaningful.
//
// `nixos` (mcp-nixos) looks up nixpkgs packages and NixOS/Home Manager
// options, so it is worth connecting in any directory that holds .nix files.
// `nix-agent` is pinned to <home>/nixos#shin by the wrapper
// (programs.nix-agent.flake in modules/system/nix-agent.nix), so it is only
// correct inside that flake. Elsewhere it would build, diff, and report on the
// wrong tree, so it stays disconnected.
//
// Both servers are declared with `disabled: true` in home/opencode.nix; this
// plugin flips that per location. A project config that defines the same
// server replaces the global entry, so /home/shin/nixos keeps its own
// (unconditional) `nixos` definition in opencode.jsonc.

import { readdir } from "node:fs/promises"
import { homedir } from "node:os"
import { join } from "node:path"

const NIX_AGENT_ROOT = join(homedir(), "nixos")

const within = (directory) =>
  typeof directory === "string" &&
  (directory === NIX_AGENT_ROOT || directory.startsWith(`${NIX_AGENT_ROOT}/`))

async function hasNixFiles(directory) {
  if (!directory) return false
  try {
    const entries = await readdir(directory, { withFileTypes: true })
    return entries.some((entry) => entry.isFile() && entry.name.endsWith(".nix"))
  } catch {
    return false
  }
}

export default {
  id: "nix-mcp",
  async setup(ctx) {
    const { directory, project } = ctx.location

    // A session often starts in a subdirectory, so fall back to the project
    // root before deciding the location has no Nix files.
    const nix = (await hasNixFiles(directory)) || (await hasNixFiles(project?.canonical))
    const nixAgent = within(directory) || within(project?.canonical)

    await ctx.mcp.transform((editor) => {
      if (editor.get("nixos")) {
        editor.update("nixos", (server) => {
          server.disabled = !nix
        })
      }

      if (editor.get("nix-agent")) {
        editor.update("nix-agent", (server) => {
          server.disabled = !nixAgent
        })
      }
    })
  },
}
