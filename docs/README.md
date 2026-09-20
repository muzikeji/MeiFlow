# MeiFlow 文档入口

项目文档按“当前事实”和“历史证据”分开。当前事实以源码、`Makefile`、`Tweak.xm`、[`BASELINE.md`](BASELINE.md) 和本页列出的入口为准；候选编号、设备日志和旧设计不会覆盖当前代码。

## 当前事实

| 文档 | 唯一职责 |
| --- | --- |
| [`../README.md`](../README.md) | 项目简介、快速阅读路径和验证边界 |
| [`BASELINE.md`](BASELINE.md) | 当前唯一基线、项目身份、证据标签和最新包记录 |
| [`ARCHITECTURE.md`](ARCHITECTURE.md) | 编译集合、注入进程、启动责任、IPC 拓扑、状态归属和调用链 |
| [`BUSINESS-CONTRACTS.md`](BUSINESS-CONTRACTS.md) | 小窗角色、通知、Dock、弹幕、取消和平台业务合同 |
| [`AUDIT-2026-09-20-CURRENT-CODE.md`](AUDIT-2026-09-20-CURRENT-CODE.md) | 当前工作树的源代码架构、重复逻辑、业务偏差、旧资源/测试错接和优化顺序 |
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

模块入口：[`../SmallWindow/README.md`](../SmallWindow/README.md)、[`../QuickReply/README.md`](../QuickReply/README.md)、[`../Barrage/README.md`](../Barrage/README.md)。设置和设备辅助包分别见 [`../prefs/`](../prefs/) 与 [`../device-access/README.md`](../device-access/README.md)。

## 历史证据

已归档的 `AUDIT-*`、`VALIDATION-*`、`DEVICE-*`、旧设计/ABI 参考、机器结果和实施结果位于 [`history/`](history/)。根目录仍保留的日期审计由上表明确标注其候选职责。历史页保留候选身份、操作窗口和失败边界；它们不属于当前问题清单，也不证明当前候选已安装或通过设备验收。唯一设备、ABI 和失败证据继续保留。

## 维护规则

- 修改生产接线后先更新 `ARCHITECTURE.md`，再更新受影响的业务合同或开发状态。
- 源码接线、focused tests、构建/验包、设备 E2E、私有 ABI 证据分别记录。
- 删除或归档历史文件前，用 `rg` 检查入站引用；若有唯一设备/ABI 证据，先并入历史索引再移动。
- 不把类名、旧注释、未编译文件或历史候选描述成当前入口。
