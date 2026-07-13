# 05 — Build Plan: Work Packages

Execute strictly in order within a phase (cross-phase order may interleave if dependencies note it). One WP = one fresh model session = one git commit. *Context required* lists what to paste into the session besides the WP itself. Acceptance criteria are run by the owner, not asserted by the model.

---

## Phase 1 — daily-usable core (target: 2 weekends)

### WP-01 · Repository skeleton & runtime
**Context:** 02-architecture §1–3, ADR-002, ADR-010.
**Build:** Monorepo `career-agent/` with `backend/` (FastAPI app factory, module folders per architecture map, health endpoint, config via pydantic-settings), `frontend/` (Vite React TS scaffold, PWA manifest), `docker-compose.yml` (backend, frontend+nginx, postgres:16 with pgvector image), Makefile (`make up`, `make migrate`, `make test`), `.env.example`, non-root Dockerfiles (arbitrary-UID safe per ADR-010).
**Accept:** `make up` from clean clone → `GET /healthz` returns `{"status":"ok","db":"ok"}`; frontend serves; containers run as non-root (`docker exec ... id` ≠ 0).

### WP-02 · Profile module + migrations 1–2
**Context:** 03-data-model §1–2, ADR-001, ADR-003.
**Build:** Alembic setup; migrations 1–2; profile CRUD API; profile_documents versioning with approve flow; pending_diffs endpoints; seed script loading `profile/profile.riyas.md` as knowledge_base v1 and 04-prompt-library into prompt_templates; automation-level settings per action class.
**Accept:** Seed runs idempotently; editing knowledge base creates v2 and preserves v1; unapproved diff does not change current doc; two profiles created → queries for one never return the other's rows (write a test).

### WP-03 · LLM gateway
**Context:** 03-data-model §2, ADR-005, 04 global preamble + PL-06 (as parse test).
**Build:** `llm_gateway` module: LiteLLM integration; `complete(fn_name, variables, profile_id)` that loads active template, renders, prepends global preamble, routes per routing_config, falls back on failure, logs llm_calls with cost; JSON-contract functions get parse-and-retry (max 2) with schema validation; monthly budget check emitting `budget_alert`.
**Accept:** With two configured providers, forcing primary failure → fallback used and both logged; PL-06 against a saved sample posting returns schema-valid JSON; cost figures non-null for API providers.

### WP-04 · Tracker + documents modules & API
**Context:** 03-data-model §4–5, FR-4, FR-5, PL-02…PL-05.
**Build:** applications CRUD + stage transitions writing application_events; nudge query (due ≤ today+3 or overdue); master resume versioning; generation endpoints (tailor/cover/gap/answers) storing generated_documents with full provenance; approval flag gating stage `applied`.
**Accept:** Stage change without approved resume when posting attached → 409; every generated doc row has fn_name, prompt_version, model, profile_doc_version populated; nudge query returns overdue first.

### WP-05 · Frontend Phase-1 + Coach
**Context:** 02-architecture §1 (screen list), FR-7, PL-01, PL-08; this WP list.
**Build:** Screens: Coach (SSE streaming chat, quick actions: weekly plan / pipeline review / blunt assessment), Resume Studio (master resume editor, posting paste, generate+approve+copy), Tracker (pipeline stats, nudges panel, table CRUD), Profile (knowledge-base editor with version history, diff approvals), Settings (routing table editor, provider keys via env indicator, automation levels). Mission strip: target role, deadline countdown, active-pipeline count.
**Accept:** Full loop works end-to-end: paste posting → tailor → approve → create application → stage to applied → nudge appears when due date set to today; coach reply cites profile facts; usable at 390 px width.

**⛳ Phase-1 gate:** owner uses the product for one real application before Phase 2 begins. Friction found here reprioritizes Phase 2.

---

## Phase 2 — discovery & matching

### WP-06 · Ingestion framework + adapters
**Context:** 03-data-model §3 (sources, watchlist, postings), ADR-006, PL-06.
**Build:** `JobSourceAdapter` port (`fetch(config) -> [RawPosting]`); adapters: greenhouse (boards-api), lever (postings API), rss, url-fetch (readability extraction), manual; extraction via PL-06 into canonical postings; dedup; APScheduler discovery job per enabled source respecting watchlist rules; discovery UI (sources config, new-postings inbox).
**Accept:** Configure one real Greenhouse board (e.g. a known Ottawa employer) → postings ingest, dedup on second run = 0 new; pasted LinkedIn text ingests via manual adapter identically.

### WP-07 · Embeddings + scoring
**Context:** 03-data-model §3 (posting_scores, embedding), ADR-004/005, PL-07.
**Build:** Embedding on ingest (profile-configured model); profile embedding from knowledge base; similarity pre-rank; PL-07 scoring on ingest (respecting automation level); scores UI with verdict badges; owner override → feedback_events.
**Accept:** Scores persist with evidence/gaps arrays; override writes a feedback event; escalation rule (55–75 → STRONG model) visible in llm_calls.

### WP-08 · Analytics
**Context:** FR-5.3, 03 §5, §7.
**Build:** Conversion funnel per stage; response rate by source and by master-resume version; feed `analytics_json` for PL-11; dashboard card on Tracker.
**Accept:** Numbers reconcile with a hand count of seeded fixtures.

---

## Phase 3 — interview, learning, channels

### WP-09 · Interview module
**Context:** 03 §6, FR-6, PL-09, PL-12, PL-13.
**Build:** Story bank CRUD (seeded from profile STAR material); strengthener action; mock interview (streaming, session persistence, final assessment); prep-pack generation triggered on stage → interview.
**Accept:** Mock session survives page reload; prep pack auto-generates on stage change and appears under the application.

