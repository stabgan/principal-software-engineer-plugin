---
name: observability
description: Use when adding, reviewing or debugging metrics, structured logs, dashboards, alarms or audit records in a Python/AWS service — especially AWS Lambda Powertools EMF metrics through a central singleton, low-cardinality dimensions (catalog_id, Handler, model, status), trace_id as metadata rather than a dimension, handler metrics from a base class, structlog snake_case event names, no metrics in tight loops, CloudWatch dashboards and alarms, and Firehose audit records kept out of product events. Load for any logging, metrics, tracing or observability change.
---

# Observability the way a principal engineer builds it

Observability is a product surface for the on-call engineer: one metric vocabulary, one logger, one trace context, and an audit trail that answers what occurred at 3am without SSH. Every signal has a shape and an owner, and the number of time series stays bounded by design.

**Why it matters.** When each handler invents its own metric name or logger, dashboards disagree, alarms miss the failing path, and the first minutes of an incident go to finding out which series is real. High-cardinality dimensions make CloudWatch cost grow per request and queries slow until the dashboard is useless. Audit data in product events leaks fields downstream consumers never asked for. None of this fails a unit test; it fails when traffic arrives.

## Metrics (AWS Lambda Powertools EMF)

A metric is a contract between the code that emits it and the dashboard or alarm that consumes it: name, unit, dimensions and owner. Keep that contract in one place, and keep the dimension set small enough that a human can explain every series.

**Why it matters.** Ad hoc metrics are indistinguishable from noise: two names for one concept, dimensions that multiply the series count, or a value in seconds where the dashboard expects milliseconds. The alarm then fires late, never, or on everything at once.

**One singleton per process.** `Metrics()` lives in `observability/metrics.py`; every handler imports that instance. Only the entry point carries `@metrics.log_metrics`, so EMF flushes once at the end of the invocation. A handler that constructs its own `Metrics()` has separate state and separate flushes. Why: the invocation that starts one instance and flushes another loses the metrics between them, and the bug appears only when two paths share a process.

**✅ Positive example**

```python
# observability/metrics.py
from aws_lambda_powertools import Metrics
metrics = Metrics()

# handlers/match.py
from observability.metrics import metrics

# main.py
@metrics.log_metrics
def handler(event, context): ...
```

**❌ Negative example**

```python
# handlers/match.py
from aws_lambda_powertools import Metrics
local_metrics = Metrics()  # second instance: dimensions and flush state diverge
```

> **Ask yourself:** if this handler is invoked twice in one process, which `Metrics` instance flushes its buffer — and what happens to the other one?

**Two helpers, no dimension state pollution.** Handlers import `MetricUnit`, `add_single_metric` and `metrics` from the observability module, never from Powertools directly. `add_single_metric` wraps `single_metric(...)`, so dimensions are scoped to one emission. Calling `metrics.add_dimension(...)` before `metrics.add_metric(...)` mutates shared state; the next metric inherits values it never declared. Why: dimension pollution is silent — the metric is emitted, the dashboard shows a series, and the value is attached to the wrong `catalog_id` or `Handler`.

**✅ Positive example**

```python
from observability.metrics import MetricUnit, add_single_metric, metrics

add_single_metric(
    name="VerifierMatchPosition", unit=MetricUnit.Count, value=1,
    dimensions={"catalog_id": catalog_id, "position": str(position)},
)
```

**❌ Negative example**

```python
metrics.add_dimension(name="catalog_id", value=catalog_id)
metrics.add_metric(name="MatchPosition", unit=MetricUnit.Count, value=1)
metrics.add_metric(name="CandidateConfidence", unit=MetricUnit.NoUnit, value=0.8)
# CandidateConfidence inherits catalog_id and the dimensions of the first metric.
```

> **Ask yourself:** if I reorder these two calls, does the series change? A helper that scopes dimensions should make the answer no.

**Low-cardinality dimensions only.** Dimensions are values that repeat across requests: `catalog_id`, `Handler`, `model`, `status`, `guardrail` and similar fixed vocabularies. Never use `trace_id`, `request_id`, timestamps, user ids or content hashes as dimensions. Put correlation in metadata: `metrics.add_metadata(key="trace_id", value=ctx.trace_id)`. Why: each unique dimension combination creates a separate CloudWatch metric stream; a per-request value creates one series per request, blowing up cost and query time.

**✅ Positive example**

