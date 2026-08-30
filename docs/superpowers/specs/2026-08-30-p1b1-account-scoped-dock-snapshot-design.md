# P1B-1 Account-Scoped Dock Snapshot Architecture

状态：全部对话内设计段落已由用户确认；本文件等待用户书面复核，尚未授权实施计划或业务代码变更

日期：2026-08-30（Asia/Shanghai）

当前源码候选：`0.8.8-190`，P1A observer-only capability shadow

## 1. 文档定位

本规格是已批准总架构
[`2026-08-29-capability-gated-dock-and-external-smallwindow-architecture-design.md`](2026-08-29-capability-gated-dock-and-external-smallwindow-architecture-design.md)
中 P1 的 P1B-1 设计附录。它只定义 QQ/抖音账户隔离会话快照、稳定伪名、Protocol v2、
SpringBoard 持久偏好和 Dock 交互边界，不重复或修改 SmallWindow、External App route、camera、keyboard、
Launcher、WeChat route 或 QQ route 的总架构。

本规格的证据输入是：

- [`190_VERSIONLESS_CAPABILITY_SHADOW_ANALYSIS.md`](../../evidence/190_VERSIONLESS_CAPABILITY_SHADOW_ANALYSIS.md)：
  190 只证明 metadata-only shadow ledger、严格 admission 和零消费者/零行为 mutation；
- [`PROJECT.md`](../../PROJECT.md)、[`ARCHITECTURE.md`](../../ARCHITECTURE.md)、
  [`DEVELOPMENT.md`](../../DEVELOPMENT.md) 与 [`CONSTRAINTS.md`](../../CONSTRAINTS.md)：
  当前源码、进程、证据等级和工作约束；
- 当前实际调用链：`MFPlatformQuickReplyRuntime`、`MFPlatformQuickReplyTransport`、
  `MFQuickReplySpringBoardStore`、`MFQuickSessionDockCoordinator/View`；
- 用户已确认的 P1B-1 产品范围、账户隔离、持久状态、候选拆分和验收规则。

190 的 shadow admission 不是 P1B-1 行为授权。191 与 192 也是正式开发候选，但仍只属于 evidence；
它们不是会话 snapshot、Store migration、Dock publication 或 activation 恢复。

本文件只授权提交这一份规格。它不授权调用 `writing-plans`，不授权修改业务代码、测试、配置、
Makefile、control、plist、package、设备状态或远端仓库。

## 2. 已锁定结果

P1B-1 的稳定产品结果为：

| 平台 | Snapshot | Avatar/Unread | Dock 点击 | App native route |
| --- | --- | --- | --- | --- |
| 抖音 | 只允许 current account/current generation 的非空完整 live `chatList` snapshot | 仅当代 App-native 真头像；未读三态 | 仅 route-ready A 允许 | 保留既有唯一 high-level global transfer |
| QQ | 只允许 current account/current generation 的 normal-session 非空完整 snapshot | 仅当代 App-native 真头像；未读三态 | **HOLD** | **HOLD**，不调用 collection selection 或其他 private route |
| 微信 | **HOLD** | **HOLD** | **HOLD** | **HOLD** |

SmallWindow 不变。现有 `MFQuickSessionDockHosting` 与 `MFSmallWindowShellPresenter` host 继续复用；
P1B-1 不创建第二个 SpringBoard Dock window、host、overlay 或 SmallWindow 分支。

核心产品规则：

1. Inventory、Avatar、Unread、Activation 是四个独立能力；activation unavailable 不得清空已成立的
   inventory，但 avatar unavailable 的单项不得显示旧图、URL 下载图或 placeholder。
2. SpringBoard 只接收账户域稳定伪名、当代 opaque handle、头像 bytes、顺序、未读状态和能力状态；
   不接收 raw account/session identity、nickname、UIN、conversation ID、URL、native object、pointer 或
   HMAC secret。
3. 只接受 current App process generation 的 atomic authoritative full snapshot；不显示 Store-backed、
   last-known、partial、empty、malformed 或上一代视觉。
4. 跨 App restart 的 pin、blacklist、frequent/activity 由稳定伪名恢复；native activation 仍只使用当代
   opaque handle。
5. QQ activation 在 Dock、SpringBoard transport、QQ App adapter 三层独立 HOLD；任一层未来误开都不能
   单独产生 private invocation。
6. 抖音只恢复已由用户验收的 high-level route；不复活旧 list/global inventory、KVC、fixed-offset、cell
   selection 或 root-reset 路线。

## 3. 明确 NO-GO

出现以下任一项，候选立即停止，不进入下一候选：

- QQ 或抖音 current-account getter、account switch/logout observer 尚无 exact runtime 证据，却使用
  installation-wide、bundle-only 或“single active account”默认 scope；
- raw account/session identity、nickname、UIN、conversation ID、URL、native object、pointer 或 key/secret
  出现在 IPC、SpringBoard Store、CFPreferences、UI、日志或报告；
- 读取、迁移或删除旧 v1 identity Store；
- SpringBoard Store 持久 avatar、current snapshot、opaque handle→native identity mapping 或 raw metadata；
- hello/rebind 期间显示上一代或持久 Store 头像；
- empty、partial、单项解码失败或 mixed-account snapshot 局部提交；
- avatar unavailable 使用旧缓存、网络 URL、通用 `NSURLSession`、cell screenshot 或 placeholder；
- unread unknown 显示绿色点或清除持久 unread activity；
- QQ Dock、transport 或 App 任一层执行 activation；
- QQ DataLine 进入 snapshot、frequent、pin、blacklist 或 activation；
- QQ `peerUin` 使用 190 未 admitted 的 unsigned 变体；
- QQ 只比较 Swift/Objective-C owner 名称而不要求 runtime Class identity；
- 抖音读取 `chatDict`、Base/refactor data controller、调用 `loadSessions`、使用 KVC、fixed offset 作为生产门、
  materialize cell 或调用 row selection；
