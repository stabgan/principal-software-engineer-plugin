---
name: system-design
description: Use when designing, reviewing or reshaping a service, pipeline or API in the principal-engineer style.
---

# Design systems the way a principal engineer designs them

## The principle

A system is three things held apart on purpose: a thin request boundary, an inward-only dependency graph, and one small set of long-lived chains that every path must pass through. The decision belongs to one owning service; everything else carries the decision through and reports what it saw.

**Why it matters.** When those three blur, you get business logic in route handlers, a decision set in two repos, retries that duplicate side effects, and a failure that leaves the caller and the operator guessing. Most incidents are a boundary that leaked, a dependency that pointed the wrong way, or a guardrail that ran before the last writer. Naming the shape up front makes the first review comment a question about the design instead of a bug about the diff.

## Goals to write down in ARCHITECTURE.md

Write these five down before the first class. They are the contract every later review checks against.

1. Keep the request boundary strict and explicit.
2. Keep orchestration traceable.
3. Keep business logic out of route handlers.
4. Make dependency behavior visible and replaceable.
5. Keep the repository easy for both humans and agents to extend safely.

Also in `ARCHITECTURE.md`: a mermaid diagram of the shape, a module boundary table, a dependency-direction list, and the request lifecycle from edge to output.

✅ Positive example:
```mermaid
flowchart LR
  api --> schemas
  api --> config
  api --> domain
  config --> domain
  infrastructure --> domain
```
A table names each module's owner and what it may import; a new engineer finds the place for a handler in one read.

❌ Negative example: no `ARCHITECTURE.md`; the first class is an ORM model that imports the HTTP client, and the domain rules live in the route. The shape is discovered in review, one file at a time.
**Ask yourself:** if a new engineer adds a step tomorrow, which document tells them where it goes — and what do they get wrong if it does not exist?

## Layers and dependency direction

Layers carry names, and dependencies point inward: `api → schemas`, `api → config`, `api → domain`, `config → domain`, `infrastructure → domain`. `domain` never imports `api` or `infrastructure`: use a `Protocol` port in `domain/ports.py` and an adapter in `infrastructure/adapters/`.

```
api/           routing, response models, exception handlers, dependency wiring
schemas/       request/response contracts, validated at the edge (extra allowed)
config/        environment-derived settings, wiring — no domain rules
domain/        orchestration, shared state, step contracts, decision rules —
               the ONLY layer that decides CREATE / NO_CREATE
infrastructure/ logging, service adapters, implements domain ports —
               never reach upward into routes
```
- The API and the SQS Lambda consumer parse into the *same* schema contract: validation errors → `HTTP 400` for the API; the SQS record fails and retries/DLQs.
- The orchestrator creates a fresh shared-state object per request and returns at the first terminal decision.
- The SQS consumer serializes only the final `DecisionResponse` — one JSONL record per message to Firehose.

**Why.** A layer that imports upward couples the decision to a transport; you can no longer test the rule without the network, and a route change reaches into the rule. Ports keep the dependency visible and replaceable.

✅ Positive example:
```python
# domain/ports.py
class MatchSource(Protocol):
    def lookup(self, canonical_id: str) -> "MatchRecord | None": ...

# domain/decision.py imports only the port, never the adapter
class CreateDecision:
    def __init__(self, source: MatchSource) -> None: ...
```
The decision test uses a fake `MatchSource` and runs with no network.

❌ Negative example:
```python
from infrastructure.adapters.http import MatchHttpClient  # points the wrong way
from api.routes import router                            # domain knows the route
```
Now the rule cannot run without HTTP, and a route change forces a domain change; the dependency direction is unknowable in review.

**Ask yourself:** if the transport changes from HTTP to a queue tomorrow, which layers change? If the answer is more than the adapter and the wiring, the dependency points the wrong way.

## Shared state buckets

Design the state as named buckets, not one dict: `request` (immutable), `normalizedFacts`, `serviceResults`, `bitmap`, `stepResults` (append-only trace), `evidence` (human-readable), `finalDecision`, `createParams`, `programCreatePayload`, `sourceSignals`, `targetSignals`.

Every step records: `outcome`, `duration` in ms, `reasons`, a state-update summary, and an optional terminal decision. Time the step in the base class so a new step inherits timing without new code ("All new steps will inherit this and no new code is needed").

