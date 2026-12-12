import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

type Lifecycle = { id?: unknown; type?: unknown; workflowId?: unknown; parentAgentId?: unknown };

// Upper bound on dynamic panes open at once (PI_AGENT_PANES_MAX, default 4).
const parsedMax = Number.parseInt(process.env.PI_AGENT_PANES_MAX ?? "", 10);
const MAX_PANES = Number.isInteger(parsedMax) && parsedMax >= 0 ? parsedMax : 4;

export default function (pi: ExtensionAPI) {
  const running = new Set<string>();
  let cwd: string | undefined;
  let hasUI = false;
  // Most recent dynamic pane; the next one is split off it, so they stack.
  let lastPane: string | undefined;
  // Ids of the dynamic panes opened so far that may still exist. Pruned against the multiplexer
  // before every open, so panes left over from a previous session age out by themselves.
  const openPanes = new Set<string>();
  // Agents owned by a pi-subagents workflow: its children carry `workflowId`, and what
  // they spawn carries only `parentAgentId`, so membership is inherited through it.
  const workflowAgents = new Set<string>();

  const publish = () => pi.events.emit("suba:activity", { activeCount: running.size });

  function write(file: string, payload: object) {
    writeFileSync(`${file}.tmp`, JSON.stringify(payload));
    renameSync(`${file}.tmp`, file);
  }

  function record(data: Lifecycle, status: string) {
    if (!cwd || typeof data.id !== "string" || typeof data.type !== "string") return;
    if (!/^[\w.-]+$/.test(data.type) || !/^[\w.-]+$/.test(data.id)) return;
    const manager = (globalThis as any)[Symbol.for("pi-subagents:manager")];
    const rec = manager?.getRecord?.(data.id);
    const payload = {
      id: data.id,
      status,
      outputFile: rec?.outputFile,
      updated: Date.now(),
    };
    try {
      const dir = join(cwd, ".workmux", "agents");
      mkdirSync(join(dir, "by-id"), { recursive: true });
      write(join(dir, `${data.type}.json`), payload);
      write(join(dir, "by-id", `${data.id}.json`), { ...payload, type: data.type });
    } catch {
      // A read-only or vanished worktree must not break the session.
    }
  }

  // A layout pane (`pi-agent-pane <type>`) is alive while its claim file holds a live pid.
  function claimed(type: string): boolean {
    try {
      const pid = parseInt(readFileSync(join(cwd!, ".workmux", "agents", `${type}.pane`), "utf8"), 10);
      if (!pid) return false;
      process.kill(pid, 0);
      return true;
    } catch {
      return false;
    }
  }

  function run(cmd: string, args: string[]): string {
    return execFileSync(cmd, args, { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim();
  }

  // The multiplexer that hosts pi: tmux wins (it may run inside Rex), then Rex.
  function origin(): { kind: "tmux" | "rex"; id: string } | undefined {
    if (process.env.TMUX_PANE) return { kind: "tmux", id: process.env.TMUX_PANE };
    if (process.env.REX_BLOCK) return { kind: "rex", id: process.env.REX_BLOCK };
    return undefined;
  }

  // tmux 3.8 prints nothing and exits 0 for a pane that is gone, so only an exact
  // echo of the id counts as alive. Rex fails for an unknown block; its answer is
  // still compared by exact id.
  function alive(kind: "tmux" | "rex", paneId: string): boolean {
    try {
      if (kind === "tmux") return run("tmux", ["display", "-p", "-t", paneId, "#{pane_id}"]) === paneId;
      return JSON.parse(run("rex", ["block", "inspect", paneId, "--json"]))?.block?.block_id === paneId;
    } catch {
      return false;
    }
  }

  function inWorkflow(data: Lifecycle): boolean {
    if (typeof data.id !== "string") return false;
    if (workflowAgents.has(data.id)) return true;
    if (
      typeof data.workflowId === "string" ||
      (typeof data.parentAgentId === "string" && workflowAgents.has(data.parentAgentId))
    ) {
      workflowAgents.add(data.id);
      return true;
    }
    return false;
  }

  function openPane(data: Lifecycle) {
    const host = origin();
    if (!host || !hasUI || !cwd || process.env.PI_AGENT_PANES === "0") return;
    // Agents owned by a pi-subagents workflow (and everything they spawn) are shown in
    // its own workflow inspector; a fan-out would otherwise open one pane per child.
    if (inWorkflow(data)) return;
    if (typeof data.id !== "string" || typeof data.type !== "string") return;
    if (!/^[\w.-]+$/.test(data.id) || !/^[\w.-]+$/.test(data.type)) return;
    if (claimed(data.type)) return;
    // Forget panes that have closed, then respect the cap.
    for (const id of [...openPanes]) if (!alive(host.kind, id)) openPanes.delete(id);
    if (openPanes.size >= MAX_PANES) return;
    try {
      // If the previous pane has closed, start a new column instead.
      const stack = lastPane !== undefined && alive(host.kind, lastPane);
      if (host.kind === "tmux") {
        const place = stack ? ["-v", "-t", lastPane!] : ["-h", "-l", "40%", "-t", host.id];
        lastPane = run("tmux", [
          "split-window", "-d", ...place, "-P", "-F", "#{pane_id}", "-c", cwd,
          "pi-agent-pane", "--id", data.id,
        ]);
      } else {
        // Rex splits the focused block unless told otherwise, so always pass -b.
        const place = stack ? ["-b", lastPane!, "--split", "below"] : ["-b", host.id, "--split", "right"];
        const out = JSON.parse(run("rex", [
          "split", ...place, "--ratio", "40", "--focus=false", "-c", cwd, "--json",
          "--", "pi-agent-pane", "--id", data.id,
        ]));
        lastPane = String(out.block_ids[0]);
      }
      openPanes.add(lastPane);
    } catch {
      // No tmux/Rex server, no room for a split: the subagent still runs.
    }
  }

  function on(event: string, status: string, active: boolean) {
    pi.events.on(event, (data) => {
      const d = (data ?? {}) as Lifecycle;
      if (typeof d.id !== "string") return;
      if (active) running.add(d.id);
      else running.delete(d.id);
      record(d, status);
      if (event === "subagents:started") {
        inWorkflow(d); // learn membership even when no pane is opened for it
        openPane(d);
      }
      publish();
    });
  }

  pi.on("session_start", async (_event, ctx) => {
    cwd = ctx.cwd;
    hasUI = ctx.hasUI;
    // lastPane and openPanes survive: they are validated against the multiplexer when used.
    // workflowAgents survives too: a running workflow outlives /new, and its later
    // descendants are recognised only through their parent chain.
    running.clear();
  });
  // workmux-status asks once it has subscribed, in case agents already run.
  pi.events.on("suba:activity:request", publish);
  on("subagents:started", "working", true);
  on("subagents:completed", "done", false);
  on("subagents:failed", "failed", false);
}
