# Versionless Avatar Dock and Launcher Visual Isolation Design

状态：用户已批准方向，按 2026-08-29 修正意见更新；等待书面规格复核后实施

日期：2026-08-29

当前源码版本：`0.8.8-187`

## 1. 摘要

本规格处理两个彼此独立、但在同一轮实机复现中暴露的问题：

1. 三平台头像 Dock 均不显示。实机已确认设备上的微信、QQ、抖音版本均不同于当前源码的精确
   版本常量，三个 App 进程因此没有启动生产会话适配器。三个小窗 Shell 均完成稳定提交，故
   根因不在 Dock View 或 SmallWindow Presenter，而在平台客户端被版本字符串整体拒绝。
2. SpringBoard Home 保持竖屏内容时，物理横拿设备出现插件引入的转换动画。实机时间线证明
   异常发生时没有任何小窗、启动占位或键盘承载窗口；唯一常驻的插件窗口是 Launcher 的
   `MFPassThroughWindow`。该窗口在没有可见 Launcher 内容时仍附着并可见，同时 Launcher
   监听 `UIDeviceOrientationDidChangeNotification`。

本规格采用两条修正规则：

- **平台版本不进入生产准入或能力分支。** 平台由 bundle/process identity 确认；库存、头像、
  未读和激活分别由运行时能力合同准入。当前设备版本只作为本轮开发和外部设备报告的证据，
  未来 App 更新不会仅因版本字符串变化而关闭整个 Dock。
- **MeiFlow 不参与系统原生方向决策。** 不新增 `shouldAutorotate`、方向 mask、geometry request
  或私有方向 setter。删除 Launcher 的物理方向通知，并在没有真实可见 Launcher 内容时隐藏其
  视觉 UIWindow，使系统在“无 Launcher UI”状态下回到无插件窗口拓扑。

## 2. 2026-08-29 实机证据基线

### 2.1 设备版本

通过设备 App bundle 的 `Info.plist` 只读核对：

| 平台 | bundle | 设备版本 | 当前源码固定版本 |
|---|---|---|---|
| 微信 | `com.tencent.xin` | `8.0.76 / 8.0.76.36` | `8.0.75 / 8.0.75.33` |
| QQ | `com.tencent.mqq` | `9.3.50 / 9.3.50.604` | `9.3.35 / 9.3.35.609` |
| 抖音 | `com.ss.iphone.ugc.Aweme` | `40.2.0 / 402028` | `39.9.0 / 399017` |

### 2.2 Dock 运行证据

同一轮日志中：

- 微信、QQ、抖音小窗均到达 `floating-stable-contract ... committed=1`；
- QQ SpringBoard 快照为 `revision=0 / incoming=0 / raw=0 / projected=0`；
- 抖音 SpringBoard 快照为 `revision=0 / incoming=0 / raw=0 / projected=0`；
- 微信只运行了 capability-only 扫描，并明确记录导航 probe 的 `host-version-mismatch`；
- QQ、抖音均没有 `platform-quick-reply-adapter event=started`。

原始日志：

```text
/private/tmp/meiflow-dock-rotation-live.Zmgj13/idevicesyslog-full.txt
bytes=200123076
lines=1211156
sha256=17c7e2bb6be639268fb4ae768278f8599c8b3823d50d9f3917b8aa2d89d01304
```

### 2.3 Launcher 方向证据

决定性时间线：

```text
08:37:14.658426 physical device -> landscapeLeft
08:37:14.663384 SpringBoard UIKit device orientation -> 3
08:37:16.426524 physical device -> portrait
08:37:20.854405 first small-window launcher interaction
08:37:23.850068 first SmallWindow shell attached
```

异常发生时没有 SmallWindow Shell、Startup Placeholder 或 Keyboard Carrier。系统同时记录了一个
无 SpringBoard role、约 `windowLevel=24` 的窗口参与几何更新；Launcher 空闲级别的源码结果为
`25.01 - 1.0 = 24.01`。Launcher 是该时间段唯一符合身份、生命周期和级别的插件窗口。

## 3. 目标

### 3.1 Launcher

