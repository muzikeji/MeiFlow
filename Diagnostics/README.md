# Diagnostics

更新：2026-10-19。独立的诊断采集服务 `meiflow-diagnostics`，与设置页配合完成“开始采集 → 停止归档 → 导出 / 删除”。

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

- LaunchDaemon `com.xcode.meiflow.diagnostics`：root、`RunAtLoad`、`KeepAlive`，未开启采集时空转。
- 数据目录 `/var/mobile/Library/Logs/MeiFlowDiagnostics`；控制文件 `com.xcode.meiflow.diagnostics-control.json`。
- 状态变化通知：`com.xcode.meiflow.diagnostics.changed`。
- 无时长 / 字节 / 报告数量配额，不自动删除，不上传；日志源异常退出时会话标记为 partial。
- 安装：`postinst` 执行 `--preflight`（检查 RootHide 库可用）与 `--install`（加载服务并核对运行中服务的版本 / source SHA / UUID）。

已知问题：全量采集无用量提醒、服务常驻（[审查 B5](../docs/AUDIT-2026-10-21-ARCHITECTURE-REVIEW.md)）。全局重置不删除这里的报告，405 起确认文案已写明。另有一套与本服务无关的开发期取证（App 内 `MFAppLifecycleDiagnostics`、SpringBoard 的方向 / 启动布局取证与私有类清单），431 起只在“详细诊断日志”打开时运行，与采集开关无关。
