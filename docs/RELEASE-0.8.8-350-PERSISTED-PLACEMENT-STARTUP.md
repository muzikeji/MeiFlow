# 0.8.8-350：旧横向位置恢复与通用启动诊断

核对日期：2026-09-22。输入为用户本次 471E0BE6 与 70E38F75 两份 349 实机归档，不使用旧 345/348 报告替代。修改前工作树摘要与 349 包一致：`0b9ae8e824ab8a698f9672e17f0cb19cb6c639419c866ede0b873f930a2501e8`。

## 证据和结论

| 归档 | 设备时间（UTC+8） | 系统记录 | MeiFlow 记录 | 文件核验 |
|---|---|---:|---:|---|
| 471E0BE6 | 15:51:22.434–15:51:46.234 | 42,881 | 444 | 11 项长度、SHA256 全部一致 |
| 70E38F75 | 15:55:55.276–15:56:22.455 | 53,230 | 253 | 11 项长度、SHA256 全部一致 |

两份 collectorSequence 均连续，sourceErrors=0、complete=true；这些是收集/导出检查，不证明所有系统格式化字段或所有显示帧可见。

### 横屏居中：已保存的位置仍在恢复

471E0BE6 `end-com.xcode.meiflow.production-history.plist[7].events[13,18]`：

```
LandscapeWorkspacePortraitContentCenterXRatio = 0.5
LandscapeWorkspacePortraitContentCenterYRatio = 0.5
LandscapeWorkspacePortraitContentScale = 0.9947780678851175
plannedPhysicalContentX = 112.07518286945914
modelPhysicalContent = {{326.19118431213917,6},{175.74295774647885,381}}
```

349 已阻止横屏 final reflow 的再次居中覆盖，但没有删除以前保存的居中值。坐标数值本身无法区分旧错误和用户有意居中，350 不做安装时静默清理。

新增设置操作“恢复横屏默认横向位置”。先关闭所有小窗，再由用户确认。它仅清除横屏两种内容方向的 global/per-bundle CenterXRatio 和 HorizontalGapRevision；保留 Scale、Y、Mini、竖屏、Dock 和报告。旧值保存在 LandscapeHorizontalResetReceipt；成功后通知 SpringBoard 同步偏好。下次开窗使用现有 scale-aware Dock 默认左边缘，不重载桌面。安装包本身不会自动执行该操作。

### 微信原生占位：当前样本成功，缺失样本尚未取得

471E0BE6 history[5] 微信：15:51:24.709 原生占位，15:51:27.086 live；物理框和缩放完全一致。history[6] QQ 同样成功；history[7] 微信是 direct-existing-scene，不请求冷启动占位。70E38F75 history[6] 的第二次微信冷启动也有占位。

实际 nativeStartupViewBeforeProcessLaunch 是共用系统提供器，没有微信专用启动画面分支。它允许条件不满足或系统返回 nil 时继续无占位启动。350 只补 native-startup-decision-v350：方向、已存在 Scene、factory ABI、context/provider 合同、返回 nil/空 bounds、异常和临时视图清理失败等结果，未添加额外启动、固定等待或微信特例。返回 UIView 不代表验证了画面像素。

### 全屏/Mini 保活与闪黑

70E38F75 history[6]：冷启动→Lightweight→全屏。history[7]：已全屏→Mini→Lightweight→全屏。

两次回全屏的 Scene=`0x2813667c0`、Handle=`0xa80b305e0`、clientProcess=`0xa8544c0b0` 一致；日志中微信 PID 为 18719。各次回全屏前后分别保留 Session `0x28131aa00`、`0x288230ae0`。两个 Session 包装对象不同，不意味着原生 Scene 重新启动。完整切换耗时分别 1.422871 s 和 1.462834 s，不是黑屏持续时间。

源码 Coordinator 的 minimize/restore/hideAtEdge 不关闭 activeSession；普通关闭 keepalive 会释放浮窗呈现并后台化 Scene；Workspace 提交清理不启动新进程、不重新创建 Scene。此设计不是永久前台执行保证。

两次 before-shell-detach 日志（C system.ndjson L15119–15121、L37651–37653）均显示源内容填满 393×852、shell/host alpha=1。第二次旧浮窗 presenter 在 15:56:15.993 被释放，随后旧源的 remote layer 消失；这只证明旧源清理，不能当作系统全屏目标也无图层。代码仍按 owner/readiness→detach shell→release floating presenter 顺序处理，readiness 来自 hosted session 而非目标首帧。

350 不修改这一顺序，不增加保活延时、双 owner 或截图掩盖黑帧。需要同一轮视频与日志，将空白帧对齐到原生目标呈现/源清理时刻；现有日志不能证明最终根因。

## 实施与验证

- MFLandscapeHorizontalResetTests：真实隔离 CFPreferences，已验证 global/legacy 删除范围、旧值留存、幂等、Scale/Y/Mini/竖屏/Dock 保留，并回放真实几何 resolver。
- MFNativeStartupDecisionTests：执行实际 provider 方法，覆盖微信/QQ/其他 bundle 的相同决策、nil/ABI/异常/清理失败。系统 ABI 由受控夹具提供，不冒充设备 ABI 通过。
- 完整 `bash tests/run.sh` 退出 0；Final build 退出 0；实际 deb 校验通过；未安装、未重载、未连接设备执行变更。

包：`packages/com.xcode.meiflow_0.8.8-350_iphoneos-arm64e.deb`，1,027,412 字节。

SHA256：`d39c632db444c0c6d909a30458731d128c919eb09dcb0fdf084c37bd166e964e`。

sourceSHA256：`0462026bd4b3bfcced80e8c3206016da4928b02940fb16f395a7cd0697b4481f`。

主镜像 UUID：`AE91C96E-53B0-3ED8-B689-A12A75AAE355`。

## 下一轮仅做必要测试

1. 关闭所有小窗→安装重载350→点“恢复横屏默认横向位置”一次→开启采集→横屏开微信、不拖动、Mini往返、关闭后二开→停止导出。
2. 原生占位缺失只需捕捉真正失败的一次：采集在结束目标App之前开启，等约2秒后原入口打开；用视频标记“无占位直接live”或“空白等待”。保留完整ZIP，不人为杀Scene或修改缓存。
3. 闪黑：同一次视频和采集，原页面Lightweight→全屏等待3秒→Mini→Lightweight→全屏等待3秒；记录两次切换的方向、屏幕位置和是否整屏黑。该样本用于决定P2修正，不能在没有视频/目标证据时宣布修复。
