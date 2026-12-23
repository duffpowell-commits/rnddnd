#!/usr/bin/env python3
"""Cold-close check for the web build (Vig's play test of build 67, Dec 23 2026: a skeleton was killed,
the browser was closed a few seconds later, and CONTINUE brought the skeleton back).

Usage: python3 tools/web_cold_close.py WEB_DIR
Last line: WEB COLD CLOSE PASS, or WEB COLD CLOSE FAIL: <reason> with exit 1.

The real export in real Chromium with a real profile folder. The game fights until a skeleton falls, at
4 frames a second (scripts/cold_close.gd), prints what it saved, and one second later every browser
process is killed with SIGKILL: no goodbye, like a phone out of memory. A new browser on the same
profile must find the same save. A cleared save must stay cleared: after a plain clear, after one whose
IndexedDB transaction the browser aborts, and (given time for Godot's slower copy) after one that the
browser's own store never takes at all.

Chromium: $CHROME_BIN or the one on PATH, as in web_smoke.py. Needs: pip install playwright.
"""
import functools, http.server, os, shutil, subprocess, sys, tempfile, threading, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from web_smoke import Quiet, chrome

GRACE_S = 1.0                             # a move is safe this long after it was made
SLOW_S = 15.0                             # and this long when only Godot's own copy is left to carry it
VISITS = [("--cold-win", GRACE_S), ("--cold-clear", GRACE_S),
          ("--cold-win", GRACE_S), ("--cold-clear-aborted", GRACE_S),
          ("--cold-win", GRACE_S), ("--cold-clear-refused", SLOW_S)]
ARGS = ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist", "--no-sandbox"]


class Page(Quiet):
    """index.html with command line flags for the game: /index.html?flag=--cold-win"""

    def do_GET(self):
        path, _, query = self.path.partition("?")
        if path != "/index.html":
            return super().do_GET()
        html = open(os.path.join(self.directory, "index.html"), encoding="utf-8").read()
        want = '"args":[]'
        assert want in html, "index.html has no %s to fill in" % want
        body = html.replace(want, '"args":["--","%s"]' % query.partition("=")[2]).encode()
        self.send_response(200)
        self.send_header("content-type", "text/html; charset=utf-8")
        self.send_header("content-length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def visit(base, profile, flag, prefix, kill_after=None, timeout=150):
    """Open the game with one flag and return what it printed after `prefix`. kill_after: seconds until SIGKILL."""
    from playwright.sync_api import sync_playwright
    with sync_playwright() as p:
        ctx = p.chromium.launch_persistent_context(profile, executable_path=chrome(), headless=True, args=ARGS,
                                                   viewport={"width": 540, "height": 960})
        page = ctx.pages[0] if ctx.pages else ctx.new_page()
        said = []
        page.on("console", lambda m: said.append(m.text))
        page.goto("%s?flag=%s" % (base, flag), wait_until="load", timeout=60000)
        end = time.time() + timeout
        got = None
        while got is None and time.time() < end:
            page.wait_for_timeout(50)
            got = next((t for t in said if t.startswith(prefix)), None)
        if got is None:
            raise RuntimeError("%s printed nothing in %ds; last words: %s" % (flag, timeout, said[-4:]))
        if kill_after is not None:
            time.sleep(kill_after)
            subprocess.run(["pkill", "-KILL", "-f", profile], check=False)
        try:
            ctx.close()
        except Exception:
            pass                                                # it was killed: that is the point
    if kill_after is not None:
        time.sleep(1.0)
        for f in ("SingletonLock", "SingletonCookie", "SingletonSocket"):
            try:
                os.unlink(os.path.join(profile, f))
            except OSError:
                pass
    return got[len(prefix):].strip()


def main():
    web = sys.argv[1]
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Page, directory=web))
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    base = "http://127.0.0.1:%d/index.html" % srv.server_address[1]
    profile = tempfile.mkdtemp(prefix="coldclose-")
    try:
        for flag, grace in VISITS:
            saved = visit(base, profile, flag, "COLD CLOSE", kill_after=grace)
            found = visit(base, profile, "--cold-read", "COLD READ")
            print("%s: saved [%s], after a cold close [%s]" % (flag, saved, found), flush=True)
            if "FAILED" in saved or (flag == "--cold-win" and "skeletons down 1" not in saved):
                print("WEB COLD CLOSE FAIL: the fight never got to a fallen skeleton: " + saved)
                return 1
            if found != saved:
                print("WEB COLD CLOSE FAIL: %s was saved, but the next visit found %s" % (saved, found))
                return 1
    except Exception as e:
        print("WEB COLD CLOSE FAIL: %s" % e)
        return 1
    finally:
        srv.shutdown()
        shutil.rmtree(profile, ignore_errors=True)
    print("WEB COLD CLOSE PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
