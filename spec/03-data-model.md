# 03 — Data Model (Postgres 16 + pgvector)

Conventions: `id UUID PK default gen_random_uuid()`, `created_at/updated_at timestamptz`, soft deletes only where noted. Every user-data table carries `profile_id UUID NOT NULL REFERENCES profiles(id)`. Enable extensions: `pgcrypto`, `vector`.

## 1. Identity & profile

**profiles**
- `name text`, `slug text unique`, `target_role text`, `target_location text`, `target_deadline date`
- `settings jsonb` (UI prefs, automation levels per action class — see ADR-003: `{"discovery":"auto","scoring":"auto","drafting":"propose","submission":"propose"}`)

**profile_documents** — versioned knowledge base & strategy notes
- `profile_id`, `kind text` (`knowledge_base` | `strategy_notes` | `goals`), `version int`, `content_md text`, `change_summary text`, `approved boolean`, `supersedes uuid null`
- Current doc = max approved version per (profile_id, kind). History never deleted (FR-1.3, NFR-6).

**pending_diffs** — chat- or reflection-proposed edits awaiting approval
- `profile_id`, `target_kind text`, `diff_md text`, `source text` (`chat` | `reflection`), `status text` (`pending|approved|rejected`)

## 2. LLM gateway

**prompt_templates**
- `fn_name text` (matches 04-prompt-library IDs, e.g. `PL-02`), `version int`, `template text`, `output_contract text` (`markdown` | `json:<schema-name>`), `active boolean`
- Unique on (fn_name, version). The build model loads 04-prompt-library verbatim as version 1.

**llm_calls** — cost & provenance log
- `profile_id null`, `fn_name`, `prompt_version int`, `model text`, `input_tokens int`, `output_tokens int`, `cost_usd numeric(10,5)`, `latency_ms int`, `success boolean`, `error text null`

**routing_config**
- `fn_name`, `primary_model text`, `fallback_model text`, `max_cost_usd numeric`, `temperature numeric`

## 3. Discovery & matching

**sources**
- `profile_id`, `adapter text` (`greenhouse|lever|rss|manual|url`), `config jsonb` (e.g. `{"board":"nokia"}`), `enabled boolean`, `last_run timestamptz`

**watchlist_rules**
- `profile_id`, `titles text[]`, `locations text[]`, `keywords text[]`, `exclude_keywords text[]`

**postings**
- `profile_id`, `source_id null`, `external_id text null`, `url text`, `company text`, `title text`, `location text`, `remote_mode text`, `description_md text`, `must_haves text[]`, `nice_to_haves text[]`, `salary_range text null`, `posted_at date null`, `raw jsonb`
- `embedding vector(768)` — of normalized description; HNSW index (`vector_cosine_ops`)
- Dedup key: `(profile_id, coalesce(external_id, url))` unique.

**posting_scores**
- `posting_id`, `profile_id`, `profile_doc_version int`, `fit_score int`, `evidence jsonb`, `gaps jsonb`, `verdict text` (`apply_now|prep_first|skip`), `reasoning_md text`, `owner_override text null`
- Owner overrides insert a `feedback_events` row automatically.

## 4. Documents

**master_resumes**
- `profile_id`, `version int`, `content_md text`, `notes text`

**generated_documents**
- `profile_id`, `posting_id null`, `application_id null`, `kind text` (`resume|cover_letter|gap_analysis|answers|prep_pack|weekly_plan|trajectory_review`)
- `content_md text`, `fn_name`, `prompt_version int`, `model text`, `master_resume_version int null`, `profile_doc_version int`, `approved boolean`
- Full provenance per FR-4.3 / NFR-6.

## 5. Tracker

**applications**
- `profile_id`, `posting_id null` (manual entries allowed), `company text`, `role text`, `url text`, `stage text` (`identified|applied|screening|interview|offer|closed`), `closed_reason text null`, `next_action text`, `next_action_due date`, `resume_doc_id uuid null`, `cover_doc_id uuid null`

