{ pkgs }:

# The MCP servers of pi and Claude Code. One source of truth: pi-mcp.nix translates it to
# pi's built-in format (~/.pi/agent/mcp.json, a managed copy since pi writes enabled and
# exposure changes into it); claude-code.nix derives the Claude Code user-scope servers.
# The entries use the shape below, which pi-mcp.nix and claude-code.nix both read:
# `auth = "oauth"` (pi's built-in OAuth is automatic, so it only drops the key),
# `bearerToken`, `approveTools` and `openUi` (pi's built-in MCP has no equivalent;
# approvals are an extension concern, claude-guard covers Claude Code) and `description`
# (one line pi lists in its system prompt; Claude Code ignores it).
# Secrets stay in 0600 files: a leading `!` in env runs the command
# through bash when the server starts.
# - google-workspace: one server for both accounts (each tool takes
#   user_google_email; the first call per account opens Google's consent page,
#   callback on localhost:8000). Reuses lieer's Desktop OAuth client, whose GCP
#   project also needs the Drive API enabled. Gmail is read-only, Drive can
#   write. Not in nixpkgs, so uvx with a pinned version.
# - grafana: token of the claude-mcp service account (Admin, so read-write),
#   read from drift-warden's Key Vault at start (needs `az login`; ~2 s of
#   pi's startup budget). Rotation: drift-warden
#   docs/observability.md. A copy sits in pass (grafana/mcp-sa-token); after
#   a rotation refresh it from Key Vault.
# - slack: Slack's hosted server, workspace mistwolf. It has no dynamic client
#   registration, so it signs in through our own app "pi MCP" (A0CBEJLQ4BZ,
#   created from a manifest with is_mcp_enabled and read-only user scopes).
#   The redirect URL is fixed in the app; the secret stays in a 0600 file,
#   with copies in pass (slack/mcp-client-secret) and in Key Vault
#   kv-driftwardendev (slack-mcp-client-secret).
# - chrome: Claude in Chrome, the same browser tools Claude Code gets with
#   --chrome. It drives the real Chrome through the extension and the native
#   host claude installs, so the sessions you are signed in to are in reach.
#   --claude-in-chrome-mcp is an undocumented claude flag and may change.
# - kubernetes: containers/kubernetes-mcp-server, read-write (its default),
#   on ~/.kube/config with every context reachable (tools take `context`).
#   Not in nixpkgs (mcp-k8s-go is a different, smaller server), so npx with
#   a pinned version.
# - argocd: argoproj-labs/mcp-for-argocd against cd.mistwolf.tech,
#   read-write (MCP_READ_ONLY unset). The argocd CLI's own token is an SSO
#   session (Authentik, 1 h), so this uses an API token of a local account
#   in a 0600 file, with a copy in pass (argocd/mcp-api-token).
# - home-assistant: HA's own MCP Server integration (Assist intents, live
#   context, exposed scripts) at 192.168.1.208. Only entities exposed to
#   Assist are reachable, and it can't edit configuration. Plain http on the
#   LAN, so the long-lived token travels in clear there. The token sits in a
#   0600 file, with copies in pass (home-assistant/mcp-token) and in Key
#   Vault kv-driftwardendev (home-assistant-mcp-token).
# - ha-mcp: homeassistant-ai/ha-mcp (unofficial) on the same HA and token,
#   for configuration: automations, scripts, helpers, history, logs. Not in
#   nixpkgs, so uvx with a pinned version.
# - n8n: czlonkowski/n8n-mcp against n8n.mistwolf.tech (the n8n-postiz-stack
#   in ~/projects/n8n): node docs and schemas, plus creating, editing and
#   validating workflows through the n8n API. Not in nixpkgs, so npx with a
#   pinned version. The API key sits in a 0600 file, with a copy in Key
#   Vault kv-driftwardendev (n8n-api-key).
# - postiz: Postiz's own MCP server at postiz.mistwolf.tech (channels,
#   creating and scheduling posts), streamable HTTP with the public API key
#   as a bearer token. The key sits in a 0600 file; the source is Key Vault
#   kv-driftwardendev (postiz-public-api-key).
# - radius: pi's own Radius server; pi-only (claude-code.nix skips it), signs in
#   through the pi-specific `auth.provider`, passed through verbatim.
# - atuin: `atuin mcp`, search over the shell history (and captured agent
#   threads) on this machine, stdio. Read-only; no credentials of its own.
let
  # npx, uvx and atuin come from Homebrew on macOS (modules/darwin/brews.nix), from
  # nixpkgs on Linux. Homebrew's npx runs `#!/usr/bin/env node`, so it needs
  # /opt/homebrew/bin on PATH, which Claude Code and pi inherit from the shell
  # (`brew shellenv` in .zshrc).
  bin =
    name: pkg:
    if pkgs.stdenv.hostPlatform.isDarwin then "/opt/homebrew/bin/${name}" else "${pkg}/bin/${name}";
  npx = bin "npx" pkgs.nodejs_24;
  uvx = bin "uvx" pkgs.uv;
