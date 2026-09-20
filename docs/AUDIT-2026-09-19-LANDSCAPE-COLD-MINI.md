# 2026-09-19 横屏 cold placeholder 与 Mini 几何审计

本文对应候选 `0.8.8-340`，以两个用户视频、当前生产代码、行为夹具、完整离线套件和本地 Final 包为证据。没有设备连接和 340 loaded UUID，因此结论分为“视频事实”“源码因果”“本地验证”和“待设备复测”，不把包构建写成真机完成。

## 原生冷启动占位的实际来源

视频中的白色等待页面不是 MeiFlow 自绘 LaunchScreen，也不是本地截图或 App 图标卡。`MFIOS17SceneSessionProvider` 在目标进程发射前使用目标 Scene handle 创建临时 SceneView，从其 `placeholderContentProvider` 请求 `sceneView:requestsPlaceholderContentViewWithContext:`。既有运行时证据中的实际类为 `_SBDeviceApplicationSceneViewPlaceholderContentView` 和 `SBDeviceApplicationSceneViewPlaceholderContentViewProvider`。

MeiFlow 只负责：

- 校验目标 Scene 尚不存在、私有 selector/signature 和 scene handle 精确匹配；
- 请求 SpringBoard provider 返回非空 bounds 的 UIView；
- 禁止该 View 交互并立即 invalidate 临时 SceneView；
- 把返回 View 等比放入 SmallWindow Shell；
- 在真实 App client layer 通过 readiness 后移除 placeholder，并在同一个 Shell 中交接到 live Surface。

系统 provider 内部究竟选择 App LaunchScreen 表示、缓存恢复表示还是其他系统表示，不由当前代码读取或决定，不能写死成“App 自己正在绘制的页面”。目标 App 此时尚未由本次 transaction 启动。

## 视频一：先小后恢复

逐帧测量显示，原生 placeholder 在约 `5.125s–6.375s` 的可见矩形约为 `278×603`，约 `6.425s` 直接变为 `396×858`；宽高比例均约为 `0.703`。这与 Lightweight 最小 scale `0.70` 对齐，并且切换发生在一个 50 ms 采样间隔内，不是正常的 `0.92→1.0` reveal spring。live App 内容约在 `7.075s` 后才出现，因此跳变发生在 placeholder 阶段。

生产根因是 Direct Cold 可以早于 authoritative display basis 取得并显示系统 View。此时 SpringBoard/root canvas 可以仍是 `393×852` 的 portrait-local 坐标，而物理 display 已是 `852×393` 横屏。旧路径会把本地 canvas 的普通 Lightweight `Scale=0.70` 当成首次可见几何；basis 稳定后又切到物理横屏 Workspace，导致同一 placeholder 壳体发生二次布局。

340 增加纯策略 `MFSmallWindowShouldUseProvisionalColdLandscapeWorkspace`。它只在以下条件同时成立时为首次视觉布局返回 true：

- 当前是 Direct Cold；
- interface orientation 与物理 display 尚未组成稳定 basis；
- 物理 display bounds 有效且明确横屏；
- UIKit 能解析 display→root coordinate mapping；
- landscape workspace geometry 有效。

如果 orientation 与物理 display 已稳定一致，仍走原有 authoritative 分支；普通/热启动、物理 portrait、mapping unavailable 或 invalid geometry 都不启用 provisional 结果。portrait-local root canvas 不再作为否决条件，因为它可以是横屏物理 display 的合法旋转坐标空间。该策略只决定 placeholder Shell 的视觉几何，不放宽 live Surface、input、Scene owner 或 Registry stable-role gate。

## 视频二：横屏 Mini 落到底部

横屏 Lightweight→Mini 的左右侧选择本身正确；错误来自纵向 Y。`minimizeHostViewForRequest:` 使用了通用 `compactCenterForLeft:`，后者会优先复用旧 `compactCenter.y`，没有旧值时还可读取持久化 `MiniCenterYRatio`。因此历史底部位置会在下一次 fresh Mini entry 中继续出现。

340 把“新进入 Mini”和“已经处于 Mini 后保留拖动位置”拆开：

