{ ... }:
{
  flake.modules.homeManager.fish =
    {
      config,
      pkgs,
      lib,
      isServer ? false,
      ...
    }:
    {
      programs.fish = {
        enable = true;

        plugins = [
          {
            name = "fifc";
            src = pkgs.fetchFromGitHub {
              owner = "gazorby";
              repo = "fifc";
              rev = "20579faae44b971837af843cbe21948f712746bd";
              hash = "sha256-t5UM9b9SS0dmiywkhPo44N/Pg80X606g3Cenl5rdC6w=";
            };
          }
          {
            name = "opencode";
            src = pkgs.fetchFromGitHub {
              owner = "asim-tahir";
              repo = "opencode.fish";
              rev = "70d1d3c9ef209e6fe6761d9cc4214b13e4fc911e";
              hash = "sha256-tRoxjl0Ia2BEpwG0TfxpVACrQ3gBgjlQ+st2hIUqjDQ=";
            };
          }
        ];

        functions.clear-and-redraw = ''
          clear
          commandline -f repaint
        '';

        shellAliases = {
          # Overrides
          ls = "eza -1 --icons=auto";
          ll = "eza -lha --icons=auto --sort=name --group-directories-first";
          la = "eza -la";
          lt = "eza --icons=auto --tree";
          cat = "bat --theme=base16";
          grep = "grep --color=auto";
          find = "fd";
          top = "btop";
          vim = "nvim";
          vi = "nvim";

          # Extras
          type = "type -a";
          rss = "eilmeldung";
          clear = "printf '\\033[2J\\033[3J\\033[1;1H'";
          q = "qs -c ii";
          down360 = "down 360";
          down480 = "down 480";
          down720 = "down 720";
          down1080 = "down 1080";
          rm = "trash -d";
          cd = "z";
          cp = "cp -r";
          c = "clear";
          l = "eza -lh --icons=auto";
          ld = "eza -lhD --icons=auto";
          vc = "code";
          fastfetch = "fastfetch --logo-type kitty";
          ".." = "cd ..";
          "..." = "cd ../..";
          ".3" = "cd ../../..";
          ".4" = "cd ../../../..";
          ".5" = "cd ../../../../..";
          mkdir = "mkdir -p";
          grub-update = "sudo grub-mkconfig -o /boot/grub/grub.cfg";
        };

        shellAbbrs = {
          gc = "sudo nixos-rebuild boot --flake .#shin";
          gu = "sudo nixos-rebuild boot --flake .#erebos";
          cz = "czkawka";
        };

        interactiveShellInit = ''
          set -g fish_key_bindings fish_vi_key_bindings
          set -gx fifc_editor nvim
          # fifc rebinds Tab/Shift-Tab to plain down/up; restore fzf's
          # multi-selection toggle (Ctrl-Space still toggles).
          # --ignore-case: fzf smart-case turns case-sensitive once a path has
          # an uppercase letter (e.g. /Media/g would not match /Media/Games/).
          set -g fifc_custom_fzf_opts --ignore-case '--bind=tab:toggle+down,shift-tab:toggle+up'
          # fifc's fd source hides dot-directories unless explicitly included.
          set -g fifc_fd_opts --hidden
          set -gx MANPAGER "nvim +Man!"

          # Custom functions
          function cur_wall
              noctalia msg wallpaper-get
          end
          function tmux-set
              if set -q NO_TMUX
                  return
              end
              if set -q TMUX
                  return
              end
              if test "$XDG_SESSION_TYPE" = tty
                  return
              end
              if test -f ~/.local/state/tmux_last_session
                  set last_choice (string collect < ~/.local/state/tmux_last_session)
              end
              set sessions (tmux ls -F '#S' 2>/dev/null)
              if not set -q TMUX
                  switch (count $sessions)
                      case 0
                          tmux new -As main
                      case '*'
                          tmux attach -t "$last_choice"; or tmux new -s "$last_choice"
                  end
              end
          end
          function tuios-set
              if set -q NO_TMUX
                  return
              end
              if test "$TUIOS_ENV" = 1
                  return
              end
              if set -q TMUX
                  return
              end
              if test "$XDG_SESSION_TYPE" = tty
                  return
              end
              if not command -q tuios
                  return
              end
              tuios attach main -c
          end
          function help
              if test (count $argv) -eq 0
                  echo "Usage: helpv <command> [arguments...]"
                  return 1
              end
              $argv --help ^/dev/stdout | nvim -R -c "set filetype=man" -
          end
          function venv
              if test -z "$argv[1]"
                  echo "Usage: venv /path/to/venv"
                  return 1
              end
              set venv_path (realpath $argv[1])
              if not test -f "$venv_path/bin/activate.fish"
                  echo "Invalid venv: $venv_path"
                  return 1
              end
              if functions -q deactivate
                  deactivate
              end
              source "$venv_path/bin/activate.fish"
              echo $venv_path >~/.config/fish/venv_state
          end
          function venvoff
              set -eU VENV_PATH
              deactivate
          end
          function down
              set quality $argv[1]
              set args $argv[2..-1]
              yt-dlp -S "res:$quality" -- $args
          end
          function mp4
              yt-dlp $argv[1] -o "$argv[2].mp4"
          end

          # Bindings
          bind -M insert jj 'set fish_bind_mode default; commandline -f repaint-mode'
          bind -M insert \cf clear-and-redraw
          bind \cf clear-and-redraw

          # PATH
          set -gx PATH $HOME/.local/bin $HOME/go/bin $HOME/.cargo/bin $PATH
          set -gx TODO_DIR /Media/Docs/notes/TODO
          set -gx TODO_FILE "$TODO_DIR/todo.txt"
          set -gx DONE_FILE "$TODO_DIR/done.txt"
          set UV_LINK_MODE copy
          set -g fish_greeting

          # Source secrets (not tracked by git)
          if test -f ~/.config/fish/secrets.fish
              source ~/.config/fish/secrets.fish
          end

          # Init integrations
          starship init fish | source
          direnv hook fish | source
          zoxide init fish | source
          ${lib.optionalString (!isServer) ''
            atuin init fish --disable-up-arrow | source
            bind k _atuin_search
            bind \cr _atuin_search
            bind -M insert \cr _atuin_search
          ''}

          ${lib.optionalString (!isServer) ''
            # Auto-start tmux (disabled)
            # tmux-set
            tuios-set
          ''}

          # fzf colors from noctalia
          function _reload_fzf_colors --on-variable _fzf_colors_reload
              if test -f ~/.config/fzf/fzf-colors.fish
                  source ~/.config/fzf/fzf-colors.fish
              end
          end
          if test -f ~/.config/fzf/fzf-colors.fish
              source ~/.config/fzf/fzf-colors.fish
          end

          # Colors
          set fish_color_command yellow --bold
          set fish_color_quote magenta
          set fish_color_redirection yellow
          set fish_color_error blue
          set fish_color_valid_path white --bold
        '';
      };

      home.sessionVariables = {
        EDITOR = "nvim";
        VISUAL = "nvim";
        KUBE_EDITOR = "nvim";
      };

      programs.starship = {
        enable = true;
        enableFishIntegration = true;
      };

      xdg.configFile = {
        "fish/completions/magick.sh.fish" = {
          source = ../config/fish/completions/magick.sh.fish;
          force = true;
        };
        "fish/completions/recent_files.sh.fish" = {
          source = ../config/fish/completions/recent_files.sh.fish;
          force = true;
        };
      };

      # Remove files Fisher installed imperatively before plugins moved to
      # programs.fish.plugins. The custom completions above replace their old
      # hash-tracked copies via force = true.
      home.activation.removeFisherArtifacts = lib.hm.dag.entryBefore [ "linkGeneration" ] ''
        fish_config="$HOME/.config/fish"
        run rm -f $VERBOSE_ARG \
          "$fish_config/fish_plugins" \
          "$fish_config/conf.d/fifc.fish" \
          "$fish_config/conf.d/opencode.fish" \
          "$fish_config/completions/fifc.fish" \
          "$fish_config/completions/opencode.fish" \
          "$fish_config/completions/fisher.fish" \
          "$fish_config/completions/.magick.sh.fish.hash" \
          "$fish_config/completions/.recent_files.sh.fish.hash" \
          "$fish_config/functions/fisher.fish" \
          "$fish_config/functions/fifc.fish" \
          "$fish_config/functions/_opencode.init.fish" \
          "$fish_config"/functions/_fifc*.fish
      '';
    }
  ;
}
