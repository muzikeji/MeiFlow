# Diagnostics

更新：2026-12-15（基线 `1.0.4-018`）。独立的诊断采集服务 `meiflow-diagnostics`，与设置页配合完成“开始采集 → 停止归档 → 导出 / 删除”。

## 组成

| 位置 | 内容 |
| --- | --- |
| `Diagnostics/main.m` | `MFDiagnosticCollector`：CFMessagePort `com.xcode.meiflow.diagnostics.ipc` 服务（`status / start / stop / reports / report / read / delete`），请求 ≤16 KB；`--preflight` / `--install` 安装检查；通过共享的 `meiflow-service-control` 调 launchctl |
| `Diagnostics/MFNativeLogStream.m` | 通过 LoggingSupport 私有框架读取全部进程的统一日志 |
| `Runtime/Diagnostics/MFDiagnosticSessionStore` | 会话目录、原始输出、索引、状态、快照（含 crash report 与 MeiFlow 自身 plist 收集） |
| `Runtime/Diagnostics/MFDiagnosticLogSource` | 日志源子进程管理 |
| `Runtime/Diagnostics/MFDiagnosticPaths` / `Archive` | 路径与权限、设置侧 ZIP64 导出 |
| `prefs/MFDiagnosticSettingsUI` / `MFDiagnosticClientTransport` | 设置页开关、报告列表、导出；`MeiFlowDiagnostics` libSandy profile |
| `Runtime/Diagnostics/MFDiagnosticIdentityReporter` | 编进所有被注入进程，收到 identity-request 时打印本进程构建身份 |

## 运行事实

- LaunchDaemon `com.xcode.meiflow.diagnostics`：root，`MachServices` 按需启动——launchd 持有 `com.xcode.meiflow.diagnostics.ipc` 的接收权，第一条消息拉起进程；未采集、未归档且 60 秒没有请求时进程自行退出，报告留在磁盘上（2026-10-22 审查 B5，未上机；此前 `RunAtLoad` + `KeepAlive` 常驻）。设置页的客户端在超时后重试一次，覆盖冷启动。
- 数据目录 `/var/mobile/Library/Logs/MeiFlowDiagnostics`，每个会话一个目录，状态在其中的 `metadata.json`；没有单独的控制文件（旧文档写的 `com.xcode.meiflow.diagnostics-control.json` 在代码里不存在，2026-11-25 审查 M47）。
- 状态变化通知：`com.xcode.meiflow.diagnostics.changed`。
- 无时长 / 字节 / 报告数量配额，不自动删除，不上传；日志源异常退出时会话标记为 partial。
- 安装：`postinst` 执行 `--preflight`（检查 RootHide 库可用）与 `--install`（加载服务并核对运行中服务的版本 / source SHA / UUID）。

采集超过 2 小时或 1 GB 时，设置页的采集状态行标出用量，并弹一次“停止采集 / 继续采集”（每个会话一次）；这是提醒不是配额，采集不会自动停止（2026-10-22 审查 B5，未上机）。全局重置不删除这里的报告，405 起确认文案已写明。另有一套与本服务无关的开发期取证（App 内 `MFAppLifecycleDiagnostics`、SpringBoard 的方向 / 启动布局取证与私有类清单），431 起只在“详细诊断日志”打开时运行，与采集开关无关。
