# Provenance — where these patterns come from, and the limits

## The corpus

The patterns in this plugin were distilled on 2026-12-18 from one principal
engineer's complete code-host history:

- **296 non-merge commits** over about 18 months (2024-05 → 2026-12) across
  **9 repositories** — every diff read, oldest-first.
- **115 merge requests**, their titles and descriptions, and the review
  request / auto-merge / duplicate-close actions around them.
- **42 review comments** (25 substantive) from the engineer's own reviews.
- The repository rulebooks and agent instructions they wrote
  (`.cursor/rules/*.mdc`, `docs/agents/*-standards.md`, `ARCHITECTURE.md`,
  design READMEs).
- **40 code chunks**, read in sequence over April → December 2026, recorded as
  per-range notes.

The reading order matters: the early commits show the thinking before the
finished patterns, so the "why" in [FINGERPRINT.md](FINGERPRINT.md) comes from
the changes that later reversed themselves (for example, the LLM-first
verifier that became deterministic-first).

## What was removed

Every personal name, company name, product name, repository name, ticket
prefix, account name, catalog id and internal URL was removed. The examples
were generalised:

- the employer and the product are gone;
- repositories became "the verifier service", "the create-decision API", "the
  upstream matching service", "the contextual matcher", "the model gateway",
  "the evidence store";
- the domain vocabulary became a generic record-matching and verification
  vocabulary (record, source id, canonical id, candidate, guardrail, create
  decision) — see `domain-glossary`;
- ticket ids became `TICKET-1234`; catalog ids became `cat-a` / `cat-b`;
  fixtures became generic record fixtures.

The rules and the voice are the same; the nouns changed.

## How to read the evidence

- **The skills are the "how".** They carry the rules, examples, questions and
  checklists.
- **FINGERPRINT.md is the "why".** It carries the habits that survive a stack
  change and the tells that recognise the work.
- **The examples are illustrative, not exhaustive.** Every rule has at least
  one ✅ positive and one ❌ negative example, chosen to show the same failure
  the engineer hit in the corpus.
- **The corpus is a sample, not the whole person.** Commits show what was
  written, not the meetings, the design debates, or the work that was
  reverted before it landed.

## Limits and gaps

- **No prose outside the code host** (documents, chat, wikis, email) was
  mined.
- **Two repositories** returned restricted access; only their "pushed new"
  events were visible.
- **A handful of files** (large fixtures and generated lock files) were
  summarised rather than read line-by-line.
- **The corpus ends at 2026-12-18.** Later work is not represented.
- **The rules are opinionated and occasionally contradictory across time** —
  where an early commit and a later one disagree, the later pattern wins and
  the reversal is noted in FINGERPRINT.md.
- **No claim of completeness.** A principal engineer's taste is context:
  these skills are a starting position to argue with, not a compliance
  checklist.

## How to extend it

1. Read the owning repository for the concept (the verifier service for
   verification, the create-decision API for create rules, the upstream
   matching service for the candidate contract).
2. Add the new pattern to the right skill with a ✅ and a ❌ example and a
   critical-thinking prompt.
3. If the pattern is a new habit, add it to FINGERPRINT.md's "habits that
   never changed".
4. If a term is new, add it to `domain-glossary` in the same change.
5. Keep the rules general: no company names, no personal names, no internal
   URLs in a skill file.
