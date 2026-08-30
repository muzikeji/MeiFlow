# Single-Account Live Avatar Dock Display

状态：对话设计已批准；等待用户复核本书面规格后编写实施计划

日期：2026-08-30（Asia/Shanghai）

当前基线：源码/证据提交 `2a4f8a605c85997ee2a37975cc175a8aff560176`，设备安装 `0.8.8-191`

## 1. 本规格取代什么

本规格取代当前开发方向中的 P1B-1 account pseudonym、account namespace、30 天 TTL 和跨账号偏好恢复前置条件。
旧规格与 191 partial capture 保留为历史证据，不删除、不改写为成功结果；其 Task 7 已因用户变更范围而终止，
Task 8 未执行。

本轮先解决一个更窄的产品问题：

> 在单账号/当前 App 进程代内，让微信、QQ、抖音的当前会话真实头像及时显示在现有 SmallWindow Avatar Dock。

账号切换、跨重启 pin/blacklist/frequent、30 天恢复、历史账号 namespace、旧 Store 清理均不属于本轮。

## 2. 当前证据结论

### 2.1 QQ 191 实机断点

已封存 QQ 冷启动日志证明：

- QQ 列表已显示，public list topology 可观察；
- App/SpringBoard CFMessagePort、profile 和 hello handshake 均成功；
- 29 条旧生产 ABI contract 全部 `contract=0`，主要因为 `offsetMatches=0`，另有一条类型候选不匹配；
- `partGetterContract=0`，四次 inventory 均 `rawCount=0 accepted=0`；
- QQ 未发布任何非空 live snapshot；
- SpringBoard 只消费 revision 0 空态，`accepted=0 items=0`；
- 191 account metadata scan 全部 `snapshotPublished=0 resultConsumedByProduction=0`，不是显示生产者。

因此首因不是账号 TTL、Store、IPC 握手或 Dock host，而是固定 offset 生产门与显示/激活耦合。

### 2.2 三平台共性

- 190/P1A capability shadow 和 191 account probes 都是 metadata-only，没有生产消费者；
- 旧微信、QQ、抖音 inventory/getter 仍大量把固定 relative offset 当作调用许可；
- QQ display 依赖 selection/indexMap/row activation topology；
- 抖音 full display 依赖 transfer ABI、route type mapping 和 activation completeness；
- 微信 display 依赖 activation context、全列表 identity 完整性和启动期有限重试；
- v1 SpringBoard Store 长期保存 raw identity、nickname、avatar、unread、activation count，并可能用旧头像覆盖当前
  placeholder；
- coordinator/view 正确拒绝 revision 0、旧代、空、半解码和 persisted-only 视觉，应保留。

## 3. 锁定产品结果

| 平台 | 当前代头像显示 | 首阶段点击 | 持久偏好 |
| --- | --- | --- | --- |
| QQ | 开启，当前真实头像，当前 native order | 禁用 | 不接入 |
| 抖音 | 开启，当前真实头像，当前 native order | 保留既有唯一 high-level route | 不接入新 handle |
| 微信 | 开启，当前真实头像，当前 native order | 禁用 | 不接入 |

共同规则：

1. 不固定 App 版本；以 runtime Class identity、direct owner、types、argument count、implementation image 和 direct
   dispatch identity 作为 capability gate，relative offset 只记录诊断。
2. 只显示 current process generation 的 App-native 真头像。
3. placeholder、旧 Store 头像、网络通用 URL 下载图、cell screenshot 不得提升为 `displayReady`。
4. 单条无效记录只排除该条；所有已通过的记录作为一份原子 accepted snapshot 发布。
5. 接受记录仍须 identity 唯一、clientRecordID 唯一、avatar 可解码、native order 稳定。
6. 当前 accepted rows 为零时发布 current-generation clear；不显示上一代或 persisted visual。
7. QQ/微信 route HOLD 不得阻断 display。
8. 不创建第二个 Dock window、UIWindow、SmallWindow host、Scene route 或 overlay。

## 4. 状态分层

每个 App-local session 明确拆成：

```text
displayReady
activationReady
```

`displayReady` 只依赖：

- current process generation；
- App-local native session key；
- generation-local `clientRecordID`；
- current native order；
- current App-native real avatar bytes；
- unread boolean；
- selected boolean。

`activationReady` 依赖各平台独立 route/manager/list/navigation ABI。它不能反向决定 `displayReady`。

QQ/微信首阶段固定 `activationReady=NO`。抖音只有既有 high-level route exact contract 成立的 item 才为 YES；
route 不成立时该 item 仍可显示，但不可点击。

## 5. Current-generation ephemeral display channel

### 5.1 App 侧

每个平台进程内持有：

