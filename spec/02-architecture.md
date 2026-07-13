# 02 — Architecture & ADRs

## 1. Style: modular monolith, ports-and-adapters

One deployable backend service containing isolated modules that communicate **only** through in-process ports (interfaces) and domain events on an internal event bus. External systems (LLM providers, job sources, channels, calendar) are adapters behind those ports. This gives module-level independence (NFR-2) without distributed-system overhead for a single-household user base.

```
┌────────────────────────────  Frontend (React PWA)  ───────────────────────────┐
│  Coach · Resume Studio · Discovery · Tracker · Interview · Profile · Settings │
└───────────────────────────────┬────────────────────────────────────────────────┘
                                │ REST + SSE (streaming chat)
┌───────────────────────────────▼────────────────────────────────────────────────┐
│                        Backend (FastAPI, Python 3.12)                          │
│                                                                                │
│  api/ (routers, auth)          worker/ (APScheduler jobs)                      │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌─────────┐  │
│  │ profile  │ │ discovery│ │ matching │ │ documents│ │ tracker  │ │interview│  │
│  └──────────┘ └──────────┘ └──────────┘ └──────────┘ └──────────┘ └─────────┘  │
│  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌──────────────────────────────────┐   │
│  │ coach    │ │ learning │ │ channels │ │ llm_gateway (LiteLLM + routing)  │   │
│  └──────────┘ └──────────┘ └──────────┘ └──────────────────────────────────┘   │
│                    internal event bus (in-process pub/sub)                      │
└───────────────────────────────┬────────────────────────────────────────────────┘
                                │ SQLAlchemy
                     ┌──────────▼──────────┐
                     │ Postgres 16 + pgvector │  (single datastore, Phases 1–3)
                     └─────────────────────┘
```

## 2. Module contracts (ports)

| Module | Responsibility | Key ports it exposes / consumes |
|---|---|---|
| `profile` | Profiles, knowledge base versions, goals, strategy notes, diff-approval | `ProfileRepo`; emits `ProfileUpdated` |
| `llm_gateway` | Single entry for all LLM calls; routing table; cost log; prompt template store | `Completion(fn_name, vars, profile_id) -> {text|json}` |
| `discovery` | Watchlists, `JobSourceAdapter` port, dedup, extraction (PL-06) | consumes gateway; emits `PostingIngested` |
| `matching` | Embeddings, similarity, rubric scoring (PL-07) | consumes gateway; emits `PostingScored` |
| `documents` | Master resume versions; tailored resume/cover/answers with provenance | consumes gateway |
| `tracker` | Applications, lifecycle events, next actions, analytics | emits `StageChanged`, `NudgeDue` |
| `interview` | Story bank, mock sessions, prep packs | consumes gateway, tracker |
| `coach` | Chat orchestration: assembles context (profile + pipeline + strategy notes), streams replies | consumes gateway, tracker, profile |
| `learning` | Feedback events store; reflection job (PL-10) proposing strategy-note diffs | consumes everything's events |
| `channels` | `NotificationChannel` + `CalendarAdapter` ports; email, Telegram, Google Calendar adapters | consumes `NudgeDue`, `StageChanged` |

**Rule for the build model:** a module may import another module's *port* definitions only, never its internals. Cross-module data flow is via ports or events. Violations fail review.

## 3. Tech stack (binding)

| Layer | Choice | Why (short) |
|---|---|---|
| Backend | Python 3.12, FastAPI, SQLAlchemy 2, Pydantic v2 | Best LLM-codegen coverage → fewest weak-model errors; LiteLLM native |
| Scheduler | APScheduler (in-process) | No extra infra; adequate at this scale |
| Frontend | React 18 + TypeScript + Vite, PWA manifest + service worker | Owner's ReactJS background; mobile via PWA (NFR-4) |
| LLM access | LiteLLM (library mode) | 100+ providers incl. DeepSeek/Ollama behind OpenAI-style calls; per-call cost tracking |
| Datastore | Postgres 16 + pgvector | ADR-004 |
| Migrations | Alembic | Standard, reversible |
| Packaging | Docker multi-stage; docker-compose (P1); Helm chart (P4) | NFR-3 |
| Auth | Single shared deployment password (P1) → per-profile local accounts w/ passkey option (P4) | Household threat model; don't overbuild |

## 4. Architecture Decision Records

### ADR-001 — Engine/profile separation
**Decision:** All personalization is data (`profiles` tables + markdown knowledge base); zero user-specific logic in code.
**Rationale:** Enables multi-profile for free; wrong assumptions are edited, not re-coded; agent outputs must cite profile facts, making errors visible.
**Consequence:** Prompts always receive profile content as variables, never hard-coded facts.

