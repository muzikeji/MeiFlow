# 0.8.8-345：诊断工具 RootHide 启动与升级修复

日期：2026-09-21。用户最新反馈为 **344 已在手机安装成功，尚未做操作测试**。此前提交的安装失败输出保留为故障证据，不再据此声称手机当前仍处于半配置状态。本轮不连接、安装或重载手机。

## 产物身份

| 项目 | 值 |
| --- | --- |
| 文件 | `packages/com.xcode.meiflow_0.8.8-345_iphoneos-arm64e.deb` |
| 字节数 | 1,012,894 |
| 包 SHA-256 | `83beb447e700e5346c0e818623c35ffe43cf7f3a51b04aaa22bc8837ab1171e9` |
| 源码输入 SHA-256 | `368cb4c60d269ce07fd6bb4749e5a09e5b354c7826f45ee771d656bd710431f0` |
| MeiFlow.dylib UUID | `E8DB2559-EB25-30FC-B955-52A59C4708CF` |
| MeiFlowCamera.dylib UUID | `514BFC57-2B2A-34CF-BBBE-40870B53583E` |
| MeiFlowPrefs UUID | `C70E813B-040D-36E6-A498-0EA676D366E9` |
| meiflow-diagnostics UUID | `ADD7073F-5039-3BE5-8F11-78428AA73021` |

Final 构建退出 0，日志为 `device-access/offline-345-build.log`。产物校验退出 0；四个二进制均为 arm64e，源码摘要一致。实际工具签名包含全部六项权限，12 个 plist 和两个脚本已核对。机器结果为相邻的 `com.xcode.meiflow_0.8.8-345_iphoneos-arm64e.verification.json`。RootHide 动态库路径仍由设备运行环境解析，未通过打包器伪造设备可达性。

## 修复范围

344 的 `meiflow-diagnostics` 在设备曾报 `Library not loaded: @loader_path/.jbroot/usr/lib/libroothide.dylib` / `errno=1` / exit 134。检查 344 实际签名确认只包含 platform 与两个 logging 权限，缺少 RootHide 官方列出的三个基础权限。该配置遗漏已证实；当时设备的 `.jbroot` 路径、用户后来如何完成安装及当前运行状态未重新读取，不把缺少权限当作已经排除所有其他原因的实机结论。

345 在 `Diagnostics/entitlements.plist` 为独立工具补充：

```text
com.apple.private.security.no-sandbox
com.apple.private.security.storage.AppBundles
com.apple.private.security.storage.AppDataContainers
```

官方依据：[RootHide base entitlements](https://github.com/roothide/Developer/blob/main/entitlements.md)。权限只用于独立诊断可执行文件（包括其 `--stream` 模式），不注入修改目标 App 的系统隐私授权。日志权限和原有 platform 权限保留。

## 安装和升级合同

`postinst configure` 先调用新工具 `--preflight`，确认程序能够进入入口、RootHide resolver 对应的动态库已加载、映射后的运行库路径可读；此步不创建日志会话。随后调用 `--install`，注册诊断服务，并通过只读 `status` 请求核对服务报告的 UID、PID、版本、源码摘要和自身 UUID。只有身份匹配且存储状态正常才返回安装成功。10 秒期限仅用于安装健康检查，不限制用户日志采集时间。

可以在安装器中看到：

```text
roothide-executable-preflight ... ok=true
MeiFlow: diagnostic-service-ready version=0.8.8-345 ... captureEnabled=0
```

`--check-service` 可单独执行同一只读服务检查。健康回包字段是诊断服务自报事实，不是对任意 IPC 发送者的 audit-token 身份认证；它也不证明系统日志权限已实际产出事件。

`prerm` 不再执行即将被替换的旧工具；只通过系统 `launchctl` 操作 `system/com.xcode.meiflow.diagnostics`。处理 remove、upgrade、deconfigure 和 failed-upgrade。旧 344 prerm 若启动失败，dpkg 可调用新包的 failed-upgrade 路径继续升级。服务已不存在时幂等成功；system domain 不可访问、服务仍注册等情形保留非零错误。不会删除原始报告、篡改 dpkg 状态、创建全局 `.jbroot` 链接或重启 SpringBoard / mediaserverd。

升级恢复依据：[Debian maintainer-script flow](https://www.debian.org/doc/debian-policy/ch-maintainerscripts.html)。实际手机升级结果由用户安装日志核对，离线脚本夹具不能替代实机。

## 验证加强

- `tests/MFDiagnosticInstallTests.py` 直接运行真实 postinst/prerm，用隔离的 helper / launchctl 夹具验证正常升级、旧工具失败恢复、重复执行、已停止服务、失败传播和报告保留；不调用主机 launchd。
- `MFDiagnosticCollectorTests.m` 验证实际 status 回包，并拒绝错误版本、摘要、UUID、非 root 身份和无效 PID 的健康结果。
- `tools/verify_diagnostic_package.py` 从包中重新提取签名，逐项核对全部六项权限及与输入 plist 的一致性；记录所有 Mach-O 动态依赖，并核对安装自检代码已进入产物。仅有 LC_CODE_SIGNATURE 或编译成功不再算权限检查通过。
- 原有采集存储、原始字节、尾部排空、ZIP64、校验哈希、无时长/容量/报告数量/导出配额测试继续执行。

本轮专项回归与完整 `bash tests/run.sh` 均退出 **0**；完整记录为 `device-access/offline-345-tests.log`，命令回包确认 `SUITE_EXIT=0`。Final 构建和实际包校验均退出 **0**，包身份见上表及 `packages/*.verification.json`。`git diff --check`、安装脚本语法和发布文档路径核对通过。校验不执行 iOS 二进制，不承诺手机上动态依赖、libSandy 或 LoggingSupport 已通过；344 后的本机用户操作仍以用户后续日志为准。

## 安装后的首轮验证

从已安装的 344 升级到 345，无需先卸载或清空设置。先确认安装器成功配置并出现 matching diagnostic service 的确认，再按既有 RootHide 流程重载。进入设置 → MeiFlow → 诊断日志采集，首次只开启一小段时间并关闭，确认系统事件增长、报告生成、完整 ZIP 可分享。随后再采集全屏相机 → Lightweight 直到异常 → 全屏恢复 → 退出这组操作。

若日志源等待或失败，也导出该报告；不要把“包已配置”“服务可连接”当成“已读到设备日志”。仅重载 SpringBoard 不能作为 Camera 模块已重新加载的证据，依据报告中的 UUID 核对。本轮不修相机停帧业务，以免诊断部署修复与相机行为变化混杂。