- 微信 publication、Store、Dock 或 activation 被 P1B-1 顺带打开；
- P1B-1 修改 SmallWindow route、Scene、owner、geometry、host 或 input policy；
- 一个候选同时执行 191/192 evidence、193 protocol/store、194 Douyin 和 195 QQ 行为；
- 将 source/offline/package/device/user review 中任一较低等级写成较高等级通过。

## 4. 名词与身份分层

### 4.1 `stableSessionPseudonym`

`stableSessionPseudonym` 是 App 在精确平台、精确账户域和本地持久 key 下，根据 canonical session key
派生的完整 HMAC-SHA256。它只用于：

- 跨同一 App 安装的 App restart 恢复 pin；
- 恢复 blacklist；
- 恢复 frequent/activity counter；
- 在同一 platform/key/account namespace 内去重；
- 连接当前 full snapshot 与 SpringBoard 的 pseudonymous preference record。

它不是 native username/UIN/conversation ID，不是 display value，不是 authorization token，也不能直接
驱动 private route。

### 4.2 `opaqueHandle`

`opaqueHandle` 是 App 每个 process generation 内生成的随机 UUID。它只用于：

- 当前 live snapshot 的 UI item identity；
- SpringBoard→App 的一次 activation command；
- current generation 的 ACK、pending 和 selected 状态；
- App 内 `opaqueHandle -> native session` 临时映射。

generation 变化、account scope 变化、keyID 变化、logout、client supersede 或 App exit 后，旧
`opaqueHandle` 必须立即失效。它不进入跨重启偏好 Store。

### 4.3 `accountScopePseudonym`

`accountScopePseudonym` 是 current account canonical identifier 的独立 HMAC 域输出。它只用于选择
SpringBoard namespace，不作为 session token，也不驱动 App route。

### 4.4 三者关系

```text
raw account identity (App only)
  -> accountScopePseudonym (stable namespace)

raw canonical session key (App only)
  + accountScopePseudonym
  -> stableSessionPseudonym (persistent preference join)

current process generation
  -> random opaqueHandle (live UI/activation only)
```

SpringBoard 只看到三个 opaque value 的必要子集，永远看不到两个 raw 输入。

## 5. 密钥所有权与存储

### 5.1 采用：App-owned per-platform 32-byte key

QQ 与抖音各自在自己的 App container 中持有一把独立 256-bit random key：

```text
K_qq
K_douyin
```

微信 P1B-1 HOLD，不创建 production WeChat key。现有 WeChat diagnostic HMAC key 不是 production
SpringBoard identity，不得复用。

每个平台 key：

- 使用系统 CSPRNG 生成 32 bytes；
- 只保存在对应 App 的 Application Support 私有目录；
- 目录必须为 regular directory、权限 `0700`；
- key 必须为 regular file、权限 `0600`、exact 32 bytes；
- 使用 atomic write；
- 使用 complete-until-first-user-authentication file protection；
- excluded from backup；
- 禁止软链接、目录替换、宽权限、shared preferences、日志和 IPC；
- 进程中只缓存 immutable bytes，不输出 key fingerprint。

### 5.2 拒绝：当前 transport 直接交付 SpringBoard-owned secret

当前 CFMessagePort hello 只以 exact fields 和 generation/client/server nonce 绑定 session，没有 sender
audit token 或 code-sign peer attestation，也没有保密信道。它不能作为长期 HMAC secret 的安全分发渠道。
因此 P1B-1 不把 SpringBoard-owned raw key 放入 hello reply。

若未来先建立了具备可信 peer credential 的独立 secure IPC，可另写设计；不得在本规格实施阶段替换密钥
所有权。

### 5.3 `pseudonymKeyID`

每把 key 同时生成一个随机 UUID `pseudonymKeyID`。它是公开 epoch identifier，不是 key hash。
App hello 传输 keyID，SpringBoard 用它选择 namespace。

key file 不存在、长度/类型/权限错误、读取失败或显式隐私重置时：

1. 当前 publication fail-closed；
2. 创建新 key 和新 keyID；
3. SpringBoard 看到 keyID 改变后立即 purge 该平台全部旧 v2 pseudonymous namespaces；
4. 不做 old→new token migration；
5. pin、blacklist、frequent/activity 明确重新开始。

本规格选择隐私优先 rotation，不提供保状态双 key migration。

## 6. HMAC 与 TLV exact contract

### 6.1 基本算法

```text
accountScopePseudonym =
  HMAC-SHA256(K_platform, AccountScopeTLV)

stableSessionPseudonym =
  HMAC-SHA256(K_platform, SessionTLV)
```

输出使用完整 32 bytes，在 Protocol v2 property list 中编码为 exact 32-byte `NSData`。UI 和日志不得转为
hex/base64。不得截成 UUID；当前只接受 36-char UUID 的 validator 必须在 v2 路径独立升级，而不是放宽
v1 parser。

### 6.2 Scalar encoding

所有 TLV 使用 canonical big-endian binary encoding：

```text
magic         8 bytes ASCII
schemeVersion uint16
fieldCount    uint16
repeated field:
  tag         uint16
  length      uint32
  bytes       exact length
```

整数 field bytes 使用最小固定宽度 big-endian：`uint32` 或 `int64`，由 tag 固定；字符串必须是非空、
无控制字符、non-lossy UTF-8。禁止 separator 拼接、locale normalization、NSNumber description、JSON 和
property-list serialization 作为 HMAC 输入。

### 6.3 AccountScope TLV

```text
magic = "MFQRACCT"
schemeVersion = 2
fields:
  1 platformIdentifier UTF-8
  2 canonicalAccountIdentifier UTF-8
```

`canonicalAccountIdentifier` 必须来自 191/192 分别证明的 exact platform account getter。它只存在于构造
TLV 和 HMAC 的 App-local调用栈；不得写成员、缓存、日志或磁盘。

### 6.4 QQ Session TLV

P1B-1 只接受 normal QQ session：

```text
magic = "MFQRSESS"
schemeVersion = 2
fields:
  1 platformIdentifier = "qq"
  2 accountScopePseudonym = exact 32 bytes
  10 chatType = uint32
  11 peerUid = bounded UTF-8
  12 peerUin = signed int64 canonical bytes
```

