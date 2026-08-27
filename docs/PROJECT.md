# MeiFlow 当前项目事实

更新日期：2026-08-27

产品版本：`0.8.8`

当前源码候选：`0.8.8-171`

runtime build：`808`

report schema：`68`

MeiFlow 是注入 SpringBoard 与精确 UIKit App 进程的 Theos/RootHide tweak，不是独立 App、
Web 服务或后端。正式运行基线为 iPhone16,1 / iOS 17.1.1（21B91）/ arm64e；包依赖和
`%ctor` 运行门共同拒绝其他系统版本。

本文只保存当前实现事实。历史版本、失败路线和取证结论位于
[`DEVELOPMENT.md`](DEVELOPMENT.md) 与 [`PITFALLS.md`](PITFALLS.md)。

## 1. 当前目录

```text
Runtime/       共享低层 IPC、Scene 状态、键盘客户端运行时
Barrage/       通知事件、前台弹幕生命周期和窄 Barrage bridge
QuickReply/    平台映射、值 transport/store、Dock、平台 adapters
SmallWindow/   原生 App Scene 小窗
prefs/         PreferenceLoader 设置
tests/         C/Foundation 单测与源码边界测试
docs/          当前架构、开发状态与失败证据
```

SmallWindow 内部继续按 `Core / Geometry / Scene / Presentation / Interaction / Service`
分层，详见 [`SMALL_WINDOW_ARCHITECTURE.md`](SMALL_WINDOW_ARCHITECTURE.md)。

## 2. 进程拓扑

真实入口是 `Tweak.xm:%ctor`，所有分支先经过 `MFRuntimeSupport` 精确系统门。

```text
SpringBoard
  -> MFBarrageEventBridge / MFInterprocessBridgeCore internal port
  -> MFQuickReplyTransport server
  -> MFQuickSessionDockCoordinator
  -> MFKeyboardCarrierController
  -> MFNormalAppLaunchObserver
  -> MFSmallWindowService
  -> Bulletin / notification / keyboard-host Logos hooks

普通第三方 UIKit App
  -> MFForegroundBarrageClient
  -> MFKeyboardClientRuntime
  -> UIKit keyboard Logos forwarding hooks

微信
  -> MFWeChatQuickReplyProbe
  -> WeChat Conversation/Inventory/Unread/Avatar/Activation components

QQ 或抖音
  -> MFPlatformQuickReplyRuntime
  -> MFQQQuickReplyAdapter* 或 MFDouyinQuickReplyAdapter*
  -> MFQuickReplyAvatarPipeline / UnreadPipeline / ActivationPipeline
```

`MFQuickReplyPlatform` 是微信、QQ、抖音唯一公共 bundle→平台映射。公共层合并平台无关的
值模型、发布、头像队列、未读状态和 ACK 生命周期；各平台的 selector、offset、App
版本门和原生导航必须独立。

## 3. Runtime 与 IPC 边界

`MFInterprocessBridgeCore` 是 Runtime 内部的有界 port 实现。生产调用方不能直接使用万能接口，
而通过四个窄 facade：

| facade | 允许内容 | 调用方 |
| --- | --- | --- |
| `MFBarrageEventBridge` | 短生命周期通知弹幕值事件 | SpringBoard / 前台 Barrage client |
| `MFSceneStateBridge` | bundle、Scene identity、activity、orientation、bounds、generation | App Scene publisher / SmallWindow |
| `MFKeyboardStateBridge` | exact bundle/Scene/generation、键盘 frame、dismiss request | 键盘客户端 / Carrier / SmallWindow |
| `MFConversationDiagnosticBridge` | 进程临时 HMAC 指纹和对比结果 | QuickReply diagnostic probe |

QuickReply 正式 transport 使用独立 port/profile/schema，不与 Barrage event 队列共享。通知正文
只允许作为短生命周期 Barrage 事件，不得写入日志、报告或 QuickReply Store。QuickReply 只
传递有界值类型身份、头像、未读、opaque handle、generation、nonce 和 ACK；不得跨进程传
原生对象、联系人名称、消息正文或 URL。

## 4. Barrage

```text
BBServer publishBulletin:destinations:
  -> MFNotificationEvent
  -> SpringBoard 有界内存队列 / sequence
  -> Darwin wakeup
  -> CFMessagePort 拉取
  -> 前台 App eligibility + active Scene
  -> MFBarrageController
  -> 现有 host window 内透明、不可交互弹道
```

