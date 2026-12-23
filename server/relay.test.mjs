// Run: node --test server/relay.test.mjs
// The table relay (lib/relay.mjs): remote seats, the host's checkpoint, host handoff. Fake sockets
// and a fake clock for the rules; one real WebSocket run through the Node copy at the end.
import test from "node:test";
import assert from "node:assert/strict";
import http from "node:http";
import { EventEmitter } from "node:events";
import { createHash } from "node:crypto";
import { Room, TableCounter, LIMITS, pickHeir, word, codeFromPath, dialAs } from "./lib/relay.mjs";
import { createApp, createRelay } from "./dm_server.mjs";
import { mockProvider } from "./lib/providers.mjs";
import { Ledger } from "./lib/ledger.mjs";

let seq = 0;
const rand = (n) => Uint8Array.from({ length: n }, () => (seq = (seq * 1103515245 + 12345) & 0x7fffffff) & 0xff);

function memStore() {
  const m = new Map();
  return { m, get: (k) => m.get(k), put: (k, v) => m.set(k, v), delete: (k) => m.delete(k) };
}

function rig(limits = LIMITS) {
  let t = 1_000_000;
  const store = memStore();
  const room = new Room({
    store, rand, limits, now: () => t,
    send: (s, text) => s.got.push(JSON.parse(text)),
    close: (s, code, why) => { s.closed = { code, why }; },
  });
  const sock = (name) => ({ name, got: [], closed: null });
  room.init("abcdef", "hostkey");
  return { room, store, sock, at: (ms) => { t += ms; }, now: () => t };
}

function host(r) {
  const h = r.sock("host");
  assert.equal(r.room.attach(h, { as: "host", key: "hostkey" }).ok, true);
  return h;
}

test("a seat reaches the host and the host reaches only that seat", () => {
  const r = rig();
  const h = host(r);
  const a = r.sock("a"), b = r.sock("b");
  r.room.attach(a, { as: "seat" });
  r.room.attach(b, { as: "seat" });
  assert.deepEqual(h.got.slice(0, 2), [{ join: 1 }, { join: 2 }]);
  r.room.message(a, JSON.stringify({ t: "hello", name: "Sam", role: "player", token: "" }));
  assert.deepEqual(h.got.at(-1), { from: 1, m: { t: "hello", name: "Sam", role: "player", token: "" } });
  r.room.message(h, JSON.stringify({ to: 1, m: { t: "view", v: { secret: "ring" } } }));
  assert.deepEqual(a.got.at(-1), { t: "view", v: { secret: "ring" } });
  assert.equal(b.got.length, 0, "the other seat hears nothing of seat 1's view");
});

test("the wrong host key cannot be the host", () => {
  const r = rig();
  const fake = r.sock("fake");
  const res = r.room.attach(fake, { as: "host", key: "guess" });
  assert.equal(res.ok, false);
  assert.equal(res.code, 4003);
});

test("at most 6 remote seats per table", () => {
  const r = rig();
  host(r);
  for (let i = 0; i < 6; i++) assert.equal(r.room.attach(r.sock("s" + i), { as: "seat" }).ok, true);
  const res = r.room.attach(r.sock("seventh"), { as: "seat" });
  assert.equal(res.ok, false);
  assert.equal(res.code, 4009);
});

test("a seat's message over the size limit is dropped, a host's view can be big", () => {
  const r = rig();
  const h = host(r);
  const a = r.sock("a");
  r.room.attach(a, { as: "seat" });
  const n = h.got.length;
  r.room.message(a, JSON.stringify({ t: "act", pad: "x".repeat(LIMITS.seatMsg) }));
  assert.equal(h.got.length, n, "oversized seat message never reaches the host");
  r.room.message(h, JSON.stringify({ to: 1, m: { t: "view", pad: "y".repeat(100_000) } }));
  assert.equal(a.got.at(-1).pad.length, 100_000);
});

test("a seat that floods is slowed down", () => {
  const r = rig();
  const h = host(r);
  const a = r.sock("a");
  r.room.attach(a, { as: "seat" });
  const n = h.got.length;
  for (let i = 0; i < LIMITS.seatBurst + 20; i++) r.room.message(a, JSON.stringify({ t: "act", i }));
  assert.equal(h.got.length - n, LIMITS.seatBurst);
});

test("when a host comes (back), each waiting seat is asked to say hello again", () => {
  const r = rig();
  const a = r.sock("a");
  r.room.attach(a, { as: "seat" });
  assert.deepEqual(a.got[0], { t: "host_away" });
  r.room.message(a, JSON.stringify({ t: "hello", role: "player", token: "" }));
  const h = host(r);
  assert.deepEqual(h.got, [{ join: 1 }], "an old hello (maybe from before the seat had a key) is never replayed");
  assert.deepEqual(a.got.at(-1), { t: "host_back" });
});