**Why.** One dict lets every handler write any key, and the trace of why a decision was made disappears. Named buckets make the update contract reviewable.

✅ Positive example:
```python
state.request = RequestFacts(record_id=123456789, payload=raw)  # immutable
state.append_step(StepRecord(outcome="matched", duration_ms=14, reasons=["rule:a"]))
state.finalDecision = "CREATE"  # only the domain may set this
```
A reviewer reads which bucket changed, and the trace is complete.

❌ Negative example:
```python
state.data["create"] = True   # any handler writes any key
state.data["ok"] = "maybe"
```
`finalDecision` could be written mid-chain, and the trace holds whatever the last handler chose to leave.

**Ask yourself:** if two handlers write the same bucket, who finishes? Which key may change only once, and where is that enforced?

## Pipelines: two chains, processing and finalization

When a flow has steps that can end early and clean-up that must always happen, copy the two-chain shape.

- **Processing chain** — ordered handlers; each can `STOP` early on an error or a fast-path match. The first match wins; the last handler is the fallback (`CrossMapHandler`: last-resort cross-map resolution, which runs only when all prior matching efforts fail).
- **Finalization chain** — always runs: recovery → enrichment → **guardrails** → audit (Firehose) → publish (Kafka) → cleanup (S3 delete).

Rules this encodes:

- **Guardrails run last** — after every mutating handler — so "nothing will set it to `UPSTREAM_VERIFIED` later."
- A guardrail can undo a match: it restores the original candidates from `original_payload` and demotes the candidate type. Keep the original payload immutable for exactly this.
- Fast paths are cheap checks before expensive work; the canonical layer order is the decision chain below.
- Handler order is declared in one place so the flow reads top to bottom. A registry (`@register_guardrail`, `GUARDRAIL_REGISTRY`) lets new handlers register without touching the chain.
- A skipped flow still runs the finalization chain: "When the flag is set, stopping here leaves candidates exactly as the upstream matching service produced them … The finalization chain still runs."

**Why.** A single chain that mixes early exits and clean-up drops clean-up on the earliest exit, and a guardrail placed mid-chain can be undone by the next handler.

✅ Positive example:
```python
def handle(state):
    if state.flags.skip_verifier:
        state.stop(next="finalization")   # finalization still runs
    for handler in PROCESSING_CHAIN:
        if handler(state) is STOP:
            break
    for handler in FINALIZATION_CHAIN:    # always, guardrails last
        handler(state)
```
A skipped message still gets its audit row and its cleanup.

❌ Negative example:
```python
def handle(state):
    if not state.flags.enabled:
        return   # early return: no guardrail, no audit row, no cleanup
    for handler in ALL_HANDLERS:
        if handler(state) is STOP:
            return   # guardrails live in the same list; they never run
```
The guardrail is inside the list, so an early stop skips it; audit rows vanish and the operator cannot tell what took place.

**Ask yourself:** what happens to a message that stops at the first handler — does the guardrail still run, and does the audit row still get written?

## Failure taxonomy: design it before the happy path

Write the table of failure → class → where caught → what the caller sees, and test it.

1. **Fatal** → re-raise → Lambda fails → SQS retries → DLQ: Kafka publish, input extraction, response build. "Every message must reach Kafka output, unless fatal error."
2. **Non-fatal** → log, emit a metric, continue: Firehose audit put, S3 delete (the 7-day lifecycle policy is the backup), telemetry.
3. **Optional dependency missing** → skip that step and continue (e.g. `DECISION_API_BASE_URL` unset). `strict_dependency_mode` turns enabled-but-unconfigured into a typed `HTTP 503`.
4. **Bad input** → reject at the boundary with 400 (API) or retry/DLQ (SQS); explicit JSON `null` is coerced and accepted, not an error.
5. **Decision vocabularies are closed**: `CREATE` / `NO_CREATE`; operational failures are HTTP errors, never a third business state.

**Why.** Without the table, a transport error becomes a business decision, or a non-fatal audit failure kills the message. The caller sees a 500 where it should see a 400; the DLQ fills with messages that should have been skipped.

