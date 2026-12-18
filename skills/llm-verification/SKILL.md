---
name: llm-verification
description: Use when building or changing LLM verification with DSPy — DSPy signatures and ChainOfThought modules, saved optimized programs loaded from JSON paths in the repo, MIPROv2/COPRO/GEPA optimization, a two-stage cheap-then-confirm model strategy, rule IDs in explanations, structured VerifyOut output, model gateway / LiteLLM model config, secrets from Secrets Manager, module-level LM and program caches, and evaluation gates. Load for anything touching prompts, models, training or LLM verification.
---

# LLM verification the way a principal engineer builds it

Most verification systems start as a prompt and end as an unmeasurable pile of
rules. This skill is the opposite: the program is data in the repo, the model
is a sealed port, the explanation cites rule IDs, and every change is gated on
a golden set. The examples below are generic: the verifier service, the
contextual matcher, the create-decision API and the upstream matching service
are all replaceable names.

## The principle

An LLM verifier is a typed decision function with a measurable contract, not a
prompt someone edits in place. **Why it matters:** when the prompt, the model
call and the explanation are tangled together, a model upgrade or a one-line
prompt tweak silently changes decisions on records nobody re-checked. You need
three separate, testable seams: the schema of the decision, the program that
makes it, and the metric that says whether it is better.

## The shape

Put each layer in its own file and keep the package boundaries obvious:

- **DSPy** (`dspy==3.1.3`) for the program; **LiteLLM** for the call. The model is brokered by a model gateway (a Bedrock proxy or equivalent), never called directly: `model="openai/us.anthropic.claude-haiku-5-5"`; `dspy.LM(model=model, api_base=secrets["api_base"], api_key=secrets["api_key"], max_tokens=DEFAULT_MAX_TOKENS, temperature=DEFAULT_TEMPERATURE, extra_body=ANTHROPIC_THINKING_BODY)`.
- **Signature** (one per task) in `prompt/signature/<name>.py`; **module** in `prompt/module/<name>.py` (`dspy.Module`). `forward()` takes typed Pydantic models (`RecordData`, `TopCandidate`) and delegates input mapping to a `SignatureExtractor`.
- **Programs are data in the repo**, not code. Optimized program JSON at `data/programs/<name>/optimized_program.json`; default path const `DEFAULT_PROGRAM_PATH = "data/programs/verifier-program_v1_MIPROv2_ChainOfThought"`, overridable via `VERIFIER_PROGRAM_PATH` / `SIMPLE_MATCH_PROGRAM_PATH`. In Lambda resolve under `LAMBDA_TASK_ROOT`; missing file → `RuntimeError` naming the env var. New optimized programs go in as a "req file"; program and seed data live under DVC (`dvc.yaml`, `data/`).
- **Loading** is module-level, once per process: `dspy.load(program_path, allow_pickle=True)` cached in `provider.py`; `dspy.configure_cache(enable_disk_cache=False, enable_memory_cache=True)` ("disk cache off: Lambda's filesystem is read-only"); `dspy.configure(callbacks=[...], track_usage=True)` per request.
- **Structured output**: `VerifyOut` with `prediction: Literal["match", "no_match"]` and `explanation: str` ("concise explanation citing rule IDs (R1, R2, …)"). `to_verify_out` maps `is_match`/`reasoning` → `VerifyOut`, defaulting to "No reasoning provided". Never trust a raw free-text answer.
- **Rule IDs** live in a registry (`RULES_REGISTRY` in `verifier.prompt.rules`) with stable IDs (R1, R2, …); the explanation cites them; rules and program change in the same MR/PR.
- **LLM-gated handlers** — one per match type where the LLM decides, e.g. `episode-family-match`: "LLM-verify the first candidate when it is `UPSTREAM_VERIFIED` with match type `episode-family-match`; if the LLM confirms, STOP; if it rejects, downgrade to `NORMAL` and continue". Confirm/reject log `EpisodeFamilyMatchConfirmed` / `EpisodeFamilyMatchDemoted`.
- **Verification reason** is written back on the candidate (`candidate.verification_reason = result.explanation`) and kept out of Kafka output (Firehose audit only); `simple_reasoning` is chain-of-thought for audit only, also out of Kafka.
- **Skip the LLM when the owner says so**: an upstream `skip_verifier` flag stops the chain before any LLM work; the verifier is a handler, so don't re-implement skip logic inside it.
- **Caching**: model/provider cache at module level, memory-only in Lambda. "Disable caching for non-Anthropic models" in the model gateway: honor Anthropic cache-control; for any other model ignore `cache_control` but say so — "leave it explicit so the caller sees their parameter and value are wrong or ignored".
- **Secrets**: `LLM_SECRET_NAME` (Secrets Manager), `AWS_REGION_LOCATION`, keys `api_base` and `api_key`, typed `RuntimeError` naming the secret, cached in `_secrets_cache`; never in code. "Add url for secrets."
- **Model upgrades**: a version bump is its own commit/MR ("Upgrade to haiku 5.5", "Support for Claude Haiku 5.5", "Claude 4 models fix"), validated on golden before rollout; the model ID is a metric dimension so the comparison is visible. Env `LLM_MODEL` with default const (`DEFAULT_MODEL`), `SIMPLE_MATCH_MODEL`.
- **Model as an API dependency**: an inference service (endpoint, URL `INFERENCE_SERVICE_URL`, timeout `INFERENCE_TIMEOUT_SECONDS`, flag `ENABLE_INFERENCE`) is a port; failure raises typed dependency errors (HTTP 503 when strict). Constrain the payload: one call does the heavy work, "only return what is needed instead of the entire payload" — the lambda timeout fix took 94% of errors from 90–100s to ~10s.
- **Tracing and metrics**: `LLMMetricsCallback(catalog_id, log)` records `LLMCalls`, `LLMTokensIn`, `LLMTokensOut`; `finalize_metrics()` runs in a `finally` so metrics emit even on error; per-candidate `CandidateConfidence` (0.0–1.0) and `match_position` (first/second/none).
- **Errors**: a model or inference failure inside a candidate verify is caught, logged (`verifier_prediction_failed`), calls `context.add_error`, records `VerifierMatchPosition{match_position: "error"}` with `error_type`; the candidate returns `None` and the handler returns STOP. Don't crash on one bad candidate, and return a no-match decision without an exception path.

