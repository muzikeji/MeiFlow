# MeiFlow 真 App 小窗架构骨架

当前状态：只建立编译可验证的状态机和协议边界，不启用任何 `FBScene`、
`_UISceneLayerHostContainerView` 或 RunningBoard 私有调用。

MeiFlow 最低部署版本是 iOS 14.0。小窗私有接口必须按 iOS 14、15、16、17
分别做运行时能力探测；不以单个版本的类名或选择器替代兼容层。

## 边界

- `MFSmallWindowState`：定义 closed、opening、interactive、minimized、fullscreen 和 closing 及其合法转移。
- `MFSceneHosting`：未来由 SpringBoard 实现，只负责准备、托管、激活和释放真实 App Scene。
- `MFConversationConnector`：由微信、QQ、抖音等独立适配器实现，只提供最近会话与打开稳定会话 ID。
- 小窗外壳和头像条属于 SpringBoard UI，不得读取微信/QQ 数据库或包含应用私有类名。

## 启用门槛

1. 先在当前 iOS 17.1.1 真机用独立诊断包确认真实 Scene 获取和 host view 创建选择器。
2. 使用无聊天数据的测试 App 验证触摸、键盘、旋转、贴边和释放。
3. 确认关闭小窗后前台游戏的 Scene、画面比例和输入状态全部恢复。
4. 为 iOS 14 至 16 分别增加显式 adapter 和不可用回退，并在对应真机验证。
5. 上述验收通过后，才把真实 `MFSceneHosting` 实现编进主插件。
