# MeiFlow Current Architecture Audit and Documentation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reconcile the MeiFlow documentation with the current working-tree implementation, record duplicate logic and business-model gaps, and publish a source-grounded optimization order without overstating device evidence.

**Architecture:** Inspect production reachability from `control`/filter plists through `Makefile` and `Tweak.xm:%ctor`, then follow the actual Runtime, SmallWindow, QuickReply, Barrage, Preferences, and Camera call chains. Keep platform-specific ABI/state isolated and document only safe shared value policies, validators, and host-selection results.

**Tech Stack:** Objective-C/Objective-C++, C, Theos RootHide tweak targets, CFMessagePort/Darwin notifications, shell source-contract tests, Markdown documentation.

**Spec:** User request in the active conversation: audit the current architecture and implementation from code, update documentation, identify duplicate logic and business-design deviations, and propose practical optimizations.

## Global Constraints

- Treat the current working tree as the audit subject; do not infer production behavior from file presence, old packages, or historical docs.
- Preserve QQ/WeChat/Douyin identity, inventory, Store, unread, route, and private ABI boundaries.
- Keep source, focused tests, full offline tests, build/package identity, and device E2E as separate evidence classes.
- Do not make unrelated production refactors while updating the audit documentation.

### Task 1: Reconstruct current production topology

**Files:**
- Read: `control`, `MeiFlow.plist`, `MeiFlowCamera.plist`, `Makefile`, `Tweak.xm`, `Runtime/MFRuntimeSupport.m`
- Read: `Runtime/MFInterprocessBridgeCore.*`, `QuickReply/MFPlatformQuickReplyTransport.*`, `SmallWindow/Service/*`, `Barrage/*`
- Record: exact file and line references in the audit document

- [x] **Step 1: Verify package and process boundaries**

Run:

```sh
nl -ba control
nl -ba MeiFlow.plist
nl -ba MeiFlowCamera.plist
nl -ba Makefile
nl -ba Tweak.xm | sed -n '262,367p'
```

Expected: a process matrix showing the OS gate, notification-extension early returns, Preferences narrow branch, UIKit/Barrage/Keyboard admission, platform QuickReply startup, SpringBoard services, delayed SmallWindow startup, and `mediaserverd` camera target.

- [x] **Step 2: Verify IPC and state ownership**

Run:

```sh
rg -n 'MFBridge.*MessageID|CFMessagePort|PortName|Darwin|startSpringBoardServerState|startClientWithProcessGeneration' Runtime Barrage QuickReply Tweak.xm
rg -n 'workersByBundle|retainedBackgroundTasks|recordsByBundle|processGeneration|revision|authoritative' SmallWindow QuickReply Barrage Runtime --glob '*.{m,h,c,inc}'
```

Expected: one shared Runtime/Barrage/Scene/Keyboard/Camera port separated by message IDs and three dedicated platform QuickReply ports, plus the Router/Worker/Service ownership split and generation/revision contracts.

### Task 2: Publish the current-code audit

**Files:**
- Create: `docs/AUDIT-2026-09-20-CURRENT-CODE.md`
- Modify: `docs/README.md`
- Modify: `README.md`

- [x] **Step 1: Write the source-grounded architecture section**

Include a process/target matrix, actual `%ctor` order, IPC topology, SmallWindow ownership, QuickReply platform split, Barrage admission, Preferences behavior, and Camera boundary. Every claim must point to a current source file and line range.

- [x] **Step 2: Write the duplicate-logic assessment**

Classify each finding as safe to share, intentionally isolated, or stale/unreachable. Cover host selection, identity/value validation, SmallWindow identity checks, diagnostic hook installation, legacy transport/source files, and repeated hard-coded platform identifiers. State the risk and the smallest safe follow-up.

- [x] **Step 3: Write business-fit gaps and optimization order**

Record the current single-bundle/single-session model, no multi-account contract, notification-platform asymmetry, Barrage short TTL/fail-drop behavior, no message-send UI despite the QuickReply name, and the missing same-candidate device matrix. Give P0/P1/P2 actions with acceptance evidence for each.

- [x] **Step 4: Add the audit to the documentation index**

Add the new audit as the current-code review entry and link it from the root README without changing historical documents.

### Task 3: Update stale current-state wording

**Files:**
- Modify: `docs/ARCHITECTURE.md`
- Modify: `docs/BUSINESS-CONTRACTS.md`
- Modify: `docs/DEVELOPMENT.md`
- Modify: `SmallWindow/README.md`
- Modify: `QuickReply/README.md`
- Modify: `Barrage/README.md`

- [x] **Step 1: Reconcile dates and current-worktree caveats**

Point current readers to the 2026-09-20 audit, preserve 340 artifact history, and state that the dirty working tree is newer than the stored 340 package identity where applicable.

- [x] **Step 2: Correct only verified wording**

Keep platform isolation and evidence boundaries intact. Remove or qualify any statement that treats a compiled-but-never-started legacy class, an old package, or a source test as current runtime behavior.

### Task 4: Verify the documentation and implementation boundary

**Files:**
- Test: repository shell/source-contract suite and Markdown links

- [x] **Step 1: Run syntax and link checks**

Run:

```sh
sh -n build.sh tests/run.sh
git diff --check
python3 - <<'PY'
from pathlib import Path
import re
for path in [Path('README.md'), *Path('docs').glob('*.md'), Path('SmallWindow/README.md'), Path('QuickReply/README.md'), Path('Barrage/README.md')]:
    for match in re.finditer(r'\]\(([^)#]+)(?:#[^)]+)?\)', path.read_text()):
        target = match.group(1)
        if target.startswith(('http://', 'https://', 'codex:')):
            continue
        assert (path.parent / target).resolve().exists(), f'{path}: {target}'
print('markdown links ok')
PY
```

Expected: all commands exit 0 and the new audit is linked from the current documentation entry points.

- [x] **Step 2: Run the complete offline suite**

Run:

```sh
unset DEVELOPER_DIR
bash tests/run.sh
```

Expected: exit 0; report this separately from any unavailable device/ABI evidence.

- [x] **Step 3: Review the final diff**

Run:

```sh
git status --short
git diff --stat
git diff -- README.md docs/README.md docs/AUDIT-2026-09-20-CURRENT-CODE.md docs/ARCHITECTURE.md docs/BUSINESS-CONTRACTS.md docs/DEVELOPMENT.md SmallWindow/README.md QuickReply/README.md Barrage/README.md
```

Expected: only documentation and the plan are changed by this audit; pre-existing working-tree modifications remain clearly distinguishable.
