# MeiFlow 0.8.8 当前项目架构

更新日期：2026-08-12
源码发行版：`0.8.8`（build `808`）
报告/产品合同：schema `68`
最低部署目标：iOS 14.0 / arm64e / RootHide
当前设备基线：iPhone 15 Pro / iOS 17.1.1 / Relaxin RootHide

本文只描述当前编译链和运行入口。旧版本实验、失败方向、真机现象与证据已经迁移到项目同级的
[`MeiFlow_真机踩坑与技术优化.md`](../../MeiFlow_真机踩坑与技术优化.md)，不得作为当前开发入口。

## 1. 运行拓扑

真实入口是 [`Tweak.xm`](../Tweak.xm) 的 `%ctor`：

```text
SpringBoard
  -> MFBridgeTransport server
  -> MFQuickReplyTransport server
  -> MFQuickSessionDockCoordinator
  -> BBServer / NCNotificationViewController hooks
  -> MFNormalAppLaunchObserver（只读诊断）
  -> 2 秒后 MFSmallWindowService

普通非 Apple UIKit App
  -> MFForegroundBarrageClient

com.tencent.xin / WeChat
  -> MFForegroundBarrageClient
  -> MFWeChatQuickReplyProbe
     -> MFQuickReplyTransport client
     -> MFWeChatConversationAdapter
     -> MFWeChatQuickReplyPassiveNavigationProbe
```

`MeiFlow.plist` 通过 `com.apple.springboard` 和 `com.apple.UIKit` 注入；构造器再按 bundle、App
extension 和 UIKit 可用性缩小运行面。SpringBoard 拥有通知捕获、小窗控制面和 Dock；前台 App
只拥有弹幕渲染；微信只拥有本进程会话观察和原生导航。三个子系统不共享业务状态。

## 2. 模块责任

| 路径 | 责任 | 不负责 |
| --- | --- | --- |
| `Barrage/` | 通知事件、3 秒/40 条有界传输、前台资格、横屏 host 内弹幕 | 小窗、会话导航、第二个前台窗口 |
| `SmallWindow/` | 系统入口、每 bundle worker、Scene/owner 事务、Flyme shell、任务表示、报告 | 读取消息数据库、创建伪 App 页面 |
| `QuickReply/` | 微信进程内候选、头像值快照、独立 IPC、五槽 Dock、受限 native list-push | 姓名/正文传输、稳定联系人持久化、通用三平台导航 |
| `prefs/` | PreferenceLoader 设置和诊断入口 | 业务状态真源 |
| `layout/Library/libSandy/` | Barrage 与 QuickReply 两份独立 Mach lookup profile | 调用方 audit-token 认证 |
| `tests/` | C/Objective-C 单测和源码合同守卫 | 真机私有 ABI 或触摸 E2E |

构建入口为 `./build.sh`。它将源码复制到无空格临时目录，排除 `.git`、`.theos` 和 `packages`，
再以同级 `theos-roothide` 和现代 `ldid` 构建 `arm64e` RootHide 包。

## 3. Barrage 调用链

```text
BBServer publishBulletin:destinations:
  -> 先调用系统原实现
  -> section / destination / publication time 过滤
  -> MFNotificationEvent
  -> MFBridgeTransport 分配 bridgeSequence
  -> SpringBoard 内存缓冲（最多 40 条，约 3 秒）
  -> Darwin notification 仅唤醒
  -> CFMessagePort 拉取 lastSequence 之后的事件
  -> MFForegroundBarrageClient 校验 active UIWindowScene
  -> MFBarrageController 选择现有横屏 host window
  -> 添加透明、不可交互 UIView 和独立标签动画
```

`MFBarrageController` 拥有待显示队列、最近事件去重集、活动标签、弱 host window、overlay 和
`animationGeneration`。App 失活时 `cancelAndClear` 清空队列/标签/overlay 并递增 generation，
迟到 completion 不能恢复旧状态。Darwin notification 不是消息载体；通知正文只在有界内存 IPC
内存在，不进入诊断日志或持久化文件。

当前 Barrage profile 的 `AllowedProcesses=*` 与 UIKit 通配注入是兼容未知前台 App 的既有边界，
不等于已完成强调用方认证。事件持续超过容量/TTL或前台资格瞬时变化时可以按设计丢弃，需真机
观察，不得在文档中承诺可靠队列语义。

