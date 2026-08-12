# Quick Session Dock 当前架构

更新日期：2026-08-12
源码基线：`0.8.8 / build 808`，包含受保护的 registry 有界淘汰策略

本文只描述当前源码已经接线的行为。历史方案、失败尝试和真机取证过程统一记录在仓库同级的 `MeiFlow_真机踩坑与技术优化.md`，不作为开发指引。

## 1. 当前结论

Quick Session Dock 是 SpringBoard 中现有轻量小窗的头像附件。它不创建聊天控制器、不读取聊天正文，也不创建第二个 Scene 或窗口。显示名、username 与正文路径已经停止，跨进程只传值快照。用户点击头像后，WeChat 进程只在自己的现有 navigation/Scene 表面调用版本锁定的原生入口；SpringBoard 只有在 ACK 成功后才移动选中状态。

当前生产能力是：

- WeChat 8.0.75（build 8.0.75.33）一个进程代际内的会话观察、候选池、头像快照和 list-to-chat 原生切换。
- SpringBoard 五槽 Dock、连续线性投影、可选 pin、pending/ACK 选中状态。
- 独立 QuickReply CFMessagePort 和独立 libSandy profile。

当前不承诺：

- WeChat 重启后的固定联系人重绑定；
- 按真实消息时间排序；
- SpringBoard 重启而 WeChat 保持存活时的自动快照补偿；
- chat-to-chat pop-then-native-push；该路径已在生产连接器中 fail-closed。

## 2. 运行拓扑与启动

```text
SpringBoard
  Tweak.xm
    -> MFQuickReplyTransport.startSpringBoardServer
    -> MFQuickSessionDockCoordinator.start
    -> MFFlymeWindowShellPresenter / MFQuickSessionDockView

WeChat (com.tencent.xin, 8.0.75.33)
  Tweak.xm
    -> MFWeChatQuickReplyProbe.start
      -> MFQuickReplyTransport.startWeChatClientWithProcessGeneration:
      -> MFWeChatConversationAdapter
      -> MFWeChatQuickReplyPassiveNavigationProbe

WeChat value path
  passive native observation
    -> adapter weak anchors + MFInProcessConversationRegistry
    -> kind/eligibility evidence + bounded avatar bytes
    -> snapshot (opaque handle, avatar, counters, selected)
    -> QuickReply transport
    -> SpringBoard coordinator -> Presenter Dock
```

`Tweak.xm` 只按 bundle 启动对应进程能力。SpringBoard 负责 server 和 Dock；WeChat 负责 client、被动导航探针和 adapter。QQ、抖音没有生产 Adapter/Connector，不能复用 WeChat 私有 ABI。

## 3. 模块责任

| 模块 | 当前责任 | 不拥有的内容 |
| --- | --- | --- |
| `MFInProcessConversationRegistry` | 主线程、Foundation-only 的值记录；证据状态、激活计数、active key、最多 32 条候选 | UIKit、Scene、nav、私有对象、IPC、持久化 |
| `MFWeChatConversationAdapter` | 将被动原生导航映射为进程内 opaque key；持有 weak native/nav/manager anchor；运行 kind、brand、avatar 合同；生成值快照 | username、昵称、消息正文、跨进程原生指针 |
| `MFWeChatQuickReplyPassiveNavigationProbe` | 在宿主原始导航返回后观察已验证的 WeChat route | 主动跳转、消息读取 |
| `MFWeChatExistingSurfaceConnector` | 对 list-root -> native Push 做 preflight、一次调用和 settled 校验；chat-to-chat 直接拒绝 | pop 栈、UIKit 回滚、Scene activation、自绘聊天页 |
| `MFQuickReplyTransport` | hello、snapshot、fetch-command、ACK、TTL、generation/nonce 会话状态 | caller audit token、持久化队列 |
| `MFQuickSessionDockCoordinator` | SpringBoard 值校验、头像解码、pin、pending、ACK 后 selected 投影 | WeChat 对象、名称、正文 |
| `MFQuickSessionDockView` | 现有 Presenter 内的五槽头像 UI 和输入 | 新 UIWindow、独立拖动区 |

## 4. 候选池与容量策略

`MFInProcessConversationRegistry` 的 hard maximum 为 32。记录的 identity 是 `platformIdentifier + adapterIdentifier + processGenerationIdentifier + opaqueSessionToken`；opaque token 只在一个 WeChat 进程代际内有效。

