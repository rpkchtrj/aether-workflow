#!/usr/bin/env bash
# Doc checks. Prints "ok <ID> ..." / "not ok <ID> ...".
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/.." && pwd)
rc=0
ok() { echo "ok $1 $2"; }
nok() { echo "not ok $1 $2"; rc=1; }

# ---- T12 begin: plan-change implement flow keeps its invariants ----
cur=$(sed -n '/^## 5\. Revise/,$p' "$REPO/plugin/skills/plan-change/SKILL.md")
has() { printf '%s' "$cur" | grep -qF -- "$1"; }
if has 'Implement now?'; then ok T12 "approval asks 'Implement now?'"; else nok T12 "approval lacks 'Implement now?'"; fi
if [ -n "$cur" ] && ! printf '%s' "$cur" | grep -qE -- '-report(\.md|/)'; then
  ok T12 "implement flow writes no report files"
else
  nok T12 "implement flow mentions report files"
fi
if has '**Preflight, once.**' && has '**Fix, once.**' && ! has 'preflight again'; then
  ok T12 "one preflight run and one fix round"
else
  nok T12 "preflight is not limited to one run and one fix round"
fi
if ! grep -qE 'Done report|check 12|Reproduce|worktree add' "$REPO/plugin/skills/preflight/reviewer.md"; then
  ok T12 "preflight reviewer runs no code and no Done report check"
else
  nok T12 "preflight reviewer still runs code or checks the Done report"
fi
fin=$(printf '%s' "$cur" | sed -n '/^6\. \*\*Finish\*\*/p')
if printf '%s' "$fin" | grep -qF 'when the user reviews and says done' &&
   printf '%s' "$fin" | grep -qF 'acceptance criterion' &&
   [ "$(printf '%s' "$fin" | grep -bo 'acceptance criterion' | cut -d: -f1)" -lt "$(printf '%s' "$fin" | grep -bo 'set `status: done`' | cut -d: -f1)" ]; then
  ok T12 "acceptance criteria are checked after the user says done and before status: done"
else
  nok T12 "finish order is not: user done, acceptance check, status: done"
fi
if has 'built from **only** its unit row' && grep -qF 'ponytail' "$REPO/plugin/skills/plan-change/brief.md"; then
  ok T12 "large-mode workers get only their unit's brief and run ponytail"
else
  nok T12 "large-mode workers may get the whole plan, or skip ponytail"
fi
if has 'never add design or implementation guidance'; then ok T12 "worker prompts carry no coordinator design hints"; else nok T12 "worker prompts may carry coordinator design hints"; fi
pc="$REPO/plugin/skills/plan-change/SKILL.md"
if grep -qF 'base: <branch this change merges into>' "$pc" && grep -qF 'preflight/find-base.sh' "$pc"; then
  ok T12 "plan base is the merge target, found with find-base.sh"
else
  nok T12 "plan base may record the current branch"
fi
if grep -qF '## Observability' "$pc" && grep -qF 'the observability table (always; it is a must-ask)' "$pc" && grep -qF '**Observability**' "$REPO/plugin/skills/preflight/reviewer.md"; then
  ok T12 "observability is planned, always asked at the gate, and checked by preflight"
else
  nok T12 "observability is not a must-ask in plan-change or not checked by preflight"
fi
# ---- T12 end ----

# ---- T10 begin: the docs name every shipped skill and the install route ----
for d in "$REPO"/plugin/skills/*/; do
  s=$(basename "$d")
  if grep -qF "/aether-wfl:$s" "$REPO/WORKFLOW.md"; then
    ok T10 "WORKFLOW.md names /aether-wfl:$s"
  else
    nok T10 "WORKFLOW.md lacks /aether-wfl:$s"
  fi
done
if grep -qF 'install.sh' "$REPO/README.md"; then
  ok T10 "README.md mentions install.sh"
else
  nok T10 "README.md lacks install.sh"
fi
if grep -qF 'aether-wfl@aether' "$REPO/README.md"; then
  ok T10 "README.md mentions aether-wfl@aether"
else
  nok T10 "README.md lacks aether-wfl@aether"
fi
# ---- T10 end ----

exit "$rc"
