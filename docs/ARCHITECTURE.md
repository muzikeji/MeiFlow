# MeiFlow 当前运行架构

更新日期：2026-09-04
审计基线：当前工作树，`control` 为 `0.8.8-258`

本文只解释当前代码如何编译、注入和运行。它不是目标架构提案，也不把旧候选、历史计划或文档描述当作事实。当前未解决问题统一记录在 [DEVELOPMENT.md](DEVELOPMENT.md)，长期禁止路线见 [PITFALLS.md](PITFALLS.md)。

## 1. 如何判定架构事实

针对“当前代码是否接线、谁持有状态、调用是否可达”，证据顺序为：

1. `Makefile`、`control`、filter/profile plist 和 `%ctor`；
2. 当前生产调用链、状态机、通知注册和失败分支；
3. 当前聚焦测试与源码合同测试；
4. 同一候选的设备日志、录屏和对象身份，用于证明私有运行行为；
5. 注释、README、旧文档、旧包与历史提交。

第 1–2 项决定“当前源码意图和可达路径”，第 4 项决定私有 SpringBoard/UIKit/App ABI 在目标设备上是否真的成立。两者不能互相替代。

## 2. 构建、包与运行门

### 2.1 构建身份

| 字段 | 当前值 | 来源 |
| --- | --- | --- |
| Package | `com.xcode.meiflow` | `control` |
| Package Version | `0.8.8-258` | `control` |
| Product Version | `0.8.8` | `MFVersion.h` |
| Runtime Build | `808` | `MFVersion.h` |
| Report Schema | `68` | `MFVersion.h` |
| Architecture | `iphoneos-arm64e` | `control` / `Makefile` |
| Package Scheme | RootHide | `THEOS_PACKAGE_SCHEME = roothide` |
| Supported OS | exact `17.1.1` | package dependency + `MFRuntimeSupport` |

Package 序号、产品版本、运行报告 build 和报告 schema 是四个不同字段。增加候选包序号不得自动修改后面三个字段。

### 2.2 编译集合

主 dylib 由 `Makefile` 的五组文件构成：

```text
Tweak.xm
Runtime/
Barrage/
QuickReply/
SmallWindow/{Core,Geometry,Scene,Presentation,Interaction,Service}/
```

Preferences 是独立 `MeiFlowPrefs` bundle。当前主 Makefile 显式列出 125 个 `.m/.c` 编译单元；目录中存在但未列入 Makefile 的实现不是生产代码。

### 2.3 注入与二次运行门

`MeiFlow.plist` 的 filter 是：

```text
com.apple.springboard
com.apple.UIKit
com.tencent.mqq.notificationService
```

因此物理注入面包含 SpringBoard、UIKit App 和一个精确 QQ extension。`Tweak.xm:%ctor` 先调用 `MFMeiFlowCurrentOperatingSystemIsSupported()`，随后按进程分支，只启动该进程需要的对象。平台 QuickReply 再验证 exact bundle、process name 和非 extension 身份；QQ Notification Service 只安装 E0 只读 probe 后立即返回。

## 3. 进程矩阵

| 进程 | 启动组件 | 不启动的组件 |
| --- | --- | --- |
| SpringBoard | Barrage server、legacy QuickReply server、platform QuickReply server state、Dock coordinator、键盘 carrier、SmallWindow hooks/Launcher/Service | App 内会话枚举、App 内弹幕 renderer |
| 普通第三方 UIKit App | Foreground Barrage、Scene state publisher、Keyboard client 和三组 UIKit 键盘 hooks | SmallWindow Service、Dock server、平台私有会话 ABI |
| 微信 `com.tencent.xin` / `WeChat` | `MFWeChatQuickReplyProbe` 及其 Inventory、Unread、LiveDisplay、SourceRelativeRouter | QQ/抖音 runtime；当前不启动 legacy WeChat client |
| QQ `com.tencent.mqq` / `QQ` | `MFPlatformQuickReplyRuntime` 的 QQ 分支 | 微信、抖音 adapter |
| QQ Notification Service `com.tencent.mqq.notificationService` / `QQNotificationService` / `.appex` | `MFQQNotificationServiceIdentityProbe` | Barrage、Keyboard、SmallWindow、Dock、完整平台 runtime |
| 抖音 `com.ss.iphone.ugc.Aweme` / `Aweme` | `MFPlatformQuickReplyRuntime` 的抖音分支 | 微信、QQ adapter |
| Preferences | `MeiFlowPrefs`，读写偏好；连接 QQ/微信黑名单 live preview | SpringBoard Scene 路由、App 会话激活 |
| extension / Apple bundle 普通进程 | 因 extension、bundle 或平台身份门而跳过相应 client | 所有不匹配能力 |

## 4. 顶层依赖关系