- `miniEntryCenterForLeft:` 在物理横屏时显式使用 `minimumCompactPhysicalCenterY`；
- 左右侧仍由 pending gesture side、persisted side、当前 Lightweight side 的既有优先级决定；
- 白条 preview 与最终 minimize 使用同一个 entry target，避免预览向下、提交后跳上；
- native cold initial Mini 同样使用该 entry target；
- 通用 `compactCenterForLeft:preferredPhysicalY:` 不变，所以 Mini 自由拖动、取消和 Edge 恢复仍保留用户 Y；
- Router 的四个“恢复既有 Mini”失败回滚点先设置一次性 restore disposition；Presenter 用旧 `compactCenter` 恢复并立即消费该标记，下一次 fresh entry 仍回到顶部；
- 竖屏行为没有被本次横屏修复全局重写。

## TDD 与回归证据

旧生产代码下实际观察到三类 RED：

- cold geometry 测试因旧 policy 不接受 mixed-basis facts 无法编译；
- 白条预览仍选择测试夹具中的历史底部 Y，断言失败；
- Presenter 不存在 restore-existing disposition，实际 rollback 会被 fresh-entry top policy 吸回顶部，物理几何和真实 Router exchange 夹具失败。

最小生产修改后，以下 focused 行为通过：

- `MFSmallWindowPresentationGeometryTests`；
- `MFSmallWindowShellPlanFixtureTests`，覆盖 scene-local `393×852`、physical `852×393`、generic scale `0.70`，并断言 provisional startup plan 与 authoritative settled plan 的 content/shell/center/scale 完全相同；
- `MFSmallWindowPhysicalMiniGeometryTests`，覆盖 portrait、两个横屏 basis、左右侧、旧底部 Y、fresh minimize、restore-existing one-shot、自由拖动和取消；
- `MFRoleExchangeInputTests`，执行真实 Router exchange/target-contract rollback 并验证旧 Mini restore disposition；
- `MFSmallWindowWhiteBarCompletionTests`；
- `MFColdStartupPresentationTests`；
- Shell plan、HardBoundary、RoleExecution、Edge、InitialLayout、WorkspaceRestoration、方向和 native-startup 生命周期测试。

随后默认 Xcode 工具链执行完整 `bash tests/run.sh` 退出 `0`；`./build.sh FINALPACKAGE=1` 退出 `0`。

## 340 本地产物

| 字段 | 值 |
|---|---|
| Package | `packages/com.xcode.meiflow_0.8.8-340_iphoneos-arm64e.deb` |
| SHA256 | `4aa6a9f692a3bcadd32ac21db588155e2874b791b59897fa6ca203eb4ab49242` |
| Embedded production source SHA256 | `2c6992c450783df3629113d16628c6df9b662f6cc8ff8b047b2bb98039c9747a` |
| `MeiFlow.dylib` UUID | `0C8A38C0-B468-3B43-9878-FD5DE01A52CE` |
| `MeiFlowCamera.dylib` UUID | `AA76005E-5566-340B-AACC-5418516F26C6` |
| `MeiFlowPrefs` UUID | `37367202-7683-3624-9208-9CEAE1BC834B` |
| Package control | `Version: 0.8.8-340`，`Architecture: iphoneos-arm64e` |
| Payload | 三个 Mach-O 均为 arm64e；10 个 plist |

## 待设备复测

安装 340 后至少执行：

1. 横屏全屏 App 中冷启动 QQ/微信等竖屏目标，确认系统 placeholder 第一次可见即为最终 Lightweight 尺寸，没有 `0.70→正常尺寸` 跳变。
2. 横屏 Lightweight 点击外部区域自动收起，分别验证左侧进入左上、右侧进入右上。
3. 横屏白条缩小，确认 preview 和提交轨迹都指向同一上角。
4. Mini 出现后拖到其他 Y，再执行取消、Edge hide/restore，确认已有 Mini 位置仍被保留。
5. 将日志、包 SHA 和 loaded UUID 绑定到同一 340 操作窗口。未完成这些步骤前，340 只能标记为源码/离线/构建通过。