test("the host can hang up on one seat; the session's end closes everything and forgets the save", () => {
  const r = rig();
  const h = host(r);
  const a = r.sock("a"), b = r.sock("b");
  r.room.attach(a, { as: "seat" });
  r.room.attach(b, { as: "seat" });
  r.room.message(h, JSON.stringify({ t: "kick", rid: 1 }));
  assert.equal(a.closed.code, 4008);
  assert.equal(b.closed, null);
  r.room.message(h, JSON.stringify({ t: "save", data: "{\"state\":1}" }));
  assert.equal(r.room.checkpoint(), "{\"state\":1}");
  r.room.message(h, JSON.stringify({ t: "close" }));
  // The close comes later: right behind the last view it could swallow it, and the phone would never
  // see the ending (Godot drops what it hasn't read when the line closes). The phone hangs up itself.
  assert.deepEqual(b.got.at(-1), { t: "over" });
  assert.equal(b.closed, null);
  assert.equal(r.room.live(), false);
  assert.equal(r.store.m.has("save"), false, "the checkpoint (whispers, DM notes) is deleted when the session ends");
  r.room.message(b, JSON.stringify({ t: "act" }));
  const due = r.room.tick();
  assert.ok(due !== null && due <= r.now() + LIMITS.answeredMs, "Cloudflare is told when to come back for the seats that stay");
  r.at(due - r.now());
  assert.equal(r.room.tick(), null);
  assert.equal(b.closed?.code, 4001);
});

test("idle rooms close after 30 minutes; the checkpoint is deleted 24 hours after the last one", () => {
  const r = rig();
  const h = host(r);
  r.room.message(h, JSON.stringify({ t: "save", data: "x" }));
  r.at(LIMITS.idleMs + 1000);
  r.room.tick();
  assert.equal(h.closed?.code, 4002, "idle: everyone is hung up, and told the table is asleep, not over");
  assert.equal(r.room.checkpoint(), "x", "the save is kept for a while");
  r.at(LIMITS.saveKeepMs);
  r.room.tick();
  assert.equal(r.room.live(), false);
  assert.equal(r.store.m.has("save"), false);
});

/** What a phone shows instead of its seat key, as scripts/rnd_table.gd seat_proof makes it. */
const proof = (token, role = "player") => createHash("sha256").update(`${role}:${token}`).digest("hex");
const PHONES = ["aaa", "bbb", "yyy", "zzz"];                     // the test phones; each one's seat key is its id

function claim(r, id, score, name = id, heir = "heir1") {
  const c = r.sock("claim-" + id);
  const res = r.room.attach(c, { as: "claim", heir, id, score: String(score), name, seat: proof(id) });
  return { c, res };
}

/** The phone the room picked says it is still there, as rnd_net.gd does. Returns the room's answer. */
function take(r, c) {
  assert.deepEqual(c.got, [{ t: "offer" }], "the room asks first, and shows nothing of the table");
  const data = r.room.checkpoint();
  assert.equal(r.room.message(c, JSON.stringify({ t: "take" })), true);
  assert.equal(c.got.at(-1).data, data);
  return c.got.at(-1);
}

function handoffRig() {
  const r = rig();
  const h = host(r);
  r.room.message(h, JSON.stringify({ t: "meta", heir: "heir1", phase: "explore", open: true }));
  r.room.message(h, JSON.stringify({ t: "save", data: "{\"session\":\"abcdef\"}", seats: PHONES.map((id) => proof(id)) }));
  return { r, h };
}

test("a claim while the host is still there is told to stay a seat, and the phone hangs up", () => {
  const { r } = handoffRig();
  const { c, res } = claim(r, "bbb", 9);
  assert.equal(res.ok, true);
  assert.deepEqual(c.got, [{ t: "host_here" }]);
  assert.equal(c.closed, null, "the room does not hang up right behind its answer (the answer could be lost)");
  r.at(LIMITS.answeredMs);
  r.room.tick();
  assert.equal(c.closed?.code, 4000, "an answered claim nobody hung up on is closed after 10 s");
});

test("a claim with the wrong heir key is refused", () => {
  const { r, h } = handoffRig();
  r.room.detach(h);
  const { res } = claim(r, "bbb", 9, "Bo", "guess");
  assert.equal(res.ok, false);
  assert.equal(res.code, 4003);
});

test("nobody takes over before the host has been silent for 20 seconds", () => {
  const { r, h } = handoffRig();
  r.room.detach(h);
  const { c } = claim(r, "bbb", 9);
  r.at(LIMITS.handoffMs - 1000);
  r.room.tick();
  assert.equal(c.got.length, 0);
  r.at(2000);
  r.room.tick();
  assert.equal(take(r, c).t, "you_host");
});

test("the strongest phone wins the takeover, only one wins, and the old host key stops working", () => {
  const { r, h } = handoffRig();
  const seat = r.sock("remote");
  r.room.attach(seat, { as: "seat" });
  r.room.detach(h);
  const weak = claim(r, "aaa", 3, "Al");
  const strong = claim(r, "zzz", 12, "Sam");
  const tie = claim(r, "yyy", 12, "Yo");
  r.at(LIMITS.handoffMs + LIMITS.claimWindowMs);
  r.room.tick();
  const wins = [weak, strong, tie].filter((x) => x.c.got[0]?.t === "offer");
  assert.equal(wins.length, 1);
  assert.equal(wins[0], tie, "a tie goes to the lowest id, as in rnd_election.gd");
  assert.equal(weak.c.got.length, 0, "the others wait until that phone has said yes");
  const won = take(r, tie.c);
  assert.equal(won.t, "you_host");
  assert.deepEqual(weak.c.got[0], { t: "host_moved", name: "Yo" });
  assert.deepEqual(seat.got.at(-1), { t: "host_moved", name: "Yo" });
  const old = r.sock("old");
  assert.equal(r.room.attach(old, { as: "host", key: "hostkey" }).ok, false, "the old host phone comes back as a seat, not the host");
  const nh = r.sock("newhost");
  assert.equal(r.room.attach(nh, { as: "host", key: won.key }).ok, true);
  assert.deepEqual(nh.got[0], { join: 1 }, "the remote seat is handed to the new host");
  assert.deepEqual(seat.got.at(-1), { t: "host_back" }, "and asked to say hello to it with its own key");
});