```text
                         +----------------------+
                         |      Tweak.xm        |
                         | process bootstrap    |
                         +----+----+----+-------+
                              |    |    |
                 +------------+    |    +----------------+
                 |                 |                     |
          +------v------+   +------v------+      +-------v-------+
          |   Barrage   |   | QuickReply  |      |  SmallWindow  |
          +------+------+   +------+------+      +-------+-------+
                 |                 |                     |
          narrow facade      platform ports       Scene/Surface/UI
                 |                 |                     |
          +------v-----------------v------+       +------v-------+
          | Runtime/MFInterprocessBridge |       | Preferences  |
          | Scene + keyboard shared core |       | configuration|
          +------------------------------+       +--------------+
```

Barrage 与 SmallWindow 不互相持有业务状态。QuickReply 与 SmallWindow 的正式耦合点只有：

- `MFSmallWindowSessionContext` 把当前目标平台的 Shell presenter 交给对应 Dock coordinator；
- 通知下拉可以把已证明的 opaque handle 附加到 SmallWindow request，并在原生 Surface 稳定后请求平台激活；
- Shell presenter 只接收 opaque handle 和渲染 snapshot，不接触联系人对象或私有导航。

## 5. Runtime 与通用 IPC

`MFInterprocessBridgeCore` 是 Barrage、Scene 状态和键盘状态共用的低层实现；生产模块通过窄 facade 访问：

| facade | 方向 | 允许数据 |
| --- | --- | --- |
| `MFBarrageEventBridge` | SpringBoard → 前台 App | 有界、短生命周期通知事件和弹幕配置 |
| `MFSceneStateBridge` | App → SpringBoard | bundle、Scene identity、generation、activity、orientation、bounds |
| `MFKeyboardStateBridge` | 双向 | exact bundle/Scene/generation、键盘 frame、dismiss intent |

低层 port 为 `com.xcode.meiflow.ipc`。SpringBoard 的 Barrage 内存队列最多 40 条，事件生命周期 3 秒；Darwin notification 只唤醒 client，client 再通过 CFMessagePort 获取序列化事件。

Scene 与键盘状态都经过时间、大小、类型、generation 和 exact identity 校验。短期 heartbeat 可以更新新鲜度，但只有语义变化才应唤醒 UI。

## 6. Barrage

### 6.1 SpringBoard 生产者

`Tweak.xm` hook `BBServer -publishBulletin:destinations:`：

1. 先执行 `%orig`；
2. 把 bulletin 同时交给通知下拉 SmallWindow controller；
3. Barrage 只接受配置中的目标 section；
4. 排除 Notification Center-only destination 和 dylib 加载前旧 bulletin；
5. 建立 `MFNotificationEvent`，连同当时弹幕配置发布到 bridge。

### 6.2 App 消费者

`MFForegroundBarrageClient` 只在 `UIApplicationStateActive` 且存在 `ForegroundActive UIWindowScene` 时接收。`MFBarrageController` 使用宿主当前 window 添加透明、不可交互标签；App 失活立即清空并使迟到动画 completion 失效。

### 6.3 所有权边界

- Barrage 运输标题/正文，但只存在于有界内存事件；
- 不持久化通知内容，不把内容交给 QuickReply；
- 不创建第二个前台 App window；
- 不改变 Scene、root controller、window frame 或方向；
- `MFBarrageGeometry.c` 只负责 lane、起点和防追尾纯值计算。

## 7. SmallWindow

### 7.1 根 Router 与 bundle worker

`MFSmallWindowService.sharedService` 是 SpringBoard root router，初始化：

- 一个全局 `MFSmallWindowSessionRegistry(maximumFloatingSessionCount: 2)`；
- `workersByBundle`；
- latest-wins 打开队列和关闭队列；
- retained background task 表；
- Launcher、报告 Store 和系统生命周期观察。

每个 bundle worker 自己持有：

- `MFIOS17SceneSessionProvider`；
- `MFSmallWindowSessionContext`；
- `MFSmallWindowCoordinator`；
- `MFSmallWindowOpenTransaction`；
- `MFSmallWindowShellPresenter`；
- 当前 HostedSession、SurfaceLease、Bootstrap/underlay 状态。

Root 负责跨 bundle 排序和角色选择，worker 负责一个 bundle 的具体事务。异步 callback 必须用 exact worker/context/generation 重新验证，不能只凭 bundle 字符串提交状态。

### 7.2 用户入口

当前入口包括：

- 横屏 Panda/更多面板；
- 竖屏左右底角手势；
- 全屏 App 缩小手势；
- 通知下拉；
- 已存在 Lightweight/Mini/EdgeHidden 的恢复、交换和聚焦。

入口只生成 intent/request，不直接操作 Scene。Root transition 进行中时使用 latest-wins 队列；通知请求不得覆盖已经排队的用户手势请求。

### 7.3 Registry 角色

稳定 floating 角色：

```text
Interactive: 0..1，生产形态为 Lightweight
Mounted:     0..1，生产形态为 Mini 或 EdgeHidden
```

选择已有 Mounted 时，会先让当前 Interactive 进入 Mounted，再把目标恢复为 Interactive，并以一次同步 Registry exchange 提交。两个角色已占用时，新 App 只替换 Interactive，不驱逐 Mounted。

