---
name: close
description: "Step 6 of the flow. Session exit gate after the 1-5 loop: audit full conversation history and subtext, sweep worktrees/branches, check the Prod train threshold, and distill."
---

# close: session exit gate (Step 6, paired with smoke)

Run this when you stop, for any reason. `close` is the exit gate after the `1. init -> 2. audit -> 3. ssot -> 4. auto -> 5. smoke` loop: it audits the entire conversation history and subtext, sweeps any remaining worktrees/branches, closes the issue at Stage 1 / `smoke` completion, and checks the production threshold of section 3.

## 1. Choose the mode

Run `ws-delivery-status` to verify physical delivery state before ending.

To declare **Complete**, you MUST run `ws-delivery-status --assert-complete --reality-probe "<command>"`.
When the Workspace tier defines Complete and names its probe, that definition decides. The rows below apply where it is silent.

| Condition | Task Mode | Issue & Production Disposition |
|---|---|---|
| `ws-delivery-status --assert-complete ...` exit 0, single-PR scope or no service deploy | **Complete** | Clean up remaining worktrees/branches; acceptance walk (2.6); close issue; disposition `none` |
| `ws-delivery-status --assert-complete ...` exit 0, service change verified by `smoke` (Preview and/or the release train of the repository) | **Complete** | Clean up remaining worktrees/branches; acceptance walk (2.6); close issue immediately (train reopens on regression); disposition `staging` |
| `ws-delivery-status --assert-complete ...` exit 0, release Staging-verified by the record that the Workspace or Repo tier names (where it names none: by the reality probe 2.5, run against staging), also while a release promotion awaits the answer to `[PROD GATEKEEPER]` | **Complete** | Clean up worktree/branch; acceptance walk (2.6); close issue; disposition `staging` (`hold` when the owner answered "hold") |
| `ws-delivery-status --assert-complete ...` exit 0, release promotion task with owner "deploy" + prod verified | **Complete** | Clean up worktree/branch; acceptance walk (2.6); close issue; disposition `deployed` |
| `ws-delivery-status` exit 0 (Stage 1 only, no reality probe) | **Suspend** | Report state strictly as `Stage 1 Landed (Unverified)`; issue stays open |
| `ws-delivery-status` exit 1 (PR in review) | **Suspend** | Report state strictly as `In review` with PR URL |
| `ws-delivery-status` exit 3 (unmerged branch, draft changes, or probe failed) | **Suspend** | Run `auto` to merge or write handover |
| `ws-delivery-status` exit 4 (could not read git or GitHub) | **Suspend** | Fix the cause in `reasons[]` and re-run; never read it as a pass |

An umbrella issue closes with its last lane. Earlier lanes keep it open with a scope note.
Unmerged work is never Complete. Merge to main without a verified Business Reality Probe is never Complete.
Do not close the issue and do not delete the worktree in Suspend.
Never declare complete or done when `ws-delivery-status` exits non-zero.
Untracked files under `.agents/runs/` and unstaged submodule pointer moves do not block; the tool lists them.
Complete also needs the predecessor gone: each file, branch, worktree, stash or flag that this issue's change replaces is deleted, or the issue states why it stays. Delete only what this issue created or replaced. Never delete what another session's worktree or stash owns.
Push any local branch or record it in the handover so commits are never stranded locally.

## 2. Prove the running process is new

Skip this step when no process serves the change. Otherwise compare the process age with the file edit time.

```bash
python3 - "$FILE" "$PID" <<'PROBE'
import os, re, subprocess, sys, time

path, pid = sys.argv[1], sys.argv[2]
age = time.time() - os.stat(path).st_mtime
r = subprocess.run(["ps", "-o", "etime=", "-p", pid], capture_output=True, text=True)
raw = r.stdout.strip()
m = re.fullmatch(r"(?:(?:(\d+)-)?(\d+):)?(\d+):(\d+)", raw)
print(f"file changed {age:.0f}s ago; ps reports etime={raw!r}")
if r.returncode != 0 or not m:
    print("verdict: UNDETERMINED (ps gave no parseable etime: process gone, no permission, or other platform format)")
    sys.exit(2)
d, h, mi, sec = (int(x or 0) for x in m.groups())
elapsed = ((d * 24 + h) * 60 + mi) * 60 + sec
print(f"process running for {elapsed}s")
print("verdict: STALE (process is older than the edit, so it runs old code)" if elapsed > age
      else "verdict: FRESH (process started after the edit)")
PROBE
```