test("a late claim waits for the others before the pick", () => {
  const { r, h } = handoffRig();
  r.room.detach(h);
  r.at(LIMITS.handoffMs + 5000);
  const first = claim(r, "aaa", 3);
  r.room.tick();
  assert.equal(first.c.got.length, 0, "still waiting for other phones");
  const second = claim(r, "bbb", 9);
  r.at(LIMITS.claimWindowMs);
  r.room.tick();
  assert.equal(take(r, second.c).t, "you_host");
});

test("a frozen host phone (line still open, nothing said) loses the table after the same 20 seconds", () => {
  const { r, h } = handoffRig();
  const seat = r.sock("remote");
  r.room.attach(seat, { as: "seat" });
  r.at(LIMITS.quietMs);
  r.room.tick();                                            // no detach: the socket never closed
  assert.deepEqual(seat.got.at(-1), { t: "host_away" }, "the seats hear the host went quiet, so app phones can ask");
  const { c } = claim(r, "bbb", 9, "Bo");
  assert.equal(c.got.length, 0, "a quiet host is not a host who is here");
  r.at(LIMITS.handoffMs - LIMITS.quietMs - 1);
  r.room.tick();
  assert.equal(c.got.length, 0, "not before 20 s of silence");
  r.at(1);
  r.room.tick();
  assert.equal(h.closed, null, "nothing is taken from the old host before the new one says yes");
  const won = take(r, c);
  assert.equal(won.t, "you_host");
  assert.equal(h.closed?.code, 4003, "the frozen phone is hung up as no longer the host");
  assert.deepEqual(seat.got.at(-1), { t: "host_moved", name: "Bo" });
  r.room.message(h, JSON.stringify({ t: "save", data: "STALE" }));
  assert.equal(r.room.checkpoint(), "{\"session\":\"abcdef\"}", "whatever it says when it wakes up is too late");
  assert.equal(r.room.attach(r.sock("old"), { as: "host", key: "hostkey" }).ok, false);
  const nh = r.sock("newhost");
  assert.equal(r.room.attach(nh, { as: "host", key: won.key }).ok, true);
  assert.deepEqual(nh.got[0], { join: 1 });
});

test("a host with nothing to say keeps its table by its heartbeat, which writes nothing and is not activity", () => {
  const { r, h } = handoffRig();
  const seat = r.sock("remote");
  r.room.attach(seat, { as: "seat" });
  let writes = 0;
  const put = r.store.put;
  r.store.put = (k, v) => { writes++; put(k, v); };
  for (let i = 0; i < 20; i++) {
    r.at(3000);
    r.room.message(h, JSON.stringify({ t: "beat" }));
    r.room.tick();
  }
  assert.equal(seat.got.length, 0, "nobody is told the host is away");
  assert.deepEqual(claim(r, "bbb", 9).c.got, [{ t: "host_here" }]);
  assert.equal(writes, 0, "a heartbeat costs no storage write");
  while (r.now() < 1_000_000 + LIMITS.idleMs + 5000) {
    r.at(3000);
    r.room.message(h, JSON.stringify({ t: "beat" }));
    r.room.tick();
  }
  assert.equal(h.closed?.code, 4002, "a forgotten table still closes after 30 minutes with no play");
});

test("a host that was only quiet for a moment keeps the table", () => {
  const { r, h } = handoffRig();
  const seat = r.sock("remote");
  r.room.attach(seat, { as: "seat" });
  r.at(LIMITS.handoffMs - 2000);
  r.room.tick();
  const { c } = claim(r, "bbb", 9);
  r.room.message(seat, JSON.stringify({ t: "act", a: { t: "listen", id: "x-1" } }));
  assert.equal(h.got.at(-1).m.a.id, "x-1", "what a seat says meanwhile waits in the host's line, so nothing is asked twice");
  r.room.message(h, JSON.stringify({ t: "beat" }));
  assert.deepEqual(seat.got.at(-1), { t: "host_awake" });
  assert.deepEqual(c.got, [{ t: "host_here" }]);
  assert.equal(h.closed, null);
  r.at(4000);
  r.room.tick();
  assert.equal(seat.got.filter((m) => m.t === "host_moved").length, 0);
});

test("the room's own alarm clock notices a frozen host, also a second time (Cloudflare ticks only when told)", () => {
  const { r, h } = handoffRig();
  const seat = r.sock("remote");
  let due = r.room.tick();
  const run = (ms) => {                                       // the alarm fires only at the time tick() asked for
    const end = r.now() + ms;
    let fired = 0;
    while (due !== null && due <= end) {
      r.at(Math.max(0, due - r.now()));
      due = r.room.tick();
      assert.ok(++fired < 100, "the alarm never asks for a time already past, over and over");
    }
    r.at(end - r.now());
  };
  const say = (obj) => { if (r.room.message(h, JSON.stringify(obj))) due = r.room.tick(); };   // as worker.mjs does
  r.room.attach(seat, { as: "seat" });
  due = r.room.tick();
  run(LIMITS.quietMs + 100);
  assert.deepEqual(seat.got.map((m) => m.t), ["host_away"]);
  say({ t: "beat" });
  assert.deepEqual(seat.got.map((m) => m.t), ["host_away", "host_awake"]);
  for (let i = 0; i < 5; i++) { run(3000); say({ t: "beat" }); }
  run(LIMITS.quietMs + 100);
  assert.deepEqual(seat.got.map((m) => m.t), ["host_away", "host_awake", "host_away"]);
  const { c } = claim(r, "bbb", 9);
  due = r.room.tick();
  run(LIMITS.handoffMs - LIMITS.quietMs);
  assert.equal(take(r, c).t, "you_host");
});