硬门：

- `peerUid` 必须来自 190 admitted exact getter；
- `peerUin` 只使用 190 admitted signed getter/type；unsigned 变体不准入；
- runtime owner 使用 Class object identity；Swift owner name mismatch 不能单独拒绝或单独准入；
- DataLine/special session 不构造 TLV，不发布 snapshot，不进入持久偏好；
- duplicate canonical inputs 或 duplicate pseudonyms 使整批 inventory 失败。

### 6.5 Douyin Session TLV

```text
magic = "MFQRSESS"
schemeVersion = 2
fields:
  1 platformIdentifier = "douyin"
  2 accountScopePseudonym = exact 32 bytes
  20 conversationID = bounded UTF-8
  21 shortID = exact validated UTF-8
  22 conversationType = uint32
```

值只能来自 live `chatList` model 及其 exact admitted getters。禁止从 `chatDict`、Base/refactor controller、
KVC、cell text/accessibility、notification payload 或 fixed-offset raw memory 构造。

### 6.6 Collision policy

完整 SHA-256 不截断，但两端仍必须检测 collision/duplicate：

- App 在构造 full inventory 时维护 `stableSessionPseudonym` 与 `opaqueHandle` 两个 seen set；
- 两个不同 App-local canonical sessions 得到同一 pseudonym 时，整批 fail-closed；
- SpringBoard 拒绝重复 pseudonym、重复 opaque handle、跨 item 一对多/多对一；
- collision reason 只记录 count/reason，不输出 token 或 raw input；
- 禁止通过随机 salt、追加序号或部分提交绕过 collision。

## 7. Account scope 是硬前置条件

### 7.1 当前 blocker

190 的 QQ/Douyin ledger 没有确认：

- current logged-in account canonical getter；
- account service receiver/object responsibility；
- login completed observer；
- account switch committed observer；
- logout committed observer；
- cold-start account readiness；
- account scope change 后 generation/Store/UI transaction。

当前 session canonical keys 只包含 peer/conversation 值，不包含 current account。即使这些值看似全局唯一，
也不能在没有证据时用作 account scope。

因此 191/192 完成前，193–195 全部 NO-GO。不得使用：

```text
bundleIdentifier
processGeneration
installation UUID
"default"
"single-active"
empty string
first observed peer/session
```

代替 account scope。

### 7.2 Candidate 191：metadata-only discovery

191 是正式开发和设备候选，但不是 snapshot 候选。QQ 与抖音分别进行 metadata-only discovery：

- 查找最窄 current-account getter candidate；
- 查找 login/account-switch/logout committed callback candidate；
- 记录 class、selector、class/instance、direct owner name 与 Class identity、types、argument count、image policy、
  diagnostic offset；
- `metadataOnly=1`；
- `privateInvocation=0`、receiver/value read=0、HMAC=0、consumer=0、Store/snapshot/Dock/transport/activation=0；
- 一个平台一个候选面，证据与失败域分开；
- 无 bounded exact candidate 时记录 NO-GO，不搜索相似 getter 并调用。

191 设备证据必须由用户复核后，才能选定 192 的唯一 candidate。

### 7.3 Candidate 192：one-candidate HMAC transition proof

192 仍是 evidence candidate，不发布 snapshot。每个平台只允许一个 191 已复核 candidate：

1. exact getter 在 App 内读取 current account raw value；
2. raw value立即进入 `AccountScopeTLV` 和 HMAC；
3. 只保留 `accountScopePseudonym`、`pseudonymKeyID` 和 transition generation；
4. raw value离开调用栈后不缓存、不落盘、不传输、不记录；
5. observer 必须在 original/host account commit 后的下一 main-queue turn重新取 scope；
6. 记录 before/after scope equal、changed、unknown 等布尔/枚举，不输出 digest；
7. 用登录保持、App restart、真实 account switch、logout→re-login 证明 transition；
8. snapshotPublished=0、StoreMutated=0、DockInteractionMutated=0、ActivationMutated=0。

192 的 GO 必须同时证明：

- 同一账号 App restart：scope pseudonym 相同；
- 不同账号：scope pseudonym 不同；
- logout：进入 `NoAccount`；
- re-login 原账号：恢复原 scope；
- observer 不在 pre-commit 状态提前发布；
- getter/observer ABI mismatch 全部 fail-closed。

## 8. Account lifecycle state machine

App-local状态：

```text
AccountUnknown
  -> AccountResolving
  -> AccountReady(scope,keyID)
  -> SnapshotBuilding
  -> SnapshotPublished

AccountReady | SnapshotBuilding | SnapshotPublished
  -> AccountTransitionObserved
  -> AccountResolving

AccountTransitionObserved
  -> AccountReady(new scope,keyID)
  | NoAccount
  | AccountUnknown
```

### 8.1 Cold start

- key/keyID 与 exact account getter都 ready 后才允许 hello 声明 `accountState=ready`；
- account unknown 时 transport 可握手，但 publication disabled；
- SpringBoard 清空当前 live snapshot/Dock，不显示任一 namespace 的持久视觉；
- account ready 后再建立新的 process generation 与 nonces，防止 unknown→ready 共用 activation generation。

### 8.2 Account switch

observer 提交 account change 后必须按固定顺序：

1. 停止新 snapshot build；
2. supersede pending activation；
3. 取消 avatar/unread task 与 completion generation；
4. 清 `sessionsByIdentity`、`sessionsByHandle`、native anchors、selected、publish-in-flight/pending；
5. 清 current App snapshot；
6. bump process generation 和 client nonce；
7. 用新 account scope 重新 hello；
8. SpringBoard detach 旧 live namespace、清 Dock；
9. 新账户 full snapshot成功后一次性显示；
10. 旧账户 pseudonymous preferences保持 inactive，供未来 re-login 恢复。

禁止将旧账户 activity、pin、blacklist 或 unread 合并到新账户。

### 8.3 Logout