`WorkspaceFull` 是 retained task/恢复状态，不是第三个 floating UI 槽位。`None` 只允许作为事务中的临时状态或明确由 WorkspaceFull 持有，不能稳定泄漏。

### 7.4 OpenRoute 选择

`MFSmallWindowResolveOpenRoute()` 的实际优先级：

1. request 或 owner resolution 不可信 → `Rejected`；
2. exact background cross-aspect eligible → warm Bootstrap；
3. authoritative zero-Scene cross-aspect eligible → cold Bootstrap；
4. 明确需要 cross-aspect Bootstrap 但条件不完整 → `Rejected`；
5. 需要保持交互 underlay → `DirectSystemScene`；
6. 目标是当前 Workspace owner 且 exact handoff 能力成立 → `ExactOwnerHandoff`；
7. 其余权威状态 → `DirectSystemScene`。

`DirectSystemScene` 是真实 system-owned Scene acquisition，不等于截图或 synthetic Surface。跨方向必须在 warm/cold Bootstrap 中获得目标原生方向，不允许失败后回落 Direct 黑 Shell。

### 7.5 Warm / cold Bootstrap

共同目标是：由正常 Workspace 激活让系统产生目标原生方向 Presenter，再把 exact source Presenter 交给 floating owner，随后恢复点击前的 Home 或 exact App underlay。

Warm 路线已有 exact 后台 Scene；cold 路线先建立 bundle reservation，等系统创建第一个权威 exact Scene 后冻结身份。两者都要求：

- reservation/consumer 早于 Workspace 请求；
- target Scene、handle、process 和 presenter 身份一致；
- underlay 恢复为预期 Home/App；
- source release 和 underlay 稳定证据会合；
- Shell 仍保持隐藏；
- native client layer ready 后才 Atomic Reveal。

第三 App 抢占、Home 替换预期 App、身份漂移、owner 无法证明或 source release 失败都必须 fail-closed，不能恢复旧 Direct、整屏 cover 或启动卡假成功。

### 7.6 Scene acquisition、HostedSession 与 Surface

职责分离：

| 组件 | 职责 |
| --- | --- |
| `MFIOS17SceneSessionProvider` | Direct 路线中取得/复用真实 system-owned Scene 并构造 HostedSession |
| `MFSceneSurfaceHandoffSessionProvider` | 消费已发布的 exact handoff source |
| `MFSceneOwnerHandoffController` | make-before-break owner/Presenter 交接 |
| `MFSceneSurfaceHandoffRegistry` | source/waiter/reservation 会合和代际隔离 |
| `MFSceneTaskLifecycleBridge` | task、snapshot、front-display、Scene destroy 和 switcher 生命周期 |
| `MFSmallWindowCoordinator` | Session Provider 与 Presenter 之间的状态机 |
| `MFSmallWindowShellPresenter` | 把已获得的 host 以 Shell 角色显示，不负责创建 Scene |

“App 进程存在”“Scene foreground”“host view 已挂载”“client remote layer 已出现”“系统仍把该 Presenter 作为权威 owner”是不同事实，不能用其中一个替代其他条件。

### 7.7 Presentation、输入与方向

Shell presentation mode：

```text
Detached
Staged
Lightweight
Mini
EdgeHidden
Transition
FrozenHandoff
```

App 使用自己的原生 Scene bounds；Shell 根据 physical display basis 做严格 aspect-fit。Lightweight、Mini、EdgeHidden、启动占位和手势命中必须消费同一份角色几何，不得各自维护独立旋转或尺寸猜测。

`MFPassThroughWindow` 只让 Shell、白条、resize、Mini、Dock 等明确区域命中；小窗外返回 `nil`。启动占位只覆盖最终卡片区域、不可交互，真实 Surface 失败时立即移除。

### 7.8 键盘

App 侧 `MFKeyboardClientRuntime`：

- 观察键盘通知、Scene reference bounds 和 remote keyboard intersection；
- 只为 exact active bundle/Scene/generation 发布 frame；
- 接收 SpringBoard dismissal intent。

SpringBoard 侧 `MFKeyboardCarrierController`：

- 设置默认关闭；
- 只在 exact 小窗 Scene 和 generation 一致时承载系统 keyboard host；
- 使用独立 viewport 和手势，不继承整张 App 卡片的 transform；
- AppSwitcher、锁屏、目标变化或合同失败时撤销输入。

### 7.9 关闭与保留

视觉关闭必须同步撤销 Mini owner、Dock、键盘、Shell 输入和可见 host。Scene 后台、expected underlay restoration、retained task 和报告可以随后异步完成；失败不能把黑 Shell 恢复到屏幕，也不能以固定延时隐藏代替系统生命周期提交。

## 8. QuickReply / Dock

### 8.1 SpringBoard 侧

`MFQuickSessionDockCoordinator` 按 bundle 建立三个独立实例。每个实例只持有 property-list-safe snapshot、opaque handle、当前 selection、pending request 和对应偏好，不持有 App 原生对象。

Coordinator 从 transport snapshot 验证：