test("a table that fell asleep stays asleep until its own host wakes it: no seat revives it, no phone takes it", () => {
  const { r, h } = handoffRig();
  const app = r.sock("app");
  r.room.attach(app, { as: "seat" });
  r.at(LIMITS.idleMs + 1000);
  r.room.message(h, JSON.stringify({ t: "beat" }));             // the host phone is on, its table just isn't played
  r.room.tick();
  assert.equal(h.closed?.code, 4002);
  assert.equal(app.closed?.code, 4002);
  r.room.detach(h);
  r.room.detach(app);
  const sleptAt = r.room.meta.lastAt;
  for (let i = 0; i < 40; i++) {                                 // a phone that keeps knocking for a minute
    r.at(1500);
    const again = r.room.attach(r.sock("again" + i), { as: "seat" });
    assert.deepEqual([again.ok, again.code], [false, 4002]);
    r.room.tick();
  }
  assert.equal(r.room.meta.lastAt, sleptAt, "knocking is not play");
  const { c, res } = claim(r, "bbb", 9);
  assert.deepEqual([res.ok, res.code], [false, 4002], "the host is still there, on its own phone: nobody takes the table");
  r.at(LIMITS.handoffMs + LIMITS.claimWindowMs);
  r.room.tick();
  assert.equal(c.got.length, 0);
  const woken = new Room({ store: r.store, rand, now: r.now, send: (s, t) => s.got.push(JSON.parse(t)), close: () => {} });
  assert.equal(woken.attach(r.sock("x"), { as: "seat" }).code, 4002, "a server restart doesn't wake it either");
  // A host phone that only reconnects (its line dropped, or its app was opened again) wakes nothing.
  const redial = r.room.attach(r.sock("redial"), { as: "host", key: "hostkey" });
  assert.deepEqual([redial.ok, redial.code], [false, 4002]);
  assert.equal(r.room.meta.lastAt, sleptAt);
  assert.equal(r.room.attach(r.sock("fake"), { as: "host", key: "guess", wake: "1" }).code, 4003, "a stranger can't wake it");
  const awake = r.sock("awake");
  assert.equal(r.room.attach(awake, { as: "host", key: "hostkey", wake: "1" }).ok, true, "the host said to play on");
  assert.equal(awake.closed, null);
  const back = r.sock("back");
  assert.equal(r.room.attach(back, { as: "seat" }).ok, true);
  assert.deepEqual(claim(r, "bbb", 9).c.got, [{ t: "host_here" }]);
});

test("a host that froze just before the 30 minutes were up is replaced, not waited for", () => {
  for (const before of [100, 3000, LIMITS.quietMs - 100, LIMITS.quietMs + 100]) {
    const { r, h } = handoffRig();
    const app = r.sock("app");
    r.room.attach(app, { as: "seat" });
    let due = r.room.tick();
    const run = (until) => {                                     // Cloudflare's clock: only when tick() asked for it
      for (let fired = 0; due !== null && due <= until; fired++) {
        assert.ok(fired < 5000, "the alarm never asks for a time already past, over and over");
        r.at(Math.max(0, due - r.now()));
        due = r.room.tick();
      }
      r.at(until - r.now());
    };
    const idleAt = r.room.meta.lastAt + LIMITS.idleMs;
    while (r.now() + 3000 < idleAt - before) {                   // the host beats, nobody plays
      run(r.now() + 3000);
      if (r.room.message(h, JSON.stringify({ t: "beat" }))) due = r.room.tick();
    }
    const spoke = r.now();
    run(spoke + LIMITS.quietMs);                                 // and then it says nothing more
    assert.equal(app.got.at(-1)?.t, "host_away", `froze ${idleAt - spoke} ms before: the seats are told it is away`);
    assert.equal(app.closed, null, "and they are not sent off as if the table slept");
    run(spoke + 2 * LIMITS.quietMs);                             // an app phone asks 8 s after it was told
    const { c, res } = claim(r, "bbb", 9);
    assert.equal(res.ok, true);
    due = r.room.tick();
    run(spoke + LIMITS.handoffMs);
    assert.equal(take(r, c).t, "you_host", `froze ${idleAt - spoke} ms before the table would sleep`);
  }
});

test("the host's first word after the quiet time puts the table to sleep at once, not at the next alarm", () => {
  const { r, h } = handoffRig();                                 // later would leave room for the host to freeze in between
  const app = r.sock("app");
  r.room.attach(app, { as: "seat" });
  r.at(LIMITS.idleMs - 1000);
  assert.equal(r.room.message(h, JSON.stringify({ t: "beat" })), false, "not yet: nothing to decide");
  r.at(2000);
  assert.equal(r.room.message(h, JSON.stringify({ t: "beat" })), true, "the caller is told to tick now");
  r.room.tick();
  assert.equal(app.closed?.code, 4002);
  assert.equal(r.room.meta.asleep, true);
});

