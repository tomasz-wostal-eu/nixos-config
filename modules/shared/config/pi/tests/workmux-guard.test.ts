/**
 * CO-138: workmux-guard blocks a bare `workmux add`.
 * Run: node --test modules/shared/config/pi/tests/workmux-guard.test.ts   (node >= 23.6)
 */
import assert from "node:assert/strict";
import { test } from "node:test";
import guard, { isBareWorkmuxAdd } from "../workmux-guard.ts";

const bare = [
	"workmux add feat/a --base origin/main",
	"cd ~/projects/x && workmux add feat/a --base origin/main",
	"git fetch; workmux add feat/a",
	"FOO=1 workmux add feat/a",
];
const fine = [
	"workmux add feat/a --base origin/main --headless",
	"cd x && workmux add feat/a -p 'do it'",
	"workmux add feat/a --prompt-file=/tmp/p.md",
	"workmux add feat/a -C",
	"workmux add feat/a -l review",
	"workmux list && workmux rm feat/a",
	'echo "workmux add x"',
	"workmux add feat/a -bC",
	"workmux add feat/a -Cb",
];
const bareClusters = [
	"workmux add feat/a -bq",
];

test("bare adds are detected", () => bare.forEach((c) => assert.equal(isBareWorkmuxAdd(c), true, c)));
test("clusters without C, p, P or l are bare", () => bareClusters.forEach((c) => assert.equal(isBareWorkmuxAdd(c), true, c)));
test("adds with a task, headless or plain shells pass", () => fine.forEach((c) => assert.equal(isBareWorkmuxAdd(c), false, c)));

test("the tool_call handler blocks with a reason naming --headless", async () => {
	let handler: any;
	guard({ on: (name: string, fn: unknown) => name === "tool_call" && (handler = fn) } as any);
	const blocked = await handler({ toolName: "bash", input: { command: "workmux add x" } });
	assert.equal(blocked.block, true);
	assert.match(blocked.reason, /--headless/);
	assert.equal(await handler({ toolName: "bash", input: { command: "workmux add x --headless" } }), undefined);
	assert.equal(await handler({ toolName: "read", input: { path: "workmux add x" } }), undefined);
});
