# The main pi's configuration, macOS only: ~/.pi/agent (pi is the Homebrew formula
# pi-coding-agent). Sources: ../shared/config/pi/ and ../shared/files.nix.
#
# What nix does with each file in ~/.pi/agent:
# - read-only links (../shared/files.nix): AGENTS.md, models.json, the theme and the
#   extensions (workmux ones, jev-router.ts for jev/auto). pi only reads them.
# - managed copies (activation): mcp.json (pi's built-in MCP; translated from
#   ../shared/mcp-servers.nix by ../shared/pi-mcp.nix) and subagents.json. pi writes both
#   (/mcp enable/disable and exposure, `pi mcp add`; pi-subagents' /agents -> Settings).
#   nix replaces a copy only while it is still the one nix installed (its hash is the stamp
#   in ~/.local/state/pi-agent-nix); a copy changed since is kept, with a notice on every
#   switch while nix has a newer version. A first switch keeps a differing existing file.
# - merged keys (activation): settings.json. pi rewrites it (changelog version, device id,
#   `pi install`), so nix sets only the keys in pi-settings-managed.json: theme,
#   defaultProvider and defaultModel are set on every switch, skills and packages get the
#   missing entries added and keep the others. packagesRemove and extensionsRemove list
#   entries to take out (npm:pi-mcp-adapter, -builtin:mcp); they are never written.
# - the classifier LaunchAgent (home-manager.nix) runs start-local-classifier.sh, the
#   local model behind jev/auto.
# - not managed: auth.json and mcp-auth.json (logins and tokens), models-store.json,
#   sessions/, npm/, claude-bridge.json and the caches.
{
  pkgs,
  lib,
  mcpJson,
}:

let
  pi = ../shared/config/pi;
  agent = ".pi/agent";
  jq = "${pkgs.jq}/bin/jq";
  coreutils = "${pkgs.coreutils}/bin";

  # Entries are compared by their source, so an object entry ({"source": "npm:x", ...})
  # counts as the plain "npm:x" and is not added twice.
  settingsMerge = pkgs.writeText "pi-agent-settings.jq" ''
    def key: if type == "object" then .source else . end;
    def union($a; $b): reduce ($a + $b)[] as $x ([]; if any(.[]; key == ($x | key)) then . else . + [$x] end);
    def without($a; $rm): [$a[] | select(. as $x | ($rm | index($x | key)) == null)];
    $f[0] as $m
    | . + ($m | del(.skills, .packages, .packagesRemove, .extensionsRemove))
    | .skills = union(.skills // []; $m.skills)
    | .packages = without(union(.packages // []; $m.packages); $m.packagesRemove // [])
    | if has("extensions") then
        .extensions = without(.extensions; $m.extensionsRemove // [])
        | if .extensions == [] then del(.extensions) else . end
      else . end
  '';
in
{
  # The links are in ../shared/files.nix; only the activation lives here.
  # Never fails the switch over pi state.
  activation = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    pi_agent="$HOME/${agent}"
    pi_state="$HOME/.local/state/pi-agent-nix"
    dry() { [ -n "''${DRY_RUN:-}" ]; }
    sha() { ${coreutils}/sha256sum < "$1" | ${coreutils}/cut -d' ' -f1; }
    stamp_set() { dry || echo "$2" > "$pi_state/$1" || true; }

    # managed_copy <target> <source>
    managed_copy() {
      local target=$1 file=$2 name want last have
      name=$(basename "$target")
      want=$(sha "$file")
      last=$(cat "$pi_state/$name" 2>/dev/null || true)
      if [ -f "$target" ]; then
        have=$(sha "$target")
        if [ "$have" = "$want" ]; then
          [ "$last" = "$want" ] || stamp_set "$name" "$want"
          return 0
        fi
        if [ -z "$last" ]; then
          echo "pi-agent: $target differs from nix's version and is kept: $file" >&2
          stamp_set "$name" "$want"
          return 0
        fi
        if [ "$have" != "$last" ]; then
          [ "$last" = "$want" ] \
            || echo "pi-agent: $target was changed outside nix and is kept; nix's version: $file" >&2
          return 0
        fi
      fi
      echo "pi-agent: installing $target"
      dry && return 0
      if [ -f "$target" ]; then cp -p "$target" "$target.bak-nix" || true; fi
      rm -f "$target"
      ${coreutils}/install -m 644 "$file" "$target" && stamp_set "$name" "$want" \
        || echo "pi-agent: installing $target failed" >&2
    }

    # merge_settings <target> <managed keys>: seed when missing, else merge and write only
    # when the content changes (formatting alone does not count).
    merge_settings() {
      local target=$1 managed=$2 tmp
      if [ ! -f "$target" ]; then
        echo "pi-agent: seeding $target"
        dry || echo '{}' | ${jq} --slurpfile f "$managed" -f ${settingsMerge} > "$target" \
          || echo "pi-agent: seeding $target failed" >&2
        return 0
      fi
      tmp=$(mktemp "$target.XXXXXX") || return 0
      if ${jq} --slurpfile f "$managed" -f ${settingsMerge} "$target" > "$tmp" 2>/dev/null \
          && ${jq} -e . "$tmp" >/dev/null 2>&1; then
        if [ "$(${jq} -c . "$tmp")" = "$(${jq} -c . "$target")" ]; then
          rm -f "$tmp"
        elif dry; then
          rm -f "$tmp"; echo "pi-agent: would update $target"
        else
          cp -p "$target" "$target.bak-nix" || true
          chmod "$(${coreutils}/stat -c %a "$target")" "$tmp" || true
          mv "$tmp" "$target" && echo "pi-agent: updated $target"
        fi
      else
        rm -f "$tmp"; echo "pi-agent: could not merge $target" >&2
      fi
    }

    if dry || mkdir -p "$pi_state" "$pi_agent"; then
      managed_copy "$pi_agent/mcp.json" ${mcpJson}
      managed_copy "$pi_agent/subagents.json" ${pi + "/subagents.json"}
      merge_settings "$pi_agent/settings.json" ${pi + "/pi-settings-managed.json"}
    else
      echo "pi-agent: cannot create $pi_state" >&2
    fi
  '';
}
