# SmallWindow

SmallWindow 在 SpringBoard 中取得并承载真实 system-owned App Scene，以 Lightweight、Mini 和 EdgeHidden 三种稳定视觉角色显示。它不在目标 App 创建第二个 window，不用 Home/App 截图伪造 underlay，也不把启动占位当作 live Surface。

完整顶层关系见 [当前架构](../docs/ARCHITECTURE.md)，长期规则见 [开发约束](../docs/CONSTRAINTS.md)。

## 1. 目录和责任

```text
Core/
  请求、状态机、OpenRoute、Registry、OpenTransaction、SurfaceLease

Geometry/
  physical display、native Scene、aspect-fit、Lightweight/Mini、坐标映射

Scene/
  iOS 17 Scene acquisition、owner handoff、source/waiter registry、task lifecycle

Presentation/
  Shell、remote Surface container、局部启动占位、pass-through、键盘 carrier

Interaction/
  Panda/Launcher、更多面板、底角/全屏缩小/Mini 手势、通知入口

Service/
  root router、bundle worker、open/handoff/close/lock/readiness/reporting 编排
```

依赖方向原则上为：

```text
Interaction -> Service -> Core + Scene + Presentation
Presentation -> Geometry
Scene -> Core + Geometry
Core -> protocol / pure state
```

QuickReply 只通过 `MFQuickSessionDockHosting` 和通知 opaque handle 与 Shell/Service 连接；SmallWindow 不读取 App 聊天对象。

## 2. Root Router 与 worker

`MFSmallWindowService.sharedService` 是唯一 root router：

- 全局处理 transition single-flight；
- 管理 latest-wins open queue 和 close queue；
- 持有一个 `MFSmallWindowSessionRegistry(maximumFloatingSessionCount: 2)`；
- 按 bundle 建立 worker；
- 管理 retained background task、Launcher、报告和系统生命周期。

每个 worker 持有自己的 session provider、context、open transaction、coordinator、presenter、HostedSession 和 SurfaceLease。异步 completion 返回时必须验证 exact worker/context/request generation，不能只用 bundle 判定当前性。

## 3. 稳定角色

生产 Registry 允许：

```text
Interactive: 0..1，通常为 Lightweight
Mounted:     0..1，为 Mini 或 EdgeHidden
```

规则：

- 第一个 App 成为 Interactive；
- 第二个 App 进入时，旧 Interactive 可转为 Mounted，新 App 成为 Interactive；
- 选择当前 Mounted 时，以一次角色交换恢复它并安置旧 Interactive；
- 两个角色都占用时，新 App 只替换 Interactive，不驱逐 Mounted；
- `WorkspaceFull` 是 retained task/恢复状态，不是额外 floating 槽位；
- 稳定状态不允许遗留 `None` record，除非明确由 WorkspaceFull 持有。

## 4. 打开入口

当前 intent 来源：

- 横屏 Panda/更多面板；
- 竖屏左右底角；
- 全屏 App 缩小；
- 通知下拉；
- Lightweight/Mini/EdgeHidden 聚焦、恢复和交换。

入口只构造 `MFSmallWindowRequest` 或 route intent。Scene mutation 只能发生在 root/worker transaction 中。Root busy 时允许安全排队最新意图，但不能在进入队列前丢掉用户手势。

QQ/微信通知 intent 携带的是 12 秒内存 challenge UUID，不是预启动 handle。Root/worker 先完成真实 Lightweight Surface，再等待 platform snapshot 的当前 `processGeneration`、正 revision 和 `rebindComplete`；如果冷启动首个空/部分 inventory 返回 `not-found`，transport 保留同一 request，仅在同 generation 的更高 revision 后重试。更高 revision 的 server reply 用 `notificationLookupReady` 要求 App 直接 fetch，Darwin 只是辅助唤醒。App 返回唯一当前 `clientRecordID` 后，transport 才映射当前 handle；目标已 selected 则直接正 ACK，未 selected 才执行原生 activation。抖音仍携带自己的 legacy opaque handle，但同样必须在 Surface 稳定后核对当前 snapshot。

## 5. OpenRoute

`MFSmallWindowOpenRoutePolicy` 当前输出：

