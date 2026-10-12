# MeiFlow 开发计划

更新：2026-10-12。合并 2026-09-23 的 P0–P5 计划与 [2026-10-12 审查](AUDIT-2026-10-12-CODE-REVIEW.md) 的新发现。原则：每个包只改一条可验证的行为边界；架构迁移不与未验收的全屏视觉改动混在同一个包里。

## 当前状态

- 353 的全屏接收端预挂载已接入并通过离线测试，**尚缺同包实机录屏 + 日志验收**。
- Mini ↔ Lightweight 无黑场已获用户确认，作为所有后续改动的回归基线。
- 2026-10-12 执行了阶段 0 清理（删除死代码、合并 libSandy 加载与跨进程常量），工作树已不同于 353 包，尚未在 Mac 上构建和跑测试。

## 待办（按优先级）

| 编号 | 内容 | 来源 | 验收 |
| --- | --- | --- | --- |
| P0 | 353 原生全屏 → Mini / 轻量、轻量 → 全屏实机验收 | 353 发布记录 | 同包 loaded UUID；原生身份连续；逐帧无黑帧；输入正常；Mini↔轻量无回归 |
| P0 | 在 Mac 上验证 2026-10-12 清理：`sh tests/run.sh`、`sh build.sh FINALPACKAGE=1`，重点看 `MFSceneStateDeliveryTests`（libSandy 加载）与 `MFQuickReplyTransportBoundaryTests` | 审查 §11 | 全绿；新包 loaded UUID 与 source SHA 记录进 BASELINE |
| 已完成 | 死代码、旧 profile、不可达探针、开发采样、`MFMeiFlowBuild`；`MFConstants.h`、`MFSandboxProfile.h`、Dock 投影公共函数 | 审查 §11 | 待上一行验证 |
| P2 | 余下公共设施：`MFPrivateABI`（getter + hook）、函数体内 bundle id 字面量、`activationCount` | 审查 R2、R3、§11 | 先完成测试改造再做；行为测试不变 |
| P1 | 相机 scope 缓存 + Darwin 失效；热路径日志去重 | 审查 B1 | 非小窗 App 打开相机时 `mediaserverd` 不再发起 IPC |
| P1 | 弹幕隐私：遵循系统预览设置、录屏 / 投屏时隐藏、开放显示格式 | 审查 B4b | 隐藏预览时只显示 App 名；`UIScreen.isCaptured` 时不绘制正文 |
| P1 | 重置文案或清理范围与诊断报告对齐；确认文案注明会结束三款 App | 审查 B2 | 文案与实际删除项一致 |
| P2 | 测试改造：删除失效脚本，接入或删除孤立脚本，用行为测试替换 grep 测试 | 审查 §1.5、BASELINE | 每个测试标注执行层级；`run.sh` 覆盖全部保留脚本 |
| P2 | Router `detachWorker:` 在 Router 先释放时的引用环；retained map 带身份的 take / remove 接口 | 2026-09-23 审查 A05 / A06 | Router 先释放、同 bundle 重注册、迟到 close、WorkspaceFull retained 均有用例 |
| P3 | 拆 `MFSmallWindowService`：worker 模式独立为 `MFSmallWindowBundleSession`，删除 `routerMode` / facade；Router 改命令接口；SessionRecord 不再持有运行时对象 | 审查 D1 | 每迁移一类事务一个包；三条回归路径（Mini↔轻量、全屏交接、普通关闭） |
| P3 | 拆 `MFSmallWindowEnvironment` 为系统适配 / 偏好 / 遮挡状态 | 审查 D2 | 只移动不改逻辑；Scene / Presentation / Core 不再 import Service |
| P4 | QuickReply：`MFConversationRouting` 协议收回通知会话逻辑；QQ / 抖音适配器拆类；抖音迁移 live-v2 + 假名并退役 Store；合并 QQ / 微信身份公共实现 | 审查 D3、D6、B3、R4–R7 | 三平台 Dock、通知下拉、黑名单回归；SpringBoard 不再落盘抖音原始标识 |
| P5 | 产品补齐：弹幕点击开窗、诊断用量提醒与按需启动、固定位数量、横屏位置恢复走 SpringBoard、按开关安装 App 内 hooks、`os_log` | 审查 B4–B10 | 各自的用户可见行为验收 |
| P5 | 业务空态：发现失败 / 旧快照、暂不可用 / 确认空 / 过滤空、卸载失效；多账号另立项 | 2026-09-23 计划 P5 | 用户提示与实际状态一致 |

## 不做

- 不把三平台原生 ABI 合成一个通用状态机。
- 不把 Mini ↔ 轻量、全屏交接、普通关闭合成一个事务。
- 不靠改 `.inc` 文件名或搬目录宣称解耦完成。
