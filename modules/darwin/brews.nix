_:

# Homebrew first: a CLI with a current formula comes from here. Upgraded on every switch.
# atuin, forgejo-cli, kubernetes-cli (kubectl), node (nodejs_24), pi-coding-agent, tea,
# tmux and uv are nixpkgs on Linux only (modules/shared/packages.nix, programs.*).
[
  "atuin" # programs.atuin forwards to it (shared/home-manager.nix)
  "conftest"
  "crane"
  "floci-io/floci/floci"
  "htmlhint"
  "kind"
  "kubernetes-cli"
  "node" # node, npm, npx: pi-clean's pi and the npx MCP servers
  "pi-coding-agent" # `pi` for ~/.pi/agent; pi-clean keeps its own npm install
  "stylelint"
  "tmux" # the only tmux (workmux depends on it; CO-116)
  "uv" # uv, uvx: the uvx MCP servers
  "watch"
  "timvw/tap/wt"
  "workmux"
  "tea"
  "forgejo-cli"
  "yq"
]
