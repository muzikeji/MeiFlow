# MeiFlow 当前开发状态

更新日期：2026-09-04
审计对象：当前工作树，`control` 为 `0.8.8-258`

本文记录当前工作树已实施但仍待设备闭环的修改，以及继续影响开发的技术债。逐包流水账、旧时间线和被否定的实施计划不作为当前任务清单；需要追溯时查询 Git 历史和外部原始证据。

## 1. 当前结论

当前源码已经具备 Barrage、双角色 SmallWindow、屏幕级键盘、三平台 Dock、QQ/微信 live-v2、抖音 high-level route，以及微信 source-relative/nested return transaction。

本轮三个已确认缺陷均已进入实现：

- QQ/微信通知不再从 legacy Store 预取 handle，而是在小窗稳定后通过一次性 challenge 等待并解析当前 generation；
- 微信完整 inventory publication 使用单槽 latest-wins，不再静默丢弃 in-flight 期间的新状态；
- 9 个源码/架构测试中的精确包 revision 判断已经删除，测试只验证自身行为合同。

当前 `0.8.8-258-1+debug` RootHide `arm64e` 候选保留 254/257 已闭环的 QQ/微信实现，并为抖音加入 current-prefix + final-full 两阶段 publication。prefix 来自当前进程 exact base-array models，逐项复用现有 identity/conversation/transfer 校验且不清理后页；final-full 保留完整计数、exhausted 和 stale cleanup。两阶段复用现有 single-flight/pending，不强制创建 manager、不恢复旧可点击 snapshot、不改抖音 route。7 项相邻聚焦测试、编译和包体核对通过。258 真冷启动 current-prefix 于请求后 6.94 秒显示 19 项、18 项真实缓存头像，final-full 于 12.27 秒收敛到 165 项；用户体感约 8 秒并确认最终 Dock 点击进入正确会话。抖音头像首显延迟 Bug 已按安全边界闭环。

## 2. QQ/微信通知 current-generation 与 revision 重试合同

### 2.1 当前实现

SpringBoard 对 QQ/微信通知执行有界对象图遍历，只对 identity-shaped path 生成最多 24 个一次性 token。challenge 使用随机 32-byte key、平台域隔离 HMAC、12 秒 TTL 和最多 8 个待处理对象；原始 username/UIN/UID、通知正文和 token 值都不进入 snapshot、偏好或日志。

```text
notification object graph
  -> MFNotificationIdentityChallengeDiagnostic
  -> register short-lived challenge
  -> open real Lightweight SmallWindow
  -> wait processGeneration + revision>0 + rebindComplete
  -> authenticated notification-lookup command
  -> App compares tokens with current process-local identities
  -> not-found: retain the same request and wait for a higher revision
  -> unique current clientRecordID
  -> live state maps recordID to current opaque handle
  -> normal platform activation
  -> native target settle
  -> ACK and current live unread convergence
```

微信 resolver 只读取 Producer 最近一次已接受 publication 的 `internalUsername -> clientRecordID` 内存记录。QQ resolver 读取当前 inventory revision、已映射 handle、原 App 候选和同 key ID 下的 notification peer-UIN pseudonym；先在全部 C2C+group records 中唯一匹配，再只放行 `chatType=1/2`。零匹配的 `not-found` 在当前 request TTL 内不立即终结：同 revision 不再派发，同 generation 更高 revision 才恢复 lookup。多匹配、未知 record、过期、generation replacement、route unavailable 和不稳定 SmallWindow owner 仍失败关闭。