| 路线 | 输入条件 | 行为 |
| --- | --- | --- |
| `DirectSystemScene` | 同方向，或不要求跨方向 Bootstrap 的权威状态 | 取得/复用真实 system-owned Scene；保留真实 underlay |
| `CrossAspectBootstrapHandoff` | 已有 exact 后台 Scene，目标与当前显示跨方向 | 预登记 exact consumer，正常 Workspace 激活后接收原生 source Presenter |
| `CrossAspectColdBootstrapHandoff` | 权威零 Scene，且目标与显示跨方向 | 先登记 bundle reservation，再正常冷启动并冻结第一个 exact Scene |
| `ExactOwnerHandoff` | 目标已经是当前全屏 Workspace owner，且 handoff capability 可用 | make-before-break 把当前 exact owner 交给 floating |
| `Rejected` | request、owner、underlay、Scene 或必须的 Bootstrap 证据不足 | 明确失败，不猜测 fallback |

实际优先级为 warm Bootstrap → cold Bootstrap → mandatory cross-aspect rejection → Direct underlay → exact owner handoff → Direct。

`DirectSystemScene` 不是 synthetic Surface。跨方向路线失败后不得回到 Direct 黑 Shell。

## 6. Warm / cold Bootstrap

目标是让系统先为目标 App 创建正确原生方向 Presenter，再把相同 exact Scene 的 source 交给 floating，并恢复用户点击前的真实 Home/App underlay。

共同调用阶段：

```text
capture expected underlay
  -> register exact consumer or bundle reservation
  -> normal Workspace activation
  -> observe exact target Scene/handle/process
  -> receive authoritative source Presenter
  -> acquire floating target owner
  -> request expected underlay restoration
  -> verify stable underlay + source release
  -> verify client remote layer
  -> reconcile hidden Shell geometry
  -> Atomic Reveal
```

Warm 已知 exact Scene；cold 在创建前只知道 bundle，必须在第一个可信候选出现后冻结 exact identity。第三 App 抢占、Home 替换 expected App、identity drift、source/waiter 不会合或 underlay 不稳定都 fail-closed。

## 7. Scene、HostedSession 与 Surface

| 类型 | 当前职责 |
| --- | --- |
| `MFIOS17SceneSessionProvider` | Direct 路线中取得/复用 Scene，建立 HostedSession |
| `MFSceneSurfaceHandoffSessionProvider` | 从 handoff registry 消费已发布 source |
| `MFSceneOwnerHandoffController` | exact owner/presenter make-before-break |
| `MFSceneSurfaceHandoffRegistry` | reservation、consumer、source、waiter 与 generation 会合 |
| `MFSceneTaskLifecycleBridge` | task、snapshot、front display、Scene destroy、switcher 生命周期 |
| `MFSmallWindowCoordinator` | Session Provider 与 Presenter 的有限状态转换 |
| `MFSceneSurfaceContainerView` | 承载 system presentation view |
| `MFSmallWindowShellPresenter` | 显示 host、角色几何、输入和 Dock，不创建 Scene |

必须分别证明：

```text
process exists
Scene identity exists
Scene lifecycle state
Presenter/host identity
host attached
client remote layer present
Surface stable
system owner/underlay contract
Shell revealed
```

任何一个事实都不能替代其他事实。

## 8. Presentation 与几何

Shell 模式：

```text
Detached -> Staged -> Lightweight / Mini / EdgeHidden
                    -> Transition
                    -> FrozenHandoff（锁屏恢复期间）
```

App 始终保留自己的 native Scene bounds。Geometry 模块分离：

- physical display basis；
- target native orientation/size；
- aspect-fit viewport；
- Lightweight frame；
- 标准/横屏目标 Mini role scale 和位置；
- EdgeHidden capsule；
- 手势、resize、键盘 viewport 和跨坐标系映射。

启动占位和 live Shell 必须使用同一 presentation geometry。不得单独猜测旋转方向、交换 width/height 或把 host transform 再乘一次 Shell scale。

## 9. 输入

`MFPassThroughWindow` 在这些明确区域内才可命中：

- Lightweight client/Shell；
- 顶部拖动；
- 底部操作/关闭；
- 左右 resize；
- Mini/EdgeHidden capsule；
- 当前平台 Dock；
- transition 明确需要的短期 shield。

