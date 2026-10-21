# MeiFlow 当前基线

更新：2026-10-22。只记录可复算的身份与统计；架构见 [ARCHITECTURE](ARCHITECTURE.md)，问题见 [2026-10-21 审查](AUDIT-2026-10-21-ARCHITECTURE-REVIEW.md)。

## 身份

| 项目 | 值 | 复算方式 |
| --- | --- | --- |
| control 版本 | `1.0.4-002` | `control` |
| 组成 | `7f9e8e8`（391）→ `7a76856`（392–402）→ `46a3019`（403）→ `fcbf91c`（404）→ 审查后逐项修复（405–411）→ 设备排查修复（412–416）→ 横屏悬浮球自定义图标（417–418）→ 更多面板索引与功能小窗（419–420）→ 功能快捷操作请求加固（421）→ 诊断日志收口（422）→ 抖音弹幕定位会话与提示居中（423）→ 通知 → 会话查找收口（424）→ 抖音会话假名化（425）→ 抖音冷启动完整 Dock（426）→ 弹幕高度滑块整数显示（427）→ 接口取证日志收口（428）→ 删除明文会话 Store 与按句柄偏好（429）→ 抖音黑名单预览（430）→ App 端开关快照与取证门控（431）→ App 内键盘 hook 与弹幕客户端按开关安装（432）→ 取证与逐次状态日志收口（433） → QQ / 抖音共享 live 发布（434） → 假名密钥统一（435） → 通知身份信封与能力表统一（436） → 相机名单在 SpringBoard 主线程停顿时沿用上次授权（437） → 微信首次清单枚举避开启动看门狗窗口（438） → 微信启动期事件刷新同样延后、按窗对象存活计数（439，见 DEVELOPMENT） → 关窗 / 多任务刷新每次只保存一张挂起快照（440，B25） → 家族 selector 经 objc_msgSend 调用时接管 +1，修 SpringBoard 按窗泄漏（441，B25） → 落位后换 presenter 时 Scene 保持前台（442，B26） → 换 presenter 的 direct-existing 路线接受前台 Scene（443，修 442 回归） → 键盘逻辑核查：Apple UI 服务不再装客户端、重新发布目标时补发键盘 frame、状态拉取慢尾重试（444，B27–B29） → Apple UI 服务按 Info.plist 排除、承载器跨 generation 保留键盘宿主（445，B27 / B28 补全） → 落位换 presenter 不再冻结遮挡（446，B26 实验一） → 换 presenter 先建后拆、相机检查日志键含 SpringBoard pid（447，B26 假设四） → 相机名单在缩回小窗的打开事务期间保留全屏保留记录（448，B26 根因修复，真机验收通过） → 设置页黑名单头像圆形裁剪（449，B30） → 横屏 Dock 最多 8 个槽位（450，用户要求） → 横屏缩放按工作区槽位封顶、宿主回桌面小窗随之关闭（451，B31 + 用户决定） → 横屏缩放按修订一次性恢复默认、回桌面关闭改用粘性标记（452） → 回桌面在显示转竖屏时就关窗、Launcher 窗口旋转期间隐藏（453） → 小熊猫锁屏重评、未解析重采样、显示裁决持久记录（454，B33） → 窗口非不透明去掉旋转黑幕、不再旋转期间隐藏（455，B32 根因） → 直接恢复路线门槛逐项取证（456） → 旋转期间隐藏恢复、resolver 门槛放宽（457） → Launcher 窗口锁竖屏不随 UIKit 旋转（458） → 小窗 overlay 以屏幕空间建窗、忽略过渡尺寸、reflow 入会话事件（459） → 映射变化触发重排（460） → overlay 窗口锁竖屏（461） → 方向变化收起外置键盘（462） → 键盘载体锁竖屏、显示变化重摆（463） → 全屏接管 / 幕布窗口锁竖屏（464） → 上线版 1.0.1-001（代码同 464） → iOS 16.0.2 适配（1.0.2-001） → 冷开方向种子的 host reference angle 一对按生成分代、几何读回错误逐项具名（1.0.2-002） → 探针 v4 全量实现类扫描、Scene legacy 标志 / 已有 Scene 几何与后台标志按生成分代（1.0.2-003） → 冷开门禁只拒绝正在运行的进程、陈旧进程记录放行（1.0.2-004） → 开源发布整理、文档版本说明与设置页脚 1.0.2（1.0.2-005） → 内置使用说明卡片与顶部入口、下沉键盘改名悬浮键盘（1.0.3-001） → 卡片改纯 Auto Layout 修空白 / 半页、建越狱源（1.0.3-002） → “双击窗外关闭小窗”开关（1.0.4-001） | `git log --oneline` → 2026-10-21 审查阶段 1 机械整理（1.0.4-002，`0faea99`） |
| `MFVersion.h` | report schema `68` | 只剩报告 schema；报告与诊断里的 `packageVersion` 一律是生成的包版本（410 起） |
| 支持环境 | iOS 16.0–17.x / RootHide / arm64e（真机：iPhone 15 Pro 17.1.1 21B91、iPhone 14 Pro 16.0.2 20A380；合同清单见 `compat/`） | `Runtime/MFRuntimeSupport.m`、`control`、`compat/README.md` |
| 当前 source SHA-256 | `42fa5d1175ecd4743519fac199d62743531496a6a3f14037d4985f210ec048e6`（495 个文件） | `scripts/generate_build_identity.py` 的同一算法（不含 `docs/`、`tests/`） |
| 1.0.4-001 source SHA-256（对照） | `2d0599830552a323964bb6d75ff76ae69cdf9034f6b209046f63094d66532545`（494 个文件） | 同上 |
| 404 source SHA-256（对照） | `9c2880a4b1912fa6dfe4a3f19cb7806197e859133f7a97ac0a2a868ada2ec500`（456 个文件） | 同上 |
| 403 source SHA-256（对照） | `71e4d3b004bcfebb9617b29beb487abbb1af0c0abe3d3bec5e689fe92455c721`（454 个文件） | 同上 |
| 391 source SHA-256（对照） | `ffbfe0899c1b8c8abfffee9ee6d30a844a4a1a75ea7d7a9e8863ad797f8229b1`（453 个文件） | 同上，对 `git archive 7f9e8e8` 计算 |

