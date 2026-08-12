# MeiFlow 0.8.8 Bug 审计状态

更新日期：2026-08-12
基线：`0.8.8 / build 808 / schema 68`；本轮包含 Registry、Adapter 和文档收敛修复
审计类型：当前发行版的定向复核；不继承历史文档中的旧结论

本文只记录当前代码的缺陷、修复状态和未闭合边界。旧版本现象、错误方向、实验日志和真机证据保留在同级 `MeiFlow_真机踩坑与技术优化.md`。

## 1. 范围与验证方式

已检查：`Tweak.xm`、`QuickReply/` 全部生产源码、Quick Session Dock 接线、transport profile、registry/projection/ACK 测试和 source guards。重点覆盖进程边界、容量/状态一致性、native activation、头像大小和重启行为。

已执行的针对性验证：

- `sh tests/MFQuickReplyConversationRegistrySourceTests.sh`：通过；
- `sh tests/MFQuickReplyIntegrationSourceTests.sh`：通过；
- `MFInProcessConversationRegistryTests`：通过；
- 完整 `./tests/run.sh`：通过（含 Registry、Adapter、Transport、Dock、SmallWindow 全部离线测试）；
- `./build.sh`：通过；随后以 `ar` + `tar` 核验包成员、元数据和排除项；最终包 SHA-256 已写入同级踩坑汇总；
- 真机连续回归：本轮未执行，仍按设备证据门单独记录。

## 2. 已确认并已修复/缓解

### BUG-QR-001：候选池满后长期拒绝新会话

- **结论**：Confirmed Bug；**优先级** P1；**证据** deterministic static proof；**状态** Fixed awaiting validation。
- **路径**：`MFWeChatConversationAdapter` 观察新 `CContact` -> `MFInProcessConversationRegistry applyObservation:`。旧逻辑在 `recordsByKey.count >= maximumRecordCount` 时永久返回 capacity，即使新会话已有可淘汰的旧弱锚点。
- **影响**：长期运行后新会话无法进入候选池，头像和 Dock 也无法更新。
- **修复**：registry 新增 `evictLeastRecentlyObservedSessionKeyProtectingKeys:`；自动保护 registry `activeKey`，adapter 保护 `publishedActiveKey`，并在淘汰后清理所有本地反向 map/cache。若所有记录都受保护则继续 fail-closed。
- **回归**：容量、active/protected invariant、evidence disposition、activationCount、确定性排序、
  全保护返回 nil 均有单测；Adapter 清理映射后只在对外投影集合变化时统一发布一次收缩快照。

### BUG-QR-002：chat-to-chat 回滚只恢复 UIKit 栈

- **结论**：Confirmed safety defect；**优先级** P1；**证据** deterministic static proof；**状态** Fixed awaiting validation。
- **路径**：Dock command -> `MFWeChatExistingSurfaceConnector`。`popToRootViewControllerAnimated:NO` 后调用私有 native Push，即使 `setViewControllers:` 恢复成功，也不能证明 WeChat 内部 active-session 生命周期已恢复；旧 settled 分支还可能在 sequence 不匹配时跳过回滚。
- **影响**：聊天 A -> B 失败时可能留下 UIKit 栈与 WeChat 内部会话状态不一致。
- **修复**：生产 source mode 仅保留 list-push；chat-to-chat preflight 直接负 ACK，不执行 pop 或 UIKit 回滚。重新开放前必须有目标机证据证明内部状态和失败恢复，而非只比较 `viewControllers`。
- **回归**：source guard 禁止 pop/restore 路径；list-push 仍需真机连续点击验证。

### BUG-QR-003：头像大小合同分层不一致

- **结论**：Confirmed Bug；**优先级** P2；**证据** deterministic static proof；**状态** Fixed awaiting validation。
- **路径**：transport 曾允许单项 64 KiB，而 provider、adapter 和 Dock decoder 只接受 32 KiB。
- **影响**：同一快照可能通过发送端、在接收端被静默丢弃，造成 Dock 缺项。
- **修复**：`MFQuickReplyMaximumAvatarBytes` 导出为共享 32 KiB 常量，provider、adapter、transport 和 coordinator 统一引用。
- **回归**：integration source guard 检查所有层使用共享常量；完整构建用于确认唯一符号链接。

### BUG-QR-004：淘汰/弱锚清理后旧 handle 仍留在 Dock

- **结论**：Confirmed Bug；**优先级** P1；**证据** deterministic static proof；**状态** Fixed awaiting validation。
- **路径**：`MFWeChatConversationAdapter` 的 `pruneUnavailableAnchors` 或
  `prepareRegistryCapacityForNewSession` 删除 registry/key-to-anchor 映射后，旧逻辑只在
  新观察最终 `Verified + Eligible` 时发布 snapshot；SpringBoard transport 因而继续保留已删除
  opaque handle，点击进入 `unknown-handle`。
- **影响**：Dock 显示过期头像/句柄，失效项可持续占用槽位并阻断有效切换。
- **修复**：一次 ingest 先记录清理前的实际 Dock 投影 handle 集合，弱锚清理和容量淘汰只修改
  Registry/Adapter 状态，不各自发送中间 snapshot。所有早退与正常尾部都根据投影集合是否变化
  统一发布至多一次收缩 snapshot。`deferSnapshotPublication` 只延迟新目标 selected/ACK 语义，
  不能阻止旧 handle 撤回。
