// The month's count must survive what really happens to a server: a kill, a restart, a second copy
// started by mistake, a blank or lost path. Real processes, real files, the metered mock (pretend
// dollars), no network beyond this machine. Vig's review of 7d5ea58, finding 1.
import test, { afterEach } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";
import { Ledger } from "./lib/ledger.mjs";

const SERVER = path.join(path.dirname(fileURLToPath(import.meta.url)), "dm_server.mjs");
const month = new Date().toISOString().slice(0, 7);
const dir = () => fs.mkdtempSync(path.join(os.tmpdir(), "dmrestart-"));
const running = new Set();
afterEach(() => { for (const p of running) p.kill("SIGKILL"); });      // a failed test leaves no server behind

/** Start the real server. Resolves to {port, ...} once it listens, or {code, err} if it gave up. */
function boot(env) {
  const p = spawn(process.execPath, [SERVER], {
    env: { PATH: process.env.PATH, PORT: "0", HOST: "127.0.0.1", DM_PROVIDER: "mock-metered", DM_MOCK_PRICE_USD: "2.5", ...env },
    cwd: env.CWD ?? os.tmpdir(), stdio: ["ignore", "pipe", "pipe"],
  });
  running.add(p);
  let out = "";
  let err = "";
  p.stderr.on("data", (c) => { err += c; });
  const gone = new Promise((r) => p.once("close", (code) => { running.delete(p); r(code); }));
  return new Promise((resolve) => {
    p.stdout.on("data", (c) => {
      out += c;
      const m = out.match(/"what":"listening","port":(\d+)/);
      if (m) {
        const base = `http://127.0.0.1:${m[1]}`;
        resolve({
          up: true,
          ask: async (table = "abc") => (await fetch(base + "/v1/narrate", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ table, beat: "door", persona: "torch", ctx: {} }) })).status,
          health: async () => (await fetch(base + "/v1/health")).json(),
          kill: async () => { p.kill("SIGKILL"); await gone; },
        });
      }
    });
    gone.then((code) => resolve({ up: false, code, err }));
  });
}

test("a killed server that starts again still knows the month is spent", async () => {
  const DM_LEDGER = path.join(dir(), "ledger.json");
  const a = await boot({ DM_LEDGER, DM_LEDGER_NEW: "yes" });
  assert.equal(a.up, true, a.err);
  assert.deepEqual([await a.ask(), await a.ask(), await a.ask()], [200, 200, 402], "two calls at a pretend $2.50 fill $5");
  await a.kill();
  for (let i = 0; i < 2; i++) {
    const b = await boot({ DM_LEDGER });
    assert.equal(b.up, true, b.err);
    assert.equal(await b.ask(), 402, "no second $5 after a restart");
    assert.equal((await b.health()).spent_usd, 5);
    await b.kill();
  }
});

test("a blank ledger path is refused: it would count in memory only", async () => {
  for (const DM_LEDGER of ["", "   "]) {
    const r = await boot({ DM_LEDGER, DM_LEDGER_NEW: "yes" });
    if (r.up) await r.kill();
    assert.equal(r.up, false, "the server started without a ledger file");
    assert.match(r.err, /DM_LEDGER is blank/);
  }
});

test("a lost ledger stops a server that costs money; only a person can start a new one", async () => {
  const DM_LEDGER = path.join(dir(), "ledger.json");
  const lost = await boot({ DM_LEDGER });
  if (lost.up) await lost.kill();
  assert.equal(lost.up, false, "the server started from zero with no ledger");
  assert.match(lost.err, /No ledger at .*DM_LEDGER_NEW=yes/);
  assert.equal(fs.existsSync(DM_LEDGER), false);
  const first = await boot({ DM_LEDGER, DM_LEDGER_NEW: "yes" });
  assert.equal(first.up, true, first.err);
  assert.equal(JSON.parse(fs.readFileSync(DM_LEDGER, "utf8")).spent, 0, "the file is there before the first call");
  await first.kill();
  // Left switched on, the setting would hide a lost file next time: it only works when there is none.
  const again = await boot({ DM_LEDGER, DM_LEDGER_NEW: "yes" });
  if (again.up) await again.kill();
  assert.equal(again.up, false);
  assert.match(again.err, /already a ledger/);
  // The free mock has nothing to count: it still starts by itself.
  const free = await boot({ DM_LEDGER: path.join(dir(), "free.json"), DM_PROVIDER: "mock" });
  assert.equal(free.up, true, free.err);
  await free.kill();
});

test("a second server on the same ledger is refused while the first one runs", async () => {
  const d = dir();
  const DM_LEDGER = path.join(d, "ledger.json");
  const a = await boot({ DM_LEDGER, DM_LEDGER_NEW: "yes" });
  assert.equal(a.up, true, a.err);
  fs.symlinkSync(DM_LEDGER, path.join(d, "same.json"));
  for (const env of [{ DM_LEDGER }, { DM_LEDGER: "ledger.json", CWD: d }, { DM_LEDGER: path.join(d, "same.json") }]) {
    const b = await boot(env);
    if (b.up) await b.kill();
    assert.equal(b.up, false, `a second server started on ${env.DM_LEDGER}`);
    assert.match(b.err, /already using this ledger/);
  }
  assert.equal(await a.ask(), 200, "the first one is not disturbed");
  await a.kill();
  const c = await boot({ DM_LEDGER });
  assert.equal(c.up, true, "a dead server's lock does not block the next start: " + c.err);
  await c.kill();
});

test("many servers racing for a dead one's ledger: exactly one gets it", async () => {
  const DM_LEDGER = path.join(dir(), "ledger.json");
  await (await boot({ DM_LEDGER, DM_LEDGER_NEW: "yes" })).kill();
  for (let round = 0; round < 3; round++) {
    const all = await Promise.all(Array.from({ length: 6 }, () => boot({ DM_LEDGER })));
    const up = all.filter((x) => x.up);
    const n = up.length;
    for (const x of up) await x.kill();
    assert.equal(n, 1, `round ${round}: ${n} servers held one ledger`);
  }
});

test("a server whose lock was taken away stops spending", async () => {
  const DM_LEDGER = path.join(dir(), "ledger.json");
  const a = await boot({ DM_LEDGER, DM_LEDGER_NEW: "yes", DM_MOCK_PRICE_USD: "0.1" });
  assert.equal(a.up, true, a.err);
  assert.equal(await a.ask(), 200);
  fs.rmSync(DM_LEDGER + ".lock", { force: true });
  const code = await a.ask();
  const h = await a.health();
  await a.kill();
  assert.equal(code, 402);
  assert.equal(h.ok, false);
});

test("a ledger file with any field missing or odd locks spending", () => {
  const good = { month, spent: 1, held: 0, calls: 1, refused: 0 };
  const file = path.join(dir(), "ledger.json");
  const locked = (d) => { fs.writeFileSync(file, JSON.stringify(d)); return new Ledger({ file }).locked !== ""; };
  assert.equal(locked(good), false);
  for (const k of Object.keys(good)) {
    const { [k]: _, ...rest } = good;
    assert.equal(locked(rest), true, `no "${k}"`);
    assert.equal(locked({ ...good, [k]: null }), true, `"${k}" is null`);
  }
  for (const k of ["spent", "held", "calls", "refused"]) assert.equal(locked({ ...good, [k]: -1 }), true, `"${k}" below zero`);
});
