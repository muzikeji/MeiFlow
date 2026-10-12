# MeiFlow 当前运行架构

核对日期：2026-09-23；身份和统计以 [BASELINE](BASELINE.md) 为准。本文来自当前 Makefile、filter、ctor 和实际方法调用，不依据旧目录说明推定能力。

## 1. 四个交付目标、多个运行进程

| 构建目标 | 运行位置 | 主要责任 |
| --- | --- | --- |
| `MeiFlow.dylib` | SpringBoard、符合过滤条件的 UIKit App、明确通知扩展、Preferences 窄分支 | 跨应用编排、客户端、通知、Dock、键盘与显示交接 |
| `MeiFlowCamera.dylib` | 仅 mediaserverd | 基于当前 SpringBoard scope 的媒体资格，不启动 SmallWindow |
| `MeiFlowPrefs` | Preferences 的设置 bundle | 设置、黑名单、诊断客户端、报告分享／删除 |
| `meiflow-diagnostics` | 独立本地 launchd 服务；另起日志源子进程 | 实时日志、会话存储、分块读取和诊断健康检查 |

根 Makefile:1–225、prefs/Makefile、Diagnostics/Makefile 是编译依据；MeiFlow.plist 允许 UIKit 广注入，MeiFlowCamera.plist 精确限定 mediaserverd。deployment target 17.1 不扩大运行支持；`MFRuntimeSupport` 与 control 限定 17.1.1。

`Tweak.xm:262–397` 的分派顺序：系统版本与重置准备 → QQ/微信通知扩展身份匹配后提前返回 → Preferences 只初始化图标 hook 后返回 → 合格 App 启动 Scene/Lifecycle/Keyboard → 非 Apple 合格前台 App 启动 Barrage client → 微信独立 Probe，QQ/抖音 Platform runtime。SpringBoard 分支启动各 server、Dock、Keyboard 和观察器，随后约 2 秒启动 root Service 与原生应用路由。

“Preferences 只做图标”只描述主 dylib 的 ctor 分支，不代表整个设置 bundle 没有诊断客户端。二进制被注入也不代表它的全部业务分支被启动。

## 2. 实际进程与数据拓扑

```text
SpringBoard
 ├─ BBServer 通知观察
 │   ├─ 通知小窗入口 → 请求/身份解析/原生会话到达
 │   └─ Barrage 发布 → 通用 IPC → 前台 App 现有窗口绘制
 ├─ root SmallWindowService（跨 bundle 事务编排）
 │   ├─ Router：canonical Worker map、队列、retained、全局状态
 │   ├─ SessionRegistry：角色槽位与操作记录
 │   └─ bundle Service façade ↔ Worker → Context / WorkerExecution
 │       ├─ Coordinator → Scene providers / OwnerHandoff / leases
 │       └─ ShellPresenter → VisualTransition / 输入 / Dock 集成
 ├─ 三平台 QuickReply Transport ↔ 各 App 原生 inventory / route
 ├─ Camera scope provider ↔ mediaserverd 中 MeiFlowCamera
 └─ Keyboard carrier / 原生跨 App Router / 只读诊断

App → Scene/Window/Keyboard 状态反向上报 SpringBoard
Preferences 诊断客户端 ↔ 独立诊断服务 ↔ 原生日志源子进程
```

通用 `com.xcode.meiflow.ipc` 按 message ID 隔离 Barrage、Scene、Keyboard、Camera 等状态。QuickReply 使用 QQ、抖音和微信 V2 三个独立端口；微信/QQ 是 live-v2 值合同，抖音保留平台专属 Store/发布语义。诊断使用独立端口与 `MeiFlowDiagnostics` profile。

底层传输设施可共享；端口、平台身份、revision、nonce、TTL 与 ACK 合同不能合并成一份可变状态。旧 `MFQuickReplyTransport.m` 不在生产闭包，但仍被 runner 编译；布局中的旧 profile 存在不证明旧 server 正在运行。

## 3. 状态集中与写权限是两件事

| 边界 | 已完成 | 未完成 |
| --- | --- | --- |
| Router | 单一 typed Worker map；facade 查询是派生视图 | 仍公开 NSMutableDictionary/Array 和可写状态；Service 透传修改 |
| Worker / Execution | 固定 bundle、局部身份检查、Presenter 与 Dock 绑定入口 | Worker 公开 setters 可直写 Context；callbackGeneration 双份维护 |
| SessionRegistry | 角色规划和稳定态记录，浮动角色最多各一份 | 不能替代 Context、Coordinator、Surface 的其他事实 |
| Service | 集中跨 App 事务、取消、角色与通知协调 | 20 个 `.inc` 仍是同一实现，非独立事务对象 |
| Coordinator | request/session/host 生命周期，调用 provider 与 presenting 协议 | 业务入口与 provider 回调同步／异步语义仍需整体验证 |
| Scene providers/leases | 负责准确原生实例、执行保护与显示权 | 不同 native 路线的准备／激活／清理策略必须明确，不宜强并 |
| Presenter | 壳体、姿态、触控、显示过渡 | 大类同时处理持久位置、Dock、键盘、观察与角色细节 |

