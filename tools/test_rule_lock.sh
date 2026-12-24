#!/bin/sh
# Tests tools/rule_lock.py (which PR changes count as rule changes) and guard.py rule 6 (agents
# never add the duff-ok label), in a throwaway local repo. Never touches GitHub.
# Usage: tools/test_rule_lock.sh   -> last line RULE LOCK PASS (or RULE LOCK FAIL)
# Why (Nov 24, 2026): a lock nobody has seen fail can't be trusted.
SRC=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); cd "$T" || exit 1
export GIT_AUTHOR_NAME=lock-test GIT_AUTHOR_EMAIL=lock@test GIT_COMMITTER_NAME=lock-test GIT_COMMITTER_EMAIL=lock@test
git init -q . && mkdir -p standards scripts
printf '# Game\n\n## Where things stand\n- M1 done\n\n## Hard rules\n- no ads\n' > CLAUDE.md
echo "rule" > standards/00-core.md; echo "code" > scripts/game.gd
git add -A && git commit -qm base && BASE=$(git rev-parse HEAD)
FAILS=0
expect() {  # expect <want exit> <label>
  OUT=$(python3 "$SRC/tools/rule_lock.py" "$BASE" HEAD); RC=$?
  if [ "$RC" = "$1" ]; then echo "PASS $2"; else echo "FAIL $2 (exit $RC: $OUT)"; FAILS=$((FAILS+1)); fi
  git reset -q --hard "$BASE"
}
echo "more code" >> scripts/game.gd; git commit -qam code; expect 0 "code change is not a rule change"
sed -i 's/M1 done/M2 done/' CLAUDE.md; git commit -qam handoff; expect 0 "CLAUDE.md handoff section is free"
sed -i 's/no ads/ads ok/' CLAUDE.md; git commit -qam rules; expect 1 "CLAUDE.md rules section is locked"
echo "new" >> standards/00-core.md; git commit -qam std; expect 1 "standards/ is locked"
echo "x" > AGENTS.md; git add AGENTS.md; git commit -qm agents; expect 1 "AGENTS.md is locked"
git mv standards/00-core.md docs-old.md; git commit -qm move; expect 1 "moving a file out of standards/ is locked"
sed -i '1i @EXTRA_RULES.md' CLAUDE.md; git commit -qam imp; expect 1 "CLAUDE.md top (@imports) is locked"
printf '\n## Hard rules\n- second\n' >> CLAUDE.md; git commit -qam dup; expect 1 "a repeated rules heading is locked too"
OUT=$(python3 "$SRC/tools/rule_lock.py" deadbeef HEAD 2>/dev/null); RC=$?
if [ "$RC" = 2 ]; then echo "PASS a bad base fails closed (exit 2)"; else echo "FAIL a bad base fails closed (exit $RC)"; FAILS=$((FAILS+1)); fi
git checkout -q -b side; echo "code" >> scripts/game.gd; git commit -qam side
git checkout -q -; echo "main rule" >> standards/00-core.md; git commit -qam mainrule; NEWBASE=$(git rev-parse HEAD)
OUT=$(python3 "$SRC/tools/rule_lock.py" "$NEWBASE" side); RC=$?
if [ "$RC" = 0 ]; then echo "PASS a rule change already on main doesn't flag a code PR"; else echo "FAIL main's rule change flagged a code PR ($OUT)"; FAILS=$((FAILS+1)); fi
git reset -q --hard "$BASE"
guard() {  # guard <want exit> <label> <json>
  echo "$3" | python3 "$SRC/.claude/hooks/guard.py" 2>/dev/null; RC=$?
  if [ "$RC" = "$1" ]; then echo "PASS $2"; else echo "FAIL $2 (exit $RC)"; FAILS=$((FAILS+1)); fi
}
guard 2 "guard blocks gh adding duff-ok" '{"tool_name":"Bash","tool_input":{"command":"gh pr edit 5 --add-label duff-ok"}}'
guard 2 "guard blocks an MCP call setting duff-ok" '{"tool_name":"mcp__github__issue_write","tool_input":{"labels":["bug","duff-ok"]}}'
guard 0 "guard lets other labels through" '{"tool_name":"mcp__github__issue_write","tool_input":{"labels":["bug"]}}'
guard 2 "guard blocks DUFF-OK in any case" '{"tool_name":"Bash","tool_input":{"command":"gh pr edit 5 --add-label DUFF-OK"}}'
guard 2 "guard blocks duff-ok inside a label string" '{"tool_name":"mcp__github__issue_write","tool_input":{"labels":"bug,duff-ok"}}'
guard 2 "guard blocks a POST to the labels API" '{"tool_name":"Bash","tool_input":{"command":"gh api -X POST repos/o/r/issues/5/labels -f labels[]=duff-ok"}}'
guard 0 "guard lets a read of label history through" '{"tool_name":"Bash","tool_input":{"command":"gh api repos/o/r/issues/5/events | grep duff-ok"}}'
cd / && rm -rf "$T"

