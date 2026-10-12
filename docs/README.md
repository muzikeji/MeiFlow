# MeiFlow 文档入口

更新：2026-10-12。现行文档全部按实际代码重写；旧文档原文见 [2026-10-12 重写前快照](history/2026-10-12-pre-rewrite/)。

## 现行文档

| 文档 | 内容 |
| --- | --- |
| [项目说明](../README.md) | 是什么、目标、模块一览、维护命令 |
| [ARCHITECTURE](ARCHITECTURE.md) | 交付物、`%ctor` 分派、目录职责、IPC 端口表、持久化、SmallWindow / QuickReply 结构与主流程、依赖 |
| [BUSINESS-CONTRACTS](BUSINESS-CONTRACTS.md) | 用户能力、入口、设置键、规则与限制、隐私数据 |
| [2026-10-12 审查](AUDIT-2026-10-12-CODE-REVIEW.md) | 文档不符项、死代码、解耦、重复逻辑、业务偏差、分阶段优化 |
| [DEVELOPMENT](DEVELOPMENT.md) | 待办优先级与验收标准 |
| [BASELINE](BASELINE.md) | 版本、hash、构建与测试统计 |
| [CONSTRAINTS](CONSTRAINTS.md) | 跨版本长期约束 |
| [PITFALLS](PITFALLS.md) | 已知失败方向与禁止回退的路线 |

模块文档：[Runtime](../Runtime/README.md)、[SmallWindow](../SmallWindow/README.md)、[QuickReply](../QuickReply/README.md)、[Barrage](../Barrage/README.md)、[Diagnostics](../Diagnostics/README.md)、[prefs](../prefs/README.md)。

## 历史记录

`RELEASE-0.8.8-*`（344–353 各候选的交付记录）、`AUDIT-2026-09-*`、`ARCHITECTURE-REVIEW-0.8.8-347.md`、`CAMERA-BLACKSCREEN-2026-09-21.md`、`DIAGNOSTIC-CAPTURE-2026-09-21.md`、`OWNERSHIP-MIGRATION-2026-09-18.md`、`evidence/`、`history/` 保留当时的结论和证据，不代表当前代码。2026-09-23 的 [ARCH353 审查](AUDIT-2026-09-23-ARCH353.md) 中 A01–A06 等仍成立的条目已在新审查和开发计划中引用。

## 维护规则

1. 改构建或运行接线 → 更新 ARCHITECTURE；改用户可见行为或设置键 → 更新 BUSINESS-CONTRACTS；出新包 → 更新 BASELINE 并新增一份 `RELEASE-*`。
2. 引用代码用“文件 + 函数 / 方法名”，不写行号。
3. 文中的数量（文件数、行数、测试数）必须能用 BASELINE 或审查报告 §10 的命令复算。
4. 测试要标明层级：编译并执行真实代码 / 自建模型 / 源码文本检查。