```python
add_single_metric(
    name="HandlerErrors", unit=MetricUnit.Count, value=1,
    dimensions={"Handler": self.name, "status": "error"},
)
metrics.add_metadata(key="trace_id", value=ctx.trace_id)
```

**❌ Negative example**

```python
add_single_metric(
    name="HandlerErrors", unit=MetricUnit.Count, value=1,
    dimensions={"Handler": self.name, "trace_id": ctx.trace_id},
)
# One CloudWatch metric stream per request: cost and query latency grow without bound.
```

> **Ask yourself:** how many distinct series does this dimension set create over one day of traffic? If the answer is “one per request”, it is metadata, not a dimension.

**One naming table and one unit per metric.**

| Pattern | Example | Unit |
| --- | --- | --- |
| `{Action}{Subject}` | `VerifierMatchPosition` | Count |
| `{Subject}{Measurement}` | `CandidateConfidence` | NoUnit (0.0–1.0) |
| `{Stage}Duration` | `HandlerDuration` | Milliseconds |
| `{Subject}Failures` | `SchemaFailures` | Count |
| `LLM{Metric}` | `LLMCalls`, `LLMTokensIn` | Count |

Use one name per concept and state the unit. Add `Handler` to any handler-emitted pipeline metric (`HandlerErrors`, `ValidationError`) so the emitting handler is identifiable. Why: two names for one concept split the data, and a unit mismatch makes an alarm threshold meaningless; the reader should not open the emitter to learn whether a duration is milliseconds or seconds.

Example: `add_single_metric(name="HandlerDuration", unit=MetricUnit.Milliseconds, value=elapsed_ms, dimensions={"Handler": self.name})`. A lowercase name or a seconds value gives the alarm no data.

> **Ask yourself:** who owns this name, and where will the next handler look before inventing a second one?

**Handler metrics belong to the base class.** `HandlerInvocations`, `HandlerDuration` and `HandlerErrors` are emitted by the base class: `handle_next()` timestamps the end of this handler, so `HandlerDuration` is this handler's own time; an exception is recorded and re-raised. A handler overrides `_execute()` and does not duplicate those metrics. Every step gets a duration so new steps inherit timing; `PipelineContext.elapsed_ms()` gives the total. Why: duplicating the emitter doubles the count or adds a second series, while bypassing the base class leaves a new handler invisible.

**✅ Positive example**

```python
class BaseHandler:
    def __call__(self, event, context):
        add_single_metric(name="HandlerInvocations", unit=MetricUnit.Count,
                          value=1, dimensions={"Handler": self.name})
        try:
            return self._execute(event, context)
        except Exception:
            add_single_metric(name="HandlerErrors", unit=MetricUnit.Count,
                              value=1, dimensions={"Handler": self.name, "status": "error"})
            raise  # the caller still sees the failure

# A new handler overrides only _execute(); timing and errors come for free.
```

**❌ Negative example**

```python
class MatchHandler(BaseHandler):
    def _execute(self, event, context):
        ...
        add_single_metric(name="HandlerErrors", unit=MetricUnit.Count,
                          value=1, dimensions={"Handler": self.name})
        # Duplicate: the base class already emitted HandlerErrors on this exception.
```

> **Ask yourself:** when a new handler subclasses the base class, what does it get for free — and what must it never re-emit?

**Aggregate loops; count non-default outcomes.** No metrics in tight loops: count the work and emit once. Emit a metric on each non-default outcome so an alarm can count it: `GuardrailRejection` (dimensions `catalog_id`, `guardrail`), `VerifierSkipped`, `FirehosePutFailures`, `S3DeleteFailures`, `VerifierMatchPosition` with `match_position` = first/second/none, `CandidateConfidence`, `EpisodeFamilyMatchConfirmed`/`EpisodeFamilyMatchDemoted`, `SimplePatternMatch`, and the upstream pass-match outcome. Why: per-item emission multiplies the write path and buries a real error among routine samples; a log alone tells one investigator what occurred, while only a metric lets an alarm page or a dashboard count it.

**✅ Positive example**

```python
add_single_metric(name="CandidatesProcessed", unit=MetricUnit.Count,
                  value=len(candidates), dimensions={"catalog_id": catalog_id})

logger.info("verifier_no_match", catalog_id=catalog_id)
add_single_metric(name="VerifierMatchPosition", unit=MetricUnit.Count,
                  value=1, dimensions={"catalog_id": catalog_id, "position": "none"})
```

