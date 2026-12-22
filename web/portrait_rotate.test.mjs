// What web/portrait_rotate.js does on a phone held upright, in made-up browsers: the ordinary one, WebKit's kind (a Touch's own
// values can't be set), one whose Touch.prototype is locked, one where neither works, and one that lies to the start-up probe.
// The page may only turn when touches turn with it. Run: node --test web/portrait_rotate.test.mjs (tools/autoplay.sh does).
import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import vm from "node:vm";
const SRC = fs.readFileSync(new URL("./portrait_rotate.js", import.meta.url), "utf8");
const W = 414, H = 896;

function phone({ protoLocked = false, ownLocked = false, liar = false, mouseLocked = false, noTouch = false, sizeLocked = false } = {}) {
  const heard = {};
  const lock = (o, on) => (on ? new Proxy(o, { defineProperty: () => true }) : o);   // says yes, changes nothing: how WebKit does it
  class Window {}
  for (const [n, v] of [["innerWidth", W], ["innerHeight", H]]) Object.defineProperty(Window.prototype, n, { configurable: true, get: () => v });
  let probes = 0;
  class Touch { constructor(i) { this._x = i.clientX; this._y = i.clientY; return lock(this, ownLocked || (liar && ++probes > 1)); } }
  for (const [n, k] of [["clientX", "_x"], ["clientY", "_y"]])
    Object.defineProperty(Touch.prototype, n, { configurable: !protoLocked, enumerable: true, get() { return this[k]; } });
  class MouseEvent { constructor(t, i) { this.type = t; this._x = i.clientX; this._y = i.clientY; return lock(this, mouseLocked); } }
  for (const [n, k] of [["clientX", "_x"], ["clientY", "_y"]])
    Object.defineProperty(MouseEvent.prototype, n, { configurable: true, get() { return this[k]; } });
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
  return {
    window, canvas, attrs, get resized() { return resized; },
    // a finger at the glass, as the game's own listener reads it: [across, down] and the page's idea of its size
    finger(x, y) {
      const t = new Touch({ clientX: x, clientY: y });
      const ev = { type: "touchstart", touches: [t], changedTouches: [t], targetTouches: [t] };
      heard.touchstart.forEach((f) => f(ev));
      return [ev.changedTouches[0].clientX, ev.changedTouches[0].clientY];
    },
    click(x, y) {
      const ev = new MouseEvent("mousedown", { clientX: x, clientY: y });
      heard.mousedown.forEach((f) => f(ev));
      return [ev.clientX, ev.clientY];
    },
    size: () => [window.innerWidth, window.innerHeight],
    get turned() { return /rotate/.test(canvas.style.transform || ""); },
  };
}

const turned = (p) => {
  assert.ok(p.turned, "the page is turned");
  assert.deepEqual(p.size(), [H, W], "the game is told the window is wide");
  // the top right corner of an upright phone is the game's top left; its bottom left is the game's bottom right
  assert.deepEqual(p.finger(W, 0), [0, 0]);
  assert.deepEqual(p.finger(0, H), [H, W]);
  assert.deepEqual(p.finger(100, 300), [300, W - 100]);
};
const plain = (p, why) => {
  assert.ok(!p.turned, "the page stays as it is");
  assert.deepEqual(p.size(), [W, H], "and the game knows its real size");
  assert.deepEqual(p.finger(100, 300), [100, 300], "a touch reads where it was put");
  assert.match(p.attrs["data-rnddnd-turn"], why);
};

test("an ordinary phone browser turns, touches and clicks with it", () => {
  const p = phone();
  turned(p);
  assert.deepEqual(p.click(100, 300), [300, W - 100]);
  assert.equal(p.attrs["data-rnddnd-turn"], "on");
});
test("WebKit's kind: a touch's own values can't be set, the shared ones can", () => turned(phone({ ownLocked: true })));
test("shared values locked: each touch is turned by itself", () => {
  const p = phone({ protoLocked: true });
  turned(p);
  assert.equal(p.attrs["data-rnddnd-turn"], "on, touch by touch");
});
test("neither way works: the page never turns", () => plain(phone({ protoLocked: true, ownLocked: true }), /touches can't be turned/));
test("clicks can't be turned: the page never turns", () => plain(phone({ mouseLocked: true }), /clicks can't be turned/));
test("the window's size can't be swapped: the page never turns", () => plain(phone({ sizeLocked: true }), /size can't be swapped/));
test("the probe passes but a real touch doesn't turn: the page turns back at once and the game is told", () => {
  const p = phone({ protoLocked: true, liar: true });
  assert.ok(p.turned, "it starts turned");
  p.finger(100, 300);
  assert.ok(p.resized > 0, "the game hears its new size");
  plain(p, /didn't turn/);
});
test("a computer without touch turns on its mouse alone", () => {
  const p = phone({ noTouch: true });
  assert.ok(p.turned);
  assert.deepEqual(p.click(100, 300), [300, W - 100]);
});
