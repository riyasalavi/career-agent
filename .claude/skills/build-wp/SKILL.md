---
name: build-wp
description: Execute one work package from spec/05-build-plan.md using the commander pipeline. Invoke as /build-wp WP-NN.
disable-model-invocation: true
---
Execute work package $ARGUMENTS end to end:

1. **Load context** — read the WP text in spec/05-build-plan.md and ONLY the spec sections it lists under *Context required*. Confirm prior WPs it depends on are committed (check git log).
2. **Plan** — decompose into implementation briefs (each: exact files, governing spec excerpts quoted inline, tests to write). Present the plan to the owner; wait for approval.
3. **Implement** — dispatch briefs to the implementer subagent (parallel where files don't overlap).
4. **Verify** — dispatch test-runner. On failures, issue minimal fix briefs to implementer; repeat until green (max 3 rounds, then stop and report to the owner).
5. **Review** — dispatch spec-guardian on the full diff. Fix BLOCKERs via implementer; surface WARNs to the owner.
6. **Document** — dispatch doc-scribe for DECISIONS.md (if any) and the commit message.
7. **Hand over** — print the WP's acceptance checklist verbatim for the OWNER to run. Do not self-certify. Do not commit; the owner commits after acceptance.
