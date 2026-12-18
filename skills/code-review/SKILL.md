---
name: code-review
description: Use when reviewing a merge request (MR) or pull request (PR), or when writing review comments: question-first comments on ownership, sequencing, tests and edge cases, asking for the right base branch, splitting focused MRs, asking for load-test numbers before autoscaling, closing duplicates in favour of the newer MR, and approving with "LGTM!" / "Looks good!" when it is fine. Load when reviewing a diff, replying to review comments, or deciding how to phrase a review question.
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
   "1.) Please use development as your base branch."
3. Ask for **tests around the change** — if they are missing, that is the
   comment. If existing tests break because the change moves an edge of the
   graph, say that is fine and ask for the update.
4. Look at the **edge cases**: nulls, missing fields, empty lists, unknown
   codes, wrong shapes, new fields arriving, malformed optional fields.
5. Look at **sequencing** in chains: will anything run after this that changes
   the answer, demotes a candidate, or overwrites the state?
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

**Ask yourself:** if I could only ask one question about this diff, what would
make the author stop and think — and would that question have been cheaper to
ask now than to answer in production?

## Comment bank

Rewrite these to fit the diff, but keep the shape: question, reason, concrete
alternative, and an offer to accept either way.

**Ownership / single source of truth**

- "Can we centralise the `skip_verification` logic in the owning service?
  Since the owning service is the single source of truth for this behaviour,
  we should encapsulate the logic there. Otherwise, adding a new scheme will
  require updating multiple touchpoints."
- "Is there a second place that decides this? I only see one copy here, but
  the repo that owns the rule already has a helper for it — can we call that
  instead?"
- "Who else has to change when a new scheme lands? If the answer is more than
  one repo, the rule is in the wrong place."

**Tests**

- "Please run the tests — you should see them fail, so you will need to update
  them. You should also include tests around your changes."
- "We should have some tests that cover this new code. This change will also
  break the current tests because we are moving the end of the graph (which is
  fine, we just need to update those tests)."
- "Should we split this workflow into its own function so the branch is
  testable?"
- "If the metrics are good or better than before, should we be saving off the
  DSPy module/program?"
- "Does the test cover the branch and the exact contract — the metrics, the
  args, the decision path and the reason — or only the happy path?"

✅ "A golden failure was fixed by adding that sample to training. That makes the
golden set a training set as well. Could we fix the feature instead, or keep
the sample out of training so the test can still detect the regression?"

❌ "Add this case to the training set so the test passes." (The test stops
being a test; the regression is now invisible to future runs.)

**Base branch**

- "1.) Please use development as your base branch."
- "This looks based on the wrong branch — can you rebase onto development so
  the diff is only your change?"

**Sequencing / correctness**

- "Guardrails run last, so nothing will set it to VERIFIED later."
- "Depends what you want to do here. We could remove those bad program ids
  from the list of candidates (and eventually get shown to the editor),
  however, manual maps can still map to the bad program ids in the primary
  client."
- "This is just saying that if we did not have a match and we had VERIFIED
  candidates, then we emit a no-match metric."
- "I thought we only wanted it for when we make a match with the LLM."
- "Can a deterministic layer steal work from a more precise later one, or vice
  versa? Ask what order the chain is in and why."

**Scope / behaviour**

- "If we move the languages from a CSV to a dict, then this gets cleaner and
  we would not have two separate lists to maintain. Then it would just be
  `@pytest.mark.parametrize("language_code,language_name",`
  `translation_only_languages.items())`. Also, shouldn't we be testing on all
  languages? I think that would be a better path."
- "Can you just move this into the utils `language.py` as a dict? I don't see
  why we need to load from a CSV. Call it `translation_only_languages` or
  something like that (independent of what cohort we are in)."
- "I was using this to ensure the translation was actually coming out
  correctly and we were not mocking the return — I'll remove it instead."
