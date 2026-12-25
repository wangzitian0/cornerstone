---
name: recall
description: Search persistent memory, git history, and repository SSOT before work. Use at session start, when taking a new task, or when investigating past decisions and rule rationale.
---

# recall: look up before you act

Never invent history or guess the rationale behind architecture and rules. Always retrieve physical evidence before acting or explaining past design decisions.

## Four-level deterministic retrieval protocol

When investigating past decisions, incident context, or rule rationale, execute this four-level retrieval chain:

```
Level 1: Authoritative SSOT check (rules and repository contracts)
   ↓
Level 2: Persistent memory search (when configured in local.md)
   ↓
Level 3: Git commit archeology (git log -p / git log --grep)
   ↓
Level 4: Physical runtime verification (logs, live probes, exit codes)
```

### Level 1: Authoritative SSOT check
- Inspect the authoritative rule and contract sources directly (see `AGENTS.md` and `local.md` when present) rather than relying on stale snapshots.

### Level 2: Persistent memory search
- When a memory store is configured (`local.md` or `bm_search` with `all_projects=true`), query exact keywords (e.g. `audit`, `architecture`, `decisions`, `sessions`, `handover`).
- Read full notes rather than relying on short search excerpts.

### Level 3: Git commit archeology
- When the question asks "why is this designed this way" or "when did this change":
  - Run `git log -p -n 3 -- <target-file>` to read the exact diff and commit message.
  - Run `git log --grep="<keyword>" --oneline` to find the introducing PR and measured failure evidence.
  - Read the exact problem description. Do not synthesize or assume rationale.

### Level 4: Physical runtime verification
- When a tool, worker, or command fails:
  - Inspect native host subagent transcripts and command exit codes.
  - Run zero-token host introspection where supported (`local.md`, `claude plugin validate`, `codex debug prompt-input`).
  - Check physical git status and branch locks: `git status -s`, `git worktree list`.
  - Never classify a transient network or rate-limit failure as an architectural conflict.

## How to use results

1. **Empty result:** Continue silently. Report "no memory found" only when the owner asks.
2. **Cite briefly with anchors:** Cite the conclusion, date, commit SHA, note id, or exact line numbers (`file#Lxx-Lyy`). A statement without an anchor equals an invention.
3. **Code wins over memory:** Memory records a past decision. The live code is the present fact. On conflict, follow the code, cite both, and report the drift.
4. **Anchor small-model screening:** When a light model screens notes or a knowledge base, its output must carry anchors (`file#Lxx-Lyy` or note permalink).
