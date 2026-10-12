# 2026-09-21 源码架构、业务边界与解耦审计

## 1. 核对对象与证据等级

核对对象为 `control` 中的 `com.xcode.meiflow / 0.8.8-341`，起始 Git HEAD 为 `24d9935dfd011858a2cc9ef2aa88e7a961d42f84`，开始时工作树干净。本轮修改文档，不修改生产逻辑、测试入口、包版本或设备安装状态。

本次先枚举构建输入和本地 include 关系，再阅读启动分派、SmallWindow 所有权/事务、QuickReply 传输/宿主选择、Launcher 应用发现和 Barrage/Camera 链路，并运行完整离线测试。不是对全部源码逐行完成形式化验证，也不是设备端 E2E 审计。文中的“源码确认”“条件性风险”“产品决策”“建议”分别使用，不把推测写成已复现故障。

本轮 `bash tests/run.sh` **退出 0**。未重新执行 Final 打包、验包、设备安装、loaded UUID 核对或真机操作矩阵。旧 340 包和 334 设备记录只保留其历史含义。

### 可复算的规模

统计使用 `git ls-files` 中 `.m/.c/.h/.xm/.inc`，排除 `tests/`、`tools/`；解析主 Makefile 与 prefs Makefile，规范化 `prefs/../QuickReply` 等路径后去重，递归解析项目内双引号 include/import。

| 指标 | 本轮结果 | 含义 |
| --- | ---: | --- |
| 受跟踪源码 | 428 文件 / 119,558 行 | 含历史实现，不等于生产代码 |
| 三个 target 去重后的编译单元 | 167 文件 / 78,196 行 | `.inc` 不单独计作编译单元 |
| 编译单元及本地 include 闭包 | 384 文件 / 105,444 行 | 包含头文件、29 个 `.inc`；不是运行时可达性证明 |
| 不在上述闭包中的受跟踪源码 | 44 文件 / 14,114 行 | 含旧 Transport、旧微信 adapter、实验 probe；有些仍被测试引用 |
| Service 本体和其 20 个 `.inc` | 14,241 行 | 同一实现内的责任切片，不是 21 个独立服务 |
| Router / SessionContext 头文件的属性声明 | 60 / 98 | 只计声明数，不等于独立状态维度 |

计数包含空行、注释，include 闭包不展开系统头文件、不解释条件编译，也不证明其中每个符号被实际调用。不要把这些数值当作测试覆盖率或代码质量评分。

## 2. 当前实际运行架构

### 编译与进程

`Makefile:3-6,200-222` 定义 RootHide、arm64e、deployment target 17.1、主 tweak、Camera tweak 和 prefs 子项目。`Runtime/MFRuntimeSupport.m` 与 `control` 将实际支持范围限制到 **iOS 17.1.1**，不能写成“支持所有 iOS 17”。

```text
MeiFlow.dylib / Tweak.xm:%ctor
  ├─ SpringBoard
  │   ├─ BBServer 通知观察 → 通知小窗入口 / 弹幕事件发布（两个分支）
  │   ├─ Runtime IPC + 三平台 QuickReply endpoint
  │   ├─ Dock、Keyboard carrier、Camera scope、系统诊断
  │   └─ 延迟约 2 秒启动 SmallWindow root 和 native router
  ├─ 普通 UIKit .app → Scene/Lifecycle/Keyboard client
  │   └─ 非 Apple App 按 admission 启动前台 Barrage client
  ├─ 微信 → MFWeChatQuickReplyProbe / LiveDisplayProducer
  ├─ QQ、抖音 → MFPlatformQuickReplyRuntime / 各平台 adapter
  ├─ QQ、微信通知扩展 → exact identity probe，然后返回
  └─ Preferences → 设置图标 hooks，然后返回

MeiFlowCamera.dylib → mediaserverd → 当前 SpringBoard Camera scope
MeiFlowPrefs.bundle → PreferenceLoader 设置页和魅流自有偏好
```

依据：`Tweak.xm:262-367`、`MeiFlow.plist`、`MeiFlowCamera.plist`、`prefs/Makefile`。Preferences 窄分支与设置 bundle 是不同入口；主 App 与通知扩展也不能合并描述。

