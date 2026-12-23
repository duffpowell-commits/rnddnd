// The ChatGPT provider. A fake fetch stands in for OpenAI: nothing here calls the network or spends.
import test from "node:test";
import assert from "node:assert/strict";
import { Ledger } from "./lib/ledger.mjs";
import { load, openaiProvider, OPENAI_MODELS, OPENAI_URL, actualMicro, worstCaseMicro } from "./lib/providers.mjs";
import { buildPrompt, readRequest } from "./lib/prompt.mjs";
import { createCore, Limiter } from "./dm_server.mjs";

const SPEND = { DM_PROVIDER: "openai", DM_SPEND_OK: "duff-approved-spend", DM_API_KEY: "sk-test" };
const BEAT = { table: "abc123", beat: "pc_hit", persona: "torch", ctx: { who: "Mara", target: "Skeleton", dmg: 4 } };
const OK = {
  choices: [{ finish_reason: "stop", message: { role: "assistant", content: "Bone splinters under Mara's blade.\nThe edge cuts deep. The Skeleton reels.", refusal: null } }],
  usage: { prompt_tokens: 300, completion_tokens: 40, prompt_tokens_details: { cached_tokens: 0 }, completion_tokens_details: { reasoning_tokens: 0 } },
};
function fakeFetch(body, status = 200) {
  const calls = [];
  const fn = async (url, init) => {
    calls.push({ url, init, body: JSON.parse(init.body) });
    if (body instanceof Error) throw body;
    return { ok: status >= 200 && status < 300, status, json: async () => body };
  };
  fn.calls = calls;
  return fn;
}
const free = () => ({ tableLimit: new Limiter(1e9, 1e9), globalLimit: new Limiter(1e9, 1e9) });
const NOW = new Date(Date.UTC(2026, 11, 21, 12));

test("openai: needs Duff's spend OK and a key, like claude", () => {
  assert.throws(() => load({ DM_PROVIDER: "openai", DM_API_KEY: "k" }), /costs money/);
  assert.throws(() => load({ DM_PROVIDER: "openai", DM_SPEND_OK: "duff-approved-spend" }), /needs DM_API_KEY/);
  assert.throws(() => openaiProvider({ DM_API_KEY: "k", DM_MODEL: "gpt-9" }), /not one of/);
  const p = load(SPEND, { doFetch: fakeFetch(OK) });
  assert.equal(p.paid, true);
  assert.equal(p.model, "gpt-6.1-terra");
});

test("openai: sends one small chat completion with no reasoning, reads lines and tokens back", async () => {
  for (const model of Object.keys(OPENAI_MODELS)) {
    const f = fakeFetch(OK);
    const p = load({ ...SPEND, DM_MODEL: model }, { doFetch: f });
    const r = await p.complete({ system: "S", user: "U", max_tokens: p.max_tokens });
    const { url, init, body } = f.calls[0];
    assert.equal(url, OPENAI_URL);
    assert.equal(init.headers.authorization, "Bearer sk-test");
    assert.equal(body.model, model);
    assert.deepEqual(body.messages, [{ role: "system", content: "S" }, { role: "user", content: "U" }]);
    assert.equal(body.max_completion_tokens, OPENAI_MODELS[model].max_tokens);
    assert.equal(body.reasoning_effort, OPENAI_MODELS[model].effort);
    assert.equal(body.store, false);
    assert.equal("stop" in body || "temperature" in body || "max_tokens" in body || "n" in body, false, "no parameters these models reject");
    assert.equal(r.text, OK.choices[0].message.content);
    assert.equal(r.input_tokens, 300);
    assert.equal(r.output_tokens, 40);
  }
});

