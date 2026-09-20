# MeiFlow 340 基线

核对日期：2026-09-19。

本文是当前工作树的单一基线入口。生产接线以 `Makefile`、`MeiFlow.plist`、`MeiFlowCamera.plist`、`control`、`Tweak.xm:%ctor` 和实际调用链为准；335→338 架构演进见 [`OWNERSHIP-MIGRATION-2026-09-18.md`](OWNERSHIP-MIGRATION-2026-09-18.md)，339 回归修复见 [`AUDIT-2026-09-19-OFFLINE-STABILIZATION.md`](AUDIT-2026-09-19-OFFLINE-STABILIZATION.md)，340 横屏冷启动和 Mini 几何修复见 [`AUDIT-2026-09-19-LANDSCAPE-COLD-MINI.md`](AUDIT-2026-09-19-LANDSCAPE-COLD-MINI.md)。

## 项目身份

| 项目 | 当前值 |
|---|---|
| Package | `com.xcode.meiflow` |
| Product | `MeiFlow (魅流)` |
| Package version | `0.8.8-341` |
| Architecture | `iphoneos-arm64e` |
| RootHide scheme | `roothide` |
| Deployment target | iOS 17.1 |
| Runtime gate | 精确 iOS 17.1.1 |
| Main injection | SpringBoard、Preferences、UIKit、QQ/微信通知扩展 |
| Camera injection | `mediaserverd` |
| Report schema | 68 |

## 当前生产接线

`Tweak.xm:%ctor` 先检查 17.1.1，再按 bundle/process/extension 身份分派：通知扩展只安装 exact identity probe 后返回；`com.apple.Preferences` 走窄分支并返回；其他非 SpringBoard UIKit App 才进入 Scene/Lifecycle/Keyboard/Barrage client；微信、QQ、抖音主进程进入各自平台 runtime；SpringBoard 启动全局服务并延迟准备 SmallWindow root/native router。Diagnostics 的两阶段安装由 `installHooksIfNeeded` + `setNativeRouter` 表达，不是两个诊断服务。

`Makefile` 显式列出 Runtime、Barrage、QuickReply、SmallWindow、factory-reset 和 camera target。`.inc` 通过所属 `.m` 进入生产代码；文件存在不等于生产接线。

## 当前 ownership 与稳定性合同

- QuickReply：`MFPlatformQuickReplyHookCoordinator` 唯一持有 hook/original IMP/admission/associated keys；Runtime 只作为 sink。`MFQuickReplyRuntimeValueProbe` 是无状态值策略。
- Shell：`MFSmallWindowShellGeometryPlan`、`MFSmallWindowShellInputContractPolicy` 和 `MFSmallWindowSurfaceProbe` 只负责纯计划/evaluator/read-only observation；Presenter 仍是 UIKit mutation owner。
- Router：唯一持有 typed `workersByBundle`、Registry、root queues、retained tasks 和 generation。
- Worker：单 bundle `SessionContext`/Coordinator/Presenter/Scene provider/callback generation；`MFSmallWindowWorkerExecution` 负责 local identity、Presenter binding 和 report command。
- Service：façade 与跨边界协调；旧 `workersByBundle` 下标通过独立 `MFSmallWindowFacadeLookup` 派生，不保存第二份 map。lock witness 使用 typed Worker。
- Lightweight 使用自己的 input owner；MiniShield 才要求 Mini owner。两者不能交叉作为稳定合同。
- Router 的 retained task 是唯一 canonical map；Worker façade teardown 不执行第二份 map cleanup。
- SurfaceProbe 传播内部 view/layer 祖先可见性；staging root reveal 由 Presenter 外层合同负责。
- 微信 contact/avatar 暂未 ready 会继续当前 generation 的有界 inventory round；notification lookup 区分 never-ready、confirmed unavailable、in-flight 和 confirmed empty。
- 抖音 native inventory update 使用 requested/active/committed revision 做稳态 final-full 收敛；首次空值不能清理，已有完整提交后的确定空值才是 authoritative-empty。
- Direct Cold 的等待内容由 SpringBoard Scene placeholder provider 生成；MeiFlow 不读取目标 App storyboard、不截图、不生成图标卡，只承载系统返回的 UIView 并在 live client layer ready 后原位交接。display basis 暂未稳定、但物理 display 已横屏且 UIKit display→root mapping 可解析时，首次可见壳体直接采用横屏 Workspace 几何；root/Scene 仍是竖屏本地坐标不会被误判为物理竖屏。
- 横屏从 Lightweight 新进入 Mini 时固定使用物理安全区上边，左右仍由 pending/persisted/current-side 规则决定；已经处于 Mini 的自由拖动、取消、Edge 恢复和失败回滚通过显式 one-shot restore disposition 保留原 Y。

