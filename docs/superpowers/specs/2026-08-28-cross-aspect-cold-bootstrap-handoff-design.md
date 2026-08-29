# Cross-Aspect Cold Bootstrap Handoff Design

状态：用户已确认，`0.8.8-185` 按本规格实施

日期：2026-08-28

目标版本：`0.8.8-185`

## 1. 摘要

MeiFlow 当前能把一个已经存在的后台跨方向 App Scene 通过系统 Workspace warm activation
转换为目标方向原生 Surface，再经 exact owner handoff、Home 回收和 184 hidden staging 形成
正确小窗。真机已验证热启动王者可得到 `orientation=3 / 852×393` 客户端，并且 MeiFlow
Shell 可以在最终画布准备完成后唯一 Reveal。

冷启动仍失败。184 冷日志证明 `DirectSystemScene` 能创建唯一进程、Scene、Handle、
`_UIScenePresentationView` 和 `852×393` 外层 Host，但 App 客户端始终以
`orientation=1 / 393×852` 启动；12 秒内没有目标方向 client Surface，最终按
`client-native-orientation-surface-timeout` 失败。外层 Host 目标比例不能替代 App 客户端的
系统启动方向权威。

185 新增 `CrossAspectColdBootstrapHandoff`。在 Scene/Handle 被权威证明不存在时，Service 先按
`bundleIdentifier + openGeneration` 在 `MFSceneSurfaceHandoffRegistry` 创建一次性 cold
reservation，然后调用系统 Workspace 冷启动。Owner observer 看到目标 bundle 新建 Scene 的
首个目标方向原生 source Presenter 时，将 reservation 候选提交给 Service；Service 重新解析
唯一 Scene/Handle/Process、一次性冻结 OpenTransaction 身份、把 reservation 绑定到 exact
Scene，随后复用已验证的 Lease/waiter/owner handoff、Home 回收和 184 Atomic Reveal。

该设计仍属于方案 A。方案 B“Home 保持 primary 时生成非 primary 目标方向冷 Surface”不进入
185，因为当前无验证 ABI，冷日志反而证明现有非 primary Direct 冷启动只产生竖屏客户端。

## 2. 证据基线

### 2.1 184 热启动成立

184 热启动链已经真机闭合：

```text
Home + exact background Scene
→ CrossAspectBootstrapHandoff
→ assignment source offer
→ exact owner handoff
→ TargetAcquired
→ Home / SourceReleased
→ hidden final geometry
→ bootstrap-atomic-reveal-v184
→ Floating committed
```

最终内容为原生 `852×393` Surface 等比缩放到约 `380×175.28`，同一 Shell/Host identity，
无 client pixel rotation、第二 Scene、Home snapshot 或全屏 cover。

### 2.2 184 冷启动失败

冷测试窗口：`2026-08-28 18:39:47–18:40:00`。

关键事实：

```text
route=direct-system-scene
exactExistingBackground=0
uniqueIdentity=0
```

系统成功创建 `PID 36664`；App 注入成功；唯一 Scene 为
`sceneID:com.tencent.smoba-default`；Presenter/Host 为 `852×393`；MeiFlow Shell 已正确按
`380×199.28` 隐藏附着。但客户端长期为：

```text
clientOrientation=1
clientBounds=393×852
clientOrientationMatch=0
clientBoundsMatch=0
nativeSurfaceReady=0
```

最终：

```text
reason=client-native-orientation-surface-timeout
hostRevealed=0
openRoute=direct-system-scene
```

原始证据：

- `/private/tmp/meiflow-088184-cold.VLHPdU/idevicesyslog-full.txt`
  - SHA-256：`8fe9f43c14e1c43db9fe8eb18e6281f59012856861f77402c0de21397fcb3f9b`
- `/private/tmp/meiflow-088184-cold.VLHPdU/cold-window-183948-184010.txt`
  - SHA-256：`19de5d601c0b1c47ec0326c7d5874fcdf6e4ec55e354cffc89ee3d4cd004783b`
- `/private/tmp/meiflow-088184-cold.VLHPdU/meiflow-focused.txt`
  - SHA-256：`8b5705d81bffc794c0329e768b91705c3dcbd40d47d2cadb1ec2bb0bbb9e5710`

## 3. 目标

185 必须实现：

1. 在目标 Scene/Handle 被权威证明不存在时预登记 cold consumer。
2. 让系统第一次 Workspace 冷启动有机会按 App 原生方向生成客户端 Surface，并在首个目标方向
   source Presenter 出现时接管；185 本身不伪造或强制客户端方向。
