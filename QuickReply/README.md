# QuickReply 与头像 Dock

QuickReply 采用“SpringBoard 值状态 + App 内原生对象 + 平台独立 ABI”。微信、QQ、抖音共享有限的 transport/Dock 机制，但不共享未经各平台独立验证的 selector、模型、offset、navigation 或 route。

顶层运行关系见 [当前架构](../docs/ARCHITECTURE.md)，当前缺陷见 [开发状态](../docs/DEVELOPMENT.md)。

## 1. 进程边界

```text
SpringBoard
  -> 三个平台 endpoint/server state
  -> snapshot validation / handle mapping
  -> 每 bundle Dock coordinator
  -> fixed / blacklist preferences
  -> opaque-handle command / ACK

WeChat
  -> WeChat Inventory / LiveDisplay / SourceRelativeRouter

QQ or Douyin
  -> MFPlatformQuickReplyRuntime
       -> 当前平台 adapter slices
```

SpringBoard 不持有联系人、聊天 model、manager、navigation 或 controller。App 内对象只在当前 process generation 有效，跨进程只发送严格白名单值。

## 2. 公共组件

| 组件 | 当前职责 |
| --- | --- |
| `MFQuickReplyPlatform` | 三平台唯一 bundle/process 映射与 identity gate |
| `MFPlatformQuickReplyTransport` | 微信、QQ、抖音独立 port 的当前公共 transport；generation、nonce、snapshot、notification lookup、unread、activation、ACK |
| `MFNotificationIdentityChallenge` | QQ/微信平台域隔离 HMAC token 与当前 process-local record 唯一匹配 |
| `MFQuickReplyLiveDisplayState` | QQ/微信 Store-free live-v2 schema、revision 和 recordID→opaqueHandle mapping |
| `MFQuickSessionDockCoordinator` | SpringBoard 按 bundle 消费 snapshot、管理 pending selection、固定和黑名单 |
| `MFQuickSessionDockView` | 五槽可滚动 Dock、选择/固定/未读视觉和手势 |
| `MFQuickReplyDockProjectionPolicy` | 黑名单 → 一个固定项 → 原生顺序 → 去重 |
| `MFQuickReplyPseudonymPreferences` | QQ/微信 key ID、固定 pseudonym 和 blacklist pseudonym |
| `MFGlobalDockActivationCoordinator` | QQ/抖音需要的公共 tab/navigation surface 准备和返回原位 |
| `MFABICapabilityResolver` | runtime class/owner/type/arguments/image/direct-dispatch 能力判定；offset 仅为诊断字段 |

`MFQuickReplyTransport` 是旧微信 Store/rebind/activation 协议。SpringBoard 仍启动它，且它负责启动 platform server state，但当前微信 Dock 已明确忽略它的 snapshot，微信 App 也不启动它的 legacy client。不得把这个类重新写成“当前微信 transport”。

`MFQuickReplySpringBoardStore` 当前只服务抖音 legacy snapshot。QQ/微信 notification lookup 使用短生命周期 challenge 和当前 live-state mapping，不再读取各自 legacy Store。

## 3. live-v2 合同

QQ/微信提交的每项只能包含：

```text
clientRecordID
stableSessionPseudonym
ordinal
avatarData
nickname
selected
hasUnread
activationAvailable
```

约束：

- record ID 必须是当前 generation UUID；
- pseudonym 固定 32 bytes，同一 snapshot 唯一；
- ordinal 是唯一的 `uint32`；
- selected 最多一个；
- 三个 Boolean 必须是 CFBoolean；
- 单头像和聚合头像字节均有限制；
- nickname 仅供当前显示，有长度和控制字符限制；
- SpringBoard 生成 opaque handle，并返回严格 recordID→handle mapping；
- 同 revision 重放必须内容相同，更旧 revision 拒绝；
- 当前 snapshot 可以权威清空，但不使用 Store 恢复可点击视觉。