**Why:** the model is the least predictable dependency in the system. Letting
it leak into handler code, Kafka payloads or raw strings turns a bad call into
a bad decision you cannot trace or roll back.

✅ Positive — the handler reads a typed decision and never parses text:

```python
result = module.forward(record=record, candidate=candidate)
out = to_verify_out(result)
if out.prediction == "match":
    candidate.verification_reason = out.explanation  # cites rule IDs; audit only
    return STOP
```

❌ Negative — parsing the raw model answer and letting failure reach the queue:

```python
text = lm(...).text  # free text, no schema
if "yes" in text.lower():
    return STOP  # one bad answer becomes a silent stop; no error metric, no rule ID
```

✅ Positive — the program is data with an env override and a named error:

```python
program_path = os.environ.get("VERIFIER_PROGRAM_PATH", DEFAULT_PROGRAM_PATH)
if not os.path.exists(program_path):
    raise RuntimeError("VERIFIER_PROGRAM_PATH missing: %s" % program_path)
```

❌ Negative — the program path is baked into code with no override:

```python
program_path = "/app/data/programs/verifier-program_v1_MIPROv2_ChainOfThought"
# new program needs a code change; missing file fails with a bare path error
```

**Ask yourself:** if the model returns something unexpected, what does the
caller see — a typed no-match, a logged error and a metric, or a crash? Which
layer owns the decision — the handler, the module or the model? If the model
ID changes, where would the before/after comparison show up?

## Training and evaluation

Do not treat training as a separate project; it lives next to the service in
`src/training/` (`verify_program.py`, `verify_program_gepa.py`,
`verify_explorer.py`, `results_analyzer.py`) under `dvc`. DSPy optimizers:
MIPROv2 (the program path name), COPRO and GEPA.

- Keep a stratified golden set (`data/golden/`) and a regression set
  (`data/regression/`) of hard negatives. Labels are ground truth from the
  data labeling / QA team.
- Measure per-field input presence and length (to watch drift), per-model
  call/token counts, match position distribution, and candidate confidence.
- **Gate:** save a program only if metrics are good — better than before.
  "If the metrics are good or better than before, should we save the DSPy
  module/program?" Keep the comparison in the MR/PR; add the program file and
  update the default path in the same change.
- Tests mock the LLM: recorded responses, `mocker.patch` the provider; assert
  the structured output schema and decision paths without network. Do not
  assert on prompt text; assert on the decision and the fields.

**Why:** an LLM verifier regresses quietly. Without a golden set and a
"better than before" gate, a prompt edit or model bump ships on one anecdote
from a developer machine.

✅ Positive — the MR carries the comparison:

```python
assert metrics["precision"] >= baseline["precision"]  # golden set, same seed
assert metrics["fp_count"] <= baseline["fp_count"]    # gate: save only if better
```

❌ Negative — a reasonable-looking prompt change with no gate:

```python
# "prompt reads better now" — merged; golden precision 0.91 -> 0.84, nobody saw it
```

✅ Positive — tests assert the decision path, not the prompt wording:

```python
assert to_verify_out(pred).prediction == "no_match"  # mocked provider, recorded fixture
```

❌ Negative — a test that asserts on the model's prose:

```python
assert "does not match" in pred.explanation  # breaks on any harmless wording change
```

**Ask yourself:** what would disprove the claim that this prompt is better?
Which set is the final holdout, and who is allowed to touch it? If a new
failure is discovered today, which set — golden or regression — does it become?

## Rule-driven refinement loop (LangGraph)

Before the handler-style verifier, a refinement loop
(`translation/llm/graph.py`) ran around a CSV of rules. Reuse this shape when
the LLM must *improve* text under rules rather than judge a match:

- **Rules are data.** `RuleConfigLoader` reads `translation_rules.csv` with
  columns `rule-id, language, program-type, prompt, judge-prompt,
  judge-pass-score, primary-editor-model, backup-editor-model,
  primary-judge-model, backup-judge-model`. Empty language/program-type means a
  global rule; comma-separated languages; `language=None` and
  `program_type=None` match only globals (`get_rules(language, program_type)`).
  Duplicate `rule-id` raises; missing columns or a bad score raise with the
  row number.
- **Two-node subgraph per rule**: `judge_text` → conditional
  `should_loop_decision` → `refine_text` (loop) or `END`. The judge passes
  when `score >= rule.judge_pass_score`; loop while `attempts < 3`; on pass or
  max attempts return `end_of_rule`; reset `refinement_attempts`,
  `current_judge_score`, `current_rule` for each new rule; `rule_processor`
  loops rules and finally sets `enriched_text = current_text`.
- **Outer graph guardrail**: a `language_tool_check` node after processing;
  if `total_issues > 0`, set `enriched_text = None` (the guardrail runs after
  the loop, the same "guardrails last" shape as the verifier pipeline).
- **Models per rule with primary/backup**:
  `dspy.LM(model=f"openai/{name}", api_base=..., num_retries=2,
  api_key=...)`; `dspy.load("/app/data/fixPromptProgram/")` and
  `judgePromptProgram/`; `with dspy.context(lm=...)` around `forward()`.
- **Degrade, don't crash**: editor or judge exceptions and `None` predictions
  keep the old text, increment attempts and continue.

**Why:** an iterative loop hides two failure modes — a judge that passes
anything, and a model that returns nothing. Bounding attempts, keeping old
text on error and running the guardrail after the loop turn both into safe
outputs instead of a dead request.

✅ Positive — bounded loop with old text on failure:

```python
try:
    enriched = refine(current_text)
except Exception:
    log.warning("refine failed, keeping old text")
    return current_text  # attempts still increments; loop stays bounded
```

❌ Negative — unbounded loop and a guardrail that can be skipped:

```python
while judge_score < pass_score:  # no attempt cap; a low judge score loops forever
    current_text = refine(current_text)
```

✅ Positive — the guardrail runs after the loop and fails closed:

```python
if total_issues > 0:
    enriched_text = None  # guardrail last: bad text never ships
```

❌ Negative — the guardrail sits in a branch the loop can skip:

```python
if attempts == 0 and total_issues > 0:  # second iteration bypasses the check
    enriched_text = None
```

**Ask yourself:** if the judge scores every output below the threshold, what
stops the loop? When a backup model is used, is that visible in the metric?
Who owns the CSV — and who else changes when a new column arrives?

## DSPy quirks

DSPy has sharp edges; budget for them instead of discovering them in review:

- `dspy.load(path)` loads a saved program directory, then call
  `module.forward(...)` (not `__call__`); `dspy.context(lm=...)` re-binds the
  LM per call on top of `dspy.settings.configure(llm=...)`.
- A local vLLM endpoint (`https://vllm-…/v1/`) with
  `dspy.LM(model="openai/<model>", api_base=…)` and placeholder
  `api_key="local"`; switch the base URL by env, never in code
  (`Config.model_base_url`).
- `dspy.LM` takes `model`, `api_base`, `api_key`; a newer version dropped
  `num_retries` — tests assert the exact call kwargs, so pin the version.
- A program may be a JSON state file (`module.save()`,
  `ProgramMatcher().load()`) rather than `dspy.load()`'s pickle directory —
  "which expects the pickle directory format". Program, metadata and `.dvc`
  are git-ignored and tracked via DVC; `dvc pull` in the Docker build.
- `.dvc` / `dvc.yaml` pins the training set, golden set and programs; an
  `optimization` docker stage or compose profile runs MIPROv2, COPRO, GEPA.
