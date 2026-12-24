#!/usr/bin/env python3
"""No-spend check of the paid model comparison (.github/workflows/dm_compare.yml).

Fresh-eyes review of 7ac1894 (Dec 21 2026): the paid job must sit behind a Duff-only approval
boundary on every entry point, and an unapproved request must not reach it. This proves the shape
without keys, without GitHub and without spending:
  1. Triggers are only a PR label and a manual run (no push, schedule or other event).
  2. Only the `compare` job mentions secrets; it needs `gate` and runs in the `dm-paid`
     environment (GitHub holds it there until a required reviewer approves).
  3. The `gate` job's own script, run here against a fake `gh`, stops (exit 1) when dm-paid is
     missing, unreadable, or has anyone but Duff as a required reviewer, and passes only when Duff is
     the one and only reviewer (Vig's review of c9634a9: it used to count reviewers, not check who).
Usage: python3 tools/test_dm_compare_gate.py   -> last line DM COMPARE GATE PASS
"""
import json, os, subprocess, sys, tempfile
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parent.parent
WF = ROOT / ".github/workflows/dm_compare.yml"
bad = []


def check(ok, what):
    print(("ok   " if ok else "FAIL ") + what)
    if not ok:
        bad.append(what)


wf = yaml.safe_load(WF.read_text())
events = wf[True]                                    # PyYAML reads the unquoted "on" key as True
check(set(events) == {"pull_request", "workflow_dispatch"}, "only a PR label or a manual run can ask")
check(events["pull_request"] == {"types": ["labeled"]}, "the PR path is the labeled event only")
check(wf.get("permissions") == {"contents": "read"}, "workflow token is read-only by default")
jobs = wf["jobs"]
check(set(jobs) == {"gate", "compare"}, "two jobs: gate, compare")
gate, paid = jobs.get("gate", {}), jobs.get("compare", {})
check("secrets." not in yaml.safe_dump(gate), "the gate job never touches a secret")
for name, job in jobs.items():
    if name != "compare":
        check("secrets." not in yaml.safe_dump(job), f"{name}: no secrets")
check(paid.get("environment") == "dm-paid", "the paid job runs in the dm-paid environment (waits for Approve)")
check(paid.get("needs") in ("gate", ["gate"]), "the paid job needs the gate")
check("if" not in paid, "the paid job has no condition of its own that could skip past the gate")
check("run-dm-compare" in str(gate.get("if", "")) and "workflow_dispatch" in str(gate.get("if", "")), "the gate only answers the label or a manual run")
check(gate.get("permissions") == {"actions": "read"}, "the gate token can only read")

check(gate["steps"][0]["env"].get("DUFF") == "duffpowell-commits", "the gate names Duff's own login")

# 3. Run the gate's script against a fake gh.
script = gate["steps"][0]["run"]
DUFF = {"type": "User", "reviewer": {"login": "duffpowell-commits"}}
OTHER = {"type": "User", "reviewer": {"login": "someone-else"}}
TEAM = {"type": "Team", "reviewer": {"slug": "duffpowell-commits", "name": "duffpowell-commits"}}


def env_with(*rules):
    """What GitHub answers for the environment, as a fake `gh` that prints it."""
    return "cat <<'JSON'\n" + json.dumps({"name": "dm-paid", "protection_rules": list(rules)}) + "\nJSON"


def asks(*people):
    return {"type": "required_reviewers", "reviewers": list(people)}


CASES = [
    ("no dm-paid environment", "echo 'Not Found' >&2; exit 1", 1),
    ("no protection rules", env_with(), 1),
    ("only a wait timer", env_with({"type": "wait_timer", "wait_timer": 5}), 1),
    ("an empty reviewer list", env_with(asks()), 1),
    ("someone else as the only reviewer", env_with(asks(OTHER)), 1),
    ("Duff and someone else", env_with(asks(DUFF, OTHER)), 1),
    ("someone else, then Duff", env_with(asks(OTHER, DUFF)), 1),
    ("Duff in one rule and someone else in a second", env_with(asks(DUFF), asks(OTHER)), 1),
    ("a team, even one named like Duff", env_with(asks(TEAM)), 1),
    ("Duff and a team", env_with(asks(DUFF, TEAM)), 1),
    ("a login that only starts like Duff's", env_with(asks({"type": "User", "reviewer": {"login": "duffpowell-commits2"}})), 1),
    ("a reviewer with no login", env_with(asks({"type": "User", "reviewer": {}})), 1),
    ("an answer that isn't JSON", "echo '<html>busy</html>'", 1),
    ("an empty answer", "true", 1),
    ("Duff as the only reviewer", env_with(asks(DUFF)), 0),
    ("Duff as the only reviewer, plus a wait timer", env_with({"type": "wait_timer", "wait_timer": 5}, asks(DUFF)), 0),
]
for what, fake, want in CASES:
    with tempfile.TemporaryDirectory() as d:
        gh = Path(d) / "gh"
        gh.write_text("#!/bin/sh\n" + fake + "\n")
        gh.chmod(0o755)
        env = {**os.environ, "PATH": d + os.pathsep + os.environ["PATH"], "GH_TOKEN": "fake", "REPO": "o/r", "DUFF": str(gate["steps"][0]["env"].get("DUFF", ""))}
        rc = subprocess.run(["bash", "-e", "-c", script], env=env, capture_output=True, text=True).returncode
    check(rc == want, f"gate, dm-paid with {what}: exit {rc} (want {want})")

print("DM COMPARE GATE PASS" if not bad else f"DM COMPARE GATE FAILED: {len(bad)}")
sys.exit(1 if bad else 0)