1. Home 无可见 Launcher UI 时，MeiFlow 不保留可见 Launcher UIWindow。
2. 物理设备方向通知不再触发 Launcher 刷新、偏好重载或窗口几何处理。
3. 原生 SpringBoard/App 方向链不被覆盖、不被请求、不被拦截。
4. 系统全局底角手势和全屏上滑转 Mini 保持注册并可用。
5. 扇形菜单、更多面板、横屏熊猫和横屏侧栏需要显示时，复用现有 Launcher 窗口与 UI。
6. UI 完成隐藏动画后，若没有其他 Launcher 视觉所有者，窗口重新隐藏。

### 3.2 Avatar Dock

1. 删除微信、QQ、抖音生产路径中的版本字符串准入。
2. bundle/process identity 仍必须精确，禁止在其他 App 或 extension 中启动。
3. Transport 可以在任意版本的三个目标 App 中启动；生产 handshake 和能力状态不读取或传递
   version/build。
4. Inventory、Avatar、Unread、Activation 四种能力独立准入、独立降级。
5. 一个能力失败不能清空其他已经成立的能力。
6. 私有方法只有在运行时 ABI、receiver、输入对象和后置状态合同成立时才可调用。
7. 固定实现 offset 不得继续作为跨版本生产开关；offset 仅可作为诊断指纹。
8. QQ、微信若存在唯一 App 原生高层会话路由，采用与抖音一致的“高层路由 + settled + ACK”
   业务合同；不再把可见会话列表当作必经业务步骤。
9. 没有验证高层路由的平台只禁用 Activation，不用伪造成功，也不以截图遮盖中间列表。

## 4. 非目标

本规格不做：

- 承诺任意未来版本一定自动兼容；版本字符串不阻断，不等于未知 ABI 可以无条件调用；
- 扫描或调用名称相似但类型/owner/receiver 不确定的任意私有方法；
- 读取任意内存、猜测新 ivar offset 或把旧 offset 用在新 App；
- 把微信、QQ、抖音原生对象跨进程发送到 SpringBoard；
- 合并三个平台的私有 identity；
- 用程序化 row selection、截图或全屏遮罩伪装原生直达；
- 修改系统或目标 App 的 `supportedInterfaceOrientations`；
- 调用方向 setter、geometry request 或 client pixel rotation；
- 修改“全屏 App 底部上滑转 Mini”业务；
- 增加“从 Launcher 直接以 Mini 打开任意 App”的业务；
- 把小窗运行时从方案 A 立即切换到方案 B。

## 5. Launcher：视觉窗口隔离

### 5.1 删除的错误链

从 Launcher 删除：

```text
UIDeviceOrientationDidChangeNotification
    -> sceneGeometryDidChange:
    -> refreshOrientationForReason:@"device-or-scene-geometry-changed"
    -> layout/reload/window-level work
```

不为这条链增加替代的物理方向回调。

### 5.2 保留的只读方向来源

Launcher 只在已有业务事件中读取已经提交的系统状态：

- `front-display-did-change`；
- `MFSceneStateDidChangeNotification` 的前台 App Scene bridge；
- 全局底角手势 touch-down 时的即时只读核对；
- 当前 main display interface orientation 和 coordinate space。

这些读取只决定“应该显示竖屏入口还是横屏 Launcher UI”，不得向系统写入方向。

### 5.3 视觉窗口所有权

全局手势已经通过 `MFRegisterSystemGlobalGestureRecognizer` 注册到系统 gesture manager，不依赖
Launcher UIWindow 持续可见。Launcher UIWindow 因此改为纯视觉载体。

窗口可见的合法所有者只有：

- 竖屏扇形菜单正在显示或执行退出动画；
- More 面板可见或执行退出动画；
- 横屏熊猫真实可见；
- 横屏 App/会话侧栏真实可见；
- 上述视觉之间的短暂交接正在进行。

除此之外：

```text
launcherWindow.hidden = YES
launcherWindow.userInteractionEnabled = NO
```

窗口隐藏不销毁 Panda、More、Catalog 或手势状态；下一次合法视觉入口复用现有对象。该选择比每次
销毁/recreate UIWindow 更小，也与实机 TraitsArbiter 对 hidden window 的拒绝语义一致。

### 5.4 可见性协调器

Launcher 内新增单一方法，例如：

```objc
- (void)reconcileVisualWindowVisibilityForReason:(NSString *)reason;
```