设备验收：2026-10-15 用户确认 `0.8.8-409` 包功能验收通过（未附日志对时）。

deb SHA 与 loaded UUID 不进仓库：deb SHA 用 `shasum -a 256 packages/*.deb` 复算，loaded UUID 以安装后诊断服务的 identity 报告（`com.xcode.meiflow.diagnostics.identity-request`）为准。

## 构建统计（1.0.4-002，`0faea99`）

| 指标 | 数值 |
| --- | ---: |
| `MeiFlow.dylib` / `MeiFlowCamera.dylib` / `MeiFlowPrefs` / `meiflow-diagnostics` 编译单元 | 179 / 5 / 18 / 5 |
| 四目标去重编译单元 | 197 |
| 引号 include 闭包 | 455 文件 / 112,817 行 |
| 主 dylib 编译单元行数（不含 `.inc`） | 79,760 |
| `.inc` 切片 | SmallWindow/Service 21 个 / 13,694 行；QuickReply 10 个 / 5,649 行；Runtime 1 个 / 42 行 |
| `MFSmallWindowService` 本体 + 21 个 `.inc` | 14,531 行 |
| 产品目录内未进入闭包的源文件 | 0 |
| 主 dylib 中常开 `NSLog` / 受开关控制的 `MFVerboseLog`（编译单元 + `.inc`） | 587 / 162 |

“编译单元 / 闭包 / 未进入闭包 / Service 行数 / 主 dylib 行数 / `NSLog` 与 `MFVerboseLog` 计数”由 `python3 tools/audit_current_architecture.py` 输出（440 起多出 `mainDylib*` 四个键；日志计数 = 主 dylib 编译单元与 SmallWindow / QuickReply / Runtime 下全部 `.inc` 中 `NSLog(` / `MFVerboseLog(` 的出现次数）；依赖边与重复窗口由 `python3 tools/audit_coupling.py` 输出；测试分层由 `python3 tools/audit_tests.py` 输出；其余由审查报告 §11 的命令复算。

## 测试现状（1.0.4-002，`0faea99`）

