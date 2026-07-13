# 06 — Solution Design Document (SDD)

**Audience:** the owner and any human reviewer. Nothing here overrides `02-architecture.md`; where they differ, 02 wins. This document explains *what we are building and how it runs*, in views.

---

## 1. System context (C4 Level 1)

```
                                ┌──────────────────────────┐
                                │   LLM Providers          │
                                │ Anthropic / DeepSeek /   │
                        prompts │ OpenAI / Ollama (local)  │
                    ┌──────────▶│ (any OpenAI-compatible)  │
                    │           └──────────────────────────┘
┌─────────────┐     │           ┌──────────────────────────┐
│   Owner     │     │   fetch   │   Job Sources            │
│ (Riyas /    │◀───┐│  ┌───────▶│ Greenhouse · Lever ·     │
│  spouse)    │    ││  │        │ RSS feeds · pasted URLs  │
└──────┬──────┘    ││  │        └──────────────────────────┘
       │ web/PWA   ││  │        ┌──────────────────────────┐
       ▼           ││  │  API   │   Google                 │
┌──────────────────┴┴──┴─┐ ┌───▶│ Calendar (Gmail optional)│
│    AI CAREER AGENT      │─┘   └──────────────────────────┘
│  (this system, self-    │     ┌──────────────────────────┐
│   hosted by the owner)  │────▶│  Notification endpoints   │
└─────────────────────────┘ push│ Telegram bot · SMTP email │
                                └──────────────────────────┘
```

**Trust boundary:** everything inside the system stays on owner-controlled infrastructure. The only data that leaves are (a) prompts to the chosen LLM provider, (b) API calls to sources/Google/notification endpoints. Each adapter's outbound destinations are enumerated (§6.3) so egress can be firewalled.

---

## 2. Container view (C4 Level 2)

```
┌─ Deployment (Compose or K8s namespace) ─────────────────────────────────────┐
│                                                                             │
│  ┌───────────────┐   REST + SSE   ┌─────────────────────────────────────┐   │
│  │  Frontend     │◀──────────────▶│  Backend (FastAPI, Python 3.12)     │   │
│  │  React PWA    │                │  · api/  (routers, auth)            │   │
│  │  (nginx)      │                │  · modules/ (10 modules, §3)        │   │
│  └───────────────┘                │  · worker/ (APScheduler, in-proc)   │   │
│                                   └──────┬─────────────────┬────────────┘   │
│                                          │ SQLAlchemy      │ HTTPS          │
│                                   ┌──────▼───────┐  ┌──────▼────────────┐   │
│                                   │ Postgres 16  │  │ (optional) Ollama │   │
│                                   │  + pgvector  │  │ local models /    │   │
│                                   │  PVC/volume  │  │ embeddings        │   │
│                                   └──────────────┘  └───────────────────┘   │
└─────────────────────────────────────────────────────────────────────────────┘
```

Four containers maximum; Ollama is optional (only if the owner wants free local models/embeddings). The worker is **in-process** with the backend — one image, one deployment unit (ADR-002).

---

## 3. Component view (C4 Level 3) — modules and flow

```
            events: PostingIngested → PostingScored → StageChanged → NudgeDue
   ┌────────────────────────── internal event bus ───────────────────────────┐
   │                                                                          │
┌──┴──────┐  ┌─────────┐  ┌─────────┐  ┌──────────┐  ┌─────────┐  ┌────────┐  │
│discovery│─▶│matching │─▶│documents│─▶│ tracker  │─▶│interview│  │channels│◀─┘
│adapters:│  │pgvector │  │resume/  │  │pipeline, │  │stories, │  │email,  │
│GH,Lever,│  │+ PL-07  │  │cover,   │  │events,   │  │mock,    │  │telegram│
│rss,url, │  │scoring  │  │answers  │  │nudges    │  │prep pack│  │gcal    │
│manual   │  └────┬────┘  └────┬────┘  └────┬─────┘  └────┬────┘  └────────┘
└─────────┘       │            │            │             │
                  ▼            ▼            ▼             ▼
             ┌────────────────────────────────────────────────┐
             │ llm_gateway (LiteLLM): routing · cost · prompts │
             └────────────────────────────────────────────────┘
                  ▲            ▲                       ▲
             ┌────┴────┐  ┌────┴─────┐           ┌─────┴────┐
             │ coach   │  │ learning │           │ profile  │
             │ chat +  │  │ feedback │──diffs───▶│ versioned│
             │ plans   │  │ reflect  │  (approve)│ KB+goals │
             └─────────┘  └──────────┘           └──────────┘
```

