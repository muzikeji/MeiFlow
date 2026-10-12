# 历史快照：原 QuickReply/README.md（2026-09-23 整理前）

保留整理前原文；相对链接以原位置解释。本文不作为当前导航或验证结论。

源码核对：2026-09-21 / `0.8.8-341`。本轮完整离线 runner 退出 0，未验证设备端口或原生导航。当前问题和分阶段优化见 [`../docs/AUDIT-2026-09-21-CODE-ARCHITECTURE.md`](../docs/AUDIT-2026-09-21-CODE-ARCHITECTURE.md)。

QuickReply 在 SpringBoard 提供会话头像 Dock、固定/黑名单、未读状态和原生会话跳转。它没有文本编辑或消息发送入口。微信、QQ、抖音共享 Dock 外壳和值协议，但各自的 identity、inventory、unread、Store、空列表和 native route 保持隔离。

## 启动责任

| 进程 | 生产入口 | 责任 |
| --- | --- | --- |
| SpringBoard | `MFPlatformQuickReplyTransport startSpringBoardServerState` | 启动 QQ、微信、抖音三个独立 endpoint，维护 server state、mapping 和 Dock coordinator |
| 微信主 App | `MFWeChatQuickReplyProbe start` | 读取当前联系人/会话、发布 live-v2、未读和微信原生导航 |
| QQ 主 App | `MFPlatformQuickReplyRuntime start` 的 QQ 分支 | 读取 inventory、头像、未读、live-v2 和 C2C/group route |
| 抖音主 App | 同一 Runtime 的抖音分支 | current-prefix/final-full 会话发布、头像、未读和高层 transfer route |

通知扩展只安装各自 exact identity probe 后返回，不启动主 App 业务。抖音极速版当前只有 Barrage 来源，没有 QuickReply Dock 或会话导航。

## 状态和传输

`MFPlatformQuickReplyTransport.m` 为三平台分别维护端口、profile、generation、nonce、revision 和 pending command。QQ/微信使用 current-generation live-v2；抖音在自身 legacy Store 上维护 current-prefix/final-full。共享字段只表示值状态，不代表共享平台策略。

`MFQuickReplyRuntimeValueProbe` 是独立编译的无状态策略单元，负责 identity/string/HTTPS URL 归一化、头像视觉细节与编码、头像占位图；它不持有 session、hook、私有 ABI 或 transport 状态。`MFPlatformQuickReplyHookCoordinator` 是 hook/original IMP/admission/associated-key 的唯一 owner，Runtime 只实现 sink 和平台 adapter composition；QQ/抖音 mutable pipeline 与私有 ABI observation 仍保持平台隔离。

当前流程为：App 读取原生会话 → 完整 inventory/identity 校验 → publication → SpringBoard 生成当前 handle → notification lookup 或 Dock selection → 原生 activation → 页面 settle。身份匹配、原生调用发起和目标页面到达是三个独立结果；动画、头像存在或 ACK 单独不能证明会话已到达。微信的 `GetContact`/`m_nsUsrName` 读取集中在 `MFWeChatIdentityReader.h`；首轮 exact contact/avatar 暂未 ready 时，Probe 根据 Producer 的 display readiness 继续同一 generation 的有界轮次。抖音 full-load 和 bootstrap 后 steady refresh 都由 `MFDouyinInventoryRefreshPolicy` 绑定 refresh revision，失败在当前 process generation 内执行有界退避，不能把失败状态升级成 final-full。QQ remote-notification passive probe 与 GlobalDock activation 仍有独立的前台窗口选择逻辑，不能只按 `MFSceneHostSelection` 的 fail-closed 结论推导所有 route 已具备同一 host 合同。

头像资料和 native membership 分离。无图成员可以保留在内部 membership/identity 记录中，Dock 只投影可解码头像。当前 `MFWeChatDisplayProjectionReady` 把 `avatarUnavailableCount > 0` 视为 display-not-ready，主要驱动 SessionInventoryProbe 的有界重试；Producer 仍会提交包含 metadata-only 成员的 live-v2 items，并按 native route readiness 填充 activation 能力。真正的 3 秒 retention/invalidate 分支针对 invalid native candidates，不能把“头像未就绪”直接写成“通知路由已禁用”。raw zero、读取失败、重复或不完整枚举不会授权破坏性清理。微信 lookup 仅在 publication in-flight 或 confirmed available empty 时用 `not-found` 等待更高 revision；never-ready/confirmed-unavailable 不伪装成空 inventory。当前每个 App 仅支持一个登录账号和一个 bundle Session，`processGeneration` 不等于账号代际。

## 平台边界

测试边界也要分清：`tests/run.sh:230` 已调用微信 V2 source test，明确断言 `MeiFlowQuickReplyWeChatV2.plist` 的 App 和 endpoint；不能写成 V2 profile 完全未测。但总入口同时混入旧 Transport、旧 profile 断言，后续应分离 current/legacy/experiment 标签并核对真实 target 独立编译。静态断言不等于 libSandy 授权和 IPC 设备可达。

- 微信：`MFWeChatLiveDisplayProducer`、`MFWeChatSessionInventoryProbe` 和 `MFWeChatSourceRelativeRouter` 只读取微信私有对象并执行微信原生栈返回。
- QQ：`MFQQQuickReplyAdapter+Inventory.inc`、`MFQQAvatarProductionLoader.inc` 和 QQ route 分支分别验证 native UID、会话类型和 transfer binding。
- 抖音：`MFDouyinQuickReplyAdapter.inc` 仅接受当前可见且 identity 可证明的 model；prefix 只用于首次 bootstrap 快速显示，full 用于最终收敛和清理。已有 full commit 后的 steady refresh 保留旧 publication，禁止再次发布 prefix 半成品。

旧 `MFQuickReplyTransport.m`、`MFAccountScopeMetadataScanner.m`、`MFWeChatConversationAdapter.m`、`MFQQAccountScopeMetadataProbe.m` 和 `MFDouyinAccountScopeMetadataProbe.m` 未进入当前主 target。`MFQQHighLevelRouteMetadataProbe.m` 与 `MFQQHighLevelRoutePassiveProbe.m` 虽在 `Makefile` 中，但当前非测试调用链没有 caller；`MFQQRemoteNotificationRoutePassiveProbe.m` 才由 Runtime 导入、安装并参与 route readiness。不能按 `PassiveProbe` 或 `MetadataProbe` 文件名一概判断是否休眠；源文件存在也不等于可达。完整架构和业务合同见 [`../docs/ARCHITECTURE.md`](../docs/ARCHITECTURE.md) 与 [`../docs/BUSINESS-CONTRACTS.md`](../docs/BUSINESS-CONTRACTS.md)。

```sh
sh tests/run.sh
```

离线测试和包检查不等于私有 ABI、跨进程 transport、原生路由、Back 返回或设备 Dock 视觉验收。历史候选资料统一在 [`../docs/history/`](../docs/history/)。