```text
processGeneration UUID
nativeSessionKey -> clientRecordID UUID
clientRecordID -> current native session/display model
opaqueHandle -> current native session/display model
inventoryRevision uint64
```

`nativeSessionKey` 仅存在于 App 进程内，不进入 IPC、SpringBoard、日志或文件。映射只活到进程退出。

### 5.2 Wire request

新增独立操作 `publish-live-display-v1`，保留现有 endpoint、generation、nonce、profile 和认证 envelope。

完整请求：

```text
operation = publish-live-display-v1
processGeneration = UUID
clientNonce = UUID
serverNonce = UUID
revision = uint64 > 0
rebindComplete = CFBoolean true
items = array, 0...4096
```

每项精确字段：

```text
clientRecordID = UUID
ordinal = uint32
avatarData = NSData, 1...32768 bytes
selected = CFBoolean
hasUnread = CFBoolean
activationAvailable = CFBoolean
```

总 avatar bytes 不超过 16 MiB，wire 不超过现有 18 MiB。禁止额外 key。

空 `items` 是明确的 current-generation clear，不是可恢复旧视觉的失败。

### 5.3 SpringBoard 侧

每个平台 endpoint 在内存中持有：

```text
activeGeneration
clientRecordID -> opaqueHandle UUID
latestRevision
latestAuthoritativeSnapshot
```

同一 generation、同一 clientRecordID 重复发布保持 opaqueHandle；hello generation 变化时原子清空全部映射、pending
activation 和 live snapshot。

`publish-live-display-v1` 不读取、不写入 `MFQuickReplySpringBoardStore`，不读取旧 avatar cache，不 overlay persisted
avatar，不持久化 raw identity/nickname/avatar/handle。

返回映射只包含：

```text
clientRecordID
opaqueHandle
```

SpringBoard 发布给现有 coordinator 的 snapshot item 包含当前 opaqueHandle、avatarData、ordinal、selected、hasUnread、
activationAvailable；旧 pin/blacklist/frequent 不参与本通道。

### 5.4 Dock interaction

- `activationAvailable=NO`：显示控件但带 disabled interaction/accessibility 状态，不 enqueue activation；
- `activationAvailable=YES`：沿现有 activation request/ACK 通道；
- 所有 ephemeral item 的 pin/blacklist/frequent 手势首阶段禁用；
- coordinator 继续要求 current generation、positive revision、rebind complete、全部 incoming item 可解码；
- projection 继续最多显示现有产品槽位，不显示 Store-backed fallback。

## 6. Versionless production capability registry

192 起停止启动 191 QQ/抖音 account metadata probes；它们与本轮显示无关，并已在 QQ 启动产生约 6.8 秒后台扫描。

新增 per-platform immutable registry，消费现有 `MFABICapabilityResolver` 的严格结果：

```text
runtime class exists
direct owner Class identity matches
exact type encoding
exact argument count
direct IMP equals dispatch IMP
implementation image belongs to target App
```

expected offset 只进入日志，绝不参与 production admission。typed IMP 只能由拥有该 capability 的 provider 调用；
不能从 shadow 日志字典反向读取 admission。

## 7. 平台 provider

### 7.1 QQ（候选 192）

Display inventory 只要求：

- live `QQRecentController` 或等价 capability-owned current list receiver；
- `msgListViewPart -> sessionRawData`；
- normal C2C/group contact identity，仅 App-local；
- current native order；
- current local/native avatar provider；
- unread getter（不可用时 `hasUnread=NO`，不阻断显示）。

以下移出 display gate，只保留 activation/evidence 用途：

- `sessionIndexMap`；
- collection delegate/dataSource equality；
- selection hook；
- unique NSIndexPath；
- root reset/list selection；
- DataLine/special session。

不从 URL 通用下载头像；优先 contact local image/path、已观察 native avatar provider 或已可见 cell 的被动真图。
一条无真头像只排除该条。

QQ item 固定 `activationAvailable=NO`。

### 7.2 抖音（候选 193）

Display inventory 只使用当前 live ChatList/model：

- current `chatList`；
- stable App-local conversation key；
- native order；
- model/native avatar provider；
- unread。

新 display path 禁止：

- `chatDict`；
- 主动 `loadSessions`；
- Base/refactor global inventory；
- KVC/fixed-offset gate；
- programmatic row selection；
- offscreen cell materialization/scroll capture；
- 用 transfer contract/type mapping 决定 display。

既有 `AWEIMTransferUtility` unique high-level route 原样保留，只决定 `activationAvailable`。失败不回退列表选择。

### 7.3 微信（候选 194）

不读取版本号作为 gate。重新以 versionless registry 提供：

- session manager/current list receiver；
- session count/index；
- hidden/chat-box filter；
- `MMSessionInfo -> exact contact/local identity`，仅 App-local；
- current native avatar getter/provider；
- unread。

