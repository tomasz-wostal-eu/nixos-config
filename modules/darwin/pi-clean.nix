# The pi-clean runtime, macOS only: pi from its own npm install in ~/dev/pi-clean, started
# by ~/dev/pi-clean/pi with PI_CODING_AGENT_DIR=~/dev/pi-clean/agent, so it never touches
# ~/.pi/agent (the review flow, modules/shared/files.nix). Sources: ../shared/config/pi/.
#
# What nix does with each file in ~/dev/pi-clean:
# - read-only links (files): the launcher `pi`, agent/AGENTS.md, agent/models.json and the
#   theme (the same definitions as ~/.pi/agent), agent/claude-bridge.json, the extensions
#   and agent/bin/start-local-classifier.sh. pi only reads them.
# - managed copies (activation): agent/mcp.json and agent/subagents.json. pi writes both
#   (/mcp enable/disable and exposure, `pi mcp add`; pi-subagents' /agents -> Settings).
#   nix replaces a copy only while it is still the one nix installed (its hash is the stamp
#   in ~/.local/state/pi-clean-nix); a copy changed since is kept, with a notice on every
#   switch while nix has a newer version.
# - merged keys (activation): agent/settings.json. pi rewrites it (changelog version,
#   device id, `pi install`), so nix sets only the keys in settings-managed.json: theme,
#   defaultProvider and defaultModel are set on every switch, skills and packages get the
#   missing entries added and keep the others.
# - not managed: the npm install (node_modules/, package.json, package-lock.json; pinned to
#   1.6.1, the launcher says how to recreate it), auth.json and mcp-auth.json (logins and
#   tokens), models-store.json, sessions/, claude-bridge/ (session state), npm/ (`pi
#   install` packages), legacy/ and *.bak-* files.
{
  pkgs,
  lib,
  piFiles,
}:

let
  pi = ../shared/config/pi;
  clean = ../shared/config/pi/pi-clean;
  agent = "dev/pi-clean/agent";
  jq = "${pkgs.jq}/bin/jq";
  coreutils = "${pkgs.coreutils}/bin";

  # Entries are compared by their source, so an object entry ({"source": "npm:x", ...})
  # counts as the plain "npm:x" and is not added twice.
  settingsMerge = pkgs.writeText "pi-clean-settings.jq" ''
    def key: if type == "object" then .source else . end;
    def union($a; $b): reduce ($a + $b)[] as $x ([]; if any(.[]; key == ($x | key)) then . else . + [$x] end);
    $f[0] as $m
    | . + ($m | del(.skills, .packages))
    | .skills = union(.skills // []; $m.skills)
    | .packages = union(.packages // []; $m.packages)
  '';
in
{
  files = {
    "dev/pi-clean/pi" = {
      source = clean + "/pi";
      executable = true;
    };
    "${agent}/AGENTS.md".source = clean + "/AGENTS.md";
    "${agent}/models.json" = piFiles.".pi/agent/models.json";
    "${agent}/themes/catppuccin-macchiato.json" = piFiles.".pi/agent/themes/catppuccin-macchiato.json";
    "${agent}/claude-bridge.json".source = clean + "/claude-bridge.json";
    # Started by the LaunchAgent tech.mistwolf.llama-local-classifier (not managed here).
    "${agent}/bin/start-local-classifier.sh" = {
      source = clean + "/start-local-classifier.sh";
      executable = true;
    };
    # The same workmux integration as ~/.pi/agent, plus the jev/auto router.
    "${agent}/extensions/subagents-workmux.ts".source = pi + "/subagents-workmux.ts";
    "${agent}/extensions/workmux-status.ts".source = pi + "/workmux-status.ts";
    "${agent}/extensions/jev-router.ts".source = pi + "/jev-router.ts";
  };

  # Never fails the switch over pi-clean state.
  activation = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    pi_agent="$HOME/${agent}"
    pi_state="$HOME/.local/state/pi-clean-nix"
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
          echo "pi-clean: $target differs from nix's version and is kept: $file" >&2
          stamp_set "$name" "$want"
          return 0
        fi
        if [ "$have" != "$last" ]; then
          [ "$last" = "$want" ] \
            || echo "pi-clean: $target was changed outside nix and is kept; nix's version: $file" >&2
          return 0
        fi
      fi
      echo "pi-clean: installing $target"
      dry && return 0
      if [ -f "$target" ]; then cp -p "$target" "$target.bak-nix" || true; fi
      rm -f "$target"
      ${coreutils}/install -m 644 "$file" "$target" && stamp_set "$name" "$want" \
        || echo "pi-clean: installing $target failed" >&2
    }

    # merge_settings <target> <managed keys>: seed when missing, else merge and write only
    # when the content changes (formatting alone does not count).
    merge_settings() {
      local target=$1 managed=$2 tmp
      if [ ! -f "$target" ]; then
        echo "pi-clean: seeding $target"
        dry || ${coreutils}/install -m 644 "$managed" "$target" \
          || echo "pi-clean: seeding $target failed" >&2
        return 0
      fi
      tmp=$(mktemp "$target.XXXXXX") || return 0
      if ${jq} --slurpfile f "$managed" -f ${settingsMerge} "$target" > "$tmp" 2>/dev/null \
          && ${jq} -e . "$tmp" >/dev/null 2>&1; then
        if [ "$(${jq} -c . "$tmp")" = "$(${jq} -c . "$target")" ]; then
          rm -f "$tmp"
        elif dry; then
          rm -f "$tmp"; echo "pi-clean: would update $target"
        else
          cp -p "$target" "$target.bak-nix" || true
          chmod "$(${coreutils}/stat -c %a "$target")" "$tmp" || true
          mv "$tmp" "$target" && echo "pi-clean: updated $target"
        fi
      else
        rm -f "$tmp"; echo "pi-clean: could not merge $target" >&2
      fi
    }

    if dry || mkdir -p "$pi_state" "$pi_agent"; then
      managed_copy "$pi_agent/mcp.json" ${clean + "/mcp.json"}
      managed_copy "$pi_agent/subagents.json" ${clean + "/subagents.json"}
      merge_settings "$pi_agent/settings.json" ${clean + "/settings-managed.json"}
    else
      echo "pi-clean: cannot create $pi_state" >&2
    fi
  '';
}
