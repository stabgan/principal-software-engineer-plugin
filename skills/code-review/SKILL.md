---
name: code-review
description: Use when reviewing a merge request or pull request, or writing review comments on ownership, tests, sequencing and edge cases.
---

# Review the way a principal engineer reviews

## The principle

A good review is a short series of questions that leave the author and the
reader with a better change — not a list of demands. Ask about the intent,
ownership and failure modes first, then approve quickly when the answer is fine.

**Why it matters:** a review that only says "fix this" or "LGTM" teaches nothing
and hides the questions that matter later. The cost shows up in production: a
rule implemented twice, a test that mocks the thing it claims to test, a
guardrail that runs last and can no longer set the state it owns, an autoscaler
configured from a guess. A question-first review surfaces those before merge,
and its permanent record is useful to the next person reading the diff.

**Ask yourself:** if this change broke tomorrow, what would the review record
tell the person on call?

## How a review runs

1. Read the diff for **intent and ownership** first: is the logic in the repo
   that owns it? Is there a second copy? Look at the change as a whole before
   reading line by line.
2. Ask for the **right base branch** if the MR is stacked on the wrong one:
   "Please use your team's documented base branch (example: development)."
3. Ask for **tests around the change** — if they are missing, that is the
   comment. If existing tests break because the change moves an edge of the
   graph, say that is fine and ask for the update.
4. Look at the **edge cases**: nulls, missing fields, empty lists, unknown
   codes, wrong shapes, new fields arriving, malformed optional fields.
5. Look at **sequencing** in chains: will anything run after this that changes
   the answer, demotes a candidate, or overwrites the state? Check the order
   against the single source in `principal-software-engineer:system-design`.
6. Check **design consistency**: does it follow the existing pipeline/chain
   pattern and the guardrails already in place, or is it a special case?
7. Check whether **monitoring and documentation** moved with the change:
   dashboards, panels, alerts, chart versions, runbooks.
8. **Approve quickly** when it is fine — short, friendly, often with an
   em-dash or a thumbs-up. If a change is superseded, close it in favour of
   the newer MR instead of reviewing it.

Mark the MR ready after pushing follow-ups, enable auto-merge once checks pass,
then accept. Close your own duplicate MRs in favour of the newer one. Request
review from the owners of the touched area, not from whoever happens to be
online.

A review is not a line-by-line spell check. Skim the whole diff once for
intent, then read the branch that changed. When the diff is large, ask for a
split or a summary before reading every line; when the description is empty,
ask for the problem and the expected behaviour. If the change is a pure move
or rename, say so and spend the review on what actually changed.

**Ask yourself:** if I could only ask one question about this diff, what would
make the author stop and think — and would that question have been cheaper to
ask now than to answer in production?

## Review comment scenarios — good and bad

Each good comment is a question, the reason, a concrete alternative, and "I'm
fine either way". Each bad comment is a demand with no reason, a vague "can you
fix this?", or an approval that skips the question. Use the scenario that
matches the risk in the diff — not all of them at once.

**Ask yourself:** which of these categories does the risk of this diff actually
sit in — ownership, tests, base branch, sequencing, source of truth, edge
cases, blast radius, limits, evidence, scope, or approvals — and why did my
first comment land somewhere else?

### Ownership

✅ "Can we centralise the `skip_validation` logic in the owning service? Since
the owning service is the single source of truth for this behaviour, we should
encapsulate the logic there. Otherwise a new scheme will need updating at
multiple touchpoints. I'm fine either way, but I'd prefer the single source."

❌ "Move this logic to the owning service." (No reason; the author cannot tell
whether a second copy is acceptable or what else changes.)

**Ask yourself:** who else has to change when a new scheme lands — and if the
answer is more than one repo, is the rule in the wrong place?

### Tests

✅ "Does the test cover the branch the change adds? I see the happy path only
— could we assert the metrics and the reason on the failure branch too? If the
fixture is hard to reach, say so and I'll take it as a follow-up."

