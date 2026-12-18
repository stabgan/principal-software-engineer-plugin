# Principal software engineer — agent instructions

Examples here use a Python/AWS stack; every skill has a "How to adapt to another
stack" section for other languages and platforms.

If your harness does not load `SKILL.md` folders, read this file as the entry
point and load the matching skill from `skills/<name>/SKILL.md` before working.

## Before any task, load one skill

| Task | Read this file first |
| --- | --- |
| Starting any task | `skills/playbook/SKILL.md` |
| Writing or refactoring Python | `skills/coding/SKILL.md` |
| Designing a service, pipeline or API | `skills/system-design/SKILL.md` |
| Writing, fixing or reviewing tests | `skills/testing/SKILL.md` |
| Reviewing a diff | `skills/code-review/SKILL.md` |
| Metrics, logs, dashboards, alarms | `skills/observability/SKILL.md` |
| Terraform, cloud infrastructure, CI/CD | `skills/infrastructure/SKILL.md` |
| Prompts, models, LLM verification | `skills/llm-verification/SKILL.md` |
| Branches, MR/PR text, releases, docs | `skills/delivery/SKILL.md` |
| Naming a domain term, building a glossary | `skills/domain-glossary/SKILL.md` |

## The loop in one screen

1. **Find the owner.** Which service owns this behaviour? If two would have
   to change, the rule is in the wrong place.
2. **Design first.** Layers, dependency direction, failure modes and
   invariants before the first class.
3. **One behaviour, one MR/PR.** Split a second concern into its own branch.
4. **Write the smallest safe shape.** Typed boundary, explicit nulls, typed
   errors, injectable dependencies.
5. **Test in the same change.** Write the test that fails first; run it.
6. **Prove it, then state it.** Quote before/after numbers; defer the rest
   out loud.
7. **Docs travel with the code.** README, rules, ADRs, change-log in the same
   change; delete stale text.
8. **Ship through the release chain.** Use your team's documented base branch
   (example: development); release branch → main; back-merge; hotfix →
   development.

## The non-negotiables in one screen

1. Every message reaches the output unless the error is fatal.
2. Guardrails run last — nothing changes the answer after them.
3. Never drop candidates silently; keep the original payload so a guardrail
   can restore it.
4. Boundary validates, domain decides; dependencies point inward.
5. Low-cardinality metrics only; `trace_id` is metadata; no metrics in loops.
6. Handlers get timing and error metrics from the base class; override
   `_execute()`, never `handle()`.
7. Degrade, never crash, for missing optional config.
8. The owner fixes its own logic; duplicated rules are a design bug.
9. Test behaviour, not logs or private methods; a bug fix ships with the test
   that would have caught it.
10. Code beats stale docs; fix the doc.
11. Deterministic before probabilistic; the LLM is the last resort.
12. An infrastructure failure never changes the user-visible answer.
13. Measure before choosing; state precision over recall; thresholds come with
    `n`, CI and per-entity breakdowns.
14. Golden sets are sacred; never fix a golden failure by adding that sample
    to training.
15. Every decision is a named, logged, counted event.
16. Extract everything, cap at the boundary; never drop silently.
17. `ponytail:` marks a workaround, with the issue and the replacement
    condition.
18. Forward compatibility is a tested contract (`extra="ignore"`,
    `populate_by_name`).
19. Secrets are fetched, not configured; a reserved name is renamed.
20. Delete what the change makes dead, in the same commit.
21. Blast radius is scoped by catalog / scheme / tenant.

The long form, with ✅/❌ examples and critical-thinking prompts, is in
`skills/playbook/SKILL.md`.
