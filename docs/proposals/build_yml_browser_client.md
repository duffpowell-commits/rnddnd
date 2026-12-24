# One CI step so the APK carries the browser client (APPLIED in review round 1)

**Status:** Duff said yes on Dec 20 2026, 1:10 PM CT ("Add the CI step so the APK carries the
browser client"). The two additions below are now in `.github/workflows/build.yml`, Android job.
They have not run yet: that job stops at "Signing key" until `KEYSTONE_PASS` is added. Before the
yes, the build session's safety check had blocked the edit, so head `2f0b354` shipped without it.

**Why it is needed.** With no internet in the room, an iPhone or a TV browser can only get the
game from the host phone. `scripts/rnd_http.gd` serves `res://webclient/` for that. The folder is
build output, so CI has to put it into the APK. Until it does: the APK hosts, phones with the app
find the table by themselves, and the join screen shows the Wi-Fi code only (it says the link needs
the installed build). An iPhone cannot join a table hosted by that APK.

**The change (Android job only, two additions):**

1. After the `Import` step and before `Export Android APK`:

```yaml
      - name: Browser client for same-room guests (rnddnd)
        run: |
          mkdir -p webclient
          godot --headless --path . --export-release "Web" webclient/index.html 2>&1 | tee web_export.log
          test -f webclient/index.html && test -f webclient/index.wasm && test -f webclient/index.pck
          ls -la webclient
```

2. At the end of the `Export Android APK` step's script, so a build without it fails loudly:

```sh
          unzip -l build/android/$APK | grep -E "webclient/index\.(html|wasm|pck|js)" | tee webclient_in_apk.txt
          [ "$(wc -l < webclient_in_apk.txt)" -ge 4 ] || { echo "::error::APK does not carry the browser client"; exit 1; }
```

Already in this PR and harmless without the step: the Android preset's include filter has
`webclient/*`, the Web preset excludes it, and `.gitignore` keeps it out of the repo.

**Cost:** about 1-2 more minutes in the Android job and roughly 45 MB more inside the APK before
compression (measured locally: index.wasm 32.0 MB, index.pck 14.7 MB). No money.

**Not verified:** that Godot's Android export packs non-resource files from the include filter the
way the web export does. The second addition is there to prove it on the first run.
