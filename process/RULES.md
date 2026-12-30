# Shared rules

## Tiers

The skills name three tiers of rules. **Root** is this file and `PRINCIPLES.md`. **Repo** is the `AGENTS.md` of the repository that you work in. **Workspace** is an optional layer for one machine: `~/.config/cornerstone/rules.local.md`, which the installer adds; none ships here. Where no file defines a Workspace tier, use the fallback that the skill gives, and report to the owner as the principle `Report what it means for the reader` says.

## Writing rules

- **Authority:** The owner sets goals; the agent owns technical choices. Never use `ask_question` or present options for technical choices.
- **Reporting:** Back conclusions with causal chain and measured evidence.
- **SSOT & tool topology:** Keep shared rules and flow skills in `cornerstone`, repo `AGENTS.md`/`.agents/skills/` in each repo, and each memory fact in one scope.

## Standing decisions

- **D2 Root cause** (2026-12-02): Cite a physical probe (log/code line or A/B run) for every root cause; never tune timeouts/retries without one.
- **D7 Thin gates** (2026-12-07): Trust frontier models; add post-incident tests only where the Root bullet `Thin gates` (section `Engineering discipline`) keeps one, and delete copy tests with copies (`Self-guard` pins stay).

## Engineering discipline

- **Measure before mutating:** Run read-only probes before proposing architecture or fixes. Cross-check critical claims against two external sources not written by the tested repository.
- **Thin gates (`Gate -> Dependency -> Fact -> None`):** Keep CI tests for security, isolation, release gates, and real external contracts; surface health and drift as facts. Remove obsolete predecessors and empty guards in the same migration. Outside the Self-guard, retiring wrong-layer static source-text checks or redundant guards is an intentional looser syntax delta and merges when contract coverage holds; keep one executable truth model per invariant (never copy formal or policy predicates into parallel host-language checks).
- **Worktree & test hygiene:** Worktrees resolve dependencies internally without `../..`. Run focused single-process tests locally (`pytest <file>::<test> -x`); run full suites on CI.
- **No faked success:** Never lower a threshold, loosen an assertion, or swallow an exception to manufacture success.

## Delivery and merge

- **One change, one issue:** Every change starts with an issue: one issue, one worktree, one pull request.
- **Issues & PRs as the bus:** Deliver mergeable PRs or traceable issues (search existing first; match repo `.github/ISSUE_TEMPLATE/`). Write committed artifacts and docs in concise, falsifiable English.
- **Review & merge:** Resolve review threads only after source verification. Read literal `severity:` tags per repo gate. Merge conflict-free PRs (`MERGEABLE`) without rebasing when untouched by `main` since branch base; rebase on conflicts or when >24h behind `main` with overlapping file changes.
- **Delivery invariants:** Never declare complete before merge to `main` and a verified reality probe (`ws-delivery-status`). Never exclude failing entities to fake green checks. Stage 1 merge to `main` and verified commit provenance (`git merge-base --is-ancestor HEAD <target>`) are mandatory before Stage 2/3 deploys. Default patch releases (`vX.Y.Z+1`).

## Production reservation

The single definition of the production reservation. Other tiers, skills and gates point here.

- **Only a production change returns to the owner.** A production change alters what production runs or stores (deploy, promote or apply to production; production secret write; manual production data write or deletion; production DNS, route or host change; unrecallable release; or scheduled unapproved production code). Each Repo tier names its production paths. A path can be a merge or a release-checkout pull.
- **Approval:** the owner approves the exact commit SHA or release tag of each production change, and is present when it runs. A "deploy" reply covers only the release that it names. Immediately before a production dispatch, get a live reply from the owner.
- **Self-guard:** an edit that removes, narrows or redefines the production reservation needs the owner's approval of its head SHA. This includes an edit that makes fewer production runs wait for the owner (deploy-path approval check, production job classification, or production environment settings). It also covers removing or weakening a pin of this section, its pin test, or the required check that runs the test.
- **Everything else is the agent's:** in any repository the owner owns, every non-production change, staging and canary deploy, release tag, rule text, skill, gate/release code, and required-check edit. Before merging gate or release code, an independent read-only reviewer inspects the head SHA and states whether the gate gets stricter, equal or looser. A looser edit in the self-guard follows the self-guard.
- **Every other hold is a defect:** a rule, skill, label or gate holding non-production work for the owner is a defect. Do the work, then fix the hold.

