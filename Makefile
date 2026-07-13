.PHONY: up migrate test

up:
	docker compose up --build -d

# NOTE: Alembic is installed and configured starting WP-02.
# This target is a placeholder wired for that WP and will error until then.
migrate:
	docker compose exec backend alembic upgrade head

# NOTE: Requires the stack to be running first (`make up`).
test:
	docker compose exec backend pytest -q
	docker build --target build -t career-agent-frontend-test ./frontend
	docker run --rm career-agent-frontend-test npm run test
