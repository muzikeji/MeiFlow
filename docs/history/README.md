# MeiFlow 历史证据归档

本目录保存已完成候选的审计、验证、设备日志索引、ABI 取证和设计记录。文件中的版本、日志、设备和实现描述只回答“当时发生了什么”，不能作为当前源码或当前设备状态。当前项目入口见 [`../ARCHITECTURE.md`](../ARCHITECTURE.md)、[`../BUSINESS-CONTRACTS.md`](../BUSINESS-CONTRACTS.md)、[`../DEVELOPMENT.md`](../DEVELOPMENT.md)、[`../CONSTRAINTS.md`](../CONSTRAINTS.md) 和 [`../PITFALLS.md`](../PITFALLS.md)。

## 内容分组

- `AUDIT-*`：指定工作树的源码审计与受控复现；不表示后续候选仍有同一缺陷。
- `VALIDATION-*`：候选版本的源码、测试、构建或设备验证记录；对应 `.json` 是机器可读结果。
- `DEVICE-*`：设备操作和系统/ABI 证据索引；原始采集位于 `device-access/`（若仍存在）。
- `*-DESIGN.md`、`*-REFERENCE.md`、`*-DIAGNOSTICS.md`：已合并或已过期的设计、系统取证和专项参考。
- `*-result.md`：已完成实施结果的历史摘要。

归档文件保持原始候选和失败边界，不在此目录追加当前结论。若历史事实与当前源码冲突，以当前源码和当前入口文档为准。
