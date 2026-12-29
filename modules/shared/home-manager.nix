{
  config,
  pkgs,
  lib,
  ...
}:

let
  name = "Tomasz Wostal";
  user = "twostal";
  email = "tomasz@wostal.eu";

  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
  homeDir = if isDarwin then "/Users/${user}" else "/home/${user}";

  # atuin comes from Homebrew on macOS (modules/darwin/brews.nix), from nixpkgs on Linux.
  # programs.atuin still needs a package; on macOS it is this one-line forwarder, which
  # also keeps /etc/profiles/per-user/twostal/bin/atuin (named in atuin's own daemon
  # LaunchAgent, ~/Library/LaunchAgents/sh.atuin.daemon.plist) working.
  atuinBin = if isDarwin then "/opt/homebrew/bin/atuin" else "${pkgs.atuin}/bin/atuin";
  atuinPackage =
    if isDarwin then
      pkgs.writeShellScriptBin "atuin" ''
        [ -x ${atuinBin} ] && exec ${atuinBin} "$@"
        echo "atuin: ${atuinBin} is missing (brew install atuin)" >&2
        exit 127
      ''
    else
      pkgs.atuin;

  shellAliases = {
    # General
    l = "ls --all";
    c = "clear";
    ll = "ls -l";
    lt = "eza --tree --level=2 --long --icons --git";
    v = "nvim";

    # Git
    gc = "git commit -m";
    gca = "git commit -a -m";
    gp = "git push origin HEAD";
    gpu = "git pull origin";
    gst = "git status";
    glog = "git log --graph --topo-order --pretty='%w(100,0,6)%C(yellow)%h%C(bold)%C(black)%d %C(cyan)%ar %C(green)%an%n%C(bold)%C(white)%s %N' --abbrev-commit";
    gdiff = "git diff";
    gco = "git checkout";
    gb = "git branch";
    gba = "git branch -a";
    gadd = "git add";
    ga = "git add -p";
    gcoall = "git checkout -- .";
    gr = "git remote";
    gre = "git reset";

    # Kubernetes
    k = "kubectl";
    ka = "kubectl apply -f";
    kg = "kubectl get";
    kd = "kubectl describe";
    kdel = "kubectl delete";
    kl = "kubectl logs -f";
    kgpo = "kubectl get pod";
    kgd = "kubectl get deployments";
    kc = "kubectx";
    kns = "kubens";
    ke = "kubectl exec -it";

    # Calendar (gcalcli)
    gcal = "gcalcli calw"; # current week
    gcalm = "gcalcli calm"; # current month
    gcala = "gcalcli agenda"; # agenda from now on
    gcalt = "gcalcli agenda today tomorrow"; # today only
    gcalq = "gcalcli quick"; # gcalq "Lunch tomorrow 1pm"
    gcals = "gcalcli search";
    gcalls = "gcalcli list";

    # Calendar (khal + vdirsyncer) — offline mirror in ~/.local/share/calendars
    # `kh` prefix, not `k`: the k* namespace already belongs to kubectl/kubectx.
    kh = "khal calendar"; # month view + agenda
    khl = "khal list today 7d"; # next 7 days
    khi = "ikhal"; # interactive TUI
    vsync = "vdirsyncer sync"; # pull changes from Google

    # Mail (neomutt + notmuch + lieer)
    m = "neomutt";
    # Default to the one-way pull. `gmi sync` pushes local tags to Gmail BEFORE
    # pulling, so if the local notmuch state is behind — e.g. after an
    # interrupted first sync — it reads the gap as local deletions and trashes
    # those messages remotely. Use mpush only when local state is known good.
    msync = "gmi pull -C ~/Mail/gmail";
    mpush = "gmi sync -C ~/Mail/gmail";
    nm = "notmuch";
    nms = "notmuch search";

    # Forge dashboards. tea-dash is the Codeberg (primary forge) PR/issue board
    # where PRs are reviewed and merged; gh-dash covers the GitHub mirrors.
    # Also bound to tmux `prefix + D` (tea-dash) as a popup.
    td = "tea-dash";
    ghd = "gh-dash";
  };
