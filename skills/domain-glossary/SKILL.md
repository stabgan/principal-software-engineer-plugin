---
name: domain-glossary
description: Use when a domain term is unfamiliar or you need to build or update a team glossary for any stack.
---

# Domain glossary: one name per concept

## The principle

One concept gets one canonical name. Every layer spells that name its own way — `snake_case` in
Python, `camelCase` on the JSON wire, a column name in SQL, or whatever the layer uses — and every
reader can find the chosen spelling, the owning repo and the rejected synonyms in one place. The
glossary is the contract between the people who name things and the people who search for them.

## Why it matters

Without a glossary, every reader invents a synonym that looks plausible: `record_id` becomes
`sourceId`, `canonical_id` becomes `programId`, `UPSTREAM_VERIFIED` is compared against
`"verified"`. The code still runs, so nobody notices until a new teammate greps for the term and
finds nothing, one metric splits into two dimensions, a guardrail and a matcher disagree on a field,
or a lookup misses because one service sent `canonical_id` and the other sent `parent_id`. Naming
drift is silent; a glossary is how you notice it before a customer does.

**✅ Positive — one canonical name, one spelling per layer.**

```python
# Python uses snake_case; the JSON on the wire uses camelCase.
class RecordData(BaseModel):
    record_id: str
    canonical_id: str
    record_type: RecordType
```

```json
{"recordId": "rec-001", "canonicalId": "can-001", "recordType": "STANDARD"}
```

**❌ Negative — a second spelling of the same concept.**

```python
record.id                         # wrong layer: no such field on RecordData
record.canonicalID                # invented spelling; every grep for it misses
json.loads(body)["canonical_id"]  # wrong case on the wire -> KeyError in prod
```

Ask yourself: what will a new teammate type into search for this concept — and does the repo answer
with the same name? Which two layers disagree about this field's spelling right now?

## What every glossary row carries

A row is condensed, but complete. Each one names:

- **canonical term** — the single spelling used in prose and commit messages.
- **meaning** — one line describing what the concept is, not how it behaves.
- **per-layer spelling** — Python field, JSON field, SQL column, config key, or whatever each layer uses.
- **owning repo or service** — the one place a rename starts and a disagreement is settled.
- **enum values and sentinel rules** — real values, absent markers, nullability and case.
- **rejected synonyms** — the names that were considered and must not come back.
- **defining type or link** — where the type lives, so a search finds the code.

A glossary row is not a substitute for a type, a schema or a test. It tells the reader which one to
open. If two rows describe the same term, keep one and point the other table at it.

Ask yourself: if I read only this row, could I name the field in Python, in JSON and in SQL without
opening the repo? Could I tell which repo owns the rename?

## How to use the glossary

Use the exact spelling in the row, not a spelling you like better: the canonical term in prose and
commit messages, the per-layer spelling in each language, and the enum value wherever a flag lives.
A field named `canonical_id` in Python and `canonicalId` in JSON is one concept; `canonicalId` in
Python or `canonicalID` in JSON is a second concept nobody meant to create.

If a term you need is not in the glossary, do not guess and do not invent a spelling. Read the owning
repo or service named by the type, take its name, and add the row in the same change.

**✅ Positive — look the term up, then use the layer spelling.**

```python
# The row says record_id in Python, recordId on the wire.
record_id = body["recordId"]
```

**❌ Negative — guessing the name in one layer.**

```python
sourceId = body["recordId"]   # prose and code now use two names for one field
```

Ask yourself: if this term is missing from the glossary, which repo do you read before adding it?
Who settles the name when two services disagree?

## How to write your own glossary

Copy the shape below and change the rows. The rules that keep a glossary useful:

- One table per concept group, not one giant table. A reader arrives with a question about one part
  of the domain.
- One canonical spelling per concept, with the per-layer spelling in the row: Python field, JSON
  field, SQL column, config key, whatever each layer uses.
- Name the owning repo or service. A term without an owner cannot be changed safely.
- List the synonyms you reject. The next reader needs to know they were considered and dropped.
- Name the enum values, not raw strings; the serialized form is not the contract.
- Write sentinel rules where they are used: which value means "absent", and whether the column is
  nullable.
- Describe the field in the schema and point at the row; a field with no description is a field two
  people will read differently.
- Link the row to the defining type, so a rename has an obvious place to start.
- Update the glossary in the same MR or PR as the rename. A stale glossary is worse than none,
  because people still trust it.
- Define each term exactly once. Other tables point to the row; they do not restate it.
- Keep the why to one line. If the name is good, the meaning is short.

**✅ Positive — a row a reader can act on.**

