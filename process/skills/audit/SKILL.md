---
name: audit
description: Step 2 of the five-step flow. Runs adaptive adversarial scout rounds with parallel read-only subagents to falsify claims.
---

# audit: try to prove it wrong

A system's own tests, CI, and issue states are claims written by the system. A test cannot catch its author's premise.
Audit runs **1 to 3 adaptive adversarial rounds** sized to change risk, using parallel read-only subagents (`Explore` in Claude, `research` in Antigravity, `gpt-6-luna` in Codex).

## Phase 0: Touch Reality (run before any scout)

1. **Label the delivery state.** Run `ws-delivery-status` (the `z` skill holds the canonical state table). Never report `Done` or `Complete` before merge and a passing Business Reality Probe (`VERIFIED_COMPLETE`).
2. **Touch two independent oracles** that this repository did not write: the vendor or upstream source, and the real runtime (database query, byte check with sha256, scheduler failure log, staging against production). Operate the real surface (the real TUI or the browser) when the claim is about user behavior.
3. **Scan the three failure shapes.** Each passes lint, tests, and CI.
   - WRONG FORMULA: one formula breaks an edge case.
   - GREEN-WHILE-EMPTY: a filter removes all rows and the job reports success.
   - STALE-REPORTED-AS-FRESH: stale data carries a fresh label.
4. **Implausible output is evidence (5W1H & test-layer leakage).** Explain it before you propose anything else. State the **5W1H root cause** with physical evidence (logs, SQL counts, or UI/API payloads, never guesswork) and explain why unit tests, CI, and E2E checks failed to catch it.
5. **A score must come from executed checks.** Run the command, record the exit code, and cite it. A score without a command is not reported.
6. **Disclose.** Name the inputs you did not verify, the sample size, the data age, and the oracles you did not use.
   Ask "Sufficient?" (could an unverified input overturn the conclusion?) and "MECE?" (overlap or orphan?). A troubling answer is a finding.
7. **Facts block.** At the start of an audit, run a read-only command that prints:
   - Per repository touched by the audit: `HEAD` commit SHA, `origin/main` commit SHA, and dirty status flag.
   - Skill source: the skill bundle root each host loads and its commit (`git -C <root> rev-parse HEAD`).
   - Settings: Effective value and configuration source of each setting the audit depends on.
   The audit report must include this block before any scout findings.
8. **One claim, one statement kind.** State a decision rule that the diff must keep. Do not join it with an outcome that the change must alter.

## Four gates

1. **The auditor must read code.** Dispatch native read-only subagents in parallel with direct disk read access to target files, diffs, and contracts. Never ask an auditor to judge code that the auditor cannot see.
2. **See each new test fail first.** Run only the target test case on unfixed code and confirm RED (`pytest <file>::<test> -x`).
3. **Re-review every fix independently.** The reviewer gets only the new code, not the defect story. For a security fix, ask for "the second chain from the same entry".
4. **Screening output carries anchors.** Each fact cites `file#Lxx-Lyy` or a note id. The main session reads 1 to 2 anchors before a decision. Lossy small-model summaries hide facts.

## High-Leverage Audit Criteria

Focus adversarial review on the four highest-signal dimensions rather than filling synthetic checklists:

1. **Contract protection surface:** Non-loosening applies strictly to `Production reservation` (`Self-guard`) and ratified domain/security contracts. Deleting wrong-layer static source-text heuristics in favor of official compilers, behavioral tests, or runtime probes is sound convergence, not a blocking regression.
2. **Single executable truth engine:** Verify each business or mathematical invariant has one executable definition. When modeled in Z3, Cedar, or OPA, conformance checks must bind extracted data into that same model rather than hand-copying parallel host-language inequalities.
3. **Non-tautological falsification witness:** Every safety proof, theorem, or guard must fail with a concrete counterexample when its control is removed. Reject `A => A` tautologies, `assert True`, over-mocking, and `GREEN-WHILE-EMPTY` filters.
4. **Runtime & boundary leaks:** Check breaking contracts, semantic drift, swallowed errors, lock/process leaks, and SSOT mismatches with executed physical probes.

## Adaptive Review Flow

1. **Discovery:** Dispatch parallel read-only scouts over the criteria above. Output defect hypotheses with exact `file#Lxx-Lyy` anchors and structured verdicts (`holds` / `breaks` / `unknown`).
2. **Adversarial confrontation (when contested or high-risk):** Pair opposing scouts (Red Team vs Blue Team) on the same claim; disagreements isolate real risks.
3. **Blind verification & Touch Reality:** Fresh read-only scouts blind-verify surviving broken claims while the main session executes read-only probes to confirm or reject each finding.

### Findings and Probe column

Report to the owner in the format that the Workspace tier defines, when it defines one. The evidence is the findings table:

| claim | worker verdicts | probe (command, exit code) | status |
|---|---|---|---|

Every finding must cite an executed physical probe (`command`, `exit code`). Findings without an executed probe show `unprobed` and are not counted as confirmed in the summary line.

## Exit rule

- **Stop as soon as a round leaves no open finding** (up to 3 rounds max). A HIGH finding still contested after round 3 escalates to the Strongest tier.
- **Terminal Round**: The final round is audit-only. It edits no code.
