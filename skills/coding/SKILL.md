---
name: coding
description: Use when writing or refactoring Python — Pydantic v2 models with camelCase aliases, typed `X | None` APIs, Google-style docstrings, chain-of-responsibility handlers that override `_execute()`, explicit null coercion, typed exceptions, env-var config constants, module-level Lambda caches and injectable clients. Load for any Python model, handler, extractor, builder, publisher, client or config edit.
---

# Write Python the way a principal engineer writes it

**The principle.** Treat Python as a typed, explicit contract: validate once at the boundary, coerce bad shapes where they arrive, keep each handler small and ordered, and let unexpected errors propagate. A service should be boring to change because every decision has a name, a reason and a test.

**Why it matters.** Most Python incidents are shape errors at the boundary — a null, a renamed field, an unexpected type, a mutable payload shared between steps. A `dict` threaded through functions moves the failure to the call site; a bare `except` hides it until a retry is exhausted; a mutable default shares state between invocations. Explicit models, typed errors and coercion at extraction make the failure appear where the fix is cheap.

## Stack defaults

Use one toolchain per repository: Python 3.13/3.14 (`requires-python = ">=3.14"`), `uv` only (`uv sync --frozen`, `uv add`, `uv run pytest`), Pydantic v2, `from __future__ import annotations` in annotation-heavy modules, ruff (`line-length = 100`, `select = ["E", "F", "I", "W"]`), mypy `strict = true` with `warn_return_any` and `warn_unused_ignores`, pytest with pytest-mock, pytest-cov and pytest-asyncio, structlog, AWS Lambda Powertools, boto3 and `immutabledict`.

**Why.** One toolchain per repository turns style into a command CI can run instead of a discussion in review; strict type checks only say something when the same versions run locally and in the pipeline.

**✅ Positive example**
```python
# pyproject.toml
[tool.ruff]
line-length = 100
[tool.ruff.lint]
select = ["E", "F", "I", "W"]
[tool.mypy]
strict = true
warn_return_any = true
warn_unused_ignores = true
```
One toolchain, one set of commands: CI runs the same checks a developer runs before pushing.

**❌ Negative example**
```python
# installed ad hoc on each machine
pip install pydantic requests structlog
black . && isort .
```
No lockfile and no shared config: two developers run different versions, and mypy either misses the stubs or fails only in CI.

**Critical-thinking prompt:** Which tool enforces the contract here — the reviewer's memory, or CI? If the reviewer is absent, what fails?

## Pydantic models

Put models in one module per direction (`models/input.py`, `models/output.py`). Every class carries a one-line docstring and every field a `Field(..., description=...)`; Python names are snake_case, wire aliases camelCase, and the model sets `model_config = {"populate_by_name": True, "extra": "ignore"}`. Coerce bad input shapes in `field_validator(..., mode="before")` rather than rejecting the message. Never use mutable defaults: `Field(default_factory=list)` and `default_factory=dict`. Use `Literal[...]` for closed sets and `Enum` for flow states (`PipelineState.CONTINUE/STOP`). Change a model with `model.model_copy(update={...})`, never by mutation. Never mutate an incoming payload to "fix" it: keep `original_payload: immutabledict` and convert in a `mode="before"` validator. Serialize by alias and drop what must not leave (`model_dump(by_alias=True, exclude_none=True, exclude={"candidates": {"__all__": {"verification_reason", "simple_reasoning"}}, "create_decision": True})`); a field that must appear even when falsy is added after the dump (`data["createDecision"] = self.create_decision`).

**Why.** The model is the boundary contract; explicit aliases, descriptions and coercing validators let every later function trust the typed value. An incoming payload is evidence, not scratch space, so mutating it destroys the audit trail and makes failures impossible to reproduce.

**✅ Positive example**
```python
class RecordData(BaseModel):
    """Canonical matchable fields for one upstream record."""

    titles: list[str] = Field(default_factory=list, description="Episode/movie titles")
    sources: list[str] = Field(default_factory=list, description="Source call signs")
    original_air_date: str | None = Field(None, alias="originalAirDate", description="First air date")
    catalog_id: str = Field(..., description="Owning catalog id")
    model_config = {"populate_by_name": True, "extra": "ignore"}

    @field_validator("sources", mode="before")
    @classmethod
    def normalize_sources(cls, value: Any) -> list[str]:
        """Treat missing or unexpected source shapes as an empty list."""
        if value is None or not isinstance(value, list):
            return []
        return value
```
Callers get `list[str]`; a null or a single string from the upstream becomes an empty list here. A `primary_source` property strips the first call sign and turns a blank into `None`.