```markdown
| **canonical_id** | Resolved id on the canonical side. `canonical_id` in Python, `canonicalId` in JSON. Owner: create-decision API. Reject: programId, canonical key. |
```

**❌ Negative — a row that answers nothing.**

```markdown
| id | some id |
| Canonical ID | the canonical id |
```

Ask yourself: is this a new concept or a new spelling of an old one? If I rename this field
tomorrow, which rows and files change in the same MR? Which rejected synonym is most likely to creep
back?

## Example glossary

The tables and pairs below are a **worked example** from a record-matching pipeline. They exist to
show the shape of a glossary, and the vocabulary is deliberately neutral — replace every term with
the names of your own domain. Each term appears in exactly one table; another section that needs it
points back here.

### Records and identifiers

| Term | Meaning and layer spellings | Owner | Reject |
| --- | --- | --- | --- |
| **record** | One incoming item to match to a canonical record: `title`, `source`, `metadata`, dates and languages. `record` in Python and JSON. | verifier service | item, entry |
| **RecordData** | The typed payload for a record: `record_id`, `record_type`, `title`, `source`, `metadata`. `RecordData` in Python and JSON. | verifier service | IncomingRecord, Record |
| **record_id** | The record's id from the source system; also the message key. `record_id` in Python, `recordId` in JSON. | verifier service | sourceId, uid |
| **external_id** | The source system's own id for the item; never the canonical id. `external_id` in Python, `externalId` in JSON. | upstream matching service | remote key |
| **canonical_id** | The resolved id on the canonical side, opaque to callers. `canonical_id` in Python, `canonicalId` in JSON. | create-decision API | programId, canonical key |
| **parent_id** | The id of the parent program that owns a canonical id. `parent_id` in Python, `parentId` in JSON. | create-decision API | root id, group id |
| **program_id** | The id of the program a canonical record belongs to. `program_id` in Python, `programId` in JSON. | create-decision API | owner id, owner ref |
| **record_type** | The kind of record (`RecordType` enum), used to pick a matching path. `record_type` in Python, `recordType` in JSON. | verifier service | kind, category |
| **title** | The display title of the record. `title` in Python and JSON. | verifier service | name, label |
| **source** | The ingestion source the record came from. `source` in Python and JSON. | verifier service | origin, feed |
| **metadata** | Free-form source payload attached to a record; never parsed for identity. `metadata` in Python and JSON. | verifier service | extras, raw |
| **published_on** | When the record was first published; nullable date. `published_on` in Python, `publishedOn` in JSON. | verifier service | release date |
| **earliest_seen_on** | The earliest date the record was observed; nullable, used for ordering. `earliest_seen_on` in Python, `earliestSeenOn` in JSON. | verifier service | first seen, earliest date |
| **description_language** | Language code of the record's description. `description_language` in Python, `descriptionLanguage` in JSON. | contextual matcher | language, lang |
| **title_language** | Language code of the record's title. `title_language` in Python and on the wire (JSON). | contextual matcher | title lang |
| **episode_language** | Language code of a record's episode-specific text; nullable, with a documented absent sentinel. `episode_language` in Python and on the wire (JSON). | contextual matcher | episode lang |

`record_id` identifies the incoming record; `external_id` is the source system's id; `canonical_id`
is owned by the create-decision API; `parent_id` and `program_id` are its hierarchy. Do not
re-declare an identifier type; use the one defined by its owner.

**✅ Positive — construct the typed model with the recorded names.**

```python
record = RecordData(
    record_id=body["recordId"],
    external_id=body["externalId"],
    record_type=RecordType(body["recordType"]),
)
```

**❌ Negative — a second name for the model and for its key.**

```python
record = IncomingRecord(        # a second name for RecordData
    raw_id=body["recordId"],    # third name for record_id
)
```

Ask yourself: does the consumer expect `canonical_id`, `external_id` or `parent_id` here — and what
breaks if I send the wrong one? Which helper resolves the parent id, and how many places compute it
a second time?

**✅ Positive — resolve a relationship through the one helper that owns it.**

```python
parent = resolve_parent(canonical_id)   # maps canonical_id -> parent_id
```

**❌ Negative — a second implementation of the same relationship.**

```python
parent = canonical_id.rsplit("/", 1)[0]  # a new canonical format breaks this copy
```

Language and date fields are where sentinels hide. In this example `published_on` and
`earliest_seen_on` are nullable dates, while `episode_language` uses a documented absent sentinel.
Read the row and test for that value; never substitute one convention for the other.

**✅ Positive — test for the documented sentinel or null.**

