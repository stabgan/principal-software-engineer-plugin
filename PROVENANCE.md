# Provenance — where these patterns come from, and the limits

## The corpus

The patterns in this plugin were distilled from a principal engineer's working
history on a code host, then generalised. The corpus was read qualitatively:

- Commit history, read oldest-first so early thinking is visible before the
  finished pattern.
- Merge requests, their titles and descriptions, and the review, auto-merge and
  duplicate-close actions around them.
- The engineer's own review comments.
- Repository rulebooks and agent instructions, architecture notes and design
  READMEs.
- Selected code ranges, recorded as per-range notes in sequence.

Reading oldest-first matters: the early commits show the thinking before the
finished patterns, so the "why" in [FINGERPRINT.md](FINGERPRINT.md) comes from
changes that later reversed themselves (for example, an LLM-first verifier
that became deterministic-first).

## What was removed

Every personal name, company name, product name, repository name, ticket
placeholder, account name, catalog id and internal URL was removed. The
examples were generalised:

- the employer and the product are gone;
- repositories became generic roles: matching service, decision API, verifier,
  contextual matcher, model gateway and evidence store;
- the domain vocabulary became a generic record-matching and verification
  vocabulary (record, source id, canonical id, candidate, guardrail, create
  decision) — see `domain-glossary`;
- ticket ids became neutral placeholders; catalog ids became `cat-a` / `cat-b`;
  fixtures became generic record fixtures.

The rules and the voice are the same; the nouns changed.

## How to read the evidence

- **The skills are the "how".** They carry the rules, examples, questions and
  checklists.
- **FINGERPRINT.md is the "why".** It carries the habits that survive a stack
  change and the tells that recognise the work.
- **The examples are illustrative, not exhaustive.** Every rule has at least
  one ✅ positive and one ❌ negative example, chosen to show the same failure
  the work hit.
- **The corpus is a sample, not the whole person.** Commits show what was
  written, not the meetings, the design debates, or the work that was
  reverted before it landed.

## Limits and gaps

- **No prose outside the code host** (documents, chat, wikis, email) was
  mined.
- **Some repositories were not fully readable**; their events were only
  partially visible.
- **Some large fixtures and generated lock files** were summarised rather
  than read line-by-line.
- **The corpus is a snapshot.** Later work is not represented.
- **The rules are opinionated and occasionally contradictory across time** —
  where an early commit and a later one disagree, the later pattern wins and
  the reversal is noted in FINGERPRINT.md.
- **No claim of completeness.** A principal engineer's taste is context:
  these skills are a starting position to argue with, not a compliance
  checklist.

## How to extend it

1. Read the owning repository for the concept (the matching service for the
   candidate contract, the decision API for create rules, the verifier service
   for verification).
2. Add the new pattern to the right skill with a ✅ and a ❌ example and a
   critical-thinking prompt.
3. If the pattern is a new habit, add it to FINGERPRINT.md's "habits that
   never changed".
4. If a term is new, add it to `domain-glossary` in the same change.
5. Keep the rules general: no company names, no personal names, no internal
   URLs in a skill file.
