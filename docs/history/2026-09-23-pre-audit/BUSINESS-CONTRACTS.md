# 历史快照：原 BUSINESS-CONTRACTS.md（2026-09-23 整理前）

保留整理前原文；相对链接以原位置解释。本文不作为当前导航或验证结论。

核对日期：2026-09-21；当前源码候选为 `0.8.8-341`。本文描述当前代码的业务语义，不把历史候选验证等同于当前通过。具体源码位置、设计风险和待决策项见 [`AUDIT-2026-09-21-CODE-ARCHITECTURE.md`](AUDIT-2026-09-21-CODE-ARCHITECTURE.md)。下文 339/340 表示对应行为的历史修复版本，不表示当前待测版本。

## 用户入口与能力边界

SmallWindow 的通用 App 能力与 QuickReply 三平台会话能力分开。AppCatalog 的微信/QQ/抖音初始元数据不是白名单：MorePanel 通过 QuickItemProvider 枚举已安装应用并筛选 SpringBoard 可见项。首次安装/恢复默认后的快捷栏为空是明确设计，Launcher 仍提供“更多”。发现失败时 provider 保留上一 snapshot；不能把历史展示当成 App 仍然可启动的证明。

QuickReply 当前提供会话头像 Dock、未读/固定/黑名单与原生会话跳转，没有独立文本编辑或发送 API；实际输入回复在原生 App Surface 内进行。通知受理、窗口提交、会话到达和消息发送是不同事实，本插件不应把前几项包装为消息已发送。

当前每 bundle 一个 SmallWindow Session、每平台单账号合同仍有效。多 Scene 并存、同进程换号和多账号偏好隔离是新增合同需求，不能从 processGeneration 或通用 UIKit admission 推断已支持。用户反馈应区分加载中、暂不可用、确认空、被过滤和会话失效；这是需继续验收的体验要求，不是本轮已补齐的 UI。

## 小窗角色

| 角色 | 当前含义 | 关键限制 |
| --- | --- | --- |
| Lightweight | 可交互的实时 App Surface | 全局最多一个；持有顶部/白条等系统输入区域 |
| Mini | 贴边缩小的实时 App Surface | 全局最多一个；点击可恢复为 Lightweight |
| EdgeHidden | 临时隐藏在边缘的角色 | 全局最多一个；胶囊点击/拖动恢复 |
| WorkspaceFull | 系统 Workspace 中的全屏 Scene | retained 记录不占浮动槽位 |

Lightweight、Mini、EdgeHidden 是三个业务角色，不是一个可任意连续缩放的列表。视觉上允许在角色之间连续过渡，但 Registry 只有在角色计划执行完成后才提交稳定角色。Lightweight 的稳定输入所有者是 lightweight 白条/double-tap owner；MiniShield 的稳定输入所有者才是 Mini recognizer。Mini target 为空时不得反过来要求 Mini owner armed。

Preferences 不属于通用 App 小窗 admission；其注入分支只负责 Settings 图标 hook，避免为设置页启动 Scene/Lifecycle/Keyboard/Barrage client。通用 SmallWindow 的真实 App Scene 合同仍由 SpringBoard 侧请求和当前目标 App 的正常 UIKit admission 负责。

## 打开和角色交换

普通打开先由 Router/Service façade 生成稳定操作 ID，再由 Registry 生成计划。Worker Execution 按 exact bundle、Scene、handle、process 和 owner 事实执行；打开成功必须经过 Surface readiness 和稳定角色同步。排队回放保持原操作 ID，通知或外部关联 ID 不能代替它。

Surface readiness 只接受内部可见路径上的 client candidate/content layer；hidden/alpha-zero UIView 祖先和 hidden/opacity-zero CALayer 祖先都否决其子孙证据。staging root 是否 reveal 是外层 Presenter 合同，不能在 descendant probe 重复判断。WorkspaceFull/keepalive retained session 只保存在 Router canonical map；exact identity 可以跨 Worker teardown 保留，mismatch 和普通关闭必须清理。

当 Lightweight、Mini 已被占用时，Service 先完成必要的旧角色清理，再重算计划；旧角色的迟到视觉回调不能覆盖新目标。必要清理失败时保留失败结果，不把“动画结束”直接写成角色提交成功。

典型轮换如下：

```text
打开 A → A=Lightweight
打开 B → A=Mini, B=Lightweight
打开 C → A=后台/退休, B=Mini, C=Lightweight
```

全屏缩小只提交到 Mini；如果已有 Mini，先按角色计划退休旧 Mini，再执行当前全屏 App 的 Mini 目标。具体输入/视觉合同见[当前动画合同](history/ANIMATION-DIAGNOSTICS-2026-09-11.md)。

竖屏无历史纵向覆盖时的 Mini 默认位于左上或右上；340 将横屏 fresh Mini entry 也固定为物理左上或右上，不再复用历史底部 Y。左右侧仍按手势 pending side、已持久化侧、当前 Lightweight 所在侧的优先级选择。进入后用户可以继续纵向拖动；已存在 Mini 的取消、Edge 恢复和角色事务失败回滚显式保留当前 Y，restore disposition 只消费一次，不能污染下一次 fresh entry。本次没有全局重写竖屏的持久化规则。

Direct Cold 等待画面采用 SpringBoard 针对目标 Scene 返回的原生 placeholder UIView，而不是 MeiFlow 自绘 LaunchScreen、截图或图标卡。MeiFlow 只请求、等比承载、禁止输入并在 live client layer ready 后移除它。其内部视觉来源由系统 provider 决定，不能承诺一定是目标 App storyboard。物理 display 已横屏且 UIKit display→root mapping 可解析时，root/Scene 仍为竖屏本地坐标或方向 API 暂时冲突不能再让 placeholder 先按竖屏 Lightweight scale 显示再重排。

