# SmallWindow

SmallWindow 承载真实 system-owned App Scene，并以 Lightweight、Mini、EdgeHidden 三种角色
等比显示。当前全项目源码候选为 `0.8.8-190`，但它是 P1A observer-only capability shadow，
**没有修改 SmallWindow 行为**，P1B 保持 HOLD/STOP。SmallWindow 的行为基线仍是 `0.8.8-186`：
184负责hidden staging与Atomic Reveal，185负责
权威零Scene的bundle级冷启动预登记，186把原Home-only跨方向Bootstrap扩展到exact全屏App
underlay。目标App先由正常Workspace得到原生方向Presenter，Floating target owner成立后再恢复
点击前捕获的exact Home/App underlay，只有underlay权威和source release同时成立才Reveal。
方案B非primary原生Surface继续搁置；186行为基线的源码/离线/构建通过不等于设备功能通过。

详细生命周期、证据和验收边界见
[`SMALL_WINDOW_ARCHITECTURE.md`](../docs/SMALL_WINDOW_ARCHITECTURE.md)。项目顶层边界见
[`ARCHITECTURE.md`](../docs/ARCHITECTURE.md)。

## 目录

```text
Core/          状态、请求、事务、Registry、SurfaceLease、OpenRoute
Geometry/      native/display/aspect-fit/Lightweight/Mini 纯值算法
Scene/         iOS 17 Scene、Presenter owner、handoff、task lifecycle
Presentation/  Shell、Surface container、启动占位、pass-through、键盘
Interaction/   Panda、Launcher、手势、更多面板、通知入口
Service/       Router、Open、Handoff、Close、Lock、Readiness、Reporting
```

## 打开路线

`MFSmallWindowOpenRoutePolicy` 明确选择四个Surface acquisition后端：

- `DirectSystemScene`：同方向且目标不是当前全屏owner时使用；跨方向不得回退Direct；
- `CrossAspectBootstrapHandoff`：Home或exact全屏App underlay下的exact后台跨方向Scene；
  预登记consumer，在系统首个exact native source Presenter assignment时完成Lease/waiter握手；
- `CrossAspectColdBootstrapHandoff`：Home或exact全屏App underlay下的权威零Scene跨方向请求；
  bundle reservation必须早于Workspace launch，候选exact bind前不创建Shell或Direct provider；
- `ExactOwnerHandoff`：目标 App 已经全屏且当前设备能力已验证时使用。

跨方向Bootstrap在TargetAcquired后由`UnderlayHandoff`恢复点击前捕获的Home或exact App Scene。
第三App、Home替换预期App、身份漂移或恢复失败都保留当前owner并fail-closed；不得再走旧Direct
黑Shell路径。

168 使用的全屏 Workspace activation + underlay snapshot/cover 已从生产源码删除。截图只能复制
像素，不能保留 Home 的真实 input owner；透明全屏根视图也不能吞掉小窗外触摸。

## 启动占位

- `MFStartupPlaceholderProvider`：生成局部内容；
- `MFStartupPlaceholderController`：窗口、角色几何、AppSwitcher 抑制、移除；
- `MFPassThroughWindow`：透明根视图以外只让明确的小窗控件命中。

占位不启动 App、不解析 Scene、不截图 Home、不参与稳定 Surface。真实 HostedSession 或 live
layer失败时必须移除占位并失败，不能显示启动卡冒充 App 内容。

## Service 切片

`MFSmallWindowService.m` 只组合以下职责切片：

- `Lifecycle`：系统事件与启动/停止；
- `Router`：全局单飞、latest-wins、角色选择；
- `OpenPipeline` / `OpenFailure`：owner resolution、Route Policy、打开/回滚；
- `BootstrapHandoff`：方案A预登记、assignment source握手和系统激活watchdog；
- `ColdBootstrapHandoff`：bundle预登记、冷启动、候选身份稳定和exact bind；
- `UnderlayHandoff`：Home/App underlay快照、系统恢复、exact owner采样和source release；
- `ExternalHandoff` / `FullscreenHandoff`：系统 owner 交接；
- `RoleContracts` / `RolePresentation`：Registry 与角色事务；
- `LockRecovery`：锁屏冻结和 same-Scene 恢复；
- `StartupPlaceholder`：对独立 Controller 的薄委托；
- `SurfaceReadiness`：live client layer 验证；
- `Close`：同步视觉 detach 与异步 Scene 生命周期；
- `Reporting`：不可变诊断快照与持久化。

这些切片暂在同一 translation unit 中保持私有 ABI 调用顺序。新业务逻辑不得继续堆入 Service；
应优先成为独立 Core/Scene/Presentation 对象。

## 关键类型

| 类型 | 职责 |
| --- | --- |
| `MFIOS17SceneSessionProvider` | 获得/复用 system-owned Scene 与 HostedSession |
| `MFSceneOwnerHandoffController` | exact owner make-before-break 接管 |
| `MFSceneTaskLifecycleBridge` | task/snapshot/switcher 生命周期 |
| `MFSmallWindowCoordinator` | Session/Presenter 状态转换 |
| `MFSmallWindowShellPresenter` | Shell、几何、明确输入区域 |
| `MFSmallWindowPresentationGeometry` | 四方向严格 aspect-fit |
| `MFSmallWindowSessionRegistry` | 一个 Interactive + 一个 Mounted |
| `MFSmallWindowSurfaceLease` | source/target owner 提交状态 |

## 验证

```sh
./tests/run.sh
./build.sh FINALPACKAGE=1
```

上述只验证源码结构、纯值逻辑和编译/打包。真实 Scene owner、Surface、触摸、方向、键盘与关闭
必须在 iPhone16,1 / iOS 17.1.1 上按四方向矩阵验收。
