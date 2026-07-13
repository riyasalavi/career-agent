# 01 — Requirements Specification

## 1. Mission statement
A personal, self-hosted AI Career Agent that runs an end-to-end job search with human-in-loop approval, learns from outcomes, and coaches the user toward a target role — initially: **Cloud/Platform Solution Architect in Canada by 2026-12-31** for the primary profile (Riyas). The engine is profile-agnostic; multiple profiles (e.g. spouse) are supported.

## 2. Actors
- **Owner** — a profile's human user. Approves/rejects agent proposals, chats, edits profile.
- **Agent** — the system acting for one profile: discovers, scores, drafts, tracks, nudges, reflects.
- **Operator** — whoever deploys/maintains (same person in practice; separated for clarity of permissions).

## 3. Functional requirements

### FR-1 Profile & goals (Phase 1)
1.1 Profile is a first-class entity: knowledge base (markdown), goals, preferences, constraints, feedback history. Multiple profiles per deployment; strict data isolation between profiles.
1.2 Editable via UI and via chat ("update my profile: AZ-305 passed"). Chat-driven edits produce a diff the owner approves before commit.
1.3 Profile changes are versioned (git-style history in DB); any agent output can cite which profile facts drove it.

### FR-2 Job discovery & ingestion (Phase 2)
2.1 Pluggable ingestion adapters behind one port: `JobSourceAdapter`. v1 adapters: Greenhouse public boards, Lever public postings, RSS/Atom career feeds, manual paste, URL fetch-and-extract.
2.2 LinkedIn/Indeed: **no headless automation** (ToS + account-ban risk). Supported mode: owner pastes posting text/URL; agent extracts, scores, and drafts. A browser extension is a Phase-4 option, still human-triggered.
2.3 Extraction normalizes any posting into the canonical `posting` schema via LLM extraction (prompt PL-06), including must-have/nice-to-have skills.
2.4 Scheduled discovery runs per profile watchlist (companies, titles, locations) with dedup.

### FR-3 Matching & scoring (Phase 2)
3.1 Semantic match of posting against profile using embeddings (pgvector) + rubric-based LLM scoring (prompt PL-07) producing: fit score 0–100, evidence list, gap list, verdict (`apply_now | prep_first | skip`) with reasoning.
3.2 Owner verdict overrides are stored as feedback events (feeds FR-8).

### FR-4 Application production (Phase 1)
4.1 Master resume stored and versioned per profile.
4.2 Per-posting outputs: tailored resume, cover letter, gap analysis, application answers — each generated from prompts PL-02…PL-05, each requiring owner approval before status can move to `Applied`.
4.3 Every generated document records: prompt version, model used, posting id, profile version — full provenance.

### FR-5 Tracking & pipeline (Phase 1)
5.1 Application lifecycle: Identified → Applied → Screening → Interview → Offer | Closed, with event log (every state change, email received, note).
5.2 Next-action + due date per application; nudges surface at T-3 days and overdue.
5.3 Pipeline analytics: conversion per stage, response rate per source/resume-version (feeds FR-8).

### FR-6 Interview preparation (Phase 3)
6.1 STAR story bank per profile, editable, pre-seeded from knowledge base.
6.2 Mock interview mode (prompt PL-09): role-focused, one question per turn, per-answer scoring, final readiness verdict. Sessions stored and reviewable.
6.3 When an application reaches `Interview`, agent auto-generates a prep pack: likely questions from the posting, mapped stories, company brief (web research if a search-capable model/tool is configured).

### FR-7 Coaching & counseling (Phase 1)
7.1 Persistent chat with full profile + live pipeline context. Weekly plan generation (PL-08). Blunt-assessment mode. Career-ladder monitoring: periodic gap review against target role, skill/cert recommendations (e.g. AZ-305, CKA), and emerging-role suggestions (PL-11).

### FR-8 Learning loop (Phase 3)
8.1 All outcomes and owner overrides are feedback events.
8.2 A scheduled **reflection job** (PL-10) periodically analyzes feedback and writes/updates `strategy-notes` in the profile (e.g. "postings requiring FinOps get responses; lead with cost-optimization bullets"). Notes are owner-approved diffs — the loop is auditable, never silent.
8.3 Confidence graduation: per automation-safe action class (discovery, scoring, draft generation, follow-up reminders), owner can flip from approve-each to auto-run. Submission to external platforms is **never** auto.

### FR-9 Channels & notifications (Phase 3)
9.1 Channel port `NotificationChannel`; v1 adapters: email (SMTP/Gmail API), Telegram bot. WhatsApp = later adapter (Business API cost/complexity documented in ADR-008). In-app notification center always available.
9.2 Calendar: Google Calendar adapter — interview events, prep reminders, follow-up tasks.

