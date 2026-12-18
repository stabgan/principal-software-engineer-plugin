# Principal Software Engineer Plugin

A Claude Code plugin that teaches Claude to work like a **principal software
engineer** — design before code, explicit boundaries, a failure taxonomy before
the happy path, typed code, tests that pin the change, low-cardinality
observability, small safe infrastructure, deterministic guards before LLM
verification, and one behaviour per merge request.

Ten skills distilled from the working patterns of a practising principal
engineer, generalised for any team and any stack.

## What changes in Claude

Without this plugin, Claude knows Python, Pydantic, AWS and pytest. What it
does not have by default are the reflexes below.

| Reflex | Without the plugin | With the plugin |
| --- | --- | --- |
| Error handling | `try/except: log and continue` everywhere | Classify **fatal** (re-raise → retry → DLQ) vs **non-fatal** (log + metric + continue) before writing the catch |
| Pipelines | Special cases stacked on the happy path | Chain-of-responsibility with `STOP` semantics; finalization chain always runs; guardrails run **last** |
| Ownership | Rules copied across services | The owning service decides; move the rule, delete the copy |
| Boundaries | `dict` threaded through functions | Pydantic at the edge, `extra="ignore"`, explicit null coercion (`or []`, `or {}`) |
| Observability | High-cardinality dimensions, metrics in loops | Low-cardinality dimensions only; `trace_id` as metadata; handler metrics from the base class |
| Tests | Happy path, `assert_called`, patched at the definition site | Gherkin scenarios, exact contracts, production-shaped fixtures, failure paths, the test that would have caught it |
| Review | "Looks fine" | Question-first: ownership, sequencing, nullable fields, exact tests, right base branch |
| Delivery | One giant MR | One behaviour per MR, `Problem: / Solution:`, docs in the same MR, measured numbers |
| LLM | The model decides first | Deterministic layers first; the LLM verifies and cites rules; golden sets are sacred |
| Infrastructure | `terraform apply`, guessed autoscaling | The wrapper tool, modules first, `mock_outputs`, tags on everything, numbers after a load test |

## The skills

Each skill is surfaced as `principal-software-engineer:<name>`.

| Skill | Load it when |
| --- | --- |
| `playbook` | Starting any task in this style: who the archetype is, the loop, the 21 non-negotiables, routing |
| `coding` | Writing or refactoring Python: Pydantic v2, typing, handlers, nulls, errors, config, seams |
| `system-design` | Designing a service, pipeline, API, event flow, failure modes, scale/cost |
| `testing` | Writing, fixing or reviewing pytest suites: Gherkin scenarios, fixtures, mocks, regressions |
| `code-review` | Reviewing an MR/PR or writing review comments; when to approve |
| `observability` | EMF metrics, structlog logs, dashboards, alarms, audit records |
| `infrastructure` | Terraform modules, Terragrunt environments, AWS resources, CI/CD, Docker, deploy scripts |
| `llm-verification` | DSPy signatures/modules, prompt rules, program optimisation, model upgrades, evals |
| `delivery` | Branches, MR/PR text, releases, README/ADR/rules docs, commit messages |
| `domain-glossary` | Naming the things precisely in a record-matching / entity-resolution / verification domain, or building a glossary for your own domain |

Start with `playbook`; it routes you to the rest.

## Install

Paths below are relative to the repo root unless prefixed with `~/` (your home
directory). After installing, reload the harness or start a new session so the
skills appear in its skill list.

Clone once and reuse the folder:

```bash
git clone https://github.com/stabgan/principal-software-engineer-plugin.git
cd principal-software-engineer-plugin
```

### Claude Code — plugin (recommended)

The repository is its own marketplace (`principal-software-engineer-plugin`).

```bash
claude plugin marketplace add stabgan/principal-software-engineer-plugin
claude plugin install principal-software-engineer@principal-software-engineer-plugin
```

Or from inside a session:

```
/plugin marketplace add stabgan/principal-software-engineer-plugin
/plugin install principal-software-engineer@principal-software-engineer-plugin
```

From a local clone:

```bash
claude plugin marketplace add /path/to/principal-software-engineer-plugin
claude plugin install principal-software-engineer@principal-software-engineer-plugin
```

Verify with `claude plugin list` — you should see
`principal-software-engineer` and its 10 skills.

### Claude Code — skills directory (no plugin)