**❌ Negative example**

```python
for candidate in candidates:
    add_single_metric(name="CandidateScored", unit=MetricUnit.Count,
                      value=1, dimensions={"catalog_id": catalog_id})
# Hundreds of EMF entries per request, one series, no extra information.
```

> **Ask yourself:** is this outcome a metric, a log, or both — and which one would page someone? If only a log records it, how does the alarm know?

**New metric, new utility function.** A new metric gets a function in `observability/metrics.py` that fixes its name, unit and dimensions; dimension values that form a vocabulary become module constants. Why: the utility is where a reviewer sees the cardinality and unit, and where the next engineer finds the existing metric instead of inventing a near-duplicate.

**✅ Positive example**

```python
# observability/metrics.py
def emit_record_field_metrics(record: RecordData, catalog_id: str) -> None:
    for field, value in record.model_dump().items():
        add_single_metric(name="RecordFieldPresent", unit=MetricUnit.Count,
                          value=int(value is not None),
                          dimensions={"catalog_id": catalog_id, "field": field})
        add_single_metric(name="RecordFieldLength", unit=MetricUnit.Count,
                          value=len(str(value)) if value is not None else 0,
                          dimensions={"catalog_id": catalog_id, "field": field})
```

**❌ Negative example**

```python
# handlers/match.py — inline names and dimensions, no owner
add_single_metric(name="field_len", unit=MetricUnit.Count,
                  value=len(str(record.title)), dimensions={"catalog_id": catalog_id})
# The next handler spells it "FieldLength"; the dashboard queries neither spelling.
```

**Model upgrades use the model name.** Keep `model` as a dimension and compare usage and latency per model before and after with `LLMCalls`, `LLMTokensIn` and `LLMTokensOut`. A hard-coded value hides which model production called; the dimension makes “latency went up after the upgrade” a before-and-after plot.

> **Ask yourself:** what would disprove the claim that the model upgrade is neutral — which `catalog_id` and which percentile?

**Test metrics against the emitter.** An autouse fixture resets the singleton between tests with `metrics.clear_metrics()`, `cold_start.is_cold_start = True` and `metrics.clear_default_dimensions()`; use the `single_metric` patch and assert on `name`, `unit`, `value` and dimensions, or capture EMF lines and parse them. Without the reset, a test that passes alone fails in the suite because an earlier test emitted first. Why: shared metric state makes tests order-dependent.

> **Ask yourself:** if I run this test twice in one process, does it still pass? If not, what state is leaking?

## LLM metrics and service lifecycle

LLM work follows the same rules as any handler, with two extra traps: usage belongs to one call, not the shared history, and the service owns resources that outlive an invocation. Why: a token count from the wrong place is a plausible number that is not this call's usage; a producer left open, or a namespace set after the first import, yields a metric that appears under the wrong name or does not flush.

**Read usage for this call, not the shared history.** The callback is a DSPy `BaseCallback` with `on_lm_start`/`on_lm_end`; it records `LLMCalls`, `LLMInputTokens`, `LLMOutputTokens`, `LLMLatency` and `LLMCostEstimateUSD` with `catalog_id` and `model` dimensions and `trace_id` as metadata. Read usage from `instance.history[history_index].get("usage", {})`; shared history accumulates, so `outputs["usage"]` is wrong. Unknown model pricing returns a `-1` sentinel; `MODEL_PRICING` is a module constant. Why: `outputs["usage"]` is a wrong number on a chart, not an exception.

**✅ Positive example**

```python
usage = instance.history[history_index].get("usage", {})
add_single_metric(name="LLMInputTokens", unit=MetricUnit.Count,
                  value=usage.get("input_tokens", 0),
                  dimensions={"catalog_id": catalog_id, "model": model_name})
```

**❌ Negative example**

```python
usage = outputs["usage"]  # shared history: not this call's usage
# Plausible and wrong; costs are undercounted for every call after the first.
```

**Caching instrumentation finalizes in `finally`.** `LLMMetricsCallback(catalog_id, log)` has `finalize_metrics()` and it runs in a `finally` block so metrics emit even if an error occurred. Why: the failed call is the one you most want to count; finalizing only on success removes errors and slow requests from the metrics.

**✅ Positive example**

```python
callback = LLMMetricsCallback(catalog_id=catalog_id, log=ctx.log)
try:
    run_program(...)
finally:
    callback.finalize_metrics()  # runs on success and on exception
```

