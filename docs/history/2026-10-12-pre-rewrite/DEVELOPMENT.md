# MeiFlow 当前开发状态

核对日期：2026-09-23。唯一版本、包身份和验证边界见 [BASELINE](BASELINE.md)。本轮是代码审查与文档更新，不是新的生产修补版本。

## 当前结论

353 的全屏接收端预挂载、内容授权与刷新节奏观察已接入并有离线验证；尚未收到本轮同候选设备通过证据。用户确认 Mini ↔ Lightweight 无黑场，应维持该路径而非重新设计。相机、位置、图标等用户已反馈正常的项目不重新列为本轮故障。

架构上已完成单一 Worker registry、派生 facade、局部 WorkerExecution、纯策略与若干独立 probe、独立诊断服务。可变状态写权限、整笔事务责任、共享 host 合同与测试生产集合尚未完全收敛。

## 分阶段计划

| 阶段 | 改动范围 | 验收门槛 |
| --- | --- | --- |
| P0 全屏边界 | 仅验收 353 原生全屏→Mini/轻量、轻量→全屏 | 同包 loaded UUID、原生身份连续、逐帧画面及输入；Mini↔轻量无新增回归 |
| P1 测试/清单 | current/legacy/experiment 明确分类；真实调用测试替代自建文本样本；消除同名框架类夹具 | 生产集合独立可编译；旧测试通过不再冒充当前能力；每项写明证据层级 |
| P2 retained/生命周期 | 收敛准确保留、读取、失效、移除；修 Router 释放条件性保留 | Router 存在/先释放、重注册、同 bundle 新 Worker、迟到 close、WorkspaceFull retained 均验证 |
| P3 队列/状态写权限 | 先 open/close/pending/transition 命令化，再统一 callbackGeneration 写源 | 外部只读快照；A→B→C、重复关闭、取消后替换、不同时序失败均不污染新代 |
| P4 事务/协议迁移 | 以完整 acquire→activate→commit→cancel→cleanup 单元迁出 Service；整理中立值类型与 host 候选 | 不增加第二份状态；不依赖枚举顺序；保留平台原生差异和完整清理责任 |
| P5 业务体验 | 发现失败/旧快照、暂不可用/确认空/过滤空、卸载失效、重连；账号能力另行立项 | 用户提示与实际状态一致；不以 AppWindow 冒充 ConversationWindow 或消息发送 |

## 已确认的代码债务

- Router 60 属性、Context 98 属性，公开可变集合与透传 setters 仍存在；存储集中不等于变更权集中。
- Service 本体与 20 切片仍共享私有状态；Worker Presenter/Coordinator setters 可绕过 Execution 集成入口。
- Worker/Context 双份 callbackGeneration 维护；当前未发现已发生的线上代际漂移，不按缺陷已复现描述。
- 同一 retained map 的 self/root 重复清理仍存在；不能删除掉准确 WorkspaceFull 保留责任。
- Camera 内存发布已用于 IPC，但 last-scope 去重仍取决于写文件成功；单独做写盘失败与撤销回归后再解耦。
- Core/Service/UI 和 QuickReply/SmallWindow 存在反向依赖，应先抽值合同，不只是搬文件。

## 本轮新增证据与待验证风险

Router `detachWorker:` 在 Router 已释放时直接返回，受控执行实际方法复现 Worker↔facade 保留；普通移除和同 bundle 替换对照不会保留。该问题不能被称为已确认 SpringBoard 常驻场景泄漏。见 [审查见证](evidence/ARCH353-router-lifetime.sh)。

Prepared provider 没有实现可选 `cancelPreparationWithCompletion:`，Registry 使用有界 waiter 和身份/代际校验。需补“取消发生于预挂载前、挂载后激活前、原生回调后、新请求替代”整链行为测试；当前不能把拒绝迟到回调等同于已撤销原生操作，也不能宣称无限等待已发生。

VisualMonitor353 离线脚本出现 `CADisplayLink` 同名框架类警告；WorkerExecution fixture 只读自建文本。它们都是测试可信度问题，不代表设备故障。下一批先修测试边界并保留原结论来源，不直接改设备时序。

每阶段只做一个可验证行为边界，不将架构迁移与未验收的全屏视觉改动堆入一个包。完整依据见 [ARCH353 审查](AUDIT-2026-09-23-ARCH353.md)。
