---
name: z
description: Opt-in heavy-task orchestrator for the five-step flow. Senses physical delivery state, advances through steps, and loops until verified complete.
---

# z: closed-loop execution engine

Opt-in heavy-task orchestrator (`1. init -> 2. audit -> 3. ssot -> 4. auto -> 5. smoke`) for complex multi-step deliveries; skip for routine small edits.
Do not pause to ask permission, except as the Root sections `Production reservation` and `Agent levels` say. Advance autonomously across all phases until `VERIFIED_COMPLETE`.

## 1. Physical state sensing

Run the physical state validator before taking action:

```bash
ws-delivery-status --json
```

| Physical state | Condition | Mandatory action | Next transition |
|---|---|---|---|
| (Not in worktree) | Primary checkout | Run `1. init` to claim issue and create isolated worktree | Enter worktree, sense state |
| `UNKNOWN` | `ws-delivery-status` exited 4: git or GitHub could not be read | Fix the cause in `reasons[]`; re-run. Never read it as a pass | Sense state |
| `DRAFT` | Working tree dirty | Run `2. audit` & `3. ssot`; pass `<30s` pre-flight (`4. auto`) | Run `git commit`, sense state |
| `LOCAL_VERIFIED` | Committed, unmerged | Invoke `4. auto` to push branch and open pull request | PR opened, sense state |
| `IN_REVIEW` | PR open | Wait for CI events, resolve review feedback, merge PR (`4. auto`) | PR merged, sense state |
| `CODE_LANDED_STAGE1` | Merged on `main` | Run `5. smoke`: verify runtime/Preview logs (`ws-delivery-status --assert-complete --reality-probe "<CMD>"`), close sub-issue, reap round worktree, and apply the release train of the repository, if any (`smoke` section 2) | Probe passes (exit 0) |
| `VERIFIED_COMPLETE` | Merged + reality verified | Loop back to `1. init` for next sub-goal, or run `6. close` at session exit | Next phase or done |

A clean checkout of `main` reports `CODE_LANDED_STAGE1` for prior tasks. The tool has no state for a task that is not begun. Do not probe unbuilt work; run `init` to claim an issue and begin the task.

## 2. State branches

### Branch A: `DRAFT` (Working tree dirty)
1. Apply changes per `2. audit` and `3. ssot`. Do not add failing items to allowlists ("exclusion is not resolution").
2. Run the `<30s` local pre-flight per `4. auto` (compile + focused `pytest <file>::<test> -x`).
3. Commit with a concise conventional commit message and re-sense state.

### Branch B: `LOCAL_VERIFIED` (Committed, unmerged)
1. Verify HEAD commit is pushable. Open a pull request using `4. auto` and re-sense state.

### Branch C: `IN_REVIEW` (PR open)
1. Trigger the review and merge gate of the repository (the `auto` skill, section "Loop", step 3, names it).
2. Run the gate or CI watcher in the background (`ws-pr-gate --wait`). Never run a wait loop or a watch command in the foreground.
3. Run long test suites in the background. Resolve actionable feedback and re-sense state.

### Branch D: `CODE_LANDED_STAGE1` (Merged on main -> `5. smoke`)
1. When the Workspace tier names the probe of Complete, use it as `<CMD>`. Otherwise formulate a read-only, non-mutating Business Reality Probe `<CMD>` inspecting live Preview/runtime logs, DB records, and outputs to confirm runtime subtext (no-op, failure-masking, and mutating commands are refused).
2. Execute gate: `ws-delivery-status --assert-complete --reality-probe "<CMD>"`.
3. If `ws-delivery-status` exits 0 (`VERIFIED_COMPLETE`), close the current sub-issue, remove the current round's worktree/branch, and apply `smoke` section 2 when the repository has a release train. If `ws-delivery-status` exits 3 or the train fails, name the cause with its probe, then fix it through `1. init`, or revert the poison-pill PR and reopen its issue.

### Branch E: `VERIFIED_COMPLETE` (Physical proof achieved)
1. If subsequent sub-goals exist, do not pause or ask permission; return to `1. init` immediately.
2. When all sub-goals and the final release train finish, invoke `6. close` for the session-wide conversation subtext audit, final worktree sweep, production threshold check (`close` section 3), and lesson distillation.

## 3. Loop invariants

1. **Continuous Autonomous Drive (Zero Decision Offloading)**: Never ask permission between phases. The agent owns technical execution end-to-end. Stop only for a production change (Root section `Production reservation`) or a dangerous step (Root section `Agent levels`).
2. **Multi-Phase Goal Progression**: When goals require multiple phases, chain them sequentially through the state machine until all goals reach `VERIFIED_COMPLETE`.
3. **Zero self-grading**: Completion requires `ws-delivery-status --assert-complete --reality-probe '<cmd>'` to exit 0 (`VERIFIED_COMPLETE`). Without `--assert-complete`, exit 0 means only Stage 1 Landed.
4. **Anti-Exclusion Invariant**: Exclusion is not resolution; report skipped or exempted items honestly instead of hiding failures.
5. **Compaction resilience**: When resuming after disruption, run `ws-delivery-status --json` to recover state without asking the user what to do.