3. 只创建一个目标 App Process、一个 Scene 和一个系统 source Presenter 链。
4. 在 source assignment 时把 bundle reservation 一次性绑定到唯一 exact Scene。
5. 绑定后复用现有 182 assignment-time Handoff，不复制 Owner mutation。
6. TargetAcquired 后复用现有 Home demotion 和 SourceReleased 证据。
7. 复用 184 hidden staging；MeiFlow Shell 第一次可见就是最终几何。
8. 普通系统 App 启动在没有 cold reservation 时不得被认领。
9. 失败有界、身份失败关闭、Home 恢复，不静默回退到 Direct。
10. 同方向冷启动、热启动、前台 exact handoff、Mini、锁恢复和 QuickReply 合同不变。

### 3.1 系统前提与证伪条件

预登记 consumer 只改变“谁在首个系统 Presenter assignment 到达时等待并接管”，不会改变
系统如何计算 App 冷启动方向。设计成立仍依赖一个必须由 185 真机日志验证的系统前提：普通
Workspace 冷启动第一次创建的 App client Surface，按目标 App 的原生方向合同生成。

因此 185 的第一轮真机包同时是功能候选和可证伪实验：

- 若首次 source Presenter 的 App client 已为 `orientation=3 / 852×393`，继续 exact bind 和
  Handoff；
- 若首次 source Presenter 仍为 `orientation=1 / 393×852`，保持 Floating Shell 不可见并有界
  失败；
- 不用 host aspect、pixel transform 或二次 Direct open 把失败样本伪装成成功。

这条边界意味着“预登记”不是对结果的猜测：它把当前缺失的首个原生 Presenter 接管点做成可
观测、可拒绝、可回滚的系统事务。

## 4. 非目标

185 不做：

- 方案 B 非 primary Surface 研究或实现；
- 消除系统自身的冷启动/Bootstrap primary 动画；
- 创建第二 Scene；
- 先创建 Direct Presenter 再升级为 warm Bootstrap；
- 修改 App `supportedInterfaceOrientations`；
- 调用 client orientation setter 或 geometry request；
- 旋转、裁切、非等比缩放 App pixels；
- 使用全屏 cover、Home snapshot 或大块启动 Placeholder；
- 主动终止冷启动 App；
- 修改 QQ、微信、抖音 QuickReply 平台合同；
- 缩窄或扩大 `com.apple.UIKit` 注入范围。

## 5. 全局不变量

### 5.1 身份不变量

一笔 cold open 最终只能拥有：

```text
one bundleIdentifier
→ one openGeneration
→ one reservationIdentifier
→ one Process
→ one Scene
→ one Handle
→ one source Presenter assignment
→ one Handoff
→ one Floating Session/Shell
```

任何第二候选、重绑、generation 漂移或 token 变化均 fail-closed。

### 5.2 Owner 不变量

Owner observer 只能提交候选和 activation block。它不能：

- 自行决定业务 bundle reservation；
- 在 Service 绑定 exact identity 之前激活 target owner；
- 创建 Lease；
- 创建 Shell；
- 请求 Home；
- 修改 Scene/Handle/Process；
- 选择回退路线。

Service 必须先完成 exact identity、Lease 和 provider waiter，Registry 才能在下一主线程周期授权
Owner activation。

### 5.3 视觉不变量

系统 Bootstrap 可以可见；MeiFlow Floating Shell 在 184 最终准入前必须保持：

```text
shell.alpha=0
hostRevealed=0
clientLayerRevealAuthorized=0
```

不得用本地像素遮盖系统动画。

## 6. 路由策略

`MFSmallWindowOpenRoute` 新增：

```c
MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff
```

`MFSmallWindowOpenRouteInputs` 新增：

```c
bool authoritativeColdCrossAspectBootstrapEligible;
```

冷 Bootstrap 的精确准入：

```text
requestValid
ownerResolutionAuthoritative
frontmostState == Home
ownerDisposition == SceneAbsent
targetSceneAuthoritativelyAbsent == true
handlesState == Enumerable
enumerationCompleted == true
handleContractFailureCount == 0
targetHandleCount == 0
uniqueIdentity == false
retainedSession == nil
targetOrientationConstrained == true
targetAspect != currentHomeAspect
```

`targetSceneAuthoritativelyAbsent` 是现有 owner resolution 的计算结果，不是新增字符串字段。
`uniqueIdentity == false` 单独永远不是冷启动证据：它也可能表示 getter/ABI 失败、枚举未完成或
多 Scene 歧义。生产路由不另行猜测“Process absent”；真冷启动验收通过进程日志确认启动前无
PID。即使系统存在无 Scene 的预热进程，只要 Scene/Handle 的零结果权威，仍可走同一 bundle
bootstrap 合同。

