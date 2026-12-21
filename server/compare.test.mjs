// The model comparison script, with fake clients: no network, no money.
import test from "node:test";
import assert from "node:assert/strict";
import { run, worstCaseUsd, providersFor, MAX_RUN_USD, GPT, CLAUDE, SCENE } from "./tools/compare_models.mjs";

const claudeReply = (text) => ({ stop_reason: "end_turn", content: [{ type: "text", text }], usage: { input_tokens: 300, output_tokens: 20 } });
const gptReply = (text) => ({ choices: [{ message: { content: text, refusal: null } }], usage: { prompt_tokens: 300, completion_tokens: 20 } });

function fakes(text = "The dark leans closer.\nSomething answers.") {
  const seen = [];
  const makeClient = () => ({ messages: { create: async (p) => { seen.push({ model: p.model, system: p.system, user: p.messages[0].content }); return claudeReply(text); } } });
  const doFetch = async (_url, init) => {
    const b = JSON.parse(init.body);
    seen.push({ model: b.model, system: b.messages[0].content, user: b.messages[1].content });
    return { ok: true, status: 200, json: async () => gptReply(text) };
  };
  return { seen, makeClient, doFetch };
}

test("compare: only the models whose key is in run, and every one gets the identical prompt", async () => {
  const f = fakes();
  assert.equal(providersFor({}).length, 0);
  assert.deepEqual(providersFor({ openaiKey: "sk", doFetch: f.doFetch }).map((p) => p.model), GPT);
  const providers = providersFor({ openaiKey: "sk", anthropicKey: "k", makeClient: f.makeClient, doFetch: f.doFetch });
  assert.deepEqual(providers.map((p) => p.model), [...GPT, ...CLAUDE]);
  const r = await run({ personas: ["torch"], providers, out: () => {} });
  const n = GPT.length + CLAUDE.length;
  assert.equal(f.seen.length, SCENE.length * n);
  for (let i = 0; i < SCENE.length; i++) {
    const row = f.seen.slice(i * n, (i + 1) * n);
    assert.ok(row.every((c) => c.system === row[0].system && c.user === row[0].user), "same prompt for every model");
  }
  assert.ok(r.spent["gpt-6.3-astra"] > r.spent["gpt-6.1-terra"] && r.spent["gpt-6.1-terra"] > r.spent["gpt-6-luna"]);
});

test("compare: lines go through the game's own cleanup (a made-up number is cut)", async () => {
  const f = fakes("Mara takes 99 damage.\nThe torch gutters.");
  const out = [];
  await run({ personas: ["torch"], providers: providersFor({ openaiKey: "sk", doFetch: f.doFetch }), out: (s) => out.push(s) });
  const text = out.join("\n");
  assert.doesNotMatch(text, /99 damage/);
  assert.match(text, /line\(s\) cut/);
});

test("compare: one model's error never stops the run", async () => {
  const doFetch = async () => ({ ok: false, status: 401, json: async () => ({ error: { message: "bad key" } }) });
  const out = [];
  await run({ personas: ["torch"], providers: providersFor({ openaiKey: "sk", doFetch }), out: (s) => out.push(s) });
  assert.equal(out.filter((l) => l.includes("(error: OpenAI answered 401")).length, SCENE.length * GPT.length);
});

test("compare: one voice through every model fits the run cap; all three voices with both keys is refused", () => {
  const both = providersFor({ openaiKey: "sk", anthropicKey: "k", makeClient: () => ({}), doFetch: async () => ({}) });
  const one = worstCaseUsd(["torch"], both);
  assert.ok(one < MAX_RUN_USD, `one voice: $${one.toFixed(3)}`);
  assert.ok(worstCaseUsd(["torch", "enabler", "host"], both) > MAX_RUN_USD, "the script refuses that run");
});
