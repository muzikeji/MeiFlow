# MeiFlow Baseline Cleanup Implementation Plan

> **For agentic workers:** Execute this plan inline with evidence checkpoints. Do not reset the existing dirty worktree.

**Goal:** Consolidate the current MeiFlow worktree into one documented baseline, remove only superseded or unreferenced documentation, regenerate build identity, build the newest package from the same tree, and create one local baseline commit.

**Architecture:** Keep source wiring authoritative through `Makefile`, filter plists, `control`, `Tweak.xm:%ctor`, and the production source lists. Keep one current documentation spine under `README.md` and `docs/`, while preserving unique device/ABI evidence and operational safety notes. Build from a temporary copy of the exact worktree and record package identity separately from historical evidence.

**Tech Stack:** Theos RootHide, Objective-C/C, shell source tests, Python build identity generator, Debian package tooling, Git.

**Spec:** User request and current-code audit; no new runtime behavior is introduced by this plan.

## Global Constraints

- Preserve all existing authorized source changes; do not reset, checkout, or overwrite the dirty worktree.
- Keep support scope at iOS 17.1.1 / RootHide / arm64e unless current source says otherwise.
- Treat source wiring, focused tests, full offline tests, build/package, and device E2E as separate evidence classes.
- Preserve unique device/ABI evidence; delete only duplicate, superseded, generated, or unreferenced documentation.
- Never include credentials, signed URL query strings, or private keys in documentation or logs.
- Create exactly one local baseline commit; do not push, amend, or rewrite history.

---

### Task 1: Freeze current baseline facts

**Files:**
- Read: `Makefile`, `MeiFlow.plist`, `MeiFlowCamera.plist`, `control`, `Tweak.xm`, `Runtime/MFRuntimeSupport.m`
- Read: `docs/*.md`, module READMEs, `docs/history/*`
- Create: `docs/BASELINE.md`

- [x] Record branch, HEAD, dirty-tree counts, package timestamps, target identities, injection filters, runtime OS gate, source-list counts, and current verification status.
- [x] Mark package artifacts as historical until the new build is generated from the same tree.

### Task 2: Classify and clean documentation

**Files:**
- Modify: `README.md`, `docs/README.md`, `docs/ARCHITECTURE.md`, `docs/BUSINESS-CONTRACTS.md`, `docs/DEVELOPMENT.md`, `docs/CONSTRAINTS.md`, `docs/PITFALLS.md`, module READMEs
- Preserve: unique files under `docs/history/` and `device-access/README.md`
- Delete: only duplicate/superseded/unreferenced docs identified by reference scan

- [x] Build an inventory of current, historical, generated, and unreferenced documents.
- [x] Update canonical documents to point to `docs/BASELINE.md`, identify the current worktree as the audited candidate, and avoid claiming stale 331 build/test evidence as current.
- [x] Remove duplicate historical summaries only after checking inbound references.
- [x] Keep unique device/ABI evidence and history index references.

### Task 3: Regenerate project/build identity

**Files:**
- Read/modify only if required: `control`, `MFVersion.h`, `scripts/generate_build_identity.py`
- Create during build: generated build identity in temporary build tree

- [x] Determine the next package identity from the current project versioning rules; do not alter unrelated product/version fields.
- [x] Ensure control, generated identity, package filename, and baseline document agree.
- [x] Keep package identity distinct from runtime support version and report schema.

### Task 4: Verify and build the same candidate

**Files:**
- Run: focused source tests, `tests/run.sh`, `build.sh FINALPACKAGE=1`
- Inspect: resulting package metadata, payload, source/build identity, and hashes

- [x] Run syntax and source-diff checks before broad tests.
- [x] Run full offline test entry if dependencies permit; record exact exit status and failures.
- [ ] Build from the current tree using the temporary-copy workflow in `build.sh`.
- [ ] Inspect package identity and payload without treating it as device proof.

### Task 5: Record and commit one baseline

**Files:**
- Modify: `docs/BASELINE.md`, canonical docs if verification changes their status
- Commit: all intended source/doc changes once

- [ ] Re-run `git diff --check`, inspect status, and verify no credentials or private keys are staged.
- [ ] Stage only intended project changes; exclude `.playwright-cli`, `outputs`, generated packages, device logs, and unrelated secrets.
- [ ] Create one local commit named `chore: establish meiflow baseline`.
- [ ] Re-read the commit and record its hash in the final report.
