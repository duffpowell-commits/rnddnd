// The month's count must survive what really happens to a server: a kill, a restart, a second copy
// started by mistake, a blank or lost path. Real processes, real files, the metered mock (pretend
// dollars), no network beyond this machine. Vig's review of 7d5ea58, finding 1.
import test, { afterEach, mock } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { createHash } from "node:crypto";
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";
import { Ledger } from "./lib/ledger.mjs";

const SERVER = path.join(path.dirname(fileURLToPath(import.meta.url)), "dm_server.mjs");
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
  // Lost, not new: the mark beside it says a ledger was here, so even the first-start setting waits.
  fs.rmSync(DM_LEDGER);
  const gone = await boot({ DM_LEDGER, DM_LEDGER_NEW: "yes" });
  if (gone.up) await gone.kill();
  assert.equal(gone.up, false, "a deleted ledger was started again from zero");
  assert.match(gone.err, /was here before/);
  // The free mock too: a ledger it made by itself would be a fresh zero for the next paid server.
  const free = await boot({ DM_LEDGER: path.join(dir(), "free.json"), DM_PROVIDER: "mock" });
  if (free.up) await free.kill();
  assert.equal(free.up, false, "the free mock made a ledger by itself");
});

test("a ledger made for free or pretend money is never read as another kind", async () => {
  for (const [first, then] of [["mock", "mock-metered"], ["mock-metered", "mock"]]) {
    const DM_LEDGER = path.join(dir(), "ledger.json");
    const a = await boot({ DM_LEDGER, DM_LEDGER_NEW: "yes", DM_PROVIDER: first });
    assert.equal(a.up, true, a.err);
    await a.kill();
    const b = await boot({ DM_LEDGER, DM_PROVIDER: then });
    assert.equal(b.up, true, b.err);
    const code = await b.ask();
    const h = await b.health();
    await b.kill();
    assert.equal(code, 402, `${then} spent on a ledger made by ${first}`);
    assert.equal(h.ok, false);
  }
});

test("an older copy of the ledger put back later locks spending, and so does a lost mark", async () => {
  for (const how of ["older copy", "no mark"]) {
    const DM_LEDGER = path.join(dir(), "ledger.json");
    const a = await boot({ DM_LEDGER, DM_LEDGER_NEW: "yes" });
    assert.equal(await a.ask(), 200);
    fs.copyFileSync(DM_LEDGER, DM_LEDGER + ".backup");
    assert.equal(await a.ask(), 200);
    await a.kill();
    if (how === "older copy") fs.copyFileSync(DM_LEDGER + ".backup", DM_LEDGER);
    else fs.rmSync(DM_LEDGER + ".mark", { force: true });
    const b = await boot({ DM_LEDGER });
    assert.equal(b.up, true, b.err);
    const code = await b.ask("other");
    const h = await b.health();
    await b.kill();
    assert.equal(code, 402, how);
    assert.equal(h.ok, false, how);
  }
});

