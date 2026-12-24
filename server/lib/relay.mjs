// The table relay for remote play and host handoff (slice 2 scope lock, Duff, Dec 21 2026).
//
// One Room per open table. The HOST phone stays the one referee: rules and dice never run here.
// The room only passes messages between the host and the seats that dialed in from elsewhere,
// keeps the host's latest checkpoint, and settles who takes the table over when the host's phone
// goes silent. It never reads a seat's message beyond "is this a small JSON object".
//
// Sockets (all JSON text frames):
// No key, no proof and no name is ever in the URL: a URL is what servers and proxies write in their logs.
// A host and a claim say who they are in their FIRST message, within 10 s, and nothing happens until then:
//   host   ?as=host   first: {"t":"who","key":K}   ("wake":"1": somebody at that phone said to play on, see 4002)
//                              host -> room  {"to":rid,"m":{...}}   pass one table message to one seat
//                                             {"t":"save","data":"...","seats":[proof,..]} the table's
//                                                 checkpoint (opaque text) and a proof (sha256 of
//                                                 "role:seat key") for each seat in it that could host
//                                             {"t":"meta","open":bool,"phase":"lobby|..","heir":"H"}
//                                             {"t":"kick","rid":n}  hang up on one seat
//                                             {"t":"beat"}          "still here", every 3 s: a frozen phone keeps its
//                                                                   line open but stops saying this
//                                             {"t":"close"}         the session ended: forget everything
//                              room -> host  {"join":rid} {"from":rid,"m":{...}} {"leave":rid}
//   seat   ?as=seat             plain table messages both ways, exactly as on Wi-Fi (rnd_table.gd)
//                              room -> seat  also {"t":"host_away"} {"t":"host_moved","name":..}
//                                            {"t":"over"}: the session ended. The phone hangs up after
//                                            reading it (as with a claim's answer below)
//                                            {"t":"host_awake"}: the quiet host spoke again, nothing was lost
//                                            {"t":"host_back"}: say hello again (with your seat key), a
//                                            host (maybe a new one) is listening now
//   claim  ?as=claim  first: {"t":"who","heir":H,"seat":proof,"id":..,"score":..,"name":..}   a phone with
//                              the app asking to take over
//                              room -> claim {"t":"offer"}: you are next, still there?
//                              claim -> room {"t":"take"}, within 5 s. Until then the old host keeps its key
//                                            and nobody is told anything
//                              room -> claim {"t":"you_host","key","code","data"} | {"t":"host_here"}
//                                            | {"t":"not_yours"}: no seat in the checkpoint, or too late
//                                            | {"t":"host_moved","name"} | {"t":"no_save"}
//                              The answer is the claim's last word: the PHONE hangs up after reading it
//                              (a close right behind a message can lose the message on some clients).
//                              An answered claim that stays open is closed after 10 s.
//
// Close codes the phones act on: 4001 the session ended, 4002 the table is asleep (30 minutes with no
// play: seats stop knocking, and only its own host wakes it, with its key and wake=1), 4003 not the host (any more),
// 4004 no table has this code (sent on an opened socket: a phone can't read an HTTP 404 on a dial).
//
// Pure logic: no web plumbing, no timers. worker.mjs (Cloudflare) and dm_server.mjs (Node) wrap
// it; tests drive it with fake sockets and a fake clock.

export const LIMITS = Object.freeze({
  seats: 6,                       // remote seats per table (Duff's lock: at most 6)
  seatMsg: 8 * 1024,              // a seat's message: an action or a hello
  hostMsg: 512 * 1024,            // the host's message: a view or the checkpoint
  handoffMs: 20_000,              // Duff's lock: 20 s of host silence before another phone takes over
  quietMs: 8_000,                 // a host with an open line that says nothing (no heartbeat) this long counts as away
  claimWindowMs: 3_000,           // after the first claim, wait this long for the others, then pick
  offerMs: 5_000,                 // the picked phone has this long to say it can host; then the next one is asked
  knockMs: 10_000,                // a host's or a claim's line must say who it is within this
  knocks: 8,                      // lines that have not said so yet, at once
  answeredMs: 10_000,             // an answered claim the phone has not hung up on is closed after this
  idleMs: 30 * 60_000,            // nobody said anything for 30 min: the room closes
  saveKeepMs: 24 * 3_600_000,     // a checkpoint is deleted 24 h after the last one
  seatBurst: 40,                  // a seat may send this many messages at once,
  seatPerSec: 4,                  // then this many a second
});

