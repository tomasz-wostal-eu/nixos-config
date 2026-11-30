{ pkgs, lib }:

# pi's built-in MCP config (~/.pi/agent/mcp.json), translated from mcp-servers.nix.
# - `auth = "oauth"` is dropped: built-in OAuth is automatic for HTTP servers without an
#   Authorization header. `oauth.redirectUri` becomes `oauth.callbackUrl`.
# - `bearerToken = "!cmd"` becomes an Authorization header whose whole value is a command
#   (built-in `!command` values must be the whole value).
# - `approveTools` and `openUi` have no built-in equivalent and are dropped.
# - `auth = { provider = ...; }` (radius) is pi-specific and passes through verbatim.
let
  mcpServers = import ./mcp-servers.nix { inherit pkgs; };

  secretCmd = lib.removePrefix "!";

  toPi =
    _: s:
    builtins.removeAttrs s [
      "auth"
      "bearerToken"
      "approveTools"
      "openUi"
      "oauth"
    ]
    // lib.optionalAttrs (builtins.isAttrs (s.auth or null)) { auth = s.auth; }
    // lib.optionalAttrs (s ? bearerToken) {
      headers.Authorization = "!printf 'Bearer %s' \"$(${secretCmd s.bearerToken})\"";
    }
    // lib.optionalAttrs (s ? oauth) {
      oauth = (builtins.removeAttrs s.oauth [ "redirectUri" ]) // {
        callbackUrl = s.oauth.redirectUri;
      };
    };
in
pkgs.writeText "pi-mcp.json" (builtins.toJSON { mcpServers = lib.mapAttrs toPi mcpServers; })