test("seats left alone at a table with no host are let go after 30 minutes, on Cloudflare's clock too", () => {
  const { r, h } = handoffRig();
  const web = r.sock("web");
  r.room.attach(web, { as: "seat" });
  r.room.detach(h);
  const due = r.room.tick();
  assert.ok(due <= r.now() + LIMITS.idleMs + 1, "the next wake-up is the idle close, not the checkpoint's 24 hours");
  r.at(due - r.now() + 1);
  r.room.tick();
  assert.equal(web.closed?.code, 4002);
});

test("a table whose host line was already gone can still be taken over later", () => {
  const { r, h } = handoffRig();
  const web = r.sock("web");                                     // a browser seat: it waits, it can't host
  r.room.attach(web, { as: "seat" });
  r.room.detach(h);
  r.at(LIMITS.idleMs + 1000);
  r.room.tick();
  assert.equal(web.closed?.code, 4002);
  assert.equal(r.room.attach(r.sock("web2"), { as: "seat" }).ok, true, "it may join again");
  const { c } = claim(r, "bbb", 9);
  r.at(LIMITS.claimWindowMs);
  r.room.tick();
  assert.equal(take(r, c).t, "you_host");
});

test("a phone whose seat isn't in the checkpoint is never asked, sees nothing, and the table stays the old host's", () => {
  const { r, h } = handoffRig();                                 // it sat down after the last save, then the host froze
  const seat = r.sock("remote");
  r.room.attach(seat, { as: "seat" });
  r.at(LIMITS.quietMs);
  r.room.tick();
  const { c } = claim(r, "newcomer", 99);
  assert.deepEqual(c.got, [{ t: "not_yours" }], "told at once, with nothing of the table");
  const guess = r.sock("guess");
  r.room.attach(guess, { as: "claim", heir: "heir1", id: "bbb", score: "99", name: "" });
  assert.deepEqual(guess.got, [{ t: "not_yours" }], "no proof at all is no seat");
  const tv = r.sock("tv");
  r.room.attach(tv, { as: "claim", heir: "heir1", id: "bbb", score: "99", name: "", seat: proof("bbb", "dm") });
  assert.deepEqual(tv.got, [{ t: "not_yours" }], "the right key in the wrong role is no seat");
  r.at(LIMITS.handoffMs);
  r.room.tick();
  for (const x of [c, guess, tv]) assert.equal(r.room.message(x, JSON.stringify({ t: "take" })), false, "and a yes nobody asked for counts for nothing");
  assert.equal(h.closed, null, "the frozen phone keeps its line");
  assert.equal(seat.got.some((m) => m.t === "host_moved"), false, "nobody is told the table moved");
  assert.equal(JSON.stringify([c.got, guess.got, tv.got]).includes("session"), false);
  r.room.message(h, JSON.stringify({ t: "beat" }));
  assert.deepEqual(seat.got.at(-1), { t: "host_awake" });
  r.room.detach(h);
  assert.equal(r.room.attach(r.sock("again"), { as: "host", key: "hostkey" }).ok, true, "and its key still works");
});

test("a yes that comes after the 5 seconds is too late, even when the clock's alarm is later still", () => {
  const { r, h } = handoffRig();
  r.at(LIMITS.quietMs);
  r.room.tick();
  const { c } = claim(r, "bbb", 9);
  r.at(LIMITS.handoffMs - LIMITS.quietMs);
  r.room.tick();
  assert.deepEqual(c.got, [{ t: "offer" }]);
  r.at(LIMITS.offerMs);                                          // no tick here: Cloudflare may run an alarm late
  assert.equal(r.room.message(c, JSON.stringify({ t: "take" })), true, "the caller is told to look for the next phone");
  assert.deepEqual(c.got.at(-1), { t: "not_yours" });
  assert.equal(h.closed, null);
  assert.equal(r.room.meta.hostKey, "hostkey");
});

test("the seat list goes with the checkpoint: a newer one replaces it, a broken one lets nobody in", () => {
  const { r, h } = handoffRig();
  r.room.message(h, JSON.stringify({ t: "save", data: "2", seats: [proof("bbb"), "not-a-proof", 7] }));
  r.room.message(h, JSON.stringify({ t: "save", data: "3", seats: "everyone" }));
  r.room.detach(h);
  assert.deepEqual(claim(r, "bbb", 9).c.got, [{ t: "not_yours" }]);
  const h2 = r.sock("h2");
  r.room.attach(h2, { as: "host", key: "hostkey" });
  r.room.message(h2, JSON.stringify({ t: "save", data: "4", seats: [proof("bbb"), "not-a-proof", 7] }));
  r.room.detach(h2);
  assert.deepEqual(claim(r, "aaa", 9).c.got, [{ t: "not_yours" }]);
  assert.deepEqual(claim(r, "bbb", 9).c.got, []);
  const h3 = r.sock("h3");
  r.room.attach(h3, { as: "host", key: "hostkey" });
  r.room.message(h3, JSON.stringify({ t: "close" }));
  assert.equal(r.store.m.size, 0, "nothing of the table is left when the session ends");
});

test("when the picked phone says nothing for 5 seconds, or hangs up, the next one is asked", () => {
  for (const silent of [false, true]) {
    const { r, h } = handoffRig();
    r.room.detach(h);
    const best = claim(r, "aaa", 12, "Al");
    const next = claim(r, "bbb", 9, "Bo");
    r.at(LIMITS.handoffMs);
    const due = r.room.tick();
    assert.equal(best.c.got[0]?.t, "offer");
    r.room.tick();
    assert.equal(next.c.got.length, 0, "one phone is asked at a time");
    if (silent) {
      assert.ok(due <= r.now() + LIMITS.offerMs, "the alarm clock is set for its answer");
      r.at(LIMITS.offerMs);
    } else {
      r.room.detach(best.c);
    }
    r.room.tick();
    assert.equal(take(r, next.c).t, "you_host");
    assert.equal(r.room.message(best.c, JSON.stringify({ t: "take" })), false, "a late yes counts for nothing");
    assert.deepEqual(best.c.got.at(-1), { t: silent ? "not_yours" : "offer" });
  }
});