所有 show/hide 入口只更新自己的视觉状态，再调用该方法。不得在多个方法中直接散落
`window.hidden` 决策。

扇形菜单关闭动画必须保留一个 bounded visual hold，直到按钮移除后才允许隐藏窗口，避免将退出
动画直接截断。More 面板使用其现有 visibility completion。系统遮挡或锁屏期间无论业务状态如何，
视觉窗口都隐藏；解除遮挡后仅在原视觉状态仍合法时恢复。

### 5.5 明确禁止的方向实现

Launcher 不新增：

```text
shouldAutorotate
supportedInterfaceOrientations
preferredInterfaceOrientationForPresentation
setNeedsUpdateOfSupportedInterfaceOrientations
requestGeometryUpdateWithPreferences:
setInterfaceOrientation:
setContentOrientation:
```

系统原生横竖屏行为保持唯一权威。

## 6. Versionless 平台准入

### 6.1 Process identity

平台进程准入只检查：

```text
WeChat: bundle=com.tencent.xin, process=WeChat
QQ:     bundle=com.tencent.mqq, process=QQ
Douyin: bundle=com.ss.iphone.ugc.Aweme, process=Aweme
```

App extension、错误 bundle、错误 process 继续 fail-closed。

生产 Adapter、Transport、handshake 和 capability discovery 不读取或比较
`CFBundleShortVersionString` / `CFBundleVersion`。设备实际版本只由外部验证流程从已安装 App
的 `Info.plist` 只读记录，用于说明某次证据适用的环境；它不进入任何运行时请求或分支。服务端
不得因版本值不同拒绝 hello、snapshot、rebind、unread 或 ACK。

### 6.2 能力状态

每个平台独立发布四类能力：

```text
inventory: available | unavailable | rejected
avatar:    available | unavailable | rejected
unread:    available | unavailable | rejected
activation:available | unavailable | rejected
```

每个状态附带有界 reason code 和 contract generation，不附带隐私内容。

典型降级：

- Inventory + Avatar 成立、Activation 不成立：Dock 可以显示，但交互禁用并记录明确原因；
- Inventory 成立、Avatar 不成立：不得伪造旧头像；该条暂不进入可渲染投影；
- Unread 不成立：头像仍可显示，未读状态标为 unavailable，而不是清空库存；
- 新进程 generation 尚未 rebind 完成：保持现有 fail-visible 规则，不展示持久化原生对象替身。

### 6.3 运行时方法合同

生产私有调用至少满足：

1. exact platform process identity；
2. exact runtime class 或已验证的 class family；
3. selector 在唯一 owner 中存在；
4. 完整 type encoding 和 argument count 成立；
5. direct method/dispatch implementation 一致，或 proxy `methodSignatureForSelector:` 合同成立；
6. implementation image 属于当前 App/已验证 App framework；
7. receiver 来自当前 generation 的真实 App owner；
8. 输入对象 exact class、identity 和生命周期成立；
9. invocation 有 request-in-flight、TTL、异常保护和唯一 terminal ACK；
10. 成功由目标页面/identity/返回栈后置状态确认，不以“调用返回”代替成功。

固定 IMP offset 可以记录为 fingerprint，但不得作为“当前版本是否允许启动”的条件。对于当前只能
依靠旧 raw offset 读取的 QQ 字段，相应能力保持 unavailable，直到找到类型安全的 getter、集合
owner 或 App 原生路由；不得移除版本门后继续盲读旧地址。

## 7. Dock Root Coordinator

新增或收敛为一个 SpringBoard 侧根编排器：

```text
MFQuickSessionDockRootCoordinator
```

它负责：

- 当前小窗 bundle/platform；
- Presenter attach/detach；
- 单一 Dock View 和 projection；
- Pin、黑名单、频繁会话偏好；
- 一笔跨平台 pending activation；
- request identifier、TTL、取消和切换清理；
- 将 value-only 请求分发给对应平台 Adapter。

它不负责：

- 枚举任何平台原生会话；
- 解释微信联系人、QQ AIO context 或抖音 conversation model；
- 选择平台私有 selector；
- 操作 App 内 navigation stack。

每个平台 Adapter 独立持有：

