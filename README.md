# nixos-config

Personal NixOS and macOS configuration using Nix Flakes.

## What is NixOS?

[NixOS](https://nixos.org/) is a Linux distribution built on the Nix package manager. What makes it unique:

- **Declarative configuration** - your entire system is defined in config files. No more "works on my machine" - if it builds, it works everywhere.
- **Reproducibility** - the same configuration always produces the same system. You can version control your OS.
- **Atomic upgrades and rollbacks** - updates are atomic. If something breaks, just boot into a previous generation.
- **No dependency hell** - each package has its own dependencies, isolated from others. Multiple versions can coexist.
- **Try before you buy** - `nix-shell -p package` lets you test any package without installing it permanently.

### Flakes

Flakes are the modern way to manage dependencies and configuration in Nix. A `flake.nix` file defines:

- **inputs** - external dependencies (nixpkgs, home-manager, nix-darwin) with versions pinned in `flake.lock`
- **outputs** - what the flake produces (system configurations, packages, dev shells)

Benefits:
- Dependencies are always at specific versions (no more "works on my machine")
- `nix flake update` updates everything at once
- Easy to share configuration between machines
- Built-in support for multiple systems (x86_64-linux, aarch64-darwin, etc.)

### Home Manager

[Home Manager](https://github.com/nix-community/home-manager) extends Nix to manage your user environment - dotfiles, shell configuration, and user-level packages. Instead of manually symlinking configs or using stow, you declare everything in Nix:

```nix
programs.git = {
  enable = true;
  userName = "Your Name";
  userEmail = "you@example.com";
};
```

Home Manager generates the appropriate config files and manages them declaratively. Change the config, rebuild, done. Works on NixOS, macOS, and any Linux with Nix installed.

### Where can you run Nix?

- **NixOS** - full Linux distribution (bare metal, VMs, cloud instances, WSL2, Raspberry Pi)
- **macOS** - via [nix-darwin](https://github.com/LnL7/nix-darwin) for system configuration + [Home Manager](https://github.com/nix-community/home-manager) for dotfiles
- **Any Linux distro** - Nix package manager works alongside apt/dnf/pacman
- **Docker** - official NixOS images available

This repo uses Nix Flakes to manage both NixOS machines and Macs from a single configuration.

## Platforms

- **NixOS:** x86_64-linux, aarch64-linux (UTM/QEMU VM)
- **macOS:** aarch64-darwin, x86_64-darwin (via nix-darwin)

## Usage

```bash
# Build and switch (auto-detects platform); bumps overlays/ packages first
nix run .#build-switch

# Build only, no switch (macOS)
nix run .#build

# Update flake inputs
nix flake update

# Bump the packages built from overlays/ (flake update does not touch those)
nix run .#update-overlays

# Roll back to a previous generation (macOS)
nix run .#rollback

# Clean old generations
nix run .#clean
```

`build-switch` runs `update-overlays` before building; a failed bump is not
fatal, and `SKIP_OVERLAY_UPDATE=1` skips it.

## Structure

```
flake.nix              # Entry point
├── hosts/
│   ├── nixos/         # NixOS configuration
│   └── darwin/        # macOS configuration
├── modules/
│   ├── nixos/         # NixOS-specific modules
│   ├── darwin/        # macOS-specific modules
│   └── shared/        # Shared configuration
├── overlays/          # Package overrides and pins, applied to every build
├── apps/<system>/     # Helper scripts exposed as `nix run .#<name>`
└── docs/              # Longer write-ups (agent PR flow)
```

## Features

- Zsh with oh-my-zsh, plus Nushell; both get starship, atuin, carapace, zoxide and direnv
- LazyVim (Neovim) with LSP support
- Catppuccin Macchiato theme everywhere (Ghostty, tmux, pi, terminal apps)
- Ghostty terminal (90% opacity, background blur)
- tmux with custom keybindings (NixOS); Rex on macOS, see [Rex on macOS](#rex-on-macos)
- pi coding agent with sub-agents and MCP servers (see below)
- Terminal mail, calendar and issue tracking (see below)
- Multi-agent PR workflow on workmux (Codeberg + GitHub) — see [docs/agent-pr-flow.md](docs/agent-pr-flow.md)

## Rex on macOS

On macOS the terminal multiplexer is [Rex](https://www.superlogical.com/rex) (Superlogical, `rex-app` cask, 1.0.1); NixOS keeps tmux.

- `~/.config/rex/init.lua` is kept outside Nix. Prefix is `ctrl+a` like tmux: `C-a C-c` new tab, `H`/`L` tabs, `1`-`9` go to tab, `s`/`v` split, `hjkl` focus, `z` zoom, `c` close, `[` copy mode, `p` floating, `m` float restore, `W` workmux dashboard, `D` tea-dash, `S` session switch, `R` reload, `T` sesh picker, `u` sesh URLs, `b` sesh last.
- `programs.rex` (flake input `rex`, share-only package) installs terminfo `xterm-rex` and the ssh guard; there is no second `bin/rex`.
- sesh 2.36 comes from an overlay (`overlays/30-sesh-rex.nix`) and picks Rex when `REX_BLOCK` is set and `TMUX` is not.
- workmux 0.1.286 has an experimental Rex backend (auto via `REX_BLOCK`; `workmux add --headless` works, sidebar/dashboard work, new tabs append at the end).
- The pi extension `subagents-workmux.ts` opens subagent panes via tmux (`TMUX_PANE`) or Rex (`REX_BLOCK`); tea-dash keys go through `mux-window` (tmux `new-window` or `rex run`).
- pi-factory selects its multiplexer with `PI_FACTORY_MUX=tmux|rex` or `"mux"` in `config/factory.json`.

Gotchas:

- Remote Control must be on (Rex Settings > General); sesh and workmux need it to switch sessions.
- `rex run`/`split` use a login non-interactive shell that skips `.zshrc`, so Homebrew's `shellenv` lives in `.zprofile` to keep `PATH` right.
- After a Rex server restart, old panes keep the previous `TERM`; open a new pane to get `xterm-rex`.

Not migrated (still tmux, relevant on NixOS): television tmux channels, tmux-inbox, tmux-cpu/mem.

## Shells

Zsh is the login shell; Nushell is configured alongside it from the same
`shellAliases`. Two deliberate differences:

- eza's Nushell integration stays off, so `ls` remains Nushell's built-in that
  returns a table instead of text.
- The sesh alias `s` is overridden for Nushell, which cannot parse bash's
  `$(...)`; it uses a `(...)` subexpression instead.

### `argo`

Both shells wrap the `argo` CLI to talk to Argo Workflows on mistwolf-dev
(`workflows-cli.tailc90e09.ts.net`) without a manual login. On first use it
mints a 1 h token for the `argo-cli` service account with `kubectl --context
mistwolf-dev create token`, caches it in `$XDG_CACHE_HOME/argo-cli/token`
(0600) and reuses it for 55 min.

```bash
argo login    # mint a fresh token now, print its expiry
argo logout   # drop the cached token
argo list     # in Nushell: a table, e.g. `argo list | where status == Failed`
argo -w submit --from cronwf/content-calendar --watch   # write, see below
```

The `argo-cli` token is read-only, so `submit`, `retry`, `stop`, `terminate`,
`delete` and `cron suspend` are refused. `argo -w <command>` runs that one
command without the server and the token, straight against the Kubernetes API
as the kubeconfig's own identity on context `mistwolf-dev`, and says so on
stderr. A mutating command without `-w` is still refused.

The wrapper steps aside when `ARGO_SERVER` is already set and for
`version`/`completion`/`help`. In Nushell `argo list` returns a table only
without `-o`/`--output`.

### Prompt

Starship, two lines, plain coloured text in Catppuccin Macchiato (palette from
[catppuccin/starship](https://github.com/catppuccin/starship)):

```
…/nixos-config on  main ! via 󱃾 mistwolf-dev on  prv on 󱇶 prv on  prv took 5s
❯
```

Left to right: user@host (only over SSH or as root), directory, direnv, git
branch and status, kubernetes context (namespace in parentheses), docker
context (any non-default one), container, then one segment per cloud: AWS
profile, gcloud configuration (project in parentheses), Azure subscription.
Command duration and battery (at 40 % or less) close the line. A module with
nothing to show disappears completely.

There are many accounts per provider, so each cloud shows one short name:

- Kubernetes: EKS ARNs show as `eks:<cluster>`, GKE ids as `gke:<cluster>`.
- AWS: the profile name, no region; SSO expiry in `[...]` when there is one.
  `force_display` is on because starship does not see `aws login` sessions.
- gcloud: the active configuration name.
- Azure: the subscription name through `subscription_aliases`
  (`devops-toys` → `prv`, `floci-az local` → `floci`).

### Cloud accounts and the floci emulators

Every provider has a real account called `prv` and a `floci` one pointing at the
local [floci](https://floci.io) emulators (`brew` formula
`floci-io/floci/floci`; `floci start`, `floci az start`, `floci gcp start`).
The switch only affects the current shell, except for gcloud:

| Provider | Real | Emulator | Mechanism |
|----------|------|----------|-----------|
| AWS | `awscfg prv` | `awscfg floci` | Sets `AWS_PROFILE`; any other profile name works too, with completion |
| Azure | `azcfg prv` | `azcfg floci` | Sets `AZURE_CONFIG_DIR` and the emulator's CA bundle, or unsets them |
| gcloud | `gcloud config configurations activate prv` | `... activate floci` | Named gcloud configurations (global) |

`awscfg` first drops `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`,
`AWS_SESSION_TOKEN`, `AWS_ENDPOINT_URL`, `AWS_DEFAULT_REGION` and `AWS_REGION`:
`eval "$(floci env)"` exports static keys and an endpoint that would win over
any profile. `awscfg prv` falls back to no profile when no `prv` profile
exists. Both functions are zsh only.

The CLI side lives outside the repo, as mutable state each tool owns:

- **AWS**: profile `floci` (keys `test`/`test`, `endpoint_url
  http://localhost.floci.io:4566`, path-style S3), created with `aws configure
  set ... --profile floci`. Profile `prv` comes from `aws login --profile prv`
  (console session, approved in the browser); run it again when the session
  expires.
- **Azure**: `~/.azure-floci`, a separate `AZURE_CONFIG_DIR` with cloud
  `floci-az` at `https://localhost:4577` (the emulator's certificate is valid
  for `localhost`, not `localhost.floci.io`), logged in with floci's dev service
  principal, and `ca-bundle.pem` = system roots + `/_floci/tls-cert`. Starship
  only reads that `azureProfile.json` when it has an `installationId`; add one by
  hand if the Azure segment disappears after a fresh login.
- **gcloud**: configuration `floci` with project `floci-local`, a fake token in
  `auth/access_token_file` and `api_endpoint_overrides/*` for storage,
  secretmanager, cloudkms, iam, cloudscheduler, container, serviceusage and
  pubsub (the set from floci-gcp's `bin/gcplocal`). Upload from a file:
  `gcloud storage cp -` from stdin and `rm -r` on a bucket fail against the
  emulator.

Client libraries ignore the CLI configuration; for them use `eval "$(floci
env)"`, `floci az env` or `floci gcp env` in a throwaway shell.

### Completions

Three sources, in this order of preference:

1. **carapace** completes about a thousand commands from its own specs (git,
   kubectl, aws, gcloud, az, terraform, helm, docker, nix, gh, tea, ...).
   `CARAPACE_EXCLUDES` keeps it off the ones it gets wrong: `wt` (carapace
   knows another tool of that name) and `atuin` (its spec lags behind the
   installed version). `CARAPACE_MATCH=1` matches case-insensitively.
2. **Generated zsh completions** (`modules/shared/completions.nix`) for every
   package that ships none, regenerated when it is bumped; for cask/brew CLIs
   (`external`) into `~/.cache/zsh/completions` when the binary is newer.
   CLIs that only print bash completion (`externalBash`, e.g. floci) are
   cached the same way and sourced through `bashcompinit`.
3. **Shell functions**: `awscfg` (configured profiles) and `azcfg`
   (`floci`/`prv`).

Tab opens **fzf-tab**: fzf over the candidates, Catppuccin colours, a tmux
popup inside tmux. `<` and `>` switch between groups (commands, flags, files,
...). Previews: directories as an `eza` listing and files with `bat` (for cd,
ls, cat, nvim, cp, mv, rm, ...), git refs as a log, processes with `ps`. fzf's
own `**<Tab>` trigger is gone, since fzf-tab owns Tab.

Nushell takes every completion from carapace; `CARAPACE_BRIDGES=zsh,fish,bash`
lets it fall back to the zsh/fish/bash completion of commands carapace has no
spec for (codex, workmux, sesh, ...). Bash-only completions outside the
bash-completion directories (floci) are not reachable there.

### `kubectl ctx` / `kubectl ns`

`kubectx` and `kubens` from nixpkgs are also installed as `kubectl-ctx` and
`kubectl-ns`, so `kubectl ctx <context>` and `kubectl ns <namespace>` work
without krew. They change `current-context` in the kubeconfig, so every shell
sees the switch. The `kc`/`kns` aliases still work.

### atuin

Shell history in atuin, synced through api.atuin.sh (end-to-end encrypted; the
key is in your password manager, `atuin key` prints it). ctrl-r and the up
arrow both open atuin; the up arrow starts with the current terminal's session:

- **Source**: on macOS the Homebrew formula (`modules/darwin/brews.nix`),
  upgraded on every switch; nixpkgs on Linux. `programs.atuin` still writes the
  config and the zsh init; its package is a one-line forwarder to
  `/opt/homebrew/bin/atuin`, which keeps `/etc/profiles/per-user/twostal/bin/atuin`
  (named in the daemon's LaunchAgent) working. Nushell's init is written at
  switch time to `~/.local/state/atuin/init.nu` (home-manager would generate it
  at build time, before Homebrew has installed atuin).

- **Daemon** (`daemon.enabled`, `autostart`): atuin starts it itself, on macOS
  as the launchd agent `~/Library/LaunchAgents/sh.atuin.daemon.plist`. It writes
  history, syncs (offline too) and serves `search_mode = "daemon-fuzzy"`,
  ranked by frequency and recency. `atuin daemon status` / `restart`.
- **Filter**: starts at `workspace` (the current git/jj repo); ctrl-r cycles
  through directory, global, host, session.
- **tmux popup**: inside tmux the search opens in an 80 %×60 % popup (zsh;
  Nushell stays inline). `ATUIN_TMUX_POPUP=false` turns it off for a shell.
- **vim keymap**: starts in insert mode (type right away, Esc for normal);
  bar cursor in insert, block in normal. Compact style, no boxes or tabs.
- **Secrets**: atuin's built-in `secrets_filter` drops commands with known key
  formats. `history_filter` adds SonarQube tokens (`sq[apu]_…`, `sonar.token=`,
  `--sonar-token`) and any `*token=`, `*password=`, `*secret=`, `*api_key=`
  with a literal value; such commands are never recorded. A value taken from a
  variable (`=$X`, `=$(...)`) is still recorded. `security.redact_patterns`
  holds the same patterns, but in 18.24.8 it does not affect shell history.
- **Output capture** (`output.enabled`, `pty_proxy.enabled`): the first line
  of `.zshrc` re-execs the shell under `atuin pty-proxy`, which marks each
  command's output; the daemon stores it in atuin's data dir, on this machine
  only (never synced), up to 1 MB per command and 5 GB in total, oldest
  deleted first. In search, ctrl-o opens the inspector, Enter or `o` shows a
  run's output; `atuin output search <text>` searches it, and agents can too
  through MCP. Full-screen programs (vim, less, k9s) are skipped and progress
  bars keep only their last frame. Credentials are redacted (`secrets_filter`),
  and commands that print them (`gh auth token`, `kubectl get secret`, `cat
  .env`, ...) store no output. zsh only; `zsh -c` and scripts are not proxied.
  Experimental in atuin. Under the proxy every shell pane's foreground command
  is `atuin`, so tmux's `automatic-rename-format` names those windows from the
  pane title instead: `zsh` at the prompt, else the running command line or the
  program's own title (pi, Claude Code), cut to 24 characters.
- **Agent threads** (`threads.capture`): conversations of Claude Code, pi,
  codex and others are captured: `atuin threads search <text>`,
  `atuin threads show latest`, `atuin resume`. `atuin threads import` pulls in
  the ones from before.
- **MCP**: `atuin mcp` is in `modules/shared/mcp-servers.nix`, so Claude Code
  and pi can search the history.
- **Agent hooks**: every shell command Claude Code, codex and pi run is
  recorded with the agent as author (Bash tool calls only, with exit code and
  duration). ctrl-r hides them; `atuin search --author '$all-agent' -- ''`
  lists them, `--author claude-code` one agent's. The same filters apply, so
  literal secrets are not recorded either. The hooks are written by `atuin hook
  install <agent>` from the `atuinAgentHooks` activation
  (`modules/darwin/home-manager.nix`) on every switch: Claude's
  `settings.json`, codex's `hooks.json` (plus the trust hashes in its
  `config.toml`) and `~/.pi/agent/extensions/atuin.ts` are mutable, and
  re-running leaves the other hooks alone.

## pi

pi is the agent harness for PR review and
general work. Its sub-agents, reviewers and the workmux integration are described
in [docs/agent-pr-flow.md](docs/agent-pr-flow.md). Everything else lives in
`modules/shared/files.nix`:

- **MCP servers** in `~/.pi/agent/mcp.json`, pi's built-in MCP (no
  pi-mcp-adapter): atlassian, google-workspace, grafana, slack, chrome (Claude in
  Chrome), kubernetes, argocd, radius and more. The list is
  `modules/shared/mcp-servers.nix`, translated by `modules/shared/pi-mcp.nix`
  (Claude Code reads the same list). Secrets are never in the store:
  an env or header value starting with `!` runs a command when the server starts,
  which reads a 0600 file or Azure Key Vault. `secrets-restore` recreates those
  files. The comment in `mcp-servers.nix` explains auth and rotation for each server.
- **Theme**: Catppuccin Macchiato from the `pi-catppuccin` npm package, linked
  into `~/.pi/agent/themes/`. Select it with `"theme"` in the mutable
  `~/.pi/agent/settings.json` (or `/settings`).
- **Keys**: tmux sets `extended-keys-format csi-u`; by default it forwards
  modified keys (shift-enter etc.) in the xterm modifyOtherKeys format, which
  pi does not understand.
- **Binary**: on macOS `pi` is the Homebrew formula `pi-coding-agent`; nixpkgs on
  Linux.

### pi configuration (`~/.pi/agent`)

`modules/darwin/pi-agent.nix` owns the main pi's configuration (sources in
`modules/shared/config/pi/`; default model `jev/auto`):

- **Links** (read-only): `AGENTS.md`, `models.json`, the theme and the extensions
  (`jev-router.ts` for `jev/auto`, the workmux ones).
- **Managed copies**: `mcp.json` and `subagents.json`, which pi writes. A switch
  replaces a copy only while it is still the one Nix installed; a copy changed
  since is kept, and the switch says so while Nix has a newer version.
- **Merged keys**: in `settings.json` a switch sets `theme`, `defaultProvider`
  and `defaultModel`, adds missing `skills` and `packages` entries and removes
  `npm:pi-mcp-adapter` and `-builtin:mcp`; pi's own keys (device id, changelog
  versions) stay.
- **Local classifier**: the LaunchAgent `tech.mistwolf.llama-local-classifier`
  (home-manager) runs `start-local-classifier.sh`. A hand-made plist with the same
  label must be removed once before the first switch:
  `launchctl bootout gui/$(id -u)/tech.mistwolf.llama-local-classifier; rm ~/Library/LaunchAgents/tech.mistwolf.llama-local-classifier.plist`.
- **Not managed**: logins and tokens (`auth.json`, `mcp-auth.json`; `jev/auto`
  needs the `llama.cpp` and `openai-codex` entries), sessions, `models-store.json`,
  `npm/` (`pi install`), `claude-bridge.json`.

## Mail, calendar, tasks

Everything is mirrored locally and synced by launchd agents. Two Google
accounts: `tomasz.wostal@gmail.com` and the Workspace mailbox
`tomasz.wostal@itomm.pl`, whose `wostal.eu` / `devops.toys` / `mistwolf.tech`
addresses are *send-as aliases*, not separate accounts.

| Agent | Interval | Does |
|---|---|---|
| `mailsync` | 5 min | `gmi pull` then `gmi push` per account, `notmuch new` |
| `bugsync` | 5 min | git fetch/push of `refs/bugs/*`, `bugwarrior pull`, `codeberg-tasks` |
| `vdirsyncer` | 15 min | calendars into `~/.local/share/calendars*` |

```bash
launchctl list | grep nix-community   # second column is the last exit code
tail -f ~/Library/Logs/{mailsync,bugsync,vdirsyncer}.log
```

### Things that will bite you

**Never run `gmi sync` for a first pull.** It pushes *before* it pulls, so a
local state that is behind reads as mass deletion and trashes those messages in
Gmail. This has happened here: ~9000 messages, recovered from the Gmail History
API. Use `msync` (`gmi pull`); `mpush` is the two-way one. The agent runs pull
and push as separate steps and skips the push if the pull failed.

**Changing `collections` in the vdirsyncer config requires `vdirsyncer
discover <pair>`.** `build-switch` will not do it, and the agent then fails
every cycle with *"Detected change in config file"* — visible only as exit
code 1 in `launchctl list`. The agent now recovers by running `discover` once
after a failed sync and retrying; note that recovery accepts new remote
collections without asking.

**taskwarrior is pinned to 2.x on purpose.** bugwarrior writes through the
`taskw` library, which produces 2.x `.data` files; taskwarrior 3 reads
`taskchampion.sqlite3` and silently reports "No matches" for everything
bugwarrior imported.

**bugwarrior cannot read Codeberg issues** — it has no gitea/forgejo service and
2.1.0 is the newest upstream release. Two separate things fill that gap, and
they are not interchangeable:

- `git-bug` keeps issues *as git refs inside each repo*, synced to Codeberg by
  plain git. These never appear in Codeberg's web Issues tab. Each repo needs a
  one-time `git-bug user new`, otherwise every pull dies with "No identity is
  set". Close with `git-bug bug status close <id>` — `git-bug bug close` is
  parsed as a query and silently does nothing.
- `codeberg-tasks` (`modules/shared/codeberg-tasks.py`) reads the **native
  Forgejo tracker** over its API and upserts open issues into taskwarrior,
  keyed on the `cbissue` UDA. Repos are discovered from git remotes, so no list
  to maintain. This is what surfaces the issues you actually work from.

Its UDAs (`cbissue`, `cburl`) **must** be declared in `.taskrc`. `task config
uda...` cannot add them at runtime — `.taskrc` is a read-only store symlink, the
write fails silently, and taskwarrior then folds `cbissue:...` into the task
*description*, so the dedupe filter matches nothing and every run re-adds every
issue as a duplicate.

**Terminal colours use ANSI slots 0-15, never hex or the 256-cube.** The Ghostty
palette already maps those to exact Catppuccin values, so neomutt, khal and
taskwarrior match each other and the background. neomutt rejects `#rrggbb`
outright without a `*-direct` terminfo, and 256-cube approximations render a
visibly different black.

### Tagging

A `post-new` hook (`~/.config/notmuch/hooks/post-new`) applies 28 category tags
from `~/.config/notmuch/tag-rules`, both generated from `notmuchTagRules` in
`modules/shared/files.nix`. They cover 84% of the mailbox; the rest is a tail of
826 domains with fewer than 20 messages each, which is not worth a rule.

Rules key on **domains, not addresses** — notmuch matches address tokens, so
`from:adobe.com` also catches `mail.adobe.com` and every other marketing
subdomain a sender uses. Every rule ends in `and not tag:X`, which makes the
hook idempotent: the first full pass over 41k messages took 55 s, every pass
after that takes 0.2 s. The flip side is that a tag deleted by hand comes back
on the next `notmuch new` — delete the rule instead.

**These tags reach Gmail.** lieer pushes any tag not in its `ignore_tags` as a
label and `/` nests it there, so a wrong rule is visible on the account and on
the phone. Backfilling them is one enormous push: Gmail rate-limits it down to
single-message batches and it runs for the better part of an hour, during which
the repository lock makes every scheduled `mailsync` run abort. That is a
one-time cost, not a steady-state one. To keep a tag local instead, add it with
`gmi set --ignore-tags-local`.

Nothing in the rules touches `inbox`, `unread` or `flagged` — removing those
locally would archive or mark the mail in Gmail on the next push.

The neomutt sidebar gets `People`, `Dev`, `Jobs`, `Finance` and `Shopping` views
over the result. `People` is `tag:inbox` minus `automated` and `newsletter`,
which is the half of the mailbox a human actually wrote. Each view lists its
tags one by one because notmuch has no tag wildcard — `tag:dev/*` matches
nothing rather than expanding.

### Dashboard

`sesh` gains an **inbox** session: neomutt on the left, khal top-right, taskwarrior
bottom-right. Calendar and tasks redraw every 60 s. Reach it from the picker
(`prefix T`, or `sesh connect inbox`).

Refresh is a plain `clear; cmd; sleep` loop, not `watch(1)` — `watch -c` silently
strips 24-bit sequences, which would drop khal's Catppuccin colours to plain SGR.

It is a `programs.sesh.settings.session` entry, not a `window` one. Window entries
only materialise for sessions that name them in `windows`, and no session config
here does — as a window it was reachable from neither `sesh list` nor
`sesh window`. As a session it also means one neomutt, not one per session.

### Secrets

Static secrets (OAuth client ids/secrets, refresh tokens) live in `pass`, which
syncs to a private Codeberg repo. Runtime reads use plain 0600 files instead, so
the unattended agents never depend on an unlocked gpg-agent. `secrets-restore`
recreates those files on a new machine; `secrets-backup` pushes changes back.
Token caches that the tools rewrite themselves — `.credentials.gmailieer.json`,
`vdirsyncer/*_token` — are deliberately not in `pass`; re-run `gmi auth` or
`vdirsyncer discover` instead.

## Git hooks

Versioned hooks live in `.githooks/`. Enable them once per clone:

```sh
git config core.hooksPath .githooks
```

- `pre-commit`: shellcheck on the staged shell scripts.
- `commit-msg`: only warns about an empty or overlong subject; never rejects.
- `pre-push`: shellcheck on all tracked shell scripts (`tests/shell/check.sh`).
  `nix flake check` and builds are not run.

Bypass with `--no-verify` or `NC_HOOKS_SKIP=1`. Without shellcheck and Docker the hooks skip
the check; with Docker, `tests/shell/check.sh` runs a pinned shellcheck image.

## Credits

Based on [dustinlyons/nixos-config](https://github.com/dustinlyons/nixos-config).
