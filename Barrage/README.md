# Barrage

更新：2026-11-25（基线 `1.0.4-014`；本目录的代码自 `1.0.4-011` 起未变）。把微信、QQ、抖音、抖音极速版的通知，以弹幕形式绘制在当前全屏横屏 App 的窗口上。

```text
SpringBoard  BBServer publishBulletin（Tweak.xm hook）
  ├─ MFNotificationSmallWindowController observePublishedBulletin   ← 会话未读，属于 QuickReply / SmallWindow
  └─ MFBarrageSpringBoardPipeline handlePublishedBulletin:server:destinations:
        过滤来源 / 总开关 / 仅通知中心 / 加载前 → MFBarragePreferences（缓存）
        → 该 App 的“显示预览”（BBServer section 信息）→ MFBarrageCoalescer 洪峰合并
        → MFBarrageComposer 合成一行（立即发布或窗口结束时，按当时的显示设置）
        → 记下通知供点按回查（64 条、120 秒，到期定时释放）→ MFBarrageEventBridge publishEvent
        → 全局 IPC 缓冲（40 条，3 秒）+ Darwin barrage-event
     窗口结束补发：跟随系统且将显示内容时，先回到 BBServer 发布该通知的队列重读“显示预览”（0.5 秒无应答沿用收到时的许可）
     偏好重读（MFBarragePreferencesDidReloadNotification）→ 总开关或来源已关闭时，丢弃该范围内等待补发的通知
App          MFForegroundBarrageClient 拉取 → 检查前台活跃 + SpringBoard 资格
        → MFBarrageController 在该 App 现有窗口加覆盖层绘制（只在滚动文字上可点按）
资格         SpringBoard：MFSmallWindowService allowsFullscreenBarrageForBundleIdentifier（系统全屏、横屏、非小窗、非过渡）
             撤销时 Darwin barrage-revoke.<bundle> → 客户端立即清空
```

| 文件 | 职责 |
| --- | --- |
| `MFAppRegistry` | 4 个来源 bundle 与显示名 |
| `MFBarrageComposer` | 纯 Foundation：显示格式 × 系统预览 → 一行文本；只含应用名的一行 |
| `MFBarragePreferences` | SpringBoard 端偏好缓存，`preferences.changed` 时重读；每次重读后发 `MFBarragePreferencesDidReloadNotification` |
| `MFBarrageCoalescer` | 纯 Foundation：按发送者 / 按 App 的洪峰合并，窗口结束时回调发布汇总；可按来源丢弃待发通知；发送者状态在最后一次发布 60 秒后由定时清扫释放 |
| `MFBarrageSpringBoardPipeline` | SpringBoard 端管线：过滤、读取 section 预览许可（私有 ABI，按类型编码逐个校验三套 selector 与三个 ivar；只在 BBServer 发布通知的队列上读，补发前在同一队列重读）、合成、洪峰准入与汇总发布、偏好重读后丢弃已关闭范围的待发通知、为点按保留通知；`Tweak.xm` 只调 `start`、`setOpenHandler:` 与 `handlePublishedBulletin:server:destinations:` |
| `MFNotificationEvent` | 事件值对象：SpringBoard 合成的 `displayLine` 与录屏用 `privateLine`；不含标题和正文 |
| `MFBarrageEventBridge` | 对 `MFInterprocessBridgeCore` 的弹幕封装；SpringBoard 全局 IPC 服务由 `MFRuntimeServer` 启动 |
| `MFForegroundBarrageClient` | App 端接收与资格判断；在非 Apple App 启动，432 起只在“通知弹幕”开启时（按 App 开关快照；关闭后再开启，已在运行的 App 需重开） |
| `MFBarrageController` | 队列、轨道（1–3）、速度、颜色、绘制（文本由 SpringBoard 合成并截断好） |
| `MFBarrageGeometry` | 轨道与动画几何（纯 C） |

与弹幕无关的 `MFAppSceneStatePublisher`（App → SpringBoard 的 Scene / 几何 / 内容布局上报）2026-10-22 按审查 D16 搬到 `Runtime/`；`MFForegroundBarrageClient` 仍 import 它读前台样本。

点按弹幕：App 端 `MFBarrageController` 命中滚动文字 → `MFBarrageEventBridge requestOpenForEventIdentifier:sectionIdentifier:`（IPC 消息 8，只带事件 id / 来源 / 自身 bundle）→ SpringBoard 校验弹幕资格 → `MFBarrageSpringBoardPipeline` 从保留表（64 条、120 秒，到期定时释放）取回通知 → `Tweak.xm` 接到 `MFNotificationSmallWindowController openBarrageBulletin:…`，打开轻量小窗并定位会话。显示一条通知原文的弹幕（直发或单条补发）和发送者汇总定位该会话；App 级计数行只打开 App。

设置键与规则见 [BUSINESS-CONTRACTS §7](../docs/BUSINESS-CONTRACTS.md)。最大字数只在 SpringBoard 合成时截断一次，配置随事件下发；App 端的二次截断已于 2026-10-21 按审查 R17 删去。点按开窗受 `BarrageTapOpenEnabled` 控制（默认开）：关闭时 App 端覆盖层不命中任何触摸，SpringBoard 也忽略在途请求。2026-11-25 审查的两处偏差已在工作树修复（待出包）：下发给 App 的 `BarrageTapOpenEnabled` 现在是“点按开关开且小窗开”，小窗关闭时文字不再拦截点按（B40）；前台 App 没有弹幕资格时事件不进缓冲、不发 Darwin 通知（`+[MFBarrageEventBridge setAudienceProvider:]`，合并与合成照常，B41）。

```sh
sh tests/MFBarrageComposerTests.sh
sh tests/MFBarrageSpringBoardPipelineTests.sh
sh tests/MFBarrageBridgeDeliveryTests.sh
sh tests/MFBarrageHostLifecycleTests.sh
```
