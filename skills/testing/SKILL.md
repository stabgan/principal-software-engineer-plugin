---
name: testing
description: Use when writing, fixing or reviewing pytest tests — Gherkin-style Scenario docstrings with # Given / # When / # Then blocks, class-grouped tests, conftest fixture factories and shared builders, autouse metrics reset, pytest-mock patching at the seam, parametrized cases and property tests, regression sets and golden data, recorded fixture JSON, production-shaped tests named for the record or incident, exact assertions, forward-compat payloads, and CI coverage and regression gates. Load whenever a change adds behaviour and needs its tests.
---

# Write tests the way a principal engineer writes them

A principal engineer treats tests as the executable spec of the service's contract: they name
the behaviour, pin the failure path, and use real production payloads where a real case exists.
The habits below come from running a decision pipeline and a decision API in production, where
most of the test volume is recorded fixtures and the assertions are exact.

## The principle

Test the behaviour that would break, at the seam you do not control, on data that came from
production. A test that cannot fail is decoration.

**Why it matters.** On a mature service, test code often outweighs the production diff several
times over — commonly 3–4:1 — and most of that volume is recorded fixtures, not hand-written
assertions. The volume is not the point; the point is that each new decision path has a case
that would fail if the logic changed. Without it, a null field, a demoted candidate, or a
dropped audit field ships silently and the first signal is a customer.

**✅ Positive — a test that names the behaviour and fails first.**
```python
def test_handler_stops_when_no_candidate_matches(self, ...):
    """Scenario: Handler returns STOP when no candidate matches the record."""
    # Given a payload whose candidates all fail the match
    # When the handler runs
    # Then result is PipelineState.STOP and context.errors is non-empty
```
Run it before the fix; it fails on the missing STOP branch.

**❌ Negative — a test that runs after the fact and never failed.**
```python
def test_handler_works(self, context):   # written after the fix, never run on old code
    handler(context)
    assert context  # always true; pins nothing
```
The bug could come back and the suite stays green.

**Ask yourself:** if I reverted this change, which test would go red — and who would notice?

## Layout (three levels)

Keep one test directory per service and split it by distance from production: unit, integration
and e2e, with fixtures and regression sets alongside.

**Why it matters.** The level tells the reader what is mocked, how fast the test should be, and
what a failure means. When levels mix, a unit test that hits the network is slow and flaky, and
an e2e test that mocks the pipeline proves nothing.

```
tests/
├── conftest.py            # shared fixtures (models, contexts, factories)
├── unit/                   # fast, isolated, mocked I/O, < 100ms per test
│   ├── test_models.py
│   ├── test_handlers.py
│   ├── test_guardrails.py
│   └── test_null_raw_record.py
├── integration/            # component interaction, mocked external services
├── e2e/                    # full pipeline on golden data
├── regression/             # known failure scenarios (CI gate)
└── fixtures/               # JSON payloads, recorded responses
```

- Unit tests mock every external dependency (model gateway, HTTP, queue, firehose, object store,
  filesystem). E2E tests run the complete chain on golden samples and check the final output.
  Regression tests hold the known bad cases.
- `data/golden/` (stratified samples) and `data/regression/` (hard negatives) live in the repo;
  update scripts live next to them (`data/regression/update_entry.sh`).
- One test file per module, named the same as the module: `handlers/verifier.py` ↔
  `unit/test_handlers.py`.

**✅ Positive — the level is obvious from the path.** `tests/unit/test_handlers.py` patches the
gateway and finishes in milliseconds; `tests/e2e/test_pipeline_golden.py` runs the real chain on
`data/golden/`.

**❌ Negative — an e2e test in the unit folder.** `tests/unit/test_pipeline.py` calls the real
queue and S3; it takes 4 seconds and fails in CI when the network blips. A failure now says
"network", not "logic".

**Ask yourself:** what is mocked in this test, and is the mock at a boundary I do not control?

## Gherkin-style tests

Every test carries a scenario docstring and `# Given` / `# When` / `# Then` sections that state
the outcome.

**Why it matters.** The docstring is the contract in plain words. A reviewer can see whether the
test checks the new decision path without reading the assertions. Without it, test names drift
into method names (`test_execute`) and nobody can tell what behaviour changed.

```python
def test_verifier_preserves_all_candidates_including_normal(self, ...):
    """
    Scenario: Verifier keeps NORMAL candidates when the first UPSTREAM_VERIFIED matches
        Given a payload with five candidates (2 UPSTREAM_VERIFIED, 3 NORMAL)
        When the verifier handler runs and the first UPSTREAM_VERIFIED matches
        Then all five candidates are preserved in order
        And the matched candidate is promoted to VERIFIED
    """
    # Given
    ...
    # When
    result = handler._execute(context)
    # Then
    assert result == PipelineState.STOP
```

