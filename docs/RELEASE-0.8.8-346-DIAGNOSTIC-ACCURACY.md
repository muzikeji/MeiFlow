# 0.8.8-346：诊断统计与多模块身份修正

日期：2026-09-21。用户要求把 44EDDEBE 日志核对后已经实施的修正打包，用新包测试其他问题。本次不连接、安装或重载手机，不修改 Camera 放行、Scene 所有权、快照私有接口调用顺序或窗口角色业务。

## 相对 345 的修改

生产逻辑变化集中于 `Runtime/Diagnostics/MFDiagnosticSessionStore.m`：

1. 将正常 `native-stream-started` 诊断行分类为信息，分别记录 `sourceStderrLines`、`sourceInfoLines`、`sourceWarnings` 和实际 `sourceErrors`。未知内容作为警告保留，实际源错误仍影响采集完整性；标准错误原始字节不被删除。
2. 同一进程的 `meiflowImages` 按镜像 UUID 与路径分别保留，避免设置进程中的主插件和设置 bundle 身份互相覆盖。旧 `meiflowImageUUID` 兼容字段仍表示最后观察值，不用于证明只有一个模块。
3. 新增 `sourceDiagnosticClassificationRevision=2` 供后续日志分析区分旧统计语义。保留 schema 3、无产品时长/容量/报告数量/导出配额、原始数据先写入、ZIP64 和逐文件哈希核对。

`control` 升为 346，使新包不会覆盖旧 345 的候选身份。沿用 345 的全部六项工具签名权限、安装 preflight、服务身份匹配及无需启动旧工具的升级清理路径。已有 345 包不修改、不删除。

## 实机证据边界

用户已报告相机冷启动小窗可用。[44EDDEBE 归档核对](AUDIT-2026-09-21-142142-LOG.md) 提供了已有 Scene 入窗、关闭后二开和回全屏的证据；当时主插件/设置/collector 为 345，mediaserverd 的 Camera 为 344。不能把这些旧加载结果记成 346 的实机通过。

快照 context-save 的 `NSInvalidArgumentException` 和约 1.45 秒回全屏仍为待定位事项。本次不为它们实施未经验证的业务改动，也不宣称修复了所有其他问题。

## 产物与验证

| 项目 | 值 |
| --- | --- |
| 文件 | `packages/com.xcode.meiflow_0.8.8-346_iphoneos-arm64e.deb` |
| 大小 | 1,013,692 字节 |
| 包 SHA-256 | `ebec56e6f0a7717067db014b6e27d4c5fca394d15fbf25863ec44d936eee06e2` |
| 源码输入 SHA-256 | `82c345f97d2c5a15adbf15143923683c981f68e475f72d82c507f33c7fbb464c` |
| 主插件 UUID | `F39D719B-0E3A-3A5E-A38C-D8B57456066D` |
| Camera UUID | `75A819A9-956A-3262-9C80-50DC7DD060B9` |
| 设置 UUID | `86E23589-557F-3EEF-A2F6-F32E276AA6EC` |
| 采集工具 UUID | `C8E2332D-286B-3D66-A649-EC6320144220` |

Final 构建退出 **0**，完整输出：`device-access/offline-346-build.log`。实际 deb 校验退出 **0**，四个二进制的架构、UUID、签名存在性、版本和源码摘要已核对；采集工具实际签名中全部六项 RootHide/日志权限与输入一致，12 个 plist、维护脚本可执行位、升级恢复及服务健康检查已核对。机器结果为相邻的 `com.xcode.meiflow_0.8.8-346_iphoneos-arm64e.verification.json`。

完整 `bash tests/run.sh` 退出 **0**，命令回包确认 `SUITE_EXIT=0`，完整记录为 `device-access/offline-346-tests.log`。其中 44EDDEBE 的启动行误报、多模块身份、原始 stderr 保留回归通过；真实 collector IPC、安装恢复/身份检查、Store、pipe 尾部、ZIP64 和无配额接线检查继续通过。本轮 ZIP64 常规用例处理 145 MiB + 37 字节，未重复执行 344 曾运行的 4 GiB 用例。

`git diff --check`、安装脚本语法及发布文档链接检查通过。旧 345 包 SHA-256 仍为 `83beb447e700e5346c0e818623c35ffe43cf7f3a51b04aaa22bc8837ab1171e9`，未被覆盖。

本轮不执行手机安装或重载。包生成与离线通过不等于新版本已在设备上运行；实际日志权限、设置交互和其他功能由用户后续测试确认。

## 安装和测试

先停止当前采集并保留旧报告，再用完整 346 deb 覆盖升级，无需卸载或重置。安装器应确认匹配的 346 诊断服务；这不会自动开始采集。按现有 RootHide 流程重载并重新打开设置与要测试的 App。

先确认开关启动后系统事件增长，关闭后可分享完整 ZIP；随后每个独立问题单独采集。记录操作入口、操作顺序、预期与实际结果，以及异常相对开始时间。等待或部分采集也保留报告，不反复清空重试。

仅重载 SpringBoard 不证明媒体进程已换用新 Camera。346 的相机代码无业务变化，先依据报告里记录的模块身份判断，不为了版本数字一致主动重启媒体服务。