- process generation；
- inventory/identity/avatar/unread；
- capability snapshot；
- App 原生激活与 settled；
- 返回事务；
- 平台私有错误和清理。

## 8. Value-only 数据合同

允许跨进程的字段：

```text
platform
bundleIdentifier
opaqueHandle
processGeneration
revision
selected
hasUnread / unreadAvailable
bounded avatarData
requestIdentifier
TTL
capability state/reason
ACK success/reason
```

禁止跨进程：

- 原生对象地址；
- 微信 username、contact 或消息；
- QQ UID/UIN/AIO context；
- 抖音 conversation model；
- 昵称、消息正文、头像 URL；
- App 私有 selector 或 implementation address。

## 9. 三平台激活策略

### 9.1 抖音

保留唯一高层业务合同：

```text
Dock request
-> normalize source to current navigation top
-> AWEIMTransferUtility high-level transfer
-> outer AWEIMMessageBaseViewController settled identity
-> transition completion + next main turn
-> one return transaction / compaction
-> ACK
```

在 `40.2.0` 中按运行时合同重新发现，不以 `39.9.0` 版本值或旧 offset 准入。

### 9.2 微信

首选验证 `MMMsgLogicManager` 的 App 原生高层 open 合同，当前候选为：

```text
OpenMsgWindowByContact:jumpToLocationNode:reuse:extraInfo:completion:
```

只有 receiver、contact、completion 和 settled 页面都闭合后才启用。若高层 open 不成立，Activation
保持 unavailable；不得把“切 Tab -> 可见列表 -> Push”继续定义为理想业务合同。

### 9.3 QQ

在当前 `9.3.50` 中重新定位 AIO/Recent 的类型安全 owner 和原生 open/jump 路由。旧版本 raw offset
只能用于历史对照，不能直接迁移。不存在唯一高层合同则保持 Activation unavailable。

## 10. 错误、重试和清理

- 每个平台一次只允许一笔 activation；Root Coordinator 全局也只允许一笔；
- 新请求不得覆盖未 terminal 的旧请求；返回 `request-in-flight`；
- App process generation 改变时，旧 inventory、native anchor 和 pending request 全部失效；
- capability discovery 有固定次数/时间上限，不轮询风暴；
- metadata scan 不读取/记录身份值；
- invocation 抛异常时只记录异常类型和 bounded reason，不记录参数内容；
- settled 超时返回失败 ACK，不把调用返回视为成功；
- Presenter detach、SmallWindow close、App background/exit、锁屏和 supersede 都必须清理 Root pending；
- 一个能力 rejected 不得清空另一个能力已经提交的 current-generation 值。

## 11. 小窗方案 A/B 命名

当前生产架构：

- **方案 A：Workspace Bootstrap Handoff（工作区引导交接架构）**

冻结研究架构：

- **方案 B：Underlay-Preserving Native Surface（底层所有者保持型原生 Surface 架构）**

本规格不改变 SmallWindow 运行时后端。方案 A 继续作为唯一证据支持的生产架构；方案 B 只进入
独立 historical/future architecture 说明。待单窗四方向矩阵和双小窗矩阵稳定后，方案 B 才能以
capability-gated backend 重新研究。

## 12. 实施顺序

### Phase 1：Launcher 排除错误窗口参与

1. 为视觉窗口可见性增加纯状态策略测试；
2. 删除 `UIDeviceOrientationDidChangeNotification`；
3. 增加统一 visual-window visibility reconciliation；
4. 覆盖 fan/More/Panda/rail/show-hide animation；
5. 运行结构测试和现有 Launcher 测试；
6. 实机构建只验证原生 Home 横竖屏不再受插件影响，以及入口仍可用。

### Phase 2：Versionless transport 与 capability skeleton

1. Transport 删除版本字符串拒绝；
2. Runtime host gate 只保留 bundle/process；
3. 移除生产 handshake、adapter state 和 capability state 中的版本字段；
4. 新增四类 capability snapshot；
5. 保持所有未经验证的私有 invocation 关闭。

### Phase 3：当前设备版本库存与头像

1. 微信 `8.0.76`；
2. QQ `9.3.50`；
3. 抖音 `40.2.0`；
4. 每个平台独立完成 inventory/avatar/unread 合同；
5. SpringBoard 验证 nonempty authoritative snapshot 和 Dock projection。