### SmallWindow 的数据和提交链

```text
Launcher / 通知 / 系统跨 App 意图
  → Service 跨 bundle 协调
  → Router 持有的 Registry、队列、generation 和角色计划
  → bundle 固定的 Worker / Context / Coordinator
  → Scene provider、owner handoff、资源 lease
  → Surface readiness + Shell / VisualTransition / 输入合同
  → 稳定角色提交，或明确失败/过期/替代结果
```

Registry 按 bundle 保存记录，Lightweight、Mini、EdgeHidden 各有唯一槽位，浮动上限受实现约束为最多 3；WorkspaceFull 使用 retained 事实，不占浮动槽位。计划生成、视觉动画结束、系统 owner 确认、live Surface ready 和会话到达不能互相代替。`MFSmallWindowSessionRegistry.h` 的交换 API 要求调用方完成前置视觉操作后，再同步提交角色交换。

### 数据权威来源

| 数据 | 当前权威与处理位置 | 不能替代它的东西 |
| --- | --- | --- |
| 跨 bundle 记录、队列 | Router 持有；Service/Registry 等执行变更 | 历史报告、第二份兼容 map |
| 单 bundle Scene 生命周期 | Worker/Context、Coordinator、Provider 和具体 lease | 仅有 bundle 名或动画完成 |
| 会话成员、路由能力 | 目标 App 内对应平台的当前原生证据 | 旧 Store 快照、头像存在 |
| Dock 显示 | 当前平台 publication 的 SpringBoard 投影 | 文本发送能力或账号代际 |
| 前台几何 | App Scene publisher → Runtime 状态桥 | 其他 Scene 的新样本 |
| 弹幕系统资格 | SpringBoard/SmallWindow 的全屏 owner 与物理方向事实 | App 自称 active |
| 弹幕渲染 host | 前台 App 内的 Controller/host selection | SpringBoard 的窗口枚举 |
| Camera scope | SpringBoard 内存发布，经当前 IPC 回复读取 | `camera-state.plist` 文件存在 |

通用 IPC 为 `com.xcode.meiflow.ipc`，message ID 1–7 分别处理弹幕拉取、前台状态、键盘状态、键盘 frame、键盘 dismissal、诊断 pulse、Camera scope。QQ、抖音、微信 V2 另有三个 QuickReply endpoint。共享传输设施不代表共享平台身份或业务状态机。依据：`Runtime/MFInterprocessBridgeCore.m:8-24`、`QuickReply/MFPlatformQuickReplyTransport.m:20-64`。

## 3. 解耦结论：存储有所收敛，写入与事务边界尚未封闭

### 已经形成的有效边界

Router 确实只有一份 typed worker registry；`MFSmallWindowFacadeLookup.m` 只有 weak Router 引用，不保存第二份 bundle→facade map。Worker bundle 不可重绑定；Execution 提供结构化身份检查、Presenter 绑定和 report command。几何/身份纯策略以及 Scene/Surface 只读 probe 的独立编译有实际价值。原生对象的 mutation 与 observation 分离方向应保留。

### 尚存的耦合

**A. Router 是集中存储者，但不是唯一写入入口。** `MFSmallWindowRouter.h` 暴露 readonly `NSMutableDictionary/NSMutableArray`，调用方仍可修改内容；大量状态属性可公开写入。Service `891-1052` 直接返回队列/map，并把 setter 透传到 Router。readonly 指针不等于不可变集合，更不等于事务只能通过 owner 命令执行。

**B. Context 是共享可变状态，Service 仍大量直接写入。** 静态正则在生产 Service `.inc` 中找到 258 处 `self.context.x =` 或 `worker.context.x =` 形式的赋值；该值不是运行时写入次数，也不包含所有赋值语法。`MFSmallWindowWorker.m:54-64` 还保留公开 Coordinator/Presenter setter，能够绕过 Execution 的显式替换入口。因此不能描述成“所有状态变更都已迁移到 WorkerExecution”。

**C. `.inc` 降低单文件阅读压力，没有隔离同一对象的私有方法和状态。** `MFSmallWindowService.m:1156-1175` 将 20 个切片包含在同一实现中。14,241 行聚合实现仍决定打开、关闭、角色轮换、通知、锁屏恢复和 Workspace 交接。优化应迁移明确的命令及其状态机，而不是继续切文件。