## 证据标签

- **源码接线**：当前 Makefile/filter/`%ctor`/调用链存在。
- **聚焦离线通过**：指定 source guard/fixture 退出 0。
- **完整离线通过**：`unset DEVELOPER_DIR; bash tests/run.sh` 退出 0。
- **构建通过**：`./build.sh FINALPACKAGE=1` 退出 0。
- **包结构通过**：SHA/UUID/payload/架构已检查。
- **当前真机通过**：同一候选包有设备安装、loaded UUID、日志和操作结果。

不能把其中一种标签升级成另一种标签。

## 335–340 本地产物

| 版本 | SHA256 | `MeiFlow.dylib` UUID | `MeiFlowCamera.dylib` UUID |
|---|---|---|---|
| 335 | `064abb816a3b48c2563f406ec8b647fec2def0aeff18c2b8ba81449e686c0d32` | `8F4C8D71-61AD-3302-ACAD-DCD47FA1B535` | `FA3FBDC0-97B2-36E1-AAA6-A190AC34BD8F` |
| 336 | `969e9e2222f0d43e69cb67a86df33363995edb2f8217fa220b8b3a086c9e29e1` | `00ACD216-8E98-3740-9B97-C6A0E6D2950A` | `23CA7157-BCB6-31AC-8827-CB765CE01FB0` |
| 337 | `e8ad7a2894e50d8d9e10332f30061835e1f1f6faeea4013f05ee0e129811280a` | `AF73F477-1DC2-37EC-A241-9A4B2FCD04DD` | `424C166B-BBD0-3B35-8B40-36CF5F38687F` |
| 338 | `d20c4c3f589649e6680fe079c0fa8bc75ad7d42a728da522fac74afc2e864d5d` | `710D9F9F-BF7C-3E86-B68E-349BBCC45BDE` | `80623C26-23B4-3DF1-A3F8-F08F226039DC` |
| 339 | `a9b4de6bb63888b2c27fd544d421be2fdccf9a25843e499baabaf8b0264e1955` | `C5BC2A46-A493-3D80-97DF-3AD95E7F3CDB` | `1CEC5092-1C76-307F-8C1B-ECE61109D5D8` |
| 340 | `4aa6a9f692a3bcadd32ac21db588155e2874b791b59897fa6ca203eb4ab49242` | `0C8A38C0-B468-3B43-9878-FD5DE01A52CE` | `AA76005E-5566-340B-AACC-5418516F26C6` |

这些是本地产物身份，不是设备 loaded 证据。

340 的嵌入式 production source SHA256 为 `2c6992c450783df3629113d16628c6df9b662f6cc8ff8b047b2bb98039c9747a`，与当前排除 docs/tests/artifacts 后的生产输入重新计算值一致。Preference bundle 可执行文件同样为 arm64e，UUID 为 `37367202-7683-3624-9208-9CEAE1BC834B`；包内 control、payload 路径和 10 个 plist 均已通过 archive/语法结构核对。

当前工作树审计还发现：340 包的 `Library/libSandy` payload 仍包含旧 `MeiFlowQuickReply.plist`（端口 `com.xcode.meiflow.quickreply.ipc`），而当前 Transport 使用 QQ、抖音和 WeChat V2 三个端口；旧 profile 与旧 source-test 断言属于待清理的历史资源，不能当作当前 WeChat QuickReply 接线证据。V2/QQ/Douyin profile 还保留 `com.apple.Preferences` 的 AllowedProcesses 条目，但 `%ctor` 的 Preferences 分支只安装设置图标 hook；是否需要继续保留该授权需单独核对。

## 验证与设备边界

340 当前已在默认工具链下完成：

```text
unset DEVELOPER_DIR; bash tests/run.sh       # exit 0
./build.sh FINALPACKAGE=1                    # exit 0
git diff --check                              # exit 0
```

Xcode/Apple SDK license 已由用户接受；`xcodebuild -license check`、`xcrun --find clang`、`xcodebuild -version`、完整测试和 Final 构建均退出 0。`xcodebuild -checkFirstLaunchStatus` 单独仍返回 69 且无错误文本，因此不能再把它等同于 license 未接受或项目无法构建；真实构建链已经通过。这个事实不证明 RootHide/libSandy、私有 Scene/FrontBoard ABI 或设备 E2E。

此前 `device-access/334-runtime-boundaries-20260918/verification.json` 记录的是旧候选 334 的安装/reload/loaded UUID。用户表示已自行安装过此前最新包，但当前没有独立核对 340 包对应的设备 loaded UUID、横屏冷启动首帧、横屏 Mini 上角、QQ/微信/抖音 native route、Barrage 旋转或多 Scene/多账号矩阵，因此当前 340 不能标记为真机通过。