原始 username/UIN/UID、消息、URL、草稿、App object 和 pointer 不进入 live-v2 snapshot。

## 4. 微信

### 4.1 当前编译组件

```text
MFWeChatQuickReplyProbe
MFWeChatSessionInventoryProbe
MFWeChatUnreadEventProbe
MFWeChatDisplayCapabilityRegistry
MFWeChatLiveDisplayItemBuilder
MFWeChatLiveDisplayProducer
MFWeChatAvatarProvider
MFWeChatNicknameProvider
MFWeChatStableSessionPseudonym
MFWeChatSourceRelativeRoutePolicy
MFWeChatSourceRelativeRouter
```

旧 `MFWeChatConversationAdapter`、`MFWeChatExistingSurfaceConnector`、`MFWeChatOneShotActivationProbe`、旧 passive/high-level probes 和旧 stable identity probe 没有进入 Makefile，也没有生产启动者。

### 4.2 Inventory 与显示

`MFWeChatSessionInventoryProbe` 从 `MMNewSessionMgr` 枚举完整 reported set，结构过滤为：

```text
exact MMSessionInfo
&& !isHidden
&& !isInChatBox
```

`isChatSession` 只用于诊断计数，不作为会话显示过滤条件。`4096` 是损坏 count 的 fail-closed 上限，不是正常候选池上限。

每个可见会话在微信进程内解析 exact `CContact`、internal username、头像、昵称和 unread。internal username 只用于：

- 当前进程 `clientRecordID` 映射；
- 以微信 container 内 256-bit key 生成 stable-session pseudonym；
- 当前可见聊天 selection 对照。

它不传到 SpringBoard，不写日志或设置 UI。

### 4.3 激活与返回

```text
Dock opaque handle
  -> Producer contactsByHandle
  -> current manager proxy
  -> MFWeChatSourceRelativeRouter
  -> current visible navigation/source
  -> PushOtherBaseMsgControllerByContact:navigationController:animated:
  -> viewDidAppear target settle
  -> ACK
```

前向 settle 同时要求：目标 contact、同 navigation/window/scene、stack 增加一层、target 为 top 且在原 window。

首个 A→B 保存 return transaction。B→C 允许在同一事务上嵌套；等待页面 transition completion 和下一主队列 turn 后删除 B，使栈由 `A,B,C` 收敛为 `A,C`。C 原生 Back 返回 A 后消费事务。

Router 不 reset root/tab，不选择列表 row，不调用旧 short/full push，不改 logic cache，不构造聊天 controller。任何条件不足均负 ACK。

### 4.4 通知与 publication 收敛

微信 notification identity 在 SpringBoard 只生成平台域隔离的一次性 token。SmallWindow 先打开真实 Surface，再等待当前 `processGeneration/revision/rebindComplete`；微信进程用最近一次已接受 inventory 的 `internalUsername` 做唯一匹配，只返回当前 `clientRecordID`，随后复用 platform activation 和原生 settle ACK。E1a 前的 `8.0.76.36` 冷启动基线中，SpringBoard 的 5 个外壳 token 对 263 条 current records 在 revision 1/2 都为 `not-found`，request timeout，Router 未调用；256 用独立 notification pseudonym envelope 补齐 producer identity，257 再将已证明的唯一匹配接入 production activation。

实际 Notification Service extension 是 `com.tencent.xin.WeChatNotificationServiceExtension`，UUID `D4CDCC27-E8EC-3EFB-B611-50839FBBA061`。二进制显示 outer `NotificationService` 把 mutable content/userInfo 传给 inner `ChatMessageIntentHandler`；inner 方法从 `userInfo[@"u"]` 读取 username 并用于 `saveDirForUsername:`，却没有将它暴露到 intent conversation/contact identifier。255 E0 好友样本已确认 exact extension、outer/inner ABI 与只读 hook 均准入；17 项 inner userInfo 中 `u/url/id/t/nst` 五键均存在且为非空无控字符字符串，`u` 长度 19。原 content/userInfo/handler 原样转发一次，不写 App Group、不附加 envelope、不激活；SpringBoard 仍只生成 4 个外壳 token。E0 只证明形状，不以长度推断会话身份。