### Phase 4：平台原生高层激活

1. 抖音恢复并验证唯一 high-level route；
2. 微信验证 high-level open；
3. QQ 验证 high-level open/jump；
4. 每个平台单独做 list/chat/other-tab、失败、超时、返回栈和重复点击矩阵。

### Phase 5：Root Coordinator 收敛

1. Presenter ownership；
2. 跨平台 single-flight；
3. value-only dispatch；
4. generation/TTL/cleanup；
5. 移除旧的“每 bundle 各自拥有全套 UI 编排”重复责任。

### Phase 6：性能与文档

1. profiling 后优化热路径；
2. 当前架构、能力矩阵、路由证据和验证边界进入 current docs；
3. 旧版本固定 offset、列表中转和失败方案进入 PITFALLS/historical；
4. A/B 使用新名称并严格区分 current/frozen。

## 13. 自动化验证

### 13.1 Launcher

- 无视觉 owner -> window hidden；
- fan visible -> window visible；
- fan exit animation -> animation 完成前保持可见，完成后隐藏；
- More visible -> window visible；
- Panda/rail visible -> window visible；
- switcher/lock -> window hidden；
- 源码不含 `UIDeviceOrientationDidChangeNotification`；
- 源码不新增任何方向 setter/mask/geometry request；
- system-global corner/fullscreen-shrink recognizer 仍注册。

### 13.2 Versionless Dock

- 目标 bundle/process 的任意版本允许 transport start；
- 错误 bundle/process 和 extension 拒绝；
- handshake 不读取、传递或比较 version/build；
- capability 独立降级；
- 固定 offset 不作为 adapter start 条件；
- unknown capability 不触发私有 invocation；
- generation 切换清理旧值；
- Root Coordinator 全局 single-flight；
- source checks 不允许把抖音 selector 复制到 QQ/微信。

## 14. 实机验收矩阵

### 14.1 原生方向基线

1. Home 竖屏，物理横拿再竖回：无插件引入的黑边/旋转转换；
2. 普通竖屏 App：行为与无插件一致；
3. 普通横屏 App：系统原生转换不变；
4. 横竖屏 App 之间切换：系统原生转换不变；
5. 竖屏底角扇形入口仍可显示和提交；
6. 横屏熊猫、App rail、会话 rail 仍可显示和点击；
7. 全屏 App 底部上滑转 Mini 不变。

### 14.2 Dock

每个平台分别验证：

1. client transport 启动，生产链不读取或传递版本；外部设备报告独立记录测试版本；
2. nonempty current-generation inventory；
3. avatar 可解码、投影非空；
4. Dock 显示；
5. 原生高层路由进入 exact target；
6. list/chat/other-tab 三个来源；
7. request-in-flight、TTL、异常和失败 ACK；
8. 返回栈；
9. process restart/rebind；
10. 无 SpringBoard/App crash、watchdog 或未处理异常。

### 14.3 SmallWindow 现有矩阵

- 竖竖：用户已验收；
- 竖横：用户已验收；
- 横竖：待验收；
- 横横：待验收；
- 第一横屏 App Mini + 第二横屏 App Lightweight：当前有用户可复现问题，独立于本规格修复；
- 第一横屏 App Mini + 第二竖屏 App Lightweight：用户报告正常。

静态检查、编译、打包和单元测试不能替代上述设备结论。

## 15. 成功标准

本规格完成必须同时满足：

1. Launcher 不再监听物理方向，也不在无可见 UI 时保留可见窗口；
2. 无插件时的系统原生横竖屏行为在安装 MeiFlow 后保持一致；
3. 三个平台不再因为 version/build 字符串不同而拒绝启动 transport；
4. 当前设备三个版本通过能力合同发布非空 Dock；
5. 私有能力按功能独立准入，未知能力不盲调；
6. 抖音继续只有一个高层激活路由；
7. QQ、微信仅在各自高层合同实机闭合后启用激活；
8. Root Coordinator 成为唯一 SpringBoard Dock UI/transaction owner；
9. 文档清楚区分当前事实、静态合同、实机验证和未来方案；
10. 不修改方案 A 的 SmallWindow 生产后端，不把方案 B 写成已实现。
