// The $70 promo exception is for OpenAI's credits only (Duff, Dec 21 2026: "Raise it until Dec 26",
// to use OpenAI promo credits). Vig's review of c9634a9: the ledger looked at the date and not at the
// provider, so switching the Worker to Claude kept the $70. These run the real Worker class and the
// real Node start() with the settings from wrangler.toml, on a fixed clock, with no network.
import { test, mock } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { registerHooks } from "node:module";

// worker.mjs imports Cloudflare's own module, which only exists on Cloudflare: a two-line stand-in.
registerHooks({
  resolve: (spec, ctx, next) => spec === "cloudflare:workers" ? { url: "stub:cloudflare", shortCircuit: true } : next(spec, ctx),
  load: (url, ctx, next) => url === "stub:cloudflare"
    ? { format: "module", source: "export class DurableObject { constructor(ctx, env) { this.ctx = ctx; this.env = env; } }", shortCircuit: true }
    : next(url, ctx),
});
const { DmLedger } = await import("./worker.mjs");
const { start, createCore } = await import("./dm_server.mjs");
const { Ledger, capFor } = await import("./lib/ledger.mjs");
const { load } = await import("./lib/providers.mjs");

const DURING = Date.UTC(2026, 11, 22, 18);          // inside the promo
const AFTER = Date.UTC(2026, 11, 27, 6);            // the first moment after it

const VARS = Object.fromEntries([...fs.readFileSync(new URL("./wrangler.toml", import.meta.url), "utf8")
  .matchAll(/^(DM_\w+) = "(.*)"$/gm)].map((m) => [m[1], m[2]]));
const FOR = {
  openai: { ...VARS, DM_API_KEY: "test-key-not-real" },
  claude: { ...VARS, DM_PROVIDER: "claude", DM_MODEL: "claude-opus-5-5", DM_API_KEY: "test-key-not-real" },
};

/** Runs `body` at a fixed time with the network cut; returns how many calls tried to leave. */
async function at(ms, body) {
  const real = globalThis.fetch;
  let left = 0;
  mock.timers.enable({ apis: ["Date"], now: ms });
  globalThis.fetch = async () => { left += 1; throw new Error("no network in tests"); };
  try {
    await body();
  } finally {
    globalThis.fetch = real;
    mock.timers.reset();
  }
  return left;
}

function worker(env, saved = undefined) {
  const box = new Map(saved ? [["ledger", JSON.stringify(saved)]] : []);
  return new DmLedger({ storage: { kv: { get: (k) => box.get(k), put: (k, v) => box.set(k, v) } } }, env);
}
const health = async (w) => (await w.fetch(new Request("https://dm.test/v1/health"))).json();
const narrate = (w) => w.fetch(new Request("https://dm.test/v1/narrate", {
  method: "POST", headers: { "content-type": "application/json" },
  body: JSON.stringify({ table: "abc123", beat: "door", persona: "torch", ctx: {} }),
}));

test("the settings really ask for $70 on OpenAI (or these tests prove nothing)", () => {
  assert.equal(VARS.DM_PROVIDER, "openai");
  assert.equal(VARS.DM_CAP_USD, "70");
  assert.equal(VARS.DM_SPEND_OK, "duff-approved-spend");
});

test("Cloudflare: OpenAI gets the $70 promo, the same settings on Claude stay at $5", async () => {
  await at(DURING, async () => {
    const o = await health(worker(FOR.openai));
    assert.equal(o.provider, "openai");
    assert.equal(o.cap_usd, 70);
    const c = await health(worker(FOR.claude));
    assert.equal(c.provider, "claude");
    assert.equal(c.cap_usd, 5);
  });
  await at(AFTER, async () => {
    assert.equal((await health(worker(FOR.openai))).cap_usd, 5);
    assert.equal((await health(worker(FOR.claude))).cap_usd, 5);
  });
});

test("Cloudflare: switching to Claude after $6 of OpenAI refuses the call before it leaves", async () => {
  const saved = { id: "test-ledger", kind: "paid", seq: 9, prev: "", month: "2026-12", spent: 6_000_000, held: 0, calls: 40, refused: 0 };
  const left = await at(DURING, async () => {
    const res = await narrate(worker(FOR.claude, saved));
    assert.equal(res.status, 402);
    assert.equal((await res.json()).cap_usd, 5);
  });
  assert.equal(left, 0, "nothing was sent to a provider");
  const openaiLeft = await at(DURING, async () => {
    assert.equal((await narrate(worker(FOR.openai, saved))).status, 502, "OpenAI still has room under $70; the call goes out and hits the cut network");
  });
  assert.equal(openaiLeft, 1);
});

