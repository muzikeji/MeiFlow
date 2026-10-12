# 历史快照：原 BASELINE.md（2026-09-23 整理前）

保留整理前原文；相对链接以原位置解释。本文不作为当前导航或验证结论。

当前候选 **353**，完整回归、Final 构建及实际包校验均退出 **0**。针对 677E99EB 录屏/日志的全屏边界，预挂载未激活的真实接收视图，再激活并复用同一宿主；回全屏增加与显示刷新同步的视觉观察。Mini ↔ 轻量按已通过的用户实测基线保留。本轮未操作手机，交付身份及验收边界见 [353](RELEASE-0.8.8-353-PREPARED-RECEIVER.md)。

**当前候选 352：完整回归、Final 构建与实际包校验退出 0，未实机验证。** BF4E85E6 确认 351 的提前让出和释放后图层接力已命中，仍不能等同于无黑帧；352 只处理准确回全屏请求的重复系统动画及后续目标观察。见 [352 记录](RELEASE-0.8.8-352-FULLSCREEN-NATIVE-ANIMATION.md)。

**当前候选351，完整回归、Final构建及实际包校验均退出0。** CB9413E5 的成对 Presenter/view 证据驱动显示交接修补；具体产物身份、测试结果与待完成的实机验收见 [351记录](RELEASE-0.8.8-351-SCENE-VISUAL-TRANSFER.md)。以下为历史基线。

**当前候选350：完整回归、Final构建与实际deb校验通过。** 输入349实机证据及新包身份见 [350记录](RELEASE-0.8.8-350-PERSISTED-PLACEMENT-STARTUP.md)。本次未在设备安装；全屏闪黑未宣称修复。以下旧基线保留历史。

**当前候选 349。完整回归、Final 构建、实际包验证均退出 0。** 本轮先核对原工作树 source SHA 与 348 设备日志一致，再复现并修正 P0/P1；P2 新核查确认已有托管 session readiness 检查，但它不是系统全屏目标首帧证据。最终产物与验收边界见 [349 发布记录](RELEASE-0.8.8-349-PRESENTATION-CONTINUITY.md)。不将离线测试或用户此前相机成功结果扩大为 349 设备验收。以下为历史状态。

**当前候选 348。** 修复用户实测的服务不存在返回 113 被判安装失败，以及旧保存横坐标覆盖新的横屏默认间距。完整回归、Final 构建和实际包校验均退出 **0**；包 SHA、UUID 和实机边界见 [348 发布记录](RELEASE-0.8.8-348-INSTALL-DEFAULT-PLACEMENT.md)。347 图标已由用户确认正常且本轮保持不变；架构计划沿用 [347 复核](ARCHITECTURE-REVIEW-0.8.8-347.md)。不将安装失败现场当作新几何已实机加载。

## 346及更早版本的历史发布与设备证据

2026-09-21 后续实机证据：[44EDDEBE 日志核对](AUDIT-2026-09-21-142142-LOG.md)。主插件/设置/collector 观察到 345，Camera 模块观察到 344；用户报告冷启动小窗可用。这些身份和结果只对应当时采集，不代表 346 已实机验证。

**当前源码与安装候选为 `0.8.8-346`，完整回归、Final 构建和产物校验均退出 0。** 诊断信息/警告/错误分类与多镜像身份修正已进入本次候选，具体包身份和验证结果见 [346 发布记录](RELEASE-0.8.8-346-DIAGNOSTIC-ACCURACY.md)。本次不修改相机及小窗业务，不操作手机。RootHide 启动修复见 [345](RELEASE-0.8.8-345-ROOTHIDE-STARTUP.md)，统一采集架构见 [344](RELEASE-0.8.8-344-DIAGNOSTICS.md)；旧候选产物和状态作为历史保留。

## 以下为 341 源码核对和 335–340 历史产物快照

以下原始候选摘要不代表当前 346；342/343 的未完成诊断草稿已被后续独立采集方案替代。

> **2026-09-21 相机专项设备补充**：USB 归档中，12:17:29+08:00 的 Camera 进程确认主 `MeiFlow.dylib` 为 `0.8.8-341`，UUID `85216237-94E5-3333-8CFC-A57A1CDD439C`，sourceSHA 与本页当前源码输入摘要相同；这不是 SpringBoard 或 `MeiFlowCamera.dylib` 的当前加载证明。该次采集被 mediaserverd 按 `Backgrounded / No Apps` 判定，`bg:1 / shouldRun:0`；插件层根因与具体操作归属仍待对照。详见 [相机专项证据与计划](CAMERA-BLACKSCREEN-2026-09-21.md)。

核对日期：2026-09-21。当前源码候选为 `0.8.8-341`；本页历史产物表只记录 335–340，不能作为 341 同候选验包或设备通过证据。

本文是当前工作树的单一基线入口。生产接线以 `Makefile`、`MeiFlow.plist`、`MeiFlowCamera.plist`、`control`、`Tweak.xm:%ctor` 和实际调用链为准。2026-09-21 的源码范围、耦合分析和文档纠错见 [`AUDIT-2026-09-21-CODE-ARCHITECTURE.md`](AUDIT-2026-09-21-CODE-ARCHITECTURE.md)；335→340 的迁移、修复和产物属于历史证据。

## 本轮源码身份与验证

| 项目 | 2026-09-21 核对结果 |
| --- | --- |
| 起始 Git HEAD | `24d9935dfd011858a2cc9ef2aa88e7a961d42f84` |
| 起始工作树 | 干净；本轮只更新 Markdown 文档 |
| 当前 control 版本 | `0.8.8-341` |
| 输入摘要 | `e8b60ddf407fee80e0e3dd2cb0bd0954a1eb7f57e1a450002df348d18c0a3c7e` |
| 完整离线测试 | `bash tests/run.sh`，本轮退出 0 |
| Final 构建 / 当前包验包 | 本轮未执行 |
| 当前包 loaded UUID / 真机矩阵 | 本轮未核对、未执行 |