```python
# The rows say which dates are nullable and which values are sentinels.
if record.published_on is None:
    ...
if candidate.episode_language == ABSENT_LANGUAGE:   # documented sentinel, never None
    ...
```

**❌ Negative — probing a value neither the row nor the database uses.**

```python
if record.earliest_seen_on == "":          # neither nullable nor a documented sentinel
    ...
if candidate.episode_language is None:     # the row says absent is a sentinel, not None
    ...
```

Ask yourself: is this date nullable in the database too, or only in this service? What does each
service do when the language is absent — sentinel or null?

### Candidates and decisions

| Term | Meaning and layer spellings | Owner | Reject |
| --- | --- | --- | --- |
| **candidate** | A proposed match between a record and a `canonical_id`. `candidate` in Python and JSON. | verifier service | suggestion, hit |
| **candidate_status** | Enum: `NORMAL`, `UPSTREAM_VERIFIED`, `VERIFIED`, `UNSUPPORTED_VERIFIED`; promotion only ever goes to `VERIFIED`. `candidate_status` in Python, `candidateStatus` in JSON. | verifier service | state, flag |
| **match_type** | Enum: `cross-map`, `llm-rule`, `rule-based`, `synonym`, `episode-family match`; how the candidate was produced. `match_type` in Python, `matchType` in JSON. | verifier service | method, strategy |
| **create decision** | `CREATE` or `NO_CREATE`, returned by the create-decision API; never inferred locally. `create_decision` in Python, `createDecision` in JSON. | create-decision API | create flag, action |
| **guardrail** | A finalization handler that can demote or restore a candidate before publish. `guardrail` in Python and JSON. | verifier service | filter, check |
| **golden set** | A curated, labeled set of records with expected decisions; every match-type or scoring change is measured on it first. `golden_set` in Python, `goldenSet` in JSON. | verifier service | sample set, test set |

Compare enum values, not raw strings; the string is the serialized form, not the contract.

**✅ Positive — compare against the enum member.**

```python
if candidate.candidate_status is CandidateStatus.VERIFIED:
    ...
```

**❌ Negative — a raw string that silently stops matching.**

```python
if candidate.candidate_status == "verified":   # wrong case; never true
if candidate.candidate_status == "VERIFIED":   # raw string; a new enum value breaks this
```

Do not copy a rule that another service owns; call it. The create-decision API owns the create
decision, and the upstream matching service owns the match decision.

**✅ Positive — call the create-decision API for the create decision.**

```python
# The create-decision API owns the create rule; call it.
decision = create_decision_client.decide(record)
```

**❌ Negative — a local copy of the create rule drifts.**

```python
if candidate.match_type is MatchType.RULE_BASED and candidate.confidence >= 0.9:
    create(record)
```

Ask yourself: if a new `candidate_status` or `match_type` value lands, what breaks first — the enum
comparison or a guardrail? Which service owns the create decision, and what happens if a caller
copies the rule?

### The audit record

| Term | Meaning and layer spellings | Owner | Reject |
| --- | --- | --- | --- |
| **audit record** | Immutable record of the match, guardrail and create decisions; every field name here must match the glossary row. `audit_record` in Python, `auditRecord` in JSON. | verifier service | log line, event |

Name the field and describe it in the schema; a field with no description is a field two people
will read differently.

**✅ Positive — the schema description matches the glossary row.**

```python
class RecordData(BaseModel):
    metadata: dict[str, str] = Field(
        default_factory=dict,
        description="Free-form source payload; never parsed for identity.",
    )
```

**❌ Negative — a rejected synonym and no description in the schema.**

```python
class RecordData(BaseModel):
    extras: dict[str, str] = Field(default_factory=dict)   # no description says what it means
```

Ask yourself: what does the audit record contain when a guardrail rejects a candidate? Which field
in the audit record is easiest to rename without a test noticing?

### Services and edges

| Term | Meaning and layer spellings | Owner | Reject |
| --- | --- | --- | --- |
| **upstream matching service** | Produces `candidate` rows and the original payload; owns the match decision when it marks a candidate `UPSTREAM_VERIFIED`. | upstream matching service | upstream service |
| **verifier service** | Parses candidates, runs guardrails, owns the verification decision and writes the audit record. | verifier service | pipeline service |
| **create-decision API** | Owns the create decision (`CREATE` / `NO_CREATE`) and the canonical ids (`canonical_id`, `parent_id`, `program_id`). | create-decision API | create service |
| **contextual matcher** | Retrieval side: queries the evidence store and scores the golden set. | contextual matcher | matcher service |
| **model gateway** | Internal endpoint exposing an OpenAI-compatible API for the LLM checks; owns the model-call contract. | model gateway | LLM proxy |
| **evidence store** | The index holding raw responses, ground truth and indexed evidence; reached through the contextual matcher. | evidence store | evidence cache |
| **primary client** | The main caller that sends records for matching. | primary client | main caller |
| **shadow client** | A second caller that receives the same traffic for comparison; never a source of truth. | shadow client | mirror client |