- "Does the change delete what it makes dead? Serverless endpoint, alarms and
  variables go together when the GPU endpoint arrives; revert over defensive
  layering when an audit changes the contract."

**Observability / right-sizing**

- "1. FWIW… our S3 write must be idempotent and our consumers know about
  this change (if they can accept duplicate messages)."
- "Have we experimented with the `max_poll_records` number? We have to wait
  for all messages to complete before moving on, which might introduce
  idling. We should at least have some metrics/logging around this."
- "Ensure dashboards are updated to split panels by `consumer_type`… Consider
  adding a dedicated translation panel using the
  `translation_request_duration_seconds` histogram."
- "The translation client creates a new `requests.post()` per call (no session
  reuse). Under high concurrency… this creates TCP connection churn. Consider
  using `requests.Session()` with connection pooling."
- "After load testing again… we should right-size our resources. For example,
  proofread may not need the exact same resources as translation."
- "How did you land on this for autoscaling? We should first load test and
  get some metrics before defining this."
- "Believe you need to update the chart version too."
- "I tend to write CloudWatch alarms once the app is more fleshed out. If
  that's okay we can defer to that work/task in a different MR?"
- "In previous development, I have used AWS Lambda Insights (layer) to help
  optimize the ideal settings. We can iterate over this once we do some
  development and testing."
- "I was debating to myself about that, but won't these go into different AWS
  accounts, so differentiating by environment will not be needed? I'm fine with
  adding environment either way."

**Decisions and follow-ups**

- "Closed in favour of the newer MR."
- "Noted, will update." / "Noted, will bump to latest."
- "Yes, will need to fill out once we know how to fill this in better."
- "We can do this, yes. I was leaving explicit so that the user knows their
  request parameter and value are wrong/being ignored."
- "This was just stubbed out for the initial commit. Once we land on an LLM we
  can update this. However, if we are leveraging the model gateway, we will
  not need this?"

**Approvals**

- "LGTM!" / "Looks good to me." / "All set!" / "Looks good!"
- "Testing on dev passes. The record is read and processed successfully
  (keeping the VERIFIED state)."

**Ask yourself:** which of these comments are questions I can ask before the
author has pushed a fix, and which are better left as a follow-up on the next
MR?

## Later review heuristics (2026)

- **Is this the right order in the chain?** Moving `CrossMapHandler` after the
  LLM, or the synonym match before the episode-family match, is a real design
  decision: "the LLM had better precision when it could still act". Ask
  whether a deterministic layer is stealing work from a more precise later
  one, or vice versa.
- **Is the source of truth deciding?** "The API is the source of truth for a
  create decision, so no matcher runs afterwards." If a non-authoritative
  component can change the outcome — or demote a valid candidate on failure —
  question it.
- **Is an infra failure changing user-visible state?** It must not: stop
  without changing candidates, log and emit a metric.
- **Does a malformed optional field silently mean the default?** "An optional
  field that is present but malformed (pid, season, episode) also invalidates
  the block, so a bad pid is never silently treated as 'create a new
  program'."
- **Is the blast radius scoped?** Catalog-specific stop lists (`{"cat-a",
  "cat-b"}`) rather than a global rule; a fix for one catalog that cannot
  alter others.
- **Did you check O(N) against Lambda limits?** "O(N) HTTP calls where N can
  be 500+, causing Lambda timeouts" leads to sorting and slicing before the
  calls; bound retries (503 only; 0.5s, 1.0s; 3 attempts).
- **Does the change delete what it makes dead?** Serverless endpoint, alarms
  and variables go together when the GPU endpoint arrives. "Revert over
  defensive layering" when an audit changes the contract.
- **Did you measure rather than argue?** Ask for the table (40 images, 30
  without background vs. the segmentation model) and the "limits of this
  evidence"; admit when a mapping was tuned on the same sample; state
  baseline shifts ("This moves the ADR 0001 baseline slightly").
