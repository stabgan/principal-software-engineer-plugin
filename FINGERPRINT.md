# The fingerprint — what makes this principal engineer

The personal fingerprint behind the rules. The skills carry the "how"; this
file records the "why" and the habits that survive every stack change.

## The arc (what they were doing, and what it shows)

| When | Work | What it shows |
| --- | --- | --- |
| 2024 → 2025 | A multilingual content pipeline: a T5 translation script, field-config YAML, sentence splitting, pass-through detection, a **repeating-phrase detector → cloud translation fallback**; then a Step Functions + Terraform/Terragrunt training pipeline; Spark delta-table jobs | ML output needs a guard and a fallback; a state machine with per-step estimates; idempotent batch ids; table maintenance only on change |
| 2025 → 2026 | An editorial description service: Java Spring Boot API + Python consumer; Postgres → S3; Snowflake IDs; event payloads; a grammar checker; a **LangGraph + DSPy rule-refinement loop (CSV rules, 3 attempts, judge pass score)**; Helmfile/Kaniko CI; Vault init script; a model proxy API; proofread command; English-variant translation | Vault rolled back within two weeks (env vars instead); a token deleted, not deprecated; copy the last DSPy pipeline per new capability; a translation history as a first-class output; command enums on both sides of the wire |
| 2025 → 2026 | A model gateway (batch inference router + per-model parameter guards; workload-identity credential refresh) and a greenfield verification pipeline | Chain-of-responsibility `Handler` base with free timing metrics; Pydantic v2 with `populate_by_name`/`extra="ignore"`; fatal vs non-fatal error taxonomy in a rule file; SQS → S3 → Lambda → Kafka with an audit stream |
| 2026 | Verification handlers and guardrails: mismatch guardrails, verified-candidate promotion, synonym match, simple pattern matching, S3 delete, field metrics, `MAX_VERIFIER_CANDIDATES = 2` / `MAX_RESPONSE_CANDIDATES = 10` | A guardrail restores the original payload and demotes rather than keeping stale state; `-1` sentinel not omission for absent numbers; verify 2, return 10; exact-name tests; the error-handling rule file written as a contract |
| 2026 | A create-decision API rewrite around deterministic identity: **cross-map moved last**, rule-based matcher two-pass, episode-title pattern 90%, create-decision enrichment, shared HTTP clients, Terragrunt service URLs, a monitoring doc (Logs Insights SQL) | The LLM went from first to last ("deterministic mapping is cheaper, but the LLM had better precision when it could still act"); root number from the canonical id beats a localised title; ambiguity fails safe; catalog-scoped stop list; every branch tested with a real fixture |
| 2026 | The production shape: SQS Lambda + FastAPI sharing one evaluation function, a GPU endpoint, `perf_counter` timings, audit JSONL; an evidence store; a contextual matcher; an imagery pipeline with ADRs; a model inference scaffold | `ponytail:` workaround labels with issue links; golden sets sacred; measure then disclose limits; revert over defensive layering; shared endpoint stack split from the generated project; ports and inward dependency |

## The habits that never changed

1. **Every new model output gets a guardrail and a fallback.** In 2024 a
   repeating-phrase detector fell back to a cloud translator; in 2026 the
   mismatch / prevent-mapping / unsupported-language guardrails. The model's
   happy path is trusted only after a check.
2. **A rule is data, not code.** Field configs in YAML, translation rules in
   CSV (`rule-id, language, program-type, prompt, judge-prompt,
   judge-pass-score, primary/backup models`), schemes as registries, analysed
   rule SOPs into a registry. Adding a rule never touches the engine.
3. **Deterministic before probabilistic; the LLM is the last resort.** Each
   layer (`must-match → synonym → episode-family → verified → rule-based →
   simple pattern → verifier → cross-map`) can only promote-and-STOP or pass
   through. They reversed their own LLM-first design once they had precision
   data.