### FR-10 Multi-LLM routing (Phase 1)
10.1 All LLM calls via gateway (LiteLLM). Per-function routing table in config: function → model + fallback. Cost logging per call, per function, per profile; monthly budget alert.

### FR-11 Career trajectory & market intelligence (Phase 3)
11.1 **Market-signal mining:** aggregate skill/requirement frequencies, seniority mix, and salary signals from the profile's ingested postings corpus — the corpus itself is the compliant, always-current market dataset.
11.2 **Research adapter (optional):** `ResearchAdapter` port for a search-capable model/tool (external market trends, cert demand, emerging roles); outputs cached as research notes with cited sources and an expiry date. May be implemented as a bounded agentic loop (WP-17).
11.3 **Quarterly trajectory review (PL-15):** projects 2–3 growth paths from the current position (role sequence over 2–5 years, skill/cert milestones, market evidence per step), scores them, and recommends one.
11.4 **Goal lifecycle:** the agent may propose new or revised career goals (target role, deadline, location) — always as pending diffs to the `goals` document under the standard approve flow (ADR-003). Goals are never changed silently.
11.5 PL-11 monthly review consumes market signals, so skill/cert recommendations track live demand rather than a static profile snapshot.

### FR-12 Course & Learning Companion (optional module; WP-16)
12.1 Courses as first-class entities: provider, cost, syllabus (imported via LLM extraction into scheduled items), progress status, and an explicit link to the career goal each course serves (e.g. Go Cloud Careers Gen AI Architect → AI-architecture ambition).
12.2 Materials ingestion (notes, transcripts, slides) into a per-profile knowledge library (chunked + embedded); tutor chat grounded in that library with per-claim citations (PL-16). Retrieved content is always framed as untrusted data, never instructions.
12.3 Study scheduling: agent-proposed study blocks fitted around pipeline priorities, pushed to calendar with nudges; missed sessions recorded as feedback events.
12.4 Course ROI: PL-11/PL-15 reviews receive course progress mapped to market signals and must output an explicit continue / re-scope / cut-losses recommendation with evidence; sunk cost is excluded from the reasoning by prompt rule.

### FR-13 External agent interface (optional module; WP-18)
13.1 An MCP server exposing tracker/profile/document functions as tools and resources to any MCP client, implemented strictly as a thin layer over the existing API.
13.2 Action-class permissions (ADR-003) apply unchanged through this interface: propose-class tool calls create pending approvals; no bypass path exists.

## 4. Non-functional requirements
- **NFR-1 Sovereignty:** all data local to the deployment; only prompts leave, to the owner-chosen provider. Secrets in env/secret store, never in DB or git.
- **NFR-2 Modularity:** ports-and-adapters; each module independently developed/testable (see 02-architecture).
- **NFR-3 Deployability:** identical container images run under Docker Compose (local) and Kubernetes/OpenShift via Helm (Phase 4). No code changes between modes.
- **NFR-4 Web UI, mobile-usable:** responsive PWA (installable on phone). Native app explicitly out of scope.
- **NFR-5 Versioning:** git for code and prompt library; DB migrations sequential and reversible; profile history retained.
- **NFR-6 Auditability:** every agent decision traceable to inputs (profile version, prompt version, model, source data).
- **NFR-7 Resilience to model swap:** no provider-specific features outside the gateway; any function must work on any adequate model tier.

## 5. Explicitly out of scope
- Headless auto-apply / scraping of LinkedIn, Indeed, or any ToS-hostile platform.
- Multi-tenant SaaS features (billing, public signup, org management).
- Native mobile apps.
- Fine-tuning models on user data (learning = feedback loop + strategy notes, ADR-007).
- Knowledge graph store in Phases 1–3 (revisit criteria in ADR-004).

## 6. Phase map (detail in 05-build-plan.md)
- **Phase 1 (WP-01…05):** platform skeleton, profile, coach chat, resume studio, tracker, LLM gateway. *Daily-usable product.*
- **Phase 2 (WP-06…08):** ingestion adapters, extraction, semantic matching & scoring, watchlists.
- **Phase 3 (WP-09…12, WP-15):** interview prep, learning loop, channels + calendar + notifications, trajectory & market intelligence.
- **Phase 4 (WP-13…14):** Helm/K8s/OpenShift packaging, PWA polish, multi-profile UI, browser-extension option.
- **Optional learning WPs (any time after their dependencies):** WP-16 course & learning companion, WP-17 agentic research loop, WP-18 MCP interface — rationale in `07-learning-track.md`, execution entries in `05-build-plan.md`.