- Group related tests in `class TestXxx:` with a class docstring — `TestHandlerBaseClass`,
  `TestExtractionHandler`, `TestInputExtractorNullFields`, `TestYearGuardrail`.
- Test names say the behaviour, not the method: `_preserves_normal_candidates_when_second_upstream_matches`,
  `test_extract_null_diagnostics`, `test_extract_null_raw_record`.
- Docstrings state the outcome, not the call: "Then … should be <X>".

**✅ Positive — the name and docstring say what changes.** `test_extract_null_raw_record` names
the field class and the expected result.

**❌ Negative — the name repeats the method.** `def test_execute(self, ...)` with no scenario: a
reader cannot tell whether it covers the null payload, the guardrail branch or both.

**Ask yourself:** could a reviewer with no memory of the change read the docstring and decide
whether this test covers the new branch?

## Fixtures

Shared construction lives in `conftest.py` as named builders and factory fixtures; tests ask for
the fixture, not for a literal dict.

**Why it matters.** Inline payloads spread across a hundred tests go stale one at a time, and a
schema change becomes a hunt. A fixture with a docstring is the one place to update; the factory
keeps the defaults minimal and lets the test override only the field it is about.

- Shared fixtures are in `tests/conftest.py`, in banner-comment sections
  (`# === Model Fixtures - Input ===`), each with a docstring saying what it returns.
- Named minimal builders: `sample_candidate`, `sample_candidate_verified`, `sample_record`,
  `minimal_record`, `sample_record_id_record`, `pipeline_context`,
  `pipeline_context_with_payload`, `make_pipeline_context`.
- **Factory fixtures** for flexibility:
  ```python
  @pytest.fixture
  def make_query():
      return lambda title="Default", year=2020, **kw: {"title": title, "year": year, **kw}
  ```
- Fixture composition: `verified_result(sample_query, sample_candidate, mocker)`.
  Parameterized fixtures: `@pytest.fixture(params=["match", "no_match"])`.
- **Autouse reset** for singleton state — metrics:
  ```python
  @pytest.fixture(scope="function", autouse=True)
  def reset_metric_set():
      """Clear out every metric data prior to every test."""
      from app.observability.metrics import metrics
      metrics.clear_metrics()
      cold_start.is_cold_start = True
      metrics.clear_default_dimensions()
      yield
  ```
- Set env before importing the app: "Powertools reads the namespace when `Metrics()` is
  constructed … Set it before any app import; a fixture runs too late."
  (`os.environ.setdefault("POWERTOOLS_METRICS_NAMESPACE", …)` before imports).
- Fixture files: payloads in `tests/fixtures/*.json` (e.g. `record-123456789.json`), recorded
  responses, and small generated `.jsonl.gz` fixtures built by `tests/fixtures/build_fixture.py`.

**✅ Positive — one factory, overrides only what matters.**
```python
def test_year_guardrail(make_query):
    record = make_query(year=None)  # everything else is the default
```

**❌ Negative — a literal copied into each test.**
```python
def test_a(): record = {"title": "X", "year": 2020, "source": "...", ...}
def test_b(): record = {"title": "X", "year": 2020, "source": "...", ...}
```
The schema changes; two of thirty copies get fixed and the rest fail late.

**Ask yourself:** if a new field lands on this model, how many files do I edit — and will a stale
fixture fail loudly or quietly pass?

## Mocking

Use `pytest-mock`'s `mocker` only, and patch the module where the name is looked up — the seam
you do not control.

**Why it matters.** A patch at the definition site replaces a name the code never imports, so
the test passes while the real client runs. Patching at the use site lets the real parsing,
validation and mapping run up to the boundary, which is where the bugs are.

- Use `pytest-mock`'s `mocker` only.
- Patch where it is used, not where it is declared:
  `mocker.patch("app.pipeline.handlers.verifier.llm_gateway")`.
- `spec=` when patching a class; explicit `return_value`; `side_effect` for exceptions or a
  sequence. `MagicMock()` for logs (`mock_log = MagicMock(); context.log = mock_log`).
- Patch `single_metric` at its source when testing metrics:
  `mocker.patch("aws_lambda_powertools.metrics.single_metric")`, then inspect `call_args_list`
  for `name == "HandlerErrors"` and the `add_dimension` call.