## 4. SmallWindow 调用链与状态

```text
Launcher / More / 设置 / 状态球 / 通知入口
  -> MFSmallWindowService（SpringBoard root router）
  -> selection plan + MFSmallWindowSessionRegistry
  -> 每 bundle 一个不可换绑 worker / MFSmallWindowSessionContext
  -> MFSmallWindowOpenTransaction
  -> MFSceneSessionProviderIOS17
  -> MFHostedSceneSession
  -> MFSmallWindowCoordinator
  -> MFFlymeWindowShellPresenter
  -> live-surface readiness / MFSmallWindowSurfaceLease
  -> reveal
  -> Registry 与 owner 稳定提交
```

Root router 的 Registry 容量固定为 2，但不是通用 LRU。产品状态为：

```text
Base          = Home | WorkspaceFull(App)
Interactive   = 0..1
Mounted       = 0..1 (Mini | EdgeHidden)
SurfaceOwner  = None | WorkspaceFull | MeiFlowFloating | Transferring
Transaction   = Idle | Opening | Closing
```

`Base`、floating role、presentation mode、Surface owner 和 transaction 相互正交。唯一
`Interactive` 可把输入交给 App；唯一 `Mounted` 只能是 `Mini` 或 `EdgeHidden`。独立
`Freeform`、第三 App LRU 和 `FrozenHidden` 都不是当前状态。Coordinator、Presenter、Registry
和 SurfaceLease 在稳定点必须证明同一 typed 状态；frame、alpha、layer count、Home completion、
AppLayout 或 snapshot 任一单项都不能证明提交成功。

同一 bundle 必须保持一个 process、Scene、handle、任务表示和实时 Surface owner。打开、A/B 交换、
Mini/Edge、全屏 handoff 与 keepalive close 均在 root router 串行化；失败恢复不到原稳定态时
fail-closed。Switcher/通知中心/控制中心/锁屏只做正交遮挡和输入接管，不写角色、owner 或几何。

当前入口已经包含竖屏左右底角一笔 Launcher、最多五个 typed QuickItem 的 More 面板，以及横屏
panda orb。panda 的方向路由、半隐藏/展开、拖动贴边、位置持久化和 More 面板已生产接线；
真机视觉、触摸、旋转往返和游戏内冲突仍待验证。`FullscreenShrinkGestureEnabled` 默认关闭；
通知下拉小窗和全屏缩 Mini 不能写成生产已闭合。SmallWindow 的真实 Scene/Surface、输入、键盘和
连续交接仍以设备报告、日志和录屏为完成门。

## 5. Quick Session Dock 调用链

当前仅接入精确微信环境：

```text
bundle   com.tencent.xin
version  8.0.75
build    8.0.75.33
process  WeChat
```

```text
微信原生导航返回
  -> MFWeChatQuickReplyPassiveNavigationProbe
  -> MFWeChatConversationAdapter 弱 native/nav/manager anchor
  -> MFInProcessConversationRegistry（最多 32 条）
  -> kind / dock eligibility / avatar 证据
  -> value-only snapshot
  -> 独立 CFMessagePort + Darwin 唤醒
  -> SpringBoard MFQuickSessionDockCoordinator
  -> Presenter 内五槽 Dock

Dock tap
  -> enqueue opaque handle（TTL）
  -> 微信 fetch command
  -> ExistingSurfaceConnector preflight
  -> 仅 list-root -> native push
  -> settled navigation/window/scene 检查
  -> ACK / negative ACK / timeout
  -> SpringBoard 只在成功 ACK 后更新 selected
```

跨进程每项只允许 `opaqueHandle`、`avatarData`、`activationCount`、
`firstObservedSequence` 和 `selected`。头像上限统一为 32 KiB；不传姓名、username、正文、URL、
草稿、发送内容或私有对象。opaque handle 只在一次 `processGeneration` 内有效。

Registry 容量满时保护内部 active key 和 Adapter published active key。淘汰顺序是
`Unsupported -> Unknown -> Verified Ineligible -> Verified Eligible`；同类再按较低
`activationCount`、较旧 `lastObservedSequence`、较早 `firstObservedSequence` 和 opaque token
排序。Adapter 必须同步清理 object/nav/manager/avatar/retry/brand/handle 映射。只有
`Verified + Eligible` 能进入 Dock 投影。

