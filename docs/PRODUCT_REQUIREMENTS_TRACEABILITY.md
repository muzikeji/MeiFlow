# MeiFlow 产品需求追踪矩阵

更新时间：2026-08-12<br>
代码发行版：`0.8.8`（build `808`）<br>
报告/产品合同：schema `68`<br>
设备基线：iPhone 15 Pro / iOS 17.1.1 / Relaxin RootHide / arm64e

本表回答“需求在当前源码的哪个边界、达到什么证据等级”。`源码接线`、`离线通过`
和`真机通过`不可互换；schema 68 是报告字段版本，不是设备验收结果。跨模块的症状、
根因和优化护栏见项目同级目录的 [真机踩坑与技术优化汇总](../../MeiFlow_真机踩坑与技术优化.md)。

## 1. 当前需求矩阵

| 需求/合同 | 当前实现与代码边界 | 当前状态与证据 |
| --- | --- | --- |
| Flyme 风格通知弹幕 | `Tweak.xm` 的 `BBServer` hook 捕获已投递通知；`MFBridgeTransport` 用有界 sequence 队列和独立 Barrage profile；`MFForegroundBarrageClient` 在前台 App 现有 host window 内绘制 | 源码接线；几何、生命周期和旧横屏路径有离线测试，历史目标设备已验证部分突发消息；不同 App/瞬时前台资格仍待本轮真机 |
| 不破坏宿主 App 窗口 | `MFBarrageController` 只添加透明、不可交互子视图，不创建第二个前台 `UIWindow`，不改宿主方向或 frame | 源码/历史真机证据；游戏和多 Scene 组合仍需设备回归 |
| 真 App 小窗 | `MFSmallWindowService` 是根路由；每 bundle 独立 worker/context；`MFSceneSessionProviderIOS17`、Coordinator、Presenter、SurfaceLease 和 Registry 共同提交 | 源码接线；离线状态/owner 测试通过；0.8.8 全链设备报告、录屏和连续交接待验证 |
| typed floating 角色 | 唯一 `Interactive` + 唯一 `Mounted`（`Mini`/`EdgeHidden`）；Registry 不采用通用 LRU；满槽新 App 只替换主窗 | 产品合同与源码一致；Mini 输入盾、A/B 原子交换、第三 App 场景待真机 |
| 小窗/全屏同一 Scene 交接 | `MFWorkspaceHandoffTransaction`、`MFWorkspaceRouteObserver`、`prepareTargetForFullscreenWorker:` 和 live-surface/readiness 门 | 源码接线、离线边界覆盖；iOS 版本差异、键盘、连续全屏交接待真机 |
| 窗外触摸穿透 | `MFPassThroughWindow`/Shell 命中真实交互子视图；窗外触摸不关闭主小窗；白条双击是 keepalive close | 当前合同和源码规则；设备触摸路由待复验 |
| 方向化全局入口 | `MFSystemCornerPanGestureRecognizer`、`MFSmallWindowLauncherController`、`MFSmallWindowAppCatalog`；竖屏底角与横屏 panda 互斥，应用与 Function typed dispatcher 分离 | 源码接线、离线策略覆盖；左右镜像、更多面板、系统遮挡、横屏触摸和旋转待真机 |
| Quick Session Dock 头像条 | SpringBoard 启动 `MFQuickReplyTransport`/`MFQuickSessionDockCoordinator`；微信进程启动 probe；Presenter 提供 Dock 投影 | 已编译、离线边界/源代码测试通过；视觉、点击、连续压力和头像时序待真机 |
| 微信候选发现 | `MFWeChatConversationAdapter` 观察 native 导航，进程内 Registry 上限 32；Dock 线性投影最多五个可见槽位 | 源码接线；候选完整性和跨微信重启 rebind 待真机 |
| 微信快速切换 | `MFWeChatExistingSurfaceConnector` 精确锁定微信 `8.0.75 / 8.0.75.33` 的 list-root -> native push；settled 后才 ACK | 当前故意受限；listPush 入口有源码门；chat-to-chat/pop+push fail-closed，不能标为已支持 |
| 会话隐私边界 | QuickReply IPC 只传 opaque handle、有限 avatar bytes、activation/sequence/selected；generation、nonce、revision、ACK/TTL 校验 | 源码接线、离线边界通过；这不是 audit-token/签名认证，真实 profile/重握手待真机 |
| 稳定联系人身份 | `MFWeChatStableIdentityProbe` 存在但未进入生产；opaque handle 只在一次 process generation 内有效 | 未接线；禁止持久化、日志化或宣称跨重启稳定 ID |
| 最新消息/未读/正文/发送 | `message activity`、消息正文同步和发送能力未接入；QuickReply 不传正文 | 未接线；不得由 activationCount 或 native observation recency 冒充消息活动 |
| QQ/抖音会话适配器 | 当前只有微信 QuickReply adapter；平台枚举常量不等于生产适配器 | 未实现；Barrage 受监控列表不能作为会话切换承诺 |
| iOS 14 最低目标 | `Makefile TARGET ...:14.0`、`control Depends firmware (>= 14.0)` | 编译/包门满足；当前端到端基线只有 iOS 17.1.1，14-16 私有 ABI 未验收 |