test("Cloudflare: a Worker with no key yet reports the cap its provider would have", async () => {
  await at(DURING, async () => {
    assert.equal((await health(worker({ ...FOR.claude, DM_API_KEY: "" }))).cap_usd, 5);
    assert.equal((await health(worker({ ...FOR.openai, DM_API_KEY: "" }))).cap_usd, 70);
  });
});

test("Node server: same rule through start()", async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "dmcap-"));
  const quiet = mock.method(console, "log", () => {});
  try {
    for (const [name, want] of [["openai", 70], ["claude", 5]]) {
      mock.timers.enable({ apis: ["Date"], now: DURING });
      const s = start({ ...FOR[name], PORT: "0", HOST: "127.0.0.1", DM_LEDGER: path.join(dir, name + ".json"), DM_LEDGER_NEW: "yes" });
      try {
        if (!s.listening) await new Promise((r) => s.once("listening", r));
        const h = await (await fetch(`http://127.0.0.1:${s.address().port}/v1/health`)).json();
        assert.equal(h.provider, name);
        assert.equal(h.cap_usd, want);
      } finally {
        mock.timers.reset();
        s.closeAllConnections?.();
        await new Promise((r) => s.close(r));
      }
    }
  } finally {
    quiet.mock.restore();
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test("a ledger counting for OpenAI can't be handed to Claude", () => {
  const ledger = new Ledger({ capMicro: capFor("70"), provider: "openai", now: () => new Date(DURING) });
  assert.throws(() => createCore({ provider: load(FOR.claude), ledger }), /counts for "openai", not "claude"/);
  createCore({ provider: load(FOR.openai), ledger });
});

test("Node server: OpenAI's $6 counts when the same ledger file is started again on Claude", async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "dmcap-"));
  const file = path.join(dir, "ledger.json");
  const first = new Ledger({ file, create: true, kind: "paid", provider: "openai", capMicro: capFor("70"), now: () => new Date(DURING) });
  first.settle(first.reserve(6_000_000), 6_000_000);
  const quiet = mock.method(console, "log", () => {});
  const seen = [];
  try {
    for (const name of ["openai", "claude", "openai"]) {
      mock.timers.enable({ apis: ["Date"], now: DURING });
      const s = start({ ...FOR[name], PORT: "0", HOST: "127.0.0.1", DM_LEDGER: file });
      try {
        if (!s.listening) await new Promise((r) => s.once("listening", r));
        const h = await (await fetch(`http://127.0.0.1:${s.address().port}/v1/health`)).json();
        seen.push([name, h.cap_usd, h.spent_usd, h.remaining_usd, h.capped]);
      } finally {
        mock.timers.reset();
        s.closeAllConnections?.();
        await new Promise((r) => s.close(r));
      }
    }
  } finally {
    quiet.mock.restore();
    fs.rmSync(dir, { recursive: true, force: true });
  }
  assert.deepEqual(seen, [["openai", 70, 6, 64, false], ["claude", 5, 6, 0, true], ["openai", 70, 6, 64, false]]);
});

test("killed in the middle of an OpenAI call, then started on Claude: the open hold counts against the $5", () => {
  const file = path.join(fs.mkdtempSync(path.join(os.tmpdir(), "dmcap-")), "ledger.json");
  const now = () => new Date(DURING);
  const openai = new Ledger({ file, create: true, kind: "paid", provider: "openai", capMicro: capFor("70"), now });
  openai.settle(openai.reserve(3_000_000), 3_000_000);
  assert.notEqual(openai.reserve(1_900_000), null);                      // the call is out when the server dies
  const claude = new Ledger({ file, kind: "paid", provider: "claude", capMicro: capFor("70"), now });
  assert.equal(claude.locked, "");
  assert.equal(claude.status().spent_usd, 4.9);
  assert.equal(claude.reserve(200_000), null, "$0.20 more would pass $5");
  assert.notEqual(claude.reserve(100_000), null);
  const back = new Ledger({ file, kind: "paid", provider: "openai", capMicro: capFor("70"), now });
  assert.equal(back.status().spent_usd, 5, "Claude's open hold counts for OpenAI too");
  assert.equal(back.status().cap_usd, 70);
});
