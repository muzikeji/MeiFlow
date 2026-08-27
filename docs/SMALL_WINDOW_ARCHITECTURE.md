# SmallWindow 统一原生架构

状态：`0.8.8-168` 完整underlay shield与局部启动卡解耦候选。167真机已确认白条立即视觉关闭和后台热激活
Handoff；黑桌面只来自单`SBHomeScreenWindow` snapshot后方的black root。168的`MFStartupUnderlayShield`按实际
WindowScene层级组合当前key underlay及其以下所有可snapshot窗口，背景透明、无私有壁纸类/selector/黑色fallback；
无法建立Home snapshot时在Workspace open前fail-closed。`MFSmallWindowStartupRoleGeometry`把同一presentation snapshot
映射为四种display/target组合的Lightweight、左Mini、右Mini；初始Mini staging先完成再对齐局部卡。方案四后台Scene
直接Floating只保留未来研究，不恢复direct FrontBoard factory。168离线测试/Final包通过，视觉与输入待真机。

## 1. 不变量

一个 bundle 的稳定托管关系固定为：

```text
one process
  -> one exact FBScene / SBDeviceApplicationSceneHandle
  -> bounded source+target owner overlap during handoff
  -> one retained floating owner after source release
  -> one UIScenePresentationManager
  -> one active _UIScenePresenter / system presentationView
  -> one verified client CALayerHost / CAContext binding
  -> one MeiFlow shell
```

Lightweight、Mini、EdgeHidden 是同一个 Shell/host 的角色，不是新的 Scene 或 Surface。禁止稳定截图、
第二 Scene、client-pixel rotation、非等比缩放和可见 Workspace bootstrap。

## 2. 文件职责

| 文件/模块 | 唯一职责 | 不允许负责 |
| --- | --- | --- |
| `MFSmallWindowInstalledOrientationPolicy` | 读取并校验安装 App 允许的方向集合 | 改写 Scene、决定 Shell 位置 |
| `MFSmallWindowNativeSceneGeometry` | 将 fixed display + 方向证据解析为目标原生 Scene frame | UIKit 私有调用、展示缩放 |
| `MFSceneSessionProviderIOS17` | owner/process/Scene/Presenter 私有 ABI 与 exact identity | 产品槽位、Mini/Dock 布局 |
| `MFScenePresentationLease` | 持有一个已激活Presenter与原生presentationView，按ABI关闭 | Scene执行保护、Shell缩放 |
| `MFSceneExecutionLease` | 持有一个TaskBridge exact Scene token | Presenter创建、视觉挂载 |
| `MFSceneSurfaceHandoff` | 组合两种租约、一次认领、逆序关闭 | 路由、App启动、几何 |
| `MFSceneSurfaceHandoffRegistry` | exact Scene consumer与handoff的一次性会合 | 创建/激活/关闭Presenter |
| `MFSceneSurfaceHandoffSessionProvider` | 等待consumer对应handoff并复核Scene/handle/process | legacy fallback、Workspace open |
| `MFSceneSurfaceHandoffSession` | 将已认领handoff适配为HostedSession；关闭时验证exact Scene进入系统后台 | owner发现、方向策略、长期轮询 |
| `MFStartupUnderlayShield` | transition-only组合同Scene真实underlay窗口，保持完整底层视觉 | App启动、私有壁纸类、局部卡几何 |
| `MFSmallWindowStartupRoleGeometry` | 将统一presentation映射为Lightweight/左右Mini局部启动卡 | UIKit、Scene、截图、owner |
| `MFSceneSurfaceContainerView` | 外层承载系统View；对实测quarter-turn用嵌套wrapper求逆归一化 | 改写系统View transform、猜旋转方向 |
| `MFSmallWindowPresentationGeometry` | 四场景 slot/aspect-fit/Lightweight/Mini 纯值快照 | UIView、Scene、输入副作用 |
| `MFSmallWindowLightweightGeometry` | 旧通用入口到统一 geometry 的兼容适配 | 独立比例算法 |
| `MFSmallWindowNativeLandscapeGeometry` | portrait-display/landscape-target 槽位适配 | 固定内容比例、旋转 host |
| `MFSmallWindowLandscapeWorkspaceGeometry` | landscape product slot 适配 | 独立 aspect-fit 算法 |
| `MFSmallWindowDisplayCoordinateMapper` | 用 UIKit coordinate space 求物理 display basis | 猜测旋转正负号 |
| `MFFlymeWindowShellPresenter` | 把纯值快照绑定到一个 Shell/host/input role | 证明 Scene owner、创建目标 Scene |
| `MFSmallWindowCoordinator` | `Closed/Opening/Lightweight/Mini/EdgeHidden/Closing` 合法转换 | 私有 ABI、几何策略 |
| `MFSmallWindowService` | Router、owner resolution、handoff、close、report 串行事务 | 重复实现几何或客户端方向 |
| `MFAppSceneStatePublisher` | 事件驱动发布 exact App Scene/activity/orientation/bounds | 弹幕 UI、永久 timer |
| `MFForegroundBarrageClient` | 接收弹幕并管理弹幕 UI 生命周期 | Scene 状态采样实现 |