其余区域返回 `nil`，让真实下层 Home/App window 处理。透明全屏根视图、截图 cover 或不可见 debug hit area 都不是合法输入方案。

Mini 使用 system-global recognizer 合同，不依赖本地透明 shield。AppSwitcher、锁屏、external Workspace takeover 和 owner drift 必须撤销相应 input generation。

## 10. 键盘

App 侧 `MFKeyboardClientRuntime`：

- 观察 UIKit keyboard 生命周期；
- 对 exact active UIWindowScene 发布 frame；
- 根据 SpringBoard externalization state 调整 reference/intersection；
- 接收 dismissal request。

SpringBoard 侧 `MFKeyboardCarrierController`：

- 默认关闭；
- 只在 bundle、Scene、generation 和设置全部匹配时挂载；
- 使用独立屏幕 viewport，不继承 App content transform；
- 临时底部条不当作正式键盘；
- host/frame 变化时重新核对；
- AppSwitcher、锁屏、目标变化和合同失败时撤销。

## 11. 启动占位

`MFStartupPlaceholderProvider` 生成局部内容，`MFStartupPlaceholderController` 管理窗口和角色，`MFPassThroughWindow` 保证小窗外穿透。

占位：

- 只在最终卡片区域；
- 自身和视觉子树不可交互；
- 不启动 App；
- 不获得 Scene；
- 不截图 Home 或下层 App；
- 不作为 Surface readiness 成功；
- 真实 host ready 后原位替换；
- 失败/取消立即移除。

## 12. 关闭与后台

关闭分两层：

1. 同步撤销 Mini owner、Dock、键盘、Shell 输入和视觉；
2. 异步提交 exact Scene background、expected underlay restoration 或 retained task。

后台失败不得重新显示黑 Shell，不得无条件恢复全屏目标，不得杀 App 或销毁归属不明的系统 Scene。下一用户意图可以由 root 安全排队，不因后台事务尚未结束而在入口丢弃。

## 13. Service 组合

`MFSmallWindowService.m` 当前通过同一 translation unit 内的 `.inc` 组合：

```text
LockRecovery
StartupPlaceholder
SurfaceReadiness
Reporting
Lifecycle
OpenFailure
Router
ExternalHandoff
RoleContracts
BootstrapWorkspaceLaunch
UnderlayHandoff
ColdBootstrapHandoff
BootstrapHandoff
OpenPipeline
RolePresentation
FullscreenHandoff
Close
```

这些切片共享 file-private state、私有 IMP 和调用顺序，因此“文件分片”不等于真正模块隔离。新业务优先写成独立 Core/Scene/Presentation 对象；但在没有测试和设备证据时，不为追求文件更小而重排现有事务。

## 14. 当前历史编译项

以下历史 workspace evidence observer 仍进入 Makefile，但当前没有生产调用者，也没有自动 constructor：

```text
MFWorkspaceApplicationContextBuilderObserver
MFWorkspaceLayoutStateBuilderObserver
MFWorkspaceTransactionFactoryObserver
MFWorkspaceAppActivationTransactionObserver
MFWorkspaceApplicationLaunchPreparationObserver
```

`MFSceneLaunchLayoutContextProbe` 仍被 `MFIOS17SceneSessionProvider` 使用；`MFSceneOrientationAuthorityProbe` 和 `MFSceneTaskLifecycleBridge` 也在当前生命周期中启动，不能与上述五项一起删除。

## 15. 验证

与 SmallWindow 行为修改直接相关时，至少验证：

- 对应 Core/Geometry 纯值单测；
- 对应 open/route/registry/source contract；
- `git diff --check`；
- 测试入口健康后的一次完整 `tests/run.sh`；
- 需要交付时的 RootHide `arm64e` Final 构建和包审计；
- 目标设备上的四方向、冷/热、Lightweight、左右 Mini、EdgeHidden、输入、键盘、AppSwitcher、锁屏和关闭受影响矩阵。

精确旧候选版本硬编码已经移除，并增加防回归 source test。notification/SmallWindow 修改已通过聚焦合同与 RootHide `arm64e` debug 构建；完整套件在最终阶段只运行一次。静态、离线和编译通过仍不能替代设备 Scene/Surface/触摸及通知精确会话结论。
