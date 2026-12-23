// The money guard. Counts every cent the robot DM costs in a month and says NO before the cap is
// crossed. All amounts are whole micro-dollars (1 USD = 1,000,000) so nothing drifts.
//
// The rule (Duff, Dec 20 2026): hard cap $5 a month. `HARD_CAP_MICRO` is that number in code.
// One exception, also his (Dec 21 2026, "Raise it until Dec 26", to use OpenAI promo credits that
// end then): until PROMO_UNTIL the ceiling is PROMO_CAP_MICRO ($70, under the $74 grant), and only
// while PROMO_PROVIDER ("openai") is the one narrating. Any other provider, or a ledger that was not
// told which one it is counting for, stays at $5. After that moment OpenAI drops back to $5 too, by
// itself, with no deploy, for every month after. The month's count is shared: money spent on OpenAI
// still counts against the $5 after a switch.
// A setting (DM_CAP_USD) can make the cap smaller than the ceiling. Nothing can make it bigger
// without changing this file.
//
// How a call is paid for:
//   1. reserve(worst case)  -> a ticket, or null when spent + held + worst case would pass the cap
//   2. the provider is called
//   3. settle(ticket, real cost)  -> the hold becomes real spend
// The hold is written to disk BEFORE the provider is called. If the server dies mid-call, the next
// start counts every open hold as spent (it may have been billed). The count can be too high. It is
// never too low.
// A ledger file that cannot be read or does not make sense locks the ledger: every reserve says no
// until a person looks at it. It never quietly restarts from zero.
// One server per ledger file, enforced: claimLedger() takes `<file>.lock` before the file is read, and
// a second server on the same file refuses to start. Two servers on two FILES would each allow the
// full cap: nothing here can see that, so give them one path.
// Every write names the one before it (`prev`, a fingerprint of the whole text), and `<file>.mark` keeps
// the fingerprint of the last one. So only the very ledger that was written last here opens again: an
// older copy, another ledger or an edited one locks. The mark keeps the sums too: a ledger one write
// ahead of it (a crash came between the two) opens only when its sums are one step on. (Putting BOTH old files back together can't be
// told from the truth.)
// Making a ledger and opening one are two different steps. Opening never starts from zero.
// Free, pretend and real money never share a file: each ledger remembers its `kind`.
// A missing file is not a fresh start. Only DM_LEDGER_NEW=yes makes a new ledger, and only where
// there is none (dm_server.mjs start).
// On Cloudflare (server/worker.mjs) the ledger lives in ONE Durable Object's storage instead of a
// file (`store`), and every call in the world goes through that one object.

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { createHash, randomUUID } from "node:crypto";

export const HARD_CAP_MICRO = 5_000_000;
export const PROMO_CAP_MICRO = 70_000_000;
export const PROMO_PROVIDER = "openai";                  // the credits are OpenAI's: nobody else gets the $70
export const PROMO_UNTIL = "2026-12-27T06:00:00.000Z";   // end of Dec 26 in Omaha (Central, UTC-6)

/** The highest the cap may be at `date` for `provider`: the promo ceiling for OpenAI until
 *  PROMO_UNTIL, the hard $5 for everyone else and ever after. */
export function ceilingAt(date, provider = "") {
  return provider === PROMO_PROVIDER && date.getTime() < Date.parse(PROMO_UNTIL) ? PROMO_CAP_MICRO : HARD_CAP_MICRO;
}

export function monthKey(date) {
  return date.toISOString().slice(0, 7); // UTC, "2026-12"
}

/** The cap in micro-dollars for a requested dollar amount: never above the promo ceiling, never
 *  below 0. The ledger also holds it under ceilingAt(now, provider), so without the promo it is $5 at most. */
export function capFor(requestedUsd) {
  if (requestedUsd === undefined || requestedUsd === null || requestedUsd === "") return HARD_CAP_MICRO;
  const n = Number(requestedUsd);
  if (!Number.isFinite(n) || n < 0) return 0; // a setting nobody can read means "spend nothing"
  return Math.min(PROMO_CAP_MICRO, Math.floor(n * 1_000_000));
}

/** What a provider's calls are made of. A ledger of one kind is never read as another. */
export function kindOf(providerName) {
  return { mock: "free", "mock-metered": "pretend" }[providerName] ?? "paid";
}

/** What a ledger's text boils down to: any change at all gives another one. */
function fingerprint(text) {
  return createHash("sha256").update(text).digest("hex");
}

