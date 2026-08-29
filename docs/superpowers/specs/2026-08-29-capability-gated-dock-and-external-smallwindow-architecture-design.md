# Capability-Gated Avatar Dock and External-App SmallWindow Architecture

状态：用户已批准对话内架构方向、A→B 小窗规则、返回规则和三 App 容量规则；等待书面规格复核，尚未授权实施

日期：2026-08-29

当前源码：`0.8.8-189`，HEAD `47b490df49efd8df33d018ec6e74561f0c9760c3`

## 1. 文档定位

本规格是以下已批准基础的下一阶段总架构规格：

- [`2026-08-29-versionless-dock-and-launcher-isolation-design.md`](2026-08-29-versionless-dock-and-launcher-isolation-design.md)
  已完成 Launcher 视觉隔离、平台版本门移除和三平台隔离 transport 基础；
- `0.8.8-188` 已由用户确认异常旋转消失，扇形菜单、更多面板和横屏熊猫正常；
- `0.8.8-189` 已完成三平台 observer-only ABI 取证和证据复核；
- 当前微信、QQ、抖音安装包和 TrollOpen 1.3.7 已完成只读静态审计。

本规格不重复 Launcher 已完成设计。它统一规定四个后续子系统的责任边界：

1. 三平台头像 Dock 的 versionless runtime capability 与唯一 App-native 会话路由；
2. 任意 App A 打开 App B 时，将 B 承载为 SmallWindow 的系统级事务；
3. SmallWindow 相机等跨进程能力的隔离 capability layer；
4. 方案 A 生产后端与方案 B 研究后端的边界。

该范围过大，不允许生成一个“大一统实施计划”。本规格只固定总架构、产品语义、接口、状态机、
证据门和实施顺序。每个子项目必须独立经历：

```text
evidence/design addendum
→ user review
→ implementation plan
→ one-uncertainty candidate
→ offline/package/device evidence
→ independent review
```

## 2. 证据基线

### 2.1 189 实机 ABI 证据

候选包：

```text
packages/com.xcode.meiflow_0.8.8-189_iphoneos-arm64e.deb
bytes=798312
sha256=1068df956445ce14bcaf2dab44d9e28f74c6f809735e85889192eef3e92ec8f7
```

原始 capture：

```text
/private/tmp/meiflow-088189-20260829T093544Z-FXCaP5/idevicesyslog-full.txt
bytes=628415266
lines=3856519
sha256=9f8ca40c208c2bee46dcbe23f4c4f6b5dbe4de29189266b6c3ab0d9a3be77d07
mode=0444
```

经独立复核的 96 条方法契约分类：

| 类别 | 数量 | 解释 |
| --- | ---: | --- |
| offset-only drift | 83 | class/selector/owner/type/args/image 匹配，仅旧 relative offset 失败 |
| owner/type drift | 8 | 运行时 direct owner 或 type 与旧预期不同 |
| metadata match，object row missing | 4 | metadata 匹配，但聚合门提前拒绝，不能写成 object nil |
| image/offset provenance unresolved | 1 | `CContact -isBrandContact` owner/type/args 匹配，image 不匹配且 offset unknown |
| class/selector drift | 0 | 没有证据显示要求的 class/selector 消失 |
| contract matches but object nil | 0 | 没有对象 nil 的直接证据 |
| no bounded candidate | 0 | 要求的 metadata 行全部出现 |

另有 9 条 class-chain 行，合计 `96 + 9 = 105`。三平台 profile/handshake 均成功；ABI 行的
private invocation、receiver/value read、内容/身份/URL/头像日志和行为 mutation 均为 0；精确目标
fatal/watchdog 事件为 0。

因此三平台 Dock 空白的主要根因是旧固定 ABI 门 fail-closed，不是 transport、handshake、Dock View
或 class/selector 整体消失。

### 2.2 当前安装包身份

以下版本只用于本轮证据身份，不得进入生产版本门：