Display 不等待 activation context、manager proxy、navigation root、brand route 或 private Push contract。启动有限重试改为已有
list/session/unread/native-navigation事件触发的 bounded refresh；每次 refresh 形成 current full replacement。

微信 item 固定 `activationAvailable=NO`。当前 8.0.76 的 Push/OpenMsgWindow route 需要另行 metadata/passive evidence；
旧 8.0.75 offset 不得沿用。

## 8. Refresh、清理和账号边界

本轮不知道 account identity，也不保留 account state。

- list/model 更新：重建一份 accepted current inventory，revision++，原子 replace；
- App restart/new generation：SpringBoard 立即清旧视觉，等待新 snapshot；
- current list 明确变空/logout：发布空 clear；
- in-process account switch 如果产生新 list revision：自然 replace；
- 如果 App 切换账号但没有任何 list/model event，本轮不承诺立即识别，留作后续独立问题；
- avatar async completion 必须匹配 generation、inventory revision、clientRecordID 和 native binding；旧 completion 丢弃；
- 多头像 completion debounce 必须在 dirty sequence 变化时重新调度，不能永久卡在 scheduled=YES。

## 9. 隐私和日志

Wire、SpringBoard、Store、日志禁止：

```text
raw account/session identity
username/UIN/UID/openID/conversation ID
nickname/message/content/draft
URL/path
native object/Class/SEL/IMP/address
avatar bytes in logs
```

允许日志：平台、generation/revision 关系、provider/capability group、receiver/type/image/owner 布尔、input/accepted/skipped
计数、avatarReady/count、publish/accept/project/visible 计数、closed reason、duration。

## 10. 候选顺序

### 192：公共 ephemeral display channel + QQ

- 更新旧 191 boundary gate，使本规格文件和本候选精确文件可进入；
- 停止 account metadata probes；
- 完成内存 generation mapping、wire parser、Dock disabled interaction；
- QQ versionless inventory/real-avatar provider；
- QQ activation HOLD；
- 构建、安装、连续日志和用户视觉验收。

193、194 不自动开始，需 192 用户复核。

### 193：抖音 display

- live ChatList current real avatar；
- display/route 分离；
- 保留并回归 existing unique high-level activation；
- QQ 192 回归、微信仍旧路径。

### 194：微信 display

- versionless current inventory/real avatar；
- event-driven bounded refresh；
- activation HOLD；
- QQ/抖音回归。

## 11. 192 验收

Source/offline：

- ephemeral channel 不调用 Store；
- no raw identity/nickname/URL/path schema；
- hello generation change clears mapping；
- same-generation repeated clientRecordID keeps handle；
- invalid row provider skip 不清有效 rows；
- all placeholder/invalid produces explicit clear；
- QQ display path does not depend on indexMap/selection/activation；
- QQ tap/pin/blacklist/frequent produce no request/mutation；
- account probes not started；
- WeChat/SmallWindow/Launcher/orientation unchanged。

Package/device：

```text
QQ list input > 0
accepted real-avatar rows > 0
publish revision > 0
SpringBoard accepted == incoming
authoritative = 1
projected/renderable/visible > 0
QQ activation request count = 0
store read/write/overlay count = 0 for live display
no QQ/SpringBoard fatal/watchdog/jetsam attributable to candidate
```

用户验收：至少一个 QQ 当前真实会话头像可见；列表刷新后顺序/头像及时更新；点击不切会话；现有扇形、更多、
SmallWindow、横竖屏基线不回归。

## 12. 明确 NO-GO

- 为快速显示重新使用 raw identity/nickname v1 Store upsert；
- 从旧 Store 恢复当前头像；
- 把 placeholder 当真头像；
- 固定 App 版本或 fixed offset admission；
- 将 QQ/微信显示绑定到 route/list selection；
- 复制抖音 selector/type/offset 给 QQ/微信；
- 修改 SmallWindow/Scene/Launcher/orientation；
- 在一包中同时开启 192、193、194；
- 将 source/package 通过写成设备显示通过；
- 未经 192 用户复核自动开始 193。

## 13. 后续 route 方向

头像显示稳定后再做 route evidence：

- 抖音：保留当前唯一 high-level transaction；
- QQ：当前只有 inventory/topology/list-selection 证据，HOLD；
- 微信：8.0.76 仅确认 Push/OpenMsgWindow 名称存在，需重新验证 exact owner/types/image/direct dispatch 和被动 native
  settled topology；旧 8.0.75 offset 不构成授权。

可跨平台复用的只有 in-flight gate、source normalization、platform preflight 接口、settled postcondition、ACK 和
route-local cleanup；任何私有 selector、参数映射、receiver 或 stack surgery 都必须逐平台取证。
