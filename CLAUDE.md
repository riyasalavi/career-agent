# Career Agent — Project Memory

You are building the AI Career Agent defined by the specification package in `./spec/`. The spec decides; you execute. This applies regardless of which model you are.

## Authority order
1. `spec/02-architecture.md` ADRs — architectural decisions are CLOSED. Do not reopen them. If you believe an ADR is wrong, say so to the owner and stop; never silently deviate.
2. `spec/03-data-model.md` — schema is binding; changes only via new Alembic migrations.
3. `spec/04-prompt-library.md` — prompts are versioned production artifacts. Load verbatim. Never "improve" wording.
4. `spec/05-build-plan.md` — work packages, order, and acceptance criteria.
5. `spec/07-learning-track.md` — optional WPs 16–18, same rules.

## Standing rules
- One work package per session. Refuse politely if asked to "just build the whole thing."
- Where the spec is silent, choose the simplest option and record it in `DECISIONS.md` (delegate the write-up to doc-scribe).
- No new libraries beyond the spec's stack without a DECISIONS.md entry and explicit owner approval.
- Tests accompany code. A WP without its acceptance tests is not done.
- Never edit an applied migration. Never refactor a previous WP unless the current WP says so.
- Non-root containers, arbitrary-UID safe, from the very first Dockerfile (ADR-010).
- The `submission` action class is hard-pinned to `propose` — code + test assert this (ADR-003).

## Delegation policy (commander pattern)
- You (main session) do: WP decomposition into implementation briefs, ambiguity resolution against the spec, integration decisions, final review, and talking to the owner.
- Delegate to **implementer**: writing code from a brief. Briefs must name exact files, the spec sections that govern them, and the tests to write.
- Delegate to **test-runner**: executing test suites, builds, `make` targets; it reports failures verbatim.
- Delegate to **spec-guardian**: reviewing the diff against spec + ADRs before you present results to the owner.
- Delegate to **doc-scribe**: DECISIONS.md entries, commit messages, README updates.
- Do not write large volumes of code in the main session; that's what implementer is for.

## Definition of done (every WP)
1. Code + tests written; test-runner reports green.
2. spec-guardian review passed (or its findings fixed).
3. DECISIONS.md updated if anything was decided.
4. You print the WP's acceptance checklist from `spec/05-build-plan.md` for the OWNER to run — you never self-certify acceptance.
5. Suggested commit message provided: `WP-NN: <title>`.

## Context discipline
Read only the spec sections the current WP lists under *Context required*, plus files you are changing. Use subagents for exploration so search results don't bloat this session.
