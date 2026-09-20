# MeiFlow Runtime Boundaries Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 收敛当前已确认的 host 选择、平台 identity 读取、异步恢复和启动责任边界，并用当前候选包与 USB 设备证据验证行为。

**Architecture:** 保留 QQ、微信、抖音私有 ABI、native route、live-v2/legacy Store 和 SmallWindow owner 状态隔离。只抽无副作用的结构化 Scene host 选择、微信 identity reader、SmallWindow validation value，以及 generation-bound 的抖音 retry policy；Preferences 使用独立设置图标窄分支，diagnostics 使用显式两阶段 API；不把不同业务状态机合并成一个通用 runtime。

**Tech Stack:** Objective-C/Objective-C++ Theos RootHide tweak, UIKit, Foundation, shell source tests, existing `tests/run.sh`, USB `iproxy` + SSH on iOS 17.1.1.

**Spec:** `docs/AUDIT-2026-09-18-SOURCE-ARCHITECTURE.md`

## Global Constraints

- 保持 RootHide `arm64e`、deployment target `17.1`、runtime gate `iOS 17.1.1`。
- QuickReply 平台 identity、inventory、unread、Store 和 native route 继续隔离。
- Darwin notification 仍只负责唤醒，不成为可靠 payload 或 ACK。
- 所有异步 completion 必须绑定 request/generation/object/handle 等当前身份。
- 不以旧包、旧设备日志或离线测试替代当前候选设备 ABI/E2E 证据。
- 每个行为改动先写失败测试，确认失败后再改生产代码。

---

### Task 1: 统一 UIKit Scene host selection

**Files:**
- Create: `Runtime/MFSceneHostSelection.h`
- Modify: `QuickReply/MFQuickReplyVisibleSurface.m`
- Modify: `Barrage/MFAppSceneStatePublisher.m`
- Modify: `Barrage/MFBarrageController.m`
- Test: `tests/MFSceneHostSelectionSourceTests.sh`

**Interfaces:**
- Produces: `MFSceneHostSelection()` returning a structured result with unique host, Scene/window identity, counts, ambiguity and failure reason; the legacy window-only helper remains compatibility-only.
- Consumers: QuickReply visible controller, Scene state publisher, Barrage host selection.

- [x] **Step 1: Write the failing source contract test**

Require all three production consumers to include the same helper and forbid direct first-match key-window loops in their host selection methods. Run the test and confirm it fails against the current source.

- [x] **Step 2: Add the header-only pure selection helper**

Implement one UIKit-only helper that considers foreground-active `UIWindowScene` objects, rejects multiple active key windows, accepts one eligible key window, and otherwise accepts only one eligible normal fallback window. It must not mutate UI or choose by enumeration order.

- [x] **Step 3: Replace the three local selectors**

Use the helper in `MFQuickReplyCurrentVisibleController`, `MFAppSceneStateHostWindow`, and `MFBarrageController` while preserving each consumer's controller traversal and Barrage lifecycle semantics.

- [x] **Step 4: Run focused and full tests**

Run `sh tests/MFSceneHostSelectionSourceTests.sh`, the current QQ/Scene/Barrage focused tests, then `DEVELOPER_DIR=/Library/Developer/CommandLineTools bash tests/run.sh`.

### Task 2: Make startup ownership explicit without removing Preferences Scene capability

**Files:**
- Modify: `Tweak.xm`
- Modify: `Barrage/MFForegroundBarrageClient.m`
- Modify: `tests/MFAppClientPolicyTests.sh`
- Modify: `tests/MFSmallWindowUnifiedArchitectureSourceTests.sh`

**Interfaces:**
- Preferences is a settings-hook process and is admitted by a narrow `%ctor` branch before generic Scene/Lifecycle/Keyboard/Barrage startup.
- Make the direct `%ctor` Scene start the sole normal ownership path; Barrage client startup no longer starts the publisher.

- [x] **Step 1: Add failing source assertions for explicit ownership**
- [x] **Step 2: Introduce a narrowly named `MFAppSceneStatePublisher` ownership comment/guard contract**
- [x] **Step 3: Move Preferences to the settings-hook narrow branch and remove ambiguous “Barrage starts Scene” ownership wording**
- [x] **Step 4: Run the existing app-client and integration source tests**

### Task 3: Deduplicate WeChat identity extraction

**Files:**
- Create: `QuickReply/MFWeChatIdentityReader.h`
- Modify: `QuickReply/MFWeChatLiveDisplayProducer.m`
- Modify: `QuickReply/MFWeChatSourceRelativeRouter.m`
- Test: `tests/MFWeChatIdentityReaderTests.sh`

**Interfaces:**
- Produces: platform-private, side-effect-free reader for `GetContact` and `m_nsUsrName`, including exact signature checks and accepted username result.
- Consumers retain their own route/producer state and failure semantics.

