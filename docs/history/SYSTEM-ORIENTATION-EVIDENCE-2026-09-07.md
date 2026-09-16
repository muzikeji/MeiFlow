# 本机 iOS 17.1.1 方向机制：系统实现证据

状态：本次系统取证时为 `0.8.8-285`、SpringBoard PID 30938；已从手机系统二进制解析方向实现。后续 [286 首批开发](VALIDATION-2026-09-07-286.md)已修正枚举校验并部署系统观测入口，设备验证单独记录。本文不以 App 截图、旧设备日志或方法名称单独证明方向合同。

## 1. 取得了什么

设备系统版本为 iOS 17.1.1 / 21B91。通过 RootHide 的真实系统路径，只读取得：

```text
/rootfs/private/preboot/Cryptexes/OS/System/Library/Caches/com.apple.dyld/
```

共 56 个文件、4,075,487,232 字节，包括主缓存、54 个子缓存和独立符号文件；缓存包含 3343 个系统镜像。主缓存 UUID 为 `BB400E0E-67E0-3F68-ACBF-BEBE4D454875`。缓存头的构建版本为 17.1，手机 SystemVersion.plist 为 17.1.1 / 21B91；不能将缓存内部构建版本单独当成手机系统版本。

本机完整缓存暂存在 `/private/tmp/meiflow-system-21B91-9n6i6g6h/cache/`。小体积证据已另外保存在 Git 忽略目录 [system-orientation-21B91-20260907](../../device-access/system-orientation-21B91-20260907/evidence-manifest.json)，包括缓存哈希清单、19 个目标方法的反汇编、调用目标注释、类元数据摘录与追踪脚本。大体积系统缓存没有放入项目或产品包。

| 系统镜像 | 本次读取的 UUID |
| --- | --- |
| SpringBoard | `0999BB61-D20B-3B37-9CD8-90A29A4E3B49` |
| UIKitCore | `F1A8BD61-9CF2-3054-B622-CB63D6CEB4CB` |
| FrontBoard | `A92E46EF-7FE2-3880-B3CA-8BF87FF827CA` |
| FrontBoardServices | `53361056-035F-3739-9565-8DC51796B102` |
| BaseBoard | `27BBFFFE-61CE-3C35-A896-942E8C6CD080` |
| TraitsArbiter | `6E7B3A3A-BCF0-320A-9FB9-FC782D6A1915` |
| SpringBoardUI | `D1D7C87A-6C97-39BA-8C37-E398A359761C` |