- 状态变为 `NoAccount`；
- current live snapshot、opaque handles、selected、pending、avatar/unread state立即清理；
- Dock 为空且不可激活；
- namespace 保持 inactive，按 TTL policy 管理；
- logout 不删除旧 v1 Store，也不扫描 raw identity。

### 8.4 Re-login

同 platform/keyID/accountScopePseudonym 的 namespace 若未过期，恢复 pseudonymous pin、blacklist、frequent/
activity；必须等待新的 full live snapshot 才投影 avatar/unread。Store 中没有 visual，因此 re-login 前不可能
显示旧头像。

## 9. Protocol v2

Protocol v2 使用 QQ 与抖音独立现有 port/profile，不合并 nonce、generation、Store namespace 或 pending。
v1 和 v2 parser完全分开；v2 不放宽 v1 exact-key contract。

### 9.1 Hello request exact schema

```text
protocolVersion            NSNumber integer == 2
operation                  NSString == "hello"
platform                   NSString == "qq" | "douyin"
bundleIdentifier           exact platform bundle
processName                exact main process
processGeneration          UUID NSString
clientNonce                UUID NSString
pseudonymScheme            NSString == "hmac-sha256-tlv-v2"
pseudonymKeyID             UUID NSString
accountState               NSString == "ready" | "unknown" | "none"
accountScopePseudonym       NSData: 32 bytes when ready; zero bytes otherwise
```

`accountState != ready` 时 snapshot publication 永远拒绝。

### 9.2 Hello response exact schema

```text
protocolVersion            NSNumber integer == 2
status                     bounded enum
platform                   exact platform
processGeneration          exact request generation
clientNonce                exact request nonce
serverNonce                UUID NSString
acceptedPseudonymScheme    "hmac-sha256-tlv-v2"
acceptedPseudonymKeyID     exact request keyID
acceptedAccountState       exact request accountState
acceptedAccountScope       exact request 32-byte scope when ready
```

response 不包含 secret、Store contents、old namespace 或 identity mapping。

### 9.3 Snapshot request exact schema

```text
protocolVersion            2
operation                  "snapshot"
platform                   exact platform
processGeneration          current UUID
clientNonce                current UUID
serverNonce                current UUID
pseudonymScheme            "hmac-sha256-tlv-v2"
pseudonymKeyID             current UUID
accountScopePseudonym       current 32-byte NSData
revision                   uint64 > previous
inventoryState             "authoritative-full"
inventoryCount             uint64 == items.count && > 0
activationChannelState     "available" | "held" | "unavailable"
activationChannelReason    closed enum
items                      exact array
```

### 9.4 Snapshot item exact schema

```text
stableSessionPseudonym     NSData exact 32 bytes
opaqueHandle               UUID NSString
nativeOrder                uint64
avatarState                "available" | "unavailable"
avatarData                 NSData; 1..limit when available, zero bytes otherwise
unreadState                "unknown" | "read" | "unread"
activationState            "available" | "held" | "unavailable"
activationReason           closed enum
selected                   CFBoolean
```

`activationCount` 不由 App snapshot 输入。SpringBoard v2 pseudonymous preference Store 的 activity
只能由下一节的幂等 `activity-update` 增长；这防止 App restart 或 untrusted snapshot降低/伪造常用计数，
同时允许 activation HOLD 的 QQ 从用户在 QQ 内真实打开会话的 native observation 建立 frequent。

### 9.5 Activity update exact schema

Activity 是独立于 snapshot 和 activation 的 authenticated value event：

```text
protocolVersion            2
operation                  "activity-update"
platform                   exact platform
processGeneration          current UUID
clientNonce                current UUID
serverNonce                current UUID
pseudonymScheme            "hmac-sha256-tlv-v2"
pseudonymKeyID             current UUID
accountScopePseudonym       current 32-byte NSData
eventID                    UUID NSString
stableSessionPseudonym     current 32-byte NSData
source                     "manual-native-open" | "dock-activation-ack"
```

准入规则：

- pseudonym 必须存在于 current authoritative full snapshot；
- `manual-native-open` 只有平台 exact native page observation settled 后产生；列表曝光、cell出现、unread变化
  或 snapshot发布都不是activity；
- QQ 只允许 `manual-native-open`，因为QQ Dock activation HOLD；
- 抖音允许 `manual-native-open`；若 observation 对应当前 pending Dock request，则不发送 manual event，由
  successful positive ACK 唯一产生 `dock-activation-ack`，防止一次打开计数两次；
- 每个 eventID 在 current SpringBoard process 维护 bounded terminal cache；重复请求返回原结果，不重复递增；
- SpringBoard重启后旧 generation/nonces失效，旧 App retry不能进入新session；
- event只把对应 namespace activity加一，uint64 overflow时fail-closed；
- event不改变snapshot、selected、unread、pin或blacklist；
- negative ACK、timeout、route failure、仅页面候选出现均不产生activity。

成功 snapshot/activity response 共用 authenticated response envelope：

```text
protocolVersion            2
status                     "ok"
platform                   exact platform
processGeneration          current UUID
clientNonce                current UUID
serverNonce                current UUID
acceptedRevision           snapshot only, exact request revision
acceptedEventID            activity only, exact request eventID
```

每个 operation 只能带自己的最后一个字段，禁止同时出现。

### 9.6 Activation command、ACK 与状态

只有抖音 effective gate 通过后，SpringBoard 才能创建 command。command exact value schema：

```text
requestID                  UUID NSString
platform                   "douyin"
processGeneration          current UUID
pseudonymKeyID             current UUID
accountScopePseudonym       current 32-byte NSData
opaqueHandle               current UUID
expiresAt                  NSDate within bounded TTL
```

不传 `stableSessionPseudonym`；App 只能用 current opaque handle 查 current native session。QQ policy 在创建
requestID 前拒绝，因此 QQ 永远没有 command schema instance。

App ACK exact schema：

```text
protocolVersion            2
operation                  "activation-ack"
platform                   "douyin"
processGeneration          current UUID
clientNonce                current UUID
serverNonce                current UUID
requestID                  exact pending UUID
success                    CFBoolean
reason                     closed enum
```

状态机：

