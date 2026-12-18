# Principal Software Engineer Plugin

A Claude Code plugin that teaches Claude to work like a **principal software
engineer** — design before code, explicit boundaries, a failure taxonomy before
the happy path, typed code, tests that pin the change, low-cardinality
observability, small safe infrastructure, deterministic guards before LLM
verification, and one behaviour per merge request.

Ten skills distilled from a principal engineer's working history and
generalised; company and product names removed. Examples use a Python/AWS stack
— every skill has a How to adapt section for another stack.

## What changes in Claude

Without this plugin, Claude knows the syntax and APIs. What it does not have by
default are the reflexes below.

| Reflex | Without the plugin | With the plugin |
| --- | --- | --- |
| Error handling | `try/catch: log and continue` everywhere | Classify **fatal** (re-raise → retry → DLQ) vs **non-fatal** (log + metric + continue) before writing the catch |
| Pipelines | Special cases stacked on the happy path | Chain-of-responsibility with `STOP` semantics; finalization chain always runs; guardrails run **last** |
| Ownership | Rules copied across services | The owning service decides; move the rule, delete the copy |
| Boundaries | Raw dictionaries and strings threaded through functions | Validated model at the edge: unknown fields ignored, nulls coerced explicitly (`or []`, `or {}`) |
| Observability | High-cardinality dimensions, metrics in loops | Low-cardinality dimensions only; trace id as metadata; handler metrics from the base class |
| Tests | Happy path only, asserting on mock calls, patching at the definition site | Scenarios, exact contracts, production-shaped fixtures, failure paths, the test that would have caught it |
| Review | "Looks fine" | Question-first: ownership, sequencing, nullable fields, exact tests, right base branch |
| Delivery | One giant change request | One behaviour per change request, `Problem: / Solution:`, docs in the same change, measured numbers |
| LLM | The model decides first | Deterministic layers first; the LLM verifies and cites rules; golden sets are fixed |
| Infrastructure | Direct apply, guessed autoscaling | The wrapper tool, modules first, mocked outputs, tags on everything, numbers after a load test |

## The skills

Each skill is surfaced as `principal-software-engineer:<name>`.

| Skill | Load it when |
| --- | --- |
| `playbook` | Starting any task in this style: the archetype, the loop, the 21 non-negotiables, routing |
| `coding` | Writing or refactoring code: typed boundaries, models, handlers, nulls, errors, config, seams (Python/AWS examples) |
| `system-design` | Designing a service, pipeline, API, event flow, failure modes, scale/cost |
| `testing` | Writing, fixing or reviewing test suites: scenarios, fixtures, mocks, regressions (pytest examples) |
| `code-review` | Reviewing a change request or writing review comments; when to approve |
| `observability` | Metrics, structured logs, dashboards, alarms, audit records (Python/AWS examples) |
| `infrastructure` | Infrastructure modules, environments, cloud resources, CI/CD, Docker, deploy scripts (Terraform/AWS examples) |
| `llm-verification` | Prompts, model verification, rule-based guardrails, program optimisation, model upgrades, evals (DSPy examples) |
| `delivery` | Branches, change-request text, releases, README/ADR/rules docs, commit messages |
| `domain-glossary` | Naming the things precisely in a record-matching / entity-resolution / verification domain, or building a glossary for your own domain |

Start with `playbook`; it routes you to the rest.

## Install

Paths below are relative to the repo root unless prefixed with `~/` (your home
directory). After installing, reload the harness or start a new session so the
skills appear in its skill list.

**Windows:** run the bash commands from WSL or Git Bash; `scripts/install.sh`
requires bash. In PowerShell, use the same harness→directory table with:

```powershell
New-Item -ItemType Directory -Force -Path '<skills-dir>'
Copy-Item -Recurse -Force 'skills\*' '<skills-dir>'
```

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

### Skills folders — one copy recipe

Every harness in this table supports the Agent Skills format and reads
`<skills-dir>/<skill-name>/SKILL.md`. Copy each folder with the same recipe,
keeping the skill name equal to the folder name:

```bash
# run from your project root; use the Personal path from the table for
# personal scope
mkdir -p <skills-dir>
cp -R skills/* <skills-dir>/
```

| Harness | Project `skills-dir` | Personal `skills-dir` |
| --- | --- | --- |
| Claude Code (no plugin) | `.claude/skills/` | `~/.claude/skills/` |
| Universal `.agents/skills/` | `.agents/skills/` | `~/.agents/skills/` |
| Cursor | `.cursor/skills/` | `~/.cursor/skills/` |
| OpenAI Codex | `.agents/skills/` (also `.codex/skills/`) | `~/.agents/skills/` |
| Gemini CLI | `.gemini/skills/` (accepts `.agents/skills/`) | `~/.gemini/skills/` |
| Windsurf / Devin Desktop | `.windsurf/skills/` (legacy), `.devin/skills/`, `.agents/skills/` | `~/.codeium/windsurf/skills/` or `~/.config/devin/skills/` |
| Cline | `.cline/skills/` (also `.clinerules/skills/`, `.claude/skills/`) | `~/.cline/skills/` |
| GitHub Copilot CLI | `.github/skills/` or `.agents/skills/` | `~/.copilot/skills/` |
| OpenCode | `.opencode/skills/` or `.agents/skills/` | `~/.config/opencode/skills/` |
| Continue | `.continue/skills/` | `~/.continue/skills/` |

Or let the script write them for you (add `--global` for personal scope):