**D. Core 不是纯业务层。** `MFSmallWindowSessionContext.h:1-8` 直接依赖 UIKit 和 Service 下的 Environment；`MFSmallWindowServiceSupport.h` 依赖具体 ShellPresenter。Coordinator 依赖 Scene/Presenting 协议本身可以是合理抽象，但具体 UI/环境反向依赖需要单独处理。应把稳定值类型/协议放到中立 contracts 层，不宜只移动目录来制造“分层完成”。

**E. SmallWindow 与 QuickReply 有双向编译依赖。** Shell/WorkerExecution/通知入口直接引用 Dock/Transport；反向 `MFQuickSessionDockView.m` 引用 SmallWindow 的 AccessoryLayout。前者含必要业务协作，后者主要是共享布局位置不合理。建议用中立 UI layout contract 加窄 Dock hosting/event 接口解开，而不是让两个模块共享更多单例。

**F. 还有几个独立的高复杂度核心。** 当前 Provider 7,373 行、ShellPresenter 5,638 行、OwnerHandoffController 5,479 行、PlatformTransport 3,073 行。行数不是错误证明，但这些文件同时涉及资源生命周期、异步回调和私有 ABI，必须按状态所有权/取消合同拆分，不能只按函数数量机械拆类。

## 4. 重复逻辑与风险清单

优先级表示后续工作顺序，不表示本轮已复现线上故障。P1 为优先处理的合同/验证风险，P2 为条件性风险和维护成本。

| 编号 | 类型 / 优先级 | 源码证据和影响 | 优化及验收 |
| --- | --- | --- | --- |
| R1 | 边界缺口 / P1 | Router/Context 的公开可变状态、Service 透传以及 Worker setter，使身份检查可被旁路；已有唯一存储不等于单写入者 | 先封装 retained task 与队列，再封装 transition command；外部只取不可变 snapshot。测试旧 callback、替代请求、取消和重复完成 |
| R2 | 实际重复 / P2 | `Service+Close.inc:110-113,241-242,290-291` 对 self/root 的 retained map 重复 remove；`Service.m:899-903` 证明它们指向同一 Router map | 提供 exact take/retain/remove API，携带 record/generation；不把 WorkspaceFull retained 与普通关闭统一清空 |
| R3 | 策略分歧 / P1 | 通用 host selector 拒绝多 key/fallback；QQ passive `103-128` 不筛 Scene active，按枚举先取；GlobalDock `50-80` 优先 tabWindow，否则可能按首个 Scene fallback | 共用候选枚举和身份校验，保留指定导航容器的特有选择；不能用全局 chooser 盲替 tab 所属 window。验收多 Scene、后台 key、modal、host replacement |
| R4 | 发布验证混杂 / P1 | `tests/run.sh:569-579` 同时编译旧/新 Transport；production source test 仍引用旧 profile；旧 profile 仍在 layout | 标注并分离 current、legacy、ABI experiment 测试；增加 target/profile/endpoint 一致性检查。不能靠删除断言制造通过 |
| R5 | 条件性生命周期风险 / P2 | `Router.m:69-88` detach 的异步清理在 weak Router 已消失时提前 return，Worker↔Service 强环可能未解；`122-139` invalidateAll 的处理不同 | 在“不再注册于现有 Router 且 facade 仍相同”时解除绑定。先补 Router 释放、同 Worker 重注册、同 bundle 新 Worker、迟到清理的行为测试；本轮未做泄漏复现，常驻 root 下未证明可触发 |
| R6 | 重复状态 / P2 | `Worker.m:76-89` 同步维护 Worker 和 Context 两份 callbackGeneration；当前调用集中走 advance，未发现已发生漂移 | 保留一个可写来源，另一处派生读取；迁移前锁住 generation 一致性和旧回调拒绝，不删除必要的阶段 generation |
| R7 | 诊断与控制耦合 / P2 | `MFCameraAccessState.m:31-48` 内存已发布，但去重 `last` 仅文件写成功才推进；生产 readState 只走 IPC | 分离控制 scope 去重与诊断落盘重试；文件失败不应反复推进同一控制 scope。主线程同步写文件属事件路径，不是已证明的逐帧卡顿 |
| R8 | 构建证据口径 / P2 | `generate_build_identity.py:6-13` 对后缀匹配文件做摘要，不按 Makefile/include 可达集合；包含未编译旧源码，脚本自身也不在其后缀集合中 | 当前称“脚本口径输入摘要”，不要称精确生产代码摘要。后续输出规范化 target manifest，并单列生成器/工具链身份 |

