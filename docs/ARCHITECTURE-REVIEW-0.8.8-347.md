# 347 实际架构复核与分阶段改动计划

日期2026-09-21。逐项复核用户引用的341审计；以当前 Makefile、过滤器、构造入口和源码为准。347先交付安装/默认间距/图标，不把后续重构计划描述为已实现。

## 当前架构的必要修正

```text
SpringBoard
  BBServer → 通知小窗入口 / 弹幕发布（并行消费者）
  SmallWindow Service → Router/Registry + bundle Worker/Context
                      → Scene/owner/lease → Coordinator/Presenter
  平台 Transport、Dock、Keyboard carrier、Camera scope

前台 App
  Scene/Lifecycle/Keyboard client；符合条件时 Barrage client → 已有 window
  微信 Probe/LiveDisplayProducer；QQ/抖音 Runtime + 各自 adapter
  通知扩展身份探测；Preferences不进入通用App客户端启动分支

mediaserverd ← MeiFlowCamera：媒体hook、当前Camera scope查询

Preferences诊断页 → 独立diagnostics IPC
  → root诊断服务meiflow-diagnostics → --stream / LoggingSupport
  → 原始日志、索引、报告、SHA → ZIP64导出
  生命周期由launchd服务策略管理，采集不是SpringBoard中的第二份状态
```

Preferences 的主 tweak 分派仍是图标窄分支，但设置 bundle 已有诊断客户端；不能再用“只负责图标”概括整个设置 bundle。独立诊断服务是344之后增加的第四个构建目标，与Camera注入目标是两回事。它不是远端后端服务。

## 当前生产集合

可复核命令：`python3 tools/audit_current_architecture.py`。

| 统计 | 当前值 |
| --- | --- |
| MeiFlow目标源文件 | 164 |
| Camera目标源文件 | 5 |
| Preferences目标源文件 | 12 |
| Diagnostics目标源文件 | 5 |
| 按路径去重的编译单元 | 176 |
| 本地引号include闭包 | 401个文件 / 107,142行 |
| Service切片 | 20个.inc / 含本体14,241行 |
| Service中self/worker.context直接赋值匹配 | 258处 |

唯一未解析的本地引用是构建时生成的 `MFBuildIdentity.generated.h`。静态闭包不是运行调用图或覆盖率。上述目标间共享源文件，因此四项不能直接相加作为唯一源数量。

本次另列出产品目录内21个未进入生产闭包的源文件、12,742行。此口径不包含tests/tools，与旧“44个源码文件”不完全同口径，不能声称已经删除或清理了23个文件。旧Transport、探测实验可能仍被测试使用，应先分类再清理。本轮仅增加可重复核对工具，没有完成current/legacy/experiment测试分组。

## 原清单逐项状态

| 原问题/能力 | 当前结论 | 代码依据/下一步 |
| --- | --- | --- |
| 单一Worker registry、派生FacadeLookup | 已实现，继续保留 | Router workersByBundle / serviceFacade派生查询，没有第二份持久映射 |
| Router只允许自己修改状态 | 尚未实现 | Router.h仍公开readonly NSMutableDictionary/NSMutableArray和可写状态；Service仍透传写入 |
| Worker执行入口校验 | 部分实现 | WorkerExecution存在，但Worker.m:54–64的setter仍直接写Context |
| callback generation单一写源 | 尚未实现 | Worker.m:76–89同时递增Worker/Context；未证明线上漂移 |
| Service按事务解耦 | 尚未实现 | 20个.inc仍是同一实现、共享私有状态；14241行/258赋值未变 |
| Core纯业务层、依赖单向 | 尚未实现 | Core/SessionContext.h引用UIKit/Environment；Core/ServiceSupport.h引用具体ShellPresenter |
| QuickReply/SmallWindow共享中立布局 | 尚未实现 | QuickSessionDockView.m仍引用SmallWindow/Geometry/AccessoryLayout.h。本轮只统一间距计算消费，不声称依赖方向已重构 |
| retained map重复清理 | 仍存在 | Service+Close.inc:110/112、241/242、290/291，两条访问路径实际同一map |
| 统一宿主候选与准入合同 | 部分实现 | 通用selector已结构化；QQ remote-notification passive仍自己枚举；GlobalDock保留tabWindow优先 |
| GlobalDock完全无前台校验 | 需要纠正该过度概括 | GlobalDockActivationCoordinator.m:265–284有foregroundSceneActive、tabWindow和navigation匹配的后置准入。不同chooser不等于完全没有校验，也未证明误路由 |
| 新旧Transport测试隔离 | 尚未实现 | tests/run.sh同一段仍链接旧MFQuickReplyTransport和新MFPlatformQuickReplyTransport |
| Camera控制去重与诊断落盘分离 | 尚未实现 | Runtime/MFCameraAccessState.m:41仍为if(written)last=scope；与新“统一日志采集器独立”不是同一个解耦问题 |
| Router detach释放风险 | 待行为验证后修复 | Router.m:69–88 weakSelf消失时直接return，invalidateAll不同；仍是条件性风险，非已复現的线上泄漏 |
| 通用安装应用发现 | 已实现 | MorePanel调用QuickItemProvider，后者枚举/过滤安装应用；三项AppCatalog种子不是白名单 |
| 发现失败、空数据、卸载项体验 | 仍需验收/补齐 | Provider保留旧快照，不能把展示历史项当作启动能力有效 |
| QuickReply独立文本发送 | 不属于现有实现 | 当前为头像Dock、未读、固定/黑名单和原生会话入口；消息输入发送由原生App完成 |
| 同进程换号隔离 | 尚未实现的新合同 | WeChatProducer:138、PlatformRuntime:1768的UUID表示进程，不表示账户；当前仍单账号 |
| 弹幕方向文档 | 已纠正且代码一致 | SB发布→IPC→前台App渲染；Scene/几何反向上报；通知小窗是并行分支 |
| 微信V2没有测试 | 该说法已纠正 | runner调用MFWeChatLiveDisplay234SourceTests，检查V2 profile；静态检查不等于手机沙箱授权 |
| 独立统一日志采集、无配额、身份校验 | 已实现，有345实机报告证据 | 347保留原始字节/ZIP64/多镜像身份和信息警告分类；不外推所有347业务已通过 |
| 快照保存context分支异常 | 仍待处理 | 44EDDEBE两次NSInvalidArgumentException后备用调用继续；不能把无同步异常当作落盘成功 |