- Model names per rule come from the rule or env
  (`SPELLING_AND_GRAMMAR_MODEL_NAME`, `LLM_MODEL`); `api_base` comes from
  env (`MODEL_BASE_URL`).
- When a new pattern rule is discovered by analyzing a Firehose dataset
  (`firehose_analyzer.py`, DuckDB), the rule goes into `RULES_REGISTRY` and a
  test named after the incident (`record_id`) is added.

**Why:** DSPy saved-program formats differ between versions, and a
`dspy.LM` call that differs by one kwarg can fail only in the deployed
environment. Pinning the version and asserting the exact call keeps the
local and Lambda behaviour the same.

✅ Positive — explicit per-call context and a locked format:

```python
with dspy.context(lm=local_lm):          # re-binds without touching global config
    result = module.forward(record=record)  # forward, not __call__
```

❌ Negative — assuming the pickle directory always exists:

```python
dspy.load(program_path)  # fails on a JSON state file; no env override, no RuntimeError with the var name
```

✅ Positive — the test asserts the exact `dspy.LM` call kwargs:

```python
assert call_kwargs["num_retries"] == 2  # a version change that drops it fails here
```

❌ Negative — assuming `num_retries` is accepted in every version:

```python
dspy.LM(model=model, api_base=..., api_key=..., num_retries=2)  # new version ignores or rejects it
```

**Ask yourself:** which version of the program format is in the image? If the
program file is missing, does the error name the env var or just the path?
What happens when the vLLM base URL changes between local and deployed?

## Tuning the metric before the prompt