### WP-10 · Learning loop
**Context:** 03 §7, ADR-007, PL-10.
**Build:** feedback_events writers across modules (stage outcomes, overrides, doc edits, nudge responses); weekly reflection job → pending_diff on strategy_notes; approval UI; strategy notes injected into global preamble (already wired in WP-03 — verify).
**Accept:** Seed 6 synthetic feedback events forming a pattern → reflection proposes a diff citing ≥2 events; rejected diff leaves notes unchanged; approved diff visibly alters next PL-08 output.

### WP-11 · Channels + calendar + notifications
**Context:** 03 §8, ADR-008, FR-9.
**Build:** `NotificationChannel` port; email (SMTP first; Gmail API optional) and Telegram adapters; notification center UI; dedup keys; daily digest job; `CalendarAdapter` port + Google Calendar adapter (interview events, prep reminders); channel config UI.
**Accept:** Nudge fires to Telegram and in-app exactly once (dedup test); interview stage change creates a calendar event with prep reminder T-1 day.

### WP-12 · Automation graduation
**Context:** ADR-003, FR-8.3.
**Build:** Per-action-class auto/propose toggles honored across discovery, scoring, drafting, follow-up scheduling; submission class hard-pinned to propose (assert in code + test); audit view of auto-taken actions.
**Accept:** With drafting=auto, new apply_now posting yields draft docs without a click, still requiring approval to reach `applied`; attempt to set submission=auto → rejected.

### WP-15 · Trajectory & market intelligence
**Context:** FR-11, 03 §7 (research_notes, market_signals_v), PL-11 (amended), PL-15, ADR-003. Depends on WP-06/07 (needs a postings corpus) and WP-10 (pending-diff flow).
**Build:** `market_signals_v` view + API; `ResearchAdapter` port with one adapter (any search-capable model via the gateway, or a stub returning empty when unconfigured); research_notes cache with expiry; scheduled jobs — monthly PL-11 ladder review and quarterly PL-15 trajectory review — both stored as generated_documents; goal-revision post-processing into pending_diffs; "Trajectory" UI screen (latest review, path comparison, goal-diff approval, market-signal chart).
**Accept:** With ≥30 ingested postings, market_signals_v returns ranked skills that reconcile with a manual count; PL-15 output includes ≥2 divergent paths each citing market signals; a goal revision appears as a pending diff and current goals are unchanged until approved; with no research adapter configured, reviews still run and mark external claims [JUDGMENT CALL].

---

## Phase 4 — deployment & polish

### WP-13 · Helm chart + K8s/OpenShift
**Context:** ADR-010, NFR-3.
**Build:** Helm chart (deployments, services, ingress/route, secret refs, PVC for postgres or external-DB values, values presets `values-k8s.yaml` / `values-openshift.yaml`); no image changes needed (non-root since WP-01); README deployment guide.
**Accept:** `helm template` clean for both presets; deploys to a local kind cluster; OpenShift preset passes SCC `restricted-v2` review (no fixed UID, no privileged ports).

### WP-14 · PWA polish + multi-profile UX + (optional) browser extension
**Context:** ADR-009, ADR-006, FR-1.
**Build:** Installable PWA (offline shell, web push where supported); profile switcher + create-profile onboarding using profile.template.md; optional MV3 extension: single button "Send this posting to Career Agent" posting the visible page text to the manual-ingest endpoint (human-triggered only, per ADR-006).
**Accept:** Lighthouse PWA installable; second profile onboards without touching code; extension sends only on click, nothing in background.

---

## Optional learning track (execute any time after dependencies; full definitions in 07-learning-track.md §3)

### WP-16 · Course & Learning Companion — depends: WP-07 (richer with WP-11)
**Context:** FR-12, 03 §9 (courses, course_items, library docs/chunks), PL-16, 07-learning-track §3.
**Scope:** course CRUD + syllabus import; materials ingestion → chunk/embed; study scheduling with calendar/nudges + missed-session feedback events; tutor mode (PL-16, injection-safe framing); course ROI wired into PL-11/PL-15.
**Accept:** syllabus paste creates ≥10 items; tutor cites the right source doc; a missed session yields a nudge + feedback event; next PL-11 run contains a course ROI paragraph citing market signals; retrieval eval hit-rate ≥ 8/10.

### WP-17 · Agentic research loop — depends: WP-15 (better with WP-16)
**Context:** FR-11.2, 03 §9 (agent_traces), 07-learning-track §3.
**Scope:** `ResearchAdapter` as a bounded plan→act→observe agent (max 6 steps, cost cap); tools: search-capable model via gateway, `market_signals_v`, library retrieval; full step tracing + UI trace viewer.
**Accept:** run completes within bounds with sourced notes and inspectable trace; forced mid-run tool failure → graceful recovery or termination, never a hang.

### WP-18 · MCP server interface — depends: Phase 1 complete
**Context:** FR-13, ADR-003, 07-learning-track §3.
**Scope:** thin optional `mcp_server` container exposing tracker/profile/document tools and resources over the existing API; action-class permissions enforced.
**Accept:** MCP client lists tools, reads profile resource, adds an application; a drafting tool call lands as a pending approval, never an auto-action.

---

## Standing rules for every WP
- Tests accompany code (pytest backend; minimal vitest on frontend logic). A WP without its acceptance tests is incomplete.
- New library not named in the spec → requires a DECISIONS.md entry and owner sign-off.
- Any schema change → new Alembic migration, never edits to applied ones.
