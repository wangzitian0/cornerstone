---
name: ssot
description: Step 3 of the five-step flow. Delete first, then converge on one source of truth. Use for refactors, dead-code removal, contracts, projections, and drift.
---

# ssot: delete, then keep one source

Order matters: delete the part, then simplify what remains.
Never optimize a step that should not exist.

## Rules

1. **Delete before you add (Occam's razor & anti-overengineering).**
   Before writing code, state the **5W1H root cause** and why unit, CI, and E2E guards missed it. Reject complexity that masks data or model defects (such as per-case prompt forks, speculative wrappers, or band-aid flags).
   When custom scripts or helpers re-implement a well-defined commodity module (linters, secret loaders, plan or backup encryption, schema validators), replace them with a mature open-source package or native CLI primitive and delete the hand-rolled code in the same change.
   Verify the core path works before adding guards or wrappers. Delete speculative guards that protect broken or unused paths.
   **Never rationalize a legacy bypass shim as a feature:** When auditing `skipped_*`, `deferred`, `manifest_only`, `waiver`, or magic-number thresholds, never report them as cost-saving optimizations. State the upstream defect they were hiding, fix the upstream producer, enforce fail-closed validation downstream, and delete the bypass in the same change.
   Distinguish dead or pass-through glue from domain ontology and causal fault-to-outcome modeling layers: preserve human-readable causal bridges even when tests stay green without them.
2. **One fact, one source.** Name the single editable source before you write code. Close every other edit point.
   For formal or policy invariants, keep one executable model: feed extracted structured data into that model rather than duplicating inequalities in imperative host code.
   Derived files carry `DO NOT EDIT`, come from a one-way tool, and can be deleted and rebuilt at any time.
   Never hand-edit a derived file. A hand edit is a drift candidate: move it into the source.
3. **Remove the predecessor in the same change.** After the new mechanism works and equivalence is proved, delete the old code, old files, and old docs in the same PR. No `@deprecated`, no "delete later".
4. **Re-aim every guard after a deletion.** A guard written for the old structure can stay green and check nothing. Make the guard fail on the old shape first, then repoint it.
5. **Read the original intent first.** An agent once changed a mapping without asking why it was split from the content source. Read the issue that created the structure. Keep a split that has a reason.
6. **Keep global configuration minimal.** Each directory reads its own rendered artifact. A tool reads only that artifact. Global user directories belong to user-managed tools.
7. **Check reachability.** From the entry points (main, routes, CLI commands), compute what is called. Written but never read is waste: delete it. Read but never written is a defect: fix it.
8. **Contract first.** Lock signatures, schemas, and the observable endpoint before the internals. Prove equivalence with real inputs on old and new paths. Run staging first when a scheduler or alert stack changes.
9. **MECE public surface:** Keep public CLI commands and primitives mutually exclusive and collectively exhaustive, removing overlapping flags and bypass scripts in the same change. For multi-step refactors, verify non-loss at function level and map each user problem to its closing step.

## Mechanical Gates (MANDATORY)

An `ssot` pass fails closed unless every gate below passes with physical command output:

1. **Predecessor Deletion**:
   - Every new abstraction, shared helper, or unified entry point MUST delete its predecessor in the same PR.
2. **Cross-Package & Standalone-Script Convergence Gate**:
   - When extracting a contract or helper into an SDK or shared module, migrate all in-repository callers and delete the local copy in the same change. Verify zero remaining local definitions with `git grep`.
   - Never duplicate dataclasses, registries, or parsers inside standalone or piped scripts via `try: ... except ImportError:` fallbacks. Keep one authoritative definition and inline or pass it mechanically at the boundary.
3. **Zero-Caller Speculative Code Gate**:
   - Every new public function, class, dataclass field, or CLI flag MUST have at least one production caller in the same diff.
   - Delete pass-through aliases (`_X = X`) and unused re-exports (`__all__` entries with zero external imports).
4. **Contract & Zero-Caller Verification Gate**:
   - Prove behavioral consolidation with real contract tests on the single source of truth; pure dead-code deletion requires `git grep` zero-caller proof plus existing gates green, and MUST NOT add source-regex or AST static-police unit tests.

## Parallel SSOT Scouting

Before major refactors, dispatch parallel read-only scouts on the relevant drift surfaces: call-graph reachability and dead code, duplicate configs/schemas across layers, empty or tautological guards/tests, deprecated shims whose replacement landed, scattered magic constants, and doc-vs-code invariant drift.

## Report

Report to the owner in the format that the Workspace tier defines, when it defines one. The evidence is a verification table with three columns:

| Deleted Predecessor (`file#Lxx`) | Single Source (`file#Lxx`) | Contract Test / Zero-Caller Proof |
|---|---|---|