## 轻量白条动作

识别器只负责白条触点归属、方向候选和双击关闭。Presenter 在手指移动期间以当前 source pose、target pose 和动态行程更新视觉；当前识别器以 12 pt 点按容差提供方向候选，触觉反馈在动态行程的 50% 处触发；固定 44 pt 已退出该活动路径。

释放时，只有动态行程进度和释放速度共同满足条件才提交 Mini 或全屏；短滑、拖回起点和反向释放会从当前 pose 回弹。被接受的收尾继续使用同一个 VisualTransition，并携带释放速度。系统 Workspace 的私有 animator 不属于魅流业务合同，也没有被复制。

## 通知和会话

通知小窗的三个事实分开：请求已受理、窗口已提交、已到达当前会话。微信/QQ 通过短时 challenge 和当前 live-v2 inventory 解析身份；抖音使用自己的 Store、handle 和 native route。任何平台都不能用旧 Store 快照、用户名或 bundle 前缀代替当前 exact identity。

普通下拉 trigger 只有系统确认的受理路径才进入通知小窗；其他系统展开动作交回系统。通知失败、过期、ACK 丢失和会话替换都按 request/generation/identity 归属，迟到结果不得修改替代会话。

## Dock、未读和空列表

微信和 QQ 的 live-v2 publication、selection、unread 和 activation ACK 各自隔离；抖音的 legacy publication 不等价于 live-v2。微信原生成员和真实头像 readiness 分离：metadata-only 成员仍可保留在内部 identity/membership 记录，Dock 视觉等待真实头像；当前 `avatarUnavailableCount > 0` 使 display projection 判定为未就绪并驱动 SessionInventoryProbe 的有界重试，但 Producer 仍提交 metadata-only items，activation 能力仍由 native route readiness 决定。约 3 秒 retention/invalidate 是 invalid native candidates 的路径，不是头像缺失本身。冷启动 contact/avatar 暂未 ready 时继续同一代的有界 inventory round。抖音首次启动的 raw empty 仍是未就绪；只有已有成功 full-commit 证据、且由 native update 触发的确定空字典才可作为 authoritative-empty 清理。

`processGeneration` 表示 App 进程生命周期，不是账号生命周期。当前业务仍是单账号合同，没有现役的多账号切换隔离。

UIKit host 选择由 QuickReply visible-surface、Scene publisher 和 Barrage 共用 `MFSceneHostSelectionResult`：结果包含 Scene/window identity、key/fallback 计数、ambiguity 和失败原因。多个 active key window 或（没有唯一 key 时）多个 normal fallback 统一拒绝，不按 connectedScenes 枚举顺序绑定 host。QQ remote-notification passive probe 与 GlobalDock activation 仍保留自己的导航/被动 surface chooser，当前只能把它们视为待统一的生产边界，不能承诺所有 QuickReply 路径都已具备同一 host 合同。

SmallWindow 的 exact bundle/Scene/handle/process/generation/owner/phase 比较由无副作用 `MFSmallWindowIdentityValidator` 提供结构化结果；各阶段仍必须继续执行自己的 registry、surface、presenter、request 和 owner-transfer 条件，validator 不是新的通用状态机。

## 弹幕和媒体

Barrage 只在系统确认的目标 App 全屏横屏资格成立时渲染，在 Lightweight、Mini、EdgeHidden、交接、资格撤销、竖屏、窗口替换或 geometry invalidation 时清理当前和排队事件。短暂没有 host window 时只清理视觉、保留队列最多 3 秒并重试；事件超过 TTL 才丢弃。事件只有在 host/eligibility 通过后才进入 recent 去重集合。它不创建第二个 App window，也不拥有 SmallWindow Scene。

微信 inventory 的坏条目与短暂 ABI 不完整也不是同一状态：已有确认 publication 时保留 3 秒，但 activation 暂时不可用，之后仍未恢复才 invalidate。通知 lookup 中，publication in-flight 或 confirmed available empty 用 `not-found` 保留原 request 等待更高 revision；never-ready 和 confirmed unavailable 仍以 `not-ready` 终结，过期或 generation replacement 不得复活。抖音只有在完整 inventory 成功、计数对齐和分页结束后才允许 final-full 清理；可证明的完整空集合才走 authoritative-empty。

抖音 full-load 失败会在当前进程代际内进行最多三次指数退避；进程代际替换会使旧 retry 失效。bootstrap 后每个 native chat update 都推进 refresh revision；load 期间的新 update 使旧 completion 失效并在当前 load 收束后启动最新 revision。稳态刷新保留上一 publication，不发布 current-prefix 半成品。失败 retry 不会生成 final-full，也不会把不完整数据升级成 authoritative-empty。

媒体 target 只在 `mediaserverd` 中读取 SpringBoard 当前有效相机范围；文件存在、旧缓存或历史日志不能代替当前打开/角色事实。

## 证据边界

源码接线、纯逻辑/受控行为测试、包构建、同候选设备日志和私有 ABI 观察分别报告。本轮当前 341 工作树完整离线测试退出 0，未重新构建或验包，未进行设备操作；340 包与 334 设备回执不升级为 341 证据。后续先确认实际待测包的 SHA/loaded UUID，再执行横屏冷启动、Mini 位置、会话导航、host replacement 等矩阵。
