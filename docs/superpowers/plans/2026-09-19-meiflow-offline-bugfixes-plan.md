# MeiFlow 339 Offline Bugfix Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 修复 338 中可由当前源码与离线夹具证明的 SmallWindow、微信 QuickReply、Barrage、Surface 和抖音状态机问题，并产出 0.8.8-339 本地候选包。

**Architecture:** 保持 QQ/微信/抖音平台隔离、Router canonical root state、Worker bundle-local state、Service façade 协调和 Presenter/UIKit owner 不变。每项先以真实调用链建立失败用例，再实施最小修复；不得用设备不可用作为跳过离线可证问题的理由。

**Tech Stack:** Objective-C/Theos RootHide arm64e、Foundation/UIKit fixtures、shell source tests、`tests/run.sh`、`build.sh`。

**Spec:** 用户在 2026-09-19 的 338 回归描述，以及本轮源码审计确认的 6 条离线可证问题。

## Global Constraints

- 支持范围保持 iOS 17.1.1 / RootHide / arm64e。
- 保留当前 dirty feature branch；禁止 reset、clean、push、历史改写。
- 不改变 QQ/微信/抖音私有 ABI 边界，不以一个平台的测试证明另一个平台。
- 异步结果继续绑定 bundle/context/request/generation/object/handle。
- 每项生产修改前必须有对旧代码稳定失败的测试；修复后先跑聚焦测试，再跑完整入口。
- 本机无法连接设备；只声明源码、离线、构建和包身份，不声明真机通过。

## Tasks

### Task 1: 338 SmallWindow 无法打开回归

**Resolved scope:** ownership 链核对后，首个确定失败边界位于 `MFSmallWindowShellInputContractPolicy`；Router/Worker callback generation 未发现第二个失同步写点。

- [x] 从 338 ownership diff 逆向追踪新 worker admission、canonical registration、callback generation、Presenter/report forwarding。
- [x] 建立生产 Lightweight facts 行为夹具，重现稳定合同把已受理窗口关闭的首个失败边界。
- [x] 只移除 Lightweight 对 Mini owner 的错误要求；MiniShield、replacement 和 callback identity 回归继续通过。

### Task 2: 微信冷启动页面和头像 Dock 回归

**Scope:** `MFWeChatQuickReplyProbe.m`、`MFWeChatLiveDisplayProducer.m`、`MFWeChatSessionInventoryProbe.m`、`MFWeChatSourceRelativeRouter.m`、`MFPlatformQuickReplyHookCoordinator.*`。

- [x] 核对冷启动 controller observation → inventory → publication → mapping → Dock attach → activation route 全链。
- [x] 将页面丢失映射到共享 Lightweight 根因；另以 contact/avatar readiness fixture 重现微信 Dock 冷启动恢复缺口。
- [x] 保留微信 identity reader、source-relative route、metadata-only membership 和 live-v2 状态隔离。

### Task 3: Barrage host replacement 与 TTL

- [x] 添加 enqueue→prepare→dequeue 的 host replacement 崩溃用例并观察 RED。
- [x] 添加多事件 no-host TTL、过期 head 后继续处理、host 恢复不重放旧事件用例并观察 RED。
- [x] 在 `MFBarrageController.m` 做最小 queue ownership/expiry 修复并接入 `tests/run.sh`。

### Task 4: Router retained background task

- [x] 用 alias 后的真实 canonical retained map 重现 `closed-keepalive`、WorkspaceFull retire、external takeover 保存后被删除。
- [x] 删除迁移前的 worker-side duplicate cleanup；失败路径仍必须清除 canonical entry。
- [x] 验证 exact retained session 留在 OpenPipeline 使用的 Router canonical entry。

### Task 5: Surface internal ancestor visibility

- [x] 为 visible、hidden view ancestor、alpha-zero ancestor、hidden/opacity-zero layer ancestor写行为测试并观察 RED。
- [x] 在 `MFSmallWindowSurfaceProbe.m` 传播内部祖先可见性，不要求 staging 根 overlay 已 reveal。
- [x] 验证 SurfaceReadiness 只接受真实可见 descendant evidence。

### Task 6: Douyin steady-state full inventory

- [x] 重现 bootstrap success 后 native update 不触发 full refresh、authoritative-empty 不可达。
- [x] 空 global inventory 使用已确认 success evidence 清理；非空更新重新发起 revision/process-generation-bound full load，旧 publication 保留至 commit。
- [x] 覆盖新增、删除部分、删除全部、失败 retry、coalescing 和旧 callback。

### Task 7: WeChat notification lookup recovery

- [x] 以生产 handler readiness policy 与真实 transport 分层重现 confirmed empty/in-flight 的终结问题。
- [x] 将 never-ready/confirmed-unavailable 与 confirmed-empty/in-flight 区分；后两者复用 `not-found` 等待更高 revision。
- [x] 覆盖 revision 1 empty → revision 2 target appeared、TTL/generation replacement。

### Task 8: Coverage and release

- [x] 接入当前生产合同但未进入 `tests/run.sh` 的聚焦测试，删除重复 HookCoordinator 调用，并接入本轮行为 fixtures。
- [x] 标明休眠历史 source tests，不修改生产代码迎合旧 Makefile 断言。
- [x] 运行聚焦测试、完整 `tests/run.sh`、`git diff --check`、`./build.sh FINALPACKAGE=1`。
- [x] 更新 control 到 `0.8.8-339`、文档、SHA256 和 dylib UUID；设备状态保持未验证。