❌ "Add tests." (Does not say what behaviour or what branch; the author will
add a test that passes regardless.)

For a failing golden-set check, follow the rule in
`principal-software-engineer:playbook`.

**Ask yourself:** does the test pin the exact contract — metrics, arguments,
decision path and reason — or only the happy path?

### Base branch

✅ "This looks based on the feature branch rather than your team's documented
base branch (example: development) — can we rebase onto it so the diff is only
your change? Then I can review it properly."

❌ "Wrong base branch." (No branch named; the author has to guess.)

**Ask yourself:** is the base branch right, and is this one behaviour in one
MR?

### Sequencing and chain order

✅ "Guardrails run last, so nothing will set the final state later. Should the
guardrail run before the verifier, or should it be the thing that clears the
state? I'm fine either way, as long as the order is explicit."

❌ "This won't work." (No sequence named and no reason; the author cannot see
which step is out of order.)

Moving a cross-map handler after the LLM, or a synonym match before another
deterministic layer, is a real design decision — ask what the order is in
`principal-software-engineer:system-design` and why.

**Ask yourself:** can a deterministic layer steal work from a more precise
later one, or vice versa — and what does the caller see when this fails?

### Source of truth stop

✅ "The owning service is the source of truth for this decision, so no matcher
runs afterwards. If a non-authoritative component can change the outcome or
demote a valid candidate on failure, could we stop at the owner instead?"

❌ "This shouldn't run after that." (Does not say which component owns the
decision or why a later step is wrong.)

**Ask yourself:** what would disprove the assumption that this layer is the one
that should win?

### Edge cases: malformed optional fields

✅ "What does this do when the optional field is present but malformed? The
code treats a bad id as 'create a new record'. Should a malformed block
invalidate the whole record instead? A test would pin it either way."

❌ "Handle nulls." (Does not say which field, which branch, or what the correct
result is.)

An infra failure must not change user-visible state: stop without changing
candidates, log and emit a metric. Ask what the caller sees when this fails —
and would the change make that failure silent?

**Ask yourself:** is a present-but-malformed optional field silently treated as
the default, and is the failure path visible?

### Blast radius: scoped rules

✅ "This stop list applies to every catalog. Could it be scoped to the
catalogs that need it, so a fix for one cannot alter others? A per-tenant rule
is easier to reason about."

❌ "Change the global list." (No scope named, no reason; a fix for one tenant
becomes a rule for all.)

**Ask yourself:** where does this rule live — globally or for the catalog or
tenant it belongs to?

### Limits, retries and O(N)

✅ "This makes O(N) HTTP calls where N can be large, which risks a Lambda
timeout. Could we sort and slice before the calls and bound retries (for
example 3 attempts with backoff)? Let's measure at the expected size."

❌ "This is too slow." (No size, no limit, no measurement; the author cannot
tell what to change.)

**Ask yourself:** is the O(N) path checked against the platform limit, and are
timeouts and retries bounded?

### Observability and measured evidence

✅ "How did you land on this autoscaling value? We should first load test and
get some metrics before defining this. Could we put the number behind a
follow-up MR once we have the table, the sample size and the limits of the
evidence?"