上述复合布尔由新增的 pure-C `MFSmallWindowColdBootstrapPolicy` 计算，输入只来自现有 owner
resolution 快照和 orientation policy；Router 只消费结果，不在路由分支里重新解释私有对象。
只要 handles getter 不可用、枚举未结束、存在 contract failure、目标 handle 数不为零，或
owner disposition 不是 `SceneAbsent`，该布尔必须为 false。

Pure-C 边界固定为：

```c
typedef struct {
    bool frontmostIsHome;
    bool ownerDispositionIsSceneAbsent;
    bool targetSceneAuthoritativelyAbsent;
    bool handlesEnumerable;
    bool enumerationCompleted;
    size_t handleContractFailureCount;
    size_t targetHandleCount;
    bool uniqueIdentityAvailable;
    bool retainedSessionPresent;
    bool targetOrientationConstrained;
    int targetAspectValue;
    int homeAspectValue;
} MFSmallWindowColdBootstrapEligibilityInputs;

bool MFSmallWindowColdBootstrapIsEligible(
    MFSmallWindowColdBootstrapEligibilityInputs inputs
);

typedef enum {
    MFSmallWindowColdIdentityResolutionReject = 0,
    MFSmallWindowColdIdentityResolutionRetry,
    MFSmallWindowColdIdentityResolutionAccept
} MFSmallWindowColdIdentityResolutionDisposition;
```

Identity disposition 的对象相等比较仍由 Service 完成，policy 只接收
`bundleMatches / generationMatches / candidateSceneMatches / uniqueIdentityComplete /`
`enumerationCompleted / contractFailureCount / targetHandleCount / targetSceneCount /`
`retriesRemaining` 等布尔或计数事实。bundle/generation/对象不匹配、多 Scene 和 ABI failure
永远为 Reject；仅 manager 索引未稳定且还有次数时为 Retry；唯一且同一 candidate 才为 Accept。

路由优先级：

1. 无效请求或 owner 不权威 → `Rejected`；
2. exact background cross-aspect → `CrossAspectBootstrapHandoff`；
3. authoritative Scene-absent cold cross-aspect → `CrossAspectColdBootstrapHandoff`；
4. interactive underlay 其他情况 → `DirectSystemScene`；
5. 当前 Workspace exact owner 且能力可用 → `ExactOwnerHandoff`；
6. 其余权威请求 → `DirectSystemScene`。

Cold Bootstrap 不允许 `MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease` 创建 Direct target。
在 `MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition` 中，它与 warm Bootstrap
合同一致：SourceReleased 前目标成为 Workspace owner 是系统启动过程的一部分，不触发竞争 abort；
SourceReleased 后再次抢回 Workspace 才按异常处理。

## 7. Registry 数据模型

### 7.1 Reservation 模式

`MFSceneSurfaceHandoffReservation` 增加内部模式：

```objc
typedef NS_ENUM(NSUInteger, MFSceneSurfaceHandoffReservationMode) {
    MFSceneSurfaceHandoffReservationModeExactScene = 0,
    MFSceneSurfaceHandoffReservationModeColdBundle
};
```

Cold reservation 内部字段：

```objc
@property MFSceneSurfaceHandoffReservationMode mode;
@property NSString *bundleIdentifier;
@property NSUInteger openGeneration;
@property NSInteger targetAspectValue;
@property NSDate *createdAt;
@property id candidateScene;
@property id scene;
@property BOOL identityBound;
@property BOOL sourceOffered;
@property dispatch_block_t activation;
@property MFSceneSurfaceHandoff *handoff;
```

现有 exact reservation 继续以 `scene` pointer 为唯一键，不改变行为。

### 7.2 公共候选值对象

新增不可变值对象：

```objc
@interface MFSceneSurfaceColdCandidate : NSObject
@property (nonatomic, copy, readonly) NSString *reservationIdentifier;
@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, assign, readonly) NSUInteger openGeneration;
@property (nonatomic, strong, readonly) id scene;
@property (nonatomic, assign, readonly) CGSize nativeSourceSize;
@end
```

它只跨 Registry→Service 主线程回调传递候选，不携带 Presenter、activation block、联系人数据
或对象 description；`scene` 是 SpringBoard 进程内已经观察到的同一对象引用。

### 7.3 新 Registry API

