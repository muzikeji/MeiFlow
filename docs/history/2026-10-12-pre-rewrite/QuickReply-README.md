# QuickReply 与会话头像 Dock

核对日期：2026-09-23。当前提供微信、QQ、抖音的原生会话快捷入口、头像、未读、固定与黑名单；没有独立编辑或发送消息 API。

## 生产分派

微信由 `MFWeChatQuickReplyProbe` 启动独立的 inventory/LiveDisplayProducer/原生路由。QQ和抖音由 `MFPlatformQuickReplyRuntime` 按平台分派 adapter，不能互换原生 class/selector/空集合解释。

三平台共用 `MFPlatformQuickReplyTransport` 设施，但端口和状态隔离。微信与QQ采用 live-v2，抖音保留专属 Store／prefix/final-full 合同；界面同样显示头像不表示数据协议完全相同。

通知扩展只执行精确身份 probe 后返回，不启动完整 App runtime。SpringBoard 的通知身份匹配、窗口提交和原生会话 settle/ACK 是不同阶段。

## 关键业务约束

native membership 与头像可用性分开。未知、读取失败、部分 prefix、确认空、过滤空不能用同一个空数组随意清理。Dock 顺序按黑名单、一个固定项、其余原生顺序处理，不按点击数或未读隐式重排。

processGeneration 由进程启动时 UUID 表达，不处理同进程换号。当前单账号与每 bundle 一条小窗记录的边界应显式告知，不把 opaque handle 当跨账号/重启永久标识。

`MFSceneHostSelection` 已被通用 visible-surface 等路径使用；QQ passive chooser、GlobalDock 仍有自己的候选策略。GlobalDock 后续有前台与 tab/navigation-window 验证，统一时不得删除这些平台约束。

## 构建与测试的差别

当前 runtime 包含 8 个 `.inc`，合计 7,519 行，仍属于同一个实现。应共享纯值、身份与传输基础设施，不将各平台原生路由塞进一个万能状态机。

旧 `MFQuickReplyTransport.m` 不在生产闭包，但 `tests/run.sh:582` 仍编译它；微信 V2 profile 静态测试确实由 runner 调用。既不能称旧链路仍是生产，也不能说 V2 完全未测试。需给 current/legacy/experiment 独立标签，且静态检查不证明设备授权/原生 ABI 可用。

完整依据：[架构](../docs/ARCHITECTURE.md)、[业务合同](../docs/BUSINESS-CONTRACTS.md)、[审查与计划](../docs/AUDIT-2026-09-23-ARCH353.md)。
