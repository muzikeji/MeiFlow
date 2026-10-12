# 历史快照：原 docs/README.md（2026-09-23 整理前）

保留整理前原文；相对链接以原位置解释。本文不作为当前导航或验证结论。

当前：[353 接收端预挂载、全屏视觉交接与验收](RELEASE-0.8.8-353-PREPARED-RECEIVER.md)。范围不包含已通过实测的 Mini ↔ Lightweight。

当前：[352：BF4E85E6 整屏闪黑、准确回全屏原生动画策略及实机对照](RELEASE-0.8.8-352-FULLSCREEN-NATIVE-ANIMATION.md)。历史报告中的推断不能替代本轮运行身份或逐帧验收。

当前：[351 Scene显示交接修补及定向实机验收](RELEASE-0.8.8-351-SCENE-VISUAL-TRANSFER.md)。原始问题核对：[CB9413E5](AUDIT-2026-09-22-CB9413E5-SCENE-CONTINUITY.md)。

当前：[350：471E0BE6 / 70E38F75 实机核对、局部位置恢复及启动诊断](RELEASE-0.8.8-350-PERSISTED-PLACEMENT-STARTUP.md)。历史版本记录不替代当前运行身份或设备验收。

当前入口：[349 横屏布局、冷启动连续性与双向交接测试](RELEASE-0.8.8-349-PRESENTATION-CONTINUITY.md)。已恢复代码读取，并核对 30F8C546 的设备基线；不是继续沿用先前连接不可用时的假设。以下旧发布记录保留其当时的验证范围。

当前入口：[348 安装与默认位置修复](RELEASE-0.8.8-348-INSTALL-DEFAULT-PLACEMENT.md)、[逐项架构复核与后续阶段](ARCHITECTURE-REVIEW-0.8.8-347.md)。347 的部署结果和默认间距问题已由新现场纠正；旧发布说明只代表原候选，不覆盖新证据。

最新实机日志及诊断修正来源：[44EDDEBE 采集报告核对](AUDIT-2026-09-21-142142-LOG.md)。其中的报告分类和多模块身份修正已纳入 346。

当前候选、验证范围及操作步骤：[0.8.8-346 诊断准确性修正](RELEASE-0.8.8-346-DIAGNOSTIC-ACCURACY.md)。RootHide 启动修复来自 [345](RELEASE-0.8.8-345-ROOTHIDE-STARTUP.md)，统一采集架构始于 [344](RELEASE-0.8.8-344-DIAGNOSTICS.md)；342/343 是历史草稿，不能覆盖当前入口。

项目文档按“当前事实”和“历史证据”分开。当前事实以源码、`Makefile`、`Tweak.xm`、[`BASELINE.md`](BASELINE.md) 和本页列出的入口为准；候选编号、设备日志和旧设计不会覆盖当前代码。

## 当前事实

历史 [342 诊断采集草稿](DIAGNOSTIC-CAPTURE-2026-09-21.md) 保留当时的并行实现和打包阻断，不代表当前 346 的实际接线。

