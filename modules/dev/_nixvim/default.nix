{
  config,
  lib,
  pkgs,
  inputs,
  isServer,
  self,
  hostAttr,
  hostFeatures,
  ...
}:
let
  cfg = config.workstation.nixvim;

  # vim-tmux-navigator is only useful on hosts with the tmux feature.
  hasTmux = lib.elem "tmux" hostFeatures;

  groupPaths = {
    ai = ./config/plugins/ai;
    completion = ./config/plugins/completion;
    debug = ./config/plugins/debug;
    editor = ./config/plugins/editor;
    git = ./config/plugins/git;
    lang = ./config/plugins/lang;
    lsp = ./config/plugins/lsp;
    lspExtras = ./config/plugins/lspExtras;
    luasnip = ./config/plugins/luasnip;
    mini = ./config/plugins/mini;
    snacks = ./config/plugins/snacks;
    telescope = ./config/plugins/telescope;
    theme = ./config/plugins/theme;
    treesitter = ./config/plugins/treesitter;
    treesitterExtras = ./config/plugins/treesitterExtras;
    ui = ./config/plugins/ui;
    util = ./config/plugins/util;
  };

  groupDefaults = {
    ai = true;
    completion = true;
    debug = true;
    editor = true;
    git = true;
    lang = true;
    lsp = true;
    lspExtras = true;
    luasnip = true;
    mini = true;
    snacks = true;
    telescope = false;
    theme = true;
    treesitter = true;
    treesitterExtras = true;
    ui = true;
    util = true;
  };

  groupOrder = [
    "ai"
    "completion"
    "debug"
    "editor"
    "theme"
    "luasnip"
    "mini"
    "snacks"
    "telescope"
    "git"
    "lsp"
    "lspExtras"
    "lang"
    "treesitter"
    "treesitterExtras"
    "ui"
    "util"
  ];

  minimalDisabledGroups = [
    "ai"
    "debug"
    "editor"
    "lspExtras"
    "luasnip"
    "mini"
    "theme"
    "treesitterExtras"
    "ui"
    "util"
  ];

  minimalDisabledPlugins = [
    "obsidian"
    "clangd-extensions"
    "dap-python"
    "markdown-preview"
    "treesitter-context"
    "blink-cmp-git"
    "blink-cmp-spell"
    "blink-cmp-words"
    "blink-emoji"
    "blink-ripgrep"
    "blink-copilot"
    "blink-cmp-dictionary"
    "easy-dotnet"
    "blink-indent"
  ];

  minimalDisabledLspServers = [
    "emmylua_ls"
    "jsonls"
    "yamlls"
    "marksman"
    "dockerls"
    "html"
    "cmake"
    "clangd"
    "pyright"
    "ruff"
    "biome"
    "eslint"
    "cssls"
    "stylelint_lsp"
    "tailwindcss"
    "typos_lsp"
    "sqls"
    "taplo"
  ];
