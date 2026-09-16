# 329操作日志审计：请求排队、角色交换与后台关闭

## 范围与结论

用户在USB采集开启后操作，明确结束后停止采集。采样时间为2026-09-10 19:28:18—19:32:18（UTC+8）；设备实际加载329，主库UUID `CC314859-548F-3FFF-8F72-D641D46745D6`，Source SHA256 `f541ea2ec0a6cad344a9d2328a6cef0965e5c0e55e3be255aeaa0a60781230c6`。没有安装或重载其他候选。

审阅8155行魅流/客户端日志、239004行SpringBoard/lsd系统日志、操作前后生产报告以及保留的终态历史。历史中的19:23、19:24王者记录早于本次采集，未混入本次结论。源文件与日志相互核对，并对请求标识和Mini所有权发布做了一次离线最小复现。

结论为三个已定位的代码问题：队列回放使用空操作ID；同步角色交换期间单例Mini输入所有权被旧角色重新发布并撤销；已有Scene关闭结果缺少上层消费的后台确认字段。另有冷启动等待、主线程停顿、手势依赖过多和无法归属的布局冲突需要性能/兼容性核查，不能都归因于这三个Bug。

## 操作还原

| 时间 | 实际动作与模块 | 结果 |
| --- | --- | --- |
| 19:28:54—57 | 底角Launcher选微信 → DirectColdScene → 系统启动UIView → 原生Surface/owner | 成功，打开到实时Surface约3.534秒 |
| 19:29:04—06 | 底角选QQ → 微信Lightweight降为Mini → QQ冷启动 | 成功，约2.601秒 |
| 19:29:12 | 底角选抖音 → 旧Mini微信退后台 → QQ降为Mini → 新请求回放 | 抖音请求ID为空，Coordinator校验拒绝；QQ回滚Lightweight |
| 19:29:20—29 | 再次底角选抖音 → QQ降为Mini → 抖音冷启动 | 成功，约8.790秒 |
| 19:29:25—37 | 再次底角操作，Recognizer保持Changed且touchCount=1 | 12秒断言硬期限到达，取消选择；没有提交App打开请求 |
| 19:29:47—48 | 底角选择后释放 | 释放点不在项目命中区域，取消；没有提交App打开请求 |
| 19:30:26 | 底角重新选微信 → 旧Mini QQ退后台 → 抖音降为Mini → 新请求回放 | 微信请求ID为空，再次被Coordinator拒绝；抖音回滚Lightweight |
| 19:30:28—29 | 重试微信，复用后台已有Scene | 成功，约0.830秒；抖音成为Mini |
| 19:30:41—42 | 单击抖音Mini，要求它与微信Lightweight交换 | 目标Mini输入所有权校验失败；UI和Registry回滚后输入仍不稳定，触发两个小窗关闭 |
| 19:30:49之后 | 系统Switcher/前台变化和客户端会话数据发布 | 结束报告中无浮窗，无待打开/关闭请求，无进行中的路由事务 |

此次主要覆盖Launcher入口、冷/热启动、最近任务轮换、Mini放大交换、失败回滚和后台关闭。没有有效贴边胶囊恢复、横竖切换、相机/扫一扫或跨App登录/分享请求证据，不能据此验收那些场景。

## P1：队列回放后使用空请求标识

同一故障在抖音19:29:12、微信19:30:26各发生一次。历史报告两个失败请求的`requestIdentifier`均为`""`，而直接重试都有UUID并成功。

链路：

1. Router用`requestIdentifier ?: @""`把不存在的通知关联ID放入字典队列，包含旧Mini替换后的内部回放。
2. drain只判断值是不是NSString，空字符串会原样传给新worker的`notificationRequestIdentifier`。
3. OpenPipeline用`notificationRequestIdentifier ?: NSUUID.UUID.UUIDString`构造必需操作ID。空字符串不是nil，所以UUID分支不执行。
4. 实际`MFSmallWindowRequest.isValid`要求非空ID、非空bundle和创建时间，因此Coordinator直接拒绝。此时目标App进程/Scene准备尚未执行，不能归因于启动图、相机或目标App兼容性。

影响不限抖音/微信：普通打开只要经过相同延迟/替换队列都有风险。当前还在完整验证目标请求前退役旧Mini，导致一个无效请求也会改变旧任务布局。