256 E1a 使用主微信现有 key/key ID 并仅由主进程镜像到 `group.com.tencent.xin`；extension 只读。`u` 在独立 `wxnp1` 域生成 32-byte HMAC，inner final handler 只向 content 副本附加 version/key ID/pseudonym。SpringBoard 对微信 namespace 做有界唯一 envelope 解析，存在 namespace 时不回退通用 object graph token。好友与群聊两条真正冷启动设备样本中，extension 均附加一个合法 envelope，SpringBoard 均生成一个 challenge，主微信在 263 条 current records 中均得到 `resolverMatched=1/dryRunMatched=1`。好友 `u` 长度 19，群聊 `u` 长度 20；dry-run policy 按设计返回 nil record ID、`not-ready/activationAllowed=0`，Router 未调用。identity 语义已经实机证明，生产激活与 settle 尚未实现。

257 E1b 只让合法 current UUID 与 resolver `matched` 的一致组合返回 record ID 和 `activationAllowed=1`；其余结果继续失败关闭，旧 dry-run policy 已从源码、Makefile 和测试入口删除。SpringBoard 将 record ID 映射到同 generation handle，目标未 selected 时返回 `nextCommand=activation`；App 清除 lookup active request 后直接 fetch 下一命令，Darwin 只辅助唤醒。extension 仍只改 final content 副本，并已把误导的 `observerOnly/dryRun` 日志改为 `identityProducer/notificationCopyOnly`。实现、聚焦测试、编译与验包已完成。好友与群聊冷启动均从新 generation revision 0 等到 263 条 revision 1 current records，分别以长度 19/20 的 `u` 经 pseudonym 唯一命中；两条 direct fetch、SourceRelativeRouter preflight/native push/全部 settle 和最终正 ACK 均通过，视觉分别进入对应好友与群聊。微信通知精确会话 Bug 已闭环。

Producer 的完整 inventory publication 使用单槽 latest-wins：in-flight 时覆盖 pending candidates/capabilities/manager，completion 只有在仍拥有该 revision 时才能清除 single-flight 并 drain 最新状态。该实现已通过聚焦测试、arm64e 编译和 257 设备受控交错：revision 10 在 SpringBoard 暂停期间保持 in-flight，第二次 inventory/rebind 在其 completion 前到达；恢复后 revision 10 收敛，pending 以 revision 11 发布并得到 `changed=1/accepted=1/current=1`。未复现丢更新或 stale completion 破坏，不再修改微信代码。

## 5. QQ

QQ 由 `MFPlatformQuickReplyRuntime` 单例的 QQ 分支管理：

- `MFQQDisplayCapabilityRegistry` 解析 list part、native contacts、peer identity、nickname、unread 和 avatar 能力；
- `MFQQQuickReplyAdapter+Topology.inc` 观察消息 Tab/navigation 和 collection selection；
- `MFQQQuickReplyAdapter+Inventory.inc` 建立当前原生顺序；
- `MFQQAvatarProductionLoader.inc` 管理本地/原生头像、并发和当前 inventory binding；
- stable native key 生成 process-local record ID；
- `MFQQStableSessionPseudonym` 生成长期偏好身份；
- live-v2 publication 使用 revision、in-flight/pending 和 current-session 校验；
- C2C/group 只走各自已验证原生高层 route；
- notification route probe 只观察 QQ 自己的通知 ABI。

QQ display registry 的 offset 是 diagnostic-only，但 Runtime 中仍有一部分旧 getter/route 通过 `MFObservedMethodContract` 固定 offset 准入。文档必须把它描述为混合状态，而不是完全 versionless。