- process generation；
- revision / rebindComplete；
- channel；
- item 数量和完整解码；
- avatar 字节与 `UIImage` 可解码性；
- Boolean 类型；
- handle、pseudonym、ordinal 唯一性；
- live-v2 pseudonym key ID。

不完整 snapshot 会清空并禁用 Dock，不允许持久 Store 伪装当前 App 已经 ready。

Shell presenter 通过 `MFQuickSessionDockHosting` 接收最终投影，回调只携带 opaque handle。显示五个槽位并横向滚动；长按 3 秒切换固定；下滑确认加入黑名单。

### 8.2 Transport 实际分工

| 实现 | 当前用途 | 状态 |
| --- | --- | --- |
| `MFQuickReplyTransport` | 旧微信 Store/rebind/activation 协议；启动时还负责引出 platform server state | legacy；当前 Dock、通知下拉和通知 activation 均不消费其微信状态 |
| `MFPlatformQuickReplyTransport` | 微信、QQ、抖音三个隔离 endpoint；generation/nonce、snapshot、notification lookup、unread、activation、ACK | 当前公共生产 transport |
| `MFQuickReplySpringBoardStore` | 抖音 legacy records | 抖音有效；QQ/微信 live-v2 通知不读写该 Store |
| `MFQuickReplyLiveDisplayState` | QQ/微信 Store-free live-v2 映射与 snapshot | 当前 |

三个 endpoint 使用独立 port、client/server nonce、pending command 和 server state。notification lookup 与 activation 共用每个平台的单一 pending command，因此不能绕过当前 generation 或与另一个平台串线。

### 8.3 live-v2 数据合同

App 提交的每项严格为：

```text
clientRecordID: process-generation UUID
stableSessionPseudonym: 32-byte keyed pseudonym
ordinal: uint32 native order
avatarData: bounded bytes
nickname: bounded current-generation display text
selected: CFBoolean
hasUnread: CFBoolean
activationAvailable: CFBoolean
```

SpringBoard 为 `clientRecordID` 分配当前 generation opaque handle，返回 recordID→handle mapping；handle 不跨 generation 持久。live-v2 当前 snapshot、头像和昵称只驻内存。

长期偏好只保存：

- 当前 pseudonym key ID；
- 最多一个 pinned pseudonym；
- 有界 blacklist pseudonym 集合。

key ID 改变时，旧固定和黑名单会清除，避免把上一账号或重建 key 下的 pseudonym 错绑到新数据。

### 8.4 微信

启动链：

```text
MFWeChatQuickReplyProbe.start
  -> MFWeChatLiveDisplayProducer.start
       -> 加载/创建 WeChat container pseudonym key
       -> start platform client (wechat.v2)
  -> hook UIViewController viewDidAppear:
  -> MFWeChatSessionInventoryProbe.start
  -> MFWeChatUnreadEventProbe.start
```

Inventory 使用 `MMServiceCenter/MMContext/MMServiceWrapper/MMNewSessionMgr` 取得完整 reported set；`4096` 只是损坏 count 的安全上限。当前主列表结构过滤为 exact `MMSessionInfo`、`!isHidden`、`!isInChatBox`；`isChatSession` 只影响诊断计数，不应决定显示资格。

`MFWeChatDisplayCapabilityRegistry` 对每项 class/selector/direct owner/type/argument/image/dispatch 独立准入；历史 offset 只进入 diagnostic snapshot，不参与新 registry admission。Producer 从 exact `CContact` 获取头像和昵称，在 App 内把 internal username 转为 pseudonym 和 process-local record ID；原始 username 不离开微信进程。

激活链：

```text
Dock opaque handle
  -> platform transport command
  -> Producer contactsByHandle + routeManagerProxy
  -> SourceRelativeRouter preflight
  -> current visible controller / navigation / window / scene
  -> PushOtherBaseMsgControllerByContact:navigationController:animated:
  -> BaseMsgContentViewController viewDidAppear
  -> contact + nav + window + scene + stack + target top settle
  -> ACK
```

第一次 A→B 会保存 source stack 和 return transaction。B→C 在同一 generation/navigation/window/scene 且原 prefix 未变时，等待 transition completion 和下一主队列 turn，移除旧 B，得到 A→C；C 原生 Back 返回 A 后消费 transaction。任何条件不成立都负 ACK 或回滚，不 reset root、不选择会话列表行、不构造聊天 controller。

微信通知 resolver 只使用最近一次被 SpringBoard 接受的当前 generation `internalUsername -> clientRecordID` 内存映射。完整 inventory publication 使用单槽 latest-wins；IPC in-flight 时只保留最新 candidates/capabilities/manager，拥有相应 revision 的 completion 才能清除 in-flight 并继续 drain。257 设备受控交错中，revision 10 的 IPC 被暂停 4 秒，第二次 inventory/rebind 在其 completion 前到达；恢复后 revision 10 的重试被识别为 idempotent，pending 随即以 revision 11 发布并由 SpringBoard `changed=1` 接受，App completion 为 `current=1`。这证明最新输入未丢失、旧 completion 未清错后续 flight。