微信 8.0.76.36 的 E1a 前基线中，SpringBoard 外壳产生 5 个 token，263 条当前 `internalUsername` 在 revision 1/2 都无唯一命中，request 以 `timed-out` 结束。extension UUID `D4CDCC27-E8EC-3EFB-B611-50839FBBA061`、SHA-256 `2dd2d2d57268a3ca22ea6386b15c922e9bddd7aac31c6226b5ab023ab4db4e23`。静态调用链证明 `NotificationService -didReceiveNotificationRequest:withContentHandler:` (`v32@0:8@16@?24`) 调用 `ChatMessageIntentHandler +handleNotificationContent:userInfo:contentHandler:` (`v40@0:8@16@24@?32`)，inner handler 从 `userInfo[@"u"]` 读取 username 并用于 `saveDirForUsername:`。255 E0 好友样本已证明 exact extension、outer/inner ABI 和 inner 只读 hook 均准入。userInfo 共 17 项，`u/url/id/t/nst` 五键均是非空无控制字符字符串，`u` 长度 19。原 content/userInfo/handler 原样转发一次，`notificationMutated=0/sharedStateWritten=0`，SpringBoard 仍只生成 4 个通用 token。该样本只授权 E1a dry-run，不授权直接生产激活。

256 E1a 已实现并完成好友/群冷启动设备 dry-run：主微信把现有 key/key ID 原子镜像到 `group.com.tencent.xin`，extension 只读；`u` 使用与长期 stable pseudonym 不同的 `wxnp1` HMAC 域。inner final handler 失败时原样转发，成功时仅向 content 副本增加 version/key ID/32-byte pseudonym。SpringBoard 发现微信 namespace 后不再 generic fallback，只有唯一合法 envelope 才生成 challenge。两类样本都得到一个合法 envelope、一个 challenge token，并在 263 条 current records 中 `resolverMatched=1/dryRunMatched=1`；好友 `u` 长度 19，群聊 `u` 长度 20。dry-run policy 仍输出 nil record ID/`not-ready` 和 `activationAllowed=0`，所以 Router 未调用，这是预期的安全终态。

257 E1b 已删除编译入口中的 dry-run policy，改用单一 `MFWeChatNotificationIdentityActivationPolicy`。只有合法 current record UUID 与 `matched` 同时成立才返回 record ID；负 reason 和 record/reason 不一致继续返回 nil。server 将正匹配转换为当前 opaque-handle activation，并在 ACK 中返回 `nextCommand=activation`；client 清除 lookup active request 后直接 fetch，Darwin 仅作辅助唤醒。extension 行为仍是原 content/userInfo 不变、只修改最终 content 副本，旧 `observerOnly=1/dryRun=1` 诊断字段已经删除。

QQ 9.3.50.604 设备曾证明 SpringBoard 通用对象图不携带可与当前 App inventory 对应的 peer identity；因此当前 QQ 不再使用该通用候选路线，而是由 exact Notification Service 把普通三段 `acme` 第 0 段转为 namespaced pseudonym envelope。SpringBoard 只消费唯一合法 envelope，不回退通用 QQ token。

`MFSmallWindowService` 对 QQ/微信携带的是 challenge UUID；对抖音仍携带 legacy opaque handle。微信 snapshot 和通知 activation 已统一使用 `MFPlatformQuickReplyTransport`，旧 `MFQuickReplyTransport` 不再是通知 fallback。

### 2.2 未读规则

- 微信和 QQ 只在 notification identity 唯一匹配当前 record 时更新 unread；QQ C2C/group 都允许进入各自精确激活，其他失败类型保持负 ACK；
- App 不运行或当前 snapshot 尚未完成时，不启动 App 只为制造绿点，也不回写 legacy Store；
- 通知下拉会在小窗启动 App 后继续等待当前 generation，再完成匹配；
- live 未读使用当前 generation 的内存 overlay，并由后续 App publication/selection 或成功 activation ACK 收敛；
- 普通 Dock activation 可以抢占只读的后台 unread lookup，用户显式操作优先。

### 2.3 抖音边界

