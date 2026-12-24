// What web/portrait_rotate.js does on a phone held upright, in made-up browsers: the ordinary one, WebKit's kind (a Touch's own
// values can't be set), ones that lock one or both ways of turning a touch, ones that take only half of it, and ones that lie to the
// start-up check. Two promises: the page is only turned while touches turn with it, and the game never sees a touch or click whose
// two values disagree. Run: node --test web/portrait_rotate.test.mjs (tools/autoplay.sh does).
import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import vm from "node:vm";
const SRC = fs.readFileSync(new URL("./portrait_rotate.js", import.meta.url), "utf8");
const W = 414, H = 896;
const XY = [["clientX", "_x"], ["clientY", "_y"]];

// shared(name, times it was set before) / own(name, objects made before): does the browser take the change? It never complains, which
// is how WebKit does it. shadow: from the second touch on, a touch carries its own values, so the shared ones aren't used.
function phone({ shared = () => true, own = () => true, click = () => true, shadow = false, noTouch = false, sizeLocked = false } = {}) {
  const heard = {}, sets = {};
  const picky = (o, takes) => new Proxy(o, { defineProperty: (t, k, d) => (takes(k) ? Reflect.defineProperty(t, k, d) : true) });
  class Window {}
  for (const [n, v] of [["innerWidth", W], ["innerHeight", H]]) Object.defineProperty(Window.prototype, n, { configurable: true, get: () => v });
  const base = {};
  for (const [n, k] of XY) Object.defineProperty(base, n, { configurable: true, enumerable: true, get() { return this[k]; } });
  let made = 0;
  function Touch(i) {
    const o = Object.create(Touch.prototype), nth = made++;
    o._x = i.clientX; o._y = i.clientY; o.identifier = i.identifier ?? 0;
    if (shadow) for (const [n, k] of XY) Object.defineProperty(o, n, { configurable: false, value: o[k] });
    return picky(o, (k) => !k.startsWith("client") || own(k, nth));
  }
  Touch.prototype = picky(base, (k) => shared(k, (sets[k] = (sets[k] ?? -1) + 1)));
  let clicks = 0;
  class MouseEvent {
    constructor(t, i) { this.type = t; this._x = i.clientX; this._y = i.clientY; const nth = clicks++; return picky(this, (k) => !k.startsWith("client") || click(k, nth)); }
  }
  for (const [n, k] of XY) Object.defineProperty(MouseEvent.prototype, n, { configurable: true, get() { return this[k]; } });
  const canvas = { style: {}, getBoundingClientRect: () => ({ left: 0, top: 0, width: W, height: H }) };
  const attrs = {};
  const document = { getElementById: () => canvas, addEventListener() {}, documentElement: { clientWidth: W, clientHeight: H, setAttribute: (k, v) => { attrs[k] = v; } } };
  let resized = 0;
  const raw = Object.assign(new Window(), {
    addEventListener: (n, f) => (heard[n] ??= []).push(f), dispatchEvent: (e) => { if (e.type === "resize") resized++; (heard[e.type] || []).forEach((f) => f(e)); },
    ...(noTouch ? {} : { Touch }),
  });
  const window = sizeLocked ? new Proxy(raw, { defineProperty: () => true, getOwnPropertyDescriptor: (o, k) => (k.startsWith("inner") ? undefined : Reflect.getOwnPropertyDescriptor(o, k)) }) : raw;
  class Event { constructor(t) { this.type = t; } }
  const ticks = [];
  vm.runInNewContext(SRC, { window, document, Window, Touch: noTouch ? undefined : Touch, MouseEvent, Event, setInterval: (f) => ticks.push(f) });
  ticks.forEach((f) => f());
  // The game listens after the page: what it reads, or null for an event it never gets.
  const send = (ev, read) => {
    let stopped = false;
    ev.stopImmediatePropagation = () => { stopped = true; };
    for (const f of heard[ev.type]) { f(ev); if (stopped) return null; }
    return read(ev);
  };
  return {
    window, canvas, attrs, get resized() { return resized; },
    // finger `id` at the glass, [across, down]; `held` are the others still on it, [id, across, down] each
    finger(x, y, type = "touchstart", held = [], id = 0) {
      const t = new Touch({ clientX: x, clientY: y, identifier: id }), rest = held.map(([n, a, b]) => new Touch({ clientX: a, clientY: b, identifier: n }));
      const on = type === "touchend" ? rest : [...rest, t];
      return send({ type, touches: on, changedTouches: [t], targetTouches: on }, (e) => [e.changedTouches[0].clientX, e.changedTouches[0].clientY]);
    },
    // several fingers leave the glass in one event: what the game reads for each, or null
    lift(...fs) {
      const all = fs.map(([n, a, b]) => new Touch({ clientX: a, clientY: b, identifier: n }));
      return send({ type: "touchend", touches: [], changedTouches: all, targetTouches: [] }, (e) => e.changedTouches.map((t) => [t.clientX, t.clientY]));
    },
    click(x, y, type = "mousedown") { return send(new MouseEvent(type, { clientX: x, clientY: y }), (e) => [e.clientX, e.clientY]); },
    size: () => [window.innerWidth, window.innerHeight],
    get turned() { return /rotate/.test(canvas.style.transform || ""); },
  };
}