当前设备微信为 `8.0.76 (8.0.76.36)`。E1a 前的冷启动样本中 SpringBoard 生成 5 个通用 token，App 发布 263 条完整 inventory 且 `routeReady=1`，但 revision 1/2 都对全部 `internalUsername` 返回 `not-found`，4 秒后 request timeout，SourceRelativeRouter 未进入 preflight。该基线证明当时的缺口在 notification producer identity，不在 inventory 或路由。

当前 `WeChatNotificationServiceExtension` 二进制 UUID 为 `D4CDCC27-E8EC-3EFB-B611-50839FBBA061`，SHA-256 为 `2dd2d2d57268a3ca22ea6386b15c922e9bddd7aac31c6226b5ab023ab4db4e23`。exact 路径是 `NotificationService -didReceiveNotificationRequest:withContentHandler:` (`v32@0:8@16@?24`) 调用 `ChatMessageIntentHandler +handleNotificationContent:userInfo:contentHandler:` (`v40@0:8@16@24@?32`)；inner handler 从 `userInfo[@"u"]` 取值并传入 `saveDirForUsername:`。其 communication intent 不把该 username 放入 `conversationIdentifier/contactIdentifier`，与通用 token `not-found` 一致。255 E0 好友样本已证明 exact extension、outer/inner ABI 和只读 hook 均准入。inner userInfo 是 17 项字典，`u/url/id/t/nst` 五键均为非空无控制字符字符串，`u` 长度 19；原 content、userInfo 和 handler 原样转发一次，`notificationMutated=0/sharedStateWritten=0`。SpringBoard 仍只产生原外壳 4 个 token。E0 只证明 `u` 的运行形状，不能以长度代替身份关系。

256 E1a 已将上述身份链接为不可激活的 dry-run：主微信作为唯一 writer 镜像现有 key/key ID 到双方 entitlement 均允许的 `group.com.tencent.xin`，extension 只读；`u` 通过独立 `wxnp1` HMAC 域转成 32-byte pseudonym。inner final handler 只修改 content 副本，增加精确 version/key ID/pseudonym 三字段 envelope；SpringBoard 若观察到 namespace 就禁止 generic fallback，只允许唯一合法 envelope 生成 challenge。主微信为每个 current `internalUsername` 生成同域候选，但 `MFWeChatNotificationIdentityDryRunPolicy` 在唯一命中时仍返回 nil record ID/`not-ready`，`activationAllowed=0`。

好友与群聊两条真正冷启动设备样本均已完成 E1a：extension 都附加一个合法 envelope，SpringBoard 均以 `envelopeCount=1/validEnvelopeCount=1/genericFallback=0` 生成单个 challenge；冷启动主微信各发布 263 条 current records 后均得到 `resolverMatched=1/dryRunMatched=1`。好友样本 `u` 长度 19，群样本 `u` 长度 20，二者都按 dry-run 返回 `reason=not-ready/activationAllowed=0`，没有进入 SourceRelativeRouter。由此只证明 notification identity 对当前好友、群会话均可唯一映射；生产激活与 route settle 仍未实现。

257 E1b 已删除 production compile/test 入口中的 `MFWeChatNotificationIdentityDryRunPolicy`，改由 `MFWeChatNotificationIdentityActivationPolicy` 对 resolver 结果做最终一致性判定。只有合法 current UUID 与 `reason=matched` 同时成立才原样返回 record ID 并允许激活；任何 record/reason 不一致、非法 UUID 或受支持的负 reason 都返回 nil record ID。SpringBoard 再把 record ID 映射为本 generation 当前 opaque handle；目标若已 selected 则直接正完成，否则转换为普通 activation command，继续由 SourceRelativeRouter 和 exact settle 决定最终 ACK。

notification lookup 正命中时，server reply 已携带 `nextCommand=activation`。257 client 在清除 lookup active request 后直接 fetch 该命令；串行 client queue 与 active request ID 抑制 Darwin/direct-fetch 竞态造成的重复激活。Darwin notification 只作辅助唤醒。该实现已通过聚焦测试、arm64e 编译与包体检查。好友与群聊冷启动设备样本中，extension 均生成唯一合法 envelope，主微信 hello 后均先发布 revision 0/rebind incomplete，再发布 263 条 revision 1 current records；resolver 均输出 `activationAllowed=1`，client 均输出 `activationCommandReady=1`。好友 `u` 长度 19，群聊长度 20；两条 SourceRelativeRouter preflight、唯一 native push 和全部 settle 条件均通过，最终正 ACK，视觉分别进入对应好友与群聊。微信通知精确会话链路已在 257 闭环。

### 8.5 QQ

`MFPlatformQuickReplyRuntime` 的 QQ 分支拥有：

- `QQRecentController.msgListViewPart` topology；
- native contacts/index map；
- peer UID/UIN/chat type 绑定；
- nickname、local/native avatar；
- current selected surface 和 unread；
- C2C/group activation；
- live-v2 client registry、publication revision 和 `publishPending`；
- App container 独立 pseudonym key。

