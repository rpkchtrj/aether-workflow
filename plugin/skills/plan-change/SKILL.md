---
name: plan-change
description: Plan a code change before any implementation, in one of three modes. Short: a one-line implementer brief, no plan file. Substantial: a lean plan (intent, acceptance criteria, approach with reuse, files, blast-radius map, security findings for the human to decide) at an approval gate, then one implementer, one preflight and one fix round. Large (multi-ticket features): the same plan split into small units, each built by a Sonnet worker in its own Orca worktree from only its slice of the plan. Use for any feature, refactor or non-trivial fix, or when the user says plan this.
model: opus
argument-hint: "<task description, ticket path, or issue>"
---

# /aether-wfl:plan-change

Plans a change, gets it approved, then coordinates its implementation. Writes no code itself. The plan is the record the user approves and `/aether-wfl:preflight` checks the diff against; implementers never read it whole. Each gets a **brief** built from it with [brief.md](brief.md).

Keep the plan lean: every line must be something the user decides or an implementer or preflight checks against. No essays, no restating the ticket.

## 0. Resolve the location

```bash
root=$(git rev-parse --show-toplevel)
common=$(git rev-parse --path-format=absolute --git-common-dir)
main=$( [ "$(basename "$common")" = ".git" ] && dirname "$common" || echo "$root" )
mkdir -p "$root/.plans"
```

The plan lives in the current worktree's `.plans/` (git-ignored, so removing the workspace deletes it; say so once). The codemap is shared in `$main/.plans/`. Decisions go to `$root/.decisions/`, a link into `~/Context/<repo>/.decisions/` shared by every worktree (`bin/ctx`); run `ctx add .decisions` once per session.

## 1. Load context and pick the mode

- Revising an existing plan (a plan path was passed, or the user says they reviewed it): go to **5. Revise**. An `approved` plan and the user says implement: go to **6** or **7** by its `mode`.
- Read `$main/.plans/CODEMAP.md`. Missing, or its `Mapped at` commit far behind HEAD in the directories this task touches: in the main checkout run `/aether-wfl:codemap` first; in a worktree ask the user to run it there, or read the touched files directly.
- Read `$root/.decisions/INDEX.md` if it exists; open the decisions whose `paths` or `interfaces` overlap this task. They are constraints (entries marked `summary` are context).
- Read the task, then only the files the codemap points to, and their callers.

Pick the mode, state it with a one-line reason, and let the user override:

| Mode | When | Output |
|---|---|---|
| **short** | One module, roughly under 100 lines, no new interface others consume, no trust boundary, no data migration | Short brief only, no plan file |
| **substantial** | Anything else that one implementer can do in one coherent change | Plan file, one implementer |
| **large** | Several tickets or independent parts (e.g. a checkout flow), or more than ~400 net lines | Plan file split into units, one Orca worker per unit |

Then pick the agent setup: the least complex one that does the job safely. State it next to the mode.

| Situation | Setup | Why |
|---|---|---|
| Small, clear change | One agent (short mode) | Low coordination cost |
| Unfamiliar module (codemap thin or stale there) | Explore, then plan: one read-only subagent (`subagent_type: "Explore"`, `model: "sonnet"`) returns the entry points, callers, tests and observability style, not file dumps | Fewer blind edits, less context in the planner |
| Cross-module feature | Planner (you) + implementer + reviewer (substantial or large) | Planning, execution and verification stay separate |
| Security-sensitive (new or changed auth, trust boundary, payments, secrets, PII) | Implementer + independent security review (step 6.4) | A separate reviewer on a defined threat surface |
| Several independent investigations | Parallel read-only Explore subagents (`model: "sonnet"`) in one message | Parallel only when outputs cannot conflict |

Always pass `model` explicitly; Haiku and Fable are blocked.

## 2. Short mode

Fill the **Short** brief in [brief.md](brief.md) from the task and the code you read, and show it to the user. If the change adds or alters behaviour, ask the observability question (step 3) in the same message and put the answer in the brief's constraints. On their OK, dispatch one Sonnet subagent (`model: "sonnet"`) with the brief plus the **Implementer rules**, or implement it yourself if the user prefers. Then run the repo's typecheck, lint and tests yourself, one plain command each, and relay the implementer's report with those results quoted. No plan file, no preflight unless the user asks. Done.

## 3. Write the plan (substantial and large)