修复建议：在入口区分必需的打开操作ID与可选的通知/跨App关联ID；操作ID在第一次受理时生成并贯穿队列。短期至少将队列中的空关联ID归一成nil，并在构造实际Request时以length判断；保留真实通知/跨App请求的原ID，避免破坏回调关联。完整请求校验应发生在退役旧任务之前。

源码：[队列写入](../../SmallWindow/Service/MFSmallWindowService+Router.inc#L1262)、[队列取出](../../SmallWindow/Service/MFSmallWindowService+Router.inc#L1785)、[实际请求构造](../../SmallWindow/Service/MFSmallWindowService+OpenPipeline.inc#L943)、[实际有效性检查](../../SmallWindow/Core/MFSmallWindowRequest.m#L38)。日志：`app.log`3248、6858行；历史索引3、5。

## P1：Mini/Lightweight交换的输入所有权被中间视觉更新覆盖

19:30:42的完整目标合同显示微信已进入Mini：Coordinator、Presenter、Registry、对象身份、SurfaceLease和live Surface绑定均成立；唯一不满足的关键项是`miniSystemOwnerArmed=false`，其自身`miniTargetEmpty=0`。这不是Scene丢失或App崩溃。

同步调用顺序存在确定冲突：

1. Router先将微信Lightweight缩成Mini，向进程级单例Recognizer发布微信目标。
2. 再将抖音Mini放大。`restoreLightweightHostViewForRequest:`先调用`interruptVisualTransition`，此时抖音仍然`compact=YES`。
3. interrupt通过`applyVisualPose → updateInteractionRegions`重新发布旧抖音Mini，覆盖刚发布的微信目标。
4. 抖音切换到Lightweight后撤销自己的Mini目标，单例Recognizer的目标变空。微信仍保存自己的目标ID，但它已不是单例当前发布的目标。
5. Router立即要求两个最终合同稳定，于是失败。回滚也存在相同的角色/输入顺序问题，最后主动关闭两窗。

离线复现直接抽取当前Recognizer的publish/withdraw/isArmed方法，按上述顺序执行：新Mini从armed变为unarmed；在旧目标撤销后重新发布新目标，控制组恢复armed。该复现证明所有权覆盖机制，不能替代真机动画验收。

修复建议：把“读取/恢复视觉位置”与“发布业务输入所有权”分开；角色交换期间暂停各Presenter自行抢占单例目标，先完成两边角色/几何改变，再由事务一次发布最终Mini所有者和最终Lightweight所有者。只有两边最终输入和Surface合同同时成立才提交，回滚同样按原角色对一次性恢复。不能以单次过渡帧未armed直接判定两个合法Scene都应关闭。

源码：[交换顺序与回滚](../../SmallWindow/Service/MFSmallWindowService+Router.inc#L735)、[视觉更新会更新输入区域](../../SmallWindow/Presentation/MFSmallWindowShellPresenter.m#L601)、[恢复Lightweight的中断顺序](../../SmallWindow/Presentation/MFSmallWindowShellPresenter.m#L4165)、[单例目标发布/撤销](../../SmallWindow/Interaction/MFSystemMiniGestureRecognizer.m#L532)。日志：`app.log`7352、7368、7471、7580行；完整合同位于`history-6-event-20.json`。

## P1：已有Scene已退后台，但上层误报保留失败

微信交换失败后的关闭日志标记`closed-keepalive-system-background-rejected-failed-closed`。完整ownerEvidence却显示同一Scene/handle/process仍被唯一识别，进程运行中、foreground=false、backgrounded=true、visibility=1、contentState=0，已经退出全屏/前台。

问题在契约：Close服务不仅读原生状态，还强制要求`diagnosticSnapshot.hostDetails.keepAliveSystemBackground`中的三个确认字段；本次direct-existing session没有输出这个字典，所以`systemBackground={}`，计算结果恒为false。`MFExistingHostedSceneSession`实际后台事务已校验身份、几何和系统状态并成功回调，却仍被上层丢弃保留凭据。这会影响后续精确恢复和任务追踪，不能只改日志文字。

修复建议：为各Session Provider统一结构化的关闭/保留结果，明确成功、仍归Workspace、身份变化、真实后台失败等状态，包含本次事务的exact identity和系统读回确认。上层消费这个正式结果，不依赖某一种实现的可选诊断字典。不要仅以缺失字典推断系统拒绝，也不要单独看某个foreground布尔值就跳过身份检查。

源码：[已有Scene关闭事务](../../SmallWindow/Scene/MFExistingSceneSessionProvider.m#L327)、[Close上层读取实现专属字典](../../SmallWindow/Service/MFSmallWindowService+Close.inc#L190)。历史索引6的最后事件，`ownerEvidence.systemBackground={}`且lifecycle完整。

## P2：性能信号与可优化的等待

- 微信/QQ/抖音这三次冷启动都取得了系统启动UIView，并记录prelaunch staged及handoff-to-live。临时SceneView没有分配Presenter的记录在微信、抖音可见；QQ明确available/staged。说明329原生启动表示接线有实际证据；日志没有像素，仍不能据此宣称启动图内容、圆角或每帧无闪烁已验收。
- 抖音打开到实时Surface约8.790秒。系统启动UIView在19:29:20.48已显示，App首次输出魅流客户端日志为24.398，Presenter为25.034，原始图层首次观察约27.067，正确客户端窗口证据28.579，系统ready/显示29.214。耗时跨进程加载、App初始化、窗口发布与系统内容就绪多个阶段，不能全部归入小窗动画。
- Surface等待超过3秒后使用0.5秒轮询，存在额外等待的上限。应由Scene内容状态/客户端窗口更新主动唤醒检查，保留身份、几何与输入合同，轮询仅作为兜底。
- SpringBoard HangTracer记录4个独立停顿：19:29:47约0.27秒，19:30:29约0.31秒，19:30:30约0.26秒，19:30:39约0.42秒。同一次停顿的always-on与not-over-threshold两行已去重。没有调用栈/CPU采样，不能将其全部归因于魅流。
- 19:29:04系统警告350个手势识别器依赖。应按Recognizer类/实例与注册次数定位重复依赖，并检查全局识别器与临时原生启动视图的生命周期；350指依赖数量，不是350个魅流识别器。
- 启动期存在大量ABI/方法枚举诊断。可将能力发现按类与镜像缓存，常规日志保留阶段、结果和失败原因，详细枚举按需采集；这属于优化方向，当前日志没有量化它对停顿的独占贡献。

## 手势取消与未归属的系统日志

19:29:37的底角取消明确来自12秒硬期限，之前多次touchCount=1/Changed的软期限延长。19:29:48明确为release-outside-item-hit-frame。这两次未进入App打开流程，不应与两个空请求ID失败混为一谈。硬期限保护按当前代码执行，但如果用户仍在合法长按选择，直接取消会影响体验；后续可将长期选择交给持续可操作的面板并释放系统排他手势，避免盲目延长排他占用。日志不能证明用户实际手指已离开而系统仍误判接触。

系统日志另有45条约束冲突，涉及混淆类`SNyxzFFvyZpwKoAt`，包括同一bottom约束相差3pt、临时width=0与子视图固定宽度冲突。当前源码未确定该类归属，需要补class所属动态库证据后归因。蓝牙类型、通知文件缺失、ActivityUIServices后台截图失败等日志也不能直接算为魅流Bug。采样未见SpringBoard崩溃/重启证据；开始与结束均为同一候选，结束时队列已清空。

## 修复与复测顺序

1. 修复必需操作ID的生命周期，并在旧任务退役前校验请求。复测“Mini A + Lightweight B → 打开C”、失败后重试、已有Scene回放、真实通知和外部请求ID关联。
2. 修复角色交换事务中的单例输入所有权。复测双向多次交换、动画中快速再点、失败回滚，确认唯一Mini输入目标始终与最终Registry角色一致。
3. 统一所有Provider的后台保留结果。复测冷建Scene与已有Scene各自关闭、再开，以及关闭期间Workspace接管。
4. 在同候选基础上补少量性能采样，定位停顿栈和依赖来源，再处理轮询延迟和详细诊断开销。

本轮只分析与记录证据，没有修改业务代码或打新包。日志位于`device-access/329-operation-audit-20260910-192818/`；`evidence-manifest.json`记录原始文件SHA256，`analysis-summary.json`记录结构化结论，`reproduce-current-contracts.m`为离线最小复现，`after-production-history.plist`提供未被syslog单条长度截断的合同详情。
