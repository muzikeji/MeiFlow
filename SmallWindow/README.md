# SmallWindow

SmallWindow 在 SpringBoard 承载真实 App Scene/remote Surface，管理 Lightweight、Mini、EdgeHidden 和 Workspace 全屏交接。它是通用小窗运行时；快捷 App catalog 只是 Launcher 的入口投影，不是 SmallWindow 的平台能力白名单。

## 代码分层

| 目录 | 当前责任 |
| --- | --- |
| `Core` | Request/Outcome、SessionRegistry、Coordinator、SurfaceLease、角色计划和操作代际 |
| `Geometry` | 显示/物理坐标、方向、比例、输入分类、transition pose 的纯值策略 |
| `Scene` | iOS 17/Existing provider、Scene owner/source 会合、真实资源 lease、task lifecycle |
| `Presentation` | Shell、VisualTransition、remote Surface container、键盘承载和 pass-through |
| `Interaction` | Launcher、MorePanel、通知小窗、系统手势、App catalog 和外部原生请求 |
| `Service` | Root Service、bundle worker、请求排队、清理、角色提交和报告（由 `.inc` 拼成同一编译单元） |

Root Service 跨 bundle 持有 Registry、角色计划和全局队列；worker 绑定单一 bundle 的 Context、Coordinator、Presenter 和 Workspace 事务。Registry 当前以 `bundleIdentifier` 为键，因此一个 App 只有一个 Session/浮窗记录；多 Scene 或多账号并存不属于现行合同。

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

方向和显示方向分离：客户端内容几何、物理显示 basis 和当前角色分别验证；统一纯策略位于 `Geometry`，平台私有路由不参与方向推断。原生启动视图、Surface readiness、输入授权和最终 owner 提交是不同门槛。

## 通用 App 与验证

App catalog 从当前可枚举的安装/快捷项中生成，按显示能力和安全准入投影；微信、QQ、抖音会话支持由 QuickReply 单独决定。系统相机、扫一扫、设置和其他 UIKit App 的小窗能力通过通用 Scene 路径判定，不能按入口名称猜测。

```sh
sh tests/run.sh
```

当前源码、启动责任和 IPC 拓扑见 [`../docs/ARCHITECTURE.md`](../docs/ARCHITECTURE.md)，业务合同见 [`../docs/BUSINESS-CONTRACTS.md`](../docs/BUSINESS-CONTRACTS.md)，历史设备和 ABI 资料见 [`../docs/history/`](../docs/history/)。离线检查不替代私有 Scene/FrontBoard ABI、远程 Surface 首帧、方向/输入或同候选设备 E2E。
