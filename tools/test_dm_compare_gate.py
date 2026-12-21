#!/usr/bin/env python3
"""No-spend check of the paid model comparison (.github/workflows/dm_compare.yml).

Fresh-eyes review of 7ac1894 (Dec 21 2026): the paid job must sit behind a Duff-only approval
boundary on every entry point, and an unapproved request must not reach it. This proves the shape
without keys, without GitHub and without spending:
  1. Triggers are only a PR label and a manual run (no push, schedule or other event).
  2. Only the `compare` job mentions secrets; it needs `gate` and runs in the `dm-paid`
     environment (GitHub holds it there until a required reviewer approves).
  3. The `gate` job's own script, run here against a fake `gh`, stops (exit 1) when dm-paid is
     missing, unreadable or has no required reviewer, and passes only when it has one.
Usage: python3 tools/test_dm_compare_gate.py   -> last line DM COMPARE GATE PASS
"""
import os, subprocess, sys, tempfile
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

# 3. Run the gate's script against a fake gh.
script = gate["steps"][0]["run"]
CASES = [
    ("no dm-paid environment", "echo 'Not Found' >&2; exit 1", 1),
    ("dm-paid with no protection rules", "echo '{\"name\":\"dm-paid\",\"protection_rules\":[]}'", 1),
    ("dm-paid with only a wait timer", "echo '{\"protection_rules\":[{\"type\":\"wait_timer\",\"wait_timer\":5}]}'", 1),
    ("dm-paid with an empty reviewer list", "echo '{\"protection_rules\":[{\"type\":\"required_reviewers\",\"reviewers\":[]}]}'", 1),
    ("dm-paid with Duff as required reviewer", "echo '{\"protection_rules\":[{\"type\":\"required_reviewers\",\"reviewers\":[{\"type\":\"User\",\"reviewer\":{\"login\":\"duffpowell-commits\"}}]}]}'", 0),
]
for what, fake, want in CASES:
    with tempfile.TemporaryDirectory() as d:
        gh = Path(d) / "gh"
        gh.write_text("#!/bin/sh\n" + fake + "\n")
        gh.chmod(0o755)
        env = {**os.environ, "PATH": d + os.pathsep + os.environ["PATH"], "GH_TOKEN": "fake", "REPO": "o/r"}
        rc = subprocess.run(["bash", "-e", "-c", script], env=env, capture_output=True, text=True).returncode
    check(rc == want, f"gate with {what}: exit {rc} (want {want})")

print("DM COMPARE GATE PASS" if not bad else f"DM COMPARE GATE FAILED: {len(bad)}")
sys.exit(1 if bad else 0)
