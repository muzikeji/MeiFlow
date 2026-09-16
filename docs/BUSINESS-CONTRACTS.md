# MeiFlow 当前业务合同

核对日期：2026-09-16；当前工作树候选为 `0.8.8-332`。本文从当前 Registry、Service、Presenter、QuickReply 和 Barrage 代码整理，日期验证文件只作为历史证据。

## 小窗角色

| 角色 | 当前含义 | 关键限制 |
| --- | --- | --- |
| Lightweight | 可交互的实时 App Surface | 全局最多一个；持有顶部/白条等系统输入区域 |
| Mini | 贴边缩小的实时 App Surface | 全局最多一个；点击可恢复为 Lightweight |
| EdgeHidden | 临时隐藏在边缘的角色 | 全局最多一个；胶囊点击/拖动恢复 |
| WorkspaceFull | 系统 Workspace 中的全屏 Scene | retained 记录不占浮动槽位 |

Lightweight、Mini、EdgeHidden 是三个业务角色，不是一个可任意连续缩放的列表。视觉上允许在角色之间连续过渡，但 Registry 只有在角色计划执行完成后才提交稳定角色。

## 打开和角色交换

普通打开先由 Root Service 生成稳定操作 ID，再由 Registry 生成计划。Worker 按 exact bundle、Scene、handle、process 和 owner 事实执行；打开成功必须经过 Surface readiness 和稳定角色同步。排队回放保持原操作 ID，通知或外部关联 ID 不能代替它。

当 Lightweight、Mini 已被占用时，Service 先完成必要的旧角色清理，再重算计划；旧角色的迟到视觉回调不能覆盖新目标。必要清理失败时保留失败结果，不把“动画结束”直接写成角色提交成功。

典型轮换如下：

```text
打开 A → A=Lightweight
打开 B → A=Mini, B=Lightweight
打开 C → A=后台/退休, B=Mini, C=Lightweight
```

全屏缩小只提交到 Mini；如果已有 Mini，先按角色计划退休旧 Mini，再执行当前全屏 App 的 Mini 目标。具体输入/视觉合同见[当前动画合同](history/ANIMATION-DIAGNOSTICS-2026-09-11.md)。

## 轻量白条动作

识别器只负责白条触点归属、方向候选和双击关闭。Presenter 在手指移动期间以当前 source pose、target pose 和动态行程更新视觉；当前识别器以 12 pt 点按容差提供方向候选，触觉反馈在动态行程的 50% 处触发；固定 44 pt 已退出该活动路径。

释放时，只有动态行程进度和释放速度共同满足条件才提交 Mini 或全屏；短滑、拖回起点和反向释放会从当前 pose 回弹。被接受的收尾继续使用同一个 VisualTransition，并携带释放速度。系统 Workspace 的私有 animator 不属于魅流业务合同，也没有被复制。

## 通知和会话

通知小窗的三个事实分开：请求已受理、窗口已提交、已到达当前会话。微信/QQ 通过短时 challenge 和当前 live-v2 inventory 解析身份；抖音使用自己的 Store、handle 和 native route。任何平台都不能用旧 Store 快照、用户名或 bundle 前缀代替当前 exact identity。

普通下拉 trigger 只有系统确认的受理路径才进入通知小窗；其他系统展开动作交回系统。通知失败、过期、ACK 丢失和会话替换都按 request/generation/identity 归属，迟到结果不得修改替代会话。

## Dock、未读和空列表

微信和 QQ 的 live-v2 publication、selection、unread 和 activation ACK 各自隔离；抖音的 legacy publication 不等价于 live-v2。抖音当前 `sessionsByIdentity.count == 0` 或 `records.count == 0` 会停止发布，这不是微信/QQ 的权威空列表语义。

`processGeneration` 表示 App 进程生命周期，不是账号生命周期。当前业务仍是单账号合同，没有现役的多账号切换隔离。

## 弹幕和媒体

Barrage 只在系统确认的目标 App 全屏横屏资格成立时渲染，在 Lightweight、Mini、EdgeHidden、交接或资格撤销时清理当前和排队事件。它不创建第二个 App window，也不拥有 SmallWindow Scene。

媒体 target 只在 `mediaserverd` 中读取 SpringBoard 当前有效相机范围；文件存在、旧缓存或历史日志不能代替当前打开/角色事实。

## 证据边界

源码接线、纯逻辑测试、包构建、同候选设备日志和私有 ABI 观察必须分别报告。332 已在本轮通过完整离线测试；最终包构建身份见 [`BASELINE.md`](BASELINE.md)。同候选设备视频复测尚未完成；330/331 的设备或包证据不能外推到 332。