test("a host that wakes up while another phone is being asked keeps the table", () => {
  const { r, h } = handoffRig();
  r.at(LIMITS.quietMs);
  r.room.tick();
  const { c } = claim(r, "bbb", 9);
  r.at(LIMITS.handoffMs - LIMITS.quietMs);
  r.room.tick();
  assert.equal(c.got[0]?.t, "offer");
  r.room.message(h, JSON.stringify({ t: "beat" }));
  assert.deepEqual(c.got.at(-1), { t: "host_here" });
  r.room.message(c, JSON.stringify({ t: "take" }));
  assert.equal(h.closed, null);
  assert.deepEqual(c.got.at(-1), { t: "host_here" });
});

test("no checkpoint, no takeover", () => {
  const r = rig();
  const h = host(r);
  r.room.message(h, JSON.stringify({ t: "meta", heir: "heir1" }));
  r.room.detach(h);
  const { c } = claim(r, "bbb", 9);
  assert.deepEqual(c.got, [{ t: "no_save" }]);
});

test("a room that woke up after the server restarted still knows its table", () => {
  const { r } = handoffRig();
  const again = new Room({ store: r.store, rand, now: r.now, send: () => {}, close: () => {} });
  assert.equal(again.live(), true);
  assert.equal(again.checkpoint(), "{\"session\":\"abcdef\"}");
  assert.notEqual(again.meta.hostGoneAt, null, "no host socket survived the restart, so the 20 s clock runs");
});

test("an old code can't be reopened while its table lives", () => {
  const r = rig();
  assert.equal(r.room.init("abcdef", "other"), false);
});

test("tables a day are capped", () => {
  const c = new TableCounter({ store: memStore(), now: () => Date.parse("2026-12-21T12:00:00Z"), perDay: 2 });
  assert.equal(c.take(), true);
  assert.equal(c.take(), true);
  assert.equal(c.take(), false);
});

test("a key in the URL opens nothing: a host and a claim say who they are in their first message", () => {
  const r = rig();
  const h = r.sock("h");
  assert.equal(r.room.dial(h, "host").ok, true);
  assert.equal(r.room.host, null, "nobody is the host for knocking");
  assert.deepEqual(h.got, []);
  r.room.message(h, JSON.stringify({ t: "who", key: "hostkey" }));
  assert.equal(r.room.host, h);
  r.room.message(h, JSON.stringify({ t: "meta", heir: "heir1" }));
  assert.equal(r.room.meta.heir, "heir1", "and from then on it is the host's line");

  const guess = r.sock("guess");
  r.room.dial(guess, "host");
  r.room.message(guess, JSON.stringify({ t: "who", key: "guess", as: "seat" }));
  assert.equal(guess.closed.code, 4003, "a wrong key is told so, and it can't change what it dialed as");
  assert.equal(r.room.host, h);
  assert.equal(r.room.seatCount(), 0);

  const rude = r.sock("rude");
  r.room.dial(rude, "host");
  r.room.message(rude, JSON.stringify({ t: "save", data: "MINE" }));
  assert.equal(rude.closed.code, 4000);
  assert.notEqual(r.room.checkpoint(), "MINE", "nothing counts before the key");
});

test("a line that never says who it is gets closed, and only a few may knock at once", () => {
  const r = rig();
  const socks = [];
  for (let i = 0; i < LIMITS.knocks; i++) {
    socks.push(r.sock("k" + i));
    assert.equal(r.room.dial(socks[i], i % 2 ? "host" : "claim").ok, true);
  }
  const more = r.room.dial(r.sock("more"), "host");
  assert.deepEqual([more.ok, more.code], [false, 4000], "full: try again, not 'you are not the host'");
  assert.equal(r.room.tick(), r.now() + LIMITS.knockMs, "the room knows when to look again");
  r.at(LIMITS.knockMs);
  r.room.tick();
  assert.ok(socks.every((s) => s.closed.code === 4000));
  assert.equal(r.room.dial(r.sock("later"), "host").ok, true);
});

test("a line that says who it is after its 10 seconds is too late, even before the room's clock comes round", () => {
  const r = rig();
  const h = r.sock("h");
  r.room.dial(h, "host");
  r.at(LIMITS.knockMs - 1);
  r.room.message(h, JSON.stringify({ t: "who", key: "hostkey" }));
  assert.equal(r.room.host, h, "just in time");
  r.room.message(h, JSON.stringify({ t: "meta", heir: "heir1" }));
  r.room.message(h, JSON.stringify({ t: "save", data: "SNAP", seats: [proof("bbb")] }));

  // No tick() anywhere below: the worker's alarm may come late.
  const late = r.sock("late");
  r.room.dial(late, "host");
  r.at(LIMITS.knockMs);
  r.room.message(late, JSON.stringify({ t: "who", key: "hostkey" }));
  assert.equal(late.closed?.code, 4000, "the right key, but too late: dial again");
  assert.equal(r.room.host, h, "and it did not push the host off its line");

  r.room.detach(h);
  const slow = r.sock("slow");
  r.room.dial(slow, "claim");
  r.at(LIMITS.knockMs + 5);
  r.room.message(slow, JSON.stringify({ t: "who", heir: "heir1", id: "bbb", score: 9, name: "Bo", seat: proof("bbb") }));
  assert.equal(slow.closed?.code, 4000);
  assert.deepEqual(slow.got, [], "it is told nothing about the table");
});