in
{
  inherit shellAliases;

  programs = {

    # Shared shell configuration
    zsh = {
      enable = true;
      oh-my-zsh.enable = true;
      # Login but non-interactive shells (Rex's `rex run`/`rex split`, which skip
      # .zshrc) need Homebrew too: workmux, rex and tmux live in /opt/homebrew/bin.
      # ~/.zprofile runs after /etc/zprofile's path_helper, so the order holds.
      profileExtra = ''
        if [[ -x /opt/homebrew/bin/brew ]]; then
          eval "$(/opt/homebrew/bin/brew shellenv)"
        fi
      '';
      initContent = lib.mkMerge [
        # atuin output capture: the shell re-execs under `atuin pty-proxy`, which
        # records each command's output for the daemon. First thing in .zshrc,
        # so only the shell inside the proxy runs the rest. It skips `zsh -c`,
        # scripts, and shells already inside a proxy.
        (lib.mkOrder 90 ''
          [[ -x ${atuinBin} ]] && eval "$(${atuinBin} pty-proxy init zsh)"
        '')
        ''
          # Fix TERM for SSH connections from Ghostty
          if [[ -n "$SSH_CONNECTION" ]] && [[ "$TERM" == "xterm-ghostty" ]]; then
            export TERM=xterm-256color
          fi
  
          # GPG TTY for signing over SSH
          export GPG_TTY=$(tty)
  
          path+=("$HOME/.cache/npm/global/bin/")
          if [[ -f /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh ]]; then
            . /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
              . /nix/var/nix/profiles/default/etc/profile.d/nix.sh
              fi
  
          # Homebrew on Apple Silicon (puts /opt/homebrew/bin on PATH)
          if [[ -x /opt/homebrew/bin/brew ]]; then
            eval "$(/opt/homebrew/bin/brew shellenv)"
          fi
  
          # wt shell integration (worktree manager)
          command -v wt &>/dev/null && source <(wt shellenv)
  
          # The Azure CLI has no named configurations like gcloud. `azcfg floci`
          # points this shell at the floci-az emulator: its own config dir
          # ~/.azure-floci (logged in once with floci's dev service principal)
          # and a CA bundle that trusts the emulator's certificate. `azcfg prv`
          # goes back to the real ~/.azure.
          azcfg() {
            case "$1" in
              floci)
                export AZURE_CONFIG_DIR="$HOME/.azure-floci"
                export REQUESTS_CA_BUNDLE="$HOME/.azure-floci/ca-bundle.pem"
                ;;
              prv)
                unset AZURE_CONFIG_DIR REQUESTS_CA_BUNDLE
                ;;
              *)
                echo "usage: azcfg floci|prv" >&2
                return 1
                ;;
            esac
          }
  
          # Same switch for AWS: `awscfg <profile>` sets AWS_PROFILE in this shell
          # (floci = the local emulator; any other configured profile works too,
          # with tab completion). `awscfg prv` uses a profile named prv if one
          # exists, otherwise drops AWS_PROFILE. Every switch first drops the
          # variables `eval "$(floci env)"` exports (static keys, endpoint,
          # region): they would override whatever profile is selected.
          awscfg() {
            if [[ -z "$1" ]]; then
              echo "usage: awscfg floci|prv|<profile>" >&2
              return 1
            fi
            local profiles
            profiles=("''${(@f)$(aws configure list-profiles 2>/dev/null)}")
            if (( ''${profiles[(Ie)$1]} )) || [[ "$1" == prv ]]; then
              unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN \
                AWS_ENDPOINT_URL AWS_DEFAULT_REGION AWS_REGION AWS_PROFILE
              (( ''${profiles[(Ie)$1]} )) && export AWS_PROFILE="$1"
              return 0
            else
              echo "awscfg: no AWS profile '$1' (have: ''${profiles[*]})" >&2
              return 1
            fi
          }
          _awscfg() { compadd prv ''${(f)"$(aws configure list-profiles 2>/dev/null)"}; }
          compdef _awscfg awscfg
  
          # Completions come from site-functions (packages + modules/shared/completions.nix)
          # and carapace, not from `source <(x completion zsh)` at every startup.
  
          # argo CLI against the client-mode argo-server of mistwolf-dev
          # (drift-warden docs/argo-cli.md). Each call carries a 1 h token of the
          # read-only ServiceAccount argo-cli, minted with kubectl when needed and
          # reused from a 0600 cache file for 55 min; namespace argo-workflows
          # unless ARGO_NAMESPACE or -n says otherwise. `argo login` mints a fresh
          # token, `argo logout` drops it. A shell that sets ARGO_SERVER itself
          # bypasses all of this. `argo -w <command>` is the one way to write
          # (submit, retry, stop, terminate, delete, cron suspend): it leaves the
          # server and the read-only token out and talks to the Kubernetes API
          # with the kubeconfig's own identity on context mistwolf-dev. Without
          # -w a mutating command is still refused, which is the point.
          argo() {
            if [[ $1 == -w ]]; then
              shift
              (( $# )) || { print -u2 "argo: -w needs a command"; return 2 }
              print -u2 "argo: write mode, kubeconfig context mistwolf-dev"
              ARGO_NAMESPACE=''${ARGO_NAMESPACE:-argo-workflows} command argo --context mistwolf-dev "$@"
              return
            fi
            if [[ -n $ARGO_SERVER || $# -eq 0 || $1 == (version|completion|help|-h|--help) ]]; then
              command argo "$@"
              return
            fi
            zmodload -F zsh/stat b:zstat
            zmodload -F zsh/datetime b:strftime
            local cache=''${XDG_CACHE_HOME:-$HOME/.cache}/argo-cli/token
            case $1 in
              logout) rm -f $cache && print -u2 "argo: token dropped"; return ;;
              login) rm -f $cache ;;
            esac
            local -a fresh=( $cache(N.mm-55) )
            if (( ! $#fresh )); then
              local token
              token=$(kubectl --context mistwolf-dev -n argo-workflows create token argo-cli --duration=1h) || {
                print -u2 "argo: could not mint an argo-cli token (kubectl context mistwolf-dev)"
                return 1
              }
              mkdir -p -m 700 ''${cache:h}
              (umask 077 && print -r -- $token >| $cache)
            fi
            if [[ $1 == login ]]; then
              local -a st
              zstat -A st +mtime $cache
              print -u2 "argo: argo-cli token valid until $(strftime %H:%M $(( st[1] + 3600 )))"
              return
            fi
            ARGO_SERVER=workflows-cli.tailc90e09.ts.net:443 ARGO_HTTP1=true ARGO_SECURE=true \
              ARGO_NAMESPACE=''${ARGO_NAMESPACE:-argo-workflows} ARGO_TOKEN="Bearer $(<$cache)" \
              command argo "$@"
          }
        ''
      ];
    };

    atuin = {
      enable = true;
      package = atuinPackage;
      enableZshIntegration = true;
      # On macOS the Nushell init is generated at switch time instead (see nushell below).
      enableNushellIntegration = !isDarwin;
      settings = {
        auto_sync = true;
        sync_frequency = "5m";
        # In-memory search in the daemon, ranked by frequency and recency.
        search_mode = "daemon-fuzzy";
        # Inside a git/jj repo ctrl-r starts with that repo's commands; press
        # ctrl-r again to cycle through directory, ..., global.
        filter_mode = "workspace";
        # Up arrow walks this terminal's own history first, like the shell's.
        filter_mode_shell_up_key_binding = "session";
        workspaces = true;
        # No boxes or tabs around the list, just the results and the query.
        style = "compact";
        enter_accept = false;
        # Start typing right away; Esc switches to vim normal mode.
        keymap_mode = "vim-insert";
        keymap_cursor = {
          vim_normal = "steady-block";
          vim_insert = "blink-bar";
          emacs = "blink-block";
        };
        # The daemon writes history, syncs (also offline) and serves
        # daemon-fuzzy. autostart: atuin keeps it running itself, on macOS as
        # the launchd agent ~/Library/LaunchAgents/sh.atuin.daemon.plist.
        daemon = {
          enabled = true;
          autostart = true;
        };
        # Search in a tmux popup (zsh only; Nushell stays inline).
        tmux = {
          enabled = true;
          width = "80%";
          height = "60%";
        };
        # Output capture: the pty proxy (started at the top of .zshrc) marks
        # each command's output and the daemon stores it, locally only (never
        # synced). ctrl-o in search opens it; `atuin output search <text>`.
        # Full-screen apps (vim, less, k9s) are skipped, progress bars keep
        # their last frame, secrets are redacted (secrets_filter).
        pty_proxy.enabled = true;
        output = {
          enabled = true;
          max_output_size = "1MB";
          # The default is 10 % of the disk.
          max_disk_usage = "5GB";
        };
        # Capture of coding agents' threads (Claude Code, pi, codex, ...) is off,
        # decided 1.12: atuin 18.25.1 syncs captured threads "like your history"
        # (no separate switch), and the transcripts hold credential-shaped text:
        # 2013 session files, about 1,500 literal password matches, 3 PEM private
        # keys (counts only, no values). The store is end-to-end encrypted, but
        # auto_sync would still carry it off the laptop. Turn it on again only
        # after the sync question is answered (atuin docs on threads), then
        # `atuin threads search|show|resume` works again. Threads captured
        # between 25.11 and 1.12 stay in the local store.
        threads.enabled = false;
        # secrets_filter (on by default) drops commands with AWS/GitHub/
        # Stripe/... keys, but not SonarQube tokens or ad-hoc `FOO_TOKEN=value`.
        # history_filter drops those too (never recorded, never synced).
        # A value starting with $ (a variable) is fine and stays recorded.
        history_filter = [
          "sq[apu]_[0-9a-f]{40}"
          "(?i)(?:sonar[.-]token|--sonar-token|-Dsonar\\.login)[= ][^\\s\"'$]"
          "(?i)[\\w.-]*(?:token|password|passwd|secret|api_?key)=[^\\s\"'$(]"
        ];
        # redact_patterns does not touch shell history in 18.24.8 (tested);
        # kept for what atuin does redact (captured threads and output).
        security.redact_patterns = [
          "(?P<secret>sq[apu]_[0-9a-f]{40})"
          "(?i)(?:sonar[.-]token|--sonar-token|-Dsonar\\.login)[= ](?P<secret>[^\\s\"'$][^\\s\"']*)"
          "(?i)[\\w.-]*(?:token|password|passwd|secret|api_?key)=(?P<secret>[^\\s\"'$(][^\\s\"']*)"
        ];
        theme = {
          name = "catppuccin-macchiato-blue";
        };
      };
      themes = {
        "catppuccin-macchiato-blue" = ''
          [theme]
          name = "catppuccin-macchiato-blue"
            [colors]
            AlertInfo = "#a6da95"
              AlertWarn = "#f5a97f"
              AlertError = "#ed8796"
              Annotation = "#8aadf4"
              Base = "#cad3f5"
              Guidance = "#939ab7"
              Important = "#ed8796"
              Title = "#8aadf4"
        '';
        "catppuccin-macchiato-mauve" = ''
          [theme]
          name = "catppuccin-macchiato-mauve"
            [colors]
            AlertInfo = "#a6da95"
              AlertWarn = "#f5a97f"
              AlertError = "#ed8796"
              Annotation = "#c6a0f6"
              Base = "#cad3f5"
              Guidance = "#939ab7"
              Important = "#ed8796"
              Title = "#c6a0f6"
        '';
      };
    };

    carapace = {
      enable = true;
      enableZshIntegration = true;
      enableNushellIntegration = true;
    };

    starship = {
      enable = true;
      enableZshIntegration = true;
      enableNushellIntegration = true;
      settings = {
        # Plain coloured text, no powerline bar: "dir on branch via k8s on
        # cloud took 5s", prompt character on the next line. Colours come from
        # Catppuccin Macchiato (github.com/catppuccin/starship).
        add_newline = false;
        palette = "catppuccin_macchiato";
        command_timeout = 1000;
        format = lib.concatStrings [
          "$username$hostname"
          "$directory$direnv"
          "$git_branch$git_status"
          "$kubernetes$docker_context$container"
          "$aws$gcloud$azure"
          "$cmd_duration$battery"
          "$line_break$character"
        ];

        # Only shown over SSH or as root.
        username = {
          style_user = "yellow";
          style_root = "bold red";
          format = "[$user]($style)";
        };
        hostname = {
          style = "yellow";
          format = "[@$hostname]($style) in ";
        };

        directory = {
          style = "bold lavender";
          format = "[$path]($style)[$read_only]($read_only_style) ";
          truncation_length = 3;
          truncation_symbol = "…/";
        };
        direnv = {
          disabled = false;
          style = "yellow";
          format = "([$loaded$allowed]($style) )";
          loaded_msg = "";
          unloaded_msg = "";
          allowed_msg = "";
          not_allowed_msg = " ";
          denied_msg = " ";
        };

        git_branch = {
          symbol = "";
          style = "bold mauve";
          format = "on [$symbol $branch]($style) ";
        };
        git_status = {
          style = "red";
          format = "([$all_status$ahead_behind]($style) )";
        };

        # Many contexts: EKS ARNs and GKE ids collapse to the cluster name.
        kubernetes = {
          disabled = false;
          symbol = "󱃾";
          style = "blue";
          format = "via [$symbol $context( \\($namespace\\))]($style) ";
          contexts = [
            {
              context_pattern = "arn:aws:eks:[^:]+:[0-9]+:cluster/(?P<cluster>.+)";
              context_alias = "eks:$cluster";
            }
            {
              context_pattern = "gke_[^_]+_[^_]+_(?P<cluster>.+)";
              context_alias = "gke:$cluster";
            }
          ];
        };
        # Shown for any non-default context, not only next to compose files.
        docker_context = {
          symbol = "";
          only_with_files = false;
          style = "blue";
          format = "via [$symbol $context]($style) ";
        };
        container = {
          symbol = "⬢";
          style = "teal";
          format = "in [$symbol $name]($style) ";
        };

        # Many accounts per provider: show the profile/account/subscription
        # name only (gcloud: active configuration), plus SSO expiry for AWS.
        aws = {
          symbol = "";
          style = "peach";
          format = "on [$symbol $profile( \\[$duration\\])]($style) ";
          expiration_symbol = "⌛";
          # `aws login` keeps its session where starship does not look, so
          # without this a selected profile (awscfg prv) would stay hidden.
          force_display = true;
        };
        gcloud = {
          symbol = "󱇶";
          style = "sapphire";
          format = "on [$symbol $active( \\($project\\))]($style) ";
        };
        azure = {
          disabled = false;
          symbol = "";
          style = "sky";
          format = "on [$symbol $subscription]($style) ";
          subscription_aliases = {
            "devops-toys" = "prv";
            "floci-az local" = "floci";
          };
        };

        cmd_duration = {
          style = "yellow";
          format = "took [$duration]($style) ";
        };
        battery.display = [
          {
            threshold = 20;
            style = "bold red";
          }
          {
            threshold = 40;
            style = "yellow";
          }
        ];

        line_break.disabled = false;
        character = {
          success_symbol = "[❯](bold green)";
          error_symbol = "[❯](bold red)";
          vimcmd_symbol = "[❮](bold green)";
        };

        # https://github.com/catppuccin/starship/blob/main/themes/macchiato.toml
        palettes.catppuccin_macchiato = {
          rosewater = "#f4dbd6";
          flamingo = "#f0c6c6";
          pink = "#f5bde6";
          mauve = "#c6a0f6";
          red = "#ed8796";
          maroon = "#ee99a0";
          peach = "#f5a97f";
          yellow = "#eed49f";
          green = "#a6da95";
          teal = "#8bd5ca";
          sky = "#91d7e3";
          sapphire = "#7dc4e4";
          blue = "#8aadf4";
          lavender = "#b7bdf8";
          text = "#cad3f5";
          subtext1 = "#b8c0e0";
          subtext0 = "#a5adcb";
          overlay2 = "#939ab7";
          overlay1 = "#8087a2";
          overlay0 = "#6e738d";
          surface2 = "#5b6078";
          surface1 = "#494d64";
          surface0 = "#363a4f";
          base = "#24273a";
          mantle = "#1e2030";
          crust = "#181926";
        };
      };
    };

    tmux = {
      enable = true;
      prefix = "C-a";
      baseIndex = 1;
      escapeTime = 0;
      historyLimit = 1000000;
      keyMode = "vi";
      terminal = "tmux-256color";
      # macOS: the Homebrew tmux (brews.nix; workmux depends on it too) is the only one,
      # so the server and every client are the same build (CO-116).
      package = if isDarwin then null else pkgs.tmux;
      plugins = with pkgs.tmuxPlugins; [
        {
          plugin = catppuccin;
          extraConfig = ''
            set -g @catppuccin_flavor "macchiato"
            set -g @catppuccin_window_status_style "rounded"
            set -g @catppuccin_status_background "default"
            set -g @catppuccin_window_text " #W"
            set -g @catppuccin_window_current_text " #W"
            set -g @catppuccin_date_time_text " %d/%m %H:%M"
          '';
        }
        sensible
        yank
        resurrect
        continuum
        tmux-thumbs
        tmux-fzf
        fzf-tmux-url
        #tmux-sessionx
        tmux-floax
      ];

      extraConfig = ''
        set -g status on
        set -g status-position top
        set -g status-interval 2
        set -g detach-on-destroy off
        set -g renumber-windows on
        # zsh runs under `atuin pty-proxy` (output capture), so the pane's foreground
        # command is always atuin and every shell window was named "atuin". For those
        # panes use the title the shell or program sets instead: "zsh" at the prompt
        # (oh-my-zsh's user@host:dir), else the running command line or the program's
        # own title (pi, Claude Code), cut to 24 characters.
        set -g automatic-rename-format "#{?pane_in_mode,[tmux],#{?#{==:#{pane_current_command},atuin},#{?#{m:*@#{host_short}:*,#{pane_title}},zsh,#{=/24/…:pane_title}},#{pane_current_command}}}#{?pane_dead,[dead],}"
        set -g set-clipboard on
        set -g allow-passthrough on
        set -as terminal-features ",xterm-256color:RGB"
        set -as terminal-features ",xterm-ghostty:RGB"
        set -ag terminal-overrides ",xterm-256color:Tc"
        set -ag terminal-overrides ",tmux-256color:Tc"
        set -ag terminal-overrides ",xterm-ghostty:Tc"
        # Extended (CSI u) keys: without this tmux flattens modified Enter/Tab,
        # so shift-enter etc. never reach TUIs like pi. `extkeys` tells tmux the
        # outer terminal can carry them — ghostty and xterm-256color both can.
        set -s extended-keys on
        # tmux defaults to the xterm modifyOtherKeys format; pi expects CSI u.
        set -s extended-keys-format csi-u
        set -as terminal-features ",xterm-ghostty:extkeys"
        set -as terminal-features ",xterm-256color:extkeys"
        # Undercurl + coloured underlines (nvim diagnostics) and strikethrough:
        # tmux only forwards them when terminfo is told how to emit them.
        set -as terminal-overrides ',*:Smulx=\E[4::%p1%dm'
        set -as terminal-overrides ',*:Setulc=\E[58::2::%p1%{65536}%/%d::%p1%{256}%/%{255}%&%d::%p1%{255}%&%d%;m'
        set -as terminal-overrides ',xterm-256color:smxx=\E[9m'
        set -g mouse on
        set-environment -g COLORTERM truecolor
        set -g pane-active-border-style 'fg=magenta,bg=default'
        set -g pane-border-style 'fg=brightblack,bg=default'
        bind r command-prompt -p "rename window:" "rename-window '%%'"
        bind ^X lock-server
        bind ^C new-window -c "$HOME"
        bind ^D detach
        bind H previous-window
        # Reorder windows without leaving them: -d keeps focus on the moved one.
        bind -n C-S-Left swap-window -d -t -1
        bind -n C-S-Right swap-window -d -t +1
        bind L next-window
        bind z resize-pane -Z
        bind s split-window -v -c "#{pane_current_path}"
        bind v split-window -h -c "#{pane_current_path}"
        bind h select-pane -L
        bind j select-pane -D
        bind k select-pane -U
        bind l select-pane -R
        bind -r , resize-pane -L 20
        bind -r . resize-pane -R 20
        bind -r - resize-pane -D 7
        bind -r = resize-pane -U 7
        bind c kill-pane
        bind x swap-pane -D
        bind S choose-session
        bind K send-keys "clear"\; send-keys "Enter"
        bind -N "last-session (sesh) " L run-shell "sesh last"
        bind -N "workmux dashboard" W display-popup -E -w 90% -h 90% -d "#{pane_current_path}" "workmux dashboard"
        bind -N "workmux sidebar" B run-shell "workmux sidebar"
        # Codeberg PR/issue dashboard (tea-dash) in a popup, like the workmux one
        # above. This is where PRs are reviewed and merged; see tea-dash config in
        # modules/shared/files.nix. `td` / `ghd` shell aliases open the same TUIs.
        bind -N "tea-dash (Codeberg PRs)" D display-popup -E -w 90% -h 90% -d "#{pane_current_path}" "tea-dash"
        bind-key "T" run-shell "sesh connect \"$(
          sesh list --icons | fzf-tmux -p 80%,70% \
            --no-sort --ansi --border-label ' sesh ' --prompt '⚡  ' \
            --header '  ^a all ^t tmux ^g configs ^x zoxide ^d tmux kill ^f find' \
            --bind 'tab:down,btab:up' \
            --bind 'ctrl-a:change-prompt(⚡  )+reload(sesh list --icons)' \
            --bind 'ctrl-t:change-prompt(🪟  )+reload(sesh list -t --icons)' \
            --bind 'ctrl-g:change-prompt(⚙️  )+reload(sesh list -c --icons)' \
            --bind 'ctrl-x:change-prompt(📁  )+reload(sesh list -z --icons)' \
            --bind 'ctrl-f:change-prompt(🔎  )+reload(fd -H -d 2 -t d -E .Trash . ~)' \
            --bind 'ctrl-d:execute(tmux kill-session -t {2..})+change-prompt(⚡  )+reload(sesh list --icons)' \
            --preview-window 'right:55%' \
            --preview 'sesh preview {}'
        )\""
        bind-key -T copy-mode-vi v send-keys -X begin-selection
        bind-key -T copy-mode-vi y send-keys -X copy-pipe-and-cancel
        set -g @yank_with_mouse on
        set -g @yank_selection_mouse 'clipboard'
        set -g status-left-length 100
        set -g status-right-length 200
        set -g status-left "#{E:@catppuccin_status_session}#[bg=default] "
        set -g status-right ""
        set -ag status-right "#[fg=#8bd5ca,bg=#1e2030] 󰻠 #(${pkgs.tmuxPlugins.cpu}/share/tmux-plugins/cpu/scripts/cpu_percentage.sh) "
        set -ag status-right "#[fg=#eed49f,bg=#1e2030] 󰍛 #(${pkgs.tmuxPlugins.cpu}/share/tmux-plugins/cpu/scripts/ram_percentage.sh) "
        set -ag status-right "#{E:@catppuccin_status_date_time}"
        set -g @floax-width '80%'
        set -g @floax-height '80%'
        set -g @floax-border-color 'magenta'
        set -g @floax-text-color 'blue'
        set -g @floax-bind 'p'
        set -g @floax-change-path 'true'
        # set -g @sessionx-bind 'o'
        # set -g @sessionx-bind-zo-new-window 'ctrl-y'
        # set -g @sessionx-auto-accept 'off'
        # set -g @sessionx-zoxide-mode 'on'
        # set -g @sessionx-custom-paths '$HOME/dotfiles'
        # set -g @sessionx-window-height '85%'
        # set -g @sessionx-window-width '75%'
        # set -g @sessionx-filter-current 'false'
        set -g @continuum-restore 'on'
        set -g @resurrect-strategy-nvim 'session'
        set -g @resurrect-capture-pane-contents 'on'
        set -g @continuum-save-interval '30'
      '';
    };

    sesh = {
      enable = true;
      enableAlias = true;
      enableTmuxIntegration = true;
      icons = true;
      tmuxKey = "s";
      settings = {
        blacklist = [ "scratch" ];
        window = [
          {
            name = "shell";
            startup_script = "";
          }
          {
            name = "lazygit";
            startup_script = "lazygit";
          }
          {
            name = "tea-dash";
            startup_script = "tea-dash";
          }
        ];
        # A dedicated session rather than a `window`: window entries are only
        # created for sessions that list them in `windows`, and no session
        # config does, so as a window `inbox` was unreachable from both
        # `sesh list` and `sesh window`.
        session = [
          {
            # neomutt | khal / task, calendar and tasks on a refresh loop
            name = "inbox";
            path = "~";
            startup_command = "~/.local/bin/tmux-inbox";
          }
        ];
        # session = [
        #   {
        #     name = "nixos-config";
        #     path = "~/nixos-config";
        #     startup_command = "wt status";
        #   }
        #   {
        #     name = "drift-warden";
        #     path = "~/projects/drift-warden";
        #     startup_command = "wt status";
        #     windows = [
        #       "shell"
        #       "tea-dash"
        #     ];
        #   }
        #   {
        #     name = "mistwolf-tech";
        #     path = "~/projects/mistwolf-tech";
        #     startup_command = "wt status";
        #     windows = [
        #       "shell"
        #       "tea-dash"
        #     ];
        #   }
        # ];
      };
    };

    ssh = {
      enable = true;
      enableDefaultConfig = false;
      settings = {
        "*" = {
          IdentityFile = "~/.ssh/id_ed25519";
          AddKeysToAgent = "yes";
        };
        "github.com" = {
          HostName = "github.com";
          User = "git";
        };
        "codeberg.org" = {
          HostName = "codeberg.org";
          User = "git";
          IdentityFile = "~/.ssh/personal";
          IdentitiesOnly = true;
        };
      };
    };

    gh = {
      enable = true;
      extensions = [ ];
      gitCredentialHelper = {
        enable = true;
      };
      settings = {
        editor = "nvim";
        git_protocol = "ssh";
      };
    };

    # Dashboard for the GitHub repos (mirrors and the few that live only there).
    # Codeberg is the primary forge and has its own dashboard, tea-dash, configured
    # in modules/shared/files.nix. Auth comes from `gh auth login`; nothing secret here.
    gh-dash = {
      enable = true;
      settings = {
        prSections = [
          {
            title = "My Pull Requests";
            filters = "is:open author:@me";
          }
          {
            title = "Needs My Review";
            filters = "is:open review-requested:@me";
          }
          {
            title = "Involved";
            filters = "is:open involves:@me -author:@me";
          }
          # Separate sections: GitHub search ANDs `org:` and `user:`, so one filter with
          # both would match nothing.
          {
            title = "Open (mistwolftech)";
            filters = "is:open org:mistwolftech";
          }
          {
            title = "Open (personal)";
            filters = "is:open user:tomasz-wostal-eu";
          }
        ];
        issuesSections = [
          {
            title = "My Issues";
            filters = "is:open author:@me";
          }
          {
            title = "Assigned";
            filters = "is:open assignee:@me";
          }
          {
            title = "Involved";
            filters = "is:open involves:@me -author:@me";
          }
        ];
        defaults = {
          preview = {
            open = true;
            width = 0.45;
          };
          prsLimit = 20;
          issuesLimit = 20;
          view = "prs";
          refetchIntervalMinutes = 30;
        };
        # Every repo is checked out as ~/projects/<repo>; nixos-config is the exception.
        repoPaths = {
          ":owner/:repo" = "~/projects/:repo";
          "tomasz-wostal-eu/nixos-config" = "~/nixos-config";
          "mistwolftech/amateur-alchemist" = "~/projects/amateur_alchemist";
        };
        keybindings.prs = [
          {
            key = "g";
            name = "lazygit";
            command = "tmux new-window -c {{.RepoPath}} lazygit";
          }
          {
            key = "r";
            name = "review (pi + subagents)";
            command = "tmux new-window -c {{.RepoPath}} 'pr-review-repo {{.PrNumber}}; printf \"press enter \"; read x'";
          }
          {
            key = "P";
            name = "post reviews to the PR";
            command = "tmux new-window -c {{.RepoPath}} 'agent-review-post \"$(workmux path pr-{{.PrNumber}})\"; printf \"press enter \"; read x'";
          }
        ];
        theme = {
          ui.table.showSeparator = true;
          colors = {
            text = {
              primary = "#cad3f5";
              secondary = "#b7bdf8";
              inverted = "#24273a";
              faint = "#a5adcb";
              warning = "#eed49f";
              success = "#a6da95";
              error = "#ed8796";
            };
            background.selected = "#363a4f";
            border = {
              primary = "#494d64";
              secondary = "#363a4f";
              faint = "#363a4f";
            };
          };
        };
        confirmQuit = false;
      };
    };

    gpg = {
      enable = true;
      settings = {
        default-key = "tomasz@wostal.eu";
        use-agent = true;
        keyserver = "hkps://keys.openpgp.org";
        auto-key-retrieve = true;
      };
    };

    git = {
      enable = true;
      signing.format = "openpgp";
      signing.signer = "/Users/twostal/.local/bin/gpg-ssh";
      settings = {
        user = {
          name = "Tomasz Wostal";
          email = "tomasz@wostal.eu";
          signingKey = "tomasz@wostal.eu";
        };
        init.defaultBranch = "main";
        commit.gpgsign = true;
        tag.gpgsign = true;
        # Auto maintenance is spawned detached by commit/fetch/merge and dies with
        # the agent session that ran git, leaving maintenance.lock and tmp_obj_*
        # behind. The scheduled run below replaces it (and the auto gc with it).
        maintenance.auto = false;
      };
      maintenance = {
        enable = true;
        repositories =
          let
            home = if pkgs.stdenv.hostPlatform.isDarwin then "/Users/${user}" else "/home/${user}";
          in
          map (r: "${home}/projects/${r}") [
            "second-brain"
            "wostal-eu"
            "publishing-queue"
            "drift-warden"
            "content-ops"
            "nixos-config"
          ];
      };
    };

    neovim = {
      enable = true;
    };

    lazyvim = {
      enable = true;
      pluginSource = "nixpkgs";
      configFiles = ./lazyvim;
      extras = {
        ai = {
          claudecode.enable = true;
          # inline ghost text + blink source; minuet (below) adds Claude/OpenAI/Gemini on demand
          copilot.enable = true;
          sidekick.enable = true;
        };
        coding = {
          # explicit, so blink.cmp comes from nixpkgs instead of lazy.nvim's runtime git clone
          blink.enable = true;
          mini-comment.enable = true;
          mini-snippets.enable = true;
          mini-surround.enable = true;
          yanky.enable = true;
        };
        dap = {
          core.enable = true;
          nlua.enable = true;
        };
        lang = {
          angular = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          ansible = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          clangd = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          # The extra's own deps (python3Packages.cmakelang/cmakelint) do not
          # exist in nixpkgs; cmake-format and cmake-lint come via extraPackages.
          cmake = {
            enable = true;
            installDependencies = false;
            installRuntimeDependencies = false;
          };
          docker = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          dotnet = {
            enable = false;
            installDependencies = false;
            installRuntimeDependencies = false;
          };
          git = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          go = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          helm = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          json = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          markdown = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          nix = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          nushell = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          python = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          rust = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          sql = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          tailwind = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          terraform = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          toml = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          typescript = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
          yaml = {
            enable = true;
            installDependencies = true;
            installRuntimeDependencies = true;
          };
        };
      };
      # minuet-ai: Claude / OpenAI / Gemini completions, triggered by hand (<A-y>) so
      # Copilot stays the only always-on source. Keys are resolved lazily at request
      # time from the environment, then `pass api/<provider>`; nothing is stored here
      # (public remote + world-readable /nix/store). Switch provider: `:Minuet change_provider`.
      plugins.minuet = ''
        local function key(env, entry)
          -- `pass show` blocks the UI thread, so a successful lookup is kept for the session.
          local cached
          return function()
            local v = vim.env[env]
            if v and v ~= "" then
              return v
            end
            if cached then
              return cached
            end
            local out = vim.fn.system({ "pass", "show", entry })
            if vim.v.shell_error ~= 0 then
              return nil
            end
            cached = vim.trim(vim.split(out, "\n")[1])
            return cached
          end
        end

        return {
          {
            dir = "${pkgs.vimPlugins.minuet-ai-nvim}",
            name = "minuet-ai.nvim",
            dependencies = { "nvim-lua/plenary.nvim" },
            event = "InsertEnter",
            opts = {
              provider = "claude",
              n_completions = 2,
              provider_options = {
                claude = {
                  model = "claude-haiku-4-5",
                  api_key = key("ANTHROPIC_API_KEY", "api/anthropic"),
                },
                openai = {
                  model = "gpt-4.1-mini",
                  api_key = key("OPENAI_API_KEY", "api/openai"),
                },
                gemini = {
                  model = "gemini-2.5-flash",
                  api_key = key("GEMINI_API_KEY", "api/gemini"),
                },
              },
            },
          },
          {
            "saghen/blink.cmp",
            opts = {
              keymap = {
                ["<A-y>"] = {
                  function(cmp)
                    cmp.show({ providers = { "minuet" } })
                  end,
                },
              },
              sources = {
                providers = {
                  minuet = {
                    name = "minuet",
                    module = "minuet.blink",
                    async = true,
                    timeout_ms = 3000,
                    score_offset = 50,
                  },
                },
              },
            },
          },
        }
      '';
      extraPackages = with pkgs; [
        nixd # Nix LSP
        alejandra # Nix formatter
        nil
        nixd
        copilot-language-server # copilot.lua + sidekick NES
        vimPlugins.plenary-nvim
        vimPlugins.obsidian-nvim
        vimPlugins.nvim-treesitter.withAllGrammars
        tailwindcss
        helm-ls
        ansible-lint
        tailwindcss-language-server
        vscode-langservers-extracted
        netcoredbg
        vscode-js-debug
        pyright
        markdown-toc
        pipx
        cmake-format
        cmake-lint
        cmake
        fsautocomplete
        csharpier
        fantomas
        vimPlugins.nvim-java-test
        angular-language-server
        typescript
        vimPlugins.nvim-treesitter.withAllGrammars
        tree-sitter
        lua5_1
        mermaid-cli
        viu
        chafa
        ast-grep
        stylua
        shfmt
        ruff
        lua-language-server
        yaml-language-server
        vim-language-server
        sqlite
        statix
      ];
      treesitterParsers = with pkgs.vimPlugins.nvim-treesitter-parsers; [
        c
        nu
        go
        jq
        xml
        css
        sql
        rst
        lua
        csv
        tsx
        cpp
        ini
        vim
        nix
        hcl
        zsh
        diff
        rust
        just
        toml
        json
        cuda
        yaml
        luap
        make
        sway
        helm
        foam
        bash
        scss
        http
        html
        jinja
        templ
        cmake
        query
        typst
        gomod
        bicep
        jsdoc
        regex
        gosum
        nginx
        proto
        goctl
        strace
        promql
        gotmpl
        python
        luadoc
        scheme
        angular
        comment
        graphql
        arduino
        c_sharp
        mermaid
        markdown
        gitcommit
        terraform
        git_config
        ssh_config
        javascript
        pymanifest
        typescript
        git_rebase
        requirements
        jinja_inline
        markdown_inline
        wgsl # WebGPU Shading Language
        templ # Go templ files
        fish
        fsharp
      ];
    };

    claude-code = {
      enable = true;
    };

    k9s = {
      enable = true;
      settings = {
        k9s = {
          ui = {
            skin = "catppuccin-macchiato";
          };
        };
      };
      skins = {
        catppuccin-macchiato = {
          k9s = {
            body = {
              fgColor = "#cad3f5";
              bgColor = "#24273a";
              logoColor = "#c6a0f6";
            };
            prompt = {
              fgColor = "#cad3f5";
              bgColor = "#1e2030";
              suggestColor = "#8aadf4";
            };
            help = {
              fgColor = "#cad3f5";
              bgColor = "#24273a";
              sectionColor = "#a6da95";
              keyColor = "#8aadf4";
              numKeyColor = "#ee99a0";
            };
            frame = {
              title = {
                fgColor = "#8bd5ca";
                bgColor = "#24273a";
                highlightColor = "#f5bde6";
                counterColor = "#eed49f";
                filterColor = "#a6da95";
              };
              border = {
                fgColor = "#c6a0f6";
                focusColor = "#b7bdf8";
              };
              menu = {
                fgColor = "#cad3f5";
                keyColor = "#8aadf4";
                numKeyColor = "#ee99a0";
              };
              crumbs = {
                fgColor = "#24273a";
                bgColor = "#ee99a0";
                activeColor = "#f0c6c6";
              };
              status = {
                newColor = "#8aadf4";
                modifyColor = "#b7bdf8";
                addColor = "#a6da95";
                pendingColor = "#f5a97f";
                errorColor = "#ed8796";
                highlightColor = "#91d7e3";
                killColor = "#c6a0f6";
                completedColor = "#6e738d";
              };
            };
            info = {
              fgColor = "#f5a97f";
              sectionColor = "#cad3f5";
            };
            views = {
              table = {
                fgColor = "#cad3f5";
                bgColor = "#24273a";
                cursorFgColor = "#363a4f";
                cursorBgColor = "#494d64";
                markColor = "#f4dbd6";
                header = {
                  fgColor = "#eed49f";
                  bgColor = "#24273a";
                  sorterColor = "#91d7e3";
                };
              };
              xray = {
                fgColor = "#cad3f5";
                bgColor = "#24273a";
                cursorColor = "#494d64";
                cursorTextColor = "#24273a";
                graphicColor = "#f5bde6";
              };
              charts = {
                bgColor = "#24273a";
                chartBgColor = "#24273a";
                dialBgColor = "#24273a";
                defaultDialColors = [
                  "#a6da95"
                  "#ed8796"
                ];
                defaultChartColors = [
                  "#a6da95"
                  "#ed8796"
                ];
                resourceColors = {
                  cpu = [
                    "#c6a0f6"
                    "#8aadf4"
                  ];
                  mem = [
                    "#eed49f"
                    "#f5a97f"
                  ];
                };
              };
              yaml = {
                keyColor = "#8aadf4";
                valueColor = "#cad3f5";
                colonColor = "#a5adcb";
              };
              logs = {
                fgColor = "#cad3f5";
                bgColor = "#24273a";
                indicator = {
                  fgColor = "#b7bdf8";
                  bgColor = "#24273a";
                  toggleOnColor = "#a6da95";
                  toggleOffColor = "#a5adcb";
                };
              };
            };
            dialog = {
              fgColor = "#eed49f";
              bgColor = "#939ab7";
              buttonFgColor = "#24273a";
              buttonBgColor = "#8087a2";
              buttonFocusFgColor = "#24273a";
              buttonFocusBgColor = "#f5bde6";
              labelFgColor = "#f4dbd6";
              fieldFgColor = "#cad3f5";
            };
          };
        };
      };
    };

    btop = {
      enable = true;
      settings = {
        color_theme = "catppuccin_macchiato";
        theme_background = false;
        vim_keys = true;
      };
    };

    bat = {
      enable = true;
      config = {
        theme = "Catppuccin Macchiato";
      };
    };

    zoxide = {
      enable = true;
      enableZshIntegration = true;
      enableNushellIntegration = true;
    };

    direnv = {
      enable = true;
      enableZshIntegration = true;
      enableNushellIntegration = true;
      nix-direnv.enable = true;
    };

    nushell = {
      enable = true;
      loadSessionVariables = false; # keep legacy default (stateVersion < 26.11)

      # home.shellAliases is merged in too; sesh's `s` uses bash `$(...)`,
      # which nushell cannot parse, so override it with a subexpression.
      shellAliases = shellAliases // {
        s = lib.mkForce "sesh connect (sesh list --icons | fzf --ansi)";
      };

      environmentVariables = {
        EDITOR = "nvim";
        DIRENV_LOG_FORMAT = "";
      };

      extraConfig = lib.mkMerge [
        ''
        # Catppuccin Macchiato color palette
        let catppuccin_macchiato = {
            rosewater: "#f4dbd6"
            flamingo: "#f0c6c6"
            pink: "#f5bde6"
            mauve: "#c6a0f6"
            red: "#ed8796"
            maroon: "#ee99a0"
            peach: "#f5a97f"
            yellow: "#eed49f"
            green: "#a6da95"
            teal: "#8bd5ca"
            sky: "#91d7e3"
            sapphire: "#7dc4e4"
            blue: "#8aadf4"
            lavender: "#b7bdf8"
            text: "#cad3f5"
            subtext1: "#b8c0e0"
            subtext0: "#a5adcb"
            overlay2: "#939ab7"
            overlay1: "#8087a2"
            overlay0: "#6e738d"
            surface2: "#5b6078"
            surface1: "#494d64"
            surface0: "#363a4f"
            base: "#24273a"
            mantle: "#1e2030"
            crust: "#181926"
        }

        let catppuccin_theme = {
            separator: $catppuccin_macchiato.overlay0
            leading_trailing_space_bg: { attr: n }
            header: { fg: $catppuccin_macchiato.blue attr: b }
            empty: $catppuccin_macchiato.lavender
            bool: $catppuccin_macchiato.lavender
            int: $catppuccin_macchiato.peach
            filesize: $catppuccin_macchiato.teal
            duration: $catppuccin_macchiato.lavender
            date: $catppuccin_macchiato.mauve
            range: $catppuccin_macchiato.text
            float: $catppuccin_macchiato.peach
            string: $catppuccin_macchiato.green
            nothing: $catppuccin_macchiato.overlay0
            binary: $catppuccin_macchiato.peach
            cell-path: $catppuccin_macchiato.lavender
            row_index: { fg: $catppuccin_macchiato.mauve attr: b }
            record: $catppuccin_macchiato.text
            list: $catppuccin_macchiato.text
            block: $catppuccin_macchiato.text
            hints: $catppuccin_macchiato.overlay0
            search_result: { fg: $catppuccin_macchiato.base bg: $catppuccin_macchiato.yellow }

            shape_and: { fg: $catppuccin_macchiato.mauve attr: b }
            shape_binary: { fg: $catppuccin_macchiato.mauve attr: b }
            shape_block: { fg: $catppuccin_macchiato.blue attr: b }
            shape_bool: $catppuccin_macchiato.lavender
            shape_closure: { fg: $catppuccin_macchiato.teal attr: b }
            shape_custom: $catppuccin_macchiato.teal
            shape_datetime: { fg: $catppuccin_macchiato.teal attr: b }
            shape_directory: $catppuccin_macchiato.sapphire
            shape_external: $catppuccin_macchiato.sapphire
            shape_externalarg: { fg: $catppuccin_macchiato.green attr: b }
            shape_external_resolved: { fg: $catppuccin_macchiato.green attr: b }
            shape_filepath: $catppuccin_macchiato.sapphire
            shape_flag: { fg: $catppuccin_macchiato.maroon attr: b }
            shape_float: { fg: $catppuccin_macchiato.peach attr: b }
            shape_garbage: { fg: $catppuccin_macchiato.text bg: $catppuccin_macchiato.red attr: b }
            shape_glob_interpolation: { fg: $catppuccin_macchiato.sapphire attr: b }
            shape_globpattern: { fg: $catppuccin_macchiato.sapphire attr: b }
            shape_int: { fg: $catppuccin_macchiato.peach attr: b }
            shape_internalcall: { fg: $catppuccin_macchiato.blue attr: b }
            shape_keyword: { fg: $catppuccin_macchiato.mauve attr: b }
            shape_list: { fg: $catppuccin_macchiato.sapphire attr: b }
            shape_literal: $catppuccin_macchiato.blue
            shape_match_pattern: $catppuccin_macchiato.green
            shape_matching_brackets: { attr: u }
            shape_nothing: $catppuccin_macchiato.lavender
            shape_operator: $catppuccin_macchiato.sky
            shape_or: { fg: $catppuccin_macchiato.mauve attr: b }
            shape_pipe: { fg: $catppuccin_macchiato.mauve attr: b }
            shape_range: { fg: $catppuccin_macchiato.yellow attr: b }
            shape_record: { fg: $catppuccin_macchiato.sapphire attr: b }
            shape_redirection: { fg: $catppuccin_macchiato.mauve attr: b }
            shape_signature: { fg: $catppuccin_macchiato.teal attr: b }
            shape_string: $catppuccin_macchiato.green
            shape_string_interpolation: { fg: $catppuccin_macchiato.sapphire attr: b }
            shape_table: { fg: $catppuccin_macchiato.blue attr: b }
            shape_variable: { fg: $catppuccin_macchiato.flamingo attr: i }
            shape_vardecl: { fg: $catppuccin_macchiato.flamingo attr: i }
            shape_raw_string: { fg: $catppuccin_macchiato.pink attr: b }
        }

        $env.config = ($env.config | merge {
            show_banner: false
            color_config: $catppuccin_theme
            edit_mode: vi
            float_precision: 2
            use_ansi_coloring: true
            bracketed_paste: true
            highlight_resolved_externals: false

            ls: {
                use_ls_colors: true
                clickable_links: true
            }

            rm: {
                always_trash: false
            }

            table: {
                mode: rounded
                index_mode: always
                show_empty: true
                padding: { left: 1, right: 1 }
                trim: {
                    methodology: wrapping
                    wrapping_try_keep_words: true
                    truncating_suffix: "..."
                }
            }

            history: {
                max_size: 100_000
                sync_on_enter: true
                file_format: "plaintext"
                isolation: false
            }

            completions: {
                case_sensitive: false
                quick: true
                partial: true
                algorithm: "prefix"
                use_ls_colors: true
            }

            cursor_shape: {
                emacs: block
                vi_insert: block
                vi_normal: underscore
            }

            shell_integration: {
                osc2: true
                osc7: true
                osc8: true
                osc9_9: false
                osc133: true
                osc633: true
                reset_application_mode: true
            }

            explore: {
                status_bar_background: { fg: $catppuccin_macchiato.crust bg: $catppuccin_macchiato.subtext1 }
                command_bar_text: { fg: $catppuccin_macchiato.subtext1 }
                highlight: { fg: $catppuccin_macchiato.base bg: $catppuccin_macchiato.yellow }
                status: {
                    error: { fg: $catppuccin_macchiato.text bg: $catppuccin_macchiato.red }
                    warn: {}
                    info: {}
                }
                selected_cell: { bg: $catppuccin_macchiato.surface1 }
            }
        })

        # Custom function: cd + ls
        def --env cx [arg] {
            cd $arg
            ls -l
        }

        # argo CLI against mistwolf-dev, same behaviour as the zsh argo()
        # function: a cached 1 h argo-cli token, reused for 55 min, and
        # `argo -w <command>` to write with the kubeconfig's own identity.
        @complete external
        def --wrapped argo [...args] {
            if ($args | is-not-empty) and $args.0 == "-w" {
                let rest = ($args | skip 1)
                if ($rest | is-empty) {
                    error make --unspanned { msg: "argo: -w needs a command" }
                }
                print -e "argo: write mode, kubeconfig context mistwolf-dev"
                with-env { ARGO_NAMESPACE: ($env.ARGO_NAMESPACE? | default "argo-workflows") } {
                    ^argo --context mistwolf-dev ...$rest
                }
                return
            }
            if ($env.ARGO_SERVER? | is-not-empty) or ($args | is-empty) or ($args.0 in ["version" "completion" "help" "-h" "--help"]) {
                ^argo ...$args
                return
            }
            let cache = ($env.XDG_CACHE_HOME? | default ($env.HOME | path join ".cache") | path join "argo-cli" "token")
            match $args.0 {
                "logout" => { rm -f $cache; print -e "argo: token dropped"; return }
                "login" => { rm -f $cache }
                _ => {}
            }
            let fresh = ($cache | path exists) and ((ls $cache).0.modified > ((date now) - 55min))
            if not $fresh {
                let r = (do { ^kubectl --context mistwolf-dev -n argo-workflows create token argo-cli --duration=1h } | complete)
                if $r.exit_code != 0 {
                    error make --unspanned { msg: "argo: could not mint an argo-cli token (kubectl context mistwolf-dev)" }
                }
                ^mkdir -p -m 700 ($cache | path dirname)
                $r.stdout | str trim | ^sh -c 'umask 077 && cat > "$1"' sh $cache
            }
            if $args.0 == "login" {
                let until = ((ls $cache).0.modified + 1hr | format date "%H:%M")
                print -e $"argo: argo-cli token valid until ($until)"
                return
            }
            with-env {
                ARGO_SERVER: "workflows-cli.tailc90e09.ts.net:443"
                ARGO_HTTP1: "true"
                ARGO_SECURE: "true"
                ARGO_NAMESPACE: ($env.ARGO_NAMESPACE? | default "argo-workflows")
                ARGO_TOKEN: $"Bearer (open --raw $cache | str trim)"
            } {
                # `argo list` without its own -o/--output returns a nushell
                # table (filterable: `argo list | where status == Failed`).
                let has_output = ($args | any {|a| $a =~ '^(-o|--output)' })
                if $args.0 == "list" and not $has_output {
                    argo-list-table (^argo ...$args -o json)
                } else {
                    ^argo ...$args
                }
            }
        }

        def argo-list-table [raw: string] {
            if not ($raw | str trim | str starts-with "[") { return [] }
            let rows = ($raw | from json | each {|w|
                let started = ($w.status.startedAt? | default $w.metadata.creationTimestamp | into datetime)
                let finished = ($w.status.finishedAt? | if $in == null { null } else { $in | into datetime })
                {
                    name: $w.metadata.name
                    namespace: $w.metadata.namespace
                    status: ($w.status.phase? | default "Pending")
                    started: $started
                    duration: (((($finished | default (date now)) - $started) / 1sec | math floor) * 1sec)
                    progress: ($w.status.progress? | default "")
                    message: ($w.status.message? | default "")
                }
            })
            # Like argo's own table: namespace only matters with -A.
            if ($rows | get namespace | uniq | length) > 1 { $rows } else { $rows | reject namespace }
        }
      ''
        # atuin on macOS (Homebrew): the init that home-manager would generate at build
        # time is written at switch time (darwin/home-manager.nix, atuinNushellInit).
        # Loaded last, after fzf, so atuin keeps ctrl-r; skipped while it is missing.
        (lib.mkIf isDarwin (
          lib.mkOrder 2000 ''
            const atuin_init = "${homeDir}/.local/state/atuin/init.nu"
            source (if ($atuin_init | path exists) { $atuin_init } else { null })
          ''
        ))
      ];
    };

    eza = {
      enable = true;
      enableZshIntegration = true;
      enableNushellIntegration = false; # keep nushell built-in structured ls
      icons = "auto";
      git = true;
    };

    fzf = {
      enable = true;
      # Atuin owns Ctrl-R for shell history
      historyWidget.command = "";
      tmux = {
        enableShellIntegration = true;
      };
    };

    firefox = {
      enable = true;
      # macOS: the nixpkgs build is unsigned, so after every update macOS treats
      # it as a different app and blocks the old profile ("missing profile").
      # There the signed Mozilla build comes from the Homebrew cask instead.
      package = if pkgs.stdenv.hostPlatform.isDarwin then null else pkgs.firefox;
    };

    bun.enable = true;

    opencode = {
      enable = true;
    };

    television = {
      enable = true;
      enableZshIntegration = true;
      channels = import ./television/channels.nix;
    };

  }; # end programs

}
