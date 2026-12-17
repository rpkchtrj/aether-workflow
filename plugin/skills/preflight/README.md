# /aether-wfl:preflight

A pre-merge code review skill for Claude Code. One reviewer, in a fresh context, reads your branch for:

- **Breaks**: bugs, security holes, data loss, weakened tests, risky code without tests.
- **Plan**: drift from the approved plan (files, code, dependencies outside it), acceptance criteria missing or untested, security decisions not implemented as agreed.
- **Fit**: your repo's coding standards, reuse of code that already exists, and sound design (lean, deep modules, separation of concerns, SOLID, coupling, design patterns) without over-engineering.

It reports only. It never changes your code and never runs code or tests: run your suite yourself (`/aether-wfl:plan-change` does this for you before preflight).

## Install

This skill ships in the `aether-wfl` plugin (marketplace `aether`, this repo's `.claude-plugin/marketplace.json`); `./install.sh` registers and installs it. Run `/reload-plugins` or start a new session, then type `/aether-wfl:preflight` to check it's picked up. The folder must contain `SKILL.md`, `reviewer.md` and `find-base.sh`.

**Requirements:** Claude Code, git, bash (macOS and Linux have it; on Windows use WSL or Git Bash).

## Use

On your feature branch, after committing:

```
/aether-wfl:preflight                          # base branch is detected automatically
/aether-wfl:preflight staging                  # or name the base yourself
/aether-wfl:preflight s2 docs/tickets/PAY-12.md  # base plus the spec to check against
```

### Base branch

It compares your branch against the branch you created it from, not always `main`:

1. **Git's local record of branch switches** (the reflog). If you ran `git checkout -b feat/x` while on `s2`, the base is `s2`. This is exact.
2. **Nearest fork point.** On a fresh clone, or when that record has expired, it picks the branch your work forked from most recently.
3. **A tie.** If two branches are equally likely, it asks you.

The report opens with `Base: <branch> (<how it was found>)`. Check this line: a wrong base means it reviewed the wrong diff.

### Spec

The Spec check needs something to compare against. `/aether-wfl:preflight` looks in this order:

1. A path you pass.
2. Issue references in your commit messages.
3. A matching file under `.scratch/`, `docs/` or `specs/`.
4. Confirmed decisions in `.vibe-wise/progress.md`, if you use the VibeWise plugin.

Easiest habit: paste the ticket into `.scratch/<feature>/issue.md`. To keep it out of commits, add `.scratch/` to `.git/info/exclude`. If no spec is found, it asks once; with no spec it skips the Spec check and says so in the report.

### Standards

If the repo documents how code should be written (`CODING_STANDARDS.md`, `CONTRIBUTING.md`, `AGENTS.md`, `CLAUDE.md`, lint configs), those rules win. Otherwise it uses its own, in this order: no over-engineering, deep modules, separation of concerns, SOLID, coupling, design patterns (only where the code already has the problem they solve), readability.

## Reading the report

- **Must fix / Should fix / Nice to have.** Findings are numbered, so you can say "fix 1, 3 and 4".
- **Each finding** has a concrete problem, the smallest fix, and what happens if you skip it.
- **The closing lines:**
  - **Verdict:** `Ship.` or `fix 1 and 3 first`.
  - **Not checked:** what it couldn't verify. Read this line; it's where gaps show up.

## Permissions

On first use, Claude Code asks permission to read the skill's own files and run `find-base.sh`. The reviewer only reads; it runs no code.

## Optional: with VibeWise

If you use the VibeWise learning plugin, `/aether-wfl:preflight` reads its confirmed design decisions as part of the spec. It ignores decisions that were only proposed. It also never writes to the `.vibe-wise/` notes. After a review, tell VibeWise which findings to fix, then rerun `/aether-wfl:preflight`.

## With /aether-wfl:plan-change

If an approved plan exists in `.plans/` (the current worktree, or the main checkout for older plans), `/aether-wfl:preflight` uses it as the primary spec for the Plan lens: files outside the plan's `Files`, code or dependencies the Approach table didn't list, acceptance criteria without a test, and security decisions not implemented as agreed. Security findings get their own group at the top of the report. The orchestration runs on Sonnet; the reviewer subagent runs on Opus. Inside `/aether-wfl:plan-change` it runs once, followed by one fix round.
