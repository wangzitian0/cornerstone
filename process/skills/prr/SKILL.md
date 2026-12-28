---
name: prr
description: PR review mechanics. Weigh unresolved review findings by severity, verify each against source, reply before you resolve, and check the merge gate on one head SHA.
---

# prr: review threads and the merge gate

`auto` calls this skill. Use it alone when only the review loop is needed.

## Blocking threshold

Each repository uses the single weighted literal `severity:` standard (`high = 1.0`, `middle`/`medium = 0.5`, `low = 0.25`; unlabelled counts as `middle = 0.5`), enforced by `ws-pr-gate` or the repository's merge gate:
- **Blocking threshold:** A total unresolved weight of `1.0` or more blocks the merge (`AGENTS.md`). Two middles or four lows block like one high.

Read the literal `severity:` tag; do not infer severity from tone. Let the repository's gate tool compute the verdict rather than estimating manually. Reviewer platform errors, timeouts, or unparseable reviews warn and do not block. Copilot review is strictly optional and non-blocking (never request or wait for Copilot to merge). When Copilot is absent or quota-exhausted, rely on CI checks and an independent read-only audit where required.

## Thread rules

1. **Read the source.** The GitHub diff can redact text: `Bearer {token}` appears as `Bearer ******`. Check the local file before you judge a report.
2. **Reply, then resolve.** The reply cites evidence: a commit SHA, a test command, or a line link. "Fixed" alone is not a reply.
3. **Settle each finding; do not just fix it.** First name the requirement that it threatens. Then take one of three: delete the code it lands in, decline it with a written reason, or fix it. Example: fixing every finding more than doubled one change's extraction code, and its hand-written parsing was removed later.
4. **Resolve only what you verified** as deleted, declined, fixed or obsolete. Never resolve an ambiguous or unverified thread.
5. **False report.** Decline it with the evidence and remove its cause. Add a test only where the Root bullet `Thin gates` (section `Engineering discipline`) and the Repo tier keep one.
6. **Stop below the threshold.** Once every finding has its requirement named and the unresolved weight is below the blocking threshold, reply that what is left stays as it is, and open no further review round for it. A review that the production reservation or the Repo tier requires still applies, on the current head.

## Merge gate

- Checks, review, and merge refer to the same head SHA. A result from an older head does not count.
- Every required check (`blocks_merge: true`; for `ws-pr-gate`, a context of `required_status_checks` in the rulesets of the base branch) ends in success. Pending, skipped, cancelled, missing, and unreadable all count as unmet. A skipped check that is not required is listed, not judged; a failed one still blocks.
- Let the gate tool compute the decision. Do not read a check table by eye.
- Run the merge gate that the Workspace or Repo tier names for the repository; where neither names one, run `ws-pr-gate` (see `AGENTS.md` and `local.md`). Use the exit code only. Do not grep the output text.