If a rule belongs to a service edge, name the owning service in the comment and call that service.

**✅ Positive — honour the status the upstream matching service set.**

```python
# The upstream matching service already resolved this candidate.
if candidate.candidate_status is CandidateStatus.UPSTREAM_VERIFIED:
    return handle_next(context)
```

**❌ Negative — re-deriving the same decision gives one status two owners.**

```python
if candidate.confidence > 0.95:
    candidate.candidate_status = CandidateStatus.VERIFIED
```

Ask yourself: which service owns this rule — the verifier service, the create-decision API, or the
upstream matching service? If the model gateway changes its endpoint shape, who has to change with
it? Which client — primary or shadow — sees a schema change first?

## How to adapt this to another stack

The tables change; the invariant does not: one concept, one canonical name, one owning repo, and
every layer spelling derived from it. The rules above — one row per concept, layer spellings, owner,
rejected synonyms, enum values, sentinel rules, field descriptions, same-MR update — carry to any
language, store or domain.

For payments, the concept groups become payment intent, merchant, settlement, refund and ledger
entry. For search, they become document, index, query and ranking feature. For an ML feature store,
they become feature, feature view, entity key and training set. In Go or Java, keep the canonical
names in `struct` or `record` fields and in JSON tags, and write the casing convention at the top of
the file. Moving to an on-prem queue or a different cloud changes the services and edges (the
broker, the object store, the index), not the names in the middle.

Add a row when a new concept enters the code or a rename lands; delete it when the type is deleted
or lives only in a migration no code reads. Keep one glossary per bounded context: if the same word
means two things in two domains, that is two tables and two owners, not one row.

Ask yourself: if I change the language or the message broker, which column of every table still has
to stay the same? Which term here would a team in another domain read differently, and does the row
say which meaning this repo uses?

## Pushback

- Two names for the same concept — pick one, update the glossary in the same MR, and keep the old
  name only as a migration alias with a removal date.
- A term that appears only in a doc and not in code — either the code is wrong or the doc is; a
  glossary row is not a substitute for a type.
- An invented spelling — if the owning repo has a name, use it; do not normalise it to your taste in
  a second place.
- A stale glossary row — a term that no longer exists teaches the team to distrust the whole file, so
  delete it with the rename.
- A concept declared in two services — name the owner; the other service is a client, not a second
  definition.
- A row that explains behaviour instead of identity — behaviour belongs in the code and its tests.
- A raw string where an enum exists — switch to the enum and add the value to the row.
- A rejected synonym that came back in a new MR — point at the row and fix the new name before merge.

Ask yourself: if two services name the same concept differently, which one changes — and is the
rename in the same MR as the glossary row? Would a reader who opens only this file know which
service owns each term?

## Checklist

- [ ] Every term I added or used matches the owning repo's spelling (layer casing from the row).
- [ ] Every new term has one row in the right concept table, with a one-line meaning.
- [ ] The row names the owning repo or service.
- [ ] Per-layer spellings are listed (Python `snake_case`, JSON `camelCase`, SQL column, or whatever the layer uses).
- [ ] Synonyms I rejected are listed (or there is an explicit note that there are none).
- [ ] The enum values are named (e.g. `candidate_status`, `match_type`), not raw strings.
- [ ] Sentinel rules and nullable fields are documented in the row where they are used.
- [ ] The field description in the schema matches the glossary row.
- [ ] The glossary change is in the same MR or PR as the rename.
- [ ] The terms are grep-able; no company, product or personal names are in the file.
- [ ] No term is defined in two tables; the surviving row links to its owner.
- [ ] Stale rows for deleted types are removed, not left behind.

## Related skills

The `principal-software-engineer:playbook` routing table is the single map of all ten skills. The
closest neighbours for this file:

| Skill | When to load it |
| --- | --- |
| `principal-software-engineer:coding` | Naming, types and schema changes that these rows pin down. |
| `principal-software-engineer:system-design` | Where the services and edges in the example glossary meet. |
| `principal-software-engineer:testing` | Golden sets and tests that assert the named values. |
| `principal-software-engineer:observability` | Metric dimensions (`canonical_id`, `match_type`) and audit records. |
| `principal-software-engineer:delivery` | Shipping a rename and its glossary change together. |