### ADR-002 — Modular monolith over microservices
**Decision:** One backend service, module isolation enforced at import/port level.
**Rationale:** n≈2 users; network boundaries add latency, ops burden, and failure modes with zero scaling benefit. Modularity requirement (NFR-2) is satisfied by ports-and-adapters + event bus. Extraction to a service later is possible because boundaries already exist.
**Rejected:** microservices, serverless functions.

### ADR-003 — Human-in-loop as a permission system, not a UI afterthought
**Decision:** Every agent action belongs to an *action class* with a per-profile automation level: `propose` (default) or `auto`. Submission-to-external-platform is a class permanently pinned to `propose`.
**Rationale:** FR-8.3's "graduate to automation" becomes one config flip per class; auditability preserved; ToS-hostile automation structurally impossible.

### ADR-004 — Postgres + pgvector as sole datastore; knowledge graph deferred
**Decision:** Relational + JSONB + vector in one Postgres. No dedicated vector DB, no graph DB in Phases 1–3.
**Rationale:** At personal scale, pgvector's ANN performance is far beyond need; one datastore = one backup, one migration chain. Graph value is speculative until the learning loop demonstrates multi-hop relationship queries (e.g. people/referral networks).
**Revisit trigger:** if reflection jobs repeatedly need traversal queries (contacts↔companies↔postings) that are painful in SQL, add a graph *layer* (Postgres + Apache AGE first, before any new engine).

### ADR-005 — LiteLLM gateway with per-function routing
**Decision:** No module calls a provider SDK directly. Routing table (YAML in config, cached in DB) maps function → primary model + fallback + max cost.
**Default routing:** extraction/scoring/classification → cheap tier (e.g. deepseek-chat, haiku-class); resume/cover/coach/counseling → strong tier (sonnet-class, deepseek-reasoner); embeddings → local (Ollama `nomic-embed-text`) or cheap API.
**Rationale:** FR-10 cost optimization by construction; NFR-7 model-swap resilience; single place for logging, retries, budgets.

### ADR-006 — Compliant ingestion only; assistive mode for hostile platforms
**Decision:** `JobSourceAdapter` implementations limited to public/consented APIs and feeds (Greenhouse `boards-api`, Lever `postings` API, RSS, manual paste, single-URL fetch). LinkedIn/Indeed integration = paste/URL assist; optional Phase-4 browser extension that acts only on the page the owner is viewing, on click.
**Rationale:** Account-ban risk during an active job search is unacceptable; senior-role search is targeting-driven, not volume-driven; extension keeps a human physically in the loop.

### ADR-007 — Learning = feedback events + reflection notes; no fine-tuning
**Decision:** Learning loop is: append-only `feedback_events` → scheduled LLM reflection (PL-10) → proposed diffs to profile `strategy-notes` → owner approval.
**Rationale:** Auditable, model-agnostic (survives provider swaps), reversible, and effective at n=1 where fine-tuning is statistically meaningless and lock-in-prone.

### ADR-008 — Channels: email + Telegram first; WhatsApp deferred
**Decision:** Implement `NotificationChannel` port with email and Telegram adapters. WhatsApp via Business Cloud API is a documented future adapter.
**Rationale:** WhatsApp requires Meta business verification, template pre-approval, and per-conversation pricing — heavy for personal nudges. Telegram bot API is free and 30 minutes of work. The port makes the swap trivial later.

### ADR-009 — PWA over native mobile
**Decision:** Responsive PWA with installable manifest, service-worker caching, and (where supported) web push.
**Rationale:** One codebase; meets "mobile client" requirement; native adds app-store and build-toolchain burden with no functional gain here. Telegram channel covers reliable mobile notifications where web push is flaky (iOS).

### ADR-010 — Deployment progression
**Decision:** Phase 1: docker-compose (backend, frontend/nginx, postgres, optional ollama). Phase 4: Helm chart with values presets for vanilla K8s and OpenShift (SCC-compatible: no root, arbitrary-UID safe, no privileged ports).
**Rationale:** NFR-3 with zero code divergence; OpenShift compatibility is mostly image discipline (non-root, writable dirs via emptyDir), which is enforced from the first Dockerfile so Phase 4 is packaging only.

## 5. Security & privacy notes
- Secrets: `.env` (compose) / Secret objects (K8s); never committed. Provider keys encrypted at rest in DB **only if** UI-managed keys are chosen; env-managed preferred.
- Profile isolation: every table with user data carries `profile_id`; all queries filtered by it at the repository layer (enforced in one place).
- Outbound allowlist documented per adapter, so the deployment can be egress-restricted — the owner's airgapped-delivery instincts apply here.