QQ notification resolver 从当前 inventory revision 的 session 读取 process-local `peerUid/peerUin` 候选，并且只允许一次性 token 唯一匹配。SpringBoard 只在同 generation live state 中映射 handle；空/部分 inventory 返回 `not-found` 时保留同一 request，同 revision 不重试，只在更高 revision 恢复 lookup。多匹配、过期、generation replacement 或 App 不 ready 时不回退 legacy Store。

QQ 9.3.50.604 实机已证明原始 SpringBoard bulletin/banner 不携带可与 App 候选相等的 identity：19 位 thread 也不等于任何当前 `contactId`，历史多轮结果均为 `not-found`。当前 MeiFlow 精确注入 `com.tencent.mqq.notificationService`；extension 分支只启动 `MFQQNotificationServiceIdentityProbe`，不启动 Barrage、Keyboard、SmallWindow 或平台 App runtime。producer 不修改 QQ 原 content，而是复制最终 content，并只在副本 userInfo 中追加 version/key ID/32-byte pseudonym envelope。

E0 好友消息样本中，hook 的 exact owner/type/image 合同准入；解密前 input 为 3 个顶层键，解密后 output 为 6 个顶层键，均只遍历 3 个容器且未截断。固定键 `fromUin/fromUIN/isGroup/groupCode/msgType/messageType/chatType` 在两侧均不存在，原 content handler 转发一次。

E0.1 对同一 extension 二进制和实机样本进一步区分出三种合同：`QQPushUtilityEx` 的两段 `Base64(MsgBody)|57392` 是一个 protobuf 分支；`QQAVAPNSInfo` 至少四段时才直接读取 `fromUin/pushTimestamp/type`；当前普通好友和群消息实际走第三种三段数字格式。5 个同一好友样本均为 `10/10/5`，第 0、2 段稳定，第 1 段每条变化且接近事件时间；群样本为 `9/10/5`，第 0、2 段相对好友变化，第 1 段仍是事件时间。AV 的 `%10` 群判据会把本轮好友和群样本都判为群，已证实不可复用。extension 自带 `QQChatListDocument` 即使 QQ 前台刷新后仍返回 `listCount=0`，也不能作为身份真值。

E1a 已把三段第 0 段转换为独立 HMAC 域的 32-byte pseudonym。主 QQ 是共享 key 的唯一写入者，只把现有 stable key/key ID 原子镜像到 `group.com.tencent.QQExtension`；extension 只读，并在复制的最终 content 中增加 version/key ID/pseudonym 三个 namespaced 字段。SpringBoard 对 QQ 只接受唯一合法 envelope，不再回退 thread/contact/intent 字符串扫描。

E1a 先证明好友 envelope 唯一命中 `chatType=1`、群 envelope 唯一命中 `chatType=2`，且 dry-run 不激活。`0.8.8-254` 已完成两条设备闭环：冷启动好友在空/21/62 条 inventory 间以 `notificationLookupReady=1` 两次直接 fetch，唯一命中 C2C 后走 `commonutil-c2c`，`chatType=1 + peerUIN` settle；群通知唯一命中 `matchedGroup=1/activationAllowed=1`，走 `groupremote-group`，`chatType=2 + peerUIN` settle。两条 SpringBoard 终态均为 `acknowledged=1/success=1/exactConversationRouted=1`。旧未编译 route 和已编译被动 probe 无 invocation，不是本次成功路径。

## 6. 抖音

抖音也由 `MFPlatformQuickReplyRuntime` 管理，但不共享 QQ 私有状态：

