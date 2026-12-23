_:

# Homebrew first: a CLI with a current formula comes from here. Upgraded on every switch.
# atuin, forgejo-cli, kubernetes-cli (kubectl), node (nodejs_24), pi-coding-agent, tea,
# tmux and uv are nixpkgs on Linux only (modules/shared/packages.nix, programs.*).
# neovim, luarocks and tree-sitter-cli are nixpkgs on Linux (programs.lazyvim) and Homebrew on
# macOS: the lazyvim-nix module disables Mason for good, so macOS runs a plain LazyVim.
[
  "atuin" # programs.atuin forwards to it (shared/home-manager.nix)
  "conftest"
  "crossplane" # crossplane CLI: render + resource validate for drift-warden make test-crossplane (CLI 2.5.x; the script also accepts the 2.2 line)
  "crane"
  "floci-io/floci/floci"
  "htmlhint"
  "kind"
  "alejandra" # Nix formatter for nvim (conform, ~/dotfiles/nvim lua/plugins/nix.lua)
  "kubernetes-cli"
  "luarocks" # lazy.nvim health check; some plugins build rocks
  "neovim" # plain LazyVim from ~/dotfiles/nvim with Mason; no nix wrapper (programs.lazyvim is off on macOS)
  "restic" # launchd.agents.restic-laptop (home-manager.nix); a fixed path keeps the Full Disk Access grant (CO-133)
  "node" # node, npm, npx: the npx MCP servers
  "pv" # pipe viewer: measure a pipeline stage by stage (content-ops tools-07 article, CO-65)
  "pi-coding-agent" # `pi` for ~/.pi/agent
  "statix" # Nix linter for nvim (nvim-lint through the lang.nix extra)
  "stylelint"
  "tree-sitter-cli" # nvim-treesitter (LazyVim 16) builds its parsers at runtime and needs it
  "tmux" # the only tmux (workmux depends on it; CO-116)
  "ttyd" # vhs records through it (content-ops video tapes)
  "uv" # uv, uvx: the uvx MCP servers
  "watch"
  "timvw/tap/wt"
  "workmux"
  "tea"
  "forgejo-cli"
  "yq"
]