| 平台 | bundle | 证据版本/build | 主要二进制 |
| --- | --- | --- | --- |
| 微信 | `com.tencent.xin` | `8.0.76 / 8.0.76.36` | `WeChat`，UUID `E2266B3E-B0B1-322E-ABA9-B7B65A33B9D3` |
| QQ | `com.tencent.mqq` | `9.3.50 / 9.3.50.604` | `QQ`，UUID `6A781BC5-9E94-36AE-81CA-95C89692C2FC` |
| 抖音 | `com.ss.iphone.ugc.Aweme` | `40.2.0 / 402028` | `AwemeCore`，UUID `2CF69813-0BE9-331C-98EF-BFE1F15999AC` |

只读暂存目录：

```text
/private/tmp/meiflow-installed-package-audit-20260829T105946Z-HjIkQ7
verified staged files=28
staged bytes=2205776523
manifest sha256=db28030b84a6c34dbc8c567e58daceb7ac7dad8822372fce3b20776d4e3ef038
```

### 2.3 TrollOpen 证据边界

dpkg 证明 `com.charlieleung.trollopenjb 1.3.7` 已安装，但实现文件当前为：

```text
TrollOpenJB.disabled
TrollOpenKeyboard.disabled
TrollOpenCamera.disabled
```

正式 `.dylib` 路径缺失，`.dylib.roothidepatch` 仅链接通用 `AutoPatches.dylib`。本轮没有 live process
image，因此只能使用静态 filter/load command/selector/反汇编证据，不能声称 TrollOpen 当前已加载或
当前设备行为已通过。

确认的静态职责分层：

- SpringBoard：Scene/Presenter、Workspace open、URL/open request pair、lifecycle suppression；
- `mediaserverd`：后台相机资格；
- UIKit App：keyboard Scene 与 owning Scene 配对。

## 3. 已锁定的产品规则

### 3.1 三平台 Dock

1. App version/build 不参与生产准入。
2. exact bundle/process identity 仍是进程准入硬门。
3. Inventory、Avatar、Unread、Activation 独立准入；一项失败不得清空其他已成立能力。
4. 每个平台只允许一条生产会话路由，不保留“高层失败再列表 fallback”的双生产路线。
5. SpringBoard 不接收 App native object、identity、username、UIN、conversation ID 或内容。
6. positive ACK 只在 exact target settled 后发送；private invocation 返回不等于成功。
7. offset 仅作当前实现指纹和诊断，不作跨版本生产开关。

### 3.2 通用 App A→App B SmallWindow

1. 任意 App A 通过系统 URL/open action 打开 App B 时，B 的稳定结果必须是 SmallWindow，而不是
   持续 system fullscreen。
2. A 可以是 system full-screen，也可以是 MeiFlow Lightweight。
3. 原始 URL/open action 必须参数不变、只调用一次，并投递给 exact B target Scene。
4. 不得以裸 `openApplicationWithBundleID:` 替代原始 action。
5. same-bundle deeplink 继续投递给原 exact Scene，不创建第二个同 bundle 小窗。
6. view service、extension、系统临时 UI 不能仅凭 bundle 字符串被当成 B。

### 3.3 A/B 返回规则

- A 原为 system full-screen：B 完成、关闭或反向回调 A 后关闭 B；A 保持或恢复原 exact full-screen
  Scene。
- A 原为 Lightweight：A 打开 B 时降为 Mini；B 完成、关闭或反向回调 A 后关闭 B，并将同一个
  A Scene/process generation 原子恢复为 Lightweight。
- 用户手动把 B 最小化不等于业务完成，走普通 Lightweight/Mini 角色交换。
- callback 必须落回原 exact A Scene/handle/process generation；A 已退出、重启或身份漂移时不恢复旧
  native object。

### 3.4 三 App 滚动容量规则

产品示例：

```text
初始：C = Lightweight
A 被唤醒：C = Mini，A = Lightweight
A 再打开 B：C = SystemBackground，A = Mini，B = Lightweight
```