Barrage 不创建第二个前台 UIWindow，不修改宿主 Scene frame/方向。失活时清空标签并递增
animation generation，迟到 completion 不能恢复旧内容。

## 5. QuickReply 与头像 Dock

### 5.1 公共层

- `MFQuickReplyTransport`：微信 transport 与 SpringBoard store 协议；
- `MFPlatformQuickReplyTransport`：QQ/抖音当前 generation、snapshot、ACK；
- `MFQuickReplySpringBoardStore`：有界值快照、排序、固定/常用/黑名单；
- `MFQuickSessionDockCoordinator/View`：五槽投影、过渡抑制和 opaque handle 选择；
- `MFQuickReplyPlatform`：三平台公共身份枚举。

### 5.2 平台边界

- 微信：ConversationAdapter、ExistingSurfaceConnector、Inventory、Unread、Avatar、OneShot
  Activation 都使用微信独立 ABI；
- QQ：只在 `MFQQQuickReplyAdapter*` 中访问 QQ 精确 ABI；
- 抖音：只在 `MFDouyinQuickReplyAdapter*` 中访问抖音精确 ABI，高层 global transfer 和
  return transaction 不得复制到微信/QQ；
- Avatar/Unread/Activation pipeline 可以共享队列和状态机，但具体 getter/selector 必须由
  adapter 提供。

抖音 113 的唯一高层 global route 已由用户验收；该验收不证明微信或 QQ 可使用相同调用。

## 6. SmallWindow

SmallWindow 只呈现真实 App Scene。打开链：

```text
Intent
  -> Router / Registry admission
  -> exact owner resolution
  -> MFSmallWindowOpenRoutePolicy
  -> DirectSystemScene | ExactOwnerHandoff
  -> HostedSession + staged Shell
  -> native Surface readiness
  -> reveal / input
  -> SurfaceLease + Registry commit
```

### 6.1 169 路由

- Home/下层 App 需要继续真实交互：`DirectSystemScene`；
- 目标 App 已经全屏且 exact landscape handoff 已验证：`ExactOwnerHandoff`；
- 其他能力不完整：明确失败。

168 的全屏 Workspace activation + underlay snapshot/cover 已删除。168 日志证明该路线会吞
小窗外输入；微信两次到达 Scene ready 后仍因 handoff 未发布而 timeout，录屏中的竖长内容
是启动卡而非微信实时 Surface。169 的 `MFStartupPlaceholderController` 只显示最终小窗区域、
不交互、不截图 Home，并由真实 Surface 原位替换。

完整时间线见 [`168_LOG_AND_VIDEO_ANALYSIS.md`](evidence/168_LOG_AND_VIDEO_ANALYSIS.md)。

四方向、Mini、白条和关闭的详细合同见 SmallWindow 专项文档。

## 7. 键盘

App 进程的 Scene 匹配、通知观察、physical reference bounds、frame 发布和 dismissal 已从
`Tweak.xm` 抽到 `MFKeyboardClientRuntime`。Logos 只调用 `%orig` 并转发结果。

SpringBoard 的 `MFKeyboardCarrierController` 只在设置开启且 exact bundle/Scene/generation
一致时承载系统键盘 host；关闭设置时 App 使用原始小窗内键盘。键盘 transport 通过
`MFKeyboardStateBridge`，不依赖 Barrage UI。

## 8. 当前验证状态

### 已完成的本轮离线验证

- 168 真机日志/录屏与旧 72 代码对照；
- 全屏输入吞噬和竖屏 handoff timeout 分离定因；
- OpenRoute Policy 单测；
- 四方向 Presentation/StartupRole 几何单测；
- Runtime/QuickReply/SmallWindow 全量源码边界和 Foundation/C 单测；
- RootHide arm64e Release 编译与链接。

### 尚未完成

- 169 真机安装与 UUID 核对；
- 四方向 cold/warm Lightweight；
- 四方向 MiniLeft/MiniRight；
- 小窗外 Home/下层 App 输入；
- 微信/QQ/抖音头像 Dock 回归；
- 白条关闭后的系统 Scene background 生命周期；
- SpringBoard、目标 App watchdog/crash 长时间稳定性。

因此当前只能称为“源码候选和离线构建通过”，不能称为真机功能完成。

## 9. 构建

```sh
./tests/run.sh
./build.sh FINALPACKAGE=1
```

`build.sh` 在无空格临时目录中使用 RootHide Theos 和现代 ldid，随后把包复制回 `packages/`。
测试和构建不替代实机 Scene/Surface/触摸验收。