**❌ Negative example**

```python
run_program(...)
callback.finalize_metrics()  # skipped on exception: the failed call disappears
```

**Set the namespace before the first import.** The Powertools namespace is per environment: `POWERTOOLS_METRICS_NAMESPACE = verifier-${env}`. Set it before the application import with `os.environ.setdefault(...)` in tests; a fixture runs too late. Example: `os.environ.setdefault("POWERTOOLS_METRICS_NAMESPACE", f"verifier-{env}")` before importing the metrics module; doing it after `Metrics()` is constructed leaves the client on the default namespace. Why: `Metrics()` reads the namespace when constructed; setting the variable afterwards changes the variable, not the client.

**Close what outlives the invocation.** Register `atexit.register(close_producer)` and also close explicitly in a `finally` block; reset the producer in tests with `reset_producer()`, and read `client_id` from the environment. Why: Lambda reuses the process, so a connection left open from the last invocation is the one the next invocation inherits.

**✅ Positive example**

```python
atexit.register(close_producer)
try:
    publish(...)
finally:
    close_producer()  # clean connection for the next invocation
```

**❌ Negative example**

```python
publish(...)  # no close: the next invocation inherits a connection the runtime may have dropped
```

> **Ask yourself:** if the program raises on the first call, which metrics are lost? At what line is `Metrics()` constructed, and is the environment set before it?

## Structured logs (structlog)

A log record is an event, not a sentence: one record per event, snake_case event name, stable identifier keys. `configure_logging()` runs in `logging_config.py` at module import; the request logger is `ctx.log = logger.bind(trace_id=ctx.trace_id)`, set at the entry. Why: free-text logs cannot be reliably searched, counted or linked to a trace; at 3am the reader has the message and nothing else.

**✅ Positive example**

```python
ctx.log = logger.bind(trace_id=ctx.trace_id, catalog_id=catalog_id)
ctx.log.info("handler_started", record_id=record_id)
...
ctx.log.info("pipeline_completed", catalog_id=catalog_id, result="ok",
             duration_ms=duration_ms, handler_name=self.name)
```

**❌ Negative example**

```python
logger.info("Handler started for " + str(catalog_id))  # prose, mixed case, no event name
logger.error("failed", error=str(exc))  # no reason, no request identifier, no trace
```

**Event name in `snake_case`, identifiers in keys.** Use names such as `handler_started`, `handler_enter`, `handler_exit`, `pipeline_completed`, `handler_name`, `verifier_prediction_complete`, `verifier_prediction_failed`, `verifier_match_found`, `verifier_no_match`, `verifier_missing_top_candidate`, `kafka_published`, `firehose_put_failed`, `firehose_put_succeeded`, `firehose_put_skipped`, `s3_delete_succeeded`, `s3_delete_failed`, `s3_delete_skipped`, `guardrail_rejected_match`, `guardrail_unsupported_language`, `skip_verifier_stop`, `secrets_loaded`, `lm_initialized`, `dspy_program_loaded`. Keys are sortable identifiers: `catalog_id`, `record_id`, `canonical_id`, `candidate_idx`, `candidate_type`, `match_type`, `handler`, `result`, `duration_ms` (ms), `error` (str(e)), `reason`, `error_code`. Why: one event name per event makes counting possible, and stable keys link the record to a metric dimension and a trace.

> **Ask yourself:** which alarm or query depends on this event name, and who updates both when it changes?

**Log identifiers at start, result at exit.** It must let someone tell what occurred at 3am without SSH, paired with metrics and audit records. Use the bound logger; do not log arrived payloads (PII); do not log `str(e)` without a typed error or `reason`. Why: a bound logger carries the trace and identifiers; a payload or untyped exception string can leak user data and still leave no category to search.

**✅ Positive example**

```python
ctx.log = logger.bind(trace_id=ctx.trace_id)
try:
    result = self._execute(event, context)
except Exception as exc:
    ctx.log.error("verifier_prediction_failed", catalog_id=catalog_id,
                  reason=type(exc).__name__, error=str(exc))
    raise
ctx.log.info("verifier_match_found", catalog_id=catalog_id,
             match_type=match_type, duration_ms=duration_ms)
```

**❌ Negative example**

```python
logger.info("verifier_match_found", record_id=record_id)
# Shared logger without the bound trace_id: the record cannot be linked to the request.
```

**Never assert on log output in tests.**

