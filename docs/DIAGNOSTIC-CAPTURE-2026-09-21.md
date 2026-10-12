# 342 诊断采集接入与相机对照结果

> 历史草稿：342/343 的双实现、限额及打包阻断已由 [344 统一诊断候选](RELEASE-0.8.8-344-DIAGNOSTICS.md) 替代。当前使用方法和能力边界以 344 为准，本页保留当时问题证据，不再指导当前实现。

本页记录 2026-09-21 的源码接入和验证边界，不代表候选已安装、采集端口已在手机上验证或相机缺陷已修复。

## 用户本次对照操作

用户反馈：普通全屏正常；Lightweight 小窗最初正常，约两秒后画面模糊、疑似不再实时，按钮仍可点击；同一页面切回全屏自行恢复；退出后相机指示点消失。具体开始时间没有填写，不能把本次操作直接归到旧归档中的某个 Session。

已有归档 `device-access/camera-baseline-20260921-121821-790226/archive-camera.ndjson` 中，2026-09-21 12:17:29–12:17:30（+08:00）的 Camera PID 8821、Session `0x28071b180` 出现 `capture-interrupted` / `interruptionReason=1`，后续 `running=false`、`interrupted=true`；其 `authorization=3`、videoInputs=1、multitaskingEnabled/Supported=true。该记录支持曾发生过实际采集被中断，不只是一个静态 UI 颜色问题。它不证明本次两秒变化的具体插件根因，也不证明媒体 dylib 已加载。

下一轮应关联同一采集时段内的媒体模块 identity、hook readback/命中、SpringBoard camera scope、业务 IPC 结果、AVCaptureSession 中断及预览状态。不得全局返回 YES、改写系统隐私授权或无限延长过期 scope 来掩盖失败。

## 本轮已写入的插件日志路径

```text
设置：采集诊断日志开关
  -> 独立 control IPC（仅 Preferences 的 libSandy profile）
  -> SpringBoard MFDiagnosticCollector / serial Store

主插件、App 内注入、MeiFlowCamera 的源码 NSLog
  -> MFDiagnosticLog（不 hook App/System 的 NSLog）
  -> 有界进程内队列、独立 event IPC
  -> 同一 session 的 NDJSON .log

设置：诊断日志报告
  -> 列表 -> 有界预览 / 分块导出 / 手动确认删除
```

相关文件：`Runtime/Diagnostics/MFDiagnosticLog.*`、`MFDiagnosticIPC.*`、`MFDiagnosticCollector.*`、`MFDiagnosticSessionStore.*`、`MFDiagnosticPaths.*`、`MFDiagnosticRedaction.*`、`prefs/MFDiagnosticSettings.*`。`Makefile` 中显式的编译列表是活动接线依据。

开关以服务端回读状态为准，不把 preference 写成功当成采集启动成功。停止绑定 exact session，不能让旧页面的 stop 关闭新会话；停止时间之后的新事件拒绝，此前的在途批次有两秒有界 drain。重启遗留报告标记 interrupted，恢复时间不伪装成真实崩溃时间。文件名包括开始时间、结束时间和短 UUID，并保留起始时区偏移。路径为 SpringBoard 当前文件系统视图下的 `Library/Caches/com.xcode.meiflow/DiagnosticLogs`；App 客户端不直接写这个目录。

当前 Store 与界面已对齐为每次 128 MiB / 30 分钟、总量 512 MiB / 20 份；配额满时拒绝新采集，旧报告必须由用户导出并确认删除，不静默清理。完整导出按 32 KiB 分块写临时文件，预览最多 256 KiB。关闭 collection 不改变原有系统 NSLog 输出。日志可能包含 App、会话标识等；敏感键和 URL query 只是尽力过滤，不承诺完全匿名。

各进程首次参与会记录构建/source SHA/loaded-image UUID。客户端声明的 PID/身份不是 CFMessagePort audit-token 鉴权证明；接收到 hello 可以作为本机调试的参与证据，但缺失 hello 不能断言模块不存在。媒体 hook 的只读快照不会重新安装 hook 或改变相机权限。

## 并行实现与发布阻断

核对期间工作区另有修改持续写入 `MFDiagnosticLogSource.*`、`MFDiagnosticIdentityReporter.m`、`Diagnostics/`、`layout/DEBIAN/` 与 LaunchDaemon/profile 等文件。其方向是独立程序读取系统统一日志，与本轮 source-only 插件日志 IPC 的运行责任不同。这些修改被保留，不能按文件存在就宣称已经接入，不能同时把两套控制入口记为唯一采集 owner。

首次 `./build.sh FINALPACKAGE=1` 因默认 `../theos-roothide` 不存在而失败。随后使用已存在的工具链：

```sh
THEOS_ROOTHIDE=/private/tmp/meiflow-task6-final.qE3vNk/theos ./build.sh FINALPACKAGE=1
```

主动态库、Camera 动态库和 Preferences bundle 均完成 arm64e 编译、链接、签名；包阶段退出 2：新增 `postinst` 权限是 0644，打包器要求可执行。进一步核对发现该安装脚本要求 `meiflow-diagnostics --install`，而当时根 Makefile 尚未包含相应工具子项目。因此不能只 chmod 后就把包交付；必须先收敛采集 owner、工具构建/安装和日志来源，再完整重建验包。未删除并行文件来绕过失败，未安装候选，未重启 SpringBoard 或 mediaserverd。

## 验证结果

`sh tests/MFDiagnosticCaptureTests.sh` 已退出 0：实际 Store 的幂等、旧 session 拒绝、停止边界/在途接收、重启恢复、数量和大小配额、文件权限、路径/分页边界及 I/O 失败；以及开关/报告接线、control profile 限定、主/Camera 记录器接线。独立 Logger/IPC/Collector 使用 macOS Foundation 完成语法检查。以上不包含 iOS 的实际跨进程 profile 授权与 UI 点按行为。

完整 `bash tests/run.sh` 已在 2026-09-21 12:46（+08:00）退出 0，尾部包含新增诊断测试的两条 PASS；`git diff --check` 也退出 0。该结果不覆盖未接入 runner 的另一套守护进程采集实现，也不能替代打包、手机安装和真实端口/操作验收。后续任何并行修改仍需重新验证。

本轮 root SSH 登录实际得到 `UNIX authentication refused`，没有获得 root shell；密码未落盘。USB 历史日志和登录认证是两条独立证据，不混为一谈。

## 新候选完成发布后的一次采集流程

1. 安装并核对当前包及实际加载镜像；媒体模块需要独立确认，不能以主插件的重载代替。
2. 在设置开启采集，确认服务端已开始；从普通全屏相机观察五秒，记录是否实时。
3. 进入 Lightweight，保持约八秒，记录首次模糊/停帧的秒数、按钮响应和相机指示点；再切回全屏观察五秒。
4. 退出相机后关闭采集，在报告页核对参与进程，导出日志，并附手机显示的开始时间、四步观察和入口名称。首次只测系统相机，不混入微信扫一扫、拍照、发送或其他敏感操作。

缺少实际加载/媒体参与证据时明确报告缺口；不能用离线 fixture 的 hook 输出填补实机证据。