in
{
  atlassian = {
    description = "Atlassian Jira and Confluence: issues, pages, search";
    url = "https://mcp.atlassian.com/v1/mcp";
    auth = "oauth";
    approveTools = "destructive";
    # Its tools hand results to MCP App pages; the old pi-mcp-adapter opened them
    # in the browser on every call (openUi = false kept results inline). pi's
    # built-in MCP omits MCP App resources, so nothing to set there.
    openUi = false;
  };
  google-workspace = {
    description = "Google Workspace (two accounts): Gmail read-only, Drive read-write";
    command = uvx;
    args = [
      "workspace-mcp==2.2.0"
      "--permissions"
      "gmail:readonly"
      "drive:full"
    ];
    env = {
      GOOGLE_CLIENT_SECRET_PATH = "\${HOME}/.config/lieer/client_secret.json";
      WORKSPACE_MCP_CREDENTIALS_DIR = "\${HOME}/.local/share/workspace-mcp";
    };
    approveTools = "destructive";
  };
  grafana = {
    description = "Grafana: dashboards, alert rules, datasource queries";
    command = "${pkgs.mcp-grafana}/bin/mcp-grafana";
    env = {
      GRAFANA_URL = "https://grafana.mistwolf.tech";
      GRAFANA_SERVICE_ACCOUNT_TOKEN = "!${pkgs.azure-cli}/bin/az keyvault secret show --vault-name kv-driftwardendev --name grafana-mcp-sa-token --query value -o tsv";
    };
    approveTools = "destructive";
  };
  slack = {
    description = "Slack workspace mistwolf: search and read messages, read-only";
    url = "https://mcp.slack.com/mcp";
    auth = "oauth";
    oauth = {
      clientId = "10097094100597.12388632820407";
      clientSecret = "!cat \"$HOME/.config/slack/mcp-client-secret\"";
      redirectUri = "http://localhost:3118/callback";
    };
    approveTools = "destructive";
  };
  chrome = {
    description = "Claude in Chrome: drives the signed-in Chrome browser";
    command = "${pkgs.claude-code}/bin/claude";
    args = [ "--claude-in-chrome-mcp" ];
    approveTools = "destructive";
  };
  kubernetes = {
    description = "Kubernetes clusters via ~/.kube/config, all contexts";
    command = npx;
    args = [ "-y" "kubernetes-mcp-server@0.0.69" ];
    approveTools = "destructive";
  };
  argocd = {
    description = "Argo CD at cd.mistwolf.tech: applications, sync, logs";
    command = npx;
    args = [ "-y" "argocd-mcp@0.9.0" "stdio" ];
    env = {
      ARGOCD_BASE_URL = "https://cd.mistwolf.tech";
      ARGOCD_API_TOKEN = "!cat \"$HOME/.config/argocd/mcp-api-token\"";
    };
    approveTools = "destructive";
  };
  home-assistant = {
    description = "Home Assistant Assist: entities exposed to Assist, live state, scripts";
    url = "http://192.168.1.208:8123/api/mcp";
    # pi-mcp.nix turns this into an Authorization header (a header disables OAuth).
    auth = "bearer";
    bearerToken = "!cat \"$HOME/.config/home-assistant/token\"";
    approveTools = "destructive";
  };
  ha-mcp = {
    description = "Home Assistant configuration: automations, scripts, helpers, history, logs";
    command = uvx;
    args = [ "ha-mcp==9.3.0" ];
    env = {
      HOMEASSISTANT_URL = "http://192.168.1.208:8123";
      HOMEASSISTANT_TOKEN = "!cat \"$HOME/.config/home-assistant/token\"";
    };
    approveTools = "destructive";
  };
  n8n = {
    description = "n8n at n8n.mistwolf.tech: node docs, workflows via the API";
    command = npx;
    args = [ "-y" "n8n-mcp@2.99.1" ];
    env = {
      MCP_MODE = "stdio";
      LOG_LEVEL = "error";
      DISABLE_CONSOLE_OUTPUT = "true";
      N8N_MCP_TELEMETRY_DISABLED = "true";
      N8N_API_URL = "https://n8n.mistwolf.tech";
      N8N_API_KEY = "!cat \"$HOME/.config/n8n/api-key\"";
    };
    approveTools = "destructive";
  };
  atuin = {
    description = "Shell history search on this machine (atuin)";
    command = bin "atuin" pkgs.atuin;
    args = [ "mcp" ];
    approveTools = "destructive";
  };
  postiz = {
    description = "Postiz: scheduled social posts, channels, analytics";
    url = "https://postiz.mistwolf.tech/api/mcp";
    auth = "bearer";
    bearerToken = "!cat \"$HOME/.config/postiz/api-key\"";
    approveTools = "destructive";
  };
  radius = {
    description = "Radius: pi's own MCP server";
    url = "https://radius.pi.dev/mcp";
    auth = {
      provider = "radius";
    };
  };
}