QQ display registry 已使用 runtime owner/type/image/dispatch 解析，offset 为诊断字段；但 Runtime 里仍有部分历史 getter/route 通过 `MFObservedMethodContract` 检查 fixed offset。因此当前 QQ 是“部分 capability-registry 化”的混合状态，不能写成所有私有 ABI 均与 App build 无关。

QQ 头像加载限制并发数、任务队列、当前 inventory revision 和 object binding；自然 cell bind/load 与 offscreen production loader 最终都必须回到同一当前代 session。重复事件通过 bounded coalescer 合并，并在 in-flight publication 完成后执行 pending replacement。

QQ 当前 inventory 为每个已发布 session 保留 App 内 `(peerUid, peerUin)` notification candidates。notification lookup 只在当前 inventory revision 和当前 handle mapping 上做一次性 token 唯一匹配，返回 process-local `clientRecordID`；SpringBoard 再通过 `MFQuickReplyLiveDisplayState` 映射当前 handle。原始 QQ identity 不进入 SpringBoard snapshot 或日志。

当前设备边界：QQ 9.3.50.604 的 SpringBoard bulletin/banner 对象图只暴露 19 位 notification thread 等系统标识，不暴露与 current inventory 对应的 peer identity。多轮 current-generation lookup 均正确 `not-found`。

`MFQQNotificationServiceIdentityProbe` 已把 exact extension 加入注入面，观察解密前后 userInfo 的有界、值无关形状；生产成功时复制最终 content，并只向副本加入 identity envelope，失败时原样转发 QQ content。`MFQQNotificationServiceProtobufProbe` 对 `acme` 做有界分段、Base64/protobuf wire shape 和三段生产准入，不记录原值。普通好友样本的 input/output 分别为 3/6 个顶层键、3 个容器、无截断，固定身份/类型键均不存在。二进制和设备共同给出的分支为：

```text
NotificationService didReceive...
  -> mutable content
  -> QQSecurePushService decryptAPNsContent:
  -> content.userInfo[@"acme"]
  ├─ 两段且 suffix=57392：Base64 protobuf MsgBody | route
  ├─ 至少四段的 AV：fromUin | pushTimestamp | type | ...
  └─ 当前普通好友/群样本：三段纯数字
  -> 输出 content（原 handler 一次）
```

5 个同一好友三段样本中，第 0、2 段保持相等，第 1 段每条变化且均接近事件时间；群样本第 0、2 段变化，第 1 段仍接近事件时间。该结果与 AV parser 对第 0/1 段的 `fromUin/pushTimestamp` 命名一致，但 AV 的第 2 段 `%10` 群判据会把本轮好友和群都判成群，不能跨格式复用。extension 内置 `QQChatListDocument` 在 QQ 前台刷新后仍为空，不能充当 current inventory。

E1a 已把第 0 段提升为 notification pseudonym producer 输入：主 QQ 读取现有 stable key 并作为唯一 writer 原子镜像到 QQ app group；extension 只读 key，在复制的最终 notification content 中追加精确 version/key ID/32-byte pseudonym envelope。SpringBoard 不持有共享 key，只把 `keyID + pseudonym` 转成现有一次性 challenge candidate；QQ 通知不再回退通用 object-graph 字符串 token。

主 QQ 为当前全部 C2C 和 group sessions 计算同域 pseudonym，先在全类型集合中唯一匹配，再检查 `chatType`。`0.8.8-254` 设备已证明冷启动 C2C 会在空、21 条和 62 条 revision 间保留同一 request，两次由 `notificationLookupReady=1` 直接 fetch，最终走 `commonutil-c2c` 并以 `chatType=1 + peerUIN` settle。群通知的 background unread 与下拉 lookup 都唯一命中 `matchedGroup=1/activationAllowed=1`，走 `groupremote-group` 并以 `chatType=2 + peerUIN` settle。两者最终均为 `acknowledged=1/success=1/exactConversationRouted=1`。如果 QQ 已经自行选中精确目标，transport 仍只正 ACK、不重复 push。旧未编译 route 和已编译被动 probe 在本次成功样本中均无 invocation。

### 8.6 抖音

抖音使用 `MFPlatformQuickReplyRuntime` 的独立 adapter 切片：

- 从 App 全局/完整会话 owner 获取库存；
- 读取 App 模型身份、昵称、头像和 unread；
- 使用 platform legacy Store snapshot；
- ChatList 只负责库存、头像、顺序和手工选择观察；
- Dock command 统一走 `AWEIMTransferUtility` high-level global transfer；
- source 规范化为当前 navigation top；
- 单飞、target settle、连续目标压平和返回 transaction 共同决定 ACK。

抖音能力准入通过 `MFDouyinRuntimeCapability` 检查当前 owner/type/argument/image/direct dispatch，历史 offset 只记录诊断，不参与 admission。该合同只属于抖音，不能复制给微信或 QQ。

