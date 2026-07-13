# Career Agent

**Career Agent** is a self-hosted, provider-agnostic AI agent that runs an end-to-end job search with a human in the loop: it ingests postings from compliant sources, scores fit against a versioned personal knowledge base, tailors resumes and cover letters with full provenance (prompt version, model, profile version per document), tracks the pipeline, preps interviews, and learns from outcomes through an approval-gated reflection loop — never a silent one.

The engine is generic; all personalization lives in data. Every LLM call routes through a gateway with per-function model selection and cost logging, so the system runs identically on Anthropic, DeepSeek, OpenAI, or local models via Ollama.

## How it's built

This project is **spec-driven**: a complete specification — requirements, architecture decision records, data model, versioned prompt library, and sequenced work packages — was authored first, and AI coding agents execute it work-package-by-work-package under automated compliance review (a spec-guardian agent checks every diff against the ADRs) with owner-run acceptance gates. The full specification lives in [`/spec`](spec/).

**Stack:** FastAPI · Python 3.12 · Postgres 16 + pgvector · SQLAlchemy/Alembic · LiteLLM · React 18 + TypeScript (PWA) · Docker Compose → Helm (K8s/OpenShift)

**Architecture:** modular monolith, ports-and-adapters, in-process event bus — one deployable unit with hard module boundaries. Key properties: per-function multi-LLM routing with cost telemetry, human-in-loop automation as a permission system (submission actions are structurally un-automatable), full decision provenance, and RAG over a personal knowledge library.

## Status

Phase 1 (core: profile, coach, resume studio, tracker, LLM gateway) — in progress.

## Running it

```bash
cp .env.example .env    # add your LLM provider keys
make up                 # backend :8000, frontend :5173, Postgres
make test
```

## Privacy

All data stays local: profiles, documents, and API keys live in your own Postgres and `.env`. Only prompts leave the deployment, to the provider you configure. Personal profile data is excluded from this repository by design — only `spec/profile/profile.template.md` ships.