```bash
./scripts/install.sh claude      # Claude Code skills directory
./scripts/install.sh agents      # universal .agents/skills/
./scripts/install.sh cursor      # Cursor
./scripts/install.sh codex       # OpenAI Codex
./scripts/install.sh gemini      # Gemini CLI
./scripts/install.sh copilot     # GitHub Copilot CLI
./scripts/install.sh windsurf    # Windsurf / Devin Desktop
./scripts/install.sh devin       # Devin (.devin/skills/; --global → ~/.config/devin/skills/)
./scripts/install.sh cline       # Cline
./scripts/install.sh opencode    # OpenCode
./scripts/install.sh continue    # Continue
./scripts/install.sh agents-md   # copy harnesses/AGENTS.md to ./AGENTS.md if absent
```

#### Harness-specific notes

- **Universal `.agents/skills/`**: Codex, Cursor, Gemini CLI, GitHub Copilot
  CLI, OpenCode, Kilo Code, Roo Code, Zed, goose, Windsurf/Devin Desktop and
  Cline read it. If the team also uses Claude Code, add the `.claude/skills/`
  copy above, or symlink `.claude/skills -> .agents/skills` where the harness
  supports it.
- **Cursor**: reads `.cursor/skills/` (project), `~/.cursor/skills/` (personal)
  and also `.agents/skills/` and `.claude/skills/`. Prefer **copies, not
  symlinks** (Cursor's skill discovery has historically ignored symlinks).
- **OpenAI Codex**: reads `.agents/skills/` in every folder from where you
  launch up to the repo root, and `~/.agents/skills/` globally.
  `.codex/skills/` is also recognised. Codex can also install skills with
  `$skill-installer` or list them with `/skills`.
- **Gemini CLI**: reads `.gemini/skills/` (workspace) and
  `~/.gemini/skills/` (user), and accepts `.agents/skills/` as an alias.
  Gemini CLI also has its own installer: `gemini skills install` with a git URL
  or a local folder, or `/skills link` inside a session.
- **Windsurf / Devin Desktop**: Windsurf (now documented as Devin Desktop)
  reads `.windsurf/skills/` (legacy), `.devin/skills/` and `.agents/skills/` in
  the project; `~/.codeium/windsurf/skills/` or `~/.config/devin/skills/` (or
  `~/.agents/skills/`) for the user.
- **Cline**: reads `.cline/skills/` (recommended), `.clinerules/skills/` and
  `.claude/skills/` in the project; `~/.cline/skills/` globally.
- **GitHub Copilot CLI**: reads `.agents/skills/` and `.github/skills/` in the
  project and `~/.copilot/skills/` globally. It also has `gh skill` (search,
  install, update, publish) and `/skills list` in the CLI.
- **OpenCode**: reads `.agents/skills/` or `.opencode/skills/` in the project,
  and `~/.config/opencode/skills/` globally.
- **Continue**: reads `.continue/skills/` in the project and
  `~/.continue/skills/` globally.

Or use the cross-agent CLI (detects your installed agents and writes to their
folders):

```bash
npx skills add stabgan/principal-software-engineer-plugin
```

### AGENTS.md-only harnesses

Some harnesses read a single `AGENTS.md` instead of `SKILL.md` folders.
`harnesses/AGENTS.md` is the compact entry point: copy it to a project
`AGENTS.md`, or pass it as context where the harness accepts a context file.
It points to `skills/<name>/SKILL.md` for the full guidance.

```bash
cp harnesses/AGENTS.md ./AGENTS.md
```

`./scripts/install.sh agents-md` copies `harnesses/AGENTS.md` only when
`AGENTS.md` does not exist in the project; if one exists, it prints a note and
leaves it untouched. Merge by hand if you want its rules alongside your
existing `AGENTS.md`. If the harness also loads `SKILL.md` folders, use the
skills install above instead.

### Aider — conventions file, not skills

Aider has no `SKILL.md` folder. It loads a conventions file with `--read` or
`/read`; [harnesses/aider/CONVENTIONS.md](harnesses/aider/CONVENTIONS.md) is
the Aider entry point and points to `harnesses/AGENTS.md` for the loop and
non-negotiables and to the skills list.

```bash
aider --read harnesses/aider/CONVENTIONS.md
# or inside a session:
/read harnesses/aider/CONVENTIONS.md
```

`./scripts/install.sh aider` prints the same command.

### The install script

`scripts/install.sh` writes the skills into one or more harness folders for
you. `./scripts/install.sh --list` is the authoritative target list; the
script's target map is the single source of truth.

```bash
# one harness, project scope (default: current directory)
./scripts/install.sh claude
./scripts/install.sh agents
./scripts/install.sh cursor

# several at once
./scripts/install.sh claude agents cursor

# personal scope (home directory)
./scripts/install.sh --global claude agents

# copy harnesses/AGENTS.md into ./AGENTS.md if absent
./scripts/install.sh agents-md

# discover targets and destinations
./scripts/install.sh --list
```

`--list` shows every target: `claude`, `agents`, `cursor`, `codex`, `gemini`,
`copilot`, `windsurf`, `devin`, `cline`, `continue`, `opencode`, `aider` and
`agents-md`. `aider` prints the `--read` command; `agents-md` copies
`harnesses/AGENTS.md` only when `AGENTS.md` is absent; `--global` writes to
personal folders.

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
│   ├── marketplace.json      ← self-hosted marketplace entry
│   └── icon.png              ← plugin listing icon
├── README.md                 ← this file
├── FINGERPRINT.md            ← what makes this principal engineer (the why)
├── PROVENANCE.md             ← where the patterns come from, and the limits
├── LICENSE                   ← MIT
├── harnesses/
│   ├── AGENTS.md             ← compact entry point for harnesses without skills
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

See [PROVENANCE.md](PROVENANCE.md) for the corpus, the limits and what was
removed. The skills are opinionated — treat them as a starting position to
argue with, not a compliance checklist.

## License

MIT. See [LICENSE](LICENSE).