抖音没有迁移到 QQ/微信 token/live-v2 身份合同，仍使用自己的 legacy Store、conversation identity 和 `AWEIMTransferUtility` route。当前 40.2.0 二进制中 route 合同可准入，代码也没有根据 selector 存在就调用未知 `create`。257 两次运行样本分别从小窗请求到首个真实 Dock snapshot 用时约 15.93 秒和 11.83 秒。`chatDataManager`/first page readiness 约占 4–5.5 秒；其后旧实现坚持加载全部分页再做第一次 publication，又占 5.26–6.78 秒。首包直接从 SpringBoard Store 命中绝大多数真实头像缓存，头像 load queue 为 0，未观察到首包等待 `avatar-updated`，因此根因是全量 inventory 门，不是图片下载。258 两阶段设备样本在 first page ready 后发布 19 项 prefix、18 项真实缓存头像，日志首显 6.94 秒；后台 final-full 完整收敛 165 项，未丢后页或破坏 route。

### 2.4 当前验证

- token 域隔离、输入上限、唯一/零/多匹配：纯逻辑测试通过；
- live state `clientRecordID -> current handle`、live unread、lookup→activation→ACK：transport boundary 测试通过；
- QQ/微信 notification 不读 legacy Store、SmallWindow post-surface 使用 platform transport、抖音不调用 `create`：源码合同测试通过；
- RootHide `arm64e` debug 编译和打包通过；
- QQ 当前 62 条 inventory、Surface-first、current generation/revision/rebind 和 lookup command：设备已证明；
- QQ `0.8.8-252` exact identity：extension envelope、SpringBoard token、62 条 current inventory 全类型唯一匹配和热启动好友 C2C 正激活已完成设备验证；群在 252 被旧策略拒绝；
- QQ `0.8.8-252` 冷启动好友：16:31:40.826 接受 `revision=1/items=0`，16:31:41.082 立即终结为 `not-found`，16:31:41.764/16:31:42.585 才到 20/62 条 inventory；该顺序是 253 revision-retry 合同的直接根因证据；
- QQ `0.8.8-253` 冷启动好友：`revision=1/items=0` 上出现 `notification-lookup-deferred`，QQ 自身随后选中受支持会话且用户视觉确认为通知目标；但无 `notification-lookup-resumed/matched/activation ACK`，无 MeiFlow 生产 route 或旧被动 route probe invocation，因此只能记为 QQ 原生冷启动旁路视觉成功；
- `0.8.8-254` 设备 C2C：空 revision 上 `not-found` 保留 request，21 条和 62 条 revision reply 都返回 `notificationLookupReady=1`并由 App 直接 fetch；62 条时 `matchedC2C=1/activationAllowed=1`，`commonutil-c2c` 路由后 `settledQQChatType=1/pendingQQRouteKeyMatches=1`，最终 `acknowledged=1/success=1/exactConversationRouted=1`；
- `0.8.8-254` 设备 group：background unread 和下拉都为 `matchedGroup=1/activationAllowed=1`，`groupremote-group` 以 `chatType=2` 调用，settle 为 `settledQQChatType=2/pendingQQRouteKeyMatches=1`，最终 `acknowledged=1/success=1/exactConversationRouted=1`；
- 微信 `8.0.76.36` 设备：263 条 live inventory、`routeReady=1`、revision 1/2 response-driven retry 已证明；5 个通知外壳 token 均 `not-found`，最终 `acknowledged=0/reason=timed-out`，SourceRelativeRouter 无调用；
- QQ Notification Service E0：filter 已加入 exact `com.tencent.mqq.notificationService`；`NotificationService didReceiveNotificationRequest:withContentHandler:` 以 `v32@0:8@16@?24`、direct owner 和 `QQNotificationService` image 准入。extension 只启动只读 probe，input/output content 原对象不变，原 handler 最多转发一次；
- QQ E0 好友样本：input/output 分别为 3/6 个顶层键、3 个已访问容器、无遍历截断；`fromUin/fromUIN/isGroup/groupCode/msgType/messageType/chatType` 均未出现，原 handler 只转发一次；
- QQ E0.1 格式对照：二进制包含两段 protobuf、至少四段 AV 和当前实机三段数字三套 `acme` 合同。5 个同一好友样本的第 0/2 段稳定、第 1 段为事件时间；群样本第 0/2 段变化、第 1 段仍为事件时间。AV 群判据对好友和群均返回群，不能复用；extension native recent list 在 QQ 前台刷新后仍为 0；
- 微信真实通知下拉：256 E1a 好友/群 identity dry-run 均已验证；257 E1b 好友/群 production activation、route/settle、正 ACK 与视觉均已闭环。

