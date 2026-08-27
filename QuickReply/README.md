# QuickReply 与头像 Dock

QuickReply 采用“公共值合同 + 平台独立 ABI”。微信、QQ、抖音可以共享 transport、Store、
Dock projection、头像队列、未读状态和 ACK 生命周期，但不得共享未经各自设备验证的
selector、offset、模型类型或原生导航。

## 公共层

| 组件 | 职责 |
| --- | --- |
| `MFQuickReplyPlatform` | 三平台唯一 bundle→平台映射和 adapter 生命周期协议 |
| `MFQuickReplyTransport` | 微信进程与 SpringBoard 的值 transport |
| `MFPlatformQuickReplyTransport` | QQ/抖音 generation/snapshot/ACK transport |
| `MFQuickReplySpringBoardStore` | 有界 value snapshot、排序、固定、黑名单 |
| `MFQuickSessionDockCoordinator/View` | 五槽 Dock 与 opaque-handle 选择 |
| `MFQuickReplyAvatarPipeline` | QQ/抖音共用队列/并发/补齐状态；具体 getter 归 adapter |
| `MFQuickReplyUnreadPipeline` | 公共未读 delta 状态机；事件入口归 adapter |
| `MFQuickReplyActivationPipeline` | 公共 pending/sequence/ACK 生命周期；导航归 adapter |
| `MFConversationDiagnosticBridge` | 只暴露进程临时指纹，不暴露通用 Runtime port |

## 平台层

### 微信

微信保持独立组件：`MFWeChatQuickReplyProbe`、`MFWeChatConversationAdapter`、
`MFWeChatExistingSurfaceConnector`、Inventory、Unread、Avatar 和 OneShot Activation。微信
对象和 selector 不进入 QQ/抖音 adapter。

### QQ

`MFQQQuickReplyAdapter+Topology.inc` 与 `MFQQQuickReplyAdapter+Inventory.inc` 只包含 QQ
精确版本 ABI。QQ 的 peerUid/peerUin、cell avatar、列表 part、联系人 service 和激活入口不得
由抖音/微信调用。

### 抖音

`MFDouyinQuickReplyAdapter+Selection.inc` 与 `MFDouyinQuickReplyAdapter.inc` 只包含抖音
精确版本 ABI。已验收的 high-level global transfer 和 return/compaction transaction 不能复制
给微信或 QQ。

## Runtime facade

`MFPlatformQuickReplyRuntime` 只在当前进程选择 QQ 或抖音 adapter，并拥有公共 session
publication/pipeline state。它不是“QQ+抖音联合 adapter”。平台名称来自
`MFQuickReplyPlatform`，具体私有 ABI 仍由相应 adapter 切片负责。

现有 adapter 切片暂与 Runtime 位于同一 translation unit，以保持已验收 hook IMP、file-static
offset 和调用顺序。进一步对象化必须为 QQ、抖音分别做真机 ABI 回归，不能只靠离线编译。

## 安全边界

- 进程间只传 property-list-safe 值；
- 不传原生对象或指针；
- 不传联系人名称、消息正文或 URL；
- 头像有大小上限，Store 和 transport 均有 generation/nonce/TTL；
- opaque handle 只在当前进程 generation 内有效；
- 激活 ACK 必须在目标页面/身份 settle 后返回；
- 平台版本门失败时 fail-closed，不尝试相似 selector。
