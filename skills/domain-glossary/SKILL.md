---
name: domain-glossary
description: Use when reading or writing code, tests, docs, or MRs/PRs in a record-matching, entity-resolution, or verification domain and a term is unfamiliar — record, RecordData, record_id, source id, canonical id, canonical id record, catalog / mapping scheme, parent id / program id, root / parent, original air date, earliest list date, description/title/episode language, candidate types, match types, cross-map, create decision, guardrail, must-match, evidence store, golden set, response ETL, audit record. Also load when building a glossary for a team's domain. Load to name the right model, field and vocabulary, and to build your own glossary from this template.
---

# Domain glossary: name the things precisely

## The principle

One concept gets one name. The same concept has one spelling in Python, one in JSON, one in SQL, and one in prose, and every reader can find it here. The glossary is the contract between the people who name things and the people who search for them.

## Why it matters

Without it, every reader invents a synonym that looks plausible: `record_id` becomes `sourceId`, `canonical_id` becomes `programId`, `UPSTREAM_VERIFIED` is compared against `"verified"`. The code still runs, so nobody notices until a new team member greps for the term and finds nothing, a metric splits into two dimensions, a guardrail and a matcher parse different fields, or a cross-map lookup misses because one side sent a root number and the other sent a canonical id. Naming drift is silent; a glossary is how you notice it before production does.

## How to use this glossary

Use the exact spellings shown here. camelCase in JSON, snake_case in Python, and the same word in prose and commit messages. A field named `canonical_id` in Python and `canonicalId` in JSON is one concept; `canonicalId` in Python or `canonicalID` in JSON is a second concept nobody meant to create.

If a term you need is not here, do not guess and do not invent a spelling. Read the owning repo — the verifier service for verification, the create-decision API for create rules, the upstream matching service for the candidate contract — and add the term here in the same change.

✅

```python
# Python uses snake_case; the JSON on the wire uses camelCase.
class Candidate(BaseModel):
    canonical_id: str
    match_type: MatchType
```

```json
{"canonicalId": "EP012345678901", "matchType": "cross-map"}
```

❌

```python
candidate.canonicalId             # wrong layer: no such field on Candidate
candidate.canonicalID             # invented spelling; every grep for it misses
json.loads(body)["canonical_id"]  # wrong case on the wire -> KeyError in prod
```

Ask yourself: what will a new teammate type into search when they need this concept — and does the repo answer with the same word? Which service owns this term, and does the name in the code match the name in the docs and the ticket?

## How to write your own glossary

Copy this file's shape and change the tables. The rules that keep a glossary useful:

- One table per concept group, not one giant table. A reader arrives with a question about one part of the domain.
- One canonical spelling per concept, with the layer spellings in the row (Python field, JSON field, DB column).
- Name the owning repo or service. A term without an owner cannot be changed safely.
- List the synonyms you reject. The next reader needs to know they were considered and dropped.
- Link to the code that defines the type, so a rename has an obvious place to start.
- Update the table in the same MR (or PR) as the rename. A rename that leaves the glossary stale is worse than no glossary, because people still trust it.
- Keep the why to one line. If the name is good, the meaning is short.

✅

```markdown
| **canonical id** | Program id on the canonical side. `canonical_id` in Python, `canonicalId` in JSON. Owner: verifier service. Reject: programId, guid, source id. |
```

❌

```markdown
| id | some id |   # which id? which layer? which service?
| Program ID | the program id |   # wrong case, no layer spelling, no owner, no rejected synonyms
```

Ask yourself: if I rename this field tomorrow, does the glossary change in the same MR — and does the rename have a link to follow? What would a new teammate search for, and would this row match that search? Could an outsider tell which of these two terms is the rejected one?

## The object being matched