锁定规则：

1. Floating Registry 始终只保留最近两个可见角色：一个 Lightweight 和一个 Mini/EdgeHidden。
2. 当 `C=Mini + A=Lightweight` 且 A 打开 B 时，C 先通过 exact system background transaction
   退出 Floating Registry；不增加第三个 `RetainedHidden` 浮窗角色。
3. C 可以作为普通系统后台任务继续存在，但 MeiFlow 不再强持有它的 floating Presenter/SurfaceLease，
   不为本次 A→B 事务自动恢复 C。
4. C 后续由用户再次选择时，按新的普通 open/focus transaction 处理，不继承本次 A→B return。
5. C 成功退出后，A 原子降为 Mini，B 成为 Lightweight。
6. B 完成时只关闭 B、恢复 A；C 保持普通系统后台。
7. 在原始 A→B action 发出前，若 C 无法可靠系统后台、Registry identity 漂移或 A 不能安全降级，
   整笔请求 fail-closed，A/C 保持原角色，B 不得变成 system fullscreen。
8. 若 B transaction 在成功提交前失败，按事务 rollback 尽力恢复精确的 pre-transaction A/C 角色；
   “成功提交后不恢复 C”不取消失败回滚义务。

该规则可递归形成滚动窗口：

```text
C(background), A(Mini), B(Lightweight)
B opens D
→ A(background), B(Mini), D(Lightweight)
```

旧后台任务不形成自动返回栈；只恢复当前 external transaction 的直接父 App。

## 4. 总体责任拓扑

```mermaid
flowchart TB
    subgraph SB[SpringBoard]
        Dock[MFQuickSessionDockCoordinator]
        DockRoot[MFGlobal Dock Root Transaction]
        Ext[MFExternalApplicationRouteCoordinator]
        Router[MFSmallWindowService / Router]
        Registry[MFSmallWindowSessionRegistry]
        SchemeA[Workspace Bootstrap Handoff]
        SchemeB[MFNonPrimaryNativeContextBackend - disabled research]
    end

    subgraph APP[Target App process]
        Cap[Platform Capability Registry]
        Inv[Inventory / Avatar / Unread]
        Conv[Unique Native Conversation Router]
        Settle[Settled / Return / ACK]
    end

    subgraph MEDIA[mediaserverd]
        Cam[MediaEligibilityCapability]
    end

    Dock --> DockRoot --> Cap
    Cap --> Inv
    Cap --> Conv --> Settle --> DockRoot
    Ext --> Router --> Registry
    Router --> SchemeA
    Router -. capability token only .-> SchemeB
    Router --> Cam
```

硬边界：

- Dock 会话导航只发生在目标 App 进程内；
- A→B SmallWindow route 只由 SpringBoard 级 Coordinator 拥有；
- SmallWindow Surface backend 不理解平台会话 selector；
- mediaserverd 能力层不持有 UIKit/FrontBoard native object；
- 方案 B 不包含 camera、external route 或 Dock 的顺便实现。

## 5. 三平台 Dock 架构

### 5.1 SpringBoard Root Transaction

SpringBoard 只持有 value-only 状态：

```text
request UUID
platform
opaque handle UUID
App process generation
request generation
deadline
activation state
terminal reason
```

禁止持有或传输：

```text
username / UIN / groupCode / conversationID
nickname / message / URL / avatar bytes
UIViewController / navigation / contact / model / IMP / pointer
```

全局状态机：

```text
Idle
→ ClientPreflight
→ CapabilityReady
→ NativeInvoked
→ Settling
→ TargetVerified
→ ReturnCommitted
→ PositiveACK
```

失败路径：

```text
Rejected | Exception | Timeout | ProcessGenerationChanged | IdentityDrift
→ PlatformRollback
→ NegativeACK
→ RootCleanup
```

### 5.2 Versionless Capability Gate

每项 App-local capability 必须绑定：