**❌ Negative example**
```python
class RecordData(BaseModel):
    titles = []
    sources: list[str]
    originalAirDate: str | None
```
No alias policy, no descriptions and no coercion: callers cannot tell what shape `sources` has, a null reaches the handler and crashes on iteration, and a rename breaks silently.

**Critical-thinking prompt:** Which field can arrive as `null`, a list or a single string — and what does the next consumer see if that normalization is missing?

## Typing and function shape

Use modern annotations only — `list[str]`, `dict[str, Any]`, `X | None`, never `Optional` — and add `from __future__ import annotations` to annotation-heavy modules. Use `Any` sparingly and name why (`log: Any = None  # Bound logger`). Every public function and helper has a Google-style docstring with `Args:`, `Returns:` and `Raises:`, even a 15-line helper. A module docstring says what the module does and who uses it. Small pure helpers live next to their user and start with `_` (`_should_check`, `_reject_match`, `_record_id_sort_key`, `_to_date`, `_calculate_episode_percentage`). Thresholds and constants are module-level UPPER_SNAKE with a comment: `EPISODE_PERCENTAGE_THRESHOLD = 0.90`, `MAX_VERIFIER_CANDIDATES = 2`, `MAX_RESPONSE_CANDIDATES = 10`, `BLOCKED_CATALOG_ID = "cat-a"`, `BLOCKED_PROGRAM_IDS = frozenset({111111, 222222})`. Long keyword calls put one argument per line inside the parentheses, closing on its own line.

**Why.** The signature and the docstring are what a caller reads before deciding whether to trust the function; `Optional` and unjustified `Any` blur the null contract the rest of the module relies on. A comment beside a constant turns a magic number into a rule someone can review.

**✅ Positive example**
```python
"""Build the outbound decision response for the service."""

def _to_date(value: str | None) -> date | None:
    """Parse an ISO date, returning None for blank input.

    Args:
        value: Raw date string from the upstream payload.
    Returns:
        Parsed date, or None when the input is blank.
    Raises:
        ValueError: If a non-blank value is not an ISO date.
    """
    if not value:
        return None
    return date.fromisoformat(value)
```
The signature says `date | None`; the docstring says which input gives `None` and which raises.

**❌ Negative example**
```python
from typing import Optional
def to_date(value):
    if value:
        return date.fromisoformat(value)
```
The caller cannot tell whether blank input returns `None` or raises, and type checking has nothing to work with.

**Critical-thinking prompt:** If a caller passes `None` to every function in this module, which line fails first, and is that failure part of the contract?

## Chain-of-responsibility handlers

A handler is one class per step, about 60–300 lines; it implements `_execute(self, context: PipelineContext) -> PipelineState` and returns either `self.handle_next(context)` or `PipelineState.STOP`. Base `Handler` wraps `handle()` with metrics and logging and records `_handler_end_time` in `handle_next()` for accurate per-handler duration; never override `handle()`. Start `_execute` with explicit preconditions that add an error and return STOP. Record each outcome on the way out: `context.add_decision_step("...")`, `context.add_error("...")`, `context.log.info("event_name", key=value)`. A guardrail is a handler registered with `@register_guardrail`; it restores candidates from `context.original_payload` and records `context.guardrail_rejection = {"guardrail": self.name, "reason": ...}`. Chain order is declared in one place (`main.py` for the processing chain, a list for finalization); `GUARDRAIL_REGISTRY` provides auto-discovery. When a new handler family is added, add its test file in the same commit.

**Why.** A small handler with one job and one exit path is easy to reorder, test and observe; if handlers grow branches and override `handle()`, timing and metrics vanish and chain order becomes implicit in imports.