- **回归**：integration source guard 覆盖 prune/evict、早退、单次发布和 `defer=YES` 撤回合同；完整测试通过，真实
  弱引用释放和连续点击仍待设备验证。

## 3. 当前已确认的边界/未闭合问题

### GAP-QR-001：SpringBoard 重启没有自动快照补偿

- **结论**：Deterministic static behavior；是否作为产品 Bug 取决于重启恢复要求，当前列为 P2 gap，非已关闭功能。
- `MFQuickReplyTransport` 的 server snapshot、generation、nonce 和 pending command 都是进程内静态内存；`startSpringBoardServer` 只重建 port。
- WeChat client 虽保留最新 snapshot，但只有新 snapshot publish，或旧 nonce 得到 `session` 后才会重新 hello/retry。因此 SpringBoard 重启而 WeChat 无新事件时，Dock 可为空。
- **当前规则**：文档不得宣称 restart catch-up；不得持久化 `CContact`/nav/私有指针。若需要恢复，增加显式重连/重发机制和真机测试。

### GAP-QR-002：stable identity/rebind 未接线

`MFWeChatStableIdentityProbe` 未加入 `Makefile`，没有 production caller，也没有把结果接入 registry key。当前 opaque handle 只在一个 WeChat process generation 内有效；不能宣称跨重启 pin 或会话恢复。

### GAP-QR-003：message activity 未接线

`MFQuickReplyMessageActivitySignal` 和 projector 已存在，但 adapter 传入空 signal 数组，当前没有消息活动 producer。activation time/`lastObservedAt` 只能表示原生打开，不能冒充最新消息时间；不要新增正文、数据库或未验证字段读取。

### GAP-QR-004：transport caller identity 不是 audit-token 认证

profile allowlist 限制为 `com.tencent.xin`，hello 又校验声明的 bundle/version/build，后续请求绑定 generation 和双 nonce。但 `CFMessagePort` 回调没有可消费 audit token，因此这是一条 allowlist-constrained/session-bound 边界，不是通用 caller authentication。若扩大敏感能力，必须更换可验证 code-signing/audit-token 的 IPC。

## 4. 已覆盖回归与剩余验收门

registry/adapter 当前已覆盖以下最小集合：

1. `Unsupported`、`Unknown`、`Verified + Ineligible`、`Verified + Eligible` 使用逆向 activation/recency 数据，仍按既定 evidence disposition 选择淘汰对象；
2. 同 disposition 下 `activationCount` 较低者先淘汰；
3. 再以 `lastObservedSequence`、`firstObservedSequence`、opaque token 稳定打破平局；
4. Registry active key 与 Adapter caller-protected key 为不同 key 时，两者都不能淘汰；
5. 成功淘汰 revision 精确增加 1；全部候选受保护时返回 nil，records、active key 和 revision 均不变；
6. 被淘汰 key 不再出现在 snapshot，adapter 的 object/nav/manager/avatar/retry/brand 映射全部清理。

仍需设备验证：

- 目标机验证 list-push ACK、头像私聊/群聊、连续切换和 server 重启后的实际空快照/重连行为；
- 任何 stable identity 或 message activity 代码接线后重新审计，不得仅凭探针存在改写结论。

## 5. 被否定或移出生产的方向

- 通过 pop UIKit 栈再 native Push 伪造 chat-to-chat 回滚：已移出生产；
- 将 nonce 或 claimed bundle 字段称为“已认证调用方”：不成立；
- 将 `lastObservedAt`、activation count 当作消息时间：不成立；
- 将 StableIdentityProbe 的静态/诊断实现当作已接线 rebind：不成立；
- 用旧 0.7.x 架构、旧 schema 或历史测试阶段作为当前开发前提：不成立。

## 6. 审计记录

```text
BUG AUDIT RECORD
BASELINE: MeiFlow | main | parent bdcd93b + current 0.8.8 release fix | 2026-08-12
MODE: targeted follow-up/current baseline; QuickReply + Dock boundaries
SCOPE: verified source paths and offline tests | shallow true-device restart/activation | unverified stable rebind/message activity | excluded historical 0.7.x narratives
FLOW-QR-001: passive WeChat navigation -> adapter -> registry -> value snapshot -> transport -> Dock
FLOW-QR-002: Dock tap -> server enqueue -> WeChat fetch -> list-push connector -> settled -> ACK -> selected
FINDING: BUG-QR-001 | P1 | deterministic static proof | fixed-awaiting-device | registry capacity/evidence eviction | 0.8.8 release candidate
FINDING: BUG-QR-002 | P1 | deterministic static proof | fixed-awaiting-device | chat-pop connector fail-closed | 0.8.8 release candidate
FINDING: BUG-QR-003 | P2 | deterministic static proof | fixed-awaiting-device | avatar contract | 0.8.8 release candidate
FINDING: BUG-QR-004 | P1 | deterministic static proof | fixed-awaiting-device | stale published handle withdrawal | 0.8.8 release candidate
HYPOTHESIS: GAP-QR-001 | restart catch-up absent by design; need product requirement/device evidence
HYPOTHESIS: GAP-QR-002/GAP-QR-003 | stable identity/message activity not wired | add producer and tests before claiming support
BOUNDARY-QR-001: libSandy allowlist + CFMessagePort generation/nonces | no audit-token caller authentication
COMMANDS: `./tests/run.sh` passed; `./build.sh` passed; `ar` + `tar` package metadata/payload checks passed; device validation remains separate
NEXT: device list-push/avatar/restart and weak-anchor withdrawal evidence
```