- `MFDouyinQuickReplyAdapter.inc` 负责全局库存、模型、头像和 high-level route；
- `MFDouyinQuickReplyAdapter+Selection.inc` 负责当前 selection；
- `MFQuickReplyUnreadPipeline.inc` 和 avatar/activation pipeline 只复用平台无关的状态机；
- `MFDouyinRuntimeCapability` 按当前 owner/type/image/direct dispatch 准入，offset 只作诊断；
- 当前显示走 platform transport 的 legacy Store records，不是 QQ/微信 live-v2；
- Dock activation 统一走 `AWEIMTransferUtility` high-level global transfer；
- ChatList 只提供库存、头像、顺序和手工观察；
- source top、target settle、单飞、连续会话压平和 return transaction 决定 ACK。

抖音 selector、类型、model 和 route 不得复制到 QQ 或微信。

257 两次设备运行证明首个真实头像 Dock 的等待不在 avatar loader：首个 164 项 publication 都直接命中 158 个 SpringBoard 真实头像缓存，`activeAvatarLoads=0/queuedAvatarLoads=0`，此前没有 `avatar-updated`。一次 existing-background Surface 路径约 15.93 秒，一次真正冷启动约 11.83 秒；共同耗时是等待 `chatDataManager`/first page 后，仍把 8 页、164 个会话全部加载完才首次 publication。当前 `publicationAtomic=1/partialPublished=0` 是延迟根因。后续修复必须使用当前进程原生 first-page model 建立可点击 prefix，并继续后台加载、最终提交完整 inventory；禁止用旧 Store 快照冒充当前可点击状态，也禁止强行构造 manager。

258 已实现上述两阶段：preflight 已有非空 first-page base array 时立即请求 current-prefix publication；若当时为空，则在首个 page completion 后请求。prefix 和 final 共享同一个解析/route-contract 准入，区别仅是 prefix 不要求全局最终计数且不清理未加载项，final 仍要求 exact count/exhausted 并独占 cleanup。两者共用 `publishInFlight/publishPending`；SpringBoard snapshot 保持当前 generation、`rebindComplete=1/persistedInventoryComplete=0`，后页固定项不会因 prefix 被退休。源码聚焦测试、编译和包体检查通过。真冷启动 current-prefix 在请求后 6.94 秒发布 19 项，其中 18 项立即命中真实头像缓存并显示；final-full 在 12.27 秒收敛到当前 165 项，完整计数、exhausted、cleanup 和 completion 全部通过。用户体感约 8 秒，最终 Dock 点击进入正确会话；点击时 final 已完成，所以不把它误记为 prefix 点击设备证据。

## 7. Dock 投影和交互

三平台共同规则：

```text
平台独立黑名单过滤
  -> 当前固定项存在则置顶
  -> 其余保持当前原生顺序
  -> handle/稳定身份去重
```

- 一屏五个头像，完整集合横向滚动；
- 长按 3 秒切换唯一固定；
- 下滑确认加入当前平台黑名单；
- 未固定当前会话显示选中圈；
- 未固定未读会话显示未读圈；
- 固定视觉优先，不被选中/未读覆盖；
- pending activation 期间目标不可重复提交；
- 当前 selection、未读和点击次数不参与排序。

QQ/微信用 stable pseudonym 保存固定/黑名单；抖音 legacy 路径使用现有 opaque handle Store 偏好。

## 8. 测试入口

聚焦入口：

```sh
sh tests/MFWeChatLiveDisplay234SourceTests.sh
sh tests/MFWeChatInventoryHotPath247SourceTests.sh
sh tests/run_wechat_live_display_item_builder.sh
sh tests/run_wechat_display_capability_registry.sh
sh tests/run_wechat_source_relative_route_policy.sh
sh tests/MFGlobalDockProductionSourceTests.sh
sh tests/MFPlatformQuickReplyProductionSourceTests.sh
```

`tests/run.sh` 已纳入 notification challenge 纯逻辑、跨 transport source contract 和“不允许精确 control revision”护栏。完整套件只在一次最终验证中运行；源码检查、编译和 transport boundary 仍不能替代目标设备上的通知下拉、页面 settle 与视觉未读验证。
