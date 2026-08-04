# MeiFlow 魅族小窗需求基线

更新时间：2026-08-03
当前实现基线：0.4.1
真机基线：iPhone 15 Pro / iOS 17.1.1 / Relaxin RootHide / arm64e

本文只记录已经从用户需求、魅族官方页面和当前项目代码确认的内容。视觉尺寸、
私有类名或系统行为没有证据时，明确标记为待验证，不用猜测补齐。

## 1. 产品目标

MeiFlow 的小窗必须托管目标 App 的真实可交互 Scene。用户看到并操作的是官方微信、
QQ 或抖音页面，不是根据通知标题和正文仿制出来的聊天卡片。

UI、动画与交互参考 Flyme 7/8；iOS 侧使用 SpringBoard scene hosting、受控 IPC 和
按应用拆分的 connector。当前已验证的弹幕渲染继续保留在前台 App 的已有 key window，
不得因小窗开发退回旧的 SpringBoard 横屏窗口旋转方案。

## 2. 魅族官方资料确认的交互

### Flyme 7

官方页面将能力描述为“气泡通知 + 小窗模式”：

- 全屏沉浸场景中的微信、QQ、钉钉、TIM 通知以气泡出现。
- 非全屏场景的浮动通知底部提供“小窗打开”。
- 用户可在当前页面打开小窗查看和回复消息。

来源：[Flyme 7 官方页面](https://www.flyme.com/flyme7/)

### Flyme 8

官方页面确认三项与本项目直接相关的行为：

- 屏幕边缘向内滑，主动选择应用并以小窗形态打开。
- “平行小窗”用于在不离开当前阅读/游戏节奏的情况下回复微信。
- 小窗底部可以切换聊天窗口，多个联系人来通知时不必在不同完整页面之间反复跳转。

来源：[Flyme 8 官方页面](https://www.flyme.com/flyme8/index.html)

### 官方素材可确认的 UI

Flyme 8 官方 `notify_wechat@2x` 素材显示：

- 小窗下部保留真实聊天输入区。
- 输入区下方有一行圆形操作/联系人气泡。
- 最左侧是展开或全屏类控制，其后示例画面展示 5 个联系人头像。
- 5 个头像只是该官方演示画面的可见数量，不能据此认定 Flyme 内部存在硬编码上限。

官方素材：
[notify_wechat@2x](https://www-res.flyme.cn/resources/flymeos/v4/flyme8/_next/static/images/views/window/img/notify_wechat@2x-bda7e4145532821ec01b687b4d2f0270.png)

MeiFlow 的产品决定是首屏显示最多 5 个最近联系人，更多联系人进入溢出列表；这一点是
MeiFlow 的设计，不冒充 Flyme 的内部限制。

## 3. 必须实现的入口

按风险从低到高实施：

1. 设置页“测试小窗”：只用于 Scene host 原型验收，不携带聊天数据。
2. 普通通知的“小窗打开”：SpringBoard 内直接形成统一小窗请求。
3. 点击横屏弹幕：前台 App 通过受控命令 IPC 通知 SpringBoard。
4. 屏幕边缘向内滑：显示允许进入小窗的应用选择器。

首个真 Scene 原型只允许测试 App；微信入口要等触摸、键盘、旋转、保活和清理全部通过。

## 4. 小窗交互需求

- 同一时刻只允许一个可交互小窗。
- 支持打开、拖动、缩放、最小化、恢复、全屏和关闭。
- 小窗内滚动、点击、文本输入和系统键盘必须实际可用。
- 小窗不能修改原前台游戏 window 的 frame、root controller、方向或画面比例。
- 关闭后必须恢复目标 App 原 scene 状态、撤销 assertion、移除 host view 和外壳。
- 用户切回桌面、锁屏、目标 App 退出或 Scene 失效时必须自动清理。
- 私有能力缺失或准备失败时保留当前界面，不自动执行未经用户确认的全屏跳转。

## 5. 微信会话气泡需求

- 始终只托管一个微信 Scene，不为每位联系人创建一个微信实例或一个 scene。
- 底部联系人气泡由 SpringBoard 小窗外壳绘制。
- 微信 connector 在微信进程内提供稳定会话 ID、头像和打开指定会话能力。
- 点击头像后，通过 IPC 让同一个微信 Scene 导航到目标会话。
- 首屏最多 5 个头像；更多联系人进入展开列表。
- 当前联系人有选中态，其他未读联系人有轻量未读标记。
- 系统通知无法稳定提供真实会话 ID 或头像时，不允许根据联系人标题猜数据库键。

微信 8.0.75 的类名、selector、会话 ID 和头像入口必须以当前设备运行时诊断为准。

## 6. 多应用扩展

公共小窗模块只认识：bundle ID、稳定会话 ID、头像数据引用和能力标志，不包含任何应用私有类名。

- `MFWeChatConnector`：微信会话查询、头像和导航。
- `MFQQConnector`：QQ 独立实现，不复用微信私有调用。
- `MFAwemeConnector`：抖音私信能力独立评估；若缺少稳定会话导航，只提供 App 小窗，不伪造会话切换。

## 7. 权限与参考边界

- 通知继续读取 iOS 已投递给 BulletinBoard 的对象，不模拟微信/QQ 通知权限。
- SpringBoard 托管真实 App Scene；应用 connector 只注入对应 App。
- libSandy 只开放明确的 Mach lookup；不能以 `AllowedProcesses = *` 作为最终发布策略。
- 电话助手、灵动通知、O2 Pro 只用于研究进程过滤器、entitlement、沙箱与 IPC 边界。
- 可研究无明确许可证开源项目的调用结构和运行时探测方法，但不复制代码。

## 8. 当前未确认、禁止猜测的细节

- iOS 17.1.1 上获取微信现有 `FBScene` 的最终调用链。
- `_UISceneLayerHostContainerView` 当前设备可用 initializer 的真实 ABI。
- 键盘 layer 是否需要单独 host，以及焦点转移顺序。
- RunningBoard assertion 的最小 attribute 集合和释放顺序。
- Flyme 小窗精确圆角、阴影、初始比例、贴边阈值和每段动画时长。
- 微信 8.0.75 的会话导航私有类和 selector。

这些项目必须由真机探针或可核对的官方素材补齐，再进入稳定链路。

## 9. 分阶段验收

### SW-0：只读能力探针（0.4.1）

- SpringBoard 和游戏 PID 均稳定。
- 日志只报告类、selector、type encoding 和能力汇总。
- 不创建小窗，不改变任何 App scene 状态。

### SW-1：测试 App 真 Scene

- 真实 App 画面出现在 SpringBoard 小窗宿主中。
- 点击、滚动、键盘、旋转全部可用。
- 前台游戏画面比例、触摸和 PID 不变化。
- 关闭后无残留 host view、foreground 标记或 assertion。

### SW-2：微信基础小窗

- 微信真实页面可在小窗内完整交互和回复。
- 首版只打开微信当前/默认页面，不猜会话导航。

### SW-3：微信 connector 与会话气泡

- 真实会话 ID、头像和导航链路已在微信 8.0.75 验证。
- 点击不同头像只切换同一个微信 scene 的会话。

### SW-4：Flyme 入口与多应用

- 通知按钮、弹幕点击和边缘手势统一进入同一请求模型。
- QQ、抖音使用独立 connector 和独立能力声明。
