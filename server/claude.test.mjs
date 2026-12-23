// The Claude provider, the spend report and the Cloudflare wrapper. A fake Claude client stands in
// for the API: nothing here calls the network or spends money.
import test from "node:test";
import assert from "node:assert/strict";
import { Ledger } from "./lib/ledger.mjs";
import { load, claudeProvider, CLAUDE_MODELS, actualMicro, worstCaseMicro } from "./lib/providers.mjs";
import { buildPrompt, readRequest } from "./lib/prompt.mjs";
import { createCore, handleFetch, Limiter } from "./dm_server.mjs";

const SPEND = { DM_PROVIDER: "claude", DM_SPEND_OK: "duff-approved-spend", DM_API_KEY: "test-key" };
const BEAT = { table: "abc123", beat: "pc_hit", persona: "torch", ctx: { who: "Mara", target: "Skeleton", dmg: 4 } };
const OK = {
  stop_reason: "end_turn",
  content: [{ type: "thinking", thinking: "" }, { type: "text", text: "Bone splinters under Mara's blade.\nThe edge cuts deep. The Skeleton reels." }],
  usage: { input_tokens: 300, output_tokens: 40, cache_creation_input_tokens: 0, cache_read_input_tokens: 0 },
};
function fake(reply) {
  const calls = [];
  return { calls, make: (key) => ({ key, messages: { create: async (p) => { calls.push(p); if (reply instanceof Error) throw reply; return reply; } } }) };
}
const free = () => ({ tableLimit: new Limiter(1e9, 1e9), globalLimit: new Limiter(1e9, 1e9) });
const NOW = new Date(Date.UTC(2026, 11, 21, 12));

test("claude: sends the model's settings and reads back the lines and the real token count", async () => {
  for (const [model, m] of Object.entries(CLAUDE_MODELS)) {
    const f = fake(OK);
    const p = load({ ...SPEND, DM_MODEL: model }, { makeClient: f.make });
    const r = await p.complete({ system: "S", user: "U", max_tokens: p.max_tokens });
    const sent = f.calls[0];
    assert.equal(sent.model, model);
    assert.equal(sent.max_tokens, m.max_tokens);
    assert.deepEqual(sent.messages, [{ role: "user", content: "U" }]);
    assert.equal(sent.system, "S");
    assert.deepEqual(sent.output_config, { effort: "low" });
    assert.equal(r.text, "Bone splinters under Mara's blade.\nThe edge cuts deep. The Skeleton reels.");
    assert.equal(r.input_tokens, 300);
    assert.equal(r.output_tokens, 40);
  }
  assert.equal(CLAUDE_MODELS["claude-opus-5-5"].params.thinking, undefined, "Opus 5.5 rejects disabled thinking");
  assert.deepEqual(CLAUDE_MODELS["claude-haiku-5-5"].params.thinking, { type: "disabled" });
  assert.deepEqual(CLAUDE_MODELS["claude-sonnet-5-5"].params.thinking, { type: "between_tools" });
  assert.throws(() => claudeProvider({ DM_API_KEY: "k", DM_MODEL: "gpt-9" }), /not one of/);
});

test("claude: prices match the price list by hand", () => {
  const u = { input_tokens: 300, output_tokens: 40 };
  // micro-dollars = tokens * (micro-dollars per million tokens) / 1e6. Opus 5.5: 300*4 + 40*20 = 2000
  assert.equal(actualMicro({ price: CLAUDE_MODELS["claude-opus-5-5"].price }, u), 2000);   // $0.002
  assert.equal(actualMicro({ price: CLAUDE_MODELS["claude-sonnet-5-5"].price }, u), 1000); // $0.001
  assert.equal(actualMicro({ price: CLAUDE_MODELS["claude-haiku-5-5"].price }, u), 50);    // $0.00005
});

test("claude: cache tokens, if any ever appear, are charged, never free", async () => {
  const f = fake({ ...OK, usage: { input_tokens: 10, output_tokens: 10, cache_creation_input_tokens: 400, cache_read_input_tokens: 1000 } });
  const p = load({ ...SPEND, DM_MODEL: "claude-haiku-5-5" }, { makeClient: f.make });
  const r = await p.complete({ system: "S", user: "U", max_tokens: 120 });
  // 400 written at 1.25x input = 500 input-token-equivalents; 1000 read at 0.1x = 100
  assert.equal(r.input_tokens, 10 + 500 + 100);
});

test("claude: a refusal gives no text (the phone uses its own line) and is still paid for", async () => {
  const f = fake({ ...OK, stop_reason: "refusal", content: [{ type: "text", text: "Mara strikes the Skeleton." }] });
  const ledger = new Ledger();
  const core = createCore({ provider: load(SPEND, { makeClient: f.make }), ledger, ...free() });
  const [code] = await core.narrate(BEAT, {});
  assert.equal(code, 502);
  assert.equal(ledger.status().spent_usd, 300 * 4 / 1e6 + 40 * 20 / 1e6);
});