257 两次设备样本把“头像慢”定位为首次 inventory publication 门，而不是图片获取。一次 existing-background Surface 打开从请求到首个 164 项 snapshot 为 15.93 秒；一次真正冷启动为 11.83 秒。两次 `chatDataManager` 首次出现分别约占 5.48/5.11 秒，之后完整 8 页加载又占 6.78/5.26 秒。最终首包均为 164 项、`avatarCacheReal=158/activeAvatarLoads=0/queuedAvatarLoads=0`，且此前没有 `avatar-updated` 等待；因此 SpringBoard 已有的真实头像缓存随首包立即可用。当前代码的 `publicationAtomic=1/partialPublished=0` 把 Dock 首屏不必要地绑定到全部 164 个会话加载完成。

258 改为同一当前进程内的两阶段 publication。first-page base array 已非空时，在第一次额外 page load 前用现有 exact model/identity/transfer 校验生成 current-prefix；初始 base array 为空时，在第一个 page completion 后尝试。prefix 只增加或更新当前 native sessions，不删除尚未加载的后页；其 current record/handle 可正常激活，SpringBoard 仍只从既有 Store 补相同 identity 的已验证头像 bytes。后台完整分页继续运行，最终只有 global/refactor count 对齐且 base/refactor 均 exhausted 的 final-full 才清理 stale sessions。prefix/final 重叠复用 `publishInFlight/publishPending`。该实现不构造 manager、不调用 setup/create、不导航消息页、不恢复旧进程可点击 snapshot。

258 真冷启动设备样本中，小窗请求后 1.51 秒启动 Aweme、约 5.70 秒 manager 首次出现并调用现有 `loadSessions`，6.87 秒 first page ready；6.94 秒 SpringBoard 已接受 19 项 current-prefix，其中 18 项立即使用同 identity 的已验证真实头像缓存并显示。后台 8 页继续执行，12.27 秒 final-full 收敛为当次动态的 165 个有效会话，global/refactor 均为 165，base 170 中排除 5 项，`finalExhausted=1/loadSucceeded=1/finalPrunedMissingSessions=0`。相较 257 真冷启动首包 11.83 秒，真实 Dock 提前 4.89 秒，约 41%。用户体感约 8 秒并确认随后点击进入正确会话；点击发生于 final-full 后，prefix 的可点击性本轮只有当前 model/handle 源码与 publication mapping 证据，不写成设备点击闭环。

### 8.7 投影与偏好

QQ/微信 live-v2 使用 stable pseudonym 偏好；抖音 legacy 路径使用 opaque handle 偏好。两种投影都执行：

```text
过滤平台黑名单
  -> 找到一个当前仍存在的 pinned item
  -> pinned 置顶
  -> 其余保持 native ordinal / transport order
  -> 全局去重
```

activation count、点击次数、未读和 selected 不参与排序。固定头像始终显示固定视觉，未读/选中不能覆盖固定视觉。

## 9. 通知下拉与精确会话

SpringBoard 的 `MFNotificationSmallWindowController` 在系统 banner transition 中：

1. 只在明确 unlocked、SmallWindow 开启、通知下拉开启时考虑接管；
2. 解析 exact section/bundle，不执行系统 notification action；
3. QQ/微信都只从各自唯一合法 namespaced envelope 生成一个平台域隔离 HMAC token；发现对应 namespace 后禁止 generic fallback。两者均注册随机 key、12 秒 TTL、内存单次 challenge；
4. 先请求所属 App 的真实 Lightweight，不要求通知到达时已经存在 handle；
5. Surface 稳定后等待 `processGeneration`、`revision > 0` 和 `rebindComplete`；
6. 当前 App 用 process-local identity 做唯一 token 匹配；若当前 revision 只是冷启动的空/部分 inventory 并返回 `not-found`，transport 保留同一 request，仅在同 generation 的更高 revision 后重试；
7. SpringBoard 把 record ID 二次绑定到同 generation 当前 handle，再进入普通 platform activation；
8. 原生目标 settle 后才正 ACK 并收敛 live unread；零/多匹配、过期、generation replacement、未知 handle 或 route 不完整全部失败关闭。

challenge 最多保留 8 个，challenge key/token/identity 均不持久化，日志只记录计数和状态。一次 challenge 进入 lookup 后仍是同一 request ID 和原 TTL；`not-found` 不对同 revision 忙轮询，仅由更高 revision 恢复。恢复时 server 在 live-publication reply 中返回严格 Boolean `notificationLookupReady`，App 的串行 transport queue 在 publication 返回后直接 fetch；唯一正匹配转入 activation 时，server reply 返回 exact `nextCommand=activation`，App 清除 lookup active request 后同样直接 fetch。Darwin 始终只作辅助唤醒，不承担唯一消息投递。`matched`、`ambiguous`、无效数据、过期和 generation replacement 仍是终态。QQ/微信 background unread 也走同一 lookup；用户通知下拉可抢占仍在等 revision 的 background unread，没有当前 live generation 时不回退 legacy Store。QQ 唯一 C2C/group 和微信唯一 current record 都可进入各自当前 handle activation；零/多匹配和未知 record 保持负 ACK。抖音保持现有 legacy identity/handle 路线，但同样在 Surface 稳定后检查当前 platform snapshot，再调用其独立 high-level route。

