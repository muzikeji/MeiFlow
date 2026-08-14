# MeiFlow（魅流）

作者：张小生

MeiFlow 是面向越狱 iPhone 的 Flyme 风格通知弹幕、真 App 小窗和受限微信会话
快速切换插件。当前源码产品版本为 `0.8.8`（runtime build `808`），当前包序号为
`0.8.8-1`，报告/产品合同 schema 为 `68`。schema、runtime 版本与包序号是独立字段；
schema 68 的设备验收不能由本地构建自动推断。

最低编译/安装目标是 iOS 14.0。现有端到端设备基线为 iPhone 15 Pro、iOS 17.1.1、
arm64e、Relaxin RootHide、Sileo。除特别标注外，本文的“已接线”表示代码和离线
测试已形成合同，不表示本轮真机已经通过。

## 文档入口

- [长期开发约束](docs/CONSTRAINTS.md)
- [当前项目事实与架构](docs/PROJECT.md)
- [待开发与正在开发](docs/DEVELOPMENT.md)
- [踩坑与证据档案](docs/PITFALLS.md)
- [Barrage 模块说明](Barrage/README.md)
- [SmallWindow 模块说明](SmallWindow/README.md)

后续开发先遵守 `CONSTRAINTS.md`，再以 `PROJECT.md`、`DEVELOPMENT.md`、
`PITFALLS.md` 三份动态文档为准。上级目录的历史文件只作为取证来源，不是当前开发入口。

## 当前源码拓扑

真实入口在 `Tweak.xm:%ctor`，不是 README 中的旧阶段图：

```text
SpringBoard
  -> MFBridgeTransport                 通知弹幕 IPC server
  -> MFQuickReplyTransport             独立 QuickReply IPC server/profile
  -> MFQuickSessionDockCoordinator     五槽 Dock 投影与点击请求
  -> MFNormalAppLaunchObserver         只读启动诊断
  -> MFSmallWindowService              延迟启动的 SmallWindow 根路由
  -> BBServer / NCNotification hooks   通知捕获与通知小窗入口

普通受监控 UIKit App
  -> MFForegroundBarrageClient          前台资格、已有 host window 绘制

精确微信进程 com.tencent.xin
  -> MFWeChatQuickReplyProbe            native 观察、候选 registry、ACK 回调
  -> MFWeChatConversationAdapter        进程内 value snapshot/弱引用锚点
  -> MFWeChatExistingSurfaceConnector  已有导航 surface 的受限 listPush/chatPush
```

SpringBoard 同时启动普通 Barrage transport、QuickReply transport、Dock 和
SmallWindow service；普通非 Apple UIKit App 只启动弹幕客户端。QuickReply
和 Barrage 不共用端口、profile、缓冲区或 schema。

## 三条真实调用链

### 1. Barrage

```text
BBServer publishBulletin:destinations:
  -> MFNotificationEvent
  -> SpringBoard 有界内存队列（约 3 秒、最多 40 条、bridgeSequence）
  -> Darwin notification（只唤醒）
  -> CFMessagePort 拉取 sequence 之后的事件
  -> 前台 App eligibility / 横屏 host window
  -> MFBarrageController
  -> 现有 host window 内透明、不可交互的弹道 UIView
```

弹幕不创建第二个前台 `UIWindow`，不改宿主窗口 frame/方向，不把事件持久化到
共享消息文件。失活时客户端会清空队列和旧标签并递增 animation generation，迟到
的动画 completion 不能重新显示旧内容。通知正文可以作为短生命周期 IPC 事件传输，
但不应写入诊断日志或持久化存储。

### 2. SmallWindow

```text
Launcher / 设置 / 状态球 / 通知入口
  -> MFSmallWindowService（root router）
  -> 每 bundle 一个不可换绑 worker + session context
  -> selection plan / owner resolution
  -> MFSmallWindowOpenTransaction + SurfaceLease
  -> MFSceneSessionProviderIOS17 / hosted Scene
  -> MFSmallWindowCoordinator
  -> MFFlymeWindowShellPresenter
  -> live-surface readiness gate
  -> reveal
  -> Registry/lease stable commit
```

稳定 floating 角色只有一个 `Interactive`（可操作主小窗）和一个 `Mounted`（`Mini`
或 `EdgeHidden`）。同一 App 只允许一个 process、Scene、handle、presenter 和实时
surface owner；`WorkspaceFull` 是正交的系统 owner，不是第三个 floating 槽。
Coordinator、Presenter、SessionRegistry 和 SurfaceLease 必须在每个稳定点共同证明
同一 typed 状态，不能用 frame、alpha、layer 数或任务卡单独猜成功。

当前产品合同还明确：窗外触摸穿透给下层，**不关闭主 floating presentation**；白条
双击才是 keepalive close。Mini 内容实时但由独立 SpringBoard 输入盾接管触摸，不能
把 Mini 当成缩小的 Lightweight。全屏 handoff、横屏入口、通知下拉小窗、全屏缩 Mini、
键盘和连续多 App 交接仍需目标设备报告、日志和录屏闭合。

### 3. Quick Session Dock

当前接入的微信版本和进程是：

```text
bundle  com.tencent.xin
version 8.0.75
build   8.0.75.33
process WeChat
```