/** One path per file, however it was written (relative, through a link). */
function realFile(file) {
  if (fs.existsSync(file)) return fs.realpathSync(file);
  const dir = path.dirname(path.resolve(file));
  fs.mkdirSync(dir, { recursive: true });
  return path.join(fs.realpathSync(dir), path.basename(file));
}

function alive(pid) {
  try {
    process.kill(pid, 0);
    return true;
  } catch (e) {
    return e.code !== "ESRCH";           // no permission to signal it = it exists
  }
}

/** Replace `to` with `text`, on the disk before this returns. A power cut leaves the old or the new
 *  file, never an empty one. */
function putFile(to, text) {
  const tmp = to + ".tmp";
  syncWrite(tmp, text);
  fs.renameSync(tmp, to);
  syncFolder(to);
}

/** Write a file and wait until it is on the disk. */
function syncWrite(file, text) {
  const fd = fs.openSync(file, "w");
  try {
    fs.writeSync(fd, text);
    fs.fsyncSync(fd);
  } finally {
    fs.closeSync(fd);
  }
}

/** Wait until the folder's own list of names is on the disk (a new or renamed file in it). */
function syncFolder(file) {
  const at = fs.openSync(path.dirname(file), "r");
  try { fs.fsyncSync(at); } finally { fs.closeSync(at); }
}

/**
 * Could this server have gone from the sums `a` to the sums `b` in ONE write? These are all the writes
 * there are: hold money for a call, refuse one, settle one, count open holds after a restart, start a
 * month. A new kind of write needs its own line here, or a crash right after it locks the ledger.
 */
function oneStep(a, b) {
  if (!["spent", "held", "calls", "refused"].every((k) => Number.isSafeInteger(a[k]) && a[k] >= 0) || typeof a.month !== "string") return false;
  const same = (...keys) => keys.every((k) => a[k] === b[k]);
  const hold = same("month", "spent", "calls", "refused") && b.held >= a.held;
  const refuse = same("month", "spent", "held", "calls") && b.refused === a.refused + 1;
  const settle = same("month", "refused") && b.calls === a.calls + 1 && b.held <= a.held && b.spent >= a.spent;
  const restart = same("month", "calls", "refused") && b.held === 0 && b.spent === a.spent + a.held;
  const newMonth = b.month > a.month && same("held") && b.spent === 0 && b.calls === 0 && b.refused === 0;
  return hold || refuse || settle || restart || newMonth;
}

/** Write `text` so that `to` either appears whole or not at all, and never replaces what is there. */
function linkNew(to, text) {
  const tmp = `${to}.${process.pid}.${randomUUID()}`;
  syncWrite(tmp, text);
  try {
    fs.linkSync(tmp, to);
    syncFolder(to);
    return true;
  } catch (e) {
    if (e.code === "EEXIST") return false;
    throw e;
  } finally {
    fs.rmSync(tmp, { force: true });
  }
}

/**
 * Take a ledger file for this process alone. Returns {file, mine(), release()}; throws a plain
 * sentence when another server has it. A lock left by a server that died on this machine is taken
 * over; anything unclear (another machine, a lock nobody can read) is refused, because guessing
 * wrong would let two servers each spend the cap.
 */
export function claimLedger(file) {
  const real = realFile(file);
  // A hard link is a second name for the same file that no path can show: its lock would be another one.
  if (fs.existsSync(real) && fs.statSync(real).nlink > 1) throw new Error(`The ledger ${real} has a second name (a hard link). Remove the other one: two servers could each spend the full cap.`);
  const lock = real + ".lock";
  const me = JSON.stringify({ pid: process.pid, host: os.hostname(), id: randomUUID() });
  const read = () => { try { return fs.readFileSync(lock, "utf8"); } catch { return null; } };
  const busy = (why) => new Error(`Another server is already using this ledger (${why}). One server per ledger: two would each spend the full cap. If you are sure none is running, delete ${lock} (and ${lock}.clearing if it is there).`);
  const dead = (text) => {
    let d;
    try { d = JSON.parse(text); } catch { throw busy("its lock cannot be read"); }
    if (d?.host !== os.hostname() || !Number.isSafeInteger(d?.pid)) throw busy(`on ${String(d?.host).slice(0, 40)}`);
    if (d.pid !== process.pid && alive(d.pid)) throw busy(`process ${d.pid}`);
    if (d.pid === process.pid && claimed.has(lock)) throw busy("this very process");
  };
  if (!linkNew(lock, me)) {
    const old = read();
    if (old !== null) dead(old);
    // The holder is gone. Only one server may clear its lock, and it looks again once it is alone:
    // another may have taken over in between, and its fresh lock must not be the one that is removed.
    const clearing = lock + ".clearing";
    if (!linkNew(clearing, me)) throw busy("another server is taking it over");
    try {
      const now = read();
      if (now !== null) {
        dead(now);
        fs.rmSync(lock);
      }
      if (!linkNew(lock, me)) throw busy("another server was faster");
    } finally {
      fs.rmSync(clearing, { force: true });
    }
  }
  claimed.add(lock);
  const mine = () => read() === me;
  return { file: real, mine, release: () => { if (mine()) fs.rmSync(lock, { force: true }); claimed.delete(lock); } };
}
const claimed = new Set();

