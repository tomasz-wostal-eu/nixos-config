{
  config,
  pkgs,
  lib,
  home-manager,
  ...
}:

let
  user = "twostal";
  sharedFiles = import ../shared/files.nix { inherit config pkgs; };
  ollama = import ../shared/ollama.nix { inherit pkgs; };
  additionalFiles = import ./files.nix { inherit user config pkgs; };
  shared = import ../shared/home-manager.nix { inherit config pkgs lib; };
in
{
  imports = [
    ./dock
  ];

  # It me
  users.users.${user} = {
    name = "${user}";
    home = "/Users/${user}";
    isHidden = false;
    shell = pkgs.zsh;
  };

  homebrew = {
    enable = true;
    taps = [
      {
        name = "nikitabobko/tap";
        trusted = true;
      }
      {
        name = "timvw/tap";
        trusted = true;
      }
      {
        name = "floci-io/floci";
        trusted = true;
      }
    ];
    brews = pkgs.callPackage ./brews.nix { };
    casks = pkgs.callPackage ./casks.nix { };
    onActivation = {
      # Homebrew first: refresh formulae on every switch (wt, workmux, tea, gh ...).
      autoUpdate = true;
      upgrade = true;
      cleanup = "uninstall";
      # Homebrew 4.6+ requires an explicit flag when `brew bundle --cleanup`
      # would uninstall formulae/casks during non-interactive activation.
      extraFlags = [ "--force" ];
    };

    # These app IDs are from using the mas CLI app
    # mas = mac app store
    # https://github.com/mas-cli/mas
    #
    # $ nix shell nixpkgs#mas
    # $ mas search <app name>
    #
    # If you have previously added these apps to your Mac App Store profile (but not installed them on this system),
    # you may receive an error message "Redownload Unavailable with This Apple ID".
    # This message is safe to ignore. (https://github.com/dustinlyons/nixos-config/issues/83)
    masApps = {
      # "wireguard" = 1451685025;
    };
  };

  # Enable home-manager
  home-manager = {
    useGlobalPkgs = true;
    users.${user} =
      {
        pkgs,
        config,
        lib,
        lazyvim,
        ...
      }:
      let
        claudeCode = import ../shared/claude-code.nix { inherit pkgs lib; };
        piAgent = import ./pi-agent.nix {
          inherit pkgs lib;
          mcpJson = import ../shared/pi-mcp.nix { inherit pkgs lib; };
        };
      in
      {
        home = {
          enableNixpkgsReleaseCheck = false;
          packages = pkgs.callPackage ./packages.nix { };
          file = lib.mkMerge [
            sharedFiles
            additionalFiles
            claudeCode.files
          ];
          activation.claudeCode = claudeCode.activation;
          # atuin's agent hooks: every shell command Claude Code, codex and pi
          # run lands in atuin history with the agent as author (hidden from
          # ctrl-r by default; `atuin search --author '$all-agent'`). atuin
          # writes them itself: claude's settings.json and codex's hooks.json
          # (plus the trust hashes codex keeps in config.toml) are mutable, and
          # re-running leaves other hooks alone. atuin is the Homebrew formula: run
          # it through /opt/homebrew/bin, the path atuin then writes into the hook
          # commands (it replaces hooks that name another atuin path).
          activation.atuinAgentHooks = lib.hm.dag.entryAfter [ "writeBoundary" "claudeCode" ] ''
            atuin_bin=/opt/homebrew/bin/atuin
            agent_dirs="claude-code:.claude codex:.codex pi:.pi/agent"
            [ -x "$atuin_bin" ] || { echo "atuin: $atuin_bin missing, agent hooks skipped" >&2; agent_dirs=""; }
            for agent_dir in $agent_dirs; do
              agent=''${agent_dir%%:*}
              [ -d "$HOME/''${agent_dir#*:}" ] || continue
              if [ -n "''${DRY_RUN:-}" ]; then
                echo "atuin: would install hooks for $agent"
              else
                "$atuin_bin" hook install "$agent" >/dev/null 2>&1 \
                  || echo "atuin: hook install for $agent failed" >&2
              fi
            done
          '';
          # Nushell's atuin init (shared/home-manager.nix sources it when present).
          # home-manager generates it at build time with the package, which here
          # only forwards to the formula; Homebrew installs that after the build,
          # so it is generated at switch time instead (Homebrew runs first).
          activation.atuinNushellInit = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
            init="$HOME/.local/state/atuin/init.nu"
            if [ ! -x /opt/homebrew/bin/atuin ]; then
              echo "atuin: /opt/homebrew/bin/atuin missing, $init not written" >&2
            elif [ -n "''${DRY_RUN:-}" ]; then
              echo "atuin: would write $init"
            else
              mkdir -p "$(dirname "$init")"
              if /opt/homebrew/bin/atuin init nu > "$init.tmp" 2>/dev/null; then
                mv "$init.tmp" "$init"
              else
                rm -f "$init.tmp"; echo "atuin: init nu failed, $init kept" >&2
              fi
            fi
          '';
          # ~/.pi/agent: mcp.json and subagents.json as managed copies, the nix keys
          # of settings.json merged in (pi writes all three; see pi-agent.nix).
          activation.piAgent = piAgent.activation;
          stateVersion = "23.11";
          shellAliases = shared.shellAliases;
          sessionPath = [ "$HOME/.local/bin" ];
        };
        imports = [
          lazyvim.homeManagerModules.default
          ../shared/completions.nix
        ];
        # neovim comes from Homebrew (brews.nix) with a plain LazyVim in ~/dotfiles/nvim:
        # the lazyvim-nix module disables Mason for good. Linux keeps the module, because
        # Mason's downloaded binaries do not run on NixOS. Switched off here and not with
        # `!isDarwin` in shared/home-manager.nix: that reads pkgs, and the module changes
        # pkgs (overlays) depending on `enable`, which is an infinite recursion on Linux.
        programs = lib.recursiveUpdate shared.programs {
          neovim.enable = false;
          lazyvim.enable = false;
        };

        # Pull Google Calendar into ~/.local/share/calendars every 15 min so
        # khal has fresh data. darwin only: the OAuth token lives on this host.
        launchd.agents.vdirsyncer = {
          enable = true;
          config = {
            ProgramArguments = [
              "${pkgs.writeShellScript "vdirsyncer-sync" ''
                # launchd hands over a bare PATH; the config's `.fetch` hooks
                # shell out to `cat` for the OAuth client id/secret.
                export PATH="${pkgs.coreutils}/bin:$PATH"
                vd=${pkgs.vdirsyncer}/bin/vdirsyncer
                echo "=== $(date '+%Y-%m-%d %H:%M:%S') vdirsyncer sync ==="
                # -v ERROR: Google returns duplicate hrefs, and the resulting
                # ~100 "Skipping identical href" warnings per run would bloat the log.
                "$vd" -v ERROR sync && exit 0

                # Changing `collections` in the config makes every later sync
                # abort with "Detected change in config file, please run
                # discover" — deliberate on vdirsyncer's part, but as a timed
                # agent it just fails silently every cycle until noticed.
                # Discover is run only on failure, never pre-emptively: doing it
                # each cycle would defeat that guard and silently adopt any new
                # remote calendar. Note the retry DOES accept new collections.
                echo "sync failed -> discover + one retry"
                yes | "$vd" -v ERROR discover >/dev/null 2>&1 || true
                exec "$vd" -v ERROR sync
              ''}"
            ];
            RunAtLoad = true;
            StartInterval = 900;
            StandardOutPath = "/Users/${user}/Library/Logs/vdirsyncer.log";
            StandardErrorPath = "/Users/${user}/Library/Logs/vdirsyncer.log";
            ProcessType = "Background";
            LowPriorityIO = true;
          };
        };

        # Mail sync. Deliberately NOT `gmi sync`: that pushes before it pulls,
        # so a local state that is behind (interrupted pull, fresh clone) reads
        # as mass local deletion and trashes those messages in Gmail — which is
        # exactly what happened on 2026-08-26. Pulling first and pushing only
        # after the pull succeeded makes that ordering impossible.
        launchd.agents.mailsync = {
          enable = true;
          config = {
            ProgramArguments = [
              "${pkgs.writeShellScript "mailsync" ''
                export PATH="${pkgs.coreutils}/bin:$PATH"
                gmi=${pkgs.lieer}/bin/gmi
                echo "=== $(date '+%Y-%m-%d %H:%M:%S') mailsync ==="
                rc=0
                for repo in gmail itomm; do
                  d="$HOME/Mail/$repo"
                  [ -d "$d" ] || continue
                  if "$gmi" pull -C "$d" -q -s; then
                    "$gmi" push -C "$d" -q -s || { echo "push failed: $repo"; rc=1; }
                  else
                    # No push on a failed pull — that is the whole point.
                    echo "pull failed: $repo (skipping push)"
                    rc=1
                  fi
                done
                ${pkgs.notmuch}/bin/notmuch new --quiet || rc=1
                exit $rc
              ''}"
            ];
            RunAtLoad = true;
            StartInterval = 300;
            StandardOutPath = "/Users/${user}/Library/Logs/mailsync.log";
            StandardErrorPath = "/Users/${user}/Library/Logs/mailsync.log";
            ProcessType = "Background";
            LowPriorityIO = true;
          };
        };

        # git-bug keeps issues as git refs, so "syncing with Codeberg" is just a
        # fetch/push of refs/bugs — no Forgejo API involved (bugwarrior has no
        # gitea service at all). Each repo is handled independently so one dead
        # remote cannot abort the rest, then bugwarrior imports into taskwarrior.
        launchd.agents.bugsync = {
          enable = true;
          config = {
            ProgramArguments = [
              "${pkgs.writeShellScript "bugsync" ''
                export PATH="${pkgs.coreutils}/bin:${pkgs.git}/bin:${pkgs.git-bug}/bin:${pkgs.taskwarrior2}/bin:$PATH"
                echo "=== $(date '+%Y-%m-%d %H:%M:%S') bugsync ==="
                rc=0
                # Transport is plain `git`, not `git-bug pull/push`. git-bug uses
                # go-git, which insists on an SSH agent and will not read the key
                # file itself — and launchd agents do not inherit SSH_AUTH_SOCK
                # (`launchctl getenv SSH_AUTH_SOCK` is empty), so git-bug's own
                # transport fails here with "SSH agent requested but
                # SSH_AUTH_SOCK not-specified". git shells out to OpenSSH, which
                # reads ~/.ssh/personal directly and works unattended.
                # Refspecs are deliberately non-forced: a bug edited on two
                # machines gets rejected rather than clobbered — resolve those
                # interactively with `git bug pull`, where the agent is present.
                # --no-verify skips pre-push hooks: several repos lint code there
                # (terraform fmt, bun) and those tools are not on the launchd
                # PATH — but we are pushing bug refs, not code, so running a code
                # linter over them is meaningless anyway.
                refs="refs/bugs/*:refs/bugs/* refs/identities/*:refs/identities/*"
                for r in cd-homelab drift-warden hydro-habitat \
                         iac-hetzner mistwolf-tech mistwolf-video-producer \
                         nexus-hetzner publishing-queue wostal-cloud wostal-eu; do
                  d="$HOME/projects/$r"
                  [ -d "$d/.git" ] || continue
                  ( cd "$d" \
                      && git fetch -q origin $refs 2>/dev/null \
                      && git push -q --no-verify origin $refs 2>/dev/null ) \
                    || { echo "sync failed: $r"; rc=1; }
                done
                ${pkgs.python3Packages.bugwarrior}/bin/bugwarrior pull || rc=1
                # Codeberg's native tracker — the issues actually worked from.
                # bugwarrior cannot see these at all (no forgejo service).
                "$HOME/.local/bin/codeberg-tasks" || rc=1
                exit $rc
              ''}"
            ];
            RunAtLoad = true;
            StartInterval = 300;
            StandardOutPath = "/Users/${user}/Library/Logs/bugsync.log";
            StandardErrorPath = "/Users/${user}/Library/Logs/bugsync.log";
            ProcessType = "Background";
            LowPriorityIO = true;
          };
        };

        # llama.cpp server with the local classifier model behind pi's jev/auto router
        # (modules/shared/config/pi/jev-router.ts). It replaces the hand-made plist of
        # the same label: boot that one out and delete it before the switch (README, pi).
        launchd.agents."tech.mistwolf.llama-local-classifier" = {
          enable = true;
          config = {
            Label = "tech.mistwolf.llama-local-classifier";
            ProgramArguments = [
              "${pkgs.writeShellScript "start-local-classifier" (builtins.readFile ../shared/config/pi/start-local-classifier.sh)}"
            ];
            RunAtLoad = true;
            KeepAlive = true;
            ProcessType = "Interactive";
            LowPriorityIO = true;
            StandardOutPath = "/tmp/llama-local-classifier.log";
            StandardErrorPath = "/tmp/llama-local-classifier.log";
          };
        };

        # Relay 127.0.0.1:ollamaRelayPort to the Ollama box on the LAN. launchd
        # accepts each connection and runs nc with it as stdin/stdout. nc is an
        # Apple binary, so Local Network Privacy lets it through (see ollama.nix).
        launchd.agents.ollama-relay = {
          enable = true;
          config = {
            Label = "tech.mistwolf.ollama-relay";
            ProgramArguments = [
              "/usr/bin/nc"
              ollama.ollamaLanHost
              ollama.ollamaLanPort
            ];
            inetdCompatibility.Wait = false;
            Sockets.Listeners = {
              SockNodeName = "127.0.0.1";
              SockServiceName = ollama.ollamaRelayPort;
              SockType = "stream";
            };
          };
        };

        # Keep Docker Desktop lean: images live in the registry cache on the
        # NAS, so anything unused for 2 days is safe to drop and re-pull.
        # k3d node containers are excluded so a stopped cluster survives.
        # `until` on containers and images is the creation time (Docker keeps
        # no last-used timestamp), so a container created over 2 days ago is
        # removed once stopped; `docker compose up` recreates it.
        # Unused named volumes are removed too, decided 24.11: a volume no
        # container uses, a stopped compose stack's database included, is gone
        # on the next run. Keep data you need outside Docker volumes.
        launchd.agents.docker-prune = {
          enable = true;
          config = {
            ProgramArguments = [
              "${pkgs.writeShellScript "docker-prune" ''
                d=${pkgs.docker}/bin/docker
                echo "=== $(date '+%Y-%m-%d %H:%M:%S') docker-prune ==="
                # Never start Docker Desktop just to clean it.
                "$d" info >/dev/null 2>&1 || { echo "docker not running, skipping"; exit 0; }
                rc=0
                "$d" container prune -f --filter until=48h --filter 'label!=app=k3d' || rc=1
                "$d" image prune -af --filter until=48h || rc=1
                "$d" builder prune -af --filter until=48h || rc=1
                # -a: named volumes as well, not only anonymous ones.
                "$d" volume prune -af || rc=1
                "$d" system df
                exit $rc
              ''}"
            ];
            RunAtLoad = false;
            # Calendar, not StartInterval: launchd runs a missed calendar job
            # after wake, an interval job just waits for the next tick.
            StartCalendarInterval = [ { Hour = 12; Minute = 0; } ];
            StandardOutPath = "/Users/${user}/Library/Logs/docker-prune.log";
            StandardErrorPath = "/Users/${user}/Library/Logs/docker-prune.log";
            ProcessType = "Background";
            LowPriorityIO = true;
          };
        };

        # Laptop backup with restic to the home NAS (CO-133, decided in CO-64).
        # Repository: the laptop-backup share, mounted over the LAN by autofs
        # (/etc/auto_nfs, kept by hand). Away from home the share does not
        # answer, the job skips quietly and the missing last-success file is
        # what a watchdog assertion looks at (48 h). Why LAN only: the NAS runs
        # Tailscale in userspace mode and sees every tailnet client as 127.0.0.1,
        # the address the cluster nodes also come from.
        # The repository password lives in the login Keychain (item
        # restic-laptop), because the copy in `pass` is encrypted to a key with a
        # passphrase and an unattended job cannot answer pinentry. Add it with:
        #   security add-generic-password -U -a restic -s restic-laptop -T /usr/bin/security -w "$(pass show backup/restic-laptop)"
        # Retention 7 daily, 4 weekly, 12 monthly. Prune and a 2 % data check run
        # on Sundays only: both read a lot over NFS.
        # Full Disk Access: grant it to /opt/homebrew/bin/restic (System Settings, Privacy & Security).
        # Exit 3 of restic means unreadable files (typically a missing Full Disk
        # Access grant): the snapshot is kept, last-success is NOT updated.
        launchd.agents.restic-laptop = {
          enable = true;
          config = {
            ProgramArguments = [
              "${pkgs.writeScript "restic-laptop" ''
                #!/bin/sh
                # Plain /bin/sh on purpose, not writeShellScript (bash from the nix store): the agent
                # runs `sh -c "exec <script>"`, so the process macOS attributes the file access to is
                # the script's interpreter. With the store bash the Full Disk Access grant on /bin/sh
                # never applied (exit 3, 1305 unreadable files under ~/Library, 1.12). POSIX only.
                # restic from Homebrew (brews.nix): /opt/homebrew/bin/restic keeps its path across
                # upgrades, so the Full Disk Access grant survives; a nix store path changes with every bump.
                export PATH="${pkgs.coreutils}/bin:/opt/homebrew/bin:/usr/bin:/bin"
                [ -x /opt/homebrew/bin/restic ] || { echo "restic missing (brew install restic)"; exit 1; }
                repo=/System/Volumes/Data/mnt/laptop-backup/restic
                state=/Users/${user}/.local/state/restic-laptop
                mkdir -p "$state"
                export RESTIC_REPOSITORY="$repo"
                export RESTIC_PASSWORD_COMMAND="/usr/bin/security find-generic-password -a restic -s restic-laptop -w"
                export RESTIC_CACHE_DIR=/Users/${user}/Library/Caches/restic
                echo "=== $(date '+%Y-%m-%d %H:%M:%S') restic-laptop ==="
                # autofs mounts on first access; away from home that hangs or fails.
                # Right after a wake the network or the NFS mount can lag behind launchd (6 and 7 Dec: two
                # days skipped at home after a single check). Try for about ten minutes before giving up.
                n=0
                until timeout 30 test -f "$repo/config"; do
                  n=$((n + 1))
                  if [ "$n" -ge 10 ]; then echo "NAS repository not reachable after $n tries, skipping"; exit 0; fi
                  echo "NAS repository not reachable (try $n of 10), waiting 30 s"
                  sleep 30
                done
                # An interactive `restic ls | head` died of SIGPIPE on 1.12 and left its lock in the
                # repo. Plain `restic unlock` removes only stale locks (older than 30 min, or from a
                # gone process on this host), so it is safe here.
                restic unlock || echo "restic unlock failed, continuing"
                rc=0
                restic backup /Users/${user} --host laptop --tag scheduled \
                  --exclude-file=${pkgs.writeText "restic-laptop-excludes" ''
                    # caches and tool state that is downloaded again
                    /Users/${user}/Library/Caches
                    /Users/${user}/.cache
                    /Users/${user}/.npm
                    /Users/${user}/.gradle
                    /Users/${user}/.bun
                    /Users/${user}/.pub-cache
                    /Users/${user}/.android
                    /Users/${user}/.config/.android
                    /Users/${user}/go/pkg
                    /Users/${user}/.vscode/extensions
                    /Users/${user}/.local/share/nvim
                    /Users/${user}/.local/share/containers
                    /Users/${user}/.Trash
                    # cloud files streamed on demand (Google Drive was 957 GB, reading them downloads
                    # them) and the File Provider databases behind them
                    /Users/${user}/Library/CloudStorage
                    /Users/${user}/Library/Mobile Documents
                    /Users/${user}/Library/Application Support/FileProvider
                    # virtual machines, SDKs, other people's app data
                    /Users/${user}/Library/Containers/com.docker.docker
                    /Users/${user}/Library/Application Support/Claude/vm_bundles
                    /Users/${user}/Library/Application Support/Google
                    /Users/${user}/Library/Application Support/Steam
                    /Users/${user}/Library/Android
                    /Users/${user}/Library/Developer
                    /Users/${user}/Library/Metadata
                    /Users/${user}/.config/colima
                    # one Apple preferences plist the user cannot read (permission denied, 1.12); it made
                    # every run exit 3. Nothing to restore from it.
                    /Users/${user}/Library/Group Containers/group.com.apple.secure-control-center-preferences
                    # CI runner working directories
                    /Users/${user}/actions-runner/_work
                    /Users/${user}/gha-runner/_work
                    # build output inside projects and worktrees
                    **/node_modules
                    **/.venv
                    **/.terraform
                  ''} \
                  --exclude-caches 2>"$state/last-backup-errors" || rc=$?
                cat "$state/last-backup-errors" >&2
                echo "backup exit $rc"
                final=$rc
                case $rc in
                  0) date -u +%Y-%m-%dT%H:%M:%SZ > "$state/last-success" ;;
                  3)
                    # macOS keeps some Apple caches and telemetry stores unreadable even with Full Disk
                    # Access, and which files fail changes from day to day (12, 13 and 16 Dec: 2 to 7 files
                    # under Biome, DuetExpertCenter, Daemon Containers, Group Containers/group.com.apple.*).
                    # Exit 3 counts as a success only when every error is one of those. One error anywhere
                    # else (a lost grant shows up in Documents, Mail, projects), or none recognised, stays a failure.
                    apple='^error: .*open /Users/${user}/Library/(Biome|DuetExpertCenter|Daemon Containers|Group Containers/group\.com\.apple\.)[^:]*: operation not permitted'
                    n_all=$(grep -c '^error:' "$state/last-backup-errors" || true)
                    n_other=$(grep '^error:' "$state/last-backup-errors" | grep -v -E "$apple" | grep -c . || true)
                    if [ "$n_all" -gt 0 ] && [ "$n_other" -eq 0 ]; then
                      echo "exit 3 tolerated: all $n_all unreadable files are protected Apple stores; last-success updated"
                      date -u +%Y-%m-%dT%H:%M:%SZ > "$state/last-success"
                      final=0
                    else
                      echo "some files could not be read (Full Disk Access?), $n_other outside the tolerated paths; last-success not updated"
                    fi ;;
                  *) echo "backup failed" ;;
                esac
                echo "$rc $(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$state/last-run"
                [ "$rc" = 0 ] || [ "$rc" = 3 ] || exit "$rc"
                # last-maintenance: "<rc> <UTC time> <step>", step = ok|forget|prune|check. Read by the
                # content-ops watchdog A23, which otherwise only sees last-success (backup).
                m=ok
                restic forget --retry-lock 10m --host laptop --keep-daily 7 --keep-weekly 4 --keep-monthly 12 || m=forget
                if [ "$m" = ok ] && [ "$(date +%u)" = 7 ]; then
                  restic prune --retry-lock 10m || m=prune
                  if [ "$m" = ok ]; then restic check --retry-lock 10m --read-data-subset=2% || m=check; fi
                fi
                mrc=0; [ "$m" = ok ] || mrc=1
                echo "$mrc $(date -u +%Y-%m-%dT%H:%M:%SZ) $m" > "$state/last-maintenance"
                [ "$mrc" = 0 ] || { echo "maintenance failed at $m"; exit 1; }
                exit "$final"
              ''}"
            ];
            RunAtLoad = false;
            # Calendar, not StartInterval: a run missed while the laptop sleeps
            # happens after wake. Docker-prune is at 12:00, this is one hour later.
            StartCalendarInterval = [ { Hour = 13; Minute = 0; } ];
            StandardOutPath = "/Users/${user}/Library/Logs/restic-laptop.log";
            StandardErrorPath = "/Users/${user}/Library/Logs/restic-laptop.log";
            ProcessType = "Background";
            LowPriorityIO = true;
            Nice = 10;
          };
        };

        # Watchdog for the local k3d cluster (drift-warden DW-372). From 21.11 to
        # 25.11 its containers ran but k3s did not listen (the server node had
        # come back on another address), and every arm64 build fell back to
        # Hetzner without anyone noticing. Every 15 minutes this runs
        # `k3d-local.sh repair` from drift-warden's origin/main: silent while the
        # API answers or the cluster is stopped on purpose; otherwise it restarts
        # the cluster in order and logs what it saw. The script is read from
        # origin/main, not copied here, so there is one copy of the logic.
        launchd.agents.k3d-watchdog = {
          enable = true;
          config = {
            ProgramArguments = [
              "${pkgs.writeShellScript "k3d-watchdog" ''
                export PATH="${pkgs.docker}/bin:${pkgs.curl}/bin:${pkgs.git}/bin:${pkgs.coreutils}/bin:/usr/bin:/bin"
                repo="$HOME/projects/drift-warden"
                docker info >/dev/null 2>&1 || exit 0   # Docker Desktop not running: nothing to watch
                git -C "$repo" fetch -q origin main 2>/dev/null || true   # offline: use the last fetched main
                tmp=$(mktemp)
                trap 'rm -f "$tmp"' EXIT
                if ! git -C "$repo" show origin/main:scripts/local/k3d-local.sh > "$tmp" 2>/dev/null; then
                  echo "=== $(date '+%Y-%m-%d %H:%M:%S') k3d-watchdog: no scripts/local/k3d-local.sh on drift-warden origin/main ==="
                  exit 1
                fi
                out=$(bash "$tmp" repair 2>&1); rc=$?
                if [ -n "$out" ] || [ "$rc" -ne 0 ]; then
                  echo "=== $(date '+%Y-%m-%d %H:%M:%S') k3d-watchdog (exit $rc) ==="
                  printf '%s\n' "$out"
                fi
                exit $rc
              ''}"
            ];
            RunAtLoad = true;
            StartInterval = 900;
            StandardOutPath = "/Users/${user}/Library/Logs/k3d-watchdog.log";
            StandardErrorPath = "/Users/${user}/Library/Logs/k3d-watchdog.log";
            ProcessType = "Background";
          };
        };

        # Weekly cleanup of the caches that grow without bound on this laptop:
        # Nix generations and the store paths only they kept alive, the uv
        # cache and the pnpm store. Each step is independent, so one missing
        # tool does not skip the others. System generations (root) stay with
        # `nix run .#clean`.
        launchd.agents.disk-cleanup = {
          enable = true;
          config = {
            ProgramArguments = [
              "${pkgs.writeShellScript "disk-cleanup" ''
                export PATH="${pkgs.coreutils}/bin:/etc/profiles/per-user/${user}/bin:/run/current-system/sw/bin:$PATH"
                set -o pipefail
                echo "=== $(date '+%Y-%m-%d %H:%M:%S') disk-cleanup ==="
                df -h "$HOME" | tail -1
                rc=0
                nix-collect-garbage --delete-older-than 14d 2>&1 | tail -1 || rc=1
                if command -v uv >/dev/null; then uv cache prune 2>&1 | tail -1 || rc=1; fi
                if command -v pnpm >/dev/null; then pnpm store prune 2>&1 | tail -1 || rc=1; fi
                df -h "$HOME" | tail -1
                exit $rc
              ''}"
            ];
            RunAtLoad = false;
            # Sunday 12:30, after docker-prune; a missed run happens after wake.
            StartCalendarInterval = [ { Weekday = 0; Hour = 12; Minute = 30; } ];
            StandardOutPath = "/Users/${user}/Library/Logs/disk-cleanup.log";
            StandardErrorPath = "/Users/${user}/Library/Logs/disk-cleanup.log";
            ProcessType = "Background";
            LowPriorityIO = true;
          };
        };

        # Marked broken Oct 20, 2022 check later to remove this
        # https://github.com/nix-community/home-manager/issues/3344
        manual.manpages.enable = false;
      };
  };

  # Fully declarative dock using the latest from Nix Store
  local.dock = {
    enable = true;
    username = user;
    entries = [
      { path = "/Applications/Ghostty.app/"; }
      { path = "/Applications/Google Chrome.app/"; }
      { path = "/Applications/Brave Browser.app/"; }
      { path = "/Applications/Firefox.app/"; }
      { path = "/Applications/WhatsApp.app/"; }
      { path = "/Applications/Freelens.app/"; }
      { path = "/Applications/Signal.app/"; }
      { path = "/Applications/Telegram Desktop.app/"; }
      { path = "/Applications/Slack.app/"; }
      { path = "/Applications/Discord.app/"; }
      { path = "/System/Applications/System Settings.app/"; }
      {
        path = "${config.users.users.${user}.home}/Downloads";
        section = "others";
        options = "--sort name --view grid --display stack";
      }
    ];
  };

}