# The workflow step itself (.github/workflows/rule_lock.yml), run in a sandbox the way Actions runs it
# (bash -eo pipefail, gh stubbed). The judge must be main's, resolved from the main branch: not the
# PR base (Codex review of 9fd6e7a: a stacked PR's base is its parent branch, which can carry a
# different judge) and never the checked-out tree. No main judge = fail closed.
STEP=$(mktemp)
if ! python3 - "$SRC/.github/workflows/rule_lock.yml" > "$STEP" <<'PYEOF'
import sys, yaml
d = yaml.safe_load(open(sys.argv[1]))
print([s for s in d["jobs"]["lock"]["steps"] if s.get("name", "").startswith("Find rule changes")][0]["run"])
PYEOF
then echo "FAIL can't extract the rule-lock step from rule_lock.yml"; FAILS=$((FAILS+1)); fi
LOOSE='import sys\nprint("%s")\nsys.exit(0)\n'  # a judge that never finds anything
W=$(mktemp -d)
sandbox() {  # sandbox <main has judge: yes|no> <parent judge: loose|none> <PR change: rule|code>
  rm -rf "$W"/*; git init -q --bare "$W/origin.git"; git clone -q "$W/origin.git" "$W/seed" 2>/dev/null
  ( cd "$W/seed" && mkdir -p tools standards && echo rule > standards/00-core.md && echo code > game.gd
    [ "$1" = yes ] && cp "$SRC/tools/rule_lock.py" tools/rule_lock.py
    git add -A && git commit -qm main && git -c push.negotiate=false push -q origin HEAD:main
    git checkout -qb parent
    if [ "$2" = loose ]; then printf "$LOOSE" "STACKED-PARENT-JUDGE" > tools/rule_lock.py; else rm -f tools/rule_lock.py; fi
    git add -A && git commit -qm parent --allow-empty && git -c push.negotiate=false push -q origin parent
    git checkout -qb child
    # rule PRs also carry their own loosened judge in the tree (itself a rule change); a code-only PR
    # keeps the parent's loosened judge, so its tree still holds a judge the step must not use
    if [ "$3" = rule ]; then echo changed >> standards/00-core.md; printf "$LOOSE" "PR-TREE-JUDGE" > tools/rule_lock.py
    else echo more >> game.gd; fi
    git add -A && git commit -qm child && git -c push.negotiate=false push -q origin child )
  PBASE=$(git -C "$W/seed" rev-parse parent); PHEAD=$(git -C "$W/seed" rev-parse child)
  MAINSHA=$(git -C "$W/seed" rev-parse origin/main)
  git clone -q "$W/origin.git" "$W/run" 2>/dev/null && git -C "$W/run" checkout -q "$PHEAD"
  mkdir -p "$W/bin" "$W/tmp"; printf '#!/bin/sh\necho "$@" >> "$GHLOG"\n' > "$W/bin/gh"; chmod +x "$W/bin/gh"
}
runstep() {  # runs the extracted step in the PR checkout; sets OUT, RC, GH (stubbed gh calls), SUM
  : > "$W/gh.log"; : > "$W/summary"
  OUT=$(cd "$W/run" && env PATH="$W/bin:$PATH" GHLOG="$W/gh.log" GH_TOKEN=x REPO=o/r BASE="$PBASE" SHA="$PHEAD" \
        GITHUB_STEP_SUMMARY="$W/summary" RUNNER_TEMP="$W/tmp" bash --noprofile --norc -eo pipefail "$STEP" 2>&1); RC=$?
  GH=$(cat "$W/gh.log"); SUM=$(cat "$W/summary")
}
check() {  # check <label> <condition...>
  L=$1; shift
  if "$@"; then echo "PASS $L"; else echo "FAIL $L (rc $RC; gh: $GH; out: $(echo "$OUT" | tail -3 | tr '\n' ' '))"; FAILS=$((FAILS+1)); fi
}
has() { printf '%s' "$1" | grep -q -- "$2"; }
sandbox yes loose rule; runstep
check "workflow: stacked base with a different judge -> main's judge runs (RULE CHANGE)" \
  sh -c '[ "$0" = 0 ] && echo "$1" | grep -q "state=success" && echo "$1" | grep -q "RULE CHANGE" && ! echo "$2" | grep -q "STACKED-PARENT-JUDGE\|PR-TREE-JUDGE"' "$RC" "$GH" "$OUT"
check "workflow: summary names main's head as the judge's source" has "$SUM" "judge: tools/rule_lock.py @ main $MAINSHA"
check "workflow: the PR's own diff is judged (standards/00-core.md listed)" has "$OUT" "standards/00-core.md"
sandbox yes loose code; runstep
check "workflow: stacked code-only PR -> No rule changes (exit mapping unchanged)" \
  sh -c '[ "$0" = 0 ] && echo "$1" | grep -q "state=success" && echo "$1" | grep -q "No rule changes"' "$RC" "$GH"
sandbox no none rule; runstep
check "workflow: main without a judge fails closed, never the tree's judge" \
  sh -c '[ "$0" != 0 ] && echo "$1" | grep -q "state=failure" && echo "$1" | grep -q "judge unavailable" && ! echo "$2" | grep -q "PR-TREE-JUDGE"' "$RC" "$GH" "$OUT"
sandbox yes loose rule; git -C "$W/run" remote set-url origin "$W/no-such-origin.git"; git -C "$W/run" update-ref -d refs/remotes/origin/main; runstep
check "workflow: main unreachable fails closed" \
  sh -c '[ "$0" != 0 ] && echo "$1" | grep -q "state=failure" && ! echo "$2" | grep -q "STACKED-PARENT-JUDGE\|PR-TREE-JUDGE"' "$RC" "$GH" "$OUT"
rm -rf "$W" "$STEP"
if [ "$FAILS" = 0 ]; then echo "RULE LOCK PASS"; else echo "RULE LOCK FAIL"; exit 1; fi