✅ Positive example:
| Failure | Class | Caught where | Caller sees |
| --- | --- | --- | --- |
| Kafka publish fails | fatal | consumer top | retried → DLQ |
| Firehose audit fails | non-fatal | audit step | `200` with `warnings` |
| base URL unset | optional | config, strict mode | `503`, or skip |
| malformed JSON | boundary | API / consumer | `400` / retry → DLQ |

One row per failure class; an on-call engineer knows which alert fires.

❌ Negative example:
```python
try:
    audit.put(record)
    publish(decision)
except Exception:
    return "NO_CREATE"   # an operational failure became a business decision
```
The audit outage now declines valid records, and the DLQ tells nobody.

**Ask yourself:** what does the caller see when this fails — a 500, a 400, a metric, or a silent 200? Which failure class does that match — and can we tell it occurred at 3am without SSH?

## Events, queues and payloads

- **Message-passing topology**: a fanout Lambda reads JSONL.gz batch files → writes one JSON file per line to S3 → S3 event notification → SQS → verifier Lambda fetches from S3. Large payloads go to S3 because SQS messages are small; the queue carries a pointer, not the payload.
- **Fanout** respects the queue's message-size limit and an explicit allowlist of permitted senders; the fanout logic is sized to stay under the limit.
- **Ordering and retries**: at-least-once is the default; SQS retry only helps if the operation is idempotent. When changing commit/ack semantics, review the retry and duplicate paths. Batch size = 1 for the Lambda (`next(event.records)`).
- **DLQ** with a retention/lifecycle backup for every queue.
- **Audit before output**: the Firehose record includes the decision path, errors and `guardrail_rejection`; Kafka output is the product. Fields for audit stay out of Kafka (`decision_path`: "Included in the Firehose audit record only; never sent to Kafka").
- **Schema compatibility**: adding a field must not break consumers. `extra = "ignore"`, aliases, and include new fields explicitly on the way out.

**Why.** A payload put on the queue bypasses the limit and drops messages; a new required field breaks every old consumer; an audit field sent to Kafka creates a second contract nobody owns.

✅ Positive example:
```python
# the queue carries a pointer; S3 carries the bytes
sqs.send_message(QueueUrl=q, MessageBody=json.dumps({"bucket": b, "key": k}))

class DecisionResponse(BaseModel):
    model_config = ConfigDict(extra="ignore")
    canonical_id: str
    decision: str
```
Old and new consumers both parse the same record.

❌ Negative example:
```python
sqs.send_message(QueueUrl=q, MessageBody=json.dumps(state.raw_payload))  # 256KB cap
class DecisionResponse(BaseModel):
    model_config = ConfigDict(extra="forbid")
    new_required_field: str   # old producers now fail validation
```
Large batches drop; consumers reject every message from the previous release.

**Ask yourself:** what happens when the message is retried or delivered twice? What happens when a field is added — who breaks?

## Cost and latency budgets

Write the budget down before choosing components: the target latency and cost per unit of work, the load it was measured at, and the first thing that breaks at 10x. The design questions:

- **At what load did you measure?** A number with no load behind it is a guess; name the load test and its result.
- **Where does the time go?** Profile the step that dominates the budget before optimizing anything else.
- **What breaks first at 10x?** Name the bottleneck axis and what it does to the caller: timeout, retry storm, queue backlog, bill.
- **Is the expensive path bounded and staged?** Cheap deterministic checks first; the expensive model, remote call or batch fan-out only on what survives them, and every fan-out, batch and retry capped by a named constant.
- **What runs on the critical path, and what is cached or threaded offline?** Shared data loads off the request path; secrets and caches warm at startup.

The concrete rules and numbers live in the owning skills: `principal-software-engineer:llm-verification` for model staging, thresholds, bounded fan-out and golden-set evaluation; `principal-software-engineer:infrastructure` for GPU over serverless CPU, autoscaling after a load test and startup loading; `principal-software-engineer:coding` for sort-and-slice before per-item calls (N+1 over HTTP).

**Why.** A budget without a measurement is a guess, and an unbounded expensive path turns the first traffic spike into a retry storm and a bill nobody planned for.

✅ Positive example:
```python
# measured at 50 rps: 10x load breaks the remote call first
candidates = rank_candidates(refs)[:MAX_CANDIDATES]   # bounded before any remote call
```
The budget, the load and the first bottleneck are written down before code; a review can check them.