- [x] **Step 1: Write and run the failing reader source test**
- [x] **Step 2: Implement the shared reader header/helper**
- [x] **Step 3: Replace duplicated read/ABI checks without changing native route behavior**
- [x] **Step 4: Run WeChat inventory, route, and full tests**

### Task 4: Add generation-bound Douyin full-load failure recovery

**Files:**
- Modify: `QuickReply/MFPlatformQuickReplyRuntime.m`
- Modify: `QuickReply/MFDouyinQuickReplyAdapter.inc`
- Modify: `tests/MFDouyinFullLoadRetrySourceTests.sh`
- Modify or create focused test fixture under `tests/`

**Interfaces:**
- A failed full load records a retryable failure generation and schedules bounded backoff retries.
- Success, transient failure, generation replacement, and authoritative-empty remain separate terminal states.
- Late page/completion callbacks must be rejected by load sequence and process generation.

- [x] **Step 1: Write a failing retry-after-terminal-failure fixture**
- [x] **Step 2: Add bounded retry state and generation binding**
- [x] **Step 3: Ensure authoritative-empty is still gated by complete successful evidence**
- [x] **Step 4: Run Douyin focused tests and full offline tests**

### Task 5: Build, install and verify the same candidate on USB device

**Files:**
- Create: `device-access/334-runtime-boundaries-20260918/` evidence directory and redacted verification JSON/logs.
- Do not copy private keys into the repo or device.

- [x] **Step 1: Build a clean `0.8.8-334` candidate with generated identity**
- [x] **Step 2: Start `iproxy` for USB port 22 and verify device identity over SSH**
- [x] **Step 3: Install/reload the candidate and capture pre/post SpringBoard logs**
- [ ] **Step 4: Exercise host selection, Barrage, SmallWindow startup, and one Douyin retry scenario where the device app state permits it**
- [x] **Step 5: Record package hash, loaded dylib UUID, device OS, operation timestamps, logs and outcome; separate device evidence from offline evidence**

### Task 6: Update current docs and final verification

**Files:**
- Modify: `docs/ARCHITECTURE.md`
- Modify: `docs/BUSINESS-CONTRACTS.md`
- Modify: `docs/DEVELOPMENT.md`
- Modify: `docs/BASELINE.md`
- Modify: `docs/README.md`

- [x] **Step 1: Update architecture and business contracts from implemented call chains**
- [x] **Step 2: Record the new candidate identity and device evidence boundary**
- [x] **Step 3: Run diff checks, focused tests, full tests and build/package audit; current repair tree still requires a new install before device E2E**

### Task 7: First-stage ownership extraction for large Scene units

**Files:**
- Create: `SmallWindow/Scene/MFSceneSessionRuntimeProbe.h/.m`
- Create: `SmallWindow/Scene/MFSceneOwnerHandoffRuntimeProbe.h/.m`
- Modify: `SmallWindow/Scene/MFIOS17SceneSessionProvider.m`
- Modify: `SmallWindow/Scene/MFSceneOwnerHandoffController.m`
- Modify: `Makefile`, focused source tests and `run_scene_owner_handoff_controller.sh`

- [x] **Step 1: Add failing source guards for independent read-only probes**
- [x] **Step 2: Move pure runtime method/value observation into separately compiled probe units**
- [x] **Step 3: Keep Scene/session resources, hook predecessor state and owner transactions in their original owners**
- [x] **Step 4: Run probe source tests, owner-handoff fixture, default build and full offline tests**

The remaining mutable composition roots are intentionally not split by moving `.inc` slices: QuickReply hook/ABI/session state, Shell UIKit mutation, and Service root/worker transactions require separate contracts. The safe observation/value boundary is completed by the following follow-up task.

### Task 8: Second-stage read-only/value ownership boundaries

**Files:**
- Create: `QuickReply/MFQuickReplyRuntimeValueProbe.h/.m`
- Create: `SmallWindow/Presentation/MFSmallWindowSurfaceProbe.h/.m`
- Modify: `QuickReply/MFPlatformQuickReplyRuntime.m`, `SmallWindow/Presentation/MFSmallWindowShellPresenter.m`, `Makefile`
- Test: `tests/MFQuickReplyRuntimeValueProbeSourceTests.sh`, `tests/MFSmallWindowSurfaceProbeSourceTests.sh`, `tests/MFEdgePresentationTests.sh`

- [x] **Step 1:** Move QuickReply identity/string/URL/avatar value policies into an independent stateless compilation unit.
- [x] **Step 2:** Move Shell bounded surface/layer/presentation readback into an independent observation compilation unit.
- [x] **Step 3:** Keep hook predecessors, private ABI readers, UIKit mutation, root/worker transactions, and generation/Lease state in their original owners.
- [x] **Step 4:** Run focused source/fixture tests, default build and the full offline suite.

Further HookCoordinator or Router/Worker decomposition is optional architecture evolution and requires a new state contract; it is not represented as a mechanical `.inc` move.