Reading: left-to-right is the job-search assembly line; bottom row is the intelligence layer that every module calls through one gate. `learning` listens to everything and only ever writes *proposals* to `profile`.

---

## 4. Key runtime scenarios

### S1 — Posting to application (the core loop)
```
scheduler        discovery       llm_gateway      matching       owner (UI)      tracker
   │  cron          │                 │               │               │              │
   ├───────────────▶│ fetch adapters  │               │               │              │
   │                ├──raw postings──▶│ PL-06 extract │               │              │
   │                │◀──canonical─────┤ (CHEAP model) │               │              │
   │                ├── PostingIngested event ───────▶│               │              │
   │                │                 │◀─ PL-07 score ┤               │              │
   │                │                 │  (escalate to STRONG if 55–75)│              │
   │                │                 │               ├─ verdict ────▶│ inbox        │
   │                │                 │◀────────── PL-02/03 drafts ───┤ "tailor"     │
   │                │                 │               │               ├─ approve ───▶│ stage: applied
   │                │                 │               │               │              ├─ next-action set
```
Human approval gates are the two arrows on the right — everything left of them can graduate to `auto` (ADR-003); the approval itself cannot.

### S2 — Coach turn (context assembly)
```
owner msg ─▶ coach: load [global preamble ⊕ profile KB vN ⊕ strategy notes ⊕
             today ⊕ pipeline summary ⊕ last N messages] ─▶ gateway (STRONG)
             ─▶ SSE stream to UI ─▶ persist message + context_snapshot (audit)
```
The context snapshot per message is what makes coaching auditable: you can always see *what the agent knew* when it said something.

### S3 — Learning loop (weekly)
```
all modules ──feedback_events──▶ learning ──PL-10──▶ proposed strategy-notes diff
                                              │
                              owner approves ─┴─ rejects (event recorded either way)
                                              ▼
                     approved notes v(N+1) → injected into every future prompt
```

### S4 — Nudge
```
tracker daily scan: next_action_due ≤ today+3
  ─▶ NudgeDue event ─▶ channels: dedup_key check ─▶ in-app + telegram/email
  ─▶ owner response (done / snooze / ignore) ─▶ feedback_event (feeds S3)
```

---

## 5. Data design in one view

```
profiles ─┬─ profile_documents (KB / goals / strategy-notes, versioned, approved)
          ├─ pending_diffs  (chat- or reflection-proposed edits)
          ├─ master_resumes (versioned)
          ├─ sources ─ postings (embedding vector, dedup) ─ posting_scores
          ├─ applications ─ application_events (append-only)
          ├─ generated_documents (full provenance: prompt vN, model, profile vN)
          ├─ stories / mock_sessions
          ├─ feedback_events        ┐
          ├─ conversations/messages │ everything an auditor
          └─ llm_calls (cost log)   ┘ needs to reconstruct a decision
```
**Provenance chain (NFR-6):** any generated document → which prompt version + model + profile version + posting produced it. This is the property that makes model-swapping safe: outputs are explainable regardless of which LLM produced them.

---

## 6. Deployment views

### 6.0 Phase evolution — what exists when

A deliberate design property explains the "Phase 1 → Phase 4 jump": **the deployment topology never changes across Phases 1–3.** Phases 2 and 3 add modules *inside the same backend container* (ADR-002) — you redeploy the same Compose stack with a newer image. Only Phase 4 changes where it runs.

```
            Phase 1              Phase 2              Phase 3              Phase 4
capability  profile · coach      + discovery          + interview prep     (no new features)
            resume studio        + extraction         + learning loop      + multi-profile UX
            tracker · nudges     + scoring/matching   + channels/calendar  + PWA polish
            llm gateway          + analytics          + trajectory/market  + browser extension
─────────────────────────────────────────────────────────────────────────────────────────────
deployment  docker-compose ───────── unchanged ────────── unchanged ──────  + Helm → K8s/
            (laptop/home server)                                              OpenShift option
─────────────────────────────────────────────────────────────────────────────────────────────
data        migrations 1–5        + migrations 6–7     + migration 8        no schema change
usable for  real applications     auto job discovery   full agent w/        portable, shareable,
            from week 2           & fit scoring        learning & nudges    resume-grade repo
```