Use `ps -o etime=`. The keyword `etimes` exists only in procps-ng: macOS prints its keyword list to stdout and the output looks like a measurement.
Report "cannot measure" as UNDETERMINED. Never turn it into "not stale".

## 2.5 Business Reality Probe (verify the goal in physical reality)

Merge to main is Stage 1 only. Before declaring **Complete**, you MUST execute a physical reality probe proving the change works in reality. Use the probe that the Workspace tier names, when it names one:

1. **Data / Metrics / Factor tasks**: Execute live DB, API, or MCP query. Assert `records > 0`, `status == available` (reject `unavailable` or `lines: 0`).
2. **Refactoring tasks**: Run `git grep` for the deleted predecessor and run its guard test: no caller of the predecessor remains (reject peripheral lint fixes).
3. **Pipeline / Benchmark tasks**: Execute against real non-empty input datasets or statements (reject 0-transaction / empty accounts).
4. **Bugfix tasks**: Reproduce against the original failing trigger payload and verify it now succeeds.

If the reality probe fails, is empty, or is unperformed, the session MUST exit as **Suspend** (`Stage 1 Landed`), never Complete.

## 2.6 Acceptance walk and conversation subtext (skip when no issue closes)

1. Issue and PR text carry no acceptance; this walk does. Do not repeat per-round worktree checks already completed and reaped in Step 5 (`smoke`); for any remaining deliverable in the issue body, run the `smoke` section "Acceptance checks" and write one row: the check, where it runs again, the result.
2. **Conversation subtext audit**: Review the full session transcript and verify that every explicit owner request and implicit subtext (5W1H root cause, no over-engineered shims or prompt forks, data invariants, and cleanup of replaced artifacts) is resolved in code. Name only verified file paths, symbols, and checks observed on the merge commit.

## 3. Production gatekeeper (release promotion tasks)

Merge, staging deploy, and production deploy are three separate stages (`Stage 1 merge -> Stage 2 staging -> Stage 3 production`). When the Workspace or Repo tier defines a production release train and promotion threshold (such as a `release-train` or `deploy-evidence` skill), report all stages with evidence and follow that tier's prompt before dispatching production; other Repo-tier production paths follow Root `Production reservation` directly.

- Only a production change requires owner approval of a release, with the owner present (Root section `Production reservation`); a dangerous step waits for a yes (Root section `Agent levels`). Ask once, then finish the non-production close. Closing in silence is forbidden.
- Do not wait for the answer to close the issue: close it when the acceptance walk passes: at the Complete definition of the Workspace tier when it defines one, else on staging. Production state is not an issue state. Add no label.
- After a "hold", write the release tag and `hold` into a handover note with the command of section 4 (`local.md` when present).
- A "deploy" covers only the release it names. Immediately before a production dispatch, the owner must answer you live in this session; an earlier or relayed answer is not enough. Without approval, do not deploy production (Root section `Production reservation`).
- Refuse bare "deploy" keywords without release tags or commits. If the owner replies only "deploy", request explicit disambiguation naming the target: "Please confirm release target: deploy `<release>`". Without explicit approval, do not deploy production.
- Claim "deployed" only with an evidence chain: deployed artifact digest, ledger/record entry, and a real end-to-end probe.
- After the owner approves a production deploy, you own the whole loop, including the physical check. Never ask the owner to run a command.
- Follow `local.md` (when present) for any release-checkout delta board and ledger recording commands.

## 4. Suspend: handover and issue

Write the handover with four parts (using the memory command in `local.md` when present, and updating the GitHub issue). Include the exact next command.

1. **Done:** commit SHAs, changed files, tests that passed.
2. **Blocked:** the cause (CI, or a fact that the agent cannot get).
   List a step for the owner only when it needs the owner's hands or presence, for example a production deploy. Other examples: a setting that the agent token cannot change, a credential root.
   Other work is your next step. If a gate holds non-production work, the gate is the defect.
   Name the missing physical fact, then do the agent work that supplies it.
3. **Decisions:** contracts you fixed and assumptions you overturned.
4. **Next:** the first command for the next session. For each check due after the session, name where it is recorded: an issue comment, a label or a scheduled task. An in-session timer does not count.

## 5. Complete: clean up

