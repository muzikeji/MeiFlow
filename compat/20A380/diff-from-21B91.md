# ABI diff: baseline 21B91 (17.1.1, iPhone16,1) → candidate 20A380 (16.0.2, iPhone15,2)

## Classes: 1 present on baseline but missing on candidate; 1 only on candidate
- MISSING `FigCaptureClientApplicationStateMonitorClient` (image CMCapture; sources: Runtime/MFCameraDaemon.m)
- candidate-only `FigCaptureClientSessionMonitorClient`

### Superclass changed (2)
- `FBSSceneTransitionContext`: FBSSettings → NSObject
- `SBIconController`: NSObject → UIViewController

## Selectors on shared classes: 2665 identical, 17 missing on candidate, 6 re-typed, 18 candidate-only

### Missing on candidate
- `SBApplicationSceneHandle` instance `newSceneViewWithReferenceSize:contentOrientation:containerOrientation:hostRequester:` (@56@0:8{CGSize=dd}16q32q40@48) — SmallWindow/Scene/MFIOS17SceneSessionProvider.m
- `SBApplicationSceneViewController` instance `containerOrientation` (q16@0:8) — SmallWindow/Scene/MFIOS17SceneSessionProvider.m
- `SBApplicationSceneViewController` instance `contentOrientation` (q16@0:8) — SmallWindow/Scene/MFIOS17SceneSessionProvider.m, SmallWindow/Scene/MFSceneLaunchLayoutContextProbe.m, SmallWindow/Scene/MFSceneOrientationAuthorityProbe.m
- `SBApplicationSceneViewController` instance `setContentReferenceSize:withContentOrientation:andContainerOrientation:` (v48@0:8{CGSize=dd}16q32q40) — SmallWindow/Scene/MFIOS17SceneSessionProvider.m
- `SBDeviceApplicationSceneHandle` instance `newSceneViewWithReferenceSize:contentOrientation:containerOrientation:hostRequester:` (@56@0:8{CGSize=dd}16q32q40@48) — SmallWindow/Scene/MFIOS17SceneSessionProvider.m
- `SBDeviceApplicationSceneViewController` instance `containerOrientation` (q16@0:8) — SmallWindow/Scene/MFIOS17SceneSessionProvider.m
- `SBDeviceApplicationSceneViewController` instance `contentOrientation` (q16@0:8) — SmallWindow/Scene/MFIOS17SceneSessionProvider.m, SmallWindow/Scene/MFSceneLaunchLayoutContextProbe.m, SmallWindow/Scene/MFSceneOrientationAuthorityProbe.m
- `SBDeviceApplicationSceneViewController` instance `setContentReferenceSize:withContentOrientation:andContainerOrientation:` (v48@0:8{CGSize=dd}16q32q40) — SmallWindow/Scene/MFIOS17SceneSessionProvider.m
- `SBIconController` instance `mainDisplaySceneManager` (@16@0:8) — SmallWindow/Scene/MFIOS17SceneSessionProvider.m, SmallWindow/Scene/MFWorkspaceHandoffTransaction.m, SmallWindow/Service/MFSmallWindowEnvironment.m
- `SBMainWorkspaceTransitionRequest` instance `setDisplayConfiguration:` (v24@0:8@16) — SmallWindow/Scene/MFIOS17SceneSessionProvider.m, SmallWindow/Scene/MFSceneSystemBackgroundTransition.m
- `SBNotificationBannerDestination` instance `_requestFromPresentable:` (@24@0:8@16) — SmallWindow/Interaction/MFNotificationBannerDismissal.m
- `SBNotificationBannerDestination` instance `notificationRequestPresenter:shouldTransitionToStage:forTrigger:completionBlock:` (v48@0:8@16@24q32@?40) — SmallWindow/Interaction/MFNotificationBannerDismissal.m
- `SBSceneViewController` instance `containerOrientation` (q16@0:8) — SmallWindow/Scene/MFIOS17SceneSessionProvider.m
- `SBSceneViewController` instance `contentOrientation` (q16@0:8) — SmallWindow/Scene/MFIOS17SceneSessionProvider.m, SmallWindow/Scene/MFSceneLaunchLayoutContextProbe.m, SmallWindow/Scene/MFSceneOrientationAuthorityProbe.m
- `SBSceneViewController` instance `setContentReferenceSize:withContentOrientation:andContainerOrientation:` (v48@0:8{CGSize=dd}16q32q40) — SmallWindow/Scene/MFIOS17SceneSessionProvider.m
- `SBSystemGestureManager` instance `isValid` (B16@0:8) — SmallWindow/Scene/MFIOS17SceneSessionProvider.m
- `SBWorkspaceTransitionRequest` instance `setDisplayConfiguration:` (v24@0:8@16) — SmallWindow/Scene/MFIOS17SceneSessionProvider.m, SmallWindow/Scene/MFSceneSystemBackgroundTransition.m

