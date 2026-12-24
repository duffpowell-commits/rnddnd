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
  // Both values or neither: a browser that takes one and not the other gets its own back.
  var touchProto = false, TP = window.Touch && window.Touch.prototype, tx, ty;
  function own(n) { return Object.getOwnPropertyDescriptor(TP, n); }
  try {
    tx = TP && own("clientX"); ty = TP && own("clientY");
    if (tx && tx.get && ty && ty.get && tx.configurable && ty.configurable) {
      var gx = function () { return sideways() ? ty.get.call(this) : tx.get.call(this); };
      var gy = function () { return sideways() ? rw() - tx.get.call(this) : ty.get.call(this); };
      try {
        Object.defineProperty(TP, "clientX", { configurable: true, enumerable: true, get: gx });
        Object.defineProperty(TP, "clientY", { configurable: true, enumerable: true, get: gy });
      } catch (e) {}
      touchProto = own("clientX").get === gx && own("clientY").get === gy;   // did the browser keep both?
      if (!touchProto) {
        try { Object.defineProperty(TP, "clientX", tx); } catch (e) {}
        try { Object.defineProperty(TP, "clientY", ty); } catch (e) {}
      }
    }
  } catch (e) { touchProto = false; }
  var half = !touchProto && !!tx && !!ty && (own("clientX").get !== tx.get || own("clientY").get !== ty.get);   // stuck with one of the two
  var hasTouch = !!window.Touch || "ontouchstart" in window;
  var touchOk = !hasTouch || touchProto || (!half && probe(function () { return new Touch({ identifier: 1, target: document.documentElement, clientX: 3, clientY: 5 }); }));
  var mouseOk = probe(function () { return new MouseEvent("mousemove", { clientX: 3, clientY: 5 }); });
  if (!swapped) say("off: the window's size can't be swapped");
  else if (!touchOk) giveUp("touches can't be turned");
  else if (!mouseOk) giveUp("clicks can't be turned");
  else say(touchProto ? "on" : "on, touch by touch");
  // Turn one touch or click. True only when it now reads as the game must read it, both ways across.
  function turn(o, shared) {
    var sx, sy;
    try {
      sx = shared ? tx.get.call(o) : o.clientX;
      sy = shared ? ty.get.call(o) : o.clientY;
      if (!shared) {
        Object.defineProperty(o, "clientX", { configurable: true, value: sy });
        Object.defineProperty(o, "clientY", { configurable: true, value: rw() - sx });
      }
    } catch (e) {}
    return sx !== undefined && o.clientX === sy && o.clientY === rw() - sx;
  }
  function unturn(o) { try { delete o.clientX; } catch (e) {} try { delete o.clientY; } catch (e) {} }
  // Every event is looked at, whichever way it was turned. One that didn't turn, or only half did, never reaches the game: the page
  // turns back, what was turned in it is put back, and the rest of that press is dropped. A finger the game already holds still gets
  // to lift, or the game would think it is held for ever.
  var dropping = false, held = {};
  function onPointer(ev) {
    var touch = !!ev.changedTouches, down = ev.type === "touchstart" || ev.type === "mousedown";
    var up = ev.type === "touchend" || ev.type === "touchcancel" || ev.type === "mouseup";
    var left = touch ? (ev.touches ? ev.touches.length : 0) : (up || !(down || held.mouse) ? 0 : 1);   // still pressed after this
    var ids = [];
    if (touch) for (var i = 0; i < ev.changedTouches.length; i++) ids.push("f" + ev.changedTouches[i].identifier);
    else ids.push("mouse");
    if (!dropping && sideways() && !ev.__rnddndFixed) {
      ev.__rnddndFixed = true;
      var all = [];
      if (touch) [ev.touches, ev.changedTouches, ev.targetTouches].forEach(function (list) {
        for (var i = 0; list && i < list.length; i++) if (all.indexOf(list[i]) < 0) all.push(list[i]);
      });
      else if (typeof ev.clientX === "number") all.push(ev);
      var ok = all.every(function (o) {
        if (o !== ev && o.__rnddndFixed) return true;
        var did = turn(o, touch && touchProto);
        if (did && o !== ev) o.__rnddndFixed = true;
        return did;
      });
      if (!ok) {
        if (!(touch && touchProto)) all.forEach(unturn);
        giveUp(touch ? "a touch didn't turn" : "a click didn't turn");
        dropping = true;
      }
    }
    var lifts = up && ids.some(function (id) { return held[id]; });
    if (dropping && !lifts) ev.stopImmediatePropagation();
    ids.forEach(function (id) { if (up) delete held[id]; else if (down && !dropping) held[id] = true; });
    if (!left) dropping = false;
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