分析使用本地 `ipsw v3.1.713`，发布包 SHA256 为 `c05cde3390871cda09d6d211867d0ccceb5c9766812b57e532dff91a2cf2ce45`。没有使用工具的远程 LLM 反编译功能。符号读取依据 Apple 的 [dyld 缓存结构定义](https://github.com/apple-oss-distributions/dyld/blob/main/include/mach-o/dyld_cache_format.h)，反汇编采用工具的[本地 dyld 分析功能](https://blacktop.github.io/ipsw/docs/guides/dyld/)。

## 2. 系统支持集合来自哪里

### 活跃 Scene 读取运行期 client settings

`-[SBTraitsSceneParticipantDelegate _supportedOrientations]`，缓存地址 `0x1d349aac0`，实际方法体显示：

1. 读取其 Scene 并检查 `isActive`。
2. 活跃时取得 `clientSettings.supportedInterfaceOrientations`。
3. mask 为零时使用 `_allLegalOrientations`，随后调用 `_sanitizedMask:forApplication:`。
4. 非活跃时转到 `_bestGuessSupportedInterfaceOrientations`。

证据：[chain-1](../../device-access/system-orientation-21B91-20260907/analysis/chain-1-annotated.asm)。这证明系统区分运行期能力与启动阶段的估计值；也意味着不能把原始 mask 为零简单解释成“该页面不支持任何方向”。清洗规则尚未全部解析，不应自己复制一份猜测实现。

### 非活跃阶段确有推测路径

`_bestGuessSupportedInterfaceOrientations`，地址 `0x1d349ab70`，会检查应用能力、应用信息中的支持集合，再经过清洗；不能取得有效值时还会考虑 `initialSupportedOrientationsOverride` 和合法方向集合。它包含 `isMedusaCapable` 分支，不能把这一系统方法简化为“永远只读 Info.plist”。

证据：[chain-2](../../device-access/system-orientation-21B91-20260907/analysis/chain-2-annotated.asm)。

另一个直接入口 `SBDeviceApplicationSceneHandle.supportedInterfaceOrientations` 尾调用 `_mainSceneSupportedInterfaceOrientations`。后者在普通分支先读取应用信息；已有 Scene 时改读 `scene.uiClientSettings.supportedInterfaceOrientations`，另有 Medusa 能力分支。证据：[method-4](../../device-access/system-orientation-21B91-20260907/analysis/method-4.asm)、[chain-0](../../device-access/system-orientation-21B91-20260907/analysis/chain-0-annotated.asm)。

**对魅流的含义：**安装声明适合作为有限的启动提示。运行中的具体页面应优先使用精确 Scene 向系统提交的能力与请求，保留原始值、系统处理值、来源和生命周期。无需从 App 画面比例猜测它支持哪些方向，也不应只靠自行枚举 App 控制器来重建系统已经收到的合同。

## 3. 方向决策是系统仲裁过程

### 候选解析与合法枚举

`-[BSCanonicalOrientationMapResolver interfaceOrientationForSupportedOrientations:preferredOrientation:]`，地址 `0x18fe75bb0`，方法体从 target、current、preferred 及 fallback 候选中找出支持集合允许的第一个方向。筛选 block 检查候选原始值为 `1…4`，再检查 `1 << orientation` 是否在 mask 中；无有效结果时返回 0。

证据：[method-6](../../device-access/system-orientation-21B91-20260907/analysis/method-6-annotated.asm)及[筛选 block](../../device-access/system-orientation-21B91-20260907/analysis/canonical-mask-filter.asm)。这一方法的内部顺序不能直接当成所有工作区角色的最终优先级；target/current 的来源还受上游角色策略影响。

UIKit 中 `LandscapeRight = 3`、`LandscapeLeft = 4`。设备姿态与界面方向的左右命名不同，不能互换使用。系统解析器支持有效值 4，与当前源码中把 `LandscapeRight` 当作有效值上界的五处判断直接冲突：

- [MFSmallWindowEnvironment.m](../../SmallWindow/Service/MFSmallWindowEnvironment.m)：主显示具体方向校验。
- [MFIOS17SceneSessionProvider.m](../../SmallWindow/Scene/MFIOS17SceneSessionProvider.m)：诊断方向、已有 Scene 方向、内容方向和容器方向校验。

这是本次确认的通用枚举缺陷，已由后续 286 首批实现修复；它不能解释本轮金铲铲值为 3 时发生的冷启动超时。

### 系统已有“跟随”和“隔离”策略

本机 SpringBoard 的方法体已确认：

- `SBTraitsRoleAFollowsRoleBOrientationPolicySpecifier` 匹配角色，为参与者设置关联角色的方向解析策略，并携带 force-resolution / actuation context。
- `SBTraitsRoleResolvesOrientationInIsolationPolicySpecifier` 匹配角色，为参与者设置 isolation 解析策略。
- `SBTraitsOrientationDefaultTreeResolver` 创建并缓存 `BSCanonicalOrientationMapResolver`。

证据：[method-2](../../device-access/system-orientation-21B91-20260907/analysis/method-2-annotated.asm)、[method-3](../../device-access/system-orientation-21B91-20260907/analysis/method-3-annotated.asm)、[method-7](../../device-access/system-orientation-21B91-20260907/analysis/method-7-annotated.asm)。

`SBWindowScene` 元数据还提供 `traitsArbiter`、`traitsPipelineManager`、`layoutStateManager` 等读取入口；`TRAArbiter` 与 `TRAParticipant` 明确保存角色、参与者、偏好、当前结果及方向解析策略。它们构成后续运行期对象核对的具体入口。**尚未证明魅流现有 owner 正确加入这些角色，也没有据此直接创建新参与者或改系统策略。**

## 4. 页面变化、请求与写回

### 页面上报会触发系统更新

`SBTraitsSceneParticipantDelegate` 的 `scene:didUpdateClientSettingsWithDiff:oldClientSettings:transitionContext:` 方法体注册了支持集合与 preferred orientation 的 diff 观察，并检查 transition actions，必要时使用 `SBTraitsSceneOrientationRequestAssistant`。

该 assistant 的 `_startSceneOrientationRequestWithDesiredOrientations:error:` 方法会设置 Scene 方向请求的 desired mask、初始化时的设备姿态等事实，并触发合并的仲裁更新。仅凭请求发出仍不能认定系统接受或完成了方向变化。

证据：[chain-6](../../device-access/system-orientation-21B91-20260907/analysis/chain-6-annotated.asm)、[method-8](../../device-access/system-orientation-21B91-20260907/analysis/method-8-annotated.asm)。

### 写回不只是设置一个横屏值

`updateOrientationSceneSettingsForParticipant:`，地址 `0x1d349b4cc`，实际实现从参与者当前 orientation settings 读取结果，并写入：

- `hostReferenceAngleMode`；
- `angleFromHostReferenceUprightDirection`；
- `interfaceOrientationMapResolver`；
- `interfaceOrientationMode`；
- `interfaceOrientation`；
- `deviceOrientation`。

其相邻执行路径 `actuateOrientationSettingsWithContext:` 还涉及有效性检查、动画设置、drawing fence 和 `safeUpdateScene:withBlock:`。证据：[chain-4](../../device-access/system-orientation-21B91-20260907/analysis/chain-4-annotated.asm)、[chain-5](../../device-access/system-orientation-21B91-20260907/analysis/chain-5-annotated.asm)。

实际方向读取也有精确对象路径：`sceneCurrentOrientation` 从 `sceneHandle.sceneIfExists.settings.interfaceOrientation` 读回，见 [chain-3](../../device-access/system-orientation-21B91-20260907/analysis/chain-3-annotated.asm)。

因此，魅流只交换宽高、设置一个 orientation 或旋转外层 view，都不能单独代表完成系统方向协商。尺寸、宿主角度、内容方向、容器方向与输入坐标必须分开记录，再核对它们的关系。

## 5. 原生承载接口与直接小窗的边界

系统真实实现存在以下入口：

```objc
-[SBDeviceApplicationSceneHandle
    newSceneViewWithReferenceSize:contentOrientation:
    containerOrientation:hostRequester:]
```

它创建 `SBApplicationSceneView`，分别传递 content 和 container orientation；后者继续进入 `SBSceneView`。父类会保存承载标识与优先级、观察 Scene 创建，并在 Scene 已存在时处理它。子类同时配置 placeholder content。证据：[method-0](../../device-access/system-orientation-21B91-20260907/analysis/method-0-annotated.asm)、[method-1](../../device-access/system-orientation-21B91-20260907/analysis/method-1-annotated.asm)、[chain-8](../../device-access/system-orientation-21B91-20260907/analysis/chain-8-annotated.asm)。

`SBSceneView` 元数据另有 presenter、live host、snapshot、placeholder、effectiveDisplayMode、hosting enablement 等状态。因此，创建此 view 并不等于已启动目标进程、取得交互 Surface，或已经解决触摸与 owner 归属。当前项目只把该 selector 作为诊断候选查询，并未因本次发现切换获取路径。

直接打开小窗仍需分别证明：

1. 冷启动能创建或取得精确目标 Scene，无需将它提升为全屏工作区 owner。
2. 系统向该 Scene 提供有效方向和承载配置，底层参与者的方向不被目标覆盖。
3. 取得的是可交互的 live Surface，方向、尺寸、宿主变换和输入一致。
4. Scene 建立前可以在小窗区域等待或展示加载状态；应用真实画面首次展示时已经位于小窗。

本次系统证据说明值得沿原生承载和角色仲裁继续验证，但尚不能承诺 iOS 17.1.1 上所有冷启动已能完全绕过 Workspace 激活。

## 6. 与本轮新设备样本的对照

以下仅使用用户本轮操作产生的 285 新样本，系统实现结论不依赖这些样本成立：

| 新样本 | 已确认事实 | 尚不能推出 |
| --- | --- | --- |
| 王者正常图标启动，12:19 | 系统记录方向 3；FBScene frame 393×852，目标 App window 852×393，宿主角度 90 | 所有 UIScreen / coordinateSpace 都是同一尺寸语义 |
| 王者小窗，12:27 | 当前路径先发 Workspace 激活，再交接小窗；稳定后底层竖、目标方向 3 | 无全屏中转路径已经可用 |
| 金铲铲冷启动，12:35:55 | App/Scene 已创建并进入方向 3；本地 reservation 10 秒超时，candidateOffered=0、identityBound=0 | 横屏 App 未启动，或值 4 校验就是该次超时原因 |
| 金铲铲再开，12:37:59 | 复用刚创建的同一 Scene 后进入小窗 | 冷启动候选未被接纳的精确分支已查明 |

日志位于 `device-access/285-native-orientation-20260907-121913/`、`285-smallwindow-orientation-20260907-122649/`、`285-jkchess-paired-20260907-123447/`。原生探针的 `displayBounds` 取自主 SpringBoard UIWindowScene.coordinateSpace，不是 UIScreen.bounds；不能跨对象代用。

冷启动 offer/registry 中按原始 presentation bounds 宽高判断目标 aspect 的重复门槛仍需核查。当前未找到能够锁定该门槛拒绝本次金铲铲的完整调用证据，不能把可疑条件写成已经证明的根因。

## 7. 下一步实施顺序

1. 修正已确认的四方向枚举合同和失真的测试 UIKit 枚举夹具，用包含值 4 的聚焦校验覆盖实际调用方。
2. 在已核对的系统回调上增加有界、只读事实采样：精确 Scene/handle/进程代，client 支持集合和偏好、原生请求、参与者角色和仲裁结果、settings 的方向/角度/解析器及 Surface 身份。读取前核对本机实际方法编码和 IMP 所属镜像；不从描述字符串提取权威方向。
3. 核对主 SBWindowScene 的 arbiter 与实际工作区布局 owner，建立“底层参与者”和“浮动目标”的明确映射。未知保持未知，禁止最近获得焦点的小窗替代底层。
4. 优先在已有 Scene 上验证原生承载与方向独立；同时将冷启动 Scene acquisition 从“必须先系统全屏”的路由政策中拆开设计。只有 live Surface 和输入证据成立后替换现有 Bootstrap。
5. 按同一套机制验证竖页→横页→返回、横页→竖页→返回及双向页默认跟随。视频和游戏只是触发通用系统事件的测试载体，不新增 bundle 名称方向特例。

这次取得的是本机 Apple 系统二进制的实现证据，不是 Apple 源代码，也不是对当前进程全部 hook 后 IMP 的运行期确认。越狱提供了读系统文件和在已注入进程内观测的条件，不意味着存在一个可随意设置、立即实现所有小窗方向的单一内核开关。下一轮真机操作用于核对接入效果和交互，不能替代本次系统合同分析。
