# MeiFlow 当前开发状态

核对日期：2026-09-20。当前基线候选为 `0.8.8-341`；本页描述当前工作树和本次源码实施结果。完整的当前代码架构、重复逻辑、业务偏差和优化优先级见 [`AUDIT-2026-09-20-CURRENT-CODE.md`](AUDIT-2026-09-20-CURRENT-CODE.md)。旧候选、旧包和旧设备结论只通过 [`history/`](history/) 引用，不覆盖当前源码。

## 当前基线

- 支持范围：iOS `17.1.1`、RootHide、`arm64e`。
- 主包身份：`com.xcode.meiflow`，主动态库 target 为 `MeiFlow`。
- 独立媒体 target：`MeiFlowCamera`，仅注入 `mediaserverd`。
- 设置 bundle：PreferenceLoader 子项目。
- 主 IPC：`com.xcode.meiflow.ipc`；QuickReply 另有 QQ、微信、抖音三组平台端口。
- SmallWindow：SpringBoard root/worker/registry，当前按 bundle 保存单一 Session 记录。
- 当前平台边界：微信、QQ、抖音支持 QuickReply；抖音极速版仅作为 Barrage 来源。
- Preferences：只走设置图标 hook 窄分支，不进入通用 Scene/Lifecycle/Keyboard/Barrage client admission。

精确接线见 [`ARCHITECTURE.md`](ARCHITECTURE.md)，业务状态和取消合同见 [`BUSINESS-CONTRACTS.md`](BUSINESS-CONTRACTS.md)，长期约束见 [`CONSTRAINTS.md`](CONSTRAINTS.md)。候选身份、源码摘要、验证和包信息见 [`BASELINE.md`](BASELINE.md)。

## 本次源码审计结论

- 当前生产接线是 Makefile/filter plist/`Tweak.xm:%ctor`，不是目录中所有类和历史文档的并集。
- 通用 IPC 是一个 `com.xcode.meiflow.ipc` CFMessagePort，以 message ID 分域；QuickReply 才是三平台独立 endpoint。
- QQ、微信、抖音的 identity、inventory、unread、empty-state 和 native route 仍保持隔离；不能为了 DRY 合并平台 ABI 或 Store。
- 338 ownership 拆分后暴露的 Lightweight owner 矛盾、retained map alias cleanup 和 Surface ancestor visibility 已由 339 的行为测试锁定并修复。
- 微信冷启动 contact/avatar readiness 现在执行同代有界恢复；notification lookup 把可恢复 `not-found` 与真正 `not-ready` 分开。没有合并 producer、inventory、route 或平台 ABI 状态。
- 抖音 bootstrap success 后的 native update 不再失效；新增/部分删除/全删通过平台专属 pure refresh revision policy 收敛，steady refresh 不发布 prefix 半成品。
- Barrage 准备阶段清队列后不会再对旧 head 执行越界 dequeue；no-host 队列按事件时间 3 秒 TTL drain。
- 335→338 已完成 HookCoordinator、Shell geometry/input/surface probes、Router typed root registry、WorkerExecution、无存储 façade lookup 和 typed lock witness。339 只修状态合同与覆盖，不把私有 ABI、UIKit mutation 或 Service 跨边界事务复制到新 owner。详见 [`AUDIT-2026-09-19-OFFLINE-STABILIZATION.md`](AUDIT-2026-09-19-OFFLINE-STABILIZATION.md)。
- 340 保留 SpringBoard 原生 cold placeholder，只修方向未决时的首次横屏 workspace 选择；同时把横屏 fresh Mini entry/白条预览统一到左上或右上，保留已有 Mini 拖动 Y。详见 [`AUDIT-2026-09-19-LANDSCAPE-COLD-MINI.md`](AUDIT-2026-09-19-LANDSCAPE-COLD-MINI.md)。
- 当前代码审计还发现：旧 `MeiFlowQuickReply.plist` 与旧 QuickReply endpoint 仍随 layout/旧 source tests 保留；QQ route passive probe 与 GlobalDock 有独立 host chooser；retained task 业务路径仍显式同时访问 façade 和 Router 属性；Camera scope 写入的 plist 不是生产读取源；App catalog 默认只内置微信、抖音、QQ 且默认 quick items 为空。详见 [`AUDIT-2026-09-20-CURRENT-CODE.md`](AUDIT-2026-09-20-CURRENT-CODE.md)。

## 当前验证状态

本轮已经执行：

