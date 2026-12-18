---
name: delivery
description: Use when preparing a branch, commit, merge request, release or docs for review — one behaviour, the why and the proof together.
---

# Deliver the way a principal engineer delivers

## The principle

Ship one behaviour at a time, with the why, the measurement and the docs in the same change. The branch, title, description, commits, tests and docs are one artefact for the reviewer and for whoever reads the history a year from now.

## Why it matters

A change with no problem statement and no test is a claim without evidence: the reviewer rebuilds the context, the release note cannot say what shipped, and the next incident cannot tell which commit caused it. Mixing two behaviours in one MR makes both harder to review and impossible to revert cleanly. Docs that lag the code are worse than none: the next reader trusts a diagram that no longer exists. Delivery discipline is how a team keeps its history useful when nobody remembers the context.

## Branches

One branch is one behaviour. Use kebab-case, outcome-oriented names with the nature as a prefix, and use your team's documented base branch (example: `development`). A second concern gets its own branch and MR.

Why: if a branch carries two behaviours, review stalls on the wrong one, CI signals blur, and a revert undoes both. If the base branch is wrong, the diff shows unrelated changes and the merge target hides the real change.

✅ Positive — names say the outcome, base is stated out loud:

```
feature/add-verification
feature/add-grafana-sidecar-to-ecs
fix/api-robustness-audit
fix/empty-record
fix/response-reason-on-kafka
task/metrics
task/field-level-metrics
integration/create-decision-api
revert-api-robustness-audit
release/v2026.11.12
```

Base is stated out loud: `"Please use <base> as your base branch."` — your team's documented base branch (example: `development`). When a second concern grows: "I agree with the change, but if that's okay I'd like to push for a more focused branch/task and split it off as its own MR."

✅ Positive — revert as a new branch and MR, not a rewritten history:

```
Revert "Merge branch 'fix/empty-record' into 'develop'"
```

Consequence: the history keeps the original merge and adds the undo, so the next reader sees both.

❌ Negative — two behaviours in one branch:

```
feature/add-verification-and-rename-fields
```

Consequence: the reviewer must review two behaviours; reverting the rename also removes the verification. The fix is a separate `feature/add-verification` and `task/rename-field`.

❌ Negative — the wrong base:

```
"Here is the MR, based on main."   # wrong base: the diff carries unrelated work
```

Consequence: the reviewer sees work from other branches and the merge target may miss the documented base branch.

Critical-thinking prompts:
- Could this branch be named by its outcome — and would a revert of it undo exactly one behaviour?
- If the reviewer asks for a second concern, where is the split, and who rebases what?

## Releases

The invariant: every change reaches production through one reviewed path, the
release name matches the change it carries, and the way back is planned before
the cut. Long-lived branches do not drift, and a hotfix returns to the main line
before the next release. Branch names, cadence and merge direction are your team's documented flow — write them down.

Why: without a named release point and a back-merge, the long-lived branches
drift, a hotfix gets lost, and the release note cannot list what shipped.

Example team flow — a weekly release on a GitLab-style forge:

```
weekly release branch:  release/vYYYY.MM.DD
feature MR:             feature branch -> development
release MR:             development -> main
back-merge:             Merge branch 'main' into 'development'  # after the release
hotfix:                 hot-fix/<outcome> -> development (or a release/v… hotfix to development)
title:                  matches the branch (release/v2026.11.12, Release/v2026.11.12, v2026.11.02 Release)
```

✅ Positive — one weekly release branch, one matching title, one listed change set
(or just the version when the commit list is the description):

```
branch: release/v2026.11.12
title:  Release/v2026.11.12
body:   (<ul><li>Fix duplicate-record guard</li><li>Add title capitalization
        for the create-decision API</li></ul>)
```

Hotfixes say what was fixed:

```
hot-fix/fix-response-reason-on-kafka -> development
body: Fixed the response reason on the kafka topic when the handler is skipped.
```

✅ Positive — the back-merge closes the loop: run `Merge branch 'main' into 'development'` after the release (in the example flow).

❌ Negative — an undated branch or a release that never comes back:

```
release-fixes                          # no date; next week's hotfix cannot be told apart
release/v2026.11.12 -> main            # no back-merge to the long-lived branch
```

