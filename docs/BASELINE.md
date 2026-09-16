# MeiFlow 332 基线

核对日期：2026-09-16。

本文是当前工作树的单一基线入口。生产接线以 `Makefile`、`MeiFlow.plist`、`MeiFlowCamera.plist`、`control`、`Tweak.xm:%ctor` 和实际调用链为准；本页只记录本次收口时已经重新读取或执行的事实。历史设备和 ABI 资料位于 [`history/`](history/)，不自动证明 332 已在设备上通过。

## 项目身份

| 项目 | 当前值 |
|---|---|
| Package | `com.xcode.meiflow` |
| Product | `MeiFlow (魅流)` |
| Package version | `0.8.8-332` |
| Architecture | `iphoneos-arm64e` |
| RootHide scheme | `roothide` |
| Deployment target | iOS 17.1 |
| Runtime gate | 精确 iOS 17.1.1 |
| Main injection | SpringBoard、Preferences、UIKit、QQ/微信通知扩展 |
| Camera injection | `mediaserverd` |
| Report schema | 68 |

`MFVersion.h` 的产品版本 `0.8.8`、内部 build `808`、report schema `68` 与包版本分开管理；包修订号用于候选身份，不改变运行时支持范围或报告 schema。

## 编译集合

当前 Makefile 主 target 显式列出 148 个 `.m/.c` 和 1 个 `Tweak.xm`，按 Runtime、Barrage、QuickReply、SmallWindow 和 factory-reset 分组；媒体 target 编译 4 个相机/Runtime/IPC `.m`，其中 3 个与主 target 共用。`.inc` 文件通过所属 `.m` 编译单元进入生产代码，目录中存在但不在 Makefile 的旧实现不属于生产接线。

## 运行时分派

`Tweak.xm:%ctor` 先检查 17.1.1，再按 bundle、process 和 extension 身份分派：通知扩展只安装 probe 后返回；普通 UIKit App 启动客户端状态链；微信、QQ、抖音主进程进入各自平台 runtime；SpringBoard 启动全局服务并延迟准备 SmallWindow root/native router。

## IPC 拓扑

Runtime、Barrage、Scene、Keyboard、Camera 共用 `com.xcode.meiflow.ipc`，通过 message ID 和状态域隔离。QuickReply 使用三组独立的平台 transport。Darwin notification 只负责唤醒或撤销，不代替可靠 payload。

## 状态所有权

- SmallWindow root 持有跨 bundle worker、Registry、角色计划和全局队列。
- worker 绑定单一 bundle 的 Context、Coordinator、Presenter 和 Workspace 事务。
- Registry 使用 `recordsByBundle[bundleIdentifier]`，当前一个 App 只有一个 Session/浮窗记录。
- Lightweight、Mini、EdgeHidden 各自最多一个；WorkspaceFull retained 不占浮动槽位。
- QuickReply 共享 Dock 外壳，但平台 identity、inventory、unread、empty-state、Store 和 native route 独立。
- Barrage 只向系统确认的全屏横屏宿主投递，并在准入失效时按 fail-drop 合同清理。

## 证据标签

- **源码接线**：当前 Makefile/filter/`%ctor`/调用链存在。
- **聚焦离线通过**：本轮指定的纯逻辑或 source guard 退出 0。
- **完整离线通过**：本轮完整 `tests/run.sh` 退出 0。
- **构建通过**：本轮 `build.sh FINALPACKAGE=1` 退出 0。
- **包结构通过**：包身份、payload、架构、签名或 UUID 已检查。
- **当前真机通过**：同一 332 包绑定设备安装、日志、操作步骤和结果。

不能把其中一种标签升级成另一种标签。

## 当前树和包关系

本轮从分支 `codex/meiflow-stabilization-08859`、旧 HEAD `301a9b1` 的完整工作树收口；既有代码修改被保留，未 reset 或回退。唯一的本地基线提交是包含本页的提交；最终 332 包在提交后重新构建，包内生成身份应记录该提交与 `dirty=NO`。包身份回执保存到 `packages/com.xcode.meiflow_0.8.8-332.identity.json`，其中包含完整 HEAD、源码 SHA256、包 SHA256、dylib UUID 和构建命令。

2026-09-16 本轮完整 `DEVELOPER_DIR=/Library/Developer/CommandLineTools bash tests/run.sh` 退出 0。过程中修复了两处 ARC Objective-C→`const void *` 显式桥接，并修正 Fullscreen visual preparation 的过期判断顺序，让过期事务进入原有回滚路径；对应真实生产片段夹具已补齐 Runtime helper 依赖并通过。

本机 Xcode 许可证尚未完成系统级确认，直接使用 Xcode DeveloperDir 的系统工具会在编译前退出。本轮使用已存在的 CLT 工具链和 Xcode iPhoneOS SDK完成构建，未修改系统设置：

```sh
DEVELOPER_DIR=/Library/Developer/CommandLineTools \
THEOS_PLATFORM_SDK_ROOT=/Applications/Xcode.app/Contents/Developer \
PREFIX=/Library/Developer/CommandLineTools/usr/bin/ \
SYSROOT=/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk \
ISYSROOT=/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk \
./build.sh FINALPACKAGE=1
```

332 的设备安装、重载和 E2E 未执行。旧的 331 包不作为当前包。
