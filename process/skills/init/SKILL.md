---
name: init
description: Step 1 of the five-step flow. Run before any change. Inventory existing tools, read the original design intent, recall memory, claim the issue, and create an isolated worktree.
---

# init: question the requirement, inventory, isolate

Run this before the first edit.

## 1. Inventory before you build

Before writing code for any well-defined module, check existing tools in two orders:

1. **Check the repository first**: Read the repository's capability index (when present) and scan existing shared modules and CLIs. If an existing component covers the need, reuse it directly and do not build private alternatives.
2. **Check mature open-source packages and built-in CLI features next**: For any well-defined problem (such as linting, secret scanning or injection, plan or backup encryption, schema validation, or parsing), search for a mature, actively maintained open-source package or native CLI feature and adopt it directly instead of writing a custom implementation.
3. **Write only the missing glue**: Build custom code only when neither the repository nor a mature package covers the domain-specific logic, keep it minimal, and register any new shared capability in the repository index in the same PR.

## 2. Read the original intent before you change a mechanism

- Find the issue, PR, or SSOT page that created the mechanism. Read it first.
- Write one sentence: "This exists because ...". If you cannot, you are not ready to change it.
- A fix that "does not take effect" needs the deep cause. Check that the host really loads the file. Do not retry the same edit.

## 3. Recall

Use the `recall` skill for the four-level search. Read hits as claims, not facts: check current code.

## 4. Scan issue and claim the lock

- Read the latest issue discussion (`gh issue view <N> --comments`).
- Search for an existing issue before you create one. Update it when it exists. Put symptoms that share one root cause in one issue.
- Write a new issue to the issue form of its type: defect (`issue.yml`), task, idea or incident.
  - Read the form in `.github/ISSUE_TEMPLATE/` of the repository. When it has none, read the `.github` repository of the same owner.
  - Use each form label as a `###` heading, in the order of the form. Fill each required field.
  - Paste evidence: the command, the verbatim output, a commit SHA or a link. Do not paraphrase it.
  - Write `Not measured` in a field that you did not measure.
  - Create the issue with `gh issue create --body-file <file>`. A body in a double-quoted shell string runs its backticks.
- Another worktree or running process for the same issue is an active lock. Do not take over. Match the full token:

```bash
git worktree list | grep -F "_issue<N>_"
```

A substring match is wrong: `issue12` would match `issue123`.

- **Scan open production decisions**: when the Repo tier names a release train skill, run its section "Read the state".
- **Scan stale leftovers**: remove idle, clean, unlocked sibling worktrees and local branches whose commits are already contained in a merged PR (use the environment's worktree garbage collector when `local.md` names one). Never unlock a worktree or force-remove dirty or unmerged worktrees. Never remove a worktree under `.claude/worktrees/` or `~/.gemini/antigravity/worktrees/`: their apps own them.

## 5. Parallel Init Scouting

For complex tasks or large repositories, dispatch parallel native read-only subagents across the 4 checks:
- **1. Key List**: Scans the repository capability index (when present) and shared tool directories for reusable components.
- **2. Intent & History**: Runs git log search for past PRs touching the target subsystem.
- **3. Memory Recall**: Searches persistent memory across projects when configured (`local.md`).
- **4. Worktree Locks**: Checks active worktrees and process locks across repositories.

## 6. Create the worktree

- Name: `<repo>_issue<N>_<slug>`. Branch: `feat/issue<N>-<slug>`. Base: the latest `origin/main`.
- Never edit in a shared checkout (`git add` shares `.git/index`).
- The worktree must work alone. Tools and tests must not use `../..` to find files outside it.
- Follow `local.md` (when present) for any workspace-specific directory registration step.

## 7. Report the baseline

Report five items: the goal, your GitHub login and level (Root section `Agent levels`), the tools you reuse, the facts you recalled, the worktree path. Use the owner's language and the report format of the Workspace tier, when it defines one.
Do not execute test suites during baseline reporting. The baseline report is task metadata only.