- **Is a golden failure being fixed by adding that sample to training?** No.
  Ask what the general rule is instead.
- **Does the test cover the branch and the exact contract?** Exact metrics,
  args, decision path, reasons; named production fixtures.

**Ask yourself:** what does the caller see when this fails — and would the
change make that failure silent? What would disprove the assumption that the
deterministic layer is the one that should win?

## The questions behind every review

- Does this belong in the repo that owns the rule? Who else has to change
  when a new scheme lands?
- Does the change include tests around the new behaviour and update the tests
  it breaks?
- Does the sequence still hold — can anything later flip the decision?
- Is this matching the pipeline pattern, or a special case?
- What does it do with `None`, empty lists, new fields, unknown codes?
- Are the metrics low-cardinality, named by the convention, and tested?
- Do the dashboards, alerts, docs and chart versions match the change?
- Is the behaviour right-sized to measurements, not guesses?
- Is the base branch right; is this one behaviour in one MR?
- Can the work be deferred to its own task ("if that's okay to push for a
  more focused branch/task?")?
- What breaks first at 10x load — the calls, the queue, the timeout, or the
  platform limit?
- Who owns this rule — and how will they learn that a new case landed?

**Ask yourself:** which of these questions is *not* answered by the diff or the
MR description? That one is the review comment.

## Tone

- Lead with a question or observation in one sentence, then the reason and a
  concrete alternative or an offer to accept either way ("I'm fine with adding
  environment either way."). Polite, terse, first person: "I was debating…",
  "I thought…", "I'm not sure…".
- Use exact identifiers (`skip_verification`, `VERIFIED`, `parent_synonym_ids`)
  and the file:line position the comment is on.
- Short agreement: "Noted, will update.", "Closed in favour of the newer MR."
  No case-making when the author has decided and it is harmless.
- Prefer "can we…", "should we…", "would this…" over imperatives. Explain the
  why and let the reader decide. Avoid ALL CAPS and "MUST" except for the rare
  hard constraint.
- A little warmth is fine ("Or don't. It is your choice."), but no personal
  jokes or in-jokes.
- Do not approve with a comment when a question is open; ask first, approve
  once answered.

**Ask yourself:** does my comment tell the author what would make me say
"LGTM!"?

## Review comment patterns — good and bad

Each good comment is a question, the reason, a concrete alternative, and "I'm
fine either way". Each bad comment is a demand with no reason, a vague "can
you fix this?", or an approval that skips the question.

### Ownership

✅ "Can we centralise the `skip_verification` logic in the owning service?
Since the owning service is the single source of truth for this behaviour, we
should encapsulate it there. Otherwise a new scheme needs updating in multiple
touchpoints. I'm fine either way, but I'd prefer the single source."

❌ "Move this logic to the owning service." (No reason; the author cannot
tell whether a second copy is acceptable or what else changes.)

### Tests

✅ "Does the test cover the branch the change adds? I see the happy path only
— could we assert the metrics and the reason on the failure branch too? If the
fixture is hard to reach, say so and I'll take it as a follow-up."

❌ "Add tests." (Does not say what behaviour or what branch; the author will
add a test that passes regardless.)

### Base branch

✅ "This looks based on the feature branch rather than development — can we
rebase onto development so the diff is only your change? Then I can review it
properly."

❌ "Wrong base branch." (No branch named; author has to guess.)

### Sequencing

✅ "Guardrails run last, so nothing will set it to `VERIFIED` later. Should
the guardrail run before the verifier, or should it be the thing that clears
the state? I'm fine either way, as long as the order is explicit."

❌ "This won't work." (No sequence named and no reason; the author cannot see
which step is out of order.)

### Observability

✅ "How did you land on this autoscaling value? We should first load test and
get some metrics before defining this. Could we put the number behind a
follow-up MR once we have the table?"

❌ "Remove the autoscaling config." (No numbers and no alternative; the
author cannot tell what evidence would change the reviewer's mind.)

### Scope

✅ "If we move the languages from a CSV to a dict, this gets cleaner and we
would not have two lists to maintain — `translation_only_languages` in
`utils/language.py`, then `@pytest.mark.parametrize` over the items. Also,
shouldn't we be testing all languages? I think that would be a better path."

❌ "This is too many changes." (Vague; the author cannot tell which part to
split or why.)

✅ "This MR fixes the match ordering and the new field together. Could we
split the ordering fix into its own MR so it can land first? Then the field
change is one behaviour in one MR."

❌ "Please split this." (No split boundary and no reason; the author picks a
random cut.)

### Edge cases

✅ "What does this do when the optional field is present but malformed? The
code treats a bad pid as 'create a new program'. Should a malformed block
invalidate the whole record instead? A test would pin it either way."

❌ "Handle nulls." (Does not say which field, which branch, or what the
correct result is.)

### Approvals

✅ "LGTM! The guardrail order is clear now and the tests cover the failure
branch. Testing on dev passes."

❌ "LGTM" left on a diff that still has an open question about the base
branch — the approval hides the question and the change merges unresolved.

**Ask yourself:** if I paste this comment into a review of an unfamiliar
service, does it still say what to change and why? If not, it is too vague.

**Ask yourself:** which of the six categories does the risk of this diff
actually sit in — ownership, tests, base branch, sequencing, observability, or
scope — and why did my first comment land somewhere else?

## How to adapt this to another stack

- **GitHub PR review** — "request changes" is a thread of questions, not a
  verdict on the person. Use a single review with a few threaded questions;
  keep "Approve" for when no question is open. Resolve threads as the author
  answers.
- **Gerrit** — one question per comment, with the file:line, and put the
  alternative in the same message; do not use the score to carry an argument.
- **Different org conventions** — keep the question-first shape even where
  the house style is terse: a one-line question plus a reason beats a bare
  "nit". Match the branch names, labels, and approval vocabulary the team
  uses.
- **Non-Python codebases** — the examples carry over: point at the owning
  module (package, crate, Go package), the test that should fail first, and
  the exact identifier. Replace `pytest.mark.parametrize` with the table-test
  idiom of the language.
- **Platform differences** — the invariants survive the move: infr failure
  must not change user-visible state; a malformed optional field must not
  silently mean the default; the source of truth must decide; the blast
  radius must be scoped to the catalog/tenant it belongs to; O(N) against a
  limit is measured, not assumed.
- **Different cloud** — the observability items are the same in CloudWatch,
  Cloud Monitoring, or Prometheus: metric name, low cardinality, dashboard
  panel, alert, and chart/version match.

**Ask yourself:** which part of this advice is a property of the code, and
which is just the tool I happen to use? Keep the property.

## Pushback

A principal engineer pushes back, explicitly and concretely, on:

- A rule implemented in two places — "who owns this rule, and what happens
  when a new scheme lands?"
- A change with no tests around the new branch, or a test that mocks the
  thing it claims to test.
- Sizing, limits, autoscaling, or timeouts chosen before a load test and
  before the metrics exist.
- An infra failure path that changes candidates or user-visible state.
- A malformed optional field silently treated as the default.
- A global rule where a catalog-scoped or tenant-scoped rule belongs.
- O(N) calls against a Lambda or platform limit left unbounded.
- A golden failure "fixed" by adding that sample to training.
- Monitoring, dashboards, or chart versions left behind by the change.
- "We'll update the docs later" — if the code is the docs, update the docs.
- Superlatives without evidence — "faster" without the table and its limits.
- An approval while a question is still open.

**Ask yourself:** what evidence would change my mind — and is the author
showing it, or arguing?

## Checklist

- [ ] I read the diff for intent and ownership before the lines.
- [ ] The logic lives in the repo that owns the rule; no second copy.
- [ ] The base branch is right and the diff is only this change.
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