export const ALPHABET = "abcdefghjkmnpqrstuvwxyz23456789";
const PROOF_RE = /^[0-9a-f]{64}$/;
export const CODE_RE = /^[abcdefghjkmnpqrstuvwxyz23456789]{6}$/;

/** A fresh word from ALPHABET. `rand(n)` returns n random bytes (Uint8Array). */
export function word(rand, len) {
  const b = rand(len);
  let s = "";
  for (let i = 0; i < len; i++) s += ALPHABET[b[i] % ALPHABET.length];
  return s;
}

function same(a, b) {
  a = String(a ?? "");
  b = String(b ?? "");
  if (a === "" || a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

/** The handoff pick, the same rule as scripts/rnd_election.gd: best score, ties to the lowest id. */
export function pickHeir(claims) {
  let best = null;
  for (const c of claims) {
    if (best === null || c.score > best.score || (c.score === best.score && c.id < best.id)) best = c;
  }
  return best;
}

function parseObj(text, max) {
  if (typeof text !== "string" || text.length > max) return null;
  try {
    const v = JSON.parse(text);
    return v !== null && typeof v === "object" && !Array.isArray(v) ? v : null;
  } catch {
    return null;
  }
}

/**
 * store: { get(k) -> string|undefined, put(k, string), delete(k) }, synchronous (a SQLite-backed
 * Durable Object's ctx.storage.kv, or a Map in Node/tests). send(sock, text), close(sock, code, why).
 */
export class Room {
  constructor({ store, now = () => Date.now(), rand, send, close, log = () => {}, limits = LIMITS }) {
    this.store = store;
    this.now = now;
    this.rand = rand;
    this.sendRaw = send;
    this.closeRaw = close;
    this.log = log;
    this.L = limits;
    this.socks = new Map();          // sock -> {kind, rid, hello, bucket, at, id, score, name}
    this.host = null;
    this.heardAt = 0;                // when the host last said anything (memory only: a heartbeat is no write)
    this.quiet = false;              // the host's line is open but it has said nothing for quietMs
    this.quietMs = Math.min(limits.quietMs, limits.handoffMs / 2);
    this.nextRid = 1;
    this.meta = null;                // {code, hostKey, heir, open, phase, lastAt, hostGoneAt, savedAt}
    const m = store.get("meta");
    if (m) {
      try { this.meta = JSON.parse(m); } catch { this.meta = null; }
    }
    if (this.meta && this.meta.hostGoneAt === null) this.meta.hostGoneAt = this.now();  // woke up with no host
  }

  _save() {
    if (this.meta) this.store.put("meta", JSON.stringify(this.meta));
  }

  /** Open a fresh room. False when this code already holds a live table. */
  init(code, hostKey) {
    if (this.meta && !this._expired()) return false;
    this._forget();
    const t = this.now();
    this.meta = { code, hostKey, heir: "", open: true, phase: "lobby", lastAt: t, hostGoneAt: t, savedAt: 0, asleep: false };
    this._save();
    return true;
  }

  live() {
    return this.meta !== null && !this._expired();
  }

  _expired() {
    const m = this.meta;
    if (!m) return true;
    const t = this.now();
    const idle = t - m.lastAt > this.L.idleMs;
    const saveGone = m.savedAt === 0 || t - m.savedAt > this.L.saveKeepMs;
    return idle && saveGone;
  }

  checkpoint() {
    return this.store.get("save") ?? "";
  }

  /** Does the checkpoint hold the seat this proof is for? */
  _hasSeat(proof) {
    let seats = [];
    try { seats = JSON.parse(this.store.get("seats") ?? "[]"); } catch { /* nobody */ }
    return seats.some((s) => same(s, proof));
  }

  seatCount() {
    let n = 0;
    for (const s of this.socks.values()) if (s.kind === "seat") n++;
    return n;
  }

  // ------------------------------------------------------------------ sockets

  /** A line opens. A seat is in at once; a host or a claim must first say who it is (see _fromKnock).
   *  Returns {ok:true} or {ok:false, code, why} (the caller hangs up). */
  dial(sock, as) {
    if (as !== "host" && as !== "claim") return this.attach(sock, { as });
    if (!this.live()) return { ok: false, code: 4004, why: "no such table" };
    this._closeSilent(this.now());                             // the alarm may come late: they hold no place at the door
    let n = 0;
    for (const i of this.socks.values()) if (i.kind === "knock") n++;
    if (n >= this.L.knocks) return { ok: false, code: 4000, why: "busy" };
    this.socks.set(sock, { kind: "knock", as, at: this.now() });
    return { ok: true };
  }

  /** Hang up on lines that did not say who they are in time. Returns when to look again, or Infinity. */
  _closeSilent(t) {
    let next = Infinity;
    for (const [s, i] of [...this.socks]) {
      if (i.kind !== "knock") continue;
      if (t - i.at >= this.L.knockMs) this._hangup(s, 4000, "said nothing");
      else next = Math.min(next, i.at + this.L.knockMs);
    }
    return next;
  }

  /** The first message of a host's or a claim's line: its key or its proof. Anything else is hung up on,
   *  and so is the right key after knockMs: the time is checked here too, because an alarm may come late. */
  _fromKnock(sock, info, text) {
    if (this.now() - info.at >= this.L.knockMs) {
      this._hangup(sock, 4000, "too late");
      return true;
    }
    const m = parseObj(text, this.L.seatMsg);
    if (m?.t !== "who") {
      this._hangup(sock, 4000, "say who you are first");
      return true;
    }
    this.socks.delete(sock);
    const res = this.attach(sock, { ...m, as: info.as });
    if (!res.ok) this._hangup(sock, res.code, res.why);
    return true;
  }

  /** A socket whose words are known. Returns {ok:true} or {ok:false, code, why} (the caller hangs up). */
  attach(sock, p) {
    if (!this.live()) return { ok: false, code: 4004, why: "no such table" };
    const t = this.now();
    const as = String(p.as ?? "");
    // Its host may still be sitting at its phone: no seat's knock revives it, no phone takes it over.
    if (this.meta.asleep && as !== "host") return { ok: false, code: 4002, why: "asleep" };
    if (as === "host") {
      if (!same(p.key, this.meta.hostKey)) return { ok: false, code: 4003, why: "not_host" };
      if (this.meta.asleep && p.wake !== "1") return { ok: false, code: 4002, why: "asleep" };   // a line that only redials
      if (this.host) this._hangup(this.host, 4005, "replaced");            // the same phone redialed
      this.host = sock;
      this.heardAt = t;
      this.quiet = false;
      this.socks.set(sock, { kind: "host", at: t });
      this.meta.hostGoneAt = null;
      this.meta.asleep = false;
      this.meta.lastAt = t;
      this._save();
      for (const [s, info] of this.socks) {                                  // seats that waited for a host
        if (info.kind !== "seat") continue;
        this._toHost({ join: info.rid });
        this._send(s, { t: "host_back" });                                   // each says hello again, key and all
      }
      for (const [s, info] of [...this.socks]) {
        if (info.kind === "claim" || info.kind === "offered") this._answer(s, { t: "host_here" });
      }
      return { ok: true };
    }
    if (as === "seat") {
      if (this.seatCount() >= this.L.seats) return { ok: false, code: 4009, why: "table full" };
      const rid = this.nextRid++;
      this.socks.set(sock, { kind: "seat", rid, bucket: { n: this.L.seatBurst, at: t }, at: t });
      this.meta.lastAt = t;
      this._save();
      if (this.host) this._toHost({ join: rid });
      if (!this._hostHere()) this._send(sock, { t: "host_away" });
      return { ok: true };
    }
    if (as === "claim") {
      if (this.meta.heir === "" || !same(p.heir, this.meta.heir)) return { ok: false, code: 4003, why: "bad_heir" };
      if (this._hostHere()) {
        this._answer(sock, { t: "host_here" });
        return { ok: true };
      }
      if (this.checkpoint() === "") {
        this._answer(sock, { t: "no_save" });
        return { ok: true };
      }
      if (!this._hasSeat(p.seat)) {                                          // before it is shown anything
        this._answer(sock, { t: "not_yours" });
        return { ok: true };
      }
      const score = Number.isFinite(Number(p.score)) ? Math.max(0, Math.min(10_000, Math.floor(Number(p.score)))) : 0;
      const id = String(p.id ?? "").replace(/[^0-9a-z]/gi, "").slice(0, 24) || "x";
      const name = String(p.name ?? "").replace(/[^\p{L}\p{N} '\-]/gu, "").slice(0, 14);
      this.socks.set(sock, { kind: "claim", at: t, id, score, name });
      this.meta.lastAt = t;                                                  // the table goes on: don't call it idle
      this._save();
      return { ok: true };
    }
    return { ok: false, code: 4000, why: "as=host|seat|claim" };
  }

  /** Returns true when the caller must tick() again to learn the next time worth waking up. */
  message(sock, text) {
    const info = this.socks.get(sock);
    if (!info || !this.meta) return false;
    if (info.kind === "knock") return this._fromKnock(sock, info, text);
    if (info.kind === "offered") return this._fromOffered(sock, info, text);
    if (info.kind !== "host") {
      this._fromSeat(info, text);
      return false;
    }
    const woke = this.quiet;
    this.heardAt = this.now();
    this.quiet = false;
    this._fromHost(text);
    if (woke && this.meta && this.host === sock) this._awake();
    // A word after the 30 quiet minutes proves the host is there: tick() may put the table to sleep now.
    return woke || this.meta === null || (this.heardAt > this.meta.lastAt + this.L.idleMs);
  }

  /** The quiet host spoke again before anyone took over: it keeps the table, nobody says hello again. */
  _awake() {
    this.meta.hostGoneAt = null;
    this._save();
    for (const [s, i] of [...this.socks]) {
      if (i.kind === "seat") this._send(s, { t: "host_awake" });
      else if (i.kind === "claim" || i.kind === "offered") this._answer(s, { t: "host_here" });
    }
  }

  _hostHere() {
    return this.host !== null && !this.quiet;
  }

  _fromHost(text) {
    const t = this.now();
    const m = parseObj(text, this.L.hostMsg);
    if (!m || m.t === "beat") return;                        // a heartbeat is not play: idle rooms still close
    this.meta.lastAt = t;
    if ("to" in m) {
      const target = this._seatByRid(Number(m.to));
      if (target && m.m && typeof m.m === "object") this._send(target, m.m);
      return;
    }
    switch (m.t) {
      case "save":
        if (typeof m.data === "string" && m.data.length > 0) {
          this.store.put("save", m.data);
          const seats = Array.isArray(m.seats) ? m.seats : [];
          this.store.put("seats", JSON.stringify(seats.filter((s) => typeof s === "string" && PROOF_RE.test(s)).slice(0, 16)));
          this.meta.savedAt = t;
        }
        break;
      case "meta":
        if (typeof m.open === "boolean") this.meta.open = m.open;
        if (typeof m.phase === "string") this.meta.phase = m.phase.slice(0, 12);
        if (typeof m.heir === "string") this.meta.heir = m.heir.slice(0, 64);
        break;
      case "kick": {
        const target = this._seatByRid(Number(m.rid));
        if (target) this._hangup(target, 4008, "closed");
        break;
      }
      case "close":
        this.log("room_closed", { code: this.meta.code });
        for (const [s, i] of [...this.socks]) {
          if (i.kind === "seat") this._answer(s, { t: "over" }, 4001);   // it still has to read the ending in front of this
          else this._hangup(s, 4001, "session ended");
        }
        this._forget();
        return;
    }
    this._save();
  }

  /** The phone that was asked says "take". Its time is checked here too: an alarm may come late. */
  _fromOffered(sock, info, text) {
    if (parseObj(text, this.L.seatMsg)?.t !== "take") return false;
    if (this.now() - info.askedAt >= this.L.offerMs) this._answer(sock, { t: "not_yours" });
    else this._handoff(sock, info);
    return true;
  }

  _fromSeat(info, text) {
    const t = this.now();
    if (info.kind !== "seat") return;                          // claim sockets say nothing after they dial
    const b = info.bucket;
    b.n = Math.min(this.L.seatBurst, b.n + ((t - b.at) / 1000) * this.L.seatPerSec);
    b.at = t;
    if (b.n < 1) return;                                     // too fast: dropped (the client resends)
    b.n -= 1;
    const m = parseObj(text, this.L.seatMsg);
    if (!m) return;
    this.meta.lastAt = t;
    if (this.host) this._toHost({ from: info.rid, m });
  }

  detach(sock) {
    const info = this.socks.get(sock);
    if (!info) return;
    this.socks.delete(sock);
    if (!this.meta) return;
    if (info.kind === "host" && this.host === sock) {
      this._hostGone(this.now());
      this.host = null;
      this.quiet = false;
    } else if (info.kind === "seat" && this.host) {
      this._toHost({ leave: info.rid });
    }
  }

  /** The host stopped answering at `since` (its line closed, or it froze): tell the seats, once. */
  _hostGone(since) {
    if (this.quiet) return;                                    // already told; the 20 s run from the first silence
    this.meta.hostGoneAt = since;
    this._save();
    for (const [s, i] of this.socks) if (i.kind === "seat") this._send(s, { t: "host_away" });
  }

  /** Hang up on phones that had their last word and stayed. Returns when to look again, or null. */
  _closeAnswered(t) {
    let next = null;
    for (const [s, i] of [...this.socks]) {
      if (i.kind !== "answered") continue;
      if (t - i.at >= this.L.answeredMs) this._hangup(s, i.code, "answered");
      else next = Math.min(next ?? Infinity, i.at + this.L.answeredMs);
    }
    return next;
  }

  /** Call when the clock moves. Returns the next time (ms) worth calling again, or null. */
  tick() {
    const t = this.now();
    if (!this.meta) return this._closeAnswered(t);             // forgotten: only seats still reading the ending
    if (this._expired()) {
      for (const s of [...this.socks.keys()]) this._hangup(s, 4001, "table closed");
      this._forget();
      return null;
    }
    const answeredNext = this._closeAnswered(t) ?? Infinity;
    const knockNext = this._closeSilent(t);
    let inside = 0;                                            // lines that said who they are: only those can be idle
    for (const i of this.socks.values()) if (i.kind !== "knock") inside++;
    if (this._hostHere() && t - this.heardAt >= this.quietMs) {
      this._hostGone(this.heardAt);
      this.quiet = true;
    }
    const idleAt = this.meta.lastAt + this.L.idleMs;
    let idleNext = inside > 0 ? idleAt + 1 : Infinity;
    if (t > idleAt && inside > 0) {
      const replaceBy = this.meta.hostGoneAt === null ? 0 : this.meta.hostGoneAt + 2 * this.L.handoffMs;
      if (this._hostHere() && this.heardAt <= idleAt) {
        idleNext = Infinity;       // is it there, or did it freeze? Its next word or its silence tells, within quietMs
      } else if (!this._hostHere() && t < replaceBy) {
        idleNext = replaceBy;      // it only just went: other phones get their chance to take the table over first
      } else {
        // A host that is still there keeps its table, asleep until it says to play on. A host long
        // gone can still be replaced, by an app phone whose player joins again.
        this.meta.asleep = this._hostHere();
        this._save();
        for (const [s, i] of [...this.socks]) if (i.kind !== "knock") this._hangup(s, 4002, "asleep");   // a knock may be its host, waking it
        idleNext = Infinity;
      }
    }
    const claims = [];
    let first = Infinity;
    let asked = Infinity;                                      // when the phone being asked must have answered
    for (const [s, i] of [...this.socks]) {
      if (i.kind === "offered") {
        if (t - i.askedAt >= this.L.offerMs) this._answer(s, { t: "not_yours" });
        else asked = i.askedAt + this.L.offerMs;
      } else if (i.kind === "claim") {
        claims.push({ sock: s, ...i });
        first = Math.min(first, i.at);
      }
    }
    let next = Math.max(idleAt, this.meta.savedAt ? this.meta.savedAt + this.L.saveKeepMs : 0) + 1;
    next = Math.min(next, idleNext, answeredNext, asked, knockNext);
    if (this._hostHere()) next = Math.min(next, this.heardAt + this.quietMs);
    if (claims.length > 0 && asked === Infinity && !this._hostHere() && this.meta.hostGoneAt !== null) {
      const due = Math.max(this.meta.hostGoneAt + this.L.handoffMs, first + this.L.claimWindowMs);
      if (t >= due) {
        this._offer(claims);
        next = Math.min(next, t + this.L.offerMs);
      } else {
        next = Math.min(next, due);
      }
    }
    return next;
  }

  /** Ask the strongest phone if it is still there. Nothing changes hands, or is shown, until it says yes. */
  _offer(claims) {
    const win = pickHeir(claims);
    this.socks.set(win.sock, { ...this.socks.get(win.sock), kind: "offered", askedAt: this.now() });
    this._send(win.sock, { t: "offer" });
  }

  _handoff(sock, win) {
    const key = word(this.rand, 24);
    if (this.host) this._hangup(this.host, 4003, "not_host");  // frozen with its line open: it wakes up as a seat
    this.meta.hostKey = key;
    this.meta.hostGoneAt = this.now();                       // the clock restarts for the new host
    this._save();
    this.log("handoff", { code: this.meta.code, to: win.id });
    this._answer(sock, { t: "you_host", key, code: this.meta.code, data: this.checkpoint() });
    for (const [s, i] of [...this.socks]) {
      if (i.kind === "claim") this._answer(s, { t: "host_moved", name: win.name });
      else if (i.kind === "seat") this._send(s, { t: "host_moved", name: win.name });
    }
  }

  _seatByRid(rid) {
    for (const [s, i] of this.socks) if (i.kind === "seat" && i.rid === rid) return s;
    return null;
  }

  _toHost(obj) {
    if (this.host) this._send(this.host, obj);
  }

  _send(sock, obj) {
    try { this.sendRaw(sock, JSON.stringify(obj)); } catch { /* a socket that just died */ }
  }

  /** A phone's last word: a claim's one answer, or "over" to a seat. The phone hangs up after reading it; tick() closes it after 10 s if not. */
  _answer(sock, obj, code = 4000) {
    this._send(sock, obj);
    this.socks.set(sock, { kind: "answered", at: this.now(), code });
  }

  _hangup(sock, code, why) {
    this.socks.delete(sock);
    if (this.host === sock) {
      this.host = null;
      this.quiet = false;
      if (this.meta) this.meta.hostGoneAt = this.now();
    }
    try { this.closeRaw(sock, code, why); } catch { /* already gone */ }
  }

  _forget() {
    this.store.delete("meta");
    this.store.delete("save");
    this.store.delete("seats");
    this.meta = null;
    this.host = null;
  }
}

/** One counter for "how many tables opened today" (the abuse cap). store as above. */
export class TableCounter {
  constructor({ store, now = () => Date.now(), perDay = 50 }) {
    this.store = store;
    this.now = now;
    this.perDay = perDay;
  }
  take() {
    const day = new Date(this.now()).toISOString().slice(0, 10);
    let d = { day, n: 0 };
    try {
      const raw = this.store.get("count");
      if (raw) d = JSON.parse(raw);
    } catch { /* start over */ }
    if (d.day !== day) d = { day, n: 0 };
    if (d.n >= this.perDay) return false;
    d.n += 1;
    this.store.put("count", JSON.stringify(d));
    return true;
  }
}

/** Read ?as=host|seat|claim off a URL. Nothing else is read from there: secrets come in the first message. */
export function dialAs(url) {
  return new URL(url, "http://x").searchParams.get("as") ?? "";
}

/** /v1/table/<code> -> code, or "" */
export function codeFromPath(pathname) {
  const m = /^\/v1\/table\/([a-z0-9]+)\/?$/.exec(pathname);
  return m && CODE_RE.test(m[1]) ? m[1] : "";
}