test("silent lines past their 10 seconds don't keep the door full", () => {
  const r = rig();
  const old = [];
  for (let i = 0; i < LIMITS.knocks; i++) r.room.dial(old[i] = r.sock("k" + i), "claim");
  r.at(LIMITS.knockMs);
  assert.equal(r.room.dial(r.sock("host"), "host").ok, true, "no tick() came yet, and the host still gets in");
  assert.ok(old.every((s) => s.closed?.code === 4000));
});

test("a host that comes back after a long quiet is heard out before the table is put to sleep", () => {
  const r = rig();
  const h = r.sock("h");
  r.room.attach(h, { as: "host", key: "hostkey" });
  r.room.message(h, JSON.stringify({ t: "save", data: "SNAP" }));
  r.room.detach(h);
  r.at(LIMITS.idleMs + 60_000);
  const back = r.sock("back");
  assert.equal(r.room.dial(back, "host").ok, true);
  r.room.tick();                                       // the worker looks at the clock right after every dial
  assert.equal(back.closed, null, "not swept away with the idle");
  r.room.message(back, JSON.stringify({ t: "who", key: "hostkey" }));
  assert.equal(r.room.host, back);

  // A seat still waiting there is swept into sleep; a host just dialing in is not.
  r.room.detach(back);
  const seat = r.sock("seat");
  r.room.attach(seat, { as: "seat" });
  r.at(LIMITS.idleMs + 60_000);
  const again = r.sock("again");
  r.room.dial(again, "host");
  r.room.tick();
  assert.equal(seat.closed.code, 4002);
  assert.equal(again.closed, null);
});

test("a stranger's knock does not wake a sleeping table", () => {
  const r = rig();
  const h = host(r);
  r.room.message(h, JSON.stringify({ t: "save", data: "SNAP" }));
  r.at(LIMITS.idleMs + 1);
  r.room.message(h, JSON.stringify({ t: "beat" }));
  r.room.tick();
  assert.equal(h.closed.code, 4002);
  assert.equal(r.room.meta.asleep, true);
  r.at(LIMITS.handoffMs * 2 + 1);
  assert.equal(r.room.dial(r.sock("stranger"), "claim").ok, true);
  r.room.tick();
  assert.equal(r.room.meta.asleep, true);
  assert.equal(r.room.attach(r.sock("seat"), { as: "seat" }).code, 4002);
});

test("helpers", () => {
  assert.equal(pickHeir([{ id: "b", score: 1 }, { id: "a", score: 1 }]).id, "a");
  assert.match(word(rand, 6), /^[a-z2-9]{6}$/);
  assert.equal(codeFromPath("/v1/table/abc234"), "abc234");
  assert.equal(codeFromPath("/v1/table/ABC234"), "");
  assert.equal(codeFromPath("/v1/table/abc"), "");
  assert.equal(dialAs("/v1/table/abc234?as=claim"), "claim");
  assert.equal(dialAs("/v1/table/abc234"), "");
});

// ---------------------------------------------------------------- real sockets through the Node copy

async function serveRelay(limits) {
  const relay = createRelay({ limits });
  const ledger = new Ledger({ store: { read: () => null, write: () => {} }, capMicro: 0 });
  const server = http.createServer(createApp({ provider: mockProvider(), ledger, relay }));
  server.on("upgrade", (req, socket) => relay.upgrade(req, socket));
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  const port = server.address().port;
  const socks = new Set();
  server.on("connection", (sk) => { socks.add(sk); sk.on("close", () => socks.delete(sk)); });
  return { relay, port, close: () => { relay.stop(); for (const sk of socks) sk.destroy(); server.close(); } };
}

function dial(url) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(url);
    const got = [];
    ws.got = got;
    ws.onmessage = (e) => got.push(JSON.parse(e.data));
    ws.onopen = () => resolve(ws);
    ws.onerror = () => reject(new Error("dial failed"));
    ws.closed = new Promise((r) => { ws.onclose = (e) => r(e.code); });
  });
}

/** A host's or a claim's line: the secrets go in its first message. */
async function dialAsWho(url, who) {
  const ws = await dial(url);
  ws.send(JSON.stringify({ t: "who", ...who }));
  return ws;
}

const until = async (f, ms = 3000) => {
  const end = Date.now() + ms;
  while (Date.now() < end) {
    if (f()) return true;
    await new Promise((r) => setTimeout(r, 20));
  }
  return f();
};