微信进程生成新的 `processGeneration`，通过独立 CFMessagePort 和
`MeiFlowQuickReply` profile 完成 client/server nonce 握手。SpringBoard 接收的快照包含
`processGeneration`、`revision`、`rebindComplete`，以及每项：

```text
opaqueHandle, avatarData, activationCount,
firstObservedSequence, selected
```

候选 registry 上限 32；Dock 投影最多显示五个可见槽位。精确 StableIdentityProbe 命中时，
opaque token 使用设备本地 HMAC；探针失败时回退 generation-local UUID。native anchor、
navigation、manager、selected 和平台证据仍只在当前 process generation 有效；新代际在
`rebindComplete=false` 或 `revision=0` 时保留旧 Dock 视觉但禁点，只有
`revision>0 && rebindComplete=true` 才恢复交互。持久化只保存
HMAC、头像 bytes 和排序统计，不保存联系人对象或私有指针。
头像 bytes 有界（当前上限 32 KiB）；不跨进程传姓名、用户名、消息正文、URL、草稿或
发送内容。

真实快速切换链为：

```text
微信 native 导航观察
  -> 进程内 registry/value snapshot
  -> 独立 transport（generation + nonce + revision + rebindComplete）
  -> Dock 点击 opaque handle
  -> 微信 connector preflight
  -> exact list-root -> native push / guarded chat-push
  -> settled surface 检查
  -> 一次性 ACK / 负 ACK / TTL
```

启动时序护栏：QuickReply/Barrage 的 `dlopen`、`dlsym` 和 `libSandy_applyProfile` 均在独立
loader gate 下执行，不持有 transport 状态锁；WeChat 首次快照注册延后到下一次主队列循环，
避免注入构造阶段与 profile loader 互相阻塞。该修复已编译进当前包，设备启动稳定性仍需实机确认。

生产 connector 支持 `list-root -> native push`，并有严格门控的同 surface `chat-push`：
只有当前/目标精确且不同的 `CContact`、当前联系人与最近 native sequence/弱身份一致、
ABI/IMP/full-hook/settled surface 全部满足时才调用一次原生 Push；不执行 UIKit pop/回滚，
任何失败负 ACK。chat-push 接线不等于微信业务状态已由真机证明。跨微信重启 value-only
rebind、私聊/群聊形态、连续压力和真实设备 ACK 仍待验收。

## 当前未接线或故意受限

- 不存在生产 `MFConversationStore`；会话切换只使用 `QuickReply/` 中的微信专用 adapter
  和 connector。
- `MFWeChatStableIdentityProbe` 已由 Adapter 严格消费，`MFQuickReplyPersistentStore` 只恢复
  HMAC 对应的头像/排序值；新 generation 必须重新绑定 native object/nav/manager 和 Dock
  eligibility，并在完成首个 native observation 后发布 `rebindComplete=true`。这不是全会话枚举或无条件持久联系人身份。
- message activity/latest-message source、未读数、正文同步、消息发送均未接入。
- QQ、抖音及其他平台没有独立 QuickReply adapter；Barrage 的受监控前台列表不等于
  会话切换支持列表。
- `FullscreenShrinkGestureEnabled` 是默认关闭的诊断门，不是已发布的生产入口。
- 历史第三方机制证据只保留在同级踩坑汇总；当前运行时不依赖第三方小窗实现。

## 证据等级

| 标记 | 含义 |
| --- | --- |
| 源码接线 | 入口、调用链和失败边界在当前编译链中存在 |
| 离线通过 | `./tests/run.sh` 的单元/静态/边界测试通过 |
| 历史真机 | 旧版本在目标设备观察过，不能替代 0.8.8 E2E |
| 待真机 | 需要同一轮设备日志、录屏和报告对时 |
| Fail-closed | 代码主动拒绝未证明的 ABI、身份或状态，不应表述成缺陷缺口已解决 |

## 构建、测试与安装

在项目目录执行：

```sh
./tests/run.sh
git diff --check
./build.sh
```

`build.sh` 要求同级 `theos-roothide`（或 `THEOS_ROOTHIDE`）和现代 `ldid-procursus`
（或 `LDID_BINARY`）。构建目标是 `arm64e`、iOS 14.0，Theos package scheme 为
`roothide`。安装包版本由 `control`/`MFVersion.h` 共同定义为 `0.8.8`；示例：

```sh
sudo dpkg -i /var/mobile/com.xcode.meiflow_0.8.8-1+debug_iphoneos-arm64e.deb
sudo sbreload
```

实际部署文件名以 `packages/` 中的构建产物为准。没有 `dpkg-deb` 时可以用 `ar` 和
对应 `tar` 检查 control/data 成员；这只能验证包结构，不能证明设备安装、签名、
SpringBoard 重载或业务 E2E。

## 维护规则

更新文档时按以下优先级核对：当前源码与有效配置 > 本轮真机报告/录屏 > 离线测试 >
注释与 README > 历史实验假设。任何文档若把“源码接线”写成“真机通过”，或把
`MFConversationStore`、`chatReplace`、窗外点击关闭等旧叙事写成当前事实，都应立即修正。
跨模块的真机症状、根因和后续护栏统一汇总到同级
[`MeiFlow_真机踩坑与技术优化.md`](../MeiFlow_真机踩坑与技术优化.md)。
