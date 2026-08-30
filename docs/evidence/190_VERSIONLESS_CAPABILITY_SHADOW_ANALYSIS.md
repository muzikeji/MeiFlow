# 190 Versionless Capability Shadow Evidence

日期：2026-08-30（Asia/Shanghai）
状态：P1A observer-only evidence；等待用户审阅，未开始 P1B。

## 结论与范围

`0.8.8-190` 的 P1A 只记录版本无关的 capability shadow 证据；它没有恢复 Dock 会话、平台路由、
发布、资格、激活或任何其他产品行为。最终连续采集确认 98 行 shadow ledger 的完整性、严格
admission 和零私有调用/零消费者使用；这些只是下一次**单独获用户批准**的 P1B 设计输入，不是
行为授权。

源代码/包快照是提交
`b2dbddd803645806c3dcfb5e905ca904bdbef30c`（`Remove legacy version-gated diagnostics`）。最终候选
为 `packages/com.xcode.meiflow_0.8.8-190_iphoneos-arm64e.deb`：`798654` bytes，SHA-256
`45313137e705ca2f66f11f6601b529300dabd672ecf1bde08b4ce2b1a626261f`，主 dylib UUID 前缀
`43A39DAB`。最终离线包审计目录是
`/private/tmp/meiflow-088190-final-audit-fix1-NjxK2I`；其中 data archive 为 `797995` bytes、
SHA-256 `4fbd90f869b67190ad1393495b9b2836154732eadb49cbdd3f2f436fec6afde7`。

安装链已经区分：190 前的 SpringBoard PID 为 `39789`，190 重载后的 PID 为 `45736`；这只证明
安装/重载边界，不证明任何 capability 已进入行为路径。

## 权威证据与完整性

唯一可用于全场景结论的完整连续采集根目录是
`/private/tmp/meiflow-088190-live-final2.byV0b8`。原始日志保持 `0444`，从连接到唯一的停止断开
连续；以下值为封存时的只读核对值。

| 产物 | 相对路径 | bytes / lines | SHA-256 |
| --- | --- | ---: | --- |
| 原始连续采集 | `idevicesyslog-full.txt` | `208730648` / `1264404` | `e9f82372d1b4680405b9cb20bbad4763abb9d4dd9a93e2cc4f6497d020c835fa` |
| 聚焦证据 | `focused-evidence.txt` | `203846` / `209` | `0427f5fb107f9f09871e942a14a0ecd99856a5988b4352dca38dce675361a097` |
| 最终报告 v2 | `task-6-report-v2.md` | `2869` / `56` | `5972c322542525b1a786c928605f859e13e4bccc7f7e6021cd6d0d4f1491d758` |
| 最终决定 v2 | `decision-v2.md` | `395` / `7` | `0bc63c1e0b00cbab3c860fdda457ac99356ecc7cd574d9d730a46e20cb08a4dd` |
| v2 manifest | `manifest-v2.sha256` | `2278` / `17` | `abffa786cd2d3ffb69d24846c107a8d1a4a22de5cde2ab5e4db803f1b443b2ac` |
| Shadow 行表 | `shadow-rows.tsv` | `20780` / `99` | `2fb284a1f61a746752c2dc0f0aa12161caec47cb5c313a5129f3d72f1a0b8f90` |

表中的 99 行包含表头，故 shadow 数据恰为 98 行。请不要将早期
`/private/tmp/meiflow-088190-live-final.DGghN8` 用作 scenario-wide verdict：它保留了 ABI-complete
的 105/98 分类，但采集连续性无效。`/private/tmp/meiflow-088190-live-2hLhbc` 是失败采集，亦不得
替代 final2。本文不复制 raw、身份值、URL、会话内容或原生地址。

## 账本、admission 与偏移量独立性

最终账本为 legacy `105`（class-chain `9` + contract `96`）和 shadow `98`：QQ `29`、抖音 `49`、
微信 inventory `18` + unread `2`。96 个 legacy contract key 都映射到 shadow，另外两个为
unread-only shadow；重复 `0`、缺失 `0`、意外行 `0`。handshake 为 client `1` + platform-ready `2`，
failed `0`。

| 平台 | shadow 行 | admitted | 未 admitted / 原因 | 能得出的边界 |
| --- | ---: | ---: | --- | --- |
| QQ | 29 | 28 | 1：unsigned `peerUin` type mismatch | signed `peerUin` 已严格 admitted；unsigned 变体没有放宽。 |
| 抖音 | 49 | 49 | 0 | 仅 ABI/capability metadata 已 admitted。 |
| 微信 | 20（inventory 18 + unread 2） | 19 | 1：`isBrandContact` image unresolved | nickname 的 MiYou image anchor 已 admitted；brand image provenance 仍未解析。 |

