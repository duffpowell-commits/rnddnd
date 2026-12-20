#!/usr/bin/env python3
"""Universal check 1: signing completeness + fail-closed unlock (Torque work order, Dec 16 2026).

Usage: python3 tools/check_signing.py [SIGNING_DIR]   (default: signing)
Last line: SIGNING CHECK PASS, or SIGNING CHECK FAIL: <reason> with exit 1.

Fails when SIGNING_DIR lacks any of:
  - an encrypted keystore  (*.keystore.enc, non-empty)
  - its SHA-256 pin        (same stem + .sha256, holding one AA:BB:...:FF fingerprint, 32 pairs)
  - unlock.sh
or when unlock.sh can exit 0 with the key password secret (KEYSTONE_PASS) absent, empty or blank.
That last case is the hunter pattern: no secret -> a throwaway key -> an APK that can never update
an installed copy. It must be impossible, so unlock.sh has to fail closed.

How the fail-closed probe stays safe: unlock.sh runs on a COPY of the directory in a temp repo,
with `keytool`, `curl` and `wget` replaced by stubs that only record they were called and exit 0.
So no key is ever generated, nothing is fetched, and a script that would have made a throwaway key
"succeeds" against the stubs and is caught.
"""
import os, re, shutil, subprocess, sys, tempfile

FP = re.compile(r"^[0-9A-F]{2}(:[0-9A-F]{2}){31}$")
STUB = "#!/bin/sh\necho \"$(basename \"$0\") $*\" >> \"$STUB_LOG\"\nexit 0\n"
PROBES = {"unset": None, "empty": "", "blank": " \t\n"}


def fail(msg):
    print("SIGNING CHECK FAIL: " + msg)
    return 1


def main(argv):
    sdir = argv[1] if len(argv) > 1 else "signing"
    if not os.path.isdir(sdir):
        return fail("%s/ is missing" % sdir)
    encs = sorted(f for f in os.listdir(sdir) if f.endswith(".keystore.enc"))
    if not encs:
        return fail("no encrypted keystore (*.keystore.enc) in %s/" % sdir)
    enc = encs[0]
    if os.path.getsize(os.path.join(sdir, enc)) == 0:
        return fail("%s is empty" % enc)
    pin = enc[: -len(".keystore.enc")] + ".sha256"
    pin_path = os.path.join(sdir, pin)
    if not os.path.isfile(pin_path):
        return fail("no SHA-256 pin %s for %s" % (pin, enc))
    fp = open(pin_path).read().strip()
    if not FP.match(fp):
        return fail("%s is not one SHA-256 fingerprint (AA:BB:..., 32 pairs): %r" % (pin, fp[:60]))
    if not os.path.isfile(os.path.join(sdir, "unlock.sh")):
        return fail("no unlock.sh in %s/" % sdir)
    print("ok files: %s, %s (%s...), unlock.sh" % (enc, pin, fp[:11]))

    for label, value in PROBES.items():
        tmp = tempfile.mkdtemp(prefix="sigcheck-")
        try:
            shutil.copytree(sdir, os.path.join(tmp, "signing"))
            stubs = os.path.join(tmp, "stubs")
            os.mkdir(stubs)
            for tool in ("keytool", "curl", "wget"):
                p = os.path.join(stubs, tool)
                open(p, "w").write(STUB)
                os.chmod(p, 0o755)
            env = {k: v for k, v in os.environ.items() if k != "KEYSTONE_PASS"}
            env["PATH"] = stubs + os.pathsep + env.get("PATH", "")
            env["STUB_LOG"] = os.path.join(tmp, "stub.log")
            env["HOME"] = tmp
            if value is not None:
                env["KEYSTONE_PASS"] = value
            r = subprocess.run(["bash", os.path.join(tmp, "signing", "unlock.sh")], cwd=tmp, env=env,
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60, text=True)
            calls = open(env["STUB_LOG"]).read() if os.path.exists(env["STUB_LOG"]) else ""
            made = [f for f in os.listdir(tmp) if f.endswith((".keystore", ".jks"))]
            if r.returncode == 0:
                why = "keytool asked to generate a key" if "-genkey" in calls else "it exited 0"
                return fail("unlock.sh succeeds with KEYSTONE_PASS %s (%s; output: %s)"
                            % (label, why, " | ".join(r.stdout.strip().splitlines()[-3:])))
            if made:
                return fail("unlock.sh left %s behind with KEYSTONE_PASS %s" % (made, label))
            print("ok fail-closed: KEYSTONE_PASS %s -> exit %d" % (label, r.returncode))
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
    print("SIGNING CHECK PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
