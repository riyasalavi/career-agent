# Claude Code Dev Kit — Setup & Model Strategy

This kit configures Claude Code as the **commander** environment for building the Career Agent: Fable 5 orchestrates and reviews; cheaper subagents write the volume of code; switching to Opus later is a one-line change.

## 1. Install & first run

```bash
npm install -g @anthropic-ai/claude-code       # requires Node 18+
mkdir career-agent && cd career-agent
git init
# copy this kit's contents into the repo root:
#   CLAUDE.md  .claude/  MODEL-SWITCHOVER (this file's §4)
# copy the spec package in as ./spec/ :
#   spec/README.md, spec/01..05, spec/06-design-document.md, spec/07-learning-track.md, spec/profile/
claude                                          # login when prompted
```

Docs, if anything looks different from this kit: https://docs.claude.com/en/docs/claude-code/overview

## 2. The commander pattern in this kit

```
YOU ──▶ Main session: claude-fable-5  (while credits last)
              │  plans each WP, makes judgment calls, reviews everything
              │  delegates via subagents (.claude/agents/):
              ├── implementer   → sonnet   (writes the code volume)
              ├── test-runner   → haiku    (runs tests/builds, reports failures)
              ├── spec-guardian → sonnet   (read-only diff review vs spec/ADRs)
              └── doc-scribe    → haiku    (DECISIONS.md, commit messages)
```

Why this split saves credits: the expensive model never types boilerplate. Fable 5 spends tokens only on the three things worth its price — decomposing a WP into precise implementation briefs, resolving ambiguity against the spec, and final review. Sonnet executes briefs; Haiku does mechanical work. Subagents also run in their own context windows, which keeps the main session's context lean across a long WP.

Cost honesty: subagent-heavy sessions consume more total tokens than single-threaded ones (isolated contexts are re-fed information), but the *expensive-model* share drops sharply — that's the trade you want.

## 3. Model configuration (already set in this kit)

- Main session model: set in `.claude/settings.json` → `"model": "claude-fable-5"`.
- Subagent models: pinned in each agent file's frontmatter (`model: sonnet`, `model: haiku`) — they never follow the main model, so your cheap tiers stay cheap no matter what the commander runs on.
- Override anytime in-session with `/model`, or per-launch with `claude --model <id>`.

## 4. Switchover procedure (credits exhausted or July 12)

One line. In `.claude/settings.json` change:

```json
"model": "claude-fable-5"   →   "model": "claude-opus-4-8"
```

(or run `/model claude-opus-4-8` mid-session). Nothing else changes: subagents keep their pinned models; CLAUDE.md, the spec, and all workflow skills are model-agnostic by design. If Opus also becomes unavailable, `claude-sonnet-4-6` as commander is acceptable — the spec package was written for exactly that case; expect to lean harder on the spec-guardian review step.

Optional safety net: set a default for any agent using `inherit` so it never silently follows an expensive commander:
```bash
export CLAUDE_CODE_SUBAGENT_MODEL="claude-sonnet-4-6"
```

## 5. Daily workflow

```bash
claude                       # in the repo
> /build-wp WP-01            # runs the whole commander pipeline for one work package
# ... review its plan, approve, let it run ...
# it ends by printing the WP's acceptance checklist — YOU run those checks
git add -A && git commit -m "WP-01: repository skeleton"
```

One WP per session (per spec/README.md). Start each session fresh; the spec is the memory, not the chat history.

## 6. Budget guardrails

- Watch spend with `/cost` in-session.
- If a WP is simple (WP-08, WP-11), start the session directly on Sonnet — don't spend Fable 5 where judgment isn't needed. The `/build-wp` pipeline works identically.
- Reserve remaining Fable 5 budget for: WP-02/03 (the foundations everything inherits), WP-10 (learning loop), and design-level questions.