1. Kill every background task, watcher, and subagent bound to the worktree. Removing a tree under a running task corrupts it.
2. Remove the CLI issue worktree `../<repo>_issue<N>_<slug>` only when idle, clean, unlocked, and merged (using the worktree garbage collector named in `local.md` when present). A `lsof` timeout or error counts as a busy tree. Never unlock a worktree or force-remove dirty or unmerged trees.
3. Delete the merged branch when `gh pr view <n> --json state,headRefOid,isCrossRepository` shows `MERGED`, no cross-repository head, and `git rev-parse <branch>` equals `headRefOid`.
   Run `git branch -d` first. A squash or rebase merge can make it refuse. The equal tip proves that nothing is lost, so `-D` is then safe. A host gate that blocks `-D` stays in force: leave the local branch and say so in the handover.
   Delete the remote branch only at that tip: `git push --force-with-lease=refs/heads/<branch>:<headRefOid> origin --delete <branch>`. GitHub may have deleted it already.
   The PR keeps `refs/pull/<n>/head`, so the commits stay recoverable. A different tip means commits that the PR did not merge: open a new PR for them or write them into the handover.
4. Close the issue with the merge proof when every row of the acceptance walk (2.6) passes. The disposition must be `none`, `staging`, `deployed`, or `hold`. Otherwise keep it open and post the failing rows as a scope note. Reopen an issue that the merge closed when a row fails, an open sibling lane of an umbrella issue remains, or a subsequent release train fails.
5. Tear down any preview environment created for this PR with the command that the Repo tier names, and delete scratch files. Record each leftover TODO in the handover.

## 6. Route each lesson (distill)

Every finding from the session has exactly one destination, or an announced discard. Use a read-only agent to decide.
The agent that wrote the code does not judge its own lessons.

Ask in order. The first YES decides:

1. True only this time (one SHA, one count, one temp path)? **Discard, and say so in the report.**
2. Do the Root bullet `Thin gates` (section `Engineering discipline`) and the Repo tier keep a check for it, and can a check catch it? **Build the check.** Add no other check.
3. Would it change a future judgment? **Write it as a criterion.** Choose the tier by what it depends on:
   - holds on any machine: Root rules;
   - holds only with this environment's shared infrastructure: Workspace rules;
   - holds only for this project's goal: Repo rules.
   If you cannot name the tier, you do not yet know what it depends on. Do not write it.
   Write it only at that tier. Delete each copy of it in skills, docs and memory in the same change.
4. Unfinished work, or state for someone else? **Issue or handover.**
5. A location of an external thing (dashboard, ticket, log path)? **Memory reference.**
6. True only for this checkout, or tier unclear? **Put it in the local holding area** for the read-only agent to place.

Red lines:

- **R1** No rule without the measurement that triggered it: which session, what went wrong, what it cost.
- **R2** Resident text holds criteria only. Move steps, lists, and templates to a skill and leave a pointer.
- **R3** The distiller is not the executor.
- **R4** Discard out loud.
- **R5** One invariant lives in one tier. Copies drift. A skill names the criterion and its tier instead of restating it. The pinned copies of Root `Production reservation` are the exception.
- **R6** A pointer must resolve to the same literal string in the target. A pointer to a dropped invariant disguises the loss as convergence.

A finding that is both a criterion and unfinished work becomes two records. One record inside an issue dies when the issue closes.

## 7. Report

Before ending the task, write a whole-task summary in the owner's language (and any format rules the Workspace tier adds), chunked for **screen-by-screen mobile review**:

- **One screen, one review unit:** Separate blocks with `---`. Give each block a short plain-language heading in the owner's language and at most 3–4 single-sentence bullets (~8–10 short lines total; no wide tables or multi-sentence nested paragraphs) so a reader on a phone judges one block per screen without horizontal scrolling.
- **No inline jargon or wide technical blocks:** Do not expose internal state labels (`Complete`, `Suspend`), English template headers (`Falsification Probe`, `Target`, `Command`, `Physical Output`), raw 64-char digests, or horizontal-scroll code blocks in the chat summary. Put verbatim CLI commands and raw stdout probe outputs in the GitHub issue or PR comment, and link to that comment with clickable HTTPS links.
- **Block order:**
  1. **Conclusion & Next Decision** — one screen stating in plain words whether the goal is finished or paused waiting on an owner-only decision, what that means for the owner, the merge proof link, and the single decision requested (if any).
  2. **Deliverables (one screen per deliverable or key decision)** — what changed, why it mattered, the measured result in one short line, and a direct clickable link.
  3. **Verification & Boundaries** — one screen naming where checks ran, what was not verified, and any discarded findings.
  4. **How It Was Checked** — one short screen describing the live check that would expose a broken or empty change, its plain-language result, and a clickable link to the issue or PR comment holding the exact command and raw output.