## 后续批次：每次只验证一个责任边界

### 阶段0：先验收347，不混入核心重构

安装后确认服务身份及采集开关；两种主题图标；横屏两个方向、默认位置/自定义位置、头像点击和滚动、更多面板开合；横竖切换/回全屏和相机回归。每次ZIP记录明确操作，不仅搜索error关键字。首次346卸载阶段可能仍出现旧域提示，单独标记。

### 阶段1：校准证据、补齐失败与恢复测试

把构建清单、profile和测试归属标为current/legacy/ABI experiment，保留旧测试直到可替代。对快照分支补对象类型、异常原因和提交/完成区分，先证明有效路径合同再调换顺序。补Router释放、同bundle替换、重新注册、迟到清理回归。验收是“失败可复现、正确实现使其通过”，不是继续堆source grep断言。

### 阶段2：先封闭retained与生命周期，再封闭队列

retained task提供带bundle/Scene/session/generation身份的取用/保留/条件移除方法，外部只拿不可变快照；随后去重Close中的同map双删。禁止误清WorkspaceFull保留会话。Router detach只有在确认旧worker/旧facade时解除引用，不得清理已重注册对象。逐个批次测试A→B→C、关闭后二开、旧回调、取消和回全屏。

再分开迁移pending open/close与transition命令入口；每个入口有主线程、身份、代际和幂等约束。最后统一Worker/Context generation为单一可写源，并让Presenter/Coordinator替换都经WorkerExecution。不要在一次提交里同时改所有状态所有者。

Camera scope独立小批次：先把控制内存去重与诊断写盘重试分开，用写盘失败夹具证明不会重复推进控制generation；实机验证开启、关闭、锁屏、EdgeHidden撤销，不因相机已可用而贸然扩大放行范围。

### 阶段3：公共协议与事务边界

把稳定值类型/共享布局放到中立Runtime或Shared层，Core不依赖具体Presenter与上层Environment；优先前向声明/窄协议，不仅移动文件。统一宿主候选枚举和身份校验，保留GlobalDock所属tab/navigation window以及平台route的不同准入要求。然后按完整事务所有权从Service迁出代码，包含取消/资源归还/失败收束，不仅继续切.inc。

### 阶段4：业务体验与扩展合同

验证首次空快捷栏引导、加载中/确认空/不可用/旧快照标识、卸载失效和网络/进程重连；通知受理、小窗提交、目标会话到达分别记录。是否支持同进程换号由产品要求明确后再引入account epoch及所有publication/pending/selection/preferences失效，不能只加账号字段。三平台原生ABI、Store及空集合语义不机械合并。

每一批产出自己的版本、源码摘要和包SHA，实机记录实际loaded UUID。实现完成、离线通过、设备操作通过分栏记录；不以没有看到错误代替覆盖。