```objc
typedef void (^MFSceneSurfaceColdCandidateHandler)(
    MFSceneSurfaceColdCandidate *candidate
);

- (nullable NSString *)pendingColdReservationBundleIdentifier;

- (nullable NSString *)reserveColdHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                   openGeneration:
        (NSUInteger)openGeneration
                                                 targetAspectValue:
        (NSInteger)targetAspectValue
                                                           timeout:
        (NSTimeInterval)timeout
                                                  candidateHandler:
        (MFSceneSurfaceColdCandidateHandler)candidateHandler;

- (BOOL)offerAssignmentSourceForColdScene:(id)scene
                          bundleIdentifier:(NSString *)bundleIdentifier
                          nativeSourceSize:(CGSize)nativeSourceSize
                                activation:(dispatch_block_t)activation;

- (BOOL)bindColdReservationIdentifier:(NSString *)identifier
                                scene:(id)scene
                     bundleIdentifier:(NSString *)bundleIdentifier
                       openGeneration:(NSUInteger)openGeneration;
```

`reserveHandoffForScene:`、`offerAssignmentSourceForReservedScene:` 和 exact provider API 保持不变。

## 8. Registry 状态机

Cold reservation 只能按以下顺序：

```text
Unbound
→ CandidateOffered
→ ExactIdentityBound
→ PromotedToWaiter
→ publish-and-claim atomically
→ Claimed
```

允许的终止：

```text
Unbound/CandidateOffered/ExactIdentityBound
→ Cancelled | Expired
```

规则：

- 全局同时最多一个未结束 cold reservation；Root Router 的 latest-wins 先取消旧请求，再允许不同
  bundle 创建新 reservation；
- 同 openGeneration 最多一个 reservation；
- Candidate 只允许一次；
- `candidateScene` 一旦设置不能改变；
- bind 的 Scene 必须与 candidate 完全相同；
- Service 必须先权威解析出非空 Handle/Process，Registry 再接受 bind；Registry 不重复拥有
  Handle/Process，它只把 reservation 的 `scene` 键从 bundle 候选冻结为 exact Scene；
- openGeneration 必须相同；
- identityBound 后不能再次 bind；
- 未 bind 不允许 `claimHandoffForScene:` 把 reservation 提升为 waiter；
- `CandidateOffered` 起 `hasPendingClaimForScene(candidateScene)` 必须为真，避免 Owner
  activation 的 exact-consumer 门在 Service 回调前误拒绝；
- activation 必须在 waiter 已加入 Registry 后才异步执行；
- Cold 路径不允许在 waiter 之前存入一个可激活 handoff；若 publish 时找到 exact waiter，沿用
  现有 `publishHandoff:` 的原子 claim 行为；
- timeout 范围与 warm reservation 相同：`0.5–10.0s`；
- cancel/expire 清空 handler 和 activation，关闭未认领 handoff；
- Registry 全部 mutable state 只在主线程访问。

## 9. Owner Observer 候选提交

Owner observer 当前位于系统 source Presenter assignment 路径。185 在现有 exact offer失败后，
才尝试 cold offer；“普通 Workspace 冷启动的首个 assignment 确实经过该观察点”仍由 185 真机
日志证明，不在静态设计中预设为成功：

```text
source Presenter assigned
→ resolve source Scene
→ exact reservation offer
→ if not matched: cold bundle candidate offer
→ if neither matched: no-exact-scene-consumer
```

Cold offer 前的只读条件：

- Registry 的 `pendingColdReservationBundleIdentifier` 非空；无 reservation 时不执行任何新增
  私有 getter，也不增加普通 App 启动开销；
- source Scene 非空；
- source Presenter 非空；
- Presenter `presentationView` 存在；
- native source size 匹配 reservation target aspect；
- ABI 校验后的 `scene.clientProcess.bundleIdentifier` 与 reservation bundle 完全相同；
- Scene identifier 具有该 bundle 的精确 `sceneID:<bundle>-` 前缀；
- Scene clientProcess 非空；
- Owner assignment 发生在 reservation 创建之后；
- reservation 尚未 candidate/bind/sourceOffered。

Owner observer 只把 Scene、经过双重验证的 bundle、native size 和延迟 activation block交给
Registry；不得接受调用方随意传入的 bundle 字符串作为身份事实。Service 完成 identity bind 前，
activation 不得执行。

`scene.clientProcess.bundleIdentifier` 的 getter 类型和值本身是 185 的设备 ABI 门。若 getter
不存在、类型不是对象 getter、返回值不是字符串或与 Registry 期望 bundle 不同，候选直接拒绝；
Scene identifier 前缀只做第二证据，禁止在 process bundle ABI 不成立时单独充当回退匹配器。

