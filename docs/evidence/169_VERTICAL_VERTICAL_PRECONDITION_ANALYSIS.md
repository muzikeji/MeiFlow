# 0.8.8-169 竖屏打开竖屏小窗失败分析

采集日期：2026-08-27

## 1. 输入证据

- 设备已安装包：`com.xcode.meiflow 0.8.8-169`
- 测试：竖屏 SpringBoard/Home，经 Panda Launcher 选择微信
- 设备现象：小窗未出现
- SpringBoard PID：`23308`
- 原始日志：`/private/tmp/meiflow-088169-live.0ltFL8/idevicesyslog-full.txt`
- 日志：`47623836` bytes / `291917` lines
- 日志 SHA-256：`97db5654736d3e39cf4b96e7ce32151c1cd0d0c94d10b2285c4f08e3d274d15e`

## 2. 决定性时间线

| 时间 | 证据 | 结论 |
| --- | --- | --- |
| `16:23:43.942394` | `launcher-app-committed` | Launcher 已提交微信意图 |
| `16:23:43.944924` | `selected-v169 ... route=direct-system-scene ... workspaceActivation=0` | owner resolution 和路由策略成功 |
| `16:23:43.945058` | `policy-v169 ... floating-open-precondition-failed` | 约 `0.134 ms` 后由本地打开前置条件同步拒绝 |
| `16:23:43.945277` | `leaseOwner=0 leaseTarget=1 leasePhase=3 leaseGeneration=1` | Lease 为 `None -> MeiFlowFloating`，phase 3 即 `SourceReleased` |
| `16:23:43.946005` | `transition-finished ... floating-open-aborted` | Router 正常收尾，没有进入 Provider |

本轮没有 `startup-representation-*`、Provider、`host-staged`、微信进程启动、崩溃或 watchdog
事件。因此不能把现象归因于微信 Surface 未渲染；请求在创建 Presenter/Provider 之前就被 MeiFlow
自身拒绝了。

## 3. 代码根因

`MFSmallWindowSurfaceLeaseBeginTransfer` 的明确合同是：

- 有 live source owner：进入 `Prepared`，用于 make-before-break；
- 没有 source owner：直接进入 `SourceReleased`，避免为不存在的 source 伪造 release 事件。

169 新增 `DirectSystemScene` 生产路由后，普通 Home/App-underlay 打开以 owner `None` 创建 Lease，
所以必然得到 `SourceReleased`。但是 `continueOpeningBundleIdentifier:` 的入口只接受
`Prepared`。这把旧 exact owner handoff 的前置条件错误地复用于新的 source-less direct route，
从而使竖竖普通打开必然失败。

`SourceReleased` 不是绕过 owner 安全边界。后续 `SurfaceReadiness` 仍必须验证真实 client layer；
只有 Surface ready 后才允许 `CommitDispositionCommit -> CommitTarget`。本轮问题只发生在
“是否允许开始创建 target presenter”这一层。

## 4. 0.8.8-170 窄修复

- `MFSmallWindowSurfaceLeaseCanStageTarget` 成为 Core 层唯一 target-staging 准入合同；
- 准入 `Prepared`（源 owner 仍活着）和 `SourceReleased`（源已释放或本来不存在）；
- 拒绝 `Idle`、错误 target、非法 Lease 和 `TargetAcquired` 重入；
- Service 不再自行把 staging 准入等同于 `Prepared`；
- 新增 `target-staging-admitted-v170` 日志，以便真机确认请求已越过本轮失败边界。

这项修复不修改方向、尺寸、Startup Placeholder、Provider、Surface readiness、Mini、Dock、关闭或
owner handoff 的后续业务合同。

## 5. 验证边界

纯 C SurfaceLease 单测覆盖 source-less `SourceReleased`、handoff `Prepared`、错误 target、
`Idle` 和 `TargetAcquired` 重入；完整 `tests/run.sh`、Final arm64e 构建和包结构审计均通过。
这只能证明状态机、源码边界和 Release 包成立。170 是否真正进入 Provider、获得 live Surface 并
显示竖竖小窗，仍必须由同一实机步骤和日志确认。
