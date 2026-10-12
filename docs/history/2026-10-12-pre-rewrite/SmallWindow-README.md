# SmallWindow

核对日期：2026-09-23。该模块在 SpringBoard 管理真实 App Scene、浮窗角色、输入与系统全屏交接；不会把 App 进程当作自己的渲染引擎重新实现。

## 实际边界

| 目录/组件 | 当前责任与限制 |
| --- | --- |
| Service / Router / Worker | 跨 bundle 编排、单一 Worker map、局部 Context；Service `.inc` 不是独立模块 |
| Core / Coordinator | 请求与角色策略、Registry、Session 生命周期；Core 仍含 UIKit/上层依赖 |
| Scene | 精确原生身份、existing/cold/owner-handoff 路线、执行与显示 leases、系统归属观察 |
| Presentation | 壳体、受控 pose、输入、原生宿主挂载、刷新节奏观察；Presenter 仍是大型集成类 |
| Geometry | 物理显示、App 内容、宿主坐标和角色布局的值计算 |
| Interaction | Launcher、更多、通知、白条和系统手势入口 |

生产集合见 [Makefile](../Makefile)，全局拓扑与代码债务见 [架构](../docs/ARCHITECTURE.md) 和 [审查](../docs/AUDIT-2026-09-23-ARCH353.md)。文件在 Core 内不表示纯领域层，readonly NSMutableDictionary 不表示外部不能改状态。

## 三类行为不要合并

Mini ↔ Lightweight 继续保留 activeSession，通过 Presenter 调整 pose/输入；用户已确认无黑场。原生全屏↔浮窗涉及 native Presenter 显示权交接，是不同事务。普通关闭又有后台化与 retained 责任，不能用于已经被 Workspace 接管的 Scene。

353 预挂载路线由 `OpenPipeline` 的准确全屏来源和源几何捕获条件启用；Registry/Provider/Coordinator 协同先挂接收视图再激活，复用同一容器。轻量回全屏保留 352 精确请求动画策略并增加有界视觉刷新观察。详情见 [353 发布](../docs/RELEASE-0.8.8-353-PREPARED-RECEIVER.md)，不把结构探测称为目标第一帧已上屏。

每 bundle 一条 Registry 记录，Lightweight/Mini/EdgeHidden 全局各至多一份。多 Scene 并存不是现有合同。用户保存位置、默认计划、内容方向、实际物理框必须区分，不能用修改间距常量掩盖后续坐标覆盖。

## 验证入口

```sh
sh tests/MFPreparedReceiver353Tests.sh
sh tests/MFHandoffWorkspaceLifecycleTests.sh
sh tests/MFFullscreenWorkspaceIssuanceTests.sh
sh tests/run.sh
```

命令应从项目根运行。不同脚本的真实执行／夹具／文本检查范围见 [基线](../docs/BASELINE.md)，不把名称当作证明。模块组织优化按 [开发阶段](../docs/DEVELOPMENT.md) 推进。
