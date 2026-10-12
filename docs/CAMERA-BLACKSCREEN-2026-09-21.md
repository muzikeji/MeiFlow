# 相机黑屏：设备证据与分阶段排查

后续用户完成了“全屏正常 → Lightweight 约两秒后模糊/疑似停帧 → 全屏恢复 → 退出指示点消失”的对照；具体开始时间尚未提供。诊断开关源码接入、实际 SSH 认证结果、并行实现和打包阻断见 [342 诊断采集记录](DIAGNOSTIC-CAPTURE-2026-09-21.md)。下文保留此前采样窗口，不能直接把它当作这次对照的对应日志。

日期：2026-09-21。本文区分源代码事实、手机归档日志、Mac 测试夹具输出和待执行操作。未改动生产相机/Scene 代码，未安装包、重启 SpringBoard 或 mediaserverd。

## 接入与证据位置

USB 设备已发现；本轮成功完成 USB 实时被动采样与设备统一日志归档读取。SSH 自动登录调用被工具安全检查阻止，未执行、未验证密码，不将 USB 配对描述为 SSH 登录。密码不写入脚本、文档或日志产物。

本地证据目录（受 `.gitignore` 的 `device-access/` 规则排除，不是随仓库发布的附件）：

```text
device-access/camera-baseline-20260921-121821-790226/
  manifest.json                 设备/源码元数据及采样限制
  events.jsonl                  12 秒被动采样的传输事件
  camera.log                    此次实时采样无匹配业务事件
  summary.json                  采样正常结束，不标记业务通过
  recent.logarchive             idevicesyslog 返回的 POSIX tar，非目录
  recent-unpacked.logarchive/    经过路径/类型/大小检查后解包的日志目录
  archive-camera.ndjson          仅筛选 MeiFlow camera/lifecycle 事件
  archive-summary.json           归档筛选数量、时间与样例
  archive-reader.txt             系统日志读取器诊断
```

归档请求用了 age/size 参数，但实际 tar 为 233,164,800 字节，不能把请求参数写成已生效的严格大小保证。只分析相关事件，原始归档保留在本机受限目录，不公开上传。`/usr/bin/log show` 初次直接读取 tar 失败；确认封装类型后安全解包，重新读取退出 0，不应把格式误用写成设备日志损坏。

`archive-camera.ndjson` 筛出 475 条 MeiFlow 生命周期相关记录，范围为 **2026-09-21 12:04:19.529524 至 12:17:45.260214，时区 +08:00**。其中 `app-lifecycle-diagnostic` 为 469 条、identity 为 6 条。这不等于 475 条相机错误。该范围没有筛出 `camera-module-identity`、`camera-access-hook/check`、`camera-transport-*`、`camera-scope-published`，但缺失记录不能证明媒体模块未加载。

## 已确认的具体启动事件

### 主插件身份：仅限此次 Camera 进程

2026-09-21 12:17:29.727733+08:00，`Camera` 的 `app-lifecycle-diagnostic-identity` 给出：

```text
packageVersion = 0.8.8-341
loadedImageUUID = 85216237-94E5-3333-8CFC-A57A1CDD439C
sourceSHA256 = e8b60ddf407fee80e0e3dd2cb0bd0954a1eb7f57e1a450002df348d18c0a3c7e
gitHead = 5ac5905ec759e94fef689d9cdee5ec7dbb9e132f
dirty = 1
```

发送方镜像是 RootHide 路径下的 `usr/lib/TweakInject/MeiFlow.dylib`。sourceSHA 与上一轮源码审计记录相同；构建 gitHead/dirty 与当前提交信息要分开，不能仅按提交字符串宣称源码不同。此记录证明该时刻 **Camera 中的主动态库**，不证明 SpringBoard 当前镜像、`MeiFlowCamera.dylib` 或相机后台 hook 的加载情况。

### App 侧：授权、配置存在，但采集随后中断

`Camera`，PID 8821，bundle `com.apple.camera`，AVCaptureSession token `0x28071b180`：

| 时间（+08:00） | 设备记录 |
| --- | --- |
| 12:17:29.885190 | `capture-start-request` |
| 12:17:29.886114 | `capture-interrupted`，`interruptionReason=1` |
| 12:17:29.886190 | `capture-start-return`，约 0.054 秒 |
| 12:17:29.887008 | 第二次 `capture-interrupted`，仍为 1 |
| 12:17:30.210901 / .242315 | 延后读数 `running=false`、`interrupted=true` |

同一会话记录有 `authorization=3`、`videoInputs=1`、`outputCount=3`、`multitaskingSupported=true`、`multitaskingEnabled=true`。本机公开 SDK `AVCaptureDevice.h` 将 3 定义为 Authorized，`AVCaptureSession.h` 将中断原因 1 定义为 VideoDeviceNotAvailableInBackground；该枚举核对不等于私有 iOS 17.1.1 ABI 验证。

预览层读数同时有 `ancestorHidden=true`。但采集本身已经停止，因此暂不能把祖先隐藏认定为首要根因；不能通过强行显示 layer 掩盖采集被拒绝，也不能把 `running=true` 的某个瞬时样本等同于持续有帧。

### mediaserverd 侧：直接阻断条件

从同一已保存归档读取 12:17:25–12:17:35，按 `process == "mediaserverd"` 与目标 PID/bundle/背景状态筛选，得到以下同一客户端证据：

```text
12:17:29.747  _bksApplicationState = ForegroundRunning
12:17:29.747  _layoutState = No Apps
12:17:29.747  _externalDisplayLayoutState = No Apps
12:17:29.747  Updating client with application state "Backgrounded" and layout state "No Apps"
12:17:29.806  captureSession_StartRunning: ... [8821][com.apple.camera] Called
12:17:29.806  ClientStartedSession:1 Cam/Audio:1/1 bg:1 ... multitasking:0 ... shouldRun:0
12:17:29.861  第二次 StartRunning 后仍为 bg:1 / shouldRun:0
```