`MFSmallWindowRouter.h:43–115` 的 readonly 限制集合属性替换，并不限制集合内容修改；`MFSmallWindowService.m:900–1155` 仍有大量直接透传。`MFSmallWindowWorker.m:54–88` 保留 Presenter/Coordinator 直写与双代际。

Core 不是纯领域层：SessionContext 引入 UIKit 与 Service Environment，ServiceSupport 引入具体 Presenter。QuickReply/DockView 又反向引入 SmallWindow AccessoryLayout。应迁移稳定值类型和窄协议，并封闭变更入口；只改目录不能解除依赖。

## 4. 打开、全屏与角色切换

普通打开：用户入口 → request/goal/operation ID → 全局角色计划 → 精确 Scene/Handle/Process 解析 → provider → 宿主与内容校验 → 稳定角色提交。通用 `open` 调用不自动表示进程冷启动；包装 Session 更换不自动表示原 Scene 销毁。

**353 有条件的全屏→浮窗路径：** `OpenPipeline.inc:794–795` 仅在准确全屏源和有效源几何已捕获时启用预挂载。Provider 注册 prepared handler；OwnerHandoff 创建未激活目标，先经 Registry/Coordinator 挂载不可交互接收视图，再 activate；原生激活退出后再交付已挂载 Session。旧／bootstrap 路线保留自身准入，不宣称所有 provider 均使用新路径。

**轻量→原生全屏：** 先扩展 live 内容，再发系统激活；352 对本次精确、唯一、无额外载荷的请求关闭重复原生动画；353 增加有界 CADisplayLink 视觉观察。所有权轮询仍负责事务确认。旧源失效、系统目标已可见时让出旧 canvas；最终清理只释放浮窗资源，保留原生身份。`targetFirstFrameProven=false` 仍明确表明结构探测不是逐帧上屏证明。

**Mini ↔ Lightweight：** 保留 activeSession，变更角色、pose 和输入归属；不走重新获取原生全屏目标的路径。用户确认本段无黑场，不应为全屏边界修补而无理由重写。

**普通关闭与全屏提交后清理不同：** 普通关闭撤下显示并执行后台保留／关闭策略；已确认 Workspace 接管时不应再背景化系统拥有的 Scene。retained 引用不保证系统永不回收进程，复用前仍需身份与存活校验。

## 5. 会话与原生跨 App 请求

微信由 `MFWeChatQuickReplyProbe/LiveDisplayProducer/SessionInventoryProbe` 维护；QQ与抖音从 `MFPlatformQuickReplyRuntime` 分派平台 adapter、各自能力和空集合语义。共同 Dock 是 UI 外壳，不是通用原生 ABI。

`MFNativeApplicationRouter` 处理被授权的原生跨 App 请求／返回，不是另一个 SmallWindow Session store。352 的精确全屏动画策略接在已有原生请求处理边界，不能向普通启动或其他 App 请求外溢。

通用 host selector 已用于若干 client；QQ passive chooser 和 GlobalDock 仍有独立规则。GlobalDock 后续有 foreground、tab/nav-window 匹配门槛，不能误写成完全不校验前台；需要统一候选枚举和歧义合同，而非删掉平台导航约束。

## 6. 诊断与部署

独立诊断服务负责采集与归档；SpringBoard 的 production-report/history 是操作状态快照，两者不是两个竞争采集 owner。设置使用分块读取和 ZIP64 导出，控制消息和分块大小有界不等于限制报告总量。

主 target 与媒体 target 共用 Camera scope 值合同。当前控制权从 IPC 实时返回；`MFCameraAccessState.m:31–42` 的内存发布与去重推进仍耦合磁盘成功，是后续明确的可拆边界。

`build.sh` 在临时目录从当前工作树构建、生成源码身份、规范维护脚本模式并复用一份 service-control。包验证检查签名/UUID/配置，不代替 RootHide 实际启动和业务 E2E。

## 7. 仍需收敛的方向

优先稳定全屏视觉交接和真实行为测试，再封闭 retained/队列/transition 的写入口，随后以完整事务迁出 Service。不要建立第二份全局映射，不合并不同平台的原生 ABI，不将方法返回、Scene 存活、结构有图层和消息已发送混成成功。具体证据与计划见 [审查](AUDIT-2026-09-23-ARCH353.md) 和 [DEVELOPMENT](DEVELOPMENT.md)。
