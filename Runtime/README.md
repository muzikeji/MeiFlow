# Runtime

更新：2026-10-26（基线 `1.0.4-006`）。被多个模块与多个进程共用的底层设施。注意：这里并非纯底层，部分文件含生产业务 hook（见“备注”）。

| 文件 | 运行进程 | 职责 | 备注 |
| --- | --- | --- | --- |
| `MFRuntimeSupport` | 全部 | 只允许 iOS 16.0–17.x（主版本 16 或 17；1.0.2 起，此前只接受 17.1.1） | 私有合同在每个支持的构建号上由 `tools/abi-probe` 核对（`compat/`） |
| `MFConstants.h` | 全部 | 跨进程标识的唯一定义：三平台 bundle id、偏好域与变更通知、IPC 端口、libSandy profile 名、IPC 内部通知名 | 修改即协议 / 安装变更，需同步 `layout/Library/libSandy`。2026-10-21 审查 R26 起产品源码里三平台 bundle 字面量只剩这里一处（各处用 `MF_NS(MF_BUNDLE_ID_*)`）；R28 起锁屏 Darwin 通知名 `MF_NOTIFY_SPRINGBOARD_LOCKSTATE` 也在此 |
| `MFVerboseLogging.h` | 全部 | `MFVerboseLog`：只在 `DiagnosticsVerboseLogging` 为 YES 时输出。SpringBoard、设置、无 bundle 的进程读偏好（缓存，`preferences.changed` 重读）；其他 App 读 `MFAppClientFlags` 快照（随其通知更新，431） | header-only，测试夹具可直接编译 |
| `MFAppClientFlags` | SpringBoard（发布）、App（读取） | 把详细诊断日志 / 悬浮键盘 / 通知弹幕三个开关写进 notify 状态 `com.xcode.meiflow.app-client-flags`（高 32 位签名，未发布即无效），`%ctor` 最先发布、每次 `preferences.changed` 后重发并发同名通知 | 431 起；读取与编解码 header-only。单测 `tests/run_app_client_flags.sh` |
| `MFSandboxProfile.h` | App、mediaserverd、设置 | 共享 libSandy 加载与 `libSandy_applyProfile`（header-only）；调用方自管“已应用 / 进行中”状态并在锁外调用 | |
| `MFInterprocessBridgeCore` | SpringBoard（服务端）、App、mediaserverd | 全局端口 `com.xcode.meiflow.ipc`：message 1–8（弹幕拉取、前台状态、键盘 ×3、诊断脉冲、相机 scope、弹幕点按），Darwin 唤醒 | 1,947 行（17 个文件级静态常量、0 个可变静态量，36 个静态函数）。2026-10-26 审查 D4 第一步：8 条消息各一个 handler 函数（按族相邻：弹幕 / 前台状态 / 键盘 / 诊断），登记在 `MFBridgeMessageHandlers` 表，端口回调只查表，消息号为一个 enum（值不变）；第二步：50 个可变静态量按族收成 5 个状态对象 `MFBridgePortState` / `BarrageState` / `ForegroundState` / `KeyboardState` / `DiagnosticsState`（经 `MFBridgePort()` 等 `dispatch_once` 访问器到达；6 个行为夹具按同一映射改名），第三步：19 个 `@synchronized` 块各锁自己族的状态对象（Port 2 / Foreground 7 / Barrage 4 / Keyboard 5 / Diagnostics 1），每块只碰一个族、不嵌套别族的锁；服务由 `MFRuntimeServer start` 启动（计划 M1，弹幕桥不再代启）。2026-10-21 审查 D22 第一步：整个端口的会话标识（弹幕拉取回包的 `serverIdentifier` 也是它）由 `MFInterprocessKeyboardServerIdentifier` 改名 `MFBridgeServerIdentifier` |
| `MFSceneStateBridge`、`MFKeyboardStateBridge` | 同上 | Core 的窄封装（通知名与类方法；无人调用的候选校验包装已于 2026-10-22 按审查 F10 删除）；`requestDismissalForBundleIdentifier:…` 供全屏 → Mini 让 App 先收键盘 | 通知名与 Core 共用 `MFConstants.h` 中的同一取值 |
| `MFSceneHostSelection.h` | App | 唯一前台 Scene / 窗口选择（有歧义即拒绝）；`MFForegroundActiveWindowScenes()` 列出前台活跃 Scene | 弹幕绘制使用它；弹幕客户端的前台资格判断自 2026-10-21 审查 R24 起共用同一枚举 |
| `MFPrivateABI.h` / `.m` | SpringBoard、App、mediaserverd、通知扩展 | 私有 ABI 的共用物（2026-10-22 审查 D17 / R22 / R3 第一步；2026-10-26 D17 第二步、R14、R16）：按类型编码校验后调用的 `MFPrivateABIObjectGetter` / `ObjectOrClassGetter` / `BoolGetter` / `IntegerGetter`（按返回宽度分支）/ `DoubleGetter` / `MethodReturns`、整数 setter `MFPrivateABISetInteger`（按参数宽度分支）、诊断清单 `MFPrivateABIMethodListing` / `IvarListing`、IMP 的指针认证剥离与所在镜像 / 偏移 `MFPrivateABINormalizedIMP` / `ImageLocation`、hook 安装 `MFPrivateABIInstallHook(owner, cls, sel, imp, orig)`（记录 owner / 类 / selector / 原实现是否捕获，并按 45 行静态合同表——owner、类、selector、该 owner 自己的校验接受的签名形状、image、用途，2026-10-26 审查 D17 / R2——记录方法形状与裁决 matched / mismatch / unlisted / unchecked，只记录不拒绝；`MFPrivateABIInstalledHooks()` 与 `MFPrivateABIHookContracts()` 供详细日志的 ABI 快照写出，快照的类清单由表生成），以及 `MSHookMessageEx` 的原型（有 substrate.h 时引它，离线测试用原型自己实现） | 头文件 header-only，`.m` 只放 hook 记录表（主 dylib 与相机 dylib 各链接一次）；35 个文件 import；各文件原来的取值 / 赋值 / 清单函数保留名字成一行包装；CGRect 返回与按 Class 查方法的几处仍各自实现；37 处 hook 安装 / 14 个单元全部经 `MFPrivateABIInstallHook`，每处都有合同表行 |
| `MFPreferences` | SpringBoard | 偏好的唯一 CFPreferences 读写（`MFPreferencesCopyValue` / `Bool` / `Double` / `SetValue` / `SetValuesAndSynchronize` / `Synchronize`，可指定域）与唯一的 `preferences.changed` Darwin 观察，再发 `MFPreferencesDidChangeNotification`；Service、弹幕偏好缓存、App 开关快照、应用目录、横屏重置请求经它读与观察（2026-10-26 审查 D18） | 单测 `run_preferences_unit`；守卫 `MFPreferencesSourceTests` |
| `MFSystemLockState` | SpringBoard | `com.apple.springboard.lockstate` 的唯一 `notify_register_dispatch`（主队列）与 `MFResolveSystemLockState`；状态变化发 `MFSystemLockStateDidChangeNotification`，Service（锁屏恢复诊断）、Launcher（悬浮球裁决）、键盘载体观察它；Service 不再替 Launcher `reloadPreferences`（2026-10-26 审查 R28 从 SmallWindow/Service 搬来） | 守卫 `MFSystemLockStateObserverSourceTests` |
| `MFRuntimeServer` | SpringBoard | 全局端口的 SpringBoard 端启动入口（`+start` → 核心的 `startServer`）；组合根从这里启动，弹幕桥不再代启（2026-10-26，计划 M1 / 审查 D4 后续） | 端口、run-loop source、按族状态对象与 handler 注册表仍在 `MFInterprocessBridgeCore` 内 |
| `MFWorkspaceOpenHub` | SpringBoard | `SBMainWorkspace` 三个打开入口（generic / trusted / untrusted）的唯一 hook，订阅者按链调用（后订阅者在外层，各自保留合同校验、只参与通过校验的路线）；外部应用路由器与 SmallWindow 的 `MFWorkspaceRouteObserver` 订阅（2026-10-26 审查 R5） | 订阅者必须同步调用一次 `next`；一个订阅者没调用时枢纽替它调，原生路线不会丢 |
| `MFContentLayout.h` | App、SpringBoard | 内容布局字典与安全取值 | `MFContentLayoutObject` 也被当作通用私有 getter 使用 |
| `MFKeyboardClientRuntime` | 所有第三方 UIKit App | 悬浮键盘时改写键盘参考尺寸与遮挡高度；拉取外置状态；全屏缩 Mini 前收起键盘 | 客户端总是启动；`Tweak.xm` 的 3 个 UIKit 键盘 hook 只在“悬浮键盘”开启时安装，开启时已在运行的 App 当场补装（432） |
| `MFAppClientPolicy.h` | App | 判断是否启动 App 端 Scene / 键盘客户端（排除 SpringBoard、设置） | |
| `MFAppLifecycleDiagnostics` | 第三方 UIKit App（详细诊断日志打开时） | 相机 `startRunning` / `stopRunning` 与 `openURL:`（新旧两个）hook、12 种生命周期 / 相机通知 → 窗口快照日志 + IPC 6 脉冲 | 431 起按 App 开关快照决定是否启动（App 需重开）；SpringBoard 端关闭时忽略脉冲 |
| `MFCameraAccessState` | SpringBoard、mediaserverd | 发布 / 读取允许后台使用相机的 bundle 列表 | 另写一份只被诊断收集的 plist，2026-10-21 审查 B37 起只在详细日志打开时写（内存记录与 notify 提示照旧） |
| `MFCameraDaemon` | mediaserverd | hook `hasBackgroundCameraAccess` | 先读 SpringBoard 设置的 notify 状态 `com.xcode.meiflow.camera-scope`：为 0（名单为空）直接交还原判断；否则同步 IPC 实时确认。stage 日志受详细日志开关控制 |
| `MFExternalApplicationRouter` | SpringBoard | hook `SBMainWorkspace` 打开应用 / 用户动作、`_openURLCore…`、过渡上下文、`_executeApplicationTransitionRequest:`；把过渡交给原生路由 | 名为诊断，实为生产路由入口；每个打开请求的 JSON 日志 433 起只在详细诊断日志打开时输出；三个打开入口 2026-10-26 审查 R5 起经 `MFWorkspaceOpenHub` 订阅（诊断作用域成为订阅者，三个 selector 各自的精确编码校验保留），用户动作入口仍自己 hook |
| `MFNativeApplicationRouter` | SpringBoard | 小窗内 App 打开另一 App 时的浮窗路由与返回关系 | 宿主协议 `MFNativeApplicationHosting` 由 `MFSmallWindowService` 实现 |
| `MFFactoryReset` | 全部 | 设置页触发的全量重置；会话 App 清理后退出 | 不清理诊断服务报告；仍清理旧版本才会写的路径（启动对照报告、旧身份 / 诊断目录） |
| `MFLandscapeHorizontalReset.h` | SpringBoard | 删除横屏横向位置键并留回执 | 由 `SmallWindow/Service/MFLandscapeHorizontalResetRequest` 在无浮动小窗时调用（411 起；设置页不再直接改键） |
| `MFSystemPresentationDiagnostics`、`MFPresentationContinuityDiagnostics.h` | SpringBoard | 启动快照（详细诊断日志打开时每次启动写 `com.xcode.meiflow.presentation-abi.plist`，关闭时删除）与连续性日志 | 只供诊断（431 起受开关控制） |
| `MFLauncherOrbImageStore` | 设置、SpringBoard | 横屏悬浮球自定义图片：设置页规范化后写 `com.xcode.meiflow.launcher-orb.{png,gif}`，SpringBoard 读取并在 `launcher-orb-image.changed` 时换图 | 417 起 |
| `MFCandidateIdentity.h` | 全部 | 构建身份（包版本 = `control` Version、source SHA、git HEAD、dirty）+ 已加载镜像 UUID | 唯一的包身份来源；根目录 `MFVersion.h` 只保留报告 schema |
| `MFLiveObjects` | SpringBoard | 按窗生命周期的 23 个类的存活计数与系统对象弱引用表（B25 定位用，439）；关窗日志与根报告读取。只在 `DiagnosticsVerboseLogging` 打开时记录：alloc 计数与弱跟踪门控，dealloc 的扣减不门控，不留幻影计数 | 2026-10-21 审查 D21：函数体在 `MFLiveObjects.m`（主 dylib 链接一次），头文件只声明函数与 `MF_LIVE_OBJECTS_TRACK` 宏；仍被 SmallWindow 20 个文件 import（Core → Runtime 全部 3 条边的来源）。单测 `tests/run_live_objects.sh`（计数、门控、源码形态）；断言计数的测试编译该单元时加 `-DMF_LIVE_OBJECTS_TESTING=1` |
| `MFAsyncOperationPolicy` | SpringBoard | 异步操作代际判定（纯 C） | 单测：`tests/run_c_policy_units.sh` |
| `MFAppSceneStatePublisher` | App | App → SpringBoard 的前台 Scene 身份、方向、尺寸、内容布局上报（经 `MFSceneStateBridge`），供小窗与弹幕资格使用 | 2026-10-22 审查 D16 从 Barrage 搬来；只依赖 Runtime；`Tweak.xm` 在普通 App 启动它 |
| `MFSmallWindowFunctionCatalog` | SpringBoard、QQ | “更多”面板“功能”直达的目录（微信 / QQ / 支付宝的扫一扫、收付款）、请求时钟与 App 内快捷请求戳 | 2026-10-22 审查 D13 从 SmallWindow/Interaction 搬来，类名未改；SpringBoard 的更多面板与 QQ 进程的 `MFAppShortcutPerformer` 共用，QuickReply 不再 import SmallWindow |
| `MFSettingsIconHooks.inc` | 设置 | 设置列表图标 | 被 `Tweak.xm` include |
| `Diagnostics/` | 设置、诊断服务（`MFDiagnosticIdentityReporter` 进所有被注入进程） | 诊断路径、会话存储、归档、日志源 | 实际属于诊断模块 |

架构全貌见 [docs/ARCHITECTURE.md](../docs/ARCHITECTURE.md)，问题与建议见 [审查](../docs/AUDIT-2026-10-21-ARCHITECTURE-REVIEW.md)。