test("real WebSockets: open a table, a remote seat talks to the host, the host phone dies, a phone takes over", async () => {
  const s = await serveRelay({ ...LIMITS, handoffMs: 300, claimWindowMs: 100 });
  try {
    const opened = await (await fetch(`http://127.0.0.1:${s.port}/v1/table`, { method: "POST" })).json();
    assert.match(opened.code, /^[a-z2-9]{6}$/);
    const base = `ws://127.0.0.1:${s.port}/v1/table/${opened.code}`;
    const hostWs = await dialAsWho(`${base}?as=host`, { key: opened.host_key });
    const seat = await dial(`${base}?as=seat`);
    assert.ok(await until(() => hostWs.got.some((m) => m.join === 1)));
    seat.send(JSON.stringify({ t: "hello", role: "player", name: "Sam", token: "" }));
    assert.ok(await until(() => hostWs.got.some((m) => m.from === 1 && m.m.t === "hello")));
    hostWs.send(JSON.stringify({ to: 1, m: { t: "welcome", seat: "s2" } }));
    assert.ok(await until(() => seat.got.some((m) => m.t === "welcome")));
    hostWs.send(JSON.stringify({ t: "meta", heir: "heirkey" }));
    hostWs.send(JSON.stringify({ t: "save", data: "SNAP", seats: [proof("k1")] }));
    await until(() => s.relay.rooms.get(opened.code).checkpoint() === "SNAP");
    hostWs.close();
    assert.ok(await until(() => seat.got.some((m) => m.t === "host_away")));
    const c = await dialAsWho(`${base}?as=claim`, { heir: "heirkey", id: "d1", score: 5, name: "Bo", seat: proof("k1") });
    assert.ok(await until(() => c.got.some((m) => m.t === "offer"), 3000));
    assert.deepEqual(c.got, [{ t: "offer" }]);
    c.send(JSON.stringify({ t: "take" }));
    assert.ok(await until(() => c.got.some((m) => m.t === "you_host"), 3000));
    const won = c.got.find((m) => m.t === "you_host");
    assert.equal(won.data, "SNAP");
    c.close();                                     // the phone hangs up after the answer
    seat.onmessage = (e) => {                       // a seat answers host_back with its key, as rnd_guest.gd does
      const m = JSON.parse(e.data);
      seat.got.push(m);
      if (m.t === "host_back") seat.send(JSON.stringify({ t: "hello", role: "player", name: "Sam", token: "seatkey" }));
    };
    const nh = await dialAsWho(`${base}?as=host`, { key: won.key });
    assert.ok(await until(() => nh.got.some((m) => m.join === 1) && nh.got.some((m) => m.from === 1 && m.m.token === "seatkey")),
      "the remote seat says hello to the new host with its seat key, so it gets its seat back");
    const stale = await dialAsWho(`${base}?as=host`, { key: opened.host_key });
    assert.equal(await stale.closed, 4003);
    nh.close();
    seat.close();
  } finally {
    s.close();
  }
});

test("real WebSockets: the host phone freezes with its line open, and another phone still takes over", async () => {
  const s = await serveRelay({ ...LIMITS, handoffMs: 600, claimWindowMs: 100 });
  try {
    const opened = await (await fetch(`http://127.0.0.1:${s.port}/v1/table`, { method: "POST" })).json();
    const base = `ws://127.0.0.1:${s.port}/v1/table/${opened.code}`;
    const hostWs = await dialAsWho(`${base}?as=host`, { key: opened.host_key });
    const seat = await dial(`${base}?as=seat`);
    hostWs.send(JSON.stringify({ t: "meta", heir: "heirkey" }));
    hostWs.send(JSON.stringify({ t: "save", data: "SNAP", seats: [proof("k1")] }));
    assert.ok(await until(() => seat.got.some((m) => m.t === "host_away")), "told although the host never hung up");
    assert.equal(hostWs.readyState, WebSocket.OPEN);
    const c = await dialAsWho(`${base}?as=claim`, { heir: "heirkey", id: "d1", score: 5, name: "Bo", seat: proof("k1") });
    assert.ok(await until(() => c.got.some((m) => m.t === "offer")));
    c.send(JSON.stringify({ t: "take" }));
    assert.ok(await until(() => c.got.some((m) => m.t === "you_host")));
    assert.equal(await hostWs.closed, 4003);
    c.close();
    seat.close();
  } finally {
    s.close();
  }
});

test("a phone that vanishes while its dial is being refused does not take the server down", () => {
  const relay = createRelay();
  try {
    const socket = new EventEmitter();
    socket.end = () => {};
    relay.upgrade({ url: "/v1/table/zzzzzz?as=seat", headers: {} }, socket);
    assert.doesNotThrow(() => socket.emit("error", new Error("read ECONNRESET")));
  } finally {
    relay.stop();
  }
});

test("real WebSockets: a code with no table, or a finished one, is told so with a code the phone can act on", async () => {
  const s = await serveRelay({ ...LIMITS, answeredMs: 100 });
  try {
    const none = await dial(`ws://127.0.0.1:${s.port}/v1/table/zzzzzz?as=seat`);
    assert.equal(await none.closed, 4004, "a phone can't read an HTTP error on a WebSocket dial, so it would knock forever");
    const opened = await (await fetch(`http://127.0.0.1:${s.port}/v1/table`, { method: "POST" })).json();
    const base = `ws://127.0.0.1:${s.port}/v1/table/${opened.code}`;
    const hostWs = await dialAsWho(`${base}?as=host`, { key: opened.host_key });
    const seat = await dial(`${base}?as=seat`);
    hostWs.send(JSON.stringify({ t: "close" }));
    assert.ok(await until(() => seat.got.some((m) => m.t === "over")));
    assert.equal(await seat.closed, 4001);
    const late = await dial(`${base}?as=seat`);
    assert.equal(await late.closed, 4004, "a phone that slept through the end hears it too");
    await assert.rejects(dial(`ws://127.0.0.1:${s.port}/v1/table/not-a-code?as=seat`));
  } finally {
    s.close();
  }
});