❌ Negative example:
```python
for ref in all_refs:                  # N can be 500+; no cap, no measurement
    client.get(ref.id)
```
The first spike times out the request, the retry multiplies the calls, and the bill arrives before the fix.

**Ask yourself:** at what load did you measure? Where does the time go, and what breaks first at 10x?

## Idempotency and side effects

- Design writes, publishes and deletes as idempotent; a retry replays the message. A batch job keeps a checkpoint/cursor (`record_id` cursor, S3 version).
- Deletes are non-fatal and have a lifecycle backstop. De-dupe by natural key (`record_id` dedup in the bulk writer; "notebook to dedupe record_ids").
- A job that moves state (retrain, relabel, manifest) must be safe to re-run; use an incremental cursor and a manifest.
- Outbound messages: deliver once per record; on success close the producer; never publish twice from the handler chain.

**Why.** At-least-once delivery is the default, so any non-idempotent side effect will happen twice. A duplicate publish is a duplicate row in the product; a duplicate delete that is fatal takes the consumer down.

✅ Positive example:
```python
if state.seen_record_id(record_id):
    return                                 # replay: already published
publish(decision)                          # idempotent by record_id key
state.mark_seen(record_id)
```
A retry after a partial failure publishes nothing new.

❌ Negative example:
```python
client.delete_object(Bucket=b, Key=k)   # raises if already gone → fatal
publish(decision)                         # second delivery publishes a second row
```
A retry after the publish succeeds but before the ack duplicates the row; the delete failure retries the whole message.

**Ask yourself:** what happens when this message is retried or delivered twice? Which side effects are safe to replay, and which are not?

## Ownership and decisions

- The upstream matching service is the single source of truth for a match. When a decision has its owner in another repo (which mapping schemes can resolve deterministically), that repo decides and this repo carries it through (`skip_verifier` is handled by a handler with no catalog/show knowledge: "so onboarding a new mapping scheme remains an upstream-matching-service-only change with a single touchpoint").
- Do not duplicate a rule in two repos; move it and delete the copy.
- Keep business rules behind a type: a registry of rule functions, a strategy per content type, a factory that picks by `content_type`.
- Add a toggle variable (`enable_xray_tracing`, `enable_matching_inference`) and a strict mode rather than a new code path.

**Why.** A rule in two repos drifts on the first fix, and nobody knows which copy won. Ownership means one place to change and one team to ask.

✅ Positive example:
```python
if state.skip_verifier:
    # no catalogue/show knowledge here; the owning service decided
    return STOP
```
A new mapping scheme is an owning-service change with a single touchpoint here.

❌ Negative example:
```python
# same rule, second copy, in this repo
if catalog_id in {"cat-a", "cat-b"} and title_lang != "en":
    state.decision = "NO_CREATE"   # drifts from the owner on the next fix
```
Two copies disagree after the next rule change, and the review asks "which one is real?"

**Ask yourself:** where does this logic live? Is it the owner's file? Who else has to change when a new mapping scheme is added?

## Batch pipelines and state machines

For a long, multi-step batch job (training, ETL, enrichment), put the steps in one state machine and document the contract in `docs/design/<job>/README.md`. Stack details (Step Functions, Spark, Terraform, partitioning and table maintenance) live in `principal-software-engineer:infrastructure`.

The invariants:

- **One batch id per run flows through everything** — generated once, carried in every table and job, keyed on, and used to skip work that already completed.
- **New work is a set difference** against what the store already has; only new or updated rows reach the fast path.
- **Maintenance only on change**, inside the new-partitions branch — never on every run.
- **A run is safe to restart**: writes are partitioned so a retry touches only new rows.
- **Size compute from the step**, and cap file counts and fan-out so a small step never runs oversized.
- **The README is the contract**: a diagram, per-step inputs, estimated time, what is not configurable, and deferred `TODO`s.

**Why.** A batch that restarts from scratch costs hours and money; an id that leaks between runs corrupts the join; maintenance on every run sends needless requests to the training service.

✅ Positive example:
```python
new_rows = incoming_ids - existing_ids
if new_rows:
    delta.write.mode("append").save(path)
    table.optimize().executeCompaction()   # maintenance only on change
```
The job re-runs safely and touches only new rows.

❌ Negative example:
```python
all_rows.write.mode("overwrite").save(path)   # rewrites everything, every run
table.vacuum()                                  # maintenance on every run
```
A retry after a partial run rewrites the whole table and repeats the maintenance.