4. **Idempotent by construction.** `batch_id` flows through every job; Delta
   merges on `batch_id`; `vacuum/optimize` only when something new landed;
   `WHEN MATCHED AND source.creation_dt < target.creation_dt THEN UPDATE SET`
   stops out-of-order regressions; a left-anti join finds only new rows;
   `has_update` sends only changed rows.
5. **State must reach the output unless fatal; auxiliary failures fail open.**
   Publish, extraction and response build re-raise; audit put, S3 delete, a
   grammar checker, pattern rules and optional APIs log, emit a metric and
   continue. A non-authoritative failure never changes the answer ("Verifier
   could not run. Stop without changing candidates").
6. **Every decision is a named, logged, counted event.** `reason` strings,
   `decision_path`, one metric per handler, `trace_id` as metadata — "so the
   pipeline can be reconstructed from CloudWatch alone".
7. **Measure before choosing; precision over recall.** The metric evolved
   (`correct_match_metric → penalise_false_positive → balanced`), a false
   positive cost more than a false negative, bootstrap CI, per-entity metrics;
   they compared candidate outputs and published where their own method lost.
8. **Golden sets are sacred.** Never fix a golden failure by adding that
   sample to training; leak-protect by id, sha256 and phash; streaming edits
   with dry-run, per-id validation, temp file + `os.replace`.
9. **Ports inward, one shared caller.** `domain/ports.py` protocols, adapters
   in `infrastructure/adapters/`, one evaluation function shared by the
   FastAPI route and the queue consumer; the domain never imports the API.
10. **Delete what the change makes dead, in the same commit** — the old
    serverless endpoint, its alarms and its variables went together when the
    GPU endpoint landed; "clean up for release"; revert a merged branch when
    its guards changed the contract.
11. **The README and rule files are the contract.** A design README with a
    mermaid graph and per-step estimates; rule files with ✅/❌ examples; ADRs
    with measured tables and a "Limits of this evidence" section. Code beats
    stale docs (they fixed the README when it drifted).
12. **Config comes from the environment; secrets from the secrets manager in
    an init script or an instance role.** A secrets-via-framework integration
    was tried once and rolled back in 16 days. A reserved variable name
    (`AWS_REGION`) is renamed (`AWS_REGION_LOCATION`), never debugged.
13. **Write the test that pins the line you changed.** Tests carry
    `Scenario:` docstrings, exact metric/arg assertions, real fixtures,
    line-number citations. Tests move with the code — skip rather than leave
    the suite red.
14. **Ship the contract, not the perfect code.** A `TODO` in a handler is fine
    when a metric says what is missing; a `ponytail:` workaround names the
    provider issue and the condition to replace it.

## Tells (how to recognise the work)

- A "Problem: / Solution:" description, or a numbered change list with tests
  added.
- A docstring that states the outcome ("Then the result should be …").
- Names like `*Handler`, `*Guardrail`, `*Job`, `*App`, `*TransformerJob`,
  `*Service`, `*Client`, `*Context`.
- A small warmth in strings and config: a blunt alarm description, an
  optimistic one ("Get it back in operation!!"), a one-line joke in a comment
  that explains the why.
- `# ponytail:` with a link, a couple of `# TODO` lines listing what was
  deliberately deferred, `# Facts not opinions`.
- Measuring: "Estimated ~ 23 hours", "about 15 minutes for 1 week of requests",
  "over a 15 hour period for 18k invocations", "40 images".
- A small first commit ("Initial commit", "empty commit to allow worktree
  creation") followed by many tight iterations.
- Moving a decision into the owning service rather than duplicating it.
- "covers line 183" / "lines 142-144, 148, 151" in a test's docstring.
- A comparison script printing tables to themselves on a spare afternoon.

## What this plugin does not cover (yet)

- Prose written outside the code host (documents, chat, wikis) was not mined.
- Two repositories were not fully readable; their events were only "pushed
  new".
- Everything after the cutoff date (2026-12-18) is not in the corpus.
- The skills are a starting position, not a compliance rulebook: the reader is
  expected to argue with them and adapt them to their stack.