**✅ Positive example**
```python
class SkipVerifierHandler(Handler):
    """Stop the verifier when the payload says the upstream already verified it."""

    def _execute(self, context: PipelineContext) -> PipelineState:
        """Skip verification or pass to the next handler."""
        if not context.log:
            context.add_error("No log in context")
            return PipelineState.STOP
        if not context.payload:
            context.add_error("No payload in context")
            return PipelineState.STOP
        if not context.payload.skip_verifier:
            return self.handle_next(context)
        catalog_id = context.payload.catalog_id
        context.add_decision_step("skip_verifier")
        self._emit_skip_metric(catalog_id)
        return PipelineState.STOP
```
Preconditions fail loud, the normal case delegates, and the skip is recorded before STOP.

**❌ Negative example**
```python
class SkipVerifierHandler(Handler):
    def handle(self, context):
        if context.payload and context.payload.skip_verifier:
            return PipelineState.STOP
        return self.handle_next(context)
```
Overriding `handle()` drops the base timing and logging; a missing payload falls through instead of recording an error, so the skip cannot be reconstructed from the audit record.

**Critical-thinking prompt:** If two handlers both emit `PipelineState.STOP`, which one ran first and what does the audit record say?

## Null coercion and defensive reads

Coerce explicit JSON `null` and missing keys at extraction, not with checks sprinkled through the code: `x.get("k") or []`, `x.get("k") or {}`. Normalize strings at the field: `.strip()`, empty becomes `None`. An unknown code or tag is "not supported", not an exception.

**Why.** The production failure was `'NoneType' object has no attribute 'get'` on an explicit JSON null; the payload shape is untrusted, so one extraction layer turns every optional container into an empty one and the rest of the code stays linear.

**✅ Positive example**
```python
candidates = self._extract_candidates(message.get("candidates") or [])
diagnostics = message.get("diagnostics") or {}
raw_record = diagnostics.get("raw_record") or {}
record = self._extract_record(raw_record.get("record") or {})
config = raw_record.get("config") or {}
preferred_languages = config.get("preferredVersionMappingLanguages") or []
```
Explicit null and absent keys take the same empty path; downstream code iterates safely.

**❌ Negative example**
```python
diagnostics = message.get("diagnostics")
raw_record = diagnostics.get("raw_record")
config = raw_record.get("config")
languages = config.get("preferredVersionMappingLanguages")
```
One `null` in the upstream JSON raises `AttributeError` in extraction, the message retries to the DLQ, and the stack trace names `get` instead of the missing field.

**Critical-thinking prompt:** When the upstream sends `"candidates": null`, should the caller see an error or an empty list — and which one is in the contract?

## Errors

One exception class per component, exported from its module: `InputExtractionError`, `ResponseBuildError`, `KafkaPublishError`, `FirehosePublishError`. Messages name the failed operation. Wrap with cause, never bare: `raise ResponseBuildError(f"Failed to build response: {e}") from e`. Catch only what you can handle; let unexpected errors propagate. Classify before catching: fatal re-raises so Lambda fails and SQS retries to the DLQ (Kafka publish, extraction, response build); non-fatal calls `context.add_error(...)`, logs, emits a metric and continues (Firehose audit put, S3 delete via `try: delete_object except ClientError`). Accumulate error strings on the context for the audit record. Validation failures stop through `ValidationHandler`, never a silent continue.

**Why.** An unclassified failure either loses the message silently or fails a whole batch for a non-essential audit step; the classification is the contract, and it belongs in code, not in a runbook.

**✅ Positive example**
```python
try:
    response = self._build_response(context)
except ResponseBuildError as e:
    raise ResponseBuildError(f"Failed to build response: {e}") from e
try:
    self._s3.delete_object(Bucket=bucket, Key=key)
except ClientError as e:
    context.add_error(f"S3 delete failed: {e}")
    logger.warning("s3_delete_failed", key=key, error=str(e))
```
Response build is fatal and wrapped with its cause; an audit delete is non-fatal and recorded.

**❌ Negative example**
```python
try:
    self._publish_kafka(context)
    self._delete_audit_object(context)
except Exception:
    pass
```
A Kafka failure is swallowed, SQS thinks the message succeeded, and the outbound event is lost with no error on the context and no metric.

**Critical-thinking prompt:** If this step fails, should SQS retry the message or should the pipeline continue? Which line encodes that decision?