```text
Idle
  -> Enqueued
  -> Fetched
  -> NativeInvoked
  -> Settling
  -> PositiveACK
  -> ActivityCommitted
  -> Cleanup

Enqueued | Fetched | NativeInvoked | Settling
  -> NegativeACK | TimedOut | Superseded | GenerationChanged
  -> Rollback
  -> Cleanup
```

`PositiveACK` 不等于 activity 已持久；只有 9.5 `dock-activation-ack` event 成功后进入
`ActivityCommitted`。activity persistence失败不反转已settled native route，但必须以独立结果报告。

### 9.7 Closed reason enums

顶层/单项只接受：

```text
none
platform-hold
account-unknown
account-transition
client-rebinding
inventory-incomplete
route-capability-unavailable
route-model-unavailable
native-anchor-unavailable
surface-not-ready
request-in-flight
snapshot-invalid
transport-unavailable
```

未知 reason 整批拒绝。reason code 不直接显示；UI 使用 SpringBoard 本地固定文案。

### 9.8 Atomic acceptance

SpringBoard 在任何 mutation 前完整验证：

- exact v2 shape/type；
- platform/bundle/port；
- generation/clientNonce/serverNonce；
- scheme/keyID/accountScope 与 hello 一致；
- revision monotonic；
- `inventoryState=authoritative-full`；
- count非空且 exact；
- pseudonym/opaque handle全局去重；
- nativeOrder唯一并构成 deterministic order；
- selected最多一个；
- avatar单项/aggregate bounds；
- avatarState/data一致；
- unread/activation states/reasons closed；
- platform rollout policy。

任一失败时：

```text
no partial Store write
no partial snapshot swap
no Dock mutation
no pin retirement
no activity mutation
no activation command
```

旧 live snapshot 也不继续显示；当前 generation 的 presentation在 build/replace 事务期间保持空白，成功后一次
swap/post/reconcile。

## 10. Capability 与有效 gate

### 10.1 Inventory gate

```text
inventoryEffective =
  rolloutPlatformEnabled
  && exactProcessIdentity
  && accountState == ready
  && accountScope == authenticatedHelloScope
  && pseudonymKeyID == authenticatedHelloKeyID
  && currentProcessGeneration
  && fullNonemptyEnumeration
  && everyRequiredGetterAdmitted
  && everyCanonicalSessionKeyValid
  && everyItemSchemaValid
```

### 10.2 Avatar gate

```text
avatarVisible =
  inventoryEffective
  && item.avatarState == available
  && AppNativeAvatarProviderAdmitted
  && avatarBytesDecodeWithinBounds
```

不满足时该 item 不进入 visual projection；不得使用 Store old avatar、URL fetch、placeholder、white image、
cell screenshot 或其他平台 provider。

### 10.3 Unread gate

```text
showUnreadDot =
  avatarVisible
  && item.unreadState == unread
```

`unknown` 与 `read` 都不显示绿圈，但语义不同。unknown 不得写成 read，不得清 activity 或持久值。

### 10.4 Activation effective gate

```text
activationEffective =
  SpringBoardPlatformPolicyAllows
  && snapshot.activationChannelState == available
  && item.activationState == available
  && current account/key/generation/nonce exact
  && opaqueHandle belongs to current live snapshot
  && item is not already selected
  && no request in flight
```

QQ 的 `SpringBoardPlatformPolicyAllows` 固定 false。Douyin 只有 route-ready A item 为 true。

### 10.5 Triple HOLD for QQ

QQ 三层必须分别硬编码/配置为不可激活：

1. Dock：tap不创建 local pending，不调用 selection handler；pin/blacklist/scroll仍可用；
2. SpringBoard transport：即使恶意/错误 snapshot写 `activationState=available`，enqueue仍返回 nil，
   不创建 requestID、不发 Darwin wakeup；
3. QQ App：即使命令意外到达，也返回 negative ACK `platform-hold`，private invocation count=0。

三层 source tests 和 device logs 必须各自证明 HOLD；不能只靠 UI disabled。

## 11. 平台 inventory 与 route 边界

### 11.1 QQ snapshot

QQ 只从 live recent-list owner 的 production getter 链构造 normal-session inventory。P1B-1要求：

- exact `QQRecentController`/list-part/current-contact责任对象；
- 当前 runtime Class identity、direct owner identity、types、args、image policy；
- signed `peerUin` getter；
- `peerUid + signed peerUin + chatType` 一一对应；
- complete list count、unique nativeOrder、unique pseudonym；
- DataLine/special/unsupported class跳过即使 full inventory不再完整，整批不发布；
- avatar只接受 admitted App-native provider返回的真图；
- unread只接受 admitted getter，未知为 unknown；
- snapshot可显示，但所有 item `activationState=held/platform-hold`。

禁止：

- collection selection；
- row re-resolution 作为 activation；
- root reset；
- `jumpToSpecifyRecentContact` 或任何新 QQ route；
- unsigned `peerUin`；
- 以 owner name替代 Class identity；
- DataLine进入任何 projection。

### 11.2 Douyin snapshot

抖音只使用当前 live list controller 的最小 `chatList` surface：

```text
live list controller
  -> admitted chatList getter
  -> bounded nonempty NSArray
  -> each exact chat model
  -> exact conversation/session fields
  -> account-scoped pseudonym
  -> App-native avatar/unread
  -> atomic full snapshot
```

明确禁止读取或调用：

```text
chatDict
global manager bootstrap
Base data controller
refactor data controller
loadSessions
hasMore/loadRemaining/page loop
KVC
fixed relative offset as production admission
cell materialization/screenshot
programmatic row selection
```

只允许 live `chatList` 当前已完整加载且每项都通过时发布。列表尚未完整、count变化、任一 model/identity/
avatar schema失败时整批不发布。

### 11.3 Douyin route-ready A

激活继续使用既有、用户已验收的唯一 high-level route：

```text
+[AWEIMTransferUtility
  transferToMessageVCWithConversationID:
  conversationType:
  fromVC:
  extension:
  completion:]
```

保留现有：