test("a hard link is a second name for one ledger: neither name gets a second $5", async () => {
  const d = dir();
  const DM_LEDGER = path.join(d, "ledger.json");
  const twin = path.join(d, "twin.json");
  const a = await boot({ DM_LEDGER, DM_LEDGER_NEW: "yes" });
  assert.equal(a.up, true, a.err);
  fs.linkSync(DM_LEDGER, twin);
  const b = await boot({ DM_LEDGER: twin });
  if (b.up) await b.kill();
  assert.equal(b.up, false, "a second server started through the hard link");
  assert.match(b.err, /hard link/);
  assert.equal(await a.ask(), 200);                       // this write splits the two names
  const c = await boot({ DM_LEDGER: twin });
  const code = c.up ? await c.ask() : 402;
  if (c.up) await c.kill();
  assert.equal(code, 402, "the split-off twin is an old copy, not a fresh $5");
  await a.kill();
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

test("another ledger of the same kind can't stand in for this one, however many writes it has", async () => {
  // Vig's case (review of 1608e43): refused calls count as writes too, so a ledger with little spent can
  // have a higher number than the one it replaces.
  const DM_LEDGER = path.join(dir(), "ledger.json");
  const other = path.join(dir(), "other.json");
  const a = await boot({ DM_LEDGER, DM_LEDGER_NEW: "yes" });
  assert.deepEqual([await a.ask(), await a.ask()], [200, 200]);          // $5 spent: nothing left
  await a.kill();
  const o = await boot({ DM_LEDGER: other, DM_LEDGER_NEW: "yes", DM_CAP_USD: "0" });
  for (let i = 0; i < 12; i++) assert.equal(await o.ask(), 402);         // nothing spent, many writes
  await o.kill();
  assert.ok(JSON.parse(fs.readFileSync(other, "utf8")).seq > JSON.parse(fs.readFileSync(DM_LEDGER, "utf8")).seq);
  fs.copyFileSync(other, DM_LEDGER);
  const b = await boot({ DM_LEDGER });
  assert.equal(b.up, true, b.err);
  const code = await b.ask();
  const h = await b.health();
  await b.kill();
  assert.equal(code, 402, "a stranger's ledger gave a second $5");
  assert.equal(h.ok, false);
});

test("an edited balance locks, and a crash between the ledger and its mark does not", () => {
  const file = path.join(dir(), "ledger.json");
  const a = new Ledger({ file, create: true });
  a.settle(a.reserve(3_000_000), 3_000_000);
  const text = fs.readFileSync(file, "utf8");
  fs.writeFileSync(file, text.replace('"spent":3000000', '"spent":1000000'));
  assert.notEqual(new Ledger({ file }).locked, "", "a smaller balance typed in by hand");
  // A crash after the ledger was written and before its mark was: exactly one write ahead, naming the marked one.
  fs.writeFileSync(file, text);
  const mark = fs.readFileSync(file + ".mark", "utf8");
  const b = new Ledger({ file });
  assert.equal(b.locked, "");
  b.reserve(500_000);                                                    // one write: the hold
  const held = fs.readFileSync(file, "utf8");
  fs.writeFileSync(file + ".mark", mark);
  const c = new Ledger({ file });
  assert.equal(c.locked, "");
  assert.equal(c.spent, 3_500_000, "the hold is counted");
  // Crash again at the same spot, during the write that opening it just made: still only one ahead.
  const again = fs.readFileSync(file, "utf8");
  const d2 = path.join(dir(), "ledger.json");
  fs.writeFileSync(d2, held);
  fs.writeFileSync(d2 + ".mark", mark);
  const real = fs.renameSync;
  const seen = [];
  const spy = mock.method(fs, "renameSync", (from, to) => { real(from, to); seen.push([to.endsWith(".mark") ? "mark" : "ledger", JSON.parse(fs.readFileSync(to, "utf8")).seq]); });
  assert.equal(new Ledger({ file: d2 }).locked, "");
  spy.mock.restore();
  assert.deepEqual(seen.map((x) => x[0]), ["mark", "ledger", "mark"], "the mark catches up before the next count is written");
  assert.equal(fs.readFileSync(d2, "utf8"), again, "same count as the first time");
  // Two writes ahead of the mark can't come from a crash.
  c.reserve(100_000);
  c.reserve(100_000);
  fs.writeFileSync(file + ".mark", mark);
  assert.notEqual(new Ledger({ file }).locked, "");
});

test("opening a ledger that vanished a moment ago locks; making one never writes over anything", () => {
  const file = path.join(dir(), "ledger.json");
  const a = new Ledger({ file, create: true });
  a.settle(a.reserve(4_000_000), 4_000_000);
  // The server looked and saw the file; now it is gone (Vig's race, review of 1608e43).
  for (const gone of [[file], [file, file + ".mark"]]) {
    for (const f of gone) fs.rmSync(f, { force: true });
    const b = new Ledger({ file });
    assert.notEqual(b.locked, "", "opened from zero");
    assert.equal(b.reserve(1), null);
    assert.equal(fs.existsSync(file), false, "opening wrote a new ledger");
  }
  fs.writeFileSync(file, "somebody's count");
  assert.notEqual(new Ledger({ file, create: true }).locked, "");
  assert.equal(fs.readFileSync(file, "utf8"), "somebody's count");
  fs.rmSync(file);
  fs.writeFileSync(file + ".mark", "somebody's mark");
  assert.notEqual(new Ledger({ file, create: true }).locked, "");
  assert.equal(fs.existsSync(file), false);
});

test("a ledger file with any field missing or odd locks spending", () => {
  const file = path.join(dir(), "ledger.json");
  new Ledger({ file, create: true });
  const good = JSON.parse(fs.readFileSync(file, "utf8"));
  // Each try gets a mark that fits it, so what locks is the field and not the fingerprint.
  const locked = (d) => {
    const text = JSON.stringify(d);
    fs.writeFileSync(file, text);
    fs.writeFileSync(file + ".mark", JSON.stringify({ id: d.id, seq: d.seq, last: createHash("sha256").update(text).digest("hex") }));
    return new Ledger({ file }).locked !== "";
  };
  assert.equal(locked(good), false);
  for (const k of Object.keys(good)) {
    const { [k]: _, ...rest } = good;
    assert.equal(locked(rest), true, `no "${k}"`);
    assert.equal(locked({ ...good, [k]: null }), true, `"${k}" is null`);
  }
  for (const m of ["2026-00", "2026-13", "2026-1", "0000-00"]) assert.equal(locked({ ...good, month: m }), true, `month ${m}`);
  for (const k of ["seq", "spent", "held", "calls", "refused"]) assert.equal(locked({ ...good, [k]: -1 }), true, `"${k}" below zero`);
});
