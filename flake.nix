{
  description = "jgt system flake";

  inputs = {
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-darwin.url = "github:nix-darwin/nix-darwin/master";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";
    nix-homebrew.url = "github:zhaofengli/nix-homebrew";
  };

  outputs = inputs@{ self, nix-darwin, nixpkgs, nix-homebrew, homebrew-core, homebrew-cask, home-manager }:
  let
    configuration = { lib, pkgs, ... }: {
      # List packages installed in system profile. To search by name, run:
      # $ nix-env -qaP | grep wget
      environment = {
        shells = [ pkgs.zsh ];

        systemPackages =
          let
            voice2txt = pkgs.writeShellScriptBin "voice2txt" ''
              set -euo pipefail

              MODEL="''${WHISPER_MODEL:-$HOME/.cache/whisper/ggml-base.en.bin}"

              WAV="$(mktemp -t nvim-voice.XXXXXX).wav"
              WAV16="$(mktemp -t nvim-voice.XXXXXX).16k.wav"
              trap 'rm -f "$WAV" "$WAV16"' EXIT

              # Record until silence:
              #  - start when sound appears
              #  - stop after 1.5s of silence
              # These thresholds are much more forgiving than before.
              rec -q -c 1 -b 16 "$WAV" silence 1 0.2 2% 1 1.5 2%

              # Always resample to 16k for whisper
              ${pkgs.sox}/bin/sox "$WAV" -r 16000 -c 1 -b 16 "$WAV16"

              ${pkgs.whisper-cpp}/bin/whisper-cli -m "$MODEL" -f "$WAV16" -nt 2>/dev/null \
                | tr '\n' ' ' \
                | sed 's/[[:space:]]\+/ /g; s/^ *//; s/ *$//'
            '';

            voiceModel = pkgs.writeShellScriptBin "voice-model" ''
              set -euo pipefail
              mkdir -p "$HOME/.cache/whisper"
              OUT="$HOME/.cache/whisper/ggml-base.en.bin"

              if [ -f "$OUT" ]; then
                echo "Model already present: $OUT"
                exit 0
              fi

              echo "Downloading base.en model to: $OUT"
              ${pkgs.curl}/bin/curl -L \
                -o "$OUT" \
                "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en.bin"
              echo "Done."
            '';
          in
          with pkgs; [
            claude-code
            cloc
            curl
            git-crypt
            gh
            gnupg
            google-chrome
            httpie
            iterm2
            jq
            pam-reattach
            pinentry-curses
            qbittorrent
            ripgrep
            spotify
            telegram-desktop
            tree
            whisper-cpp
            sox
            voice2txt
            voiceModel
          ];

        variables = {
          HOMEBREW_NO_ANALYTICS = "1";
        };
      };

      nix = {
        gc.automatic = true;
        linux-builder = {
          enable = true;
          # Recreate the VM disk on every service restart. The persistent
          # image has corrupted its /etc state more than once, breaking all
          # logins (PAM) and with them remote builds; a fresh disk per start
          # makes that impossible, at the cost of the VM's store cache.
          ephemeral = true;
          systems = [ "x86_64-linux" "aarch64-linux" ];
          supportedFeatures = [ "benchmark" "big-parallel" "kvm" "nixos-test" ];
          config = { lib, ... }: {
            boot.binfmt.emulatedSystems = [ "x86_64-linux" ];
            virtualisation = {
              cores = 4;
              memorySize = lib.mkForce 8192;
              # 100 GB sparse; the default 20 GB fills up mid-build on large
              # Haskell closures. With ephemeral = true a size change takes
              # effect on the next service restart.
              diskSize = lib.mkForce 102400;
            };
          };
        };
        optimise.automatic = true;
        settings = {
          experimental-features = [ "nix-command" "flakes" ];
          substituters = [
            "https://cache.nixos.org"
            "https://supercede.cachix.org"
          ];
          trusted-public-keys = [
            "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
            "supercede.cachix.org-1:diZdaGhUv7f76MWjVY+LNfaZw97dlat8soFLlHYnbm4="
          ];
          netrc-file = "/etc/nix/netrc";
        };
      };

      imports = [
        nix-homebrew.darwinModules.nix-homebrew
        inputs.home-manager.darwinModules.home-manager
      ];

      home-manager.users.jgt = { config, pkgs, ... }:
        let
          catppuccinProcessCompose = pkgs.fetchFromGitHub {
            owner = "catppuccin";
            repo  = "process-compose";
            rev   = "b0c48aa07244a8ed6a7d339a9b9265a3b561464d";
            hash  = "sha256-uqJR9OPrlbFVnWvI3vR8iZZyPSD3heI3Eky4aFdT0Qo=";
          };
        in
        {

          home = {
            sessionVariables = {
              EDITOR = "nvim";
              VISUAL = "nvim";
            };
            stateVersion = "24.11";
          };

          programs = {
            aerospace = {
              enable = true;
              launchd.enable = true;
              settings.start-at-login = true;
            };

            dircolors.enable = true;

            direnv = {
              enable = true;
              nix-direnv.enable = true;
            };

            fzf.enable = true;

            delta = {
              enable = true;
              options = {
                features = "side-by-side line-numbers";
                navigate = true;
                light = false;
              };
            };

            git = {
              enable = true;
              package = pkgs.gitFull;
              signing.format = null;
              settings = {
                alias = {
                  st = "status";
                  co = "checkout";
                  ci = "commit";
                  dc = "diff --cached";
                  aa = "add --all";
                  sl = ''
                    !git log --graph --decorate \
                      --pretty=format:'%C(yellow)%h%Cblue%d%Creset %s %C(white)%an, %ar%Creset' \
                      "$@"
                  '';
                };
                color.ui = "auto";
                commit.gpgsign = true;
                core = {
                  autocrlf = "input";
                  editor = "nvim";
                };
                fetch.prune = true;
                gpg.format = "ssh";
                init.defaultBranch = "master"; # Pretty fucking Orwellian…
                pull.rebase = true;
                push.autoSetupRemote = true;
                rebase.autoStash = true;
                tag.gpgsign = true;
                user = {
                  email = "jezen@jezenthomas.com";
                  name = "Jezen Thomas";
                  signingkey = "~/.ssh/id_ed25519.pub";
                };
              };
              ignores = [
                ".claude"
                "*.DS_Store"
                "*.db"
                ".envrc"
                "Claude.md"
                "dist"
                "elm-stuff"
                "node_modules"
              ];
            };

            gpg.enable = true;

            neovim = {
              enable = true;
              defaultEditor = true;
              viAlias = true;
              vimAlias = true;
              withRuby = false;
              withPython3 = false;
              plugins =
                let
                  vim-syntax-shakespeare = pkgs.vimUtils.buildVimPlugin {
                    pname = "vim-syntax-shakespeare";
                    version = "0-unstable-2025-09-30";
                    src = pkgs.fetchFromGitHub {
                      owner = "pbrisbin";
                      repo  = "vim-syntax-shakespeare";
                      rev   = "9d8225811f896194a7ef470e15719dd2e9c7036f";
                      sha256 = "sha256-zAp9eKo8MZkAPI4QfLX60acZm+nyU78mccN8310jVm8=";
                    };
                  };
                in
                  with pkgs.vimPlugins; [
                    plenary-nvim
                    tabular
                    telescope-fzf-native-nvim
                    telescope-nvim
                    vim-fugitive
                    vim-syntax-shakespeare
                    vim-commentary
                  ];

              extraConfig = ''
                set ruler
                set wrap
                set linebreak
                set showbreak=↪
                set scrolloff=5
                set noerrorbells
                set wildmenu
                set showcmd
                set list
                set clipboard=unnamed
                set et
                set tabstop=2
                set shiftwidth=2
                set backspace=indent,eol,start
                set nobackup
                set nowb
                set noswapfile
                set encoding=utf-8 nobomb
                set nojoinspaces
                set splitbelow
                set splitright
                set lcs=tab:▸\ ,extends:❯,precedes:❮,nbsp:.,trail:·,eol:¬

                " Highlight VCS conflict markers
                match ErrorMsg '^\(<\|=\|>\)\{7\}\([^=].\+\)\?$'

                let mapleader="\<space>"

                " Voice dictation (Whisper): press <leader>v, speak, pause; inserts transcript at cursor.
                function! VoiceDictateInsert()
                  let l:txt = system("voice2txt")
                  if v:shell_error != 0
                    echoerr "voice2txt failed"
                    return
                  endif

                  " trim trailing whitespace (no regex quotes needed)
                  let l:txt = trim(l:txt)

                  if empty(l:txt)
                    return
                  endif

                  execute "normal! i" . l:txt
                endfunction

                nnoremap <silent> <leader>v :call VoiceDictateInsert()<CR>

                " Fast saving (also cleans trailing whitespace)
                nnoremap <leader>w mz:keeppatterns %s/\s\+$//e<CR>`z:update<CR>

                " Save as super user (also cleans trailing whitespace)
                noremap <leader>W mz:keeppatterns silent! %s/\s\+$//<CR>`z:w !sudo tee % > /dev/null<CR>

                " Fast quit
                nmap <leader>q :q<cr>

                " Jump to first character or column
                noremap <silent> H :call FirstCharOrFirstCol()<cr>
                " Jump to end of line
                noremap L $

                " Keep search matches in middle of window
                nnoremap n nzzzv
                nnoremap N Nzzzv

                " Same when jumping
                nnoremap <c-o> <c-o>zz

                " Don't move on *
                nnoremap * :let @/ = '\V\<'.escape(expand('<cword>'), '\').'\>'<CR>:set hlsearch<CR>

                " live grep for the word under the cursor
                nnoremap ° <cmd>lua require('telescope.builtin').live_grep{ default_text = vim.fn.expand('<cword>') }<CR>

                set showmatch  " Show matching bracket when under cursor
                set hlsearch   " Highlight search results
                set ignorecase " Ignore case when searching
                set smartcase  " Case-sensitive if pattern includes uppercase
                set incsearch  " Highlight dynamically while typing

                function! FirstCharOrFirstCol()
                  let current_col = virtcol('.')
                  normal ^
                  let first_char = virtcol('.')
                  if current_col <= first_char
                    normal 0
                  endif
                endfunction

                " Toggle alternate buffer
                nnoremap <leader><leader> <c-^>

                iabbrev ldis ಠ_ಠ
                iabbrev lsir ಠ_ರೃ
                iabbrev lhap ツ
                iabbrev fliptable （╯°□°）╯ ┻━┻
                iabbrev *shrug* ¯\_(ツ)_/¯
                iabbrev herewego ᕕ( ᐛ )ᕗ
                iabbrev dealwithit (⌐■_■)
                iabbrev lenny ( ͡° ͜ʖ ͡°)

                " Telescope configuration (Vimscript style)
                nnoremap <leader>t :Telescope find_files<CR>
                nnoremap <leader>fg :Telescope live_grep<CR>
                nnoremap <leader>fb :Telescope buffers<CR>
                nnoremap <leader>fh :Telescope help_tags<CR>

                lua << EOF
                  require('telescope').setup {
                    defaults = {
                      mappings = {
                        i = {
                          ["<C-j>"] = "move_selection_next",
                          ["<C-k>"] = "move_selection_previous",
                          ["<C-u>"] = function(prompt_bufnr)
                            require("telescope.actions.state")
                              .get_current_picker(prompt_bufnr)
                              :reset_prompt()
                          end,
                        },
                      },
                    },
                  }
                  require('telescope').load_extension('fzf')
                EOF

                " Make sure Vim returns to the same line when reopening a file
                augroup line_return
                  au!
                  autocmd BufReadPost *
                    \ if line("'\"") >= 1 && line("'\"") <= line("$") && &ft !~# 'commit'
                    \ |   exe "normal! g`\""
                    \ | endif
                augroup END

                let g:haskell_tabular = 1
                vmap a= :Tabularize /=<cr>
                vmap a: :Tabularize /::<cr>
                vmap a- :Tabularize /-><cr>
                vmap a< :Tabularize /<-<cr>
                vmap a( :Tabularize /(<cr>
                vmap a\| :Tabularize /\|<cr>
                vmap a. :Tabularize /\.<cr>

                function! s:StylishHaskell()
                  let l:view = winsaveview()
                  silent! keepjumps keepmarks %!stylish-haskell
                  call winrestview(l:view)
                endfunction
                nnoremap <leader>sf :call <SID>StylishHaskell()<CR>

                nnoremap <leader>gt :call jobstart(['tmux', 'send-keys', '-t', 'left', 'C-e', 'C-u', 'C-l', ':test', 'C-m'])<CR>
                nnoremap <leader>gr :call jobstart(['tmux', 'send-keys', '-t', 'left', 'C-e', 'C-u', 'C-l', ':serve', 'C-m'])<CR>
              '';
            };

            starship = {
              enable = true;
              enableZshIntegration = true;
              settings = {
                add_newline = false;
                character = {
                  success_symbol = "❯";
                  error_symbol = "✖";
                };
                nix_shell = {
                  disabled = false;
                  format = "via nix($name) ";
                };
                cmd_duration = { min_time = 200; };
              };
            };

            tmux = {
              baseIndex = 1;
              clock24 = true;
              enable = true;
              escapeTime = 0;
              historyLimit = 50000;
              keyMode = "vi";
              mouse = true;
              terminal = "tmux-256color";
              plugins = [
                {
                  plugin = pkgs.tmuxPlugins.catppuccin;
                  extraConfig = ''
                    set -g @catppuccin_flavour 'mocha'
                    set -g @catppuccin_status_left "session"
                    set -g @catppuccin_status_right ""
                    set -g @catppuccin_window_status_enable "yes"
                    set -g @catppuccin_window_status_format '#I:#W'
                    set -g @catppuccin_window_status_current_format '#[bold]>#I:#W<'
                  '';
                }
                {
                  plugin = pkgs.tmuxPlugins.weather;
                  extraConfig = ''
                    set -g @forecast-location Warsaw
                  '';
                }
                pkgs.tmuxPlugins.battery
                {
                  plugin = pkgs.tmuxPlugins.resurrect;
                  extraConfig = ''
                    set -g @resurrect-capture-pane-contents 'on'
                  '';
                }
                {
                  plugin = pkgs.tmuxPlugins.continuum;
                  extraConfig = ''
                    set -g @continuum-restore 'on'
                    set -g @continuum-save-interval '10'
                  '';
                }
              ];
              extraConfig = ''
                set-option -g renumber-windows on
                set -g status-left "[#S] "
                # Claude session state, written by the hooks in ~/.claude/settings.json.
                # Unset (no hook has fired yet) falls through to an uncoloured circle.
                set -g @claude_icon '#{?#{==:#{@claude_state},busy},#[fg=yellow]●,#{?#{==:#{@claude_state},attention},#[fg=red]●,#{?#{==:#{@claude_state},idle},#[fg=green]○,#[fg=default]○}}}'
                set -g window-status-format "#I:#{?#{m:*claude*,#{pane_current_command}},#{E:@claude_icon}#[fg=default] #{=/22/…:#{s/^✳ //:#{window_name}}},#{=/24/…:#{window_name}}}"
                set -g window-status-current-format "#[bold]>#I:#{?#{m:*claude*,#{pane_current_command}},#{E:@claude_icon}#[fg=default] #{=/22/…:#{s/^✳ //:#{window_name}}},#{=/24/…:#{window_name}}}<"
                set -g status-left-length 70
                set -g status-right-length 90
                set -g status-right '#{battery_color_charge_fg}#{battery_percentage}#[default] #{weather} %Y-%m-%d %H:%M'
                set-option -g allow-rename off
                set-option -g automatic-rename on
                # Claude Code publishes "<status glyph> <session topic>" as the
                # pane title (OSC 2). Mirror it into the window name so the
                # choose-tree overview doubles as a live Claude session list.
                set-option -g automatic-rename-format "#{?#{m:*claude*,#{pane_current_command}},#{pane_title},#{pane_current_command}}"
                # Session overview. Claude rows drop Claude's own glyph (it is
                # static, so it carries no state) in favour of @claude_icon:
                # green ○ idle, yellow ● busy, red ● waiting on you.
                bind w choose-tree -Zw -F '#{?pane_format,#{pane_current_command},#{?window_format,#{?#{m:*claude*,#{pane_current_command}},#{E:@claude_icon} #{s/^✳ //:#{window_name}}#{window_flags}#[default],#{window_name}#{window_flags}#{?#{&&:#{==:#{window_panes},1},#{!=:#{pane_title},#{host_short}}}, "#{pane_title}",}},#{session_windows} windows#{?session_grouped, (group ,}#{session_group}#{?session_grouped,),}#{?session_attached, (attached),}}}'

                bind | split-window -h -c "#{pane_current_path}"
                bind - split-window -v -c "#{pane_current_path}"
                bind c new-window -c "#{pane_current_path}"
                bind h select-pane -L
                bind j select-pane -D
                bind k select-pane -U
                bind l select-pane -R

                # Both plugins work by rewriting their placeholders in
                # status-right, so they have to run after it is set above.
                run-shell ${pkgs.tmuxPlugins.weather}/share/tmux-plugins/weather/tmux-weather.tmux
                run-shell ${pkgs.tmuxPlugins.battery}/share/tmux-plugins/battery/battery.tmux
              '';
            };

            zsh = {
              dotDir = "${config.xdg.configHome}/zsh";
              enable = true;
              enableCompletion = true;
              history = {
                expireDuplicatesFirst = true;
                extended = true;
                ignoreDups = true;
              };
              shellAliases = {
                l = "ls -lahG";
                reload = "exec $SHELL -l";
              };
              syntaxHighlighting.enable = true;
              initContent = lib.mkMerge [
                (lib.mkOrder 550 ''
                  # Case-insensitive completion (so "si<Tab>" → "Sites")
                  zstyle ':completion:*' matcher-list \
                    'm:{a-z}={A-Z}' \
                    'r:|[._-]=** m:{a-z}={A-Z}' \
                    'l:|=* r:|=*'
                '')

                ''
                  eval "$(${pkgs.direnv}/bin/direnv hook zsh)"
                  eval "$(${pkgs.zoxide}/bin/zoxide init zsh)"
                  [ -f ${pkgs.fzf}/share/fzf/key-bindings.zsh ] && source ${pkgs.fzf}/share/fzf/key-bindings.zsh
                  setopt ignore_eof
                ''

                (lib.mkOrder 1500 ''
                  # macOS updates overwrite /etc/zprofile with Apple's copy, whose
                  # path_helper demotes nix paths below /usr/bin until the next
                  # darwin-rebuild. Re-assert them here; .zshrc runs after zprofile.
                  export PATH=$HOME/.nix-profile/bin:/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin:$PATH
                '')
              ];
            };
          };

          home.packages = with pkgs; [
            direnv
            fzf
            haskellPackages.stylish-haskell
            nix-direnv
            taskwarrior2
            yt-dlp
            zoxide
          ];

          # iTerm2's real preferences live in the custom folder below, not in the
          # com.googlecode.iterm2 defaults domain (which only holds the two
          # bootstrap keys that point iTerm2 at the folder). Generating the file
          # makes it read-only, so iTerm2 can no longer save settings itself --
          # edit iterm2.nix and rebuild instead.
          # Claude Code rewrites its own settings file (/config, /model, plugin
          # toggles), so unlike iTerm2 these are symlinked straight into this
          # checkout rather than into the store: they stay writable, and
          # whatever Claude changes shows up as a diff here. Claude also
          # creates a settings file of its own on first run, hence the force.
          home.file.".claude/settings.json" = {
            source = config.lib.file.mkOutOfStoreSymlink "/etc/nix-darwin/claude/settings.json";
            force = true;
          };
          home.file.".claude/CLAUDE.md" = {
            source = config.lib.file.mkOutOfStoreSymlink "/etc/nix-darwin/claude/CLAUDE.md";
            force = true;
          };

          home.file.".config/iterm2/com.googlecode.iterm2.plist".source =
            (pkgs.formats.plist { }).generate
              "com.googlecode.iterm2.plist"
              (import ./iterm2.nix);

          targets.darwin.defaults = {

            "com.googlecode.iterm2" = {
              Hotkey = true;
              HotkeyChar = 96;
              HotkeyCode = 50;
              HotkeyModifiers = 524576; # ⌥ (Option)
              HotkeyMigratedFromSingleHotkey = true;
              PrefsCustomFolder = "/Users/jgt/.config/iterm2";
              LoadPrefsFromCustomFolder = true;
            };

            "com.apple.finder" = {
              ShowPathbar = true;
              WarnOnEmptyTrash = false;
            };

          };

          xdg = {
            enable = true;
            configFile = {
              "stylish-haskell/config.yaml".text = ''
                steps:
                  - simple_align:
                      cases: false
                      top_level_patterns: false
                      records: false
                  - imports:
                      align: none
                      list_align: with_module_name
                      pad_module_names: false
                      long_list_align: new_line_multiline
                      empty_list_align: inherit
                      list_padding: 7 # length of "import "
                      separate_lists: false
                      space_surround: false
                      post_qualify: true
                  - language_pragmas:
                      style: vertical
                      align: false
                      remove_redundant: false
                  - trailing_whitespace: {}
                columns: 80
                newline: lf
              '';

              "process-compose/theme.yaml".source =
                "${catppuccinProcessCompose}/themes/mocha.yaml";

              "nvim/after/syntax/haskell.vim".text = ''
                " Highlight SQL inside [sql| ... |] quasiquotes

                if exists("b:current_syntax")
                  let s:save_syntax = b:current_syntax
                  unlet b:current_syntax
                endif

                " Load SQL syntax into a cluster, even though we're in a Haskell buffer
                syntax include @SQL syntax/sql.vim

                " Restore Haskell syntax marker
                if exists("s:save_syntax")
                  let b:current_syntax = s:save_syntax
                  unlet s:save_syntax
                endif

                syntax region haskellSQL
                      \ matchgroup=Delimiter
                      \ start=+\[sql|+
                      \ end=+|]+
                      \ keepend
                      \ contains=@SQL
                      \ containedin=ALL
                      \ transparent
              '';
            };
          };

        };

      users.users.jgt = {
        home = "/Users/jgt";
        shell = pkgs.zsh;
      };

      nix-homebrew = {
        autoMigrate = true;
        enable = true;
        mutableTaps = false;
        taps = {
          "homebrew/homebrew-core" = homebrew-core;
          "homebrew/homebrew-cask" = homebrew-cask;
        };
        user = "jgt";
      };

      homebrew = {
        enable = true;
        onActivation = {
          autoUpdate = true;
          upgrade = true;
          cleanup = "zap";
        };
        taps = [ "homebrew/cask" ];
        casks = [
          "1password"
          "keka"
          "slack"
          "steam"
          "qlmarkdown"
          "viber"
          "vlc"
        ];
      };

      security.pam.services.sudo_local.text = ''
        auth       optional       ${pkgs.pam-reattach}/lib/pam/pam_reattach.so
        auth       sufficient     pam_tid.so
        auth       include        sudo
      '';

      system = {
        configurationRevision = self.rev or self.dirtyRev or null;

        defaults = {

          dock = {
            autohide-time-modifier = 0.0;
            autohide-delay = 0.0;
          };

          finder.AppleShowAllFiles = true;

          NSGlobalDomain = {
            KeyRepeat = 1;
            InitialKeyRepeat = 10;
            ApplePressAndHoldEnabled = false;
          };

        };

        keyboard = {
          enableKeyMapping = true;
          remapCapsLockToEscape = true;
        };

        primaryUser = "jgt";

        # Used for backwards compatibility, please read the changelog before changing.
        # $ darwin-rebuild changelog
        stateVersion = 6;
      };

      # The platform the configuration will be used on.
      # iTerm2's profile asks for MesloLGS-NF-Regular; without this it silently
      # falls back to a system font and Nerd Font glyphs render as tofu.
      fonts.packages = [ pkgs.nerd-fonts.meslo-lg ];

      nixpkgs.hostPlatform = "aarch64-darwin";
      nixpkgs.config.allowUnfree = true;
    };
  in
  {
    # Build darwin flake using:
    # $ darwin-rebuild build --flake .#jgt
    darwinConfigurations.jgt = nix-darwin.lib.darwinSystem {
      modules = [ configuration ];
    };
  };
}
