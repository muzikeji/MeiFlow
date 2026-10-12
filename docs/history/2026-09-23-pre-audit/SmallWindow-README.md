# 历史快照：原 SmallWindow/README.md（2026-09-23 整理前）

保留整理前原文；相对链接以原位置解释。本文不作为当前导航或验证结论。

SmallWindow 在 SpringBoard 承载真实 App Scene/remote Surface，管理 Lightweight、Mini、EdgeHidden 和 Workspace 全屏交接。它是通用小窗运行时；快捷 App catalog 只是 Launcher 的入口投影，不是 SmallWindow 的平台能力白名单。

## 代码分层

| 目录 | 当前责任 |
| --- | --- |
| `Core` | Request/Outcome、SessionRegistry、Coordinator、SurfaceLease、`MFSmallWindowIdentityValidator`、角色计划和操作代际 |
| `Geometry` | 显示/物理坐标、方向、比例、输入分类、transition pose 的纯值策略 |
| `Scene` | iOS 17/Existing provider、Scene owner/source 会合、真实资源 lease、task lifecycle |
| `Presentation` | Shell、VisualTransition、remote Surface container、键盘承载和 pass-through |
| `Interaction` | Launcher、MorePanel、通知小窗、系统手势、App catalog 和外部原生请求 |
| `Service` | `MFSmallWindowRouter` root registry/queues/generation、`MFSmallWindowWorker` 单 bundle state/execution、`MFSmallWindowFacadeLookup` 兼容视图，以及保留跨边界协调的 Service façade |

`MFSmallWindowIdentityValidator` 只负责无副作用的值比较和结构化失败原因，不替代 Registry/Surface/Presenter/Workspace/request 的阶段门槛。Scene/OwnerHandoff/Surface 的只读 probe 已独立编译，staging root reveal 仍由 Presenter 决定；Execution 提供 bundle-local identity/Presenter/report API，FacadeLookup 没有第二份 map。这些拆分有效，但尚不是全封闭的单写入者架构：Service 切片仍直接写 Context，Router 返回可变队列/map，Worker 仍有公开 Presenter/Coordinator setter。

Service 本体与 20 个 `.inc` 共 14,241 行、属于同一实现。Core 中的 SessionContext 依赖 UIKit/Service Environment，ServiceSupport 依赖具体 Presenter。下一步应先封闭 retained task、队列和 Context mutation API，再按事务所有权拆分，不能继续仅以切文件为解耦目标。统计和源码证据见 [`../docs/AUDIT-2026-09-21-CODE-ARCHITECTURE.md`](../docs/AUDIT-2026-09-21-CODE-ARCHITECTURE.md)。

Router 跨 bundle 持有 Registry、角色计划、全局队列、retained tasks 和 generation；Worker 绑定单一 bundle 的 Context、Coordinator、Presenter 和 Workspace 事务。Service façade 的旧 `workersByBundle` 下标没有自己的 map，所有读写都投影回 Router typed registry。`retainedBackgroundTasks` 同样只有 Router 一份，Worker 属性只是同一 canonical map 的 façade；exact retained session 在 Worker teardown 后继续保留，普通关闭和 identity mismatch 则清理。Registry 当前以 `bundleIdentifier` 为键，因此一个 App 只有一个 Session/浮窗记录；多 Scene 或多账号并存不属于现行合同。

## 入口和角色合同

```text
Tweak.xm:%ctor
  → SpringBoard MFSmallWindowService
  → Root role plan / bundle worker
  → Scene provider + owner/Surface readiness
  → Shell / input lease
  → stable role commit or explicit outcome
```

普通 Launcher、通知和系统原生跨 App 请求按当前 owner、Scene、generation、Surface readiness 和业务来源进入队列。Lightweight、Mini、EdgeHidden 各自最多一个；WorkspaceFull retained 不占浮动槽位。全屏缩小固定目标为 Mini；已有 Mini 先按角色计划退休，不能因此误触发 Home。已发出的系统调用不伪称可取消，视觉动画结束也不等于 Workspace owner 或 Surface 首帧完成。

方向和显示方向分离：客户端内容几何、物理显示 basis 和当前角色分别验证；统一纯策略位于 `Geometry`，平台私有路由不参与方向推断。原生启动视图、Surface readiness、输入授权和最终 owner 提交是不同门槛。Lightweight 使用 lightweight/bottom-double-tap owner 且 Mini target 为空；MiniShield 才要求 Mini owner，不能把两个输入 owner 合并成同一 gate。Exact bundle/Scene/handle/process/generation/owner/phase 的纯值比较由 `MFSmallWindowIdentityValidator` 返回 typed failure result，各阶段仍保留自己的业务门槛。

Direct Cold 的等待 UIView 由 SpringBoard Scene placeholder provider 返回。MeiFlow 不读取目标 App 的 LaunchScreen storyboard、不截图、不生成图标卡；只在目标进程发射前请求该系统 View、禁止其交互、放入 Shell，并在真实 client layer ready 后原位移除。display basis 未稳定但物理 display 已横屏、display→root mapping 可解析且 landscape geometry 有效时，纯策略允许视觉 Shell 先采用最终横屏 workspace；portrait-local root canvas 不被当成物理竖屏，输入、Surface 和 owner 仍按稳定合同 fail-closed。

fresh Mini entry 与已存在 Mini 的拖动位置分离：横屏进入 Mini 和白条预览固定到物理左上/右上，侧别选择规则不变；Mini 出现后的自由拖动、取消、Edge 恢复和失败回滚继续保留当前纵向位置。回滚 restore disposition 是同步 one-shot，不会改变后续 fresh entry。

## 通用 App 与验证

App catalog 从当前可枚举的安装/快捷项中生成，按显示能力和安全准入投影；微信、QQ、抖音会话支持由 QuickReply 单独决定。Preferences 进程只安装设置图标 hook，不进入通用 UIKit Scene client；其他系统相机、扫一扫和 UIKit App 的小窗能力仍需通过明确的通用 Scene/FrontBoard 合同判定，不能按入口名称猜测。

```sh
sh tests/run.sh
```

当前源码、启动责任和 IPC 拓扑见 [`../docs/ARCHITECTURE.md`](../docs/ARCHITECTURE.md)，业务合同见 [`../docs/BUSINESS-CONTRACTS.md`](../docs/BUSINESS-CONTRACTS.md)，历史设备和 ABI 资料见 [`../docs/history/`](../docs/history/)。离线检查不替代私有 Scene/FrontBoard ABI、远程 Surface 首帧、方向/输入或同候选设备 E2E。