- App-local conversationID/type，仅在 activation调用栈使用；
- visible source规范化到 navigation top；
- exact route model/type mapping；
- single-flight；
- outer `AWEIMMessageBaseViewController` + matched identity child settled；
- transition-complete compaction；
- return origin transaction；
- negative ACK/rollback/cleanup。

route capability、model或settled任一不成立，只把该 item标为 activation unavailable；已成立的 avatar/unread仍
可显示。禁止回退 ChatList selection、materialize row 或 root reset。

### 11.4 WeChat HOLD

P1B-1 不启动或迁移 WeChat Protocol v2、HMAC、Store、snapshot、Dock或activation。190 中 unresolved
`isBrandContact` provenance 和独立 activation authority 均保持 STOP。QQ/抖音的 account/pseudonym实现不得
复制到 WeChat 源码或解除其现有门。

## 12. SpringBoard v2 persistent Store

### 12.1 Store 责任

v2 Store 只保存 pseudonymous user preferences/activity：

```text
schemaVersion
platformIdentifier
pseudonymScheme
pseudonymKeyID
accountScopePseudonym
namespaceCreatedAt
lastVerifiedAt
pinnedStableSessionPseudonym?         // at most one
blacklistedStableSessionPseudonyms    // bounded set
activityByStableSessionPseudonym      // bounded uint64 map
```

`frequent` 是 `activityByStableSessionPseudonym` 的 projection结果，不保存第二份列表。

禁止持久：

```text
avatar/avatarVerified
current snapshot/items/nativeOrder/selected/unread
opaqueHandle/process generation/nonces
raw account/session identity/nickname/UIN/conversation ID/URL
native object/pointer/class/selector
HMAC secret
```

### 12.2 v1 isolation

v2 使用新的 platform-isolated文件名/schema。实现和测试必须证明：

- 不读取 v1 `sessions-v2.plist`、`sessions-qq-v1.plist`、`sessions-douyin-v1.plist`；
- 不迁移 v1 raw identity、opaque handle、avatar、unread或activity；
- 不删除或改写 v1 文件；
- v1 文件完全 dormant；
- rollback到190仍可看到自己的旧文件，但新 v2 路径绝不消费它。

用户后续若要清理旧 v1文件，必须通过独立、显式、可恢复性已说明的 manual privacy cleanup任务；P1B-1
不自动删除。

### 12.3 Namespace retention

namespace key：

```text
platformIdentifier + pseudonymKeyID + accountScopePseudonym
```

策略：

- 当前 active namespace永不过30天 TTL；
- inactive namespace在 `lastVerifiedAt + 30 days` 后过期；
- re-login同 account/keyID且未过期时恢复；
- 无按数量 LRU，不因登录第三/第四账号自动淘汰旧 namespace；
- 每次 exact authoritative full snapshot验收后更新 active namespace的 `lastVerifiedAt`；
- account unknown/logout不更新；
- pin/blacklist操作不伪造 account verification时间。

### 12.4 Wall-clock anomaly

因为只有 wall clock 可持久，出现以下任一异常时该 inactive namespace直接过期，不延长：

- `lastVerifiedAt` 在当前时间之后；
- 时间差无法安全表示或溢出；
- timestamp类型/范围错误；
- 系统时间回拨使过期判定不确定；
- schema缺失 required时间字段。

active namespace只在当前 exact account live验证期间豁免；App退出、account unknown或SpringBoard重启后，必须
重新验证才能获得 active exemption。

### 12.5 Size cap 与 fail-closed

Store 对 namespace数、单 namespace pseudonym数、encoded bytes、activity值和文件总大小分别设硬上限。
本规格不使用 count-based LRU。达到任一上限时：

- 不自动删除未过期 namespace；
- 当前 mutation fail-closed；
- current live snapshot仍可显示，但新的 pin/blacklist/activity persistence明确失败；
- 不把 persistence失败写成 activation或snapshot成功；
- 日志只记录 platform、namespaceCount、recordCount、encodedBytes、reason；
- 用户可通过 manual clear释放空间。

### 12.6 Manual clear

设置中的 clear 必须按用户选择精确作用于：

- 当前 platform/current account namespace；或
- 当前 platform全部 v2 namespaces。

clear 不读取/删除 v1文件，不影响另一个平台，不记录 pseudonym。clear 后 UI current live snapshot可继续显示，
但 pin/blacklist/activity从零开始。

## 13. Dock projection 与 UI

### 13.1 Projection

输入是当前 authoritative full live snapshot。顺序：

1. 过滤 avatar unavailable；
2. 过滤 current namespace blacklist；
3. pseudonym 与 opaque handle全局去重；
4. current namespace pin若仍存在且可见，放在首位；
5. frequent设置开启时，按持久 activity降序选择最多两个正计数条目；
6. equal activity按 current nativeOrder；
7. 追加剩余 current nativeOrder。

unread、selected、activation unavailable不参与排序。pin/blacklist/frequent恢复使用
`stableSessionPseudonym`；View reconciliation与activation使用 `opaqueHandle`。

### 13.2 Visual state

- `avatarState=available` 且可解码才创建 control；
- avatar unavailable直接隐藏该会话，不保留旧 control/image；
- unread=`unread` 显示现有2pt绿圈；
- unread=`unknown|read` 均不显示绿圈；
- pin继续使用彩虹圈并覆盖 selected/unread视觉；
- selected继续使用蓝圈；
- activation held/unavailable不隐藏 avatar或unread。

### 13.3 Interaction

- scroll只要有两个以上可见条目即可使用；
- pin/blacklist在 inventory authoritative、无 local mutation/pending时可用，即使 activation HOLD；
- activation held/unavailable的tap不创建pending、不发handler；
- 控件 accessibility加 `NotEnabled`，hint来自本地 closed reason映射；
- opaque handle、pseudonym、reason原码不进入 label/value；
- activation pending期间继续冻结会改变目标列表或request identity的操作；
- negative ACK/timeout/superseded恢复remote selected，不改activity、不清unread。

### 13.4 No last-known visual

以下事件必须立即清空当前 Dock controls/images：