## 2. 入口与证据对照

`Tweak.xm:%ctor` 是运行拓扑真源：

| 进程 | 启动模块 | 边界 |
| --- | --- | --- |
| SpringBoard | `MFBridgeTransport`、`MFQuickReplyTransport`、`MFQuickSessionDockCoordinator`、`MFSmallWindowService`、诊断 observer | 捕获通知、管理小窗/QuickReply 控制面；不绘制前台弹幕内容 |
| 普通受监控 UIKit App | `MFForegroundBarrageClient` | 仅在 active Scene/host window 合格时拉取并绘制弹幕 |
| `com.tencent.xin` / WeChat | `MFWeChatQuickReplyProbe`、`MFWeChatConversationAdapter` | 只读观察 native 会话并处理 opaque activation；不把私有对象送出进程 |

### 证据等级定义

- **源码接线**：文件在 `Makefile` 编译链中，入口和失败边界可从实际调用路径追溯。
- **离线通过**：`./tests/run.sh` 的单元、静态源代码或协议边界测试通过。
- **历史真机**：旧版本/旧轮次在目标设备观察过，不能自动继承给 0.8.8。
- **待真机**：需要同一轮目标设备日志、报告和录屏/操作步骤相互对齐。
- **故意受限**：代码主动拒绝无法证明的 ABI、身份、surface 或业务状态；这是一项
  安全合同，不是“稍微放宽就能用”的实现缺口。

## 3. 当前验收顺序

1. 先验证包版本、profile、SpringBoard server-ready 和各进程启动日志。
2. 再验证 Barrage 的前台资格、sequence 完整性、失活清理和宿主窗口不变。
3. 再按 cold create、existing foreground、existing background、exact hot reuse 分支验证
   SmallWindow 的 process/Scene/handle/presenter/live surface/Workspace owner。
4. 单独验证 QuickReply 的 generation/nonce/snapshot、头像边界、listPush settled、ACK、
   超时、旧进程和重启重绑；不要用 SmallWindow 成功代替 QuickReply 成功。
5. 最后验证触摸、键盘、系统遮挡、左右镜像、连续压力和 iOS 版本差异，并把每项标为
   `源码`、`离线`、`历史真机`或`本轮真机`。

## 4. 相关文档与历史边界

- [当前架构总览](ARCHITECTURE.md)：进程拓扑、SmallWindow/QuickReply/Barrage 调用链。
- [Quick Session Dock 专题](QUICK_SESSION_DOCK_ARCHITECTURE.md)：头像条、transport、
  connector 和证据等级。
- [Flyme 交互合同](FLYME_INTERACTION_CONTRACT.md)：typed 角色与手势唯一裁决源。
- [同级真机踩坑汇总](../../MeiFlow_真机踩坑与技术优化.md)：跨模块设备症状、根因和后续优化。
- [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md)：当前后续开发顺序和完成定义。

维护时优先以当前源码和有效配置为准，其次是本轮真机证据，再其次是离线测试；注释、
README 和历史实验仅作辅助说明。发现文档出现 `MFConversationStore`、已支持
`chatReplace`、窗外点击关闭或把旧版本号写成当前包等说法，应按当前代码立即修正。