| 指标 | 数值 |
| --- | ---: |
| `tests/` 文件 | 488 |
| `tests/*.sh`（含 `run.sh`） | 295 |
| 其中编译真实源码 | 186（100 个先从生产源码文本切出函数体） |
| 只对源码做文本检查 | 109 |
| `.m.in` 模板 | 62（由 `MFBusinessIntentRegressionTests.sh` 等按名字循环使用） |
| 未被 `run.sh` 调用的脚本 | 0（2026-10-19 前为 1：`MFPlatformABIRegistryBindingTests.sh`，审查 F6，同日补进 `run.sh`；437 新增的 `MFCameraDaemonStallFallbackTests.sh`、439 的 `run_live_objects.sh`、440 的 `run_task_snapshot_persist.sh`、441 的 `MFSelectorFamilyOwnershipSourceTests.sh`、442 的 `run_handoff_presenter_replacement.sh`、443 的 `run_existing_scene_replacement_gate.sh`、444 的 `run_keyboard_frame_republish.sh`、451 的 `MFLandscapeHomeReturnCloseSourceTests.sh`、453 的 `MFLauncherRotationTransitionSourceTests.sh`、454 的 `MFLauncherVisibilityLogTests.sh` 与 `MFLauncherOrbVisibilitySourceTests.sh`、455 的 `MFWindowRotationOpacitySourceTests.sh`、456 的 `MFExistingSceneResumeGateDiagnosticsSourceTests.sh`、458 的 `MFLauncherWindowOrientationLockSourceTests.sh`、459 的 `MFOverlayWindowDisplaySpaceSourceTests.sh`、460 的 `MFDisplayMappingReflowSourceTests.sh`、461 的 `MFOverlayWindowOrientationLockSourceTests.sh`、463 的 `MFKeyboardCarrierOrientationLockSourceTests.sh`（取代 462 的守卫）、464 的 `MFTransientWindowOrientationLockSourceTests.sh`、1.0.2-001 的 `MFIOS16ContractGenerationsSourceTests.sh` 均已接入） |
| 完整 `sh tests/run.sh` | 2026-10-19 在 436 上通过（4 分 22 秒）；同日在 437 的代码上通过（4 分 09 秒）、在 438 的代码上通过（4 分 11 秒，本机）、在 439 的代码上通过（4 分 13 秒）、在 440 的代码上通过（4 分 32 秒），接入 `run_task_snapshot_persist.sh` 后的正式一轮同日通过（4 分 36 秒，本机）；在 441 的代码上通过（4 分 25 秒）、442（4 分 28 秒）、443（4 分 24 秒）、444（4 分 13 秒）、445（4 分 10 秒）、446（4 分 17 秒）、447（4 分 06 秒，本机）、448（4 分 11 秒，本机）、449（4 分 18 秒，本机）、450（4 分 13 秒，本机）、451（3 分 59 秒，本机）、452（4 分 05 秒，本机；第一轮因 `MFPresentationContinuityTests` 的夹具仍假定无修订的横屏缩放被保留而中止，夹具补上修订后重跑通过）、453（4 分 34 秒，本机）、454（4 分 23 秒，本机）、455（4 分 49 秒，本机）、456（4 分 48 秒，本机）、457（4 分 38 秒，本机）、458（4 分 00 秒，本机）、459（4 分 31 秒，本机）、460（4 分 32 秒，本机）、461（4 分 35 秒，本机）、462（4 分 10 秒，本机）、463（3 分 51 秒，本机）、464（4 分 18 秒，本机）、1.0.1-001（4 分 19 秒，本机）、1.0.2-001（4 分 18 秒，本机；第一轮 3 分 51 秒因 `MFNotificationBannerDismissSourceTests` 的“撤横幅只此一处”对 16 的第二代横幅 hook 报红，两代 hook 抽出共享策略函数后重跑通过）、1.0.2-002（4 分 14 秒，本机）、1.0.2-003（4 分 23 秒，本机）、1.0.2-004（4 分 12 秒，本机）、1.0.2-005（4 分 18 秒，本机）、1.0.3-001（3 分 51 秒，本机；第一轮 3 分 47 秒因新守卫把 DEVELOPMENT / BASELINE 里“下沉键盘改名悬浮键盘”的说明当成旧名报红，守卫改为放过同时含两名的行后重跑通过）、1.0.3-002（4 分 12 秒，本机）、1.0.4-001（4 分 47 秒，本机）；2026-10-21 审查阶段 1 第 1 项（D19 第一步，1.0.4-001 代码之上的工作树，未出包）通过（4 分 03 秒，本机，run.sh 的 294 条 `sh tests/...` 调用全部通过）；同日第 2 项（D21，`MFLiveObjects.m` 单元 + 门控）的工作树通过（4 分 18 秒，本机，`run_live_objects.sh` 三段均在其中）；同日第 3 项（D22 第一步改名、F9）的工作树通过（4 分 17 秒，本机）；同日第 4 项（R23 / R24 / R26 / R17 收完，R28 / R29 收常量与 selector 表）的工作树通过（4 分 12 秒，本机；第一轮在两个钉旧三元式的源码守卫处停下，守卫改钉共享映射后重跑通过）；同日第 5 项（B37 门控、B36 合同入 `MFQuickReplyLimits.h`）的工作树通过（4 分 12 秒，本机）；第 6 项第一步（`Runtime/MFPrivateABI.h`）的工作树 2026-10-22 通过（4 分 10 秒，本机；此前 93 个引用改动文件的脚本单独跑，两个切片 / 守卫改完后全过）；1.0.4-002 候选树（`0faea99` + 版本号与文档头）2026-10-22 通过（4 分 18 秒，本机，736 条 PASS） |