```text
exact bundle/process identity
current process generation
class + selector
class/instance method shape
direct owner
type encoding
argument count
implementation image-family
receiver/object responsibility
input object/value contract
route-specific postcondition
bounded deadline and cleanup
```

relative offset 仍记录 actual/expected，但只作诊断。App 更新后：

- 插件和 transport 仍启动；
- metadata/能力按当前 runtime 重新计算；
- selector/owner/type 不成立时只禁用该能力；
- 不因未知版本整体清空 Dock；
- 不在无语义证据时仅凭相似名称调用 private API。

### 5.3 抖音唯一生产路由

保留：

```text
+[AWEIMTransferUtility
  transferToMessageVCWithConversationID:
  conversationType:
  fromVC:
  extension:
  completion:]
```

当前静态/189 契约：

```text
owner=AWEIMTransferUtility
types=v56@0:8@16Q24@32@40@?48
image=AwemeCore
actual offset=0x20df66bc
old offset=0x1f27fbcc
```

class/selector/owner/type/arguments/image 均匹配，唯一失败为旧 offset。实现阶段只允许把 offset 从硬门
降为诊断字段；现有 route model、native type mapping、single-flight、completion、outer
`AWEIMMessageBaseViewController`、matched identity child、transition-complete compaction、return origin、
rollback 和 ACK 全部保留。

### 5.4 微信候选与冻结边界

首选 observer 候选：

```text
+[CAppViewControllerManager getAppViewControllerManager]
-[CAppViewControllerManager jumpToChat:msgToLocate:]
owner=CAppViewControllerManager
types=v32@0:8@16@24
image=WeChat
current offset=0x148a28
```

bounded disassembly 支持其 generic route 结构：

```text
getContactByName:
→ optional newMessageByContact:msgWrapToAdd:
→ MMMsgLogicManager GetCurrentLogicController
→ getMsgContentViewController
→ locateToMsg:
```

但当前未闭合 native argument class、object responsibility、C2C/group/special coverage、任意页面无列表
提交、settled 和 Back 来源，因此必须先 observer-only。

拒绝：

- `MMMsgLogicManager -OpenMsgWindowByContact:...completion:` 当前 direct IMP 仅为 `ret`；
- 现有 PushLogic/list-root/chat-root-reset 只能在新高层 route 通过后被替换，不能与高层 route 并存；
- 未通过 observer 时不得把旧 Push route 的固定 offset 直接更新后调用。

### 5.5 QQ 候选与冻结边界

首选 observer 候选：

```text
-[OCIKernelRecentContactService jumpToSpecifyRecentContact:callback:]
owner=OCIKernelRecentContactService
types=v32@0:8@16@24
image=QQ
current offset=0x6256320

Ver2 offset=0x62563d4
```

输入是专用 `OCRecentContactJumpInfo`：

```text
peerUid
guildId
chatType
jumpType
insertWhenNotExist (Ver2)
```

callback 边界：

```text
-onResult:errMsg:curSpecifyInfo:
types=v36@0:8i16@20@28
```

当前仍缺 JumpInfo 构造语义、receiver、callback success、AIO settled、无列表提交、特殊 session 覆盖和
Back 来源，故必须先 observer-only。

拒绝：

- `RemoteNotificationCommonUtil/JumpManager` 属于 notification domain、接口分裂、无统一 completion，
  历史普通会话 native observation 为零命中；
- `QQNTAIOGenerateService` 只是 VC factory，不拥有导航/来源/settled；
- 旧 collection selection 在新高层 route 通过后必须删除，不能作为生产 fallback。

## 6. ExternalApplicationRouteCoordinator

### 6.1 责任

新 Coordinator 只负责系统 external-open action 与 SmallWindow transaction 会合：

```text
source App A
system original open action
target App B
SmallWindow reservation
A/B/C role plan
exact B Scene/handle/process bind
return/reverse pair
rollback/cleanup
```

它不负责：

