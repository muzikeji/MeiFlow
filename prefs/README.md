# prefs（MeiFlowPrefs.bundle）

更新：2026-10-12。设置 App 中的 MeiFlow 页面。

| 文件 | 职责 |
| --- | --- |
| `Resources/Root.plist` | 根页条目：弹幕 4 项、小窗 3 个开关、横屏位置恢复、下沉键盘、通知下拉开窗、会话黑名单、重置、诊断（键与默认值见 [BUSINESS-CONTRACTS §3](../docs/BUSINESS-CONTRACTS.md)） |
| `MFRootListController` | 根页；“重置所有设置”（发 `factory-reset.request`）、“恢复横屏默认横向位置”（本进程直接改偏好） |
| `MFConversationBlacklistPlatformsController` | 三平台会话黑名单；QQ / 微信经 SpringBoard 会话端口拉取实时预览，抖音直接读 SpringBoard 的 Store 文件 |
| `MFQQBlacklistLivePreviewClient` | 黑名单预览客户端（名字带 QQ，实际 QQ / 微信共用） |
| `MFDiagnosticSettingsUI`、`MFDiagnosticClientTransport` | 诊断开关、状态、报告列表、导出 |
| `Artwork/`、`Resources/icon*.png` | 设置图标源图与 `build.sh` 渲染结果 |

编译清单见 `prefs/Makefile`：5 个本目录 `.m` + 4 个 QuickReply 源文件 + 3 个 `Runtime/Diagnostics` 源文件。libSandy 加载走 `Runtime/MFSandboxProfile.h`，端口与 profile 名来自 `Runtime/MFConstants.h`。