Work these out with evidence (LSP find-references or grep, never guesses), then write them into the template below:

- **Acceptance criteria**: from the ticket; none given, draft them and mark them as drafts at the gate. Each is checkable: an observable result, an error or edge case, or a compatibility requirement. Each names the test that will prove it (level + file). "Works correctly" is not a criterion.
- **Approach**: for each piece of behaviour, search the codemap's helpers and grep for the verb and noun, then record **reuse** `path:line`, **extend** `path:line` (only if every existing caller keeps the same meaning; a mode flag is two functions, not an extension; list affected callers), or **new** (name, module, and what you checked that didn't fit). Installed libraries before standard library before a new dependency; a new dependency is always the user's decision.
- **Files**: every file the implementer may touch, including tests, fixtures and lockfiles. Anything else is drift.
- **Blast radius**: changed symbols, their callers, and the surfaces they reach (routes, events, tables, env/config, exported APIs). Map rules below.
- **Security**: check auth on new or changed entry points, input validation at trust boundaries, injection, secrets in code or logs, data exposure, SSRF, check-then-write races, unsafe defaults. Each finding names the code path, the attacker, what they do and get, a severity and a fix. No concrete exploit path: not a finding. The user decides each: **fix**, **defer: reason** or **accept: reason**.
- **Observability** (always asked, every feature): find what the codebase already uses (grep for the tracer, metrics client and logger setup: Datadog `dd-trace`/`datadog`/StatsD, OpenTelemetry, Prometheus/Grafana, Sentry, the structured logger) and how it is used nearby (log fields and levels, metric names and tags, span names). Propose the logs, metrics, traces and alerts this feature needs **in that existing style**, citing a `path:line` example of each. No tooling found: say so and ask whether to add none or something. Never introduce a second observability library. The user approves or edits it at the gate.
- **Prior decisions**: one line per overlapping decision: respects it, or contradicts it (a contradiction is the user's call).
- **Decisions to record**: only a choice that is hard to reverse, would surprise a later reader, and rejected a real alternative (schema, consumed interface, library, deferred security). Usually none.

**Large mode only — units.** Split the work into units in dependency order. Each unit is small: one ticket or one coherent piece, roughly **under 150 net lines**, buildable and testable alone. It gets its own `Files` (no two units in the same wave share a file; list shared files such as lockfiles and config honestly), `Depends on`, the acceptance criteria and security findings it owns, and its tests. A unit a worker can't finish without reading another unit's code is cut wrong.

**Blast-radius map.** A Mermaid `flowchart LR` with three subgraphs: *Callers* → *Changed* → *Surfaces*. One node per changed symbol; caller nodes are modules (more than 3 callers from one module: one node with the count, `"cart-management (3)"`). Shapes: symbol `["..."]`, route or event `(["..."])`, table `[("...")]`, env/config `[/"..."/]`. Classes: `new`, `changed`, `breaking` (removes or alters what an existing consumer relies on), plus `untested` on a changed symbol with no covering test. Quote every label; no `path:line` in labels. Keep it to ~20 nodes; large mode may draw one map per wave. Anything breaking or untested is also listed in text under the map.

Slug: short kebab-case of the task. File: `$root/.plans/<slug>.md`. Base: the branch this merges into, not the current branch: run `bash ${CLAUDE_SKILL_DIR}/../preflight/find-base.sh` from the repo root (prints `<branch> <how>`); non-zero exit, or you are on the default branch: ask once. The sha is `git merge-base <base> HEAD`.

````markdown
---
status: draft            # draft -> approved -> implementing -> done
mode: substantial        # substantial | large
slug: <slug>
base: <branch this change merges into> @ <short sha of its merge-base with HEAD>
created: <YYYY-MM-DD>
approved: <YYYY-MM-DD or empty>
---
# <title>

Approve: say "approve" in chat, or write `Review: change: <what>` under any section, then run `/aether-wfl:plan-change <this file>`.

## Intent
<2-4 sentences: the problem and who it affects>. Non-goals: <list>.

## Acceptance criteria
| ID | Criterion | Proved by |
|---|---|---|
| AC1 | <observable result> | unit: `path` |
| AC2 | <error/edge case> | integration: `path` |

## Approach
| Need | reuse / extend / new | Where | Note |
|---|---|---|---|
| ... | reuse | path:line | |

Dependencies: none new. | <name: what it replaces, size, license, why>

## Files
`path`, `path`, `path` (test)

## Blast radius
```mermaid
flowchart LR
  subgraph Callers
    c1["cart-view.provider"]
    c2["cart-management (2)"]
  end
  subgraph Changed
    s1["cartView"]:::changed
    s2["applyCoupon"]:::new
  end
  subgraph Surfaces
    r1(["POST /v1/cart/coupon"]):::new
    t1[("carts.discount")]:::changed
    e1[/"VOUCHERIFY_*"/]:::new
  end
  c1 --> s1
  c2 --> s1
  c2 --> s2
  s2 --> r1
  s2 --> t1
  s2 --> e1
  classDef new fill:#e0f2fe,stroke:#0284c7,color:#0c4a6e
  classDef changed fill:#ede9fe,stroke:#7c3aed,color:#3b0764
  classDef breaking fill:#ffe4e6,stroke:#e11d48,color:#881337,stroke-width:2px
  classDef untested stroke-dasharray:5 3,stroke-width:3px
```
Legend: blue new · violet changed · rose breaking · dashed border no covering test.
Breaking / untested: <list, or "none">

## Security
| ID | Finding (path, attacker, impact) | Severity | Fix | Decision |
|---|---|---|---|---|
| S1 | ... | high | ... | proposed: fix |

## Observability
Stack: <e.g. Datadog dd-trace + pino JSON logs> (style from `path:line`)
| Signal | What | Name / fields (existing style) | Where |
|---|---|---|---|
| log | coupon rejected | `logger.warn({cartId, reason}, "coupon.rejected")` | path |
| metric | coupons applied | `cart.coupon.applied` tags `result` | path |
| trace / alert | ... | ... | ... |

## Prior decisions
<one line each, or "none">

## Units            <!-- large mode only -->
| ID | Ticket / goal | Depends on | Files | AC | S | ~Net lines |
|---|---|---|---|---|---|---|
| U1 | ... | - | `path`, `path` | AC1, AC2 | S1 | ~120 |

## Decisions to record
<A1: decision | rejected alternative | paths | interfaces — or "none">

## Log
<!-- one line per review round or gate: date, what was asked or changed, the answer -->
````

## 4. Approval gate

In chat: the plan path, the mode, the acceptance criteria (mark drafted ones), the observability table (always; it is a must-ask), and only what needs a decision: each security finding, each **extend** that affects other callers, each new dependency, anything breaking or untested in the blast radius, each contradicted prior decision, each proposed decision record, and in large mode the unit table. Ask once, all together. Stop.

## 5. Revise

Apply the user's answers (chat or `Review:` lines in the file). Re-check what a change touches (Files, units, criteria, map), remove the `Review:` lines you applied, add one line to `Log`, and list in chat only what changed. Stop. When the user approves: set `status: approved` and `approved:` to today, write the decision records (format at the end), and ask "Implement now?" with the steps of **6** or **7** in one line and the gates that apply. No: tell them to resume with `/aether-wfl:plan-change <plan path>` and "implement". Stop.

## Gates (substantial and large)

These stop the run until the user answers; record each in `Log`. Only you ask the user; never decide one yourself.
- the current branch is the default branch or the plan's base branch (before any commit);
- an implementer reports the plan is wrong, or needs a file outside its Files, a changed test expectation or a new dependency;
- drift or a red check after implementation;
- every preflight must-fix that is not auto-fixable.

## 6. Implement (substantial)

You coordinate; implementers and the reviewer are fresh subagents with an explicit `model`. Your prompts carry the brief and facts only; never add design or implementation guidance of your own.

1. Working tree clean apart from `.plans/`, else ask the user to commit or set changes aside. Branch gate. `status: implementing`.
2. **Implement.** Build the **Substantial** brief from the plan ([brief.md](brief.md)) with the **Implementer rules**, and dispatch one subagent with `model: "sonnet"`.
3. **Check.** Yourself, one plain command per Bash call: `git status --porcelain` and `git diff --name-only <base sha>` (every changed file must be in `Files`; `.plans/` is ignored), then the repo's typecheck, lint and full test suite. Show only failing output. Drift or red is a gate. Green: stage the changed files by name (never `git add -A`) and commit with a message saying what the change delivers, following the repo's conventions and the user's attribution rules; never push.
4. **Preflight, once.** One subagent with `model: "opus"`: "Act as `/aether-wfl:preflight` for this change. Read `${CLAUDE_SKILL_DIR}/../preflight/SKILL.md` and `${CLAUDE_SKILL_DIR}/../preflight/reviewer.md`. Do SKILL.md steps 1-2 with base `<base sha>` and spec `<plan path>`, then do the review in reviewer.md yourself instead of dispatching it. Return the report, with must-fix findings split into *auto-fixable* (Breaks findings other than Safety and Weakened test) and *needs the user* (everything else), each with file:line." Relay the report. **Security-sensitive** setup (step 1): in the same message also dispatch one subagent with `model: "opus"`: "Review this diff (`git diff <base sha>`) for security only, read-only, against this threat surface: <the plan's Security table and the entry points from its blast radius>. For each finding: path:line, attacker, what they do and get, severity, smallest fix. No concrete exploit path: not a finding." Its findings are always *needs the user*.
5. **Fix, once.** Auto-fixable must-fixes, plus those the user says to fix, go to one Sonnet subagent: the findings verbatim, the plan's `Files`, the **Implementer rules**, and "Fix only these findings. Run the full typecheck, lint and tests. All pass: stage your files by name and commit as `Fix <what>`; never push. Anything fails: commit nothing and report." Re-run the checks from step 3 yourself. A security finding was fixed: show the user that fix's diff (`git show --stat HEAD` and the hunks) instead of a second preflight.
6. **Finish**, when the user reviews and says done. Map each acceptance criterion to the test output from your last check run (test names carry the AC IDs); an AC with no passing test is open. Write the plan summary, update the decision records' `paths` and `interfaces` to the final diff, `ctx sync --quiet`, set `status: done`, and tell the user what is open.

## 7. Implement (large)

Same as **6**, except implementation runs as Orca workers, one per unit, in worktrees.

1. Group units into waves: a wave holds units whose `Depends on` are all in earlier waves and whose `Files` don't overlap. Branch gate on the feature branch. `status: implementing`.
2. **Wave.** Use the `orchestration` skill to create one Orca worktree per unit, branched from the feature branch's HEAD, and dispatch one Claude worker on Sonnet in each. Each worker's whole prompt is that unit's **Substantial** brief ([brief.md](brief.md)) built from **only** its unit row, the acceptance criteria and security findings it owns, its blast-radius entries, the plan's shared constraints, and the **Implementer rules**; plus "Running in parallel: <other units' Files>". Nothing else from the plan: not other units' criteria, not the whole map, not the log. Tell each worker to commit its own changes on its worktree branch (staged by name) when its checks pass.
3. **Merge the wave.** For each finished unit: check its diff touches only its `Files`, merge its branch into the feature branch, delete the worktree. A conflict or drift is a gate. Then the step-6 checks on the feature branch. Next wave from 2.
4. After the last wave: preflight once, fix once, finish, exactly as **6** steps 4-6, over the whole feature diff.

## Decision records and plan summary

**Decision record**: for each approved `A` item, `$root/.decisions/<YYYY-MM-DD>-<slug>.md` (run `ctx add .decisions` first; `mkdir` it if still missing):

```markdown
---
id: <YYYY-MM-DD>-<slug>
status: accepted          # accepted | superseded by <id>
date: <YYYY-MM-DD>
feature: <plan title> (<branch>, plan <plan slug>)
paths: [<deepest folders/files this feature owns>]
interfaces: [<table x.y, event a.b, route POST /p, export fn (file), env VAR>]
supersedes: <id or empty>
---
# <decision as a sentence>
Context: <why a decision was needed, 1-2 sentences>
Rejected: <alternative: why not>
Consequences: <what later features must respect>
```

**Plan summary**, written once at finish: `$root/.decisions/<YYYY-MM-DD>-<slug>-summary.md`, at most ~10 lines of body: intent, security deferred or accepted, deviations from the plan, open items. Same frontmatter with `kind: summary` and `decisions: [<ids>]`.

Add one line per file to `$root/.decisions/INDEX.md` (create it with a `# Decisions` header if missing): `- [<id>](<id>.md) accepted | <decision> | paths: <...> | interfaces: <...>`, or for a summary `- [<id>](<id>.md) summary | <what shipped> | watch: <deferred security, open items, or "nothing open"> | paths: <...> | interfaces: <...>`. A superseded record gets `status: superseded by <id>` in the file and the line; never delete it. Then `ctx sync --quiet`.