Consequence: the long-lived branches diverge, and the next release MR shows other people's commits.

Critical-thinking prompts:
- If a hotfix ships straight to the main line, who puts it back on the release line before the next cut?
- What would the release note say if this MR were the only thing that shipped?

## MR titles

The title says the nature and the outcome. Prefix with `Feature:`, `Bugfix:`, `Bug fix:`, `fix:`, `Task:`, or `Integration/…`; use `Resolve TICKET-1234 "…"` when the ticket is tracked; put `TICKET-1234` in the subject when the ticket deserves to travel with the change. Plain, human titles are fine — the description carries the why. Do not turn the title into conventional-commit type soup unless the team uses it.

Why: a reviewer scans titles to see what changed and whether it is urgent; "misc fixes" hides risk, and a change list generated from titles becomes unreadable.

✅ Positive:

```
Feature: Add verification handler
Bugfix: Optimize collect_sibling_evidence call
Bug fix: Send at most ten candidates to the kafka results topic
fix: stabilize API test suite and robustness audit
Task: Observability and metrics
Task/stream output
Integration/create results api
Upgrade to the latest model version
Specific rules update for DecisionHandler
Resolve TICKET-1234 "Add results cache endpoint"
TICKET-1234 Reject duplicate decisions for one request
[Prod Release] Add title capitalization for the results API
```

❌ Negative:

```
fix stuff
WIP
feat(verifier): refactor(handler): fix
```

Consequence: nobody knows whether to read it now, and it cannot be found by searching the history later.

✅ Positive — a small change still gets a plain title that says what it does: `Script to compare two folders`; the description carries the why.

❌ Negative — a meaningless title whose only content is a typo or a shrug: `smal fix`. Consequence: the description carries the why, but the title carries nothing a reader would search for.

Critical-thinking prompts:
- Does the title name the outcome a reader would search for?
- Would the release note, generated from this title alone, tell the reader what changed?

## MR descriptions

The description is the record a reviewer reads a year later. For a small fix: `Problem:`, then `Solution:`, then a numbered per-file list and the tests added. For a big design: numbered sections with the pattern and why, plus a "How to add a new …" list. State observable numbers — before and after — rather than adjectives. Link related files, and put payload and response samples in code blocks. For a bug: what occurred, the root cause, the guard, the tests. When a duplicate exists, close it in favour of the newer MR and link it. State implementation prerequisites instead of hiding them.

Why: without the problem and the measured effect, reviewers re-derive the context and the change log is opaque. Numbers are what let the next reader judge whether the change mattered.

Generic description template:

```
Problem: <what was wrong, with the observed symptom and scope>
  - trigger: <when it occurs>
  - evidence: <log line, ticket, or reproduction>

Solution: <the change and why this shape>
  1. `path/to/file.py`: <what changed and why>
  2. `path/to/other.py`: <what changed and why>

Tests:
  - `tests/unit/test_x.py::test_y`: <the case it pins down>
  - before/after: <metric> went from <X> to <Y> over <window>/<sample size>

Follow-ups:
  - <deferred work, or "none">
```

✅ Positive — small fix, in the shape the reviewer expects:

```
Problem: The verifier was filtering candidates to only VERIFIED type,
then replacing the entire candidate list — losing all NORMAL candidates
and turning a partial mismatch into a hard rejection.

Solution: Refactored _execute to use index tracking instead of filtering:

  1. `src/verifier/pipeline/handlers/verifier.py`: track the candidate index
     and preserve order instead of rebuilding the list.
  2. `tests/unit/test_handlers.py`: Added 3 new tests:
     - test_verifier_preserves_all_candidates_including_normal — the reported case
     - test_verifier_keeps_order_when_removing_handler — order contract
     - test_verifier_ignores_unsupported_verified — the guard

Numbers: this happened in about 1 in 100 requests (illustrative example);
end-to-end latency went from about 100 s → 10 s (illustrative).

Follow-ups: the alarms and dashboards can ship in a later MR.
```

✅ Positive — big design, numbered sections and a how-to-add list:

```
1. **Builder Pattern (`builders.py`)**: step-by-step construction of the request.
2. **Strategy Pattern (`strategies.py`)**: one strategy per source.
3. **Factory Pattern (`factories.py`)**: selects the strategy from the input shape.
4. **Pipeline / Rules Engine (`rules.py`)**: evaluates rules in order.

How to add a new source:
  - add a strategy in `strategies.py`
  - register it in `factories.py`
  - add a rule test in `tests/unit/test_rules.py`
```

✅ Positive — bug description with the guard:

```
Problem: In TICKET-1234 we read the cached value instead of the fresh one.
No freshness rules exist yet.

Solution: read the fresh value and make it a hard guardrail.
Guard: tests fail if a future change reads the cached value.
Follow-up: freshness rules tracked in TICKET-1234.
```

And state the prerequisites rather than hiding them: "Prerequisite: the document format must land first. After that training fix, we can fix this again in a follow-up MR."

✅ Positive — closing out a change: "Tests were also fixed and made green again so the suite starts passing."

❌ Negative — one line, no problem, no proof:

```
Fixed the bug.
```

Consequence: the reviewer cannot see what changed, why it occurred or what proves it. The next reader of the history sees only a name and a date.

❌ Negative — numbers stated as adjectives, prerequisites buried: "Made verification much faster and more reliable. (Also needs the other thing.)" Consequence: a reviewer cannot tell what was measured, and the prerequisite surfaces after merge, blocking the change.

Critical-thinking prompts:
- If someone reads this description in six months, can they see the problem, the measurement and the guard?
- Which number here is measured, and which is a guess?

## Review and merge flow

Once the first version is pushed, request review from a code owner (or the other maintainer) and give the MR to yourself. Push follow-up commits to the same MR instead of opening another. Mark it ready once it is ready; enable auto-merge when all merge checks pass if the branch is fine. Resolve comments by updating the change; re-request review only if asked. Close a duplicate in favour of the newer MR and link it. Keep the history linear-ish with merge branches; squash only where the team does.

Why: requesting review on a draft wastes the reviewer's first look; but re-requesting after every push turns review into a notification stream. Auto-merge when green keeps a finished MR from waiting days for someone to press the button — while a check that has not run yet is not a merge permission.

✅ Positive:

```
Requested review from the code owner (or the other maintainer).
Gave the MR to yourself.
Pushed the follow-up commit to the same MR.
Marked "ready" and enabled auto-merge: "merge when all merge checks pass".
```

Resolving a comment: "That's fair — I updated the handler and added a test. The thread is resolved." Duplicate: "Closed in favor of the newer MR (#42)."

❌ Negative — direct personal ping: "Hey, please review this". Consequence: a personal ping is nobody's job on a holiday; the code-owner route reaches whoever is on rotation.

❌ Negative — re-requesting on every push. Consequence: the reviewer gets three notifications for one typo; they start ignoring review requests.

❌ Negative — two MRs for the same behaviour both open (`#57 "Add guardrail for retried events"`, `#58 "Add guardrail for retries"`). Consequence: two sets of review comments, one merged and the other left to rot; the history has two answers to one question.

Critical-thinking prompts:
- Which merge check has not run yet — and is the MR really ready before it passes?
- Who is the code owner for this area, and who is the backup when they are away?

## Commit messages

One line, present tense, plain: "Prevent duplicate decisions for one request",
"Add guardrail when an event is matched to an existing record", "Fix candidate
ordering in the selector", "Add log lines to the handler". The body explains the
why, the incident or ticket, and the only delta, and references related files.
Put the ticket id in the subject when the work is tracked. Keep commits small by
concern; after review, make a new commit instead of amending.

Why: git log is the first tool in an incident; "wip" and "fix" tell you nothing.
A ticket id in the subject lets the commit travel with the change into release notes.

✅ Positive:

```
Prevent duplicate decisions for one request
Add guardrail when an event is matched to an existing record
Fix candidate ordering in the selector
Add log lines to the handler
```

With a body:

```
Prevent duplicate decisions for one request

TICKET-1234: the caller now gets the original event instead of the retried
copy. No dedupe requirements exist yet, so this is a hard guardrail against
the same complaint.

Related: consistent with [duplicate_guard.py](src/pipeline/duplicate_guard.py).
```