**可确认的直接失败机制**：这次相机启动请求已经到达媒体服务，但媒体侧最终把客户端判为后台，运行条件不满足。App 可见/active 和媒体服务的布局/后台判定不是同一事实；App 声明允许多任务也没有让该次媒体运行条件成立。

**尚未确认的插件根因**：没有操作时间标记，尚不能把此记录无条件归属到某个具体 Launcher/通知/小窗角色动作；还不知道媒体动态库是否加载、两个 hook 是否安装和命中、live scope 是否包含目标、libSandy/IPC 是否成功。不能在这些缺口下直接宣称 dylib 缺失、权限没开或 hook 类名错误。

## 源码排查链

```text
Service.reconcileCameraAccessScope
  → MFCameraAccessState.publishEntries（SpringBoard 内存控制状态）
  → MFInterprocessBridgeCore，message ID 7，com.xcode.meiflow.ipc
  → mediaserverd 中 MFCameraAccessState.readState
  → owner reply freshness + bundle/role admission
  → FigCapture*Client.hasBackgroundCameraAccess hook
  → 系统媒体运行条件
  → AVCaptureSession / preview / hosted Surface
```

源码入口：`SmallWindow/Service/MFSmallWindowService+Diagnostics.inc:61-85`、`Runtime/MFCameraAccessState.m:12-56`、`Runtime/MFInterprocessBridgeCore.m:1193-1210`、`Runtime/MFCameraDaemon.m:18-70`、`Runtime/MFAppLifecycleDiagnostics.m:19-110`。

当前范围只允许符合条件的 opening/Lightweight/Mini；锁屏、Switcher 遮挡、关闭、EdgeHidden、WorkspaceFull retained 等路径不能误获后台相机范围。落盘的 camera-state plist 是诊断副本，不能代替实时 IPC。hook 只在构造函数安装一次；是否需要有界重试必须先获得类/方法可用性的设备证据。不得用全局返回 YES、修改系统隐私授权或无限延长旧 scope 作为修复。

## 第一轮人工操作：同一入口对照

保持 USB 连接、解锁、竖屏。关闭视频通话等其他相机使用者；不重装、不 reload、不强退目标进程。先只测试系统相机，不混入微信扫一扫或聊天拍摄。

1. 记录手机开始时间，关闭现有小窗，从桌面全屏打开系统相机，观察约 5 秒，记录是否正常及相机指示点。
2. 正常返回桌面，不从后台杀掉相机；从原先可打开相机小窗的入口进入 Lightweight，观察约 5 秒，记录黑屏、错误提示和指示点。
3. 不退出该相机页面，从小窗切回全屏，观察约 5 秒，记录是否自行恢复。
4. 关闭相机/小窗，记录结束时间与上述三个结果。若普通全屏本身黑屏，明确报告，不能把它算作小窗专属问题。

第一轮不拍照、不发消息、不调用扫码结果、不做 Mini/Edge/锁屏矩阵。收到对应时间与观察结果后，按同一 PID/session/时间段回读系统归档；不声称助手在回复后持续后台监听。

如需要精确人工 marker，本地终端可运行 `python3 tools/capture_camera_diagnostics.py`，操作前输入 1/2/3/4，完成后 q；脚本最多采集 600 秒，只保存选定项目事件，不自动操作手机或使用 SSH。归档读取工具为 `tools/analyze_camera_archive.py`。

## 逐步实施与退出条件

| 阶段 | 内容 | 状态 / 退出条件 |
| --- | --- | --- |
| 0：保存现场 | 源码、USB 日志、候选主镜像、媒体后台判定 | 已有上述局部证据，非全链路验证 |
| 1：关联动作 | 全屏→小窗→全屏，对齐设备时间、PID、Session | 待用户操作；正常与失败对照均记录 |
| 2：补齐断点 | 媒体镜像 UUID、hook capability/命中、IPC、live scope | 待验证；有明确拒绝维度再改代码 |
| 3：最小修复 | 单一根因、针对性回归、构建新候选、核对 loaded UUID | 未开始；复测当前用例及撤销/无关 App 不放行 |
| 4：职责收敛 | 诊断只读；独立 scope 决策/发布接口；保留单一 canonical state | 未开始；每次迁移有行为回归与设备对照 |
| 5：扩大矩阵 | 微信/QQ 扫一扫、Mini、Edge、关闭、锁屏、后台及相机竞争 | 前述用例闭环后逐项测试，不一次混合操作 |

架构上已确认 `Service+Diagnostics.inc` 在只读诊断代码旁同时包含真实授权范围写入。后续应分离只读采样和 Camera scope 的决策/发布责任，而不是复制第二份 scope 或单纯移动 `.inc`。本轮不进行该重构，以保留缺陷现场。

## 本轮验证

`capture_camera_diagnostics.py` 在实际 USB 设备上完成 12 秒被动采样并正常停止；`analyze_camera_archive.py` 安全解包实际 tar，系统日志读取器退出 0。以下五组聚焦测试及其后的 `git diff --check` 退出 0：

```text
tests/MFCameraAccessPolicyTests.sh
tests/MFCameraIPCBridgeTests.sh
tests/MFCameraDaemonHooksTests.sh
tests/MFCameraScopeLifecycleTests.sh
tests/MFAppDiagnosticHooksTests.sh
```

这些脚本输出的 `camera-access-hook valid=1` 是 Mac 测试夹具，不是设备媒体进程证据。未重跑完整发布 suite，未做新候选 Final 构建、设备安装、镜像重载或修复后视觉验收。