### Type encoding differs
- `FBSSceneTransitionContext` instance `actions`: @"NSSet"16@0:8 → @16@0:8 — Runtime/MFExternalApplicationDiagnostics.m, SmallWindow/Scene/MFIOS17SceneSessionProvider.m, SmallWindow/Scene/MFWorkspaceHandoffTransaction.m
- `FBSSceneTransitionContext` instance `animationSettings`: @"BSAnimationSettings"16@0:8 → @16@0:8 — SmallWindow/Scene/MFIOS17SceneSessionProvider.m
- `FBSSceneTransitionContext` instance `originatingProcess`: @"BSProcessHandle"16@0:8 → @16@0:8 — Runtime/MFExternalApplicationDiagnostics.m
- `UIApplicationSceneTransitionContext` instance `actions`: @"NSSet"16@0:8 → @16@0:8 — Runtime/MFExternalApplicationDiagnostics.m, SmallWindow/Scene/MFIOS17SceneSessionProvider.m, SmallWindow/Scene/MFWorkspaceHandoffTransaction.m
- `UIApplicationSceneTransitionContext` instance `animationSettings`: @"BSAnimationSettings"16@0:8 → @16@0:8 — SmallWindow/Scene/MFIOS17SceneSessionProvider.m
- `UIApplicationSceneTransitionContext` instance `originatingProcess`: @"BSProcessHandle"16@0:8 → @16@0:8 — Runtime/MFExternalApplicationDiagnostics.m

### Candidate-only (selector gone in the baseline build)
- `SBApplicationSceneViewController` instance `section`
- `SBDeviceApplicationSceneViewController` instance `section`
- `SBIconController` instance `interfaceOrientation`
- `SBIconController` instance `invalidate`
- `SBIconController` instance `loadView`
- `SBIconController` instance `orientation`
- `SBIconController` instance `preferredContentSize`
- `SBIconController` instance `section`
- `SBIconController` instance `setInterfaceOrientation:`
- `SBIconController` instance `supportedInterfaceOrientations`
- `SBIconController` instance `title`
- `SBIconController` instance `view`
- `SBIconController` instance `viewDidAppear:`
- `SBIconController` instance `viewWillAppear:`
- `SBMainSwitcherControllerCoordinator` instance `displayIdentity`
- `SBMainSwitcherControllerCoordinator` instance `layoutState`
- `SBMainSwitcherControllerCoordinator` instance `unlockedEnvironmentMode`
- `SBSceneViewController` instance `section`

## Source-declared encodings: 40 match on baseline, 0 of them break on candidate, 0 match only on candidate

## Ivars: 3 found on baseline, 3 on candidate
- `_backgroundingAppSceneEntities`: same
- `_scenesToBackground`: same
- `_windowScene`: same


# 适配工作清单（人工整理，2026-10-21）

探针结论：2665 个选择子两版完全一致，差异集中在下面十行。重新类型化的六个属性读取器（`actions` / `animationSettings` / `originatingProcess`：17 带类名 `@"NSSet"16@0:8`，16 是 `@16@0:8`）由 `MFSceneSessionRuntimeObjectGetter` 按返回类型首字符 `@` 判定，不受影响。

