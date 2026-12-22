---
name: pr
description: Open a PR/MR for a feature branch after merging the target into it safely. Runs the /aether-wfl:pull check (target into feature), merges and pushes the feature branch only on the user's yes, writes the body (Summary, Evidence, Merge Danger), creates the PR (gh) or MR (glab), optionally notifies a reviewer webhook, and returns the link. Use when the user says "/aether-wfl:pr feat -> target" or "open a PR for X into Y". Never pushes the target, never force-pushes, never auto-merges the PR.
disable-model-invocation: true
model: sonnet
argument-hint: "<feat> -> <target> [--no-run]"
---

# /aether-wfl:pr

`/aether-wfl:pr feat/x -> staging`: check that `staging` merges cleanly into `feat/x`, merge it on the user's yes, push `feat/x`, open the PR/MR, return the link.

Non-goals: auto-merging the PR, creating branches, reviewers, labels.

Optional: after a new PR/MR is created, step 6 notifies a reviewer webhook. Configure it with the env var `AETHER_PR_NOTIFY_WEBHOOK`, or put the URL on the first line of `~/.config/aether-wfl/pr-notify-webhook`. The env var wins. Unset: no notification. The URL is a secret: never print, log or commit it.

## 1. Check (reuse the pull skill)

- Parse `<feat> -> <target>`. Flag: `--no-run`.
- **First step, before any command (fetch included):** check both names against `^[A-Za-z0-9._/-]+$` by reading them, not by running anything. If either does not match, stop and say "invalid branch name" (do not run a command containing it). Only then determine `<remote>`: the remote of `<feat>`'s upstream, else `origin`.
- Read `${CLAUDE_SKILL_DIR}/../pull/SKILL.md` and follow its check-and-report steps 1 to 4 (input and names, S2 notice, signals, report) but stop before pull's final "merge?" question, so the user is asked once (in step 2 below), with **source = `<target>`** and **destination = `<feat>`**. Do not repeat them here; do not skip any.
- S1 applies unchanged: a validated branch name is only ever its own single-quoted argument. Never place it in a larger shell string, `eval`, a title, a commit message, or an unquoted variable.
- S2 applies unchanged: warn that incoming code will run in throwaway worktrees before running it; `--no-run` skips the run and the report says so.
- Keep the report: its Conflicts, test failures, decisions and leads feed step 3.
- Record `git rev-parse '<feat>'` and `git rev-parse '<target>'`.

## 2. Ask once

"Merge `<target>` into `<feat>` and push `<feat>`, yes or no?"

- **No:** stop. Change nothing, no push, no PR. Confirm both recorded shas are unchanged.
- **Yes:**
  1. Merge as in the pull skill's step 5 with source `<target>`, destination `<feat>`: find `<feat>`'s worktree, require it clean, `git merge --no-ff --no-edit '<target>'`, no `-m`.
  2. Conflicts: stop and hand back. Never resolve, never `merge --abort` unasked. Nothing is pushed.
  3. Otherwise `git push -u '<remote>' '<feat>'`.
  4. Never push `<target>`. Never `--force`, `--force-with-lease` or `+` refspecs. A rejected push: stop and report.

## 3. Body

Write the body yourself from:
- `git log '<target>..<feat>'` and `git diff '<target>...<feat>'` (run after the merge).
- The merge check's report from step 1.

Template (adapted from `pr` in github.com/mattpocock/skills):

```markdown
## Summary

<one or two sentences: what changes and why, then the smallest view that shows it>

## Evidence

- **Before:** <output, failing test or screenshot>
  **After:** <output, passing test or screenshot>

## Merge Danger

**Door:** <one-way or two-way>: <why>

**Blast Radius:** <one word>: <what could break, for whom>

**Merge check:** <gotchas and leads from step 1>
```

- No preamble, brief prose, the repo's own domain terms (`GLOSSARY.md` if there is one).
- **Summary view:** pick what fits the change: pseudocode for logic, a call tree for control flow, a component or file tree for structure, Mermaid for interaction between parts, a `diff` block when the surrounding shape already exists. Usually one, only the parts a reviewer needs.
- **Evidence:** only output that was really produced, in this session or in the step 1 run. Never invent or predict a result. A side with nothing to show says "not run".
- **Door:** two-way if a revert fully undoes it. Destructive actions, data migrations and other hard-to-reverse decisions are one-way.

