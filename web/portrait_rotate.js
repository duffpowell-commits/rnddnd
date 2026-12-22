// rnddnd is played sideways. An iPhone's browser can't be told to turn, and
// a phone with rotation lock never does, so an upright phone would get a tiny strip across the middle.
// This turns the game sideways itself: the canvas is drawn rotated 90 degrees to fill the screen, Godot is told the window is
// wide, and every touch and click is mapped back. Same script as Chaos (web/portrait_rotate.js there).
// Inlined in export_presets.cfg (Web, html/head_include); tests/run_tests.gd keeps the two equal.
(function () {
  // Some browsers keep innerWidth on window itself, others on Window.prototype: take whichever exists.
  function desc(n) { return Object.getOwnPropertyDescriptor(window, n) || Object.getOwnPropertyDescriptor(Window.prototype, n) || null; }
  var realW = desc("innerWidth"), realH = desc("innerHeight");
  if (realW && !realW.get) realW = null;
  if (realH && !realH.get) realH = null;
  function rw() { return realW ? realW.get.call(window) : document.documentElement.clientWidth; }
  function rh() { return realH ? realH.get.call(window) : document.documentElement.clientHeight; }
  var swapped = false;
  function sideways() { return swapped && rh() > rw(); }
  // Godot sizes its canvas from innerWidth/innerHeight (canvas_resize_policy 2): swap them.
  var gw = function () { return sideways() ? rh() : rw(); };
  var gh = function () { return sideways() ? rw() : rh(); };
  try {
    Object.defineProperty(window, "innerWidth", { configurable: true, get: gw });
    Object.defineProperty(window, "innerHeight", { configurable: true, get: gh });
    // If the browser ignored the swap, don't rotate: a letterboxed game beats one with misplaced taps.
    var dw = Object.getOwnPropertyDescriptor(window, "innerWidth");
    var dh = Object.getOwnPropertyDescriptor(window, "innerHeight");
    swapped = !!(dw && dw.get === gw && dh && dh.get === gh);
  } catch (e) { swapped = false; }
  // A turned game is only playable if every touch and click can be turned with it. Proven here, before anything is turned: a
  // browser where it can't be done keeps the plain page (letterboxed, taps right), never a sideways one with misplaced taps.
  function probe(make) {
    try {
      var o = make();
      Object.defineProperty(o, "clientX", { configurable: true, value: 7 });
      Object.defineProperty(o, "clientY", { configurable: true, value: 9 });
      return o.clientX === 7 && o.clientY === 9;
    } catch (e) { return false; }
  }
  function say(how) { try { document.documentElement.setAttribute("data-rnddnd-turn", how); } catch (e) {} }
  function giveUp(why) {
    swapped = false;                                   // gw and gh answer with the real sizes from here on
    say("off: " + why);
    place();
    try { window.dispatchEvent(new Event("resize")); } catch (e) {}
  }
  function canvas() { return document.getElementById("canvas"); }
  function place() {
    var c = canvas();
    if (!c) return;
    if (sideways()) {
      c.style.position = "fixed";
      c.style.left = "0px";
      c.style.top = "0px";
      c.style.transformOrigin = "0 0";
      c.style.transform = "translateX(" + rw() + "px) rotate(90deg)";
    } else {
      c.style.transform = "";
    }
  }
  // Godot maps a touch with canvas.getBoundingClientRect() and clientX/Y; hand it the unrotated box.
  function patchRect() {
    var c = canvas();
    if (!c || c.__rnddndRect) return;
    var orig = c.getBoundingClientRect.bind(c);
    c.getBoundingClientRect = function () {
      if (!sideways()) return orig();
      var w = rh(), h = rw();
      return { x: 0, y: 0, left: 0, top: 0, right: w, bottom: h, width: w, height: h };
    };
    c.__rnddndRect = true;
  }
  // Screen point (sx, sy) -> unrotated canvas point: u = sy, v = screenWidth - sx.
  // Touches: remap on Touch.prototype. WebKit (iPhone Safari) ignores defineProperty on a Touch object, so the
  // per-touch fix below left taps unrotated there (found Dec 1, 2026 in WebKit; Chromium took either way).
  var touchProto = false;
  try {
    var TP = window.Touch && window.Touch.prototype;
    var tx = TP && Object.getOwnPropertyDescriptor(TP, "clientX"), ty = TP && Object.getOwnPropertyDescriptor(TP, "clientY");
    if (tx && tx.get && ty && ty.get && tx.configurable && ty.configurable) {
      Object.defineProperty(TP, "clientX", { configurable: true, enumerable: true,
        get: function () { return sideways() ? ty.get.call(this) : tx.get.call(this); } });
      Object.defineProperty(TP, "clientY", { configurable: true, enumerable: true,
        get: function () { return sideways() ? rw() - tx.get.call(this) : ty.get.call(this); } });
      var nx = Object.getOwnPropertyDescriptor(TP, "clientX"), ny = Object.getOwnPropertyDescriptor(TP, "clientY");
      touchProto = !!(nx && nx.get && nx.get !== tx.get && ny && ny.get && ny.get !== ty.get);   // did the browser keep them?
    }
  } catch (e) { touchProto = false; }
  var hasTouch = !!window.Touch || "ontouchstart" in window;
  var touchOk = !hasTouch || touchProto || probe(function () { return new Touch({ identifier: 1, target: document.documentElement, clientX: 3, clientY: 5 }); });
  var mouseOk = probe(function () { return new MouseEvent("mousemove", { clientX: 3, clientY: 5 }); });
  if (!swapped) say("off: the window's size can't be swapped");
  else if (!touchOk) giveUp("touches can't be turned");
  else if (!mouseOk) giveUp("clicks can't be turned");
  else say(touchProto ? "on" : "on, touch by touch");
  function fix(o) {
    var sx = o.clientX, sy = o.clientY;
    try {
      Object.defineProperty(o, "clientX", { configurable: true, value: sy });
      Object.defineProperty(o, "clientY", { configurable: true, value: rw() - sx });
    } catch (e) {}
    if (o.clientX !== sy || o.clientY !== rw() - sx) giveUp("a touch didn't turn");   // the probe was wrong: turn the page back
  }
  function onPointer(ev) {
    if (!sideways() || ev.__rnddndFixed) return;
    ev.__rnddndFixed = true;
    if (ev.changedTouches) {
      if (touchProto) return;  // already remapped by the Touch.prototype getters
      var seen = [];
      [ev.touches, ev.changedTouches, ev.targetTouches].forEach(function (list) {
        if (!list) return;
        for (var i = 0; i < list.length; i++) {
          var t = list[i];
          if (seen.indexOf(t) < 0 && !t.__rnddndFixed) { seen.push(t); fix(t); t.__rnddndFixed = true; }
        }
      });
    } else if (typeof ev.clientX === "number") {
      fix(ev);
    }
  }
  ["touchstart", "touchmove", "touchend", "touchcancel", "mousedown", "mousemove", "mouseup"].forEach(function (n) {
    window.addEventListener(n, onPointer, { capture: true, passive: true });
  });
  function tick() { patchRect(); place(); }
  window.addEventListener("resize", tick, true);
  window.addEventListener("orientationchange", tick, true);
  document.addEventListener("DOMContentLoaded", tick);
  setInterval(tick, 500);
})();