export class Ledger {
  /**
   * @param {object} o
   * @param {string|null} o.file  where the count is kept; null = memory only (tests, mock runs)
   * @param {{read: () => (string|undefined), write: (text: string) => void}|null} [o.store]
   *        keeps the count somewhere other than a file (a Durable Object); wins over `file`
   * @param {number} o.capMicro   already clamped by capFor()
   * @param {string} [o.provider] who is being paid (DM_PROVIDER); left out = no promo, $5 at most
   * @param {boolean} [o.create]  make the file (refused if it or its mark exists); otherwise it must be there
   * @param {string} [o.kind]     free, pretend or paid (kindOf); a file of another kind locks
   * @param {() => Date} [o.now]
   * @param {() => boolean} [o.mine]  still the only server on this file? (claimLedger); asked before every write
   */
  constructor({ file = null, store = null, capMicro = HARD_CAP_MICRO, provider = "", create = false, kind = "", now = () => new Date(), mine = () => true } = {}) {
    this.file = file;
    this.store = store;
    this.requestedMicro = Math.max(0, Math.floor(capMicro));      // held under ceilingAt(now, provider) on every read
    this.provider = String(provider ?? "");
    this.now = now;
    this.mine = mine;
    this.kind = kind;
    this.id = randomUUID();             // this ledger's own name for life; the mark carries it too
    this.seq = 0;                       // counts every write
    this.prev = "";                     // fingerprint of the last text written
    this.locked = "";
    this.month = monthKey(now());
    this.spent = 0;
    this.calls = 0;
    this.refused = 0;
    this.holds = new Map(); // ticket id -> micro
    this._next = 1;
    if (create) this._create(); else this._load();
  }

  /** The first write. Never over anything: a ledger or a mark that is already here is somebody's count. */
  _create() {
    if (!this.file) return;
    if (!this.mine()) {
      this.locked = "another server took this ledger over";
      return;
    }
    // The disk itself refuses a name that is taken, whatever a look beforehand saw.
    this.seq = 1;
    const text = this._text();
    this.prev = fingerprint(text);
    try {
      fs.mkdirSync(path.dirname(this.file), { recursive: true });
      if (fs.existsSync(this.file + ".mark")) throw new Error("the mark of another ledger is already here");   // only to leave no half behind
      if (!linkNew(this.file, text)) throw new Error("a ledger is already here");
      // From here on nothing is taken back: by now the file at that name may be somebody else's. A half
      // that stays never opens (its mark is missing or another's), so a person has to look.
      if (!linkNew(this.file + ".mark", this._markText())) throw new Error(`the mark of another ledger came while this one was being made. Look at ${this.file} and its mark by hand`);
      if (fs.readFileSync(this.file, "utf8") !== text) throw new Error(`another ledger came while this one was being made. Look at ${this.file} and its mark by hand`);
    } catch (e) {
      this.locked = e.message;
    }
  }

  /** What the ledger file holds, and what its mark holds: the same sums, so a step after them can be checked. */
  _text() {
    return JSON.stringify({ id: this.id, kind: this.kind, seq: this.seq, prev: this.prev, ...this._sums() });
  }
  _markText() {
    return JSON.stringify({ id: this.id, seq: this.seq, last: this.prev, ...this._sums() });
  }
  _sums() {
    return { month: this.month, spent: this.spent, held: this._held(), calls: this.calls, refused: this.refused };
  }

  _read() {
    if (this.store) return this.store.read();
    if (!this.file) return undefined;
    return fs.readFileSync(this.file, "utf8");              // missing = locked, whoever looked before
  }

