# prefs（MeiFlowPrefs.bundle）

更新：2026-12-15（基线 `1.0.4-018`）。设置 App 中的 MeiFlow 页面。

| 文件 | 职责 |
| --- | --- |
| `Resources/Root.plist` | 根页：最顶上一组一行“使用说明”（`PSButtonCell`，左对齐，1.0.3 起），其后六组：弹幕通知（总开关、弹幕来源 ›、显示内容、弹幕样式 ›、录屏隐藏、点按弹幕打开会话）、小窗（6 个开关，含“全屏斜划缩成迷你”与“双击窗外关闭小窗”（1.0.4，默认关）；另有“横屏图标显示配置 ›”二级页）、头像 Dock（会话黑名单 ›）、恢复与重置（两个按钮）、诊断日志（含“详细诊断日志”开关）、版本脚注（键与默认值见 [BUSINESS-CONTRACTS §3](../docs/BUSINESS-CONTRACTS.md)） |
| `Resources/UserGuide.plist` | 内置使用说明的全部文案：`version`（内容版本，升高后设置页会再自动弹一次）+ `pages`（8 页，每页 `title` / `lead` + `items` 或分组的 `sections`）；`tests/MFUserGuideSourceTests.sh` 核对“设置项清单”页提到四个设置 plist 的每个开关 / 链接 / 按钮 |
| `MFUserGuideModel` | 解析 `UserGuide.plist`（结构不对就整份拒绝）、按钮文案（下一页 / 开始使用）、“按内容版本只自动弹一次”的规则；纯 Foundation，`tests/MFUserGuideModelTests.m` 离线编译真实 plist |
| `MFUserGuideController` | 居中卡片：`UIScrollView` 分页 + `UIPageControl` + 关闭 / 下一页，OverFullScreen 半透明背景，深浅色跟随系统，最后一页附当前包版本；关闭时把内容版本写入 `UserGuideSeenVersion` |
| `Resources/BarrageSources.plist`、`Resources/BarrageStyle.plist` | 弹幕来源（4 个开关）与弹幕样式（轨道数、高度、滚动速度、内容颜色、单条最多字符、最大宽度）二级页 |
| `MFSettingsSubpageController` | 通用二级页：按链接条目的 `MFPlistName` 加载同名 plist |
| `MFIntegerSliderCell` | 整数滑块：按整数取值；两行排版（2026-10-22 用户反馈）：第一行标题 + 右侧等宽数值，第二行滑杆，行高 76（plist `height` 与 `MFIntegerSliderRowHeight` 同值）。427 起取代系统 `showValue` 标签（宽度固定、显示小数会被截断）；系统滑杆单元不画标题 |
| `MFRootListController` | 根页；`viewDidAppear` 里 `presentUserGuideIfNeeded`（装机后第一次打开自动弹出使用说明，有别的弹窗时让位）与“使用说明”行的 `showUserGuide`；脚注版本：plist 里写的是产品版本（现为“版本：1.0.3”），`specifiers` 按“开发者：”前缀把整段换成 `MFCandidatePackageVersion`（control 的 Version，含构建号）；“重置所有设置”（发 `factory-reset.request`）、“恢复横屏默认横向位置”（写请求 `LandscapeHorizontalResetRequest` 并发通知，由 SpringBoard 执行，轮询 3 秒显示结果） |
| `MFConversationBlacklistPlatformsController` | 三平台会话黑名单，按假名偏好列出并恢复（429 起只有假名路径）；名字与头像经 SpringBoard 会话端口实时预览 |
| `MFQQBlacklistLivePreviewClient` | 黑名单预览客户端（名字带 QQ，实际三平台共用）：`MFBlacklistPreviewConfiguration` 按平台给出端口与 libSandy profile（抖音 430 起；各 profile 都允许设置 App） |
| `MFDiagnosticSettingsUI`、`MFDiagnosticClientTransport` | 诊断开关、状态、报告列表、导出 |
| `Artwork/`、`Resources/icon*.png` | 设置图标源图与 `build.sh` 渲染结果 |

编译清单见 `prefs/Makefile`：11 个本目录 `.m` + 3 个 QuickReply 源文件（`MFQQBlacklistLivePreview`、`MFQuickReplyPseudonymPreferences`、`MFQuickReplyPlatform`）+ `Runtime/MFLauncherOrbImageStore` + 3 个 `Runtime/Diagnostics` 源文件，共 18 个编译单元。libSandy 加载走 `Runtime/MFSandboxProfile.h`，端口与 profile 名来自 `Runtime/MFConstants.h`。

## 横屏悬浮球图标（417–418）

“小窗”组的“横屏图标显示配置”是二级页（`LauncherOrb.plist` + `MFLauncherOrbSettingsController`），内有“显示横屏图标”开关（`FloatingOrbEnabled`）、“更换图标”和“恢复默认小熊猫”。“更换图标”弹出“从相册选择 / 从文件选择”：相册用 `PHPickerViewController`（保留原始格式，gif 不会被转成静态图），文件用 `UIDocumentPickerViewController`（jpg / png / gif）。`MFLauncherOrbImagePicker` 在后台线程用 `MFLauncherOrbImageStore` 规范化（最长边 174 px；静态图存 png，gif 保留动画、最多 48 帧且总时长不变；超过 20 MB 或无法识别时提示原因），写入 `/var/mobile/Library/Preferences/com.xcode.meiflow.launcher-orb.{png,gif}` 并发 Darwin 通知，SpringBoard 当场换图。按钮左侧显示当前图标的预览。“恢复默认小熊猫”删除自定义图标。