## 3. 两个正交方向

`display aspect` 与 `target Scene aspect` 必须独立：

| display | target | native Scene | presentation slot |
| --- | --- | --- | --- |
| portrait | portrait | short × long | portrait slot / portrait card |
| portrait | landscape | long × short | portrait slot / landscape card |
| landscape | portrait | short × long | landscape left vertical slot |
| landscape | landscape | long × short | landscape left horizontal-content slot |

目标原生 frame 的证据优先级：受限安装策略 > exact existing Scene 真实方向 > 冷态当前显示兜底。
插件不调用 `setInterfaceOrientation:`。实机已证明外部 Presenter 下可同时出现
`bounds=852x393 / landscape=yes / UIWindowScene.interfaceOrientation=portrait`；因此 exact active
window bounds 是渲染几何权威，`interfaceOrientation` 只保留为语义诊断，不能否决已经匹配目标
aspect 的原生窗口。

## 4. 严格 aspect-fit

统一展示内核只允许：

```text
scale = min(slotWidth / nativeWidth,
            availableContentHeight / nativeHeight)

content = nativeSize * scale
shellHeight = contentHeight + sharedChromeHeight
```

App 按原生全屏 frame 布局，系统 presentationView 在 compositor 侧统一等比缩小。内容 frame 的
宽高比必须与 native Scene 一致；用户红框只约束大致位置和占用范围，不是固定 viewport。竖屏
承载横屏 App 时宽度大约 380pt，内容高度严格由原生比例推导，再追加共享 chrome；不得为了凑
固定高度添加 letterbox、裁掉原生内容或非等比拉伸。

## 5. 角色同步

`MFSmallWindowPresentationGeometry` 是当前 display generation 的共享快照：

- Lightweight 使用 snapshot 的 content/shell/center 和 Lightweight role scale；
- Mini 使用同一 shell bounds、同一 display basis、固定 Mini role scale 和物理左右锚点；
- EdgeHidden 保留同一 snapshot，只隐藏 Shell 并展示 edge capsule；
- display 稳定变化时，三种角色都更新 snapshot；真实 pan、handoff/freeze、Dock transition 期间延迟，
  手势结束后再原子提交；
- 所有 `shellView.transform` 必须经过 `shellTransformForScale:`，禁止角色内裸
  `CGAffineTransformMakeScale` 绕过横屏 display basis。

输入 chrome 先在未变换的 Shell 局部坐标定义，再只转换一次到 overlay。竖屏工作区的白条物理
位置在内容下方；横屏工作区的 display basis 将同一内容外 chrome 映射到竖小窗物理右侧。稳定
合同验证“命中区在 App 内容之外”，不得混用 transformed `shell.frame` 与 window-space content
frame，也不得用放宽 hit-test 的方式覆盖 App 内容。

## 6. 打开、关闭与重唤醒

