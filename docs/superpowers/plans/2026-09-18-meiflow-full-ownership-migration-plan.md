# MeiFlow Full Ownership Migration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 完成 QuickReply hook、Shell geometry/input、SmallWindow Router/Worker/Façade 四个 ownership 边界的真实迁移，并按 335→338 版本顺序产出可回退的 RootHide deb 包。

**Architecture:** 保留 QQ/微信/抖音 ABI、route、Store、generation 和 publication 语义隔离；把 hook/original IMP、纯几何/输入计划、SpringBoard root router、单 bundle worker 分别交给独立编译单元。`MFSmallWindowService` 最终只保留公开 façade 和跨边界协调，不再承载 root/worker 两种 mutable state。

**Tech Stack:** Objective-C/Objective-C++ Theos RootHide tweak, UIKit, Foundation, RootHide arm64e, shell source tests, focused fixture tests, local `.deb` packaging.

**Spec:** `docs/AUDIT-2026-09-18-SOURCE-ARCHITECTURE.md` and the user-requested ownership contracts in this plan.

## Global Constraints

- 保持 RootHide `arm64e`、deployment target `17.1`、runtime gate `iOS 17.1.1`。
- 任何异步 completion 必须保留 bundle/Scene/handle/process/generation/owner identity gate。
- QQ、微信、抖音私有 ABI、native route、live-v2、legacy Store 不合并。
- 不把 `.inc` 文本搬动当作 ownership；新 owner 必须有独立 `.m/.h`、明确输入/输出合同和独立 source test。
- Presenter 是唯一 UIKit mutation owner；Router 是唯一跨 bundle root queue/registry owner；Worker 是唯一单 bundle Context/Coordinator/Presenter owner。
- Hook coordinator 不得读取或写入 session/pipeline mutable state，所有事件必须通过 sink protocol 回调。
- 每个版本先写/更新失败测试，观察 RED，再实现 GREEN，再构建和打包。
- 不执行 `git reset --hard`、`git clean`、push、历史改写或未经用户要求的 commit。
- 每个版本保留独立 package、SHA256、dylib UUID、测试日志和变更记录。

## Versioned Package Ledger

| 版本 | 目标边界 | 允许的行为变化 | 产物 |
|---|---|---|---|
| `0.8.8-335` | `MFPlatformQuickReplyHookCoordinator` | 只改变编译/ownership，不改变 hook 顺序、original 转发、admission 或日志语义 | `packages/com.xcode.meiflow_0.8.8-335_iphoneos-arm64e.deb` |
| `0.8.8-336` | Shell geometry/input DTO/evaluator | 只把纯计划和 evaluator 移出 Presenter；UIKit 结果必须与 335 等价 | `packages/com.xcode.meiflow_0.8.8-336_iphoneos-arm64e.deb` |
| `0.8.8-337` | `MFSmallWindowRouter` + `MFSmallWindowWorker` + `MFSmallWindowWorkerExecution` | root/worker 状态物理迁移，bundle-local identity/Presenter/report command 通过 typed execution contract，公开 request/outcome 和 generation 语义不变 | `packages/com.xcode.meiflow_0.8.8-337_iphoneos-arm64e.deb` |
| `0.8.8-338` | `MFSmallWindowFacadeLookup`、typed lock witness、文档和最终集成 | 删除第二份 façade map；兼容下标变成 Router typed registry 的派生视图；Service 保留 façade/跨边界协调 | `packages/com.xcode.meiflow_0.8.8-338_iphoneos-arm64e.deb` |

## State Contracts

### Hook coordinator

`MFPlatformQuickReplyHookCoordinator` owns only:

- original IMP pointers;
- admission booleans;
- associated-object keys used by hook callbacks;
- `MSHookMessageEx` installation and bounded retry counters;
- hook callback forwarding and original-call order.

It exposes a sink protocol implemented by `MFPlatformQuickReplyRuntime`:

```objc
@protocol MFPlatformQuickReplyHookSink <NSObject>
- (void)hookCoordinatorControllerDidAppear:(UIViewController *)controller;
- (void)hookCoordinatorControllerWillAppear:(UIViewController *)controller;
- (void)hookCoordinatorQQCollectionSelection:(UICollectionView *)collectionView
                                    indexPath:(NSIndexPath *)indexPath;
- (void)hookCoordinatorQQAvatarBind:(id)view peerUIN:(id)peerUIN chatType:(int)chatType;
- (void)hookCoordinatorQQAvatarLoad:(id)view identity:(id)identity type:(int64_t)type
                            sceneID:(int64_t)sceneID size:(int64_t)size shape:(int64_t)shape
                         parameter:(id)parameter;
- (void)hookCoordinatorDouyinSelection:(id)controller tableView:(id)tableView
                              indexPath:(id)indexPath fromAvatar:(BOOL)fromAvatar;
- (void)hookCoordinatorDouyinListDidUpdate:(id)controller;
- (void)hookCoordinatorDouyinChatsDidUpdate:(id)manager source:(NSString *)source;
- (void)hookCoordinatorDouyinDidLoadAll:(id)manager dataSource:(id)dataSource
                         conversations:(id)conversations;
- (uint64_t)hookCoordinatorQQGroupNotificationInvocationWithArguments:(NSDictionary *)arguments;
@end
```

The coordinator never calls `sharedRuntime` and never mutates a session. Hook callbacks remain main-thread gated where the old runtime required it.

### Shell geometry/input

`MFSmallWindowShellGeometryPlan` is immutable and contains target content size, safe/display bounds, scale, center, mini profile key, indicator frame, and orientation/aspect flags. `MFSmallWindowShellInputFacts` is a UIKit observation snapshot; `MFSmallWindowShellInputContractEvaluation` contains contract enum, satisfied boolean, failure bitmask and diagnostic fields. Evaluators are pure and cannot create windows, mutate recognizers, dispatch work, or call Service.

### Router/Worker

`MFSmallWindowRouter` owns only:

- `workersByBundle`;
- `MFSmallWindowSessionRegistry`;
- pending open/close/latest-intent queues;
- router transition generation and system observer tokens;
- cross-bundle replacement, capacity and root report index.

`MFSmallWindowWorker` owns only:

- immutable bundle identifier;
- `MFSmallWindowSessionContext`;
- `MFSmallWindowCoordinator`;
- `MFIOS17SceneSessionProvider` and retained Scene tasks;
- bundle-local presenter/open/close/readiness callbacks.

`MFSmallWindowService` owns the public `MFNativeApplicationHosting` façade and delegates to Router/Worker. It must not hold `routerMode`, root queues, or worker mutable presentation state.

### Task 1: Contract tests and migration fixtures

**Files:**
- Create: `tests/MFPlatformQuickReplyHookCoordinatorSourceTests.sh`
- Create: `tests/MFSmallWindowShellPlanSourceTests.sh`
- Create: `tests/MFSmallWindowRouterWorkerSourceTests.sh`
- Create: `tests/MFSmallWindowOwnershipFixtureTests.sh`
- Modify: `tests/run.sh`

- [x] Write failing source guards for the four ownership contracts.
- [x] Run each guard and record the expected RED failure against the current root files.
- [x] Add fixture helpers for hook original forwarding, Shell plan equivalence, Router queue latest-wins, and Worker exact bundle identity.

### Task 2: Version 335 — Hook coordinator

**Files:**
- Create: `QuickReply/MFPlatformQuickReplyHookCoordinator.h/.m`
- Modify: `QuickReply/MFPlatformQuickReplyRuntime.m/.h`, all QuickReply `.inc` that read hook state, `Makefile`
- Test: `tests/MFPlatformQuickReplyHookCoordinatorSourceTests.sh`, existing QuickReply fixtures