QuickReply profile 只允许 `com.tencent.xin`，协议绑定 bundle/version/build、process generation 和
双 nonce；但 CFMessagePort 回调没有 audit token，所以这是 allowlist/session-bound，不是通用调用方
身份认证。chat-to-chat pop/push 已明确 fail-closed；StableIdentityProbe、message activity、QQ/抖音
Adapter 以及 SpringBoard 重启后的主动 snapshot catch-up 均未接线。

## 6. 数据、状态与持久化

| 数据/状态 | Owner | 生命周期/边界 |
| --- | --- | --- |
| Barrage event buffer | SpringBoard `MFBridgeTransport` | 内存，40 条/约 3 秒 |
| Barrage UI | 前台 App `MFBarrageController` | 主线程；App 失活即清理 |
| SmallWindow role/index | SpringBoard root Registry | 两个 floating 角色；稳定提交后更新 |
| Scene/owner 事务 | 每 bundle worker/context | generation/token 门；失败回滚或 fail-closed |
| SmallWindow report | `MFSmallWindowReportStore` | schema 68，有界 current/history，仅取证 |
| QuickReply native anchors | 微信 Adapter | 弱引用，一次 process generation |
| QuickReply snapshot/pending ACK | 两端 Transport/Coordinator | 进程内，不跨 SpringBoard/微信重启持久化 |
| 用户设置/App Catalog 顺序 | CFPreferences | 配置数据，不作为 Scene/owner 成功证据 |

## 7. 外部边界与失败语义

- BulletinBoard、SpringBoard/FrontBoard、`_UIScenePresenter`、Workspace 和微信私有 ABI 都是版本敏感边界；
  类/selector 存在不足以授权调用，必须同时满足 owner、签名、实现镜像和状态门。
- libSandy 只提供 Mach lookup 能力；profile 可达不证明协议、会话或调用方身份正确。
- RootHide 路径统一使用 `roothide.h`/`jbroot(...)`；构建成功不证明目标设备安装或 sbreload 成功。
- 报告字段、源码门和离线测试不等于真机视觉/触摸/Scene/Surface E2E。
- 任何未证明的私有路径都应负 ACK、回滚或 fail-closed，不增加猜测 fallback。

## 8. 当前证据与缺口

| 领域 | 当前证据 | 仍需真机 |
| --- | --- | --- |
| Barrage | transport/geometry/lifecycle 离线测试；历史横屏设备证据 | 多 App、瞬时资格、突发丢弃边界 |
| SmallWindow | 状态、几何、owner、SurfaceLease、任务策略和源码守卫 | 冷/热 Scene、Mini 输入、Switcher、键盘、旋转、连续 handoff |
| QuickReply | Registry/projection/transport/connector/ACK/头像源码与单测 | 真实微信列表 push、头像、压力、重启重握手 |
| Packaging | 版本常量、control、构建脚本和包结构 | RootHide 安装、签名加载、SpringBoard 稳定性 |

当前需求映射见 [`PRODUCT_REQUIREMENTS_TRACEABILITY.md`](./PRODUCT_REQUIREMENTS_TRACEABILITY.md)，
SmallWindow 细节见 [`SMALL_WINDOW_ARCHITECTURE.md`](./SMALL_WINDOW_ARCHITECTURE.md)，QuickReply
细节见 [`QUICK_SESSION_DOCK_ARCHITECTURE.md`](./QUICK_SESSION_DOCK_ARCHITECTURE.md)。

## 9. 开发规则

1. 先从 `%ctor`、Makefile、有效 profile 和真实 caller 追调用链，再更新文档。
2. 新能力必须有生产接线、边界测试和明确的真机完成门；探针或预留接口不能算已支持。
3. 不把历史版本、第三方实现、最终视觉结果或单个 `success` 字段提升为当前系统合同。
4. 不恢复第二个前台 Barrage `UIWindow`、Darwin 消息载体、owner-less Scene 写链、固定延时 handoff、
   chat-to-chat 猜测回滚或持久化微信私有对象。
5. 历史错误与验证证据只更新同级踩坑文档；仓库内当前文档保持可执行、无歧义。
