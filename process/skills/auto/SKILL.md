---
name: auto
description: Step 4 of the five-step flow. Run <30s local pre-flight (compile and focused tests), then drive the change through PR review and gate to a merge on main.
---

# auto: pre-flight and deliver to main (Step 4)

Run this after `ssot`. `auto` runs the fast local pre-flight check, drives the PR through `prr` and CI gates to `main` (`CODE_LANDED_STAGE1`), and hands off to Step 5 (`smoke`) for runtime and release-train verification.

## Pre-PR Flight Check (<30 seconds, fail fast)

1. **Compile or syntax** on changed files only (`python -m py_compile`, `ruff check --select E,F`, `go build ./...`, `tsc --noEmit`).
2. **Focused tests** touching the change (`pytest <file>::<test> -x`). Never run full suites or `-n auto` locally before opening the PR; red checks return to `ssot` immediately without burning remote CI.
3. **CI billable-minute rule**: Fold sub-30-second checks (`detect-changes`, `secret-scan`) into steps of the main test job to eliminate the 1-minute runner rounding tax.

## Definition of Stage 1 (Code Landed)

**Merge to main is Stage 1 (Code Landed), not task completion.** Landing on main is a physical prerequisite for Step 5 (`smoke`: Preview/runtime log verification and the release train of the repository, if any). Task completion requires code landing and the probe of Complete (`ws-delivery-status --assert-complete`): the probe that the Workspace tier names, else a physical reality verification.

- Merge only through a PR. The owner grants merge authority when every gate passes; an L4 merges nothing (Root section `Agent levels`). Stop only for a production change (including a loosening Root self-guard edit) or a dangerous step (Root section `Agent levels`), asking the owner once for the head SHA of that production change; then run `gh pr merge --match-head-commit`.
- Merge when ready, as the Root bullet `Review & merge` (section `Delivery and merge`) says. Then continue from the latest main.

## Loop

1. Open the PR. An edit to merge-gate code, data or tests, to a required-check workflow, or to release code needs the independent review of the production reservation. Record it on the PR.
2. Run the `prr` gate. Settle each finding as the `prr` thread rules say (delete, decline with a reason, or fix), in the issue worktree. Do not touch unrelated files.
3. Run focused checks on every change. Use the merge gate that the Workspace or Repo tier names for the repository; where neither names one, use `ws-pr-gate`. Read the decision from the gate exit code. `ws-pr-gate` returns only exit 0, 1, 3 or 4; a repository gate can also return 2 (see the Repo tier).
   - Exit 0: Merge autonomously with the merge command of that gate (`ws-pr-gate --merge` picks `--rebase`, `--merge` or `--squash` from repository settings and passes `--match-head-commit`). If the Repo tier or a loosening Root self-guard marks the diff as a production change, stop for owner approval of that production SHA.
   - Exit 1 (Wait): End the turn. A background re-run of the gate wakes you; never poll in the foreground. If checks remain pending 15 minutes after they started, transition to `Suspend`, record the CI snapshot in the issue, and report `In review`. Do not spin indefinitely.
   - Exit 2 (Production hold): A repository gate returns 2 only for a production change (`outcome="owner"`): report it and ask the owner once for that production change. A gate exit holding a non-production change is a defect: open an issue for it.
   - Exit 3 (Review or action required): Resolve review-set `review_required` (record an independent review of the head) or settle findings and fix checks or conflicts, push, and re-run. If it stays unresolved after three distinct recovery rounds, escalate to the Strongest tier or Suspend.
   - Exit 4 (Could not evaluate): The gate could not read a fact (gh, git, or the PR head). It is never a pass and never a wait. Fix the cause in `reasons[]`, then re-run. Do not merge.
4. Fix and merge every non-production change without a question to the owner; a dangerous step inside it still waits (Root section `Agent levels`).
5. Merge. Verify with `ws-delivery-status` that the commit is merged on `origin/main` (exit 0, `CODE_LANDED_STAGE1`).
   Transition to Reality Probe or deployment verification before declaring task complete.
   When rework exposed a recurring defect where Root `Thin gates` keeps a check, fix the root cause or open an issue before `close`.

## When to stop

Only the production reservation (Root section `Production reservation`) and a dangerous step (Root section `Agent levels`) return a decision to the owner. Merge is not deploy. After the merge, report the merge SHA and the staging evidence. The `close` skill section 3 owns release-train production questions; other Repo-tier production paths (such as canonical release-checkout updates or npm publishes) follow Root `Production reservation`.

Stop the action, but do not ask the owner, for **another worker's issue lock**: an issue-prefixed worktree, an open PR, or a running process. Coordinate through the issue.

**An irreversible step outside production**, for example a data deletion in a staging store: find a reversible path first. Where none exists, it waits for the owner (Root section `Agent levels`). A production deletion and a release that cannot be recalled are production changes.

A large impact or an unclear preference is not a stop reason. Choose, state the basis, and keep a way back.

Gate code, gate data and tests, required-check workflows and release code are the agent's. Merge them after the independent read-only review that the reservation requires. A gate exit code, a label or a rule that holds a non-production PR for the owner is a defect (the asks of Root `Agent levels` are not such a rule). Merge the PR after the review, then fix the gate or the text.

## Report rules

- State the root cause before you ask for a production decision.
- Do only what was asked; do not bundle unrequested changes.
- Keep committed text free of private names, internal hosts, and local paths so it is safe for public issues.
- Write committed text in concise, falsifiable English. Report to the owner in the format that the Workspace tier defines.