- [x] Move original IMP/admission/associated-key state and hook callback bodies into coordinator.
- [x] Implement sink protocol and keep original-call-before/after ordering identical to 334.
- [x] Replace runtime/inc direct static hook-state reads with coordinator properties or methods.
- [x] Run focused tests, `MFPlatformQuickReplyProductionSourceTests.sh`, and full offline suite.
- [x] Change `control` to `0.8.8-335`, build, record SHA/UUID, and retain the package.

### Task 3: Version 336 — Shell geometry/input plans

**Files:**
- Create: `SmallWindow/Geometry/MFSmallWindowShellGeometryPlan.h/.m`
- Create: `SmallWindow/Geometry/MFSmallWindowShellInputContractPolicy.h/.m`
- Modify: `SmallWindow/Presentation/MFSmallWindowShellPresenter.m`, `Makefile`
- Test: `tests/MFSmallWindowShellPlanSourceTests.sh`, `MFEdgePresentationTests.sh`, Shell geometry/input fixtures

- [x] Extract pure geometry inputs/outputs and write equivalence tests before replacing Presenter calls.
- [x] Extract input facts/evaluator; Presenter only samples UIKit and applies the evaluation.
- [x] Reject side effects in policy units with source guards.
- [x] Run focused/full tests and compare 335/336 Shell diagnostics for identical fixture states.
- [x] Change `control` to `0.8.8-336`, build, record SHA/UUID, and retain the package.

### Task 4: Version 337 — Router and Worker classes

**Files:**
- Create: `SmallWindow/Service/MFSmallWindowRouter.h/.m`
- Create: `SmallWindow/Service/MFSmallWindowWorker.h/.m`
- Modify: `SmallWindow/Service/MFSmallWindowService.m/.h`, all Service `.inc`, `Makefile`
- Test: `tests/MFSmallWindowRouterWorkerSourceTests.sh`, Router/Worker fixtures, existing Service tests

- [x] Introduce Router and Worker with compatibility façade methods and failing ownership guards.
- [x] Move root-only state/queues/registry/transition generation to Router.
- [x] Move bundle-local Context/Coordinator/Presenter/provider state to Worker.
- [x] Add WorkerExecution for bundle-local identity/Presenter/report/generation commands; keep Router→Worker references explicit.
- [x] Bind every callback with bundle/context/generation identity and preserve main-thread ownership.
- [x] Run all SmallWindow focused tests and full offline suite.
- [x] Change `control` to `0.8.8-337`, build, record SHA/UUID, and retain the package.

### Task 5: Version 338 — Façade completion and stale-state removal

**Files:**
- Modify: `SmallWindow/Service/MFSmallWindowService.m/.h`, Router/Worker headers, docs and README files
- Test: all ownership source tests plus full suite

- [x] Remove duplicate compatibility root/worker map storage from Service façade; keep only the derived `MFSmallWindowFacadeLookup` view.
- [x] Ensure public request/outcome/notification APIs delegate through Router-owned state and Worker-owned local execution.
- [x] Add source guards forbidding stored `routerMode`, `legacyWorkersByBundle`, Worker root queues, and untyped lock witness ownership in façade/Worker.
- [x] Update architecture/business contracts and version ledger.
- [x] Change `control` to `0.8.8-338`, build, record SHA/UUID, and retain the package.

### Task 6: Final review and package manifest

- [x] Run `git diff --check`, source tests, focused tests and `unset DEVELOPER_DIR; bash tests/run.sh`.
- [x] Inspect every package with SHA256 and dylib UUID extraction.
- [x] Update `docs/BASELINE.md` with 335–338 hashes/UUIDs and explicitly separate device evidence.
- [x] Perform a final code review for hidden shared mutable state and stale callback paths.
- [x] Keep device E2E explicitly unclaimed until the exact 338 package is independently loaded and logged.