## Config and environment

Names are module constants: `ENV_LLM_MODEL = "LLM_MODEL"`, `ENV_SECRET_NAME`, `KAFKA_BOOTSTRAP_SERVERS`, `KAFKA_OUTPUT_TOPIC`, `POWERTOOLS_METRICS_NAMESPACE`. Defaults are constants next to them (`DEFAULT_MODEL`, `KAFKA_TOPIC`), so reads are `os.environ.get(ENV_X, DEFAULT_X)`. A dedicated settings module (`config/settings.py` for the HTTP service) or a dataclass/Pydantic settings object with explicit typed fields. Anything optional can be unset and the code continues: an unset URL skips the step and keeps going. `strict_dependency_mode` turns enabled-but-unconfigured dependencies into `HTTP 503` when requested. Secrets come from AWS Secrets Manager, cached at module level; required keys (`api_base`, `api_key`) are validated with a message naming the secret. Never hardcode credentials, account, bucket or stream names in code.

**Why.** Inline config reads make a missing URL a mystery at runtime and a hardcoded name an incident in every environment; constants make the configuration surface greppable and the defaults explicit.

**✅ Positive example**
```python
ENV_LLM_MODEL = "LLM_MODEL"
DEFAULT_MODEL = "small-model"
ENV_KAFKA_TOPIC = "KAFKA_OUTPUT_TOPIC"
DEFAULT_KAFKA_TOPIC = "match-events"
model_name = os.environ.get(ENV_LLM_MODEL, DEFAULT_MODEL)
topic = os.environ.get(ENV_KAFKA_TOPIC, DEFAULT_KAFKA_TOPIC)
```
The env var name and its default live together; an operator can grep every configuration input.

**❌ Negative example**
```python
model_name = os.environ["MODEL"]
bucket = "prod-matches-123456789"
api_key = "some-key-here"
```
The key is committed, the bucket cannot be overridden in staging, and a missing env var raises `KeyError` after the function has already started processing.

**Critical-thinking prompt:** If this service is deployed to a second region tomorrow, which line has to change — the code or the environment?

## Lambda shape and module-level caches

Cold start matters: module-level singletons plus lazy init, reset per process. Caches look like `_lm: dspy.LM | None = None`, `_secrets_cache: dict | None = None`, `_program_cache: dspy.Module | None = None`; the getter checks `if _lm is not None: return _lm`. The entry point (`main.py`) builds the two chains explicitly, binds the logger, configures dspy cache as memory-only (no disk cache in Lambda), and always disposes in `finally` (`close_producer()`). Side-effect cleanup lives in `finally` blocks; per-request clients are closed. The handler receives `event: SQSEvent, context: Any`; the first record is read with `next(event.records)` and an S3 event via its data class. A Lambda returns a small dict: `{"completed": True, "trace_id": context.trace_id}`.

**Why.** A Lambda container is reused across invocations; building clients and loading programs per request dominates latency and memory, while a module-level cache lives as long as the container and must not leak between tests or outlive disposal.

**✅ Positive example**
```python
_lm: dspy.LM | None = None

def get_lm() -> dspy.LM:
    """Return the process-wide LM, building it on first use."""
    global _lm
    if _lm is None:
        _lm = dspy.LM(model=os.environ.get(ENV_LLM_MODEL, DEFAULT_MODEL))
    return _lm

def handler(event: SQSEvent, context: Any) -> dict[str, Any]:
    """Handle the first SQS record and return a small completion payload."""
    try:
        ...
    finally:
        close_producer()
    return {"completed": True, "trace_id": context.trace_id}
```
The client is built once per container and disposed even when the invocation fails.

**❌ Negative example**
```python
def handler(event, context):
    client = boto3.client("s3")
    lm = dspy.LM(model="small-model")
    program = load_program()
    return {"ok": True}
```
Every invocation pays cold construction and connection setup; the S3 client is never closed and the program loads from disk inside Lambda.

**Critical-thinking prompt:** What does this object cost per invocation at 10x traffic — and what state survives between invocations if it sits at module level?

## Dependency seams

Clients are optional constructor params and lazily created:

**✅ Positive example**
```python
def __init__(self, s3_client: Any | None = None) -> None:
    super().__init__()
    self._s3_client = s3_client
@property
def s3_client(self) -> Any:
    """Lazy-load the S3 client for connection pooling across invocations."""
    if self._s3_client is None:
        self._s3_client = boto3.client("s3")
    return self._s3_client
```
Ports live in `domain/ports.py` as `Protocol`s; adapters in `infrastructure/adapters/` implement them. Infrastructure is never imported by `domain`. Tests pass `MagicMock(spec=...)`. A factory or builder (`TransformerFactory`, `ResponseBuilder`) picks a strategy by type (`content_type`, `matchType`). Strategy classes share one interface; rules are small functions run in order that receive `(builder, payload, context)` and mutate the builder.

**Why.** An optional lazy client lets production pool connections while tests inject a fake; Protocols keep the domain independent of SDKs and make an adapter replaceable without touching business logic.

**❌ Negative example**
```python
class DecisionService:
    def __init__(self):
        self.clients = {
            "s3": boto3.client("s3"),
            "kafka": KafkaProducer(...),
            "http": requests.Session(),
        }
```
The service cannot be constructed without AWS credentials and every test hits the network; the domain imports the adapter, so changing the SDK ripples through the business code.

**Critical-thinking prompt:** Which module owns this interface — and who else has to change when a second implementation lands?

## Logging (short form)

Use structlog, a module logger `logger = structlog.get_logger(__name__)`, or a bound logger on the context: `context.log.info("event_name", key=value)`. Event names are `snake_case` describing the outcome: `handler_started`, `handler_enter`, `handler_exit`, `kafka_published`, `s3_delete_failed`, `s3_delete_skipped`, `guardrail_rejected_match`, `verifier_match_found`, `firehose_put_failed`. Success and failure each get their own record, with the ids that make them findable (`catalog_id`, `record_id`, `canonical_id`, `version=...`). `error=str(e)` and `reason="..."` are standard keys. Full rules live in `principal-software-engineer:observability`.

**Why.** One structured event per outcome turns noisy logs into a queryable record; ids and reason strings let an investigation reconstruct which record took which path without reproducing it.

**✅ Positive example**
```python
logger.info(
    "verifier_match_found",
    catalog_id=context.payload.catalog_id,
    record_id=record.record_id,
    canonical_id=record.canonical_id,
    reason="episode_family_match",
)
logger.warning("s3_delete_failed", key=key, error=str(e))
```
Every event name states the outcome; the ids make the row findable in the shared log.

**❌ Negative example**
```python
print("matching", record)
except Exception:
    print("failed")
```
No event name, no ids, no reason: the failure is an unstructured line lost among invocation output and cannot be filtered per record.

**Critical-thinking prompt:** If this event fires 10,000 times a minute, which field lets you find the one record that failed — and is it a metric dimension or a log field?

## Comments and names

Comments explain why and cite the incident or ticket:
`# In the case of TICKET-1234, we keep mapping to the original program…`
`# ponytail: sort+slice refs BEFORE the per-ref HTTP calls. Original code fetched detail for ALL refs then sliced — O(N) HTTP calls where N can be 500+ …`
Type hints and docstrings carry the "what"; do not repeat it in comments. `noqa: F401` goes on import-for-registration modules (`from verifier.pipeline.guardrails import prevent_mapping  # noqa: F401`). Do not leave a TODO unless it is tracked; prefer flagging it in the merge request (MR) / pull request (PR) and naming the follow-up.

**Why.** A comment that repeats the code ages badly, while a comment recording the incident stops the same bug coming back; the reader needs the constraint, not narration.

**✅ Positive example**
```python
# TICKET-1234: the upstream sends an explicit null for an empty match list.
# Normalize at extraction rather than checking every consumer.
candidates = message.get("candidates") or []

from verifier.pipeline.guardrails import prevent_mapping  # noqa: F401
```
The incident reference explains the seemingly redundant `or []`; the registration import is kept and marked.

**❌ Negative example**
```python
# loop over candidates
for candidate in candidates:
    # check catalog
    if candidate.catalog_id:
        ...
    # TODO: clean this up
```
The comment narrates the obvious while the actual reason for the `if` and the deferred cleanup are lost; the next refactor removes the guard.