test("claude: the hold covers the worst a call can cost at that model's max_tokens", () => {
  for (const model of Object.keys(CLAUDE_MODELS)) {
    const p = load({ ...SPEND, DM_MODEL: model }, { makeClient: fake(OK).make });
    const pr = buildPrompt(readRequest(BEAT));
    const hold = worstCaseMicro(p, pr.system, pr.user, p.max_tokens);
    const worstReal = actualMicro(p, { input_tokens: pr.system.length + pr.user.length, output_tokens: p.max_tokens });
    assert.ok(hold >= worstReal, `${model}: hold ${hold} >= ${worstReal}`);
  }
});

test("the cap stops Claude: once the month can't fit one more call, Claude is never called", async () => {
  const f = fake(OK);
  const provider = load(SPEND, { makeClient: f.make });
  const pr = buildPrompt(readRequest(BEAT));
  const hold = worstCaseMicro(provider, pr.system, pr.user, provider.max_tokens);
  const ledger = new Ledger({ capMicro: hold + 500, now: () => NOW });   // room for exactly one Opus hold
  const core = createCore({ provider, ledger, ...free() });
  const [c1, a1] = await core.narrate(BEAT, {});
  assert.equal(c1, 200);
  assert.equal(a1.lines.length, 2);
  assert.equal(a1.budget.capped, true, "after one call, the next can't fit: the table is told now");
  assert.equal(a1.budget.warn, false);
  const [c2, a2] = await core.narrate(BEAT, {});
  assert.equal(c2, 402);
  assert.equal(a2.budget.capped, true);
  assert.equal(f.calls.length, 1, "no second call once capped");
});

test("health is the read-only spend report: warn at 80%, capped, resets, model; no key in it", async () => {
  let spentMicro = 0;
  const ledger = new Ledger({ capMicro: 5_000_000, now: () => NOW });
  const f = fake(OK);
  const core = createCore({ provider: load(SPEND, { makeClient: f.make }), ledger, ...free() });
  let h = core.health();
  assert.deepEqual(
    Object.keys(h).sort(),
    ["calls", "cap_usd", "capped", "locked", "model", "ok", "paid", "percent", "provider", "refused", "remaining_usd", "resets_at", "spent_usd", "warn", "month"].sort(),
  );
  assert.equal(h.model, "claude-opus-5-5");
  assert.equal(h.warn, false);
  assert.equal(h.resets_at, "2027-01-01T00:00:00.000Z");
  const t = ledger.reserve(3_999_000);
  ledger.settle(t, 3_999_000);
  assert.equal(core.health().warn, false, "79.98% is not yet a warning");
  const t2 = ledger.reserve(1_000);
  ledger.settle(t2, 1_000);
  h = core.health();
  assert.equal(h.warn, true);
  assert.equal(h.percent, 80);
  assert.equal(h.capped, false);
  assert.equal(f.calls.length, 0, "health makes no Claude call");
  assert.doesNotMatch(JSON.stringify(h), /test-key/);
  void spentMicro;
});

test("Cloudflare wrapper: same answers through the fetch API, body limit, CORS", async () => {
  const ledger = new Ledger({ now: () => NOW });
  const core = createCore({ provider: load(SPEND, { makeClient: fake(OK).make }), ledger, ...free() });
  const post = (body) => new Request("https://dm.example/v1/narrate", { method: "POST", body: typeof body === "string" ? body : JSON.stringify(body) });
  const r = await handleFetch(core, post(BEAT));
  assert.equal(r.status, 200);
  assert.equal(r.headers.get("access-control-allow-origin"), "*");
  const j = await r.json();
  assert.equal(j.source, "claude");
  assert.ok(j.budget && typeof j.budget.capped === "boolean");
  assert.equal((await handleFetch(core, post("x".repeat(5000)))).status, 413);
  assert.equal((await handleFetch(core, post("{not json"))).status, 400);
  assert.equal((await handleFetch(core, new Request("https://dm.example/v1/health"))).status, 200);
  assert.equal((await handleFetch(core, new Request("https://dm.example/nope"))).status, 404);
});

test("Durable Object store: the count survives a restart, a crash's hold is counted, junk locks", () => {
  const kv = new Map();
  const store = { read: () => kv.get("ledger"), write: (t) => kv.set("ledger", t) };
  const a = new Ledger({ store, now: () => NOW });
  const t = a.reserve(10_000);
  // the Worker dies here, mid-call: the hold was written down first
  const b = new Ledger({ store, now: () => NOW });
  assert.equal(b.status().spent_usd, 0.01, "an open hold counts as spent after a restart");
  void t;
  kv.set("ledger", "{garbage");
  let later = NOW;
  const c = new Ledger({ store, now: () => later });
  assert.equal(c.reserve(1), null, "an unreadable ledger spends nothing");
  later = new Date(NOW.getTime() + 40 * 86400000);
  c.status();
  assert.equal(kv.get("ledger"), "{garbage", "and a health check in the next month writes no zero over it");
  const d = new Ledger({ store: { read: () => { throw new Error("storage down"); }, write: () => {} }, now: () => NOW });
  assert.equal(d.reserve(1), null, "a store that can't be read spends nothing");
});