| Term | Meaning |
| --- | --- |
| **record** | One incoming record to match to a canonical program: title(s), `groupTitle`, description(s), cast, dates, season/episode, source call signs. In `RecordData`. |
| **source id** | The incoming record's id from the source system (`record_id`, `record_id` on the wire). The Kafka message key is the `record_id`. |
| **remote id** | The source system's own id (`remoteId`); in tests `record_id` is `catalogId:remoteId`. |
| **catalog / catalog_id** | The mapping scheme or catalogue, e.g. `"cat-a"`, `"cat-b"`. A metric dimension. |
| **mapping scheme** | A catalogue's mapping rules (`mapping_scheme_id`, `mapping_scheme_name`, `mappingSchemeId`). |
| **source** | Call-sign list (`source` / `primary_source`); `original_source` on the top candidate. |
| **raw_record** | The upstream diagnostics payload containing the record, `config`, `additionalMetadata` (`raw_record.record`). |
| **raw_candidates** | Candidates from the upstream matching service before parsing; `topCandidates` is the shortlist in diagnostics. |

✅

```python
class RecordData(BaseModel):
    record_id: str        # source id; also the Kafka key
    source: str           # call-sign list
```

❌

```python
class IncomingRecord(BaseModel):   # a second name for the same model
    raw_id: str                    # a third name for record_id
```

Ask yourself: is this a new concept or a new spelling of an old one? What breaks if the Kafka key is not the `record_id` — who relies on that ordering or partitioning?

## Identifiers and hierarchy