When the model misbehaves, the first move is the **metric**, not the prompt:
`correct_match_metric` → `correct_program_metric` →
`penalize_false_positive_metric` → `_v2` → `balanced_metric`.
`precision_first_metric` grades false positives `-3.0` and false negatives
`0.0` ("precision >> recall"; "we prefer FN over FP"; "a false positive is
worse than a false negative"). Then `bootstrap_precision_ci(1000, seed=42)`,
`calculate_per_entity_metrics`, and confusion-matrix metrics per canonical
entity.

- The metric must use only information the LLM can see: "no `record_id`
  leakage — the metric only uses information the LLM can actually see
  (`is_match` label vs prediction)". Separate evaluation metrics from the
  training metric.
- Training data: goldens stratified by `(entity_type, is_match)`; error
  examples from false negatives feed `scripts/analyze_fns.py` to propose rule
  updates; `scripts/fix_golden_fp_to_tp.py` rewrites golden JSONL/TSV with a
  dry run, per-`record_id` validation, and a temp file plus `os.replace` — no
  partial writes.
- When a golden label itself is wrong, fix the label and the rule it came
  from, not just the single example.

**Why:** a prompt can be adjusted to pass one metric while making the system
worse. If the metric prefers false positives, the optimizer will learn to
over-match; if it reads `record_id`, it rewards leakage.

✅ Positive — precision-first scoring with only observable inputs:

```python
def precision_first_metric(example, pred, trace=None):
    if pred.is_match and not example.is_match:
        return -3.0  # FP: worse than a missed match
    if not pred.is_match and example.is_match:
        return 0.0   # FN: acceptable; the metric sees only label and prediction
    return 1.0
```

❌ Negative — metric reads a field the LLM never sees:

```python
if example.record_id in pred.explanation:  # leakage: LLM cannot see record_id
    return 1.0
```

✅ Positive — a false positive is fixed at the label and the rule:

```python
# golden FP: correct the label, cite rule ID R7, update RULES_REGISTRY, add a regression sample
```

❌ Negative — a quiet fix by appending the sample to training:

```python
# "model got this record wrong" -> append to training set; the rule stays wrong for the next one
```

**Ask yourself:** what does this metric reward at 10x the class imbalance?
Which field can the LLM actually see — and is it in the metric? If the
optimizer gets better scores, what decision got worse?

## How to adapt this to another stack

- **Plain SDK calls instead of DSPy:** keep the signature as a schema, the
  module as a function, and the program as a config/jinja file tracked in the repo;
  assert the same structured output and gate on the same golden metric.
- **LangChain/LangGraph instead of a simple loop:** keep the two-node shape —
  judge then refine/stop — bound the attempts, and put the guardrail after
  the loop; do not hide model calls inside callbacks you cannot count.
- **OpenAI, Anthropic or self-hosted models:** the model ID is a config
  dimension, the call goes through one gateway port, and non-Anthropic cache
  params are ignored explicitly, never passed through silently.
- **Non-Python evaluation harnesses (Go, TypeScript, notebooks):** the
  invariant is unchanged — stratified golden set plus regression hard
  negatives, per-canonical-entity confusion matrix, precision-first scoring,
  and a before/after comparison on every model or prompt change.
- **On-prem queues or another cloud:** Secrets Manager becomes your secret
  store, memory-only cache becomes a shared cache with a TTL, and HTTP 503 on
  a strict dependency failure stays.

**Why:** the stack names change; the seams — typed decision, program file in
the repo, gated metric — are the part that survives a language or cloud move.

✅ Positive — a gateway port in any language:

```go
type InferencePort interface {
    Verify(ctx context.Context, rec RecordData) (VerifyOut, error) // one call, typed
}
```

❌ Negative — the model called directly from the handler in a new stack:

```ts
const text = await client.messages.create({ ... }) // no schema, no seam, untestable
```

✅ Positive — another harness keeps the same gate:

```go
// gate: save the program file only when golden precision >= baseline and FP count <= baseline
```

❌ Negative — porting the prompt without the evaluation harness:

```ts
// "same prompt in TypeScript" — no golden set, no comparison, no confidence metric
```

**Ask yourself:** if you swap the model vendor tomorrow, how many files
change? Which seam is the port, and which is just a helper?

## Pushback

What a principal engineer pushes back on in this area:

- **LLM first, before deterministic layers.** Cheap deterministic paths
  (pre-verified candidate, synonym match ≥ 90%, rule match, simple pattern)
  run first; the expensive model only confirms or verifies a candidate.
- **Free-text model output trusted.** Every decision goes through
  `VerifyOut`; explanations cite rule IDs.
- **A prompt edited without a metric.** If there is no before/after on the
  golden set, the change is not ready.
- **A golden failure fixed by adding the sample to training.** It is a
  labeling or rule problem first (which came from the analyzing error
  examples, which produced the rule); the golden set is not a training dump.
- **Unbounded candidate lists or retry loops.** Bound candidates
  (`MAX_VERIFIER_CANDIDATES = 2`) and attempts.
- **A model upgraded without a golden-set comparison** or without the model
  ID as a metric dimension.
- **Retries without bounds**, and skipping the `finally` on metrics.
- **A skipped prompt rule update** — rules and program ship together.

**Why:** each of these turns a verifiable decision into a prompt experiment
whose effect shows up days later as a bad record stream.

✅ Positive — deterministic paths first, the LLM only confirms a candidate:

```python
candidate = pre_verified_candidate or synonym_match(candidates)  # cheap, deterministic first
if candidate is None:
    return NO_MATCH  # no model call at all
```

❌ Negative — every record goes to the model before any rule is checked:

```python
result = verify_with_llm(record)  # cost and latency on records a rule already decides
```

**Ask yourself:** which of these would you reject in review first, and what
evidence would change your mind? Who owns the rule — and who else changes when
a new match type lands?

## Checklist

- [ ] Signature/module split; typed inputs via the extractor; `VerifyOut`
      output with `Literal` prediction and reasoning.
- [ ] New prompts cite rule IDs; `RULES_REGISTRY` updated with the rule.
- [ ] Program path is a const plus env override; program committed in repo;
      load cached at module level; missing file raises a named error.
- [ ] Cheap stage first; expensive stage only to confirm; candidate count
      bounded.
- [ ] Model ID from an env constant; model ID is a metric dimension; upgrade
      validated on golden.
- [ ] Cache is memory-only in Lambda; non-Anthropic cache parameters ignored
      explicitly.
- [ ] `LLMMetricsCallback` finalized in `finally`; call/token/confidence
      metrics emitted.
- [ ] Failures caught per candidate: log, error, metric, no crash; no silent
      loss of the Kafka message.
- [ ] Tests: mocked LLM, recorded fixtures, schema and decision paths
      covered; golden/regression set updated for the change.
- [ ] Metrics before/after quoted; program saved only when better.

## Related skills

| Skill | Use it for |
| --- | --- |
| `principal-software-engineer:playbook` | the review posture and when to push back |
| `principal-software-engineer:coding` | the module and adapter seams around the verifier |
| `principal-software-engineer:system-design` | the two-stage, dependency-as-port design |
| `principal-software-engineer:testing` | golden/regression sets and mocked-LLM tests |
| `principal-software-engineer:code-review` | reviewing prompt, model and program changes |
| `principal-software-engineer:observability` | LLM metrics, confidence and error metrics |
| `principal-software-engineer:infrastructure` | DVC, Lambda, secrets and gateway config |
| `principal-software-engineer:delivery` | program-as-data and gated rollout |
| `principal-software-engineer:domain-glossary` | rule IDs, match positions and status names |