- App-local Dock 会话导航；
- 解释 URL/query/auth token；
- SmallWindow 几何和 Presenter 私有实现；
- camera、keyboard 或 process assertion；
- 任意平台特殊登录 SDK。

### 6.2 两类状态

可记录的 value-only transaction metadata：

```text
transaction UUID
source/target bundle
source exact Scene/handle/process generation
source role and underlay kind
mounted occupancy
target desired role
target exact Scene/handle/process generation after bind
route class (generic/trusted/untrusted/openURL)
createdAt/deadline
original-issued boolean
role prepare/commit/rollback state
terminal reason
```

只存在 SpringBoard 内存、不可记录或持久化的 opaque issuance：

```text
original receiver
original selector
original arguments
one-shot invocation closure
```

禁止记录或复制原始 URL、query、token、openid、auth code、userActivity 内容。

### 6.3 Forward 状态机

```text
Observed
→ Classified(exact A/B, not same bundle, not extension/service)
→ CapacityPreflight
→ SourceRolePrepared
→ TargetReservationArmed
→ OriginalIssued(exactly once, unchanged arguments)
→ TargetIdentityBound(exact B Scene/handle/process)
→ TargetAcquired
→ ExactUnderlayRestored
→ RolesCommitted
→ AwaitingReturn
→ Completed
```

### 6.4 A 为 system full-screen

```text
A exact Application underlay captured
→ B warm/cold Scheme A reservation armed
→ original action once
→ system creates/activates exact B Scene
→ assignment-time handoff acquires B native Surface
→ restore exact A underlay
→ reveal B Lightweight
```

稳定结果为 A full-screen + B Lightweight。方案 A 可能使用受控 system bootstrap；本规格不把它改写
成“全过程 A/Home primary”。

### 6.5 A 为 Lightweight，Mounted 为空

```text
A Lightweight
→ role prepare A→Mini
→ B reservation
→ original action once
→ B acquired
→ atomic commit A Mini + B Lightweight
```

### 6.6 A 为 Lightweight，C 已为 Mini

```text
C Mini
→ verified exact system background
→ detach C floating shell/owner/lease
→ remove C from Floating Registry
→ A Lightweight→Mini
→ B reservation/original/acquire
→ B Lightweight
```

C 不进入第三 floating role，也不形成 automatic return ancestor。成功提交后的稳定状态只有：

```text
A Mini + B Lightweight
C ordinary system background
```

### 6.7 Return/reverse

当 B 完成、关闭或以系统 open action 反向回调 A：

```text
validate exact B transaction generation
validate exact original A Scene/handle/process generation
deliver reverse action through system original path exactly once
close/background B floating role
restore A Mini→Lightweight or keep A full-screen
consume transaction
```

C 不恢复。用户手动最小化 B 不消费 external transaction；仅业务 completion、用户关闭或 exact reverse
pair 消费。

### 6.8 Rollback

- `OriginalIssued` 前失败：A/C 不得发生可见持久变化；已 prepare 的角色全部回滚。
- C 已 background、但 original 未发出：若 exact C generation 仍可恢复则恢复原 Mini；否则 A 保持
  Lightweight、C 保持系统后台并报告 degraded rollback，B 不打开。
- `OriginalIssued` 后 B acquisition 失败：终止或后台 exact B target，恢复 A 和未提交角色；不得让 B
  持续 fullscreen。
- source/target identity 漂移、重复 original、route reentrancy、deadline、lock、SpringBoard reload、
  process exit 均 terminal cleanup。
- 预期 B owner transition 由 Coordinator 消费；非预期 owner loss 才交给现有 ExternalHandoff。

## 7. MediaEligibilityCapability

### 7.1 当前结论

确认静态 gap：MeiFlow 没有 mediaserverd filter、FigCapture monitor 或 background-camera eligibility
能力层。TrollOpenCamera 的静态合同为：

```text
FigCaptureClientSessionMonitorClient
FigCaptureClientApplicationStateMonitorClient
-hasBackgroundCameraAccess
```