**✅ Positive example**

```python
def test_match_returns_exact():
    result = run_match(...)
    assert result.match_type == "exact"  # behaviour, not log text
```

**❌ Negative example**

```python
assert "verifier_match_found" in caplog.text
# Event name or a field can change while behaviour stays the same; a real regression passes.
```

> **Ask yourself:** if this log line were deleted, what alarm or investigation would break? If the error text changes but the failure type does not, which test should still pass?

## Dashboards, alarms and audit

A dashboard answers a known question for a human; an alarm starts an investigation. Compute the metric first, learn the workload's normal shape, then add alarms. The audit trail is a separate consumer with a separate failure policy: full decision context, never a product event. Why: an alarm without a baseline pages on noise, a dashboard of every metric hits the limit, audit data in the product stream leaks inputs, and a fatal audit sink turns a logging outage into a product outage.

**Dashboards stay updated with the metrics they show.** Keep sections, a `catalog_id` dashboard variable, labels for `consumer_type`, histogram panels for latency, one row per stage and a DLQ row, and a service dashboard per environment. The CloudWatch dashboard is Terraform with its own Terragrunt component (`cloudwatch-dashboard`). Add the new metric to the README table in the same change. Why: an emitted metric absent from the dashboard and README exists only for whoever remembers its name, while a stale panel says nothing is wrong when the new path fails.

**✅ Positive example**

```hcl
resource "aws_cloudwatch_dashboard" "verifier" {
  dashboard_name = "verifier-${var.env}"
  dashboard_body = jsonencode({ widgets = [{
    type = "metric", width = 12, height = 6,
    properties = {
      metrics = [["Verifier", "HandlerErrors", "Handler", "match"]]
      period = 60, stat = "Sum", view = "timeSeries"
    }
  }] })
}
```

**❌ Negative example**

```python
add_single_metric(name="GuardrailRejection", unit=MetricUnit.Count, value=1,
                  dimensions={"catalog_id": catalog_id, "guardrail": guardrail})
# No dashboard panel and no README row: nobody notices until a user does.
```

**Alarms have an owner and a curated metric set.** Alarm on workload failures and latency, not every metric. Curate the dashboard so cost and the CloudWatch metric limit stay under control: “I tend to write CloudWatch alarms once the app is more fleshed out — can we defer that to a separate MR?” Example: a `HandlerErrors` alarm with `threshold = 5`, `period = 300`, `evaluation_periods = 2` and `treat_missing_data = "notBreaching"`; a generator that adds a panel for every metric from `list_all_metrics()` hits “Fix Maximum number of allowed metrics exceeded” and stops syncing. Why: an alarm nobody owns and no one can act on gets muted; an uncurated dashboard takes the useful panels down with it.

**Audit records are separate from product events.** The audit sink receives the full decision context: input, candidate decisions, `decision_path`, errors and `guardrail_rejection`, plus `raw_record`, `candidates[:2]`, `program_metadata`, `match_score`, `version` and `cross_encoder_candidates[:2]`. It is included in the audit only; it is never sent to Kafka. Verification results are written to the audit sink before the product event is published; when README and code disagree on whether an audit failure is fatal, follow the code — Firehose failures are non-fatal (log + metric + continue), with a dedupe/ordering path for audit records. Why: product events have consumers and retention rules; audit records carry raw inputs and reasons. Mixing them leaks data or starves an audit investigation of context.

**✅ Positive example**

```python
audit_record = {
    "catalog_id": catalog_id, "raw_record": raw_record, "candidates": candidates[:2],
    "candidate_decisions": candidate_decisions, "decision_path": decision_path,
    "guardrail_rejection": guardrail_rejection, "program_metadata": program_metadata,
    "match_score": match_score, "version": version,
}
put_to_firehose(audit_record)  # full context stays in audit storage

publish_to_kafka({"catalog_id": catalog_id, "record_id": record_id, "decision": decision})
# Product event has no raw input, candidates or guardrail fields.
```

**❌ Negative example**

```python
publish_to_kafka(audit_record)  # raw record, candidates and guardrail fields reach every consumer
```

**✅ Positive example**

```python
try:
    put_to_firehose(audit_record)
except Exception as exc:
    log.error("firehose_put_failed", error=str(exc), reason=type(exc).__name__)
    add_single_metric(name="FirehosePutFailures", unit=MetricUnit.Count, value=1,
                      dimensions={"catalog_id": catalog_id})
    # Audit is best-effort: log + metric, then continue to the product path.
```