**Critical-thinking prompt:** Six months from now, which comment still tells a reader what breaks if they delete the line beneath it?

## Value objects/helpers/reason strings

Frozen dataclasses (`@dataclass(frozen=True)` `MatchApiResult`, `CreationParams`) hold internal value objects; Pydantic sits only at the input boundary. Rehydrate raw dicts with `Candidate.model_validate(c)`; change a Pydantic model with `model_copy(update=...)`. Give each handler one exit helper that carries a `reason` string — `self._continue(context, "create_decision_description_language_ambiguous", record_id=context.payload.record_id, catalog_id=catalog_id)` — and a `_log_outcome(outcome, reason, ...)` that emits one structlog event; route the handler's decision through `context.add_decision_step("handler:X")`. Default a dependency with `or`: `self._client = client or DefaultClient()`; tests inject `MagicMock(spec=Client)`. Keep the shared application function (`evaluate_decision_payload`) called by both the FastAPI route and the SQS Lambda consumer (`batchItemFailures`). Put command enums on both sides of the wire: `WorkflowCommand` (`TRANSLATE`, `PROOFREAD`, `TRANSLATE_COMPLETE`, `PROOFREAD_COMPLETE`) in Java and Python; dispatch through a dict and raise `ValueError(f"Invalid command: {command}. Valid commands are: ...")`; `to_completion()` maps a command to its completion command. Use the sentinel `-1` for a numeric field that is "not present" (`season_number != -1 and episode_number != -1`; episode duration `-1`, "Set to -1 to prevent the LLM from using it in reasoning"). Return `("", None)` or `None` when a fallback is wrong; no fallback to `parent_descriptions`. A default is never guessed: "The title language comes only from `titleLanguage`; it is never inferred from the description language." Bound every retry and every I/O: `max_attempts` default 3, retry only 503 with backoff 0.5s and 1.0s, injectable `sleep` for tests; chunk large calls (`rank_chunk_size = 1024`, `maxRecordsPerFile 50`, `range(0, n, chunk)`). Load a pattern matcher at cold start into a module-level cache (`_pattern_matcher`, `_load_attempted`); on failure return `None` plus `logger.exception` and `handle_next`, with the comment that requests fall through to the LLM with zero impact. Time each step in `_run_timed_step` with `step_result.duration_ms = round((perf_counter() - start) * 1000, 2)` and a structured log, not `print()`. Delete dead code in the same commit; label a workaround `# ponytail: <provider issue #> — replace when <condition>`. For DSPy programs use `module.save()` / `module.load()` (JSON state); `dspy.load()` expects the pickle directory.

**Why.** Value objects make invariants local and immutable, one exit helper makes the reason string consistent, and explicit sentinels and bounds keep "absent" distinct from "zero" and keep one slow dependency from becoming an unbounded loop.

**✅ Positive example**
```python
def _execute(self, context: PipelineContext) -> PipelineState:
    """Route to the original program when the description language is ambiguous."""
    if not context.log:
        context.add_error("No log in context")
        return PipelineState.STOP
    return self._continue(
        context,
        "create_decision_description_language_ambiguous",
        record_id=context.payload.record_id,
        catalog_id=context.payload.catalog_id,
    )
```
One exit helper records the reason, the decision step and one log event; the reason string is the audit key.

**❌ Negative example**
```python
if ambiguous:
    return PipelineState.STOP
return self.handle_next(context)
```
The decision stops with no reason on the context and no log event; the audit record cannot tell ambiguous input from a normal stop.

**Critical-thinking prompt:** What does "not present" look like for this numeric field — and can a real zero be confused with it?

## Before you commit — checklist

- [ ] Types are `list[...]`, `dict[...]`, `X | None`; no `Optional`.
- [ ] Every field has `Field(..., description=...)`; model has `model_config = {"populate_by_name": True, "extra": "ignore"}`.
- [ ] Every function has a Google-style docstring with Args/Returns/Raises.
- [ ] New handler overrides `_execute`; returns `handle_next(context)` or STOP; starts with context preconditions.
- [ ] Every external null or missing value is coerced (`or []`, `or {}`).
- [ ] Errors are typed, wrapped `from e`, and classified fatal vs non-fatal.
- [ ] No literal config values; env var constant plus default.
- [ ] Module-level cache for anything expensive on Lambda; lazy init.
- [ ] Imports sorted, module `__all__` updated, `pipeline/__init__.py` exports.
- [ ] `uv run ruff check .`, `uv run ruff format --check .`, `uv run mypy .`, `uv run pytest` all pass.