## 10. Preferences

`MeiFlowPrefs` 编译：

- `MFRootListController`；
- `MFConversationBlacklistPlatformsController`；
- `MFQQBlacklistLivePreviewClient`；
- QQ live preview、pseudonym preferences、legacy Dock preferences 和 SpringBoard Store 的必要实现。

QQ/微信的设置页先读取当前 pseudonym key 和 blacklist，再通过各自允许 Preferences 的 libSandy profile 请求当前 live snapshot/preview。设置页只显示当前可证明的头像和昵称；它不把两者复制到长期偏好。

`prefs/MFQuickReplyBlacklistController.m` 当前未进入 Preferences Makefile，属于旧单页实现。

## 11. 并发与状态所有权

| 状态 | 唯一 owner |
| --- | --- |
| Barrage event queue / sequence | SpringBoard `MFInterprocessBridgeCore` |
| 前台 Scene sample | SpringBoard bridge 的最新 accepted sample；App 只生产 |
| Keyboard externalization generation | SpringBoard carrier/bridge；App 只确认 exact generation |
| SmallWindow selection/role invariant | SpringBoard `MFSmallWindowSessionRegistry` |
| 单 bundle open transaction | 对应 SmallWindow worker/context |
| Scene source/waiter/reservation | `MFSceneSurfaceHandoffRegistry` |
| QQ/微信 live snapshot 和 handle mapping | SpringBoard 对应 `MFQuickReplyLiveDisplayState` |
| App 原生会话对象 | 对应 App 当前 process generation，绝不跨进程 |
| Dock pending request | 对应 bundle 的 SpringBoard Dock coordinator / transport state |
| QQ/微信 fixed/blacklist | SpringBoard preference domain 中对应平台 namespace 的 pseudonym |
| 抖音 legacy records/fixed/blacklist | SpringBoard Store / legacy Dock preferences |

跨异步边界必须捕获并复核 generation、revision、request ID、exact object/worker 和目标身份。仅用 Boolean `started`、bundle 或“最近一次对象”不足以提交结果。

## 12. 当前重复与技术债

当前源码已经确认：

- QQ/微信生产通知链已统一到 platform live-v2；旧 WeChat adapter/connector 仍作为未编译历史源码并存，但不是生产 fallback；
- QuickReply 有 16 个未编译旧实现，Preferences 有 1 个未编译旧 controller；
- 五个历史 SmallWindow workspace observer 仍列入 Makefile，但没有生产调用者；
- `MFPlatformQuickReplyRuntime.m`、`MFIOS17SceneSessionProvider.m`、`MFSceneOwnerHandoffController.m`、`MFSmallWindowShellPresenter.m` 都是数千行热点；
- `MFSmallWindowService.m` 仍通过 17 个 `.inc` 组合业务实现；
- 微信 Producer/Router 和 Platform Runtime 各自复制可见 window/controller 遍历；
- warm/cold Bootstrap、多个全局手势 recognizer 和 account metadata probe 存在较大复制块。

这些条目不自动授权重构。先修复可复现业务错误，再用聚焦测试保护公共 helper 或删除不可达代码，禁止一次混改所有热点。

## 13. 验证边界

### 当前源码可证明

- 生产编译集合、注入 filter 和 profile；
- `%ctor` 进程分支；
- transport/schema/size/generation/nonce/TTL 校验代码；
- QQ/微信一次性 notification challenge、当前 recordID→handle 映射和 live unread overlay；
- SmallWindow route policy、Registry invariant 和纯值几何；
- 三平台当前调用链及 QQ/微信 notification/live-v2 单一状态面；
- 已编译、未编译和无调用者文件；
- 源码/架构测试已不再绑定精确 package revision。

### 当前聚焦离线检查可证明

- WeChat live-display source contract；
- WeChat inventory hot-path source contract；
- WeChat source-relative route policy 纯值逻辑；
- notification token 唯一/零/多匹配和平台域隔离；
- transport lookup→current handle→activation→ACK；
- notification/keyboard source guard；
- RootHide `arm64e` debug 编译、签名和打包（当前为 `0.8.8-258-1+debug`）。

完整 `tests/run.sh` 本轮只启动一次，并在既有 composition-root 护栏停止：`MFPlatformQuickReplyRuntime.m` 当前仍超过测试要求的 3000 行。本轮 resolver 已放入 QQ Inventory slice；剩余 root 切分未混入通知修复，也没有修改测试阈值。

### 仍需目标设备证明

- SpringBoard/FrontBoard Scene owner、Presenter、remote layer 和 task 生命周期；
- 四方向、Lightweight/Mini/EdgeHidden、触摸、键盘和关闭；
- 未被本轮静态/运行样本覆盖的私有 ABI 和真实调用副作用；
- 微信嵌套路由与原生 Back 的完整视觉/状态表现；
- QQ/微信后台未读的视觉表现；
- 性能、内存和能耗。

不得用静态检查、单测、编译、包展开或旧版本验收替代以上设备边界。
