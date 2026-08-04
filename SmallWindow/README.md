# MeiFlow 真 App 小窗模块

当前状态（0.4.1）：已经建立请求模型、可清理的协调器、运行时能力快照和
SpringBoard 只读探针；仍不启用任何 `FBScene`、
`_UISceneLayerHostContainerView` 或 RunningBoard 私有调用。

MeiFlow 最低部署版本是 iOS 14.0。小窗私有接口必须按 iOS 14、15、16、17
分别做运行时能力探测；不以单个版本的类名或选择器替代兼容层。

## 边界

- `MFSmallWindowState`：定义 closed、opening、interactive、minimized、fullscreen 和 closing 及其合法转移。
- `MFSmallWindowRequest`：统一弹幕、通知按钮、边缘手势和设置测试入口，只携带稳定标识。
- `MFSmallWindowCoordinator`：串行化单个小窗的准备、激活、失败回收、关闭和状态转移。
- `MFSmallWindowPresenting`：隔离 Flyme 外壳；host view 挂载成功后 coordinator 才激活 Scene。
- `MFSceneHosting`：未来由 SpringBoard 实现，只负责准备、托管、激活和释放真实 App Scene。
- `MFSmallWindowRuntimeCapabilities`：只读取类、selector 和 type encoding，形成当前系统能力快照。
- `MFSmallWindowRuntimeProbe`：SpringBoard 每次加载只执行一次，只写不含用户数据的能力日志。
- `MFConversationConnector`：由微信、QQ、抖音等独立适配器实现，只提供最近会话与打开稳定会话 ID。
- 小窗外壳和头像条属于 SpringBoard UI，不得读取微信/QQ 数据库或包含应用私有类名。

0.4.1 的探针在 SpringBoard 启动 3 秒后执行，并明确禁止：实例化私有类、调用私有 selector、创建小窗
`UIWindow`、改变 App scene 前后台状态、申请 RunningBoard assertion。探针结果只用于选择
下一版真机原型的 adapter。

## 启用门槛

1. 先在当前 iOS 17.1.1 真机确认真实 Scene 获取和 host view 创建类、selector 及 ABI。
2. 使用无聊天数据的测试 App 验证触摸、键盘、旋转、贴边和释放。
3. 确认关闭小窗后前台游戏的 Scene、画面比例和输入状态全部恢复。
4. 为 iOS 14 至 16 分别增加显式 adapter 和不可用回退，并在对应真机验证。
5. 上述验收通过后，才把真实 `MFSceneHosting` 实现编进主插件。