- `pytest.raises(SomeError, match="...")`; assert the failure path leaves the right state.
- Assert on behaviour and return values, **not on log text** or on private methods
  (`_normalize_title` is tested through the public verify), never `time.sleep`.

**✅ Positive — patch the seam, let the parsing run.**
```python
mocker.patch("app.pipeline.handlers.verifier.llm_gateway", return_value=response)
result = handler.verify(payload)  # extraction, mapping and guardrails all run
```

**❌ Negative — patch the class where it is declared.**
```python
mocker.patch("app.pipeline.handlers.verifier.Verifier")
result = handler.verify(payload)  # handler imported a different name; real class runs
```
The test stays green while the real class throws on the null field.

**Ask yourself:** after the patch, which real lines still run — and if the test turns green, did
the code I claim to test execute?

## What to test (and the edge cases)

Test the production bug class first: every payload field null, missing or wrong shape, then the
boundary counts and the decision paths.

**Why it matters.** Most production failures are payload-shape failures — a field explicitly
null, a numeric string where an id was expected, an empty list. Then each branch of the decision
table needs a test, because a policy change flips exactly one branch.

- `null` / missing / wrong shapes for every payload field (the prod bug class):
  `test_extract_null_diagnostics`, `test_extract_null_raw_record`, `test_extract_null_config` —
  "explicitly set to null rather than being absent".
- Empty lists, unknown language codes, `original_source = ""`, numeric strings (`"abc"` in
  `_canonical_sort_key`), boundary counts (limit 2, limit 10).
- Case-by-case decision paths: each match type gets one test; each guardrail gets trigger /
  not-triggered tests; restore-original tests; "demote to NORMAL" tests.
- Missing candidate, no candidates, no top candidate (`get_top_candidate_for` gives back `None`,
  `context.add_error` is set, `STOP` comes back).
- Errors raised → Lambda fails → retry: assert the exception type and message.
- Ordering: the sequence in which handlers or calls happen (`call_args_list` assertions;
  `assert mapping.get_record.call_count == 2` — sorted + sliced before fetch).
- `parametrize` when the same logic runs over table rows; property-style checks in
  `test_*_properties.py` when inputs vary in shape.
- Regression tests: one test per known production failure, named by the ticket where relevant,
  and a precision gate (≥ 98% on the regression set) in CI.

**✅ Positive — one test per shape, parametrized.**
```python
@pytest.mark.parametrize("field", ["diagnostics", "raw_record", "config"])
def test_extract_null_field(field, make_payload):
    payload = make_payload(**{field: None})  # explicitly null
    assert extract(payload)[field] is None
```

**❌ Negative — only the happy path.**
```python
def test_extract():
    assert extract(valid_payload)["diagnostics"] == ["a"]
```
A null `diagnostics` field throws in production and no test covers it.

**Ask yourself:** for this new field, what does `null` do, what does an empty list do, and what
does the wrong shape do?

## Production-shaped tests

When a real production payload exists, use it: name the test after the record or the incident,
assert the exact contract, and mock only the boundary you do not control.

**Why it matters.** Synthetic payloads miss the odd field and the unusual value that caused the
incident. A production-shaped test pins the real shape, so the next refactor cannot silently
change what reaches the downstream system.

- **Name the test after the incident or the real record it came from**: "a production record
  case", "record_id 123456789 bug fix"; fixtures are real production payloads
  (`record-123456789_relaxed_match.json`, `record-234567890_root_number_match.json`,
  `cat-a_records.jsonl`, `api_responses.json`), parametrized per record_id. "Truth from
  production payloads" — never synthetic when a real case exists.
