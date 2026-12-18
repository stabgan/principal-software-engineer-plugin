# Principal software engineer — Aider conventions

Load this file in Aider with `aider --read harnesses/aider/CONVENTIONS.md` or
`/read harnesses/aider/CONVENTIONS.md` inside a session.

This is the Aider entry point. The loop, the non-negotiables and the release
chain live in [harnesses/AGENTS.md](../AGENTS.md); read it before a task. The
non-negotiables use examples from a Python/AWS stack — use each skill's "How to
adapt to another stack" section when your stack differs.

## Skills

Read the matching skill before a task:

- `skills/playbook/SKILL.md` — any task (start here)
- `skills/coding/SKILL.md` — code, models, handlers, config
- `skills/system-design/SKILL.md` — services, pipelines, APIs, failure modes
- `skills/testing/SKILL.md` — tests, fixtures, mocks, regressions
- `skills/code-review/SKILL.md` — reviewing a diff and writing comments
- `skills/observability/SKILL.md` — metrics, logs, dashboards, alarms
- `skills/infrastructure/SKILL.md` — Terraform, cloud, CI/CD, Docker
- `skills/llm-verification/SKILL.md` — prompts, models, DSPy, evals
- `skills/delivery/SKILL.md` — branches, MR/PR text, releases, docs
- `skills/domain-glossary/SKILL.md` — naming domain terms precisely

## Aider notes

- Aider has no `SKILL.md` folder or skill discovery; this file is the entry
  point. Load it with `--read` or `/read`, then read the matching skill file
  when you need the full rule.
- Run Aider from the repo root so the `skills/<name>/SKILL.md` paths resolve.