输入摘要按 `scripts/generate_build_identity.py` 的筛选和路径/内容拼接规则只读重算，共 443 个输入文件；不是从新构建包提取。该脚本排除 docs/tests 等目录，但没有根据 Makefile 可达集合筛选，仍包含未编译的历史源码，因此不应称为“精确生产编译集合摘要”。构建脚本本身、工具链和实际包还需要分别留证。本文的文档变更不会改变该输入摘要，但会使工作树变脏；后续构建的 dirty 标记必须如实记录。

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
- Service：façade 与跨边界协调；旧 `workersByBundle` 下标通过独立 `MFSmallWindowFacadeLookup` 派生，不保存第二份 map。Router 根级 lock witness 有 typed Worker 引用，内部 `MFSmallWindowLockRecoveryWitness` 仍引用 Service façade，不能概括成所有 witness 均不再依赖 façade。
- 以上是当前存储/组合归属，不代表单写入者改造完成。Router 的可变集合、Context 的公开属性、Worker 的 Presenter/Coordinator setter 和 Service 切片中的直接赋值仍可跨边界修改状态；具体缺口见本轮审计第 3–4 节。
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

## 历史记录：335–340 本地产物

| 版本 | SHA256 | `MeiFlow.dylib` UUID | `MeiFlowCamera.dylib` UUID |
|---|---|---|---|
| 335 | `064abb816a3b48c2563f406ec8b647fec2def0aeff18c2b8ba81449e686c0d32` | `8F4C8D71-61AD-3302-ACAD-DCD47FA1B535` | `FA3FBDC0-97B2-36E1-AAA6-A190AC34BD8F` |
| 336 | `969e9e2222f0d43e69cb67a86df33363995edb2f8217fa220b8b3a086c9e29e1` | `00ACD216-8E98-3740-9B97-C6A0E6D2950A` | `23CA7157-BCB6-31AC-8827-CB765CE01FB0` |
| 337 | `e8ad7a2894e50d8d9e10332f30061835e1f1f6faeea4013f05ee0e129811280a` | `AF73F477-1DC2-37EC-A241-9A4B2FCD04DD` | `424C166B-BBD0-3B35-8B40-36CF5F38687F` |
| 338 | `d20c4c3f589649e6680fe079c0fa8bc75ad7d42a728da522fac74afc2e864d5d` | `710D9F9F-BF7C-3E86-B68E-349BBCC45BDE` | `80623C26-23B4-3DF1-A3F8-F08F226039DC` |
| 339 | `a9b4de6bb63888b2c27fd544d421be2fdccf9a25843e499baabaf8b0264e1955` | `C5BC2A46-A493-3D80-97DF-3AD95E7F3CDB` | `1CEC5092-1C76-307F-8C1B-ECE61109D5D8` |
| 340 | `4aa6a9f692a3bcadd32ac21db588155e2874b791b59897fa6ca203eb4ab49242` | `0C8A38C0-B468-3B43-9878-FD5DE01A52CE` | `AA76005E-5566-340B-AACC-5418516F26C6` |

这些是本地产物身份，不是设备 loaded 证据。

历史 340 包记录的嵌入式 source SHA256 为 `2c6992c450783df3629113d16628c6df9b662f6cc8ff8b047b2bb98039c9747a`，与本轮 341 输入摘要不同，不能继续写为“与当前工作树一致”。当时 Preference bundle 的 arm64e UUID 记录为 `37367202-7683-3624-9208-9CEAE1BC834B`，control/payload/10 个 plist 的检查也只属于当时产物；本轮没有重新验包。

当前工作树审计还发现：340 包的 `Library/libSandy` payload 仍包含旧 `MeiFlowQuickReply.plist`（端口 `com.xcode.meiflow.quickreply.ipc`），而当前 Transport 使用 QQ、抖音和 WeChat V2 三个端口；旧 profile 与旧 source-test 断言属于待清理的历史资源，不能当作当前 WeChat QuickReply 接线证据。V2/QQ/Douyin profile 还保留 `com.apple.Preferences` 的 AllowedProcesses 条目，但 `%ctor` 的 Preferences 分支只安装设置图标 hook；是否需要继续保留该授权需单独核对。

## 历史验证与设备边界

2026-09-19 文档记录 340 当时在默认工具链下完成：

```text
unset DEVELOPER_DIR; bash tests/run.sh       # exit 0
./build.sh FINALPACKAGE=1                    # exit 0
git diff --check                              # exit 0
```

Xcode/Apple SDK license 已由用户接受；`xcodebuild -license check`、`xcrun --find clang`、`xcodebuild -version`、完整测试和 Final 构建均退出 0。`xcodebuild -checkFirstLaunchStatus` 单独仍返回 69 且无错误文本，因此不能再把它等同于 license 未接受或项目无法构建；真实构建链已经通过。这个事实不证明 RootHide/libSandy、私有 Scene/FrontBoard ABI 或设备 E2E。

此前 `device-access/334-runtime-boundaries-20260918/verification.json` 被历史文档引用为候选 334 的安装/reload/loaded UUID 证据。本轮没有核对设备，也没有将用户此前安装操作外推为当前 341 loaded。待测包应先核对版本、SHA 和 loaded UUID，再进行横屏冷启动、Mini 位置、QQ/微信/抖音 native route、Barrage 和多 Scene 等矩阵；当前 341 不标记为真机通过。