test("openai: input is charged at the cache-write price, so the ledger never counts low", () => {
  const u = { input_tokens: 300, output_tokens: 40 };
  // gpt-6.1-terra: 300 * $1.25 + 40 * $5 per million = 375 + 200 = 575 micro-dollars
  assert.equal(actualMicro(load({ ...SPEND, DM_MODEL: "gpt-6.1-terra" }, { doFetch: fakeFetch(OK) }), u), 575);
  // gpt-6-luna: 300 * $0.125 + 40 * $0.50 = 37.5 + 20 -> 58 (rounded up)
  assert.equal(actualMicro(load({ ...SPEND, DM_MODEL: "gpt-6-luna" }, { doFetch: fakeFetch(OK) }), u), 58);
  // gpt-6.2-sol: 300 * $2.50 + 40 * $10 = 750 + 400 = 1150
  assert.equal(actualMicro(load({ ...SPEND, DM_MODEL: "gpt-6.2-sol" }, { doFetch: fakeFetch(OK) }), u), 1150);
  // gpt-6.3-astra: 300 * $10 + 40 * $40 = 3000 + 1600 = 4600
  assert.equal(actualMicro(load({ ...SPEND, DM_MODEL: "gpt-6.3-astra" }, { doFetch: fakeFetch(OK) }), u), 4600);
});

test("openai: Astra reasons (its lowest effort is low) and gets room for it; the others don't reason", () => {
  assert.equal(OPENAI_MODELS["gpt-6.3-astra"].effort, "low");
  assert.ok(OPENAI_MODELS["gpt-6.3-astra"].max_tokens >= 1024);
  for (const m of ["gpt-6-luna", "gpt-6.1-terra", "gpt-6.2-sol"]) assert.equal(OPENAI_MODELS[m].effort, "none");
});

test("openai: a refusal or an error answer gives no lines, and the hold is kept as spent", async () => {
  const refusal = { ...OK, choices: [{ message: { content: "Mara strikes.", refusal: "I can't help with that." } }] };
  const ledger = new Ledger({ now: () => NOW });
  const core = createCore({ provider: load(SPEND, { doFetch: fakeFetch(refusal) }), ledger, ...free() });
  assert.equal((await core.narrate(BEAT, {}))[0], 502);
  assert.ok(ledger.status().spent_usd > 0, "the refused call was billed and is counted");
  const ledger2 = new Ledger({ now: () => NOW });
  const core2 = createCore({ provider: load(SPEND, { doFetch: fakeFetch({ error: { message: "bad key" } }, 401) }), ledger: ledger2, ...free() });
  const [code, body] = await core2.narrate(BEAT, {});
  assert.equal(code, 502);
  assert.doesNotMatch(JSON.stringify(body), /bad key/, "the provider's error text never reaches the phone");
  assert.ok(ledger2.status().spent_usd > 0, "an error answer keeps the full hold (it may have been billed)");
});

test("openai: the cap stops ChatGPT before it is called", async () => {
  const f = fakeFetch(OK);
  const provider = load(SPEND, { doFetch: f });
  const pr = buildPrompt(readRequest(BEAT));
  const hold = worstCaseMicro(provider, pr.system, pr.user, provider.max_tokens);
  const ledger = new Ledger({ capMicro: hold + 100, now: () => NOW });
  const core = createCore({ provider, ledger, ...free() });
  assert.equal((await core.narrate(BEAT, {}))[0], 200);
  const [c2, a2] = await core.narrate(BEAT, {});
  assert.equal(c2, 402);
  assert.equal(a2.budget.capped, true);
  assert.equal(f.calls.length, 1, "no call once the month can't fit one more");
  const worstReal = actualMicro(provider, { input_tokens: pr.system.length + pr.user.length, output_tokens: provider.max_tokens });
  assert.ok(hold >= worstReal, "the hold covers the worst a call can cost");
});

test("openai: an error answer is an error (never read as an empty success)", async () => {
  const p = load(SPEND, { doFetch: fakeFetch({ error: { message: "bad key" }, choices: [{ message: { content: "Mara wins." } }] }, 401) });
  await assert.rejects(p.complete({ system: "S", user: "U", max_tokens: 160 }), /OpenAI answered 401/);
});
