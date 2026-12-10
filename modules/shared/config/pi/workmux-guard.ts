/**
 * CO-138: block a bare `workmux add`. Without a prompt, a headless worktree or plain
 * shells, workmux starts the pane agent (`pi`, `claude`) with no task, and that session
 * then sits idle for days.
 */
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

// Any of these means the call has a task, no agent, or plain shells.
const OK_FLAGS = new Set(["-p", "--prompt", "-P", "--prompt-file", "--headless", "-C", "--no-pane-cmds", "-l", "--layout"]);

// Split into shell words, with `&&`, `||`, `;`, `|` and newlines as segment breaks.
// Quoted text stays inside one word, so `echo "workmux add x"` is not a call.
export function segments(command: string): string[][] {
	const out: string[][] = [];
	let words: string[] = [];
	let word = "";
	let quote = "";
	const endWord = () => {
		if (word) words.push(word);
		word = "";
	};
	const endSegment = () => {
		endWord();
		if (words.length) out.push(words);
		words = [];
	};
	for (let i = 0; i < command.length; i++) {
		const c = command[i];
		if (quote) {
			if (c === quote) quote = "";
			else word += c;
		} else if (c === '"' || c === "'") {
			quote = c;
			word += ""; // an empty quoted string is still a word
		} else if (/\s/.test(c) && c !== "\n") {
			endWord();
		} else if (c === "\n" || c === ";" || c === "&" || c === "|" || c === "(" || c === ")") {
			endSegment();
		} else {
			word += c;
		}
	}
	endSegment();
	return out;
}

export function isBareWorkmuxAdd(command: string): boolean {
	return segments(command).some((seg) => {
		const words = seg.filter((w) => !/^\w+=/.test(w)); // drop VAR=x prefixes
		if (words.length < 2 || words[0].split("/").pop() !== "workmux" || words[1] !== "add") return false;
		// A cluster such as -bC or -Cb counts when it holds one of the short flags.
		return !words.slice(2).some((w) => OK_FLAGS.has(w.split("=")[0]) || /^-[A-Za-z]{2,}$/.test(w) && /[CpPl]/.test(w));
	});
}

export default function (pi: ExtensionAPI) {
	pi.on("tool_call", async (event) => {
		if (event.toolName !== "bash") return;
		const command = (event.input as { command?: unknown }).command;
		if (typeof command !== "string" || !isBareWorkmuxAdd(command)) return;
		return {
			block: true,
			reason:
				"A bare `workmux add` starts an agent with no task, and that session then sits idle for days. " +
				"Add --headless to create the worktree without starting an agent, or pass -p \"<task>\" to give it one.",
		};
	});
}