in
{
  imports = [
    inputs.nixvim.nixosModules.nixvim
  ];

  options.workstation.nixvim = {
    enable = lib.mkEnableOption "Nvim configuration";

    server = lib.mkOption {
      type = lib.types.bool;
      default = isServer;
      description = "Use a minimal nvim configuration suitable for servers.";
    };

    minimal = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Minimal nvim without heavy UI, most LSPs, and non-essential plugins.";
    };

    groups = lib.mapAttrs (name: default: lib.mkOption {
      type = lib.types.bool;
      inherit default;
      description = "Enable the ${name} nixvim plugin group.";
    }) groupDefaults;

    plugins = lib.mkOption {
      type = lib.types.attrsOf lib.types.bool;
      default = { };
      description = "Per-plugin nixvim enable overrides (e.g. `{ snacks = false; }`).";
    };

    lspServers = lib.mkOption {
      type = lib.types.attrsOf lib.types.bool;
      default = { };
      description = "Per-LSP-server enable overrides (e.g. `{ pyright = false; }`).";
    };

    servers = {
      ansiblels = lib.mkEnableOption "ansiblels language server";
    };
  };

  config = lib.mkIf cfg.enable {
    workstation.nixvim.minimal = lib.mkDefault cfg.server;

    workstation.nixvim.groups = lib.mkIf cfg.minimal (
      lib.genAttrs minimalDisabledGroups (_: lib.mkDefault false)
    );

    workstation.nixvim.plugins = lib.mkIf cfg.minimal (
      lib.genAttrs minimalDisabledPlugins (_: lib.mkDefault false)
    );

    workstation.nixvim.lspServers = lib.mkIf cfg.minimal (
      lib.genAttrs minimalDisabledLspServers (_: lib.mkDefault false)
    );

    environment.systemPackages = with pkgs; [
      ripgrep
      shellcheck
      shfmt
      fd
    ] ++ lib.optionals (!cfg.minimal) [
      # Only useful with the full language profile.
      stylua
      python3Packages.flake8
    ];
    environment.sessionVariables = {
      EDITOR = "nvim";
      VISUAL = "nvim";
    };

    programs.nixvim = lib.mkMerge [
      {
        enable = true;
        viAlias = true;
        vimAlias = true;

        nixpkgs = {
          config.allowUnfree = true;
          source = inputs.nixpkgs-unstable;
        };

        imports =
          [
            ./config
            ./config/plugins/core
          ]
          ++ lib.concatMap (
            name:
            lib.optional
              (cfg.groups.${name} && !(cfg.minimal && name == "lang"))
              groupPaths.${name}
          ) groupOrder
          ++ lib.optional hasTmux ./config/plugins/editor/vim-tmux-navigator.nix
          # A server only needs the language support it actually edits: Nix
          # (nixd, statix, nixfmt, deadnix) and shell (bashls, shfmt). The full
          # lang group would pull in clang-tools, eslint, prettier, ruff,
          # stylua, yamlfmt and friends for languages that are disabled anyway.
          ++ lib.optionals (cfg.groups.lang && cfg.minimal) [
            ./config/plugins/lang/nix.nix
            ./config/plugins/lang/shell.nix
          ]
          ++ lib.optionals (!cfg.minimal) [
            ./config/plugins/lsp/devenv.nix
          ]
          ++ lib.optionals cfg.servers.ansiblels [
            ./config/plugins/lang/ansible.nix
          ];

        plugins = lib.mapAttrs (name: enabled: {
          enable = lib.mkForce enabled;
        }) cfg.plugins;

        lsp.servers = lib.mapAttrs (name: enabled: {
          enable = lib.mkForce enabled;
        }) cfg.lspServers;
      }
      {
        # nixd is the Nix language server. `nixpkgs.expr` gives it the package
        # set, which is what makes `pkgs.` completion work; without it nixd
        # only offers syntax-level help.
        lsp.servers.nixd.config.settings.nixd.nixpkgs.expr = "import ${pkgs.path} { }";
      }
      (lib.mkIf (!cfg.minimal) {
        # Option completion (`services.`, `workstation.`, HM `programs.`) needs
        # nixd to evaluate the whole options tree, which peaks well above 1 GiB.
        # That is fine on the workstation but OOMs the 3 GiB server VMs, so it
        # stays in the full profile only.
        lsp.servers.nixd.config.settings.nixd.options = {
          nixos.expr = ''(builtins.getFlake "${self.outPath}").nixosConfigurations.${hostAttr}.options'';
          home-manager.expr = ''(builtins.getFlake "${self.outPath}").homeConfigurations.${hostAttr}.options'';
        };
      })
      (lib.mkIf cfg.minimal {
        version.enableNixpkgsReleaseCheck = false;
        colorschemes.catppuccin.enable = lib.mkForce false;

        # Markdown tooling belongs to the full profile: marksman, the typos
        # spell LSP, the preview plugin, and the deno_fmt/markdownlint
        # formatter/linter. deno is not installed on the servers anyway, so
        # writing a .md file there just produced a formatter timeout.
        lsp.servers.typos_lsp.enable = lib.mkForce false;

        # Plugins that only make sense in the full desktop profile:
        #  - treesitter: grammars are a large closure; fall back to regex hl
        #  - gitsigns: no git gutter needed on a server
        #  - nix-develop: flakes/direnv cover the server workflow
        plugins = {
          treesitter.enable = lib.mkForce false;
          gitsigns.enable = lib.mkForce false;
          nix-develop.enable = lib.mkForce false;
        };

        # Clipboard is OSC52 on servers (see below), so wl-clipboard is dead
        # weight there.
        clipboard.providers.wl-copy.enable = lib.mkForce false;

        # Headless/VM terminals usually have no nerd font, so the custom sign
        # glyphs in settings.nix render as unknown boxes. Use plain letters and
        # show the diagnostic message inline instead.
        extraConfigLua = lib.mkAfter ''
          for name, letter in pairs({
            DiagnosticSignError = "E",
            DiagnosticSignWarn = "W",
            DiagnosticSignInfo = "I",
            DiagnosticSignHint = "H",
          }) do
            vim.fn.sign_define(name, { text = letter, texthl = name })
          end

          vim.diagnostic.config({
            virtual_text = { spacing = 2, prefix = "" },
            severity_sort = true,
          })

          -- A headless server has no Wayland/X11 session, so wl-copy/xclip
          -- never register as clipboard providers. Fall back to OSC52.
          local osc52 = require("vim.ui.clipboard.osc52")
          vim.g.clipboard = {
            name = "osc52",
            copy = { ["+"] = osc52.copy("+"), ["*"] = osc52.copy("*") },
            paste = { ["+"] = osc52.paste("+"), ["*"] = osc52.paste("*") },
          }
        '';
      })
    ];
  };
}