QQ 的六个 Swift `ProAvatar` 行中，owner name 不匹配但 owner identity 匹配，按 identity 规则 admitted；
这不是以名称相等放宽准入。微信 nickname 也只记录 anchor 的匹配结果，不记录昵称值。

固定 offset 是历史诊断，完全不参与 admission：带 expected offset 的行是 `95`，其中 `94` mismatch；
这 94 中有 `92` 仍被严格 ABI/image/owner admission 接纳，另 `1` match，另有 `3` 行无 expected
offset。生产或后续设计不得把这些数值偏移量重新引入为版本门或资格策略。

## 隐私、hook、调用与 fatal 边界

每条 shadow 记录的精确安全形状是 `metadataOnly=1`；私有调用/read/IMP/consumer/behavior 字段均为
`0`，包括 `privateInvocation`、receiver/getter read、`impCalled`、
`resultConsumedByProduction` 和 `behaviorMutated`。这纠正了“metadata-only 值为零”的不准确说法：
metadata-only 是被置位的观察状态，其他字段才为零。证据也没有记录 identity、URL、会话内容或原生
地址；没有把 shadow 结果接入 Dock、route、activation、store、transport 或 UI 行为。

生产 private-call baseline 是 getters=`92`、typed IMPs=`22`、Objective-C messages=`1`；central UIKit
lifecycle hook installs=`1`，new behavior hooks=`0`。这是源码/静态基线，不能与配置、包或设备证据
混写。三个隔离的 QuickReply profiles 以 source XML 与 payload `bplist` 的 canonical object equality
证明对象图相同；二者的原始序列化格式不同是已记录的打包表现。profile 配置/包审计与设备端
handshake（client=`1`、platform-ready=`2`）是不同证据等级，前者不能替代后者，反之亦然。

精确 main-process fatal/death 结果为 `0`：WeChat、QQ 和抖音目标主进程的 direct main-process
exit/termination=`0`、fatal crash/uncaught exception/fatal signal=`0`、watchdog/jetsam death=`0`。这不等于
所有 crash-named diagnostics 为零：抖音的 PID-bound nonfatal LWCORPSE=`1`、PID-bound ReportCrash
diagnostics=`9`，两者都明确为非零观察值，不得改称 main-process death。

## 证据等级与用户动作边界

| 等级 | 本轮证明什么 | 明确不证明什么 |
| --- | --- | --- |
| 源码/离线 | resolver host/source tests 的 offset-independent strict admission 与零 private invocation 合同。 | 私有 ABI 在设备上存在，或任一 UI 行为。 |
| 包/安装 | 190 包身份、审计、安装与重载 PID 边界一致。 | Dock、route、资格或激活已恢复。 |
| 设备 raw | final2 的连续 105/98/3 ledger、分类、安全字段及 fatal 边界。 | 未由日志锚定的视觉动作或用户否定项。 |
| 用户动作 | 微信 landing，以及 no-Dock/no-specific-chat 的结果为用户确认。 | 把这些用户确认反推为 raw 中已出现的 marker。 |

## P1B 决定与未决项

**实施决定：HOLD / STOP。** 在用户审阅本证据前，P1B 没有实施、代码变更或行为恢复授权。

若用户随后明确授权一次新的 P1B 设计/计划会话，条件性 planning 才可为已 admitted 的 QQ/抖音 surface，
以及已解决 provenance 的微信 surface 开启；这不等于可直接实施。微信的 full publication/eligibility
在 `isBrandContact` image provenance 解决前为 **STOP**。QQ 与微信 activation 仍各自缺少独立的
activation authority，不能由本 ledger 或另一平台的 admitted 行推导。`b2dbddd` 已删除 compiled
`MFConversationDiagnosticBridge`、Runtime conversation-diagnostic IDs `5/6` 与对应 API；最终 dylib 的
forbidden version/build/legacy tokens 为 `0`，没有 product version/build gate。只有未编译的历史
`MFPlatformConversationGetterDiagnosticProbe` 源码仍保留旧 version gate，且不进入包。任何未来重新
编译或复用它的提议，都必须先做独立清理与设计，不能作为本 P1A observer path 或 P1B 的授权。

本文件到此停止在 P1A 证据面；不写、不执行 P1B 计划。