仅 active split bundle/client identity 命中时返回允许，其他情况调用 original。该静态参考不能直接
成为修复；微信 Scanner 黑屏仍缺 original getter、TCC、AVCapture interruption/runtime error 和 preview
frame 的运行证据。

### 7.2 Evidence-only 阶段

固定同一微信进程和 Scene：

```text
full-screen Scanner
→ same exact Scene SmallWindow
→ restore full-screen
```

只记录：

- exact bundle/Scene/process generation；
- original `hasBackgroundCameraAccess` bool；
- TCC authorization；
- capture session running/interruption/runtime error；
- preview connection/bounds；
- 不采集图像、二维码或用户内容。

GO 必须满足：

```text
full-screen original=YES and frames normal
small-window original=NO and black
restore original=YES and frames recover
```

否则停止 media override，转查 process visibility 或 preview compositing。

### 7.3 未来最小能力

若 evidence GO，mediaserverd 只消费 value-only、短 TTL record：

```text
bundle ID
scene identifier
process/audit identity
open generation
role=Interactive
expiresAt
```

硬门：

- 最多一个 active camera target；
- TCC 已授权；
- exact Interactive record；
- process/Scene generation 匹配；
- record 未过期且 SpringBoard 可撤销；
- ABI/identity 任一不成立则调用 original；
- Mini/EdgeHidden/SystemBackground 默认不提升 camera eligibility；
- lock、close、role demotion、process exit 立即撤销；
- 不记录 frame、二维码、camera buffer 或用户内容。

## 8. ProcessVisibilityCapability

当前没有证据证明需要独立 RBS/process assertion。`MFSceneExecutionLease` 是 TaskBridge protection token，
不是 separate process assertion；TrollOpen 静态字符串中的 `SystemAssertionProbe` 也不能证明具体行为。

只有以下 evidence 同时成立才研究该能力：

```text
media/original action/Scene/Surface path otherwise complete
AND exact target process visibility/state loss precedes failure
AND current ABI owner/types are exact
```

能力必须按 exact Scene/process generation 引用计数，在 source release 前建立，在 close/owner loss/
timeout 后逆序释放。不得为解决未知问题加入长期全局 process assertion。

## 9. SmallWindow 方案 A/B

### 9.1 方案 A：Workspace Bootstrap Handoff

继续作为唯一生产后端，保留：

- exact Scene/handle/process；
- warm/cold reservation；
- assignment-time source handoff；
- SurfaceLease；
- underlay restore；
- Atomic Reveal；
- close/lock/reopen/rollback；
- Launcher 不参与方向 authority。

Camera、external route 和 process visibility 是后端之上的独立能力；不通过切换方案 B 顺便解决。

### 9.2 方案 B：Underlay-Preserving Native Surface

TrollOpen 静态二进制不能证明 cold cross-orientation 期间 Home 全程 primary。方案 B 只能作为默认关闭的：

```text
MFNonPrimaryNativeContextBackend
```

必须从 mutation 前到第一张 live client layer 连续证明：

```text
Home/frontmost underlay continuous
AND FBS primary underlay continuous
AND underlay input owner continuous
AND exact target Scene/handle/process
AND target-native client bounds/orientation
AND stable contextID + remote CALayerHost
AND no Main Display/Launcher orientation mutation
AND no temporary target-primary interval
```

任一时刻 target 成为 primary，该样本就是方案 A/Bootstrap，不是方案 B。

研究阶段：

```text
R0 current runtime metadata inventory
R1 observe whether system ever exposes off-primary target-native reference
R2 one bundle / one generation / no Shell one-shot creation
R3 only after continuous-primary proof, create Presenter/Host
R4 only after live layer/input/rollback proof, discuss Router integration
```

方案 B mutation 开始后失败只能 rollback，不能 mid-flight fallback A；研究包不包含 camera、external route、
Dock、UI、orientation setter、snapshot 或 pixel rotation。

## 10. 被采用和拒绝的架构路线