**✅ Positive example** — run the full check set before every commit:
```bash
uv run ruff check . && uv run ruff format --check . && uv run mypy . && uv run pytest
```

**❌ Negative example** — commit after running only the one test file that changed:
```bash
git add -A && git commit -m "fix"
```
The shortcut passes locally while mypy and the rest of the suite are still red; the pipeline fails later and the change is blamed on the pipeline.

**Critical-thinking prompt:** Which item on this checklist would have caught the last production failure in this service — and is it automated yet?

## How to adapt this to another stack

- **Go:** structs with pointer fields for optional values, `json` tags in camelCase, validation at unmarshal, errors wrapped with `%w`, config constants from `os.LookupEnv`, package-level clients behind `sync.Once`.
- **Java/Kotlin:** records or DTOs with Jackson `@JsonProperty`, `Optional` only at the boundary, typed exceptions, sealed command types, configuration properties instead of literals, lazy beans.
- **TypeScript:** parse `unknown` at the boundary with a schema (zod or similar), use `T | null` in the domain, class handlers with an `execute()`, inject clients through the constructor and cache per process.
- **Any queue or cloud:** keep the fatal vs non-fatal split and the DLQ retry decision explicit; do not let an audit write fail the main path.
- **Invariant that survives the language change:** validate once at the boundary, coerce missing values explicitly, make each decision and error named and observable, keep handlers small and ordered, and cache expensive per-process resources lazily.

**Critical-thinking prompt:** Which of these rules is language-specific — and which one would still be true in a stack you have never used?

## Pushback

A principal engineer rejects these in review, with a concrete alternative:

- `Optional[X]` — use `X | None`; the null contract belongs in the annotation.
- Mutable defaults (`=[]`, `={}`) — use `default_factory`; shared state between calls is a bug.
- `except Exception: pass` or a bare `except` — catch what you can handle and classify the rest as fatal or non-fatal.
- A new SDK, HTTP or LLM client built per request on Lambda — cache it at module level behind a lazy getter.
- Hardcoded config, account, bucket or stream names — env var constant plus default, secret from the secret store.
- Mutating the input payload to "fix" it — validate into a model, keep `original_payload` and use `model_copy(update=...)`.
- Unbounded retries or `sleep` calls that tests cannot replace — cap attempts, retry only the retryable status, inject `sleep`.
- `dict` threaded through functions where a model belongs — parse into a named model at the boundary.
- Overriding `handle()` to add logic — override `_execute`; the base class owns metrics and logging.
- `print()` or unstructured lines — emit a structlog event with ids and a reason.
- Guessing a default the upstream did not send — reject or mark "not supported"; do not infer it.
- A workaround with no ticket — label it with the provider issue and the condition that removes it.
- A per-handler metrics instance or dimension mutation — use the shared singleton and the single-metric helper.
- Opening or loosening a test to make a suite green — fix the code, or skip with a named reason.

**Critical-thinking prompt:** Which of these is the reviewer's preference, and which one is a production incident waiting for a trigger?

## Related skills

| Skill | Load it when |
| --- | --- |
| `principal-software-engineer:observability` | metrics, structured logs, dashboards, alarms or audit records |
| `principal-software-engineer:testing` | test shape, fixtures, golden sets, coverage and mocks |
| `principal-software-engineer:code-review` | reviewing a diff or a merge request (MR) / pull request (PR) |
| `principal-software-engineer:system-design` | designing a pipeline, service or component |
| `principal-software-engineer:infrastructure` | Lambda, queues, Terraform, IAM or deployment shape |
| `principal-software-engineer:delivery` | CI/CD, rollout and rollback |
| `principal-software-engineer:domain-glossary` | shared vocabulary and naming |
| `principal-software-engineer:llm-verification` | LLM prompts, verifier evaluation and guardrails |
| `principal-software-engineer:playbook` | the overall decision playbook |
