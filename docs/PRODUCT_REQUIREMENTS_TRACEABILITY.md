# MeiFlow 原始需求追踪矩阵

更新时间：2026-08-09
产品名称：魅流 MeiFlow
开发者：张小生

本文把用户最初提交的旧版需求与当前源码逐项对应，防止技术验证过程中把产品做成普通
悬浮通知、假聊天卡片或多个微信窗口。旧版文档只作为功能来源；当前实现状态以源码和
真机报告为准。当前交互以 `FLYME_INTERACTION_CONTRACT.md` 的 0.8.3 / schema 68
`Base + Interactive + Mounted` 合同为唯一裁决；下方 0.7.x 阶段号只保留为历史追踪。

## 一、不可改变的产品目标

| 原始需求 | 当前确定方案 | 当前状态 | 负责边界 |
| --- | --- | --- | --- |
| 魅族式横屏消息弹幕 | 在前台 App 现有 window 内从右向左渲染，不创建第二个前台 App window | 0.3.7 真机通过 | `MFBarrageController` |
| 魅族真 App 小窗 | SpringBoard 以受管理 Scene session 托管真实 App；系统生命周期与小窗呈现分层 | 0.7.59全局路由与双向 owner 交接源码完成，待真机 | `MFSmallWindowService` + session provider |
| 小窗与全屏互补 | 正常点击与魅流入口使用同一 App Scene；只改变 Workspace/small presentation并保持页面状态 | 0.7.59以 Workspace open route 回执和同 Scene rebind 代替固定延时，待真机 | system workspace + provider + presenter |
| UI、动效、交互借鉴魅族 | floating 形态只有 Interactive / Mini / EdgeHidden；独立 Freeform 已删除 | 0.8.3 强制 typed 四层稳定态、Mini 独立输入盾、Lightweight>=0.70/Mini=0.34 和 sticky intent，schema 68 待真机 | service + coordinator + shell presenter + session registry + surface lease |
| 左右底角全局入口 | 由系统手势管理器按主显示器注册，桌面及任意普通前台 App 均可唤起 Launcher | 0.7.59已移除 FBSystemGestureView 直接附着，待真机左右侧验收 | `_UISystemGestureManager` + launcher |
| 小窗中真实点击、滚动和回复 | 系统 presentation view 转发目标 Scene 触摸并支持系统键盘 | 用户已确认0.7.49可用；0.7.50普通触摸无回归 | system presentation view + pass-through shell |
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

## 三、历史阶段与当前顺序

1. 保持已经通过的弹幕链路不回归。
2. 0.7.8已闭合冷/热owner获取、initializer四实参与同handle异步Scene时序。
3. 0.7.49已验证同一Owner的完整definition/parameters update能稳定恢复连续六次热态正常内容，用户确认点击、滚动和键盘可用。
4. 0.7.50已验证长驻service、左右底角、状态球和设置入口；同时暴露通知 pan 与区域手势偏差。
5. 0.7.51真机闭合上边移动/上角最小化、下边下滑全屏/上滑关闭和下角锚点缩放，但通知未闭合。
6. 0.7.52尝试闭合无可见控件、一级/二级挂载、通知真实宿主、冷启动首帧和同Scene全屏交接；真机未完全验收。
7. 0.7.53–0.7.58闭合重载后无设置依赖、冷/前台/后台统一解析与启动/Surface证据。
8. 0.7.59闭合系统全局手势路由与同Scene双向Workspace交接，并以真机日志验证回执和回滚。
9. 0.8.2删除独立 Freeform 与 Mini 双击全屏，落实唯一 Interactive、唯一 Mounted
   （Mini/EdgeHidden）、A/B 原子交换、满槽只替换主窗及关闭仅撤 presentation 的合同。
10. 0.8.3 在不改变上述角色语义的前提下，强制 Coordinator/Presenter/Registry/
    SurfaceLease typed 对齐，并收紧 Mini 输入、尺寸、sticky intent 与失败语义。
11. 只托管微信当前页面，不做会话猜测。
12. 下一阶段采集微信 8.0.75 的真实会话 ID、头像与导航对象，建立版本化 connector。
13. 再实现 Flyme 8 风格联系人头像条，首屏最多 5 个，更多进入展开列表。
14. 横屏弹幕点击通过受控IPC接入同一service。
15. QQ、抖音分别验证，不能直接复用微信私有实现。

## 四、最终验收定义

产品完成不是“能看到一个小窗口”，而是同时满足：

- 横屏游戏保持原比例、帧率和触摸；
- 小窗展示官方 App 的实时画面；
- 小窗内点击、滚动、文本输入和键盘可用；
- 支持拖动、悬浮、恢复、全屏、贴边和关闭；
- 微信头像条能够在同一个微信 Scene 内切换真实会话；
- 关闭后 Scene 状态、host view、窗口、焦点和 assertion 全部释放；
- 微信、QQ、抖音升级导致 connector 不兼容时安全降级为普通 App 小窗，不猜私有调用。