registry 提供显式的受保护淘汰入口 `evictLeastRecentlyObservedSessionKeyProtectingKeys:`（声明见 `QuickReply/MFInProcessConversationRegistry.h` 的方法名）。淘汰前 registry 自动保护自己的 `activeKey`，adapter 另外传入 `publishedActiveKey`。候选按以下确定性顺序比较：`Unsupported` 优先，其次 `Unknown`，再其次 `Verified + Ineligible`，最后 `Verified + Eligible`；同一 evidence disposition 内依次比较 `activationCount`、`lastObservedSequence`、`firstObservedSequence` 和 opaque token。淘汰成功会递增 registry revision；adapter 的 `removeAdapterAnchorForKey:`（实现见 `QuickReply/MFWeChatConversationAdapter.m`）随后清理 `objectToKey`、`keyToObject`、navigation/manager、句柄、头像、重试和 brand 缓存。若所有记录都受保护，返回 nil，新的观察 fail-closed。

清理不会在 prune/evict 方法内部各发一次中间 snapshot。`ingestNativeConversationObject:` 记录清理前实际可投影的 opaque handle 集合，在弱锚清理、容量准备和观察完成后统一判断：只有旧投影集合被收缩，或非 deferred 的新 eligible 观察需要发布时，才发送一次 snapshot。因此 `deferSnapshotPublication=YES` 不能让已删除 handle 继续留在 SpringBoard。

`Unknown`、`Unsupported` 和 `Verified + Ineligible` 记录不会进入 Dock 投影；候选池保留它们只是为了在同一进程代际内记住证据结果。`MFQuickReplyRecordIsEligibleForDockProjection` 是唯一投影准入条件。

## 5. 实际快照与 Dock 排序

adapter 的 `quickReplyTransportSnapshot` 当前调用 `MFQuickReplyProjectLinearDockKeys(records, @[], nil)`。因此当前生产接线只提供：

- `Verified + Eligible` 记录；
- activation count 的 frequent 排序；
- first-observed 的稳定 fallback；
- avatar、opaque handle、activationCount、firstObservedSequence、selected。

投影 API 已定义 `MFQuickReplyMessageActivitySignal`，但当前没有生产 message-activity producer，adapter 传入的是空 signal 数组；不能把 `lastObservedAt` 或打开次数称为“最新消息时间”。Coordinator 只在 SpringBoard 侧应用当前 pin 和 frequent 排序，不会凭空生成消息活动。

Dock 状态由 coordinator 管理：新 process generation 清空旧 pin、pending 和 selected；snapshot 到达时保留最新 remote selected；有 pending request 时冻结选中圈；只有匹配 request ID 的成功 ACK 才把 selected 移到目标。头像每项和 transport 的有效上限统一为 `MFQuickReplyMaximumAvatarBytes = 32 * 1024`。

## 6. 原生切换路径

```text
Dock tap
  -> SpringBoard enqueueActivationForOpaqueSessionHandle (TTL 4s)
  -> Darwin command notification
  -> WeChat fetch-command
  -> adapter resolve target weak anchor
  -> connector list-push preflight
  -> exact short Push (animated=YES, jumpToLocationNode=nil)
  -> passive full-hook sequence + settled stack/window/scene checks
  -> WeChat ACK
  -> SpringBoard completion updates selected
```

生产 connector 仅接受同一 WeChat navigation 中 `stack=1`、root/top 为 `NewMainFrameViewController` 的 list-push。成功 settled 需要同一 navigation、window、`UIWindowScene`、root，并出现新的聊天 top，栈为 2。

聊天页 A -> B（包括历史上称为 `chatReplace` 的方向）当前不属于生产能力：connector 只承认 list-root -> native push，chat-to-chat preflight 直接返回负 ACK，不执行 pop、UIKit 栈恢复或第二次 native push。旧 rollback 日志、旧实现和候选 selector 只能作为踩坑证据，不能作为当前开发入口。

任何 host/build、direct owner、type encoding、IMP image/offset、anchor、sequence 或 settled surface 检查失败，都保持原 selected，不改变小窗状态。

在真正的 native 调用前，`MFWeChatQuickReplyProbe` 只做 ABI/owner/IMP inventory；被动探针在原始调用返回后最多观察 8 次参数存活。实际 Dock 不使用它，改走独立 command/ACK 与 ExistingSurfaceConnector。这里的 completion 当前实证为栈 block：只记录 class/presence，不复制、不弱引用、不调用；`parameterReuseAuthorized=0`，身份、参数内容和消息正文均不因此获得读取或复用授权。

