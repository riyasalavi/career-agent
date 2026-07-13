# DECISIONS

Running log of spec-silent choices. One entry per decision; entries are append-only.

Format: `## D-NNN · <date> · <WP>`
`**Decision:** <one line> · **Reason:** <one line> · **Spec silent on:** <what>`

---

## D-001 · 2026-07-12 · WP-01
**Decision:** Use `psycopg[binary]>=3,<4` as the PostgreSQL driver for SQLAlchemy 2 (`backend/requirements.txt`). · **Reason:** psycopg3 is the current recommended async-capable driver for SQLAlchemy 2; the `[binary]` extra bundles the C extension and avoids a `libpq-dev` build-time dependency in the Docker image. · **Spec silent on:** which Postgres driver to use (spec names SQLAlchemy 2 and Postgres 16 but not a driver package).

## D-002 · 2026-07-12 · WP-01
**Decision:** Use `pgvector/pgvector:pg16` as the Postgres service image in `docker-compose.yml`. · **Reason:** Canonical distribution of Postgres 16 + pgvector in one image maintained by the pgvector project; no manual `CREATE EXTENSION` bootstrap needed. · **Spec silent on:** the exact image tag (spec says "postgres:16 with pgvector image" without naming a registry path).

## D-003 · 2026-07-12 · WP-01
**Decision:** Use `nginxinc/nginx-unprivileged:1.27-alpine` as the frontend serve-stage base in `frontend/Dockerfile`. · **Reason:** Officially maintained non-root nginx image; satisfies ADR-010 (arbitrary-UID safe) without hand-rolling `nginx.conf` permission patches; alpine keeps the layer small. · **Spec silent on:** which nginx image variant to use (ADR-010 requires non-root containers but does not name an image).

## D-004 · 2026-07-12 · WP-01
**Decision:** Use `node:20-slim` as the frontend build-stage base in `frontend/Dockerfile`. · **Reason:** Node 20 LTS is the current stable release fully compatible with Vite 5, React 18, and TypeScript 5; the `-slim` variant omits docs and man pages. · **Spec silent on:** Node.js version (spec names React 18 / Vite / TypeScript but not a Node version or image tag).

## D-005 · 2026-07-12 · WP-01
**Decision:** Override the `get_db` FastAPI dependency with an in-memory SQLite engine in `backend/tests/conftest.py` for the `/healthz` unit test. · **Reason:** Keeps `make test` / CI runs fast and Docker-free; the postgres service healthcheck in `docker-compose.yml` validates real DB connectivity at `make up` time, so integration coverage is not lost. · **Spec silent on:** unit-test database strategy (spec requires tests but does not prescribe whether they run against a live Postgres or an in-process substitute).