### 10.1 采用：方案 A + capability satellites

独立增加：

1. platform Dock capability/unique native routes；
2. `ExternalApplicationRouteCoordinator`；
3. `MediaEligibilityCapability`；
4. evidence 触发后才研究 `ProcessVisibilityCapability`；
5. 方案 B 单独 research backend。

每个能力独立开关、独立证据、独立 rollback，不共享未验证 native object。

### 10.2 拒绝：TrollOpen 风格统一 compatibility shim

拒绝把 Scene、URL、camera、keyboard、orientation、lifecycle 放入一个全局 hook engine，原因：

- hook 面和故障域过大；
- ABI/隐私/回滚无法按能力隔离；
- 容易重新引入 Launcher/system orientation mutation；
- 任何 bundle/Scene 误判会跨 SpringBoard、App、mediaserverd 传播。

### 10.3 研究：方案 B-first

不进入当前生产实施序列。即使 B 成功，它也不会自动解决 media eligibility、original action delivery 或
Dock conversation route。

## 11. 并发、资源和安全合同

### 11.1 单飞

- Root Dock 全局最多一笔 activation；
- 每个平台 App 最多一笔 native conversation route；
- SpringBoard 最多一笔 external A→B transaction；
- camera eligibility 最多一个 Interactive target；
- Scheme B research 最多一个 bundle/generation。

### 11.2 Exactly-once 与重入

- external original action 必须 exactly once；
- generic/trusted/untrusted/`_openURLCore` 多处 observation 按同一 request/action generation 合并；
- route pair 重入、same-bundle、reverse、重复 callback 必须幂等；
- private completion 与 page appearance 可以重复，但 terminal transition 只能一次。

### 11.3 生命周期

所有 native capability 绑定 current process generation。以下事件必须使旧 capability、pending request 和
native anchor 失效：

- App process exit/restart；
- Scene/handle identity 改变；
- SpringBoard reload；
- lock；
- SmallWindow close/supersede；
- route deadline；
- media role demotion/TTL；
- scheme backend rollback。

### 11.4 隐私

禁止日志或落盘：

```text
URL/query/token/openid/auth code
username/UIN/groupCode/conversationID
nickname/message/body
avatar/camera frame/QR code
native pointer/full path/secret
```

允许：

```text
bundle/process class
selector/type/argument count/direct owner/image basename/relative offset
presence/class/count/boolean
opaque UUID/generation/deadline/terminal reason
bounded role/Scene state
```

## 12. 错误和用户可见策略

- capability preflight 失败：不调用 private route，负 ACK；其他能力保持。
- external pre-arm/capacity 失败：原始 action 不发出，B 不允许 system fullscreen；保持 A/C 原状并给出
  明确失败反馈。
- original 已发出后 acquisition 失败：后台 exact B，回滚 A/C；不显示截图冒充成功。
- target settled 超时：负 ACK、rollback、cleanup；不累计 activity、不清 unread。
- camera evidence/ABI/identity 失败：保持 system original；不 blanket allow。
- Scheme B 任何 gate 失败：rollback 并终止该研究 sample；不 mid-flight fallback A。
- 不以固定 sleep 作为成功条件；使用 state/postcondition + bounded deadline。

## 13. 子项目拆分和实施顺序

本总规格批准后，只为第一个子项目调用 `superpowers:writing-plans`。后续子项目必须在前一阶段设备证据
闭合后再写自己的 design addendum/plan。

### P1：Versionless Inventory/Avatar/Unread + Douyin Route Recovery

- 以 189 actual metadata 修复三平台 capability admission；
- offset 诊断化；
- owner/image variant 按 current runtime exact contract 单独处理；
- 先恢复三平台 Dock session snapshot；
- 抖音恢复既有 high-level route；
- 微信/QQ Activation 仍保持 unavailable，禁止临时列表 fallback 扩张。

### P2：微信 W1 Observer → W2 Unique Route