Each phase ends with a working, daily-usable system — later phases enrich, never rewrite (the Phase-1 gate in `05-build-plan.md` enforces this with real-world use before Phase 2 starts).

### 6.1 Local / private (Phase 1) — Docker Compose
```
laptop / home server
 ├─ frontend  (nginx)         :8080 → owner's browser / phone on LAN
 ├─ backend   (uvicorn)       :8000 (internal)
 ├─ postgres  (pgvector)      volume: ./data/pg
 └─ ollama    (optional)      volume: ./data/ollama
Backup = pg_dump + the profile markdown exports (one make target).
```

### 6.2 Kubernetes / OpenShift (Phase 4) — Helm
```
namespace career-agent
 ├─ Deployment backend   (1 replica; non-root, arbitrary-UID safe)
 ├─ Deployment frontend  (nginx-unprivileged)
 ├─ StatefulSet postgres + PVC   — or values switch to external DB
 ├─ Ingress (K8s) / Route (OpenShift)   TLS
 ├─ Secret: provider keys, channel tokens
 └─ CronJobs: none — scheduling stays in-process (simpler; single replica)
values-k8s.yaml / values-openshift.yaml differ only in ingress/route + SCC hints.
```
OpenShift note: images are `restricted-v2`-compatible from WP-01 (no root, no fixed UID, writable paths on emptyDir/PVC), so this phase is packaging, not rework.

### 6.3 Outbound egress list (for firewalling)

- **llm_gateway** → chosen provider endpoint(s) only (HTTPS)
- **discovery/greenhouse** → `boards-api.greenhouse.io` (HTTPS)
- **discovery/lever** → `api.lever.co` (HTTPS)
- **discovery/rss, url** → owner-configured hosts only (HTTPS)
- **channels/telegram** → `api.telegram.org` (HTTPS)
- **channels/email** → owner's SMTP host (SMTPS)
- **calendar** → `googleapis.com` (HTTPS)

Everything else: no egress required. With Ollama configured, the system can run LLM-fully-local.

---

## 7. Technical notes

- **Event bus** is an in-process pub/sub (a small registry of handlers), not a broker. It exists to keep module coupling at the *event* level so a broker (or service extraction) is a drop-in change later — the seam is what matters, not the transport.
- **Automation model** = permission system: each action class carries `propose|auto` per profile; checks happen in one decorator, so "graduating to automation" is data, not code. `submission` is pinned `propose` in code with a test asserting it.
- **Embeddings pipeline:** normalize posting → embed (768-dim default; dimension is a config constant used by the pgvector column — changing models with different dimensions requires a re-embed migration, noted in WP-07).
- **Cost control:** every LLM call logged with tokens + USD; routing table caps per-function cost; monthly budget alert notification. Expect Phase-1 usage on a CHEAP/STRONG mix to be low single-digit dollars/month at personal volume; local Ollama drives it to zero at some quality cost.
- **Failure stance:** LLM calls retry-with-fallback; JSON contracts parse-validate-retry (max 2) then surface a human-readable error — the agent never silently drops work into the void; anything unprocessed sits visibly in an inbox state.
- **Backups:** `make backup` = pg_dump + export of current profile documents to markdown files (human-readable escrow of the most precious data). Restore documented in the same target.
- **Auth posture:** Phase 1 single deployment password behind your LAN/VPN; Phase 4 per-profile accounts with passkey option. This is a household system — the threat model is honest and the design doesn't pretend otherwise.

## 8. Glossary
- **Profile / knowledge base** — versioned markdown that *is* the personalization (ADR-001).
- **Strategy notes** — the learning loop's approved, accumulated lessons; injected into every prompt.
- **Action class** — a category of agent behavior with its own automation permission.
- **Canonical posting** — any job ad normalized to one schema via PL-06, regardless of source.
- **Provenance** — the recorded chain (prompt version, model, profile version, inputs) behind any output.