```text
sh -n build.sh tests/run.sh
git diff --check
sh tests/MFAppClientPolicyTests.sh
sh tests/MFExternalApplicationDiagnosticsTests.sh
sh tests/MFSceneHostSelectionSourceTests.sh
sh tests/MFSmallWindowIdentityValidatorTests.sh
sh tests/MFSceneSessionRuntimeProbeSourceTests.sh
sh tests/MFSceneOwnerHandoffRuntimeProbeSourceTests.sh
sh tests/MFSmallWindowSurfaceProbeSourceTests.sh
sh tests/MFQuickReplyRuntimeValueProbeSourceTests.sh
sh tests/MFResponsibilitySliceSourceTests.sh
sh tests/MFSmallWindowUnifiedArchitectureSourceTests.sh
sh tests/MFSmallWindowHardBoundarySourceTests.sh
sh tests/MFBarrageAdmissionDedupSourceTests.sh
sh tests/MFSmallWindowShellPlanFixtureTests.sh
sh tests/MFSmallWindowRetainedBackgroundTaskAliasTests.sh
sh tests/MFSmallWindowSurfaceProbeTests.sh
sh tests/MFWeChatDisplayProjectionReadinessTests.sh
sh tests/MFWeChatNotificationLookupReadinessTests.sh
sh tests/MFDouyinInventoryRefreshPolicyTests.sh
sh tests/MFDouyinSteadyInventoryWiringTests.sh
```

2026-09-19 在已接受 Xcode/Apple SDK license 的默认环境下，340 的完整 `bash tests/run.sh` 退出 0，默认 `./build.sh FINALPACKAGE=1` 退出 0，包 SHA/UUID/payload/arm64e 已核对；335–340 Final 包身份见 [`BASELINE.md`](BASELINE.md)。`xcodebuild -checkFirstLaunchStatus` 单独返回 69，但 license check、clang、测试和真实构建均通过，因此它不是当前硬性 blocker。需要单独注意：当前 runner 中仍有旧 `MFQuickReplyTransport.m`/旧 profile source assertions；完整 suite 绿色不能证明 WeChat V2 profile 已被测试，也不能证明当前设备端口可达。

## 仍然不能从本地构建推出的结论

本地源码测试和包构建不能证明 RootHide/libSandy 授权、私有 Scene/FrontBoard ABI、真实 Surface 首帧、方向/输入 owner、跨 App 返回、相机私有 hook 或完整当前候选设备 E2E。此前 334 包已完成安装、SpringBoard reload、加载 UUID 核对和被动日志采集；当前没有独立核对 340 loaded UUID。横屏 cold placeholder 首帧、横屏 Mini 左上/右上、微信头像恢复、host ambiguity、Barrage host replacement、QQ/微信/Douyin route/Back 和 Douyin steady refresh 操作矩阵仍未执行。旧证据见 [`device-access/334-runtime-boundaries-20260918/verification.json`](../device-access/334-runtime-boundaries-20260918/verification.json)。

## 优化顺序

1. 设备恢复后先核对 340 包 SHA 与 loaded UUID，再复测视频中的横屏 Direct Cold 首帧尺寸、Lightweight→Mini 左上/右上，以及普通 App/微信冷启动、微信头像 Dock 和通知 lookup。
2. 执行 host ambiguity、Barrage host replacement/no-host TTL、QQ/微信/Douyin route/Back，以及抖音新增/部分删除/全删/failure retry；无法自然触发的状态记录为未覆盖，不用静态结果代替。
3. 先清理当前代码审计发现的口径风险：把旧 QuickReply profile/source tests 从 current runner 分离；用 Router exact API 收敛 retained task 的双重 façade/Router 清理；统一或明确 QQ route passive/GlobalDock host chooser；确认 Camera 持久 plist 是否只保留诊断用途。后续只在有设备证据时继续调整 `MFPlatformQuickReplyRuntime.m` 的私有 ABI/session pipeline、`MFSmallWindowShellPresenter.m` 的 UIKit mutation 和 `MFSmallWindowService` 的跨边界事务；当前 Router/Worker/Facade ownership 已完成可验证拆分，不把移动 `.inc` 文件误记成对象边界。
4. 只有在多账号/多 Scene 成为明确产品需求后，才升级 Registry、transport、Dock、notification lookup 和 cleanup identity。

## 测试拓扑说明

`tests/run.sh` 是当前发布门槛；当前生产合同测试已接入且 HookCoordinator 不重复执行。`tests/` 中未被 runner 引用的旧 source scripts 可能对应已退出 Makefile 的实验 adapter/scanner，不能按文件名推断为当前覆盖，也不能为了让旧文本断言通过而重新接线生产代码。
