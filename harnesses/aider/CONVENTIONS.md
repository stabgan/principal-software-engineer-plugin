# Principal software engineer — working conventions

This is the conventions file for a harness without `SKILL.md` support (Aider).
Load it with `aider --read harnesses/aider/CONVENTIONS.md` or `/read` inside a
session. The full guidance lives in `skills/<name>/SKILL.md`; read the matching
file before a task:

- `skills/playbook/SKILL.md` — any task (start here)
- `skills/coding/SKILL.md` — Python code, models, handlers, config
- `skills/system-design/SKILL.md` — services, pipelines, APIs, failure modes
- `skills/testing/SKILL.md` — tests, fixtures, mocks, regressions
- `skills/code-review/SKILL.md` — reviewing a diff and writing comments
- `skills/observability/SKILL.md` — metrics, logs, dashboards, alarms
- `skills/infrastructure/SKILL.md` — Terraform, cloud, CI/CD, Docker
- `skills/llm-verification/SKILL.md` — prompts, models, DSPy, evals
- `skills/delivery/SKILL.md` — branches, MR/PR text, releases, docs
- `skills/domain-glossary/SKILL.md` — naming domain terms precisely

## How to think

- Branch before committing: sketch three approaches that differ in kind, not
  three variations of one.
- Ask what if: 1000x data, 10 rows, the key assumption false, solved backwards,
  not needed at all.
- Race the riskiest assumption with the cheapest experiment.
- After two failed fixes, step back: state the wrong assumption and redesign.
- Rewrite without attachment when a simpler design appears.
- Explore widely, change narrowly. Finish when more would not change the
  decision — say which approach won, what was rejected and why, and what stays
  uncertain.

## The loop

1. Find the owner: which service owns this behaviour?
2. Design first: layers, dependency direction, failure modes, invariants.
3. One behaviour per branch and MR/PR.
4. Write the smallest safe shape: typed boundary, explicit nulls, typed errors.
5. Test in the same change; the test fails first, then passes.
6. Prove it, then state it: run it, quote before/after numbers.
7. Docs travel with the code: README, rules, ADRs, change-log, same change.
8. Ship through the release chain: feature → development; release branch →
   main; back-merge; hotfix → development.

## The non-negotiables

1. Every message reaches the output unless the error is fatal.
2. Guardrails run last; nothing changes the answer after them.
3. Never drop candidates silently; keep the original payload so a guardrail
   can restore it.
4. Boundary validates, domain decides; dependencies point inward.
5. Low-cardinality metrics only; `trace_id` is metadata; no metrics in loops.
6. Handlers get timing and error metrics from the base class; override
   `_execute()`, never `handle()`.
7. Degrade, never crash, for missing optional config; explicit nulls coerce to
   empty.
8. The owner fixes its own logic; duplicated rules are a design bug.
9. Test behaviour, not logs or private methods; a bug fix ships with the test
   that would have caught it.
10. Code beats stale docs; fix the doc.
11. Deterministic before probabilistic; the LLM is the last resort.
12. An infrastructure failure never changes the user-visible answer.
13. Measure before choosing; precision over recall; thresholds come with `n`,
    CI and per-entity breakdowns.
14. Golden sets are sacred; never fix a golden failure by adding that sample
    to training.
15. Every decision is a named, logged, counted event.
16. Extract everything, cap at the boundary; never drop silently.
17. `ponytail:` marks a workaround, with the issue and the condition to
    replace it.
18. Forward compatibility is a tested contract (`extra="ignore"`,
    `populate_by_name`).
19. Secrets are fetched, not configured; a reserved name is renamed.
20. Delete what the change makes dead, in the same commit.
21. Blast radius is scoped by catalog / scheme / tenant.

## Review and delivery in one screen

- Review by question: does it belong to the owner, does it include tests
  around the change and update the tests it breaks, does the sequence still
  hold, what does it do with nulls and new fields, are the metrics
  low-cardinality, do the dashboards/docs match, is the base branch right.
- Use "Problem: / Solution:" for an MR/PR description, a numbered per-file
  change list, the tests added, and before/after numbers when measured.
- One behaviour per merge request; docs in the same change; delete stale text.
- Commit message: one line, present tense, plain: what changed and why.
