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
// Run ONE server per ledger file. Two servers on two files would each allow the full cap.
// On Cloudflare (server/worker.mjs) the ledger lives in ONE Durable Object's storage instead of a
// file (`store`), and every call in the world goes through that one object.

import fs from "node:fs";
import path from "node:path";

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

export class Ledger {
  /**
   * @param {object} o
   * @param {string|null} o.file  where the count is kept; null = memory only (tests, mock runs)
   * @param {{read: () => (string|undefined), write: (text: string) => void}|null} [o.store]
   *        keeps the count somewhere other than a file (a Durable Object); wins over `file`
   * @param {number} o.capMicro   already clamped by capFor()
   * @param {string} [o.provider] who is being paid (DM_PROVIDER); left out = no promo, $5 at most
   * @param {() => Date} [o.now]
   */
  constructor({ file = null, store = null, capMicro = HARD_CAP_MICRO, provider = "", now = () => new Date() } = {}) {
    this.file = file;
    this.store = store;
    this.requestedMicro = Math.max(0, Math.floor(capMicro));      // held under ceilingAt(now, provider) on every read
    this.provider = String(provider ?? "");
    this.now = now;
    this.locked = "";
    this.month = monthKey(now());
    this.spent = 0;
    this.calls = 0;
    this.refused = 0;
    this.holds = new Map(); // ticket id -> micro
    this._next = 1;
    this._load();
  }

  _read() {
    if (this.store) return this.store.read();
    if (!this.file || !fs.existsSync(this.file)) return undefined;
    return fs.readFileSync(this.file, "utf8");
  }

  _load() {
    let text;
    try {
      text = this._read();
    } catch (e) {
      this.locked = "ledger store unreadable: " + e.message;
      return;
    }
    if (text === undefined || text === null) return;
    try {
      const d = JSON.parse(text);
      const ok = typeof d.month === "string" && /^\d{4}-\d{2}$/.test(d.month) &&
        Number.isSafeInteger(d.spent) && d.spent >= 0 &&
        Number.isSafeInteger(d.held ?? 0) && (d.held ?? 0) >= 0;
      if (!ok) throw new Error("ledger fields are not what this server writes");
      this.month = d.month;
      // Holds left open by a crash may have been billed: count them.
      this.spent = d.spent + (d.held ?? 0);
      this.calls = Number.isSafeInteger(d.calls) ? d.calls : 0;
      this.refused = Number.isSafeInteger(d.refused) ? d.refused : 0;
      if ((d.held ?? 0) > 0) this._save();
    } catch (e) {
      this.locked = "ledger unreadable: " + e.message;
    }
  }

  /** Today's cap: what was asked for, held under today's ceiling for this provider. */
  get capMicro() {
    return Math.min(this.requestedMicro, ceilingAt(this.now(), this.provider));
  }

  _held() {
    let h = 0;
    for (const v of this.holds.values()) h += v;
    return h;
  }

  _save() {
    if (!this.file && !this.store) return true;
    try {
      const text = JSON.stringify({ month: this.month, spent: this.spent, held: this._held(), calls: this.calls, refused: this.refused });
      if (this.store) {
        this.store.write(text);
        return true;
      }
      const tmp = this.file + ".tmp";
      fs.mkdirSync(path.dirname(this.file), { recursive: true });
      fs.writeFileSync(tmp, text);
      fs.renameSync(tmp, this.file);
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
