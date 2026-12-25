---
name: smoke
description: "Step 5 of the five-step flow. Post-merge runtime gate: verify Preview/runtime logs, close the sub-issue, and reap the round worktree. A repository with a release train adds its own steps."
---

# smoke: post-merge runtime gate (Step 5)

Run this after `auto` merges to `main`. `smoke` is Step 5 of the `z` loop (`1. init -> 2. audit -> 3. ssot -> 4. auto -> 5. smoke`): it verifies live runtime logs and subtext, closes the current sub-issue and reaps its worktree/branch, runs the release train of the repository (section 2), and either loops back to `1. init` or exits to `6. close`.

## 1. Runtime subtext and Preview probe (every round)

1. **Inspect runtime logs and live output (Preview probe)**: When the Workspace tier names the probe of Complete, use it. Otherwise do not stop at CI green or HTTP 200. Check live Preview or runtime logs, DB outputs, and API/UI payloads (`ws-delivery-status --assert-complete --reality-probe "<CMD>"`) to verify that the owner's runtime subtext holds with zero silent downgrades, stale processes, or error stack traces.
2. **Connectivity and control-plane health**: Verify credentials, MCP servers, runner health, and orphan preview container cleanup (`local.md` when present).
3. **Acceptance**: Run the `## Acceptance checks` below for each deliverable, close the current issue with the merge commit proof, and reap the current round's issue worktree (such as `../<repo>_issue<N>_<slug>`) and merged branch.

## 2. Release train (only when the repository has one)

- Read the Repo and Workspace tier rules. When they name a release train skill, follow it for batching, the loop-exit flush and the failure rounds.
- Service repositories close each sub-issue once Stage 1 merges and this `smoke` reality probe passes; the repository or workspace release-train skill (when present) handles staging batching/verification and reopens on regression.
- A repository with no release train skips this section. It returns to `1. init` or enters `6. close`.

## Acceptance checks

Acceptance runs here and in `close`. Issue and PR text do not carry it.

1. Name the check for each deliverable: a test path, a CI step or a probe command. A deliverable with no named check is a finding. Write the check, or delete the deliverable from the issue body with a comment.
2. Run the check on the change. Report `PASS` or `FAIL`.
3. Run the same check without the change: a scratch worktree at the base commit, with the new test files copied in. It must fail. A check that passes without the change proves nothing.
4. Read the call path of the check. It must call the entry point that production calls, with the arguments that production passes. A check that supplies an argument the production caller omits proves the parameter, not the wiring.
5. A criterion is a check that runs again. Name the CI step or the schedule that repeats it. A run that happened once is evidence.

## Verification rules

- **Existence is not validity.** "The variable is set" and "the process is alive" prove nothing. Call a read-only endpoint, or do not claim green.
- **No `grep PONG` probes.** A string match hides truncation, token overflow, and silent downgrade. A probe must check three things: exit code 0, wall time, and a non-empty payload of the expected shape.
- **Skipped is not passed.** Report a check that did not run as `SKIPPED`. Do not count it green.
- **Use the small model tier.** A smoke run with a large model or deep reasoning burns the rolling quota. Put concrete model names and flags in `local.md` when present.
- **Do not wait on slow CI.** When a run exceeds the budget, run the focused checks yourself and report the CI status separately.

## Report

Report to the owner in the format that the Workspace tier defines, when it defines one. The evidence is one table, one row per check: result (`PASS`, `FAIL`, `SKIPPED`), seconds, and the count (`N passed`).
Add the total time and one sentence: which row is red.