### 不应合并的“相似逻辑”

微信/QQ 的 live-v2 与抖音 legacy Store，平台原生 ABI，notification challenge 与普通 Dock selection，Surface ready 与 Workspace owner，首次冷启动与已有 Scene 接管，都有不同权威和失败语义。它们不是发现同名字段就应合并的重复。

可共享的是纯值校验、期限/代际令牌、候选枚举、限流去重设施、布局值类型；各阶段的业务前置条件、原生资源释放顺序和 authoritative-empty 判定必须继续由对应 owner 决定。暂不引入一个覆盖三平台和全部小窗阶段的通用状态机。

## 5. 业务场景核对与文档纠错

### 5.1 “只支持三个快捷 App”不是实际发现能力

`MFSmallWindowAppCatalog.m:161-178` 有微信、抖音、QQ 三项初始元数据，但 `MFSmallWindowQuickItemProvider.m:233-438` 使用 `LSApplicationWorkspace` 枚举安装应用，并结合 SpringBoard icon 过滤可见项；MorePanel 调用此 provider。因此不能从 seed 数量推断“更多面板只支持三个 App”。

默认 quick items 为空是 `AppCatalog.m:248-250` 明确设计，且 Launcher 固定添加“更多”入口。需要评估的是首次使用引导、发现失败提示、历史 snapshot 展示和卸载后的快捷项失效反馈，而不是再实现一套已经存在的应用发现器。Provider 发现失败/空结果会保留上一 snapshot（`416-430`）；保留不等于证明其中每个 App 仍已安装，执行时仍应核对可用性。

### 5.2 QuickReply 实际是“会话快捷进入”，不是独立消息发送器

当前公开 Transport API 是 publication、selection、lookup、activation、unread 和取消，没有输入文本并发送消息的业务入口。用户在原生 App Surface 内完成回复。建议用户说明称为“会话 Dock / 原生会话快捷回复入口”；不要为满足旧名称而另外拼装未经验证的发送接口。

`processGeneration` 在微信 Producer/QQ-抖音 Runtime 初始化时生成 UUID（`MFWeChatLiveDisplayProducer.m:133-145`、`MFPlatformQuickReplyRuntime.m:1768`）。它不能表达同进程注销再登录。当前单账号合同应明确；若产品要求账号切换，先设计 account epoch 变化时清 publication、pending command、selection 和 account-scoped preferences，再考虑账号并存。账号隔离不能靠改一个字段名完成。

### 5.3 空列表、头像未就绪和路由失败必须区别对待

保留当前平台差异：微信 metadata-only membership 与头像展示 readiness 分离；抖音未完成 full-load 的空值不能清除已确认成员；同代重试失败不能提升为 final-full。产品界面/诊断应区分“加载中、暂不可用、已确认空集合、被过滤、目标失效”，而不是统一显示空 Dock。

通知链路也应继续区分已受理、窗口已提交、目标会话已到达。建议用现有 request outcome 的结构化原因做用户可见的可恢复反馈；不要在激活失败后宣称“回复成功”，也不要无条件重新触发原生通知造成双导航。本轮不声称所有失败分支均已完成 UX 验收。

### 5.4 弹幕链路需要纠正进程与方向

真实方向是 **SpringBoard BBServer → MFBarrageEventBridge/Runtime server → IPC 拉取 → 前台 App MFForegroundBarrageClient → MFBarrageController → 该 App 现有 window**。Scene publisher 是反向几何上报链路，通知小窗控制器是 BBServer 观察的另一个消费者，不在弹幕渲染下游。