**Ask yourself:** the job is restarted halfway — what happens to rows already written, and how does it know which ones completed?

## Identity, credentials and runtime access

- **Identity is stable across restarts.** A generated id (e.g. a time-ordered Snowflake-style id) needs a stable machine id, read from a workload name that does not change on restart — a stateful workload, not a rolling replacement; a name that changes on rollout collides ids across pods. The deployment shape and update strategy belong to `principal-software-engineer:infrastructure`.
- **Credentials are short-lived and come from the workload identity or secret store, never the image.** Scope them to what the workload needs; a credential in the image or config leaks on every mirror and survives rotation.
- **The id generator validates its inputs**: fail on a clock that moves backwards and validate the machine-id range.
- **Health is two questions**: is this process alive, and is it ready for traffic? Scrape and load-balancer health paths skip access logs.

**Why.** A machine id from a name that changes on restart collides ids across pods; a credential in the image leaks on every mirror; a rolling replacement drops the stable name the id generator assumes.

✅ Positive example:
```yaml
kind: StatefulSet                  # the workload name survives a restart
spec:
  template:
    spec: {serviceAccountName: api} # workload identity: short-lived credentials
```
Each pod keeps a stable machine id, and the workload identity supplies the permission.

❌ Negative example:
```yaml
kind: Deployment            # pod name changes on every rollout
env:
  - name: API_KEY
    value: "local"            # a credential in the image, mirrored everywhere
```
Two pods can share a machine id after a rollout; the secret is in every registry layer.

**Ask yourself:** if this pod restarts under a new name, what happens to the ids it already issued? Where are the credentials, and who can read them?

## Decision and matching chains (the verifier pattern)

Order the matching layers cheapest-and-most-certain first, with the LLM as the last resort. The order is the design.

1. `MustMatch` (catalog must-match) → `SynonymMatch` (≥90%) → `EpFamilyMatch` (LLM gate) → `UpstreamVerified` → `RuleBasedMatcher` (two passes: strict rules, then normalized fallback; "never interleaved — losing a match beats a wrong match") → `SimplePatternMatching` (show-number + DSPy) → `Verifier` (LLM) → `CrossMap` (last resort) → finalization.
2. Each layer can only **promote and STOP**, or **pass through**; it must not error the pipeline. Auxiliary data (pattern rules from S3, LanguageTool, the external API) that is unavailable → log, metric, continue.
3. **A non-authoritative component never changes user-visible state on failure.** The owning service is the source of truth for a `create`; if the API responds non-200 or the verifier cannot run: "Stop without changing candidates." An API 503 is retried with bounded backoff (0.5s, 1.0s, 3 attempts); 422/500 are not retried.
4. **The source of truth decides, then stops the chain.** A match decision from the API overrides the matchers; create decisions become pipeline handlers that build the `CreateDecisionContext` from `creation_params` (`pid` null → new program under `ppid`; `pid` set → new canonical id under that program).
5. **Ambiguity fails safe.** No preferred language majority (≥90%, total ≥10) and >1 preferred language → do not create a decision; a single preferred language → fallback. Create a decision only when `rootPrefix == "EP"` and never when the title contains "/" (multi-episode).
6. **Identity comes from the stable id, not the label.** The cross-map match is on the canonical root number (strip 2-char prefix, 4-char suffix, leading zeros) plus an episode title, not the localized title ("Die Schatzinsel - Die Serie" vs "Treasure Island - The Series"). The title language is read from the title-language field, never inferred from the description-language field.
7. **Catalog-scoped stop lists limit blast radius**: `CREATE_STOP_CATALOGS = frozenset({"cat-a", "cat-b"})` — abstain / match null only for those catalogs, so one catalog fix cannot affect the others.

**Why.** An LLM placed before the deterministic rules contradicts a certain match and costs more per record; a non-authoritative component that decides on failure overwrites a good candidate; an unbounded stop list makes one catalog's fix a platform-wide behavior change.

✅ Positive example:
```python
CREATE_STOP_CATALOGS = frozenset({"cat-a", "cat-b"})

def should_stop(catalog_id: str) -> bool:
    return catalog_id in CREATE_STOP_CATALOGS   # abstain only here
```
A rule change for one catalog cannot touch the other catalogs.