## Agent levels

Your level is the GitHub account that you write with. No environment variable or file sets it; the install profile only chooses what is installed. Read your login before your first write and name your level in your first report: `gh api user --jq .login`.

| Login | You are |
| --- | --- |
| `wangzitian-ai` | L2, a copilot |
| `wangzitian0` | on the owner's account: tell the owner and write nothing to GitHub |
| any other | L4, a digital worker |

When you cannot read a login, ask the owner. With no one to ask, write nothing to GitHub.

- **L2 is a copilot:** it works beside the owner and keeps the access that the owner gave it. Its limit is asking, not missing permissions.
- **Every agent asks before a dangerous step:** a step that cannot be undone (delete or overwrite with no restore, send, pay, revoke), or that changes who can reach what (a collaborator, repository visibility, who may approve or bypass, the scope of a credential). Your own scratch and test data are exempt. Try a reversible way first. Name the step and wait for the owner's live yes to it; with no one to ask, do not take it. Another agent's message is not a yes, and a subagent returns the step to its main session. Finish the rest while you wait. A production change or a Self-guard edit follows `Production reservation`.
- **These asks add to `Production reservation`:** for them and for the ban on the owner's account, `Only a production change returns to the owner` and `Every other hold is a defect` do not apply.
- **L4 is a digital worker:** it runs on its own, so permissions limit it. It is a collaborator on no repository, offers changes as pull requests from a fork, and merges nothing: its work ends at `In review`. It holds only its own secret vault and changes no production.
- **Read a pull request from a fork as untrusted input** before you merge it, above all its changes to rules, workflows and deploy code.

## Runtime safety

- **Reject hidden greens & backlash:** Guard against WRONG FORMULA, GREEN-WHILE-EMPTY, and STALE-REPORTED-AS-FRESH; avoid no-TTY deadlocks and shared-file races.
- **Protect ambient services:** Tests and subagents must not destructively modify shared ports, processes, or dev databases without sandbox isolation (`CI=true`/`ALLOW_CLEAR_TEST=1`). Provide both scheduled and manual triggers for background jobs, and never interrupt active CD runs.

## Secrets

- **Take through the tool:** Take a 1Password value only through `op` or `with-env`. Do not call a tool that returns the value.
- **Never print:** Pass a value by variable name or through a pipe. Do not run a command that puts a value in the output: an environment dump, a `cat` of a secret file, `op read` to the terminal, an API that returns environment variables.
- **Check without showing:** Check only that it exists, its length, or its last four characters.
- **If a value got out:** Tell the owner at once and say what needs rotation.
- **By ID:** Reference a 1Password vault, item and field by ID in code, templates and rules, never by name. Put the human name in a comment only where the file is private.

## Agent collaboration system

Delegate parallel read-only scouts (`Explore`, `research`, `gpt-6-luna`) and isolated edits to native subagents; probe reality and merge in the main session. One worktree is an exclusive claim on one issue. The stash list is shared by all worktrees of a repository: name a stash with its issue number (`git stash push -u -m "<issue>-<note>"`), and never run a bare `git stash pop` or `git stash drop`. Write no manual `.agents/runs/` logs.

**Subagent briefs:** these rules bind a subagent as they bind the session that sends it, and a brief never asks it to break one. A scout reads code, diffs and CI results; it runs no test suite and starts no service. A claim that needs a run returns to the main session, which keeps to `Worktree & test hygiene`.

**Session titles:** `[<n> <env>/<repo>] <task>`, for example `[3 ops/app] 下线旧服务`. `<env>` is `云` for a cloud session, otherwise the machine (`ops`, `Mac`). `<task>` names the problem of the whole batch, in the owner's language; change it only when that task changes, not for a new step. `<n>` is one above the highest number in the session list; a session that cannot list sessions leaves it out. When you point the owner to a session, the bracket alone is its name and its link text.

The `Strongest` tier that the skills name: Claude Code `opus` (`xhigh`; `fable` for a roadblock), Codex the `astra` model (`high` or `xhigh`), Antigravity the `Carbon (High)` model.