Claude Code reads `.claude/skills/<name>/SKILL.md` (project) and
`~/.claude/skills/<name>/SKILL.md` (personal). It does **not** read
`.agents/skills/` — copy here as well if you also use another harness.

```bash
# personal — every project on this machine
mkdir -p ~/.claude/skills
cp -R skills/* ~/.claude/skills/

# project — committed with the repository
mkdir -p .claude/skills
cp -R skills/* .claude/skills/
```

### Universal skills directory (`.agents/skills/`)

Codex, Cursor, Gemini CLI, GitHub Copilot CLI, OpenCode, Kilo Code, Roo Code,
Zed, goose, Windsurf/Devin Desktop and Cline read `.agents/skills/` (project)
and `~/.agents/skills/` (personal) next to their own folders.

```bash
# personal
mkdir -p ~/.agents/skills
cp -R skills/* ~/.agents/skills/

# project
mkdir -p .agents/skills
cp -R skills/* .agents/skills/
```

If the team also uses Claude Code, add the `.claude/skills/` copy above, or
symlink `.claude/skills -> .agents/skills` where the harness supports it.

Or use the cross-agent CLI (detects your installed agents and writes to their
folders):

```bash
npx skills add stabgan/principal-software-engineer-plugin
```

### Cursor

Cursor reads `.cursor/skills/` (project), `~/.cursor/skills/` (personal) and
also `.agents/skills/` and `.claude/skills/`. Prefer **copies, not symlinks**
(Cursor's skill discovery has historically ignored symlinks).

```bash
mkdir -p .cursor/skills
cp -R skills/* .cursor/skills/
```

### OpenAI Codex

Codex reads `.agents/skills/` in every folder from where you launch up to the
repo root, and `~/.agents/skills/` globally. `.codex/skills/` is also
recognised.

```bash
mkdir -p .agents/skills
cp -R skills/* .agents/skills/
# or, global:
mkdir -p ~/.agents/skills && cp -R skills/* ~/.agents/skills/
```

Codex can also install skills with `$skill-installer` or list them with
`/skills`.

### Gemini CLI

Gemini CLI reads `.gemini/skills/` (workspace) and `~/.gemini/skills/` (user),
and accepts `.agents/skills/` as an alias.

```bash
mkdir -p .gemini/skills
cp -R skills/* .gemini/skills/
# or, user scope:
mkdir -p ~/.gemini/skills && cp -R skills/* ~/.gemini/skills/
```

Gemini CLI also has its own installer: `gemini skills install` with a git URL
or a local folder, or `/skills link` inside a session.

### Windsurf / Devin Desktop

Windsurf (now documented as Devin Desktop) reads `.windsurf/skills/` (legacy),
`.devin/skills/` and `.agents/skills/` in the project; `~/.codeium/windsurf/skills/`
or `~/.config/devin/skills/` (or `~/.agents/skills/`) for the user.

```bash
mkdir -p .windsurf/skills
cp -R skills/* .windsurf/skills/
```

### Cline

Cline reads `.cline/skills/` (recommended), `.clinerules/skills/` and
`.claude/skills/` in the project; `~/.cline/skills/` globally.

```bash
mkdir -p .cline/skills
cp -R skills/* .cline/skills/
```

### GitHub Copilot CLI

Copilot CLI reads `.agents/skills/` and `.github/skills/` in the project and
`~/.copilot/skills/` globally. It also has `gh skill` (search, install, update,
publish) and `/skills list` in the CLI.

```bash
mkdir -p .github/skills
cp -R skills/* .github/skills/
```

### OpenCode

OpenCode reads `.agents/skills/` or `.opencode/skills/` in the project, and
`~/.config/opencode/skills/` globally.

```bash
mkdir -p .opencode/skills
cp -R skills/* .opencode/skills/
```

### Continue

Continue reads `.continue/skills/` in the project and `~/.continue/skills/`
globally.

```bash
mkdir -p .continue/skills
cp -R skills/* .continue/skills/
```

### Aider — conventions file, not skills

Aider has no `SKILL.md` folder. It loads a conventions file with `--read` or
`/read`. [harnesses/aider/CONVENTIONS.md](harnesses/aider/CONVENTIONS.md) is a
compact adaptation: it holds the loop, the non-negotiables and a pointer to the
skills.

```bash
aider --read harnesses/aider/CONVENTIONS.md
# or inside a session:
/read harnesses/aider/CONVENTIONS.md
```

### Any other harness — manual copy

Every harness that supports the Agent Skills format reads
`<skills-dir>/<skill-name>/SKILL.md`. Copy each folder, keeping the skill name
equal to the folder name.

```bash
mkdir -p <your-skills-dir>
cp -R skills/* <your-skills-dir>/
```

### The install script

`scripts/install.sh` writes the skills into one or more harness folders for you.

```bash
# one harness, project scope (default: current directory)
./scripts/install.sh claude
./scripts/install.sh agents
./scripts/install.sh cursor

# several at once
./scripts/install.sh claude agents cursor

# personal scope (home directory)
./scripts/install.sh --global claude agents

# discover the harnesses installed on this machine
./scripts/install.sh --list
```

Targets: `claude`, `agents`, `cursor`, `codex`, `codex-home` (global only),
`gemini`, `copilot`, `windsurf`, `cline`, `continue`, `opencode`, `aider`
(prints the `--read` command).

## Use

Once installed, the plugin loads itself when a task matches a skill
description. You can also ask for a skill directly in Claude Code:

```
/principal-software-engineer:coding
/principal-software-engineer:system-design
/principal-software-engineer:code-review
```

Typical prompts:

- "Review this MR the way a principal engineer would." → `code-review`
- "Design the retry and DLQ path for this consumer before we write code." →
  `system-design`, then `coding`
- "Write the failing test first for this bug fix." → `testing`
- "What should we measure for this handler?" → `observability`
- "Should the LLM decide this, or a deterministic rule?" → `llm-verification`
- "Write the MR description for this change." → `delivery`

## What is in the box

```
principal-software-engineer-plugin/
├── .claude-plugin/
│   ├── plugin.json           ← plugin manifest (Claude Code)
│   └── marketplace.json      ← self-hosted marketplace entry
├── README.md                 ← this file
├── FINGERPRINT.md            ← what makes this principal engineer (the why)
├── PROVENANCE.md             ← where the patterns come from, and the limits
├── LICENSE                   ← MIT
├── harnesses/
│   ├── AGENTS.md             ← pointer for harnesses without skills
│   └── aider/CONVENTIONS.md  ← Aider conventions adaptation
├── scripts/
│   └── install.sh            ← installs skills into harness folders
└── skills/
    ├── playbook/SKILL.md
    ├── coding/SKILL.md
    ├── system-design/SKILL.md
    ├── testing/SKILL.md
    ├── code-review/SKILL.md
    ├── observability/SKILL.md
    ├── infrastructure/SKILL.md
    ├── llm-verification/SKILL.md
    ├── delivery/SKILL.md
    └── domain-glossary/SKILL.md
```

## The soul

The rules are the surface; [FINGERPRINT.md](FINGERPRINT.md) is the reason.
Short version:

- **Design first, measure before choosing.** Write the layers, failure modes
  and invariants before the first class. Measure before tuning a threshold.
- **Deterministic before probabilistic.** The LLM is the last resort; every
  deterministic layer can promote-and-stop or pass through, never error the
  flow.
- **The owning service decides.** Duplicated rules are a design bug.
- **An infrastructure failure never changes the user-visible answer.**
- **Precision over recall.** A false positive is worse than a false negative;
  thresholds come with `n`, CI and a per-entity breakdown.
- **Golden sets are sacred.** Never fix a golden failure by adding that sample
  to training.
- **Every decision is a named, logged, counted event.**
- **Write the test that pins the line you changed** — run it failing first.
- **One behaviour per merge request**; docs travel with the code.
- **Delete what the change makes dead, in the same commit.**
- **A `ponytail:` workaround names the issue and the condition to replace it.**
- **Finish.** Stop exploring when more would not change the decision; say which
  approach won, what was rejected and why, and what stays uncertain.

Every skill carries the same shape: the principle and why it matters, the
rules with ✅ positive and ❌ negative examples, critical-thinking prompts,
how to adapt to another stack, what a principal engineer pushes back on, and a
checklist.

## Provenance and limits

See [PROVENANCE.md](PROVENANCE.md). The patterns were distilled from a full
read of one engineer's commit history, merge requests and review comments; all
company, product and personal names were removed and the examples generalised.
The skills are opinionated — treat them as a starting position to argue with,
not a compliance checklist.

## License

MIT. See [LICENSE](LICENSE).