### 2.5 QQ extension 两阶段边界

E0 已实现并完成一条普通好友消息取证：probe 只读解密前后 userInfo 的有界形状，原 notification content 不变，extension 不启动 Barrage、Keyboard、SmallWindow 或完整 QQ runtime。该样本否定了“普通好友通知直接含 `fromUin`”的假设。

当前二进制和实机共有三个不同合同：`QQPushUtilityEx` 要求两段 `Base64(MsgBody)|57392`；`QQAVAPNSInfo initWithUserInfo:` 至少四段时把第 0/1 段作为 `fromUin/pushTimestamp` 并从第 2 段推导 AV `isGroup`；当前普通好友/群消息则是三段纯数字。三段样本动态证明第 1 段是秒级事件时间，第 0 段随会话变化；第 2 段在好友内稳定、群样本变化，但 AV `%10` 规则对两者都返回群，因此不能作为当前类型判据。

E1a 已先完成无激活设备验证：主 QQ 从现有 `MFQQPseudonymKeyMaterial` 向 app group 原子镜像 key，extension 只读；三段第 0 段在独立 notification 域生成 pseudonym，最终 content 只追加 version/key ID/pseudonym；SpringBoard 只消费唯一 envelope。好友样本在当前 62 条记录中唯一命中 C2C，群样本唯一命中 group。

首次 banner 样本曾因对象图到达最大深度就无条件标记 truncated，虽已找到唯一 envelope 仍丢失 challenge。回归测试已固定“只有边界后仍存在可遍历子节点才算 truncated”；修正版 banner 为 `validEnvelopeCount=1/traversalTruncated=0/tokenReady=1`。

`0.8.8-254` 对唯一 `chatType=1/2` 都返回当前 `clientRecordID + matched`，但零/多匹配、未知 record、reason/record 不一致和跨类型碰撞继续负 ACK。冷启动好友和群通知均已在同一 254 候选上完成原生 route、`chatType + peerUIN` settle 与最终正 ACK。如果未来样本中精确目标已由 QQ 原生冷启动路线选中，transport 应直接完成正 ACK，不重复调用 C2C/group route。

## 3. 微信 live inventory latest-wins

### 3.1 当前状态机

```text
U1 -> publishInFlight = YES
U2 -> 覆盖 pendingInventoryCandidates/capabilities/manager
U3 -> 再次覆盖同一个 pending 槽
U1 completion -> 只有仍拥有该 revision 才清 in-flight
              -> drainPendingInventory
              -> 发布最新 U3，不回放 U2
```

completion 使用 `ownsFlight` 防止一个同步提交失败后迟到的 completion 清除下一次 publication 的 in-flight 状态。pending 是一个有界 latest-wins 槽，不是历史队列；inventory drain 先于 selection drain，selection 不得越过尚未映射的 record。

### 3.2 当前验证

- 旧 `publishInFlight -> return` 丢更新入口已由源码合同禁止；
- pending input、capability、route manager 和 completion drain 已进入生产实现；
- arm64e 编译通过；
- 257 已完成一次真实设备受控 IPC in-flight 交错：19:27:01 revision 10 提交后 SpringBoard 暂停 4 秒；19:27:03 第二次 `notify-new-msg` inventory/rebind 在 revision 10 completion 前到达，生产入口因 `publishInFlight=YES` 覆盖 pending 槽。恢复后 revision 10 于 19:27:05 完成，其两个重试均为 `idempotent=1`；随后 pending 于 19:27:06 发布为 revision 11，SpringBoard `changed=1/idempotent=0`，App `accepted=1/current=1`。未复现丢更新或 stale completion 破坏，因此不修改微信代码。