**application_events** — append-only audit trail
- `application_id`, `profile_id`, `event_type text` (`stage_change|note|email_in|email_out|nudge_sent|interview_scheduled`), `payload jsonb`, `occurred_at timestamptz`

## 6. Interview

**stories** — STAR bank
- `profile_id`, `title text`, `situation text`, `task text`, `action text`, `result text`, `tags text[]`, `strength_score int null`

**mock_sessions**
- `profile_id`, `focus text`, `transcript jsonb` (message array), `final_assessment_md text null`, `score int null`

## 7. Learning & coaching

**feedback_events** — the learning substrate (ADR-007)
- `profile_id`, `kind text` (`outcome|owner_override|nudge_response|doc_edit`), `subject_type text`, `subject_id uuid`, `signal jsonb` (e.g. `{"stage_from":"applied","stage_to":"screening","days":6}`)

**research_notes** — cached external market research (FR-11.2)
- `profile_id`, `topic text`, `content_md text`, `sources jsonb`, `valid_until date`

**market_signals_v** — SQL view, not a table (FR-11.1)
- Unnests `postings.must_haves`/`nice_to_haves` per profile over a rolling 90-day window → `(profile_id, skill, demand_count, share_of_postings, trend_vs_prior_window)`. Feeds PL-11 and PL-15 as `market_signals_json`.

**conversations** / **messages**
- `conversations`: `profile_id`, `kind text` (`coach|mock`), `title text`
- `messages`: `conversation_id`, `role text`, `content text`, `context_snapshot jsonb null` (pipeline summary injected — kept for audit)

## 8. Channels & scheduling

**channel_configs**
- `profile_id`, `adapter text` (`email|telegram|whatsapp|gcal`), `config jsonb` (encrypted where secret-bearing), `enabled boolean`

**notifications**
- `profile_id`, `kind text` (`nudge|digest|interview_reminder|budget_alert`), `body_md text`, `channels text[]`, `status text` (`queued|sent|failed|read`), `dedup_key text unique null`

**scheduled_jobs** (APScheduler persistence)
- standard APScheduler jobstore table + `job_runs` log: `job_name`, `started_at`, `finished_at`, `success`, `detail`

## 9. Optional extension tables (WP-16 / WP-17)

**courses** (WP-16)
- `profile_id`, `name text`, `provider text`, `cost numeric null`, `enrolled_at date`, `target_completion date null`, `status text` (`active|paused|completed|abandoned`), `goal_link text` (which career goal this serves)

**course_items** (WP-16)
- `course_id`, `profile_id`, `title text`, `kind text` (`lesson|assignment|live_session|exam`), `scheduled_at timestamptz null`, `status text` (`pending|done|missed`), `notes text`

**library_docs** / **library_chunks** (WP-16)
- `library_docs`: `profile_id`, `title text`, `source text`, `course_item_id null`, `ingested_at`
- `library_chunks`: `doc_id`, `profile_id`, `chunk_text text`, `embedding vector(768)` (HNSW index), `source_ref jsonb`

**agent_traces** (WP-17)
- `run_id uuid`, `profile_id`, `goal text`, `step_n int`, `thought text`, `tool text`, `tool_input jsonb`, `tool_output jsonb`, `cost_usd numeric`, `terminated_reason text null`

## 10. Migration order (Alembic revisions)
1. extensions + profiles + profile_documents + pending_diffs
2. prompt_templates + routing_config + llm_calls
3. master_resumes + generated_documents
4. applications + application_events
5. conversations + messages + stories + mock_sessions
6. sources + watchlist_rules + postings (+vector index) + posting_scores
7. feedback_events
8. channel_configs + notifications + job tables
9. *(optional, WP-16)* courses + course_items + library_docs + library_chunks
10. *(optional, WP-17)* agent_traces

Rule: migrations 1–5 = Phase 1; 6–7 = Phase 2/3 as needed; 9–10 only with their WPs; never edit an applied migration.