冷启动：立即建立有界 transition cover → `MFOpenApplicationWithSystemWorkspace` 正常创建/恢复唯一
App Scene → 等待 exact Workspace primary、目标 bounds 和第一 client layer → 把系统生成的
Scene/handle/process 一次性绑定到 OpenTransaction → `WorkspaceFull → MeiFlowFloating` SurfaceLease
prepare → 恢复原underlay → 验证Workspace owner完全释放 → 从verified transition parameters构建
target-native mutable Scene settings → 验证parameter frame/display/identity → 立即开始exact-existing
`FBUpdateSceneTransaction` → completion复核 → foreground lifecycle与Scene frame同时ready → 创建Presenter并要求
`presentationView.bounds`匹配 → reveal/input。生产Router
不再调用`exactSceneOnly:NO`的direct cold factory；失败也不得回退该旧路径或创建第二Scene。

热复用：唯一、完整、`workspaceFullReleased`的system background Scene/handle/process，不论是否已有
retained MeiFlow session，都直接exact owner resume → verified parameter settings → same-Scene
`FBUpdateSceneTransaction`/Presenter generation → replacement layer → reveal。不得再次Workspace activate、
读取不存在的background `scene.mutableSettings`或创建第二Scene。

transition cover只存在于冷启动Workspace owner转交期间：它在系统open之前截取当前SpringBoard
underlay的瞬时UIView snapshot，并显示目标App启动表示、独占输入。Home/原下层App已恢复且连续两个
owner-release样本成立后，整屏snapshot立即移除、外部区域恢复真实显示和透传输入，只保留目标小卡；
第一张可交付live layer进入浮窗后再销毁小卡。它不是App内容来源，不写文件，不参与稳定态，最长受
cold-launch/OpenTransaction deadline约束；无法建立cover时禁止发出可见Workspace bootstrap。

163 handoff关闭：停止floating input并从Shell分离Container → 结束ExecutionLease → Presenter deactivate/invalidate。
旧Provider关闭：停止 floating input → Presenter deactivate/invalidate → 提交 Scene background settings → 有界读取
settings、process foreground/visibility、content state、retained Scene/handle/process → 系统完成后才向
Router 返回 retained owner。resolver 在后台 Scene 上暂不枚举是允许状态；返回另一个 Scene 或
retained identity 变化仍 fail-closed。普通关闭不 kill App，不 destroy system Scene。

重唤醒优先使用 retained task；只有 owner 身份不可证明时才 fail-closed，不能用全屏 Workspace 绕过。

## 7. 前台状态与性能

`MFAppSceneStatePublisher` 仅在 App/Scene/window/方向/bounds 语义变化时发送 value-only 状态；没有
永久 1 秒 heartbeat。Bridge 几何事件立即唤醒同一代 surface admission；没有事件时使用 50ms 起步、
150ms/500ms 退避且最长 8/12 秒的有界 watchdog。SmallWindow reveal 同时要求 exact bridge
identity、目标 window bounds、native host aspect、系统 Scene/presenter/layer 和 live binding。

稳定态只有原生 App 自身渲染与 WindowServer 合成；MeiFlow 不逐帧截图、不轮询重新布局、不重绘
App 内容。staged geometry 每次打开只 reconcile 一次，timeline 降为 250ms/最多 24 个样本；Dock
滚动 contentOffset 不再构成 geometry 日志签名。

## 8. 验收矩阵

每个四场景都执行：Lightweight direct open → Mini → Mini 中切换底层 display → restore → close →
reopen。必须同时满足：

- 主 display primary 不发生错误 Home/目标全屏切换；
- target Scene bounds 与 native aspect 一致，只有一个 target Scene/handle/process；
- host bounds、client orientation、layer generation 和 Surface binding 一致后才 reveal；
- 内容完整、正向、可滑动，触摸与视觉同向；
- Mini 与 Lightweight 使用同一方向，Dock/Panda/rail 在物理轴上；
- 关闭后 Presenter 释放、target Scene 降后台、底层 Scene/ForegroundFocal 保持；
- 无 Safe Mode、SpringBoard/目标 App crash、watchdog、第二任务卡或黑/白空壳。