- process generation改变；
- account transition/logout/unknown；
- keyID改变；
- hello replacement；
- snapshot build开始后的旧 generation失效；
- full snapshot rejected；
- avatar decode出现任一不一致；
- SpringBoard reload后尚未收到current full snapshot。

Store只保存pseudonymous preference/activity，无法也不得重建视觉。

## 14. Error、rollback 与 cleanup

### 14.1 Snapshot failure

任何 snapshot validation/Store lookup/projection failure：

```text
reject whole revision
clear current live visuals
retain pseudonymous preference Store unchanged
disable activation
clear local pending for invalid generation
emit bounded reason
```

不得部分显示“通过的几项”。

### 14.2 Activation failure

- preflight失败：不调用private route，negative ACK；
- native invocation exception/return failure：platform rollback，negative ACK；
- settled timeout/identity drift：negative ACK、return transaction cleanup；
- failed activation不递增activity、不清unread、不改变pin/blacklist；
- manual native open或positive ACK只有通过9.5幂等activity事务后才递增当前 namespace activity；
- QQ没有Dock ACK activity来源，只能由QQ内真实manual native open observation递增；
- activity Store write失败不反转已完成native route，但单独报告 `persistence-failed`，UI selected以live snapshot
  为准。

### 14.3 Process/account cleanup

固定清理项：

```text
pending request/completion/deadline
current opaque handle maps
native anchors/list/model/navigation references
avatar/unread tasks and generations
selected/current snapshot
client/server nonces and process generation
account transition temporary values
```

HMAC key保留在App私有持久文件；raw canonical values不保留。SpringBoard inactive pseudonymous namespace按30天
TTL管理。

### 14.4 Rollback

- 191/192 rollback只移除evidence代码，不存在Store/snapshot状态；
- 193 rollback关闭v2 rollout并保留未被190读取的v2 preference文件；
- 194 rollback关闭Douyin v2 snapshot/activation，回到无P1B行为；
- 195 rollback关闭QQ v2 snapshot，QQ activation始终HOLD；
- 任一rollback不得启用v1 raw identity migration；
- old v1文件不读、不迁移、不删除，因此代码回滚不会被v2自动改写；
- device/package rollback必须复核实际dylib UUID、SpringBoard PID和目标App新进程，不能只看dpkg版本。

## 15. Privacy 与 logging

允许日志：

```text
platform/bundle/process class
candidate surface/gate name
owner identity match boolean
types/args/image basename/diagnostic offset
accountState and scopeChanged boolean
keyIDChanged boolean (不记录keyID值)
generation/revision/count/bytes
avatar/unread/activation state counts
terminal reason
```

禁止日志、报告、UI、Store、IPC：

```text
raw account identifier
peerUid/peerUin/UIN/group/session/conversation ID
nickname/message/body/draft
URL/path/avatar bytes
stableSessionPseudonym/accountScopePseudonym/opaqueHandle values
HMAC key/key fingerprint/TLV bytes
native object/pointer/full path
```

设备 evidence只保留计数、布尔、状态和reason。focused evidence不得复制raw identity或secret；原始日志权限、
hash、capture lifecycle和清理遵循`CONSTRAINTS.md`。

## 16. Candidate sequence 与独立闸门

### 16.1 Candidate 191：metadata-only account discovery

交付：QQ/抖音 account getter + switch/logout candidate metadata ledger。

明确不是：HMAC proof、snapshot、Store、Dock、activation。

Gate：source/offline → package → device metadata ledger → user review。未 review 不写192行为。

### 16.2 Candidate 192：one-candidate HMAC transition proof

交付：每平台一个已review candidate的App-local account HMAC与restart/switch/logout/re-login transition evidence。

明确不是：session snapshot、Store preference、Dock、activation。

Gate：source/privacy tests → package → device transition ledger → user review。任一平台未闭合，其193平台分支STOP。

### 16.3 Candidate 193：Protocol v2 / Store rollout disabled

交付：v2 exact parser/model、App-owned key/TLV/HMAC、namespace Store、Dock state model与triple-HOLD source path，
但生产snapshot publication rollout保持disabled。

193不显示QQ/抖音头像，不执行Douyin route，不改变SmallWindow。它只验证协议、持久偏好和失败隔离。

Gate：TDD/source guards → full offline suite → Final arm64e build → package audit → device handshake/disabled proof → user review。

### 16.4 Candidate 194：Douyin

交付：只开启抖音live `chatList` atomic snapshot、App-native avatar/unread和route-ready A high-level activation。

QQ snapshot仍disabled、QQ activation triple HOLD；WeChat HOLD；SmallWindow unchanged。

Gate：focused/offline → package → device full snapshot/negative matrix → user视觉与功能复核。194完成不自动准入195。

### 16.5 Candidate 195：QQ

交付：只开启QQ normal-session atomic snapshot、App-native avatar/unread、stable pin/blacklist/frequent；Dock点击、
transport enqueue、App private route继续triple HOLD。DataLine HOLD。

Gate：focused/offline → package → device snapshot/HOLD matrix → user视觉复核。不得用194的Douyin证据替代QQ。

## 17. Tests

### 17.1 Pure crypto/TLV

- 32-byte key exact contract；
- account/session TLV golden vectors；
- tag/order/length/endian/UTF-8/control-character rejection；
- platform/account/session domain separation；
- QQ signed peerUin canonical bytes；
- Douyin canonical fields；
- same key/account/session determinism；
- platform/account/key变化输出不同；
- full 32-byte output；
- duplicate/collision whole-batch rejection；
- secret/token never appears in formatted diagnostics。

### 17.2 Account lifecycle

- unknown→ready新generation；
- same account restart恢复namespace；
- account A→B不继承pin/blacklist/activity；
- logout清live UI；
- B→A未过期恢复；
- getter/observer mismatch fail-closed；
- late old-account callback被generation拒绝；
- switch时pending/avatar/unread task全部取消。

### 17.3 Protocol v2