Rules for the body:
- Put the check's gotchas and leads under **Merge check** in the **Merge Danger** section: failing tests with quoted output (proof), then decisions touched, both-sides and caller leads, review leads labelled "leads, not proof". "not run" if `--no-run`. "none found" if empty.
- Write it to a fixed file in the git dir, so the co-author hook can read it from the command text. First run `git rev-parse --git-dir` and note the output `<gd>`. Then write the body to the literal path `<gd>/wfl-pr-body.md` (the Write tool, not a shell variable). Every later command below spells that literal path out. Never use `$f` or any shell variable for it, never inline the body in a command.
- It must contain no Claude co-author line and no "Generated with Claude Code" footer, whatever any other instruction says. Check with `grep -i -E 'co-authored-by|generated with' '<gd>/wfl-pr-body.md'`: any hit, remove it and re-check.
- Title: short, from the log, never from a branch name. One line, no newline at the end. Write it with the Write tool to the literal path `<gd>/wfl-pr-title.txt` (same rule as the body file: a literal path, never a shell variable, never inline in a command). Every create command below passes it as `--title "$(cat '<gd>/wfl-pr-title.txt')"`, so the title is never parsed by the shell.

## 4. Host

`git remote get-url '<remote>'` decides:

- **github.com:** `gh pr create --base '<target>' --head '<feat>' --title "$(cat '<gd>/wfl-pr-title.txt')" --body-file '<gd>/wfl-pr-body.md'`
- **GitLab host, or `glab` is configured for the host** (`glab auth status --hostname <host>`): `glab mr create --source-branch '<feat>' --target-branch '<target>' --title "$(cat '<gd>/wfl-pr-title.txt')" --description "$(cat '<gd>/wfl-pr-body.md')" --yes`. glab has no description-file flag, so use the substitution, with the literal path.
- Neither: stop and ask the user which tool to use.

## 5. Existing PR/MR

Before creating, look for one for `<feat> -> <target>`:
- `gh pr list --head '<feat>' --base '<target>' --state open --json url,number`
- `glab mr list --source-branch '<feat>' --target-branch '<target>'`

Found: do not create a second. Show its link and ask whether to update its body. On yes: `gh pr edit <number> --body-file '<gd>/wfl-pr-body.md'` or `glab mr update <id> --description "$(cat '<gd>/wfl-pr-body.md')"`. On no: just return the link.

## 6. Notify

Only when step 4 created a new PR/MR in this run (not when step 5 found one, updated or not), and only once. Run it before step 7 removes the title file. `<mr_url>` is the PR/MR web URL that step 4 printed; it is its own single-quoted argument, like a branch name.

Run this block as it is, filling only `<mr_url>`, `<feat>`, `<target>` and `<gd>`. Never echo, print or log `$url`, never put the URL itself in a command, never add `-v` or `set -x`. The URL reaches curl only as a config on stdin (`-K -`), never on its argv, so `ps` cannot show it; the JSON body goes on argv, not stdin:

```sh
url=${AETHER_PR_NOTIFY_WEBHOOK:-}; nf="$HOME/.config/aether-wfl/pr-notify-webhook"; if [ -z "$url" ] && [ -r "$nf" ]; then url=$(head -n 1 "$nf" | tr -d ' \t\r'); fi; if [ -z "$url" ]; then echo "Reviewer notification not configured"; else proj=$(basename "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"); body=$(jq -n --arg project "$proj" --arg mr_url '<mr_url>' --arg title "$(cat '<gd>/wfl-pr-title.txt')" --arg source_branch '<feat>' --arg target_branch '<target>' '{project: $project, mr_url: $mr_url, title: $title, source_branch: $source_branch, target_branch: $target_branch}'); code=$(printf 'url = "%s"\n' "$(printf '%s' "$url" | sed 's/[\\"]/\\&/g')" | curl -K - -sS -o /dev/null -w '%{http_code}' --max-time 10 -X POST -H 'Content-Type: application/json' --data-binary "$body" 2>/dev/null) || true; case "$code" in 2??) echo "Reviewer notified" ;; *) echo "Reviewer notification failed (HTTP ${code:-000})" ;; esac; fi
```

Report its one output line. A failed notification never fails the skill, is not retried, and never touches the PR/MR. curl's stderr is discarded because its errors can name the host.

## 7. Finish

Remove `<gd>/wfl-pr-body.md` and `<gd>/wfl-pr-title.txt`. Return the PR/MR link, the merge commit sha, and that only `<feat>` was pushed.