## 4. 测试 revision 解耦

原问题共 9 处精确绑定：6 个正式 SmallWindow 测试要求 `0.8.8-200`，另有一个 `0.8.8-226` 和两个 `0.8.8-230`。这些判断与被测试的 Scene/头像源码合同无关，现已全部删除；没有把数字机械替换为 `252`。

`MFNoExactControlRevisionSourceTests.sh` 会拒绝测试目录重新出现 `Version: 0.8.8-<固定数字>`。包版本和 Debian 元数据由构建/验包阶段负责，行为测试不再充当候选包身份测试。

当前该护栏和六个原失败脚本的独立聚焦检查均已通过。完整 `tests/run.sh` 已按约定启动一次，但在第二个既有架构护栏停止：当前 `MFPlatformQuickReplyRuntime.m` 为 3662 行，`MFResponsibilitySliceSourceTests.sh` 要求 `<3000`。当前工作树相对 HEAD 对该 root 的既有增长远大于本轮 resolver；本轮新增 resolver 已提取到 `MFQQQuickReplyAdapter+Inventory.inc`，未通过抬高阈值掩盖剩余切片债务。

## 5. P2 — 生产树中的历史和不可达实现

### 5.1 未进入主 Makefile 的 QuickReply 实现

当前有 16 个 `.m/.c` 未进入主生产编译：

```text
MFConversationDiagnosticBridge.m
MFPlatformConversationGetterDiagnosticProbe.m
MFQQAIOFactoryContextMetadataProbe.m
MFQQAIOFactoryPassiveProbe.m
MFQQAvatarAsyncProviderPassiveProbe.m
MFQQAvatarParameterTemplate.m
MFQQAvatarViewSpikePolicy.c
MFQQCallerStreamingRange.c
MFWeChatConversationAdapter.m
MFWeChatConversationKindProbe.m
MFWeChatDockEligibilityProbe.m
MFWeChatExistingSurfaceConnector.m
MFWeChatHighLevelRoutePassiveProbe.m
MFWeChatOneShotActivationProbe.m
MFWeChatQuickReplyPassiveNavigationProbe.m
MFWeChatStableIdentityProbe.m
```

这些引用只在旧文件组内部或测试中闭环。旧微信 Adapter/Connector/OneShot 与当前 LiveDisplay/SourceRelativeRouter 是两套架构，继续并列会误导维护者。

Preferences 还有未编译的 `MFQuickReplyBlacklistController.m`，已被平台页 controller 替代。

当前动作：只记录，不在 Bug 修复中顺手删除。

### 5.2 编译但无生产调用者的 SmallWindow Observer

以下实现仍列在 Makefile，却没有当前生产调用者，也没有 `+load`/constructor 自动启动：

```text
MFWorkspaceApplicationContextBuilderObserver
MFWorkspaceLayoutStateBuilderObserver
MFWorkspaceTransactionFactoryObserver
MFWorkspaceAppActivationTransactionObserver
MFWorkspaceApplicationLaunchPreparationObserver
```

`MFSmallWindowService` 启动日志也明确声明这些历史 evidence observer 未启动。它们增加编译/二进制和阅读成本，但移除前要先修改专门要求“保留历史源码”的旧测试。

### 5.3 仍在运行的诊断

`MFPlatformConversationABIDiagnosticProbe` 仍由 QQ/抖音 runtime 启动；`MFSceneOrientationAuthorityProbe` 仍由 SmallWindow 启动。它们不是上述无调用者代码，不能一起删除。

## 6. P2 — 重复逻辑

对当前 Makefile 可达源码进行 12 行非空代码块比较，主要重复簇为：