| 文档 | 唯一职责 |
| --- | --- |
| [`../README.md`](../README.md) | 项目简介、快速阅读路径和验证边界 |
| [`BASELINE.md`](BASELINE.md) | 当前唯一基线、项目身份、证据标签和最新包记录 |
| [`ARCHITECTURE.md`](ARCHITECTURE.md) | 编译集合、注入进程、启动责任、IPC 拓扑、状态归属和调用链 |
| [`BUSINESS-CONTRACTS.md`](BUSINESS-CONTRACTS.md) | 小窗角色、通知、Dock、弹幕、取消和平台业务合同 |
| [`AUDIT-2026-09-21-CODE-ARCHITECTURE.md`](AUDIT-2026-09-21-CODE-ARCHITECTURE.md) | 本轮 341 源码核对快照：构建闭包统计、真实 mutation 边界、业务纠错、风险与验收条件 |
| [`CAMERA-BLACKSCREEN-2026-09-21.md`](CAMERA-BLACKSCREEN-2026-09-21.md) | 相机黑屏设备证据：主镜像 341、媒体后台判定、SSH 接入限制、第一轮操作与分阶段排查 |
| [`AUDIT-2026-09-20-CURRENT-CODE.md`](AUDIT-2026-09-20-CURRENT-CODE.md) | 9 月 20 日历史审计；入口发现、V2 测试口径和所有权完整性以 9 月 21 日核对修正为准 |
| [`DEVELOPMENT.md`](DEVELOPMENT.md) | 当前未闭环问题、优化顺序和证据边界 |
| [`AUDIT-2026-09-19-LANDSCAPE-COLD-MINI.md`](AUDIT-2026-09-19-LANDSCAPE-COLD-MINI.md) | 340 横屏原生 cold placeholder、Mini 上角修复、离线证据与设备复测边界 |
| [`AUDIT-2026-09-19-OFFLINE-STABILIZATION.md`](AUDIT-2026-09-19-OFFLINE-STABILIZATION.md) | 338 回归、339 源码修复、测试入口清理、包身份和设备待验证边界 |
| [`AUDIT-2026-09-18-SOURCE-ARCHITECTURE.md`](AUDIT-2026-09-18-SOURCE-ARCHITECTURE.md) | 338 ownership 完成时的源码架构、重复逻辑和业务偏差快照 |
| [`OWNERSHIP-MIGRATION-2026-09-18.md`](OWNERSHIP-MIGRATION-2026-09-18.md) | 335→338 ownership 迁移、包 SHA/UUID 和证据边界 |
| [`superpowers/plans/2026-09-19-meiflow-offline-bugfixes-plan.md`](superpowers/plans/2026-09-19-meiflow-offline-bugfixes-plan.md) | 339 离线 bugfix、覆盖补齐和发布计划 |
| [`superpowers/plans/2026-09-18-meiflow-runtime-boundaries-plan.md`](superpowers/plans/2026-09-18-meiflow-runtime-boundaries-plan.md) | 本轮运行时边界实施计划和验证任务 |
| [`superpowers/plans/2026-09-18-meiflow-full-ownership-migration-plan.md`](superpowers/plans/2026-09-18-meiflow-full-ownership-migration-plan.md) | 335→338 Hook/Shell/Router/Worker/Facade ownership 迁移计划与执行状态 |
| [`CONSTRAINTS.md`](CONSTRAINTS.md) | 跨候选持续有效的不变量 |
| [`PITFALLS.md`](PITFALLS.md) | 已确认的历史根因、禁止回退路线和诊断规则 |

模块入口：[`../SmallWindow/README.md`](../SmallWindow/README.md)、[`../QuickReply/README.md`](../QuickReply/README.md)、[`../Barrage/README.md`](../Barrage/README.md)。设置实现见 [`../prefs/`](../prefs/)，历史设备证据说明见 [`history/`](history/)；本地 device-access 资料不作为随本工作树提供的文档入口。

## 历史证据

已归档的 `AUDIT-*`、`VALIDATION-*`、`DEVICE-*`、旧设计/ABI 参考、机器结果和实施结果位于 [`history/`](history/)。根目录仍保留的日期审计由上表明确标注其候选职责。历史页保留候选身份、操作窗口和失败边界；它们不属于当前问题清单，也不证明当前候选已安装或通过设备验收。唯一设备、ABI 和失败证据继续保留。

## 维护规则

- 当前源码版本、脚本输入摘要、历史包、同候选 loaded UUID 和本轮测试分别记录；文档改动不虚构新构建或设备通过。
- 目录分层、include 可达、符号调用可达、对象存储归属、变更 API 封闭是不同指标。新增 `.inc`、readonly mutable 属性或新命名不能单独作为解耦完成证据。
- 测试文档必须指出当前 runner 中实际调用的检查。已有微信 V2 profile 静态断言，旧 profile/source 测试混杂仍需治理，不能把两者合写成“V2 未测试”。

- 修改生产接线后先更新 `ARCHITECTURE.md`，再更新受影响的业务合同或开发状态。
- 源码接线、focused tests、构建/验包、设备 E2E、私有 ABI 证据分别记录。
- 删除或归档历史文件前，用 `rg` 检查入站引用；若有唯一设备/ABI 证据，先并入历史索引再移动。
- 不把类名、旧注释、未编译文件或历史候选描述成当前入口。