Owner 观察点故意不要求 SceneManager 的 external handles 枚举已经稳定：assignment 可能先于
manager 索引更新，若在这里做唯一性门会永久漏掉首个 Presenter。唯一 Scene/Handle/Process 的
权威判定属于 Service 的候选稳定阶段。另需明确，`nativeSourceSize` 只是 source Presenter Host
几何的准入证据，不等于 App client Surface 已达到目标方向；client readiness 仍由 184 的
orientation/bounds/layer 合同决定。

## 10. Service 责任拆分

新增独立切片：

```text
SmallWindow/Service/MFSmallWindowService+ColdBootstrapHandoff.inc
```

它只负责：

1. 创建 cold reservation；
2. 调用系统 Workspace 冷启动；
3. 接收 cold candidate；
4. 验证 exact identity；
5. 冻结 OpenTransaction identity；
6. 绑定 Registry reservation；
7. 初始化 WorkspaceFull→Floating Lease；
8. 建立 exact provider waiter；
9. 把后续交给公共 Bootstrap Handoff 和 184 Reveal。

Warm `MFSmallWindowService+BootstrapHandoff.inc` 保留 exact-scene reservation、watchdog、Home
demotion 和失败清理。185 需要抽取一个只接受已经绑定 exact identity 的公共 helper，避免复制：

```objc
- (BOOL)prepareExactBootstrapClaimForBundleIdentifier:
        (NSString *)bundleIdentifier
                                              scene:(id)scene
                                             handle:(id)handle
                                      clientProcess:(id)clientProcess
                              reservationIdentifier:(NSString *)reservationIdentifier
                                         fromSource:(MFSmallWindowRequestSource)source
                                         generation:(NSUInteger)generation
                                              error:(NSError **)error;
```

该 helper 不负责创建 reservation 或发起 Workspace activation，只负责 exact identity 之后的
Lease/provider/waiter 准备。

## 11. OpenTransaction 一次性身份冻结

Cold Route 开始时只有 bundle，Transaction expected tokens 为空。现有
`MFSmallWindowOpenTransaction` 已经提供所需的一次性绑定 API，185 直接复用，不新增第二套接口：

```objc
- (BOOL)bindExpectedSceneIdentifier:(NSString *)sceneIdentifier
                         sceneToken:(NSString *)sceneToken
                        handleToken:(NSString *)handleToken
                 clientProcessToken:(NSString *)clientProcessToken;
```

允许绑定的条件：

- Transaction 正处于 `PreparingUnderlay` 或 `WaitingWorkspaceRelease`；
- Transaction 正在执行；Service 已先验证 transaction bundle 与 candidate bundle 相同；
- 四个 identity 字符串均非空；
- 当前四个 expected identity 字符串均为空；
- 绑定只允许一次。

绑定后：

- 同值重复调用也拒绝，防止隐藏重复 Candidate；
- 任一 token 漂移由现有 identity contract fail-closed；
- 现有 diagnostic snapshot 的四个 expected identity 和 transaction state 已足够表达绑定结果；
  路由报告另记 `identityWasDeferred=1`，不扩张 Transaction 生产 API。

## 12. Cold Bootstrap Service 流程

### 12.1 Route 选择后

```text
OpenTransaction begin(bundle, empty identity)
→ activeOpenRoute=CrossAspectColdBootstrapHandoff
→ activeOpenUsesBootstrapHandoff=YES
→ activeOpenUsesColdBootstrapHandoff=YES
→ SurfaceLease=None/Idle
→ no Presenter/Coordinator/Shell
```

### 12.2 预登记和系统冷启动

```text
reserveColdHandoff(bundle, generation, targetAspect)
→ persist reservation ID in SessionContext
→ record expected Home display basis for 184
→ transaction WaitingWorkspaceRelease
→ MFOpenApplicationWithSystemWorkspace(bundle)
```

硬顺序：reservation 成功日志必须早于系统 launch invocation。

### 12.3 Candidate 回调

Service 收到候选后先做 bounded identity stabilization：

- 立即采样一次 `MFResolveUniqueApplicationSceneIdentity`；
- 只对 manager getter 暂态 nil 或 enumeration 尚未完成重试；
- 复用现有 owner resolution 的“立即一次＋最多 5 次重试、间隔 40ms”窗口，不新增长轮询；
- ABI/contract failure、目标 handle 数大于 1、candidate Scene 不等于唯一 Scene、bundle 或
  generation 漂移均立即 fail-closed；
- 首个权威且唯一的 exact identity 样本即可进入绑定，activation 在此期间始终不执行。

接受样本后的同一主线程周期：