以上由 `python3 tools/audit_tests.py` 复算：编译 = 脚本调用 `cc` / `clang` / `xcrun`；切片 = 编译前先用 `index` / `sed -n` / `awk` 从生产源码截取；文本 = 不编译。与 429 的手工口径不完全相同（429：163 / 83 / 106）。

构建：`sh build.sh FINALPACKAGE=1`（默认 Theos 路径 `../theos-roothide`，可用 `THEOS_ROOTHIDE` 覆盖）。437–439 于 2026-10-19 在本机构建通过（`THEOS_ROOTHIDE=~/Documents/theos-roothide`，各只有 5 条 ld 过时选项警告，产出 `packages/com.xcode.meiflow_0.8.8-43{7,8,9}_iphoneos-arm64e.deb`）；439 同日经 USB（`iproxy` + `ssh meiflow-device`，密钥登录）装到设备并重启 SpringBoard，438 / 439 的微信启动期验收与 B25 的实测都在 439 上做。440–443 于 10-19、444–463 于 10-20、464 与 1.0.1-001 于 10-21 在本机构建通过（同样 5 条 ld 过时选项警告，产出 `packages/com.xcode.meiflow_0.8.8-44{0,1,2,3,4,5,6,7,8,9}_iphoneos-arm64e.deb`、`0.8.8-45{0,1,2,3,4,5,6,7,8,9}` 与 `0.8.8-46{0,1,2,3,4}`、`1.0.1-001`、`1.0.2-00{1,2,3,4,5}`、`1.0.3-00{1,2}`、`1.0.4-001`），440–448、450–454、456–464、1.0.1-001 装到 17.1.1 设备，1.0.2-001 至 1.0.2-004 装到两台（1.0.2-004 于 2026-10-21 在两台真机按 DEVELOPMENT 清单验收通过）（16.0.2 首次装机：第一轮构建在 TARGET 16.0 下因设置页图标的 `registerForTraitChanges:` 报 unguarded-availability 错误，守卫后通过；注销后 SpringBoard 写出 production-report，status=stable）（449 的改动随 450、455 的随 456 一起装机）；装机与验收见 DEVELOPMENT 440–447 行。447 装机后同时重启了 mediaserverd（相机模块的日志键改动需要重新加载）。443 的 B 场景复测：窗口不再自关、键盘正常，扫一扫预览仍在 Mini 点开轻量后静止（B26 继续，见 DEVELOPMENT）。2026-10-21 审查阶段 1 第 1–5 项的工作树各于同日本机、第 6 项于 2026-10-22 本机 `THEOS_ROOTHIDE=~/Documents/theos-roothide sh build.sh` 构建通过（同样 5 条 ld 过时选项警告，第 2–6 项各 25–28 秒，产出 `packages/com.xcode.meiflow_1.0.4-001-1+debug_iphoneos-arm64e.deb`，未装机、未发布）。1.0.4-002 的候选树于 2026-10-22 本机 `THEOS_ROOTHIDE=~/Documents/theos-roothide sh build.sh FINALPACKAGE=1` 构建通过（35 秒，同样 5 条警告）；发布到越狱源的 deb 从代码提交之后的干净树再构建一次，身份头里 HEAD 不脏。本机 Theos 2026-10-16 重装在仓库外的 `~/Documents/theos-roothide`（roothide/theos + Xcode 的 iPhoneOS SDK），`vendor/logos` 固定在 `a623700`，原因见 PITFALLS“新版 Logos”。