`MFBarrageEventBridge.m` 是薄 facade，实际 bridge 队列在 `Runtime/MFInterprocessBridgeCore.m`。SpringBoard 决定系统全屏资格，App 内 Controller 决定 UIKit host 与展示；不能写成 SpringBoard 枚举远端 App 的 UIWindow 来渲染。来源四平台与展示宿主集合也是两回事。依据：`Tweak.xm:125-141,185-190`、`MFForegroundBarrageClient.m:50-94`。

### 5.5 文档与测试证据的具体纠错

旧 living pages 混用 340 标题、341 control 值、340 构建、334 设备回执。本轮将当前源码、历史产物和当前验证分栏；341 不能继承 340 的“同候选包已验证”身份。

微信 V2 profile **不是未测试**：`tests/run.sh:230` 调用 `MFWeChatLiveDisplay234SourceTests.sh`，后者 `15,35-38` 断言 V2 profile 的 exact App 和 endpoint。正确结论是：已有 V2 静态覆盖，但仍混有旧 profile/source assertions，且静态检查不能证明设备 sandbox 授权或端口可达。

## 6. 建议的实施顺序与退出条件

### 第一阶段：锁定证据和生产边界

本轮已更新文档；下一步建立由 Makefile/include/profile 导出的 current manifest，把旧实验测试保留但独立标记。当前离线 runner 不能简单整段删掉旧测试，因为混合编译可能还掩盖新目标的独立链接依赖。退出条件：新生产源可以按真实 target 集合独立编译/测试，旧 endpoint 不再被标为 current。

### 第二阶段：先收窄写入 API，再搬事务

从 retained task 和 pending queue 开始，用不可变 snapshot + exact command 替代裸可变集合；随后把 Context 的 Presenter/Coordinator/generation 写入收敛到明确入口。保持 UIKit mutation 单 owner。每次只迁移一种资源的所有权、取消和清理，不同时改私有 ABI、几何与通知语义。

退出条件：外部无法直接写对应集合/字段；同 bundle 替换、迟到完成、重复 close、close→reopen、lock→unlock、角色交换失败的行为测试保持通过。不能以“文件行数下降”作为退出条件。

### 第三阶段：按风险治理宿主和平台边界

提取共享 host candidate/result 和中立 layout contracts，保留源导航栈所属 window 的强身份约束。平台 pipeline 继续隔离，向上提供窄的 inventory/activation/unread 协议；只共享无状态值策略和传输设施。评估 Camera 控制状态与诊断写入解耦。

### 第四阶段：业务闭环和设备回归

| 场景 | 需要验收的结果 |
| --- | --- |
| 首次安装/恢复默认 → 更多 → 添加普通 App | 空快捷栏有可发现入口；安装应用枚举与失败状态可分辨 |
| A→B→C、Mini/Edge 槽位已占用、快速重复请求 | 角色计划、清理与提交一致，旧 callback 不覆盖新对象 |
| 横竖屏冷启动、已有 Scene、全屏缩小、键盘/Camera | Surface、输入、系统 owner 与物理几何分别正确 |
| 通知点击/下拉与 Dock 点击并发，激活失败/过期 | 不串会话、不双导航，窗口提交不冒充会话到达 |
| 微信/QQ/抖音加载中、头像缺失、已确认空、部分删除、重连 | 平台语义保留，无错误清空或陈旧 activation |
| 多 Scene、后台 key window、modal、host replacement | 不依赖枚举顺序，目标容器与当前 Scene 证据一致 |
| 同进程注销/换号 | 当前标注不支持；支持前必须验证 account epoch 失效闭环 |

设备验收应先确认实际待测包版本、SHA 和 loaded UUID，再执行矩阵。版本号相同也不能代替源码摘要和二进制身份一致。

## 7. 本轮交付边界

本轮交付的是源码依据、文档纠错、风险分级和迁移验收条件，不是上述重构已经落地的声明。生产代码保持不变，完整离线测试通过；私有 ABI、同候选打包与真机体验仍分别待验证。文档检查同时移除了索引中指向不存在的 `device-access/README.md` 的入口；历史日志位置仅保留在历史证据语境中。当前入口见 `ARCHITECTURE.md`、`BUSINESS-CONTRACTS.md`、`BASELINE.md`、`DEVELOPMENT.md`；日期审计是快照，不再承担未来唯一当前状态。
