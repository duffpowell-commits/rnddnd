# Web build in a browser at iPhone size (builder check, Dec 21 2026)

**What this is:** the Web export of this branch (Godot 4.8-stable, `web_nothreads_release`, built
on the build box, not by CI), served over plain http and driven by Playwright in **Chromium** with
the `iPhone 14` device profile (390x664 viewport, touch events, iPhone user agent), software WebGL.
`run.cjs` is the driver. Taps were sent as touches at screen points.

**What it shows:** the build boots, the fonts load, the title, solo lobby, opening card and the
first-person view (torch, sword, control deck, off-axis view) all draw, touch works end to end
through PLAY SOLO -> pick a DM -> START -> TORCH, and the page logged 0 errors.

**What it is NOT:** Safari, WebKit, or a phone. Chromium with a phone-shaped window is not an
iPhone. It does not show sound, performance, or joining a table from the host phone's own web
server. The pixelated 3D is the LOW graphics tier the game picks on software rendering.
"A working iOS web build" in the done list still needs Brittany's iPhone.
