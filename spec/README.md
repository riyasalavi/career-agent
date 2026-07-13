# AI Career Agent — Specification Package

**Owner:** Riyas · **Architect of record:** Claude Fable 5 (July 2026)
**Purpose:** Complete, self-sufficient specification for building a personal AI Career Agent. Designed to be executed by any competent coding model (DeepSeek, Sonnet, GPT-class) without further architectural judgment.

## Package contents

| File | What it is |
|---|---|
| `01-requirements.md` | Functional + non-functional requirements, phased, with explicit out-of-scope list |
| `02-architecture.md` | System architecture, module boundaries, tech stack, and all ADRs with rationale |
| `03-data-model.md` | Complete database schema (Postgres + pgvector), entity definitions, migration order |
| `04-prompt-library.md` | Production prompts for every agent function, with model-tier routing and output contracts |
| `05-build-plan.md` | Work packages WP-01…WP-18 with acceptance criteria — the execution script |
| `06-design-document.md` | Solution design document: C4 views, runtime scenarios, phase evolution, deployment topologies |
| `07-learning-track.md` | Concept-to-WP learning map; rationale for optional WP-16 (course companion/RAG), WP-17 (agentic loop), WP-18 (MCP) |
| `profile/profile.riyas.md` | The personalized knowledge base (the agent's memory of Riyas) |
| `profile/profile.template.md` | Blank template for additional users (e.g. spouse) |

## How to execute this with an inferior model — READ FIRST

The build model executes; **this package decides**. Follow these rules and the output quality will be governed by the spec, not the model.

1. **One work package per session.** Never ask the model to "build the app." Open a fresh session per WP from `05-build-plan.md`.
2. **Context recipe per session.** Paste, in order: (a) the WP text, (b) the sections of `02-architecture.md` and `03-data-model.md` the WP lists under *Context required*, (c) the relevant prompts from `04-prompt-library.md` if the WP touches an agent function. Nothing else.
3. **Forbid improvisation.** Start every session with: *"Follow the specification exactly. Where the spec is silent, choose the simplest option and flag it in a DECISIONS.md entry. Do not add features, libraries, or abstractions not in the spec."*
4. **Acceptance criteria are the contract.** After the model claims completion, run the WP's acceptance checklist yourself. If any item fails, paste the failure output back and say "fix only this."
5. **Commit per WP.** `git commit` after each accepted WP, message `WP-NN: <title>`. Tag phase completions (`v0.1-phase1`). Never let the model refactor previous WPs unless a WP explicitly says so.
6. **When the model argues for a different architecture** (it will — e.g. suggesting microservices, MongoDB, or LangChain), the answer is no. Every such decision already has an ADR in `02-architecture.md` with the rationale. Paste the ADR at it.
7. **Prompts are code.** The templates in `04-prompt-library.md` go into the `prompt_templates` table verbatim, versioned. The build model must not "improve" them.

## Ground rules inherited from requirements discussion (binding)

- Engine is generic; **all personalization lives in profile data**, never code.
- **No headless automation against LinkedIn or Indeed.** Browser-assisted human-in-loop only. Compliant ingestion adapters (Greenhouse, Lever, feeds, manual) are the automation path.
- Modular **monolith** with ports-and-adapters. Microservices are explicitly rejected (ADR-002).
- Postgres + pgvector is the only datastore in Phases 1–3 (ADR-004).
- All LLM traffic goes through LiteLLM with per-function model routing (ADR-005).
- Phase 1 must deliver daily job-search value on its own. Later phases are enrichment, never rewrites.