❌ "Remove the autoscaling config." (No numbers and no alternative; the author
cannot tell what evidence would change the reviewer's mind.)

Ask for the table, the sample size and the limits of the evidence — for
example, a few hundred samples, a baseline and a candidate (illustrative
figures). Ask whether the mapping was tuned on the same sample, and state any
baseline shift. Also check that dashboards, alerts, docs and chart versions
moved with the change, and that the change deletes what it makes dead (an old
endpoint, alarms and variables go together when a new one arrives; revert over
defensive layering when an audit changes the contract).

**Ask yourself:** what evidence would change my mind — and is the author
showing it, or arguing?

### Scope and splitting

✅ "If we move this list from a CSV to a dict in the owning module, the test
gets cleaner and we have one source to maintain — then
`@pytest.mark.parametrize` over the items. Also, shouldn't we test every
case? I think that would be a better path."

❌ "This is too many changes." (Vague; the author cannot tell which part to
split or why.)

✅ "This MR fixes the ordering and the new field together. Could we split the
ordering fix into its own MR so it can land first? Then the field change is one
behaviour in one MR."

❌ "Please split this." (No split boundary and no reason; the author picks a
random cut.)

**Ask yourself:** is there one behaviour per MR, and can the work be deferred
to a focused follow-up?

### Approvals

✅ "LGTM! The guardrail order is clear now and the tests cover the failure
branch. Testing on dev passes."

❌ "LGTM" left on a diff that still has an open question about the base
branch — the approval hides the question and the change merges unresolved.

**Ask yourself:** does my comment tell the author what would make me say
"LGTM!" — and if I paste it into an unfamiliar service, does it still say what
to change and why?

## Voice and follow-ups

Keep the shape: question, reason, concrete alternative, and an offer to accept
either way. Paraphrase these for the diff; do not copy them.

- Short agreement: "Noted, will update." / "Noted, will bump to latest." /
  "Closed in favour of the newer MR."
- Deferral: "Can we take that as a follow-up on a more focused MR?" / "Fine to
  defer until we have the numbers."
- An offer either way: "I'm fine with either option." / "Either way works for
  me."
- Clarify a choice: "Did you mean X or Y here — what should the caller see
  when the field is missing?" / "Which branch does this fall back to?"
- Acknowledge a question: "Good question — let's check before merging." /
  "Noted; I'll look at the ordering in the next pass."
- Accept politely: "LGTM!" / "Looks good to me." / "All set!" / "Looks good!"
  — only when no question is open.

**Ask yourself:** which of these comments are questions I can ask before the
author pushes a fix, and which are better left as a follow-up on the next MR?

## Signals in the diff

Read these before writing a comment; they tell you which scenario above the
diff belongs to.

- **A move or rename** — check it is a pure move: no behaviour change, no lost
  callers, ownership still in the owning repo. If it is not pure, review the
  change, not the move.
- **A contract change** — a request or response field, an error code, an event
  schema, a default value. Find every consumer inside and outside the repo; the
  diff should update them, or the change is breaking.
- **A new dependency or config** — pinned version, permission scope, env-var
  default, flag name. An unpinned dependency or a widened permission is a
  question, not a nit.
- **A migration or backfill** — is it reversible, idempotent, and safe to run
  twice? Is there a rollback path and a dry run? Ask before it ships.
- **A feature flag** — default off or on, and who removes it once the feature
  lands? A flag with no removal owner is dead code waiting to happen.
- **A deletion** — does the diff remove the now-dead callers, imports, config,
  alarms and endpoints, or only the one file? Ask for the whole removal.
- **A test diff** — new tests should sit next to the new branch; an edited
  fixture needs a reason in the description; a deleted test needs a replacement
  or a pointer to where the behaviour moved.
- **An infra or CI diff** — IAM, timeouts, memory, alarms, chart versions,
  pipeline steps. Check they match the code change and the load-test numbers.
- **A docs diff** — runbook, API doc, changelog, diagram. If the change
  changes behaviour, the docs move in the same MR or the next one is named.

**Ask yourself:** which signal in this diff is the one that would hurt in
production if I missed it?

## Replying and re-reviewing

- Reply to each question directly: answer it, or push back with a reason and
  an alternative. Do not resolve an open thread silently.
- When re-reviewing, read what changed since the last revision — not the whole
  diff again. Check the open questions first and answer or resolve them.
- If the scope, base branch or behaviour changed, re-read intent and ownership
  before approving; the earlier approval no longer applies.
- Do not add new non-blocking nits on re-review; keep the thread to what
  blocks. A follow-up MR is fine when the change is otherwise good.
- Once no question is open and the checks pass, approve with "LGTM!" and let
  auto-merge finish the job.

**Ask yourself:** what did the author change since my last comment, and which
question is still unanswered?

## How to adapt this to another stack

- **GitHub PR review** — "request changes" is a thread of questions, not a
  verdict on the person. Use a single review with a few threaded questions;
  keep "Approve" for when no question is open. Resolve threads as the author
  answers.
- **Gerrit** — one question per comment, with the file:line, and put the
  alternative in the same message; do not use the score to carry an argument.
- **Different org conventions** — keep the question-first shape even where the
  house style is terse: a one-line question plus a reason beats a bare "nit".
  Match the base branch, labels, and approval vocabulary the team documents
  (for example `development`, or the trunk).
- **Non-Python codebases** — the examples carry over: point at the owning
  module (package, crate, Go package), the test that should fail first, and
  the exact identifier. Replace `pytest.mark.parametrize` with the table-test
  idiom of the language.

The invariants behind the examples are stack-neutral; see the playbook's
non-negotiables for the general rule and
`principal-software-engineer:observability` for metrics and dashboards adapted
to other clouds.

**Ask yourself:** which part of this advice is a property of the code, and
which is just the tool I happen to use? Keep the property.

## Pushback

A principal engineer pushes back, explicitly and concretely, on:

- A rule implemented in two places — "who owns this rule, and what happens
  when a new scheme lands?"
- A change with no tests around the new branch, or a test that mocks the thing
  it claims to test.
- Sizing, limits, autoscaling, or timeouts chosen before a load test and
  before the metrics exist.
- An infra failure path that changes candidates or user-visible state.
- A malformed optional field silently treated as the default.
- A global rule where a catalog-scoped or tenant-scoped rule belongs.
- O(N) calls against a platform limit left unbounded.
- A failing data check fixed in the data instead of the code — see the
  golden-set rule in `principal-software-engineer:playbook`.
- Monitoring, dashboards, or chart versions left behind by the change.
- "We'll update the docs later" — if the code is the docs, update the docs.
- Superlatives without evidence — "faster" without the table and its limits.
- An approval while a question is still open.

**Ask yourself:** what evidence would change my mind — and is the author
showing it, or arguing?

## Checklist

- [ ] I read the diff for intent and ownership before the lines.
- [ ] The logic lives in the repo that owns the rule; no second copy.
- [ ] The base branch is your team's documented one (example: development),
      and the diff is only this change.
- [ ] Tests cover the new branch and the exact contract and update the tests
      the change breaks.
- [ ] Edge cases are handled: nulls, empty lists, unknown codes, new fields,
      malformed optional fields.
- [ ] Sequencing holds: nothing later can flip the decision or demote a
      candidate.
- [ ] The design matches the existing pipeline/chain pattern and guardrails.
- [ ] Infra failure does not change user-visible state; it logs and emits a
      metric.
- [ ] O(N) and timeouts are checked against the platform limits; retries are
      bounded.
- [ ] The change deletes what it makes dead.
- [ ] Dashboards, alerts, docs and chart versions match the change.
- [ ] Behaviour is right-sized to measurements, not guesses.
- [ ] The tables, sample sizes and limits of the evidence are stated.
- [ ] No approval while a question is open — ask, then approve with "LGTM!"

## Related skills

| Skill | Use it for |
| --- | --- |
| `principal-software-engineer:playbook` | the review habits and how they fit together |
| `principal-software-engineer:coding` | the code conventions the diff is held to |
| `principal-software-engineer:testing` | what the tests around the change should pin |
| `principal-software-engineer:system-design` | the pipeline/chain shape the change extends |
| `principal-software-engineer:observability` | the metrics, panels and alerts to ask for |
| `principal-software-engineer:infrastructure` | load-test numbers, limits and autoscaling |
| `principal-software-engineer:delivery` | merge order, base branches and MR splitting |
| `principal-software-engineer:llm-verification` | evaluating a prompt or model change |
| `principal-software-engineer:domain-glossary` | the terms and states the comments name |
