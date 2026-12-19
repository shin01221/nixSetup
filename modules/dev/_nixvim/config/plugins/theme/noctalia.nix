{ pkgs, ... }:
{
  extraPlugins = [ pkgs.vimPlugins.base16-nvim ];

  extraConfigLuaPost = ''
    do
      local config_dir = vim.fn.stdpath("config")
      package.path = config_dir .. "/lua/?.lua;" .. config_dir .. "/lua/?/init.lua;" .. package.path

      -- The toggle survives restarts by storing the last choice in the state
      -- dir (`:NoctaliaTheme off` used to only last for the current process).
      local state_file = vim.fn.stdpath("state") .. "/noctalia-theme"

      local function read_state()
        local ok, lines = pcall(vim.fn.readfile, state_file)
        if not ok then
          return true
        end
        return lines[1] ~= "off"
      end

      local function write_state(on)
        pcall(vim.fn.mkdir, vim.fn.stdpath("state"), "p")
        pcall(vim.fn.writefile, { on and "on" or "off" }, state_file)
      end

      local enabled = read_state()
      local signal = vim.uv.new_signal()

      local function is_base16(name)
        return name ~= nil and name:match("^base16") ~= nil
      end

      local initial_colorscheme = vim.g.colors_name
      if not initial_colorscheme or initial_colorscheme == "" or is_base16(initial_colorscheme) then
        initial_colorscheme = "catppuccin"
      end
      local saved_colorscheme = initial_colorscheme

      vim.api.nvim_create_autocmd("ColorScheme", {
        callback = function()
          local name = vim.g.colors_name
          if name and name ~= "" and not is_base16(name) then
            saved_colorscheme = name
          end
        end,
      })

      local bufferline_highlights = {
        background = { fg = "base04", bg = "base00" },
        buffer = { fg = "base04", bg = "base00" },
        buffer_visible = { fg = "base05", bg = "base01" },
        buffer_selected = { fg = "base07", bg = "base02", bold = true },
        fill = { fg = "base03", bg = "base00" },
        separator = { fg = "base00", bg = "base00" },
        separator_visible = { fg = "base01", bg = "base00" },
        separator_selected = { fg = "base02", bg = "base02" },
        indicator_selected = { fg = "base0D", bg = "base02" },
        close_button = { fg = "base04", bg = "base00" },
        close_button_visible = { fg = "base05", bg = "base01" },
        close_button_selected = { fg = "base08", bg = "base02" },
        modified = { fg = "base09", bg = "base00" },
        modified_visible = { fg = "base09", bg = "base01" },
        modified_selected = { fg = "base09", bg = "base02" },
        numbers = { fg = "base04", bg = "base00" },
        numbers_visible = { fg = "base05", bg = "base01" },
        numbers_selected = { fg = "base05", bg = "base02", bold = true },
        diagnostic = { fg = "base04", bg = "base00" },
        diagnostic_visible = { fg = "base04", bg = "base01" },
        diagnostic_selected = { fg = "base05", bg = "base02" },
        error = { fg = "base08", bg = "base00" },
        error_visible = { fg = "base08", bg = "base01" },
        error_selected = { fg = "base08", bg = "base02" },
        error_diagnostic = { fg = "base08", bg = "base00" },
        error_diagnostic_visible = { fg = "base08", bg = "base01" },
        error_diagnostic_selected = { fg = "base08", bg = "base02" },
        warning = { fg = "base0A", bg = "base00" },
        warning_visible = { fg = "base0A", bg = "base01" },
        warning_selected = { fg = "base0A", bg = "base02" },
        warning_diagnostic = { fg = "base0A", bg = "base00" },
        warning_diagnostic_visible = { fg = "base0A", bg = "base01" },
        warning_diagnostic_selected = { fg = "base0A", bg = "base02" },
        info = { fg = "base0C", bg = "base00" },
        info_visible = { fg = "base0C", bg = "base01" },
        info_selected = { fg = "base0C", bg = "base02" },
        info_diagnostic = { fg = "base0C", bg = "base00" },
        info_diagnostic_visible = { fg = "base0C", bg = "base01" },
        info_diagnostic_selected = { fg = "base0C", bg = "base02" },
        hint = { fg = "base0B", bg = "base00" },
        hint_visible = { fg = "base0B", bg = "base01" },
        hint_selected = { fg = "base0B", bg = "base02" },
        hint_diagnostic = { fg = "base0B", bg = "base00" },
        hint_diagnostic_visible = { fg = "base0B", bg = "base01" },
        hint_diagnostic_selected = { fg = "base0B", bg = "base02" },
        duplicate = { fg = "base03", bg = "base00" },
        duplicate_visible = { fg = "base03", bg = "base01" },
        duplicate_selected = { fg = "base03", bg = "base02" },
        pick = { fg = "base08", bg = "base00", bold = true },
        pick_visible = { fg = "base08", bg = "base01", bold = true },
        pick_selected = { fg = "base08", bg = "base02", bold = true },
        trunc_marker = { fg = "base04", bg = "base00" },
        tab = { fg = "base04", bg = "base00" },
        tab_selected = { fg = "base07", bg = "base02", bold = true },
        tab_close = { fg = "base04", bg = "base00" },
        group_separator = { fg = "base03", bg = "base00" },
        group_label = { fg = "base00", bg = "base03" },
      }

      local function highlight_name(name)
        return "BufferLine" .. name:gsub("_(.)", string.upper):gsub("^%l", string.upper)
      end

      local function set_bufferline_highlights()
        local colors_ok, base16 = pcall(require, "base16-colorscheme")
        if not colors_ok or not base16.colors then
          return
        end

        local colors = base16.colors
        local config_ok, bufferline_config = pcall(require, "bufferline.config")
        local config_highlights = config_ok and bufferline_config.highlights or nil

        for name, spec in pairs(bufferline_highlights) do
          local fg, bg = colors[spec.fg], colors[spec.bg]
          local hl = { fg = fg, bg = bg }
          if spec.bold ~= nil then
            hl.bold = spec.bold
          end
          vim.api.nvim_set_hl(0, highlight_name(name), hl)

          if config_highlights and config_highlights[name] then
            local entry = config_highlights[name]
            entry.fg = fg
            entry.bg = bg
            if spec.bold ~= nil then
              entry.bold = spec.bold
            end
          end
        end
      end

      -- base16 does not define which-key or noice groups, so explicit colors
      -- from the previous colorscheme (or its integration) stay on screen.
      local plugin_highlights = {
        WhichKey = { fg = "base05" },
        WhichKeyGroup = { fg = "base0D" },
        WhichKeyDesc = { fg = "base0E" },
        WhichKeySeparator = { fg = "base03" },
        WhichKeyValue = { fg = "base03" },
        WhichKeyBorder = { fg = "base03", bg = "base00" },
        NoiceCmdline = { fg = "base05" },
        NoiceCmdlineIcon = { fg = "base0D" },
        NoiceCmdlineIconSearch = { fg = "base0A" },
        NoiceCmdlinePopup = { fg = "base05", bg = "base00" },
        NoiceCmdlinePopupBorder = { fg = "base0D", bg = "base00" },
        NoiceCmdlinePopupBorderSearch = { fg = "base0A", bg = "base00" },
        NoiceCmdlinePopupTitle = { fg = "base0D", bg = "base00" },
        NoiceConfirm = { fg = "base05", bg = "base00" },
        NoiceConfirmBorder = { fg = "base0D", bg = "base00" },
        NoiceMini = { fg = "base04", bg = "base00" },
        NoiceFormatProgressDone = { fg = "base05", bg = "base0D" },
        NoiceFormatProgressTodo = { fg = "base04", bg = "base02" },
        TroubleText = { fg = "base0B" },
        TroubleCount = { fg = "base0E", bg = "base01" },
        TroubleNormal = { fg = "base05", bg = "base00" },
        TroubleNormalNC = { fg = "base05", bg = "base00" },
        GitSignsAdd = { fg = "base0B" },
        GitSignsChange = { fg = "base0A" },
        GitSignsDelete = { fg = "base08" },
        GitSignsTopdelete = { fg = "base08" },
        GitSignsChangedelete = { fg = "base09" },
        GitSignsUntracked = { fg = "base0C" },
        GitSignsCurrentLineBlame = { fg = "base03" },
        GitSignsAddPreview = { fg = "base0B" },
        GitSignsDeletePreview = { fg = "base08" },
        GitSignsAddInline = { fg = "base00", bg = "base0B", bold = true },
        GitSignsDeleteInline = { fg = "base00", bg = "base08", bold = true },
        GitSignsChangeInline = { fg = "base00", bg = "base0D", bold = true },
        GitSignsDeleteVirtLn = { fg = "base08" },
        GitSignsNoEOLPreview = { fg = "base0A" },
      }

      -- Plugin defaults, restored before the previous colorscheme is reapplied
      -- so schemes without their own integration still look right.
      local plugin_highlight_defaults = {
        WhichKey = { link = "NormalFloat" },
        WhichKeyGroup = { link = "Keyword" },
        WhichKeyDesc = { link = "Identifier" },
        WhichKeySeparator = { link = "Comment" },
        WhichKeyValue = { link = "Comment" },
        WhichKeyBorder = { link = "FloatBorder" },
        NoiceCmdline = { link = "MsgArea" },
        NoiceCmdlineIcon = { link = "DiagnosticSignInfo" },
        NoiceCmdlineIconSearch = { link = "DiagnosticSignWarn" },
        NoiceCmdlinePopup = { link = "Normal" },
        NoiceCmdlinePopupBorder = { link = "DiagnosticSignInfo" },
        NoiceCmdlinePopupBorderSearch = { link = "DiagnosticSignWarn" },
        NoiceCmdlinePopupTitle = { link = "DiagnosticSignInfo" },
        NoiceConfirm = { link = "Normal" },
        NoiceConfirmBorder = { link = "DiagnosticSignInfo" },
        NoiceMini = { link = "MsgArea" },
        NoiceFormatProgressDone = { link = "Search" },
        NoiceFormatProgressTodo = { link = "CursorLine" },
        TroubleText = { link = "Normal" },
        TroubleCount = { link = "TabLineSel" },
        TroubleNormal = { link = "NormalFloat" },
        TroubleNormalNC = { link = "NormalFloat" },
        GitSignsAdd = { link = "DiffAdd" },
        GitSignsChange = { link = "DiffChange" },
        GitSignsDelete = { link = "DiffDelete" },
        GitSignsTopdelete = { link = "GitSignsDelete" },
        GitSignsChangedelete = { link = "GitSignsChange" },
        GitSignsUntracked = { link = "GitSignsAdd" },
        GitSignsCurrentLineBlame = { link = "NonText" },
        GitSignsAddPreview = { link = "DiffAdd" },
        GitSignsDeletePreview = { link = "DiffDelete" },
        GitSignsAddInline = { link = "TermCursor" },
        GitSignsDeleteInline = { link = "TermCursor" },
        GitSignsChangeInline = { link = "TermCursor" },
        GitSignsDeleteVirtLn = { link = "DiffDelete" },
        GitSignsNoEOLPreview = { link = "DiffNoEOL" },
      }

      local function set_plugin_highlights()
        local colors_ok, base16 = pcall(require, "base16-colorscheme")
        if not colors_ok or not base16.colors then
          return
        end
        local colors = base16.colors
        for group, spec in pairs(plugin_highlights) do
          local hl = {}
          if spec.fg then
            hl.fg = colors[spec.fg]
          end
          if spec.bg then
            hl.bg = colors[spec.bg]
          end
          if spec.bold ~= nil then
            hl.bold = spec.bold
          end
          vim.api.nvim_set_hl(0, group, hl)
        end
      end

      local function reset_plugin_highlights()
        for group, hl in pairs(plugin_highlight_defaults) do
          vim.api.nvim_set_hl(0, group, hl)
        end
      end

      -- base16 does not define the TinyInline* groups either, and the plugin
      -- rebuilds them from Diagnostic* on ColorScheme, which is suppressed
      -- while the dynamic theme loads. Rebuild them once base16 is in place.
      local function refresh_tiny_diagnostics()
        local tiny_ok, tiny = pcall(require, "tiny-inline-diagnostic")
        if tiny_ok and tiny.config then
          pcall(tiny.change)
        end
      end

      local function restore_bufferline_highlights()
        local config_ok, bufferline_config = pcall(require, "bufferline.config")
        local highlights_ok, bufferline_hl = pcall(require, "bufferline.highlights")
        if not config_ok or not highlights_ok then
          return
        end

        local preferences = bufferline_config.update_highlights()
        for _, spec in pairs(preferences.highlights or {}) do
          if type(spec) == "table" then
            spec.default = false
          end
        end
        bufferline_hl.set_all(preferences)
      end

      local function sync_bufferline_icons()
        local highlights_ok, bufferline_hl = pcall(require, "bufferline.highlights")
        if highlights_ok then
          bufferline_hl.reset_icon_hl_cache()
        end

        local selected = vim.api.nvim_get_hl(0, { name = "BufferLineBufferSelected" }).bg
        local visible = vim.api.nvim_get_hl(0, { name = "BufferLineBufferVisible" }).bg
        local inactive = vim.api.nvim_get_hl(0, { name = "BufferLineBackground" }).bg

        for _, name in ipairs(vim.fn.getcompletion("BufferLineMiniIcons", "highlight")) do
          local hl = vim.api.nvim_get_hl(0, { name = name })
          local base = name:gsub("^BufferLine", ""):gsub("Selected$", ""):gsub("Visible$", "")
          local base_hl = vim.api.nvim_get_hl(0, { name = base, link = false })
          if base_hl.fg then
            hl.fg = base_hl.fg
          end
          if name:match("Selected$") then
            hl.bg = selected
          elseif name:match("Visible$") then
            hl.bg = visible
          else
            hl.bg = inactive
          end
          vim.api.nvim_set_hl(0, name, hl)
        end
      end

      local function apply()
        package.loaded["matugen"] = nil

        local previous_ignore = vim.o.eventignore
        vim.o.eventignore = previous_ignore == "" and "ColorScheme" or previous_ignore .. ",ColorScheme"
        local ok, matugen = pcall(require, "matugen")
        if ok then
          pcall(matugen.setup)
        end
        vim.o.eventignore = previous_ignore

        if not ok then
          return false
        end

        if _G.__matugen_signal then
          _G.__matugen_signal:stop()
          _G.__matugen_signal:close()
          _G.__matugen_signal = nil
        end

        vim.g.colors_name = "base16"
        set_bufferline_highlights()
        set_plugin_highlights()
        refresh_tiny_diagnostics()
        sync_bufferline_icons()
        if package.loaded["lualine"] then
          local lualine_ok, lualine = pcall(require, "lualine")
          if lualine_ok then
            lualine.setup()
          end
        end
        return true
      end

      local function on_signal()
        if enabled then
          apply()
        end
      end

      local function enable()
        enabled = true
        write_state(true)
        vim.g.noctalia_theme_enabled = true
        signal:start("sigusr1", vim.schedule_wrap(on_signal))
        apply()
      end

      local function disable()
        enabled = false
        write_state(false)
        vim.g.noctalia_theme_enabled = false
        signal:stop()

        local restore = saved_colorscheme
        if not restore or restore == "" or is_base16(restore) then
          restore = "catppuccin"
        end
        reset_plugin_highlights()
        pcall(vim.cmd, "colorscheme " .. restore)
        restore_bufferline_highlights()
        sync_bufferline_icons()

        if package.loaded["lualine"] then
          local lualine_ok, lualine = pcall(require, "lualine")
          if lualine_ok then
            lualine.setup()
          end
        end
      end

      local function toggle()
        if enabled then
          disable()
        else
          enable()
        end
        vim.notify("Noctalia theme: " .. (enabled and "on" or "off"), vim.log.levels.INFO)
      end

      vim.api.nvim_create_user_command("NoctaliaTheme", function(opts)
        if opts.args == "on" then
          if not enabled then
            enable()
          end
        elseif opts.args == "off" then
          if enabled then
            disable()
          end
        else
          toggle()
        end
      end, {
        nargs = "?",
        complete = function()
          return { "on", "off" }
        end,
        desc = "Toggle the Noctalia dynamic Neovim theme",
      })

      if enabled then
        vim.g.noctalia_theme_enabled = true
        signal:start("sigusr1", vim.schedule_wrap(on_signal))
        apply()
      else
        vim.g.noctalia_theme_enabled = false
      end
    end
  '';
}
