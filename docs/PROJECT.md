# MeiFlow 当前项目事实

更新日期：2026-08-30

产品版本：`0.8.8`

当前源码候选：`0.8.8-190`（P1A observer-only capability shadow；只记录 metadata，不恢复
Dock、route、publication、eligibility 或 activation）。P1B 为 **HOLD / STOP**，须由用户审阅
[`190 durable evidence`](evidence/190_VERSIONLESS_CAPABILITY_SHADOW_ANALYSIS.md) 后另行授权。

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
值模型、发布、头像队列、未读状态和 ACK 生命周期；各平台的 selector、runtime capability
contract 和原生导航必须独立。当前 adapter 不以 App version/build 准入；它先要求精确
bundle/process identity，再按每项 runtime capability fail-closed。

## 3. Runtime 与 IPC 边界

`MFInterprocessBridgeCore` 是 Runtime 内部的有界 port 实现。生产调用方不能直接使用万能接口，
而通过三个窄 facade：

| facade | 允许内容 | 调用方 |
| --- | --- | --- |
| `MFBarrageEventBridge` | 短生命周期通知弹幕值事件 | SpringBoard / 前台 Barrage client |
| `MFSceneStateBridge` | bundle、Scene identity、activity、orientation、bounds、generation | App Scene publisher / SmallWindow |
| `MFKeyboardStateBridge` | exact bundle/Scene/generation、键盘 frame、dismiss request | 键盘客户端 / Carrier / SmallWindow |

QuickReply 正式 transport 使用独立 port/profile/schema，不与 Barrage event 队列共享。通知正文
只允许作为短生命周期 Barrage 事件，不得写入日志、报告或 QuickReply Store。QuickReply 只
传递有界值类型身份、头像、未读、opaque handle、generation、nonce 和 ACK；不得跨进程传
原生对象、联系人名称、消息正文或 URL。

`MFConversationDiagnosticBridge` 与 getter diagnostic probe 是已退出 Makefile/Runtime API 的
未编译历史证据材料；它们不属于 Runtime facade，不得被当前代码或 P1B 复用。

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
  -> exact target + expected underlay resolution
  -> MFSmallWindowOpenRoutePolicy
  -> Direct | Warm Bootstrap | Cold Bootstrap | ExactOwnerHandoff
  -> HostedSession + staged Shell
  -> restore expected Home/App underlay
  -> source release + native Surface readiness
  -> Atomic Reveal / input
  -> SurfaceLease + Registry commit
```

### 6.1 186 路由与187 Mini几何

- 同方向非前台目标：`DirectSystemScene`；
- Home或exact全屏App underlay + exact后台跨方向目标：warm Bootstrap；
- Home或exact全屏App underlay + 权威零Scene跨方向目标：cold Bootstrap；
- 目标App本身是exact当前全屏owner：`ExactOwnerHandoff`；
- 受约束跨方向却无法证明目标/underlay身份：明确失败，不回退Direct。

`MFSmallWindowService+UnderlayHandoff.inc`在目标Workspace请求前冻结原underlay
Scene/handle/process；目标Floating owner成立后通过系统Workspace恢复该Home/App，连续两个exact
样本与目标source release会合后才允许184 Atomic Reveal。全屏snapshot/cover、client rotation、
第二Scene和synthetic Surface均不在生产路径。

187不改变上述路由。物理显示竖屏且目标Scene原生横屏时，Mini把同一完整原生画幅统一等比缩放为
`0.45`角色（393×852参考显示约171×90pt），默认中心高度为显示高度的`0.12`，左右锚点仍保留
10pt边距；其纵向位置使用独立`LandscapeMiniCenterYRatio`。其他Mini组合继续使用`0.34`和
`MiniCenterYRatio`，启动占位与live Shell读取同一`miniRoleScale`。

完整时间线见 [`168_LOG_AND_VIDEO_ANALYSIS.md`](evidence/168_LOG_AND_VIDEO_ANALYSIS.md)。

四方向、Mini、白条和关闭的详细合同见 SmallWindow 专项文档。

## 7. 键盘

App 进程的 Scene 匹配、通知观察、physical reference bounds、frame 发布和 dismissal 已从
`Tweak.xm` 抽到 `MFKeyboardClientRuntime`。Logos 只调用 `%orig` 并转发结果。

SpringBoard 的 `MFKeyboardCarrierController` 只在设置开启且 exact bundle/Scene/generation
一致时承载系统键盘 host；关闭设置时 App 使用原始小窗内键盘。键盘 transport 通过
`MFKeyboardStateBridge`，不依赖 Barrage UI。

## 8. SmallWindow 186/187 历史验证基线

以下保留 186/187 的原始验证事实，不代表当前候选身份；当前全项目候选仍为 observer-only
`0.8.8-190`，且 P1A 没有修改 SmallWindow 行为。

### 已完成的当时离线验证

- 185 Home冷/热王者的日志与录屏对照；
- 185抖音全屏underlay下王者冷/热Direct黑Shell超时的同包对照；
- 用户已确认186在Home与全屏App underlay下冷热启动视觉一致；本条是用户视觉验收，未在187阶段重新采集日志；
- 187横屏目标Mini几何TDD、显式保存位置优先级和其他三组合回归；
- Underlay/OpenRoute/ColdBootstrap纯C策略单测；
- Runtime/QuickReply/SmallWindow全量源码边界和Foundation/C单测；
- RootHide arm64e Final编译与链接。

### 当时尚未完成

- 187安装、UUID和SpringBoard重载身份核对；
- 竖屏显示中的横屏目标Mini默认约171×90pt、右侧10pt边距与0.12高度的目标设备视觉验收；
- 横屏目标Mini拖动后`LandscapeMiniCenterYRatio`持久化及标准Mini位置互不覆盖的目标设备验收；
- 第三App抢占时保留新owner的独立异常路径验收；
- exact Scene close/retained-background事务仍为独立后续问题；

187离线候选包为`packages/com.xcode.meiflow_0.8.8-187_iphoneos-arm64e.deb`，`787270` bytes，
SHA-256=`8f801372a5fdc45fbbc3d47cdec9f9598f7fb05fffdfa5708decafb6de06399d`。主/Prefs UUID为
`6E233B96-185A-33F3-921E-275DEB8327EE` / `4C9324D0-1387-3A36-A53B-DBE3F414C9BD`；
二者均为arm64e、minOS17.1/SDK26.2。六份payload Plist有效、entitlements为空且无调试载荷。
本条只确认`tests/run.sh`、Final编译和包审计；187未安装、未重载，Mini视觉仍待真机确认。
- 微信/QQ/抖音头像 Dock 回归；
- 白条关闭后的系统 Scene background 生命周期；
- SpringBoard、目标 App watchdog/crash 长时间稳定性。

因此187当时只能称为“源码候选和离线构建通过”，不能称为横屏Mini真机功能完成。

## 9. 构建

```sh
./tests/run.sh
./build.sh FINALPACKAGE=1
```

`build.sh` 在无空格临时目录中使用 RootHide Theos 和现代 ldid，随后把包复制回 `packages/`。
测试和构建不替代实机 Scene/Surface/触摸验收。
