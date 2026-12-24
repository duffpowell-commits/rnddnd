"""Static regression checks for the starter's build and dev publication jobs."""
from pathlib import Path

import yaml


def main():
    workflow = yaml.safe_load(Path(".github/workflows/build.yml").read_text())
    events = workflow[True]  # PyYAML reads the unquoted "on" key as True.
    assert set(events) == {"push", "pull_request", "workflow_dispatch"}
    jobs = workflow["jobs"]
    publishers = {
        "publish_clip": ("renders", ["test"]),
        "publish_web": ("web", ["publish_clip", "web"]),
        "publish_apk": ("apk", ["publish_clip", "android"]),
    }
    for name, job in jobs.items():
        permissions = job.get("permissions", workflow.get("permissions"))
        if name == "receipt":  # Gate B receipt: may comment on the PR, PR events only, no contents write
            assert permissions == {"contents": "read", "pull-requests": "write"}, name
            assert job["if"] == "github.event_name == 'pull_request'"
            assert job["needs"] == ["web", "android"]
            continue
        if name not in publishers:
            assert permissions == {"contents": "read"}, name
            continue
        artifact, dependencies = publishers[name]
        assert job["needs"] == dependencies
        assert permissions == {"contents": "write"}
        assert job["if"] == "github.event_name != 'pull_request' && github.ref == 'refs/heads/main'"
        download, publish = job["steps"]
        assert download["uses"].startswith("actions/download-artifact@")
        assert set(download["with"]) == {"name", "path"}
        assert download["with"]["name"] == artifact
        assert "gh release upload" in publish["run"]
    assert set(jobs) == {"test", "web", "android", "receipt", *publishers}
    commands = jobs["publish_apk"]["steps"][-1]["run"].splitlines()
    uploads = [line for line in commands if "gh release upload" in line]
    assert len(uploads) == 2 and "$APK" in uploads[0] and "version.json" in uploads[1]
    # Gate B provenance (Codex review of 1b5d745, finding 1): PR jobs build the PR head itself, not
    # GitHub's synthetic merge commit; web + android verify and export the SHA they built from, and
    # the receipt refuses to label artifacts whose source isn't the PR head.
    pin = "${{ github.event.pull_request.head.sha || github.sha }}"
    for name in ("test", "web", "android", "receipt"):
        co = [st for st in jobs[name]["steps"] if str(st.get("uses", "")).startswith("actions/checkout")]
        assert co and all(st.get("with", {}).get("ref") == pin for st in co), "%s: checkout not pinned to the PR head" % name
    for name in ("web", "android"):
        assert jobs[name].get("outputs", {}).get("src") == "${{ steps.src.outputs.sha }}", "%s: no verified src output" % name
        src = [st for st in jobs[name]["steps"] if st.get("id") == "src"]
        assert src and "git rev-parse HEAD" in src[0]["run"] and '[ "$GOT" = "$WANT" ]' in src[0]["run"], name
    rrun = jobs["receipt"]["steps"][-2]["run"]
    assert '[ "$WEB_SRC" = "$HEAD_SHA" ] && [ "$APK_SRC" = "$HEAD_SHA" ]' in rrun, "receipt doesn't verify sources"
    # Brand checks must run on every change, Markdown-only included (Codex review of 1f5f357,
    # finding 1): brand.yml has no path filters on any trigger and is read-only.
    brand = yaml.safe_load(Path(".github/workflows/brand.yml").read_text())
    bev = brand[True]
    assert set(bev) >= {"push", "pull_request"}, "brand.yml must run on PRs and pushes"
    for ev, cfg in bev.items():
        cfg = cfg or {}
        assert not ({"paths", "paths-ignore"} & set(cfg)), "brand.yml %s has a path filter" % ev
    assert brand["permissions"] == {"contents": "read"}
    runs = " ".join(st.get("run", "") for st in brand["jobs"]["brand"]["steps"])
    assert "tools/test_brand_lint.sh" in runs and "tools/brand_lint.py all" in runs
    print("BUILD PERMISSIONS PASS")


if __name__ == "__main__":
    main()