- exact hello/snapshot schemas；
- v1/v2 parser隔离；
- extra/missing/wrong-type key rejection；
- CFBoolean与普通NSNumber不混用；
- wrong platform/port/generation/nonces/scheme/keyID/scope/revision rejection；
- empty/partial/duplicate/multiple-selected/avatar aggregate rejection；
- atomic no-partial mutation；
- activity-update exact schema、current-snapshot membership与uint64 overflow rejection；
- duplicate eventID幂等、SpringBoard重启后old-generation retry rejection；
- QQ只允许manual-native-open，抖音pending Dock open只由ACK计数一次；
- no identity/nickname/UIN/URL/object/secret tokens in compiled v2 transport。

### 17.4 Store

- only pseudonymous pin/blacklist/activity/lastVerifiedAt round trip；
- no avatar/current snapshot/raw identity fields；
- v1 files不读、不迁移、不删除；
- active TTL exempt；
- inactive 30-day expiry；
- re-login restore；
- wall-clock future/rollback/anomaly expire；
- no count LRU；
- size cap fail-closed不自动淘汰；
- keyID change immediate platform purge；
- manual current-namespace/platform-all clear；
- atomic write与corrupt file fail-closed。

### 17.5 Projection/UI

- avatar unavailable隐藏且移除旧control；
- no placeholder/URL/Store visual；
- unread unknown无绿圈；
- pin→frequent→native order及全局去重；
- unread/selected/activation不排序；
- activation held仍可pin/blacklist/scroll；
- held tap无pending/handler；
- accessibility disabled reason；
- generation/account/key/reload立即清visual；
- negative ACK不改activity/unread。
- QQ manual native open可更新frequent，但QQ Dock tap仍不产生activity或activation；

### 17.6 Platform source guards

QQ：

- normal only、DataLine HOLD；
- signed peerUin only；
- owner Class identity；
- snapshot visible path不含activation private call；
- Dock/transport/App triple HOLD；
- no collection selection/root reset。

Douyin：

- live `chatList` minimal path；
- no chatDict/Base/refactor/loadSessions/KVC/fixed-offset production gate/cell selection；
- route-ready A only；
- one high-level route；
- route unavailable不清avatar/unread。

WeChat/SmallWindow：

- WeChat P1B publication/activation remain disabled；
- P1B files不改WeChat private route；
- SmallWindow source/config/behavior unchanged；
- Dock继续复用existing host protocol。

## 18. Candidate acceptance

### 18.1 191 acceptance

- QQ/抖音各有唯一bounded account getter candidate和switch/logout observer candidate，或明确NO-GO；
- metadata-only安全字段完整；
- private invocation/value/HMAC/snapshot/Store/Dock/activation均为0；
- device ledger连续、包身份与PID边界明确；
- 用户review候选后才允许192。

### 18.2 192 acceptance

- 同账号restart scope稳定；
- 不同账号scope不同；
- logout/re-login transition与original commit顺序明确；
- raw account value零日志/零IPC/零持久；
- snapshotPublished/StoreMutated/DockMutated/ActivationMutated均为0；
- 用户review后才允许193。

### 18.3 193 acceptance

- v2 handshake与negative schemas设备可见；
- production rollout disabled，QQ/抖音Dock无P1B snapshot；
- v2 Store只含pseudonymous preferences，v1 files untouched；
- keyID/account/TTL/size/manual-clear negative matrix通过；
- package/UUID/PID和target App新进程均核对；
- 用户独立review后才允许194。

### 18.4 194 acceptance

- Douyin current account/full live `chatList` count一致，一次atomic accepted；
- 每个visible avatar为App-native真图，unavailable隐藏，无旧图/placeholder/URL；
- unread unknown无点，unread有2pt绿圈；
- pin/blacklist/frequent跨App restart恢复；
- route-ready A high-level activation成功且settled/return/ACK闭合；
- route unavailable条目不调用private route且不清其已成立视觉；
- logs/source证明没有chatDict/Base/refactor/loadSessions/KVC/cell selection；
- QQ/WeChat未恢复；SmallWindow回归不变；
- 用户视觉与功能验收后才允许195。

### 18.5 195 acceptance

- QQ current account normal-session full count一致，一次atomic accepted；
- DataLine不在snapshot/Store/projection；
- signed peerUin与Class identity gates在device logs成立；
- App-native avatar/unread规则与194相同；
- pin/blacklist/frequent跨App restart和同账号re-login恢复；
- account switch不串namespace；
- Dock tap无pending、transport无requestID/Darwin command、App private invocation=0；
- QQ triple HOLD在source/package/device三层全部证明；
- Douyin 194 regression和WeChat/SmallWindow HOLD/unchanged矩阵通过；
- 用户视觉复核QQ snapshot，但不执行QQ会话切换验收。

## 19. Evidence levels 与 review gates

每个候选分别报告：

1. source/static contract；
2. focused unit/source tests；
3. full offline suite；
4. Final RootHide arm64e compile/link/sign；
5. package control/plist/Mach-O/forbidden-token audit；
6. USB upload/install/UUID/PID/process identity；
7. continuous device logs；
8. user visual/functional review。

较低等级不得替代较高等级。尤其：

- 191/192 是真实开发和device evidence，但不是snapshot；
- 193 handshake/Store通过不是Dock恢复；
- 194 Douyin通过不是QQ通过；
- 195 QQ snapshot通过不是QQ activation通过；
- 用户视觉确认不自动证明未捕获的ABI/log marker；
- offline/package通过不证明private getter、avatar、unread、route或账户切换device行为。

## 20. 本规格明确不授权

在用户复核并明确批准本书面规格后的下一独立会话之前，不授权：

- 调用`writing-plans`；
- 修改任何业务源码、测试、配置、Makefile、control、plist或package；
- 创建191–195候选；
- 读取QQ/抖音raw account identity；
- 创建production HMAC key或v2 Store；
- 发布QQ/抖音snapshot；
- 执行Douyin/QQ/WeChat activation变化；
- 安装、重载、采集设备或上传文件；
- 更新PROJECT/DEVELOPMENT/CONSTRAINTS/PITFALLS当前状态；
- push、创建PR或发布release。

本轮唯一允许的持久变化是提交本规格文件。