1. 校验 Context、bundle、generation、reservation ID仍是当前值；
2. 要求解析出的唯一 Scene就是 candidate.scene；
3. 获取 sceneIdentifier、scene/handle/process tokens；
4. 调用 OpenTransaction 一次性 identity bind；
5. 仅在 Scene/Handle/Process 全部唯一且非空后调用 Registry exact bind；
6. 把 reservation ID 从 cold 字段原子转移到共享 Bootstrap 字段；
7. 将 Scene/Handle/Process写入 Context expected demotion identity；
8. 将 SurfaceLease 初始化为 `WorkspaceFull`；
9. 开始 `WorkspaceFull→MeiFlowFloating` transfer；
10. 用 exact Handoff provider arm waiter；
11. waiter 建立后 Registry 才执行 Owner activation。

任一步失败均取消 reservation，不进入 Direct。Home 恢复必须经过当前 Workspace owner 校验：
若前台仍为目标 App或Home才请求Home；若用户已切换到另一个 App，则保留用户的新 owner，不得
用清理动作把它覆盖掉。

### 12.4 Handoff 后半段

从 Handoff publish 开始，冷与热共用：

```text
TargetAcquired
→ beginHomeUnderlayDemotion
→ source owner release observation
→ SurfaceLease SourceReleased
→ 184 hidden final canvas two-sample admission
→ hidden geometry prepare
→ bootstrap-atomic-reveal-v184
→ Floating commit
```

## 13. SessionContext 新状态

新增：

```objc
@property BOOL activeOpenUsesColdBootstrapHandoff;
@property NSString *coldBootstrapReservationIdentifier;
@property NSDate *coldBootstrapStartedAt;
@property BOOL coldBootstrapCandidateReceived;
@property BOOL coldBootstrapExactIdentityBound;
@property BOOL coldBootstrapWorkspaceLaunchIssued;
@property NSUInteger coldBootstrapIdentityResolutionAttempt;
```

Cold 复用现有 `bootstrapHandoffGeneration`，不引入第二个生命周期 generation。
`coldBootstrapReservationIdentifier` 只在 bundle reservation 尚未 exact bind 时拥有取消权；
bind 成功后，reservation ID 原子转移到现有 `bootstrapHandoffReservationIdentifier` 并清空
cold 字段，后半段完全进入共享 Bootstrap 清理合同。begin/cancel/abort/commit 必须清理全部
cold 字段，且任何路径只能取消该 reservation 一次。

新增 `cancelColdBootstrapHandoffWithReason:` 只处理 bind 前状态；现有
`cancelBootstrapHandoffWithReason:` 继续处理 bind 后共享状态。上层
`cancelAnyBootstrapHandoffWithReason:` 按 reservation 所有权分派，禁止两个函数互相当保底。

## 14. SurfaceLease 时序

Route 选择时保持：

```text
owner=None
sourceOwner=None
targetOwner=None
transferPhase=Idle
```

Candidate exact bind 后才允许：

```text
owner=WorkspaceFull
BeginTransfer(target=MeiFlowFloating, underlay=Home)
→ Prepared
```

之后复用：

```text
AcquireTarget
→ TargetAcquired
ReleaseSource
→ SourceReleased
CommitTarget
→ owner=MeiFlowFloating / Idle
```

不允许 Cold Route 进入 Direct 的 `owner=None → target=Floating → SourceReleased` 快速路径。

## 15. Presenter 与视觉流程

Cold Route 在 Candidate exact bind 前不创建 `MFSmallWindowShellPresenter`、Coordinator 或
StartupPlaceholder。系统冷启动是唯一可见启动反馈。

Handoff target provider 准备后才创建 Floating Presenter。它继承 184：

- 初始 Shell alpha 0；
- 首层 client Surface保持隐藏；
- SourceReleased前不 Reveal；
- 同步 Home authority；
- 点击前 Home aspect；
- UIScreen/overlay/root canvas；
- 连续两个完整样本；
- hidden geometry prepared；
- 唯一 `bootstrap-atomic-reveal-v184`。

Initial Mini 继续复用同一 admission，只在最终 Mini anchor 上 Reveal。

## 16. 失败矩阵

