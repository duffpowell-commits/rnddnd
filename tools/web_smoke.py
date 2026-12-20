#!/usr/bin/env python3
"""Universal check 2: web export smoke (Torque work order, Dec 16 2026; the Lethemoor failure).

Usage: python3 tools/web_smoke.py WEB_DIR [--timeout SECONDS] [--shot OUT.png]
Last line: WEB SMOKE PASS, or WEB SMOKE FAIL: <reason> with exit 1.

Serves WEB_DIR over http on 127.0.0.1, opens index.html in headless Chromium (software WebGL), and
polls the game canvas (#canvas, else the first <canvas>) for up to --timeout seconds (default 60).
PASS as soon as the canvas has a real size and its OWN pixels are not blank: everything else on the
page is hidden before each judged frame (see ISOLATE_JS), so an overlay can't pass for a frame. Blank means: no canvas, a 0-size canvas, or a frame
where one colour covers more than 98% of the canvas or there are fewer than 16 distinct colours
(a black/clear canvas, or one flat fill). The last frame is saved to --shot either way.

Chromium: $CHROME_BIN, else google-chrome / chromium / chromium-browser on PATH, else
Playwright's own download. Needs: pip install playwright pillow.
"""
import argparse, functools, http.server, io, os, shutil, sys, threading, time

MAX_SHARE = 0.98
MIN_COLOURS = 16


def fail(msg):
    print("WEB SMOKE FAIL: " + msg)
    return 1


def chrome():
    for c in (os.environ.get("CHROME_BIN"), shutil.which("google-chrome"), shutil.which("chromium"),
              shutil.which("chromium-browser")):
        if c:
            return c
    return None


class Quiet(http.server.SimpleHTTPRequestHandler):
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map, ".wasm": "application/wasm",
                      ".pck": "application/octet-stream", ".js": "text/javascript"}

    def log_message(self, *a):
        pass


# Judge only the canvas's OWN paint (Codex review of 1b5d745, finding 2): a loading overlay, or a CSS
# background on the canvas element, can make the canvas's rectangle look busy while the canvas itself
# is empty. Before each frame is judged, every element and pseudo-element except the target canvas is
# hidden, the root gets one flat colour, and the canvas's own CSS paint (background, filter, border,
# shadow) is stripped. What's left in the screenshot is what the canvas drew; an unpainted canvas
# shows the flat root colour and fails as blank.
ISOLATE_JS = """() => {
  const c = document.querySelector('canvas#canvas') || document.querySelector('canvas');
  if (!c) return false;
  document.querySelectorAll('[data-smoke-target]').forEach(e => e.removeAttribute('data-smoke-target'));
  c.setAttribute('data-smoke-target', '1');
  if (!document.getElementById('smoke-isolate')) {
    const st = document.createElement('style');
    st.id = 'smoke-isolate';
    st.textContent = `html { background: #000 !important; background-image: none !important; }
      * { visibility: hidden !important; }
      *::before, *::after { content: none !important; display: none !important; }
      canvas[data-smoke-target] { visibility: visible !important; opacity: 1 !important;
        background: none !important; background-image: none !important; filter: none !important;
        box-shadow: none !important; border: 0 !important; outline: 0 !important; }`;
    (document.head || document.documentElement).appendChild(st);
  }
  return true;
}"""


def blank_reason(png_bytes):
    from PIL import Image
    im = Image.open(io.BytesIO(png_bytes)).convert("RGB")
    w, h = im.size
    if w < 2 or h < 2:
        return "canvas frame is %dx%d" % (w, h)
    small = im.resize((min(w, 270), min(h, 480)))  # enough pixels to judge, cheap to count
    colours = small.getcolors(maxcolors=small.width * small.height)
    total = small.width * small.height
    top = max(c for c, _ in colours)
    if top / total > MAX_SHARE:
        return "%.1f%% of the canvas is one colour" % (100.0 * top / total)
    if len(colours) < MIN_COLOURS:
        return "only %d distinct colours" % len(colours)
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("web_dir")
    ap.add_argument("--timeout", type=float, default=60)
    ap.add_argument("--shot", default=None)
    a = ap.parse_args()
    if not os.path.isfile(os.path.join(a.web_dir, "index.html")):
        return fail("no index.html in %s" % a.web_dir)
    from playwright.sync_api import sync_playwright

    srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Quiet, directory=a.web_dir))
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    url = "http://127.0.0.1:%d/index.html" % srv.server_address[1]
    errors, last, reason = [], None, "never checked"
    try:
        with sync_playwright() as p:
            exe = chrome()
            browser = p.chromium.launch(executable_path=exe, headless=True,
                                        args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader",
                                              "--ignore-gpu-blocklist", "--no-sandbox"])
            print("chromium: %s" % (exe or "playwright bundled"))
            page = browser.new_page(viewport={"width": 540, "height": 960})
            page.on("pageerror", lambda e: errors.append(str(e)))
            page.on("console", lambda m: errors.append(m.text) if m.type == "error" else None)
            page.goto(url, wait_until="load", timeout=30000)
            deadline = time.time() + a.timeout
            while time.time() < deadline:
                page.evaluate(ISOLATE_JS)
                canvas = page.query_selector("canvas[data-smoke-target]")
                if canvas is None:
                    reason = "no <canvas> on the page"
                else:
                    box = canvas.bounding_box()
                    if not box or box["width"] < 2 or box["height"] < 2:
                        reason = "canvas has no size (%s)" % box
                    else:
                        last = canvas.screenshot()
                        reason = blank_reason(last)
                        if reason is None:
                            from PIL import Image
                            fw, fh = Image.open(io.BytesIO(last)).size  # the frame judged, not an earlier box
                            print("ok first non-blank frame after %.1fs (judged frame %dx%d)"
                                  % (a.timeout - (deadline - time.time()), fw, fh))
                            break
                time.sleep(1.0)
            browser.close()
    finally:
        srv.shutdown()
    if a.shot and last:
        open(a.shot, "wb").write(last)
    if reason is not None:
        tail = (" | page errors: " + " / ".join(errors[-3:])) if errors else ""
        return fail("no non-blank frame in %.0fs: %s%s" % (a.timeout, reason, tail))
    print("WEB SMOKE PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