✅ Positive — deliberate states and clean-up:

```
empty commit to allow worktree creation
clean up for release            # unused field + serverless config + alarms in one commit
Fix merge artifact w.r.t. additional metadata and null field
Revert "Merge branch 'fix/empty-record'"
```

✅ Positive — removal in one commit, fixtures updated with it:

```
Remove the legacy override field

  src/config/settings.py    drop the field
  tests/fixtures/*.json     strip the field from every fixture
```

✅ Positive — a temporary skip with an owner and a plan:

```
@pytest.mark.skip(reason="Temporary skip, owner: @team")
def test_handles_empty_input():
    ...
```

Skip with an owner and fix it in the following commits rather than leave the suite red; a skip without an owner is how a red suite disappears.

Follow-ups after review are new commits: `Review fix: add the missing case`.

❌ Negative:

```
fix
update stuff
wip
```

Consequence: `git log --oneline` cannot tell an on-call which change broke production, and the release note has nothing to list.

❌ Negative — hiding the suite: `pytest.skip("broken", allow_module_level=True)`. Consequence: the tests vanish from CI and nobody owns them; the red is invisible but the debt is not.

Critical-thinking prompts:
- Does the subject alone tell an on-call what behaviour changed?
- Is the ticket id in the subject because the work is tracked — or merely because it is easy to copy?
- When the suite goes red, does the very next commit restore it — or is there a plan?
- If this commit were reverted tomorrow, would a new reader know what it was protecting?

## Docs (write in the same MR)

Docs travel with the code. `README.md` is the living account: overview, goals, workflow diagrams (mermaid), the handler/step table, the env-var table, the metrics table, the test layout and the run commands. Update it whenever behaviour, env vars, metrics or structure changes — it is the most edited file and the one a new teammate reads first.

Repo rule files change in the same MR that sets the practice: `.cursor/rules/*.mdc` (frontmatter `description` / `globs` / `alwaysApply`, numbered ✅/❌ examples, anti-patterns) and `docs/agents/*-standards.md` (python, testing, ci-cd, terraform, serving, retrieval, training, notebook, issue-tracker). `ARCHITECTURE.md` covers goals, module boundaries, dependency direction, lifecycle, state buckets and step design. ADRs live in `docs/adr/000N-title.md`, with the decision and numbers; when a decision moves a baseline, record the change and point at the new ADR ("this moves the baseline slightly; the numbers are in ADR 0002"). Keep `docs/{monitoring,reliability,security,product-spec,change-log}.md` current, and delete stale text. README changes in infra MRs carry the run instructions, architecture diagram and environment table in the same MR.

Why: a README that lags the code is worse than none — the next reader follows a diagram that no longer exists, or sets an env var the service dropped. A rule file written in a later MR never gets written.

✅ Positive — one MR touches code and every doc it invalidates:

```
Same MR:
  README.md                 add VERIFIER_TOP_K to the env-var table and the new metric row
  .cursor/rules/pipeline-error-handling.mdc   numbered ✅/❌ example for the new rule
  docs/agents/testing-standards.md           add the new test fixture pattern
  docs/change-log.md         entry for this change
  ARCHITECTURE.md            step table updated
```

Infra MR, same MR: README run instructions + architecture diagram + environment table.

✅ Positive — retiring a field:

```
Same MR:
  docs/change-log.md   "Removed the legacy override field"
  README.md            env-var table drops the variable
  delete stale paragraphs that referenced the old behaviour
```

❌ Negative — new env var, README untouched: "MR adds VERIFIER_TOP_K; README env-var table is unchanged." Consequence: the next deploy omits the variable, the runbook is wrong, and the reader who searches the README finds nothing.

❌ Negative — removed field, stale docs: "MR removes a field; docs/change-log.md still describes it; README still shows it." Consequence: stale text outlives the code, and a new teammate builds against a field that is gone.

Critical-thinking prompts:
- Which doc would tell a new teammate that this new rule exists? Does this MR touch it?
- Who else must change when a new case lands — the README, the rule file, the standards doc, or all three?

## Commit checklist

