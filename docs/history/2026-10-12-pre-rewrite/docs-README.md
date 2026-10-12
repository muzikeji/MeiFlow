# MeiFlow 文档入口

核对日期：2026-09-23。当前唯一候选与证据状态见 [BASELINE](BASELINE.md)。文件存在、测试退出 0、包存在、设备已加载和业务通过不是同一层结论。

## 当前事实与计划

| 文档 | 内容 |
| --- | --- |
| [项目说明](../README.md) | 功能边界和阅读路径 |
| [BASELINE](BASELINE.md) | 当前版本、摘要、统计及验证范围 |
| [ARCHITECTURE](ARCHITECTURE.md) | 真实生产编译／运行接线与状态所有权 |
| [BUSINESS-CONTRACTS](BUSINESS-CONTRACTS.md) | 用户场景、能力限制与成功语义 |
| [DEVELOPMENT](DEVELOPMENT.md) | 当前风险、分阶段修改顺序与验收条件 |
| [ARCH353 审查](AUDIT-2026-09-23-ARCH353.md) | 代码依据、重复逻辑、受控复现和测试缺口 |
| [长期约束](CONSTRAINTS.md) | 跨候选持续有效的不变量，不替代实现事实 |
| [历史根因](PITFALLS.md) | 已知失败方向与禁止回退路线 |

模块入口：[SmallWindow](../SmallWindow/README.md)、[QuickReply](../QuickReply/README.md)、[Barrage](../Barrage/README.md)、[Diagnostics](../Diagnostics/README.md)。Runtime 的共享 IPC、生命周期、相机与原生路由在架构页中按责任说明，不能只按目录名视作纯底层。

## 发布与历史证据

当前交付记录：[353 接收端预挂载](RELEASE-0.8.8-353-PREPARED-RECEIVER.md)。前序取证包括 [352 原生动画策略](RELEASE-0.8.8-352-FULLSCREEN-NATIVE-ANIMATION.md)、[351 显示交接](RELEASE-0.8.8-351-SCENE-VISUAL-TRANSFER.md)、[CB9413E5 交接核对](AUDIT-2026-09-22-CB9413E5-SCENE-CONTINUITY.md)。这些记录保留当时版本和验收边界，不自动升级成 353 实机通过。

早期架构审查：[341 审查](AUDIT-2026-09-21-CODE-ARCHITECTURE.md)、[347 复核](ARCHITECTURE-REVIEW-0.8.8-347.md)。342／343 的并行诊断草稿见 [历史采集设计](DIAGNOSTIC-CAPTURE-2026-09-21.md)，不属于当前诊断部署方案。

本轮重写前的九份入口／模块文档完整保存在 [整理前快照](history/2026-09-23-pre-audit/)。快照中的相对链接以原文件位置解释，内部“当前”只代表整理前原文。其余历史资料仍在 [history](history/)；没有删除源码、测试、安装包或设备证据。

## 更新规则

修改构建或运行接线，更新架构；改变用户行为，更新业务合同；改变未完成状态，更新开发计划；生成候选，更新基线并新增一份发布记录。不要只在所有文件顶部追加版本段落。

审查统计用 [清单脚本](../tools/audit_current_architecture.py) 重算；当前目录清单不是运行时可达性。测试必须标明执行生产实现、编译真实代码片段、检查文本、还是只检查自建模型。当前文档引用先检查本地路径；历史记录保留，不作为新的成功证据。
