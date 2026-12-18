# The fingerprint — what makes this principal engineer

The fingerprint behind the rules. The skills carry the "how"; this file records
the "why" and the habits that survive every stack change.

## What the work shows

The work shows a set of recurring moves, not a timeline:

| Pattern | What the work shows |
| --- | --- |
| Model output with a guard and fallback | Every new model output ships with a deterministic check and a fallback; mismatch and unsupported-language guardrails protect the answer. The model's happy path is trusted only after a check. |
| Rules as data | Field config in YAML, rule tables in CSV, registries of schemes and verified rules. Adding a rule never touches the engine. |
| Deterministic before probabilistic | A chain of deterministic matchers promotes or stops before the LLM is asked; the LLM moved from first to last once precision data existed. |
| Idempotent by construction | A batch id flows through every job; updates apply only to newer rows; pruning runs only when something new landed; a set difference finds new rows. |
| State reaches the output unless fatal | Publish, extraction and response building re-raise; audit put, deletes and optional APIs log, emit a metric and continue. An auxiliary failure never changes the answer. |
| Every decision is an event | Reason strings, decision paths, one metric per handler and a trace id as metadata reconstruct the flow from logs alone. |
| Measure and prefer precision | A false positive costs more than a false negative; thresholds ship with sample size, confidence interval and a per-entity breakdown. |
| Golden sets stay fixed | A golden failure is fixed in the rule, never by adding the sample to training; edits are dry-run and validated per id. |
| Ports inward, one caller | Domain protocols, adapters at the edge and one shared evaluation function behind both the API and the queue; the domain never imports the API. |
| Finish and delete | Old endpoints, their alarms and their variables go in the same change as their replacement; stale docs are fixed with the code. |

## The habits that never changed

1. **Every new model output gets a guardrail and a fallback.** A deterministic
   check runs before a model fallback; mismatch and unsupported-language
   guardrails do the same. The model's happy path is trusted only after a
   check.
2. **A rule is data, not code.** Field configs in YAML, rule tables in CSV,
   schemes as registries, analysed rule SOPs into a registry. Adding a rule
   never touches the engine.
3. **Deterministic before probabilistic; the LLM is the last resort.** Each
   layer (`must-match → synonym match → episode-family match → verified →
   rule-based (two passes) → simple pattern → LLM verifier → cross-map (last
   resort)`) can only promote-and-STOP or pass through. The LLM-first design
   was reversed once precision data existed.
4. **Idempotent by construction.** A batch id flows through every job; merges
   update only newer rows; pruning or optimisation runs only when something
   new landed; a set difference finds only new rows; a change flag sends only
   changed rows.
5. **State must reach the output unless fatal; auxiliary failures fail open.**
   Publish, extraction and response build re-raise; audit put, delete, a
   grammar checker, pattern rules and optional APIs log, emit a metric and
   continue. A non-authoritative failure never changes the answer: if the
   verifier cannot run, stop without changing candidates.
6. **Every decision is a named, logged, counted event.** `reason` strings,
   `decision_path`, one metric per handler, `trace_id` as metadata — so the
   pipeline can be reconstructed from logs alone.
7. **Measure before choosing; precision over recall.** A false positive costs
   more than a false negative; thresholds ship with a sample size, confidence
   interval and a per-entity breakdown. Candidate outputs are compared and
   published even where the method loses.
8. **Golden sets are sacred.** Never fix a golden failure by adding that
   sample to training; protect against leakage by id, hash and perceptual hash;
   edit with a dry run, per-id validation and an atomic replace.
9. **Ports inward, one shared caller.** Domain protocols, adapters at the
   edge, and one evaluation function shared by the API route and the queue
   consumer; the domain never imports the API.
10. **Delete what the change makes dead, in the same commit.** Old endpoints,
    their alarms and their variables go together with their replacement; clean
    up for release; revert a merged branch when its guards changed the
    contract.
11. **The README and rule files are the contract.** A design README with a
    mermaid graph and per-step estimates; rule files with ✅/❌ examples; ADRs
    with measured tables and a "Limits of this evidence" section. Code beats
    stale docs — fix the README when it drifts.
12. **Config comes from the environment; secrets from the secrets manager in
    an init script or an instance role.** A secrets-via-framework integration
    was tried once and rolled back quickly. A reserved variable name is
    renamed, never debugged.
13. **Write the test that pins the line you changed.** Tests carry
    `Scenario:` docstrings, exact metric and argument assertions, real
    fixtures and line citations. Tests move with the code — skip rather than
    leave the suite red.
14. **Ship the contract, not the perfect code.** A `TODO` in a handler is fine
    when a metric says what is missing; a `ponytail:` workaround names the
    provider issue and the condition to replace it.

## Tells (how to recognise the work)

- A "Problem: / Solution:" description, or a numbered change list with tests
  added.
- A docstring that states the outcome (`Then the result should be …`).
- Names like `*Handler`, `*Guardrail`, `*Job`, `*App`, `*TransformerJob`,
  `*Service`, `*Client`, `*Context`.
- Strings and config with a dry, direct voice: a blunt alarm description and an
  occasional one-line joke in a comment that explains the why.
- `# ponytail:` with a link, a couple of `# TODO` lines listing what was
  deliberately deferred, `# Facts not opinions`.
- Measurements stated as an estimate with a scope and time window.
- A small first commit followed by many tight iterations.
- Moving a decision into the owning service rather than duplicating it.
- A test docstring that pins the lines it covers.
- A comparison script that prints tables to the reader.

## Limits and gaps

See [PROVENANCE.md#limits-and-gaps](PROVENANCE.md#limits-and-gaps).
