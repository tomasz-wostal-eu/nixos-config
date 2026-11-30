{ pkgs }:

with pkgs;
[
  age
  # Antigravity CLI (`agy`, unfree; allowUnfree is set in modules/shared/default.nix).
  # Login is interactive on first run (`agy`); nothing is stored in the Nix store.
  # workmux auto-detects `agy` (prompt injection, status), no integration needed.
  antigravity-cli
  ansible
  ansible-lint
  argo-rollouts
  argo-workflows
  argocd
  arp-scan
  awscli2
  azure-cli
  bash-completion
  zsh-completions
  bat
  bitwarden-cli
  btop
  cargo
  # checkov # python3.13-av fails OOM on aarch64-darwin; use: pipx install checkov
  cmatrix
  codex
  conftest
  coreutils
  crane
  curl
  curlie
  dejavu_fonts
  direnv
  docker
  docker-compose
  dotnet-sdk
  doctl
  fd
  ffmpeg
  font-awesome
  fzf
  gcalcli # Google Calendar CLI; needs own OAuth client -> `gcalcli init`
  gcc
  git-bug # issues stored as git objects; rides to Codeberg over plain git refs
  gitleaks
  gnupg
  go
  hack-font
  hadolint
  hcloud
  helmfile
  hetzner-kube
  htmlhint
  htop
  httpie
  hugo
  imagemagick
  inter
  jetbrains-mono
  jq
  just
  khal # terminal calendar; reads the vdir synced by vdirsyncer
  k3d
  k6
  kargo
  killall
  kind
  krew
  kubectl-ai
  kubectl-cnpg
  kubectl-convert
  kubectl-df-pv
  kubectl-doctor
  kubectl-evict-pod
  kubectl-example
  kubectl-explore
  kubectl-gadget
  kubectl-graph
  kubectl-images
  kubectl-klock
  kubectl-ktop
  kubectl-neat
  kubectl-node-shell
  kubectl-tree
  kubectl-validate
  kubectl-view-allocations
  kubectl-view-secret
  kubectx # kubectx + kubens, behind the kc/kns aliases
  # The same binaries as kubectl plugins, so `kubectl ctx` / `kubectl ns` work
  # (what krew's ctx/ns plugins install). Completion stays with kubectx/kubens.
  (runCommand "kubectl-ctx-ns" { } ''
    mkdir -p $out/bin
    ln -s ${kubectx}/bin/kubectx $out/bin/kubectl-ctx
    ln -s ${kubectx}/bin/kubens $out/bin/kubectl-ns
  '')
  kubelogin
  kubelogin-oidc
  kubeseal
  kubernetes-helm
  lazydocker
  lazygit
  lazyhetzner
  lima
  lieer # Gmail <-> notmuch sync over the Gmail API (gmi)
  lolcat
  lsof
  marimo # reactive Python notebooks
  mc # midnight-commander
  meslo-lgs-nf
  mongosh
  msmtp # SMTP sender for neomutt; XOAUTH2 against Gmail
  neomutt
  nerd-fonts.jetbrains-mono
  nmap
  notmuch
  noto-fonts
  obsidian
  noto-fonts-color-emoji
  ollama
  openjdk
  openssh
  packer
  pass
  pipx
  playwright-test # `playwright` CLI; browsers via `playwright install` (macOS)
  pnpm
  poetry
  ponysay
  posting
  postgresql
  python3
  qemu
  ripgrep
  ruby
  rustc
  s3cmd
  shellcheck
  # sonar-scanner # not in nixpkgs
  sqlfluff
  sqlite
  sshpass
  sshs
  stylelint
  termshark
  terraform
  terraform-compliance
  terraform-inventory
  terraform-landscape
  terraform-ls
  terraform-lsp
  terragrunt
  # taskwarrior 2, not 3, on purpose: bugwarrior talks to it through the `taskw`
  # library, which writes the 2.x .data files. A taskwarrior 3 install reads
  # taskchampion.sqlite3 instead and silently shows "No matches" for everything
  # bugwarrior writes — verified, not theoretical.
  taskwarrior2
  taskwarrior-tui
  python3Packages.bugwarrior # git-bug -> taskwarrior; no gitea/forgejo service exists upstream
  tesseract
  tflint
  tfsec
  tree
  tshark
  unimatrix
  unzip
  vdirsyncer # CalDAV sync into ~/.local/share/calendars; OAuth creds live outside the store
  vhs
  virtualenv
  # vite # nixpkgs "vite" is ViTE (Qt trace explorer, fails to build on darwin), not the JS bundler; use `npm create vite` per project
  w3m # renders text/html for neomutt's mailcap (and handy on its own)
  watch
  wget
  whisper-cpp
  # wireshark # GUI conflicts with termshark/tshark CLI, use cask on macOS
  xh
  yamllint
  yq
  zip
  mosquitto
  cloudflared
  cloudflare-cli
  sox
  cocoapods
  fjo
  git-wt
  # tea and forgejo-cli: Homebrew on macOS (modules/darwin/brews.nix), nixpkgs on Linux below.
  # gh stays in nix on both: programs.gh (home-manager) installs it and its git credential
  # helper points at the store path.
  tea-dash # gh-dash for Codeberg; reads tea's own login, see modules/shared/files.nix
  mkdocs
  google-cloud-sdk
]
++ lib.optionals (stdenv.hostPlatform.isLinux && stdenv.hostPlatform.isx86_64) [
  android-studio # pulls in pkgsi686Linux, x86-only
  slack
  steam
]
++ lib.optionals stdenv.hostPlatform.isLinux [
  # Homebrew on macOS (modules/darwin/brews.nix).
  forgejo-cli
  tea
  kubectl # kubernetes-cli
  nodejs_24 # node
  # https://github.com/earendil-works/pi — self-extensible coding agent CLI;
  # binary is `pi`, multi-provider (Anthropic/OpenAI/Google/Bedrock/...)
  pi-coding-agent
  tmux
  uv
  # Homebrew equivalents available in nixpkgs for Linux.
  audacity
  brave
  dbeaver-bin
  discord
  figma-linux
  flutter
  freelens-bin
  gemini-cli
  ghostty
  google-chrome
  kdePackages.kdenlive
  microsoft-edge
  mqtt-explorer
  obs-studio
  openvpn
  signal-desktop
  spotify
  tailscale
  teams-for-linux
  telegram-desktop
  vscode
  karere # WhatsApp client; replaces removed wasistlos
  wireshark
  zenmap
  # qmd # not in nixpkgs
]