const how = (p) => p.attrs["data-rnddnd-turn"];
const turned = (p) => {
  assert.ok(p.turned, "the page is turned");
  assert.deepEqual(p.size(), [H, W], "the game is told the window is wide");
  // the top right corner of an upright phone is the game's top left; its bottom left is the game's bottom right
  for (const [x, y, u, v] of [[W, 0, 0, 0], [0, H, H, W], [100, 300, 300, W - 100]]) {
    assert.deepEqual(p.finger(x, y), [u, v]);
    assert.deepEqual(p.finger(x, y, "touchmove"), [u, v]);
    assert.deepEqual(p.finger(x, y, "touchend"), [u, v]);
  }
};
const plain = (p, why) => {
  assert.ok(!p.turned, "the page stays as it is");
  assert.deepEqual(p.size(), [W, H], "and the game knows its real size");
  assert.deepEqual(p.finger(100, 300), [100, 300], "a touch reads where it was put");
  assert.deepEqual(p.finger(100, 300, "touchend"), [100, 300], "and so does its lift");
  assert.match(how(p), why);
};
const never = () => false, onlyX = (k) => k === "clientX", onlyY = (k) => k === "clientY";

test("an ordinary phone browser turns, touches and clicks with it", () => {
  const p = phone();
  turned(p);
  assert.deepEqual(p.click(100, 300), [300, W - 100]);
  assert.equal(how(p), "on");
});
test("WebKit's kind: a touch's own values can't be set, the shared ones can", () => turned(phone({ own: never })));
test("shared values locked: each touch is turned by itself", () => {
  const p = phone({ shared: never });
  turned(p);
  assert.equal(how(p), "on, touch by touch");
});
test("neither way works: the page never turns", () => plain(phone({ shared: never, own: never }), /touches can't be turned/));
test("clicks can't be turned, or only half: the page never turns", () => {
  for (const click of [never, onlyX, onlyY]) plain(phone({ click }), /clicks can't be turned/);
});
test("the window's size can't be swapped: the page never turns", () => plain(phone({ sizeLocked: true }), /size can't be swapped/));
test("a computer without touch turns on its mouse alone", () => {
  const p = phone({ noTouch: true });
  assert.ok(p.turned);
  assert.deepEqual(p.click(100, 300), [300, W - 100]);
});

test("only one shared value is taken: it is put back, and each touch is turned by itself", () => {
  for (const shared of [onlyX, onlyY]) {
    const p = phone({ shared });
    assert.equal(how(p), "on, touch by touch");
    turned(p);
  }
});
test("only one shared value is taken and it can't be put back: the page never turns", () => {
  for (const half of [onlyX, onlyY]) plain(phone({ shared: (k, nth) => half(k) && nth === 0 }), /touches can't be turned/);
});
test("a touch that carries its own values under the shared ones: the game never sees it, and the page turns back", () => {
  const p = phone({ shadow: true });
  assert.ok(p.turned && how(p) === "on", "it starts turned: nothing at start-up shows it");
  assert.equal(p.finger(100, 300), null, "the touch that didn't turn is stopped");
  assert.equal(p.finger(110, 310, "touchmove"), null, "and the rest of that press");
  assert.equal(p.finger(110, 310, "touchend"), null);
  assert.ok(p.resized > 0, "the game hears its new size");
  plain(p, /a touch didn't turn/);
});
test("a touch that takes neither value, only across or only down, after the start-up check passed: stopped, never mixed", () => {
  for (const takes of [never, onlyX, onlyY]) {
    const p = phone({ shared: never, own: (k, nth) => nth === 0 || takes(k) });
    assert.ok(p.turned, "it starts turned");
    assert.equal(p.finger(100, 300), null);
    assert.equal(p.finger(100, 300, "touchend"), null);
    plain(p, /a touch didn't turn/);
  }
});
test("the same for a click", () => {
  for (const takes of [never, onlyX, onlyY]) {
    const p = phone({ noTouch: true, click: (k, nth) => nth === 0 || takes(k) });
    assert.ok(p.turned);
    assert.equal(p.click(100, 300), null);
    assert.equal(p.click(100, 300, "mouseup"), null);
    assert.deepEqual(p.click(100, 300), [100, 300]);
    assert.match(how(p), /a click didn't turn/);
  }
});
test("a finger the game already holds still gets to lift, at its plain place", () => {
  const p = phone({ shared: never, own: (k, nth) => nth < 2 || k === "clientX" });
  assert.deepEqual(p.finger(100, 300), [300, W - 100], "down, turned");
  assert.deepEqual(p.finger(100, 300, "touchend"), [100, 300], "up, whole: both values put back");
  plain(p, /a touch didn't turn/);
});
test("a second finger that doesn't turn is dropped, and the first, which the game holds, can still lift", () => {
  const p = phone({ shared: never, own: (k, nth) => nth < 2 || k === "clientX" });
  assert.deepEqual(p.finger(50, 60, "touchstart", [], 1), [60, W - 50], "the first finger lands, turned");
  assert.equal(p.finger(100, 300, "touchstart", [[1, 50, 60]], 2), null, "the second is dropped");
  assert.equal(p.finger(55, 66, "touchmove", [[2, 100, 300]], 1), null, "nothing moves on the way out");
  assert.deepEqual(p.finger(55, 66, "touchend", [[2, 100, 300]], 1), [55, 66], "the first lifts, or the game would hold it for ever");
  assert.equal(p.finger(100, 300, "touchend", [], 2), null, "the second's lift is dropped with it");
  plain(p, /a touch didn't turn/);
});
test("a held and a dropped finger lift in one event: the game gets it, whole and plain, and nothing stays held", () => {
  const p = phone({ shared: never, own: (k, nth) => nth < 2 || k === "clientX" });
  p.finger(50, 60, "touchstart", [], 1);
  assert.equal(p.finger(100, 300, "touchstart", [[1, 50, 60]], 2), null, "the second is dropped");
  assert.deepEqual(p.lift([1, 55, 66], [2, 100, 300]), [[55, 66], [100, 300]]);
  plain(p, /a touch didn't turn/);
  assert.deepEqual(p.finger(20, 30, "touchstart", [], 1), [20, 30], "the next press is an ordinary one");
});
test("a mouse that only hovers when it fails: the next click is a whole, plain one", () => {
  const p = phone({ noTouch: true, click: (k, nth) => nth === 0 });
  assert.equal(p.click(10, 20, "mousemove"), null);
  assert.deepEqual(p.click(100, 300), [100, 300]);
  assert.deepEqual(p.click(100, 300, "mouseup"), [100, 300]);
});