| 重复区域 | 观察 | 风险 |
| --- | --- | --- |
| QQ/Douyin account metadata probes | 49 个重合窗口；两者当前也没有生产调用者 | 历史复制和二进制负担 |
| warm/cold Bootstrap handoff | 30 个重合窗口 | 修一条路线时另一条可能漂移，但事务差异较大，不能草率合并 |
| fullscreen-shrink / corner-pan recognizer | 25 个重合窗口 | 显示方向、坐标和手势 admission 可能不一致 |
| corner-pan / Mini recognizer | 17 个重合窗口 | 主显示 Scene 和输入判断可能漂移 |
| WeChat LiveDisplay / SourceRelativeRouter | 16 个重合窗口 | 对“当前可见 controller”的判断可能分裂 |
| Platform Runtime / WeChat 两文件 | 各 7 个重合窗口 | 三处独立 UIKit 可见层级遍历 |
| workspace evidence observers | 多组 5–12 个重合窗口 | 历史诊断模板复制 |

建议顺序：

1. 先完成本轮 notification/latest-wins 的离线与设备闭环；
2. 再删除已经证明不可达的历史编译项；
3. 为可见 controller/window 选择建立纯 helper 与多 window 测试；
4. 手势和 Bootstrap 只在各自设备/策略回归充分后提取公共部分；
5. 不把“大文件变小”本身当成成功标准。

## 7. 当前测试与验证边界

本轮已经完成：

- QQ、微信、抖音三份当前设备二进制的 UUID/SHA、关键 owner/selector/type 静态核对；
- QQ 受控重启后的当前 generation、62 条 live inventory 和 activation capability 运行取证；
- 微信 263 条 live inventory、route ready 和多 revision publication 运行取证；
- token、probe、live state、transport boundary 与相关源码合同聚焦测试；
- `build.sh` 已生成 `0.8.8-257-1+debug` RootHide `arm64e` 包，SHA-256 为 `8bfe4809ab9af09d1403b5fa7b8fd8819a2fdf206591a744863b539173bdb96d`；包内 Mach-O 为 arm64e、UUID `2B6C9B09-631C-4FAA-9520-F50E81D39CE0`、minOS 17.1、SDK 26.2；
- 254 新包安装、SpringBoard 重载、QQ 实际加载以及冷启动好友/群通知精确会话闭环；
- 255 微信 Notification Service E0 只读探针的设备样本；
- 256 微信 E1a 好友/群聊真正冷启动 pseudonym dry-run 设备匹配；
- 257 微信 E1b activation policy、positive lookup response-driven fetch、13 项聚焦测试、编译与验包；
- 257 微信 E1b 冷启动好友 exact envelope、current revision、direct activation fetch、source-relative route、settle、正 ACK 与视觉闭环；
- 257 微信 E1b 冷启动群聊 exact envelope、current revision、direct activation fetch、source-relative route、settle、正 ACK 与视觉闭环；
- 257 微信 publication revision 10 in-flight、第二次 inventory pending replacement、revision 11 drain 与最终 current completion 设备闭环；
- 258 抖音 current-prefix/final-full 源码合同、相邻 7 项聚焦测试、arm64e 编译与包体检查；
- 258 抖音真正冷启动 19 项 current-prefix/18 项真实缓存头像首显、165 项 final-full 完整收敛与最终 Dock 正确会话点击；
- 完整 `tests/run.sh` 启动一次，并定位到既有 composition-root 行数护栏。

本轮尚未完成：

- 越过既有 composition-root 护栏后的全套剩余测试；
- Final package；

静态二进制、运行清单、离线测试、编译和设备交互各自是不同证据层级，不互相替代。

## 8. 后续工作顺序

1. 如要恢复完整套件，单独审计并切分 `MFPlatformQuickReplyRuntime.m` 的既有责任体，不能提高 `<3000` 护栏；
2. QQ 254、微信 257 notification 和微信 publication in-flight 已闭环，不再重复回测；
3. 抖音通知/原生 route 不变，只修当前代 first-page prefix 到最终全量 inventory 的发布时机；
4. 再单独决定是否删除不可达源码或提取其他重复 helper。

每一步只处理一个根因。前一步通过不自动授权下一步的架构重构、发布或设备写入。