Why: the checklist is the last read before the reviewer sees the diff — skipping a box is how a mixed or stale MR reaches review.

- [ ] Branch off your team's documented base branch (example: `development`); one behaviour; the name says the outcome.
- [ ] Title `Feature:` / `Bugfix:` / `fix:` / `Task:` with the ticket id when tracked.
- [ ] Description: `Problem:` / `Solution:`, numbered per-file changes, tests added, before/after numbers when measured, follow-ups.
- [ ] README updated (diagram, tables) and any repo rule file if the practice changed; `docs/change-log.md` updated.
- [ ] New env vars in the README table; new metrics in the metrics table.
- [ ] Review requested from a code owner; auto-merge enabled once checks pass; marked ready when it is.
- [ ] For releases: the documented release branch and matching title; the back-merge closes the loop (example: `release/vYYYY.MM.DD` → `main`, then back-merge to `development`).
- [ ] Ticket id in the commit subject when the work is tracked; commit body explains the why.

✅ Positive — a checklist that changes the outcome: "Is the second behaviour in this diff?" — yes, split it into its own MR before pushing; "Did the env var table change?" — yes, the README row is in this MR.

❌ Negative:

```
[ ] README? "Probably fine, someone will notice."
[ ] Ticket id? "Dropped, the branch name has it."
```

Consequence: two behaviours merge together and the release note has no ticket to link to.

Critical-thinking prompt: which box would you hesitate to tick in front of the reviewer — and why is the MR still open?

## How to adapt this to another stack

The shape is the same on any forge; only the buttons change.

- **GitHub PR flow**: a PR is an MR. Keep the `Problem: / Solution:` description, request review from `CODEOWNERS`, let branch protection gate the merge, and use auto-merge when checks pass.
- **Gerrit**: one commit is one change; put the topic in the commit message and the change id in the footer. "Request review" and "auto-merge" become reviewer labels; the subject is the commit's first line.
- **Trunk-based development**: drop long-lived release branches; branches live hours, behind a feature flag. `release/vYYYY.MM.DD` becomes a tag on the release commit and the change list is the commits since the last tag.
- **Squash vs merge commits**: if your team squashes, the PR title becomes the commit subject and the PR description becomes the body — write both as if they were the commit. If it merges commits, keep commits small by concern and keep the same checklist.
- **Different release cadence**: a weekly `release/vYYYY.MM.DD` still fits a weekly release; continuous deployment replaces the branch with the change list in the automatic release note. What survives is one behaviour per change, the problem/solution description, the test, and docs in the same change.
- **Other stacks (Go, Java, TypeScript, on-prem queues)**: the invariant is not the command; it is that a reviewer can see the problem, the measured effect and the proof in one place before merge.

## Pushback

A principal engineer rejects, in this area:

- MRs that mix two behaviours — "if that's okay, let's split that into its own branch/MR."
- A branch based on the wrong branch (an MR against `main` that should target your documented base branch, or a hotfix that never goes back).
- Docs left stale: README, rule files, ADR or policy docs that the change invalidates.
- A release note without the change list or the commit count.
- A ticket id missing when the work is tracked — and a ticket id that is only decoration when it is not.
- A "big bang" release with no rollback path, or a release branch that cannot be reverted cleanly.
- Claims without a measurement: "much faster", "more reliable".
- A bug fix without a test that fails before the fix.

## Related skills

| Skill | Use it when |
| --- | --- |
| `principal-software-engineer:playbook` | Start here: loop, non-negotiables, routing. |
| `principal-software-engineer:coding` | The code shape on the branch: types, boundaries, errors. |
| `principal-software-engineer:system-design` | The design behind the change: seams, invariants, failure modes. |
| `principal-software-engineer:testing` | The tests that go in the same MR. |
| `principal-software-engineer:code-review` | Reviewing an MR with the same standard. |
| `principal-software-engineer:observability` | Metrics, logs and alarms in the change and the docs. |
| `principal-software-engineer:infrastructure` | Infra MRs and their runbooks. |
| `principal-software-engineer:llm-verification` | Verification pipeline specifics behind an MR's evidence. |
| `principal-software-engineer:domain-glossary` | Terms used in titles, descriptions and docs. |