| 功能点 | 17.1.1（21B91） | 编码 | 16.0.2（20A380） | 编码 | 涉及文件 | 做法 |
| --- | --- | --- | --- | --- | --- | --- |
| 相机资格（mediaserverd hook） | FigCaptureClientApplicationStateMonitorClient hasBackgroundCameraAccess | B16@0:8 | FigCaptureClientSessionMonitorClient hasBackgroundCameraAccess | B16@0:8 | Runtime/MFCameraDaemon.m | 类名不同，选择子与编码相同：按存在的类名 hook（TrollOpen 相机库同样同时带两个类名） |
| Scene 视图创建 | SBDeviceApplicationSceneHandle newSceneViewWithReferenceSize:contentOrientation:containerOrientation:hostRequester: | @56@0:8{CGSize=dd}16q32q40@48 | SBDeviceApplicationSceneHandle newSceneViewWithReferenceSize:orientation:hostRequester: | @48@0:8{CGSize=dd}16q32@40 | SmallWindow/Scene/MFIOS17SceneSessionProvider.m | 16 只有一个方向参数（内容与容器同向）；提供者按存在的选择子分代 |
| Scene 视图尺寸与方向 | SBSceneViewController setContentReferenceSize:withContentOrientation:andContainerOrientation: | v48@0:8{CGSize=dd}16q32q40 | SBSceneViewController setContentReferenceSize:withInterfaceOrientation: | v40@0:8{CGSize=dd}16q32 | SmallWindow/Scene/MFIOS17SceneSessionProvider.m | 同上 |
| Scene 视图方向读取 | SBSceneViewController contentOrientation / containerOrientation | q16@0:8 | SBSceneViewController contentInterfaceOrientation | q16@0:8 | MFIOS17SceneSessionProvider.m、MFSceneLaunchLayoutContextProbe.m、MFSceneOrientationAuthorityProbe.m | 16 只有一个读取器 |
| 通知横幅进会话（hook） | SBNotificationBannerDestination notificationRequestPresenter:shouldTransitionToStage:forTrigger:completionBlock: | v48@0:8@16@24q32@?40 | SBNotificationBannerDestination notificationViewController:shouldFinishLongLookTransitionForTrigger:withCompletionBlock: | v40@0:8@16q24@?32 | Tweak.xm、SmallWindow/Interaction/MFNotificationBannerDismissal.m、MFNotificationSmallWindowController | 17 的“请求呈现者 + 阶段”在 16 是“通知视图控制器 + 长看过渡”；参数语义要对照（stage 枚举 vs 长看触发） |
| 横幅呈现对象访问 | SBNotificationBannerDestination _requestFromPresentable: / presentedPresentable / _setPresentedPresentable: | @24@0:8@16 | SBNotificationBannerDestination presentedPresentableVC / _setPresentedPresentableVC: | @16@0:8 | SmallWindow/Interaction/MFNotificationBannerDismissal.m | 16 直接持有视图控制器，请求要从视图控制器上取 |
| 工作区过渡上下文关动画 | SBWorkspaceApplicationSceneTransitionContext setAnimationDisabled: | v20@0:8B16 | （16 无此方法）；候选：animationFence, fencesAnimations, setAnimationFence:, setFencesAnimations: | — | SmallWindow/Service/MFSmallWindowEnvironment.m:1015、SmallWindow/Scene/MFWorkspaceHandoffTransaction.m:431 | 16 上改用动画设置对象（零时长）或接受有动画；需真机验证交接观感 |
| 主显示 Scene 管理器 | SBIconController mainDisplaySceneManager（17 另有 SBSceneManagerCoordinator +mainDisplaySceneManager） | @16@0:8 | SBSceneManagerCoordinator +mainDisplaySceneManager（16 唯一路线） | @16@0:8 | SmallWindow/Service/MFSmallWindowEnvironment.m、MFWorkspaceHandoffTransaction.m、MFIOS17SceneSessionProvider.m | 两版都有协调器路线；确认代码先走协调器 |
| 显示配置写入 | SBWorkspaceTransitionRequest setDisplayConfiguration: | v24@0:8@16 | FBSMutableSceneSettings setDisplayConfiguration:（两版都有） | v24@0:8@16 | MFIOS17SceneSessionProvider.m:1675、MFSceneSystemBackgroundTransition.m:352 | 调用对象是可变 settings，不受影响；确认不是请求对象 |
| 系统手势管理器有效性 | SBSystemGestureManager isValid | B16@0:8 | （16 无） | — | MFIOS17SceneSessionProvider.m:563（只读取证） | 缺失即不记录，无业务影响 |

不需要改的项（探针标记但无影响）：`SBTransitionSwitcherModifierEvent description`、`UIKeyboard window`、`_UIKeyboardLayerHostView layoutSubviews / didMoveToWindow` 在 16 由父类提供，hook 与读取照常；`UIKeyboard`、`_UIRemoteKeyboards`、`UITextEffectsWindow` 的键盘外置 hook 目标选择子两版相同。

包与门禁：主 Makefile `TARGET = iphone:clang:latest:17.1` 使 dylib 的最低系统为 17.1，dyld 在 16 上拒绝加载，必须降到 16.0；`Runtime/MFRuntimeSupport.m` 的精确 17.1.1 门禁改为 16.0–17.x 范围 + 能力集合；`control` 的 `firmware (>= 17.1.1), (<< 17.1.2)` 放宽。

探针未覆盖、要在真机验证的：`Runtime/MFNativeApplicationRouter.m` 对 `_handleUserActionRequest…` 的参数偏移（0x30）；`MFSceneTaskLifecycleBridge` / `MFSceneLaunchLayoutContextProbe` 的 ivar 名（三个已探到的 ivar 两版相同）；微信 / QQ / 抖音的 App 侧探针属于 App 版本维度，与系统版本无关。