  _load() {
    let text;
    try {
      text = this._read();
    } catch (e) {
      this.locked = "ledger cannot be read: " + e.message;
      return;
    }
    if (text === undefined || text === null) return;
    try {
      const d = JSON.parse(text);
      const ok = typeof d.month === "string" && /^\d{4}-(0[1-9]|1[0-2])$/.test(d.month) &&
        [d.kind, d.id, d.prev].every((v) => typeof v === "string") && ["seq", "spent", "held", "calls", "refused"].every((k) => Number.isSafeInteger(d[k]) && d[k] >= 0);
      if (!ok) throw new Error("ledger fields are not what this server writes");
      if (d.kind !== this.kind) throw new Error(`it counts ${d.kind || "unnamed"} money, not ${this.kind || "unnamed"}`);
      if (!this.store) this._matches(text, d);
      this.id = d.id;
      this.seq = d.seq;
      this.prev = fingerprint(text);
      this.month = d.month;
      // Holds left open by a crash may have been billed: count them.
      this.spent = d.spent + d.held;
      this.calls = d.calls;
      this.refused = d.refused;
      if (d.held > 0) this._save();
    } catch (e) {
      this.locked = "ledger unreadable: " + e.message;
    }
  }

  /** Today's cap: what was asked for, held under today's ceiling for this provider. */
  get capMicro() {
    return Math.min(this.requestedMicro, ceilingAt(this.now(), this.provider));
  }

  /** Is `text` the very last thing written here? Or the one write after it, when a crash came between
   *  the ledger and its mark: then it must name the marked one as its `prev`, and its sums must be one
   *  step on from the marked sums (oneStep). Throws otherwise. */
  _matches(text, d) {
    const m = JSON.parse(fs.readFileSync(this.file + ".mark", "utf8"));
    const last = m.id === d.id && m.seq === d.seq && m.last === fingerprint(text);
    const next = m.id === d.id && m.seq + 1 === d.seq && m.last === d.prev && oneStep(m, d);
    if (!last && !next) throw new Error("it is not the ledger that was written here last");
    // Catch the mark up before anything else is written, so a second crash is still only one ahead.
    if (next) putFile(this.file + ".mark", JSON.stringify({ id: d.id, seq: d.seq, last: fingerprint(text), month: d.month, spent: d.spent, held: d.held, calls: d.calls, refused: d.refused }));
  }

  _held() {
    let h = 0;
    for (const v of this.holds.values()) h += v;
    return h;
  }

  _save() {
    if (!this.file && !this.store) return true;
    if (this.locked) return false;      // a locked ledger is a person's to look at: write nothing over it
    if (!this.mine()) {
      this.locked = "another server took this ledger over";
      return false;
    }
    try {
      this.seq += 1;
      const text = this._text();
      if (this.store) {
        this.store.write(text);
        this.prev = fingerprint(text);
        return true;
      }
      fs.mkdirSync(path.dirname(this.file), { recursive: true });
      // The count first, then its mark: a crash between the two leaves a ledger ONE ahead of its mark,
      // naming it, and that opens (_matches). Both are on the disk before the call they pay for.
      putFile(this.file, text);
      this.prev = fingerprint(text);
      putFile(this.file + ".mark", this._markText());
      return true;
    } catch (e) {
      this.locked = "ledger cannot be written: " + e.message;
      return false;
    }
  }

  _roll() {
    const m = monthKey(this.now());
    if (m > this.month) {
      // A new month starts at zero, but money still held from calls in flight carries over.
      this.month = m;
      this.spent = 0;
      this.calls = 0;
      this.refused = 0;
      this._save();
    }
  }

  /** Hold `worstMicro` for one call. Returns a ticket, or null: the call must not be made. */
  reserve(worstMicro) {
    if (this.locked) return null;
    this._roll();
    const worst = Math.ceil(worstMicro);
    if (!Number.isSafeInteger(worst) || worst < 0 || this.spent + this._held() + worst > this.capMicro) {
      this.refused += 1;
      this._save();
      return null;
    }
    const id = this._next++;
    this.holds.set(id, worst);
    if (!this._save()) {
      this.holds.delete(id); // could not write the hold down: do not make the call
      return null;
    }
    return { id, worst };
  }

  /** The call came back: its real cost replaces the hold. A cost nobody can read counts as the hold. */
  settle(ticket, actualMicro) {
    if (!ticket || !this.holds.has(ticket.id)) return;
    this.holds.delete(ticket.id);
    let cost = Math.ceil(Number(actualMicro));
    if (!Number.isSafeInteger(cost) || cost < 0) cost = ticket.worst;
    this.spent += cost;
    this.calls += 1;
    this._save();
  }

  status() {
    this._roll();
    const used = this.spent + this._held();
    return {
      month: this.month,
      cap_usd: this.capMicro / 1e6,
      spent_usd: this.spent / 1e6,
      held_usd: this._held() / 1e6,
      remaining_usd: Math.max(0, this.capMicro - used) / 1e6,
      calls: this.calls,
      refused: this.refused,
      locked: this.locked,
    };
  }
}