**❌ Negative example**

```python
put_to_firehose(audit_record)  # raises: Kafka publish never runs and the response fails
# A logging outage has become a product outage.
```

**Watch input drift with field-level metrics.** Emit presence and length per `RecordData` field on LLM inputs with `emit_record_field_metrics(record=record, catalog_id=catalog_id)`. Why: a model change often starts as a distribution change in one field, visible before a quality complaint; one aggregate `InputLength` averages a missing title away with a long description.

> **Ask yourself:** if the audit sink is down, should the product decision fail — and if not, which metric makes the gap visible? If one input field starts arriving empty next week, which series changes? If an alarm has no named owner, who mutes it first?

## How to adapt this to another stack

The technologies change; the invariants do not.

- Keep one meter/registry singleton per process and one thin module that owns names, units and dimensions.
- Put request, trace and user ids in trace context, exemplars or log metadata; never in metric labels. Bound every label value to a known vocabulary.
- Measure durations with histograms in an explicit unit; emit a count once per outcome, never once per loop item.
- Instrument the framework or base class once so new handlers inherit invocation, duration and error metrics.
- Emit one structured event per outcome with stable keys and a reason; never assert on log text in tests.
- Keep the audit sink separate from product streams with its own failure policy; make audit failure visible and non-fatal where the product path allows.
- Close connections and producers in a `finally` block and on process exit; set resource attributes and namespaces before constructing the client.
- Reset metrics between tests and assert on observations; a test that passes alone and fails in suite is leaking state.

## Pushback

- `trace_id`, request id, user id or a content hash as a metric dimension.
- A handler constructing its own `Metrics()` or importing Powertools directly.
- `metrics.add_dimension(...)` followed by `metrics.add_metric(...)` in a handler.
- Metrics inside loops or one emission per candidate.
- A new metric without a utility function, a README row and a dashboard or alarm owner.
- Duplicate handler metrics in a subclass of the base class.
- A namespace set after the first application import.
- An LLM callback that finalizes only on success, or usage from `outputs["usage"]`.
- A log assertion in a test where a behaviour assertion belongs.
- A dashboard that mirrors every metric and fails its sync limit.
- An alarm with no owner, no runbook and a threshold invented before the baseline.
- Audit-only fields in the Kafka or product event.
- A Firehose failure that turns a successful product decision into an error.
- “We will add observability later” — the failing path is the one that needed it first.

## Checklist

- [ ] Metric emitted via `add_single_metric`; dimensions from the standard set only.
- [ ] `trace_id` is metadata, not a dimension.
- [ ] Handler metric includes the `Handler` dimension; name and unit follow the table.
- [ ] No metric in a loop — aggregate and emit once.
- [ ] New metric has a name, unit and dimensions function in `observability/metrics.py`.
- [ ] A non-default outcome emits a metric, not only a log line.
- [ ] Base-class handler metrics are not duplicated in the handler.
- [ ] Event logged as `snake_case` with identifiers; errors carry `reason` and `error`.
- [ ] Bound logger carries `trace_id`; no payload or PII is logged.
- [ ] New metric appears in the README table and dashboard; alarm has an owner.
- [ ] Audit record includes the decision path and guardrail rejection; product event excludes audit-only fields.
- [ ] Audit failure is logged and counted, and does not fail the product path.
- [ ] Namespace is set before the first application import.
- [ ] LLM callback finalizes in a `finally`; usage comes from the per-call history entry.
- [ ] Resources are closed in `finally` and via `atexit`.
- [ ] Tests reset the metric singleton and assert on captured metrics, not log text.

## Related skills

| Need | Skill |
| --- | --- |
| How this team plans work and makes trade-offs | `principal-software-engineer:playbook` |
| Where metrics and logs belong in the code | `principal-software-engineer:coding` |
| Service boundaries, queues and failure modes | `principal-software-engineer:system-design` |
| What to assert, and how to test failure paths | `principal-software-engineer:testing` |
| Review rules for observability changes | `principal-software-engineer:code-review` |
| Dashboards, alarms and cloud resources as code | `principal-software-engineer:infrastructure` |
| LLM output checks and evaluation records | `principal-software-engineer:llm-verification` |
| Rollout, rollback and production readiness | `principal-software-engineer:delivery` |
| Metric names, status values and domain terms | `principal-software-engineer:domain-glossary` |
