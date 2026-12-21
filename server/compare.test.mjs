// The model comparison script, with fake clients: no network, no money.
import test from "node:test";
import assert from "node:assert/strict";
import { run, worstCaseUsd, MAX_RUN_USD, MODELS, SCENE } from "./tools/compare_models.mjs";

const reply = (text) => ({ stop_reason: "end_turn", content: [{ type: "text", text }], usage: { input_tokens: 300, output_tokens: 20 } });

test("compare: one identical prompt per beat goes to every model, with each model's own settings", async () => {
  const seen = [];
  const makeClient = () => ({ messages: { create: async (p) => { seen.push(p); return reply("The dark leans closer.\nSomething answers."); } } });
  const out = [];
  const r = await run({ personas: ["torch"], anthropicKey: "k", makeClient, out: (s) => out.push(s) });
  assert.equal(seen.length, SCENE.length * MODELS.length);
  for (let i = 0; i < SCENE.length; i++) {
    const trio = seen.slice(i * MODELS.length, (i + 1) * MODELS.length);
    assert.deepEqual(trio.map((p) => p.model), MODELS);
    assert.ok(trio.every((p) => p.system === trio[0].system && p.messages[0].content === trio[0].messages[0].content), "same prompt for every model");
  }
  assert.ok(r.spent["claude-opus-5-5"] > r.spent["claude-haiku-5-5"]);
  assert.ok(out.join("\n").includes("claude-sonnet-5-5"));
});

test("compare: lines go through the game's own cleanup (a made-up number is cut)", async () => {
  const makeClient = () => ({ messages: { create: async () => reply("Mara takes 99 damage.\nThe torch gutters.") } });
  const out = [];
  await run({ personas: ["torch"], anthropicKey: "k", makeClient, out: (s) => out.push(s) });
  const text = out.join("\n");
  assert.doesNotMatch(text, /99 damage/);
  assert.match(text, /line\(s\) cut/);
});

test("compare: GPT only runs with both a key and a model name; its error never stops the run", async () => {
  const makeClient = () => ({ messages: { create: async () => reply("x") } });
  let calls = 0;
  const callOpenai = async () => { calls += 1; throw new Error("OpenAI 401: bad key"); };
  await run({ personas: ["torch"], anthropicKey: "k", openaiKey: "sk", openaiModel: "", makeClient, callOpenai, out: () => {} });
  assert.equal(calls, 0, "no model name: no GPT");
  const out = [];
  await run({ personas: ["torch"], anthropicKey: "k", openaiKey: "sk", openaiModel: "gpt-test", makeClient, callOpenai, out: (s) => out.push(s) });
  assert.equal(calls, SCENE.length);
  assert.ok(out.join("\n").includes("(error: OpenAI 401"));
});

test("compare: the worst case of a full run stays under the run cap", () => {
  assert.ok(worstCaseUsd(["torch"]) < MAX_RUN_USD);
  const all = worstCaseUsd(["torch", "enabler", "host"]);
  assert.ok(all < MAX_RUN_USD, `all three voices: $${all.toFixed(3)}`);
});