- W1 只观察 `jumpToChat:msgToLocate:` native argument class、receiver、coverage、settled、Back；
- 用户/设备证据通过后另写 W2 计划；
- W2 只保留一条微信生产 route，删除 Push/root-reset 双路由。

### P3：QQ Q1 Observer → Q2 Unique Route

- Q1 观察 JumpInfo 构造、jumpType/guildId presence、callback、AIO settled、coverage；
- 通过后另写 Q2；
- Q2 只保留 service jump，删除 collection selection 生产 route。

### P4：Camera Observe → Media Eligibility

- 一包只验证 original camera eligibility 和黑屏时间线；
- GO 后另写最小 mediaserverd capability 计划；
- 与 external route、process assertion、Scheme B 分包。

### P5：External Route Trace → Coordinator

- trace 包只验证 A/B、opaque action presence、original-once、B Scene、A/B/C role timeline；
- 王者→QQ 是验收样本，不是 QQ 特例；
- 证据通过后另写 Coordinator 实施计划。

### P6：Regression Matrix

- 三平台 Dock 页面/会话/返回/通知；
- A full-screen→B；
- A Lightweight→B；
- `C Mini + A Lightweight → C background + A Mini + B Lightweight`；
- B completion/reverse；
- nested rolling two-window sequence；
- camera full/small/full；
- portrait/landscape、lock、keyboard、AppSwitcher、close/reopen；
- failure flags off must return to current Scheme A behavior。

### P7：Scheme B R0–R4

只有 P1–P6 稳定后开始。它不是当前功能修复的阻塞依赖。

## 14. 验证等级

后续报告必须分开：

1. source guard/host unit test；
2. full offline suite；
3. RootHide arm64e compile/link/sign；
4. package structure/control/plist/Mach-O audit；
5. USB install and package identity；
6. device logs；
7. user visual/functional acceptance；
8. performance profiling/thermal measurement；
9. production-like long-run validation。

任一较低等级通过，不得写成较高等级通过。

## 15. 全局 NO-GO

出现任一项立即停止：

- 恢复 App version/build production gate；
- 仅凭旧 relative offset 或 selector 名称调用 private API；
- 同一平台保留两条生产会话 route；
- 用 row selection、截图、cover 或 root reset 冒充高层直达；
- external route 需要记录或解析 URL token，或用裸 bundle launch 替代 original；
- C 无法安全后台却自动关闭或 kill C，或让 B full-screen；
- blanket background camera allow、无 generation/TTL、绕过 TCC；
- generic UIKit injection 承担非 keyboard 业务；
- Main Display/Launcher/system UI orientation setter；
- client pixel rotation/snapshot 冒充 target-native Surface；
- 一个候选同时改 Dock + camera + external route + process assertion + Scheme B；
- Scheme B 任一时刻 target 成为 primary；
- 缺少 exact current owner/types/object responsibility/postcondition；
- 无法回滚的 destructive mutation。

## 16. 文档更新边界

本规格通过后，后续文档阶段必须：

- 把 189 当前证据写入 durable evidence 文档；
- 把旧固定版本/offset 生产指导移入 PITFALLS/historical；
- 把方案 A 写成当前生产，方案 B 写成默认关闭 research；
- 把 TrollOpen 标为静态参考且当前 `.disabled`，不得写成 live control；
- 把 camera 和 external route 写成独立 capability，不写成 Scheme B 自动收益；
- 删除或改写会把微信/QQ继续引向 list-root/root-reset 的当前开发指引；
- 不把 observer、静态反汇编、device logs 和用户验收混为同一验证等级。

## 17. 本规格明确不授权

在用户复核本书面规格并批准前，不授权：

- 修改任何业务源码、配置、Makefile、control、plist 或 package；
- 生成或安装新候选；
- 调用微信/QQ新 private route；
- Hook mediaserverd 改返回值；
- 接管系统 external open action；
- 实验方案 B；
- 推送远端或创建 PR。

本轮只允许提交该架构规格文档。
