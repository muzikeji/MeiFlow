# MeiFlow 原始需求追踪矩阵

更新时间：2026-08-05
产品名称：魅流 MeiFlow
开发者：张小生

本文把用户最初提交的旧版需求与当前源码逐项对应，防止技术验证过程中把产品做成普通
悬浮通知、假聊天卡片或多个微信窗口。旧版文档只作为功能来源；当前实现状态以源码和
真机报告为准。

## 一、不可改变的产品目标

| 原始需求 | 当前确定方案 | 当前状态 | 负责边界 |
| --- | --- | --- | --- |
| 魅族式横屏消息弹幕 | 在前台 App 现有 window 内从右向左渲染，不创建第二个前台 App window | 0.3.7 真机通过 | `MFBarrageController` |
| 魅族真 App 小窗 | SpringBoard 以受管理 Scene session 托管真实 App；先闭合system-owner链，再消费可交互surface | 0.7.49冷态及连续六次热态正常内容通过；交互待实现 | `MFSceneSessionProviding` + `MFHostedSceneSession` |
| UI、动效、交互借鉴魅族 | Flyme 8 负责通知气泡/头像条；Flyme 9 负责外壳、悬浮、轻量打开和贴边状态 | 已取得官方原型证据，待实现 | `MFFlymeWindowShellController` |
| 小窗中真实点击、滚动和回复 | host view 必须转发目标 Scene 触摸，并支持系统键盘 | 待 SW-1 真机验证 | Scene adapter + shell |
| 底部头像快速切换聊天 | 始终只有一个微信 Scene；点击头像后由微信 connector 在同一 Scene 内导航 | 协议已定义，未采集微信类名 | `MFConversationStore` + `MFWeChatConnector` |
| 后续支持 QQ、抖音 | 公共模块不包含 App 私有类名，每个应用独立 connector 和能力声明 | bundle ID 已预留 | connector registry |
| 参考电话助手、灵动通知的通知权限边界 | 只参考注入边界、libSandy 与 IPC 结构，不复制专有或破解代码 | 通知 IPC 已验证，小窗 IPC 待拆分 | filter/profile/transport |
| 参考 TrollOpen 的真分屏技术路线 | 研究其 SpringBoard-only 注入、系统owner Scene、窗口调度、生命周期与键盘边界；不复制混淆或专有代码 | initializer四实参、冷启动异步handle与热复用均已核对；关闭/键盘仍待验证 | Scene adapter / lifecycle / keyboard |
| 最低 iOS 14 | 构建与安装下限为 iOS 14；每个系统版本使用运行时能力 adapter | 构建已满足，真机仅验证 17.1.1 | adapter registry |

## 二、明确不做的错误方向

- 不把原生通知重复绘制成“大卡片”冒充魅族弹幕。
- 不在 SpringBoard 中用通知标题和正文仿制微信聊天页面。
- 不为 5 个联系人创建 5 个微信实例、5 个进程或 5 个 Scene。
- 不修改横屏游戏现有 window 的 frame、root controller、方向或画面比例。
- 不靠手工旋转 SpringBoard 固定竖屏坐标来渲染弹幕或小窗。
- 不根据联系人显示名称猜微信数据库主键或会话 ID。
- 不因最低部署目标是 iOS 14，就假定 iOS 14 到 iOS 17 的私有 ABI 相同。
- 不把无许可证参考项目或破解插件代码复制进 MeiFlow。

## 三、首版功能顺序

1. 保持已经通过的弹幕链路不回归。
2. 0.7.8已闭合冷/热owner获取、initializer四实参与同handle异步Scene时序。
3. 0.7.49已验证同一Owner的完整definition/parameters update能稳定恢复连续六次热态正常内容。Owner/Scene生命周期基线关闭，下一步进入触摸、滚动和键盘需求讨论。
4. 在其他前台 App 上托管设置测试 Scene，验证双 Scene 与方向。
5. 只托管微信当前页面，不做会话猜测。
6. 采集微信 8.0.75 的真实会话 ID、头像与导航对象，建立版本化 connector。
7. 实现 Flyme 8 风格的当前 App 联系人头像条，首屏最多 5 个，更多进入展开列表。
8. 增加通知“小窗打开”、弹幕点击与边缘呼出三个入口。
9. QQ、抖音分别验证，不能直接复用微信私有实现。

## 四、最终验收定义

产品完成不是“能看到一个小窗口”，而是同时满足：

- 横屏游戏保持原比例、帧率和触摸；
- 小窗展示官方 App 的实时画面；
- 小窗内点击、滚动、文本输入和键盘可用；
- 支持拖动、悬浮、恢复、全屏、贴边和关闭；
- 微信头像条能够在同一个微信 Scene 内切换真实会话；
- 关闭后 Scene 状态、host view、窗口、焦点和 assertion 全部释放；
- 微信、QQ、抖音升级导致 connector 不兼容时安全降级为普通 App 小窗，不猜私有调用。