| 阶段 | 失败 | 处理 |
|---|---|---|
| Route | 非Home、方向未约束、Scene absence不权威 | 不进入ColdBootstrap |
| Reserve | bundle已有reservation或参数无效 | 不启动App，terminal失败 |
| Workspace launch | 系统调用拒绝/异常 | cancel reservation，保留当前owner |
| Candidate | bundle错误、source size错误 | 不绑定，保留等待至timeout |
| Candidate | 同bundle第二Scene/权威身份不唯一 | cancel并fail-closed |
| Identity stabilize | 仅manager索引暂态 | 立即一次＋最多5×40ms重试，Shell仍不存在 |
| Transaction bind | generation/token/state不匹配 | cancel并fail-closed |
| Registry bind | candidate不同、二次绑定 | cancel并fail-closed |
| Lease | BeginTransfer失败 | cancel，按owner权威决定是否回Home |
| Provider | waiter/claim timeout | close未认领handoff，按owner权威决定是否回Home |
| Owner | activate/publish/source release失败 | 复用现有Bootstrap rollback |
| 184 Reveal | retryable canvas/mapping | 保持隐藏，12秒内轮询 |
| 184 Reveal | terminal identity/owner失败 | detach/清理，按owner权威决定是否回Home |

失败不得：

- 降级回 Direct；
- Reveal portrait client；
- 留下透明交互 window；
- 把目标恢复为未经验证的全屏状态；
- 主动杀掉系统已创建 App。

## 17. 并发与重入

- Registry mutation只在主线程；
- Workspace cold launch在现有串行 workspace queue；
- candidate handler异步回主线程，避免在 Owner setter调用栈中执行Service；
- every callback校验 Context pointer、bundle、openGeneration、bootstrapHandoffGeneration和
  reservation ID；
- Router latest-wins supersede会先取消旧 reservation；
- lock/AppSwitcher/close在 exact identity bind 前只撤销 MeiFlow reservation/transaction；已发出
  的系统 launch 不伪称可取消，也不操作不存在的 Shell；
- exact bind 后使用现有 callbackGeneration 和 Registry operationGeneration；
- cold timeout、open timeout、reservation timeout任一先终止，其他 callback通过generation失效。

## 18. 日志合同

新增最小生产标记：

```text
cold-bootstrap-reservation-armed-v185
cold-bootstrap-workspace-launch-issued-v185
cold-bootstrap-candidate-offered-v185
cold-bootstrap-candidate-rejected-v185
cold-bootstrap-identity-retry-v185
cold-bootstrap-exact-identity-bound-v185
cold-bootstrap-reservation-promoted-v185
cold-bootstrap-target-acquired-v185
cold-bootstrap-cancelled-v185
cold-bootstrap-timeout-v185
```

每条只记录：bundle、generation、opaque对象token、方向/尺寸、phase和业务布尔；不得记录App内容、
通知正文、联系人或原生对象description。
`candidate-rejected` 只针对已经存在同 bundle cold reservation、但未通过候选准入的事件记录，
不为每个普通 App assignment 制造生产日志。

必须继续看到共享后半段：

```text
assignment-source-offered-v182
published-v163
source-owner-released-v172
bootstrap-client-layer-held-hidden-v184
bootstrap-hidden-geometry-prepared-v184
bootstrap-atomic-reveal-v184
floating-stable-contract-v121 contractRevision=183
```

## 19. 文件边界

计划新增：

```text
SmallWindow/Core/MFSmallWindowColdBootstrapPolicy.h
SmallWindow/Core/MFSmallWindowColdBootstrapPolicy.c
SmallWindow/Scene/MFSceneSurfaceColdCandidate.h
SmallWindow/Scene/MFSceneSurfaceColdCandidate.m
SmallWindow/Service/MFSmallWindowService+ColdBootstrapHandoff.inc
tests/MFSmallWindowColdBootstrapPolicyTests.c
tests/MFColdBootstrapHandoff185SourceTests.sh
```

计划修改：

```text
SmallWindow/Core/MFSmallWindowOpenRoutePolicy.{h,c}
SmallWindow/Core/MFSmallWindowSessionContext.{h,m}
SmallWindow/Scene/MFSceneSurfaceHandoffRegistry.{h,m}
SmallWindow/Scene/MFSceneOwnerHandoffController.m
SmallWindow/Service/MFSmallWindowService.m
SmallWindow/Service/MFSmallWindowService+OpenPipeline.inc
SmallWindow/Service/MFSmallWindowService+BootstrapHandoff.inc
SmallWindow/Service/MFSmallWindowService+OpenFailure.inc
SmallWindow/Service/MFSmallWindowService+Close.inc
Makefile
control
tests/run.sh
tests/MFSmallWindowOpenTransactionTests.m
docs/CONSTRAINTS.md
docs/DEVELOPMENT.md
docs/PROJECT.md
docs/SMALL_WINDOW_ARCHITECTURE.md
```

Warm Bootstrap 不改名；Cold逻辑不得塞入 `MFIOS17SceneSessionProvider` 或平台 QuickReply 文件。

## 20. TDD 计划覆盖

### 20.1 Pure C Route/Cold Policy