源码测试、构建和包审计不等于上述真机验收。

## 9. 当前生命周期审计（138）

真实打开链由以下单向状态组成：

```text
Launcher/notification/fullscreen-shrink intent
  -> root Router selection plan / latest-wins queue
  -> per-bundle worker + OpenTransaction
  -> owner resolution
       exact retained/background Scene -> direct exact resume
       target WorkspaceFull            -> Home underlay demotion
       no exact Scene                   -> normal Workspace cold launch
  -> SurfaceLease source release / target prepare
  -> MFSceneSessionProviderIOS17
       exact Scene/handle/process verification
       transition parameter settings
       FBUpdateSceneTransaction
       completion + foreground lifecycle
  -> UIScenePresentationManager / _UIScenePresenter host
  -> hidden Shell staging
  -> client Bridge bounds + host aspect + layer generation + live binding
  -> reveal
  -> Registry settled commit
  -> Lightweight <-> Mini <-> EdgeHidden / fullscreen handoff / close
```

当前各段状态：

| 生命周期段 | 当前证据 | 状态 |
| --- | --- | --- |
| Launcher/Router | 136点击稳定进入目标bundle，busy时latest-wins，错误回滚不再恢复全屏 | 已解决 |
| owner resolution | 前台、冷启动、retained/existing background最终都走系统Workspace transition后的exact Handoff | 167已接线，后台热激活待真机 |
| Scene/handle/process identity | transaction、Presenter replacement均保持同一四项身份，无第二Scene | 已解决 |
| server Scene frame | transaction input/completion/lifecycle均可从`393x852`变为`852x393` | 已解决 |
| App frame delivery | 原始`FBSSceneSettingsDiff`已证明App收到`852x393` | 已解决“是否送达”问题 |
| UIKit client geometry | 166冷primary/Handoff已为852×393；legacy后台direct仍为393×852且已从生产删除 | 冷启动已解决，热激活待真机 |
| Presenter host | Handoff为852×393正向live host；后台direct stale host路线已否定 | 统一Handoff已接线 |
| hidden reveal gate | 错误host从未reveal，超时fail-closed且保持Home | 安全边界已解决 |
| Shell/Dock/Panda布局 | 统一几何与物理display basis已接线；跨方向最终host未成立，无法完成四场景实机验收 | 部分解决 |
| Mini/EdgeHidden | 复用同一Shell/host与统一snapshot；跨方向结果受上游client geometry阻塞 | 结构完成、跨方向待验 |
| close/keepalive | Presenter释放、system background readback、retained exact task合同已接线 | 已有实机基础，四场景待回归 |
| small→fullscreen handoff | SurfaceLease与Workspace owner adoption分离，系统open离开SpringBoard主线程 | 已有实机基础，四场景待回归 |
| 137全局App取证 | initializer重入`+[UIScreen initialize]`，造成四次`0x8BADF00D` | 已否定；138已离线撤销 |

138 的设备顺序固定为：先正常打开两个普通App，要求恢复`client-started -> foreground-state`且无watchdog；
再做一次“系统正常全屏王者→Home→MeiFlow王者”。SpringBoard的三权威取证按结果分流：

1. parameter为目标几何、server正确、clientSettings仍旧：断点在FrontBoard server→client settings；下一包只验证
   系统原生client-geometry transaction入口，不再动Presenter。
2. clientSettings也正确但Bridge/window仍旧：断点在UIKit coordinate-space/client layer生成；下一包只验证
   生命周期/Surface generation入口，不再追加settings字段。
3. Bridge/window已目标但layer/host旧：断点才回到remote layer/PresentationManager，此时才允许一次新layer后的
   Presenter绑定。

在138真机对照完成前，禁止写`interfaceOrientationMapResolver`、host-reference angle、私有orientation setter，
也禁止恢复App侧公开geometry request、重复Presenter、固定延时、第二Scene或client pixel rotation。