| Term | Meaning |
| --- | --- |
| **canonical id** | Program id on the canonical side: a 2-char prefix + digits, e.g. `EP012345678901`, `SH032189920000`, `MV...`, `TE...`. Prefix = program type: `EP` episode, `SH` show/series, `MV` movie, `TE` title. |
| **show number** | `canonical_id[2:-4]` — the digits between the 2-char prefix and the 4-char suffix; matches `EP` records to a show (`_canonical_id_utils`). |
| **root number** | Strip the 2-char prefix, 4-char suffix and leading zeros from a canonical id — the language-independent identity used by the cross-map. |
| **parent id / program id** | Parent program id (the show's program id); `parent_root_id`, `parent_canonical_id`, `parentRootId`, `parentLeafId`. |
| **program id / pid** | Program id for an episode or movie under a parent id; `parentProgramId`, `programId`. |
| **root / parent** | `root_id` / `rootId` (the cross-map set root), `parent_id` (`SH...`), `parent_or_child` (1 child, 0 parent), `root_prefix` (`SH`/`EP`). |
| **canonical_ids** | `CanonicalIdRecord` list on a candidate: `parent_or_child`, `dlang`, `elang`, `tlang`, `parent_id`, `canonical_id`. |

Reuse the existing identifier type and helper; do not define a second one that looks the same.

✅

```python
ids = [CanonicalIdRecord(
    canonical_id=c.canonical_id, parent_or_child=1, dlang=c.dlang,
)]
root = root_number(canonical_id)   # the existing helper
```

❌

```python
ids = [{"id": c.canonical_id, "is_child": True}]   # new shape, new keys
root = canonical_id[2:].lstrip("0")   # second root implementation; drops the 4-char suffix
```

Ask yourself: does the cross-map expect a root number or a full canonical id — and what goes wrong if I send the other one? If a new prefix lands, how many places compute the show number and the root number?

## Languages and dates

| Term | Meaning |
| --- | --- |
| **dlang** | Description language code (int); compared against `preferred_version_mapping_languages` (`["en", "en-AU"]`). |
| **tlang** | Title language code. |
| **elang** | Episode language code (`-1` when absent). |
| **preferred_version_mapping_languages** | The catalog's preferred description languages, from `raw_record.config`. |
| **original air date (OAD)** | When the program originally aired: `originalAirDate`, `original_air_date`. |
| **earliest list date (ELD)** | Nullable date used for date alignment; `eld` in contextual matching; `earliest_list_date` on the record. |
| **seasonNum / seasonEpisodeNum** | Season and episode numbers; `-1` sentinel means "not present". |
| **releaseYear / runtimeDuration** | Year of release (int) and duration `HH:MM:SS` / minutes. |

✅

```python
# dlang is an int code; compare against the catalog's preferred list.
if record.dlang in catalog.preferred_version_mapping_languages:
    ...

# elang uses a sentinel when the episode has no language.
if candidate.elang == ELANG_ABSENT:   # ELANG_ABSENT = -1
    ...
```

❌

```python
if record.dlang == "en":    # dlang is an int; never matches
    ...
if candidate.elang is None: # "absent" is -1, not None
    ...
```

Ask yourself: is `-1` a real value or a sentinel — and does the other service treat it the same way? What happens when the record's language is not in the preferred list? Is the earliest list date nullable in the DB too, or only here?

## Candidates and decisions

| Term | Meaning |
| --- | --- |
| **candidate** | A proposed match (`Candidate`): `canonical_id`, `confidence`, `match_type`, `candidate_type`, `verification_reason`, `simple_reasoning`. |
| **candidate_type** | `NORMAL`, `UPSTREAM_VERIFIED`, `VERIFIED`, `UNSUPPORTED_VERIFIED`. Promotion only ever goes to `VERIFIED`. |
| **match_type** | How it was matched: `cross-map`, `llm-rule`, `llm-rule-simple-ep`, `rule-based`, `synonym`, `episode-family match`. |
| **UPSTREAM_VERIFIED / VERIFIED** | Candidate already marked by the upstream matching service / promoted after verification. Never set by a guardrail (guardrails run last). |
| **guardrail** | A finalization handler (`@register_guardrail`) that can demote, restore `original_payload`, or mark `UNSUPPORTED_VERIFIED` and record `guardrail_rejection`. |
| **must-match** | A catalog-scoped rule that can drop candidates before fast paths (`must-match-rules`, `MustMatchHandler`). |
| **synonym match** | High-confidence (≥90%) match from `parentSynonymCanonicalIds` records; `SynonymMatchHandler`. |
| **rule-based match** | Deterministic metadata rules: title+season+episode, or OAD + (title or season+episode); `RuleBasedMatcherHandler`. |
| **simple pattern** | `EP` candidate whose show number matches a parent synonym `EP` record → `ProgramMatchConsolidated` DSPy check; `SimplePatternMatchingHandler`. |
| **episode-family match** | LLM gate on a `VERIFIED` candidate with `matchType` `episode-family match`; confirm → `STOP`, reject → demote to `NORMAL`. |
| **cross-map** | Version mappings across schemes (`cross_map_statistics`, `cross_map_catalog_schemes`, `cross_map_agreements`, `crossMapMetadata` with `leafRecordId`, `rootId`, `rootPrefix`). `CrossMapHandler` is the last resort. |
| **create decision** | Creating a new core entity: `CREATE` / `NO_CREATE`, `creation_params` (`program_id` null → new program under `parent_id`; `program_id` set → new canonical id under that program), `CreateDecisionContext`, `programCreatePayload`, `EpisodeCreateRequest` / `ShowCreateRequest` / `MovieCreateRequest`. |
| **create-decision API** | `POST /v1/match` with the raw record → `decision` in {match, abstain, create}; the source of truth for a create. |
| **skip_verifier** | The upstream matching service's flag that it resolved the record deterministically; the verifier chain stops and leaves candidates as produced. |

Compare enum values, not raw strings; the string is the serialized form, not the contract.

✅

```python
if candidate.candidate_type is CandidateType.VERIFIED:
    ...
```

❌

```python
if candidate.candidate_type == "verified":   # wrong case; never true
    ...
if candidate.candidate_type == "VERIFIED":   # raw string; a new enum value breaks this silently
    ...
```

Do not copy a rule that another service owns; call it.

✅

```python
# The create-decision API owns the create rules.
decision = create_decision_client.match(raw_record)
```

❌

```python
# A local copy of the create rules drifts the next time the API changes.
if candidate.confidence >= 0.9 and candidate.match_type == MatchType.RULE_BASED:
    create(...)
```

Ask yourself: who owns this decision — the verifier service, the upstream matching service, or the create-decision API? What does the caller see when a guardrail demotes a candidate and `original_payload` is not restored? If a new `candidate_type` lands, what breaks first: the enum comparison or the guardrail?

## Pipeline, evidence and scoring

| Term | Meaning |
| --- | --- |
| **pipeline context** | `PipelineContext`: `trace_id`, `original_payload`, `payload`, `errors`, `decision_path`, `guardrail_rejection`, `create_decision`, `s3_bucket`, `s3_key`, `log`. |
| **processing / finalization chain** | The early-stop handlers vs the always-run tail (recovery → enrichment → guardrails → Firehose → publish → S3 delete). |
| **handler / `_execute`** | One step in the chain; returns `handle_next(context)` or `PipelineState.STOP`. |
| **source of truth** | The repo that owns a decision: the upstream matching service for `skip_verifier`, the create-decision API for a create. |
| **Fellegi-Sunter** | Probabilistic record-linkage scoring for candidate pairs (`fellegi_sunter.py`). |
| **bitmap / bitmap history** | The canonical presence bitstring for a record (`bitmap.py`, `bitmap_history`, `get_llr_batch`, `get_field_summary`); Postgres-backed history of bitmap snapshots. |
| **parent-id trust engine / consensus** | How a parent id is chosen: `parent_id_trust_engine`, `parent_id_consensus`, `voting_consensus`, `vc_consensus`, `probable_match`. |
| **evidence store** | Retrieval evidence in OpenSearch: raw responses, ground truth, `/evidence` boosted query, `/evidence/cascade` 4-tier relaxation; `EvidenceStore` protocol. |
| **response ETL** | Response JSONL → SQS → manifest → Glue → Iceberg/S3 Table (latest + oldest by `record_id`). |
| **reference data / programs index** | Reference data loaded into OpenSearch (`seed/programs/finals`), `programs_<date>` index. |
| **firehose audit** | The audit record (decision path, guardrail rejection, `simple_reasoning`, `create_decision_api_decision`) that must never reach Kafka. |
| **golden set** | A curated, labelled set of records and expected decisions; every scoring or match-type change is measured against it before merge. |

Name the field and describe it in the schema; a field with no description is a field two people will read differently.

✅

```python
class GuardrailResult(BaseModel):
    guardrail_rejection: str | None = Field(
        default=None,
        description=(
            "Set when a guardrail rejects or demotes a candidate; "
            "read by the firehose audit record."
        ),
    )
```

❌

```python
class GuardrailResult(BaseModel):
    gr: str | None = None   # unknown field in the audit; no description says what it means
```

Ask yourself: what does the caller see when this handler returns `PipelineState.STOP` — is the audit record still written? What would disprove that the evidence store's boosted query beats the cascade? What breaks first at 10x candidate volume: the scorer, the bitmap history, or the response ETL? Which of these terms appears in the firehose audit and must not be renamed silently?

## Services and edges

| Term | Meaning |
| --- | --- |
| **upstream matching service** | Source of the candidate contract, `raw_candidates`, `skip_verifier`, and the original payload; owns the matching decision when `skip_verifier` is set. |
| **verifier service** | This pipeline: parses candidates, runs handlers and guardrails, owns the verification decision. |
| **create-decision API** | `POST /v1/match` with the raw record → `decision` in {match, abstain, create}; owns the create rules. |
| **contextual matcher** | Retrieval side: evidence store queries, `/evidence`, `/evidence/cascade`, golden-set scoring. |
| **model gateway** | An internal endpoint exposing an OpenAI-compatible API so the LLM checks can call the model provider. |
| **evidence store** | The OpenSearch index holding raw responses, ground truth and indexed evidence. |
| **primary client** | The main caller; `ALLOWED_CLIENTS` allowlist, `match-requests` bucket, output prefix. |
| **shadow client** | A second caller that receives the same traffic for comparison; the `shadow` output path. |
| **per-environment AWS accounts** | dev, staging, prod — one group space and one Vault role per environment. |

If a rule belongs to an edge, name the service that owns it in the comment and call that service.

✅

```python
# skip_verifier is the upstream matching service's decision; we just honour the flag.
if payload.skip_verifier:
    return handle_next(context)
```

❌

```python
# Re-deriving the upstream decision from confidence here
# gives two sources of truth for the same fact.
if payload.confidence > 0.95:
    ...
```

Ask yourself: which service owns this concept — and is there a call I should make instead of a rule I should copy? Does `skip_verifier` come from the upstream matching service or from this one? If the model gateway changes its endpoint shape, who has to change with it?

## How to adapt this to another stack or domain

The tables change; the invariant does not: one concept, one canonical name, one owning repo, and every layer spelling derived from it. For payments, replace the concept groups with payment intent, merchant, settlement, refund and ledger entry; for search, with document, index, query and ranking feature; for an ML feature store, with feature, feature view, entity key and training set. In Go or Java, keep the same canonical names in `struct`/`record` fields and in JSON tags, and document the casing convention at the top of the file. On-prem queues and other clouds change the edges (the broker, the object store, the index), not the names in the middle. Add a term when a new concept enters the code or when a rename lands; delete a term when the type is deleted or only lives in a migration that no code reads. Keep one glossary per bounded context — if the same word means two things in two domains, that is two tables, not one row.

Ask yourself: if I change the language or the broker, which column of every table still has to stay the same? Which term here would a search team read differently, and does the table say which meaning this repo uses?

## Pushback

- Two names for the same concept — pick one, update the glossary in the same MR, and keep the old name only as a migration alias with a removal date.
- A term that appears only in a doc and not in code — either the code is wrong or the doc is; a glossary row is not a substitute for a type.
- An invented spelling — if the owning repo has a name, use it; do not normalise it to your taste in a second place.
- A stale glossary entry — a term that no longer exists teaches the team to distrust the whole file, so delete it with the rename.
- A concept declared in two services — name the owner; the other service is a client, not a second definition.
- A glossary row that explains behaviour instead of identity — behaviour belongs in the code and its tests.

Ask yourself: if two services name the same concept differently, which one changes — and is the rename in the same MR as the glossary row? Would a reader who only opens this file be able to tell which service owns each term?

## Checklist

- [ ] Every term I added or used matches the owning repo's spelling (snake_case in Python, camelCase in JSON).
- [ ] Every new term has a row in the right concept table, with a one-line meaning.
- [ ] The row names the owning repo or service.
- [ ] Synonyms I rejected are listed (or there is an explicit note that there are none).
- [ ] The enum values are named (e.g. `candidate_type`, `match_type`), not raw strings.
- [ ] The sentinels (`-1` for `elang`, season/episode) are documented where they are used.
- [ ] The field description in the schema matches the glossary row.
- [ ] The glossary change is in the same MR/PR as the rename.
- [ ] The terms are in `grep`-able form; no company, product or personal names are in the file.
- [ ] Stale rows for deleted types are removed, not left behind.

## Related skills

| Skill | When to load it |
| --- | --- |
| `principal-software-engineer:playbook` | The overall review and delivery habits this glossary serves. |
| `principal-software-engineer:coding` | Naming, types and schema changes that this glossary pins down. |
| `principal-software-engineer:system-design` | Where the services and edges in these tables meet. |
| `principal-software-engineer:testing` | Golden sets and tests that assert the named values. |
| `principal-software-engineer:code-review` | Reviewing a rename or a new term in a diff. |
| `principal-software-engineer:observability` | Metric dimensions (`catalog`, `match_type`) and audit records. |
| `principal-software-engineer:infrastructure` | Per-environment accounts, buckets and Vault roles named here. |
| `principal-software-engineer:llm-verification` | LLM checks behind `episode-family match` and `llm-rule`. |
| `principal-software-engineer:delivery` | Shipping a rename and its glossary change together. |
