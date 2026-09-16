# QuickReply 与会话头像 Dock

QuickReply 在 SpringBoard 提供会话头像 Dock、固定/黑名单、未读状态和原生会话跳转。它没有文本编辑或消息发送入口。微信、QQ、抖音共享 Dock 外壳和值协议，但各自的 identity、inventory、unread、Store、空列表和 native route 保持隔离。

## 启动责任

| 进程 | 生产入口 | 责任 |
| --- | --- | --- |
| SpringBoard | `MFPlatformQuickReplyTransport startSpringBoardServerState` | 启动 QQ、微信、抖音三个独立 endpoint，维护 server state、mapping 和 Dock coordinator |
| 微信主 App | `MFWeChatQuickReplyProbe start` | 读取当前联系人/会话、发布 live-v2、未读和微信原生导航 |
| QQ 主 App | `MFPlatformQuickReplyRuntime start` 的 QQ 分支 | 读取 inventory、头像、未读、live-v2 和 C2C/group route |
| 抖音主 App | 同一 Runtime 的抖音分支 | current-prefix/final-full 会话发布、头像、未读和高层 transfer route |

通知扩展只安装各自 exact identity probe 后返回，不启动主 App 业务。抖音极速版当前只有 Barrage 来源，没有 QuickReply Dock 或会话导航。

## 状态和传输

`MFPlatformQuickReplyTransport.m` 为三平台分别维护端口、profile、generation、nonce、revision 和 pending command。QQ/微信使用 current-generation live-v2；抖音在自身 legacy Store 上维护 current-prefix/final-full。共享字段只表示值状态，不代表共享平台策略。

当前流程为：App 读取原生会话 → 完整 inventory/identity 校验 → publication → SpringBoard 生成当前 handle → notification lookup 或 Dock selection → 原生 activation → 页面 settle。身份匹配、原生调用发起和目标页面到达是三个独立结果；动画、头像存在或 ACK 单独不能证明会话已到达。

头像资料和 native membership 分离。无图成员可以保留在完整 publication 中并用于身份匹配，Dock 只投影可解码头像；raw zero、读取失败、重复或不完整枚举不会授权破坏性清理。当前每个 App 仅支持一个登录账号和一个 bundle Session，`processGeneration` 不等于账号代际。

## 平台边界

- 微信：`MFWeChatLiveDisplayProducer`、`MFWeChatSessionInventoryProbe` 和 `MFWeChatSourceRelativeRouter` 只读取微信私有对象并执行微信原生栈返回。
- QQ：`MFQQQuickReplyAdapter+Inventory.inc`、`MFQQAvatarProductionLoader.inc` 和 QQ route 分支分别验证 native UID、会话类型和 transfer binding。
- 抖音：`MFDouyinQuickReplyAdapter.inc` 仅接受当前可见且 identity 可证明的 model；prefix 用于快速显示，full 用于最终收敛和清理。

旧 `MFQuickReplyTransport`、旧 legacy observer 和账号 metadata probe 已退出生产编译；源文件存在不等于可达。完整架构和业务合同见 [`../docs/ARCHITECTURE.md`](../docs/ARCHITECTURE.md) 与 [`../docs/BUSINESS-CONTRACTS.md`](../docs/BUSINESS-CONTRACTS.md)。

```sh
sh tests/run.sh
```

离线测试和包检查不等于私有 ABI、跨进程 transport、原生路由、Back 返回或设备 Dock 视觉验收。历史候选资料统一在 [`../docs/history/`](../docs/history/)。