## 7. 进程边界、IPC 与安全语义

transport schema 只允许 opaque handle、头像 bytes、activation count、first-observed sequence 和 selected。原始 `CContact`、nav、Scene、username、显示名、消息正文、URL 和私有指针不跨进程。

libSandy profile 的 `AllowedProcesses` 是 `com.tencent.xin`，Mach port 只开放 `com.xcode.meiflow.quickreply.ipc`。协议 hello 还检查声明的 bundle/version/build，并绑定 process generation、client nonce、server nonce；后续操作必须匹配三者。

这里的“绑定”是 allowlist-constrained/session-bound，不是 caller-authenticated：`CFMessagePort` 回调没有可消费的 audit token，nonce 只能保证会话连续性和拒绝晚到/重放。若未来扩大到通用第三方客户端或更敏感数据，必须迁移到能验证 audit token/code-signing identity 的 IPC。

## 8. 重启与快照补偿边界

当前 server/client 状态都是进程内静态内存：

- SpringBoard server 重启后，`MFQuickReplyServerLatestSnapshot`、generation、nonce 和 pending request 都为空；`startSpringBoardServer` 只重新创建 CFMessagePort，不从磁盘或 WeChat 查询快照。
- WeChat client 保留自己的 `MFQuickReplyClientLatestSnapshot`，但没有独立的 server-restart notification 或 catch-up timer。只有新的 snapshot publish，或发送旧 server nonce 得到 `session` 后触发重新 hello，再重发当前快照。
- 因此“SpringBoard 重启、WeChat 不重启、没有新导航/头像变化”时，Dock 会暂时为空；这不是稳定恢复能力。WeChat 重新启动会生成新的 process generation，并在 adapter 首次发布快照后重新建立会话。
- snapshot 不落盘，pending command 不跨进程代际恢复；新 hello 会清空旧 server snapshot 并使旧 ACK 失效。

若要补齐 server restart catch-up，需要新增可验证的重连/重发触发和测试，不得通过伪造旧联系人或持久化私有对象来补偿。

## 9. Stable identity 与 message activity 接线状态

`MFWeChatStableIdentityProbe` 当前只是版本锁定、带诊断 HMAC 的独立探针：它未加入 `Makefile`，没有 production caller，也没有把结果接入 `MFQuickReplySessionKey` 或 rebind。因此不能宣称跨微信重启 pin/rebind、稳定联系人恢复或持久化排序。

`MFQuickReplyMessageActivitySignal` 只有值模型和 projector 消费接口；当前没有 WeChat 消息活动源，也没有消息数据库/正文读取路径。所有排序只能使用 activation count 和稳定 fallback。

## 10. 已验证与待验证

离线源码和单元测试覆盖：registry revision/evidence/容量边界与 evidence-class 排序、Dock
投影、transport value shape、头像上限、connector source guards、ACK 状态机和当前入口接线。
发布证据以完整 `./tests/run.sh` 和 `./build.sh` 后的包元数据核验为准；这些结果不替代真机。

仍需真机验证的内容：

1. list-push 连续点击、ACK 与栈不增长；
2. avatar provider 在私聊/群聊样本中的返回成功率；
3. SpringBoard 重启后的空快照窗口和后续 catch-up 行为（当前预期是无自动补偿）；
4. 任何 stable identity/rebind 或 message activity 实现，在接线前不得写入当前生产文档。

## 11. 代码索引

| 入口/状态 | 源码 |
| --- | --- |
| 进程分流 | `Tweak.xm:%ctor` |
| WeChat client 与 command bridge | `QuickReply/MFWeChatQuickReplyProbe.m:-start` |
| 被动观察与值快照 | `QuickReply/MFWeChatConversationAdapter.m` |
| registry 与容量淘汰 | `QuickReply/MFInProcessConversationRegistry.h/.m` |
| 投影规则 | `QuickReply/MFQuickReplyDockProjectionPolicy.h/.m` |
| transport server/client | `QuickReply/MFQuickReplyTransport.h/.m` |
| native activation | `QuickReply/MFWeChatExistingSurfaceConnector.m` |
| SpringBoard Dock 状态 | `QuickReply/MFQuickSessionDockCoordinator.m` |
| Dock UI | `QuickReply/MFQuickSessionDockView.m` |

当前文档的裁决顺序是：可执行源码和有效配置 > 已运行测试/真机证据 > 本文。任何新增私有 ABI、跨进程字段、持久化或重启恢复能力，都必须先更新代码、测试和证据，再更新本文。