❌ Negative example:
```python
if state.fallback_guess:
    state.finalDecision = "CREATE"   # no source-of-truth confirmation
if state.catalog_id == "cat-a":
    return STOP                      # inline special case, not a named mechanism
```
A guess overrides the owning service, and the next catalog gets another inline branch the registry never sees.

**Ask yourself:** what runs after the guardrail could change the answer? Which layer may say no, and which one only passes the record through?

## How to adapt this to another stack

- **Go / Java / TypeScript services**: the same layers with interfaces or modules — `domain` depends on a port interface, `infra` implements it, `api` wires it at startup. The invariant is the dependency direction, not the framework.
- **Kafka vs SQS vs gRPC**: at-least-once delivery and idempotency are transport-neutral; put the idempotency key in the payload, not the queue. A queue owns pointer semantics; large payloads go to a store.
- **On-prem queues**: the DLQ, retry count, visibility timeout and lifecycle backstop map to queue settings; keep the failure table identical.
- **Batch orchestration**: Step Functions, Airflow, Temporal or cron — keep one batch id through every step, a manifest, a set difference for new work, and maintenance only on change.
- **Cloud provider**: S3 → any object store, Lambda → any function runtime, Firehose → any audit sink; the topology (pointer in the queue, bytes in the store) and the audit-before-output rule stay.
- **Verification systems**: the matching cascade, the closed decision vocabulary and the stop list are stack-neutral; the LLM only confirms.

## Pushback

- Rules duplicated across repos — move the rule and delete the copy.
- A guardrail in the middle of the chain, or an early return before finalization.
- A third business state for an operational failure, or a transport error made into a decision.
- Unbounded fan-out, unbounded retries, or a retry with no idempotency.
- A design with no failure table, no decision owner, or no observability.
- Inline special-cased rules instead of a registry, a strategy, or a generic mechanism.
- A credential in the image, or a machine id derived from a name that changes on restart.
- Maintenance on every run, or a rewrite of state that was already processed.

✅ Positive example: "This rule belongs to the owning service — can we move it and delete the copy here?" The MR shrinks and the next mapping scheme touches one repo.
❌ Negative example: "Let's add an `if catalog_id == ...` branch in the pipeline for now." The branch becomes permanent and the registry never learns it exists.
**Ask yourself:** if this rule were moved to its owner tomorrow, what would be left here?

## Checklist before code

- [ ] `ARCHITECTURE.md` — goals, layers, dependency direction, lifecycle.
- [ ] Which repo owns each decision; no duplicated rules.
- [ ] Failure table: failure → class → caught where → caller sees what.
- [ ] Idempotency/retry story for every write/publish.
- [ ] Bounded loops, payload sizes, batch sizes, thresholds named as constants.
- [ ] Metrics, logs, audit record in the design before code.
- [ ] Cost/latency budget and how it will be measured.
- [ ] Feature flags/toggles and the skip/unset path.
- [ ] Recovery path from a rejected/skipped decision.
- [ ] Nothing runs after the guardrail that could change the answer.

✅ Positive example: a PR whose description links `ARCHITECTURE.md`, the failure table and the new metric name; the review checks boxes, not guesses.
❌ Negative example: "I'll add the dashboard later." The failure path ships with no metric and the first alert comes from a customer report.
**Ask yourself:** which box would fail if the reviewer asked you to show it — and what problem would the current stack not solve, with the cheapest extension that does, and who runs it at 3am?

## Related skills

| Skill | When to load it |
| --- | --- |
| `principal-software-engineer:playbook` | The overall engineering stance and decision habits. |
| `principal-software-engineer:coding` | Implementation rules once the design is fixed. |
| `principal-software-engineer:testing` | Which tests prove the design's contract and failure paths. |
| `principal-software-engineer:code-review` | Reviewing a diff against this design. |
| `principal-software-engineer:observability` | Metrics, logs, alerts and audit records. |
| `principal-software-engineer:infrastructure` | Deploy, credentials and k8s shape. |
| `principal-software-engineer:llm-verification` | LLM gates, matching cascades and verification systems. |
| `principal-software-engineer:delivery` | Moving a change from MR to production safely. |
| `principal-software-engineer:domain-glossary` | Shared terms before designing. |
