#!/bin/sh
# Exercise the real PR event reader and Git ranges without network access.
set -eu
cd "$(dirname "$0")/.."
lint="$PWD/tools/gate_c.py"
repo=$(mktemp -d)
trap 'rm -rf "$repo"' EXIT
cd "$repo"
git init -q -b main
git config user.name Fixture
git config user.email fixture@example.invalid
commit() {
    echo test >> "$1"
    git add -- "$1"
    git commit -qm "$2"
}
commit game.gd "M0 foundation checkpoint"
git checkout -qb feature
commit game.gd "M1 core loop"
commit game.gd "M7 release candidate"
git checkout -q main
commit M8.md "M8 on base only"
git checkout -q feature
export GITHUB_EVENT_PATH="$repo/event.json"
check() {
    printf '{"pull_request":{"title":"%s","body":%s,"base":{"sha":"%s"},"head":{"sha":"%s"}}}' \
        "$1" "$2" "$(git rev-parse main)" "$(git rev-parse HEAD)" > event.json
    rc=0
    out=$(python3 "$lint" 2>&1) || rc=$?
    if [ "$rc" != "$3" ] || { [ "$4" = "^$" ] && [ -n "$out" ]; } || ! printf '%s\n' "$out" | grep -Eq "$4"; then
        echo "FAIL $1 / $2 (exit $rc): $out"
        exit 1
    fi
    echo "PASS $1 / $2"
}
check 'M0 foundation checkpoint' null 1 'claimed M0.*delivered M7'
check 'M0 foundation checkpoint' '"M7 candidate"' 1 'claimed M0.*delivered M7'
check 'M1-M7 candidate' null 0 'GATE C PASS'
check 'Gameplay updates' '"Fix M70x and candidateList"' 0 '^$'
check 'Gameplay updates' '"Milestone 3"' 1 'claimed M3.*delivered M7'
check 'Checkpoint' null 1 'claimed checkpoint.*delivered candidate'
check 'm8' null 1 'claimed M8.*delivered M7'
commit m9_scope.gd "Extend scope"
check 'M7' null 1 'claimed M7.*delivered M9'

git checkout -qb respawn main
commit game.gd "M2 boss fight"
commit game.gd "Add checkpoint respawn"
check 'M2 release candidate' null 0 'GATE C PASS'
commit checkpoint.gd "Add respawn path"
check 'M2 release candidate' null 0 'GATE C PASS'
check 'Rest 2 m 30 s' null 0 '^$'
check 'M1-7 candidate' null 1 'claimed M7.*delivered M2'
check 'Gameplay updates' '"Milestones 1-7"' 1 'claimed M7.*delivered M2'
commit m7_checkpoint.gd "Milestones 1-7"
check 'M1-7 candidate' null 1 'claimed candidate.*delivered checkpoint'
check 'Milestones 1-7' null 0 'GATE C PASS'
echo "GATE C SELFTEST PASS"