- **Assert the exact contract, not "was called"**: exact metric name, dimensions and args
  (`call_kwargs = mock_log.warning.call_args[1]`), `assert "external_id_12345" not in serialized`
  (an audit field must never reach Kafka), exact row counts and known values ("Pin exact row
  counts and known values so refactors can't silently drop data"), `call_count == 2` (not `== 5`).
- **Mock at the boundary you don't control**: patch `urllib.request.urlopen` (the HTTP boundary)
  so the real client code runs; patch `boto3.client`, `requests.post`, `KafkaProducer` (the
  external seam); patch where used.
- **Golden-data exceptions are named in the test** (`case[31]`, `case[66]` treated as 0.0 in
  `field_summary`) rather than silently loosening tolerance.
- **Never fix a golden failure by adding that sample (or a lookalike) to training.** Protect
  against leakage with id, sha256 and phash; golden sets are append-only, each update kept
  under a new version.
- **LLM metric tests**: assert the metric value directly (e.g. an FN scores 0.3 "we prefer FN over FP"), plus `bootstrap_precision_ci` (1000 resamples, seed 42) and per-entity breakdowns.
- **Forward-compat tests**: feed a payload with unknown extra fields; assert the model accepts it and ignores them.
- **Tests move with the code in the same commit**, even if that means `@pytest.mark.skip` on 15 tests + a follow-up commit, or stripping `api_token` from 30 fixtures. Never leave a test broken in a commit.
- **Metrics in tests**: reset the metric singleton (autouse), patch at source
  `aws_lambda_powertools.metrics.single_metric`, set `POWERTOOLS_METRICS_NAMESPACE` before
  imports; for an EMF path capture stdout and parse the JSON (`capsys`).
- **Ordering/route tests**: `monkeypatch.setenv` for config, assert exact `reason` / `decision_path` values, test the promote-then-STOP branch and the pass-through branch separately.

**✅ Positive — exact contract on a real payload.**
```python
def test_record_123456789_does_not_leak_external_id(self, capsys, ...):
    run(payload_from("tests/fixtures/record-123456789.json"))
    out = capsys.readouterr().out
    assert "external_id_12345" not in out
    assert mapping.get_record.call_count == 2
```

**❌ Negative — "was called" and a loose golden check.**
```python
mock_log.warning.assert_called()          # any message, any dimensions
assert score > 0.9                        # a broken metric still passes
```
The dimensions change and no test notices; the precision drops by 0.06 and CI stays green.

**❌ Negative — fixing the golden set with the failing sample.**
```python
# the failing case was added to training to make the regression gate pass
```
The gate no longer measures the regression; the model memorised it.

**Ask yourself:** does this test assert the contract or just that a call occurred; and if this golden failure is real, what am I changing — the model, the data or the tolerance?

## Test data

Prefer a small representative production fixture over a huge synthetic one, store it in the
repo, and update it with a script.

**Why it matters.** A 20MB synthetic file is slow, unreadable and nobody reviews its diff. A
small real payload shows the odd shape, loads fast, and its update script keeps the data honest
when the schema changes.

- Golden dataset (`data/golden/*`) is stratified; regression dataset (`data/regression/*`) holds hard negatives (same title, wrong year).
- Prefer a small representative fixture over a huge one; keep it in the repo and load from
  `tests/fixtures/` or `data/`. Recorded LLM responses are fixtures; tests mock the LLM provider, not the network.
- Update the fixture-generating scripts in the same MR when the schema changes.

**✅ Positive — a small stratified golden set with a script.** `data/golden/` holds a handful of
records covering each category, and `data/golden/build.py` regenerates it from the source payloads.

**❌ Negative — a huge hand-built fixture.** `tests/fixtures/all_records.json` has 10,000 synthetic rows, is 15MB, and no one can tell which shape it covers.

**Ask yourself:** when the schema changes, who updates this file — and would they be able to
explain the diff?

## CI gates

The gate runs the same commands a developer runs locally; if one fails, the change is not ready.

**Why it matters.** A gate that only counts tests or coverage lets a broken regression set
through. Running lint, types, dead-code checks and the coverage floor in CI keeps the suite
trustworthy and quick to reproduce.

1. Unit tests pass with > 90% coverage on new code.
2. Integration tests pass.
3. E2E tests pass.
4. Regression tests pass with precision ≥ 98%.
5. `uv run pytest`, `uv run ruff check .`, `uv run ruff format --check .`, `uv run mypy .`,
   `uv run vulture` pass in CI; run `uv run pytest --cov=src --cov-report=html
   --cov-fail-under=90` locally with coverage.

**✅ Positive — local and CI are the same command.** `uv run pytest --cov=src
--cov-fail-under=90` fails the same way locally and in CI.

**❌ Negative — a green gate on coverage alone.** CI says "100% coverage" while the regression
precision gate is not wired; the model change ships and precision drops.

**Ask yourself:** which gate would catch this change if the assertions were wrong — and does the
regression gate measure precision or just row count?

## Common rationalizations

| Rationalization | What actually happens |
| --- | --- |
| "The test is trivial; I'll add it later." | The behaviour ships untested and "later" never comes. |
| "The fixture is stale but it is only one test." | The schema change lands silently; the old payload pins old behaviour. |
| "Coverage is 90%, so we're fine." | Coverage without assertions proves lines ran, not that they are right. |
| "I'll assert the mock's call count." | `assert_called` passes through changed args, wrong dimensions or missing fields. |
| "The golden failure is only a tolerance problem." | Loosening the tolerance hides a real model or data regression. |
| "It's a known edge case; skip it." | The production bug class is exactly the case that was skipped. |
| "I'll patch the class at its definition site." | The code imports a copy; the test passes while the real class runs. |
| "I'll add the failing sample to training to get green." | The fix leaks into the evaluation set; the model memorises the answer. |
| "Sleep and retry will settle it." | The flake hides a race or an unawaited call; it ships. |

## Red flags

- A test written after the fix that never failed first.
- `assert_called` / `assert_called_once` where the exact contract belongs.
- Patching at the definition site.
- `time.sleep` or retry loops in a test.
- Adding a failing golden sample (or a lookalike) to training.
- Asserting on log text or private helpers.
- A stale fixture left beside a schema change.
- Coverage raised with no new assertion.
- A skipped test with no ticket and no follow-up commit.

## Checklist for a new feature

- [ ] Unit tests for new functions/classes; the failure path included.
- [ ] Integration tests for external service interactions.
- [ ] E2E tests for each new decision path.
- [ ] Regression test added for a fixed production bug.
- [ ] Tests fail before the fix and pass after — run them; don't claim from reading.
- [ ] Mocks patch where used; no real network in unit tests; no sleeps.
- [ ] Fixtures share model construction; autouse metric reset present.
- [ ] Coverage does not decrease.

**✅ Positive — the checklist is evidence.** CI shows the new unit, e2e and regression tests red
on the parent commit and green on the change.

**❌ Negative — the checklist is a formality.** The box is ticked, but no regression test was
added and the fix is verified only by reading the diff.

**Ask yourself:** which box would I struggle to show evidence for, and why?

## Anti-patterns

- Tests only around the happy path; a feature with no test around the change.
- `mocker.patch("module.ClassName")` at the definition site.
- Asserting on log lines or on private helpers.
- `time.sleep` or `retry` loops in tests.
- Test data invented inline in 100 places instead of a fixture.
- Stale fixtures left behind after a schema change.
- A tolerance lowered to make a golden failure pass.

## How to adapt this to another stack

- JUnit 5: keep the Scenario docstring, `@Nested` for class grouping, `@MockitoBean` at the
  seam, JSpecify-style assertions.
- Jest/Vitest: `describe` / `it` name the behaviour, `beforeEach` builds fixtures, `vi.mock` the
  module boundary, assert the exact payload.
- Go `testing`: table tests for the decision rows, `t.Cleanup` for singleton reset, an interface
  at the external boundary.
- Contract tests: pin the request/response shape at the boundary; feed unknown extra fields and
  assert they are ignored.
- Golden files: one small representative sample, under version control, with the regeneration
  script beside it. Property tests: generators over payload shapes, the same invariant asserted.

The invariant survives the language: test the contract at the seam and the failure path, and
assert outcomes rather than internals.

**✅ Positive — the invariant in Go.** `t.Run("null diagnostics", ...)` names the case and
asserts on the value that comes back.

**❌ Negative — a port that loses the invariant.** A Node test that spies on a module and
asserts `toHaveBeenCalled()`, with the real validation skipped, has the syntax and none of the
contract.

**Ask yourself:** if this test passed while the feature was broken, what in the port did I drop?

## Pushback

- "Add a test around the change, not just the happy path."
- "Run the tests; see them fail before the fix."
- "That mock is at the definition site; patch the seam."
- "Don't loosen the golden tolerance to get green."
- "Don't add the failing sample to training — that's leakage."
- "Don't ship a broken test in the commit; skip it with a ticket or fix it now."
- "A test that only checks `was called` is not a test of the contract."
- "Don't sleep; find the race."
- "Coverage is not correctness; show the assertion for the new branch."
- "If the fixture is stale, update the script and the fixture in the same MR."

**Ask yourself:** which of these would I say in review, and can I point at the line that shows it?

## Related skills

| Skill | Why |
| --- | --- |
| `principal-software-engineer:code-review` | Reviewing the test diff as part of the change. |
| `principal-software-engineer:coding` | The production code the tests pin. |
| `principal-software-engineer:llm-verification` | Metric and golden-set discipline for model outputs. |
| `principal-software-engineer:observability` | Metrics, dimensions and logs asserted in tests. |
| `principal-software-engineer:delivery` | CI gates, MR hygiene and tests moving with the code. |
| `principal-software-engineer:system-design` | Where the seams and boundaries live. |

**✅ Positive — a related skill is a real next step.** The review links
`principal-software-engineer:observability` for a metric-dimension change.

**❌ Negative — the table is decoration.** Every row is the same skill renamed and none is used.

**Ask yourself:** which related skill answers the question this test cannot?