覆盖：

- Home＋Scene absent＋cross aspect → ColdBootstrap；
- `uniqueIdentity=false` 但枚举不完整/ABI失败/多Scene → Rejected，不得视为冷启动；
- candidate 后 manager 索引暂态 → Retry；contract失败/多Scene → Reject；唯一同Scene → Accept；
- same aspect cold → Direct；
- exact background cross aspect → WarmBootstrap；
- target frontmost exact → ExactOwnerHandoff；
- cold route不能提前stage Floating target；
- invalid/unresolved owner → Rejected。

### 20.2 Registry Foundation Tests

覆盖：

- cold reservation参数与全局唯一性；
- wrong bundle不匹配；
- native source aspect错误不匹配；
- Candidate只允许一次；
- bind必须同Scene；
- Service 未解析出唯一 Handle/Process 时不得调用 Registry bind；
- manager 索引暂态才允许 bounded retry，contract失败/多Scene立即拒绝；
- generation漂移拒绝；
- 二次bind拒绝；
- bind前不能promote；
- bind后promote并只执行一次activation；
- cancel/timeout释放handler/activation/handoff；
- 无reservation的普通App assignment不被认领。

### 20.3 OpenTransaction Tests

现有测试已经覆盖空身份启动、空 token 拒绝、一次成功绑定、二次重绑拒绝和晚绑定拒绝。185 只在
缺口存在时补充以下回归，不修改生产接口：

- `PreparingUnderlay` 和 `WaitingWorkspaceRelease` 的允许状态被明确覆盖；
- 其他 state/terminal 后拒绝；
- Service 源码顺序保证 bundle/generation 校验早于现有 bind 调用；
- report snapshot 表达 `identityWasDeferred=1`，Transaction snapshot 保持原合同。

### 20.4 Source Wiring Tests

断言顺序：

```text
route selected
< reservation armed
< system workspace launch
< candidate
< transaction bind
< registry bind
< Lease begin
< provider waiter
< activation
< target acquired
< Home
< 184 atomic reveal
```

反向断言：

- Cold Route不调用Direct provider；
- Cold Route不创建StartupPlaceholder；
- Cold Route不在identity bind前创建Shell；
- 无Direct→Warm fallback；
- 无snapshot/cover/rotation/orientation setter；
- 方案B代码路径为零。

### 20.5 完整验证

- `tests/run.sh`；
- `git diff --check`；
- RootHide `arm64e FINALPACKAGE=1`；
- control/architecture/minOS/UUID/plist/entitlements/debug payload审计；
- 独立代码审查关闭所有Critical/Important后才交付真机包。

## 21. 真机验收矩阵

### 21.1 主样本：竖屏Home→王者冷横屏Lightweight

准备：王者进程、Scene、Switcher task全部不存在；日志先开启。

通过条件：

- Route 为 ColdBootstrap；
- reservation早于系统process launch；
- 新PID只有一个；
- Scene/Handle/Process唯一；
- Candidate绑定同一Scene；
- App client最终 `orientation=3 / 852×393`；
- 无Direct Shell/timeout；
- Home后唯一184 Atomic Reveal；
- 首次可见就是正确横向卡片。

### 21.2 Initial Mini

同一冷条件，以Mini intent启动。首次MeiFlow视觉必须直接出现在最终固定Mini anchor，不得先显示
Lightweight或错误方向卡片。

### 21.3 负向

- 冷启动期间手动打开另一个App；
- 同bundle出现第二Scene；
- Router latest-wins切换目标；
- App启动失败；
- reservation timeout；
- 锁屏/解锁；
- AppSwitcher进入/退出。

每个负向样本必须无错误认领、无残留透明窗口、无第二Scene、无错误Reveal。

### 21.4 无回归

- 184 exact background热启动；
- 同方向Direct冷启动；
- 前台exact owner handoff；
- Mini/Edge/Lightweight切换；
- 锁恢复；
- 微信/QQ/抖音QuickReply及头像Dock。

## 22. 成功定义

185 只有在以下全部成立时才能写为“冷启动功能通过”：

1. 第一次Panda冷点击产生唯一Process/Scene；
2. 系统第一次冷启动就产生目标方向App client Surface；
3. 不经历失败Direct Session；
4. reservation/bind/Owner/Lease身份全链唯一；
5. 复用184且MeiFlow第一次可见就是最终几何；
6. 超时/取消/竞争路径无错误认领和残留；
7. 热启动与同方向Direct无回归；
8. 用户录屏与日志共同验收。

在真机完成前，源码、测试和包只能标记为“185候选”，不得宣称冷启动已修复。
