# MeiFlow 弹幕模块

长期工作规则见 [`CONSTRAINTS.md`](../docs/CONSTRAINTS.md)，当前运行关系见
[`ARCHITECTURE.md`](../docs/ARCHITECTURE.md)；本文只保留 Barrage 模块边界和文件职责。

`Barrage/` 只负责“系统通知 -> 前台 App 单行弹幕”，不负责真 App 小窗、Scene 生命周期或
SpringBoard 小窗入口。

## 文件职责

| 文件 | 职责 |
| --- | --- |
| `MFAppRegistry` | section ID、应用显示名与支持列表 |
| `MFNotificationEvent` | 将 BulletinBoard 对象标准化为不含系统对象引用的事件 |
| `MFBarrageEventBridge` | Barrage 唯一可见的窄 IPC facade |
| `MFForegroundBarrageClient` | 只在前台活跃 UIKit Scene 接收事件 |
| `MFBarrageController` | 使用前台 App 现有 window 展示单行弹幕 |
| `MFBarrageGeometry` | 不依赖 UIKit 的弹道起点、防追尾和 lane 选择算法 |

## 依赖边界

```text
Tweak.xm / BBBulletin
  -> MFNotificationEvent
  -> MFBarrageEventBridge
  -> Runtime/MFInterprocessBridgeCore（内部实现）
  -> MFForegroundBarrageClient
  -> MFBarrageController
  -> 前台 App 已有 host window
```

- 弹幕模块不依赖 `SmallWindow/`，也不持有 Scene owner。
- 小窗入口后续只能发送统一 `MFSmallWindowRequest`，不能把 Scene 私有调用写进弹幕控制器。
- renderer 不创建第二个 App `UIWindow`，不改变原 window、root controller 或方向。
- 通知正文只在短生命周期内存事件中传输，诊断日志不得打印正文、联系人或标题。

本地纯逻辑回归入口为 `tests/MFBarrageGeometryTests.c`，由 `tests/run.sh` 执行。当前完整
测试入口存在与 Barrage 无关的历史候选版本断言问题；只修改 Barrage 时先运行聚焦几何和
生命周期测试，不能把其他模块的已知入口失败归因于 Barrage。
