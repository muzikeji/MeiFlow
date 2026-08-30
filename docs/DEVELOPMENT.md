# MeiFlow 待开发与正在开发

更新日期：2026-08-29
185真机已证明Home下跨方向冷/热Scene可通过assignment-time Handoff与Atomic Reveal得到正确
原生横向小窗；186把同一方案A扩展到exact全屏App underlay。用户已确认186在Home与全屏App
underlay下的冷热启动视觉一致，本轮不再修改该事务。当前源码候选`0.8.8-187`只调整物理竖屏中的
横屏目标Mini几何及独立纵向偏好；方案B“非primary原生Surface生成”和close background修复继续
分开搁置。runtime `0.8.8` / build `808` / schema `68`

> 本文是唯一的开发入口和任务看板。它记录“要验证什么、当前证据是什么、下一步怎样用最小改动验证”。没有确切日志、持久报告或可对时的设备现象，不得把推测写成根因，也不得直接扩大实现范围。

## 1. 任务状态与文档流转

每个任务只能处于以下之一：

| 状态 | 含义 | 允许的下一步 |
| --- | --- | --- |
| 待取证 | 只有症状、猜测或旧记录 | 连接设备、收集最小证据 |
| 已取证待方案 | 日志/报告已证明边界，但方向未定 | 列出至少两个候选解释/方案并交叉核对 |
| 正在开发 | 方案已确定，正在做窄改动 | 只改相关路径，保留诊断和回滚点 |
| 待实机 | 静态/离线检查通过，设备合同尚未闭合 | 安装当前唯一包并做单变量实机测试 |
| 已验证 | 目标设备上有可复现日志、报告、必要录屏 | 回写 `PROJECT.md`，再关闭任务 |
| 已否定 | 证据排除了该方向 | 写入 `PITFALLS.md`，停止沿该方向继续加码 |

流转顺序固定为：

```text
症状 -> DEVELOPMENT（假设）
     -> 设备证据
     -> 竞争方案与交叉核对
     -> 窄改动
     -> 最小离线检查
     -> 实机复现/验收
     -> PROJECT（已验证）或 PITFALLS（已否定/踩坑）
```

### 当前设备部署与取证路径（P1A `0.8.8-190`）

P1A 的设备路径已统一为：同一 UDID 的 `iproxy -u <device-udid> 2222:22`，先用
`lsof -nP -iTCP:2222 -sTCP:LISTEN` 核对并复用监听，再以
`ssh meiflow-iphone -o BatchMode=yes` 连接并确认远端 UID `0`。候选包是
`packages/com.xcode.meiflow_0.8.8-190_iphoneos-arm64e.deb`（`798654` bytes，
SHA-256=`45313137e705ca2f66f11f6601b529300dabd672ecf1bde08b4ce2b1a626261f`）。

设备端先以 `wc -c`/`stat -c %s`、SHA-256 和 `dpkg-deb -f` 核验副本；安装后用
`dpkg-query -s ... | sed` 核验状态，再单独 `/usr/bin/sbreload`，并用
`launchctl print system/com.apple.SpringBoard` 读取 state/PID。正式 syslog 必须为 controller
持有的前台会话，并在 mutation 前和用户 UI 前以 bytes、lines、tail 时间连续增长为门；用户完成后
tail 必须覆盖完成时刻才可停止、`chmod 0444` 与 hash 封存。完整命令和禁止项以
[`CONSTRAINTS.md` 1.1–1.2](CONSTRAINTS.md#1-真机连接ssh-与日志证据) 为准；本段只更新当前
操作路径，不把旧版本的历史 raw/report 改写为 190 成功证据。该 canonical 流程由 Terminal B
输出可直接粘贴到 Terminal C 的路径 assignment；同一 manifest 保留 controller 写入的
`capture_started_at`/`capture_stopped_at` 及最终 `sealed_at`、bytes、lines、tail、SHA。

### P1A 190 shadow 证据：observer-only，等待用户审阅

[`190_VERSIONLESS_CAPABILITY_SHADOW_ANALYSIS.md`](evidence/190_VERSIONLESS_CAPABILITY_SHADOW_ANALYSIS.md)
是 190 的唯一持久证据摘要。190 仅为 observer-only shadow evidence：不恢复 Dock 会话或路由，
不发布/资格/激活任何平台能力。固定 offset 仍只是历史诊断，不是 production policy。P1B 在用户
审阅这份 190 证据前没有任何 authority；不得把已 admitted 的 metadata 直接接入行为。

## 2. 当前待开发项

### D0.AM `0.8.8-187` Portrait-Display Landscape Mini Geometry

- **用户视觉目标**：在393×852参考显示上，原生852×393 App的Mini从约129×68pt顶部小卡调整为红框附近约171×90pt，继续右侧吸附并整体下移；App内容必须仍是原生画幅统一等比缩放。
- **几何合同**：只对`displayLandscape=0 && targetLandscape=1`选择`miniRoleScale=0.45`和缺省`centerYRatio=0.12`；右侧锚点仍为10pt边距。其余三种display/target组合继续使用`0.34`。
- **升级合同**：该组合改读写`LandscapeMiniCenterYRatio`，不继承初始化阶段可能已写入的旧`MiniCenterYRatio`；标准Mini的历史位置不变，横屏目标Mini首次使用新默认，之后真实拖动位置仍可持久化。
- **单一视觉来源**：冷启动局部占位与live Shell都读取`presentationGeometry.miniRoleScale`；不得让Placeholder为0.45而Presenter动画回落0.34。Router、Scene owner、Surface、Lightweight、EdgeHidden语义和186 underlay事务不改。
- **当前验证状态**：纯C几何测试已按TDD确认旧实现失败，并验证新几何/显式保存位置/其他组合回归通过；完整`tests/run.sh`、`git diff --check`、六份源码/payload Plist、RootHide arm64e Final编译链接和包审计通过。目标设备视觉验收仍待完成。
- **187候选包**：`packages/com.xcode.meiflow_0.8.8-187_iphoneos-arm64e.deb`，`787270` bytes，SHA-256=`8f801372a5fdc45fbbc3d47cdec9f9598f7fb05fffdfa5708decafb6de06399d`；control=`0.8.8-187/iphoneos-arm64e/Installed-Size 2720/firmware >=17.1.1 && <17.1.2`。主/Prefs UUID=`6E233B96-185A-33F3-921E-275DEB8327EE` / `4C9324D0-1387-3A36-A53B-DBE3F414C9BD`，均为arm64e、minOS17.1/SDK26.2；entitlements为空，未发现dSYM/object/archive/map/debug载荷。审计目录=`/private/tmp/meiflow-088187-audit.klArmO`。这些只证明源码与包合同，不等于真机尺寸验收。

### D0.AL `0.8.8-186` Cross-Aspect Application-Underlay Bootstrap Handoff

- **185新实机裁决**：同一包/设备/录屏形成四轮控制。抖音全屏下的existing-background王者和权威零Scene冷王者都因`frontmostIsHome`门未进入Bootstrap；冷轮client=`orientation1/393×852`、Host=`852×393`，热轮client虽orientation3但bounds/Host=`393×852`，两轮都以`client-native-orientation-surface-timeout`失败。中间Home控制轮对同一王者Scene走warm Bootstrap，以`orientation3/852×393`、唯一184 Atomic Reveal和1.198秒提交。证明根因是App-underlay跨方向被强制回落Direct，不是王者、Shell尺寸或Surface本体失败。
- **186路由**：新增纯C`MFSmallWindowBootstrapUnderlayPolicy`分类Home/Application/Unresolved并决定Already/Request/Preserve；Cold policy接受exact Application underlay；OpenRoute增加`crossAspectWorkspaceBootstrapRequired`，warm/cold都不满足时Reject，禁止Direct fallback。同方向Direct与当前全屏ExactOwnerHandoff不改。
- **exact underlay事务**：Context冻结underlay bundle/Scene/handle/process/identity/generation；新增`MFSmallWindowService+UnderlayHandoff.inc`统一capture、Home/App系统恢复、双样本authority、target source release、异常owner abort与failure restore。TargetAcquired前不恢复underlay，expected underlay和source release成立前不ReleaseSource，184 readiness还会同步复核exact underlay才Atomic Reveal。第三App或Home替换预期App时保留新owner并fail-closed。
- **范围**：方案B、close background、Mini几何、白条、键盘、Dock、QuickReply、Barrage和UIKit注入范围均不修改。close `route=unavailable/systemLifecycle=0`继续作为独立后续问题。
- **TDD/构建状态**：underlay/cold/open-route纯C测试、186源码结构guard、165/182–185回归及完整`tests/run.sh`已通过。最终测试日志=`/private/tmp/meiflow-088186-final2-tests.log`，`53479` bytes/`246`行，SHA-256=`faa2689c506c06f18dce0469bf26c6424fbe528b95c22cfa53f37c7dd482d8f8`；Final构建日志=`/private/tmp/meiflow-088186-final2-build.log`，`11703` bytes/`136`行，SHA-256=`5f6818cfc76e85f6d13fc10af50a594dc915a14f91236df827723fa02855b85f`；`git diff --check`与六份payload plist lint通过。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-186_iphoneos-arm64e.deb`，`786752` bytes，SHA-256=`20b1a0ede2a2de65cfe533fdc10a76e2d5f744247581c61ee2e200c111e1feb0`；control=`0.8.8-186/iphoneos-arm64e/Installed-Size 2720/firmware >=17.1.1 && <17.1.2`。主/Prefs UUID=`24B99C41-723A-391E-9045-677ED58ED40D` / `275F3BAD-B2D5-3444-B48A-46DE5B52BAE3`，均为arm64e、minOS17.1/SDK26.2；entitlements为空，无dSYM/object/archive/map/debug载荷。审计目录=`/private/tmp/meiflow-088186-final2-audit.nD4KHN`。这些只证明源码/包合同，不等于设备underlay事务通过。
- **真机门**：抖音全屏→王者cold/hot都必须记录`underlay-captured(App exact) -> target-acquired -> restore-requested(application) -> underlay-authoritative -> source-owner-released -> atomic-reveal`，最终仍为同一抖音Scene；全程不得出现Direct、黑Shell或12秒timeout。Home cold/hot和同方向Direct必须保持185行为。

### D0.AK `0.8.8-185` Cross-Aspect Cold Bootstrap Handoff

- **184冷证据**：Direct cold能创建唯一进程、Scene、Handle与`852×393`外层Host，但App client
  长期为`orientation=1 / 393×852`并在12秒后fail-closed；第一次失败留下的系统Scene令下一次
  变成热路径并成功。因此缺口位于第一次系统Workspace冷启动的consumer时序，不在184 Reveal。
- **185路由**：只有权威零Scene、Home、无retained session、受约束跨aspect请求进入
  `CrossAspectColdBootstrapHandoff`。pure-C policy把getter/枚举未完成、ABI failure、多Scene和
  单纯`uniqueIdentity=0`全部拒绝。
- **预登记与身份**：Registry全局只保留一个`bundle + openGeneration` reservation。Owner仍先
  匹配exact warm reservation；只有失败且pending cold bundle存在，才读取Scene client process、
  process bundle、Scene identifier和Presenter bounds。Service收到候选后只对manager索引暂态做
  initial+5×40ms重试，随后复用现有OpenTransaction一次性bind并把reservation提升为exact waiter。
- **共享后半段**：cold bind后进入与warm相同的WorkspaceFull→Floating Lease、provider waiter、
  Owner activation、TargetAcquired→Home、SourceReleased和184 hidden Atomic Reveal。绑定前不创建
  Shell/Coordinator/Placeholder，不走Direct provider；失败不回落Direct且保留用户新选择的前台App。
- **竞态与清理**：warm/cold Workspace调用共用线程安全one-shot issuance gate，取消先赢时queue
  不得调用系统API，issuance先赢才进入不可撤回边界。TargetAcquired后的Home请求重新权威解析
  frontmost：目标App才请求Home、Home已前台直接观察SourceReleased、另一App/unresolved统一abort。
  identity、Home request、ReleaseSource和release timeout全部收口到同一个Coordinator/Handoff/
  hidden Shell清理入口，禁止先写terminal留下活callback graph。
- **TDD与审查**：pure policy、issuance race、真实Registry异步顺序、Owner结构门、Service调用
  顺序及182–184回归均进入完整`tests/run.sh`。最终日志
  `/private/tmp/meiflow-088185-tests.log`为`53427` bytes/`245`行，
  SHA-256=`397b982e6128403606a71f795bddc74ba9a99868c987dc738d2efae00af1f663`；
  `git diff --check`通过。独立复审累计提出5个Important，逐项补测试修正后最终无
  Critical/Important。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-185_iphoneos-arm64e.deb`，`781662` bytes，
  SHA-256=`30bd5ed7f9d7d06ad10e8754b7cbc315dcfbc8673fabad278efdcc1a31779491`；
  control=`0.8.8-185/iphoneos-arm64e/Installed-Size 2704/firmware >=17.1.1 && <17.1.2`。
  主/Prefs UUID=`EF2CDEC8-FB07-3358-A64F-6030F25367A4` /
  `86BAFB0F-5AAA-3154-82D6-4259D58F9138`，均为arm64e、minOS17.1/SDK26.2；六份plist
  lint通过，entitlements为空，无dSYM/object/archive/map/debug载荷。Final构建日志
  `/private/tmp/meiflow-088185-build.log`为`11604` bytes/`135`行，
  SHA-256=`d082b8be8ea6b81bcb7b5b4e68a50a6ddd046712ccdf51a6699a6132b69c4cce`；
  审计目录=`/private/tmp/meiflow-088185-final-audit.qOYmcy`。
- **待实机**：必须证明第一次cold launch只有一个PID/Scene、reservation早于process launch、
  candidate与exact identity相同、App client首次就是目标方向，且最终复用184唯一Atomic Reveal；
  在完成日志与录屏前只能称185候选，不能写成冷启动功能通过。

### D0.AJ `0.8.8-184` Bootstrap Hidden Staging / Atomic Reveal

- **183真机裁决**：内部自动reflow、同Shell/Host、`380×175.28`内容frame、input contract和Floating commit均通过；但5.57秒录屏在约`1.8s`先显示竖长Shell，`1.9–2.2s`经历系统全屏Bootstrap，Home返回后竖长Shell继续到约`2.92s`，`2.94s`才跳为正确横向卡片。完整机制、哈希和逐帧边界见[`evidence/183_BOOTSTRAP_REVEAL_ANALYSIS.md`](evidence/183_BOOTSTRAP_REVEAL_ANALYSIS.md)。
- **184原子呈现**：新增独立纯C `MFSmallWindowBootstrapRevealPolicy`。非Bootstrap保持原Reveal；Bootstrap的首层Surface到达后Shell继续`alpha=0/hostRevealed=0`。只有Lease=`SourceReleased`、同步frontmost仍为Home、当前basis匹配点击前捕获的Home canvas、UIScreen/overlay/root最终presentation canvas可用，且上述完整样本连续两轮成立，才允许hidden geometry prepare与一次Reveal。
- **Presenter边界**：隐藏几何只能由exact unrevealed Shell调用；显式授权仅绕过transition对隐藏Shell的reflow defer。prepare前后都验证captured final aspect、`presentationCanvasReady`、完整display contract、pending清零、Shell仍alpha0且Host未Reveal。它只重排同一Presenter/Host，不创建Scene、不旋转client pixels。
- **有界失败**：basis/canvas/mapping暂未收敛返回`retryable=1`，保持隐藏并继续既有readiness轮询；任一完整样本失败立即把连续计数归零。受约束方向总上限仍为12秒，分别记录hidden geometry/atomic reveal timeout。身份漂移、Shell已Reveal或SourceReleased后target再次primary为terminal并立即fail-closed。
- **硬限制**：184不使用Bootstrap大块Placeholder、全屏cover、Home snapshot、第二Scene或`CGAffineTransformMakeRotation`；系统目标App临时primary动画仍是方案A底层限制，184只保证MeiFlow自己的第一次可见Shell就是最终形态。方案B暂不执行。
- **TDD与审查**：policy、presentation canvas、SourceReleased后同步Home、retryable/terminal、连续两样本、唯一Reveal与调用顺序均先观察RED再最小GREEN；完整`tests/run.sh`通过。独立复审首轮发现2 Critical/2 Important，全部补测试并修正；最终复审无Critical/Important，死护栏Minor已删除。
- **离线日志**：`/private/tmp/meiflow-088184-tests.log`，`50275` bytes/`232`行，SHA-256=`e4409f25230c1a348082bf64a3c37f37520cded69b476f332ca9edb193809e16`；Final构建日志=`/private/tmp/meiflow-088184-build.log`，`11321` bytes/`132`行，SHA-256=`cd10fea056d04350ba55231a36203a6fa4a36f9ab4ed334ba2bf6baa0cb74915`；`git diff --check`通过。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-184_iphoneos-arm64e.deb`，构建时间=`2026-08-28 18:13:18 +0800`，`768622` bytes，SHA-256=`ce1be4661472b44ddc1bd920b124d2d2e5e4b944ebb9158bfb0dccef70688bbc`；control=`0.8.8-184/iphoneos-arm64e/Installed-Size 2652/firmware >=17.1.1 && <17.1.2`。主/Prefs UUID=`944FB5DC-0A3C-3D7B-974C-BA0BF0C81C7F` / `B4137A9B-3F73-36B1-B861-CC45BF00FA4A`，均为arm64e、minOS17.1/SDK26.2；六份plist lint通过，entitlements为空，无dSYM/object/archive/map/debug载荷；审计目录=`/private/tmp/meiflow-088184-final-audit.XbIhn9`。
- **待实机**：先测竖屏Home→后台王者Initial Lightweight，不触摸白条。必须看到`client-layer-held-hidden`在atomic reveal之前、连续样本`0/1/2`正确归零/增长、hidden prepare后contract satisfied/pending0，且全程只有一次`bootstrap-atomic-reveal-v184`；录屏中MeiFlow竖长Shell不得再出现。之后单测Initial Mini、同方向Direct和锁恢复无回归。

### D0.AI `0.8.8-183` Bootstrap 结束重排与显示工作区合同

- **182实机根因**：48.389728秒录屏中真实王者画面从早期就持续刷新，但Shell长期保持竖长错误形态；约42.5秒用户拖动白条后才成为目标横向大小。日志证明attach时为`landscapeWorkspace=1/852×393`，Home恢复`393×852`后的reflow因`transitionInFlight`映射的`quickDockTransition=1`被正确延迟，Floating commit只清状态却没有补做reflow。白条释放为`action=none`，仅触发`root-layout-pass`；随后同一Shell/Host在不重建Scene或Surface的条件下从`133.7×78.47`重排为`380×199.28`，`shellIdentityPreserved=1/hostIdentityPreserved=1`。
- **183重放合同**：Presenter记录`displayWorkspaceReflowPending`；只有过渡确实从active变为inactive且存在pending时，才同步执行`transition-deferral-cleared-v183`。Floating commit在解除context transition后再计算最终输入区域；锁恢复的Surface thaw也通过`client-surface-resumed-v183`消费冻结期间的pending，禁止依赖用户拖动或Mini/恢复触发偶然layout pass。
- **最终几何合同**：`floating-stable-contract-v121`保留既有日志ABI并增加`contractRevision=183`。该新增硬门只约束本轮Bootstrap settle，避免把锁恢复、同方向Direct、Mini/Edge等既有`requireSettled`路径误关；它必须证明主屏orientation与bounds稳定、`landscapeWorkspaceActive`匹配当前显示、竖屏桌面上的受约束横屏目标已经进入`portraitLandscapeCardActive`、统一几何有效且没有pending reflow。Bootstrap主屏basis仍处于系统过渡态时不提交也不关闭，而由既有有界Surface readiness继续轮询，超时才以明确原因fail-closed。
- **旧抢占边界**：`workspace-reacquired-during-floating-open`仍保留给Direct/ExactOwnerHandoff的外部竞争保护；`CrossAspectBootstrapHandoff`只在SourceReleased之前豁免其预期的临时target primary，Home和exact source release已确认后立即恢复该保护。其余失败、Home恢复和Scene保护合同不变。
- **TDD与离线证据**：新增route纯C、display-workspace纯C和Service wiring回归，并在代码审查后对锁恢复、transitional display和SourceReleased后三个反例完成第二轮RED→GREEN；最终再加强settle/timeout/reschedule调用顺序护栏，定向测试及完整`tests/run.sh`通过。完整日志=`/private/tmp/meiflow-088183-tests.log`，`50183` bytes/`230`行，SHA-256=`1da23d960a831a6294b8e6ac54787710096f9bcf71ce2971203f60be62656d3a`；`git diff --check`通过。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-183_iphoneos-arm64e.deb`，最终重建时间=`2026-08-28 17:04:15 +0800`，`763994` bytes，SHA-256=`312f5aa76622eb1479aaa646afce364e6e3da1ec55ccac446713af02f3f5aa89`；control=`0.8.8-183/iphoneos-arm64e/Installed-Size 2636/firmware >=17.1.1 && <17.1.2`。主/Prefs UUID=`37CE8930-719B-31C7-9DF2-47C2F04A6CE5` / `B7BB3BB4-9923-3486-B17D-B887C7416D49`，均为arm64e、minOS17.1/SDK26.2；六份plist lint通过，entitlements为空，无dSYM/object/archive/map/debug载荷。Final构建日志=`/private/tmp/meiflow-088183-build.log`，`11224` bytes/`131`行，SHA-256=`28540f099220cfeba2745bd8d50c2e2ae1ccfd36021d044e752389fe1a25b2ae`；审计目录=`/private/tmp/meiflow-088183-final-audit.9Y1Bkd`。
- **待实机**：只测竖屏Home→后台王者横屏小窗。点击后不得再以竖长形态提交，也不得要求拖白条；成功日志必须有`transition-deferral-cleared-v183`、`native-presentation-reflow committed=1 oldLandscapeWorkspace=1 newLandscapeWorkspace=0`和`displayWorkspaceStable=1`，且不得出现Bootstrap阶段的`workspace-reacquired-during-floating-open` abort。该包尚未安装或重载，真机结果仍待用户验收。

### D0.AH `0.8.8-182` 方案A：Assignment-Time Bootstrap Handoff

- **181真机正向**：两轮均为同一Scene/handle/process、source/target Host=`852×393`、Handoff publish/source release/Floating commit成功。录屏轮publish→reveal约`68ms`，说明Handoff和Shell不是主要耗时。完整证据见[`evidence/181_BOOTSTRAP_HANDOFF_ANALYSIS.md`](evidence/181_BOOTSTRAP_HANDOFF_ANALYSIS.md)。
- **181体验断点**：FBS约`+114ms`已把王者设为primary，正确原生source Presenter约`+220ms`出现；181却等到Main Display/Bridge/lifecycle约`+448ms`才准备Lease，最终`1.634s`提交。大块Placeholder `shellDelta=52.980/aligned=0`在全屏和Home小窗阶段形成局部黑块，不能保护Home input owner。
- **182方案A握手**：reservation新增source-offer handler。Owner只在exact系统source Presenter具备landscape bounds、唯一`contextId`、remote CALayerHost和exact Scene时offer activation block；Service收到offer后先构造`WorkspaceFull→Floating` Lease并建立provider waiter，Registry把reservation升级为waiter后才下一主周期授权Owner激活。禁止Owner先抢占再补Lease。
- **立即回Home**：provider取得已发布Handoff且Coordinator完成`TargetAcquired`后立即请求Home；不再等待Main Display、Bridge或lifecycle的完整ready样本。旧181完整ready路径只保留watchdog观察，不作为fallback；assignment source缺失时fail-closed并恢复Home。
- **启动视觉**：BootstrapHandoff不创建大块Startup Placeholder；系统bootstrap本身是可见反馈，当前只保留Launcher/Panda自己的busy状态合同。Direct same-aspect冷启动仍可使用局部Placeholder，不受本轮影响。
- **范围**：仅`Home + exactExistingBackground + constrained cross aspect`。同方向Direct、Scene absent/cold、当前全屏ExactOwnerHandoff、横→竖、横→横、初始Mini和Dock均不扩大真机声明；方案A热路径通过后再复用同一acquisition contract。
- **方案B**：目标为Home始终保持primary/input owner时生成另一个方向的原生CAContext。当前没有已验证ABI；不得以generic Direct、第二Scene、snapshot、pixel rotation、orientation setter或整屏cover冒充。只记录未来研究，不进入182 active代码。
- **离线与包证据**：定向source guards、owner observer单测、`git diff --check`与完整`./tests/run.sh`通过；测试日志=`/private/tmp/meiflow-088182-tests.log`，`50136` bytes/`229`行，SHA-256=`260f5547011b999218511c057fdec0c5603183ec2f0f84128122c58c458accea`。RootHide arm64e Final构建日志=`/private/tmp/meiflow-088182-build.log`，`11224` bytes/`131`行，SHA-256=`a15f093f8b22d044d4288dff2d59afc2d37823754bebc05682b00f7fc1d2d5f6`。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-182_iphoneos-arm64e.deb`，构建时间=`2026-08-28 15:44:06 +0800`，`762550` bytes，SHA-256=`4525db37a464eb5bbd46ebcff59e691ebe29c96009006ef033b2550390872387`；control=`0.8.8-182/iphoneos-arm64e/Installed-Size 2636/firmware >=17.1.1 && <17.1.2`；主/Prefs UUID=`50683AD9-BF4E-3096-8582-914B7BF44335` / `52D0CA37-7CA2-34FD-B1E9-60A53E25BEA0`，均为arm64e、minOS17.1/SDK26.2。六份payload plist lint通过，entitlements为空，无dSYM/object/archive/map/debug载荷；Final包含assignment offer/authorization、Lease-before-activation、TargetAcquired→Home和commit标记，不含181 slow source-ready/large Placeholder fallback标记。只读审计目录=`/private/tmp/meiflow-088182-final-audit.y2Q80d`。尚未上传、安装、重载或真机验证。
- **182最小实机**：沿181同一热Scene步骤录屏。要求`selected-v182 → assignment-source-admission/offered → bootstrap assignment-source-ready → reservation-promoted(sourceOffered=1/activationScheduled=1) → assignment-activation-authorized → published/session-ready → target-acquired(homeRequest=1) → source release → floating-committed`。点击到assignment source应接近181的约220ms；最终commit应明显小于181的1.63s，录屏不得再出现大块Placeholder黑块。若owner source offer未出现，必须fail-closed回Home，不得回落到181完整MainDisplay/Bridge ready路径。

### D0.AG `0.8.8-181` 后台跨方向 warm activation / owner handoff 取证

- **180正向控制**：六个174–179 Workspace证据Hook全部inactive后，正常Home→王者在`13:21:06.540`提交Main Display=`landscapeRight/852×393`，王者primary frame与App Bridge同为`852×393`。因此该Hook集合继续退役，181不恢复任何一个，也不增加request/layout/orientation setter。
- **180负向断点**：Panda第一笔为同一`Scene=0x2839f5500/handle=0x70add34b0/process=0x70e139cd0`的exact后台热Scene。server owner transaction在约84ms内到`852×393`，但generic `_UIScenePresentationView`与App client均为`393×852`；`orientation=3`已匹配而bounds不匹配，`refreshAttempted=0`，约12.43秒后fail-closed。此前正确source presenter已在点击前约1.576秒因`no-exact-scene-consumer`释放。完整时间线见[`evidence/180_CROSS_ASPECT_BACKGROUND_DIRECT_ANALYSIS.md`](evidence/180_CROSS_ASPECT_BACKGROUND_DIRECT_ANALYSIS.md)。
- **取证路由**：新增`CrossAspectWarmHandoffEvidence`，只允许`frontmost=Home + exactExistingBackgroundTask + installed policy constrained + target aspect != current Main aspect`。同方向后台Scene继续Direct；Scene absent/cold不进入；目标当前全屏继续ExactOwnerHandoff。
- **pre-arm与交接**：`MFSceneSurfaceHandoffRegistry`新增最多10秒reservation。reservation在`MFOpenApplicationWithSystemWorkspace`之前建立，使Owner Observer从系统source Surface生成开始就能看到业务consumer；source Main Display、lifecycle、exact Bridge目标方向全部ready后，才建立`WorkspaceFull→Floating` Lease、将reservation升级为provider waiter并请求Home。未claim的已发布Handoff在reservation取消/超时时一并关闭，禁止隐藏owner泄漏。
- **视觉与失败边界**：仅使用现有局部`MFStartupPlaceholderController`，根视图pass-through；不恢复168整屏cover/snapshot/black fallback。181会真实发起系统warm activation，因此是否出现中间全屏、持续多久尚待录屏和日志裁决。失败必须请求Home、清理reservation/Lease/Coordinator，不恢复目标全屏。
- **日志判据**：固定串联`prearmed → activation-returned → sample(workspacePrimary/Main Display/Bridge) → source-ready → reservation-promoted-to-waiter → active-owner-handoff/published → source-owner-release → floating-committed`。成功必须同Scene/handle/process、真实target-aspect source Host/context、无第二Scene、无generic Direct Presenter、无pixel rotation；若primary可见发生在Handoff之前，则181只证明系统bootstrap可用，不能宣称“无全屏接管”。
- **离线与包证据**：新增独立Service责任切片、route纯C用例、reservation/source guard；完整`./tests/run.sh`通过，日志=`/private/tmp/meiflow-088181-tests.log`，`50013` bytes/`229`行，SHA-256=`73781309239ffe4f964d39251f91496444fc5060d7ccd3663e9186ac3d762370`。RootHide arm64e Final构建通过，日志=`/private/tmp/meiflow-088181-build.log`，`11224` bytes/`131`行，SHA-256=`e715a64d962226b86120af85ab0bef87652cd6e4bfac91f1be869a6b4ebe00d5`；`git diff --check`通过。
- **候选包与安装身份**：`packages/com.xcode.meiflow_0.8.8-181_iphoneos-arm64e.deb`，构建时间=`2026-08-28 14:35:00 +0800`，`760598` bytes，SHA-256=`60c39193d9c84fdc0a02ad283038df15d9dc9be8d28819429a5e32a74861bf60`；control=`0.8.8-181/iphoneos-arm64e/Installed-Size 2636/firmware >=17.1.1 && <17.1.2`；主/Prefs UUID=`44F89693-B199-3F76-B2E3-9C88E236DB63` / `1DEDB14D-0129-39BA-96F2-24AA86EC0EB9`。设备`dpkg=0.8.8-181/iphoneos-arm64e`且实际主dylib UUID与包一致。
- **181真机裁决**：两轮均完整出现reservation→system primary/source ready→target owner/publish→source release→Floating commit；内部elapsed=`1.661s/1.634s`。录屏确认原生横屏小窗内容完整、正向、持续live，但目标App先全屏，Placeholder产生局部黑块。白条视觉关闭约`4.7ms`，后续system background仍rejected。raw/录屏/时间线与方案A/B裁决见[`evidence/181_BOOTSTRAP_HANDOFF_ANALYSIS.md`](evidence/181_BOOTSTRAP_HANDOFF_ANALYSIS.md)。181作为取证闭环，不再作为最终体验候选。

### D0.AF `0.8.8-180` Workspace orientation clean control

- **179真机裁决**：设置第一次点击成功，王者冷/热和微信均可启动，全局首次点击锁本轮不再追。王者cold/hot request在generic execute前已为`contextOrientation=0/layoutOrientation=1/space=1/environment=3/elements=1/attributes=1`，preflight=`1`且全链不变；系统`FBSDisplayLayout`全程portrait 1/393×852，王者primary frame=393×852，但App server/client=`orientation 3/bounds 852×393/angle 90`。录屏中的横屏App内容、竖屏通知/白条与该分裂一致。用户随后重装179并以王者作为首App仍复现且首次点击成功，否定“首个竖屏App播种方向”解释。完整证据见[`evidence/179_MAIN_DISPLAY_ORIENTATION_SPLIT_ANALYSIS.md`](evidence/179_MAIN_DISPLAY_ORIENTATION_SPLIT_ANALYSIS.md)。
- **控制理由**：174–179连续在layout inventory、context builder、layout builder、transaction factory、App Activation与launch preparation私有方法上增加过证据入口。虽然各源码合同为透传/只读，但在继续研究actual handle request class之前，必须先证明没有这些Hook时系统正常竖屏Home→王者能否恢复Main Display orientation 3。控制路径本身未恢复时，不允许在小窗业务中增加方向setter、frame交换或通知/白条补偿。
- **180结构**：不新增private method Hook。Service移除`MFSceneLaunchLayoutContextProbe`、`MFWorkspaceApplicationContextBuilderObserver`、`MFWorkspaceLayoutStateBuilderObserver`、`MFWorkspaceTransactionFactoryObserver`、`MFWorkspaceAppActivationTransactionObserver`、`MFWorkspaceApplicationLaunchPreparationObserver`全部import/start；源文件、Makefile链接、版本化测试和179/178证据文档保留。只保留既有`MFSceneOrientationAuthorityProbe`方向时间线，并在启动时记录`workspace-orientation-clean-control-v180 activeWorkspaceEvidenceHooks=0`。
- **硬边界**：180不修首次点击问题、不修改Workspace request/layout、Scene、Presenter、Main Display、通知、白条或小窗几何；不自动重试App、不调用orientation setter。TaskBridge、owner handoff、RouteObserver等既有生产生命周期不改。本包只做A/B控制，不能写成功能修复。
- **离线验证**：新增clean-control护栏并把174–179历史测试改为“源码保留、active start禁止”；完整测试全部通过。测试日志=`/private/tmp/meiflow-088180-tests.log`，`50096` bytes/`228`行，SHA-256=`9931bf24f8f431333d0293de0059fc402293abd2f353e32de8a9d5ad12fdb72d`。Final构建日志=`/private/tmp/meiflow-088180-build.log`，`11224` bytes/`131`行，SHA-256=`38676c3b5480e98bf9f39fdef42c061ef3eb26a781c48d501250c4061e3a0624`；`git diff --check`通过。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-180_iphoneos-arm64e.deb`，`752566` bytes，SHA-256=`d762bc67ec44b643230c1a9b7f24b692de656fe63616480bb10901c8e164d441`；control=`0.8.8-180/iphoneos-arm64e/Installed-Size 2604`；主/Prefs UUID=`079BB6BF-376B-3994-9D81-6B3EB1492331` / `F8133659-C124-3442-9BC4-6624C6CA010F`，均为arm64e、minOS17.1/SDK26.2；六份plist通过，无dSYM/map/object/archive/debug载荷；二进制保留六份历史证据类符号但Service无import/start；审计目录=`/private/tmp/meiflow-088180-final-audit.wf6VAF`。
- **真机测试设计**：采集在安装/重载前启动。重载后不进AppSwitcher、不先开其他App，保持竖屏Home等待5秒，只点击王者一次并等待至少8秒；先观察正常全屏Main Display是否成为orientation 3、录屏/系统白条/通知是否真正横屏。若控制路径恢复，再回Home测试一次竖屏App，之后才进入Panda横屏小窗测试；若仍为portrait，则近期Workspace证据Hook可排除，下一步转查生产生命周期或系统状态。

### D0.AE `0.8.8-179` Workspace application launch preparation 透传取证

- **新增全局症状**：用户指出最近若干包重载后所有App可能暂时无法通过图标启动，需多次点击或等待；任一App成功后其他App也恢复。178设备日志提供了对应事实：17条真实`Icon tapped`与17条王者execute一一对应，前16条request均为`contextOrientation=0/layoutOrientation=1/space=0/environment=1/elements=0/attributes=0`且无MainTransition/进程启动，最后一条首次为`3/3/1/3/1/1`并冷启动PID=`31560`。17次点击前均创建TRANSIENT sceneHandle；当前尚无证据确定是handle构造、caller population、preflight还是其他全局状态。
- **178裁决**：成功request=`0x281487b60`，context/layout=`0x28197f700/0x2817f21c0`。真实顺序为execute→set-current→select→select return→set-current return→execute return；最早execute-enter前request已完整横屏，三边界全程token/数值不变。19次select都返回`SBAppToAppWorkspaceTransaction`且`transitionContext=nil`。完整身份、计数、时序与哈希见[`evidence/178_APP_ACTIVATION_TRANSACTION_ANALYSIS.md`](evidence/178_APP_ACTIVATION_TRANSACTION_ANALYSIS.md)。
- **179单一问题**：同一request在`SBMainDisplaySceneManager fetchOrCreateApplicationSceneHandleForRequest:`、`SBMainWorkspace _executeTransitionRequest:options:validator:`与`-_preflightTransitionRequest:forExecution:`的before/after何时第一次得到完整layout；同时比较SceneManager只读`currentLayoutState`，判断“成功一次后全局解锁”是否与Main Display状态变化同步。
- **179结构**：新增独立`MFWorkspaceApplicationLaunchPreparationObserver`。只有三个方法分别属于SceneManager/Workspace本类direct method且ABI精确为`@24@0:8@16`、`B40@0:8@16Q24@?32`、`B28@0:8@16B24`时才all-or-nothing安装。共享最多128次sequence，记录request/context/layout、from/to entity bundles、returned sceneHandle/sceneIdentifier及manager current layout；178继续作为下游锚点。
- **退役边界**：175源码与护栏继续链接保留，但其`modifyApplicationContext:` Hook和front-display current-layout sampler均退出Service；176/177继续保持非启动。179运行链只增加新的三个上游Hook并保留178三个下游Hook，不恢复任何旧fallback。
- **硬边界**：handle/request/options/validator/forExecution原样透传，各original恰好一次，sceneHandle/BOOL原返回值不变。Observer不调用validator，不取得私有IMP、不读写ivar、不调用builder/setter、不修改request/handle/Scene/layout/presentation、不提交Workspace且不进入Direct provider。禁止通过自动重试图标、固定等待或伪造完整Layout隐藏全局首启问题。
- **离线验证**：新增179、退役175 active-start并保留178下游锚点，完整既有测试全部通过。测试日志=`/private/tmp/meiflow-088179-tests.log`，`50043` bytes/`227`行，SHA-256=`ba45ca3e04ef1992dacfbfbd83c1ae6e4b8e58bf0aebcc02ae2d92fc7c7d1134`。Final构建日志=`/private/tmp/meiflow-088179-build.log`，`11224` bytes/`131`行，SHA-256=`c001c6190581dd153aa2d65096529de9fa9d0eeee68bf0c9b858e2b28cb2de1b`；`git diff --check`通过。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-179_iphoneos-arm64e.deb`，`752260` bytes，SHA-256=`a8f74b5731876143fbf884fc9952ce616e57ce68a87f54a6bdcf102edc436075`；control=`0.8.8-179/iphoneos-arm64e/Installed-Size 2604`；主/Prefs UUID=`120CB08B-A1D1-33D2-8BBA-0245E7E1DFE9` / `894DFB14-71C4-36B1-BFD7-0B5E7FE93A49`，均为arm64e、minOS17.1/SDK26.2；六份plist通过，无dSYM/map/object/archive/debug载荷；审计目录=`/private/tmp/meiflow-088179-final-audit.fwlTWi`。
- **真机裁决**：已完成。设备版本/UUID和179/178 Hook身份一致；raw=`270149356` bytes/`1706061`行、SHA-256=`86447b2be00c6122fee4d49e71cb6fb7efdf97c7b6d4a4e283701d814c0b294a`，final logarchive SHA-256=`d61acbbb59f21918baaa73ec7e0b2a9386a0b614c51921d4474b67a467cfc60f`。handle Hook计数0而系统handle事件27，证明参数不是`SBMainWorkspaceTransitionRequest`并被类门过滤；generic/preflight排除为方向population点。更重要的是Main Display/App Scene方向分裂已闭合。用户重装反向首App复验继续portrait，故由180 clean control接替，不继续叠加handle inventory Hook。

### D0.AD `0.8.8-178` App Activation transaction selection 透传取证

- **177真机裁决**：SpringBoard PID=`29848`、王者冷启动PID=`29896`；177 exact hook为`installed=1/originalAvailable=1`，但实时流与最终logarchive均只出现一次发生于王者启动前约10秒的无bundle调用，request token=`0x28106e440`且不与任何王者request重合。真正王者链仍完整得到MainTransition Portrait→LandscapeRight、系统Scene、Presenter/CALayerHost及App Bridge=`852×393`。因此目标Home→App事务不经过`_transactionForTransitionRequest:`；完整身份、时间线和证据哈希见[`evidence/177_WORKSPACE_TRANSACTION_FACTORY_ANALYSIS.md`](evidence/177_WORKSPACE_TRANSACTION_FACTORY_ANALYSIS.md)。
- **178单一问题**：同一Home→App冷启动是否经过`SBMainWorkspace -_executeApplicationTransitionRequest:`、`-_selectTransactionForAppActivationRequest:`与`-_setCurrentTransactionForRequest:fallbackProvider:`，三者能否用同一request token闭合真实调用顺序，以及request/layout在哪个返回边界从entity-only变为完整横屏。
- **178结构**：新增独立`MFWorkspaceAppActivationTransactionObserver`。只有三个方法都属于`SBMainWorkspace`本类direct method且ABI分别精确为`B24@0:8@16`、`@24@0:8@16`、`B32@0:8@16@?24`时才all-or-nothing安装三个hook。跨三边界共享最多128次sequence；enter/return分别记录workspace/request/context/layout token、bundle、orientation、space/environment、elements/map/attributes，select额外记录原transaction及其zero-argument `transitionContext`。
- **退役边界**：176/177源码与独立源码护栏继续链接保留，作为版本化ABI验证代码；两者已从SpringBoard Service主动启动链移除，不形成兼容fallback。175继续运行，仅用于按request token提供entity-only前序证据。
- **硬边界**：三个wrapper都把原request、selector和fallback block原样传递；各自original恰好一次，BOOL或transaction原返回值不变。Observer不调用fallback block、不执行额外transaction、不取得私有IMP、不读写ivar、不调用builder/setter、不修改Scene/layout/presentation、不提交Workspace且不进入Direct provider。任一ABI不成立时整体不安装，最多6次0.5秒重试。
- **离线验证**：新增178、退役176/177 active-start及完整既有测试全部通过。测试日志=`/private/tmp/meiflow-088178-tests.log`，`49977` bytes/`226`行，SHA-256=`41a4412e09629df3f246e05196b8b22f774972da70ebe124cbbc6f5144295a27`。Final构建日志=`/private/tmp/meiflow-088178-build.log`，`11113` bytes/`130`行，SHA-256=`462b8bffe02107e2a5fb547e311c46d438a34e4058720373832d5d006a13598a`；`git diff --check`通过。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-178_iphoneos-arm64e.deb`，`748716` bytes，SHA-256=`f9ffd8a0b12696239d4bb08ca90b84835d62dc14de49590da0c00b4630f98665`；control=`0.8.8-178/iphoneos-arm64e/Installed-Size 2588`；主/Prefs UUID=`7C12FB9A-4131-3E7C-91B6-1414B46B4F69` / `3B64019F-3254-3B5D-972C-38FD4D34FFED`，均为arm64e、minOS17.1/SDK26.2；六份plist通过，无dSYM/map/object/archive/debug载荷；审计目录=`/private/tmp/meiflow-088178-final-audit.NKHD4E`。
- **真机裁决**：已完成。设备版本/UUID与包一致，三个Hook exact/all-or-nothing安装；raw=`71440368` bytes/`455994`行、SHA-256=`2b027b2209a7ccc2dfb3927fd7a412e6f08a4300bf5148e1b13fb1413dd73701`，最终归档SHA-256=`2565be6d0e357e0dd0f158598b84d59436fc5f6cd3090be1232b3d91b31c10df`。成功request在execute前已完整，故178下游不是population点；首次启动多击现象同时成立，由179上游准备边界接替。完整证据见[`evidence/178_APP_ACTIVATION_TRANSACTION_ANALYSIS.md`](evidence/178_APP_ACTIVATION_TRANSACTION_ANALYSIS.md)。

### D0.AC `0.8.8-177` Workspace transaction factory 透传取证

- **176真机裁决**：最终有效SpringBoard PID=`29674`、王者PID=`29728`，176 hook exact `@24@0:8@16`且`installed=1/originalAvailable=1`；同一时间段175命中42次MainWorkspace modify、10次target详情，MainTransition Prepare/front-display/current layout/App Bridge=`852×393`全部成立，但176 call/output/mappings在实时流与logarchive均为0。因此正常图标启动不使用`layoutStateForApplicationTransitionContext:`，禁止主动接入Direct。
- **177单一问题**：`SBMainWorkspace -_transactionForTransitionRequest:` (`@24@0:8@16`) 返回transaction前后，request.applicationContext/layoutState是否从entity-only portrait变成完整横屏；returned transaction的`transitionContext`是否就是已population的request context。该问题定位population是在transaction factory还是更晚的transaction init/prepare。
- **177结构**：新增独立`MFWorkspaceTransactionFactoryObserver`。只在`SBMainWorkspace`本类direct method与exact ABI同时成立时安装一个hook；仅`SBMainWorkspaceTransitionRequest`递增最多128次sequence。wrapper读取before request context，同一workspace/selector/request调用original恰好一次，读取after request、原transaction及其zero-argument `transitionContext`，再原样`return transaction`。
- **取证字段**：workspace/request/transaction/context class+token、target bundle；before/after overall orientation/space/environment/elements/map/attributes；transaction context相同字段；`contextMatchesTransaction`、original一次和原request/transaction透传。详细mapping最多6项并读取contentOrientation/sizingPolicy；无private description。
- **硬边界**：Observer不导入Direct provider；不调用`_executeApplicationTransitionRequest:`、transaction init/prepare/perform或其他候选。无IMP、ivar值读写、`NSInvocation`、setter/builder调用、Scene/layout/presentation mutation或Workspace commit；hook不可用时最多6次0.5秒重试。
- **离线验证**：独立arm64e Objective-C `-Wall -Wextra -Werror`语法编译、`git diff --check`和完整`tests/run.sh`通过。测试日志=`/private/tmp/meiflow-088177-tests.log`，`49915` bytes/`225`行，SHA-256=`e37f1230f36cefe97e02eb384aa1e46260a0a17e6ad7213435eb8ba13d5af056`。Final构建日志=`/private/tmp/meiflow-088177-build.log`，`11006` bytes/`129`行，SHA-256=`859bde54617267b71beb38f22cf9b7a79e6723aedb8d20cfce11cfb9a6a4d19f`。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-177_iphoneos-arm64e.deb`，`745330` bytes，SHA-256=`97d613ad31218de77715bd186ec0600267840f5d8e16d46bae2be0eb572d9aad`；control=`0.8.8-177/iphoneos-arm64e/Installed-Size 2588`；主/Prefs UUID=`18DE380E-C0C1-316A-8101-7BDD41532B3A` / `EFB42B94-A3C5-32C3-8BB8-62B7F8570DC3`，均为arm64e、minOS17.1/SDK26.2；六份plist通过，无dSYM/map/object/debug载荷；审计目录=`/private/tmp/meiflow-088177-final-audit.gTl3pn`。
- **真机裁决**：已完成。最终有效SpringBoard PID=`29848`、王者冷启动PID=`29896`。启动归档证明hook exact `@24@0:8@16`且`installed=1/originalAvailable=1`；raw=`96065013` bytes/`633183`行、SHA-256=`d5c2280bbd73024927c93dd64bb79ef92d731150ece73bcf581404704e12a0c6`，最终设备归档SHA-256=`4a7a3954667dd255519916f7fee82bd592f4c3fa11177d3de5daaec84de40ad2`。177仅一次无bundle调用发生在目标前约10秒，目标王者request/系统横屏链成立但177调用0；该候选已否定并由178 transaction-selection边界接替。完整证据见[`evidence/177_WORKSPACE_TRANSACTION_FACTORY_ANALYSIS.md`](evidence/177_WORKSPACE_TRANSACTION_FACTORY_ANALYSIS.md)。

### D0.AB `0.8.8-176` layout-state builder 返回值透传取证

- **175真机时序**：最终有效SpringBoard PID=`27817`、王者PID=`27856`。exact hook一次安装成功；64/64 MainWorkspace调用均`mainThread=1/originalCallCount=1/argumentsForwardedUnchanged=1`。六次王者相关modify均只有`entities 0→1`，`contextOrientation 0→0/layoutOrientation 1→1/requestedSpace=environment=attributes=0`。真正成功的sequence 62发生在MainTransition Prepare前约0.413秒；Prepare后约1.041秒的current Main layout已为`orientation=3/space=1/environment=3/elements=1/attributes contentOrientation=3+sizingPolicy=2`，App Bridge=`852×393`。所以modify block不是layout population阶段。
- **176单一问题**：系统是否在entity-only context之后调用exact `SBWorkspaceTransitionRequest -layoutStateForApplicationTransitionContext:` (`@24@0:8@16`)，以及original返回的state是否已完整横屏、是否与`after context.layoutState`同一对象。该问题决定Direct能否复用非commit builder，还是必须继续观察transaction pre-execute。
- **176结构**：新增独立`MFWorkspaceLayoutStateBuilderObserver`，不修改174/175组件。只在base class direct method和exact ABI同时成立时安装一个hook；仅`SBMainWorkspaceTransitionRequest`递增最多128次sequence。wrapper读取before context，同一request/selector/context调用original恰好一次，读取原返回state与after context，再原样`return returnedState`。详细日志只对含App entity、返回landscape或返回elements非0的调用输出。
- **取证字段**：request/context/token/bundle；before context orientation/preferred/requested space/environment/attributes与before layout token；returned layout orientation/primary/space/environment/elements/map/attributes及contentOrientation/sizingPolicy；after context layout token/orientation；`returnedMatchesAfter`与`beforeMatchesReturned`。集合最多6项，字符串有界；无任意private description。
- **硬边界**：Observer不导入或进入Direct provider；原context不替换，original一个调用点，原返回对象一个return点。无额外builder/setter、无IMP、无ivar值读写、无`NSInvocation`、无Scene/layout/presentation mutation、无Workspace commit；hook不可用时最多6次0.5秒重试后只报告失败。
- **离线验证**：独立arm64e Objective-C `-Wall -Wextra -Werror`语法编译、`git diff --check`和完整`tests/run.sh`通过。测试日志=`/private/tmp/meiflow-088176-tests.log`，`49859` bytes/`224`行，SHA-256=`fc57b93dec233b8018159827ffc8cf54e33c9cfa00a1f1263ec8760d28d5589d`。Final构建日志=`/private/tmp/meiflow-088176-build.log`，`10905` bytes/`128`行，SHA-256=`cc729f95880396787d25b9d50f02b05e0f53503657d54a4cdf3d87c5e548462f`。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-176_iphoneos-arm64e.deb`，`742222` bytes，SHA-256=`5d92c89fbb712f9dbe3a620c5a6275f5456d0e12c15700f38ff767abe635ce99`；control=`0.8.8-176/iphoneos-arm64e/Installed-Size 2572`；主/Prefs UUID=`132CFF7E-CAB4-36CE-8419-15AA59FF9D71` / `B6950D4D-D4CB-302F-99C3-0A3124B8357A`，均为arm64e、minOS17.1/SDK26.2；六份plist通过，无dSYM/map/object/debug载荷；审计目录=`/private/tmp/meiflow-088176-final-audit.mYpjsp`。
- **真机验收**：已完成。raw=`87975774` bytes/`562887`行，SHA-256=`44e3e23ebfeb5af67b8bbc8b5e08428259f254ce79d713c360a08c71887b166e`；设备归档=`196956160` bytes，SHA-256=`fb38ef9868dd263df315e53e63cc33652cd0202f3e950c523a255a9cd8c2a70d`；聚焦归档=`278614` bytes/`1513`行，SHA-256=`71d5dc3a885411715f13478270064a4173d6029b18549e7ab30a4e37fed4c83f`。hook安装和正常横屏链成立但candidate调用0。上述live目录已按用户2026-08-28清理要求永久删除；hash与裁决保留在文档，177接替transaction factory不确定性。
- **磁盘清理**：按用户授权永久删除`/private/tmp`下92个旧MeiFlow live/retest/evidence目录，共`15079172 KiB`（约14.4 GiB）；保留源码/Git/包/tests/build/final-audit，清理后匹配旧实时流目录为0。

### D0.AA `0.8.8-175` application-context builder 透传时序取证

- **174真机根因**：正常冷王者PID=`24683`并发布`orientation=3/bounds=852×393`；Panda Direct另起PID=`24690`。Direct真实request/context分别为`SBMainWorkspaceTransitionRequest/SBWorkspaceApplicationSceneTransitionContext`，但`contextOrientation=0/layoutOrientation=1/space=0/elements=map=layoutAttributes=0`，entity仅`layoutRole=0/contentOrientation不可读/attributes=nil`。之后Scene/server/parameter/Presenter/Host均为`852×393`、CALayerHost/live binding成立，App client却为`orientation=1/bounds=393×852`，最终`client-native-orientation-surface-timeout`；无Crash/watchdog/jetsam。
- **174 builder ABI**：`SBWorkspaceTransitionRequest`存在exact `modifyApplicationContext:`=`v24@0:8@?16`、`layoutStateForApplicationTransitionContext:`、`previousLayoutStateForApplicationTransitionContext:`与context setter；context存在`_setRequestedWorkspaceEntity:forLayoutRole:`及requested entity/space/environment/attributes存储；`SBMainDisplayLayoutState`有包含elements/overall orientation/per-element map/space/attributes/environment的完整initializer；`SBDisplayItemLayoutAttributes`有immutable content orientation/sizing policy修改器。候选builder存在，但174的每侧40-method上限截断了部分requested setter，且没有证明系统真实调用顺序。
- **175结构**：新增独立`MFWorkspaceApplicationContextBuilderObserver`，不修改174 Probe。只在`SBWorkspaceTransitionRequest`本类exact method与`v24@0:8@?16`同时成立时，以一个`MSHookMessageEx`观察`modifyApplicationContext:`；wrapper把同一request、selector和原block传给original，源码只保留一个original调用点。每次前后读取context/layout/requested值，最多64次；不interesting调用只有一条compact记录，存在target entity或landscape值时再记录requested/map/attributes详情。
- **补充取证**：后台只对`SBWorkspaceApplicationSceneTransitionContext`输出匹配`requested/populate/layoutState/interfaceOrientation/space/environment/attributes`的全部exact method/property，不再使用174的广泛40-method上限。正常front-display确认横屏App后，通过verified `SBSceneManagerCoordinator.mainDisplaySceneManager/currentLayoutState`读取overall/primary orientation、space/environment、elements/map/attributes及数值摘要，最多4次。
- **硬边界**：Observer不导入或进入`MFIOS17SceneSessionProvider`；原block不包裹、不复制、不替换，original恰好一次。无`method_getImplementation`、无ivar值读写、无`NSInvocation`、无requested setter/builder调用、无Direct request修改、无Scene/layout/presentation mutation、无Workspace commit；hook不可用时最多6次0.5秒重试后只报告失败。
- **离线验证**：独立arm64e Objective-C `-Wall -Wextra -Werror`语法编译、`git diff --check`和完整`tests/run.sh`通过。测试日志=`/private/tmp/meiflow-088175-tests.log`，`49677` bytes/`223`行，SHA-256=`93438f3c46e1fc59c380f225f375a7ee826ce3d440677efd2da0c5577946a5e5`。Final构建日志=`/private/tmp/meiflow-088175-build.log`，`10804` bytes/`127`行，SHA-256=`cae07914a112ccdf2183da484cb957516efe114674d81e2c69ccb5ee57b6895f`。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-175_iphoneos-arm64e.deb`，`738242` bytes，SHA-256=`e79393a9e88f02b8bdab066297515e561776d620251ad69a918834ba714288b8`；control=`0.8.8-175/iphoneos-arm64e/Installed-Size 2556`；主/Prefs UUID=`B85FC346-654D-390D-A041-8BABFDA1B7F5` / `A1CB0274-5520-3195-AA2D-AA5628AFC828`，均为arm64e、minOS17.1/SDK26.2；六份plist通过，无dSYM/map/object/debug载荷；审计目录=`/private/tmp/meiflow-088175-final-audit.8zKlhl`。
- **真机验收**：已完成。最终有效raw=`/private/tmp/meiflow-088175-retest.98lM6j/idevicesyslog-full.txt`，`859742653` bytes/`5052433`行，SHA-256=`0dfa2594643f7e9eaa66a6dd18c10c4dbf403b5d026b60cb7815c80e2bc6dd32`；有效设备归档=`final-logarchive.tar`，`198778880` bytes，SHA-256=`fd447286bfc26077d53a1fe32e49c7019829e2164b0fd2313ae56c3b4bd4a8b9`；聚焦归档=`archive-meiflow-103000-103240.txt`，`355759` bytes/`2229`行，SHA-256=`494dd97679d65c9f05b800382298831eae6f630fe753d7e58cbd838e09c4184f`。hook稳定、42 target method/16 property与最终Main layout数值闭合；176接替layout-state builder返回不确定性。

### D0.Z `0.8.8-174` System Layout Context Builder 纯取证

- **173最终裁决**：设备统一日志归档完整恢复`prepare=1/admitted=1/class=7/core=7/presentation=7/client=7/cancelled=0/complete=1`，唯一来源为`front-display-rendezvous`，`scheduled=7/emitted=7/cancelled=0`。系统正常冷王者在进程创建前已形成`applicationContext.interfaceOrientation=3`与`layoutState.interfaceOrientation=3/primary=3/per-element scene=3/space=full/layoutAttributes.contentOrientation=3+sizingPolicy=maximized`；之后DeviceSceneHandle先写orientation 3，App Bridge再发布真实`852×393`。Scene server frame始终是canonical `393×852`。
- **排除项**：七点实际`UIScenePresentationContext`固定`resizesHostedContext=0/stopsHitTest=1/presentedLayerTypes=-1/hostTransformer=nil/layerPresentationOverrides=nil`；Presenter/owner仍负责承载已正确的Surface，但不是client横屏bootstrap权威。当前Direct provider则在通用Workspace request后只按target aspect交换parameter frame并设置display configuration，没有建立目标layout element/map/attributes；这与server横屏、client竖屏的真机失败一致。
- **174结构**：新增独立`MFSceneLaunchLayoutContextProbe`，不扩大173 Orientation Probe。exact Home→Application landscape Prepare后延迟1.5秒，在utility队列对12个Workspace/request/context/layout/entity类枚举相关instance/class method、ivar与property的名称、type encoding、参数数和offset；不取得IMP、不读ivar值、不调用候选。`MFIOS17SceneSessionProvider`只在既有cold/hot通用request通过原合同后，把现成request/applicationContext/sceneEntity交给Probe读取layout/previous layout、overall/primary orientation、space/environment、elements、per-element map、layout attributes和entity值。
- **有界合同**：每个class每侧最多40个method、24个ivar、24个property；集合最多6项，provider最多8份快照。元数据只运行一次；所有对象值只来自exact零参数getter或Foundation值/集合，禁止任意private description。无新hook、无IMP、无`object_getIvar/object_setIvar`、无`NSInvocation`、无builder/setter、无额外Workspace request、无Scene/layout/presentation mutation、无Workspace commit。
- **离线验证**：独立Objective-C `-Wall -Wextra -Werror` arm64e语法编译、`git diff --check`和完整`tests/run.sh`通过。测试日志=`/private/tmp/meiflow-088174-tests.log`，`49740` bytes/`222`行，SHA-256=`e7352cf893026b4e0c58eda1b81ab68c013fc355cf8d816dd2327c7bfeb7dd9a`。Final构建日志=`/private/tmp/meiflow-088174-build.log`，`10696` bytes/`126`行，SHA-256=`42a5e597af3a4ff77d97be081ee5a1bace1b783e4f6da10fec0b7398a7449070`。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-174_iphoneos-arm64e.deb`，`732958` bytes，SHA-256=`39165fa5fdf8e81d3e0cc149f361a5e960cc2c7457400584f68c0c68ce7d9743`；control=`0.8.8-174/iphoneos-arm64e/Installed-Size 2536`；主/Prefs UUID=`CF195642-67A6-30CA-9B5B-A5F961E0C1A3` / `3EF503AB-27B9-304E-B43A-60C819D1428F`，均为arm64e、minOS17.1/SDK26.2；六份plist通过，无dSYM/map/object/debug载荷；审计目录=`/private/tmp/meiflow-088174-final-audit.tX2FGw`。
- **真机验收**：已完成。raw=`/private/tmp/meiflow-088174-live.HvjNrE/idevicesyslog-full.txt`，`205339469` bytes/`1463515`行，SHA-256=`1013438ebf2e47dc0ec69a127a8b8866ad95c24c74d0d384e705cb07e6447d60`；设备归档=`device-logarchive.tar`，`170711040` bytes，SHA-256=`b674e1a80f2aacaec365f46560085bc5485d8e811ba26c02ca5a4eaf7b6543a3`；聚焦归档=`archive-meiflow-195850-200055.txt`，`401019` bytes/`3429`行，SHA-256=`e1f3824be4e74e3e02b26449d30d84cb886c77eb7bde326e32b51e85b31cbea6`。12类、310 method、91 ivar、81 property与Direct六类快照完整一致；175接替真实builder调用时序不确定性。

### D0.Y `0.8.8-173` 横屏系统控制样本紧凑取证

- **172已取得事实**：正常全屏王者无Crash/watchdog/jetsam；Main `FBSDisplayLayout`从`393×852/portrait`进入`852×393/landscapeRight`。同一Scene的server settings始终为canonical `393×852` reference frame，同时`interfaceOrientation=3`、`angleFromHostReferenceUprightDirection=90`、`BSCanonicalOrientationMapResolver`成立。它反证“把Scene/server frame交换为`852×393`即可得到原生横屏client”的旧假设。
- **172取证缺口**：raw=`/private/tmp/meiflow-088172-live.ybK4Kh/idevicesyslog-full.txt`，`57281395` bytes/`359319`行，SHA-256=`3e735be658f27ba3e2718fc3b93de2e6f6ce5ecbcf76c14c304293b2554d6ee8`。只看到5条样本；单条大JSON约1172字符后以`<…>`截断，`phase/generation`及presentation context尾部字段丢失，rendezvous/class marker也不可检索。现有证据只能证明某一入口调度了样本，不能区分front-display会合与Workspace fallback，也不能区分回调取消和日志丢失。
- **173窄改动**：保留进程内完整`diagnosticSnapshot`，不再把对象树序列化进syslog。`orientation-rendezvous-admitted/rejected-v173`明确触发来源；每个计划记录`plan/generation/source/scheduled`，七点样本按`index/phase`拆成core、presentation、client三条有界日志，取消时记录`generation-replaced|bundle-replaced|sample-cap`，最后以`orientation-sample-plan-complete-v173`对账scheduled/emitted/cancelled。class contract按class输出关键getter/setter ABI，不调用setter。
- **安全边界**：仅修改`MFSceneOrientationAuthorityProbe`的诊断状态与日志；仍为SpringBoard-only、main-queue、exact零参数getter、最多32个有效样本。无Scene/layout/presentation mutation，无App启动、owner handoff、frame交换、pixel rotation或业务fallback；微信与四方向生产路由不读取Probe结果。
- **离线验证**：`git diff --check`与完整`tests/run.sh`通过。测试日志=`/private/tmp/meiflow-088173-tests.log`，`49690` bytes/`221`行，SHA-256=`74c536652e98cd7591a95f3c2564e19b18b43d4e21e802af67ecb5b6482376eb`。Final构建日志=`/private/tmp/meiflow-088173-build.log`，`10601` bytes/`125`行，SHA-256=`84ba55e2b65405e234ba51a403c452acfd5cf06f960f2ad62b16f745df9ca2c7`。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-173_iphoneos-arm64e.deb`，`727078` bytes，SHA-256=`8d9720e70039beec5ddf64e9e49bd813f6c30a648f5e69520376d97030ff619d`；control=`0.8.8-173/iphoneos-arm64e/Installed-Size 2504`；主/Prefs UUID=`C2589E9E-0D6C-31CE-8914-6A0CEE35B1D0` / `C12220B3-674C-3C00-89AE-07F31E6565B0`，均为arm64e、minOS17.1/SDK26.2；六份plist通过，无dSYM/map/object/debug载荷；审计目录=`/private/tmp/meiflow-088173-final-audit.uYqdte`。
- **真机验收**：已完成。raw=`/private/tmp/meiflow-088173-live.LpWUPj/idevicesyslog-full.txt`，`69749227` bytes/`437199`行，SHA-256=`65d41edaeb5a9ea4177c5c3ca12606262454ac5d6598b9a1acea014ca9a05e65`；设备归档=`device-logarchive.tar`，`171356160` bytes，SHA-256=`ec96e98b8acce4edf692e93714904f6058625ff2ff7197a339ba0e9f77177c66`；聚焦归档=`archive-meiflow-183730-183745.txt`，`45399` bytes/`515`行，SHA-256=`16f863d0643d95855382f2f3a7e3db96f39094d2589d975a8f5027ee107cb60d`。完整七点对账和class ABI均成立，无王者/SpringBoard crash、watchdog或jetsam；174接替下一不确定性。

### D0.X `0.8.8-172` 图标启动 MainTransition/front-display 取证会合

- **171微信验收**：`source-release-first-v171(providerCreated=0)`后约1.87秒，同一微信Scene/handle/process连续两次release sample成立；再stage Presenter，`393×852` client/Host、live binding、Mini input与Floating commit全部通过。前台微信→同一微信小窗的170 Lease时序回归已由日志闭合。
- **171系统控制**：正常图标启动王者时，Main `FBSDisplayLayout`由`393×852/portrait/Home primary`整体切换到`852×393/landscapeRight/王者 primary`；Panda冷Direct则server Scene/Host=`852×393`而client=`393×852/orientation=1`，约13.04秒后timeout，Main Display保持portrait。raw与完整裁决见[`evidence/171_LIVE_VALIDATION_AND_PROBE_GAP.md`](evidence/171_LIVE_VALIDATION_AND_PROBE_GAP.md)。
- **171 Probe缺口**：`workspace-orientation-route/class/sample-v171`均为0；桌面图标启动绕过三个Workspace open-request hook。Probe getter实现没有失败或异常，触发入口错误。
- **172触发修正**：复用现有`MFSystemMainTransitionPrepareDidObserveNotification`，不改变AppSwitcher active-state分类；通知附带系统description已有的`fromOrientation/toOrientation`，避免同帧resolver先更新造成漏判。再与`MFSceneTaskLifecycleBridge.frontDisplayDidChangeObserver`解析出的exact frontmost bundle会合。纯C门要求exact/main/home→application/target landscape/prepare portrait/non-duplicate和`0...2s`间隔。准入后复用七点采样，并显式读取`uiPresentationManager/defaultPresentationContext/resizesHostedContext/stopsHitTestTransformAccumulation/presentedLayerTypes/hostTransformer/layerPresentationOverrides`。
- **安全边界**：只在SpringBoard执行；无App侧新代码、无`UIScreen.mainScreen`、无KVC/description、无setter、无Scene/layout/presentation mutation、无第二Scene、无pixel rotation、无Presenter refresh。微信与四方向生产路由不依赖Probe结果。
- **离线验证**：`git diff --check`与完整`tests/run.sh`通过。测试日志=`/private/tmp/meiflow-088172-tests.log`，`49690` bytes/`221`行，SHA-256=`400a50e92b6193b271e06f99e6fd2076698666ffab42086dbf05345bf5cf1e24`。Final构建日志=`/private/tmp/meiflow-088172-build.log`，`10601` bytes/`125`行，SHA-256=`cb20b17078260c0023b8ed1d981c831d10b6255276f7337b9eefa98d0220e20a`。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-172_iphoneos-arm64e.deb`，`724096` bytes，SHA-256=`d7f4dd253e1dad2aa27a3873969cbead0f8d3600967d2627a5f2361352469251`；control=`0.8.8-172/iphoneos-arm64e/Installed-Size 2488`；主/Prefs UUID=`D1E87713-BEAF-337F-8995-3D01137CCDF2` / `8F017710-4F84-3D25-80E1-BAED7636A291`，均为arm64e、minOS17.1/SDK26.2；六份plist通过，无dSYM/map/debug；审计目录=`/private/tmp/meiflow-088172-final-audit.D8NfoQ`。
- **状态**：正常全屏控制路径和canonical Scene几何已取到，但大JSON日志合同失败；172不再作为当前取证包，由173紧凑日志接替。172没有修改Panda竖横业务行为。

### D0.W `0.8.8-171` 横屏client权威取证与前台微信source-release-first修复

- **170竖横直接证据**：冷王者正确识别`mask=24/preferred=3/crossAspect=1`，server/parameter/首代Host均为`852×393`，Shell=`380×199.282`；App client却保持`orientation=1/bounds=393×852`并在12.881秒后timeout。热复用又证明server/parameter已为`orientation=3/frame=852×393/angle=90/map resolver canonical`，但Host/client bounds仍为`393×852`，再次timeout。两轮PID/Scene/layer均存活，无Crash/Jetsam/watchdog。完整分析见[`evidence/170_PORTRAIT_LANDSCAPE_ANALYSIS.md`](evidence/170_PORTRAIT_LANDSCAPE_ANALYSIS.md)。
- **171只读取证**：新增独立`MFSceneOrientationAuthorityProbe`，只在竖屏Workspace正常打开声明为横屏的App时准入。同步记录Workspace request/options/activation/origin/result的exact零参数getter值和method encoding，再于returned后`0/0.05/0.25/0.5/1/2/4s`读取同一Scene/handle/process、server settings、lifecycle、main display和App Bridge bounds。探针固定`observerOnly=1/setterInvoked=0/scene/layout/presentationMutationInvoked=0`；不使用App侧`UIScreen`、KVC、description、geometry request、第二Scene、pixel rotation或业务fallback。
- **微信根因与修复**：170在前台微信→微信小窗时选择DirectSystemScene，但SurfaceLease source为WorkspaceFull/Prepared；Provider和reveal早于Home source release，commit必然拒绝。Core新增`MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease`：无source Direct立即stage；有source ExactOwnerHandoff允许make-before-break；有source Direct固定先进入`WaitingWorkspaceRelease`，两次exact lifecycle release sample后才沿现有Provider打开同一Scene。未扩大portrait exact-handoff capability。
- **离线验证**：`git diff --check`与完整`tests/run.sh`通过。测试日志=`/private/tmp/meiflow-088171-tests.log`，`49690` bytes/`221`行，SHA-256=`40b2f562ea74bc51fbc90cfda535f42544d1e546f7353c0b1d17ddffdecbc254`。Final构建日志=`/private/tmp/meiflow-088171-preflight-build.log`，`10505` bytes/`124`行，SHA-256=`35e69736fdd8b5e69109c1746ac1848b375f7ef2216de93b34855dc2b83991fe`。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-171_iphoneos-arm64e.deb`，`721478` bytes，SHA-256=`1263e852b4ef948cdb4d7870ecbd623d5fe02d44ba62881c46471a36face4d11`；control=`0.8.8-171/iphoneos-arm64e/Installed-Size 2488`；主/Prefs UUID=`5F28511F-0544-3D1E-9D33-2A19129E77AE` / `F274AB07-24CD-3EFF-91F0-DE308311EE35`，均为arm64e、minOS17.1/SDK26.2；六份plist通过，无dSYM/map/debug；审计目录=`/private/tmp/meiflow-088171-final-audit.9R4ZFa`。
- **状态**：微信功能日志已通过；正常全屏和Panda Direct对照已闭合Main Display/Layout差异。171自定义Probe入口0命中，取证未完成并由172接替。

### D0.V `0.8.8-170` source-less DirectSystemScene staging 准入修复

- **169真机证据**：微信意图于`16:23:43.942394`提交，`43.944924`已选择`direct-system-scene/workspaceActivation=0`；`43.945058`立即以`floating-open-precondition-failed`回滚。abort记录`leaseOwner=0/leaseTarget=1/leasePhase=3/generation=1`，无Placeholder、Provider、host、App启动、崩溃或watchdog事件。raw=`/private/tmp/meiflow-088169-live.0ltFL8/idevicesyslog-full.txt`，`47623836` bytes/`291917`行，SHA-256=`97db5654736d3e39cf4b96e7ce32151c1cd0d0c94d10b2285c4f08e3d274d15e`。
- **代码根因**：SurfaceLease明确把无live source的首次转移直接置为`SourceReleased`，避免伪造release；169的`continueOpening...`却只接受`Prepared`。这是把exact owner handoff条件误用到新direct route，不是微信Surface渲染失败。
- **170窄修复**：Core新增`MFSmallWindowSurfaceLeaseCanStageTarget`，只接受合法`Prepared | SourceReleased`和精确target；`Idle`、错误target、`TargetAcquired`重入与非法Lease继续拒绝。Service不再解释枚举细节，并新增`target-staging-admitted-v170`实机边界日志。完整分析见[`evidence/169_VERTICAL_VERTICAL_PRECONDITION_ANALYSIS.md`](evidence/169_VERTICAL_VERTICAL_PRECONDITION_ANALYSIS.md)。
- **离线验证**：`git diff --check`与完整`tests/run.sh`通过。测试日志=`/private/tmp/meiflow-088170-tests.log`，`49513` bytes/`220`行，SHA-256=`008429640023cf8c95ea1895442d48ddba045092d81804fee7e2867ef77c8bea`。Final构建日志=`/private/tmp/meiflow-088170-release-build.log`，`10409` bytes/`123`行，SHA-256=`f19e736d3a20923ccdc4789d883c3e8c61a9fbf48627c8df5e537fdd286dce5b`。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-170_iphoneos-arm64e.deb`，`716788` bytes，SHA-256=`d6386b90ce04f6659755537d33f1e65fd955116adf41eb629b32b11973f5699b`；control=`0.8.8-170/iphoneos-arm64e/Installed-Size 2472`；主/Prefs UUID=`C5FA2073-08E7-3CDB-A446-C07C8E32DC90` / `C8853C4F-00D8-3F20-B3E0-8AAC51E7B786`，均为arm64e、minOS17.1/SDK26.2；六份plist通过，无dSYM/map/debug；审计目录=`/private/tmp/meiflow-088170-final-audit.aIvJwQ`。
- **状态**：竖竖冷启动已由日志与用户肉眼确认正常：真实微信`393×852` client/Host、live binding、input contract和Floating commit成立。竖横冷/热已失败并由171取证接替；前台微信→微信小窗的独立Lease时序bug由171修复。

### D0.U `0.8.8-169` 原生Scene路由与全项目架构重整

- **168直接证据**：冷微信`13:43:16.164`分类后进入`coverObscuresWorkspace=1`，`19.368`已获得exact `393×852` Scene，但`22.390`因`exact Scene handoff was not published before timeout`失败；后台热微信`25.736`重试后同样在`29.234`失败。录屏中的竖长内容是Startup representation而非实时微信Surface。横屏王者于`33.043`存在`session-ready/published`，证明原handoff gate只覆盖已验证的横屏条件。旧72与168源码对照又证明168在`obscuresWorkspace=YES`时把`passThroughBackgroundView`设为nil，直接造成整屏透明根视图吞输入。
- **路由修复**：新增纯C`MFSmallWindowOpenRoutePolicy`。Home/下层App需要继续真实交互时固定走`DirectSystemScene`；目标本身已是当前全屏且exact landscape handoff能力成立时才走`ExactOwnerHandoff`。删除无人调用的Workspace cold/warm activation状态机与`MFStartupUnderlayShield`，不再以snapshot模拟Home。
- **启动视觉**：`MFStartupPlaceholderProvider`只生成局部内容，`MFStartupPlaceholderController`独占窗口/几何/AppSwitcher抑制/移除。透明根始终pass-through，卡片不可交互；移除不再额外等待0.24秒。Lightweight与左右Mini继续共用`MFSmallWindowStartupRoleGeometry`。
- **SmallWindow结构**：源码按`Core/Geometry/Scene/Presentation/Interaction/Service`整理；通用Shell改名`MFSmallWindowShellPresenter`，会执行owner mutation的类型改名`MFSceneOwnerHandoffController`，TaskBridge改名`MFSceneTaskLifecycleBridge`，Provider改名`MFIOS17SceneSessionProvider`。Service切片按Lifecycle/Router/Open/Failure/Handoff/Role/Lock/Placeholder/Readiness/Close/Reporting命名。
- **QuickReply结构**：新增`MFQuickReplyPlatform`统一微信/QQ/抖音bundle映射与adapter生命周期。公共Runtime只负责值模型/发布管道；QQ、抖音分别保留`MFQQQuickReplyAdapter*`与`MFDouyinQuickReplyAdapter*`，微信继续独立组件；不存在QQDouyin联合命名或跨平台私有ABI复用。
- **Runtime与IPC**：低层port改名`MFInterprocessBridgeCore`并成为内部实现。Barrage/Scene/Keyboard/Conversation diagnostic分别只能通过`MFBarrageEventBridge`、`MFSceneStateBridge`、`MFKeyboardStateBridge`、`MFConversationDiagnosticBridge`调用。`Tweak.xm`从约595行收敛为282行，键盘客户端状态迁入`MFKeyboardClientRuntime`。
- **离线验证**：`git diff --check`和完整`tests/run.sh`通过。测试日志=`/private/tmp/meiflow-088169-tests.log`，`49639` bytes/`220`行，SHA-256=`43510fb51ee0c4b9cc28ab2f5d248d73a51ed380cb33c86e7b40d442e54d9062`。Final RootHide arm64e构建日志=`/private/tmp/meiflow-088169-build.log`，`10409` bytes/`123`行，SHA-256=`e318ee208b93fc239501c8e29b11dae5e94a8703130c5f9fc288909deaa9ddf0`。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-169_iphoneos-arm64e.deb`，`716532` bytes，SHA-256=`a343a6e4cca8f4b11f036ee8f65ddc54622425dc38376ad595ce05ca8c17af4d`；control=`0.8.8-169/iphoneos-arm64e/Installed-Size 2472`；主/Prefs UUID=`1A0234EE-4D7E-3D9A-8A26-C27E8DE6AF32` / `51B6118B-E58D-3289-BBF2-9603E0C59B79`，均为arm64e、minOS17.1/SDK26.2；六份plist通过，无dSYM/map/debug；审计目录=`/private/tmp/meiflow-088169-final-audit.P2HIUk`。
- **状态**：169竖竖实机已失败并由170接替。失败只否定Service的`Prepared`-only target-staging gate；169完成的目录/职责解耦、DirectSystemScene路由选择和局部Placeholder边界继续保留。其余四方向、Mini、Dock、关闭和再次唤醒仍不得写成已验证。

### D0.T `0.8.8-168` 完整Home underlay + 局部Lightweight/Mini启动卡（已否定）

- **旧版代码裁决**：旧目录HEAD=`2b07c4a`、相邻tag=`0.8.8-72`。其`showStartupCover`虽创建全屏Window，但window/root均clear并pass-through，只添加局部launch card；非全屏/非retained请求直接`exactSceneOnly:NO`进入Provider。Provider自行构造SBDeviceApplicationSceneEntity/handle/workspace transition inputs，调用FBProcessManager、FBSceneManager和FBUpdateSceneTransaction，因此真实Home始终在局部卡外可见。该视觉对竖竖友好，但129冷横屏已证明direct factory不做系统方向协商；不恢复生产。
- **168 underlay shield**：新增`MFStartupUnderlayShield`。它从真实`UIWindowScene.windows`解析当前key underlay，按windowLevel与原index升序组合该window及以下snapshot；不要求root controller，以覆盖独立低层壁纸窗口。每个候选单独输出class/token/level/frame/key/selected/snapshot，固定`privateClassMatched=0/privateSelectorInvoked=0`。shield背景clear，无`UIColor.blackColor`、无`SBWallpaper*`、无`UICreateScreenImage`；Home snapshot缺失时在Workspace open前拒绝，禁止black/fullscreen fallback。exact source release后只移除shield，局部卡保持到live reveal。
- **四组合与Mini**：新增纯C`MFSmallWindowStartupRoleGeometry`。输入仅为统一`MFSmallWindowPresentationGeometry`和role，输出content/shell visual frame、content center、role scale；覆盖Lightweight、MiniLeft、MiniRight。测试矩阵为portrait display/portrait target、portrait/landscape、landscape/portrait、landscape/landscape，每格验证三role内容比例和左右锚点。初始Mini先执行Coordinator minimize到最终anchor，再reconcile局部卡；Lightweight沿用全局center/scale。
- **方案四未来研究**：目标是已有后台Scene不经WorkspaceFull直接建立正确live Floating owner，从而完全不需要underlay shield。研究准入必须逐项证明background exact identity、目标方向client window、current live CALayerHost/context、target owner、输入与system background close；当前生产继续拒绝`exactSceneOnly:NO`、direct factory和legacy background presenter，不建立竖竖特判。
- **本地候选与真机裁决**：完整`tests/run.sh`、`git diff --check`和Final arm64e构建曾通过。包=`packages/com.xcode.meiflow_0.8.8-168_iphoneos-arm64e.deb`，`725592` bytes，SHA-256=`6f1648b34391a6f8139d3a83953f8d33d9597e323854f1ed9642dd0fe64e62bd`；主/Prefs UUID=`BDE3C3F6-2405-33A3-AE4A-513BC9B5C7A3` / `FF45AC52-4FAE-3DD8-B60B-CABADE32955E`。真机随后确认小窗外输入被cover阻断，微信只显示启动卡且handoff timeout，因此168已否定，不再作为候选。

### D0.S `0.8.8-167` 白条立即关闭、显式系统后台与后台热激活Handoff

- **166通过项**：录屏对应冷启动于`11:51:13.931`进入Workspace，`15.475`Handoff Session ready，`15.537`已`nativeSurfaceReady=1`、host=`852×393`，`15.973`exact source release，`16.220`Floating commit。内容正向、完整、持续live；用户又确认“结束后台后手动全屏进入王者，再执行小窗正常”。因此方向、几何、全屏/冷primary Handoff不改。
- **关闭负证据**：白条`11:51:29.550`命中，ExecutionLease于`29.554`结束、Presenter于`29.558`release-to-nil；系统却继续持有`FBWorkspace (ForegroundFocal)`并广泛发布`running-active-Visible`。自然等待在`31.596`以`elapsed=2.038/exactIdentity=1/workspaceReleased=0`超时，Shell到`31.599`才detach；录屏约四个0.5秒采样帧均为空黑卡。自然后台假设正式否定。
- **特定热启动负证据**：关闭未发布retained provenance。`11:53:15.698`再次点击被分为`existing-background-exact`，legacy host/client均为`393×852`，`nativeSurfaceReady=0/refreshAttempted=0`，`28.295`超时；等待中的第二次点击由latest-wins保存，重放时系统已是WorkspaceFull，Handoff waiter未在transition窗口获得publish，最终`restoreFullscreen=1`。这不是通用热启动退化，而是关闭后/后台直开路径bug。
- **167结构**：新增`MFSceneSystemBackgroundTransition`，独占exact Scene settings更新与最长1.5秒completion验证；Handoff和legacy HostedSession共用。生产不再等待natural background。Coordinator在调用后台事务前同步detach host/Shell并清空视觉状态；后台失败terminal fail-closed，不恢复黑壳、不发布retained provenance。
- **后台热激活**：`exactRetainedBackgroundTask`和`exactExistingBackgroundTask`不再创建`MFExactExistingSceneSessionAdapter`。两者统一进入现有系统Workspace activation，标记`warm-existing-scene-v167`；同一Scene/process目标方向ready后先注册Handoff，再请求Home。旧exact-existing入口从公开头和Service生产代码删除，私有ABI实现只留evidence-only对照。
- **遮罩边界**：当前black root加单key-window snapshot会遗漏独立壁纸层；不能改透明暴露中间全屏App。167枚举最多16个同Scene underlay windows，记录class/level/frame/key/root/eligibility和实际selected snapshot source，固定`wallpaperClassGuessed=0/multiWindowSnapshotInvoked=0`，只取证不改视觉合同。
- **证据**：raw=`/private/tmp/meiflow-088166-live.bcEQsW/idevicesyslog-full.txt`，`289859284` bytes/`1822437`行，SHA-256=`70799881ae1b74636f34f074aae7f9ce7b0d6e796c84509269f223a0fd32a31c`；决定性58行=`decision-v166.txt`，SHA-256=`00616715edbf337cfde00426e44241d9f25f7b68c58dc12032eae377f319e3a0`。录屏SHA-256=`7c0af05f99bfaee5048b824f2db5800d23e206f85dcd974a3f38ecb939f78609`；0.5秒contact sheet SHA-256=`0a223011773dc40e18c838a546659b20ba496ab40c3af9dd4671e154aeebdd84`。
- **本地候选**：完整`tests/run.sh`、`git diff --check`和Final arm64e构建通过。包=`packages/com.xcode.meiflow_0.8.8-167_iphoneos-arm64e.deb`，`722608` bytes，SHA-256=`d2156f8bf5ab8a300603ef59f5e164a978f44746b1e8dffabd31dcd4c55b65f8`；主/Prefs UUID=`ED19596D-8064-3E14-971B-DFADF40C1DDC` / `2F03F815-D7C4-3158-93F4-85FD39780EA2`。control=`0.8.8-167/iphoneos-arm64e/Installed-Size 2468`，两二进制均arm64e、minOS17.1/SDK26.2；六份plist通过，无dSYM/map/debug，审计目录=`/private/tmp/meiflow-088167-final-audit.efPaHr`。测试日志219行/SHA-256=`6e994a135a83cdb5c0738fa95e7468fc09155cec6974b24b66fdda6b5e3fc856`；构建日志114行/SHA-256=`723b5f9d40b834a3a57d0b6b79408744bf2a03c5aa9032a18d0b6347da7f8045`。待真机验证白条视觉立即消失、`background-committed-v167`、关闭后Panda热复用，以及underlay候选窗口。

### D0.R `0.8.8-166` 冷启动同Scene Handoff与白条关闭合同

- **冷启动身份已闭合**：旧PID 22295于`11:14:13.547`由App Switcher明确以`0xDEADFA11`结束；录屏对应的新PID 22307于`11:14:40.311`由系统`submitAndStart`创建，`11:14:40.328`注册唯一新Scene（`fromRemnant=0`）。`11:14:41.336` exact Scene ready，bridge=`852×393`、`boundsMatch=1`、同一process且无第二Scene。因此该轮是真冷启动，不是后台残留或App未启动。
- **黑卡边界已闭合**：`11:14:42.438–42.477` legacy exact owner transaction把server Scene从`393×852`更新为`852×393`，Scene/handle/process始终一致；`11:14:42.508`随后取得的presentationView host仍为`393×852`。`11:14:42.561`至`11:14:54.969`App client window也一直为`393×852`，旧opening refresh却以client window已经匹配目标方向作为触发前提，故`refreshAttempted=0`并最终`client-native-orientation-surface-timeout`。录屏约3–15秒只显示黑色横卡，和该12秒等待精确对时。
- **166窄修复**：冷Scene第一次以目标方向ready后，将OpenTransaction推进到`PreparingPresenter`，先创建Handoff Provider/Coordinator并注册exact Scene waiter，再请求Home。source release只消费`sourceOwnerReleaseObserved`，target先Acquire、source后Release、最后Commit；冷启动不再调用legacy exact presenter重建。显式`activeOpenUsesSceneSurfaceHandoff`区分这条路径，后台唯一Scene复用不受影响。
- **白条合同**：165白条双击已稳定进入关闭流程，但Coordinator因HostedSession未实现`preserveApplicationTaskWithCompletion:`直接拒绝。166实现该selector：释放Container、PresentationLease和ExecutionLease后，仅对同一Scene/handle/process做最长2秒的系统后台生命周期读回；成功必须同时发布`systemBackgroundReadback/systemLifecycleReadback/exactIdentityPreserved=1`，不启用 recurring owner poll。真机若不能自然进入系统后台则fail-closed，不发布retained provenance。
- **证据文件**：cold raw=`/private/tmp/meiflow-088165-cold-live.ExuNLv/idevicesyslog-full.txt`，`161382015` bytes/`1005167`行，SHA-256=`db77f55f17f551e7c189f17b663466e83c71f5a27a9b6f2a78a67f347c585361`；focused=`focused-cold-v165.txt`，`44804`行，SHA-256=`cde7b683c6850a3d8482c2993c00056f9e4ff3decfe980a794ddbfbabe5a15ac`。录屏=`533b0ddefe5ab9c17d386b5007e377e1.mp4`，592×1280/19.480884秒/`1505738` bytes，SHA-256=`6f85e6e61a5e77a6d032d976c6f4643ed51657d9bba1c1970bd1d3355ded763d`；1.5秒contact sheet SHA-256=`13bfe237c739575caa738b58a4e05bf66790ea6792f7c1a5964e8f25505014f1`。
- **本地候选**：完整`tests/run.sh`、`git diff --check`与Final arm64e构建通过。包=`packages/com.xcode.meiflow_0.8.8-166_iphoneos-arm64e.deb`，`724412` bytes，SHA-256=`9f44d71312e6ebb242b51d95400aaadaac86e588c9a66e678a5cc2243e81a327`；主/Prefs UUID=`7316E574-B812-332F-AA31-E3D3FBC96383` / `209CA3A8-255D-3D97-A067-74C1547FC52F`。control=`0.8.8-166/iphoneos-arm64e/Installed-Size 2488`，两二进制均arm64e、minOS17.1/SDK26.2；六份plist通过，无dSYM/map/debug，审计目录=`/private/tmp/meiflow-088166-final-audit.FlrrXE`。测试日志=`/private/tmp/meiflow-088166-tests.log`，219行，SHA-256=`a88b449ba24d42e0a7cba0e715b1f226aca7bfb0f673667d95f0eb30f14e0d77`。待真机只验两项：冷启动横屏App首次打开必须直接出live内容；双击白条必须关闭小窗且保留同一App后台任务。

### D0.Q `0.8.8-165` exact source release 与外层方向归一化

- 164实机中Observer于`10:43:19.035`明确`source-owner-release-observed=1`，但Home poll继续等待至`10:43:23.349`超时；原因是旧`workspaceFullReleased`要求Scene进入background，而TaskBridge正在有意保持exact Scene active。165由Handoff保存exact release，HostedSession暴露只读状态，make-before-break poll只消费`exact-handoff-owner-setter`；legacy路径仍保留原lifecycle合同。超时时make-before-break不再伪造`ReleaseSource`。
- 录屏约10–12秒帧明确显示小窗内容逆时针旋转90°；Presenter日志为`rootBounds=852×393/rootFrame=393×852/rootTransform=[0,1,-1,0]`，内部CALayerHost为identity。165不写系统presentationView.transform；Container建立`393×852`嵌套wrapper并使用`CGAffineTransformInvert(observedTransform)`，只接受identity或精确quarter-turn，其他变换fail-closed。Shell继续只缩放最外层Container。
- 164原始日志=`/private/tmp/meiflow-088164-live.vq1oQm/idevicesyslog-full.txt`，`140153722` bytes/`886706`行，SHA-256=`0877b4333f4230e2a53b8e17b33110490a5f108781b186c905ede581984c3507`；决定性片段=`decision-v164.txt`，`19856` bytes/33行，SHA-256=`18b64c94c2e0824328180dadb39003ebec3444b21125ecf279d234335d4ed87f`。录屏SHA-256=`0b1c162ff10454bd123c1d7672be794701211f42cdd455868d0b14d2866182f9`；2秒contact sheet=`/private/tmp/meiflow-088164-video.4VZVkR/contact-2s.png`，SHA-256=`053e5877ce77551ba73c4434cad0588a18608d91fd67259c1c2062731a9208de`。
- 完整测试和Final arm64e构建通过。包=`packages/com.xcode.meiflow_0.8.8-165_iphoneos-arm64e.deb`，`722516` bytes，SHA-256=`bb6171301f4a82a3e62808cfd356130b4c4de03b85ad27dd51da3f989c495f97`；主/Prefs UUID=`68C5310B-2712-3535-9C79-35CA53F6C6C9` / `F0A7E8DE-BAE0-3029-B2AF-C95F75899FBC`。control=`0.8.8-165/iphoneos-arm64e/Installed-Size 2488`，minOS17.1/SDK26.2，六份plist通过，无dSYM/map/debug；审计目录=`/private/tmp/meiflow-088165-final-audit.BoaRxX`。测试日志SHA-256=`5e1d0e8be8d534acabf58359968d81a679e59ced530ca16e60720572545366e8`，构建日志SHA-256=`939618f91a5843a9e9e2e18eee32c3628302e506c64716fe04e130312dfdae1e`。真机已两次完成前台full→Floating commit，内容正向、左右黑色裁切消失；白条关闭缺selector与冷启动stale host由166接替。

### D0.P `0.8.8-164` TargetAcquired等待与claimed Handoff所有权修复

- 163真机在新owner后约75.7ms已`liveBinding=1/nativeSurfaceReady=1/Shell revealed`，但source owner约547.7ms才释放；旧Reporting在租约phase=`TargetAcquired`时立即`surface-lease-commit-failed`并主动恢复全屏。
- `MFSmallWindowSurfaceLeaseCommitDisposition`把状态分类为Reject/WaitForSourceRelease/Commit；前台make-before-break仅在`TargetAcquired`等待，`SourceReleased`才调用`CommitTarget`，非法状态仍fail-closed。等待沿用现有8/12秒Surface watchdog和5秒Home owner poll，不新增永久timer。
- claimed且未关闭的`MFSceneSurfaceHandoff`是唯一cleanup authority；`maybeCreateRetainedLayerTarget...`与`maybeCreateInactiveLayerPresenter...`在同步入口及next-turn创建前都必须skip，固定`sceneProtectionEnded=0/presenterInvalidated=0`。
- 完整`tests/run.sh`、`git diff --check`和Final arm64e构建通过。包=`packages/com.xcode.meiflow_0.8.8-164_iphoneos-arm64e.deb`，`721372` bytes，SHA-256=`e3351cbd2cc93c90234431a780114aa7c37c94bc6ccc08180a1b541459afaf73`；主/Prefs UUID=`BD2932FF-C1BB-3056-BB8E-8472CB24CD81` / `CD6F6251-1438-359B-819E-4392FFB3F3A4`。control=`0.8.8-164/iphoneos-arm64e/Installed-Size 2484`，主二进制minOS17.1/SDK26.2，六份plist通过，无dSYM/map/debug；审计目录=`/private/tmp/meiflow-088164-final-audit.LLRLRp`。测试日志=`/private/tmp/meiflow-088164-tests.log`，`49768` bytes/219行，SHA-256=`cc8ab6154ea381ca6d2c052e5beda0a7ead348a1e4b83e20fed5b2ccd3e68b3a`；构建日志=`/private/tmp/meiflow-088164-build.log`，`9097` bytes/113行，SHA-256=`b90b4ea40487624002b195385100c213b08ef87bac8d720c6d4ec2a1044dc197`。真机Floating commit、持续出帧、交互与关闭待验收。

### D0.O `0.8.8-163` 前台全屏 Scene make-before-break 接入

- 只接入162已证明的前台全屏App→Home路径；后台热启动、冷启动、Mini、头像Dock和完整四方向矩阵不扩大宣称。
- Service先创建`MFSceneSurfaceHandoffSessionProvider` waiter，再请求Home；Observer在exact source Scene没有waiter时于target创建前拒绝，普通系统/App回桌面不执行owner mutation。
- `MFSmallWindowSurfaceLease`新增`TargetAcquired`，顺序固定为`Prepared→TargetAcquired→SourceReleased→Commit`；失败按原source是否已释放决定保留或fail-closed。
- 原生`presentationView`放入`MFSceneSurfaceContainerView`，Shell继续缩放容器，生产源码禁止给系统View赋transform。
- 关闭顺序为Shell分离→ExecutionLease结束→PresentationLease deactivate/invalidate；旧155 active `#if 0`块删除，ABI、contextID、Host和exact identity验证保留。
- 本地`git diff --check`和完整`tests/run.sh`通过；Final arm64e包身份在构建完成后补充。真机Surface、触摸、关闭和SpringBoard稳定性待验收。
- Final包=`packages/com.xcode.meiflow_0.8.8-163_iphoneos-arm64e.deb`，`720790` bytes，SHA-256=`0aef224eeb74743638980c75e71ddcba7e785bead660d6aa955f7cdd17e645f5`；主/Prefs UUID=`C815BED1-2AC7-32A6-9EB3-3F463B28DDF7` / `E1E686ED-A78F-3F9A-AB0A-673D31CB8F61`，均为arm64e，主二进制minOS 17.1/SDK 26.2。control=`0.8.8-163/iphoneos-arm64e/Installed-Size 2484`；六份plist通过，只读展开目录=`/private/tmp/meiflow-088163-final-audit.WZ55Jm`，无dSYM/map/debug。测试日志=`/private/tmp/meiflow-088163-tests.log`，`49894` bytes/`219`行，SHA-256=`92643d3615501443c257d686350b3d12c89e665ac4a36656aa079179056ee50c`；Final构建日志=`/private/tmp/meiflow-088163-build.log`，`9097` bytes/`113`行，SHA-256=`01b5a997b6feddaf5fb82d3bec3e02c73f5d1acb5724200d61e4859b6848c1fd`。

### D0.N `0.8.8-162` 统一原生小窗架构（canonical fresh presenter evidence）

- **已完成源码**：`MFSmallWindowNativeSceneGeometry` 把目标 App 原生 aspect 真正应用到 Scene frame；
  `MFSmallWindowPresentationGeometry` 为竖→竖、竖→横、横→竖、横→横提供一个严格 aspect-fit
  内核，旧三几何入口只做职责适配。Lightweight/Mini/EdgeHidden 共享 geometry snapshot 和 UIKit
  display basis，所有 Shell role scale 经过同一 helper；稳定 Mini/EdgeHidden 响应 display 变化，
  拖动/transition/freeze 才延迟。126 CrossAspectBootstrap Transaction、Context 状态、Service 路由和
  测试均已删除。前台状态改为 App/Scene/window/方向事件驱动，相同语义不 IPC。
- **保持不变的业务合同**：一个 bundle 一个 exact Scene/handle/process；Coordinator/Registry/
  SurfaceLease 状态机；QuickReply adapter/activation；头像 Dock 投影；Surface ready 后 reveal；关闭
  presenter 并提交 exact Scene system background，保留任务，不 kill App。
- **135 离线证据**：四场景 native Scene/presentation geometry 纯 C 测试、全部既有源边界/状态/owner/
  QuickReply/报告测试通过；RootHide arm64e `FINALPACKAGE=1` 构建成功。上述只证明源码/包可构建，
  不证明私有 Scene、触摸、键盘或真机生命周期。
- **128 实机断点**：竖→横王者与横→横 `com.tencent.jkchess` 均发布 `landscape=yes/bounds=852x393`
  但 `interfaceOrientation=1`，旧 `ready=windowGeometryReady && orientationMatches` 令 shell staged 到
  12 秒后 `client-native-orientation-surface-timeout`；横→竖微信已到 `nativeSurfaceReady=1` 并 reveal，
  但 `doubleTapFrame=inf/bottomDoubleTapBelowContent=0` 令稳定合同 14ms 内 fail-close。三者均非 App
  crash。竖竖关闭读到 `foreground=0/backgrounded=1` 后仍同步 rejected，系统约 120ms 后实际完成
  Logical Deactivate，证明请求 readback 与完成 readback 必须分层。
- **129 窄修复**：`MFSmallWindowClientGeometryWitness` 以 exact active target-window bounds 为几何权威；
  Bridge 事件立即唤醒一代 admission，watchdog 退避；白条 hit frame 在 Shell local chrome 构建后一次
  映射到 overlay，横屏工作区物理边为右侧；keepalive 在 settings/process/content/retained identity
  全部完成后回调；Dock offset 与重复 staged geometry 不再触发高频日志。
- **128 四场景证据身份**：full=`/private/tmp/meiflow-088128-unified-live.7ElI8m/idevicesyslog-full.txt`，
  `822574990` bytes / `4934889` 行，SHA-256=`f4f331f6dd46134f90ef06e64a2f996fd711fe22f2b7ab4d2dd76397f885e72b`；
  采集结束时间 `2026-08-24 19:27:30 +0800`。这份日志证明 128 断点，不证明 129 真机通过。
- **129 final 候选身份**：`packages/com.xcode.meiflow_0.8.8-129_iphoneos-arm64e.deb`，
  `652532` bytes，构建时间=`2026-08-24 19:58:25 +0800`，SHA-256=
  `704e1cfd21a58de1430e3172b42f832a62172f2509cee667f78f970f4ee482fd`。主/Prefs UUID=
  `9FBDE0EE-A393-33EA-98CA-C78F20D32043` / `20FF0954-DE94-3392-894B-90A913625C27`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-129/iphoneos-arm64e/Installed-Size 2240/firmware
  >=17.1.1 && <17.1.2`，六个 payload plist lint 通过，不含 dSYM/object/debug 文件；只读审计目录=
  `/private/tmp/meiflow-088129-final-audit.HPM5fk`。本轮尚未安装、未重载、未做 129 实机验收。
- **129 首次/二次实机**：设备实际主/Prefs UUID与129包一致。首次竖→横王者从`10:23:31.089`
  点击到12秒deadline始终只提交`393x852`，回滚后约3.36秒才提交`852x393`；第二次同进程已预热，
  `10:28:03.991`点击、`10:28:04.287` reveal、`10:28:04.289`稳定提交，内容完整正向，证明129
  hot Scene/Presenter链正确，冷启动owner路径不完整。
- **TrollOpen 冷/热裁决**：新对照从`10:34:15.330`点击，系统`SBSceneLayoutWorkspaceTransaction`
  transitionContext包含唯一王者Scene，DisplayLayout明确`role=primary`；`10:34:17.974` Scene ready，
  `10:34:18.189`发布`landscapeRight/852x393`，冷态prioritized presenter标识为
  `SBDeviceApplicationSceneViewController/SBApplicationSceneView`。同Scene后台后`10:34:39.966`热激活，
  约65ms提交新layer/横屏状态，presenter标识改为Scene ID。TrollOpen二进制同时包含
  `SBMainWorkspace` open request、`UIScenePresentationManager/_UIScenePresenter`，证实其冷/热也分两段，
  不能把第三方实现误写成“冷态点击立即就是浮窗Presenter”。
- **130 系统冷启动接管**：生产owner resolution不再调用`exactSceneOnly:NO`。点击先建立高层、有界、
  独占输入的transition cover，再从后台队列调用正常Workspace open；只在exact target Scene、
  ForegroundFocal/content ready、当前启动代Bridge bounds匹配全部成立时，一次性把系统Scene/handle/
  process绑定进OpenTransaction，并建立`WorkspaceFull→MeiFlowFloating` lease。随后恢复Home或原下层App，
  连续确认Workspace owner释放，再由exact-existing adapter创建浮窗Presenter；cover保持到第一live layer
  reveal。任一失败恢复原underlay，禁止第二Scene、禁止direct cold fallback、禁止长期snapshot内容。
- **129/TrollOpen 对照证据身份**：full=`/private/tmp/meiflow-088129-live.vgRI7x/idevicesyslog-full.txt`，
  `1764276206` bytes / `10649839`行，SHA-256=
  `45b9ad7ac35b79a1ee7d8a6acc0a5d3bcf095b2290caa1eec3c68d35f50c4541`，采集结束时间
  `2026-08-25 10:43:57 +0800`。它同时包含129首次/二次与隔离后的TrollOpen冷/热对照；不证明130。
- **130 final 候选身份**：`packages/com.xcode.meiflow_0.8.8-130_iphoneos-arm64e.deb`，
  `658324` bytes，构建时间=`2026-08-25 11:24:18 +0800`，SHA-256=
  `9e7028ef41572774c9aaca66b61fc5fb8cf8b3d72e8f137a8045173ac99f03f3`。主/Prefs UUID=
  `E1CA3056-1668-3B40-912B-C3E9A64DF129` / `BA4BE57F-593E-3478-A41C-7F4E10956433`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-130/iphoneos-arm64e/Installed-Size 2256/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，不含dSYM/object/debug文件；只读审计目录=
  `/private/tmp/meiflow-088130-final-audit.GP8L8D`。后续设备已安装并核对实际 UUID 与该包一致。
- **130 真机根因证据**：首次干净点击在 `11:31:15.504` 由正常 Workspace 启动王者 PID `12193`、
  Scene `sceneID:com.tencent.smoba-default`；`11:31:16.880` 系统已提交 `landscapeRight/852x393`。
  `11:31:17.469` Home 恢复时 DisplayLayout 同时列出 Home 与同一王者 Scene，但目标 frame 已回退为
  `393x852`；`11:31:18.050` 后复用的仍是同一 PID/Scene/handle，`11:31:18.157` Presenter host
  也是 `393x852`，所以不是“App 没启动”、第二 Scene、TrollOpen 竞争或进程崩溃。约12秒后由
  `client-native-orientation-surface-timeout` fail-close。录屏同时证明全屏 cover 能遮住目标 App，
  但其单窗口 snapshot 不完整，Home 恢复后仍长时间留下黑色整屏背景。
- **130 证据身份**：raw=`/private/tmp/meiflow-088130-live.nP460c/idevicesyslog-full.txt`，
  `284070934` bytes，SHA-256=`e23fea92645e2f7e31b1b160eea21deba3563da7e1fe4d1e7eeecf3009c183be`；
  录屏=`9fa4bb3d466083b5930c1af82ea5d8fd.mp4`，`1615387` bytes，SHA-256=
  `c736c820eb244924176e80dd395b600a747a7cfde2349ef51ddcbcefe59f132d`。首轮后用户另有多次点击和
  AppSwitcher 操作；不得把后半段画面归因于首轮同一事务。
- **131 窄修复**：`MFSceneSessionCommitExactTargetGeometry` 只在 exact Scene/handle/process 已再次核对后，
  对该 Scene 的 `mutableSettings` 写入目标 frame/main display configuration，并调用同一 Scene 的
  `updateSettings:withTransitionContext:`；提交立即要求 setter readback、server Scene frame readback和
  identity不变。随后 `FBUpdateSceneTransaction` completion 与 foreground lifecycle poll 再检查同一
  target frame；只有 Scene frame 和新 Presenter `presentationView.bounds` 都等于目标原生尺寸才交给
  Shell。没有 pixel rotation、第二 Scene 或 direct-cold fallback。Home owner释放后整屏snapshot立即
  移除，只保留目标小卡直到第一张live layer，避免130的长时间黑色整屏遮罩。
- **131 取证面**：实时日志新增 `workspace-cold-launch-started-v131`、
  `workspace-cold-scene-ready-v131`、`workspace-owner-released-v131`、
  `exact-background-geometry-commit-v131`、`exact-hot-update-completion-v131`、
  `exact-hot-lifecycle-ready-v131` 与 `exact-presenter-host-geometry-v131`；每段输出 scalar target/
  Scene/host frame、Scene/handle/process identity和layer context。Presenter前任一几何不符直接记录
  rejected，不再等待12秒黑窗。
- **131 Final 候选身份**：`packages/com.xcode.meiflow_0.8.8-131_iphoneos-arm64e.deb`，
  `663884` bytes，构建时间=`2026-08-25 11:55:38 +0800`，SHA-256=
  `736207dfa70149b28f6aa43ed51532a7ea16ffa0017690278967903598d74f96`。主/Prefs UUID=
  `1AFF2378-03E5-39FE-9133-D52A8FCE3CC0` / `1224A53B-4083-3469-8163-23031854ADE0`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-131/iphoneos-arm64e/Installed-Size 2272/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过；只读审计目录=
  `/private/tmp/meiflow-088131-final-audit.j2CBPt`。后续设备已安装131，`dpkg-query`与v131日志标记均确认生效。
- **131 六次尝试裁决**：`12:05:21.365`首次冷启创建PID `12379`，用户后续结束该进程；
  `12:05:36.350`第二次冷启创建PID `12383`。其后`12:05:44.193`、`12:05:48.758`、
  `12:06:03.674`、`12:06:07.018`四次点击没有新的王者进程，始终是Scene
  `sceneID:com.tencent.smoba-default`、Scene token `0x281cd0240`、process token `0x87920e7b0`，但每次仍
  输出`workspace-cold-launch-started-v131`并先把同一Scene拉到系统全屏。源码diff确认130把129的
  `existing-not-foreground -> provider owner-chain`改成了所有非retained request一律Workspace；因此
  “热态重复全屏”是确定的路由回归，不是用户体感或App重复冷启。
- **129成功热链对照**：`10:28:03.991`点击后没有Workspace launch，`10:28:04.028`为
  `acquisition=owner-chain`，`10:28:04.030`直接开始`FBUpdateSceneTransaction`；`10:28:04.250`
  Presenter host=`852x393`，`10:28:04.289`稳定提交。这是“已有唯一系统后台Scene应直接走owner
  resume”的同设备正向证据，但不证明当前portrait background frame一定能由同一transaction修正。
- **131 geometry时序裁决**：六次均为target=`852x393`、before/immediate=`393x852`、
  `interfaceOrientation=3`、exact identity=1、layer不变。每次立即回读之后都紧接FrontBoard
  `Begin/End scene update synchronization`，间隔依次约`0.925/0.489/0.287/0.294/0.375/0.073ms`；
  131随后立刻fail-close，因此`exact-hot-update-completion`、lifecycle ready、Presenter host和stable
  commit全部为0次。该证据否定“调用返回即是服务端提交完成”；但131没有把contracts/setter/request
  scalars单独写入短日志，也没有同步后frame，故尚不能判断系统最终接受、延迟接受还是覆盖请求。
- **131证据身份**：raw=`/private/tmp/meiflow-088131-live.Y1qgfY/idevicesyslog-full.txt`，
  `198936219` bytes，SHA-256=`ccf431705e212c5c1da3f40498fc25fec291d9bbb21a063366085153b75132c5`；
  v131/failure focused=`meiflow-focused.txt`，`23015` bytes，SHA-256=
  `7ee28bca57b02cefeda348b7b8a9e02d8189126e1cae96a1518fd0863480c908`；owner focused=
  `ownership-focused.txt`，`26914` bytes，SHA-256=
  `90d3091bb176a01dddc7a93af0af137601fb16caaa8499a10efa86351432275b`。SpringBoard全程PID `12337`，
  无`0x8BADF00D`、SafeMode或目标App/SpringBoard crash证据。
- **132取证修正边界**：owner classification新增`exactExistingBackgroundTask`，只在唯一identity、完整
  lifecycle与`workspaceFullReleased`同时成立时选择`existing-background-exact`，直接使用expected
  Scene/handle/process的exact adapter；Scene absent/provider pending仍走正常Workspace，禁止direct cold
  factory。geometry改为request/completion分层：短日志输出mutable settings class、五个method types、
  contracts、frame setter、display readback、request issued、立即server frame；下一主队列turn再输出frame/
  layer/identity并开始owner transaction。之后completion/lifecycle/Presenter host继续要求`852x393`才提交。
- **132 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-132_iphoneos-arm64e.deb`，
  `665468` bytes，构建时间=`2026-08-25 12:25:19 +0800`，SHA-256=
  `b87fb45ff54595315762fb0a07c9d329f15e045111d20e2e4a9a7d9b73d8ff6c`。主/Prefs UUID=
  `788095DB-DFA0-3B03-BBBE-CB91DACAEAD7` / `4CEEE0A8-DEA1-3B17-BD1D-9930AE63F698`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-132/iphoneos-arm64e/Installed-Size 2272/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过；取证标记已进入Final dylib；只读审计目录=
  `/private/tmp/meiflow-088132-final-audit.hHwxNi`。后续设备已安装132，`dpkg-query`和v132标记确认生效。
- **132实机裁决**：两次底角手势均提交`com.tencent.smoba`，owner decision=`existing-background-exact`、
  Scene=`0x2830cdb00`、handle=`0x76e12e780`、process=`0x76ad1de30`、
  `workspaceLaunchRequired=0`；小窗点击后无新Workspace cold marker和无新王者进程，故热路由修复成立。
  但三次geometry request（含一次王者全屏起点）都明确`mutableSettings=""/contractsComplete=0/
  frameSetterReadback=0/requestIssued=0`，owner transaction、Presenter和stable commit均未执行。因此131
  后续FrontBoard sync不能再解释成frame request异步提交；direct background mutable-settings路线已否定。
- **132错误全屏回滚**：三次abort均`restoreFullscreen=1`。源码核对为open callback无条件传
  `restoreFullscreen:exactSceneOnly`；exact只证明Scene身份，不证明请求起始于WorkspaceFull。两次从Home/
  后台开始的请求失败后仍调用`MFOpenApplicationWithSystemWorkspace(com.tencent.smoba)`，所以恢复王者全屏
  是MeiFlow主动回滚，不是系统随机行为或Launcher选错bundle。
- **132证据身份**：raw=`/private/tmp/meiflow-088132-live.cdO0r3/idevicesyslog-full.txt`，
  `236168481` bytes，SHA-256=`a8d1e3d057e32e3bc51fb9b74ff37ddc0d1052814a8cf3291bb08c3b69011cd8`；
  focused=`meiflow-focused.txt`，`9276` bytes，SHA-256=
  `5da3c156688323faa1a0c690c0bb3be20fa8763ef713f163481cfa48689bba98`。SpringBoard全程PID`12522`，
  无watchdog/SafeMode/App或SpringBoard crash证据。
- **133实现边界**：删除`MFSceneSessionRequestExactTargetGeometry`及v132 request/next-turn标记；不调用
  background `scene.mutableSettings`。`MFSceneSessionBuildSceneInputs`继续用已验证的transition parameters
  mutable copy写入target frame/display；133新增`exact-owner-transaction-input-v133`，要求parameter settings
  frame/display、Scene/handle/process全部匹配后才立即开始与129成功链同型的`FBUpdateSceneTransaction`。
  completion、foreground lifecycle、Presenter host继续要求target-native frame，未放宽最终门。
  abort回滚改为`activeRequestStartedFromTargetFullscreen`，从Home/其他下层App开始的失败不再恢复目标全屏。
- **133 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-133_iphoneos-arm64e.deb`，
  `663990` bytes，构建时间=`2026-08-25 12:49:50 +0800`，SHA-256=
  `7609db0cd5e2cdc8591b57aabe8d5aabf03287b5064732516b108300106ce3ec`。主/Prefs UUID=
  `621A78AD-A284-3F6A-A205-77F9154FFB5F` / `656E2A13-354D-39A6-86A4-CF699E793620`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-133/iphoneos-arm64e/Installed-Size 2272/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过；v133 transaction/rollback标记进入Final dylib，
  v132已否定request marker不存在；只读审计目录=`/private/tmp/meiflow-088133-final-audit.jLeW9D`。
- **133实机裁决**：两次点击都为`decision=existing-background-exact/workspaceLaunchRequired=0`，同
  Scene=`0x280fa0180`、handle=`0xaf0a30200`、process=`0xaf3c2ddf0`；transaction input两次均
  `targetFrame=852x393/currentSceneFrame=393x852/parameterSettings=UIApplicationSceneSettings/
  parameterFrame=852x393/parameterFrameMatch=1/exactIdentity=1`，但`parameterDisplayMatch=0`令
  accepted=0。因此仍没有transaction completion、Presenter host或stable commit，不能据此否定
  `FBUpdateSceneTransaction`。源码核对确认parameter生成时已在mutable settings上精确执行
  `setDisplayConfiguration`并回读同一对象，否则`MFSceneSessionBuildSceneInputs`早已返回失败；冻结后的
  settings与background Scene相同，不暴露display getter。133的第二次getter门是重复且不可满足的审计门。
- **133回滚实机通过**：两次失败均`floating-open-rollback-policy-v133 startedFromTargetFullscreen=0/
  exactExistingScene=1/workspaceColdLaunch=0/restoreFullscreen=0`，用户观察为小窗不出现但不再恢复王者全屏。
- **133证据身份**：raw=`/private/tmp/meiflow-088133-live.5CYQQH/idevicesyslog-full.txt`，
  `115119942` bytes，SHA-256=`339deea70ef2d2016b2fead68dc9afc7cd77814af025a487b8e809a64c5d887e`；
  focused=`meiflow-focused.txt`，`5256` bytes，SHA-256=
  `a7995c2f76db514dc17e183ae3e692f6154c42db00a1fbcbb3265d839df90823`。SpringBoard全程PID`12676`。
- **134实现边界**：`MFSceneSessionBuildSceneInputs`只有在mutable parameter settings的frame和display
  setter/readback、main-thread单次调用、assigned settings全部通过后才返回，并把
  `frameMutationVerified/displayConfigurationMutationVerified/parameterSettingsAssigned=1`写入details。
  transaction input要求parameter frame、mutation-time display proof与exact identity；冻结
  `UIApplicationSceneSettings`的display getter结果仅记录`parameterDisplayGetterMatch`，不作为成功条件。
  这不是放宽未知ABI，而是消费前一步已经强制成立的同一次mutation readback。
- **134 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-134_iphoneos-arm64e.deb`，
  `664486` bytes，构建时间=`2026-08-25 13:08:11 +0800`，SHA-256=
  `78b7130c175a62ec9de0fed95f809f6f3637d06d42525a25737b87d45c58a969`。主/Prefs UUID=
  `3B15869C-B9A7-31E4-85A7-0174998996B0` / `7EDB2DA1-0197-3011-B4F2-F1B626A087C0`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-134/iphoneos-arm64e/Installed-Size 2272/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过；v134 route/input/completion/lifecycle/host/rollback
  标记进入Final dylib；只读审计目录=`/private/tmp/meiflow-088134-final-audit.L8WuC2`。
- **134实机裁决**：`13:15:11.716`热路由=`existing-background-exact/workspaceLaunchRequired=0`；
  `.730` transaction input=`accepted=1/target=852x393/current=393x852/parameterFrame=852x393/
  parameterFrameMatch=1/displayMutationVerified=1/exactIdentity=1`；`.853`同一Scene transaction completion=
  `852x393/frameMatch=1`并在`.854` lifecycle poll0立即ready。`.856`首代Presenter创建时Scene仍为
  `852x393`且layer=`2452852972`，但hostBounds=`393x852/hostFrameMatch=0`，Provider随即销毁并fail-close。
  这证明系统Owner transaction、Scene原生横屏和client layer已成功；失败不是Home回写、参数、进程、
  Scene identity或接管点，而是首代`presentationView`比Scene completion滞后。
- **134次级动作**：用户约4秒后再次点击时目标已处于WorkspaceFull，随后Home owner release因前一轮清理
  状态在5秒超时；不用于裁决首轮transaction。首轮失败正确`startedFromTargetFullscreen=0/
  restoreFullscreen=0`，没有恢复王者全屏。
- **134证据身份**：raw=`/private/tmp/meiflow-088134-live.YpwXSa/idevicesyslog-full.txt`，
  `124715417` bytes，SHA-256=`161e0d063e982ee6442a0a8efc5fde391a48e9d595acad00e4fc10b927d391e2`；
  focused=`meiflow-focused.txt`，`4500` bytes，SHA-256=
  `e5b95e41e8172e6f8d178b6a312075461e37cb527577fed4674f066bb23b0a38`。SpringBoard PID=`12801`。
- **135实现边界**：Provider仍要求transaction completion与pre-Presenter Scene frame精确匹配；仅当Scene
  已target-native而首代host aspect滞后时，保留同一session/Presenter并标记
  `requiresOpeningPresenterRefresh=1/initialHostRevealed=0/finalHostGateDelegatedToSurfaceReadiness=1`。
  Service保持Shell透明，等待exact client target bounds和layer后触发现有一次性
  `refreshOpeningNativeOrientationSurfaceWithCompletion`：旧Presenter deactivate/invalidate，下一主队列
  重验同Scene/handle/application/process后创建replacement Presenter。replacement host aspect、layer generation、
  live binding与display mapping全部通过才reveal；任一失败保持Home，不旋转pixels、不创建第二Scene。
- **135 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-135_iphoneos-arm64e.deb`，
  `664534` bytes，构建时间=`2026-08-25 13:22:31 +0800`，SHA-256=
  `ee3225577c1aa5e2e657dfa182002cbe73e12b9e0c90e982f2b9c2b8db4050b2`。主/Prefs UUID=
  `C951538A-BD39-3C40-AFF3-39A61BFE4F23` / `440BFD4D-254B-3C03-9EAF-6757E57F75FB`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-135/iphoneos-arm64e/Installed-Size 2272/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过；v135 transaction/staged-host与既有opening refresh
  标记进入Final dylib；只读审计目录=`/private/tmp/meiflow-088135-final-audit.oq47ND`。
- **135实机裁决**：`13:27:26.611`热路由直接复用唯一background Scene；`.632`transaction input
  接受`852x393`，`.743`同一Scene completion/lifecycle已为`852x393/frameMatch=1`；`.743994`首代
  Presenter仍为`393x852`并输出`requiresOpeningPresenterRefresh=1/hostRevealed=0`。但App在`.771538`
  发布的同一Scene Bridge仍为`interfaceOrientation=3/bounds=393x852/generation=4`，surface poll0与poll26
  均为`clientBoundsMatch=0/hostAspectMatch=0/refreshAttempted=0`，最终`.206`超时且
  `restoreFullscreen=0`。因此135隐藏staging成立，失败点不是Scene transaction，而是refresh触发条件
  先要求client target bounds；client与Presenter都等待另一方更新，构成循环等待。
- **135证据身份**：raw=`/private/tmp/meiflow-088135-live.T1tcf5/idevicesyslog-full.txt`，
  `74458411` bytes / `468456`行，SHA-256=
  `92a592ba9f3f58a64c0f8527297c93d0dc771bdaa4071e79b9bcb53401b2692a`；focused=
  `meiflow-focused.txt`，`5754` bytes / `12`行，SHA-256=
  `32077213f4b7abd721220745fb97e1120399b5632f0d74c4ca77907ca310900d`。SpringBoard PID=`12928`。
- **136实现边界**：surface worker从Provider的`hostDetails`读取
  `requiresOpeningPresenterRefresh/initialSceneFrameMatchesTarget/initialHostFrameMatchesTarget/
  initialHostRevealed`。只有四项共同证明target Scene + stale hidden host且已有layer时，才可绕过
  `clientWindowGeometryReady`触发一次既有replacement Presenter；事件明确记录
  `triggerSource=provider-target-scene-stale-host`。该例外只启动隐藏重建，不放宽最终reveal：App client
  target bounds、replacement host aspect、replacement layer generation、same-Scene identity和live binding
  仍必须全部成立。没有恢复App侧公开geometry request、第二Scene、pixel rotation或长期截图。
- **136 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-136_iphoneos-arm64e.deb`，
  `664638` bytes，构建时间=`2026-08-25 13:32:31 +0800`，SHA-256=
  `b3779141ee7f0902daf91e94b226220b4ada8434c88608562c1ef907ac65a20a`。主/Prefs UUID=
  `107F2BF7-97B8-3DA9-A54E-4E6D81075BAC` / `DB4695D6-C453-39E5-B54B-1C124FE3D486`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-136/iphoneos-arm64e/Installed-Size 2272/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint、完整`./tests/run.sh`与Final构建通过；包内存在
  v136 trigger/completion标记且不含dSYM/object/debug/log文件；只读审计目录=
  `/private/tmp/meiflow-088136-final-audit.yQHcQO`。后续设备已安装，实际主/Prefs UUID与包一致。
- **136实机裁决**：`13:51:49.431`直接复用唯一background Scene；`.454`transaction接受
  `852x393`，`.590`同一Scene completion/lifecycle已为`852x393`。首代Presenter仍为`393x852`；136
  随后确实将Presenter从`0x281c73340`替换为`0x281c31d60`，Scene/handle/application/process四项均保持，
  但replacement host仍为`393x852`，layer仍为`2679609892`且`replacementLayerObserved=0`。App Bridge
  同时保持`interfaceOrientation=3/bounds=393x852/generation=4`，最终12秒超时。由此否定“仅重建
  Presenter即可从已target server Scene取得横屏client host”；继续增加replacement次数或固定延时没有准入。
- **136新增底层证据**：王者进程`13:51:49.579792`收到的`FBSSceneSettingsDiff`明确包含
  `foreground=Yes/frame={{0,0},{852,393}}`，所以client已收到目标frame，不能把失败归因于IPC丢失。
  同轮系统正常全屏横屏成功链由`SBMainWorkspace`完整提交`layoutState/interfaceOrientation=3/
  contentOrientation=landscapeRight`并旋转主DisplayLayout；MeiFlow保持Home竖屏时只证明Scene frame变化，
  尚未证明per-Scene orientation map、host-reference angle、UIKit coordinate space或client layer如何消费。
- **136证据身份**：raw=`/private/tmp/meiflow-088136-live.90DyWT/idevicesyslog-full.txt`，
  `81622762` bytes / `508080`行，SHA-256=
  `33d298a9097f115b5dcf3fbb54ec45160e7efa5909ec7c83e47552d498b8f089`；focused SHA-256=
  `27d5ba251de8fca93bdf164ed8c29a56f196f66c147cd6c9e2b19d015c0bec5a`；geometry-focused=
  `70296` bytes / `221`行，SHA-256=
  `3db12ae3a19f96f6ad69387e3ec607de2fef17e9d98aeac651ecf00c51dc7c4f`。SpringBoard PID=`13082`，
  王者PID=`13133`；设备实际主/Prefs UUID与136 Final一致。
- **137一次性取证合同**：App语义状态变化时只读记录`UIWindow.bounds/frame/transform`、
  `UIWindowScene.coordinateSpace`、`UIScreen bounds/coordinate/fixedCoordinateSpace`、root view、CALayer
  bounds/frame/transform，并对`_scene.settings/clientSettings/parameters.settings`记录frame、orientation、
  display configuration、orientation map resolver、host-reference angle和真实method encoding。SpringBoard在
  transaction input/completion、foreground lifecycle、首代Presenter、replacement前后读取同三类settings。
  所有标记显式`businessMutation=0/mutationSelectorCalled=0`；App取证源不存在`setFrame:`、私有
  `setInterfaceOrientation:`或`requestGeometryUpdateWithPreferences:`。
- **137 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-137_iphoneos-arm64e.deb`，
  `668464` bytes，构建时间=`2026-08-25 14:15:34 +0800`，SHA-256=
  `4419f1380bc9acd54f70b4c64f6bc95343e571fc7a52822a1ad059b4d4444c15`。主/Prefs UUID=
  `34552608-F2E5-3400-91C9-4F2F7ACA96FD` / `C6389F74-BF96-36D8-881F-19BD275BD723`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-137/iphoneos-arm64e/Installed-Size 2288/firmware
  >=17.1.1 && <17.1.2`；完整测试、专项取证门、六个payload plist lint与Final构建通过；七组v137标记
  均进入Final dylib，不含dSYM/object/debug/log文件；只读审计目录=
  `/private/tmp/meiflow-088137-final-audit.8NSwvZ`。后续设备已安装且实际UUID一致，但真机立即否定。
- **137全局黑壳决定性证据**：王者PID `13323/13325/13326`分别只到
  `bridge event=client-started`，未进入原有`foreground-state`或任一137 App证据行，20秒后均被
  process-launch `0x8BADF00D`杀死；小红书PID `13327`同样只到client-started，60秒后watchdog。
  四份`.ips`主线程一致停在`+[UIScreen initialize] -> _UIScreenInitialDisplayConfigurationLoader ->
  _UIApplicationConfigurationLoader dispatch_once`，上层精确符号化为
  `MFAppSceneStatePublish:377 -> +[MFAppSceneStatePublisher start]:456 ->
  +[MFForegroundBarrageClient start]:83 -> Tweak.xm initializer:515`。137在active window为空时用
  `windowScene.screen ?: UIScreen.mainScreen`做“只读”取证，实际重入UIKit初始化锁；读操作同样有生命周期
  副作用。raw=`/private/tmp/meiflow-088137-live.HJmnEh/idevicesyslog-full.txt`，`142481854` bytes /
  `918950`行，SHA-256=`7732fd96e47451baf6bf74536a15b23a9e1cd32320d3374da018316290c485a6`；
  watchdog目录=`/private/tmp/meiflow-088137-watchdog-crashes.ukSTV4`。
- **138恢复与窄取证边界**：`MFAppSceneStatePublisher.m`逐字恢复136，只保留已长期运行的
  `UIApplication/connectedScenes/exact scene identifier/window bounds/interfaceOrientation`值发布；源码与Final
  dylib均不存在137 App marker、`UIScreen`、private client/parameter settings或root view读取。136已否定的
  `provider-target-scene-stale-host`直接refresh也撤销；opening Presenter只有现有App client window已达到
  target bounds且layer存在时才可重建。SpringBoard Provider保留transaction input/completion、lifecycle、
  first Presenter阶段的server/client/parameter settings只读对照，不触碰普通App启动。
- **138 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-138_iphoneos-arm64e.deb`，
  `666420` bytes，构建时间=`2026-08-25 15:00:32 +0800`，SHA-256=
  `fc6d90f655a0ac57f39002136e5f189a928cd089c0976f6304f2dd58320a27b7`。主/Prefs UUID=
  `EB9E1117-F62B-3B84-8275-C02E43116A55` / `62BE61A1-F850-3548-AD4D-76C62B03B192`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-138/iphoneos-arm64e/Installed-Size 2288/firmware
  >=17.1.1 && <17.1.2`；完整测试、专项反向门、六个plist lint与Final构建通过。包内保留三组
  SpringBoard geometry-authority标记，不存在137全局App标记、provider-driven v136 trigger或调试文件；审计目录=
  `/private/tmp/meiflow-088138-final-audit.c3Meq9`。已上传为`/var/mobile/meiflow-0.8.8-138.deb`，
  手机端大小、SHA-256与control一致；安装/重载后`dpkg=0.8.8-138`、SpringBoard PID=`13456`，设备实际
  主/Prefs UUID与候选一致，均为`arm64e/minos17.1/SDK26.2`。重载后无新增SpringBoard crash；普通App
  `client-started -> foreground-state`与可见画面待用户验证。
- **138实机结果**：小红书PID `13514`在约1.18秒内从`client-started`进入
  `active=yes/interfaceOrientation=1/bounds=393x852`，返回桌面后正常发布inactive；用户完成后继续进入王者
  小窗测试，本轮无普通Appwatchdog，故137全局黑壳回归关闭。王者小窗热路由、transaction与Presenter均执行，
  但最终完全不显示是强reveal门的预期fail-closed结果。
- **138横屏主断点**：transaction input时server=`393x852/orientation3/map canonical/angle90`，parameter=
  `852x393/orientation3/map canonical/angle90`；completion/lifecycle/first Presenter时server已为`852x393`，
  parameter保持相同。App在`.881`记录UIKit将发送trait/coordinate-space update，`.883`完成client settings diff，
  Logical Activate成功；但Bridge=`393x852`、host=`393x852`、layer=`3837356731`从poll0到12秒timeout均不变。
  `clientSettings`当前ABI只暴露orientation3，不暴露frame/map/angle，不能误当“未送达”；原始App diff已证明frame送达。
- **138证据身份**：raw=`/private/tmp/meiflow-088138-live.wvFV0v/idevicesyslog-full.txt`，
  `185809227` bytes / `1092363`行，SHA-256=
  `39f490602012649397562f8f1543efe480699ca6790b7b67a862ffb8f834c8cf`；focused=`13731` bytes /
  `32`行，SHA-256=`4919834634054f958893c1151eb972cc4154a6892d463fd5f985705d215bd4a1`；
  lifecycle focused=`808` bytes / `4`行，SHA-256=
  `0d0bda36efaed543eeee874fe6eeb37cc5cb798ad0a91fcc423d785a7b5c6aa1`。
- **139取证边界**：仅在现有SpringBoard Provider transaction-ready/completion/first Presenter三点，读取
  `FBSSceneTransitionContext.actions/lifecycleActionType/animationSettings`、workspace application context的
  layout/previousLayout/interfaceOrientation与Scene entity role/contentOrientation；并对scene handle/scene/entity/
  presentation manager只读查询`newSceneViewWithReferenceSize:contentOrientation:containerOrientation:hostRequester:`、
  `_updateClientSettingsToInterfaceOrientation:withAnimationDuration:`和`createPresenterWithIdentifier:`的真实type
  encoding。取证函数源码反向禁止`objc_msgSend/NSSelectorFromString/performSelector/methodForSelector`，标记统一
  `candidateInvoked=0`；137 App Publisher取证仍不存在。
- **139 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-139_iphoneos-arm64e.deb`，
  `667070` bytes，构建时间=`2026-08-25 15:28:15 +0800`，SHA-256=
  `66a5cd291f72dc76b333001c144f20d80d807ef946ef23a579a698aefc8bb661`。主/Prefs UUID=
  `2C1BE160-5E39-31FF-A6AB-A5D177C79820` / `0CC5402B-10C8-3CF0-AE00-F1C86DECF6F2`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-139/iphoneos-arm64e/Installed-Size 2288/firmware
  >=17.1.1 && <17.1.2`；完整测试、ABI只读门、六个plist lint与Final构建通过；三组v139 marker进入
  Final dylib，不含137全局App marker、provider-driven replacement或调试文件；审计目录=
  `/private/tmp/meiflow-088139-final-audit.VIFzDU`。尚未安装或真机取证。
- **139实机裁决**：transaction-ready/completion/first Presenter三点完全一致：transition class=
  `UIApplicationSceneTransitionContext`、`actionsCount=0/lifecycleValue=0`；application context=
  `SBWorkspaceApplicationSceneTransitionContext/contextOrientation=0`；layout state=
  `SBMainDisplayLayoutState/interfaceOrientation=1/primary unavailable/space=0/layoutAttributes=0`；entity role=0且
  contentOrientation不可读。也就是说，当前server parameter把Scene改为landscape，但用于创建默认Presenter的
  container/layout仍是无目标element的portrait上下文。
- **139原生ABI闭合**：当前`SBDeviceApplicationSceneHandle`唯一暴露
  `newSceneViewWithReferenceSize:contentOrientation:containerOrientation:hostRequester:`，types精确为
  `@56@0:8{CGSize=dd}16q32q40@48`；FBScene/entity/default manager均没有该方法。当前
  `UIScenePresentationManager`精确暴露`createPresenterWithIdentifier:`=`@24@0:8@16`。禁用TrollOpen
  arm64e反汇编在调用native method后保存返回对象，并在同一函数后续将该对象作为
  `createPresenterWithIdentifier:` receiver，且hostRequester寄存器为nil；这不是从命名猜返回类型。
- **139证据身份**：raw=`/private/tmp/meiflow-088139-live.jNz783/idevicesyslog-full.txt`，
  `95976835` bytes / `602964`行，SHA-256=
  `a2e101b56074ed6273fdc50307f8fa80aadabf29f44d0c26577a951594209eb5`；focused=`19096` bytes /
  `43`行，SHA-256=`15f6fcbbf5bb309007e0b1742ef7e67fb4767558295d3798a44820f6040de8cc`。
- **140实现边界**：`finishReadyScene`在Presenter前只读server content orientation与workspace layout container
  orientation；方向族相反且reference size有效时，要求handle exact ABI并以
  `referenceSize=target Scene size/contentOrientation=server orientation/containerOrientation=layout orientation/
  hostRequester=nil`创建返回manager。返回对象仍必须精确支持`createPresenterWithIdentifier:`，其Presenter
  仍需完整modify/activate/presentationView/deactivate/invalidate ABI；任何失败不回退默认错误manager。方向族
  相同继续使用`scene.uiPresentationManager`。不创建第二Scene、不旋转pixels、不写App orientation。
- **140 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-140_iphoneos-arm64e.deb`，
  `668758` bytes，构建时间=`2026-08-25 15:58:20 +0800`，SHA-256=
  `e40016402f90edd85ffff3554a9a54bca11695236785eb6a73b64b0dcd8c8f07`。主/Prefs UUID=
  `B0246668-2229-316E-935E-3C69DCB3E848` / `A2DAF257-63E4-3C77-9949-ABA2E3BD750C`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-140/iphoneos-arm64e/Installed-Size 2288/firmware
  >=17.1.1 && <17.1.2`；完整测试、exact ABI/无rotation门、六个plist lint与Final构建通过；v140 input/result
  marker进入Final dylib，不含137 App marker、client rotation或调试文件；审计目录=
  `/private/tmp/meiflow-088140-final-audit.J74qBJ`。尚未安装或真机验收。
- **140实机裁决**：`native-cross-orientation-manager-input-v140`为
  `referenceSize=852x393/contentOrientation=3/containerOrientation=1/inputValid=1/methodTypes exact/
  hostRequesterNil=1`，说明receiver、ABI和参数均正确。调用返回class=`SBDeviceApplicationSceneView`，
  `createPresenterTypes=""`，Provider在约3ms内以`scene-session-open-failed`中止并保持Home；没有进入host
  attach/reveal，也没有进程/SpringBoard crash。该对象不是manager，140不作为功能候选。
- **140证据身份**：raw=`/private/tmp/meiflow-088140-live.ByYkFn/idevicesyslog-full.txt`，
  `175489037` bytes / `1061205`行，SHA-256=
  `11c77cd9e4ffc4486db489cfd6818e2b40dc066f6887dee54397eb5229bd781c`；focused=`13908` bytes /
  `33`行，SHA-256=`903ff03d2152672ffb0ed52e099f50571bb0f174e93077dd60b7f4103e432c1e`。
- **141取证边界**：exact handle仍只调用一次已验证factory，但返回对象只用于读取：最多8层superclass、
  `isKindOfClass:UIView`、bounds/window/superview、`scene/sceneHandle/applicationSceneHandle` exact identity，及
  `modify/activate/deactivate/invalidate/presentationView/presentationManager/scenePresenter/removeFromSuperview/
  setAlpha:` types。标记明确`candidateAttached=0/candidateRevealed=0`，随后以专用evidence-only错误中止；
  非跨方向继续原manager。141不把返回view接入Shell，也不声明生命周期已闭合。
- **141 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-141_iphoneos-arm64e.deb`，
  `669112` bytes，构建时间=`2026-08-25 16:12:00 +0800`，SHA-256=
  `4266168f56023b8f94905b638add61e5724a3df2fa816988edabeaf0fa4da3c1`。主/Prefs UUID=
  `0BF9BDD7-06D9-3EFF-8F7E-8F5877FD163F` / `23904268-C8B9-376F-881A-7D0E504E6834`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-141/iphoneos-arm64e/Installed-Size 2288/firmware
  >=17.1.1 && <17.1.2`；完整测试、hidden view evidence门、六个plist lint与Final构建通过；v141 marker
  进入Final dylib，不含137 App marker、client rotation或调试文件；审计目录=
  `/private/tmp/meiflow-088141-final-audit.pyw7p3`。尚未安装或真机取证。
- **141实机裁决**：error context闭合`nativeSceneViewClass=SBDeviceApplicationSceneView`、hierarchy=
  `SBDeviceApplicationSceneView/SBApplicationSceneView/SBSceneView/UIView/UIResponder/NSObject`、
  `isUIView=1/bounds=852x393/candidateAttached=0/candidateRevealed=0/sameSceneHandle=1`。`sameScene=0`仅表示
  view没有`scene` getter；其`applicationSceneHandle`与当前exact handle相同，handle identity成立。两条长NSLog
  被syslog丢弃，但同步error context保留了功能准入所需字段；内部manager/Presenter不作为生命周期依据。
- **141证据身份**：raw=`/private/tmp/meiflow-088141-live.aVj7KF/idevicesyslog-full.txt`，
  `182412457` bytes / `1431649`行，SHA-256=
  `9fefaa393e1c098770d7fad995f087ee1f1085a16e4937d56949b6424e3bbd6d`；focused=`5531` bytes /
  `13`行，SHA-256=`9037a41873c45280e8d605986a3cb7c3e20a00380abc11a8392ab41fdaa4a744`。
- **142 direct-host合同**：factory返回view必须是UIView、非空bounds精确等于target reference size，且
  `sceneHandle`或`applicationSceneHandle`与当前exact handle相同；否则fail-closed。成立时session的host直接为
  SceneView，`presentationManager/scenePresenter=nil`且hostDetails显式`directNativeSceneViewHost=1/
  nativeSceneViewHandleIdentityVerified=1`。Shell live binding不再要求不存在的presentationView getter，而要求
  session ready、exact direct-host flag、session host==Shell host、overlay/window/geometry/layer/client surface live。
  关闭、keepalive和small→full cleanup均先`removeFromSuperview`，再沿原exact Scene background或Workspace owner
  transaction；非direct session保持Presenter deactivate/invalidate。
- **142 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-142_iphoneos-arm64e.deb`，
  `670828` bytes，构建时间=`2026-08-25 16:28:30 +0800`，SHA-256=
  `c675a3b1f6a0f428069455ede54c7707a24b8068a8421eda38e54ed678070407`。主/Prefs UUID=
  `B930BEB2-837E-310F-A681-DB459D07B5BD` / `DA8AC26D-A34C-3F03-A8EC-69C421350922`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-142/iphoneos-arm64e/Installed-Size 2288/firmware
  >=17.1.1 && <17.1.2`；完整测试、direct-host identity/live/cleanup门、六个plist lint与Final构建通过；
  v142 marker进入Final dylib，不含137 App marker、client rotation或调试文件；审计目录=
  `/private/tmp/meiflow-088142-final-audit.R7JNAN`。尚未安装或真机验收。
- **142实机裁决**：direct SceneView `admitted=1/class=SBDeviceApplicationSceneView/bounds=852x393/
  exactHandle=1`，Shell成功`host-staged`；surface poll0/1/27均为`nativeHost=852x393/hostAspectMatch=1/
  presenterReady=1/layerCount=1/sessionReady=1/liveBinding=1/bindingFailures=none/stagedGeometryReady=1`。
  `expectedPresenter/presentationView`为空是direct合同预期，不构成failure。App Bridge变为active exact且
  `interfaceOrientation=3`，但key window仍`393x852`；旧`MFSmallWindowClientGeometryWitness.ready`只认bounds，
  令`nativeSurfaceReady=0/hostRevealed=0`直到12秒timeout。direct host及owner/binding已走通，唯一剩余门明确。
- **142证据身份**：raw=`/private/tmp/meiflow-088142-live.PLO5rc/idevicesyslog-full.txt`，
  `120220251` bytes / `753387`行，SHA-256=
  `3c6c4c222549e8e4fe85e43b05b1ede639c6341a45b80fba20a8d9ec97f9e3a5`；focused=`15367` bytes /
  `32`行，SHA-256=`2bfb2f2e2e16e447d3848594015755cd2bc3ab6d2158e7691f10bf7c81d46092`。
- **143实现边界**：从session hostDetails精确识别direct SceneView。direct session的client lifecycle必须同时
  `active/exactIdentity/fresh/orientationMatches`，但不再要求App key UIWindow bounds与target相同；原因是该App
  window属于portrait container，而几何权威已经由handle factory的exact reference canvas和SceneView bounds
  双重验证。非direct session继续使用原`ready=active+exact+boundsMatches`。`MFSmallWindowCalculateNativeSurfaceReadiness`
  的host aspect、layer generation、display mapping，及session/live binding/staged geometry/reveal全部不变。
- **143旧逻辑清理合同**：143不包含跨方向失败后回退默认Presenter。只有当首次可见、触摸、Mini、关闭、重开、
  small→full均在实机成立后，下一收敛提交删除跨方向`opening Presenter refresh`、stale-host诊断和已否定
  manager分支；不能把冲突路线留下作静默保底。同方向Presenter是独立有效策略，不在删除范围。
- **143 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-143_iphoneos-arm64e.deb`，
  `671164` bytes，构建时间=`2026-08-25 16:50:55 +0800`，SHA-256=
  `6f961190082bfe47172c53dbde7e2c20d5aa5c1ba943e47fa240407deb49f686`。主/Prefs UUID=
  `C0FF6499-EBCE-3F53-BAD2-49149D8D6525` / `2EC2DD5A-04F5-36E3-B22D-DDE176FA8FEB`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-143/iphoneos-arm64e/Installed-Size 2288/firmware
  >=17.1.1 && <17.1.2`；完整测试、direct witness与非direct bounds门、六个plist lint和Final构建通过；
  v143 marker进入Final dylib，不含137 App marker、client rotation或调试文件；审计目录=
  `fallbackToDefaultPresenterAllowed=NO`也进入Final dylib；审计目录=
  `/private/tmp/meiflow-088143-final-audit.9SCOUC`。尚未安装或真机验收。
- **143实机结果**：direct witness在poll0即`ready=1/active=1/exact=1/fresh=1/orientation=3/
  boundsRequired=0`；native state同时为`directHost=1/nativeHost=852x393/hostAspectMatch=1/layer=2103183930/
  presenterReady=1/layerCount=1/sessionReady=1/liveBinding=1/bindingFailures=none/nativeSurfaceReady=1`。
  约2ms后input contract satisfied、floating stable committed=1。用户截图却是目标位置/尺寸的纯黑卡，说明
  reveal/Registry/输入合同执行成功，但host没有真实App像素。
- **143假阳性根因**：`MFShellClientSurfaceEvidence`把后代view/layer class名包含`Remote/Scene/LayerHost/
  Context/IOSurface`且几何可见计为candidate，并以`visibleCandidateCount>0 || visibleContentsLayerCount>0`定义live。
  `SBDeviceApplicationSceneView`自身必然含Scene结构子view，因此即使无remote contents也可满足前半项；该heuristic
  只能作为候选发现，不能作为direct-host reveal证据。server Scene layer context `2103183930`全程未换代。
- **143证据身份**：raw=`/private/tmp/meiflow-088143-live.6dfNZP/idevicesyslog-full.txt`，
  `117751885` bytes / `730591`行，SHA-256=
  `e6c66bc5671fe66c6fbb3b28069bec1216d94d731bf11d1dbb3ca4bdad56980c`；focused=`13217` bytes /
  `34`行，SHA-256=`e4831957dc4170eddc4e9bbc10cb2a969adea3760fd17fc207ac6b6ab0756589`。截图=`30118251e3af846704fb63e1af6f0ac9.jpg`，
  `1179x2556/320953` bytes，SHA-256=`39a0a85c96a4ddf702ea73508b71ab48a1521006a31e855cfb36d0690ac68527`。
- **144安全取证边界**：direct-host的`heuristicClientSurfaceLive`即使为1，因
  `directRemoteSurfaceContractVerified=0`仍令最终clientSurfaceLive/liveBinding为0，并记录failure=
  `direct-host-remote-surface-contract-unverified`，因此不会reveal/commit黑host。factory后只读
  `contentView/hostView/contentViewController/hostViewController/setContentView:/invalidate` types与返回class，
  以及direct subview/sublayer class和contents数量；attach后按poll输出完整候选view/layer/contents计数。
  不调用content setter、不attach额外view、不改变App Publisher。
- **144 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-144_iphoneos-arm64e.deb`，
  `672394` bytes，构建时间=`2026-08-25 17:09:32 +0800`，SHA-256=
  `5f31dcea669d03d8786605f89953ff319efa6ba3a9ecab32d4edc5743ea53a65`。主/Prefs UUID=
  `C316E3AC-A559-3CED-B659-79F1436561C8` / `7E1BFE6A-972D-3307-80DD-126901CA923A`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-144/iphoneos-arm64e/Installed-Size 2304/firmware
  >=17.1.1 && <17.1.2`；完整测试、black-host fail-closed与content evidence门、六个plist lint和Final构建
  通过；v144 marker进入Final dylib，不含137 App marker、client rotation或调试文件；审计目录=
  `/private/tmp/meiflow-088144-final-audit.1zoYYY`。后续设备已安装并完成真机取证。
- **144实机裁决**：factory后`contentView/hostView/contentViewController/hostViewController/setContentView:`
  types与返回class均为空；direct subview=`UIView`、direct sublayer=`CALayer`、contents count=0，只有
  `invalidate=v16@0:8`。attach后poll0/1/25/50完全稳定：descendantViews=2/visible2、layers=2/visible2、
  visibleCandidates=1、visibleContentsLayers=0、candidateViews=`SBApplicationSceneBackgroundView`、
  candidateLayers为空、root layer contents=0。heuristicLive=1但contractVerified/finalLiveBinding=0，未reveal黑壳。
- **144结论**：SceneView不是可独立显示App内容的direct host，nil requester只创建background容器；没有可调用的
  content setter/getter可补。真实系统链必须由外部controller/requester建立remote layer与Presenter owner。
  同设备121/123历史系统日志多次显示prioritized presenter identifier=
  `SBDeviceApplicationSceneViewController:<ptr>-SBApplicationSceneView:<ptr>-<generation>`，且内容准备期间由该
  controller维护status bar avoidance，直接支持controller+view配对模型。
- **144证据身份**：raw=`/private/tmp/meiflow-088144-live.yK3mx7/idevicesyslog-full.txt`，
  `142154408` bytes / `856990`行，SHA-256=
  `6a90db3045b84d5779c8945bbc8caeacb843e0e3a08874c6a20a57a3ee9aa41e`；focused=`19817` bytes /
  `48`行，SHA-256=`161b1793c8ae7119f592072f982be2c8067b76c5c3baf750a2a5227c526bb461`。
- **145取证边界**：在cross-orientation Provider内只对
  `SBDeviceApplicationSceneViewController/SBApplicationSceneViewController/SBSceneViewController`读取class存在、
  superclass链，已知`initWithApplication:generatingNewPrimarySceneIfRequired:sceneHandleProvider:displayIdentity:`、
  `initWithSceneView:`、scene/applicationSceneView、handle、view/loadView/invalidate types；同时bounded枚举名称
  含init/scene/view/host/present/application/content/orientation/reference/activate/invalidate的direct instance/class
  methods与ivars。源码反向禁止alloc/new/objc_msgSend/performSelector/methodForSelector；不实例化或调用candidate。
- **145 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-145_iphoneos-arm64e.deb`，
  `673936` bytes，构建时间=`2026-08-25 17:22:57 +0800`，SHA-256=
  `39326bae386aac27dcb0f005fd90fd10d099d72b89cfe8d30e8869671f9ac2cc`。主/Prefs UUID=
  `A4A806B6-E744-39B8-8B98-8FF46282F837` / `36F9069A-BD20-39E3-B31F-C0FC1A32AFB6`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-145/iphoneos-arm64e/Installed-Size 2304/firmware
  >=17.1.1 && <17.1.2`；完整测试、controller metadata-only与144 fail-closed门、六个plist lint和Final
  构建通过；v145 marker进入Final dylib，不含137 App marker、client rotation或调试文件；审计目录=
  `/private/tmp/meiflow-088145-final-audit.oKNdsq`。后续设备已安装并核对主/Prefs UUID一致。
- **145实机裁决**：`17:34:58.212`底角触摸进入、`17:34:58.884`解析exact已有王者Scene与
  `landscape`目标，`17:34:58.904–58.996`同一Scene Logical Activate成功且PID 14738恢复为
  running-active/Visible。Controller runtime显示`initWithSceneHandle:=@24@0:8@16`、
  `_sceneView=@16@0:8`、content reference geometry=`v48@0:8{CGSize=dd}16q32q40`和
  `invalidate=v16@0:8`。旧factory仍以`hostRequesterNil=1`返回852x393背景壳；poll1/25/50始终
  candidate layer为空、visible contents=0、liveBinding=0，最终安全回滚。故当前断点不是点击、
  方向、进程或Scene激活，而是缺Controller-owned remote Surface。
- **145证据身份**：raw=`/private/tmp/meiflow-088145-live.Xvog7Q/idevicesyslog-full.txt`，
  `126251542` bytes / `816677`行，SHA-256=
  `48eacf3609be5f17de86b7c874ffac99e62c1601040574d2f6b4f40a24078bfc`。
- **146源码边界**：cross-orientation不再调用handle的nil-requester SceneView factory。只在精确ABI、
  exact Scene/handle、目标reference size和方向族均成立时，用`initWithSceneHandle:`创建系统
  SceneViewController；调用一次content reference geometry后只读`view/_sceneView/sceneHandle`，要求
  root包含owned SceneView且两者bounds均等于目标原生画布。Controller由session独立持有，不冒充
  `_UIScenePresenter`，不调用`_setSceneView:`。Shell隐藏挂载后，Scene命名UIView不再算remote合同；
  必须有Controller owner identity及可见remote candidate layer或layer contents才reveal。拒绝、异常、
  普通关闭、keepalive和Workspace handoff均detach后单次invalidate；跨方向无旧Presenter fallback。
- **146离线状态**：Controller-owned source guard、完整`tests/run.sh`与RootHide arm64e
  `FINALPACKAGE=1 PACKAGE_VERSION=0.8.8-146`首次编译均通过；这些只证明源码、状态边界与包可构建，
  不证明Controller会在目标设备生成remote Surface，仍须安装后做单变量真机取证。
- **146 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-146_iphoneos-arm64e.deb`，
  `675008` bytes，构建时间=`2026-08-25 18:08:23 +0800`，SHA-256=
  `fd695026c420f7b93c20b5a2573d476edce0a0ee934ef158401309f437166d5a`。主/Prefs UUID=
  `068C7B19-F1EA-31CC-9266-3FAD2D354F5D` / `1E1E5C89-8B0A-3112-96B7-6D5821E767EC`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-146/iphoneos-arm64e/Installed-Size 2304/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，无dSYM/object/debug/map文件。Final dylib包含
  v146 Controller input/result/reject/exception、owned surface和single-invalidate标记；不含v145 ABI、v144
  surface、旧nil-requester host strategy、client orientation mutation或pixel rotation标记。只读审计目录=
  `/private/tmp/meiflow-088146-final-audit.SbPdBU`。后续设备已安装并核对主/Prefs UUID一致。
- **146实机裁决**：`18:20:17.524`解析exact已有王者Scene和landscape目标；Scene transaction/
  lifecycle均提交`852×393/orientation=3`。`18:20:17.653`Controller input ABI全部有效；约1.18ms后
  `SBDeviceApplicationSceneViewController`创建成功，Controller/owned view/handle/Scene身份全部exact，
  owned view属于root且bounds=`852×393`。但root UIView保持container bounds=`393×852`，146
  `exactGeometry`同时要求root和owned等于reference size，故`admitted=0`；0.24ms后`invalidated=1`，
  没有attach、Surface poll、黑壳或crash。根因是本地把container/content canvas误作同一画布，
  不是Controller、Scene、方向或进程失败。
- **146证据身份**：raw=`/private/tmp/meiflow-088146-live.FKMZmu/idevicesyslog-full.txt`，
  `146397627` bytes / `882264`行，SHA-256=
  `0bb9fe08ae07bea8806b8fe213f517c1df5f8d73e2c9742220cfa04bdbd682e3`。
- **147源码边界**：admission只要求root非空且aspect匹配containerOrientation、owned bounds精确等于
  reference size、父子/handle/Scene identity不变、root尚未挂载；反向测试禁止再出现
  `controllerBounds == referenceSize`。成功后创建透明reference-size evidence envelope并把未改bounds的
  root作为其子view，owned SceneView继续留在root。Hosted Session分别保留Controller、root和owned。
  hidden attach后的poll 0/1/5/25/50记录root/owned frame/bounds/center/transform/window、owned rect到root/
  overlay的转换，以及只从owned SceneView遍历的candidate layer/contents证据。147显式设置
  `controllerOwnedDualCanvasEvidenceOnly=YES`、`remoteSurfaceRevealAllowed=NO`，Surface合同逻辑同时要求
  allowed且非evidence-only，因此即使发现remote layer也不能reveal；timeout/关闭仍detach envelope并
  单次invalidate Controller。
- **147离线状态**：双画布/禁止reveal source guard、完整`tests/run.sh`和RootHide arm64e
  `FINALPACKAGE=1 PACKAGE_VERSION=0.8.8-147`首次构建通过；不证明真机hidden attach、坐标映射或
  owned remote layer存在。
- **147 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-147_iphoneos-arm64e.deb`，
  `677288` bytes，构建时间=`2026-08-25 18:36:06 +0800`，SHA-256=
  `b4643894d9ea43f0851386c3a3c703fa7cc3212e49fe004d19f53e1943d99bea`。主/Prefs UUID=
  `7D504795-F315-3D2F-A0FB-4117A2F6C61A` / `239E78DD-0853-342F-8DB1-4A109F755E3E`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-147/iphoneos-arm64e/Installed-Size 2304/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，无dSYM/object/debug/map文件。Final dylib包含
  v147 Controller ABI/input/result/reject/exception、双画布geometry、owned surface、evidence-only和
  reveal-authorization标记；不含146单画布、144 direct surface、旧host strategy、client orientation
  mutation或pixel rotation标记。只读审计目录=`/private/tmp/meiflow-088147-final-audit.Narxlk`。
  后续设备已安装并核对主/Prefs UUID一致。
- **147实机裁决**：`18:45:26.856`双画布admitted=1；`18:45:26.898`root和owned进入同一
  overlay window且belongs/ownerVerified=1。但挂载时owned立即从`852×393`变为`393×852`、transform
  始终identity，overlay rect=`175.282×380`；poll0/5/25/50均candidate layer=0、contents layer=0、
  concreteRemoteLayer=0，唯一candidate view=`SBApplicationSceneBackgroundView`。Scene/client在poll0已
  ready/active/exact/orientationMatch且layerCount=1，等待12秒仍无live binding，排除启动慢。正常系统
  `18:45:13.433`同期prioritized identifier明确为
  `SBDeviceApplicationSceneViewController:<controller>-SBApplicationSceneView:<view>-2`，owner setter记录
  `_UIScenePresenterOwner → _UIScenePresenter`；Home时`18:45:25.050`变nil。故direct Controller host关闭，
  缺失对象精确收窄为系统Presenter owner事务。
- **147证据身份**：raw=`/private/tmp/meiflow-088147-live.GtpMXr/idevicesyslog-full.txt`，
  `118161229` bytes / `767328`行，SHA-256=
  `7cea65e63f4c8cc447b022099cba29d294d399f6d08969bf84b1db22e4add03b`。
- **148源码边界**：扩展既有exact setter-shadow observer，而非新增owner mutation。每次原setter前从
  per-owner shadow取得弱引用盒并构建纯值pre snapshot；随后只调用一次UIKit原setter，再构建post-old与
  new snapshot。snapshot读取identifier/scene/presentationView exact object getters，bounded遍历最多64 view/
  128 layer，记录ApplicationSceneView、SceneHandle/sceneIdentifier、candidate layer和contents，不保存native
  object到history。仅对系统Application presenter在release-to-nil后用同一个弱盒执行next-main/50/250/1000ms
  follow-up；弱盒不延长presenter寿命。exact Scene的`uiPresentationManager`只读取
  `createPresenterWithIdentifier:`及owner/presenters/scene相关method/ivar ABI，明确
  `createPresenterInvoked=0/ownerSetterInvoked=0`。148保留147 evidence-only/no-reveal门，不attach任何观察到的
  system presenter，也不消费takeover capability。
- **148离线状态**：owner observer单元测试已覆盖relevant assign/release、pre/post纯值证据、弱引用四点
  follow-up计数和history无raw object；HardBoundary guard覆盖原setter调用顺序、weak box、v148日志及manager
  零调用。完整`tests/run.sh`与RootHide arm64e `FINALPACKAGE=1 PACKAGE_VERSION=0.8.8-148`构建通过；
  不证明旧system presenter在Home释放后仍可交接。
- **148 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-148_iphoneos-arm64e.deb`，
  `682610` bytes，构建时间=`2026-08-25 19:08:00 +0800`，SHA-256=
  `c3629a7052043d3510384b2e0930f7f92bf128935900266a78d09a9681eaeaff`。主/Prefs UUID=
  `98C62F3A-C77C-341E-B2CA-4D98A5508804` / `8ACE662A-E938-3DB6-8370-057716F2FD9C`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-148/iphoneos-arm64e/Installed-Size 2340/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，无dSYM/object/debug/map文件。Final dylib包含
  presenter handoff setter/view/followup、PresentationManager ABI/methods和零调用/零owner mutation标记；
  不含client orientation mutation、pixel rotation、旧nil-requester host strategy或146 surface marker。
  entitlements为空；只读审计目录=`/private/tmp/meiflow-088148-final-audit.5qvsXF`。尚未上传、安装、
  重载或真机取证。后续设备已安装并核对主/Prefs UUID一致。
- **148实机裁决**：正常系统`19:14:42.213` App presenter identifier为Controller/ApplicationSceneView配对，
  presentationView=`852×393`且candidate layer=`CALayerHost×4`。Home在`19:14:55.737`执行owner nil：
  同一个setter前`preRemote=1`，原setter返回后同一presenter/view仍暂存但`postRemote=0`，弱引用后续归零，
  正式否定旧presenter handoff。小熊猫请求随后由系统`UIScenePresentationManager`创建新
  `_UIScenePresenter 0x28398d8b0`、identifier=`sceneID:com.tencent.smoba-default`，系统自动设为prioritized；
  poll0起`liveBinding=1/bindingFailures=none`。但server/parameter Scene=`852×393/orientation=4`，新
  presentationView和client bounds=`393×852`，12秒只因hostAspectMatch=0 timeout。owner和Surface不再是未知，
  只剩PresentationContext geometry。
- **148证据身份**：raw=`/private/tmp/meiflow-088148-live.JAAz9Z/idevicesyslog-full.txt`，
  `81616624` bytes / `497646`行，SHA-256=
  `ad239e9f72f37acda36d4c472b03f7dd0953bdfc098435e775fc1a6422e35854`。
- **149源码边界**：Manager ABI和route decision移到presenter分支之前无条件输出，记录content/container
  orientation getter是否可读，解释148为何走`requested=0`。existing `modifyPresentationContext:` block在调用
  原有`setAppearanceStyle:2`前后读取context；已知selector覆盖contentReference/reference/preferred size、size、
  frame/bounds、interface/content/container orientation、display、scene/view/controller，枚举过滤扩展到
  size/frame/bounds/geometry/display/appearance，bounded 32 methods/ivars。helper只调用object/integer/size/rect
  getter，source guard禁止`MFSceneSessionSetInteger`进入helper；日志明确existing mutation只限appearance，
  newGeometrySetter/ownerSetter/frame/clientOrientation mutation均为0。owner evidence identifier门扩展到exact
  `sceneID:` presenter，记录presentationView/ApplicationSceneView/root layer/首个candidate layer的frame、bounds、
  view transform和layer affineTransform。
- **149 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-149_iphoneos-arm64e.deb`，
  `684940` bytes，构建时间=`2026-08-25 19:34:24 +0800`，SHA-256=
  `48d44a7ab9d524dbe6bcba901accc3b5619e39407afd552b4d074eb011ab97d9`。主/Prefs UUID=
  `E54B05A4-F744-308D-8EB1-EC2CAF616412` / `436B36A8-B10A-30ED-AF59-2459A81DDEBD`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-149/iphoneos-arm64e/Installed-Size 2356/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，无dSYM/object/debug/map文件，entitlements为空。
  Final dylib包含route/context/manager/presenter geometry v149和全部零mutation标记，不含client orientation
  mutation、pixel rotation、旧nil-requester host strategy或146 surface marker。只读审计目录=
  `/private/tmp/meiflow-088149-final-audit.LSneNm`。后续已上传、安装、重载并核对设备实际主/Prefs UUID一致。
- **149实机裁决**：raw=`/private/tmp/meiflow-088149-live.XobvQe/idevicesyslog-full.txt`，
  `75964714` bytes / `484275`行，SHA-256=
  `3ef3e1130e41491d33a3a00b6d9b8868c6a2291aecab9fa8131cbcc3e1baede7`。正常全屏王者的系统
  presenter为`852×393`且含同尺寸`CALayerHost`；Home清空owner后，小熊猫请求正确得到
  content=`3`/container=`1`/reference=`852×393`和现有`UIScenePresentationManager`，但源码随后调用
  `MFSceneSessionCreateControllerOwnedHostView`，没有调用manager create。结果
  `presentation-context-known/methods-v149=0`、`native-cross-orientation-manager-result-v140=0`，Controller
  路径只有本地`SBApplicationSceneBackgroundView`，`concreteRemoteLayer=0/liveBinding=0/hostRevealed=0`，
  最终以`client-native-orientation-surface-timeout`关闭。王者PID保持running-active，没有crash/Jetsam。
- **150源码边界**：跨方向布尔只描述`crossOrientationPresentation`，不再选择另一种host。唯一活动路径取得
  exact Scene的`uiPresentationManager`，只读记录`defaultPresentationContext`，调用一次已验证ABI的
  `createPresenterWithIdentifier:`，再在既有`modifyPresentationContext:` block内记录actual context；除原有
  `appearanceStyle=2`外不新增任何context/geometry/orientation setter。v147 Controller helper只保留为已否定
  路线的未调用源码证据：定义计数=1、调用计数=0；没有fallback。150新增日志明确记录manager调用结果、
  context、controller零调用和无第二Scene/像素旋转；现有Surface/identity gate继续在reveal前判真。两项定向
  source guard、完整`tests/run.sh`与RootHide arm64e `FINALPACKAGE=1`构建均通过；这些仍不证明真机私有
  manager/context或Surface结果。
- **150 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-150_iphoneos-arm64e.deb`，
  `681948` bytes，构建时间=`2026-08-25 20:02:35 +0800`，SHA-256=
  `d6848c59226680f9e8a5addd7b4f29d2b072159e15af34576c85ac14693ab376`。主/Prefs UUID=
  `3AA64234-FB7F-35BB-9AC4-F8B858B00656` / `048DFDFE-3DB0-3FF9-80A9-30B310DE8DD5`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-150/iphoneos-arm64e/Installed-Size 2340/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，无dSYM/object/debug/map文件，entitlements为空。
  Final dylib包含default/route/create-result v150及context v149标记，不含误导旧route名、pixel rotation、公开
  geometry request或App orientation setter。只读审计目录=
  `/private/tmp/meiflow-088150-final-audit.AjPPoy`。后续已安装、重载并核对设备实际主/Prefs UUID一致。
- **150实机裁决**：raw=`/private/tmp/meiflow-088150-live.lvhaDY/idevicesyslog-full.txt`，
  `135895369` bytes / `793367`行，SHA-256=
  `0e2affc31466ad1ae741c117c3233315035d720df83a3a5b923c9440b4060129`。第一笔Home→王者请求完整证明
  Scene/parameter=`852×393`、content=`3`、container=`1`；manager创建`_UIScenePresenter`并被系统设为
  prioritized，presentationView内有真实`CALayerHost`且`liveBinding=1/bindingFailures=none`，旧Controller调用和
  fallback均为0。但presentationView、CALayerHost和App client bounds全为`393×852`，`hostAspectMatch=0`，
  12.5秒后保持`hostRevealed=0`并fail-closed。default `UIScenePresentationContext`和actual
  `UIMutableScenePresentationContext`均无content/reference/preferred size、frame/bounds或interface/content/
  container orientation方法；actual只暴露appearance、resizesHostedContext、presentedLayerTypes、
  hostTransformer和layer-presentation override族。第二笔workspace-full请求再次得到`393×852`，非偶发时序。
  SpringBoard全程PID=`17913`，无SpringBoard/王者crash、Jetsam或watchdog termination。
- **151源码边界**：在150同一隐藏manager presenter上，只读记录context的`hostTransformer`、
  `layerPresentationOverrides`、`_defaultPresentationContext`、`resizesHostedContext`、`presentedLayerTypes`；记录
  `UISceneLayerPresentationContext`、`UIMutableSceneLayerPresentationContext`、window-layer context、
  `UISceneLayerTargetFactory`、`UITransformer/UIMutableTransformer`类层级、methods/ivars；有界遍历
  presentationView.layer的128个节点，记录manager/presenter/presentationView/root layer/首个CALayerHost以及
  exact layer-target getter返回对象。`createPresenterForLayerTarget:*`只读类型编码；日志固定声明
  `hostTransformerSetterInvoked/layerOverrideBlockInvoked/createForLayerTargetInvoked=0`。不改变150路由、
  appearance以外context、不修改frame/transform/orientation，不提前reveal。两项定向source guard、完整
  `tests/run.sh`和RootHide arm64e `FINALPACKAGE=1`构建均通过；这些不证明候选私有合同可用于几何。
- **151 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-151_iphoneos-arm64e.deb`，
  `683716` bytes，构建时间=`2026-08-26 10:28:41 +0800`，SHA-256=
  `e57b524ea77e38558bcbaa6e42bb7cf67c05a770dd2909a12acdbf56f2470e0b`。主/Prefs UUID=
  `2CC30C01-4578-38E8-891B-C45ACCB8E479` / `3841EA43-9A86-35A4-A4E4-E53AB5EB6541`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-151/iphoneos-arm64e/Installed-Size 2356/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，无dSYM/object/debug/map文件，entitlements为空。
  Final dylib包含四组v151只读标记和全部零调用标记，不含hostTransformer setter、layer override block调用、
  layer-target presenter调用、pixel rotation、公开geometry request或App orientation setter。只读审计目录=
  `/private/tmp/meiflow-088151-final-audit.573XSR`。后续已安装、重载并核对设备实际主/Prefs UUID一致。
- **151实机裁决**：raw=`/private/tmp/meiflow-088151-live.ATrYEU/idevicesyslog-full.txt`，
  `56321398` bytes / `350831`行，SHA-256=
  `ce2dbcc6eae1599b189390f124a0753303fe8a84c4d7fd762271807a80bf0ec8`。default及actual context在
  before/after三个阶段均`hostTransformer=nil/layerPresentationOverrides=nil/resizesHostedContext=0`；
  `UISceneLayerPresentationContext`只有`transformer:UITransformer`，mutable transformer仅add/remove/replace
  transform，没有reference size/frame/orientation。window-layer context类未加载；`UISceneLayerTargetFactory`
  则真实存在`targetForContextID:/targetForExternalSceneID:/targetForUIWindow:`，manager真实存在
  `createPresenterForLayerTarget:*`。当前generic presenter/view/root layer/CALayerHost没有返回layer-target对象，
  但151只查`contextID`而没有覆盖`contextId/sourceContextId/hostContextId`，也没有在正常full-screen横屏
  `CALayerHost 852×393`生命周期中读取。因此已否定“错误393×852 Surface靠transform伪装横屏”，未否定
  “exact landscape CAContext target由系统presenter等比呈现”。事务仍`liveBinding=1`但host/client=`393×852`并
  fail-closed；SpringBoard PID=`18099`全程无crash/Jetsam/watchdog termination。
- **152源码边界**：Presenter-owner observer对最多12个真实LayerHost记录`contextId/contextID/sourceContextId/
  sourceContextID/hostContextId/hostContextID`的准确类型与整数值，以及`context/sourceContext/hostContext`
  对象类和身份、frame/bounds。同步setter证据覆盖normal full-screen assign及Home release pre/post，后续
  0/0.05/0.25/1秒继续记录弱引用和Context证据。Scene provider对transaction input/completion、foreground
  lifecycle ready、floating presenter active-hidden四点记录exact Scene/settings/layer-manager、逐layer全部Context
  getter和层身份，和full-screen LayerHost对时。所有日志固定`targetFactoryInvoked=0/layerTargetConstructed=0/
  createForLayerTargetInvoked=0`；不调用target factory、layer-target presenter、transformer、override、frame、
  orientation或Scene mutation。两项定向source guard、完整`tests/run.sh`和RootHide arm64e
  `FINALPACKAGE=1`构建均通过；这些只证明取证面与零调用边界，不证明真机存在持续有效Context ID。
- **152 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-152_iphoneos-arm64e.deb`，
  `685576` bytes，构建时间=`2026-08-26 11:02:17 +0800`，SHA-256=
  `194600ae75759a0990edd0fd740ca1f56ad6c507dd5ee80edf498e20f726db6d`。主/Prefs UUID=
  `989DAEA2-18CE-385D-9A8C-CB4B9268174F` / `3074B243-BA76-349F-8160-0757B3A080E5`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-152/iphoneos-arm64e/Installed-Size 2356/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，无dSYM/object/debug/map文件，entitlements为空。
  Final dylib包含两组v152、六时间点、多命名Context getter和全部零调用标记；不含target factory、layer-target
  presenter、hostTransformer、override、pixel rotation、公开geometry request或App orientation setter调用。
  只读审计目录=`/private/tmp/meiflow-088152-final-audit.3u6AJQ`。后续已安装、重载并核对设备实际主/Prefs UUID一致。
- **152实机裁决**：raw=`/private/tmp/meiflow-088152-live.O2AueR/idevicesyslog-full.txt`，
  `181147801` bytes / `1093618`行，SHA-256=
  `9c71a4bd31be2258384a7a28b77cfd2a0062f9273f5ea192ac796685da7ddf98`。正常王者横屏
  presenter=`852×393`，唯一LayerHost getter为`contextId I16@0:8`，值`1073846246`；BackBoard触摸映射
  明确绑定`sceneID:com.tencent.smoba-default/PID 18344`。Home release pre仍为同ID/remote=1，原setter返回后
  同presenter/view暂存但LayerHost列表空且remote=0，0秒弱引用已nil；其后日志不再出现该ID。小熊猫Scene事务
  input时contentState=0/backgrounded=1/layer signature空；completion/foreground ready才产生不同
  `contextId=918447463`，generic floating presenter的presentationView/LayerHost均为`393×852`并使用该ID。
  因此Home后复用旧横屏Context正式关闭；尚未否定在正确Context活着时预建target并保活。SpringBoard全程
  PID=`18287`且无SpringBoard/王者crash、Jetsam或watchdog termination。
- **153源码边界**：只在main-thread full-screen `assign-presenter`、identifier含
  `SBDeviceApplicationSceneViewController`、presentationView有window且为landscape、remote LayerHost存在、
  LayerHost bounds与root完全一致、唯一非零`contextId I16@0:8`时准入。精确验证
  `UISceneLayerTargetFactory targetForContextID:`类型为`@20@0:8I16`后调用一次；强持有返回target最多30秒，
  不持有source presenter。记录target类层级、相关methods/ivars、Context/object getter、create结果，以及owner
  release setter observation、0/0.05/0.25/1秒follow-up和bounded release；Scene provider继续记录事务Context
  列表，判断target是否保住旧ID。每代相同Context只调用一次；target为空或异常仍不影响原setter和App。
  `createPresenterForLayerTarget:*`、hostTransformer、override、Scene/frame/orientation/reveal均为零调用。
- **153 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-153_iphoneos-arm64e.deb`，
  `689214` bytes，构建时间=`2026-08-26 11:44:25 +0800`，SHA-256=
  `2275fa4eefa34c5c7dc72f668e5c59fb74e85b7059e8dd6f68de478a5bbe82f8`。主/Prefs UUID=
  `E67A8432-3ACE-32C7-A0BE-82FCDCC6598E` / `86610D53-87C9-3432-BFA6-75D844173393`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-153/iphoneos-arm64e/Installed-Size 2372/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，无dSYM/object/debug/map文件，entitlements为空。
  Final dylib包含v153 create/retention/follow-up/bounded-release标记，源码只有一个精确target factory调用点；
  不存在layer-target presenter、transformer、override、pixel rotation、公开geometry request或App orientation
  setter调用。完整`tests/run.sh`退出码为0，日志=`/private/tmp/meiflow-088153-tests.kaKCK7`；只读审计目录=
  `/private/tmp/meiflow-088153-final-audit.Vsc4Iv`。后续已安装、重载并核对设备实际主/Prefs UUID一致。
- **153实机裁决**：raw=`/private/tmp/meiflow-088153-live.H1e9eA/idevicesyslog-full.txt`，
  `88398320` bytes / `571276`行，SHA-256=
  `2ecfbab97532b46ecd7701a6e3d860cabd620b8b8bfff4bb153bb0de89121719`。正确full-screen
  `852×393/contextId=2770423461`通过exact factory返回非nil`_UISceneLayerTargetWithContext`，类只有
  `_context` ivar及`matchesLayer:/isEqual:/hash`，无Context ID getter；target在release及0/0.05/0.25/1秒均
  强持有，并在30秒按边界释放。但Home setter仍`preRemote=1/postRemote=0`，旧LayerHost和BackBoard/Scene
  Context映射消失；后续generic presenter创建新`contextId=1300481340`且为`393×852`。target只保存匹配描述，
  不拥有服务端CAContext；Home后使用旧target路线关闭。SpringBoard全程PID=`18483`且无SpringBoard/王者
  crash、Jetsam或watchdog termination。
- **154源码边界**：153全部identity/landscape/remote/唯一Context/factory门成立后，保存target；在下一主队列
  turn通过raw exact Scene读取`uiPresentationManager @16@0:8`，要求manager.scene同对象且getter ABI精确，再调用
  `createPresenterForLayerTarget:identifier:`的`@32@0:8@16@24`唯一调用点。identifier为进程内唯一
  `meiflow-pre-release-layer-<contextId>-<generation>`；不用priority版本。只保留target和新inactive presenter最多
  30秒，不保留source presenter/Scene；读取identifier/scene/layerTarget/presentationView及lifecycle ABI，记录创建
  是否自动触发owner/remote/view。绝不调用activate、modifyPresentationContext、deactivate、frame/transform/
  orientation/Scene/reveal；到期或换代仅在`invalidate v16@0:8`精确成立时调用一次清理并记录结果。
- **154 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-154_iphoneos-arm64e.deb`，
  `692046` bytes，构建时间=`2026-08-26 12:18:28 +0800`，SHA-256=
  `4e9d74d9b4f8059230f22202524555811e4c68138e1bed2d37c15422a238cf9a`。主/Prefs UUID=
  `E2DF0382-499A-38F7-AD31-4D9E748DF91C` / `ABEC53B4-DF6F-3B17-A44A-832ED4E1108A`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-154/iphoneos-arm64e/Installed-Size 2388/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，无dSYM/object/debug/map文件，entitlements为空。
  Final dylib包含v154 create/lifecycle/bounded-invalidate及全部零activate/mutation标记，源码只有一个无priority
  layer-target presenter调用点；不存在priority版本、hostTransformer、override、pixel rotation、公开geometry request
  或App orientation setter调用。完整`tests/run.sh`退出码为0，日志=
  `/private/tmp/meiflow-088154-tests-final2.zcn2rd`；只读审计目录=
  `/private/tmp/meiflow-088154-final-audit3.U0Z2Sv`。其中create/invalidate日志分别以实际
  `objc_msgSend`是否发生填写invoked位，不把ABI门失败误记为已调用。后续设备运行日志出现154独有
  layer-target presenter阶段，证明该源码路径已生效；本轮未通过SSH再次核对dpkg与payload UUID。
- **154实机裁决**：raw=`/private/tmp/meiflow-088154-live.UhFX9F/idevicesyslog-full.txt`，
  `106050555` bytes / `684412`行，SHA-256=
  `975fce1c61e31f7d5cf3df402866b5ab802a71f03e6d7653b6ba39abac51e211`；focused=
  `/private/tmp/meiflow-088154-live.UhFX9F/focused-owner-retention.txt`，`99433` bytes / `812`行，SHA-256=
  `f90068e63058c512ccd71ec5286f35e1967b2fbb1e12d25c095dbb333f45f1d5`。正确full-screen
  `852×393/contextId=2019777151`先建立；exact manager创建identifier=
  `meiflow-pre-release-layer-2019777151-1`的`_UIScenePresenter`，其`_UIScenePresentationView`同为
  `852×393`。用户返回Home后，inactive presenter在release及0/0.05/0.25/1秒仍活着，但source owner setter
  同步`preRemote=1/postRemote=0`，release前LayerContext含`2019777151`、release后为空；王者PID`18713`
  正常进入`running-suspended-NotVisible`，SpringBoard PID`18665`到采集结束未变，无目标crash、Jetsam、
  Safe Mode或watchdog termination。因此inactive presenter不接管Surface，“增加保留时间”正式关闭。
- **155触发证据**：同次日志中exact `SBTransitionSwitcherModifierEvent`在`12:24:51.705`发布
  `MainTransition / Prepare / application→home-screen`，BackBoard到`12:24:51.710`才把原Context标为inactive，
  source owner到`12:24:52.532`才release，存在约827ms真实交接窗口。现有AppSwitcher通知只在active/resolved
  改变时发布，Home Prepare的`changed=0`不会通知；155新增每次exact Prepare均发布的内部只读通知，不改变原
  AppSwitcher状态/UI合同。
- **155源码边界**：Prepare observer只复制纯值userInfo并`dispatch_async`到下一主队列turn，绝不在系统event
  `description`调用栈内activate。届时重新要求一份唯一weak source owner shadow、source presenter token与V153记录
  一致、原remote LayerHost仍含唯一Context、source/new presenter Scene完全同对象、source/new presentationView均为
  相同landscape bounds，且`activate/deactivate/invalidate`都精确为`v16@0:8`。每generation最多准入一次；只发送
  `activate`，不调用`modifyPresentationContext:`、不持有source presenter、不开第二Scene、不改frame/transform/
  orientation、不挂载/reveal、不接小熊猫/QuickReply。owner setter observer记录是否从source切到exact presenter，
  并在0/0.05/0.25/1秒短行记录owner/remote/Context。30秒到期或换代时，只要实际发送过activate，即使调用后异常，
  也先精确deactivate再invalidate；所有invoked/succeeded位按真实`objc_msgSend`与异常分别记录。
- **155 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-155_iphoneos-arm64e.deb`，
  `698308` bytes，构建时间=`2026-08-26 14:55:44 +0800`，SHA-256=
  `8ea79049d1a29085dade859a9eed505be8a076d1be4e9a6734098cec80c7b9ff`。主/Prefs UUID=
  `17437C7F-F6AF-3477-9B0D-FF9F4C81895C` / `C2635D4A-78C6-3D04-B44D-4CA21E8F4D04`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-155/iphoneos-arm64e/Installed-Size 2404/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，无dSYM/object/debug/map文件，entitlements为空。
  Final dylib含独立Prepare通知及`presenter-created/prepare-gate/activate-result/owner-transfer/0–1秒sample/
  owner-release/bounded-cleanup`短行标记；完整`tests/run.sh`退出码为0，日志=
  `/private/tmp/meiflow-088155-tests-final.XYFbWo`，`49771` bytes / `219`行，SHA-256=
  `e8ac1dc43fe634310c92c139bf628a0f31cba994f3b49280331082c7c55d8246`；只读审计目录=
  `/private/tmp/meiflow-088155-final-audit.zdK7c4`。后续设备出现155独有短行并完成上述真机取证；本轮未通过
  SSH再次核对dpkg与payload UUID，设备生效身份由独有运行路径证明。
- **155实机裁决**：raw=`/private/tmp/meiflow-088155-live.LeT2Lh/idevicesyslog-full.txt`，
  `240442383` bytes / `1377636`行，SHA-256=
  `7162738c00b4ac8d50cd31e1f0f806092d09771069d820644ea64a4e2c8465cf`；focused=
  `/private/tmp/meiflow-088155-live.LeT2Lh/focused-gate-timeline.txt`，`165423` bytes / `1342`行，SHA-256=
  `ad131a5bbf0b06e4fdd1833e5d94d9c2bca9274fb57dbbde8ee2dfe6d7e836fb`。王者原生
  `852×393/contextId=26055615`、target及inactive presenter均成功建立。exact Home Prepare在
  `15:04:06.142`出现；BackBoard到`15:04:06.166`只把同一Context的touchBehavior从foreground改为inactive。
  两个重复Prepare下一turn在`15:04:06.203`均得到`exactHomePrepare=1/uniqueSourceOwner=1/sourceRemote=1/
  exactScene=1/exactLandscapeBounds=1/activate-deactivate-invalidate ABI精确`，但`sourceContextPresent=0`，所以
  `gatePassed=0/activateInvoked=0`。source owner到`15:04:06.973`才release，pre快照又读到
  `26055615/I16@0:8`，post才为空。说明单帧LayerHost数字getter是transition瞬时视图，会假阴性；155没有
  证明active overlap成功或失败。30秒cleanup为`activateWasInvoked=0/invalidateInvoked=1/
  invalidateSucceeded=1`。SpringBoard PID`19259`全程稳定，王者PID`19299`正常挂起，无目标crash、Jetsam、
  Safe Mode或watchdog termination。
- **156源码边界**：保留V153 exact target与V154 inactive presenter，但155 active方法整段从156编译路径撤出，
  不存在active send helper。只在`matchesLayer:`类型精确为`B24@0:8@16`时，对source presentationView有界遍历
  `64 views/128 layers/最多12个LayerHost`，逐个记录layer token/class/frame/bounds、可用Context getter名称/类型/
  值、target matcher invoked/result/exception，并输出短summary。采样固定为Prepare同步、下一主队列turn、
  `+10/+25/+50/+100/+250ms`、source owner setter原实现调用前和调用后；每个Prepare transition/generation只调度
  一组，延迟block只重新解析weak source owner，不捕获source presenter。全程`activate/deactivate/owner setter/
  Scene/frame/reveal=0`，30秒仅按154边界invalidate未激活presenter。若matcher在数字getter缺失时仍唯一为真，才为
  下一功能gate提供证据；若全部为假，转向更早的系统transaction接点，不直接放宽门。
- **156 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-156_iphoneos-arm64e.deb`，
  `697692` bytes，构建时间=`2026-08-26 15:30:32 +0800`，SHA-256=
  `cc9129ea345919fedd57108b8b2cef60c7fe6e692a88ec32c153253cea9443d3`。主/Prefs UUID=
  `FDFA7AB4-7C8F-3953-A8C8-7FECB443BB29` / `F197404E-9EF1-3F46-BE30-FE8B61939C25`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-156/iphoneos-arm64e/Installed-Size 2388/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，无dSYM/object/debug/map文件，entitlements为空。
  Final dylib含`layer-target-match-v156`的candidate/summary、Prepare、release前后和bounded cleanup标记，所有新增
  日志固定`activateInvoked=0/deactivateInvoked=0/ownerSetterInvoked=0`；二进制不含
  `active-owner-overlap-v155/activate-result/owner-transfer/ownerTransferredSynchronously`。完整`tests/run.sh`
  退出码为0，日志=`/private/tmp/meiflow-088156-tests-prebuild.Ui5d1t`，`49771` bytes / `219`行，SHA-256=
  `e019293e28dc5b0739c0223da042dc74a75ba759236a2f9b51c5744845d09e2b`；只读审计目录=
  `/private/tmp/meiflow-088156-final-audit.271PRA`。后续设备出现156独有matcher时间序列并完成上述真机取证；
  本轮未通过SSH再次核对dpkg与payload UUID，设备生效身份由独有运行路径证明。
- **156实机裁决**：raw=`/private/tmp/meiflow-088156-live.fuMu8G/idevicesyslog-full.txt`，
  `158632707` bytes / `1018618`行，SHA-256=
  `ba2cb48ae6b2fe446da97fa774cc66dd339d7f000e6b512985bf72ecec2d568b`；focused=
  `/private/tmp/meiflow-088156-live.fuMu8G/focused-layer-target-match.txt`，`78121` bytes / `523`行，SHA-256=
  `b2e1432b4b13d7afa3c08a776045f25b971b1f7ff2293c11361364e56145537d`。王者source
  `852×393/contextId=1911003970`、target=`_UISceneLayerTargetWithContext`、matcher ABI=`B24@0:8@16`。
  Prepare同步、下一turn、`+10/+25/+50/+100/+250ms`和owner release pre各有一个CALayerHost，matcher均实际调用，
  但每次都抛`NSInvalidArgumentException: -[CALayerHost contextID]: unrecognized selector`，没有一次正常返回。
  transition Host小写`contextId=3101713699`；release-pre换成另一个Host且小写值精确为source
  `1911003970/I16@0:8`，仍同样异常；release-post Host为0。由异常可直接确认target matcher参数必须实现大写
  `contextID`，它不是CoreAnimation CALayerHost。`activate/deactivate/ownerSetter=0`，30秒invalidate成功；
  SpringBoard PID`19434`稳定、王者PID`19472`未异常退出，无目标crash、Jetsam、Safe Mode或watchdog termination。
- **157源码边界**：从当前source presenter的exact Scene读取`layerManager`与`layers`对象getter，枚举最多16个模型并
  逐个输出token/class/hierarchy/identifier、大写`contextID`和小写`contextId`的available/types/value。只有大写
  getter同时available且精确`I16@0:8`才`matcherEligible=1`并调用`matchesLayer:`；否则只记录，调用数为0。
  presentationView仍有界遍历`64 views/128 layers/最多12个CALayerHost`，但Host loop只记录frame/bounds和lowercase
  Context关联，源边界反向禁止matcher调用。summary分别记录Scene/layerManager/layers class与getter ABI、observed/
  captured model count、contextID exact count、matcher eligible/invoked/true/exception以及Host关联。采样仍为Prepare同步、
  下一turn、`+10/+25/+50/+100/+250ms`和owner release前后；延迟block仅重解析weak source owner。155 active代码继续
  编译排除，新增路径固定`activate/deactivate/ownerSetter/Scene/frame/reveal=0`，30秒只invalidate未激活presenter。
- **157 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-157_iphoneos-arm64e.deb`，
  `698500` bytes，构建时间=`2026-08-26 16:02:49 +0800`，SHA-256=
  `3d8a64dc4162daa44fbc12649dadcc1477a137d5b88cd794dbf4043ed7aa7cbf`。主/Prefs UUID=
  `59B5737F-18E8-38F3-817C-A786199CAACC` / `49C46A04-EA2A-3E4A-AA37-658D582C7201`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-157/iphoneos-arm64e/Installed-Size 2404/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，无dSYM/object/debug/map文件，entitlements为空。
  Final dylib含`scene-layer-target-match-v157`的Scene-layer candidate、host-correlation、summary、Prepare/release/
  cleanup标记；host-correlation固定`matchesLayerInvoked=0`，二进制不含156错误stage或155 active标记。完整
  `tests/run.sh`退出码为0，日志=`/private/tmp/meiflow-088157-tests-prebuild.doRsC5`，`49771` bytes / `219`行，
  SHA-256=`68a47971861c24afc86903e0d2123a36ad50f9dcd97b0cdc3971052051344ce1`；只读审计目录=
  `/private/tmp/meiflow-088157-final-audit.ym7m5g`。后续设备出现157独有Scene-layer matcher时间序列并完成上述
  真机取证；本轮未通过SSH再次核对dpkg与payload UUID，设备生效身份由独有运行路径证明。
- **157实机裁决**：raw=`/private/tmp/meiflow-088157-live.v0qund/idevicesyslog-full.txt`，
  `113845569` bytes / `710834`行，SHA-256=
  `41325ff9a856a6daba5e2ebcad28ec8e4774987398923206df9594262d7e4f8a`；focused=
  `/private/tmp/meiflow-088157-live.v0qund/focused-scene-layer-match.txt`，`102163` bytes / `588`行，SHA-256=
  `423cc39d8e65346b597863d9f51a5be115f5e4eee7bb28994e45eff01e029d81`。exact Scene=
  `0x280c53a80`、manager=`FBSceneLayerManager 0x2874d43f0`、layers=`__NSFrozenOrderedSetM`且固定2项。
  source `FBSceneLayer 0x282197a00/contextID=4018120400/I16@0:8`在Prepare同步、下一turn、
  `+10/+25/+50/+100/+250ms`及owner release前后九点均matcher true；aux
  `0x282194c80/contextID=406648542`均false。每点`contextIDExactCount=1/matchesTrueCount=1/exception=0`，累计
  18次调用、9 true/9 false。Prepare期间Host为transition `372392590`，release-pre出现source/aux两个Host，
  release-post Host=0但model仍match；因此唯一matcher可作identity，不能单独作Surface存活。`activate/deactivate=0`、
  30秒invalidate成功；SpringBoard PID`19574`稳定、王者PID`19634`未异常退出，无目标crash/Jetsam/Safe Mode/watchdog。
- **158源码边界**：157 Prepare handler保留全部只读时间序列，并在`prepare-next-turn`样本之后调用唯一active attempt。
  重新准入要求当前target/presenter generation与Context一致、尚未尝试、transition ID一致；唯一weak source owner及
  source presenter token精确；source/new presenter Scene同对象且token/ABI精确；最多16个Scene layer中所有合法
  `contextID I16@0:8`都实际matcher、恰好一个Context exact、恰好一个matcher true、两者同对象且零异常；source
  presentationView至少一个Host、source/new bounds一致landscape；activate/deactivate/invalidate均`v16@0:8`；距原
  30秒cleanup至少5秒。门后每generation只发送一次activate，记录invoked/succeeded与同步owner转交，owner hook只接受
  `source presenter→retained presenter/replace/same Scene/setter integrity`。0/0.05/0.25/1秒记录new presenter Host/
  source Context；+0.25仍非current owner或无remote/source Context立即早清理。任何实际activate（即使后续异常）清理时
  都先deactivate再invalidate；成功也在原30秒边界清理。不调用modify context，不显示、不改Scene/frame/orientation、
  不接小熊猫/QuickReply/Mini。
- **158 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-158_iphoneos-arm64e.deb`，
  `704178` bytes，构建时间=`2026-08-26 16:33:55 +0800`，SHA-256=
  `b7755717bca7719336ca3c9d70e4b547074f5686be2882491efdce0702cd7b6b`。主/Prefs UUID=
  `B1AED64F-B8A0-3AFF-8503-FAF2BD98EA4A` / `88F72CF1-4E66-3A08-910F-6A9ECA7273B7`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-158/iphoneos-arm64e/Installed-Size 2420/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，无dSYM/object/debug/map文件，entitlements为空。
  Final dylib含`active-owner-handoff-v158` gate/activate-result/owner-transfer/0–1秒sample/owner release/cleanup，
  以及157 Scene-layer matcher标记；不存在context/Scene/frame/reveal正向突变标记。完整`tests/run.sh`退出码为0，
  日志=`/private/tmp/meiflow-088158-tests-prebuild.etzvsK`，`49771` bytes / `219`行，SHA-256=
  `499519a87e91acb8513ede44e48b61c48862bdfe62356dc9df26d3cee6b3f9af`；只读审计目录=
  `/private/tmp/meiflow-088158-final-audit.CsmtSB`。后续设备已运行158独有路径并完成下述真机取证。
- **158真机裁决**：raw=`/private/tmp/meiflow-088158-live.4bz7wa/idevicesyslog-full.txt`，
  `236887536` bytes / `1265437`行，SHA-256=
  `8bc9b63ee1a24536804361a7869a43d8602c688d1822d27b91abf810daa5647f`；focused=
  `/private/tmp/meiflow-088158-live.4bz7wa/focused-v158.txt`，`51083` bytes / `81`行，SHA-256=
  `d794c270e83948ac4316931d790918fd6467921549612e3169eddb931c971da5`。王者exact Scene=
  `0x28172ce40`、source presenter=`0x280221a90`、retained presenter=`0x280220af0`、source Context=
  `2183031448`。gate所有identity/liveness/ABI条件通过；`activate`同步成功且无异常，系统新owner=
  `0x280221d60`以`nil -> retained / assign-presenter`接入，新presentationView=`0x63b3d11c0`在
  0/0.05/0.25秒均`remote=1/contextPresent=1`。158错误只接受source→retained replace，故记录
  `currentOwner=0`并在0.25秒调用cleanup；紧随其后的target owner `release-to-nil`是deactivate同步结果，
  不是系统自动拒绝。SpringBoard PID`19746`稳定；王者PID`19791`未退出，清理后进入
  `running-suspended-NotVisible`，无目标crash/Jetsam/Safe Mode/watchdog。
- **159源码边界**：active准入的唯一owner事务改为fresh owner seed：pending generation必须精确、
  `previousPresenter=nil/newPresenter=retained/transition=assign-presenter`、owner非source、owner/new presenter
  Scene与retained Scene同对象、setter主线程且原调用已返回、参数/owner state未被observer修改、base hook IMP
  完整，并且new presenter已经出现exact Context Host。成功记录target owner token；随后只在原source owner token
  对原source presenter执行`release-to-nil`时标记source released。0.25/1/3/10秒持续验证target owner、remote
  Host和Context；0.25秒缺target或Host早清理，3秒未见source release也早清理，成功仍在原30秒边界
  `deactivate -> invalidate`。replace-only准入不作为fallback保留；业务小窗、冷启动、后台热启动和几何不改。
- **159 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-159_iphoneos-arm64e.deb`，
  `705330` bytes，构建时间=`2026-08-26 17:30:41 +0800`，SHA-256=
  `175c9250eb34318aa7e6019333770a7790e8b2ee6db1eb81ee26415c97fc524c`。主/Prefs UUID=
  `7FDB0E44-CD98-3999-BB3C-4B1E7EF7430A` / `CDEEE4AA-72AE-3C9D-99DC-B934007BC4FC`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-159/iphoneos-arm64e/Installed-Size 2420/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，entitlements为空，无dSYM/object/debug/map文件。
  Final dylib含8个`active-owner-handoff-v159`阶段标记及唯一owner-assignment/source-release/10秒sample，
  不含v158、旧owner timeout或context/frame/reveal正向突变标记。完整`tests/run.sh`退出码0，日志=
  `/private/tmp/meiflow-088159-tests-final.log`，`49645` bytes / `219`行，SHA-256=
  `0c3078dc2754d56bf59223f9e1e2cdab7e61f5b2951869727f5f07d20fb9ff75`；build日志=
  `/private/tmp/meiflow-088159-build-final.log`，`8505` bytes / `106`行，SHA-256=
  `9dac74f3b234b66c5291b20154d5e3d46592525224570b98c89c0b1755890e3d`；只读审计目录=
  `/private/tmp/meiflow-088159-final-audit.ezNncL`。后续设备已安装并核对实际主UUID与该包一致，完成下述真机取证。
- **159真机裁决**：raw=`/private/tmp/meiflow-088159-live.9jVZDv/idevicesyslog-full.txt`，
  `150116290` bytes / `903816`行，SHA-256=
  `a75e405a02f1dee4f311df6d9f81b7e739b1e7ccf4a99d4f06f6b118fde50d55`；focused=
  `/private/tmp/meiflow-088159-live.9jVZDv/focused-v159.txt`，`33878` bytes / `41`行，SHA-256=
  `19a9c44ad32c5aef228be232415b9ca6c2525d5a418d8fe04653208e913d7f28`。gate以Scene=
  `0x280dd3000`、source owner/presenter=`0x281bb0e60/0x281bb1770`、retained presenter=
  `0x281bb1ae0`、Context=`893885573`全部通过；target owner=`0x2818889b0`正确current。source在约0.79秒
  精确release，1秒采样target仍`currentOwner=1/remote=1/hostCount=4/contextPresent=1`。随后FrontBoard
  `Logical Deactivate`完成，同一王者PID`19974`在约1.15秒转`Suspended/Background`；3秒时owner与
  presentationView仍在但`remote/host/layers=0`，随后以`source-context-host-missing`对称清理成功。
  SpringBoard PID`19921`稳定，无目标crash/Jetsam/Safe Mode/watchdog。结论：presentation owner handoff
  已通过，缺口是独立Scene execution/visibility lease。
- **160源码边界**：`MFSmallWindowTaskBridge`新增token化exact Scene protection lease；lease仅弱持Scene并保存
  identifier/token，结束时先移除自身token，再检查其他temporary lease与正式protected session，绝不误删并行保护。
  target fresh assignment/真实Host成立后立即建立lease；existing Workspace hooks可从background集合移除该Scene并将
  exact deactivation reasons清零，分别记录`scene-protection-began-v160`、`scene-deactivation-suppressed-v160`和
  `scene-protection-ended-v160`。0.25/1/3/10秒增加`sceneProtectionActive`门；cleanup始终先结束lease，再
  deactivate/invalidate。160不调用`FBUpdateSceneTransaction`、不申请独立RBS assertion、不挂载Shell、不改业务路由。
- **160 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-160_iphoneos-arm64e.deb`，
  `707496` bytes，构建时间=`2026-08-26 18:05:02 +0800`，SHA-256=
  `8c99a54c95dd77c5a4b9844ddd711e7e88c995ea4925b050bb7d22202e04bfe9`。主/Prefs UUID=
  `3313B485-5326-3334-9F34-C8934359144E` / `DFA90FC7-42C9-3317-9B86-0C0CD6624F3A`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-160/iphoneos-arm64e/Installed-Size 2420/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，entitlements为空，无dSYM/object/debug/map文件。
  Final dylib含9个`active-owner-handoff-v160`阶段、scene protection begin/deactivation-suppressed/end及10秒sample；
  不含v159/v158 active stage、context/frame/reveal或Shell正向突变标记。完整`tests/run.sh`退出码0，日志=
  `/private/tmp/meiflow-088160-tests.log`，`49771` bytes / `219`行，SHA-256=
  `b8a16ad621b041b2d3bc086b09048f342f8434b9d4166cd66b9a474339f01bd3`；build日志=
  `/private/tmp/meiflow-088160-build.log`，`8505` bytes / `106`行，SHA-256=
  `9a89cccf4763e7e6acf0d550f801035ae01962957795e830dcabb6b33297d314`；只读审计目录=
  `/private/tmp/meiflow-088160-final-audit.hMEnKs`。后续设备已安装并核对实际主UUID一致，完成两轮下述取证。
- **160两轮真机裁决**：首轮raw=`/private/tmp/meiflow-088160-live.GV7uPO/idevicesyslog-full.txt`，
  `86755794` bytes / `546874`行，SHA-256=
  `c82629b2c61854bc554940f724cd2ac4963c02e99f873cbf5cc20b4184a7c3e2`；App source证据创建后约24.44秒
  才Home，剩余约5.56秒低于12秒门，active未执行。第二轮raw=
  `/private/tmp/meiflow-088160-live2.TMuP8A/idevicesyslog-full.txt`，`59471485` bytes / `352181`行，SHA-256=
  `b562da61caab323dc3cf7d94f01f803ae652510924db6a34a93c4d09ce0aa07b`；约1.15秒即Home，排除时间问题。
  stale-context focused=`/private/tmp/meiflow-088160-live2.TMuP8A/focused-v160-stale-context.txt`，`10250`
  bytes / `16`行，SHA-256=`7ae9f2c93f0da1cae52c4789a6e19ce9b9a50d6427787f54eb3912f7fb75c40f`。
  early target=`1025325218`，Prepare唯一Scene layer=`951895879/matches early=false`，transition Host=
  `1487913237`，release-pre真实Host=`951895879`；matcher无异常。故active/protection仍为0，不能裁决TaskBridge；
  断点是warm-resume context generation变化。
- **161源码边界**：Home Prepare枚举当前exact Scene最多16个layer并精确读取大写`contextID I16@0:8`。早期target
  对候选恰好一个matcher true时仅用于选择；若零true，仅在合法候选恰好一个时选择`single-current-layer`；多候选且
  无early match、任何matcher异常或调用数不完整均停止。以当前contextID调用一次factory创建fresh target，再对全部候选
  复验恰好一个true且必须命中所选layer；随后用同Scene PresentationManager创建fresh presenter，验证同Scene、同横屏
  bounds、source Host和activate/deactivate/invalidate ABI。全部通过后原子提升generation、安装fresh target/presenter，
  旧inactive presenter立即invalidate；early target不activate也不作fallback。fresh对象重新获得30秒有界期，再进入161
  owner assignment与160 TaskBridge protection。失败只清理fresh候选，不改Scene/业务。
- **161 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-161_iphoneos-arm64e.deb`，
  `710016` bytes，构建时间=`2026-08-26 18:30:55 +0800`，SHA-256=
  `84b4433d56e8821c0151e9251b9450cd8cf3fb45cac3b0f5fbd383be0b8b62fe`。主/Prefs UUID=
  `DB082CBB-CB09-3453-BFB7-C63EA1130213` / `A3A772D6-E5F2-3EC2-88CC-730B1C425E02`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-161/iphoneos-arm64e/Installed-Size 2436/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，entitlements为空，无dSYM/object/debug/map文件。
  Final dylib含9个active v161、3个prepare-time target、single/early选择、fresh install/old invalidate、160 Scene
  protection和10秒sample标记；不含v160/v159 active stage、context/frame/reveal/Shell正向突变。完整测试退出0，日志=
  `/private/tmp/meiflow-088161-tests.log`，`49771` bytes / `219`行，SHA-256=
  `983eaa0be84f2db88a437904f0de10314b287e72f1c16532d7a9baf7e48acb95`；build日志=
  `/private/tmp/meiflow-088161-build.log`，`8505` bytes / `106`行，SHA-256=
  `c91647f10cbc989d0ec99ec99c51b2a846de8ae7611302efaa3728edd3e90bf7`；审计目录=
  `/private/tmp/meiflow-088161-final-audit.YsTpYx`。后续设备已安装并核对实际主UUID一致，完成下述真机取证。
- **161真机裁决**：raw=`/private/tmp/meiflow-088161-live.Jmd3lT/idevicesyslog-full.txt`，
  `136221653` bytes / `815472`行，SHA-256=
  `72700aec5aad99cd46bc150eb20c8d9f4dc26502d14583cf000048c9b4598c64`；focused=
  `/private/tmp/meiflow-088161-live.Jmd3lT/focused-v161.txt`，`18906` bytes / `22`行，SHA-256=
  `1097dd2040360c5829cdc421fb5c98fcaae4ccfedff2c8a49b2ceb83d9c441c7`；identifier focused=
  `/private/tmp/meiflow-088161-live.Jmd3lT/focused-v161-identifier-classification.txt`，`23942` bytes /
  `28`行，SHA-256=`b4587407a5d184494cec7f93c69758c1012885eacfa7eb5f525d152afcb7fccb`。
  prepare-time current layer=`0x2810aeac0/contextID=1850765298`，fresh target matcher唯一true，fresh presenter=
  `0x282ba4410`同Scene/852×393，old presenter invalidate成功，gate通过；系统owner=`0x282ba9450`setter确实
  `nil→fresh`，direct Scene-layer样本0/0.05/0.25秒均view=`0x831d6d920`且Host/context exact。fresh identifier
  却是`meiflow-prepare-layer-*`，不满足通用relevant白名单，setter证据跳过view traversal，故current误记0并在0.25秒
  主动清理。cleanup release反向证明owner真实存在；TaskBridge仍未开始，无crash/Safe Mode。
- **162源码边界**：fresh identifier改为`meiflow-pre-release-layer-prepare-<context>-<generation>`，复用唯一
  canonical classifier并与early `meiflow-pre-release-layer-<context>-<generation>`保持distinct；gate新增
  `freshIdentifierCanonical/freshIdentifierDistinct`，owner assignment日志固定`viewTraversalSkippedByIdentifier=0`。
  硬边界明确禁止active方法再出现`meiflow-prepare-layer-`。fresh target/presenter、owner predicate、TaskBridge和清理不改。
- **162 Final候选身份**：`packages/com.xcode.meiflow_0.8.8-162_iphoneos-arm64e.deb`，
  `709904` bytes，构建时间=`2026-08-26 18:47:18 +0800`，SHA-256=
  `8388449fe407cc1358689923e4c37df03066315cd4d12fe8b5bc3e3834fd98dd`。主/Prefs UUID=
  `9DDE1DDF-F081-3C3E-B41D-D1F5731EDFD0` / `B2B8812C-C9D0-322B-9642-8293C9B837ED`；均为
  `arm64e/minos17.1/SDK26.2`。control=`0.8.8-162/iphoneos-arm64e/Installed-Size 2436/firmware
  >=17.1.1 && <17.1.2`；六个payload plist lint通过，entitlements为空，无dSYM/object/debug/map文件。
  Final dylib含9个active v162、3个prepare-time v162、canonical/distinct/view traversal与160 Scene protection标记；
  不含v161/v160 active stage、旧fresh前缀、context/frame/reveal/Shell正向突变。完整测试退出0，日志=
  `/private/tmp/meiflow-088162-tests.log`，`49771` bytes / `219`行，SHA-256=
  `d33f158baf439d7b9fa17d63cca5396f2e8da7803bf4d8f7736de0eac8baa26e`；build日志=
  `/private/tmp/meiflow-088162-build.log`，`8505` bytes / `106`行，SHA-256=
  `de7a3c93b7b1e1bc6be6356f540bc3ef15484364115d9d55945346348cc425a5`；审计目录=
  `/private/tmp/meiflow-088162-final-audit.AB4co2`。尚未上传、安装、重载或真机取证。
- **实机矩阵**：每格先测 Lightweight direct open，再测 Mini、Mini 中切换底层方向、Mini restore、
  close/reopen：①竖 Home→微信；②竖 Home→王者；③横王者→微信；④横王者→横屏 App。每次要求
  主 display primary 不被错误切换、目标 Scene bounds 为原生短×长或长×短、仅一个 target Scene、
  client layer/host aspect 一致、内容完整正向可滑动。Mini 必须与 Lightweight 同向，关闭后第一击
  回底层 App；任一全屏目标/Home 闪现、空 host、双 Scene、触摸反向、Safe Mode/crash 立即停止。

### D0.Q `0.8.8-78–83` QQ/抖音头像 Dock 与通知下滑精确会话

- **状态**：78–80依次闭合IPC、通知身份、真实cell与抖音sessionId；81锁定当前QQ/Aweme列表、身份与原生selection ABI。82真机进一步证明QQ已构建66条会话但在client normalization同步拒绝，抖音库存仍依赖进入私信列表、离屏头像被占位覆盖，冷进程通知缺current-generation映射。83改为QQ值域规范化+拒绝原因、抖音进程级`chatDict`库存、列表selection/高层transfer双路由、头像保真异步补齐和事件驱动settle，当前待真机。微信原transport/store/adapter、通知thread规则、键盘与小窗生命周期代码未改。
- **77 唯一证据源**：最终实时日志 `/private/tmp/meiflow-08877-live.VKq5uH/springboard-qq-aweme-meiflow.txt` 为 `215044` bytes、SHA-256=`89e0cf5fa7d288ad4296fdebdcca123ffb1f2b9f22ee1f83a9ea7fa0a4f487b7`；同次 current logarchive tar 为 `252825600` bytes、SHA-256=`0ac78e74664abe9c1c1b36920f7d89efbef014d15856ff3445d91291b8ae233d`。SpringBoard 全程 PID 25794、无 77 新 crash。
- **身份结论**：抖音 `notificationRequest.threadIdentifier` 稳定 22 字符，页面 `conversationID` 为 33 字符、`conversationShortID` 为 19 字符；QQ thread 稳定 19 字符，C2C `peerUid/peerUin` 为 24/10 字符，Group 为 9/9 字符。同一进程 HMAC 指纹证明 thread 不是聚合页面 ID 的原值。78 只接受形状锁定且 Store 中唯一的紧凑身份包含关系：QQ `19-char thread -> 9/10-char peerUin`，抖音 `22-char thread -> 19-char conversationShortID`；零匹配或多匹配返回 nil。
- **与微信一致的业务顺序**：不执行、不模拟系统 notification action。banner 只产生本平台 opaque handle；SmallWindow 先完成 Lightweight owner、Registry、SurfaceLease 稳定提交，再等待 current-generation rebind；随后发平台 connector；页面 getter settled 一致才 ACK success。超时、旧 generation、未知 handle、native anchor 缺失、connector 异常或 settled 不一致都保留普通对应 App Lightweight。
- **平台隔离**：微信继续使用 `sessions-v2.plist` 和现有 `MFQuickReplyTransport`；QQ/抖音分别使用 `sessions-qq-v1.plist`、`sessions-douyin-v1.plist`，并通过同一受限 Mach port 的保留 message ID `100–103` 管理各自 generation/clientNonce/serverNonce/snapshot/pending activation。三个 bundle 的 Store、固定 handle、黑名单、当前 native anchor、connector 与 ACK 不互通；只共用 Dock View、纯投影排序和通用 SmallWindow shell。
- **QQ adapter**：精确门为 `com.tencent.mqq / QQ / 9.3.35 / 9.3.35.609`。82仅走 `QQRecentController.msgListViewPart` offset `2114740` → `NTMsgListViewPartDeprecated sessionRawData/sessionIndexMap/view` offsets `149965068/149965516/149963280`。元素必须是 `OCRecentContactInfo`，以exact `chatType/peerUid/peerUin` offsets `103705240/103705292/103705312` 建身份，通过diffIdentifier/peerUid/peerUin/contact候选在App当前index map唯一重解析row，再调用已观察的 `collectionView:didSelectItemAtIndexPath:` 原实现。列表与聊天stack分别固定1/2，chat态先无动画root-reset；settled继续用AIO context。旧RecentContactService/RecentController push路线已从生产删除。
- **抖音 adapter**：精确门为 `com.ss.iphone.ugc.Aweme / Aweme / 39.9.0 / 399017`。82对每个 `AWEIMChatModel` 调用exact `conversation` offset `524127640`，要求返回对象在最多3层runtime superclass内回到 `TIMXOConversation`，再以 `identifier/shortID` offsets `613281684/613281840` 构建28/33字符conversationID + 19字符ShortID，且model `sessionId == identifier`。枚举使用model `avatarImage`；激活每次重查当前row，通过bounded root base/dynamic-subclass、child containment、same window/scene后调App原table selection并settled ACK。
- **Dock/设置**：`MFSmallWindowSessionContext` 仅允许微信、QQ、抖音三个 bundle 拥有 Dock coordinator；coordinator 按 bundle 选择 snapshot/activation transport，仍直接调用唯一纯排序策略。QQ/抖音黑名单页面已从占位页改为读取各自 Store、显示可恢复记录；常用开关仍是全局产品开关，固定和黑名单按平台隔离。头像 getter/cache 尚未得到两平台完整 ABI，78 对已点击可见 cell 使用真实图像，对无法安全取得头像的会话使用平台占位图，不因头像缺失丢会话。
- **诊断退出**：`MFPlatformConversationABIDiagnosticProbe` 与 `MFPlatformConversationGetterDiagnosticProbe` 源码保留审计，但都不在 Makefile 或 `%ctor` 生产启动中；通知入口不再记录诊断 thread/HMAC/schema。新增 `MFPlatformQuickReplyProductionSourceTests` 反向守卫这些边界。
- **离线验证**：`./tests/run.sh` 全部通过；新增平台 Store 文件隔离、跨平台 handle 不互认、thread形状/包含关系正负例、生产 adapter/connector/notification source guard。`git diff --check`、六个 payload plist lint、arm64e/minOS/control/关键字符串检查通过。
- **冻结代码**：commit=`3b92b01020fa6e0277374e8648ab5325c25b0ab3`，tag=`meiflow-0.8.8-78-code`。
- **候选身份**：`packages/com.xcode.meiflow_0.8.8-78_iphoneos-arm64e.deb`，`623102` bytes，构建时间=`2026-08-18 17:07:27 +0800`，SHA-256=`dee973d6ce2ee92e741b1df2fe1b6d2df448ffaa1e43417737b9e96f365b2b87`。主/Prefs UUID=`BB885C1D-A81C-3CE5-A761-207B18D7C136` / `DFC45DB8-6838-3C2A-9FD8-3CB0C574562F`；主 Mach-O=`arm64e / minos 17.1 / SDK 26.2`。control=`Package com.xcode.meiflow / Version 0.8.8-78 / Architecture iphoneos-arm64e / Installed-Size 1996 / firmware >=17.1.1 && <17.1.2`。包内 QuickReply Sandy profile 只新增 QQ/抖音到原微信 allowlist；存在两个平台 Store/生产事件字符串，不存在 getter diagnostic `event=started`。
- **最小真机验收**：安装后先核对 dpkg/实际 dylib UUID/78 独有 `platform-quick-reply-adapter event=started`。QQ、抖音各做：① 冷启动列表等待 Dock；② A/B 手动进入后回列表，检查头像/去重/当前环；③ Dock A↔B 连续切换，要求每次 `activation-enqueued -> activation-settled matched=1 -> client-ack accepted=1`；④ 杀 App 后重新打开小窗，检查 current-generation rebind；⑤ A/B/A 通知下滑，要求 `uniqueHandle=1`、先稳定 Lightweight、最终 `exactConversationRouted=1`；⑥ 未建档/歧义负例只打开普通 App Lightweight。任何 Safe Mode、App crash、错误会话或全屏 owner 抢占立即停止测试并回退 77。
- **78 首轮证据**：实时日志 `/private/tmp/meiflow-08878-live.OkGatc/qq-douyin-quickreply-live.txt` 为 `49161` bytes、240 行、SHA-256=`6d38686b226311690be762eea6bb2c9430edcebfe54a53e109ff3c1183edb482`；focused 为 `5773` bytes/26 行。设备 `dpkg=0.8.8-78`、实际主 UUID=`BB885C1D-A81C-3CE5-A761-207B18D7C136`。QQ/抖音均 `hook-install complete=1` 且手动会话页面识别成功；但两边反复 `libsandy-profile result=-1 -> mappings=0`，没有 hello/publish/snapshot。代码对照锁定 78 错误查找不存在的 `SandyApplyProfile`，而已验证实现均使用 `libSandy_applyProfile`。因此 Store 为空，两个通知虽 `threadPresent=1` 仍为 `uniqueHandle=0/exactConversationRequested=0`；不能据此否定 thread 规则。
- **78 次级断点**：QQ 页面记录为 `nativeAnchor=0/connectorAnchor=0`，证明 `RecentContactService jump...` 存在但不是当前列表点击实际路径；同轮没有 QQ list-service hook/list enumeration。抖音 `chatList` 两次报告 `20/40` 项但 `accepted=0`，说明列表 getter 正确而元素身份模型假设错误；手动进入会话后抖音 `nativeAnchor=1/connectorAnchor=1`，所以其选择 connector 方向保留。
- **79 IPC 修复**：平台 transport 改为与微信完全一致的 RootHide-aware libsandy 路径和真实导出 `libSandy_applyProfile`；禁止旧 `"SandyApplyProfile"` 字符串。hello 和 publish 各自最多 4 次，延迟 `150/350/700ms` 有界重试；`session-invalid` 只清 server nonce 后重握手，最终失败仍返回空映射，不放宽身份或 Store 门。
- **79 QQ 取证**：新增 exact `QQRecentController -pushViewController:animated:` types=`v28@0:8@16B24`、offset=`226670668` 的 predecessor/post-install 双验证 hook。只记录 destination class、push 前后 stack 数、top 是否为 destination、destination 是否能取得完整 AIO context；明确 `destinationRetainedByProbe=0/navigationMutatedByProbe=0`。同时补 `getRecentContactListWithCb:` 是否实际进入的独立日志。79 不缓存/强推旧 controller，不把该诊断入口提前写成生产 connector；返回 QQ 列表时清 selected 并发布真实列表态。
- **79 抖音取证**：在 `chatList reported>0/accepted=0` 时只执行一次 bounded topology：exact list `viewModel` offset=`524087800`、exact `AWEIMChatListControllerViewModel -cellViewModels` offset=`523856752`，记录 chatList/cellViewModels 的数组数量、首元素 class 和可解析数量；每个首元素最多输出 24 个含 conversation/short/chat/session/identifier/avatar/unread/model token 的 direct method 元数据。日志不含任何 ID、昵称、消息或指针，不改变 navigation/Dock/Store。
- **79 冻结代码**：commit=`15379e3e85545f8bb67b0ae15ae98d18f397d49e`，tag=`meiflow-0.8.8-79-code`。
- **79 候选身份**：`packages/com.xcode.meiflow_0.8.8-79_iphoneos-arm64e.deb`，`625298` bytes，构建时间=`2026-08-18 17:37:08 +0800`，SHA-256=`b4a1e9a70fcd81c2b43110081db84d06c56f5f58453634d46ed371ca38ce4d00`。主/Prefs UUID=`FFC6158A-AF69-3581-9E87-CD939E401C55` / `C4DF9F9F-98E2-3937-8EE3-DFABFADA9AF3`；主 Mach-O=`arm64e / minos 17.1 / SDK 26.2`。control=`0.8.8-79 / iphoneos-arm64e / Installed-Size 1996 / firmware >=17.1.1 && <17.1.2`。六个 payload plist lint 通过，包内存在真实 libSandy symbol、bounded handshake、QQ native route 与抖音 topology 字符串。
- **79 最小真机**：QQ/抖音各自冷启动列表→会话 A→返回列表。首先必须得到 `libsandy result=0/symbolPresent=1 -> hello-accepted -> handshake-ready -> publish-accepted -> mappings>0 -> snapshot items>0`。QQ 还必须出现 `qq-native-route-observed` 与 destination/context 布尔；抖音必须出现一组 `douyin-model-topology/method`。随后只对已经建档的同一会话通知下滑一次，验证 `uniqueHandle` 是否从 0 变 1；QQ Dock 点击和抖音冷列表全量头像暂不作为 79 通过条件，待新 ABI 证据进入下一生产包。
- **79 真机结果**：完整日志 `/private/tmp/meiflow-08879-live.v6MgfH/qq-douyin-quickreply-live.txt` 为 `228689` bytes/806 行、SHA-256=`02e79c5a658c58dfc4d1098965aa793aadbb69a9d840a49a8221ecf76e0962c4`；focused 为 `45117` bytes/163 行、SHA-256=`6399ae132d042f8e3075550c494456e48467d06db292de0e800eb17d84d5dc57`。两平台均首次 `libsandy result=0/symbolPresent=1 -> hello-accepted -> handshake-ready`；QQ 4 次、抖音 5 次 publish 全部 mapped，IPC修复通过。截图与日志共同确认两边只在手动进入页面后新增一项：QQ使用蓝色Q占位头像，抖音使用真实cell头像。
- **79 点击与通知断点**：QQ 8 次、抖音 7 次 Dock 点击全部到达 activation/ACK，但 15 次均 `success=0/not-ready`，所以不是触控失效。QQ `nativeAnchor=0/connectorAnchor=0`，且 list-service 与 RecentController push 两个真实调用事件均为0，三个候选均不是当前NT消息列表路径。QQ已有1条Store记录时通知仍 `threadPresent=1/uniqueHandle=0`，正式否定thread包含peerUin规则。抖音通知 `uniqueHandle=1/exactConversationRequested=1` 已通过，失败在App row重解析。
- **79 抖音模型证据**：`chatList=20`、首元素 exact `AWEIMChatModel`；direct `sessionId @16@0:8 offset=524127672`、`conversation @16@0:8 offset=524127640`、`avatarImage @16@0:8 offset=524115272`、`unreadCount q16@0:8 offset=524127776`。`viewModel` exact但 `cellViewModels` 当前不是非空NSArray，所以80直接使用chatList模型，不继续走cellViewModels。
- **80 抖音生产边界**：selection hook在调用App原实现前按当前row取得exact AWEIMChatModel.sessionId，并优先使用model.avatarImage；页面settled后，sessionId必须与页面conversationID/ShortID满足exact或有界包含关系才写入current-generation `nativeListIdentity`。Dock/通知激活每次重新枚举chatList，按该sessionId唯一定位当前row；未验证关系、零/多匹配、section/row不合法继续not-ready。这样不重放未经验证的旧indexPath，也不把sessionId写入IPC/日志/持久层。
- **80 QQ边界**：返回QQRecentController时遍历既有view树，只选择含NTMsgList可见cell的UICollectionView；记录delegate/dataSource/cell元数据。若delegate真实实现 `collectionView:didSelectItemAtIndexPath:` 且types=`v32@0:8@16@24`、image=`QQ`、predecessor/post-install双验证成立，则只观察App自己的selection，在原调用前从被点cell提取头像；不修改navigation、不重放selector、不把它提前当connector。因此80目标是让已访问QQ会话显示真实头像并取得下一connector证据，QQ Dock点击仍不是承诺通过项。
- **80 QQ通知**：删除已被79否定的thread→peerUin包含路由。改为复用微信同一有限对象图遍历器，对request/context/userInfo候选逐个与本平台Store的peerUid/peerUin做exact lookup；唯一opaque handle才请求精确会话，零/多匹配保持普通QQ Lightweight。候选值、身份、昵称和正文均不记录，系统notification action仍不执行。
- **80 离线验证**：新增QQ exact候选匹配正负例（peerUid/peerUin正例、partial/cross-platform负例）、collection selection非导航守卫、抖音sessionId/avatar offsets、selected model与settled页面关系门、row唯一重解析守卫；`./tests/run.sh`、arm64e debug/release编译、`git diff --check`和六个payload plist lint均通过。
- **80 冻结代码**：commit=`33dba67a40d09d405709b6ef1ce5231ca0f90a49`，tag=`meiflow-0.8.8-80-code`。
- **80 候选身份**：`packages/com.xcode.meiflow_0.8.8-80_iphoneos-arm64e.deb`，`628382` bytes，构建时间=`2026-08-18 21:58:13 +0800`，SHA-256=`44b2aa625cc51ddde206a92e38e492ff360455d2ab4f3010b6c5bf447bfb3e47`。主/Prefs UUID=`28400CE2-FAC2-3767-AAAF-B3D7EA741956` / `DC4E93E3-51C4-3FFC-ADB3-1C5198BD7735`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-80/iphoneos-arm64e/Installed-Size 2012/firmware >=17.1.1 && <17.1.2`。
- **80 最小真机**：QQ冷启动列表→进入A→回列表，要求出现 `qq-list-topology/selection-hook/selection-observed avatarDataPresent=1` 且Dock不再显示Q占位；QQ通知A下滑只评价 `object-graph-resolved uniqueMatches/uniqueHandle`，不要求QQ connector成功。抖音列表→A→回列表后点击Dock A，要求 `selection-bound sessionIDPresent=1 -> selection-identity-validated accepted=1 -> row-resolved found=1 -> activation-settled matched=1 -> ACK success`；随后同A通知下滑复验同一链。任何identity关系accepted=0或错误页面立即停止，不放宽门。
- **80 正式复验证据**：full log=`/private/tmp/meiflow-08880-retest.43Xwcs/qq-douyin-full-matrix-live.txt`，`116649` bytes/499行，SHA-256=`c853ba5bcc4abdc2e7a394e2c62787c434dca887d0665f8b41f0fd217e88d323`；focused=`50857` bytes/180行，SHA-256=`ab03c0f2245085904cfe135d0927a98909386a20bc598e36a335599ac6b4db9c`。SpringBoard PID 27641全程存活，无新Safe Mode/crash。QQ真实列表为 `NTMsgListViewDeprecated` collection，A/B选择均取得cell真实头像并成功发布1/2条Store记录；QQ通知对象图为 `visitedNodes=33/stringCandidates=15/uniqueMatches=1/uniqueHandle=1`。所有QQ Dock/通知激活均已到App但为 `not-ready`，因当前代仍无native/connector anchor；本窗口只有1次QQ banner admission，不外推A/B通知均通过。
- **80 抖音结论**：A/B选择的 `AWEIMChatModel.sessionId` 都与settled页面 `conversationID` exact相等，model头像可用，已访问记录发布为1→2；Dock与1次通知激活均到App后 `not-ready`，且均没有 `douyin-row-resolved`。对照74的同版本实机容器日志证明，`AWEIMChatListViewController` 是 `AWEIMMessageTabRootViewController` 的child，navigation stack列表态只含root，聊天态为root+`AWEIMMessageBaseViewController`。80错误要求 `[navigation.viewControllers containsObject:listController]` 并尝试pop到child，该门必然在row解析前失败；这是有新旧日志与当前源码交叉支持的直接根因，不是推测。
- **81 修复边界**：抖音connector不再把child list当作navigation stack成员。列表态要求exact root、stack=1且当前bounded child containment内存在exact ChatList；聊天态要求stack=2/top exact MessageBase，先无动画 `popToRootViewControllerAnimated:NO`，确认旧top已移除、root/window/scene不变且list/table仍attached，再唯一重查row、调用App原selection并settled ACK。任一合同不成立继续fail-closed。QQ仅将列表metadata扩展为最多6层superclass和有界property扫描，不增加未验证connector。抖音只读调用已锁定的 `AWEIMChatModel.conversation` 并记录返回类/方法元数据，不记录值，用于下轮锁定19字符ShortID getter。
- **81 验证与冻结**：用户已验收的工作树清理基线先单独提交为 `02ef0e5175ad4844194984882b6e01ce928bf2af`；81代码commit=`84e2391090d2c5a8c1ca5cc305b7f296f3ebf0e3`，tag=`meiflow-0.8.8-81-code`。`./tests/run.sh`、debug/final arm64e构建、`git diff --check`、六个payload plist lint与包内新日志字符检查通过；这些是离线证据，不是真机功能通过。
- **81 候选身份**：`packages/com.xcode.meiflow_0.8.8-81_iphoneos-arm64e.deb`，`563250` bytes，SHA-256=`a7ba72638fc5e79b1fc35bfc591949bccf5f82f520d59b7e4f1844e53ffadfcd`。主/Prefs UUID=`B7E9799B-E244-3CB9-9B7E-87C8ABE0AACB` / `01BA92BB-7087-3018-8229-8F6172314E2F`；主Mach-O=`arm64e/minos17.1/SDK26.2`；control=`0.8.8-81/iphoneos-arm64e/Installed-Size 1948/firmware >=17.1.1 && <17.1.2`。未上传、未安装、未重载。
- **81 最小真机**：先核对dpkg与设备实际主UUID。抖音只测①列表进A返回后Dock A；②在B聊天页点Dock A；③A通知下滑。成功链必须是 `douyin-activation-preflight rootExact=1`，聊天态还必须 `douyin-root-reset accepted=1`，然后 `douyin-list-surface-ready -> douyin-row-resolved found=1 -> activation-settled matched=1 -> ACK success`。QQ本轮只停留列表一次，取 `classChain/property` 模型证据；预期仍 `not-ready`，不需要重复点击Dock。同时收集抖音 `conversation-object` 元数据以锁定ShortID；在此之前不构建冷启全量Dock，避免重复handle或错误会话。

- **81 真机结果**：设备 `dpkg=0.8.8-81`、实际主UUID=`B7E9799B-E244-3CB9-9B7E-87C8ABE0AACB`，SpringBoard PID 28144全程运行，无新crash/Safe Mode。full log=`/private/tmp/meiflow-08881-live.wrBl7h/idevicesyslog-full.txt`，`278124577` bytes/1580401行，SHA-256=`9a6db0cc1a8ccd3e5164494fbefe590f7a9fef1928babc0772f89070ef5e0013`；focused=`34184208` bytes/157638行，SHA-256=`bcf30dfede5d0f76aebd28f5e0118ca730f61b06c746e5a8411db63603360dfa`。抖音冷列表 `reported=20/accepted=0`，手动A/B后发布1→2条；列表、聊天和通知三次激活分别stack=1/2/1，均 `rootExact=0` 且在row前负ACK。抖音通知已 `uniqueHandle=1/exactConversationRequested=1`，故未进会话仍是同一App connector门。QQ冷列表sessionCount=0，手动点row14后才发布1条真头像，点Dock到App后仍not-ready。
- **81 实际App包证据**：只读复制设备已安装 `AwemeCore`（`975066176` bytes，SHA-256=`8d1321a69c6c34965c851dfb549758d97ab4a52fab93c9e9bbee0b64a9955b33`，cryptid=0）与QQ主二进制（`601551104` bytes，SHA-256=`3ad5ca2546412b040101feccd2d23eddd4596c6551145984b4d508290b520f2d`）。紧凑ABI证据 `/private/tmp/meiflow-08881-live.wrBl7h/package-static-abi-evidence.txt` 为 `8751` bytes/112行，SHA-256=`e6a71cdc0a860bec9de567b8fdf9f84a20d91726f24fbfcc21eead228ff2138f`。抖音锁定 `AWEIMChatModel.conversation -> TIMXOConversation.identifier/shortID`；QQ锁定 `QQRecentController.msgListViewPart -> NTMsgListViewPartDeprecated.sessionRawData/sessionIndexMap/view -> OCRecentContactInfo`，以及真实collection selection。
- **82 实现**：抖音删除generic getter猜测，只使用上述exact class/types/image/offset，允许最多3层KVO/runtime subclass，冷启发布所有通过 `sessionId==identifier + 19-char shortID + unique row` 的当前会话。QQ删除旧RecentContactService get/jump、RecentController push的常量/hook/pending/activation分支，改为列表页最多4次有界初始绑定，从current `sessionRawData` 枚举、以exact integer `peerUin` 建身份、用current `sessionIndexMap` 唯一解row、从本地avatarPath/可见cell取头像，然后调App已观察的collection selection。两平台chat态均先无动画root-reset，再重取当前容器/row；身份、row、connector缺任一不发布不可点击条目。81的QQ superclass/property与抖音model大量metadata扫描同时删除。
- **82 验证与冻结**：代码commit=`73485b1c3eb152094335615bd67bf73255b78ed3`，tag=`meiflow-0.8.8-82-code`。平台生产源码守卫、`./tests/run.sh`、arm64e debug/final构建、`git diff --check`、六个payload plist lint、新日志字符串和旧QQ route/大扫描字符串反向检查通过。离线证据不外推为真机功能通过。
- **82 候选身份**：`packages/com.xcode.meiflow_0.8.8-82_iphoneos-arm64e.deb`，`562662` bytes，构建时间=`2026-08-19 12:01:48 +0800`，SHA-256=`b005168dfde1d9a8713f12a4cfdc60afcd919b6d7221d79206bba065d7b5eed8`。主/Prefs UUID=`07852F14-80BE-3133-8181-8882C0C68195` / `72577EDA-5EFE-330D-91F8-164907B460B1`；主Mach-O=`arm64e/minos17.1/SDK26.2`；control=`0.8.8-82/iphoneos-arm64e/Installed-Size 1948/firmware >=17.1.1 && <17.1.2`。用户已安装并重载，设备实际主UUID一致。
- **82 最小真机**：先核对dpkg和实际主UUID。QQ、抖音分别冷启进消息列表且不点任何会话，要求直接出现多条Dock；QQ要求 `qq-list-context ready=1 -> qq-inventory-bound ready=1/accepted>0 -> publish complete=1`，抖音要求 `list-enumerated accepted>0/complete=1/exactSessionIdentifier=1`。两平台各做列表点A、B页Dock点A和A通知下滑；分别要求root-reset（如需）、row-resolved唯一、settled matched=1、ACK success。QQ 82首次还必须核对 `mapKeyClass/mapValueClass/localAvatarCount`；任何错会话、Safe Mode或crash立即停止，不放宽map/identity门。
- **82 真机证据**：full=`/private/tmp/meiflow-08882-live.VHxHH0/idevicesyslog-full.txt`，`477551847` bytes/`2868252`行，SHA-256=`63f5c912e56838a940e2ffa2847eb0dab0898338ae4ade8f8e8f979fb09eae3b`；focused=`72381891` bytes/`340844`行，SHA-256=`0200c01057798f8c0d484dbf39332df20ac79e4e08110aebacc056b715de301f`。SpringBoard PID 28424，无新SpringBoard/QQ/Aweme crash或Safe Mode。QQ在第三次有界列表重试后得到`raw=76/accepted=66/uniqueRows=66`，map为string→number，但既无server publish也无completion；代码核对锁定失败发生在client `MFPlatformNormalizeRecords`同步边界。QQ通知对象图仍唯一命中，但新进程尚无handle/rebind时被owner generation变化取消。抖音首次私信列表`reported=20/accepted=0`，手动进入A返回后`reported=40/accepted=39`并发布；39个model均无同步头像，离屏项为占位。已有进程通知可精确进入，冷进程只有hello、没有库存/映射，最终落主页。
- **82 路由与头像结论**：抖音Dock点击并非hit-test失效；多次点击已进入App并唯一解row，前两次只是固定`0.75s`一次性settle早于页面出现而误报，后续同路径成功。A在列表可见时取得真头像，进入聊天页后programmatic selection没有`pendingAvatarData`，旧upsert把占位覆盖真头像，返回列表又恢复；这是明确的状态覆盖错误。82因此不作为功能通过版本。
- **83 架构实现**：抖音启动后只读`IESIMCoreServiceFactory.sharedInstance -> chatDataManager -> chatDict`，以bounded `TIMXOConversation.identifier/shortID/type/name/icon`建立进程级库存；最多6次有界启动准备，不调用`loadSessions`、不依赖用户先进入私信列表。ChatList当前可用时继续优先走已验证table selection；列表缺失、主页或冷启动恢复时使用exact `AWEIMTransferUtility transferToMessageVCWithConversationID:conversationType:fromVC:extension:completion:`。QQ继续使用82已验证raw/map/collection route，但昵称先规范化到transport合同，客户端归一化失败输出不含值的具体reason，不再静默。
- **83 头像与完成合同**：session显式区分真头像/占位；占位永远不能覆盖已取得的真头像。QQ使用exact `avatarPath/avatarUrl`，抖音使用`avatarImage/avatarURLModel.URLList`和conversation icon；远程头像只接受HTTPS、2xx、image MIME、最大1MiB输入，统一缩放到96×96且单host最多4连接，完成后200ms合并发布。原固定`0.75s`settle删除，原生路由提交后进入event-driven pending；目标页面`viewDidAppear`身份匹配立即ACK，2秒仅作最终deadline，零/错身份继续fail-closed。
- **83 验证与冻结**：代码commit=`e429de3f9f83a0173f6d279215cd4c17beb58e4d`，tag=`meiflow-0.8.8-83-code`。`./tests/run.sh`全量通过；平台生产source guard、`git diff --check`、arm64e debug/final编译、六个payload plist lint、control/UUID/minOS/SDK及关键字符串/禁用`loadSessions`检查通过。这些均为本地证据，不外推成真机功能通过。
- **83 候选身份**：`packages/com.xcode.meiflow_0.8.8-83_iphoneos-arm64e.deb`，`567716` bytes，构建时间=`2026-08-19 13:11:08 +0800`，SHA-256=`3a96f7cba84010a52b5a83c4ed8d469791a7cc51f7ce92fa1fc7376de2cf94e0`。主/Prefs UUID=`F06501F1-1AF1-3856-913C-B9C0BA3485FC` / `1FC8943E-575E-377B-83E7-3DB0D540117B`；两者均为`arm64e/minos17.1/SDK26.2`；control=`0.8.8-83/iphoneos-arm64e/Installed-Size 1964/firmware >=17.1.1 && <17.1.2`。独立展开目录=`/private/tmp/meiflow-08883-inspect.uyJ8vk`；本轮未上传、未安装、未重载。
- **83 最小真机**：安装后先核对dpkg和实际主UUID。①QQ打开消息列表但不点会话，要求`qq-inventory-bound accepted>0 -> publish-accepted -> publish-completed complete=1`；若仍拒绝，只按`client-publish-normalize-rejected reason`继续取证。②完全关闭抖音后直接打开普通主页，不进入私信页，要求`douyin-global-bootstrap rawCount/accepted>0 -> publish-completed`且Dock直接出现；不得出现强制load。③QQ/抖音各从列表、聊天页和普通主页点A/B Dock，抖音分别验证`route=list-selection/high-level-transfer`，最终都必须在deadline前`activation-settled matched=1`。④真头像出现后进入/退出聊天不得退回占位；异步完成只允许`avatar-updated`后合并发布。⑤分别在App存活和被系统结束两种状态下做通知下滑，要求current-generation publish/rebind后精确进入目标会话。任何错会话、Safe Mode或App crash立即停止，不放宽ABI/identity门。
- **83 真机结果与证据身份**：设备确认`dpkg=0.8.8-83`且实际主UUID=`F06501F1-1AF1-3856-913C-B9C0BA3485FC`。证据目录=`/private/tmp/meiflow-08883-avatar-live.HMR1sQ`；full=`398974575` bytes/`2441785`行、SHA-256=`4b1a65dcd87cc37b96ddd7387d16cf1856ce9df1e19b833c36b376327c7883c9`，focused=`1625`行、SHA-256=`562fdc6eeabe25e8eec64d18d1ed05bcc116222a85f54d720585772dce71b550`。本轮无新Safe Mode或SpringBoard/QQ/Aweme/WeChat crash。QQ冷启动得到`raw=76/accepted=66/uniqueRows=66`并完成publish/rebind，冷进程通知在第5次有界等待后`activation-completed success=1`；抖音普通主页全局库存得到`raw=20/accepted=20`并发布，证明83已去除“先进入私信列表”的功能依赖。
- **83 稳定性断点**：QQ/抖音客户端`publishSessions`把`NSDictionary.allValues`再次按`activationCount`及随机`clientRecordID UUID`排序，因此首次顺序、点击后顺序和头像补齐后的顺序都不可能稳定等于App原生列表；抖音全局库存还直接枚举无序`chatDict.allValues`。抖音20条库存仅8条产生`avatar-updated`，83只取`AWEURLModel.URLList`第一个HTTPS地址且失败无分类。高层路由约11次中3次`activation-settled matched=1`、8次原生调用后两秒内没有任何目标聊天页并`settle-failed`，不是hit-test或单纯deadline过短。微信冷进程在`14:08:25.797`消费通知时`fullHookAdmission=0`并`native-failed`，而导航Hook到`14:08:26.109`才安装；源码固定`MFQRHookInstallationDelay=5.0`与该约312ms竞态精确对齐。
- **84 原生顺序合同**：QQ完整库存先按当前`sessionIndexMap`唯一解析出的`NSIndexPath`排序并赋`nativeOrder`；抖音冷库存使用当前包已静态锁定的`TIMXOConversation.sortOrder`（types=`q16@0:8`、AwemeCore offset=`613282440`）降序建序，真实ChatList出现后以实际row覆盖冷序。平台publication只按`nativeOrder`和稳定兜底ID输出，不再按`activationCount`或随机UUID排序。`activationCount`仍传给现有唯一Dock投影策略，固定/可选常用/原生尾部合同未复制、未修改；头像更新只替换同一session的`avatarData`，不重建`clientRecordID`、handle或原生序号。
- **84 头像与抖音路由证据合同**：保留本地`avatarPath`、可见cell和抖音原生`avatarImage`优先级；远端只在原已验证的`avatarUrl/AWEURLModel.URLList`内去重，最多4个HTTPS候选、单host最多4连接，前一候选完成失败后才事件驱动尝试下一候选，不增加timer或常驻轮询。失败只记录`cancelled/transport/response/http-status/redirect-rejected/mime/empty/too-large/decode`分类、候选序号和是否有fallback，不记录URL、身份、昵称或bytes；同候选耗尽后本进程不重复轰炸。已安装AwemeCore反汇编确认高层transfer确实保留并调用completion，84不再传`nil`，只记录首参数是否存在及稳定`nativeOrder`，不读取错误值，也不把completion存在直接当成功；页面身份settled和负ACK门保持不变。
- **84 微信冷通知合同**：删除固定5秒Hook延迟，在主线程下一周期立即执行原exact class/selector/types/image/offset/original校验；仅当class/method尚未装载时每200ms重试，最多12次，合同一旦出现立即安装，真实ABI不匹配仍终止并fail-closed。inventory、Store、通知身份、Connector、Scene/小窗和ACK协议均未改。
- **84 冻结与离线证据**：源码commit=`ad436c549b18066ba754677c1eb01f44d70f282d`，tag=`meiflow-0.8.8-84-code`。`./tests/run.sh`全量通过，平台/微信新增源码门禁、`git diff --check`、arm64e debug/final编译通过；这些不外推为真机结果。
- **84 final候选身份**：`packages/com.xcode.meiflow_0.8.8-84_iphoneos-arm64e.deb`，构建时间=`2026-08-20 00:02:19 +0800`，`569688` bytes，SHA-256=`f2fd04cdaf69b3de0c4b5728c10fade8ad730933ea6ba0a45f4ac1e9109d4b51`。主/Prefs UUID=`D61A8FB3-FFAF-3E41-B9F0-D4D7E18F3ABE` / `112D3348-E9BD-3650-B550-40E3F662697A`；均为`arm64e/minos17.1/SDK26.2`。control=`0.8.8-84/iphoneos-arm64e/Installed-Size 1964/firmware >=17.1.1 && <17.1.2`，六个payload plist lint通过；只读展开目录=`/private/tmp/meiflow-08884-audit.kFyQMM`。本轮未上传、未安装、未重载。
- **84 最小真机矩阵**：①安装后核对dpkg和设备实际主UUID；QQ冷开消息列表、不点会话，逐项对照前10条App列表与Dock原生尾部顺序，点任一会话后顺序不得因点击或头像更新跳动。②抖音冷开普通主页确认Dock直接出现，再进入私信列表对照前10条顺序；真实列表出现后只允许一次原生row校准，不得按点击次数重排。③两平台观察真头像补齐，记录`avatar-updated attempt/candidateCount`与`avatar-load-failed reason/fallback`；占位项进入/退出聊天不得覆盖已取得真头像。④抖音从主页点击至少一个正常头像和一个此前占位/不可点项：成功必须`douyin-high-level-completion -> activation-settled matched=1`；失败保留completion首参数存在性、nativeOrder和负ACK，不延长deadline。⑤彻底结束微信进程后对已有唯一会话通知下滑，要求新进程`install-finished installed=1/fullHookAdmitted=1`早于activation调用，最终`activation-completed success=1`。任何错会话、Safe Mode或crash立即停止。
- **84 真机身份与证据**：设备`dpkg=0.8.8-84`、实际主UUID=`D61A8FB3-FFAF-3E41-B9F0-D4D7E18F3ABE`。证据目录=`/private/tmp/meiflow-08884-live.2jp1iO`；full=`535621441` bytes/`3277520`行、SHA-256=`d54eacd79ea49e029a8360b024f489d3930e8bd60b763964f84cb373af883cd9`，focused=`295312` bytes/`1015`行、SHA-256=`bbe391c13f4c56fea5aab7569ee94f64ee6bd8f621d50a32970eeaf102261e19`。本轮无新QQ/Aweme/SpringBoard crash、Jetsam或Safe Mode。
- **84 微信结案与独立闪退归因**：微信冷进程`10:21:25.224`已完成导航Hook，`10:21:30.921`在261项rebind后才入队，`fullHookAdmission=1 -> settled -> 10:21:32.473 activation-completed success=1/exactConversationRouted=1`，用户确认通知下滑恢复，本项冻结。用户另附09:30异常为`MMTitleView updateTitleView:` unrecognized selector；首个注入栈帧为设备实际`GMLite-49105eca89d2cf5e-ThemeBox.dylib + 0xc7c448`，该二进制UUID=`99F293E2-5816-34E0-9A1C-47ADC9AE1ABA`且包含该selector，MeiFlow无对应字符串/栈帧，只作为loaded image出现。测试后新增的`WeChat.diskwrites_resource`为`Action taken: none`资源报告，不是crash。
- **84 双平台头像/顺序结论**：QQ每次`raw=76/accepted=66/localAvatarCount=0`，且整轮`avatar-updated/failed platform=qq`均为0，说明当前`avatarPath/avatarUrl`没有形成可用完整源；约11个可见cell之外主要依赖占位，但66条index-map绑定可点击，头像真假不参与QQ路由。抖音冷global为20条，首批仅9张远端成功、2张完整下载后`too-large`、其余无URL；进入列表先出现`20/19 complete=1`，随后自然扩展为`166/161 complete=1`并发布161条。84整轮抖音11次头像成功、2次失败、14次完整publication；per-host并发不是全进程并发，和用户观察到的发热时间重合。两平台设备均无显式常用开关值，而源码缺省YES，最终投影会把两个持久activationCount最高会话插到native order前；严格原生顺序与默认常用槽不能同时成立。
- **84 抖音点击结论**：头像真假与点击成功无直接关系。84的list route每次都`row-resolved found=1`并调用selection，但有成功也有`settle-failed`；当前resolver只要`sessionId`相等就跳过完整`conversationID+shortID`复核，并对离屏row直接调用本应由已实例化cell触发的用户selection。占位/真头像都可能对应可见或离屏row，因此两种头像均可能成功或失败。
- **85 两阶段绑定合同**：ChatList先在临时candidate中解析全部row，要求`accepted == reported`、身份/row唯一、connector已准入才一次性写session/order并publication；任一row失败时不再边枚举边污染旧完整顺序。完整model getter失败的row，只允许用当前进程global库存中唯一已证明的同`sessionId` session恢复；激活前再次优先验证当前model完整identity，只有完整getter不可用时才允许唯一existing-sessionID。当前row已有cell才调用App原selection；离屏row直接走已锁定的高层conversation route。
- **85 头像/性能合同**：platform wire增加`avatarIsPlaceholder`，SpringBoard对incoming placeholder与Store已有不同头像做字节级质量判定并保留existing real，mapping只回`avatarCacheReal`布尔；客户端收到真实缓存证据后取消对应下载。所有平台头像任务改为全进程最多2条，先完成Store映射再启动缺失项；后台通知立即清空active/queue并废弃旧generation completion。头像完成按750ms尾随、最长2秒合并publication，完全相同records直接跳过，不再每个完成都整批重写。
- **85 严格顺序与QQ证据合同**：`QuickReplyFrequentSessionsEnabled`在runtime缺值/非法和Prefs默认均改为NO；用户显式打开时仍保留原固定→两个常用→原生尾部策略。QQ inventory新增`visibleAvatar/remoteCandidate/unsupportedClass/invalidIdentity/invalidRow/duplicate`聚合计数，不记录对象值，用于确认84的10条差额和头像源；不放宽QQ已验证且可点击的66条身份/row门。
- **85 冻结与离线证据**：源码commit=`016f585d51a105dd77a888953c952ad271e1b452`，tag=`meiflow-0.8.8-85-code`。`./tests/run.sh`全量通过，新增平台缓存/并发/两阶段/离屏route和严格顺序源码门禁、`git diff --check`、Prefs plist lint、arm64e debug/final编译通过；这些不外推为真机结果。
- **85 final候选身份**：`packages/com.xcode.meiflow_0.8.8-85_iphoneos-arm64e.deb`，构建时间=`2026-08-20 10:56:00 +0800`，`572528` bytes，SHA-256=`82f82d8875bc786c7b36e818c55fbf60138917a447d2591a6c0f09acf8a69eb4`。主/Prefs UUID=`DA8F7017-5676-31EB-A9F4-1D6AB5507210` / `65AB9DCD-32F0-314F-895E-B0069000B73F`；均为`arm64e/minos17.1/SDK26.2`。control=`0.8.8-85/iphoneos-arm64e/Installed-Size 1980/firmware >=17.1.1 && <17.1.2`，六个payload plist lint通过；只读展开目录=`/private/tmp/meiflow-08885-audit.IT2L4A`。本轮未上传、未安装、未重载。
- **85 最小真机**：①核对dpkg/主UUID。②QQ冷开列表，要求publication日志给出`avatarCacheReal`，QQ inventory记录六类新聚合；对照原生顺序并分别点击真/占位头像，二者都应按绑定进入会话。③抖音冷开普通主页，记录首次20条`avatarCacheReal/activeAvatarLoads/queuedAvatarLoads`，任何时刻active不得超过2；观察发热是否消失。④进入私信列表，要求`reported == accepted/complete=1/twoPhaseCommit=1`；若仍有unresolved，Dock必须保留上一完整快照而不能发布部分161条。⑤点击当前可见row和横向Dock中的离屏row：前者应`rowMaterialized=1 -> list-selection`，后者应`rowMaterialized=0 -> high-level-transfer`，最终均需matched成功。⑥关闭抖音，要求`avatar-loads-cancelled active=0 queued=0`，后台不再继续补头像。微信通知和键盘不重复回归，任何Safe Mode/crash立即停止。
- **85 真机身份与证据**：设备确认`dpkg=0.8.8-85`、实际主UUID=`DA8F7017-5676-31EB-A9F4-1D6AB5507210`。证据目录=`/private/tmp/meiflow-08885-live.uhuIcW`；full=`313132247` bytes/`1864605`行、SHA-256=`3e8c3345365695b74077184d555e7c98c9dc7a2bd5d041ffdbdc463d59fb20fb`，focused=`204362` bytes/`662`行、SHA-256=`11dd8dc4e07dfce46398d2a58023b36cfbdb29a27bb38b16db483abb3b387ce3`。本轮无新Safe Mode、SpringBoard/QQ/Aweme/WeChat crash或Jetsam。
- **85 QQ实证**：当前列表仍为`raw=76/accepted=66/invalidIdentity=10/localAvatar=0/visibleAvatar=9/remoteCandidate=0`；66条普通身份的3次Dock激活均唯一解析当前row并成功settled，证明占位图不影响这66条的绑定。排序差额来自10条当前identity合同未覆盖的原生列表对象；现有日志只知道对象均为`OCRecentContactInfo`，不能区分“特殊会话应纳入”还是“非会话功能行应过滤”。头像方面既无`avatarPath/avatarUrl`，又只有可见cell可取图，无法达到微信直接调用App头像provider的稳定性。
- **85 抖音实证**：进程级global库存仍只得到20条，真实ChatList先为`20/19/unresolved=1`、后自然扩到`166/161/unresolved=5`；两阶段门正确拒绝部分提交，因此Dock继续显示global 20条而不可能和166条原生列表一致。Store首批只有15张真实头像，App原生model/cache尚未接入。四次代表性高层route中两次completion首参数为空并settled成功，两次首参数存在且两秒内无目标页并失败；头像真假与可点击性没有因果关系，失败属于会话资格/原生route返回值，不应靠延长timeout或改hit-test掩盖。头像任务最大active为1、无queue fan-out；截图时的高电流不能仅凭现有日志归因于插件下载，但通用URL路径也没有补齐原生头像。
- **86 诊断边界**：只在已锁定的`QQ 9.3.35.609`和`Aweme 39.9.0`进程内读取当前对象，不写session、Store、Dock order、头像、handle、selection或通知状态；不调用QQ任何`forceDownloadAvatar*`，抖音仅在model自身头像缺失时查询现有`AWEIMAvatarCacheManager/BDImageCache`与列表controller `NSCache`，不发网络请求。所有日志禁止账号、UID/UIN原值、会话ID、昵称、头像URL/path/bytes和错误文本；只允许类名、ABI准入、布尔、聚合计数、非身份行号、数字type/error code。
- **86 QQ诊断合同**：对76项`OCRecentContactInfo`聚合`id/contactId/sortField/sessionType/chatType/peerUid/peerUin`的getter命中、非零形状、类型直方图及10条invalid identity所在row；读取`sessionRawDataMap/commonViewModel`只记录容器/值类分布。头像链按当前包exact ABI走`KernelServiceWrapper.currentActiveWrapperSession`→`OCIQQNTWrapperSession.getAvatarService`→`OCIKernelAvatarService`四个cache-path getter，分别记录非空/可读命中，不记录path，也不把诊断结果直接用于Dock。进入普通群、C2C和“我的电脑”等特殊页时只记录有界唯一controller/superclass名，用于找到原生session view-model分支。
- **86 抖音诊断合同**：ChatList数量增长时各输出一次（预期20与约166），聚合`isFromIMSDK/type/serviceType`、完整conversation与缺失conversation交叉计数、缺失row、`avatarImage/dsAvatarImage/avatarForKVO/keyForPlaceholder/URL candidate`存在性及两层native cache命中。高层transfer completion只记录首参数class、是否`NSError`、数字code及domain是否存在；不读取`localizedDescription`或输出domain。route preflight同时记录当前原生model的type/serviceType/isFromIMSDK，使“某类会话统一不可路由”能与completion数值交叉确认。
- **86 冻结与离线证据**：源码commit=`4c97ce797cc9e3482c58fb923fce9271c4424b16`，tag=`meiflow-0.8.8-86-code`。`./tests/run.sh`全量通过；新增门禁证明诊断方法不调用`publishSessions/upsertIdentity/scheduleAvatarLoad/activateOpaqueHandle`，生产源码不存在QQ`forceDownloadAvatar`调用；`git diff --check`、arm64e debug/final编译与六个payload plist lint通过。这些只证明离线结构与包身份，不代替当前设备ABI/运行结果。
- **86 final诊断包身份**：`packages/com.xcode.meiflow_0.8.8-86_iphoneos-arm64e.deb`，构建时间=`2026-08-20 11:48:38 +0800`，`578240` bytes，SHA-256=`beb412e46652df3fdb09c3239675f76eae74bd93bf36a7773742a4835e6f8d6e`。主/Prefs UUID=`9D70D006-46FE-3827-9525-BE8C54D57004` / `7EEEF74A-5CE0-364C-804B-0D3AB6C0E29C`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-86/iphoneos-arm64e/Installed-Size 1996/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08886-audit`。本轮未上传、未安装、未重载。
- **86 最小取证步骤**：①安装/重载后先核对`dpkg=0.8.8-86`和设备实际主UUID。②完全关闭QQ后打开QQ轻量小窗，停在消息列表5秒；依次进入一个普通群、一个普通私聊、再进入“我的电脑”或其他当前Dock缺失的特殊行，各自返回列表，不需要点击多个占位Dock。③完全关闭抖音后打开抖音轻量小窗，进入消息列表并静置8秒，让ChatList从首批增长到完整列表；点击一个已知能进的Dock项和一个此前有头像但不能进的Dock项。④不用重复测微信冷通知，本包没有改微信。目标日志必须包含`qq-native-session-shape/qq-native-avatar-cache/qq-controller-class`、两组不同reported的`douyin-native-session-shape/douyin-native-avatar-cache`，以及失败项的`douyin-high-level-completion`；若出现Safe Mode、QQ/抖音crash或持续发热，立即停止并保留同一时间段系统日志。
- **86 真机身份与证据**：设备`dpkg=0.8.8-86`，实际主/Prefs UUID=`9D70D006-46FE-3827-9525-BE8C54D57004` / `7EEEF74A-5CE0-364C-804B-0D3AB6C0E29C`，SpringBoard全程PID=`31316`。证据目录=`/private/tmp/meiflow-08886-live.NwI5BO`；full=`256646608` bytes/`1487311`行、SHA-256=`73edacd14011f2ab1797928fb892ad9ecff7be1d0568547546d5fbe86327bcb2`；MeiFlow focused=`399`行、SHA-256=`fddc191acfd529a22b9d726983dda81f433cbab16793c44fb2660a409a0045ce`；platform key=`146`行、SHA-256=`6c98d36a027b904dee65d49e6fc483f309b30a45fa0f0fe3238eb3fa491d106a`。本轮无新增设备crash文件、Safe Mode或SpringBoard重启。
- **86 QQ结论**：当前原生`OCRecentContactInfo=76`，普通identity仍为66；10条invalid位于row=`1,18,19,37,38,39,46,55,73,75`，类型分布为sessionType `2:1/10:1/16:6/18:1/50:1`、chatType `2:1/8:1/16:6/116:1/131:1`。手动点击row1得到`NTMsgListDataLineCell/contactResolved=0`，随后进入`DataLineAIOChatViewController`，证明DataLine是真实可action特殊session而非应删除的装饰行。`contactId` 76/76非零、`id` 75/76存在，可作为特殊身份候选。Kernel wrapper/avatar service均ready，但以猜测`size=100`调用四条同步cache path全部0命中；该参数路线未闭合，87不得据此替换QQ头像provider或调用force-download。
- **86 抖音结论**：进程启动后global bootstrap连续6次`raw=0`并在约4.5秒永久耗尽，故首页Dock为空；进入消息列表后下一次trigger立即得到global 20并发布。真实ChatList初始20项全部conversation未就绪，后扩到40项时39项为`isFromIMSDK=1 + full conversation`，唯一row0为`isFromIMSDK=0/type=1003`；85的`accepted==reported`门错误地让该非conversation入口永久阻塞39条权威列表。头像侧40项仅`avatarImage=1/dsAvatarImage=0`，但`avatarForKVO=39`；用猜测key直查两层cache均0命中。已知离屏失败项则为正常`isFromIMSDK=1/type=100/serviceType=0`，高层transfer同步completion=`NSError code -1`并最终超时，证明失败与头像无关且不应继续走该fallback。
- **87 QQ窄接入**：保留66条普通AIO的`chatType+peerUid+peerUin`身份、当前index-map唯一row和原collection selection；仅对86已真机闭合的DataLine新增`chatType=8/sessionType=10/contactId/id`完整特殊身份，index resolver同时尝试native id/contactId key，settled只接受exact `DataLineAIOChatViewController`。头像继续与点击资格分离；由于Kernel参数仍零命中，本版不猜其他9类特殊session、不调用force-download，也不把未经验证的QQNotify/OfficialAccount/ServiceAssistant类名直接加入生产。
- **87 抖音双阶段库存**：global `chatDict`继续只作首页current-generation seed，但新增exact `IESIMChatDataManager p_notifyChatsUpdated:/p_notifyChatsUpdated_new:` offsets=`518008152/518009592`原实现后观察器，使初始有界尝试耗尽后仍可由App真实数据事件恢复，不增加timer或轮询。`AWEIMChatListViewController setChatList:` offset=`524033260`原实现后触发权威重枚举；只把`isFromIMSDK=1`计为eligible，要求这些model全部完成`sessionId == conversation.identifier + shortID`后一次性按App原row提交，明确排除非IM入口而不让它阻塞完整库存。
- **87 抖音原生头像与导航**：头像优先`dsAvatarImage→avatarImage→avatarForKVO/avatar NSURL`；placeholder项进入App exact `AWEIMAvatarUtility` offsets=`521445168/521445284`，以动态子类化`AWEIMCacheableImageView`接收原生setImage事件，全进程仍最多2项、12秒终止，成功/超时/换候选/Store已有真图/后台均调用App `im_cancelImageLoad` offset=`521466820`。抖音不再进入魅流`NSURLSession`下载分支。ChatList surface存在时，exact full-identity row无论当前cell是否可见都调用App原selection；列表存在但row不唯一则fail-closed，不再降级高层transfer。仅无ChatList时保留高层route；completion任意非nil值立即`native-failed`负ACK，`NSError`只记录数字code/domain存在性，不输出文本。
- **87 诊断退出与边界**：86的QQ 304次Kernel path遍历、controller类收集、抖音model/cache猜key扫描及全部`platform-quick-reply-diagnostic`事件已从生产源码物理删除。87不改微信Store/Adapter/导航/通知、SpringBoard Dock唯一投影策略、小窗Scene/生命周期、键盘或三形态窗口；平台头像仍在Store映射后才启动，重复records继续跳过，后台清空active/queue。
- **87 冻结与离线证据**：源码commit=`eee3d2d893ec781159a31d6acb3582d0d64c6cf3`，tag=`meiflow-0.8.8-87-code`。`./tests/run.sh`全量通过；新增门禁覆盖DataLine exact type/identity/index、双原生更新hook、`isFromIMSDK` eligibility、App-native头像load/cancel、禁止抖音native方法内出现`dataTaskWithURL`、离屏row不再因materialized门转高层、completion立即负ACK；`git diff --check`、arm64e debug/final编译和六个payload plist lint通过。这些不等于真机功能通过。
- **87 final候选身份**：`packages/com.xcode.meiflow_0.8.8-87_iphoneos-arm64e.deb`，构建时间=`2026-08-20 12:38:15 +0800`，`578236` bytes，SHA-256=`891d0833037258b53c0e909e275f4fd53fdd0c4d6c8a8f1c8f9a6dcb78318eaf`。主/Prefs UUID=`FFBB03EA-19E4-33E0-83BC-EC1EAD1E81B4` / `16ED147B-C85D-3E77-99D9-8E4D89DF6E1A`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-87/iphoneos-arm64e/Installed-Size 1996/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08887-audit`。包内存在DataLine/native eligibility/native readiness/App-native avatar/immediate ACK字符串，不存在86 diagnostic事件或QQ force-download。本轮未上传、未安装、未重载。
- **87 最小真机矩阵**：①安装后核对dpkg/实际UUID且先开日志；QQ冷开列表，预期当前样本`raw=76/accepted=67`，Dock原生尾部加入row1 DataLine且其他普通会话按index row不跳序；分别从列表态和普通聊天态点击“我的电脑”Dock，必须row唯一、原selection、settled成功。②彻底结束抖音后只打开普通首页并等待15秒，不进入消息页：若App产生native chat update，必须出现`douyin-global-readiness-trigger ready=1 → publish`并在首页显示Dock；若事件始终不来，保留为App未加载数据的明确边界，不恢复轮询。③进入消息列表后静置，要求当前40样本日志为`eligible=39/excluded=1/accepted=39/complete=1`并自动发布，Dock顺序等于原生列表过滤非IM入口后的顺序。④观察头像只允许`source=app-native-loader`，active最多2，不得出现抖音`source=remote/too-large`；后台后active/queue均0且无持续发热。⑤点击一个可见和一个离屏Dock项，离屏必须`rowMaterialized=0`仍走`list-selection`并settled；无列表高层route若返回非nil completion，必须立即负ACK而不是两秒deadline。任何Safe Mode、QQ/Aweme crash、错会话或明显持续发热立即停止并回退86。
- **87 真机身份与证据**：设备`dpkg=0.8.8-87`，实际主/Prefs UUID=`FFBB03EA-19E4-33E0-83BC-EC1EAD1E81B4` / `16ED147B-C85D-3E77-99D9-8E4D89DF6E1A`，SpringBoard全程PID=`31576`且无新增crash文件。证据目录=`/private/tmp/meiflow-08887-live.8L1WbH`；full=`481000012` bytes/`2980339`行、SHA-256=`ff5a1168bfd19cdbe30f6085b45d24bfd47d511eb120fb4167a107b80035fb76`；focused=`1183`行、SHA-256=`1f6db2214af35b69daaa6e4219c88afbfa3cb23482b25fcee67eede33d48fd52`；platform key=`706`行、SHA-256=`571374382692623633b480ec69c2e3a2e1ce3b38d1cbddceb33b6f44e3dad5cf`。
- **87 QQ真机结果**：当前样本稳定`raw=76/accepted=67/invalidIdentity=9`，证明DataLine特殊身份和当前index-map接入成功；用户确认“我的电脑”出现在更接近原生列表的位置，列表态及普通会话态均可进入。所有activation都先得到`matchCount=1/surfaceReady=1`；最初各有一次页面未在2秒内settled的负ACK，随后连续多次在约0.59–0.68秒成功，未出现错会话。QQ仍`localAvatar=0/remoteCandidate=0`，Store retained real约18–20项，其余占位现象符合未接Kernel provider的已知边界；88冻结QQ库存/排序/导航，只保留头像后续独立处理。
- **87 抖音首页结论**：进程12:55:00启动后至进入消息页前约40秒内，两个`p_notifyChatsUpdated` observer一次也没有触发，六次bootstrap仍`raw=0`并exhausted；因此普通首页不是“事件晚到”，而是App根本未调用会话加载，纯被动观察无法提供current-generation Dock。进入消息页后view lifecycle才使global 20就绪。这一证据授权88在exact manager ready且字典为空时调用一次App自己的`loadSessions`；不再增加无效被动hook，也不恢复轮询。
- **87 抖音列表/头像结果**：进入列表后先`reported=20/eligible=19/excluded=1/complete=1`并按原生row发布19，再自然扩为21/20，最终`reported=40/eligible=39/excluded=1/accepted=39/complete=1`并发布39，证明eligibility和权威顺序合同通过。App-native头像先为19项补4张，扩到39后短时间又补7张；峰值`active=2/queued=12`符合门禁，随后用户关闭抖音约0.4秒即`active=0/queued=0`，没有`source=remote/too-large`或持续发热报告。剩余占位主要是39条扩张后未留出加载时间即被生命周期正确取消，不是URLSession扇出。
- **87 抖音点击结论**：可见row为`rowMaterialized=1`时App原selection在约32–67ms内settled成功；两个离屏row均`rowMaterialized=0`，虽然exact identity/row唯一且原selection被调用，但App立即no-op并稳定在2秒deadline失败；之后同类row一旦可见又成功。这把“偶发点击”唯一锁定为App selection真实依赖materialized cell，否定“继续直接调用离屏selection”及“回到高层transfer”。
- **88 首页一次性原生load**：保留启动阶段只读bootstrap；当exact `IESIMChatDataManager` 已取得且`chatDict`仍为空时，先原子写入进程单次门，再调用exact `loadSessions` offset=`517997384/types v16@0:8`。同时新增`conversationDataSource:didLoadAllConversations:` offset=`518020480/types v32@0:8@16@24`原实现后观察器；完成事件只触发既有global refresh/publish。调用最多一次、无周期timer、无递归重试、无强制进入消息UI；若App原调用无数据仍保持current-generation空Dock。
- **88 离屏原生materialize**：ChatList exact row唯一但cell不可见时，保存原`contentOffset`，在`UIView performWithoutAnimation`内调用`scrollToRowAtIndexPath:atScrollPosition:Middle animated:NO`并`layoutIfNeeded`；只有真实cell出现才调用App原selection。调用返回后的下一主线程周期无动画恢复原offset；materialize或selection异常也立即恢复。日志区分`materializationAttempted/materializationSucceeded/invokeNativeSelection`及`offset-restored`；失败继续fail-closed，不走高层transfer。
- **88 冻结与离线证据**：源码commit=`f8a29bc80062843b2c1ae86580bebe4d1c67a534`，tag=`meiflow-0.8.8-88-code`。`./tests/run.sh`全量通过；新增门禁锁定one-shot load及调用前门、didLoad完成事件、无动画materialize、真实cell准入和offset恢复，保留87原生eligibility/avatar/cancel/route门；`git diff --check`、arm64e debug/final编译及六个payload plist lint通过。这些不等于真机功能通过。
- **88 final候选身份**：`packages/com.xcode.meiflow_0.8.8-88_iphoneos-arm64e.deb`，构建时间=`2026-08-20 13:05:49 +0800`，`578848` bytes，SHA-256=`9aac21e6e104bc066561d7af5d9ba651952c50f095743d643167e0efd3378284`。主/Prefs UUID=`82DEBC1F-086E-3AFD-8F27-93F643E3CBA8` / `BDF2B17F-7FF8-3924-924A-7381F41459B3`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-88/iphoneos-arm64e/Installed-Size 1996/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08888-audit`。包内存在one-shot load/didLoad/materialize/offset restore字符串，不存在86 diagnostic事件或QQ force-download。本轮未上传、未安装、未重载。
- **88 最小真机矩阵**：①安装/UUID核对后先开日志；彻底结束抖音，只打开普通首页等待15秒，不进消息页，要求`loadSessionsReady=1/invokedNow=1`只出现一次，随后`douyin-native-load-completed → global ready=1 → publish`且首页Dock出现；任何重复load即失败。②进入消息列表静置至40/39 complete，记住原列表scroll位置；点击一个可见项要求原selection成功。③点击两个此前离屏失败项，要求各自`materializationAttempted=1/succeeded=1 → list-selection → offset-restored → settled matched=1`，返回列表时scroll位置不能跳走。④停留列表至少12秒观察头像补齐，active≤2；关闭后active/queue=0且无发热。QQ不重复回归，若Safe Mode/Aweme crash/错会话/可见滚动闪烁立即停止并回退87。
- **88 真机身份与证据**：设备`dpkg=0.8.8-88`且主/Prefs UUID与候选一致，SpringBoard PID=`31758`，没有新增Safe Mode或QQ/Aweme/WeChat crash。证据目录=`/private/tmp/meiflow-08888-live.YjcG1n`；full=`389585727` bytes/`2196657`行、SHA-256=`f906f77d5a89b23907cbeb5855248126eeaf24a4ec91872686e8a1fd0bea154e`；focused=`1145`行、SHA-256=`16f3a1dc1d4bcef0da024b098c5c8a16fc0f7218e3c7c7f4af2f71f1aaa30a9e`；platform key=`1059`行、SHA-256=`9ca932dc5dfbfeb277b4f3382d1355812b59137fefa1a0f19da0234cffbd6635`。
- **88 真机通过项**：抖音启动后exact manager首次为空，`loadSessionsReady=1/invokedNow=1`只出现一次，约1.17秒后global库存为20并在普通首页发布，用户确认首页Dock可见；进入列表后权威库存最终`reported=166/eligible=161/excluded=5/accepted=161/complete=1`，QQ/抖音顺序均与原生列表一致。attached ChatList的可见选择和7次真实离屏materialize均成功，7次均恢复原offset；App-native头像并发峰值2、最终active/queue归零，用户只报告轻微可接受发热。
- **88 剩余头像根因**：QQ当前67条仍`localAvatar=0/remoteCandidate=0`，只从可见cell及Store历史取得约18–20张真图；86用猜测参数查询Kernel 304次为零命中，不能据此继续猜。当前QQ 9.3.35 Mach-O证明消息列表实际使用`ProAvatarView/ProAvatarService`，同步内存图及cache path均为`@48@0:8@16q24q32q40`，而不是`OCRecentContactInfo.avatarPath/avatarUrl`。抖音91次App-native更新全部正常结束且无timeout/exception，但模型属性是`IESIMURLModel`，88代码却仍按`AWEURLModel`类型门读取；同时漏掉`secondaryAvatarURLModel/avatarIconURLModel`，所以无候选的项从未进入队列。头像真假与点击资格无关。
- **88 抖音点击根因**：attached ChatList的exact row/materialize路径全部成功；失败只发生在控制器仍contained、table存在但list/table window均为空的detached状态。88因此绕过原selection并进入高层transfer；`modelType=0`可成功，而`modelType=100`连续同步返回`NSError code=-1`并立即负ACK。失败后没有late页面，因此不是触控、头像、row绑定或2秒deadline问题。
- **89 QQ原生头像 provider**：对`chatType=1/2/8`使用当前contact的peerUin/native id，经exact `QQDataProvider.sharedInstance + messageType2AvatarIdentityType:`得到App自身avatar type，再调用exact Swift `ProAvatarService loadAvatarImageInMemory...`和`getAvatarPath...`，固定使用消息列表静态调用链中的size=`140`、shape=`0`；全程cache-only，不调用force-download。库存先批量取得候选，再要求同一chatType至少一个候选与当前可见原生cell规范化头像bytes完全一致，只有通过的类型才给离屏项应用；合同、类型、cache或校验任一失败都保留已有真图/占位，禁止错头像覆盖。
- **89 抖音头像与detached导航**：头像 URL model改为当前App精确`IESIMURLModel.URLList` offset=`523465648/types @16@0:8`，按primary→secondary→icon顺序读取三个exact字段，仍最多4候选、App-native utility、并发2、12秒终止和后台cancel，不恢复插件URLSession。ChatList retained但window为空时新增detached资格，仍必须唯一row、无动画materialize出真实cell后才调App原selection并恢复offset；materialize失败则不伪造cell，保留原高层route/原生负ACK。
- **89 冻结与离线证据**：源码commit=`d1d8abfc7160cbe0701c821c80827df3c4ee37b7`，tag=`meiflow-0.8.8-89-code`。`./tests/run.sh`全量通过；平台门禁新增QQ ProAvatar精确ABI、可见cell一致性门、IESIM三头像model及detached exact-selection守卫；`git diff --check`、arm64e debug/final编译和六个payload plist lint通过。这些只证明源码/包合同，不等于真机效果通过。
- **89 final候选身份**：`packages/com.xcode.meiflow_0.8.8-89_iphoneos-arm64e.deb`，构建时间=`2026-08-20 13:55:40 +0800`，`580046` bytes，SHA-256=`9fe1a90440ad3abaa9503248d82cf3aa68e041578d39be83337536e01c3cee08`。主/Prefs UUID=`3BB39E2A-178B-3070-9A96-0FDD257295FB` / `3BF88827-5674-3069-BBE5-76AF0FB679FE`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-89/iphoneos-arm64e/Installed-Size 1996/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08889-audit.lgaaST`。包内存在QQ native校验、IESIMURLModel和detachedReady事件字符串，不存在QQ force-download。本轮未上传、未安装、未重载。
- **89 最小真机矩阵**：①安装/重载后先核对`dpkg=0.8.8-89`与设备主UUID，再开启同一段日志。②QQ轻量小窗停在原生列表5秒，要求`nativeAvatarContractReady=1`；至少当前可见类型应出现`nativeAvatarCandidateCount>0/nativeAvatarValidatedTypes>0`，随后`nativeAvatarAppliedCount>0`且Dock占位减少，任一头像不得串会话；若validated始终0，只保留日志，不反复滚动或点击。③彻底结束抖音后打开首页，确认Dock仍自动出现；进入消息列表静置至权威complete，观察新增头像补齐且active≤2、后台归零。④从消息列表返回首页或其他使ChatList detached的页面，点击此前失败的`modelType=100` Dock项，目标链为`detachedReady=1 → row-resolved found=1 → materializationSucceeded=1 → list-selection → settled matched=1`；再点两个原本成功的type0项做回归。⑤顺序、通知、微信、键盘和小窗生命周期本包未改，不扩展重复矩阵；任何Safe Mode、QQ/Aweme crash、错头像、错会话或持续明显发热立即停止并回退88。
- **89 真机身份与证据**：设备确认`dpkg=0.8.8-89`，实际主/Prefs UUID=`3BB39E2A-178B-3070-9A96-0FDD257295FB` / `3BF88827-5674-3069-BBE5-76AF0FB679FE`；SpringBoard全程PID=`32103`。证据目录=`/private/tmp/meiflow-08889-live.EvwAEG`；full=`601941443` bytes/`3271876`行、SHA-256=`49ba3c3fd1340c47ca614f969886e15f2b15eb7ed82ed45eb9bce52baa445607`；focused=`1448`行、SHA-256=`f26d11d20bdfe347f8a44b8b4688e6db0303461828e1be15c2381a876b7c8f2f`；platform key=`1148`行、SHA-256=`5ac0bacda51f3c00164fb0d3a2983e1c44d4e937c3ddfb8c8a34eab75a6b2da1`。无Safe Mode、SpringBoard/QQ/Aweme crash或Jetsam；Aweme PID32175的退出为用户`0xdeadfa11`。
- **89 QQ真机结论**：六次完整库存均`raw=76/accepted=67/visibleAvatar=10`且`nativeAvatarContractReady=1`，但`nativeAvatarCandidateCount/nativeAvatarValidatedTypes/nativeAvatarAppliedCount`始终全0，证明89的ProAvatar类/selector/types/offset通过而`identity/type/size/shape`猜测没有命中任何原生cache；`avatarCacheReal=30–31`只是SpringBoard历史真图保留。5次QQ Dock均row唯一、约0.64–0.68秒settled成功，故90删除猜测provider，只诊断真实参数，不动库存/排序/导航。
- **89 抖音真机结论**：28次激活中25次list-selection及3次detached materialize全部成功；3次无ChatList高层路由只有1次成功，另2次为`routeModelPresent=0 → NSError(-1)`。第二个Aweme进程六次bootstrap在`exactABI=0`耗尽，直到进入消息列表后约17.6秒才发布首页20条，故首页自动Dock仍不稳定。130次权威枚举全部`modelAvatarCount=0`，App-native loader只新增2张头像；同时产生111次publish，系统52个thermal样本均level0但重复全量工作可解释轻微发热。
- **89 微信独立watchdog**：测试末尾WeChat PID32198在scene-create中耗尽`6.91s` CPU并以`0x8BADF00D`退出。魅流仅用约11ms完成29条capability扫描，350ms inventory只排队且从未执行，没有snapshot/rebind/头像或导航调用；同一窗口MiYou/xxuegao GMLite已替换微信核心方法并执行联网、Keychain和FaceID验证。设备未导出本次新`.ips`，所以只记录为独立待取证，不能最终点名插件，也不并入90 QQ/抖音改动。
- **90 QQ真实参数诊断**：物理删除89的`QQDataProvider/ProAvatarService`猜测调用。版本锁定并前后验证`ProAvatarView msgListCellSetDataWithPeerUin:chatType:` offset=`157191448/types v28@0:8@16i24`、`loadAvatarWithIdentity:type:sceneId:size:shape:param:` offset=`157186724/types v64@0:8@16q24q32q40q48@56`及`getShowedImage` offset=`157187592/types @16@0:8`；hook原样转发，只记录最多128组chatType、identity class/length及与绑定peer是否相同、type/sceneId/size/shape/param class和图像存在性，不输出任何身份值/头像bytes，不主动加载或force-download。
- **90 抖音头像与路由诊断**：权威列表按eligible模型汇总direct NSURL、primary/secondary/icon `IESIMURLModel`、`customizedAvatarGettingBlock @?16@0:8`、customized-only及no-candidate数量；只读getter、不执行block、不记录URL/身份。global seed同时记录route eligibility；高层transfer现在必须存在当前`AWEIMChatModel`且`isFromIMSDK=1`，`routeModel=nil`立即`not-ready`，不再调用已证伪的原生transfer。
- **90 抖音事件与结构去重**：所有`setChatList/viewDidAppear`经一次性`120ms`主线程事件窗口合并，日志给出合并sourceEvents且明确`periodicTimer=0`。完成库存构造内存态identity/nickname/nativeOrder/conversationType结构摘要；结构与稳定头像均未变化时不publish。已有真头像或Store retained真图不再重复扫描/重编码动态cell；新稳定头像、结构变化及selected清除仍独立发布，原生row/anchor每轮继续更新，顺序和attached/offscreen/detached selection合同不变。
- **90 冻结与离线证据**：源码commit=`489d289e23f698bd28f6a2370453cf162409532a`，tag=`meiflow-0.8.8-90-code`。`./tests/run.sh`全量通过；平台门禁锁定QQ三段exact ABI/原实现转发/128上限/禁止89 guessed provider、抖音五类头像来源、nil route model负门、120ms非轮询合并、结构摘要和稳定头像门；`git diff --check`、两次arm64e debug及final编译和六个payload plist lint通过。这些不等于真机参数或性能结果通过。
- **90 final候选身份**：`packages/com.xcode.meiflow_0.8.8-90_iphoneos-arm64e.deb`，构建时间=`2026-08-20 14:41:30 +0800`，`581958` bytes，SHA-256=`c0369e1642795a08cf3e0b32ba8757248d843728937f18a83c3dfcd6611ab94f`。主/Prefs UUID=`7F1607F8-C02E-3041-AEDE-E0ED2D1B8BFC` / `8B1D5F2A-CC5E-35D5-96CE-7BB4EC1542CB`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-90/iphoneos-arm64e/Installed-Size 1996/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08890-audit.Xy9T3w`。包内存在四类90事件，不存在89猜测provider。本轮未上传、未安装、未重载。
- **90 最小真机矩阵**：①安装后核对dpkg/实际主UUID并先开新日志。②QQ只需冷开轻量小窗停列表5秒、缓慢下滚一屏再回顶部；不需要点击Dock，要求hook三门admitted且出现`qq-avatar-native-bind/load`，至少覆盖普通C2C和Group，记录真实`identityMatchesBoundPeer/type/sceneID/size/shape`。③彻底结束抖音后打开首页等待15秒，global日志必须说明20条route eligibility；此时点击仅global seed项应`routeModelPresent=0/ready=0/not-ready`且绝不能出现`route-invoked high-level-transfer`。④进入消息列表静置至166/161，取得最终`douyin-avatar-source-summary`；连续返回列表/聊天及点击一个可见、一个离屏、一个detached项，要求原selection全部成功。⑤列表稳定停留15秒，对比`list-refresh-drained sourceEvents`、`inventory-commit publishRequested`和实际publish数量；重复事件应合并，结构不变必须`publishRequested=0`。微信不测；任何Safe Mode、QQ/Aweme crash、错会话或顺序变化立即停止并回退89。
- **90 真机身份与证据**：设备`dpkg=0.8.8-90`且主/Prefs UUID与候选一致，SpringBoard全程PID=`32319`。证据目录=`/private/tmp/meiflow-08890-live.9R3uQU`；full=`264990142` bytes/`1521316`行、SHA-256=`c99b3a4f78982e77417477c5d248a7e2efb10a13a2e86e2778fa301145b8a6ec`；focused=`786`行、SHA-256=`c24a231a98bd56cb0b4ebc003042c26a8f8f4035e82e04cc6e3f82f7901d03ee`；platform key=`665`行、SHA-256=`260dfb21d4bdbca58d664ae35f7718bfb53b7e8c9609e850e1bd1a92a5700b0d`。无Safe Mode、目标进程退出、Jetsam、watchdog或thermalLevel>0。
- **90 QQ真机结论**：三段hook全部admitted，73次原生load全部`shownImageAfter=1`。Group稳定样本为`chatType=2/identity==boundPeer/type=4/sceneID=100/size=140/shape=0/param=Swift dictionary`，52次exact匹配；DataLine为`chatType=8/identity length37/type=7/sceneID=100/size=140/shape=1`，但identity不是长度1的peer。未绑定上下文另有`type=1/sceneID=900/size=140/shape=0`样本，不能外推为C2C。128次bind预算被119次重复Group消耗，故91改为签名去重，并把load identity与contact五个候选只作布尔比较。
- **90 抖音真机结论**：global 20条均`directConversation/model=20/0`、route eligibility unknown20，未再调用high-level transfer；但`loadSessions`后仍到进入列表时才有库存，首页自动Dock未闭合。最终166/161头像源为`direct=142/primary=secondary=icon=customized=0/noCandidate=6`，另13条由未分类的conversation icon解释。36个原生列表事件合并为23次枚举；11次必要commit publish，11次稳定commit均`publishRequested=0`。可见、离屏、detached三次原selection全部settled成功，性能与导航冻结。
- **91 QQ唯一签名诊断**：bind/load无论重复次数都先刷新当前view关联，但日志预算只由唯一`chatType/identity class+length/source matches/type/sceneID/size/shape/parameterClass`组合占用；同一Group重复调用不再消耗名额。bind按当前`msgListViewPart.sessionRawData`用`chatType+peerUin`唯一取得contact，load identity仅与`peerUid/peerUin/id/contactId/diffIdentifier`做内存exact比较，输出五个布尔、matchCount和contactResolved；仍不输出任何字段值，不调用provider或force-download。
- **91 抖音来源收口**：`douyinIdentityValuesFromModel`显式保留从`TIMXOConversation.icon`继承的`conversationIcon`来源，使头像分类可解释到161。对`noCandidate`只读取已锁定的model type/service type/conversation type并输出排序后的数字直方图；不记录身份、昵称、URL或内容。90的direct loader、nil-model负门、120ms事件合并、结构摘要和三类selection均不改。
- **91 冻结与离线证据**：源码commit=`c39589d50f627afb8ec3707c4d3f67c82aa03a99`，tag=`meiflow-0.8.8-91-code`。专项平台门禁和`./tests/run.sh`全量通过；新增门禁锁定唯一签名集合、contact五候选布尔、禁止身份值、conversationIcon和numeric-only no-candidate直方图；`git diff --check`、arm64e debug/final编译和六个payload plist lint通过。这些不等于C2C/DataLine identity已真机闭合。
- **91 final候选身份**：`packages/com.xcode.meiflow_0.8.8-91_iphoneos-arm64e.deb`，构建时间=`2026-08-20 15:10:40 +0800`，`583496` bytes，SHA-256=`7bc05a1d40f67019149b42e544012496216379266ad0011baa7870530c2dd690`。主/Prefs UUID=`F94A5FC9-0F8F-3681-8AE1-8A4E5B3BA867` / `858F0407-52EC-3FB5-AC62-6F980666A1E6`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-91/iphoneos-arm64e/Installed-Size 2012/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08891-audit.YgpAkW`。本轮未上传、未安装、未重载。
- **91 最小真机矩阵**：①安装/UUID核对并先开新日志。②QQ冷开列表，找到一个普通私聊cell使其可见并停2秒；再让一个群聊和“我的电脑”各可见2秒，无需点击Dock。目标日志必须分别出现chatType1/2/8唯一签名；C2C/DataLine load需给出五个matches布尔，Group应复现`matchesPeerUIN=1/type4/100/140/0`。③抖音只需进入消息列表等到166/161，保留最终`avatar-source-summary conversationIcon`和`avatar-no-candidate-shape`；无需重复三类点击或性能矩阵。微信不测；任何Safe Mode或QQ/Aweme crash立即停止。
- **91 真机身份与证据**：设备`dpkg=0.8.8-91`，实际主/Prefs UUID与候选一致，SpringBoard/QQ/Aweme PID=`32859/32933/32937`全程不变。证据目录=`/private/tmp/meiflow-08891-live.uNNi5P`；full=`521096140` bytes/`3151427`行、SHA-256=`6fc682896448a968014f32ad19da4f7efaa82d2bad203223b0eb90cc64761a62`；focused=`420208` bytes/`1412`行、SHA-256=`067d53b30a5b62ab625b4292f30062f187bea7d5445ce5e1c581b1cf170f5a85`；QQ key=`48513` bytes/150行、SHA-256=`9763cd68a95575a06b68c2d9e2a8e8f0ee1c2a21db73ef17c906a33199009ec7`；抖音key=`131598` bytes/453行、SHA-256=`4370f448bb769cc8279b859fd2245627cc43d3f00b485a367e1edc0f3f7e37f6`。录屏`ab226...mp4`为18.27秒、SHA-256=`71ff28675742c92f932eaab0b4d19d110694e1261c75235b399033ea60cc0c19`。无Safe Mode、目标crash、Jetsam、watchdog终止或thermalLevel>0。
- **91 QQ最终结论**：完整库存稳定为`76/67`，但每轮`localAvatarCount=0/remoteAvatarCandidateCount=0`，只从可见cell得到10–13张；Store覆盖计数随手动原生列表进入逐步`31→28→22→13`，证明不是身份/点击错误而是头像只在cell materialize后写回。普通C2C真实合同为`chatType1/identity==boundPeer/type1/scene100/size140/shape0`，Group为`2/type4/100/140/0`，DataLine为`8/type7/100/140/1`，三类原生load均`shownImageAfter=1`。QQ排序、row唯一解析和点击冻结。
- **91 抖音最终结论**：最终权威库存`166/161`，`modelAvatarCount=0`，来源为`direct=142/conversationIcon=14/noCandidate=6`；6条无候选均`modelType100/serviceType0/conversationType2`。视频窗口内Dock点击可进入正确会话，但不会走手动selection头像绑定；两次手动从原生列表进入后`avatarCacheReal 39→38→37`并刷新对应Dock头像。全轮没有`avatar-updated/load-failed`且active/queued恒0，证明App-native loader被“旧bytes不同即真图”的`avatarCacheReal`门完全阻止。纯白图可由通用最大方形UIImageView扫描升级为真图；身份、顺序和selection不参与该故障。
- **91 微信对照证据**：同一日志中微信原生库存`reported/enumerated/visible=261/261/261`，rebind=`requested/mapped/rebound=261/261/261`，`avatarUnavailable=0/placeholderAvatars=0`，约0.64秒完成。微信通过exact `CBaseContact.getContactHeadImage`同步取得全部头像，再交稳定Store和公共投影；这成为92双平台正式架构基线，微信代码本身不改。
- **92 Store与缓存来源**：SpringBoard Store schema由3升4并增加value-only `avatarVerified`。旧WeChat schema2/3因既有同步provider迁移为verified；旧QQ/抖音schema3头像迁移为unverified，同时保留opaque handle、activationCount、createdOrder、未读、固定和黑名单。平台Transport只有incoming非占位或Store既有verified真图时才返回`avatarCacheReal=1`；旧占位/纯白不再仅凭bytes不同冻结provider。字段不进入Dock snapshot、日志或身份通道。
- **92 QQ完整原生头像**：67条当前原生库存都从exact `OCRecentContactInfo.peerUin/chatType`建立内存binding，经已真机验证的`ProAvatarView msgListCellSetDataWithPeerUin:chatType:`让QQ自行决定内部identity/type/scene/shape/Swift param，再由`getShowedImage`取得图像。队列串行、6秒有界终止、后台cancel、0.75–2秒批量publish；不调用force-download、不构造猜测参数、不记录peer或头像bytes。Dock激活在调用App原collection selection前显式复用手动列表头像绑定。
- **92 抖音完整原生头像**：所有具有direct/model/conversation icon候选的会话进入`AWEIMAvatarUtility loadAvatarWithIMCache...` App-native队列，并发上限2、候选最多4、12秒终止、后台cancel、批量publish；不恢复插件URLSession。6条无URL候选只无动画materialize其当前唯一row，经版本锁定`AWEIMChatListCommonCell.avatarContainer @16@0:8` offset=`523838148`渲染组合头像并恢复原offset。列表枚举不再扫描任意UIImageView；空白、近单色、近全白/黑图不能升级为verified。Dock原selection前复用同一exact-cell绑定。
- **92 固定/常用/状态圈**：继续唯一公共投影：黑名单→最多1条固定→最多2条`activationCount>0`常用→剩余当前原生列表顺序→全局去重；同点击次数按当前native input order，而不是历史Store创建序。常用关闭即严格固定+native tail。彩虹仍为固定、蓝圈仍为exact ACK后的selected、绿圈仍为非固定未读，头像/selected/unread不参与排序。QQ/抖音`revision0/items[]/persistedInventoryComplete1` hello不再有资格清除pin；只有非空完整解码的persisted inventory才能退休不存在的固定handle。
- **92 冻结与离线证据**：源码commit=`6f3463a7b874bdb2439c41146d1e515e87dcf3a7`，tag=`meiflow-0.8.8-92-code`。`./tests/run.sh`全量通过；新增schema3平台头像迁移、verified持久化、零点击不晋级常用、同次数native tie、空hello保pin、禁止抖音通用cell扫描、QQ/抖音原生provider门禁。`git diff --check`、arm64e debug/final编译及六个payload plist lint通过；这些不等于真机头像已全部补齐。
- **92 final候选身份**：`packages/com.xcode.meiflow_0.8.8-92_iphoneos-arm64e.deb`，构建时间=`2026-08-20 16:17:57 +0800`，`587594` bytes，SHA-256=`91c5727855f9c9814757ee7b42947ea26af087105c4f6720eb806e8769a02093`。主/Prefs UUID=`37511398-3832-3C66-A267-608AD5E14692` / `32BF81B5-A767-30DC-924B-7D529B62F3BC`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-92/iphoneos-arm64e/Installed-Size 2012/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08892-audit.OMbZew`。包内存在QQ native provider、抖音native/exact-cell provider、persistent-native-source与pin-retirement合同，不存在前24条限制。本轮未上传、未安装、未重载。
- **92 最小真机矩阵**：①安装后核对dpkg及实际主/Prefs UUID，先开新日志。②QQ冷开轻量小窗停列表，不手点会话，要求`nativeAvatarBindingCount=accepted`、出现`source=qq-native-provider`且verified逐批增加，最终占位/纯白显著收敛；检查固定彩虹与点击次数常用前置，关闭再开不得丢pin。③抖音冷开首页观察初始Dock，再进消息列表等161稳定；要求有候选项走`source=app-native-loader`、特殊项走`source=app-native-exact-cell`、active≤2且后台归零，无持续明显发热。④各点一条原本占位/纯白项，必须进入正确会话且无需再手动列表点击才补头像；固定1+常用2之外的尾部必须与原生列表一致。⑤蓝圈只在exact ACK后移动，绿圈/彩虹优先级保持。微信仅做打开后261头像与固定/常用排序冒烟，不重复通知/键盘/小窗生命周期。任何Safe Mode、QQ/Aweme crash、串头像、错会话、持续发热或原生列表可见跳动立即停止并回退91。
- **92 真机身份与证据**：设备版本/UUID与候选一致，SpringBoard PID=`33176`全程不变。证据目录=`/private/tmp/meiflow-08892-live.FO8611`；full=`267120540` bytes/`1664019`行、SHA-256=`5bda166becfa859d2125cdf19e69be1dc1622018fbc917a884cc5c5d7742a10d`；focused=`182547` bytes/668行、SHA-256=`9ba039dd40e44800dd7e4763b7d45d651eb83afa118792c24714b8a3a3030efe`；platform key=`147598` bytes/503行、SHA-256=`eeeb4ae486d26cb2ee10b5856b77440e1aea4e7921f84bbadbd0e5ef67dc79de`。无Safe Mode、SpringBoard/QQ/Aweme crash、Jetsam或watchdog；19个thermal样本全部level0。
- **92 真机否定项**：QQ `nativeAvatarBindingCount=67`但`avatar-updated=0`、32次`native-provider-timeout`，verified始终28；证明脱离原生cell/component/window的裸ProAvatar bind不会进入真实load生命周期，不能延时加码。抖音最终161条中155条Store verified，但用户确认仍需进入消息列表才恢复更多头像；6条无URL会话全部`materialized=1`后`exact-cell-image-unavailable`。App-native capture在第一次`setImage:`即取消，存在把App默认图提前标为verified的直接设计缺陷。QQ两次、抖音五次Dock激活全部row唯一、settled matched及ACK成功；固定/常用/彩虹/蓝圈由用户确认正常，退出本轮范围。
- **92 抖音库存边界**：首页`IESIMChatDataManager.loadSessions`只得到20条；进入消息列表后App自身按`19→20→39→58→67→78→98→117→118→136→156→161`分页。当前包对12个真实结构阶段逐次发布，故“打开小窗即一次出现全部161条”未实现。静态同版本AwemeCore证明retained `AWEIMChatListViewController -loadMoreDataIfNeedWithCompletion:` offset=`524007272/types v24@0:8@?16`以及`AWEIMChatListControllerViewModel` async/paged接口存在。
- **93 QQ全局服务诊断**：在完整67条库存ready后，白名单解析`KernelServiceWrapper +currentActiveWrapperSession`与`OCIQQNTWrapperSession -getAvatarService`的direct owner/types/args/image/offset；仅当两者均`@16@0:8`、2参数、QQ image时调用getter，并要求返回exact `OCIQQNTWrapperSession/OCIKernelAvatarService`。随后只输出`getAvatarPathWithIdentity:type:size:shape:`、`getAvatarImage:size:shape:`、`asyncGetAvatar:callback:`的metadata，三者`invoked=0`，不读取identity/path/image。92裸ProAvatar队列被运行时禁用，不再产生6秒超时。
- **93 抖音首页全量分页实验**：有界遍历当前window/controller containment，要求唯一retained `AWEIMChatListViewController`且当前`chatList.count>0`；exact调用`loadMoreDataIfNeedWithCompletion:`，每个completion只记录countBefore/After并在增长时继续，最多16页、单页8秒、最多10次启动门重试。探针不调用navigation/present、不访问table/cell；终端输出finalCount/pages/noGrowth/timeout/exception。93不把20条当成功，目标是在用户不进入消息列表的情况下得到约161 finalCount；诊断阶段仍保留现有Dock发布，正式一次提交等证据通过后实现。
- **93 抖音最终头像completion诊断**：独立选择一组App提供的匿名URL候选，调用一次`AWEIMAvatarUtility loadAvatarWithIMCache...completion:`，不写Store；自定义capture view只计`setImageCount`和first/final存在性，等待原生completion后记录final是否不同及视觉有效，12秒终止。92普通/特殊头像自动队列在93中均停用，避免默认图继续污染verified Store；既有verified图仅用于显示。
- **93 冻结与离线证据**：源码commit=`83cc50f34030740a442b29ee7a8cdd0447ca3f3e`，tag=`meiflow-0.8.8-93-code`。专项门禁锁定QQ全局service metadata-only、抖音load-more exact offset/16页/8秒/no-navigation、头像staged/final completion及两条旧队列禁用；`./tests/run.sh`全量通过，`git diff --check`、arm64e debug/final编译和六个payload plist lint通过。这些不等于首页已取得161或QQ service可调用。
- **93 final候选身份**：`packages/com.xcode.meiflow_0.8.8-93_iphoneos-arm64e.deb`，构建时间=`2026-08-20 17:05:55 +0800`，`591100` bytes，SHA-256=`86e4c39adf8c65c5d851696787b125abc87876ceae45d157cc794e6ef6716be6`。主/Prefs UUID=`77CFC326-DBB5-32A3-AE38-A81943229B14` / `BE697900-C166-3DFC-BA80-1AF2F88F1E55`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-93/iphoneos-arm64e/Installed-Size 2028/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08893-audit.PzIV9J`。本轮未上传、未安装、未重载。
- **93 最小真机矩阵**：①安装/重载、核对dpkg与实际UUID，先开新日志。②QQ只打开轻量小窗并停消息列表3秒，取得一条`qq-kernel-avatar-service`及三条`qq-kernel-avatar-method`；不滚动、不点Dock、不等头像。③彻底结束抖音进程后重新开日志，使用底角手势打开抖音轻量小窗后只停首页至少30秒，严禁进入消息列表、点击Dock或切换消息tab。成功证据为`headless-pagination-start ready=1 initialCount≈20`后多条page completion最终`finalCount≈161`，同时`navigationMutationInvoked=0/viewPresentationInvoked=0`；另取得唯一avatar-completion诊断。④任何Safe Mode、App crash、抖音自动跳入消息页、明显UI跳动或持续发热立即停止。固定/常用、通知、键盘、微信、三形态小窗均不测。
- **93 安装身份与日志**：设备`dpkg=0.8.8-93`，实际主/Prefs UUID=`77CFC326-DBB5-32A3-AE38-A81943229B14` / `BE697900-C166-3DFC-BA80-1AF2F88F1E55`与候选一致，SpringBoard PID=`33409`。证据目录=`/private/tmp/meiflow-08893-live.xNIjy8`；full=`389182245` bytes/`2301434`行、SHA-256=`e409cc281c983226ef65bcd002f43ceec3fa2d965c20d656a42ea055b9cbd356`。测试窗口没有SpringBoard/QQ/Aweme Safe Mode、crash、Jetsam或watchdog。抖音PID=`33464`在正式首页步骤前已存在，因此该窗口证明“无消息列表controller的首页恢复态”，不扩大成一次新的冷进程证明。
- **93 QQ否定结论**：QQ库存仍为`raw=76/accepted=67/visibleAvatar=10`，发布后Store真图仅18，用户确认仍有大量Q占位。诊断在调用任何私有getter前就输出`wrapperClass=0/sessionClass=1/serviceClass=1/privateInvocation=0`；当前源码写的是不存在的短类名`KernelServiceWrapper`，而同版本QQ Mach-O真实类为`_TtC26KernelServiceWrapperModule20KernelServiceWrapper`。此外`OCIKernelAvatarService`真实方法为`getAvatarPath:size:`、`getGroupAvatarPath:size:`、`getAvatarPathByUin:size:`等，并不存在93预设的三个selector。该方向不能通过延时或放宽class门修复。
- **93 抖音否定结论**：首页`IESIMChatDataManager.loadSessions`在约1秒内得到并发布20条；十次无UI分页尝试始终`controllerCount=0/initialCount=0/loadMoreContract=0`，说明首页根本没有retained `AWEIMChatListViewController` receiver，`loadMoreDataIfNeedWithCompletion:`零次执行。用户确认30秒内始终停首页且Dock约20条。独立头像诊断为`setImageCount=3/firstImagePresent=1/finalImagePresent=1/finalDiffersFromFirst=0/finalVisualDetailAccepted=1/completionCalled=0/timeout=1`，证明生产不能等待completion，也不能把第一次`setImage:`无条件当真图。
- **94 QQ原生头像收口**：删除93错误Kernel service诊断和92裸`ProAvatarView`加载队列。普通C2C/Group直接使用91真机已闭合的`identity==peerUin/type=1或4/size=140/shape=0`，调用当前QQ Mach-O exact `_TtC9ProAvatar16ProAvatarService`：memory offset=`157156384/types @48@0:8@16q24q32q40`、async offset=`157161168/types @56@0:8@16q24q32q40@?48`、path offset=`157169508/types @48@0:8@16q24q32q40`。先读memory/path，未命中才用返回`UIImage`的App原异步completion；不接受同步返回占位、不调用force-download。每个身份single-flight、全进程总并发仍≤2、6秒终止、后台取消、0.75–2秒批量publish。DataLine等特殊会话只在现有原生hook观察到exact identity/type/size/shape后清除旧终态并单次入队，不猜identity。
- **94 抖音全库存收口**：删除93对不存在首页receiver的ChatList分页。首批20条建立后，对同一个`IESIMChatDataManager`读取exact `hasMore B16@0:8` offset=`518065924`；为真时只调用一次manager-owned `loadRemainSessionsWithCompletion: v24@0:8@?16` offset=`517997768`，不创建/显示controller，不操作navigation/table/cell，不增加轮询。首批publication延后到remaining completion；完成后从同一`chatDict`重新生成按`TIMXOConversation.sortOrder`排序的完整库存并一次提交，目标为首页直接约161条。
- **94 抖音头像收口**：恢复现有`AWEIMAvatarUtility` App-native URL候选队列，但先调用exact `AWEIMAvatarCacheManager.defaultAvatarPlaceholder @16@0:8` offset=`521443972`。capture view每次`setImage:`只在规范化bytes非空且不等于App默认占位图时写Store，其他阶段继续等待；不依赖93已证明不会回调的completion，不恢复插件`NSURLSession`，仍为最多4候选、全进程并发2、12秒终止、后台取消及批量publish。头像真假继续不参与点击资格、顺序、固定/常用或状态圈。
- **94 冻结与离线证据**：源码commit=`09dcf612c7feffbd683aa1412f97bad508a6f0d3`，tag=`meiflow-0.8.8-94-code`。专项平台门禁、完整`./tests/run.sh`、`git diff --check`、arm64e debug/final编译和六个payload plist lint全部通过。当前QQ/Aweme Mach-O另行核对了上述selector、types和offset；这些仍只是当前App版本静态合同，不等于真机回调、161库存或头像已通过。
- **94 final候选身份**：`packages/com.xcode.meiflow_0.8.8-94_iphoneos-arm64e.deb`，构建时间=`2026-08-20 18:17:07 +0800`，`589546` bytes，SHA-256=`47edff599a214dd254bf476a5d757bf4739db108c6af325682650791290bbb9c`。主/Prefs UUID=`35A84F2B-4B81-3D4F-9A61-D974AAB74336` / `3159685A-7C37-3966-9098-00C2EBB678E8`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-94/iphoneos-arm64e/Installed-Size 2028/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08894-audit.LT11r6`。包内存在remaining/full-inventory、App placeholder和ProAvatar completion合同，不存在93 headless/Kernel诊断或force-download字符串。本轮未上传、未安装、未重载。
- **94 最小真机矩阵**：①安装后先核对`dpkg=0.8.8-94`和设备实际主/Prefs UUID，再开全新日志。②QQ冷开轻量小窗停原生消息列表15秒，不滚动/点会话；要求`accepted=67`后普通会话持续出现`source=qq-native-provider stage=memory/path/completion`，`activeAvatarLoads≤2`且Q占位显著少于93；若连续native-provider timeout或串头像立即停止。③彻底结束抖音后打开轻量小窗，只停首页30秒，不进消息列表；要求`global-bootstrap rawCount=20 publicationDeferred=1 -> global-remaining-start ready=1 -> global-remaining-completed completionCalled=1 finalCount≈161 -> global-bootstrap ready=1 rawCount≈161 -> publish-completed records≈161`，页面不得自动跳转。④继续停首页观察头像逐批替换，App默认抖音占位不得升级为verified；active≤2，后台后active/queued归零，无持续明显发热。⑤最后各点一条QQ/抖音原占位项，仍须进入正确会话；固定/常用/彩虹/蓝圈本包未改，只做一次冒烟。任何Safe Mode、错会话、QQ/Aweme/SpringBoard crash或抖音首页无法结束全量加载都停止并保留同一日志。
- **94 安装身份与证据**：设备`dpkg=0.8.8-94`，实际主/Prefs UUID=`35A84F2B-4B81-3D4F-9A61-D974AAB74336` / `3159685A-7C37-3966-9098-00C2EBB678E8`与候选一致，SpringBoard PID=`33647`。证据目录=`/private/tmp/meiflow-08894-live.cMuV4n`；full=`479512166` bytes/`2999715`行、SHA-256=`e74fd9b73dd449c05d371c81e3dcdec258ba0862c8645086d70f861f49f6a30c`。SpringBoard/QQ/Aweme PID=`33647/33697/33706`在目标窗口内稳定，无三者Safe Mode、crash、Jetsam或watchdog终止。
- **94 QQ真机通过项**：库存稳定`raw=76/accepted=67`。首轮server `verifiedAvatarCount=30`，随后不到1秒完成36次App-native更新：memory=3、path=1、completion=32、provider failure/timeout=0、force-download=0；唯一批量publish后为`verifiedAvatarCount=66/67`且active/queued归零。三次Dock均`row matchCount=1/found=1 -> activation-settled matched=1/reason=completed`。因此QQ系统性Q占位与点击问题已闭合，只剩最多1条没有精确头像参数的特殊会话；95不改QQ。
- **94 抖音三重根因**：①`loadSessions`得20后，`loadRemainSessionsWithCompletion:`真实执行且约0.94秒完成，但只到`finalCount=67`，证明它只补本地剩余缓存，不等于远端全量。②首页67条均为`TIMXOConversation`，13次点击全部`routeModelPresent=0/routeEligibilityKnown=0/ready=0`，高层transfer从未调用。③进入私信列表首屏后源码用当前19条`currentIdentities`删除其余全局session，日志随即`records=67 -> records=19`；滚动才按`39→58→67→78→98→117→118→136→156→161`重新发布。最终raw/eligible=`166/161`且verified=`155`。这与用户看到“首页约40多条不可点、进列表回落20可点、滚动才补全”一致，不是触控或头像真假导致。
- **95 manager远端全量**：本地20→67完成后，读取同一`IESIMChatDataManager.hasMoreRemote B16@0:8` offset=`518001276`；为真时按App completion串行调用`continueFetchPullWithCompletion: v24@0:8@?16` offset=`518001380`，每页只在上页completion后继续，最多16页、单页8秒。停止条件是App自己的`hasMoreRemote=NO`而非硬编码161；中间页不publication、不创建controller、不操作navigation/table/cell、无周期timer。contract/exception/timeout/页数上限任一失败时不发布不完整当代库存。
- **95 页面绑定overlay**：`AWEIMChatListViewController.chatList`仍按App原数组取得当前model/row/头像，但只更新全局同identity的`nativeAnchor/listIndexPath/nativeListIdentity`；不再删除当前页面未加载的全局session，也不再用页面row覆盖已有`TIMXOConversation.sortOrder`。进入私信列表、切换会话或继续滚动只补绑定与头像，Dock数量保持最终全局库存；绑定结构变化本身不触发Store全量重写。
- **95 任意页面路由**：当前ChatList存在且目标row已加载时继续走已验证App原selection；目标不在当前页、列表未创建、处于首页或聊天页时，不再因`authoritativeListAvailable`直接负ACK。对目标全局`TIMXOConversation`按点击调用exact `AWEIMCoreConversationUtil.awe_convertToChatModel: @24@0:8@16` offset=`521608152`；返回必须是`AWEIMChatModel`，且完整identity、conversationType、`isFromIMSDK=YES`同时匹配才进入既有`AWEIMTransferUtility`高层route，最终仍由页面identity settled决定ACK。插件不手工构造model、不预转换161条。
- **95 冻结与离线证据**：源码commit=`fd321c9eaebb9cef95caef83be9e5d379916b50e`，tag=`meiflow-0.8.8-95-code`。专项门禁反向禁止页面子集删除全局库存和partial-list阻断高层fallback，锁定remote page/terminal、no-UI/no-polling、转换器exact ABI和value-free日志；完整`./tests/run.sh`、`git diff --check`、arm64e debug/final编译与六个payload plist lint通过。QQ/微信/通知/键盘/三种小窗未改；以上不等于远端completion或转换器已真机。
- **95 final候选身份**：`packages/com.xcode.meiflow_0.8.8-95_iphoneos-arm64e.deb`，构建时间=`2026-08-20 18:52:59 +0800`，`591576` bytes，SHA-256=`185216d971ed03c3486681027bae1dbcc423bf4472cbb7585b477895f0e2c04d`。主/Prefs UUID=`DCD7A35C-1E15-3E0A-8E97-63EC899DA142` / `2F1A2D54-E9F7-3FF3-9614-90D91E6F3220`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-95/iphoneos-arm64e/Installed-Size 2028/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08895-audit.wwqSjO`。包内存在remote page/terminal、global-preserved与App converter合同，不存在93 headless/Kernel或force-download字符串。本轮未上传、未安装、未重载。
- **95 最小真机矩阵**：①安装/UUID核对并开全新日志。②彻底结束抖音后打开Lightweight，只停首页：要求`remaining 20→约67`后出现多条`global-remote-page countBefore/After`，最终`global-remote-completed hasMoreRemote=0/failure=0 -> global-bootstrap ready=1 -> publish-completed records≈全部真实会话`；最终前不得发布20/67。③首页点A/B各一次，要求`route-model-converted ready=1/conversionInvoked=1 -> high-level-preflight ready=1 -> route-invoked -> settled matched=1`。④进入私信列表但不滚动，Dock数量不得回落到约19，日志必须`pageBindings≈19/globalRecords≈全量/globalInventoryPreserved=1`；分别点击当前首屏内和首屏外会话，前者走list-selection、后者走high-level fallback，均settled成功。⑤在聊天页再点另一首屏外会话，仍须成功。⑥观察后台后没有继续remote page或持续发热。任何Safe Mode、自动跳页、错会话、remote failure、全量库存回落或目标进程crash立即停止。
- **95 安装与真机否定**：设备`dpkg=0.8.8-95`，实际主/Prefs UUID=`DCD7A35C-1E15-3E0A-8E97-63EC899DA142` / `2F1A2D54-E9F7-3FF3-9614-90D91E6F3220`一致，SpringBoard PID=`33816`。证据目录=`/private/tmp/meiflow-08895-live.CfXO6y`；full=`142847864` bytes/`826206`行、SHA-256=`a0d418cb7318bb52c8406f019fef6c69325c19b9b7322525a515087bdcfd69cd`。`loadRemainSessions`本轮20→20；remote page0仍20、page1才20→67，page2–15全部`67→67/grew=0/hasMoreRemote=1/sourceEvents=0`且completion立即返回，最终`pages=16/boundedStop=1/finalCount=67`。按atomic fail-closed没有任何publish/Dock，用户等待45秒仍无Dock；SpringBoard/Aweme无Safe Mode、crash、Jetsam或watchdog终止。该方法是全局IM pull触发器，不是列表cursor；不得增加延时/页数或发布67。
- **96 共享列表controller诊断**：删除95整条`hasMoreRemote/continueFetchPull`循环。首页本地remaining结束后，exact取得`AWEIMChatListDataControllerManager.sharedIntance @16@0:8` offset=`283840148`，只调用一次`createBaseChildDataControllers @16@0:8` offset=`283840316`；返回必须是≤32项NSArray且exact `AWEIMRefactorChatDataController`唯一。读取其`chatCount q16@0:8` offset=`524494160`、`hasMore B16@0:8` offset=`524494032`、`hasMoreRemoteChat B16@0:8` offset=`524494096`，只调用一次`loadRemainingChatListWithCompletion: v24@0:8@?16` offset=`524492500`。receiver强持有到completion或12秒timeout；前后只记录controller/manager计数和布尔，`pageLoop=0/storePublished=0/navigationInvoked=0`。
- **96 单条route model诊断**：从当前global inventory按原生顺序选择一条匿名`TIMXOConversation`，调用一次95已锁定的`awe_convertToChatModel:`并复用完整identity/type/isFromIMSDK验证，只记录布尔结果；`storePublished=0/navigationInvoked=0/transferInvoked=0`。不预转换全量、不显示Dock、不测试点击。这样同包确认共享列表receiver和首页转换器两个最终ABI。
- **96 冻结与离线证据**：源码commit=`c930a40620b4474ad5c99d35c5fe3a1d941eddb0`，tag=`meiflow-0.8.8-96-code`。专项门禁反向禁止95 manager remote字符串，锁定controller factory/refactor四getter+load、进程one-shot、无page loop/Store/navigation以及单条转换；完整`./tests/run.sh`、`git diff --check`、arm64e debug/final编译与六个payload plist lint通过。QQ/微信/通知/键盘/三种小窗未改；96为诊断包，不应出现Dock。
- **96 final候选身份**：`packages/com.xcode.meiflow_0.8.8-96_iphoneos-arm64e.deb`，构建时间=`2026-08-20 19:23:10 +0800`，`592356` bytes，SHA-256=`f8ba1b0c888cf049f88603bc9cc3d7496ed8358b0e1a8525deddaa1bcdff2015`。主/Prefs UUID=`220D0C40-34EE-3EBC-ABF8-D4EA36885F92` / `A9F6FDF9-EEC7-3D9A-9268-22F31B9BB40C`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-96/iphoneos-arm64e/Installed-Size 2028/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08896-audit.0Eqi8e`。包内存在data-controller/route-model诊断及`storePublished=0/navigationInvoked=0`，不存在95 `continueFetchPull/global-remote-page`、93 headless/Kernel或force-download字符串。本轮未上传、未安装、未重载。
- **96 安装身份与证据**：设备`dpkg=0.8.8-96`，实际主/Prefs UUID=`220D0C40-34EE-3EBC-ABF8-D4EA36885F92` / `A9F6FDF9-EEC7-3D9A-9268-22F31B9BB40C`与候选一致，SpringBoard PID=`34569`。证据目录=`/private/tmp/meiflow-08896-live.IqLMFx`；full=`211886577` bytes/`1273002`行、SHA-256=`b2dea5cb9a6da9a68ba271effac40001e875cd686835e4dcf6daa57d4caf7cea`。目标窗口无Safe Mode、SpringBoard/Aweme crash、Jetsam或watchdog；没有Dock、路由或activation。
- **96 真机闭合项**：本地remaining仍只到67；单条`TIMXOConversation -> AWEIMChatModel`转换完整通过，日志为`conversionContract=1/conversionInvoked=1/modelReturned=1/identityMatched=1/fromIMKnown=1/fromIM=1/typeMatched=1`。该生产converter方向已闭合，后续诊断不再重复执行，也不把单条成功外推为全库存已加载。
- **96 data-controller断点**：`AWEIMChatListDataControllerManager.sharedIntance`返回成功，但旧代码只接受`createBaseChildDataControllers`返回≤32项NSArray，设备结果为`controllersArray=0/controllerCount=0/refactorCount=0/loadContract=0/loadInvoked=0`。这只能证明“返回值未满足旧NSArray门”，不能区分nil、直接controller、NSDictionary values、NSSet或未知包装器；不得根据复数方法名猜返回类型。
- **97 返回形状诊断**：仍只调用一次相同exact factory。候选若为exact `AWEIMRefactorChatDataController`则直接收集；若为≤32项NSArray、NSDictionary或NSSet，则分别只读取元素、`allValues`或`allObjects`。使用`NSHashTableObjectPointerPersonality`按对象指针去重，只在唯一exact Refactor receiver且四项ABI/getter完整时执行既有一次`loadRemainingChatListWithCompletion:`；nil、超限、未知包装器、多receiver或ABI缺失全部fail-closed。日志只增加候选runtime class与形状/数量布尔，不读取字典key、不用KVC、不记录身份、昵称、URL、头像bytes。
- **97 冻结与离线证据**：源码commit=`8da91e5`，tag=`meiflow-0.8.8-97-code`。已闭合的单条route-model one-shot诊断从运行路径删除，但生产`douyinRouteModelForSession:`与value-free conversion审计保留。专项门禁、`git diff --check`、arm64e debug/final编译及完整`./tests/run.sh`全部通过；未修改QQ、微信、通知、键盘、三形态小窗、Dock投影或Store发布。
- **97 final候选身份**：`packages/com.xcode.meiflow_0.8.8-97_iphoneos-arm64e.deb`，构建时间=`2026-08-21 10:34:37 +0800`，`591822` bytes，SHA-256=`a79d623a996edfe6269ea9782df7eaca73a7023c79bbb5ece79f6ba557344237`。主/Prefs UUID=`111DB101-D66C-3E19-9BF3-2A3B93E00911` / `9217FDFE-F9E8-3E7B-98E2-AE4ABEE6A02D`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-97/iphoneos-arm64e/Installed-Size 2028/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08897-audit.xCn311`。包内存在97形状字段，不存在已完成的`douyin-route-model-diagnostic`。本轮未上传、未安装、未重载。
- **97 安装身份与证据**：设备`dpkg=0.8.8-97`，实际主/Prefs UUID=`111DB101-D66C-3E19-9BF3-2A3B93E00911` / `9217FDFE-F9E8-3E7B-98E2-AE4ABEE6A02D`与候选一致，SpringBoard PID=`35421`。证据目录=`/private/tmp/meiflow-08897-live.7H6bnF`；full=`120828831` bytes/`685699`行、SHA-256=`f6fa2dbe5c5a4173d1052bc25d9ea808aec0f85a3026ae25c74020837cf706fc`。抖音新PID=`35481`，目标窗口无SpringBoard/Aweme crash、Safe Mode、Jetsam或watchdog终止，未见thermal level异常。
- **97 真机结果**：抖音首批20、本地remaining完成后为67；共享manager存在，但唯一preflight为`candidatePresent=0/candidateClass=nil/isDirectRefactor=0/isArray=0/isDictionary=0/isSet=0/loadInvoked=0/storePublished=0/navigationInvoked=0`。这排除了97支持的四种非nil形状，但通用`MFObservedInvokeObjectGetter`会把ABI失败、Objective-C异常和真实nil合并，故不能把97写成“App factory正常返回nil”。
- **98 factory四态诊断**：不再用通用getter调用`createBaseChildDataControllers`。先分别记录direct method、receiver class、types、image、offset及`MFObservedMethodContract`结果；合同成立才设置`factoryInvoked=1`并直接调用exact IMP，catch只设`factoryThrew=1`且`factoryExceptionLogged=0`，返回对象另记`factoryReturned`。随后完全复用97的容器形状、≤32项、指针去重、唯一exact receiver和单次load合同。
- **98 冻结与离线证据**：源码commit=`ed91674`，tag=`meiflow-0.8.8-98-code`。专项门禁要求`factoryMethodPresent/ReceiverMatches/TypesMatch/ImageMatch/OffsetMatch/ActualOffset/Contract/Invoked/Threw/Returned`全链，并禁止异常内容日志；`git diff --check`、arm64e debug/final构建、完整`./tests/run.sh`及六个payload plist lint通过。QQ、微信、头像、排序、Dock、Store、路由、通知、键盘与三形态小窗未改。
- **98 final候选身份**：`packages/com.xcode.meiflow_0.8.8-98_iphoneos-arm64e.deb`，构建时间=`2026-08-21 10:53:19 +0800`，`592770` bytes，SHA-256=`1619b4a7d6eeffccfa48342dbb928462c8bbe10742164f424c19ff8719ba9537`。主/Prefs UUID=`FA1BDF0E-F510-3B5B-B320-97F4F18D1A3B` / `478E0C1A-A5E5-3B78-A50E-9C163CA26ACE`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-98/iphoneos-arm64e/Installed-Size 2028/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08898-audit.LPQcRm`。本轮未上传、未安装、未重载。
- **98 安装与两轮证据**：设备主/Prefs UUID与候选一致，SpringBoard PID=`35579`。首轮full=`/private/tmp/meiflow-08898-live.bjnVbC/idevicesyslog-full.txt`，`105573490` bytes/`609578`行、SHA-256=`6650f48f1f58f0922095569b35e17631b36b9cedd5fcdc9c6ba814a2ae76a27a`；抖音PID=`35640`恰在attempt5调用`loadSessions`后由attempt6先行exhausted，factory未执行。第二轮full=`/private/tmp/meiflow-08898-warm-reopen.lVVxx9/idevicesyslog-full.txt`，`117705467` bytes/`662664`行、SHA-256=`dd38b5151387793b0779a0cac925d15fc7ad5220bb506da94e95ec3facb7e487`；关闭再开实际产生新PID=`35694`，但启动更快并完成决定性诊断。两轮均无目标crash、Safe Mode、Jetsam或watchdog终止。
- **98 factory正式否定**：第二轮20→67后得到`factoryMethodPresent/ReceiverMatches/TypesMatch/ImageMatch/OffsetMatch/Contract/Invoked=1`、`factoryActualOffset=283840316`、`factoryThrew=0/factoryReturned=0`。因此`createBaseChildDataControllers`在首页exact调用后正常返回nil，不是ABI、异常或容器问题；这条首页receiver方向关闭，不增加延时、attempt或猜参数。
- **99 静态构造链证据**：当前AwemeCore元数据证明`AWEIMChatListViewController`直接拥有`chatListDataController/setChatListDataController:` offsets=`524087896/524087908`；manager还拥有`__chatListDataControllerForIdentify:couldNullable:`与`chatListDataControllerForIdentify:` offsets=`283840908/283841488`。Refactor controller直接拥有`chatCount/hasMore/hasMoreRemoteChat/loadRemaining.../chatDataManager/config`。App模型是页面装配时按identify注册/查询，不是无参数factory全局创建。
- **99 metadata-only观察**：exact hook App的`setChatListDataController:`，先执行原实现再记录注入对象class，并用exact getter交叉核对；只读取Refactor计数/布尔和dependency存在性。`identify`只记录owner/types/image/offset，值不读取；两个manager identity查询只核对合同不调用。probe仅保存weak controller，8秒后一次性记录对象、list controller和getter是否仍由App持有；`controllerRetainedByProbe=0/managerQueryInvoked=0/loadInvoked=0`，无timer循环、Store、Dock或navigation。
- **99 冻结与离线证据**：源码commit=`ab05fec`，tag=`meiflow-0.8.8-99-code`。已否定的96–98 factory实现、专属状态、常量和二进制日志字符串全部删除。专项门禁、`git diff --check`、arm64e debug/final构建及完整`./tests/run.sh`通过；QQ、微信、头像、排序、通知、键盘和三形态小窗未改。
- **99 final候选身份**：`packages/com.xcode.meiflow_0.8.8-99_iphoneos-arm64e.deb`，构建时间=`2026-08-21 11:27:24 +0800`，`592258` bytes，SHA-256=`02fee97c43c3c986b8fa44c085d3ef77af8d98d4b6fc3113aed07be98ee99c16`。主/Prefs UUID=`07374605-415A-3C9D-8BBE-98AE5013AD37` / `4E6CF564-F4D9-3F9F-BB69-2F00783EE26C`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-99/iphoneos-arm64e/Installed-Size 2028/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08899-audit.ptZ5cN`。本轮未上传、未安装、未重载。
- **99 安装与真机结果**：设备主/Prefs UUID与候选一致，SpringBoard PID=`35818`、抖音PID=`35873`。full=`/private/tmp/meiflow-08899-live.BMTiqL/idevicesyslog-full.txt`，`141683122` bytes/`807379`行、SHA-256=`077ff65da66480e43521a222a5f0eaadef4cb6b5f5cd913aa8c79c70008df7d5`。20→67后进入私信列表，`douyin-list-refresh-drained ready=1`共3轮，但exact setter hook零调用，getter fallback也未取得对象，binding/retention均0；无query/load/Store/navigation及目标crash。故当前ChatList的`chatListDataController`属性不是活跃数据owner，不能解释为receiver8秒后释放。
- **100 静态owner证据**：当前AwemeCore存在进程单例`AWEIMBaseDataController.sharedInstance` offset=`523502468`，并直接拥有`createChildDataControllersIfNeeded/setupIMDataWithContext:/hasMoreChat/loadRemainingChatListWithCompletion:/chatArray/chatDict/isFinishedLoadFirstPageData/chatDataController/childDataControllers`。ChatList自身的`__isNeedLoadMoreWithBaseDataContorller`又直接指向该owner；这与首页20→67、列表自然分页到161而页面属性为空的真机现象一致。
- **100 首页只读诊断**：优先在remaining完成后执行，另有进程启动10秒唯一fallback，二者由one-shot状态互斥、无轮询。只调用exact`sharedInstance`和只读getter；children必须为≤32项NSArray才枚举class，库存只记录≤512计数。记录Base主/子controller、库存、`hasMoreChat/finishedFirstPage`、create/setup/load合同及主controller是否exact Refactor和依赖状态；`createChildrenInvoked=0/setupInvoked=0/identifyRead=0/loadInvoked=0/storePublished=0/navigationInvoked=0/controllerRetainedByProbe=0`。
- **100 冻结与离线证据**：源码commit=`84b8b7c`，tag=`meiflow-0.8.8-100-code`。99 setter/getter binding hook、weak状态、retention逻辑及二进制事件字符串全部删除。专项门禁、`git diff --check`、arm64e debug/final构建、完整`./tests/run.sh`和六个payload plist lint通过；QQ、微信、头像、排序、通知、键盘及三形态小窗未改。
- **100 final候选身份**：`packages/com.xcode.meiflow_0.8.8-100_iphoneos-arm64e.deb`，构建时间=`2026-08-21 11:46:56 +0800`，`591804` bytes，SHA-256=`9e5669c564c7eff5267babea5c57c8e4ed39e266d96837d44445cdcb1f84fe99`。主/Prefs UUID=`CE141AC7-CBC9-3C7A-9A16-F04A98D50EC4` / `9B5C0037-F1A8-3855-A9AC-364142087F6F`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-100/iphoneos-arm64e/Installed-Size 2028/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08900-audit.hUpceF`。本轮未上传、未安装、未重载。
- **100 安装与真机结果**：设备主/Prefs UUID与候选一致，SpringBoard PID=`35977`、抖音PID=`36033`。full=`/private/tmp/meiflow-08900-live.53GC28/idevicesyslog-full.txt`，`107377420` bytes/`598676`行、SHA-256=`996988bbaa918df0554585f826658230922a736f08d82c1a8413dc21d028dc29`。20→67后唯一Base事件无create/setup/load/Store/navigation，目标窗口无crash、Safe Mode、Jetsam或watchdog终止。
- **100 receiver闭合**：`sharedContract/invoked/returned=1`、Base exact；`chatDataControllerClass=AWEIMRefactorChatDataController/refactorExact=1`，Refactor `chatCount=67/hasMore=1/hasMoreRemote=1/manager=1/config=1/loadContract=1`；Base `chatArray/chatDict=20/20`、`hasMoreChat=1/finishedFirstPage=1/baseLoadContract=1`。children getter未形成≤32项NSArray，但主controller独立getter已闭合，不阻塞。
- **101 Base高层静态转发**：当前AwemeCore反汇编证明Base `hasMoreChat`先取`mainChatDatasource`再询问`hasMoreChat`；Base `loadRemainingChatListWithCompletion:`调用`mainChatDatasource acquireChatsWithReason:2 callback:`，callback再把当前hasMore BOOL传给调用方。故101调用Base公开协调层，不直接调用Refactor同名方法。
- **101 单次行为诊断**：完整preflight必须同时具备Base exact singleton/首屏完成/hasMore、Refactor exact/manager/config/hasMore/hasMoreRemote及两层load合同和初始计数。只调用一次Base load，completion保留BOOL hasMore；15秒timeout。terminal比较Base array/dict、global manager和Refactor count以及三组hasMore；`pageLoop=0/createChildrenInvoked=0/setupInvoked=0/identifyRead=0/storePublished=0/navigationInvoked=0/periodicTimer=0`。
- **101 冻结与离线证据**：源码commit=`26a3fa8`，tag=`meiflow-0.8.8-101-code`。100 metadata-only事件和children分类删除；首次编译发现并删除100遗留的unused children offset，随后专项门禁、`git diff --check`、arm64e debug/final构建、完整`./tests/run.sh`和六个payload plist lint通过。QQ、微信、头像、排序、通知、键盘和三形态小窗未改。
- **101 final候选身份**：`packages/com.xcode.meiflow_0.8.8-101_iphoneos-arm64e.deb`，实际候选文件时间=`2026-08-21 12:07:11 +0800`，`593640` bytes，SHA-256=`4d51ec288112634c7c08526345d8a59fed21d31dd5b4146b36f0637ad06e9552`。主/Prefs UUID=`6964813C-7CB6-33F1-BEE0-5F0BF9EEB8F0` / `A60DF90A-2D12-3D96-8C47-85F5DE348DC4`；主Mach-O=`arm64e/minos17.1/SDK26.2`。control=`0.8.8-101/iphoneos-arm64e/Installed-Size 2044/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08901-audit.U9Vx06`，其中`12:07:30`是复制展开时间而非原包时间。本轮未上传、未安装、未重载。
- **101 最小真机步骤**：安装/UUID核对并开全新日志；彻底结束抖音后用Lightweight打开，只停首页至少20秒，不进私信、不点Dock、不切Tab。必须取得`douyin-base-load-diagnostic` preflight与terminal；任何自动跳页、Dock、明显持续发热、Safe Mode或crash立即停止。
- **101 安装身份与无效首轮**：设备确认`dpkg=0.8.8-101`、实际主/Prefs UUID与候选一致，SpringBoard PID=`36137`。首轮 `/private/tmp/meiflow-08901-live.zDrIjD/idevicesyslog-full.txt` 为`137678637` bytes/`816680`行、SHA-256=`86c7a309f761b1ac99715e25548fc55c0f2b5ebf2ac93f35640bf47065e5d1c3`；抖音旧PID=`36184`在测试前已处于suspended/after-life，手势只恢复旧进程，且没有101 preflight/terminal，因此该轮不能评价101业务行为。
- **101 有效重采与行为结论**：确认旧PID退出后重新采集，抖音新PID=`36238`。有效日志 `/private/tmp/meiflow-08901-retry.y15h8n/idevicesyslog-full.txt` 为`96778179` bytes/`529551`行、SHA-256=`b3a562fc0087c07b1bb6cefb5cc5d4b262132ce13376000b4e613365e8f2c97e`。完整preflight从`Base array/dict=20/20、global/refactor=67/67、Base/Refactor/remote hasMore=1`进入；一次Base调用约`18.18ms`完成，completion `hasMore=1`，Base array/dict增长为`40/40`，global/refactor仍为`67/67`，三组hasMore仍为1。没有create/setup/identity/Store/navigation，也无目标crash、Safe Mode、Jetsam或watchdog。它直接证明该公开协调方法的一次调用只推进Base一页，不能把completion或Refactor 67外推成“已加载全部会话”。
- **102 分页诊断合同**：只在101同一完整preflight后调用Base高层方法；最多16页、单页8秒、总计60秒，严格单飞。每页只在App completion返回后读Base array/dict、global与Refactor四个计数；四者至少一个增长才允许下一页，零增长立即以`no-progress`结束。completion或Base明确`hasMore=0`即结束；16页只是异常安全上限，不是目标数量，也不硬编码用户观察到的161。没有固定sleep、周期timer、create/setup/identity/Store/Dock/navigation或发布。
- **102 冻结与离线证据**：源码commit=`72fb58f`，tag=`meiflow-0.8.8-102-code`。专项生产源码门禁、`git diff --check`、arm64e debug/final构建和完整`./tests/run.sh`通过；QQ、微信、头像、排序、通知、键盘和三形态小窗未改。构建通过只证明状态机与包结构，不能证明App会连续返回更多页。
- **102 final候选身份**：`packages/com.xcode.meiflow_0.8.8-102_iphoneos-arm64e.deb`，构建时间=`2026-08-21 12:38:15 +0800`，`595970` bytes，SHA-256=`f06f0f2c6853c1bd3d0205574f865d660200a4c45d718b03dba4374c3dafb140`。主/Prefs UUID=`0EDEDE7E-D65F-3753-B5FA-3486D8FDCB29` / `7BC67B82-F3BD-3857-AFCA-03481E3D755B`；两者均为`arm64e/minos17.1/SDK26.2`。control=`0.8.8-102/iphoneos-arm64e/Installed-Size 2044/firmware >=17.1.1 && <17.1.2`；六个payload plist已展开核对，包内存在102 preflight/page-start/page-completed/terminal，旧101 `douyin-base-load-diagnostic`不存在。只读展开目录=`/private/tmp/meiflow-08902-audit.eRMLQc`。本轮未上传、未安装、未重载。
- **102 最小真机步骤**：先核对dpkg和两个设备实际UUID，再开全新USB日志；彻底结束抖音后直接打开Lightweight，只停首页至少70秒，不进私信、不切Tab、不点Dock。必须取得一条preflight、连续的page-start/page-completed以及唯一terminal；记录每页四层计数、completionHasMore、progressed、终止原因和是否发热。若自动打开页面、发布Dock、明显持续发热、Safe Mode或crash，立即停止并保留原始日志。
- **102 安装与真机结果**：设备`dpkg=0.8.8-102`，实际主/Prefs UUID与候选一致，SpringBoard PID=`36333`、抖音PID=`36385`。完整日志=`/private/tmp/meiflow-08902-live.l1Acrn/idevicesyslog-full.txt`，`203822047` bytes/`1125676`行、SHA-256=`8b3b761d1c7768f4d864633deaad81808b34284316ffe757cd4673fbca0dc662`；聚焦分页链=`douyin-pagination-key.txt`，`12680` bytes/26行、SHA-256=`423f27f8ce2a0ba295d8d126f3f23af971652cd2f3b7f9b1ca2859ebe1c02a7f`。
- **102 全量分页结论**：完整preflight从Base/global/Refactor=`20/20/20`开始，8页依次得到Base=`40/60/80/100/120/140/160/166`，global/Refactor=`67/67/117/117/161/161/161/161`；第8页completion `hasMore=0`，Base/Refactor hasMore均为0，terminal=`completion-has-more-false`、`pagesCompleted=8/progressPages=8/elapsed=3994ms`。`hasMoreRemote`最终仍为1，进一步证明它不能驱动继续分页。无no-progress/timeout/maximum-pages、目标crash、Safe Mode、Jetsam或watchdog；分页terminal后无MeiFlow持续事务。系统thermal state/level均为0，不能把无合同的`mTPL=10`外推成过热。
- **103 正式全量合同**：删除已否定的global manager `loadRemainSessionsWithCompletion:`、其状态/超时/事件及固定10秒诊断fallback；`loadSessions`后最多10次有界readiness尝试，随后只由Base做最多16页、单页8秒、总60秒的严格单飞加载。终态必须同时满足Base/Refactor hasMore=0、global count等于Refactor count且大于0；失败不发布、不清旧Store。
- **103 原子库存与页面解耦**：终态从Base `chatArray`读取原生`AWEIMChatModel`，逐条要求`isFromIMSDK`、完整sessionId/conversation identity、有效conversationType及高层transfer ABI；可投影模型数必须动态等于global/Refactor最终数量，不硬编码161。92设备已证明同版本最终`reported=166/eligible=161/excluded=5`，103保留Base数组原生顺序并只在全部候选闭合后一次性publish。每条session直接持有route model，所以首页和任意其他页面都走当前visible controller的高层transfer；进入ChatList只补当前row/model/头像并更新原生顺序，不移除全局离屏库存。
- **103 头像性能边界**：首次完整publish先让SpringBoard按稳定identity复用持久头像；102 hello已报告Store records=161。只有mapping判定非真实缓存的占位项才进入App原生头像队列，最多2并发并按0.75–2秒批量republish；不恢复插件批量URLSession下载。92同版本最终有155个real cache、6个`modelType=100/serviceType=0/conversationType=2`无URL候选；103源码会为全部闭合会话生成记录且头像真假不参与点击资格，但这6条若当前Store仍无真实缓存会继续占位，不能在真机前写成161个头像全部真实或全部点击已通过。
- **103 冻结与离线证据**：源码commit=`b61fe17`，tag=`meiflow-0.8.8-103-code`。专项生产源码门禁、`git diff --check`、完整`./tests/run.sh`、arm64e debug/final构建和六个payload plist lint通过；包内不存在旧partial manager、102 diagnostic、固定10秒fallback或硬编码161。QQ、微信、通知、键盘和三形态小窗代码未改。
- **103 final候选身份**：`packages/com.xcode.meiflow_0.8.8-103_iphoneos-arm64e.deb`，构建时间=`2026-08-21 13:14:32 +0800`，`595894` bytes，SHA-256=`ebecc6aae50e557e00b25f4bcc7f6c47d768d9bcc0df8f9e349eb4438d196ed4`。主/Prefs UUID=`DE7E9514-D042-374B-892F-A73AAD64F848` / `F04B1FDC-3051-311A-846B-F7B3D044380A`；两者均为`arm64e/minos17.1/SDK26.2`。control=`0.8.8-103/iphoneos-arm64e/Installed-Size 2044/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08903-audit.aWmSMs`。本轮未上传、未安装、未重载。
- **103 最小真机验收**：彻底结束抖音后用Lightweight打开并停留首页；要求无需进入私信列表即出现完整Dock，日志必须得到full-load terminal `loadSucceeded=1/inventoryCommitted=1`、full-commit `reported/expected/eligible/accepted`闭合及publish records=mappings=完整数。然后在首页、其他Tab、私信列表、聊天页各点击至少一个Dock头像，均须到正确会话并settled ACK；返回任意页面Dock仍保持完整数量。最后记录`avatarCacheReal/avatarCandidate/avatarNoCandidate`和热感，不能把占位与点击资格绑定。
- **103 安装身份与证据**：设备`dpkg=0.8.8-103`、实际主/Prefs UUID与候选一致，SpringBoard PID=`36510`、抖音PID=`36570`。完整日志=`/private/tmp/meiflow-08903-live.5ZsqQ9/idevicesyslog-full.txt`，`416979764` bytes/`2329892`行、SHA-256=`1e34d64f5215638e37529569fab9f75f5c1e9a6304a5197bc6480018ed9ec734`；聚焦key=`douyin-full-dock-key.txt`共759行。本轮无新SpringBoard/Aweme crash、Safe Mode、Jetsam或watchdog，日志末两个PID仍存活；system thermal level=0，`mTPL`后续为10但没有物理温度合同。
- **103 首页库存通过**：adapter启动后约5.79秒进入preflight，8页约5579ms完成；commit精确为`reported=166/expected=161/eligible=161/excluded=5/accepted=161/unresolved=0/duplicates=0/transferContract=1/avatarCandidate=155/avatarNoCandidate=6`。首次publish=`records=161/mappings=161/complete=1/avatarCacheReal=155`，SpringBoard revision1为`incoming/accepted/raw/projected=161`；没有partial snapshot。它通过“首次首页完整库存”，不是完整点击通过。
- **103 首页激活失败分类**：同一PID共有74次activation：9次`success=1/completed`，43次`native-failed`，22次`not-ready`。43次失败全部是`routeModel present/eligible=1 + modelType=100/serviceType=0`后高层completion立即返回`NSError code=-1`；9次成功全部为`modelType=0/serviceType=0`。22次not-ready均为`routeModelPresent=0`，根因是session `nativeAnchor`为weak，Base替换模型后无法再重验；这不是Dock触控失败。
- **103 选择态与重复发布**：用户确认从首页Dock进入A后蓝圈出现，返回首页蓝圈仍不消失。代码只在ChatList出现时清selected，首页/其他Tab没有对账入口。每次成功又先在settled累计/发布，再在`conversation-observed`重复累计/发布；9次成功产生初始1次加18次完整publish，总revision=19，常用活跃度也被翻倍。本轮没有真实ChatList枚举事件，所以列表/离屏selection矩阵未执行，不能外推已通过。
- **104 AwemeCore静态证据**：当前解密AwemeCore高层transfer offset=`0x1F27FBCC`把调用参数x3保存在block offset`0x40`，内部只比较0/1；值0分支明确调用selector `oneToOneChatPeerIDOfSessionID:`，值1走另一conversation路径，其他值直接跳过两条路由。证据文件=`/private/tmp/meiflow-08903-live.5ZsqQ9/awemecore-transfer-abi.txt`，`15084` bytes/246行、SHA-256=`3153e1b8d7999d52f2bba6256a6d2221cedbaa94b1e760b47e2c0a40ad0997f2`。结合设备`modelType0`成功、`modelType100`且TIM conversationType2全失败，闭合TIM `1/2`不能直接传给native utility的根因。
- **104 路由修正**：只接受两组当前版本精确绑定：`modelType0/serviceType0/TIM type1 -> transfer type0`，`modelType100/serviceType0/TIM type2 -> transfer type1`；其他组合在完整commit时fail-closed。session持久保存已逐条验证的eligibility、transfer type和model/service type；weak model仍存活时重新交叉验证，释放后只复用同一代完整commit证据，不强持有161个App模型。高层调用改传0/1，并记录original/transfer/cachedEvidence，不记录身份。
- **104 蓝圈与活跃度**：每次抖音controller出现后在下一主队列周期，从当前foreground normal window的visible controller、visible nav/tab child和可见子树中唯一解析聊天identity；离开聊天到首页/其他Tab/列表得到nil时清selected并只publish一次，歧义时保留原状态。Dock settled成功只在`finishPendingActivation`累计一次；后续conversation observer仅在selected变化时publish。手动列表选择和Dock程序化selection由`douyinDockSelectionInFlight`隔离，避免常用计数翻倍。
- **104 冻结与离线证据**：源码commit=`c57760d`，tag=`meiflow-0.8.8-104-code`。专项门禁、`git diff --check`、完整`./tests/run.sh`、arm64e debug/final构建与六个payload plist lint通过；103全量加载/头像未改，QQ、微信、通知、键盘和小窗生命周期未改。
- **104 final候选身份**：`packages/com.xcode.meiflow_0.8.8-104_iphoneos-arm64e.deb`，构建时间=`2026-08-21 13:46:00 +0800`，`597476` bytes，SHA-256=`1dc9d210b12689af89e0f68f037d0a1d751369ff7ca855bedfb415cb50d9ee1c`。主/Prefs UUID=`E599EF89-2A13-352A-BE01-987EA798EE5D` / `7EFDB1ED-1D7D-381A-AA48-5650741E94B9`；两者均为`arm64e/minos17.1/SDK26.2`。control=`0.8.8-104/iphoneos-arm64e/Installed-Size 2044/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08904-audit.M0yALv`。本轮未上传、未安装、未重载。
- **104 最小真机验收**：冷启首页等待完整161后，分别点击至少一个`modelType0`与多个此前失败的`modelType100`头像，要求preflight显示transfer type0/1且completion nil、settled成功；再等待一条weak model释放后的`cachedEvidenceUsed=1`点击也成功。每次从聊天返回首页要求visible-selection事件`selectedChanged=1/selectedPresent=0`且蓝圈消失；每次成功只允许一条activation settle publish，返回页再一条清圈publish。最后补一次其他Tab、列表和chat→chat，不能再用74次连点代替页面矩阵。
- **104 真机结论**：设备实际运行104时完整库存仍为`reported=166/eligible=161/excluded=5/accepted=161`，16次Dock激活全部`completed`；其中11次高层路由覆盖C2C native type0与group native type1，另5次覆盖列表selection及离屏materialize/offset restore。没有新SpringBoard/QQ/Aweme/WeChat crash、Safe Mode、Jetsam或watchdog。用户确认抖音当前功能满足并明确结束该专项；6条exact-cell-image-unavailable仍是头像资源边界，不再作为当前开发项。
- **105 QQ全局Dock诊断**：现有`QQRecentController + NTMsgList collection selection`继续保持原行为，本包不调用新导航。额外按QQ 9.3.35.609 exact ABI只读验证`QZNTKernelServiceWrapper.currentActiveWrapperSession -> OCIQQNTWrapperSession.getRecentContactService -> OCIKernelRecentContactService.getRecentContactListSync`，对目标只统计稳定identity唯一匹配数；`jumpToSpecifyRecentContact:callback:`与Ver2只校验owner/types/image/offset并固定记录`jumpInvoked=0`。同时记录当前visible controller、聊天navigation、Tab/自定义容器、window/scene、stack/list/chat形状，用于下一包在“切消息Tab复用selection”和“全局service jump”之间做有证据选择。
- **105 微信全局Dock诊断**：`MFWeChatExistingSurfaceConnector`的list/chat快路径完全不改。每次Dock激活前只读取foreground root/visible controller、已枚举聊天navigation、公共`UITabBarController`关系、custom-container可达性、window/scene、modal、list/chat stack；另只读复核当前8.0.75.33的short/six/Open、proxy method signature与full hook准入。禁止本包设置selected tab、pop/push额外页面或绕过existing connector；设备日志必须先证明public tab或custom container的唯一安全路径，下一包才实现全局切换。
- **105 前台未读诊断**：QQ按exact `OCIKernelRecentContactListener`五方法注册observer-only listener，callback不读取实参；事件经180ms合并后只读同步列表，汇总`unreadCnt/unreadChatCnt/unreadFlag` getter-known与positive session数量。抖音复用现有ChatsUpdated legacy/current及didLoadAll事件，读取Base `chatArray`的exact `AWEIMChatModel.unreadCount`并只汇总known/positive数量。两平台均不记录逐会话值、身份或内容，不写App模型/Store，也没有定时轮询。
- **105 后台未读诊断**：SpringBoard `observePublishedBulletin:`对QQ复用现有有界object-graph resolver，对抖音复用threadIdentifier resolver，只输出`uniqueHandle/wouldMarkUnread`；明确`unreadStateWritten=0/systemActionExecuted=0`。这一步用于证明下一包的后台生产者能否直接落到平台隔离opaque handle，不在诊断包提前显示绿圈。
- **105 冻结与离线证据**：源码commit=`b779880a32ea7358aabfed934132b636cc04eb23`，tag=`meiflow-0.8.8-105-code`。新增专项source guard、`git diff --check`、完整`./tests/run.sh`、arm64e debug/final构建及六个payload plist lint通过。105没有修改Transport/Store/UI未读协议、Dock投影策略、QQ/微信现有激活行为、抖音库存/路由/头像、键盘或小窗生命周期。
- **105 final候选身份**：`packages/com.xcode.meiflow_0.8.8-105_iphoneos-arm64e.deb`，构建时间=`2026-08-21 14:46:24 +0800`，`604538` bytes，SHA-256=`90f49dc9b636b74ed5ab95ef6b23adc1cee2be8efa17916b54fb0f9598a24d2c`。主/Prefs UUID=`24C924FE-E300-36CE-9451-4CCCB358BE51` / `441DC28D-7DDF-3E7A-9860-1E9F8585DB00`；两者均为`arm64e/minos17.1/SDK26.2`。control=`0.8.8-105/iphoneos-arm64e/Installed-Size 2076/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08905-audit.UBSmdm`。本轮未上传、未安装、未重载。
- **105 一次性真机矩阵**：QQ先在消息列表等待Dock，再依次到联系人、动态、设置二级页各点同一Dock头像，最后A会话点B；随后在A页及其他Tab各收一条B消息，并在QQ后台收一条B通知。微信依次在聊天列表、通讯录、发现、我、设置二级页点击Dock，最后A会话点B；若页面存在modal/小程序，仅补一次点击且不强退页面。抖音只需在A会话与首页各收一条B消息，再后台收B通知。每步之间停1–2秒；105的验收目标仅是得到`qq-topology/qq-service/qq-listener/foreground-scan/wechat-topology/wechat-contracts/background-bulletin`完整链，不以点击是否成功或是否显示绿圈判定诊断失败。
- **105 安装与证据封存**：用户安装/重载后，设备`dpkg=0.8.8-105`，实际主/Prefs UUID与候选一致，SpringBoard PID=`37749`。完整USB日志=`/private/tmp/meiflow-08905-global-live.3y5iyr/idevicesyslog-full.txt`，`398736177` bytes/`2249601`行、SHA-256=`ec8b5bb0f36475abb2a1deb566fed12ceaeeb45b0e40a5706983578bf5825cb8`。QQ/微信/未读子证据分别为`qq-global-dock-key.txt`、`wechat-global-dock-key.txt`、`platform-unread-key.txt`，SHA-256=`dec9c0b4a614e7b13e321b23723f61eb4cfb0594b08ba8de4e9c11b7dee51fc6` / `605cb50683ec29f99838ba770f40e2739daa3c20f3f9d1a60d8b96adf8e703ff` / `a49ae281efc87ebd0e4bb9fde861758f5dbee758da748acc3a85da0efd3d9429`。目标PID全程稳定，无新crash、Safe Mode、Jetsam或watchdog。
- **105 全局Dock真机结论**：QQ列表与chat→chat成功，联系人/动态/设置三次均not-ready；微信列表与chat→chat成功，通讯录/发现/设置均fail-closed。两平台失败时消息Navigation都仍属于当前公共Tab、root/list stack健康但未被选中且`view.window=nil`，证明当前失败是隐藏surface合同而不是target identity丢失。微信三处均精确得到`publicTabSwitchCandidate=1/existingConnectorAfterSwitch=1`；WAWeb则是App-owned presented modal，单纯切Tab不足。QQ 105的`safeTabSwitchCandidate=0`由错误要求隐藏Navigation预先有window造成，不是不同Scene证据；有效字段为`targetTabPresent=1/targetContained=1/selectedContainsTarget=0`。
- **105 未读真机结论**：QQ exact listener注册成功并产生94次`list-changed-v2`、73次`notification`，但74次`getRecentContactListSync`扫描全部返回nil/0，故正式未读不能用OCI sync list；QQ两次后台bulletin均`uniqueHandle=1/wouldMarkUnread=1`。抖音前台曾完整达到`eligible=161/unreadKnown=161/positive=9`，后续0是exact-object-class过滤了兼容replacement model，正式代码应使用兼容实例+exact getter owner；抖音早期bulletin直接thread getter为nil，后台绿圈需有界object-graph或更晚request/banner materialize事件。
- **原生global transfer静态证据**：从当前设备只读取得微信8.0.75.33主二进制（`528300112` bytes，SHA-256=`a6a7216dc932b1caec76c5348b24147662493793f564468fcef0577858a898cd`）与QQ 9.3.35.609主二进制（`601551104` bytes，SHA-256=`3ad5ca2546412b040101feccd2d23eddd4596c6551145984b4d508290b520f2d`）。微信`CAppViewControllerManager`精确具备singleton、dismiss、moveToTab、newMessage与`jumpToChat:msgToLocate:`（types=`v32@0:8@16@24`、offset=`0x139bc4`），是通用App全局路由强候选；QQ`RemoteNotificationCommonUtil/JumpManager`精确具备`canJump`、C2C、group、temp-group、account-assistant及public-account AIO入口，其中C2C=`v32@0:8@16Q24`、group=`v32@0:8@16Q24`，但属于notification domain。
- **原生global transfer证据边界**：静态selector成立不等于可以生产调用。微信尚缺`jumpToChat`原生调用点的第一/第二实参class、任意Tab/聊天/modal下的settled结果；QQ尚缺UIN/groupCode实参class、`originType`真实值、`beginJumpingToAIOFromPush`是否必需、非push调用行为、特殊session全覆盖及settled结果。完整manifest=`/private/tmp/meiflow-105-global-transfer-analysis.15YHTy/EVIDENCE_MANIFEST.md`，SHA-256=`0379b99357b3bd2f2b0fc1ca6953e04011896fa743210f3b7ebfd52e04f920cb`；exact ABI与反汇编均在同目录，分析未调用任何候选路由。
- **下一准入门**：只允许构建一个version-locked native-transfer observer候选，先观察微信native `jumpToChat/newMessage`与QQ native notification C2C/group route的参数class、originType、前后页面和settled，不记录任何username/UIN/groupCode/body。若两平台目标、调用条件、特殊session覆盖和settled都闭合，再统一为三平台direct-global capability；任一项不闭合即停止该路线，按用户确认的唯一Global Dock Coordinator + 微信/QQ reveal-then-native + 抖音direct-transfer方案实现，不保留双生产路由。
- **106 observer实现**：新增独立`MFNativeGlobalTransferObserver`，由微信exact QuickReply Probe与QQ exact platform adapter内部启动，不扩大`Tweak.xm`进程门。微信只hook当前二进制已锁定的`jumpToChat/newMessage/moveToTab/dismiss/QuickReply show+open`；QQ只hook`RemoteNotificationCommonUtil/JumpManager`的canJump、C2C三种overload、group四种overload与push-begin。所有hook先/后调用原App实现，只记录参数是否存在、参数class、QQ originType/route kind、public visible controller及800ms settled；不记录身份值、UIN/groupCode/body/userInfo/native pointer，不发起Dock或native global route，不写Store/publish/selected/activationCount。
- **106 settled与性能边界**：微信nested newMessage只以exact`CContact`弱引用对比已有full-navigation contact sequence；QQ把App本地route argument归一化后仅在现有session内存中唯一匹配，再以当前AIO controller identity对比，不跨进程输出值。105已完成的QQ高频listener/sync-list诊断由`MFObservedQQUnreadDiagnosticEnabled=NO`关闭，106不再注册167次event来源或执行nil sync-list扫描；抖音不启动本observer。
- **106 冻结与离线证据**：源码commit=`a86f3c74247e5c76bc814fd53b53c2a7aebe4a03`，tag=`meiflow-0.8.8-106-code`。新增专项source guard、`git diff --check`、完整`./tests/run.sh`、arm64e debug/final构建与六个payload plist lint通过。现有微信/QQ Dock路由、抖音、通知、小窗、键盘、Transport/Store协议均未改。
- **106 final候选身份**：`packages/com.xcode.meiflow_0.8.8-106_iphoneos-arm64e.deb`，构建时间=`2026-08-21 15:45:17 +0800`，`610014` bytes，SHA-256=`7e3afe3a84c9d3fa9e2d3ba61f333cf81c5104be6b00624cd2330c644a15acf9`。主/Prefs UUID=`9922D3BA-3620-359F-B5E8-64A924301551` / `EAE89112-7C3A-31EB-9F35-0EC70EAF79FC`；两者均为`arm64e/minos17.1/SDK26.2`。control=`0.8.8-106/iphoneos-arm64e/Installed-Size 2096/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08906-audit.Yhto6K`。本轮未上传、未安装、未重载。
- **106 单次测试矩阵**：安装后先确认两App`hook-install complete=1`。微信依次执行：通讯录联系人详情原生“发消息”进入A、搜索结果原生进入B、停留发现/我时点击A系统通知、可选原生QuickReply转全屏、可选WAWeb内由微信原生入口进入聊天；全程不点Dock。QQ依次执行：联系人/动态态点击普通C2C通知、其他Tab点击群通知、搜索结果原生进入C2C、可选公众号/QQ通知助手/我的电脑原生入口；全程不点Dock。每步停2秒并记录视觉结果。通过门要求route参数class/originType、push-begin关系、目标唯一匹配和settled闭合；未触发的特殊session不得外推为通过。
- **106 真机结论**：设备`dpkg/UUID`与106候选一致，SpringBoard=`37982`、QQ=`38079`、微信最终=`38083`，两App observer均attempt0 complete=1。完整日志=`/private/tmp/meiflow-08906-native-live.1LvhbS/idevicesyslog-full.txt`，`349637530` bytes/`2223840`行、SHA-256=`e51e708ac0eca67e8fd1ebcba961408cdb501491d67abf1f6bdf16f1dc22a468`；manifest=`EVIDENCE_MANIFEST.md`，SHA-256=`8b2dc636bf003ea3e407dcb686f847c6153919af352e1b4b4710bcacfd090164`。无crash/Safe Mode/Jetsam/watchdog。
- **106 路由裁决**：微信只闭合原生QuickReply全屏链：`MessagePageSheetAdapter+CContact → moveTab(0,showMain=1) → open → newMessage-reuse(CContact,nil,showMain=0,animated=0,reuse=0,empty NSMutableDictionary,completion) → moveTab(0,showMain=0) → full-navigation targetObserved=1`，两次成功；普通联系人/搜索未命中`jumpToChat`。QQ虽hook complete=1，但5次普通会话出现期间`canJump/C2C/group/push-begin`全为0，且无系统QQ bulletin证据。故全平台单调用direct-global不准入；继续追QQ Router收益低且会形成多特殊session私有路由，按预定fallback进入107。
- **107 唯一Global Dock Coordinator**：新增`MFGlobalDockActivationCoordinator`，只使用公共UIKit containment/window/scene/tab/presentation。若目标消息Navigation已选中、已挂同一window且无modal则零动作；否则只对当前App主bundle或App内嵌framework所有的presented controller无动画dismiss，再选择包含目标Navigation的唯一Tab child，下一主队列重新验证selected/window/scene。系统/第三方modal、缺少唯一Tab child、跨window/scene或并发prepare全部fail-closed。Coordinator不含微信/QQ/抖音私有selector，不打开会话。
- **107 平台路由收口**：微信surface ready后递归重取当前generation contact/navigation/manager，再只调用已验证`MFWeChatExistingSurfaceConnector`；QQ ready后递归重取`NTMsgList.sessionRawData/sessionIndexMap/collection`，再只调用original collection selection；抖音完全保留104的`AWEIMTransferUtility` direct transfer和列表selection。微信/QQ不调用106候选`jumpToChat/RemoteNotificationJumpManager`，不保留“先global失败再reveal”的双路由。
- **107 平台未读生产**：平台Transport新增authenticated message ID 104，payload仅为非空去重的`opaqueHandle UUID + hasUnread CFBoolean`；SpringBoard完整验证所有handle后最多一次Store batch写和一次snapshot更新，同值返回`no-change/snapshotRepublished=0`。QQ exact listener只作为事件信号，180ms合并后读取权威`NTMsgList.sessionRawData`的`OCRecentContactInfo.unreadCnt`，不再调用OCI sync list且不逐事件打印；抖音事件读取兼容`AWEIMChatModel` replacement实例，但getter owner/types/image/offset仍exact。初次完整库存直接携带native unread；后续只发送changed handles。
- **107 后台与清理合同**：QQ bulletin继续使用有界object-graph唯一matcher；抖音先尝试thread，再使用同一有界object-graph resolver，只有唯一平台handle才写`hasUnread=YES`。App成功settled时本地session立即false并发布；SpringBoard接受positive activation ACK时再次对同一pending handle确定性清零。失败ACK不清绿圈、不改selected、不累计activity；重复未读状态不写盘、不刷新。
- **107 清理与验证**：106 observer实现、Makefile入口和专项测试已删除；105的QQ global service/sync-list/jump诊断源码也已删除。107专项source guard、`git diff --check`、完整`./tests/run.sh`、arm64e debug/final构建与六个payload plist lint通过；微信/QQ existing fast path、抖音161库存/头像/路由、键盘和小窗生命周期未改。源码commit=`1f76b9b9540ddd884cebaa43aeb400fcc5925dbe`，tag=`meiflow-0.8.8-107-code`。
- **107 final候选身份**：`packages/com.xcode.meiflow_0.8.8-107_iphoneos-arm64e.deb`，构建时间=`2026-08-21 16:42:13 +0800`，`609270` bytes，SHA-256=`25b04344be570711f2123de602c9a53fa236d9a5033bfdb948103d32ed477ba2`。主/Prefs UUID=`DC425C15-496D-3175-9144-90D5F4702191` / `6E921D7A-0794-3C80-B961-8BF8E2D03D47`；两者均为`arm64e/minos17.1/SDK26.2`。control=`0.8.8-107/iphoneos-arm64e/Installed-Size 2080/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08907-audit.LAbdlW`。包内存在Coordinator/平台未读合同，不存在106 observer、QQ sync-list或jumpToSpecify字符串。本轮未上传、未安装、未重载。
- **107 最小真机矩阵**：微信/QQ分别在消息列表、聊天A、联系人/发现或动态、设置二级、App-owned网页/modal点击Dock B，要求prepare仅在必要场景出现、surface-settled ready=1且最终target settled；系统授权/支付等非App modal必须负ACK且页面不被dismiss。QQ/抖音分别在前台其他会话、其他Tab和后台收B消息，要求绿圈出现；进入B后绿圈清除且蓝圈/activation只更新一次。最后回归抖音首页/其他Tab direct transfer、三平台通知下滑精确会话及无crash/发热。
- **107 真机阻断与根因**：用户安装/重载后，设备`dpkg/UUID`与107候选一致，SpringBoard PID=`38227`。QQ PID=`38287`已建立67条可发布库存，抖音PID=`38292`完成`reported=167/eligible=162/excluded=5/accepted=162`的完整库存；两端却分别在`16:48:34–45`与`16:49:08`以`client-publish-normalize-rejected reason=boolean`整批fail-closed，SpringBoard快照保持revision 0/items 0，所以两个Dock都不显示。唯一坏值是107完整平台快照新增的`@(session.unreadStateKnown && session.hasUnread)`：C逻辑与表达式结果为`int`，装箱后不是Transport要求的`CFBoolean`。完整USB日志=`/private/tmp/meiflow-08907-global-unread-live.ySWBpa/idevicesyslog-full.txt`，`285434261` bytes/`1672223`行、SHA-256=`58cbbdc55b8461fc9be9fd100f2fb9afd61d76d79305d6e159aaf8e306923d69`；本轮无新crash/Safe Mode。
- **108 最小热修复**：只把上述完整平台快照字段改为显式`condition ? @YES : @NO`，保证QQ/抖音全量publish继续满足现有严格CFBoolean合同；未改库存、原生顺序、头像provider、Coordinator、微信/QQ路由、抖音direct transfer、绿圈delta、键盘或小窗生命周期。专项source guard新增反向门，禁止再次直接装箱该逻辑与表达式。`git diff --check`、专项门禁、完整`./tests/run.sh`、arm64e final构建和六个payload plist lint均通过。源码commit=`5d6a0f51dbca9f119615762d06fb1f7bdb705a64`，tag=`meiflow-0.8.8-108-code`。
- **108 final候选身份**：`packages/com.xcode.meiflow_0.8.8-108_iphoneos-arm64e.deb`，构建时间=`2026-08-21 16:54:09 +0800`，`609190` bytes，SHA-256=`2337cdc96dfc76f40f4e91ca3e50a7f07be702d4dbeb129d92f0b1eb5e615cc5`。主/Prefs UUID=`863E923E-BC51-3693-B9BB-AE2D292D77F6` / `34EBC3BC-C509-3FBF-823A-D376D5B18F8D`；两者均为`arm64e/minos17.1/SDK26.2`。control=`0.8.8-108/iphoneos-arm64e/Installed-Size 2080/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08908-audit.cRibWC`。本轮未上传、未安装、未重载；真机准入只要求QQ/抖音首次完整publish不再出现`reason=boolean`且Dock恢复，随后再继续107原验收矩阵。
- **108 真机结论**：用户已安装、重载并确认107的QQ/抖音空Dock回归消失，两个平台头像Dock恢复；新消息通知以及QQ/微信从其他页面点击Dock进入对应会话均已解决。当前剩余问题是返回语义：微信/QQ从其他Tab页面进入会话后，原生Back只回消息列表；抖音从来源页经Dock进入会话C1、再点C2后形成`C2→C1→来源页`。这不是库存、头像、通知或激活失败，而是107 Coordinator只reveal目标Tab、不保存来源，以及抖音第二次high-level transfer把C1作为新的`fromController`。
- **109 微信/QQ返回来源事务**：唯一`MFGlobalDockActivationCoordinator`现在只在确实切换到消息Tab时，以进程内weak引用保存原selected child、目标child、消息Navigation、window和scene；首个原生激活成功后commit，失败则恢复原Tab并清理。连续Dock会话切换保留最初来源，不把当前会话改成新来源；platform adapter用显式begin/complete括住现有微信root-reset+connector与QQ root-reset+NTMsgList selection，避免中间列表appearance提前恢复。只有同一Tab/Navigation/window/scene且栈精确回到单一root时才无动画恢复来源并消费事务；原本就在消息Tab时不建事务。未新增轮询、私有全局route或跨进程native对象。
- **109 抖音只读返回结构证据**：不改变104已验收的list selection或high-level transfer。只在high-level transfer前、目标settled后及相关controller再次出现时记录source/destination是否属于同一Navigation、栈前后数量、source/previous destination/origin是否仍在栈、是否直接相邻及present关系；固定`returnStructureOnly=1/navigationMutated=0`，不记录会话身份、昵称、内容或native pointer。下一步只有设备证明精确`[来源,C1,C2]`后，才允许在C2成功settled后移除由Dock创建的中间C1；109本身不压栈。
- **109 构建与验证**：`git diff --check`、Global Dock专项门禁、完整`./tests/run.sh`、arm64e debug/final构建及六个payload plist lint通过。微信/QQ既有native connector、抖音路由、头像/顺序、固定/常用、蓝/彩虹/绿圈、通知、键盘和小窗生命周期未改。源码commit=`36c467c12c15b3699f4a2e997cd1176ecc5ec943`，tag=`meiflow-0.8.8-109-code`。
- **109 final候选身份**：`packages/com.xcode.meiflow_0.8.8-109_iphoneos-arm64e.deb`，构建时间=`2026-08-21 17:24:32 +0800`，`613856` bytes，SHA-256=`6f533d7e507b6b845a07c7335ad97c0f83c6b817ab5d784c701607f344ad17f2`。主/Prefs UUID=`71FAE39A-F6A8-343B-BE9F-0616E130B42F` / `D0745A94-5CD5-37C1-AEE1-48B98E638157`；两者均为`arm64e/minos17.1/SDK26.2`。control=`0.8.8-109/iphoneos-arm64e/Installed-Size 2112/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08909-audit.NnhwG5`。本轮未上传、未安装、未重载。
- **109 最小真机矩阵**：微信与QQ分别执行两组：①停留非消息Tab的二级页S，点Dock C1，原生返回一次，应直接回同一个S；②重新从S点C1，在C1点Dock C2，原生返回一次，应直接回S且不出现C1/消息列表。另各补一次原本就在消息列表点C1再返回，必须仍回消息列表，证明same-tab不建事务。抖音只执行首页S→Dock C1→C1内Dock C2→返回一次→再返回一次，每步停1秒；109不要求抖音视觉行为改变，只要求获得`douyin-return-before-transfer/after-settled/return-surface`完整结构链。最后确认三平台Dock仍显示、通知/绿圈不回归及无crash/Safe Mode。
- **109 真机日志身份**：用户安装/重载后，SpringBoard/微信/QQ/抖音PID=`38532/38575/38582/38586`全程稳定。完整USB日志=`/private/tmp/meiflow-08909-return-live.u6Mvqj/idevicesyslog-full.txt`，`280637597` bytes/`1540521`行、SHA-256=`fbcc9c5b9c385cd9de1311ec2b9f09ec10cb3d2aa72fb7c8ea96a919e2f8e6df`；无目标进程crash、Safe Mode、Jetsam或`0x8BADF00D`。
- **109 微信/QQ真机结论与视觉边界**：微信3次、QQ2次跨Tab事务全部依次达到`origin-captured→activation-began→origin-committed→exactRoot=1/restoreAdmitted=1→contract=1/restored=1`，无负ACK或跨window/scene；same-tab微信后续list→chat及chat→chat没有创建return context。返回来源合同成立，但用户确认进入/返回仍会短暂看到消息列表。日志量化：微信消息surface ready后约11ms已push聊天、完整settled约502ms；QQ原生selection后聊天controller约676ms才出现；返回列表root出现到来源恢复分别约90ms/80ms。当前安全路线底层必须让列表surface挂window；用户明确不采用来源截图遮罩。微信/QQ后续只规划真正App-native global Dock：在不选择消息Tab/不呈现列表的情况下由App全局入口直接settle目标，并覆盖普通/特殊会话、任意页面、失败回滚和返回来源；在该ABI/行为未闭合前冻结109 reveal路线，不添加猜测私有调用或双生产路由。
- **109 抖音栈证据**：首页第一次high-level transfer以`AWEFeedRootViewController`为同一Navigation top，栈`1→2`；C1内第二次以`AWEIMMessageBaseViewController`为top，栈`2→3`；第一次Back精确回到栈2的旧`AWEIMMessageBaseViewController`。身份实际落在内嵌`AWEIMMessageListViewController`，109弱锚点未映射外层top，所以`destinationPresent=0`仅说明诊断锚点层级错误，不否定栈证据。由此准入110：settled身份子控制器先绑定其exact外层chat top，再仅对同Navigation精确`[S,C1,C2]`执行成功后的中间Dock会话压平。
- **110 抖音正式压平合同**：`completePendingActivation`现在携带产生matched identity的controller，并要求其navigation top版本锁定为`AWEIMMessageBaseViewController`且包含该身份子树；否则不绑定destination。第二次高层transfer成功settled后，只有`sameNavigation=1`、栈精确增长一层、C2为top、C1同时等于当前source与上一成功Dock destination、C1紧邻C2下方、最初来源S仍在栈中时，才无动画把`[S,C1,C2]`改为`[S,C2]`。修改后再次验证C2仍top、C1已移除、S仍在；失败或异常恢复原栈。第一次Dock、手动会话、list-selection、transfer失败及任何不确定结构均不压平。
- **110 构建与验证**：本包只修改`MFObservedPlatformQuickReplyProbe`的抖音settled绑定/返回栈事务及对应source guard；微信/QQ Coordinator、路由和视觉行为零修改。`git diff --check`、平台/Global Dock专项门禁、完整`./tests/run.sh`、arm64e debug/final构建及六个payload plist lint通过。源码commit=`a9fc3ba762b0e3d2f15cf5e05d9e7c33dd60691a`，tag=`meiflow-0.8.8-110-code`。
- **110 final候选身份**：`packages/com.xcode.meiflow_0.8.8-110_iphoneos-arm64e.deb`，构建时间=`2026-08-21 17:44:32 +0800`，`614920` bytes，SHA-256=`ed8519b6675ed8a02642b769dc4e77c3e95348e1fd8f211f6d871ad30aa6ea11`。主/Prefs UUID=`99E4B07A-EAEA-3431-8734-836129FD92FF` / `D00F62FA-3D17-3747-BF61-616BE97951DF`；两者均为`arm64e/minos17.1/SDK26.2`。control=`0.8.8-110/iphoneos-arm64e/Installed-Size 2128/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08910-audit.k3vvRw`。本轮未上传、未安装、未重载。
- **110 最小真机矩阵**：只测抖音：①首页S→Dock C1→原生Back，应仍回S，首次日志必须`compactionAdmitted=0`；②首页S→Dock C1→C1内Dock C2，C2 settled日志必须`destinationBound=1/sameNavigation=1/stackCountBefore=2/stackCountAfter=3/finalStackCount=2/compactionAdmitted=1/compactionAccepted=1/navigationMutated=1`，随后只返回一次应直接回S，不出现C1；③从私信列表Dock C1→C1内Dock C2，继续使用已验收list root-reset，不得误触高层compaction。最后确认头像Dock、顺序、点击、蓝/绿圈和通知不回归，无crash/Safe Mode。
- **110 真机日志身份**：用户安装/重载后，SpringBoard=`38675`、抖音=`38727`全程稳定。完整USB日志=`/private/tmp/meiflow-08910-douyin-return-live.T0To5d/idevicesyslog-full.txt`，`177528122` bytes/`905393`行、SHA-256=`655b9f51e57f9a4ceef3c4ba8c52831f148c6b1bd6af3a82f3a8d7b490e10735`；无目标crash、Safe Mode、Jetsam或watchdog。
- **110 真机结论**：第一次首页transfer正确`stack 1→2/destinationBound=1/exactGrowth=1/compactionAdmitted=0`。连续transfer两次均完整达到`destinationBound=1/sameNavigation=1/stackBefore N/stackAfter N+1/destination top/C1 direct-below/origin present/compactionAdmitted=1`，证明110准入合同和外层top绑定正确；但两次立即`compactionAttempted=1/compactionAccepted=0/rollbackAttempted=1/finalStackCount`恢复原值，未改变行为。无UIKit异常。对时显示压平发生在`activation-settled=17:48:22.862`，外层C2 `viewDidAppear=17:48:23.106`，早约244ms，仍处原生push transition；故失败根因是执行时机，不是`setViewControllers:`能力或栈证据错误。私信列表仍正常走`root-reset + list-selection`。
- **111 时序修正**：110的完整准入仍在identity settled阶段计算，但不再立即修改栈；只保存weak navigation/origin/C1/C2、expected stack count和sequence的一次性pending compaction，并设置1秒有界超时。只有exact外层C2真正`viewDidAppear`后才注册其transition coordinator completion；transition结束后的下一主队列周期再次验证同一Navigation、原栈数量、C2 top、C1 direct-below和S存在，再执行`[S,C1,C2]→[S,C2]`。不轮询；目标未出现、超时、transition取消、结构变化、异常或后验失败均不改或恢复原栈。
- **111 构建与验证**：本包只修改抖音pending compaction时序和对应source guard；微信/QQ、库存/头像/排序、固定/常用、蓝/绿圈、通知、键盘和小窗零修改。平台/Global Dock专项门禁、`git diff --check`、完整`./tests/run.sh`、arm64e debug/final构建及六个payload plist lint通过。源码commit=`4a085276b508db7367ab1be937924bf914327c08`，tag=`meiflow-0.8.8-111-code`。
- **111 final候选身份**：`packages/com.xcode.meiflow_0.8.8-111_iphoneos-arm64e.deb`，构建时间=`2026-08-21 17:54:12 +0800`，`615838` bytes，SHA-256=`9c9b9d7313d6b1a9f081ac364fba531476a7d659c1bf540b91605fb710fb1cc2`。主/Prefs UUID=`A230F4EC-E41C-36F1-B35C-745E42A95CFA` / `72352F3C-B791-3853-9035-B78F01635CAE`；两者均为`arm64e/minos17.1/SDK26.2`。control=`0.8.8-111/iphoneos-arm64e/Installed-Size 2128/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08911-audit.rwXID1`。本轮未上传、未安装、未重载。
- **111 最小真机矩阵**：只做首页S→Dock C1→C1内Dock C2→C2停留1秒→Back一次。通过门为settled阶段`compactionAdmitted=1/compactionScheduled=1/navigationMutated=0`，随后唯一`douyin-return-compaction`必须`viewDidAppear=1/nextMainTurn=1/exactStack=1/destinationIsTop=1/previousDirectlyBelow=1/originPresent=1/admitted=1/attempted=1/accepted=1/rollbackAttempted=0/exceptionCaught=0/originalStackCount=3/finalStackCount=2/navigationMutated=1`；视觉上一次Back直接到S。再补一次首次C1进入，必须无compaction；不需要重测微信/QQ。
- **111 真机日志身份**：用户安装/重载后，SpringBoard=`38800`、抖音=`38849`全程稳定。完整USB日志=`/private/tmp/meiflow-08911-douyin-return-live.dW5AXY/idevicesyslog-full.txt`，`166822444` bytes/`774213`行、SHA-256=`1daa22e0358c3e910606ba8aeb6e004c3208682d44295c0e6f33478485c7ce95`；无目标crash、Safe Mode、Jetsam或watchdog。
- **111 高层global结论**：三组不同来源页面连续Dock链全部一致：settled先`compactionAdmitted=1/compactionScheduled=1`且不改栈，外层C2 `viewDidAppear`/animated transition completion后的下一主周期均`exactStack/destinationTop/directBelow/origin/admitted/attempted/accepted=1`、`rollback/exception=0`、`originalStack=3/finalStack=2/navigationMutated=1`；随后Back分别出现`AWEFeedRootViewController`或`AWEUserHomeViewControllerV2`的stack 1。无timeout或accepted=0。说明111高层压平不是随机成功，而是3/3通过。
- **111 感知失败的独立根因**：用户先进入过私信列表后，`latestDouyinListController`继续存活但已脱离window；后半段失败样本全部为`list-surface ready=0/detachedReady=1/listWindow=0/tableWindow=0`，旧代码仍把detached table当作`listSelectionReady`并调用原生row selection。隐藏列表自己的Navigation持续`stackAtRoot=1`，看不到前台已有C1，第二次selection又push并产生前台stack 3；这不是111 high-level compaction失败。可见私信列表样本则`ready=1`且chat→chat前`stackAtChat=1/root-reset accepted=1`，原路线健康。
- **112 路由收口**：抖音list-selection现在额外要求ChatList真实`listAttached=1`且table/list共享非nil window/scene；只有用户实际停在私信列表surface才允许row materialize和native selection。保留但脱离window的ChatList固定`detachedSelectionAllowed=0`，不再root-reset或调用隐藏row，直接落入111已3/3通过的high-level transfer及settled后压平。没有新增等待、轮询或第二种fallback；只是删除detached list作为导航入口。
- **112 构建与验证**：本包只修改抖音list route admission和相应生产source guard，111压平、微信/QQ及其他功能零修改。平台/Global Dock专项门禁、`git diff --check`、完整`./tests/run.sh`、arm64e debug/final构建及六个payload plist lint通过。源码commit=`55838f72cfefce01858f91c5e67bfd72b401f265`，tag=`meiflow-0.8.8-112-code`。
- **112 final候选身份**：`packages/com.xcode.meiflow_0.8.8-112_iphoneos-arm64e.deb`，构建时间=`2026-08-21 18:03:59 +0800`，`616040` bytes，SHA-256=`4e13c3ff1d302137665ee68f8fd105ee4e9ae0a057ce39e1d1a931a5ab878912`。主/Prefs UUID=`76E595AC-3197-3B33-AC57-5ABF5DCA4304` / `AC20E3B5-0A11-3912-9A0C-1F911C660DEC`；两者均为`arm64e/minos17.1/SDK26.2`。control=`0.8.8-112/iphoneos-arm64e/Installed-Size 2128/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08912-audit.Ckmpy5`。本轮未上传、未安装、未重载。
- **112 最小真机矩阵**：①冷启首页S→Dock C1→Dock C2→Back，继续要求111 compaction accepted并一次回S；②进入私信列表后返回首页或用户主页，让ChatList脱离window，再执行S→C1→C2→Back，两个激活preflight必须`listContained=1/listAttached=0`且都走`high-level-transfer`，不得出现`detachedList=1/route=list-selection`，第二次仍compaction accepted并一次回S；③停在真实私信列表执行C1→C2，必须`listAttached=1/ready=1`、第二次`stackAtChat=1/root-reset accepted=1/route=list-selection`。无crash/Safe Mode且Dock/头像/顺序/圈不回归。
- **112 真机日志身份**：用户安装/重载后，SpringBoard=`38927`、抖音=`38969`全程稳定。完整USB日志=`/private/tmp/meiflow-08912-douyin-route-live.sLOYag/idevicesyslog-full.txt`，`148245170` bytes/`711042`行、SHA-256=`54e513af5236e76fa462769ad7e66b7b342d7070dd0828bca0e6b83b647ca4a1`；无目标crash、Safe Mode、Jetsam或watchdog。
- **112 detached结论**：两组“先访问私信列表再返回首页/用户主页”均为`listContained=1/listAttached=0/listRouteReady=0`，两次Dock全部high-level；C2压平均`accepted=1/3→2`，Back分别回FeedRoot/UserHome stack 1，证明112 detached禁令正确。真实私信列表第一次C1为`listAttached=1/ready=1/route=list-selection`；进入C1后list自然变成attached=0，C2正确转high-level，但C1由旧list route创建、未登记`lastDockDestination`，故第二次`previousDestinationPresent=0/originIsSource=1/compactionAdmitted=0`并Back回C1。问题是两套Dock route不共享return transaction，不是描述中的列表本身返回异常。
- **113 唯一抖音Global Dock架构**：删除Dock激活中的`douyinResolveCurrentIndexForSession`、row materialize、程序化`MFObservedOriginalDouyinSelect(listController,…)`、root-reset、list offset restore、`route=list-selection`和`douyinDockSelectionInFlight`。所有Dock命令无条件选择版本锁定`AWEIMTransferUtility` high-level route；ChatList selector hook仍只观察用户手动列表点击，继续服务头像/身份/手动常用计数。当前visible controller先规范化为包含它的Navigation top，确保私信列表来源保存栈内`AWEIMMessageTabRootViewController`；首页、用户主页、列表、手动聊天均进入同一origin/lastDestination/settled/compaction合同。
- **113 并发与清理**：新增唯一global route in-flight门；已有pending activation或同步route invocation时第二个Dock命令在调用App前负ACK，不再先push后supersede。手动列表observer在global route期间不累计，避免App内部同步动作双计数。原生Back后观察到origin为top、上一Dock目标已离栈且无pending activation/compaction时，显式清除origin/source/destination事务；下一次Dock从Idle重新捕获来源。high-level失败不回退ChatList，保持唯一生产路由。
- **113 清理与验证**：相对112删除293行、增加68行，净删除225行；微信/QQ、库存、顺序、头像、圈、通知、键盘和小窗零修改。平台/Global Dock专项门禁明确禁止第二条抖音Dock route；`git diff --check`、完整`./tests/run.sh`、arm64e debug/final构建及六个payload plist lint通过。源码commit=`acda57b29f60361b97ba62f54990a97951c03a49`，tag=`meiflow-0.8.8-113-code`。
- **113 final候选身份**：`packages/com.xcode.meiflow_0.8.8-113_iphoneos-arm64e.deb`，构建时间=`2026-08-21 18:21:14 +0800`，`614462` bytes，SHA-256=`8c2ca7dfd9ccfab6ceb8f057da0266264858dd249cfa2961f746702687175bd5`。主/Prefs UUID=`7362BF08-5585-32BC-84BC-B372E10BB33F` / `718FE451-6A7A-3E49-A2E3-0233BACEEB2B`；两者均为`arm64e/minos17.1/SDK26.2`。control=`0.8.8-113/iphoneos-arm64e/Installed-Size 2128/firmware >=17.1.1 && <17.1.2`；只读展开目录=`/private/tmp/meiflow-08913-audit.DXzRix`。本轮未上传、未安装、未重载。
- **113 最小真机矩阵**：从首页、用户主页、真实私信列表各执行S→C1→C2→Back；每次Dock都必须先有`douyin-global-route-selected route=unique-high-level/listNavigationInvoked=0/rowMaterialized=0/rootResetInvoked=0`，不得存在任何`route=list-selection/root-reset/list-route-admission`。第一次保存origin、第二次`previousDestinationIsSource=1/compaction accepted=1/3→2`，Back回各自S并`douyin-return-transaction-cleared`。C2C与Group各覆盖一次；补一次极快双击，最多一条route invoked，另一条必须`request-in-flight/systemActionExecuted=0`。最后回归通知下滑和手动点击私信列表，手动点击仍成功且不会出现Dock route日志。
- **113 最终真机验收**：用户已自行安装、重载并在真机完成测试，最终明确反馈“ok，已经测试验收，结束”，抖音唯一high-level global Dock专项据此结案并冻结113源码/包。该结论是用户视觉与功能验收；本次113验收没有另开USB日志、没有重新读取设备端dpkg/UUID，因此不扩写为新的日志级ABI证据。后续若继续微信/QQ global route，113只作为已验收的产品语义参考，不复制抖音私有selector或类型映射。

### D0.O `0.8.8-115` 横屏 Scene / Panda 物理边方向修复候选

- **代码根因与边界**：旧 Scene inputs 无条件把 `UIScreen.mainScreen.bounds` 写入目标 frame，Presenter 又从当时 host bounds 建卡片，所以桌面为竖屏时横屏限定 App 可形成竖壳；旧 Panda 只保留 `landscape` 布尔并以 SpringBoard overlay 本地 X 轴吸附左右，丢失 `landscapeLeft/right` 与物理屏坐标空间关系。该结论来自当前 executable dataflow，不把截图外观单独当底层 ABI 证明。
- **Scene 修复**：SpringBoard 只读 exact `SBApplication.path` 对应 bundle 的 `UISupportedInterfaceOrientations~iphone`/基础声明；仅单一横/竖方向族用 `UIScreen.fixedCoordinateSpace` 归一 Scene frame。App 进程仅在 UIKit 自己返回的支持 mask 同样受限且 Scene/window 不一致时，调用公开 `UIWindowSceneGeometryPreferencesIOS` 与 `requestGeometryUpdateWithPreferences:errorHandler:`。混合/缺失声明不猜；无私有 orientation setter，不旋转 client pixels。
- **揭示门与重排**：Presenter 仅在 host 未 reveal、非 Mini/Edge/Frozen 时从 system presenter 当前 host bounds 重算 content/shell/scale；Service 对受限方向要求 `hostAspectMatches` 后才允许首层 reveal，变化后同步重排 startup representation，8 秒仍不匹配则 `client-host-orientation-timeout` fail-closed。既有 owner、Registry、SurfaceLease、handoff、close 与输入业务合同不变。
- **Panda 修复**：主显示三个已校验只读方向 getter 在方向族一致的基础上还必须 exact left/right 一致；物理左右边通过 `UIScreen.coordinateSpace` 与 overlay `UIView` 的双向坐标转换确定，并要求中心点回环误差不超过 1pt。exact 方向或坐标合同不成立时隐藏 Panda；拖动、贴边与持久化都在 display space 计算。
- **离线证据**：新增纯 C orientation geometry 用例和 source guard；完整 `./tests/run.sh`、`git diff --check`、RootHide arm64e `FINALPACKAGE=1` 编译与六个 payload plist lint 通过。最终包中存在公开 request selector，且不存在易与私有 Scene setter 混淆的 `setInterfaceOrientation:` selector 字符串。
- **115 final 候选身份**：`packages/com.xcode.meiflow_0.8.8-115_iphoneos-arm64e.deb`，`621392` bytes，SHA-256=`c43d95341d586ea15551bd969d43aa21a53331f8146a234d4d04b4c971b554d2`；主/Prefs UUID=`463EE6C0-CC0A-308A-8C28-849A984EA80F` / `CE87CF58-5089-3E39-8ECE-873620A17E3F`，均为 arm64e；control=`0.8.8-115/iphoneos-arm64e/Installed-Size 2144/firmware >=17.1.1 && <17.1.2`。只读展开目录=`/private/tmp/meiflow-088115-selector-audit.RRPN9n`。本轮未上传、未安装、未重载。
- **最小真机矩阵**：①竖屏 Home 直接打开王者荣耀 Lightweight，首个可见卡片必须 width>height，内容方向正确且不存在先闪竖壳；②王者全屏横屏时 Panda 半隐藏必须贴物理左/右，拖动换边后仍贴左右而非上下；③分别从 landscapeLeft/landscapeRight 进入并旋转一次，检查 exact orientation conflict 时入口 fail-closed、稳定后恢复；④回归一个竖屏限定 App 和一个混合方向 App，验证未被强制横屏；⑤无 Safe Mode、SpringBoard/目标 App crash。设备通过前不得把115写成真机完成。

### D0.P `0.8.8-116` 通用 Landscape Workspace

- **115 真机否定证据**：王者安装包 `11.4.10103` 明确只含 LandscapeRight/Left，微信 `8.0.75` 明确只含 Portrait；但王者 server settings 保持 portrait、client 为 landscapeRight，导致竖壳侧转内容和 suspend snapshot orientation mismatch；微信在王者横屏下反向得到 landscape Scene，公开 portrait request 延迟发出并被 `BSActionErrorDomain/1` 拒绝。说明 `SBApplication.path` 预解析和 frame-only 事务不足，不能继续靠 App-side request 重试。
- **安装方向与 Scene 合同**：新增 `MFSmallWindowInstalledOrientationPolicy`，通过 runtime-checked `LSApplicationProxy.applicationProxyForIdentifier:/bundleURL`，并以 `LSApplicationWorkspace.allApplications` 作同身份只读回退；bundle ID、`.app` URL、NSBundle ID 和全部 orientation 字符串必须闭合。受限方向取当前受支持 exact orientation，否则取安装声明首项；Provider 在同一 `updateSettingsWithBlock:` 内对 `interfaceOrientation` integer getter/setter 和 frame 执行单次写入与精确 readback，任一 ABI/值不成立即拒绝创建错误 Scene。
- **物理横屏工作区**：新增纯 C `MFSmallWindowLandscapeWorkspaceGeometry`。852×393 基准为 App/头像 rail=`(36,5,40,383)`、shell slot=`(79,5,191,383)`；内容保持 native aspect，indicator chrome 计入 slot。Panda 固定物理左侧半隐藏，image/title 按 exact landscapeLeft/right 旋转；单击直接切换竖向 rail，最多五个已添加 App，省略号固定最后一项并打开原 More。
- **头像 Dock 原位替换**：`MFQuickSessionDockView` 增加 horizontal/vertical 双轴，仍为 5 个可见 slot、连续一格吸附和原 handle-only 交互。Presenter 只有在 host revealed、authoritative snapshot 有 renderable items 且稳定时才把竖向 Dock放入 rail；visibility block 只控制 Launcher rail 隐藏/恢复，不进入 QuickReply activation。按用户要求，本轮不修 `HBWechatHelper` 导致的微信 fullHookAdmission=0。
- **验证与候选身份**：完整 `./tests/run.sh`、新增 Landscape geometry/source guards、`git diff --check`、RootHide arm64e debug/final 编译和六个 payload plist lint 通过。候选包=`packages/com.xcode.meiflow_0.8.8-116_iphoneos-arm64e.deb`，`628878` bytes，SHA-256=`dfdb99371c0afcbb7f5c4dd43343efbd718998165ae18fb9c9c635ad7e3c9f7c`；主/Prefs UUID=`3D2BBE64-91AA-3438-AFE6-8237AB5D8A19` / `958D0CCB-E107-3723-A01A-43A3563E91E4`，control=`0.8.8-116/iphoneos-arm64e/Installed-Size 2176/firmware >=17.1.1 && <17.1.2`，只读展开目录=`/private/tmp/meiflow-088116-audit.M55DtF`。本轮未上传、未安装、未重载。
- **116 最小真机**：①竖屏 Home 开王者，要求 policy=`landscape/mask24`、orientation setter/readback 成立、首帧横卡且关闭不再出现 server portrait/client landscape mismatch；②王者全屏中 Panda 必须物理左侧半隐藏且脸转正；③单击一次出现 5 App+省略号竖栏，纵向滚动和省略号 More 均可用；④打开普通无 Dock App，rail 保留，大窗位于固定 slot；⑤打开微信/QQ/抖音，Dock authoritative 后 App rail 原位替换成竖向头像 Dock，大窗不移动；不要求微信头像跳转成功；⑥ landscapeLeft/right 各一次，无 Safe Mode/crash/watchdog。

### D0.Q `0.8.8-117` Target Content / Hosted Surface Adapter

- **116 真机否定证据**：`/private/tmp/meiflow-088116-landscape-live.VQPhl6/idevicesyslog-full.txt` 与同步录屏证明，王者 policy 已精确解析为 landscape、mask 24、preferred 3，server orientation setter/readback 也报告成功，但真实 Scene/window/system host 始终是 `393×852`；App 侧公开 request 虽进入 allowed 分支，仍没有改变该 host，隐藏 shell 因 `hostAspectMatches=0` 从未 reveal，约 8 秒后中止，后续还观测到 server=3/client=1 分裂。由此否定“预打开写 Scene orientation/frame + App 侧请求后等待原生横向 host”的 116 架构；116 不是功能完成版。
- **117 新边界**：安装声明只作为只读 target content policy。Provider 恢复 current main-screen bounds，不写 `setInterfaceOrientation:`，也不按目标比例改 Scene frame；`Tweak.xm` 与 Makefile 删除 App 侧 `MFSmallWindowSceneOrientationClient`。新增纯 C `MFSmallWindowHostedSurfaceGeometry`：原生 host 比例匹配时不旋转；只有交换宽高能精确满足目标方向时，选择顺/逆时针 90 度和 transformed host size。方形或不可解析 host 不伪造成功。
- **启动、呈现与揭示同一合同**：启动 representation 和 Presenter content/card 都用 target content size，后续 reconcile 只记录 observed native host，不再用它覆盖卡片方向。Presenter 对 system presentation view 应用 rotation + aspect-fit，并在每次 hidden reconcile 刷新变换；诊断公开 target/native/transformed size、quarter turn、transform 和 adapter applied。Service 以 `hostPresentationReady = native aspect match || orientation adapter resolved` 取代旧单一 `hostAspectMatches` 门，adapter 无法解析时仍以 `client-hosted-surface-adapter-timeout` fail-closed；owner、Registry、SurfaceLease、handoff、close 和 QuickReply activation 合同未改。
- **范围**：保留 116 的物理左侧 Panda、5 App + 省略号竖栏、固定 shell slot 和竖向头像 Dock 原位替换，适用于所有具有严格单一方向族声明的 App，不含王者特判。混合方向/缺失声明沿用 system host。微信头像 activation 按用户要求仍不修，117 没有修改其 Adapter/Connector。
- **离线与包证据**：`./tests/run.sh` 全量通过；新增 hosted-surface 纯 C 用例和 source guard；`git diff --check`、RootHide arm64e debug/final 构建通过。final 包=`packages/com.xcode.meiflow_0.8.8-117_iphoneos-arm64e.deb`，构建时间=`2026-08-24 11:37:28 +0800`，`628294` bytes，SHA-256=`8b9fb991b6f48ba511a7e2aeb750a3e4338c265644a3333977707027f9a8f2b2`；主/Prefs UUID=`A98ADD7C-6570-34DF-B245-6A591D9A1076` / `01F28B89-E6A1-3607-9C88-1836C889B3B5`，均为 arm64e/minOS 17.1/SDK 26.2；control=`0.8.8-117/iphoneos-arm64e/Installed-Size 2176/firmware >=17.1.1 && <17.1.2`。六个 payload plist 通过，包内不存在 dSYM/debug/map，也不存在三条已撤销 orientation 字符串；只读展开目录=`/private/tmp/meiflow-088117-audit.Frm3Di`。本轮未上传、未安装、未重载。
- **117 最小真机**：①竖屏 Home 开王者，要求日志同时出现 target `852×393`、native host `393×852`、adapter applied、非零 quarter turn、`hostPresentationReady=1` 和 first-layer reveal，首个可见卡片横向且内容/触摸同向；②关闭后不得出现 server/client orientation 分裂或 snapshot mismatch；③物理横屏中王者回归 Panda、5+省略号 rail 和固定 slot；④在物理横屏打开一个竖屏限定 App，要求 portrait target 经反向 adapter 进入 slot；⑤回归混合方向 App，确认没有被强制旋转；⑥微信/QQ/抖音只验证竖向 Dock 原位替换，不把微信头像跳转列入本轮验收；⑦ landscapeLeft/right 各一次，无 Safe Mode/crash/watchdog。

### D0.R `0.8.8-118` Native Landscape Surface Generation

- **117 真机否定证据**：`/private/tmp/meiflow-088117-landscape-live.hWT4lB/idevicesyslog-full.txt` 与 `48c25984092e81c0c7a12cf4e34cc092.mp4` 对时：11:46:22.295 target=`852×393`、host=`393×852`、adapter clockwise，11:46:22.512 即 reveal，11:46:22.543 App 内桥才报告 `852×393`。可见 shell 仅 `235×130pt`，内容大面积黑块、局部裁剪且方向反；物理横屏后 Panda、App/More 内容也反。由此否定“旋转 stale system presentation view”的 117 路线；117 不是功能完成版。
- **TrollOpen 对照裁决**：对照目录 `/private/tmp/trollopen-137-landscape-live.69XBgq`。注销前 floating 仅持续约 1.17 秒，UIKit 的 `landscapeRight(3)` 在 floating 结束后才到，故用户先看到相同错误；注销后同一 Scene/进程在 11:56:13.344 删除旧 layer context `0x6639CD79`，11:56:15.185 提交新 context `0x67D875A4`，11:56:16.202 原生进入 `landscapeRight(3)`。成功差异是 native layer/presenter generation，不是旋转旧 pixels。TrollOpen 只作为日志/静态对照，生产不加载、不调用、不复制其全局 hook。
- **共享 client geometry witness**：弹幕 `MFForegroundBarrageClient` 保留在 App 原生 key window 上的绘制合同，并将同一只读 sampler 扩展为 exact `_scene.identifier`、公开 `UIWindowScene.interfaceOrientation`、window bounds 与递增 geometry generation。Bridge trust boundary继续限制 bundle/Scene 长度、布尔/尺寸/整数值、新鲜度和字段白名单；允许真实存在的“window 已横屏但 interface orientation 暂仍 portrait”竞态进入诊断/重绑前门，但 reveal 必须等待二者最终一致。
- **原生 surface 事务**：受限方向、App window 已为目标比例而初始 host 相反时，Service 最多一次调用既有 `rebindActiveSurfaceWithCompletion:`。Coordinator 原合同验证同一 Scene/handle/application/client process；replacement 后还要求 layer context signature 已变化、App exact interfaceOrientation 匹配、host 原生 aspect 匹配、live binding/staged geometry/SurfaceLease 前门成立。Presenter 只做 aspect-fit scale，源码不再存在 hosted-surface adapter 或 client `CGAffineTransformMakeRotation`；12 秒失败为 `client-native-orientation-surface-timeout`。
- **用户红框几何**：原图 `1179×2556@3x` 红框测得 x=`24…1162px`、y=`817…1460px`，对应约 `380×215pt@393×852`、中心 y≈380pt。新增纯 C `MFSmallWindowNativeLandscapeGeometry` 只用于 portrait display + landscape-only target；content=`380×191pt`、indicator chrome=`24pt`，不读写普通 Lightweight 的全局 center/scale。startup representation 和真实 shell 同一 frame，旧错误 host 全程隐藏。
- **统一物理坐标基**：新增纯 C basis validator 与 UIKit mapper，把 display 原点、物理 X/Y 轴点转换到 overlay 后归一/验证正交与 determinant。Panda、rail、More、竖向头像 Dock、landscape shell 全部使用该结果；删除 enum→±90° 的手工映射。Mapper 不成立时 Launcher 隐藏、shell 不 reveal。
- **离线与包证据**：新增 native-card、display-basis、native-surface-readiness 单测与 source guard；`git diff --check`、完整 `./tests/run.sh`、RootHide arm64e debug/final 构建通过。final 包=`packages/com.xcode.meiflow_0.8.8-118_iphoneos-arm64e.deb`，构建时间=`2026-08-24 12:47:43 +0800`，`633042` bytes，SHA-256=`0f3c9de54cdd417e95a294f345cf34d22b617d5f919b92e0a1632a6a70b9262d`；主/Prefs UUID=`F5E71C3B-EA56-389A-96F4-583EE6AD35A8` / `9DECC620-3C27-3F33-AF2F-D80E2D4D23B2`，均为 arm64e/minOS 17.1/SDK 26.2；control=`0.8.8-118/iphoneos-arm64e/Installed-Size 2192/firmware >=17.1.1 && <17.1.2`。六个 payload plist 通过，包内无 dSYM/debug/map；存在 native rebind/timeout/display-basis/geometry-generation 字符串，不存在私有 orientation setter、public geometry request、旧 App orientation client、117 adapter timeout 或 hosted transform。只读展开目录=`/private/tmp/meiflow-088118-audit.xmzzta`。本轮未上传、未安装、未重载。
- **118 最小真机**：①竖屏 Home 开王者，startup/shell 首帧约 `380×215pt`；若初始 host=`393×852`，要求 windowGeometryReady 后只出现一次 `native-orientation-rebind-started`，随后 replacement contextID、interfaceOrientation=3/4、host=`852×393`、nativeSurfaceReady=1 再 reveal；不得出现 client surface rotation。②内容完整、方向正确、黑边只允许 aspect-fit letterbox、触摸同向；关闭同 Scene/任务卡保持。③ landscapeRight/Left 各一次，Panda脸、5+省略号 rail、More、头像 Dock和shell全部同向。④横屏打开竖屏限定 App走对称 native rebind；混合方向 App不强制。⑤发一条弹幕回归，App 原生横屏 overlay 继续正确且 foreground witness不重复唤醒稳定心跳。⑥微信头像 activation 不在本轮验收；无 Safe Mode/crash/watchdog。

### D0.R2 `0.8.8-119` Opening Native Presenter Refresh

- **118 真机失败裁决**：`/private/tmp/meiflow-088118-native-landscape-live.T3QkLJ/idevicesyslog-full.txt` 与 `acd54427608c06c151a40d5901355683.mp4` 对时：12:54:29.664 shell=`380×215pt`、host=`393×852`、rotation=0；12:54:30.175 App witness=`852×393/interfaceOrientation1`。118 立即调用 stable `rebindActiveSurfaceWithCompletion:`，12:54:30.193 旧 presenter消失，12:54:30.203 system-background严格事务 rejected，12:54:30.208 shell detach，12:54:30.212 `floating-open-aborted`。SpringBoard PID6330与王者PID6362未退出，且无Crash/0x8BADF00D/Jetsam/SafeMode；这是 fail-closed UI闪退，不是进程崩溃。118 不得继续测试或作为候选。
- **根因**：stable rebind 为已提交小窗/锁屏恢复设计，先 `preserveApplicationTask` 并要求 exact Scene `foreground=NO/backgrounded=YES` 事务闭合；opening 时 Unity/window/Scene方向仍变化，该前提不成立。日志显示 after 已为 backgrounded1/foreground0/contentState0，但更严格的route/display configuration/identity/readback未全闭合；旧 presenter已失效，只能中止。不能放宽 stable background合同。
- **119 窄修复**：`MFHostedSceneSession` 新增可选 `refreshOpeningPresentationWithCompletion:`；只允许 phase Ready、同 Scene/handle/process。旧 presenter deactivate/invalidate 后等待下一主队列周期，回读同 Scene、handle、application、client process，再调用已有 verified `MFSceneSessionCreatePresenterHostView` 从同一 `uiPresentationManager` 建 replacement。全路径不调用 `MFSceneSessionCommitSystemBackground`，不写 `setForeground:/setBackgrounded:`，不创建第二 Scene。Coordinator 新增 `refreshOpeningNativeOrientationSurfaceWithCompletion:` 双重核对身份并原位 `replaceHostView`；Service opening前门只调用该方法，stable rebind/锁屏合同零修改。
- **诊断**：Provider 为 deactivate/invalidate/identity/create/completed 各输出单行 bounded 日志；成功行含 `sameScene/sameHandle/sameApplication/sameClientProcess=1`、old/replacement host bounds、`systemBackgroundMutation=0`。Service事件改为 `native-orientation-presenter-refresh-started/completed/failed`，118 的 `native-orientation-rebind-started` 与 opening stable-rebind failure字符串从最终包删除。replacement contextID、interfaceOrientation、host aspect 与 live binding门保持118合同。
- **离线与包证据**：`git diff --check`、完整 `./tests/run.sh`、orientation/landscape/source guards、RootHide arm64e debug/final 构建通过。final 包=`packages/com.xcode.meiflow_0.8.8-119_iphoneos-arm64e.deb`，构建时间=`2026-08-24 13:09:05 +0800`，`635286` bytes，SHA-256=`bc1c7bca5c5bb32a64840b42c5fba9e1aa9af9a16c810b50e7e734e98617befa`；主/Prefs UUID=`DDF24E93-97FA-359F-AF5E-2AB4C5DC562D` / `0AC1EE82-86AE-353D-86CA-087A50F02F26`，均为 arm64e/minOS17.1/SDK26.2；control=`0.8.8-119/iphoneos-arm64e/Installed-Size2192/firmware >=17.1.1 && <17.1.2`。六个payload plist通过，包内无dSYM/debug/map；存在 opening refresh/systemBackgroundMutation=0/119事件字符串，不存在118 opening rebind或117 hosted adapter字符串；只读展开目录=`/private/tmp/meiflow-088119-audit.uv6FOr`。本轮未上传、未安装、未重载。
- **119 最小真机**：竖屏 Home 开王者，要求 `380×215pt/rotation0` 后一次 `native-orientation-presenter-refresh-started`；Provider 必须出现 `opening-presenter-refresh stage=completed ... same*=1 ... systemBackgroundMutation=0`，不得出现紧随其后的 `scene-background stage=rejected`。随后要求 contextID变化、interfaceOrientation3/4、replacement host=`852×393`、nativeSurfaceReady1再 reveal；内容/触摸、LandscapeLeft/Right物理Workspace、弹幕按118矩阵继续。若 replacement create失败应保留启动遮罩直至安全中止，不得黑卡闪现。

### D0.S `0.8.8-59` 架构收敛与同包回归

- **状态**：设备已安装并重载 59；`dpkg=0.8.8-59`，设备实际 dylib UUID=`DE5936B1-15F3-3531-A1BA-86EB32D717B0` 与 payload 一致，SpringBoard PID 17842 正常且近 20 分钟无 crash 报告。用户确认微信当前无问题并要求停止继续测试微信；该反馈不扩写为原十项矩阵全部通过。随后关闭小窗立即使用底角手势时暴露全局 Launcher admission 延迟，进入 60。
- **冻结基线**：用户原 68 个工作树改动已在 `codex/meiflow-stabilization-08859` 分支提交为 `b669c85e5808e9dddf6105cf66b3fc763253f3d4`；后续 59 代码与文档不再依赖未提交的隐含状态。
- **正式兼容范围**：产品选择 iOS 17.1.1 精确基线，不临时实现无设备 ABI 证据的 iOS 14–16 Provider。主/prefs deployment target 改为 17.1，control 使用 `firmware >=17.1.1 && <<17.1.2`，`MFRuntimeSupport` 在 `%ctor` 最前拒绝其他系统版本。该门的离线单测覆盖 17.1.0、17.1.2、16.x、18.x 负例。
- **通知锁屏边界**：`MFNotificationSmallWindowController` 将锁屏解析改为 `unresolved/unlocked/locked` 三态；只有明确 unlocked 才允许同步 admission。selector/签名缺失或异常均不消费系统 transition，并记录不含通知内容的 `lock-state-unresolved/failClosed=1`。
- **Dock 唯一策略**：生产 `MFQuickSessionDockCoordinator` 删除自身 comparator/排序循环，直接调用已加入单元测试的 `MFQuickReplyProjectTransportDockItems`；合同保持黑名单 → 固定 → 可选两个常用 → 原生顺序尾部 → 全局去重，selected/unread 不参与排序。
- **Service 第一阶段拆分**：新增 `MFSmallWindowServiceSupport`，迁移 17 个无实例状态的名称映射、锁屏恢复 readiness、object/process token、owner/underlay/SurfaceLease 快照和诊断压缩；Service 从 8712 行降至 8315 行。Support 不持有 Router/Worker/Scene/Presenter/Transaction 状态，本轮不改变 owner、路由或 UI commit 顺序。
- **离线证据**：`./tests/run.sh` 全部通过；新增 `MFRuntimeSupportTests` 和生产 transport Dock projection 用例；SmallWindow、QuickReply、通知/键盘源码守卫均通过；`git diff --check` 通过。将 deployment target 提升到 17.1 后，Launcher 三个旧 inset API 触发 deprecation-as-error；为保持现有视觉语义，只在三个已知调用的最窄方法区间抑制该诊断，没有切换 `UIButtonConfiguration`。
- **冻结代码提交**：`1e0b6e0199ed9c76ba155f708e7f15d43851ed5b`。候选包从该干净提交以 `FINALPACKAGE=1 PACKAGE_VERSION=0.8.8-59` 构建；后续仅追加候选 metadata 文档，不改变 payload 源码。
- **`0.8.8-59` 候选身份**：`packages/com.xcode.meiflow_0.8.8-59_iphoneos-arm64e.deb`，`582612` bytes，SHA-256=`dae771330e8ed90fd320422f8788d3118e3e8e1edf515b3960dae5bd3dc7a826`，payload UUID=`DE5936B1-15F3-3531-A1BA-86EB32D717B0`，Mach-O=`arm64e / minos 17.1 / SDK 26.2`；control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-59`、Architecture=`iphoneos-arm64e`，固件依赖 `>=17.1.1 && <17.1.2`。包内确认 runtime-support、lock-state-unresolved、17.1.1 和 SurfaceLease 合同字符串存在，全部实际 plist lint 通过。
- **上传/安装核对**：Mac 已通过现有 USB `iproxy 2222:22` 上传为 `/var/mobile/meiflow-0.8.8-59.deb`；设备端大小、SHA-256、Package/Version/Architecture/Depends 与 Mac 完全一致。用户安装/重载后，Mac 复核 `dpkg=0.8.8-59`、设备实际 dylib 为 `arm64e/minos 17.1` 且 UUID 与 payload 一致。
- **同包真机矩阵**：所有项目必须使用最终唯一 `0.8.8-59`，每项记录动作时间和结果，不允许混用历史包：

  | 序号 | 验收项 | 最小成功证据 |
  | --- | --- | --- |
  | 1 | SpringBoard 启动与运行门 | dpkg 版本、包内/设备 dylib UUID 一致；17.1.1 未出现 `process-skipped`；SpringBoard 无 watchdog/Safe Mode |
  | 2 | 双小窗与角色交换 | A Interactive + B Mounted；A/B 交换后 Coordinator/Presenter/Registry/SurfaceLease 同 generation 稳定 |
  | 3 | 全屏 handoff | floating → WorkspaceFull → exact-existing floating；同 Scene/handle/process，无第二 Scene |
  | 4 | AppSwitcher | semantic active + exact application-key 时 shell/Launcher/键盘隐藏，退出后恢复；普通 App transition 不误隐藏 |
  | 5 | 锁屏 | 锁定时通知下拉不被 MeiFlow 消费；解锁后 existing-Scene owner resume 成功，已知约 200ms 过渡不扩大 |
  | 6 | 键盘 | 正式 frame 准入/rebase、收起恢复、截屏收回后有界重获取，无透明键盘、输入阻断或 watchdog |
  | 7 | 微信重启/rebind | 杀微信后完整 inventory mapping/rebound，Dock 只在 current generation 完整后出现并可点 |
  | 8 | Dock 排序/切换 | 黑名单、固定、两个常用、原生尾部和去重保持；点击成功 ACK 后才更新 selected |
  | 9 | 通知精确会话 | unlocked 时唯一身份通知进入对应微信 Lightweight/聊天；`systemActionExecuted=0`；负路径保持普通系统/普通小窗行为 |
  | 10 | Barrage | 前台横屏目标 App 正常显示；前台切换/失活不复活旧事件 |

- **59 新证据**：`16:14:42.700` 请求 keepalive close，`.731` shell 已 detach；`16:14:43.615`、`44.526`、`45.237` 三次底角触摸均到达全局 recognizer，却明确以 `rejectGate=input-suppressed` 拒绝；`16:14:45.414` closed-keepalive 后才解除 Router transition，`16:14:46.144` 下一次触摸立即 latched。聚焦证据 `/private/tmp/meiflow-evidence-08859-20260817.9BrOO0/focused/close-launcher-input-suppression.txt` 为 `7255` bytes、SHA-256=`a5e8cb3e79d64b2c455b9b258895bd7ef4f3faefffd3e01de6fdf0110b419f6f`。这排除手势未注册和 2 秒 registration retry，根因是 backend owner transaction 被错误复用成全局 input-capture gate。

### D0.L `0.8.8-60` Launcher 意图即时捕获 / 业务安全排队

- **状态**：方案 B 已由用户确认并完成源码实现；代码已冻结，42 个离线阶段、`git diff --check`、全部实际 plist lint、RootHide arm64e final 构建、最终 `.deb` 独立验包和 USB 上传复核均通过。用户已安装并重载，Mac 只读复核 `dpkg=0.8.8-60`、设备实际 dylib UUID 与 payload 一致、新 SpringBoard 正常运行且无本次即时 crash 文件。真机证明 transition 期间的底角捕获已变快，但 close→reopen 和 unlock 仍被瞬态 CoverSheet/Switcher 门阻断，因此 **60 未通过最终体验验收，下一版须先重新定义可逆 manual close 与瞬态 defer 合同**。
- **产品合同**：设备明确 unlocked、没有 CoverSheet/Control Center/AppSwitcher 系统遮挡、方向和设置允许时，底角、Panda、More 和 App 选择必须立即响应；任何 MeiFlow Router/open/close/owner/recovery 事务不得丢弃 App 意图。真实 locked、system overlay、方向 unresolved 和功能关闭仍 fail-closed。
- **两层状态**：`inputSuppressedForTransition` 继续表示 backend owner transaction，并保留在固定 Fullscreen→Mini 与直接 URL Function 等不可延迟路径；它不再参与普通 Launcher App-intent 的 recognizer eligibility、window level、fan/More/Panda 可见性或 App commit。
- **latest-wins 意图**：Root Router 新增一个 `pendingLauncherIntent`，保存 bundle/source/anchorSide/capturedAt/generation；Router transition、lock recovery witness 或 lock recovery in-flight 时，新选择覆盖旧选择且只记录 `sceneMutation=0`。标准 pending close/open 队列优先，全部完成后才 drain 最新用户意图。
- **执行前重验**：drain 必须重新检查字典 shape、SmallWindow/Edge/Panda 开关、共享三态锁屏、AppSwitcher、系统 overlay 和主屏方向；安全状态变化时取消旧意图，不并行创建 Scene，不绕过 Registry/SurfaceLease。Edge 意图若方向不再是已证明 portrait，则清除 stale mini anchor，仅按普通 App open 处理。
- **锁屏统一**：新增 `MFSystemLockState`，通知入口、Launcher 和底角 recognizer 共用 `unresolved/unlocked/locked`；selector/签名缺失和异常统一为 unresolved/reject。实际锁屏/系统 overlay 仍不显示 Launcher；解锁后若旧小窗 surface recovery 尚未完成，手势立即响应，业务选择等待 recovery completion/not-needed 后 drain。
- **冻结代码提交**：`1ed4d99f36d7d069a1e23469cc3be75906da5dbe`。最终候选从该干净提交以 `FINALPACKAGE=1 PACKAGE_VERSION=0.8.8-60` 构建；构建后工作树保持干净，后续只追加候选 metadata 文档，不改变 payload 源码。
- **`0.8.8-60` 候选身份**：`packages/com.xcode.meiflow_0.8.8-60_iphoneos-arm64e.deb`，`584208` bytes，构建时间 `2026-08-17 16:45:59 +0800`，SHA-256=`baa5f692483b1e1b1ced4e6d7a4e149369d29d371397c39a656ef169ad7a0af1`。主 payload UUID=`37050951-7545-3C21-8104-93D72ACB8639`，Prefs UUID=`F8E1CCE3-A973-3650-8AFF-DB10F43F5BB8`；两者均为 `arm64e / minos 17.1 / SDK 26.2`。control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-60`、Architecture=`iphoneos-arm64e`、Installed-Size=`1864`，固件依赖 `>=17.1.1 && <17.1.2`。包内确认 `launcher-intent captured/drained`、`latestWins=1 sceneMutation=0`、`contract-unavailable-reject`、`lock-recovery-witness-replaced` 与 runtime gate 合同字符串存在；六个 payload plist 全部 lint 通过。
- **上传核对**：Mac 已通过既有 `iproxy 2222:22` 上传为 `/var/mobile/meiflow-0.8.8-60.deb`。设备端重新读取为 `584208` bytes、同一 SHA-256，control 的 Package/Version/Architecture/Depends/Installed-Size 与本地完全一致；上传后 `dpkg-query` 仍为 `0.8.8-59`，因此尚无任何 60 运行结果。
- **安装/注入核对**：用户于 `2026-08-17 16:50` 完成手机端安装和 SpringBoard 重载。随后 Mac 复核 `dpkg-query=0.8.8-60`；RootHide 实际注入文件 `/usr/lib/TweakInject/MeiFlow.dylib` 为 `1642544` bytes、SHA-256=`908cf386c99b5aaed30541089a091219dee4476ec12cdd170c3730d78d3d2f00`、UUID=`37050951-7545-3C21-8104-93D72ACB8639`、`arm64e / minos 17.1 / SDK 26.2`，与最终 payload 身份一致。新 SpringBoard PID=`18053` 且 launchd state=`running`；`16:50:59` 后日志出现 `server-started`、`loaded in SpringBoard`、presenter-owner observer 和 Launcher router 安装链，设备近十分钟未出现 SpringBoard/MeiFlow crash 文件。以上只证明正确安装和注入，不等于 close/unlock 体验已通过。
- **60 真机 close→reopen 结果**：`16:55:48.217` 微信 manual keepalive close；`.902`（关闭后约 `685ms`）底角触摸已经 latched，`49.932` App 选择 commit，`49.933` generation 12 正确以 `reason=router-transition/latestWins=1/sceneMutation=0` 捕获，证明 59 的 input-suppressed 入口延迟已修。旧 presenter 已先 `deactivate/invalidate`，Router 随后一直等待 owner evidence；到 `53.832` 以 `closed-keepalive-owner-indeterminate` 走完 5 秒保底，`53.836` drain 虽然 lock=`unlocked`，却因 `overlayOccluding=1` 直接把同 bundle 微信意图取消，未进入 reopen。`16:56:51–57` 的跨 bundle 抖音轮次也相同：generation 13/14 latest-wins 正确覆盖，最终因 `switcherOccluded=1 + overlayOccluding=1` 取消，证明这是全局 Router 合同问题而非微信逻辑。
- **60 真机 unlock 结果**：锁状态于 `16:55:43.692` 已明确 `rawState=0/unlocked`；`44.480`（约 `788ms`）与 `45.165`（约 `1.472s`）两次底角触摸均到达 recognizer，`inputSuppressedForTransition=0`、方向和设置通过，却被仍存活的 `SBCoverSheetWindow` 以 `rejectGate=system-overlay` 拒绝；到 `45.968`（约 `2.276s`）才 latched。当前 overlay probe 只看 class/hidden/alpha/windowLevel，无法区分真实锁屏遮挡和已认证后的 outgoing CoverSheet，因此仍复制了“瞬态 backend/system 状态阻断用户意图”的旧错误。
- **60 证据文件**：原始日志 `/private/tmp/meiflow-evidence-08860-20260817.Vo6TJj/idevicesyslog-live.txt` 为 `581804476` bytes、SHA-256=`a0138433ce5e60a13933208bd3f9a83e796738f435efebd9dacb793edaf53bb9`；聚焦文件 `close-reopen-unlock-focused.txt` 为 `103738` bytes、SHA-256=`998d7fd4697667c6ec0186bef6a4f9f92d9a19f1df4aad86dc5db069cbd3a521`。原始采集已停止并保留，等待下一版同动作对照，不把用户的“目前响应很快速”扩大为业务呈现通过。
- **最小真机验收**：A）打开任意 Lightweight 后双击关闭，在 shell 消失后 0–1 秒内立即做底角手势，必须马上出现 fan/触觉反馈；选中 App 后日志应为 `launcher-intent captured -> closed-keepalive -> drained -> normal open`，旧 owner 未释放前不得出现第二 Scene。B）有小窗时锁屏/解锁，回到可交互界面立即底角操作，必须立即响应；若 recovery 未完成则 intent 等待，完成后只执行最后一次选择。C）实际锁屏、Control Center、通知中心和真正 AppSwitcher 仍不得穿透。
- **安装边界**：Mac 只负责 USB 上传与安装前/后的只读核对；手机端安装和 `sbreload` 仍由用户执行。没有取得设备实际 `dpkg` 版本、dylib UUID 以及上述最小复现日志前，60 不得写成真机通过，也不重复测试用户已确认正常的微信路径。

### D0.M `0.8.8-61` 可逆 manual close / 瞬态状态重放

- **状态**：用户已安装并重载 61；Mac 复核 `dpkg=0.8.8-61`、设备实际 dylib UUID 与 payload 一致、新 SpringBoard 正常运行。用户确认此前其他问题均消失，日志连续三次证明 Parked 同 bundle 原地恢复成功；61 的 close/reopen 与 Launcher 方向通过本轮目标验证。当前唯一未关闭项是已有 Lightweight 锁屏后 remote layer 被系统撤销，解锁 rebind 前 shell 暴露黑 host 约 1.3 秒。
- **可逆边界**：只对有 60 真机证据的稳定 Lightweight 白条双击 `manual-control` 生效。Coordinator 增加 `manualCloseParked` 子状态，但不改变原 Lightweight Registry presentation；Presenter 同步把 overlay alpha 置零、撤销 Window/host/shell/Mini 全部输入并隐藏 Dock，保留原 request/session/host/presenter/SurfaceLease，不调用 `preserveApplicationTask`、`deactivate`、`invalidate`、detach 或 Scene Provider。
- **5 秒停车窗口**：旧实现本来会在 presenter 已失效后轮询 owner 最多 5 秒；61 将同一时间预算前移为可逆窗口。相同 bundle 在窗口内重新选择时，必须校验 record/context transition、Scene/handle/process token、active request 和 idle Floating lease，随后原地恢复同一 Presenter 并完成稳定合同；日志明确 `sameScene/sameHandle/sameProcess=1`、`presenterRecreated=0`、`sceneMutation=0`。异 bundle、停车超时、额外关闭请求或恢复合同失败才进入原唯一 hard-close 路径。Mini/EdgeHidden 关闭语义不在本轮扩写。
- **意图生命周期**：shape/功能开关/入口开关无效或 `capturedAt` 超过 10 秒才 `cancelled-permanent`；locked/unresolved、Control Center、AppSwitcher 和短暂 overlay 改为 `deferred-transient`，单一 scheduled recheck 最多每 100ms 运行且 generation 变化时追随最新 intent。重试同一 parked intent 不重写 `capturedAt`，避免通过循环刷新绕过 TTL。
- **解锁 CoverSheet**：输入门与视觉遮罩继续分离。只有实际观测到 `locked -> unlocked` 后的 3 秒窄窗口，且所有正遮挡候选都只是 `SBCoverSheetWindow`、无 Switcher authority 时，才允许 outgoing CoverSheet 下的 Launcher 输入；Window 层级保持在 CoverSheet 以下。CoverSheet hidden 通知会提前撤销该例外，初始 unlocked、通知中心重新下拉、Control Center、AppSwitcher、真实 locked/unresolved 均不放行。
- **失败回退**：同 Scene 恢复任一身份、z-order、Presenter input、live surface、Registry 或 SurfaceLease 验证失败，保留 latest intent 并转入现有 hard-close；不会在旧 Presenter 仍存活时创建第二 Scene。hard-close presenter release 失败时，Coordinator 先恢复 parked UI 再沿既有 `close-failed-presentation-retained` 路径结束 Router，保持可重试。
- **冻结代码提交**：`eddf05d5aaae51d43205f2bc7fc338e38da26fec`。最终候选从该干净提交以 `FINALPACKAGE=1 PACKAGE_VERSION=0.8.8-61` 构建；后续只追加候选 metadata 文档，不改变 payload 源码。
- **`0.8.8-61` 候选身份**：`packages/com.xcode.meiflow_0.8.8-61_iphoneos-arm64e.deb`，`589658` bytes，构建时间 `2026-08-17 17:32:45 +0800`，SHA-256=`c50168906d72958adaaf1fa6f1b4bb6bed01d8da90aaa1f5d0a2d8ab3d4d87dc`。主 payload UUID=`C8C8DF42-EBC7-304A-96F5-40367A37E479`，Prefs UUID=`9038C0DD-7E91-3159-87A4-11C2ECC0C3BE`；两者均为 `arm64e / minos 17.1 / SDK 26.2`。control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-61`、Architecture=`iphoneos-arm64e`、Installed-Size=`1880`，固件依赖 `>=17.1.1 && <17.1.2`。包内确认 `manual-close-parked/restored`、`sameSceneOnly=1 sceneMutation=0`、`deferred-transient`、`cancelled-permanent`、`authenticated-outgoing-coversheet-allow` 和 grace fallback 合同字符串存在；六个 payload plist 全部 lint 通过。
- **上传核对**：Mac 已通过既有 `iproxy 2222:22` 上传为 `/var/mobile/meiflow-0.8.8-61.deb`。设备端重新读取为 `589658` bytes、同一 SHA-256，control 的 Package/Version/Architecture/Depends/Installed-Size 与本地完全一致；上传后 `dpkg-query` 仍为 `0.8.8-60`，因此尚无任何 61 运行结果。
- **安装/注入核对**：用户于 `2026-08-17 17:36` 前完成安装和 SpringBoard 重载。随后 Mac 复核 `dpkg-query=0.8.8-61`、SpringBoard PID=`18235`/state=`running`；RootHide 实际注入 dylib 为 `arm64e / minos 17.1 / SDK 26.2`，UUID=`C8C8DF42-EBC7-304A-96F5-40367A37E479` 与最终 payload 完全一致，未发现本次即时 SpringBoard/MeiFlow crash 文件。
- **61 Parked 真机结果**：三轮 Lightweight 双击 close 均在约 `3–4ms` 内进入 `manual-close-parked`；随后底角选择微信分别在 `17:36:42.058`、`44.336`、`46.127` commit，并于约 `3.6ms/0.7ms/0.7ms` 后记录 `manual-close-parked-restored`，Router 紧接着以同理由 transition-finished。各轮没有 `prepareSession`、owner poll 或第二 Scene，用户确认响应与呈现均正常；因此 B2 的 5 秒可逆边界在目标设备成立。
- **61 已有小窗锁屏黑帧证据**：第一轮锁定 `17:38:23.372` 时 exact Scene=`0x28349bcc0`、handle=`0xcefa1dc20`、process=`0xcf2522ef0` 仍为 `contentState=2/layerCount=1`；解锁 sample 0（`24.238`）已变 `backgrounded=1/contentState=0/foreground=0`，sample 2（`24.977`）为 `layerCount=0/presenterReady=0/ready=0`，但 shell 仍 `clientSurfaceFrozen=0/hostAlpha=1`，故显示纯黑 host。现行三采样后又等 500ms，`25.523` 才开始 same-Scene rebind，`25.598` replacement host 到达并恢复 `contentState=2/layerCount=1`；Scene/handle/process 全部没变，仅 session wrapper 从 `386B...` 换为 `F493...`。第二轮 `17:39:33.731–35.111` 完全复现，同一 Scene/handle/process 下从 `layerCount=0` 到 rebound，黑帧窗口约 `1.38s`。
- **全屏对照**：最后 `17:39:48.858` 锁定、`50.088` 解锁时 `recordPresent=0/workerPresent=0`，MeiFlow recovery 未介入，微信由系统恢复前台状态；后续没有新的 `launcher-app-committed`。Apple 公开 UIKit 文档说明普通 App 从后台回前台时系统可以短暂显示 App UI snapshot，但本段私有 SpringBoard 日志没有 full-screen Scene layer/readiness 取证，不能据此断言这次锁屏恢复一定用了 snapshot、保持了 live layer 或走了哪一种内部 owner 路径。用户确认解锁后立即可点击，至少证明系统在用户可交互前已完成 live foreground 恢复。该段只能作为产品时延对照，不能扩写为独立 cold-open 小窗黑屏证据。用户截图中 shell、白条和交互框仍存在而内容区全黑，与上述“hostAlpha=1 但 remote layer=0”一致。
- **修正后的黑帧方案（待确认后开发）**：snapshot 只能做极短视觉保险，不能替代 live input。锁定边沿在 layer 尚健康时复用 Presenter 的 in-memory `capture/freeze`；一收到 `rawState=0`，同时要求共享锁状态明确 unlocked、exact witness/generation、idle Floating lease 与 authoritatively-lost readiness，立即启动 same-Scene rebind，不再等待 sample 2 加 500ms。目标设备两次 rebind 自身只耗约 `75ms/128ms`，理论上可在 outgoing CoverSheet 动画内完成。replacement identity、`ready/contentState/layerCount` 和 live binding 全部成立后，原子显示新 host、删除快照并恢复输入；snapshot 捕获失败不阻止立即 rebind。若解锁重新反转为 locked，继续保持不可交互快照并丢弃本轮 reveal；一次 bounded retry 后仍失败则关闭小窗并保留 App task，不能永久显示静态假界面。该方案不提高层级、不重启 App、不创建第二 Scene，也不假定全屏的私有实现。
- **61 本轮证据文件**：原始日志 `/private/tmp/meiflow-evidence-08861-20260817.vE986K/idevicesyslog-live.txt` 为 `591074419` bytes、SHA-256=`148c15d9994ba7ed18100b138779d619edb4302eb36598645bd8009343cc1bd4`；聚焦文件 `park-lock-fullscreen-focused.txt` 为 `177691` bytes、SHA-256=`b537213739e1f2349674b81f9603dfe16d67c65ceef01c4da863ebe0091d50e6`。采集已停止并保留。
- **最小真机验收**：A）微信 Lightweight 双击关闭后 0–1 秒底角选择微信，必须在 5 秒 Parked 窗口内原地恢复且无 `closed-keepalive-owner-indeterminate/prepareSession`；B）同动作选择其他 App，意图不得因 CoverSheet/Switcher 永久取消；C）连续两轮锁屏/解锁，明确 unlocked 后第一次底角触摸必须 latched；D）真实锁屏、稳定通知中心、Control Center 和真实 AppSwitcher 仍不得穿透。

### D0.P `0.8.8-62` Lightweight 锁屏最后一帧 / raw-unlock 即时 live 恢复

- **状态**：用户已安装并重载 62；设备 `dpkg=0.8.8-62`，实际主 dylib UUID=`E78216F4-A396-3325-A6F7-A0E507360622` 与候选一致。用户确认 Lightweight 锁屏解锁黑帧已消失、内容与输入恢复正常。该结果只关闭 Interactive Lightweight 子项；随后双小窗截图显示 Mounted Mini 解锁后仍为黑色，不能扩大为 Mini/侧边小窗已通过。
- **产品目标**：不是只隐藏黑色，而是在 outgoing CoverSheet 结束、用户能够触摸前恢复真实 live host/input。普通全屏的私有实现仍未知，只把用户确认的“解锁后立即可点击”作为时延目标，不假定其一定使用 snapshot。
- **锁定边沿 freeze**：稳定 lock witness 在 exact Scene/handle/process、ready layer 与 idle Floating lease 已成立时，复用 Presenter 现有 `freezeClientSurfaceWithReason:`；snapshot 只驻内存、不可交互、只覆盖 content card，host/Scene/Presenter/Registry/SurfaceLease 不变且仍低于 LockScreen。Mini 系统输入、host/shell 输入和 Dock 由既有 FrozenHandoff 合同同步撤销。重复 lock 通知在 freeze 活跃时保留首个 exact witness，不重复截图。
- **sample 0 即时恢复**：新增纯 readiness 分类，不要求已经等到 `layerCount=0`；一旦 raw state 与共享三态锁屏都明确 unlocked，且同一 process 仍运行但 Scene 已 `backgrounded/foreground=0/contentState=0`，立即进入现有 exact same-Scene rebind。旧 `sample 2 -> 500ms debounce` 从业务路径删除；0/250/750ms 后续样本仅用于 readiness 尚未切换时的有界 fallback/诊断。
- **frozen binding 与原子 thaw**：replacement host 在 snapshot 后面保持 hidden；新 `hasRecoverableFrozenSurfaceBindingForSession:` 仍要求 session ready、Presenter 返回 exact host、host attached 到同 shell/window/windowScene，并有 live client descendants，只豁免“因 snapshot 保险而暂时隐藏 host layer”这一项。随后 `ready=1/presenterReady=1/contentState=2/layerCount>0`、同 Scene/handle/process、共享锁状态 unlocked 全部成立，才 `resumeClientSurfaceWithReason:lock-recovery-live-ready`，删除 snapshot、显示新 host、恢复 input，并再次用原严格 floating contract 验证。
- **竞态/失败**：若 raw unlock 到达时旧 surface 尚未转后台，不在 sample 0 提前 thaw，等待后续样本避免刚移除 snapshot 就被系统清 layer；若旧 surface 到 sample 2 仍健康，则验证 frozen binding 后直接 thaw、无需 rebind。rebind 后 readiness 最多每 50ms 检查 6 次；期间重新 locked 不 reveal，保留不可交互 snapshot 并重新取 witness；Scene destroyed 清空 recovery generation。捕获失败仍执行即时 rebind；身份/live binding/thaw contract 或 bounded readiness 最终失败时关闭小窗 UI、保留 App task，不永久显示可交互静态图。
- **保持不变**：61 Parked close/reopen、latest-wins intent、CoverSheet 输入窄例外、QuickReply/Dock、通知精确会话、双小窗 role、Scene Provider ABI、Registry 和 SurfaceLease owner 模型均不改。
- **冻结代码提交**：`de7bcacda22f5495b0767765753f3618ed9cacf9`。最终候选从该干净提交以 `FINALPACKAGE=1 PACKAGE_VERSION=0.8.8-62` 构建；后续只追加候选 metadata 文档，不改变 payload 源码。
- **`0.8.8-62` 候选身份**：`packages/com.xcode.meiflow_0.8.8-62_iphoneos-arm64e.deb`，`592858` bytes，构建时间 `2026-08-17 18:10:09 +0800`，SHA-256=`058b9ddbec4434a2f0ad7a9517bc2d96b43c317a9856e31660e5ce5e1e7b71a3`。主 payload UUID=`E78216F4-A396-3325-A6F7-A0E507360622`，Prefs UUID=`C68DF505-9575-3160-B64C-48610D27A997`；两者均为 `arm64e / minos 17.1 / SDK 26.2`。control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-62`、Architecture=`iphoneos-arm64e`、Installed-Size=`1880`，固件依赖 `>=17.1.1 && <17.1.2`。包内确认 `visual-freeze-captured`、`immediateFromRawUnlock=1/oldVisibleDebounceMs=0`、`recoverableFrozenSurfaceBindingValid`、`lock-recovery-live-ready`、`recovery-live-timeout` 与原 61 Parked 合同字符串存在；六个 payload plist 全部 lint 通过。
- **上传核对**：Mac 已通过既有 `iproxy 2222:22` 上传为 `/var/mobile/meiflow-0.8.8-62.deb`。设备端重新读取为 `592858` bytes、同一 SHA-256，control 的 Package/Version/Architecture/Depends/Installed-Size 与本地完全一致；上传后 `dpkg-query` 仍为 `0.8.8-61`，因此尚无任何 62 运行结果。
- **62 Lightweight 真机证据**：第一轮 `18:16:08.120939` 锁定，`.122880` `visual-freeze-captured success=1`；`18:16:10.046157` raw unlock sample 0，`.046498` 立即 `recovery-started immediateFromRawUnlock=1/oldVisibleDebounceMs=0`，`.325390` replacement host rebound，`.325585/.325619` thaw 与 recovery success。第二轮 `18:17:51.380413` 锁定并于 `.386221` freeze；`18:19:34.532463/.532570` raw unlock/即时 rebind，`.857083/.857174` thaw/recovery success。同轮 Scene/handle/process 保持，用户确认视觉与点击无问题。
- **62 证据文件**：raw `/private/tmp/meiflow-evidence-08862-20260817.5evLpX/idevicesyslog-live.txt`，`579635666` bytes，SHA-256=`072d1cecd62e7c7000f5a6a51c188ebe2acd8cf1def0bc0373fab85a065cf520`，采集结束时间 `2026-08-17 18:24:09 +0800`。该 raw 不含用户 `18:31` Mini 截图时段；Mini 结论来自截图、用户复现陈述与源码中只读取 `focusedRecord` 的直接边界，不伪造同时间日志。

### D0.Q `0.8.8-63` 双角色锁屏恢复 / Mini 二维吸边 / 键盘与设置收敛

- **状态**：源码已冻结；新增/更新的锁屏、Mini、键盘、透明触控层和平台黑名单源码护栏均通过，完整 `./tests/run.sh` 43 阶段、`git diff --check`、6 份实际 plist lint、RootHide arm64e 干净 final 构建和最终 `.deb` 独立验包通过。63 已由 Mac 使用新专用 SSH 身份完成上传、设备端验包、安装、`sbreload` 和实际二进制 UUID 核对；当前为 **已正确安装并重载、待目标设备功能验收**。
- **双角色锁屏根因与合同**：62 的 Presenter/Coordinator 本来能验证 Lightweight/Mini/EdgeHidden，但 Root 锁屏入口只从 `sessionRegistry.focusedRecord` 建立一个 witness；双小窗时 Interactive 被恢复，Mounted Mini/EdgeHidden 没有 freeze/rebind。63 在锁定 sample 0 明确枚举唯一 `interactiveRecord` 与唯一 `mountedRecord`，分别保存 record/worker/context/coordinator/session、presentation、generation、Scene/handle/process 和独立 frozen 状态。解锁按 Interactive → Mounted 有序执行既有 same-Scene rebind；每个角色只有 replacement live、原 presentation input contract 与严格 floating contract 都成立才单独 thaw。一个角色失败只关闭其自身 UI并继续处理另一个，不创建第二 Scene、不重启 App、不改变 Registry 角色数或 SurfaceLease owner。
- **术语**：后续产品文档将 `EdgeHidden` 称为“侧边小窗”；源码枚举和日志仍保留 `edge-hidden`，避免破坏现有 ABI/诊断字段。
- **Mini 二维拖动**：系统全局 Mini recognizer 与 Presenter 都移除旧 `MIN(0,y*0.28)` 限制，Mini 在安全区内跟随 X/Y；普通松手按中心 X 距离吸附最近左/右边并保留、持久化当前 Y。只有手势开始时 Mini 已精确位于左上/右上锚点，上滑 `52pt`（或既有上滑速度门）才关闭；位于中部/底部时上滑只移动。向当前侧横向越出仍进入侧边小窗，侧边恢复回同一高度。按用户最终确认，Mounted Mini/侧边仍保持在 Interactive Lightweight 上层，window-level 逻辑不改。
- **键盘收敛**：62 日志两次证明 `system-reclaimed-host` 到重新 mounted 的约 `363ms/372ms` 空档等于首轮固定 `0.35s` 延迟。63 改为下一主线程周期立即重获，只有首轮不满足 exact identity/Scene/frame 时才使用 `350ms/700ms` 有界 fallback；无常驻轮询。键盘裁剪 viewport 使用四边统一 `18pt continuous` 圆角。小窗/键盘蓝色顶区和橙色底角调试填充/描边全部移除，但原 40pt 顶边、L 形底角命中区域与手势不缩小。
- **设置层级**：移除根页“管理小窗应用”及其 Prefs controller/catalog 链接；“会话黑名单”先进入微信、QQ、抖音平台页。微信继续复用现有 opaque-handle 恢复实现；QQ/抖音目前显示独立空状态页，仅建立下一阶段数据源接线位置，不宣称已实现头像 Dock 或通知精确会话。
- **冻结代码提交**：`72f9fada2e6506fddf8647b84728715f6450ac21`，tag=`meiflow-0.8.8-63-code`。最终候选从该干净提交以 `FINALPACKAGE=1 PACKAGE_VERSION=0.8.8-63` 重新构建；后续只追加候选 metadata 文档，不改变 payload 源码。
- **`0.8.8-63` 候选身份**：`packages/com.xcode.meiflow_0.8.8-63_iphoneos-arm64e.deb`，`591624` bytes，构建时间 `2026-08-17 19:01:11 +0800`，SHA-256=`bb88799e11f5dbe65e024deb58403f647bd82f1d235e26c746a81f24aa4388c6`。主 payload UUID=`A291942E-A8E2-31DF-8759-8F6C03589E68`，Prefs UUID=`E0BBBD0D-CC82-3896-926A-FD0D5BBC1098`；两者均为 `arm64e / minos 17.1 / SDK 26.2`。control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-63`、Architecture=`iphoneos-arm64e`、Installed-Size=`1896`，固件依赖 `>=17.1.1 && <17.1.2`。独立展开目录 `/private/tmp/meiflow-63-verify.JJ1gKi` 已核对 6 份 payload plist、双角色 `recovery-batch-armed/recovery-role-activated`、键盘 `immediate-next-main`、Mini `anchoredAtTop/MiniCenterYRatio` 与新平台 controller 字符串；Prefs payload 不含已删除的 `MFSmallWindowAppListController`。
- **上传/安装/重载核对**：旧 helper 公钥指纹 `SHA256:N1B82...` 对应私钥已不在 Mac，且现有 `meiflow_ed25519` 指纹不匹配；未尝试反推私钥或继续猜口令。Mac 新建专用 `~/.ssh/meiflow_device_ed25519`（0600），公钥指纹=`SHA256:2DyanQ8ZRRa1ceX3znR5TEi0x66SVndjKzH/XE/Yly0`，用户在手机端幂等写入 root/mobile authorized_keys 后，两账户 BatchMode 验证成功。包上传为 `/var/mobile/meiflow-0.8.8-63.deb`；设备端为同一 `591624` bytes、SHA-256=`bb88799e11f5dbe65e024deb58403f647bd82f1d235e26c746a81f24aa4388c6`，control 五项一致。`dpkg -i` 明确从 62 升到 63，`/usr/bin/sbreload` exit 0；重连后 `dpkg=0.8.8-63`、SpringBoard PID=`18706/state=running`。设备实际主 dylib UUID=`A291942E-A8E2-31DF-8759-8F6C03589E68`、Prefs UUID=`E0BBBD0D-CC82-3896-926A-FD0D5BBC1098`，均与候选一致；只读回收目录 `/private/tmp/meiflow-63-installed.ntbBO0`，主/Prefs SHA-256 分别为 `580e1ad0ba4c0359c25d42da540f2e33e4885b016ea6be7f4cc86ef11dd6d172`、`42b80f6eb5b4e811baed540ff2d95eff325f3246e69a56b9dfa88d91ecce7221`。重载后即时检查覆盖最近 10 分钟的 crash 目录，未发现新 SpringBoard/MeiFlow 报告；这些只证明正确生效，不是功能验收。
- **63 最小真机验收**：A）双小窗保持 Interactive + Mini，锁屏/解锁后两者都不黑、各自日志出现 `role=interactive/mounted` freeze→rebind/thaw success；B）把 Mounted 隐藏为侧边小窗再锁屏，解锁后白条可立即恢复到原高度 Mini 且内容 live；C）Mini 从上角拖至中部/底部后松手吸附最近左右侧并保持 Y，非上角上滑不关闭，再拖回上角后上滑超过 52pt 关闭；D）键盘被系统收回时首轮 `mode=immediate-next-main delayMs=0`，视觉不闪回小窗内；E）四个键盘角均圆、蓝橙引导不可见、设置三级入口正确。Mini/侧边验证不得只看最终恢复，必须确认没有第二 Scene/App restart/watchdog。

### D0.R `0.8.8-64` 全局键盘与三态小窗几何

- **状态**：源码与候选身份已冻结；用户随后手动安装并重载 64。全局位置持久化生效，但真机明确复现两项失败：键盘透明顶边区域无法移动，以及抖音虽进入外置 carrier、内部键盘仍被短 source frame 裁成三排。64 不得再标记为待安装或键盘跨 App 已通过。
- **设备/截图证据**：用户确认 63 的锁屏、Mini、侧边、圆角、设置等其余项均无问题，只剩键盘跨 App/再次弹出和小窗跨 App 位置不一致。截图 `06fba61adf7c80a07c3e917b648d0167.jpg` 中抖音键盘 carrier 约为旧默认 `bottomInset=91pt`、reported-height 约 `195pt`；`ae51b40675b2e59154fcc9a9133b9d05.jpg` 中微信为用户期望的更低位置和完整高度。深浅色来自设备主题，用户明确排除为问题，本轮禁止增加 `keyboardAppearance` 或 App 特判。
- **21:08 视频复核**：`0cd8219a1a4baed90203cc529da0bc4f.mp4` 为 `33.59s / 592×1280 / 30fps`，用户确认内容来自已安装并重载的 64。约 `7s` 时 QQ 是唯一 Lightweight、微信为左上 Mounted Mini；QQ 输入与系统键盘同步，微信 Mini 在 QQ 键盘出现前就已经显示同一聊天输入页面，之后也未随 QQ 按键内容改变，因此不修改 exact bundle/Scene/generation 路由，也不强制微信失焦。约 `30–33s` 时抖音已进入同一系统 carrier，但 64 只固定透明 viewport 为 `231pt`，内部 host 仍消费抖音较短的 source frame，最终只显示候选栏和三排按键。红线截图与用户补充还证明：有蓝色 guide 时该区域可移动，64 把 guide 改为不可交互并把 pan 挪到透明 non-key carrier root 后真机失效；颜色与命中身份不能一起删除。
- **直接源码根因**：63 每次 keyboard host mount 都重新设 `currentScale=1/carrierGeometryUserAdjusted=NO`，drag/resize 结束不写偏好；默认 carrier 又用 `min(reportedKeyboardFrame.height,231)`，不同 App 的逻辑 intersection 会生成不同高度。设备当前 preferences 同时证明小窗仍按 bundle 分离，例如微信 scale=`0.9121377`、抖音=`0.8974896`、QQ=`0.9390120`，中心也不同；所以“功能开关全局”并不等于“几何全局”。键盘顶边 pan 还独占挂在透明 `topInteractionView`，底角 pan 才挂 root，透明子视图命中会受下层窗口组合影响。
- **全局键盘合同**：App reported frame 只用于正式键盘/贴底 admission，不再决定 carrier 可视高度；参考屏统一为 `359×231pt`、`bottomInset=12pt`，按屏幕比例缩放。全局键 `KeyboardCarrierGeometry.Global.{Valid,CenterXRatio,CenterYRatio,Scale}` 由 SpringBoard carrier 持有；drag/resize ended 原子写入，后续任何 App、任何重新弹出、system-reclaimed remount 都先恢复再显示。顶边和双底角三个 pan 全部挂在 carrier root，仍由原 interaction regions 精确准入；透明 guide 只保留诊断 frame。未修改系统键盘主题、输入法、按键内容或 App traits。
- **全局三态小窗合同**：正式写入统一改为 `SmallWindowGeometry.Global.{CenterXRatio,CenterYRatio,Scale,MiniCenterYRatio,MiniOnLeft}`。全局 component 不存在时，首次 attach 允许从该 App 的旧 `SmallWindowGeometry.<bundle>.*` 读取一次并立即迁移；一旦全局值存在，所有 App 只读同一来源。Lightweight drag/resize、Mini 二维吸边、侧边隐藏/恢复和关闭 detach 都写全局；`Mini/侧边 -> Lightweight` 角色交换前重读最新主 center/scale，`Lightweight -> Mini` 前重读最新 Mini Y/side，避免双窗 Presenter 使用 attach 时缓存。
- **冻结代码提交**：`99b844020abfbd5e1c36260aa26521295567bd1b`，tag=`meiflow-0.8.8-64-code`。最终包从该干净提交以 `FINALPACKAGE=1 PACKAGE_VERSION=0.8.8-64` 重建；后续只追加候选/设备 metadata 文档，不改变 payload 源码。
- **`0.8.8-64` 候选身份**：`packages/com.xcode.meiflow_0.8.8-64_iphoneos-arm64e.deb`，`593444` bytes，构建时间 `2026-08-17 20:04:51 +0800`，SHA-256=`753c271ea091d7fb6d8a028cf85d74cae653a5acb991c56269b1109dafaf8b82`。主 payload UUID=`0EABCB9F-9DF1-32B6-A60A-1DD7361B505E`，Prefs UUID=`3B7212B5-C6FB-32E6-A477-941D3141939B`；两者均为 `arm64e / minos 17.1 / SDK 26.2`。control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-64`、Architecture=`iphoneos-arm64e`、Installed-Size=`1896`，固件依赖 `>=17.1.1 && <17.1.2`。独立展开目录 `/private/tmp/meiflow-64-verify.ErYs1L` 已核对全局键盘/小窗 key、`geometry-persisted/globalGeometryRestored`、legacy fallback 与 6 份 plist；包内不存在强制键盘主题字符串。
- **64 最小真机验收**：A）首次微信键盘必须使用完整固定大小和 12pt 底部基线，调整一次后收起/再次弹出保持；B）不再调整，切抖音、QQ及其他可下沉 App，键盘 center/scale/大小与微信一致；C）键盘顶边窗外 20pt 区域在下层有/无小窗、不同层级组合下都能开始移动，键盘内容外仍穿透；D）移动/缩放 A Lightweight，关闭后打开 B，B 使用同一 center/scale；E）Mini 移动高度/左右侧后换 App以及进入侧边再恢复，Y/side 一致；F）普通全屏键盘外观和未开启下沉键盘路径保持系统原行为。

### D0.S `0.8.8-65` 键盘真实命中面与跨 App 原生裁剪

- **状态**：源码与候选身份已冻结且离线验证通过；在设备交付前，用户进一步明确 QQ Lightweight 唤醒键盘会让微信 Mini 的会话错误上移。65 未隔离非目标 App 的系统 keyboard intersection，故由 66 顺延，不作为本轮交付候选。
- **透明命中合同**：恢复已经被蓝色版本真机证明可用的命中拓扑，但不恢复任何颜色或描边。`topInteractionView` 保持透明，同时设为 `userInteractionEnabled=YES`，顶部 pan 直接挂在该 guide；双底角 pan 继续由 root 持有。这样删除的只是可视化，不再删除窗外顶边的真实 hit surface。
- **跨 App host 裁剪合同**：64 的固定 `359×231pt / bottomInset=12pt` viewport 与全局 center/scale 不变。新增 `MFKeyboardCarrierNormalizedSourceFrame`：App 上报不足时，source crop 按源窗口比例向上扩展到 iOS 17.1.1 已验证的原生 `278.333pt@393×852` 高度并固定贴物理底边；更高的键盘模式保持原高度。之后再进入既有 native-frame 映射与等比宽度适配，避免抖音只有三排。mounted 日志同时记录 `rawSourceKeyboardFrame` 与 `normalizedSourceKeyboardFrame`，真机可直接确认是否命中。
- **QQ/微信边界**：不改 IPC、bundle/Scene/generation、角色交换和输入第一响应者。逐帧证据只证明微信 Mini 保留其原页面，不能据此引入会破坏 App 状态的强制 `endEditing`。
- **冻结代码提交**：`54d14dbcd6beba78b71c424675b09d12e464d255`，tag=`meiflow-0.8.8-65-code`。最终候选从该干净提交以 `./build.sh FINALPACKAGE=1 PACKAGE_VERSION=0.8.8-65` 重建；后续只追加候选/设备 metadata 文档，不改变 payload 源码。
- **`0.8.8-65` 候选身份**：`packages/com.xcode.meiflow_0.8.8-65_iphoneos-arm64e.deb`，`593422` bytes，构建时间 `2026-08-17 21:50:22 +0800`，SHA-256=`2c776b40bc254326f6fde7c773d488d8e20cce2ec3cb41b158064484cba85786`。主 payload UUID=`22A10A00-2332-3400-AB1F-19080CABC5B7`，Prefs UUID=`A78B9A0A-D5A1-3179-908F-7A19784DF185`；两者均为 `arm64e / minos 17.1 / SDK 26.2`。control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-65`、Architecture=`iphoneos-arm64e`、Installed-Size=`1896`，固件依赖 `>=17.1.1 && <17.1.2`。独立展开目录 `/private/tmp/meiflow-65-verify.Vecsex` 已核对 `rawSourceKeyboardFrame/normalizedSourceKeyboardFrame`、全局几何 key、6 份 plist，且包内不存在强制键盘主题字符串。
- **65 最小真机验收**：A）微信下沉键盘顶外沿透明区域在下层有/无小窗时都可连续移动，且无蓝橙可视化；B）QQ 键盘输入仍只进入 QQ，微信 Mini 页面不因键入而变化；C）抖音出现完整底排，外框、中心、scale、12pt 基线与微信/QQ一致；D）收起重开和跨 App 仍恢复全局几何；E）日志中抖音 raw source 小于基线时 normalized source 为按屏比例的 `278.333pt`，QQ/微信原本更高的 source 不被缩短。

### D0.T `0.8.8-66` 非目标 App 键盘避让隔离

- **状态**：源码与唯一候选已冻结。完整 43 阶段 `./tests/run.sh`、通知/键盘 source guard、`git diff --check`、RootHide arm64e final 构建、control/架构/minos/UUID、6 份 payload plist、禁止主题字符串及禁止 `endEditing` 符号核对均通过；待用户安装与真机验收。
- **实际根因**：输入身份没有串线。QQ 为 active Lightweight 时，SpringBoard 发布的 exact bundle/Scene 指向 QQ，按键也确实进入 QQ；但微信 Mini 进程同样观察到全局系统键盘生命周期。现有 `_UIRemoteKeyboards intersectionHeightForWindowScene:` 在 `sceneMatched=NO` 时无条件返回 `%orig`，微信若仍保留旧第一响应者，原始 intersection 就会触发聊天列表的无效键盘避让。反向 QQ Mini 不复现，是两个 App 对旧第一响应者/keyboard frame 的内部处理不同，不代表路由方向不同。
- **隔离合同**：新增全局 `MFKeyboardExternalizationTargetsAnotherContext`。当 MeiFlow keyboard state 明确 `active=YES` 时，目标 exact bundle+Scene 正常计算外置高度；任何其他 bundle，或同 bundle 下精确确认不同的 Scene，intersection 返回 `0` 并记录 `route=intersection-non-target-suppressed`。inactive、身份不完整或 Scene 无法确认时保留系统原值。不得调用 `endEditing`、清空草稿、篡改第一响应者或增加微信/QQ/抖音特判。
- **冻结代码提交**：`593d59574be7cc39cb45fd2ea623cd0d0c5fd3ef`，tag=`meiflow-0.8.8-66-code`。最终候选从该干净提交以 `./build.sh FINALPACKAGE=1 PACKAGE_VERSION=0.8.8-66` 重建；后续只追加候选/设备 metadata 文档，不改变 payload 源码。
- **`0.8.8-66` 候选身份**：`packages/com.xcode.meiflow_0.8.8-66_iphoneos-arm64e.deb`，`594036` bytes，构建时间 `2026-08-17 22:08:09 +0800`，SHA-256=`4289a4a3c2bce64ecd07d017b1c14c1dc953191b90c3abe07ef5915829642091`。主 payload UUID=`E7CA73AE-F271-3504-A606-3BE89C387658`，Prefs UUID=`A24527AE-4ED7-3CDE-A406-6B10766CBC55`；两者均为 `arm64e / minos 17.1 / SDK 26.2`。control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-66`、Architecture=`iphoneos-arm64e`、Installed-Size=`1896`，固件依赖 `>=17.1.1 && <17.1.2`。独立展开目录 `/private/tmp/meiflow-66-verify.wA3Zfd` 已核对 `intersection-non-target-suppressed`、继承的 raw/normalized source 日志、全局几何 key 与 6 份 plist；包内不存在强制键盘主题或 `endEditing` 符号。
- **66 最小真机验收**：继承 65 的透明顶边与抖音完整键盘验收；通用矩阵为 A Lightweight + B Mini，A 唤醒/收起/再次唤醒键盘时 B 的消息列表和输入栏都不移动，A 输入保持有效，交换 A/B 角色后合同相同。当前用 QQ/微信做第一组复现回归；日志只应在非目标 bundle/Scene 出现 `intersection-non-target-suppressed`，目标 context 仍出现 `intersection-portrait sceneMatched=1`。

### D0.U `0.8.8-67` 即时跨 App 唤醒、最终键盘 frame 与顶边输入优先

- **状态**：源码与唯一候选已冻结。完整 43 阶段 `./tests/run.sh`、Launcher/manual-close、通知/键盘源码守卫、`git diff --check`、RootHide arm64e final 构建、control/架构/minos/UUID、6 份 payload plist 和禁止主题字符串核对均通过；待用户安装与真机验收。
- **实时证据**：目标设备为 `0.8.8-66 / iPhone16,1 / iOS 17.1.1`。原始 syslog `/private/tmp/meiflow-live-66-20260818.hQUCa5/idevicesyslog-live.txt` 从 `2026-08-18 10:12:55` 采集至 `10:26:37`，`754488690` bytes；用户视频 `f692a5769fa12366723ac7701bef1e3d.mp4` 为 `4.46s / 592×1280 / 30fps`。本轮没有 SpringBoard/MeiFlow crash；`10:15:24` 的 ReportCrash 为系统 extension non-actionable 报告。
- **跨 App 即时唤醒根因与合同**：微信关闭后 QQ 三次 intent 在 `10:14:17.740/19.598/20.922` 均立即 captured，但旧微信直到 `10:14:23.252 closed-keepalive-owner-indeterminate` 才释放 router；QQ 随后 `23.254 drained/25.288 committed`。QQ→抖音同样为 `28.633/30.381/31.848 captured -> 33.967 old close -> 33.969 drain -> 37.952 commit`。67 仅对 exact `manual-close-superseded-by-launcher` 增加 fast terminal：旧 Presenter 已成功释放、输入已撤销且 preservedSession identity 相同后，立即保留后台 task、关闭/修复 Floating lease并复用 `closed-keepalive` 终态释放 router；普通 close、同 bundle park restore、全屏/锁屏及其他 owner poll 不变。
- **最终键盘 frame 根因与合同**：抖音 exact state generation=32 正常，但只在 `10:14:51.378` 发布 `visible=1 height=77.333`，carrier 以 transient 正确 defer；`10:14:52.059` App intersection 已从 `0` 变为 `241`，却没有第二个 visible frame，收起时才报告真实高度 `318.667`。67 保留 `96pt` 正式门与 source normalization，新增全局 `UIKeyboardDidShowNotification`、`UIKeyboardDidChangeFrameNotification` 到同一 exact frame publisher；不降低门槛、不轮询、不做抖音特判。
- **顶边输入优先根因与合同**：日志中小窗 `overlayLevel=25.01`、carrier `windowLevel=45`，且只读对比证明 carrier 的 originalWindow 与当前 overlay 是同一窗口对象（文档不记录私有 token）；数字层级已高但重叠中央触摸没有 carrier 事件，只有未覆盖区在 `10:15:22.020/27.656/35.996` 出现 `top-drag-ended`。67 让 carrier 以屏幕坐标暴露现有精确 top region；所有 `MFPassThroughWindow` 在自身内容 hit-test 前查询，命中时只对该点返回 nil，并记录 `priority-pass-through`。键盘未挂载或区域外的所有小窗输入保持原逻辑，不增加第二套几何、不提高窗口级别。
- **冻结代码提交**：`ca15f8de233813db9b817f6d40b2c7be7c2f5ad8`，tag=`meiflow-0.8.8-67-code`。最终候选从该干净提交以 `./build.sh FINALPACKAGE=1 PACKAGE_VERSION=0.8.8-67` 重建；后续只追加候选/设备 metadata 文档，不改变 payload 源码。
- **`0.8.8-67` 候选身份**：`packages/com.xcode.meiflow_0.8.8-67_iphoneos-arm64e.deb`，`594274` bytes，构建时间 `2026-08-18 10:40:07 +0800`，SHA-256=`cef8d73bffe615b21b0a02145cb71d75d20861317e7648e53e9d00a699393681`。主 payload UUID=`824B58CE-FB38-340A-87D6-D57DEF6A8F3C`，Prefs UUID=`27E46379-7F9C-39FC-8EAF-375D801DC58C`；两者均为 `arm64e / minos 17.1 / SDK 26.2`。control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-67`、Architecture=`iphoneos-arm64e`、Installed-Size=`1896`，固件依赖 `>=17.1.1 && <17.1.2`。独立展开目录 `/private/tmp/meiflow-67-verify.mZCSAb` 已核对 fast-close、`priority-pass-through`、非目标 suppression、raw/normalized source 日志与 6 份 plist；包内不存在强制键盘主题字符串。
- **67 最小真机验收**：A）关闭 A 后第一次角手势选择 B，日志应直接出现 A presenter release/`ownerObservationBlockingRouter=0` 后 drain B，不再出现 5 秒 `closed-keepalive-owner-indeterminate`；B）抖音等先报短 frame 的 App 随后通过 DidShow/DidChange 补出 `visible=1` 正式 frame并 mounted，底排完整；C）键盘顶边左右及与任意小窗重叠的中央位置都出现 `priority-pass-through -> top-drag-ended`，顶边之外小窗仍能点击/滚动；D）66 的非目标 context intersection suppression 和既有锁屏/双窗/全屏合同不回归。

### D0.V `0.8.8-68` 三态关闭即时重开与键盘单一优先级

- **状态**：源码与候选身份已冻结，用户已安装并完成实时日志复现。固定 crop和 exact keyboard dismiss路径生效，但中央 shell proxy与 App Scene后台生命周期失败，68 已由 69 接替；本节包身份仅保留审计，不能再标记为待安装或当前候选。
- **67 真机校正**：`/private/tmp/meiflow-live-67-keyboard-20260818.MNfzR8/idevicesyslog-live.txt` 为 `257833362` bytes。抖音通过 DidShow/DidChange 成功从 `79.333pt` transient 补到 `320.333pt` 正式 frame并 mounted，但 `320.333×0.9135≈292.6pt` 进入 `231pt` viewport 后裁掉底部约 `61.6pt`；微信 `278.333pt` 只裁安全空白。中央重叠测试全程 `priority-pass-through=0`、`top-drag-ended=3`，证明 UIWindow hit-test 方案未进入真实 Hosted Scene 输入路径。Lightweight parked close supersede 已达 `6–25ms` drain，但 `mini-up-close` 仍走 `5.27s` owner poll；另一次旧窗口已 fast close 后，retained 微信误判 WorkspaceFull，出现 `home-underlay-owner-release-timeout` 并让 drain→commit 达 `9.26s`。
- **固定原生键盘合同**：`MFKeyboardCarrierNormalizedSourceFrame` 不再使用 `max(raw,reference)`，任何已通过 `96pt` 正式门的 portrait system keyboard 都截取物理底部统一 `278.333pt@393×852` 原生 slice；低 raw 扩展、高 raw 截去 App/accessory 顶部，外层 `359×231pt`、全局 center/scale 和宽度等比适配不变。纯 C 同时覆盖 raw=`200/278.333/300/320.333` 与 2×屏幕。
- **单一键盘拖动优先合同**：删除已被真机否定的 `MFPassThroughWindow.hitTest` 查询。每个 shell root 挂一个默认拒绝的 `keyboardPriorityDragGesture`；只有 carrier mounted 且触点命中同一屏幕级 top region 才准入，并让 shell top/bottom/双 resize pan 等待其失败。未覆盖区由 carrier pan、重叠区由 shell proxy pan进入同一 `applyCarrierTopDragState`，carrier 独占 center/clamp/persist，日志以 `inputRoute=carrier-window/shell-overlap-proxy` 区分入口。
- **移动小窗关闭键盘合同**：当触点不在键盘 top region而进入 Lightweight top、Mini system drag 或 EdgeHidden drag 时，Presenter 通过无 payload Darwin 请求关闭当前 active keyboard target。每个 App 先刷新已有 keyboard state，只有 exact bundle+`UIWindowScene._scene.identifier` 匹配的 Scene 执行 `endEditing:YES`；非目标 App、身份不完整状态和键盘优先拖动不受影响。没有扩展 keyboard state schema，没有 App 特判。
- **三态/同异 bundle 即时重开合同**：所有 `beginKeepAliveClose` 设置 `keepAliveCloseInFlight`；关闭期间任何 Launcher intent（当前 bundle 或其他 bundle）设置同一 `keepAliveCloseSupersededByLauncher`。Presenter 释放前绝不解锁；释放后 begin completion 或下一次 poll 都进入同一个 `finishLauncherSupersededKeepAliveClose`，覆盖 Lightweight、Mini、EdgeHidden 的所有 keepalive close，不再按 close reason 或形态分支。没有新 intent 的普通 close 继续原 owner poll。
- **retained exact hot restore 合同**：root-retained session 与 fresh scene/handle/process 全等时归类为 `retained-background-exact`，以 owner None 的 SurfaceLease 直接进入 `exactSceneOnly=YES` hot restore，不再误进 Home owner poll。只有非 router transition 的外部 front-display/Workspace `will-handle` 才撤销 retained provenance，确保用户真正全屏启动后仍按 WorkspaceFull 合同处理。成功 staging 同时清除 worker/root retained entry；失败 exact transfer 继续保留原 task供重试。
- **冻结代码提交**：`8d6482f94d8dbdb999f37969791caa7f9350553c`，tag=`meiflow-0.8.8-68-code`。最终候选从该干净提交以 `./build.sh FINALPACKAGE=1 PACKAGE_VERSION=0.8.8-68` 重建；后续只追加候选/设备 metadata 文档，不改变 payload 源码。
- **`0.8.8-68` 候选身份**：`packages/com.xcode.meiflow_0.8.8-68_iphoneos-arm64e.deb`，`596978` bytes，构建时间 `2026-08-18 11:19:16 +0800`，SHA-256=`01eaf1bc45ff4eea69b1e888634df3fb6d50c497fac148e41f43296b9af264c0`。主 payload UUID=`18907F07-3C6B-39AB-8FFA-4CE609221B3A`，Prefs UUID=`47325881-B428-371C-8837-3AF28429CE43`；两者均为 `arm64e / minos 17.1 / SDK 26.2`。control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-68`、Architecture=`iphoneos-arm64e`、Installed-Size=`1912`，固件依赖 `>=17.1.1 && <17.1.2`。独立展开目录 `/private/tmp/meiflow-68-verify.3VsKwy` 已核对 retained hot restore、generic keepalive supersede、shell proxy、exact dismiss、非目标 suppression 与 6 份 plist；失败的 `priority-pass-through` 和强制键盘主题字符串均不存在。
- **68 原验收项（未全部通过）**：固定 crop与抖音键盘外观通过；中央 `inputRoute=shell-overlap-proxy`、关闭后 App Scene及时后台、无残留音频以及下一 App不误回全屏均失败。其余三态、双窗和 exact dismiss只作为 69 回归项继承，不能从局部成功外推整版通过。

### D0.W `0.8.8-69` App Scene 关闭确认与键盘顶层命中

- **状态**：源码与候选身份已冻结；用户随后手动安装并重载，设备 dpkg也确认 `0.8.8-69`。underlay/background owner gate没有消除 Lightweight 双击后的数秒音频残留，中央透明 shell sibling仍无法拖动键盘；69 已由 70 接替，不能再标记为待安装或当前候选。
- **68 真机证据**：原始日志 `/private/tmp/meiflow-live-68-20260818.JNvHcH/idevicesyslog-live.txt` 为 `303823478` bytes。微信 close→抖音轮次中旧 shell 在约 `24ms` 内 detach，但抖音仍需等待冷进程与首个 live surface，不能把这段全部归因于旧关闭。更关键的抖音 close→微信轮次为：抖音 `11:26:56.649` 双击、`.653` parked，微信 intent `11:26:59.270` captured，抖音 shell `.286` detach、微信 `.299` drain；此后抖音进程 foreground heartbeat 仍持续到 `11:27:04.214`，约 `04.725` 才 inactive，且用户同时确认抖音声音仍播放。微信随后在 `11:27:04.705` 以 `home-underlay-owner-release-timeout` 结束并呈现全屏。由此确认 68 把“Floating Presenter 已释放”错误当成“App Scene 已后台”，这会同时污染音频、retained provenance、下一 App owner 分类和打开时延。
- **统一关闭状态机**：Lightweight、Mini、EdgeHidden 仍由 Coordinator 的同一个 floating-state keepalive 分支进入关闭；`keepAliveCloseSupersededByLauncher` 只记录同/异 bundle 新意图，不能再成为 terminal 捷径。关闭先按 SessionRecord 的实际 underlay 请求返回桌面或原下层 App，再释放 Floating Presenter；Router 只在 exact Scene、handle、client process 全等且 `workspaceFullReleased=1` 连续两个样本后记录 `closed-keepalive`、发布 retained task并 drain latest intent。正常路径没有固定等待，只受真实系统后台 transition 完成时间约束。
- **未知状态 fail-closed**：5 秒有界 owner poll 到期仍不能证明后台时，终态改为 `closed-keepalive-owner-indeterminate-failed-closed`；同时清除 worker/root retained map和 workspace-retained session，明确 `exactSessionRetained=0/applicationTaskRetentionClaimed=0/retainedProvenancePublished=0`。后续请求必须重新读取真实 Workspace/Scene owner，禁止把仍可能前台播放的 Scene 作为 `retained-background-exact` 热恢复。该 fallback 保证不误判，但不宣称私有系统在异常状态下一定能于 5 秒内保留原任务。
- **键盘中央重叠根因与修复**：68 日志没有任何 `inputRoute=shell-overlap-proxy`，证明挂在 shell root 的 recognizer 没有取得 Hosted Scene 中央区域的 hit-test；它又被所有 shell pan 设为 failure dependency，反而会让小窗移动显得迟钝。69 在每个实际 shell root 最后添加一个完全透明的 `MFKeyboardPriorityInteractionView`：`pointInside:` 每次把触点转成屏幕坐标，只在全局 carrier 已 mounted 且命中其唯一 top region 时返回 YES；pan 直接挂在该最上层 sibling并复用 carrier 的 `applyCarrierTopDragState`。区域外返回 NO，不建立全局 failure dependency；普通 shell gesture 也在同一区域主动拒绝，防止双事务。没有复制键盘几何、提高 window level或增加 App 特判。
- **冻结代码提交**：`ef0247f8033d7871e8a7eab440a25f992eaf3578`，tag=`meiflow-0.8.8-69-code`。最终候选从该干净提交以 `./build.sh FINALPACKAGE=1 PACKAGE_VERSION=0.8.8-69` 重建；后续文档提交不改变 payload 源码。
- **`0.8.8-69` 候选身份**：`packages/com.xcode.meiflow_0.8.8-69_iphoneos-arm64e.deb`，`597560` bytes，构建时间 `2026-08-18 11:53:32 +0800`，SHA-256=`cb51e52fc921a3d4b778fdd0e1ce01a0d041d5ec373c60c1a6fcfb44d107c1fa`。主 payload UUID=`C4D96B34-7235-366F-9BCC-A81485F1153A`，Prefs UUID=`6E5BAD3B-3B32-3197-95FB-709F2476B2D2`；两者均为 `arm64e / minos 17.1 / SDK 26.2`。control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-69`、Architecture=`iphoneos-arm64e`、Installed-Size=`1912`，固件依赖 `>=17.1.1 && <17.1.2`。独立展开目录 `/private/tmp/meiflow-69-verify.0xoykn` 已核对 6 份 plist、签名可读、`MFKeyboardPriorityInteractionView/shell-overlap-proxy/close-underlay-restoration-requested/ownerObservationCompletedBeforeRouterUnlock/closed-keepalive-owner-indeterminate-failed-closed/retained-background-exact/exact dismiss`，且旧 `priority-pass-through/finishLauncherSupersededKeepAliveClose` 不存在。
- **69 真机结论**：失败并非 underlay请求太晚，而是 61 留下的 `manualCloseParked` 在 Lightweight manual-control时先隐藏 UI并完整保留前台 Scene/Presenter/SurfaceLease五秒，真正 keepalive close尚未开始；Mini/EdgeHidden又没有该分支，三态关闭语义本来就不一致。键盘方面，Hosted Scene覆盖区仍不把触摸交给 shell local sibling，`MFKeyboardPriorityInteractionView`没有改变事件 owner。两条假设均被代码与设备现象否定。

### D0.X `0.8.8-70` 三态立即关闭与主显示级键盘拖动

- **状态**：源码、测试与候选身份已冻结，尚未上传、安装、重载或完成目标设备验收。当前设备仍是 69；70 由用户手动部署后再采集实时时序。
- **TrollOpen 1.3.7 本机对照**：手机已安装但保持禁用的 `com.charlieleung.trollopenjb 1.3.7`。只读导出目录 `/private/tmp/trollopen-1.3.7-analysis.mVTIQq`；arm64e UUID为 TrollOpenJB=`DD69FD21-52A6-3BB5-99EB-38D45A07CC3A`、TrollOpenKeyboard=`9C829E0F-EB5B-3DBE-BE54-71613F1F864C`。二进制明确分离 `CloseKeepAlive/CloseTerminate`、`shouldTerminateProcessOnClose`与 `internal-close-preserve-scene`；内部 close在 teardown时设置 Scene `foreground=NO/backgrounded=YES`，并维护 `SBSceneLayoutWorkspaceTransaction` 的 `backgroundingAppSceneEntities/scenesToBackground`。设置文案也明确“点击关闭窗口；长按关闭后台”。这证明“保留 Scene”和“立即进入后台”可以同时成立，不需要保留一个可见性为零的前台 Presenter。
- **GitHub 交叉证据**：LiveContainer当前多任务实现与研究说明 Hosted Scene键盘输入由 `_UISceneHostingEventDeferringExtension`、SpringBoard keyboard focus visibility graph和 RunningBoard visibility endowment共同仲裁；普通 `UIWindow`/subview层级不能定义跨 Scene事件 owner。源码快照为 `LiveContainer/LiveContainer@bbd398fb51e6a9ab71ce6e38f890f45f9c5073c8`，只作架构交叉验证，不复制其 iOS 18+/容器专用 ABI。
- **三态立即关闭合同**：删除 `MFManualCloseParkGraceSeconds`、`manualCloseParked`、park/restore Presenter协议、Coordinator子状态和 Router parked-intent重放。Lightweight、Mini、EdgeHidden现在全部在 close手势提交时直接执行同一链：`stopProtectingSession -> request underlay Workspace -> closePreservingApplicationTask -> exact background owner samples -> retained publish/drain`。同 App重开只允许使用成功后台确认后的 `retained-background-exact` hot restore；不再用“隐藏前台窗口”换取零延迟。报告新增 `close-immediate-transaction-started/manualClosePolicy=immediate-scene-background/legacyParkDelaySeconds=0`和 Home completion事件，owner采样提高到每 `250ms` 一次。
- **键盘唯一输入 owner**：删除 Carrier本地 top pan、69 的 `MFKeyboardPriorityInteractionView/shell-overlap-proxy`及所有 window-level顶边代理。新增 `MFKeyboardCarrierSystemPanGestureRecognizer`，通过项目已由 Mini使用的 `_UISystemGestureManager addGestureRecognizer:toDisplayWithIdentity:` 注册到主显示层；它从真实 `UITouch.window`转换物理屏坐标，只在 Carrier唯一 top region准入，直接进入 Carrier唯一 move/clamp/persist事务，日志为 `system-top-touch-latched`与 `inputRoute=system-display-keyboard-top`。Carrier window只保留真实键盘内容和双底角 resize hit-test；普通 shell gesture及 Mini系统手势在同一 top region明确 yield。
- **冻结代码提交**：`2b9df5a88a9fa98dadea0580abbaa055be42e0f4`，tag=`meiflow-0.8.8-70-code`。完整 `./tests/run.sh`、`MFImmediateCloseSourceTests`、通知键盘/Launcher源码守卫、`git diff --check`及 RootHide final编译通过。
- **`0.8.8-70` 候选身份**：`packages/com.xcode.meiflow_0.8.8-70_iphoneos-arm64e.deb`，`595008` bytes，构建时间 `2026-08-18 12:46:05 +0800`，SHA-256=`cc4acdc48ea0eea1c73cbf708ecf8947719af81890141608b4a0d1f43f4f6255`。主/Prefs UUID分别为 `1E36D884-EB33-33AB-BA90-406FD48E7BA7`、`50576A4E-1299-3C68-842C-BA57C3847E13`；两者均为 `arm64e / minos 17.1 / SDK 26.2`。control Version=`0.8.8-70`、Installed-Size=`1896`、固件依赖 `>=17.1.1 && <17.1.2`。独立展开目录 `/private/tmp/meiflow-70-verify.GQwyhm` 已核对6份 plist、所需新合同存在，旧 parked/shell proxy合同不存在。
- **70 最小真机验收**：A）抖音 Lightweight有声播放时双击关闭，UI消失后声音必须立即停止；日志不得出现任何 park/grace事件，必须直接出现 `close-immediate-transaction-started -> close-underlay-restoration-requested/completed -> owner samples`。B）Lightweight、Mini、侧边分别关闭，三种形态均按同一链进入后台；立即打开原 App或其他 App不得误回全屏。C）键盘顶边左/中/右、与任意小窗重叠/不重叠六个触点都必须出现 `system-top-touch-latched`和 `top-drag-ended inputRoute=system-display-keyboard-top`；`acceptedTouchCount`增长，shell与Mini不移动。D）键盘 top region外拖动小窗仍执行 exact keyboard dismiss并继续移动。E）锁屏双角色、全屏 handoff、AppSwitcher和通知精确会话不回归。

### D0.Y `0.8.8-71` 主显示手势延迟注册 / Safe Mode 修复

- **70 启动崩溃证据**：用户手动安装并重载后立即进入 Safe Mode，未进入任何小窗业务操作。两份 crash `/private/tmp/meiflow-70-crash.B5Ho2W/SpringBoard-2026-08-18-125534.ips` 与 `...125553.ips` 均为 `EXC_BREAKPOINT/SIGTRAP`；后者 PID=`21503`、主线程栈精确闭合 `MeiFlow MFRegisterSystemGlobalGestureRecognizer -> MFMainDisplayIdentity -> +[SBSceneManagerCoordinator mainDisplaySceneManager] -> -[SBMainDisplaySceneManager init...] -> SBFaceContactExpectationManager assertion`，payload UUID=`1E36D884-EB33-33AB-BA90-406FD48E7BA7`与70一致。根因是Carrier `start`在dylib initializer期间主动创建主显示SceneManager，不是立即关闭重构或用户操作。
- **71 窄修复**：保留70全部三态立即关闭和系统显示键盘方案；`start`只建立本地 recognizer对象且保持disabled，不再读取main display identity。只有键盘state、正式frame和host到达并进入Carrier `reconcileForReason:`后，才调用`ensureSystemTopDragRegistration`；此时SpringBoard主显示manager已完成启动。源码守卫明确禁止`start`调用注册，并要求reconcile持有唯一调用点。
- **冻结代码与候选**：提交=`4a6ab96`、tag=`meiflow-0.8.8-71-code`。包`packages/com.xcode.meiflow_0.8.8-71_iphoneos-arm64e.deb`为`595016` bytes，构建时间`2026-08-18 12:58:17 +0800`，SHA-256=`22b6c511f1612185723016e05e48e82859ea2a1bd9ecdb3b758c737304513dc1`；主/Prefs UUID=`901666EC-5ACB-3488-AC31-BEDFD8194F5D`、`CAB16ABF-8238-3154-A1B3-38461363E784`，control Version=`0.8.8-71`、Installed-Size=`1896`，6份plist通过。完整测试、diff check和final build通过；用户已手动安装并重载，SpringBoard稳定且键盘顶边中央/左右拖动均命中系统显示 recognizer，键盘阶段按用户确认冻结。

### D0.Z `0.8.8-72` 系统 Scene 后台提交与关闭性能

- **71 性能证据**：视觉关闭并不慢：微信/抖音多个轮次从双击到 `shell stage=detached` 仅约 `19–63ms`。真正阻塞 Router 的是 `pollKeepAliveCloseForSession` 每 `50ms` 重新枚举 exact Scene/handle/process 和 lifecycle，最多 `100` 次；五个典型轮次均在约 `5.21–5.37s` 后以 `closed-keepalive-owner-indeterminate-failed-closed` 终结。关闭期间新的 Launcher intent 已立即 captured，但要等旧事务结束才能 drain。反例中真实后台确认成功后的同 App hot restore 仅约 `335–388ms`，证明二次启动主瓶颈也是旧关闭事务，而不是 Registry focus 或 Presenter attach。
- **根因**：旧 `preserveApplicationTaskWithCompletion:` 只 `deactivate/invalidate` Floating `_UIScenePresenter`，随后把 MeiFlow wrapper phase 本地写为 `Backgrounded`；它没有主动更新系统 FBScene 的 foreground/background settings。Service 因而只能请求 underlay 后被动轮询，希望系统碰巧完成后台切换。该本地 phase 不能作为系统 App 已后台、音频已停止或 retained provenance 可发布的证据。
- **72 系统后台合同**：三种形态继续共用 `beginKeepAliveCloseForCoordinator`。`stopProtectingSession -> underlay request` 后，Provider 在 exact Scene 上优先使用经 ABI 检查的 `mutableSettings + updateSettings:withTransitionContext:`，同设备兼容入口仅为 `updateSettingsWithBlock:`；mutable settings 保留 main display configuration并写入 `foreground=NO/backgrounded=YES`。调用成功必须回读两个值、保持同一 Scene identifier和同一 client process，才允许 session completion 成功。生产代码不加载或调用 TrollOpen；其禁用二进制只提供过历史候选，最终调用由当前 Provider自身 ABI检查和目标设备验证决定。
- **删除关闭轮询**：`pollKeepAliveCloseForSession` 的声明、实现、递归 `dispatch_after` 和 `100×50ms` 上限全部删除。Provider completion 返回后，Service只做一次 exact Scene/handle/process 与 `workspaceFullReleased`核对；成功发布 retained exact task并立即释放 Router。Provider ABI/settings提交被拒绝时先记录`scene-background stage=rejected`并进入既有不可恢复关闭终态；Provider已提交、但Service完整lifecycle仍不成立时记录`closed-keepalive-system-background-rejected-failed-closed`并清除worker/root provenance。两类失败均不伪造hot restore。启动首帧、全屏 handoff和 WorkspaceFull→Floating owner门禁没有删除，因为它们分别防止黑屏、双 owner和错误 Scene提交。
- **latest-wins 请求合并**：`pendingOpenRequests` 不再保留最多8个重复用户操作。关闭/切换期间只保留最新一个普通 open/focus/fullscreen-shrink请求；同 bundle的内部 interactive-replacement replay只更新其最新会话参数，不增加第二次回放；不同目标则最多保留一个内部重放加一个最新用户意图。通知请求不得覆盖已有用户或内部请求。71日志中 `13:07:08.414–12.588` 的多次微信 Mini点击在旧关闭结束后连续回放7次 `focused-existing` 的抖动路径因此被移除。
- **冻结代码与验证**：提交=`a2cd65a12bc4d25c93afb09d92b4225c292f77ef`，tag=`meiflow-0.8.8-72-code`。冻结提交上的 `./tests/run.sh` 全量通过，新增源码守卫反向禁止 keepalive recurring poll和8项 backlog；`git diff --check`、RootHide arm64e final编译通过。键盘、QuickReply、锁屏恢复、Mini层级和三态手势没有行为改动。
- **`0.8.8-72` 候选身份**：`packages/com.xcode.meiflow_0.8.8-72_iphoneos-arm64e.deb`，`597636` bytes，构建时间`2026-08-18 13:32:16 +0800`，SHA-256=`f0dd0fccabebadff6aa54ee5e35d37346c55f01a83570ad7f0063ee607c25a5b`。主/Prefs UUID=`93DC66D3-2B6E-3511-A0BB-DEF5862976FA`、`A943D7CA-B5B2-3B29-90D4-8150C5F25B48`；两者均为`arm64e / minos 17.1 / SDK 26.2`。control为Package=`com.xcode.meiflow`、Version=`0.8.8-72`、Architecture=`iphoneos-arm64e`、Installed-Size=`1912`，固件依赖`>=17.1.1 && <17.1.2`。只读展开目录`/private/tmp/meiflow-72-verify.DxtPpT`确认签名可读、新`scene-update-settings-*/request-coalesced/recurringOwnerPollUsed`合同存在，旧`pollKeepAliveCloseForSession/closed-keepalive-owner-indeterminate-failed-closed`字符串不存在。按用户本轮要求未上传、未安装、未重载。
- **72 真机验收矩阵**：A）分别关闭 Lightweight、Mini、EdgeHidden，必须出现 `scene-background stage=committed`，随后 `closed-keepalive`，不得出现递归 owner observation；有声抖音应在视觉关闭同期停止。B）关闭A后第一次底角选择B，B意图不得再等待5秒；连续点击只允许一条`request-coalesced latestWins=1`和一次最终open/focus。C）关闭A后立即重开A，应命中`retained-background-exact`且保持同一Scene/handle/process。D）双窗关闭interactive或mounted后另一窗角色/层级保持正确。E）全屏 handoff、全屏缩Mini、两轮锁屏恢复、AppSwitcher与通知精确会话保持71行为。静态/离线通过不等于上述真机性能与音频已通过。

### D0.AA `0.8.8-73` 稳定态诊断、报告与前台心跳合并

- **71/72 日志量化**：`/private/tmp/meiflow-live-70.QAURW3/idevicesyslog-meiflow.txt`约`325s`窗口内，ReportStore generation达到`1060`；8次`host-staged`会各启动最多`120×50ms`完整Scene/Surface/Shell生产采样。前台bridge共接受`589`次状态，其中至少`266`次抖音、`245`次微信、`52`次Sileo、`12`次QQ都是相同`active=yes/portrait/393×852`语义；旧Server仍逐次通知Launcher重新解析frontmost和orientation并打印日志。这些重复工作不改变owner、Surface或用户可见状态。
- **Surface timeline有界化**：保留打开阶段每`50ms`采样和最长`6s`失败证据；一旦`MFSmallWindowOpenTransactionStateCommitted`，下一次采样仍记录完整Scene/handle/readiness/binding/shell及`openTransactionState=committed`，随后立即停止，不再为了填满120项继续遍历SpringBoard私有对象。约`335–388ms`的hot restore通常从最多120次降至约8次；超过6s仍未提交的异常/冷路径保持原诊断上限。
- **非终态root报告合并**：worker非终态事件仍更新内存中的完整events/timeline，但root active-session index改为主线程`50ms`单飞窗口；窗口内后续事件只更新即将生成的最新状态，不重复构造快照和排队plist。`persistRootActiveSessionIndex`的显式稳定/终态调用继续立即执行，并递增generation取消任何旧延迟块，旧块不能覆盖新状态。Terminal worker report和history写入完全不合并。
- **Heartbeat语义去重**：App侧`NSTimer`仍每`1.0s`发送foreground sample，SpringBoard仍接受并更新最新`capturedAt/receivedAt`，Launcher在手势touch-down时读到的freshness合同不变。Server新增纯语义比较，仅当bundle、active、landscape、width或height变化时发布`MFBridgeForegroundStateDidChangeNotification`和日志；只变时间戳的heartbeat不再唤醒Launcher。方向变化、App切换和inactive仍立即通知。
- **冻结代码与验证**：提交=`98d6b678553da07427585f274ca887ea9fd0bbe4`，tag=`meiflow-0.8.8-73-code`。新增`MFPerformanceSourceTests`并加入全量入口；冻结提交上的`./tests/run.sh`、foreground纯函数测试、`git diff --check`和RootHide arm64e final编译全部通过。72 exact系统Scene后台、latest-wins打开、键盘、QuickReply、锁屏、三态手势、首帧与全屏owner门禁均未改。
- **`0.8.8-73` 候选身份**：`packages/com.xcode.meiflow_0.8.8-73_iphoneos-arm64e.deb`，`597752` bytes，构建时间`2026-08-18 13:48:38 +0800`，SHA-256=`509bfa7a57663f7b5a93e2a0175330f7c4bba536ecea4db226d409b5d1522bca`。主/Prefs UUID=`2FF54DB7-F7DA-3F88-89E1-4C1DC35E5E78`、`A32D706B-1DD4-36C9-8A2C-6374EBF77E7D`；均为`arm64e / minos 17.1 / SDK 26.2`。control为Version=`0.8.8-73`、Architecture=`iphoneos-arm64e`、Installed-Size=`1912`、firmware`>=17.1.1 && <17.1.2`。只读展开目录`/private/tmp/meiflow-73-verify.SAzmuC`确认adhoc签名、`surfaceTimelineStopsAtOpenCommit/rootActiveSessionIndexPersistScheduled`和72关闭合同存在，旧keepalive poll不存在。按用户当前流程未上传、安装或重载。
- **73 真机验收**：在72关闭/二次启动矩阵基础上，稳定小窗停留30秒时`bridge event=foreground-state`应只在bundle/activity/方向/尺寸变化时出现，而非每秒出现；一次hot open的production report应以最后一个`openTransactionState=committed`样本结束，样本数明显小于120；连续角色切换时ReportStore generation增长应明显低于71，同一稳定/终态仍能立即从设置页报告读取。性能下降只能以新日志/报告判断，不从静态结果外推。

### D0.AB `0.8.8-74` QQ/抖音会话 ABI 与通知结构诊断

- **状态**：74 已由用户手动安装、重载并完成 QQ/抖音全屏与 Lightweight 的列表→A→列表→B，以及 QQ 通知 A/B/A；页面 ABI 证据已经充分。抖音首条新通知在 schema 输出前触发 SpringBoard SIGSEGV/Safe Mode，74 已否定。75 已安装并完成抖音通知 A/B/A：无新 crash、SpringBoard PID不变，`threadIdentifier` 指纹满足A=X/B=Y/A=X。系统侧精确会话键已关闭取证，下一步只剩App侧只读getter与平台化实现。
- **目标设备与 App 精确基线**：iPhone16,1 / iOS 17.1.1（21B91）；QQ=`com.tencent.mqq / QQ / 9.3.35 / 9.3.35.609`，抖音=`com.ss.iphone.ugc.Aweme / Aweme / 39.9.0 / 399017`。App 内探针同时核对 bundle、process、short version 和 build，任一不符即 `host-rejected/failClosed=1`，不猜测相邻版本 ABI。
- **74 前真机基线**：`2026-08-18 14:03:42–14:08:52` 原始 syslog 位于 `/private/tmp/meiflow-qq-aweme-baseline.6kSFVW/idevicesyslog-raw.txt`，`378998227` bytes、SHA-256=`05941d2a48969ea82fe6a723725e9454d115b3aa47882e5222ad9fb8a2884846`；脱敏聚焦文件 `/private/tmp/meiflow-qq-aweme-baseline.6kSFVW/focused/qq-aweme-baseline-key.txt` 为 `13217` bytes、SHA-256=`81f2e6206dbd32b84e596eb951e10fe5d5cd50c60a218802ae9a1a3b173c2068`。原始文件只保留本机用于下一轮 ABI 对时，不上传、不写入会话值。
- **已确认入口事实**：QQ 通知于 `14:06:03.023` 打开正确 QQ Lightweight，但 `exactConversationRequested=0/exactConversationRouted=0`；抖音通知于 `14:08:13.015` 同样打开正确抖音 Lightweight，但两项仍为 0。QQ 通知 category=`reply`，抖音 DND type=`Direct-Message`、category=`check_detail`；同一会话的系统 thread identifier 稳定，但当前聚焦日志已脱敏，不能据此直接实现 App 内会话激活。
- **当前源码架构断点**：生产只在微信启动 `MFWeChatQuickReplyProbe`；`MFQuickReplyTransport` 是单 generation/nonce/snapshot/pending activation 状态；`MFQuickReplySpringBoardStore` 是单 `sessions-v2.plist` 且记录键仍为 `internalUsername`；`MFSmallWindowSessionContext` 只给微信挂 Dock；固定/黑名单偏好键未按平台命名；通知 exact activation 与 `MFSmallWindowService` 路径仍硬编码微信。因此下一步必须平台化描述符/transport/store/Dock/偏好与 activation connector，不能把 QQ/抖音强塞进微信单例状态。
- **第一阶段 App 诊断边界**：`MFPlatformConversationABIDiagnosticProbe` 只替换公共 `UIViewController viewDidAppear:` 的基类实现并先调用原实现；随后有界记录 controller class chain、navigation stack、tab/window/scene class，以及最多 `128` 个 view node/深度 `6` 内可见 `UITableView/UICollectionView`、dataSource/delegate/cell class。候选类和实际可见相关类只枚举 selector、type encoding、argument count、实现 image/offset；每类最多 `80` 个相关方法、最多 `160` 次 page observation。不得调用 App 私有 selector，不读取 identity/nickname/avatar/message，不改 navigation、Dock、store 或 transport。
- **第一阶段通知诊断边界**：SpringBoard 对 QQ/抖音 bulletin 与 banner 复用既有有界对象图遍历器，但 matcher 固定为 nil；只记录路径、类型、字符串长度、URL 组成计数，并补充 `threadIdentifier/targetContentIdentifier/categoryIdentifier` 的结构存在性。不得记录字段值、昵称、正文，不产生 opaque handle，不写 store，不执行系统 notification action，也不把结构存在写成精确会话已路由。
- **静态候选范围**：QQ 首轮关注 `AIOBaseChatViewController/AIOC2CChatViewController/C2CAIOChatViewController`、`QQRecentSession/QQRecentContactInfo`、`NTKernelAdapter.RecentContactService/KernelMsgService` 与头像候选；抖音关注 `AWEIMMessageTab*`、`AWEIMChatList*`、`AWEIMConversation*`、`AWEIMMessageListEnterChat*`、`AWEIMAvatar*` 与 unread service。它们来自目标二进制静态元数据，只是待真机确认的候选名，不是可调用合同。
- **冻结代码与验证**：提交=`16f0a8c97d47909f965ce618c75cab03431371e5`，tag=`meiflow-0.8.8-74-code`。新增 `MFPlatformConversationABIDiagnosticSourceTests` 并纳入 `tests/run.sh`；完整测试、`git diff --check`、arm64e final 编译通过。源码守卫反向禁止 App 探针中的 `objc_msgSend/performSelector/KVC/ivar`、QuickReply transport/store/Dock、导航动作和内容字段读取；微信、键盘、小窗关闭与 73 性能路径不改。
- **`0.8.8-74` 候选身份与安装核对**：`packages/com.xcode.meiflow_0.8.8-74_iphoneos-arm64e.deb`，`603414` bytes，构建时间=`2026-08-18 14:34:05 +0800`，SHA-256=`1e301816b16fb81dcc15951e85b4b09439c6632fffb7d7747155181697a94212`。主/Prefs UUID=`A66D3D8F-9D0A-31E0-A9A8-7238F9678193`、`DD5FEDC7-75CD-376E-87FF-2020CDE8733F`；均为 `arm64e / minos 17.1 / SDK 26.2`。control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-74`、Architecture=`iphoneos-arm64e`、Installed-Size=`1944`、firmware `>=17.1.1 && <17.1.2`。用户安装重载后，设备 `dpkg=0.8.8-74`、实际 dylib UUID 与主 UUID 一致，SpringBoard 初始 PID=`24046`。
- **74 最小真机矩阵**：QQ 与抖音分别执行：A）全屏从会话列表进入 A、返回列表、进入 B；B）Lightweight 重复同一序列；C）保持 App 进程存活，从两条不同会话通知各下滑一次；D）至少一条同会话重复通知用于比对 thread 结构稳定性。每个动作记录时间，不发送测试文本给探针、不导出通知正文。成功标准只是得到可对时的页面/list class 与方法 ABI、bulletin/banner schema；若仍不足，下一包才允许增加一个经过 74 证据锁定的只读 getter，不能在 74 上直接实现生产激活。
- **74 页面 ABI 结论**：QQ 全屏/Lightweight 都稳定落在 `QQRecentController` 列表与 `C2CAIOChatViewController`/`GroupAIOChat.GroupAIOChatViewController` 会话页，可见数据层包括 `NTMsgList.*SessionCell`、`AIOChatTableViewDataSourceViewModel` 与 `NTKernelAdapter.RecentContactService`；后者的 `jumpToSpecifyRecentContactWithContact:jumpType:callback:` 为 `v36@0:8@16i24@?28`。抖音列表稳定落在 `AWEIMMessageTabRootViewController/AWEIMMessageTabViewController/AWEIMChatListViewController`，会话页为 `AWEIMMessageBaseViewController + AWEIMMessageListViewController`；二者和 `AWEIMConversationContext` 都有 object-return、2-argument 的 `conversation/context/currentConversation/routerParams/messageListVC/messageDataController` getter 元数据。两平台 A/B 与全屏/Lightweight 均重复出现同一结构，因此75不再运行页面 observer。
- **74 QQ 通知结果**：QQ 三轮 bulletin/banner schema 和 Lightweight admission 均完成，无 crash；`exactConversationRequested=0/exactConversationRouted=0` 保持原值。QQ 通知结构已足够，不在75重复输出。
- **74 抖音 Safe Mode 根因**：抖音通知扩展于 `14:47:48.245` 启动，SpringBoard PID 24046 在 `14:47:49.200` 以 `EXC_BAD_ACCESS/KERN_INVALID_ADDRESS 0x10/SIGSEGV` 退出并由 PID 24139 重启。Crash `/private/tmp/meiflow-08874-live.kSiULt/crash/SpringBoard-2026-08-18-144753.ips` 为 `58106` bytes、SHA-256=`1746cc8d6856a51f23ac1ae68cb5a78458e39470bd62a94c87a7001ae1007b43`，faulting queue=`com.apple.bulletinboard.bbserverqueue`，栈精确为 `BBServer publish -> 74 bulletin hook -> MFNotificationLogPlatformSchema -> MFWeChatNotificationIdentityDiagnostic +1256 -> nil block`。代码对应首次匹配保护了 `matcher==nil`，但 percent-decoded 分支又无条件执行 `matcher(decoded)`；QQ候选未触发decode，抖音首条编码候选触发。实时日志 `/private/tmp/meiflow-08874-live.kSiULt/qq-aweme-springboard-live.txt` 为 `175046660` bytes、SHA-256=`7418bf8956cc356196c4aeedfad5c0769a12b45a40181e169176214b3e318a07`；设备 logarchive tar 为 `306923520` bytes、SHA-256=`8deb395d6350577980e3bc43770f14df663148350c0ca45ce41a083b554ad58f`。
- **75 窄修复与通知指纹**：candidate计数完成后，`matcher==nil` 立即返回，percent decode只允许在真实matcher存在时执行；新增“nil matcher + percent-encoded Aweme URL”可执行回归。抖音 schema 对 `threadIdentifier/targetContentIdentifier/conversationID/sessionID/chatID/username/fromUser/identifier/launchURL` 等身份形路径最多输出24条 `{path,length,URLComponent,fingerprint}`；fingerprint为SpringBoard进程启动时随机32-byte key的HMAC-SHA256前12 bytes，scope=`springboard-process-ephemeral-hmac`，不持久化key、不输出原值。它只用于同一SpringBoard进程内比较A/B/A，不是生产身份或opaque handle。
- **75 运行面收窄**：74 的 `MFPlatformConversationABIDiagnosticProbe` 源码保留作审计，但已从 `Tweak.xm` 启动和 Makefile 编译列表移除；QQ schema也停止。75新增运行逻辑只在 `com.ss.iphone.ugc.Aweme` bulletin/banner执行有界schema+fingerprint，不写store/Dock、不执行notification action、不改变精确路由。
- **`0.8.8-75` 候选身份**：冻结代码=`3f48ad06ec9ac8a1c4117f23d4ca0032ba815a97`、tag=`meiflow-0.8.8-75-code`。包 `packages/com.xcode.meiflow_0.8.8-75_iphoneos-arm64e.deb` 为 `598070` bytes，构建时间=`2026-08-18 15:01:10 +0800`，SHA-256=`91c381297bd6977968aacb0e3a09cdf224d5f7dccb3c7b9a93e04492a41a6ff9`。主/Prefs UUID=`D65F88B1-7BE7-3A6D-9881-B0C81889AD26`、`8A29B1A3-138D-30C9-AF9F-1087BBB3DAC0`；均为 `arm64e/minos 17.1/SDK 26.2`。control=`0.8.8-75/iphoneos-arm64e/Installed-Size 1912/firmware >=17.1.1 && <17.1.2`。完整测试、nil matcher/fingerprint单测、源码护栏、final build与验包通过；包内存在75指纹合同，不存在页面probe类/启动日志/QQ或抖音App版本门字符串。未上传、安装或重载。
- **75 真机结案**：设备 `dpkg=0.8.8-75`、实际主dylib UUID=`D65F88B1-7BE7-3A6D-9881-B0C81889AD26`，SpringBoard从三条通知前到结束始终为PID=`25059/state=running`；crash终检最新仍为74的`14:47:53`报告，没有75新报告。第一轮日志 `/private/tmp/meiflow-08875-douyin-notification/springboard-meiflow-live.txt` 为 `83812` bytes、SHA-256=`3463f8200ebee4fb5bfafab91280ebf358bda1d277023ebab929540112d588a1`，捕获A/B的`notificationRequest.threadIdentifier`长度均为22、指纹分别为`19d9a2b7a2531e8a54ea97c7`与`68925760666ed16d37db2afb`。补充A日志 `/private/tmp/meiflow-08875-douyin-notification/springboard-meiflow-repeat-a.txt` 为 `14284` bytes、SHA-256=`2b1670d42e7105995224c498a798cfa4cf7c466acfe6e9dff8e284b69ccf790f`，第三条A重新得到`19d9a2b7a2531e8a54ea97c7`。三轮category/defaultAction指纹恒定，publisher/record/bulletin ID逐条变化；因此只有`NCNotificationRequest.threadIdentifier`同时满足会话稳定与跨会话区分，系统侧抖音通知身份取证结案。
- **下一只读getter**：74 已证明 `AWEIMMessageListViewController -msg_conversationID` 为`@16@0:8`、AwemeCore offset=`513169468`，`-msg_conversationShortID`为`@16@0:8`、offset=`513169540`，同类还有`conversation/currentConversation/conversationContext`；优先只读调用前两项并比较类型/长度，不读取昵称或正文。若conversationID与系统thread均为22字符，下一阶段再通过受保护诊断通道在SpringBoard内做exact equality，不把原值写日志。QQ则先从已知`AIOChatContext`与RecentContact链确认当前chat context getter，不能直接调用导航selector。

### D0.AC `0.8.8-76` 抖音 getter exact equality / QQ AIO context 元数据

- **状态**：用户已安装重载并完成矩阵；设备UUID一致、SpringBoard PID=`25286`全程不变且无新crash。QQ current context getter和抖音getter返回类型已取得，但跨进程fingerprint因libSandy profile apply竞争未就绪，且“禁止下滑”使系统只输出bulletin而没有包含threadIdentifier的banner。76取得有效中间证据，但不能把抖音exact equality写成完成。
- **共享匿名比较scope**：SpringBoard启动时生成随机32-byte HMAC key和UUID scope，只存在当前进程内。QQ/抖音exact App通过既有`com.xcode.meiflow.ipc`与libSandy `MeiFlow` profile提交自身bundle/process/version/build，四项精确匹配才取得本次内存key；请求/响应最大4KiB。key不写日志、不落盘，App与SpringBoard只输出同一HMAC-SHA256前12 bytes。重载后scope失效，因此同一轮通知与App getter比较期间禁止`sbreload`。
- **抖音只读getter**：只在exact `AWEIMMessageListViewController` 已附着window后120ms执行；`msg_conversationID`必须direct owner、types=`@16@0:8`、args=2、image=`AwemeCore`、offset=`513169468`，`msg_conversationShortID`必须同合同且offset=`513169540`。任一门失败不调用。调用结果只记录getter是否执行/异常、返回class、是否NSString、长度、匿名fingerprint和两getter是否相等；最多12次，不记录原值、昵称、正文，不改navigation/store/Dock。
- **QQ metadata**：只在exact `C2CAIOChatViewController`与`GroupAIOChat.GroupAIOChatViewController`各首次出现时，沿最多10层superclass及`AIOChatParameter.AIOChatContext`枚举direct method/property metadata，筛选chat/aio/context/parameter/peer/uid/uin/contact/session/info，单controller最多160行。QQ本轮不调用任何私有getter，不调用`jumpToSpecifyRecentContact...`，目标是一次锁定current AIO context getter后直接进入生产connector实现。
- **通知侧**：75的安全schema继续保留并重新覆盖QQ；QQ/抖音 `threadIdentifier` 与App getter使用同一SpringBoard scope。category/defaultAction/bulletin实例ID仍只作排除证据，不写store或执行notification action。
- **冻结代码与验证**：提交=`2efe648370b62e1421e3266050b53292911cfd6a`，tag=`meiflow-0.8.8-76-code`。新增`MFPlatformConversationGetterDiagnosticSourceTests`并加入`tests/run.sh`；完整测试、`git diff --check`与arm64e final编译通过。源码守卫禁止getter probe中的`objc_msgSend/KVC/ivar/NSInvocation`、QQ jump、UIKit navigation、QuickReply store/Dock和原始identity日志。
- **`0.8.8-76` 候选身份**：`packages/com.xcode.meiflow_0.8.8-76_iphoneos-arm64e.deb`，`603646` bytes，构建时间=`2026-08-18 15:35:20 +0800`，SHA-256=`3e80583d599b7075b6d8da4260bc2f23dec0a2a0c99a6a59ee95712b0ddee831`。主/Prefs UUID=`CE1D5E78-0C22-3E6D-B60D-07F58E1BF55D`、`A5CD748B-0D52-3621-9878-67182B58FF52`；均为`arm64e/minos 17.1/SDK 26.2`。control=`0.8.8-76/iphoneos-arm64e/Installed-Size 1928/firmware >=17.1.1 && <17.1.2`。展开目录`/private/tmp/meiflow-08876-inspect.IFKsuT`确认getter/key/schema字符串存在、74全量page probe字符串不存在。
- **76 状态原则**：所有通知都在Home桌面、目标App不在前台且没有小窗时产生，这是系统bulletin/banner最稳定的入口；App全屏只用于手动进入通知对应会话并触发getter；不在App全屏或小窗内部等待通知，因为前台App可能吞掉系统banner。抖音最后补一次Lightweight进入同一A会话验证getter fingerprint与全屏一致；QQ小窗不重复，因为74已证明全屏/Lightweight controller相同且76 metadata每类只输出一次。
- **76 真机顺序**：安装重载后先从Switcher彻底关闭QQ/抖音，确保新进程注入76；日志开启后，①桌面收抖音A通知→图标全屏进入A；②桌面收抖音B通知→全屏进入B；③桌面再收抖音A通知→底角打开Lightweight并手动进入A；④桌面收QQ C2C A通知→全屏进入C2C A；⑤桌面收QQ群G通知→全屏进入群G。通知不点击、不下滑；App会话从自身列表手动进入。全程不重载SpringBoard。完成后若抖音thread与某getter满足X/Y/X exact equality、QQ得到current context getter owner/types/image/offset，即结束诊断并进入平台化与两个connector开发。
- **76 真机证据**：聚焦日志 `/private/tmp/meiflow-08876-getter-live/springboard-qq-aweme-meiflow.txt` 为 `193925` bytes、SHA-256=`7cb54e43a368c8de0ea269df77b10bf7399ca37f0e28aa8098daad0c46162bf6`。抖音 `msg_conversationID` exact合同成立并返回`__NSCFString`、长度33；`msg_conversationShortID` exact合同成立并返回`__NSCFNumber`，所以旧字符串-only处理将其标为bounded=0。QQ C2C/群聊共同父类`NTAIOChat.NTAIOChatViewController`直接提供`getAIOChatContext`，types=`@16@0:8`、args=2、image=`QQ`、offset=`134031840`；这已唯一锁定current context入口。无getter异常、无App/SpringBoard crash。
- **76 诊断时序失败**：Tweak先启动keyboard client并异步进入`MFBridgeEnsureClientProfileApplied`；getter probe随即发起一次性key准备，看到`MFBridgeClientProfileApplying=YES`便返回NO，没有重试。随后libsandy实际`result=0`，但probe已固定`fingerprintReady=0`。此外`threadIdentifier`只在`handleBannerTransitionForRequestPresenter`的`NCNotificationRequest`图中；单纯BBServer bulletin没有该字段。75曾取得banner是因为真实发生了通知下滑，76按文档禁止下滑，所以无法产生thread fingerprint。这两点都是诊断设计问题，不归因于用户操作或App行为。
- **最小后续边界**：若继续单独诊断，只需让fingerprint key准备在profile apply完成后有界重试，并把ShortID NSNumber转换为内存十进制字符串后HMAC；通知必须在桌面出现后执行下滑transition，再在已打开的Lightweight中手动进入对应会话。QQ无需再扫controller，只需exact调用`getAIOChatContext`并优先枚举返回的`AIOChatContext`直接peer/chatInfo getter。不得重复完整A/B/fullscreen矩阵。

### D0.AD `0.8.8-77` 最终原生点击/下滑绑定验证

- **状态**：源码已冻结，完整测试、RootHide arm64e final构建和独立验包通过；尚未上传、安装、重载或真机取证。77只验证关系，不显示头像Dock、不调用QQ jump或抖音导航。
- **原生点击归因**：用户卸载魅流后再次确认QQ/抖音桌面通知正常点击仍能进入通知对应会话；结合源码没有普通tap/defaultAction hook、只有banner down-swipe hook，可确认正常点击路线属于App/系统原生能力，不依赖MeiFlow。77只利用第一次正常点击把App落到准确会话，生产下滑仍由MeiFlow自身connector实现，不能依赖外部插件。
- **profile重试**：getter probe遇到共享`profileApplying`不再永久失败；按`0/150/350/700ms`最多4次在utility queue重试，任一成功即停止，最终仍失败则不读取/比较identity。无递归无限poll。
- **抖音候选**：保留两个exact getter门；33字符conversationID按NSString处理，NSNumber ShortID必须非CFBoolean、非浮点、可安全转正int64且大于0，才在内存转换十进制字符串。两项只输出kind/长度/HMAC。App通过受限IPC把原值候选送到SpringBoard内存比较，原值不落盘/日志。
- **QQ候选**：exact `NTAIOChat.NTAIOChatViewController -getAIOChatContext`仍要求`@16@0:8`、image=QQ、offset=`134031840`；返回必须exact `AIOChatParameter.AIOChatContext`。随后只尝试该exact类direct `peerUid/peerUin` object getter，要求`@16@0:8`、args=2、image=QQ并记录实际offset；值只转换为bounded string/positive integer并HMAC。C2C/Group controller每次出现均可比较，最多12次；context metadata只输出一次、最多80行。
- **SpringBoard关系比较**：banner down-swipe从`notificationRequest.threadIdentifier`读取bounded字符串并按platform只存内存120秒。App最多提交8个bounded候选；SpringBoard只返回`exact/sameLength/threadHasPrefix/threadHasSuffix/threadContains/candidateContainsThread`与长度、thread HMAC，不返回thread/candidate原值。请求仍精确校验bundle/process/version/build且最大4KiB。
- **冻结代码与验证**：提交=`c4243f32afe033b812aee436cd21d68e274657b9`，tag=`meiflow-0.8.8-77-code`。完整`./tests/run.sh`、source guards、`git diff --check`与arm64e final编译通过；禁止KVC/ivar/NSInvocation、UIKit navigation、QQ jump、store/Dock/action与原值日志。
- **`0.8.8-77` 候选身份**：`packages/com.xcode.meiflow_0.8.8-77_iphoneos-arm64e.deb`，`606488` bytes，构建时间=`2026-08-18 16:07:40 +0800`，SHA-256=`ca432e2659ebec1205d7ad8fa5bbe59b5d7a4f22e675f1a3f5ad43f3744ad020`。主/Prefs UUID=`9FC8CE2A-2AEE-32FB-9B95-6B69568926C5`、`EBC8CF87-E5A7-3E21-8C7D-0B223FB03D80`；均为`arm64e/minos 17.1/SDK 26.2`。control=`0.8.8-77/iphoneos-arm64e/Installed-Size 1944/firmware >=17.1.1 && <17.1.2`。展开目录`/private/tmp/meiflow-08877-inspect.OgO7BF`确认thread record/relation、重试、ShortID、QQ三getter合同存在，旧page probe与QQ jump字符串不存在。
- **77 最终测试**：安装重载后从Switcher关闭QQ/抖音并启动日志。抖音A：第一条桌面通知正常点击，原生进入A；回桌面，同A第二条通知向下滑，Lightweight出现后保持/手动进入A。QQ单聊A与群G分别重复“正常点击→回桌面→同会话第二条下滑”。所有第二条通知必须下滑才能产生banner thread；全程不`sbreload`。若SpringBoard PID稳定、fingerprint ready、抖音conversationID/ShortID及QQ peer候选得到明确relationship，即停止诊断并立即开发平台Store/Dock/connector。

### D0.N 通知下拉小窗与屏幕级键盘

- **状态**：39 通知下拉通过；40 排除 state/Scene/frame；41 证明 UIKit 逻辑几何已全屏；42 的同步 Presenter 重挂载已被真机否定；43 安全回退完成；44 独立键盘承载经用户真机确认可以下沉显示；45/46 依次暴露默认尺寸、角区基准和二次缩放；47 的单次缩放/顶部输入进入真机后暴露临时 frame 与截屏收回生命周期；48 已完成对应窄修复，待实机。
- **输入证据**：用户提供的两张对比截图中，TrollOpen 效果是 App 保持轻量 shell、键盘作为屏幕底部全宽独立层；旧 MeiFlow 效果是键盘随 App host 一起缩放。设备上 TrollOpen `1.3.7` 保持禁用，仅从已安装二进制做静态 ABI 对照。
- **本阶段范围**：所有通知横幅下拉均读取通知 `sectionIdentifier`，仅在对应已安装 App 且 SmallWindow 根路由同步准入时打开该 bundle 的 Lightweight。入口直接消费系统 banner transition，不先执行 notification action，不传通知正文；失败完整回原实现。旧 notification view pan/runtime hard-off 文件逻辑已删除。
- **键盘范围**：“下沉键盘”设置默认关闭；关闭时 SpringBoard 发布 inactive、UIKit 三个 hook 返回原值，完整保留旧小窗内键盘。开启后才为稳定 Lightweight exact bundle/Scene 发布带 epoch/generation 的 property-list state；第三方 UIKit App 以 `UIWindowScene._scene.identifier` 精确匹配 Scene 后应用 `UITextEffectsWindow`、`UIWindowScene`、`_UIRemoteKeyboards` 三个逻辑几何 hook。44 的 SpringBoard host hook 只在系统布局完成后登记弱候选；异步 carrier 使用宿主自己的 `UIWindowScene`，不进入 Presenter、不使窗口成为 key、不移动 App shell。48 只接受 bottom-anchored 且达到展示高度的正式键盘 frame；挂载后新正式 frame 会重算裁剪 viewport/native frame/fit scale。系统收回宿主时先拆除旧 carrier，再按同一 exact identity/Scene 有界延迟重获取，连续失败或重复收回不无限争夺。
- **明确不改**：固定的全屏底部斜向上滑缩 Mini，不新增设置开关；TrollOpen 不启用；不伪造通知点击，不改 QuickReply connector 已验证的 chat→chat root-reset。
- **39 真机结果**：用户确认通知下拉路线正常；13:17 截图显示微信键盘仍与 App 一起限制在小窗宽度内，且 shell 未进入预期避让。与设备上保持禁用的 TrollOpenKeyboard 实际 arm64e 二进制对照后确认，39 未使用其 `UIWindowScene._scene.identifier` 精确身份路径，并把 portrait/landscape intersection 分支写反；不能继续把 39 键盘写成待验收而无已知失败。
- **40 离线结果**：`MFNotificationKeyboardBoundarySourceTests` 已加入默认关闭、exact `_scene.identifier` 与横屏零 intersection 守卫；完整 `tests/run.sh`、plist lint、`git diff --check` 和 RootHide arm64e final 构建通过。此结果不等同于 iOS 17.1.1 开启态视觉通过。
- **40 实时日志（13:37:40–13:37:54）**：SpringBoard 发布 `enabled=1/active=1`、bundle=`com.tencent.xin`、exact scene generation=4；微信在 49ms 后收到同 bundle/scene/generation。重新弹出键盘后微信成功回传 visible frame `{0,573.667,393,278.333}`，收起回传 visible=0；说明设置持久化、SpringBoard 准入、CFMessagePort/Darwin、微信注入、`_scene.identifier` 匹配和 frame bridge 全部已越过。视觉仍为 244pt host 宽度，因此断点收敛到 UIKit geometry hook 对键盘窗口尺寸的实际应用，不再改 IPC/Scene 合同。
- **41 实时日志（13:48）**：微信 exact state 继续命中；`_UIRemoteKeyboards` 记录 `route=intersection-portrait`、`keyWindow={{0,0},{393,852}}`、`physical={{0,0},{393,852}}`、`result=241`，frame bridge 仍为 `{0,573.667,393,278.333}`。用户视觉依然窄，故 UIKit 逻辑尺寸缓存不是根因。静态复核保持禁用的 TrollOpenJB 发现其还 hook `_UIKeyboardLayerHostView` 的 scene-update/layout，并把真实键盘宿主重挂载；此前只迁移 TrollOpenKeyboard 三个 App 侧 hook，边界不完整。
- **`0.8.8-39` 候选**：`packages/com.xcode.meiflow_0.8.8-39_iphoneos-arm64e.deb`，Version=`0.8.8-39`、Architecture=`iphoneos-arm64e`、`553868` bytes、SHA-256 `c61ad55a972fe3b635ad4e6ac0fcbaea10b0e8ed764734533cb706f4b02397ef`、payload UUID=`615B2109-FE7F-3B7F-8E74-79B4083EED21`。包内已核对新 notification hook、V2 preference、keyboard state/frame 合同字符串，且不含 TrollOpen 运行时字符串；已通过 USB 上传为 `/var/mobile/meiflow-0.8.8-39.deb` 并由 Mac 侧完成 `dpkg -i`，设备 `dpkg-query` 已核对为 `0.8.8-39`，本轮没有执行 SpringBoard 重载。
- **`0.8.8-40` 候选**：`packages/com.xcode.meiflow_0.8.8-40_iphoneos-arm64e.deb`，Version=`0.8.8-40`、Architecture=`iphoneos-arm64e`、`554090` bytes、SHA-256 `e97879e77a97d010d7c3e45ff1968c14bb21d71bbeb088f0aa184d40b0226a64`、payload/设备实际 dylib UUID=`983CA8B6-8393-3B7F-ACC4-123B28CFC371`。已通过 USB 上传为 `/var/mobile/meiflow-0.8.8-40.deb` 并安装，设备 `dpkg-query` 为 `0.8.8-40`，安装设置 plist 已核对 `KeyboardExternalizationEnabled default=0`；TrollOpenJB/TrollOpenKeyboard 仍禁用。用户随后重载并开启开关；实时日志证明完整 state/Scene/frame 链路已命中，但视觉仍受小窗宽度限制，40 未通过下沉键盘验收。
- **`0.8.8-41` 候选**：active 且物理参考尺寸可用时，`UITextEffectsWindow -keyboardScreenReferenceSize` 直接返回物理尺寸，不先调用 `%orig`；三处 hook 各保留最多 12 条仅含 route/boolean/geometry 的诊断日志。包 `packages/com.xcode.meiflow_0.8.8-41_iphoneos-arm64e.deb` 为 `554416` bytes、SHA-256 `10cc172b5173243df7ddd1df245fc25f7cc03d236c729fb1a906738ed43ce48b`、payload/设备实际 UUID=`EB67A01F-B710-3200-BC7C-D3EB6A77D16D`。用户已重载并确认仍未全宽；13:48 日志反证旧缓存假设，41 已否定。
- **`0.8.8-42` 真机否定**：重载并开启后，键盘区域出现透明/无有效画面，随后整个画面无法命中；SpringBoard 于 14:18:32 和 14:19:52 两次触发 watchdog。第二份 stackshot 按 payload UUID `AF672A0D-E007-35F2-AA37-EB11C684F142` 符号化到 `+[MFFlymeWindowShellPresenter registerKeyboardLayerHostViewForExternalization:]` 的宿主层级修改路径，证明在 `_UIKeyboardLayerHostView.layoutSubviews` 同步重挂载会形成布局反馈环。42 不得继续安装或作为回退基线。
- **TrollOpen 静态边界**：保持 TrollOpen 禁用。`TrollOpenKeyboard` 对应 App 侧仍是 `UITextEffectsWindow`、`UIWindowScene`、`_UIRemoteKeyboards` 三处几何；`TrollOpenJB` 除 `_UIKeyboardLayerHostView` layout/scene hook 外，还具有独立的 `KeyboardForwardingBridge`、按 `UIWindowScene` 创建的透明 `UIWindow/rootViewController`、`keyboardFocus/_keyboardScene/_keyboardPreferredHostIdentity` 配对传播及键盘 host/surface 几何维护。由此能确定完整方案不是“把一个 UIView 加到 shell”，而是 Scene 配对、独立视觉承载、输入转发与可逆生命周期四个部分同时成立。
- **独立键盘小窗设计边界**：SpringBoard 新建与 App shell 平级的底部键盘承载面；App shell 永不临时上移。44 只接受当前唯一稳定 Lightweight 的 exact bundle/Scene/generation 与 SpringBoard 已验收 frame；hook 只登记候选，主队列下一轮的幂等事务才挂载。窗口使用真实键盘 host 的 `UIWindowScene`、保持非 key，框外穿透。46 在 carrier 内增加裁剪 viewport，键盘本体及 viewport 的顶边/L 形手势区参与命中；因为键盘本体命中对象仍是真实 host，不猜测额外私有 forwarding selector。退出输入、Scene/owner/generation 变化、Mini/Edge、锁屏、Switcher 或关闭设置均恢复原父层级并销毁承载面。宿主约束或 Scene 不可证明时拒绝挂载。
- **`0.8.8-43` 安全回退**：完整 `tests/run.sh`、全部实际 plist lint、`git diff --check` 和 RootHide arm64e final 构建通过。包 `packages/com.xcode.meiflow_0.8.8-43_iphoneos-arm64e.deb` 为 `553718` bytes、SHA-256 `f956e714a4337a2497d42002806f9fdffd0cd5fe638d1663da86c87ed116ccd2`、payload UUID=`8713BB13-167C-3DB3-A3F7-5574A70A286C`。包内确认不含 SpringBoard keyboard-layer-host 重挂载或 small-window keyboard-avoidance 字符串；保留通知下拉与 App 侧 exact Scene/几何链。当前尚未上传、安装或重载。
- **`0.8.8-44` 独立承载结果**：`packages/com.xcode.meiflow_0.8.8-44_iphoneos-arm64e.deb`，Version=`0.8.8-44`、Architecture=`iphoneos-arm64e`、`560618` bytes、SHA-256 `32c44fb328b12cce6ff0d5b3cd37bf4b114c2a44071d1c4d11a8ef6859f310d5`、payload UUID=`CFA12116-F767-36D5-831B-E562D0DB8688`。2026-08-16 已上传、安装并由用户重载；用户确认键盘已经独立下沉显示，后续截图也显示 carrier 内键盘画面。长期反复收起/恢复、Switcher 与 watchdog 仍按回归项保留，不能从一次确认外推。
- **`0.8.8-45` 真机结果**：包 `packages/com.xcode.meiflow_0.8.8-45_iphoneos-arm64e.deb` 为 `564392` bytes、SHA-256 `a7c3876cf149b212ce3ec2af7801b2b0f9957f7b87786661c3cd0a539f2b6ec4`、payload UUID=`45900A54-BE83-3F68-AD7D-C0140B703001`；已上传、安装并由用户重载。截图证明键盘 carrier 的原中心/完整透明宿主 frame 被当作可视几何，默认宽高过大且右侧越屏，顶部蓝色移动区落在不可见宿主上边；主小窗的横向角臂则锚定包含白条间距的 shell maxY，位置偏下。45 的交互位置未通过验收，但 44 的独立下沉主链仍存在。
- **`0.8.8-46` 几何修复候选**：键盘用 `MFKeyboardCarrierDefaultVisualFrame` 将 393×852 参考屏标定为约 `{17,530,359,231}`，并把已确认键盘 frame 转为 host 内部坐标后对齐 viewport；真实 host 在裁剪 viewport 内按宽度等比适配，拖动/缩放只修改 viewport。主小窗通过 `MFSmallWindowInteractionRegionsForVisualFrames` 让角臂锚定 `contentCardView` 底边，白条中央动作仍按 shell 计算。主小窗与键盘顶部均为本地总高 `50pt`：上方 `30pt`、下方 `20pt`，再乘当前 scale。包 `packages/com.xcode.meiflow_0.8.8-46_iphoneos-arm64e.deb` 为 `565414` bytes、SHA-256 `60ae592826ca3c487cceafdd7bbe1448ac5a57c3f09d25b0a06a8be451fc6e79`、payload UUID=`E1871491-6D26-311D-A2F7-A7F99E0EE009`；完整 `tests/run.sh`、`git diff --check`、RootHide arm64e final 构建、control/架构/UUID/plist/关键字符串验包通过。已上传、安装并由用户重载，真机结果见下一条。
- **`0.8.8-46` 真机结果**：目标 viewport `{17,530,359,231}` 正确，但日志中的 `sourceHostFrame.width=225.01` 对 `hostBounds.width=393` 证明宿主已带约 `0.5725` 缩放；46 又拼接 `hostFitScale=0.9135`，并得到 `hostCenter={319.2,-218.6}`，造成键盘内容二次缩小右移。App 顶部上方蓝区只绘制却被透明窗口穿透，下方蓝区与 App pan 竞争，拖动仍偶发失败。
- **`0.8.8-47` 真机结果与日志（2026-08-17 10:18）**：包 `packages/com.xcode.meiflow_0.8.8-47_iphoneos-arm64e.deb`，Version=`0.8.8-47`、Architecture=`iphoneos-arm64e`、`566110` bytes、SHA-256 `f7ef572dd5209c46702324f93e8543f7a616084f8efee7896a3ca1da17fba11d`、payload UUID=`F956537B-4615-33AA-ABDF-EEF70385218B`。设备已安装、重载并复现。`10:18:01.100` bridge 先给出 `{0,814.667,393,37.333}`，carrier 于 `.103` 用 37pt 目标挂载；`.467` 的正式 `{0,573.667,393,278.333}` 到达后没有 frame rebase。`10:18:06.991` 截屏开始，`.080` 系统收回 host，carrier 记录 `reason=system-reclaimed-host hierarchyStillOwned=0` 后不再 mounted；本轮没有 SpringBoard watchdog。根因边界是 carrier 自身的 frame/ownership 生命周期，不是偏好、IPC、Scene 身份或 App shell 上移。
- **`0.8.8-48` 待实机候选**：首次挂载前用 `MFKeyboardCarrierFrameIsPresentationReady` 拒绝 37pt 临时条；已挂载时正式 frame 变化通过 `rebaseMountedGeometryForScreenKeyboardFrame:` 更新 reported/native frame、viewport 和 hostFitScale，同时保留用户已拖动/缩放的中心与 scale。系统收回 host 后，旧 carrier 先完整 teardown，再以 `0.35/0.70/1.40s` 最多三次检查同一 host、同一 `UIWindowScene` 和 exact state/frame 后异步重挂载；连续收回最多三轮，稳定挂载 3 秒才重置预算。包 `packages/com.xcode.meiflow_0.8.8-48_iphoneos-arm64e.deb` 为 `568676` bytes、SHA-256 `f29180102a813886d6d022bb293221edc90c85673ea6bdf2647258fd89145841`、payload UUID=`2876E532-0B67-3E33-A419-34F10D79491A`；完整 `tests/run.sh`、聚焦 frame/source 回归、`git diff --check`、RootHide arm64e final 构建和 control/UUID/全部包内 plist 核验通过。本轮未上传、安装或重载。
- **`0.8.8-49` 微信通知身份诊断候选**：新增只读、有限深度/节点/容器规模的通知对象图探针，仅对 `com.tencent.xin` 下拉入口检查已知 notification/request/bulletin/context/defaultAction/userInfo 路径，以及 URL 的 host/path/query/fragment 分量。所有候选值只用于与 SpringBoard QuickReply Store 的 `internalUsername` 做 exact lookup；日志只输出类型、长度、容器规模、脱敏路径和唯一命中数，不输出候选值、微信号、昵称或通知正文。零命中和多身份命中均不产生可用句柄；本版仍保持 `exactConversationRouted=0/systemActionExecuted=0`，不会改变现有对应 App 小窗行为。唯一/零/歧义/URL 四类单元测试、完整 `tests/run.sh`、`git diff --check` 与 RootHide arm64e final 构建通过。包 `packages/com.xcode.meiflow_0.8.8-49_iphoneos-arm64e.deb` 为 `571842` bytes、SHA-256 `9ec8956aaf013ad58d8b5d838728c11652c21adba767f60d08b3ce63a39e365c`；Mac 与设备端包大小、哈希及 control 一致，已通过 USB 上传为 `/var/mobile/meiflow-0.8.8-49.deb` 并安装，设备 `dpkg-query` 为 `0.8.8-49`，本轮尚未重载或取得真机通知日志。
- **`0.8.8-49` 真机身份结果**：两次微信通知下拉均在 `NCNotificationShortLookViewController -> notificationRequest -> context.userInfo` 有界对象图内得到唯一 Store 命中；实际候选位于私有的一字符 dictionary key 下，因此生产实现不硬编码该 key，只遍历受限字典值并做 exact lookup。该轮 `storeRecords=261`、`uniqueMatches=1`、`urlComponentCandidates=0`，证明通知已携带现有 Dock 所需的内部身份，而无需执行系统 action。日志没有输出候选值、username、昵称或正文。
- **`0.8.8-50` 微信通知精确会话已验证**：通知入口只把唯一命中转换成 SpringBoard-owned `opaqueHandle`，并沿通知 open queue、role exchange、existing focus 与 new worker 路径传递；零命中/歧义保持 nil，行为退化为普通微信 App Lightweight。激活必须位于 Lightweight owner、Registry、SurfaceLease 的稳定提交之后，并等待 current-generation `rebindComplete` 与目标句柄同时出现；最多等待 12 秒，随后通过既有 QuickReply transport 发出 4 秒 TTL 请求，只有当前 generation 的成功 ACK 才记录 `exactConversationRouted=1`。负 ACK、超时、owner 变化全部 fail-closed，且始终 `systemActionExecuted=0`。唯一/零/歧义/URL 单测、源码顺序守卫、完整 `tests/run.sh`、`git diff --check`、RootHide arm64e final 构建及包内关键字符串核验通过。包 `packages/com.xcode.meiflow_0.8.8-50_iphoneos-arm64e.deb` 为 `574468` bytes、SHA-256 `b099563a7c6f10e96a15c225b91fc6a22690d3abbd9803cf0b0c6559d64b5f65`；Mac 与设备端包大小、哈希、control 一致，设备已安装并由用户重载。`11:24:44–11:25:00` 日志显示 rebind `261/261`、通知 `uniqueMatches=1`、`exactConversationRequested=1`，稳定小窗后 activation 首次入队，微信 settled，最终 `acknowledged=1/success=1/reason=completed/exactConversationRouted=1/systemActionExecuted=0`；用户确认进入通知对应会话的小窗。该任务已移入 `PROJECT.md`，QQ、抖音精确通知会话与头像 Dock 保留为后续边界。
- **`0.8.8-51` Dock 持久产品逻辑已由用户确认**：固定会话、可选两个常用会话、原生顺序尾部和黑名单过滤按单一投影顺序工作；常用计数单调写回 SpringBoard Store，关闭常用开关不删除计数；头像下滑确认后只持久化 opaque handle，设置页可恢复，黑名单记录在完整 inventory replace 中保留稳定身份。`12:17–12:19` 日志显示两轮 rebind 均为 `261/261`、无 duplicate/rejected，六次 Dock activation 成功；用户随后明确确认上一轮修改均无问题。该确认不包含 52 的绿圈。
- **`0.8.8-52` 微信未读绿圈真机否定**：包 `packages/com.xcode.meiflow_0.8.8-52_iphoneos-arm64e.deb` 为 `588224` bytes、SHA-256 `b874844653cccabd322537a67da8c186d048ea70644607bad7cabf1b866dbe99`、payload UUID=`557A85BF-B5F2-3678-9BE6-423D484EFE12`。用户安装、重载后，13:00:19、13:00:29、13:00:38 三个微信 PID 均以 `SIGABRT` 退出；崩溃为 `NSInvalidArgumentException` / unrecognized selector `length`，包内地址映射到 `-[MFWeChatSessionInventoryProbe runInventory]`。根因是 52 虽已验证 wrapper return=`q`、args=`@,:,@`，却把当轮 `MMSessionInfo` 作为唯一对象参数；微信实现把该参数当字符串使用。每代只到 `snapshot-accepted revision=1 items=0`，未完成 rebind，因此 Dock 为空且通知绿圈无可更新项。13:00:10 的一次退出是用户从切换器关闭，不计入崩溃；同一窗口 SpringBoard PID 未更换。
- **`0.8.8-53` 微信未读 ABI 修复与 Dock 闪烁取证**：未读 selector 已只接收边界校验后的 `NSString exactInternalUsername`。用户安装重载后的 13:33 真机窗口无 52 的 `length` 异常或微信崩溃；PID 17046 完整枚举 `reported/enumerated/visible=261/261/261`，未读 `attempts/values=261/261`、positive=51、exception=0，server rebind `261/261/261`，client rebound/contact anchors=`261/261`，SpringBoard 接收 revision 2/3/4 均为 261 项。Dock 闪一下后消失与 `13:33:35.427 revision=1/items=0` 精确对齐，真正 261 项到 `13:33:40.484`；黑名单仅 28 项，不是全量过滤，shell 未 detach，SpringBoard 未重启。原始实时日志 `/private/tmp/meiflow-dock-53-live.CMqlDb/idevicesyslog-live.txt` 为 `80,755,695` bytes、SHA-256 `c9483691a8045579cce2d003bbae7ffbbcefb1663ead08a99e8d9fd17c1ce68e`，完成分析后按日志清理约定删除。
- **`0.8.8-54` 当前已上传候选**：Coordinator 不再保留或引导 SpringBoard Store 头像；新 generation、revision 0、空/不完整/部分解码快照一律清空，只有当前进程非空且 `accepted==incoming` 的完成快照才显示。Presenter 与 Coordinator 新增不含身份/头像 bytes 的计数和显示门诊断。微信 inventory 从固定 6 秒改为启动后 `350ms` 首试；ABI、完整身份集合或唯一 list-root activation context 未就绪时每 `400ms` 重试，最多 6 次，重试耗尽保持真实空态。完整 `tests/run.sh` 与 `git diff --check` 通过；RootHide arm64e final 包 `packages/com.xcode.meiflow_0.8.8-54_iphoneos-arm64e.deb` 为 `590770` bytes、SHA-256 `364845f95b1e7afbbde85a1b7e09a1a27484207ef6bb783e5f757cea94c220da`、payload UUID=`637FD0ED-8BF3-344E-AC7C-E8D81EB82A1C`，control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-54`、Architecture=`iphoneos-arm64e`。已通过现有 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-54.deb`，手机端大小、SHA-256 与 Package/Version/Architecture 均和本机一致；本轮未代替用户安装、重载或完成真机验收。
- **`0.8.8-54` Dock 消失根因与 `0.8.8-55` 修复候选**：用户安装 54 后仍无 Dock。设备 archive 的 `14:08:40.902–14:09:05.324` 证明 inventory `261/261/261`、activation context、server/client rebind、261 个 contact anchor 和 Presenter 全部门均正常；但每个 live snapshot 都是 `incoming=261/accepted=0/authoritative=0`。同轮 persisted snapshot 为 `incoming=261/accepted=261`，差异锁定 Transport unread overlay：`@(record != nil && record.hasUnread)` 将 C 逻辑表达式的 `int` 结果装箱成普通 CFNumber，而 Coordinator 要求精确 CFBoolean，遂拒绝全部实时项目。55 只先赋值给显式 `BOOL hasUnread` 再 `@(hasUnread)`，不修改 Store、导航、排序、显示门或未读语义；源码守卫禁止直接装箱逻辑表达式，Transport boundary 测试验证 typed BOOL 的 CF type。完整 `tests/run.sh` 与 `git diff --check` 通过；RootHide arm64e final 包 `packages/com.xcode.meiflow_0.8.8-55_iphoneos-arm64e.deb` 为 `590224` bytes、SHA-256 `7897104ae410852f4939ec89dfdfca24a5678832812bf26971991738f0a0a594`、payload UUID=`FEE113DC-E536-3FC2-839F-4DD74C64EB73`，control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-55`、Architecture=`iphoneos-arm64e`。已通过现有 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-55.deb`，手机端大小、SHA-256 与 Package/Version/Architecture 均和本机一致；当前尚未安装、重载或真机验收。
- **`0.8.8-55` 绿圈显示与前台缺口实证**：用户安装 55 后 Dock 恢复，实时日志中微信 PID 17365 完整 inventory `261/261`、positiveSessions=38，SpringBoard 持续 `incoming/accepted=261/261`、`authoritative=1`、projected/renderable=233、visible=1，证明 55 的 CFBoolean 修复通过。用户在唯一会话列表根停留并收到新消息的整个窗口内，`BBServer` 微信 bulletin、`wechat-notification-unread` 与 `hasUnread=1` 更新均为 0；删后台重开后绿圈才随启动 inventory 出现，确认生产链只有启动 inventory 与后台 bulletin，缺少微信前台 producer。原始聚焦实时日志为 `168685` bytes、SHA-256 `09158d3e1da591e5811fcd3f582a22215c1bbbc68467218e91eb721adfe6e4e1`，完成分析后按日志清理约定删除。
- **`0.8.8-56` 前台增量未读候选**：保留 `BBServer bulletin → 唯一身份 → 立即绿圈` 主路径；微信端在 `UIApplicationStateActive + 唯一 NewMainFrameViewController 列表根 + exact MMServiceWrapper session proxy` 同时成立时，每 `1s` 复用已验证 `getUnreadCountInSession:(NSString *)`，只比较本轮 rebind 种下的布尔基线。仅变化项通过新 authenticated `unread-update` 发送 `opaqueHandle UUID + hasUnread CFBoolean`；客户端单飞且仅 ACK success 推进基线。SpringBoard 要求当前 generation/nonce、authoritative snapshot 和全部 handle 同时成立，Store 批量接口先验全量后最多一次写盘，并只 republish 一次；任何重复/未知 handle、非 CFBoolean 或部分失败整批拒绝。不传 username、昵称、未读数、头像或正文，不做完整 rebind，不改变排序。绿圈删除独立 `3pt` 常量并直接复用蓝圈 `2pt`。完整 `tests/run.sh`、聚焦 source/Store/Transport 测试、`git diff --check` 与 RootHide arm64e final 构建通过。包 `packages/com.xcode.meiflow_0.8.8-56_iphoneos-arm64e.deb` 为 `592396` bytes、SHA-256 `9f5debdde26161e3eb350711af0e3ed2d51a09157374d23210314720a2cde901`、payload UUID=`9292E920-4F1E-300B-8A1C-CD0880F0335F`，control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-56`、Architecture=`iphoneos-arm64e`。已通过现有 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-56.deb`，手机端大小、SHA-256 与 Package/Version/Architecture 均和本机一致；当前尚未安装、重载或真机验收。
- **`0.8.8-56` 增量协议成功但覆盖边界不足**：用户安装后，archive 与实时日志均出现 `delta-detected → quick-reply-unread-delta accepted → delta-completed accepted=1 → Dock accepted=261/visible=1`，证明 getter、handle-only IPC、Store 批量更新和 snapshot republish 已闭合；同轮系统 bulletin 也曾 `uniqueMatches=1/markedUnread=1`。但用户要求的真实场景是停留会话 A 时会话 B 来消息，此时导航栈为 chat，56 的 `MFWeChatAdapterListSurfaceMatches` 按设计暂停轮询，因此无法覆盖。轮询不能作为最终生产触发器；已确认应改为微信内部会话变化事件触发 debounce unread scan。
- **`0.8.8-57` 微信新消息事件 ABI 诊断候选**：从目标设备 `WeChat.app/WeChat` 8.0.75.33 的 Objective-C 元数据静态筛出 `MMNewSessionMgr p_notifyNewMsg:withNotifyFlag:`、`OnAddMsgListForSession:NotifyUsrName:`、`ChangeSessionUnReadCount:to:`、`OnUnReadCountChange:`、`AddOrModifySession:targetContactUserName:withNotifyFlag:immediateRefresh:`，以及 `MainFrameLogicController onSessionChanged:`、`MainPluginReporter/QuickReplyMsgMgr onNewMsgArriving:NotifyFlag:`。57 只把这些字符串加入现有 capability inventory，输出 method availability/types/argumentCount/owner/image/offset；不调用、不 hook、不读取参数或内容，56 功能原样保留。完整 `tests/run.sh`、probe 边界测试、`git diff --check` 与 RootHide arm64e final 构建通过。包 `packages/com.xcode.meiflow_0.8.8-57_iphoneos-arm64e.deb` 为 `592142` bytes、SHA-256 `58dcc2e1f6eb84ffdd1093d059a9fbb3fdbe92495d8995140fe17fb247f8233b`、payload UUID=`D9F0F000-033A-39B0-A8E3-6E11D4FA347D`，control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-57`、Architecture=`iphoneos-arm64e`。已通过 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-57.deb`，手机端大小、SHA-256 和 control 三项一致；实时采集器已在安装前启动，当前尚未安装、重载或完成 ABI 取证。
- **`0.8.8-57` 目标设备 ABI 结果**：用户安装重载并在 `15:10` 左右完成“会话 A 中 B 来消息”。微信 PID 17596 的三轮 capability scan 完全一致：`p_notifyNewMsg:withNotifyFlag:` 为 `v32@0:8@16q24`、args=4、owner=MMNewSessionMgr、image=WeChat、offset=64870864；`OnAddMsgListForSession:NotifyUsrName:` 为 `v32@0:8@16@24`/offset 64929728；`ChangeSessionUnReadCount:to:` 为 `v28@0:8@16I24`/offset 64877172；`OnUnReadCountChange:` 为 `v24@0:8@16`/offset 64941972；`AddOrModifySession:targetContactUserName:withNotifyFlag:immediateRefresh:` 为 `v44@0:8@16@24q32B40`/offset 64875532。外层 MainFrame/Reporter 候选也完整，但生产优先选择直接 MMNewSessionMgr 新消息与未读变化事件。57 的旧 list-only poll 在用户返回列表后于 15:10:14/15:10:22 才检测并接受单条 delta，再次证明触发时机而非 handle-only transport 是断点。原始实时日志为 `215363` bytes、SHA-256 `5e87272651210f5afc47df9bd8e88c0077fb3e58970f032699202f7122b5d6ec`，分析完成后按约定删除。
- **`0.8.8-58` 微信事件驱动未读候选**：新增独立 `MFWeChatUnreadEventProbe`，仅当 exact WeChat 8.0.75.33、direct owner=MMNewSessionMgr、image=WeChat、上述 types/args/offset 全部一致时，hook `p_notifyNewMsg:withNotifyFlag:` 与 `OnUnReadCountChange:`。replacement 先调用原实现，不读取参数内容，只记录 argumentPresent；MSHook 返回 predecessor 必须等于取证 IMP，且 post-install IMP 必须等于 replacement，二次门失败时 replacement 仅转发、不触发魅流。通过门后事件调用 Adapter 的 trigger-only 入口，连续事件以 `180ms` generation debounce 合并，再用现有 exact unread getter 扫描并沿 56 的 handle-only delta 更新。`MFWeChatUnreadRefreshInterval` 与递归 schedule 已删除，空闲及聊天页不再周期扫描。完整 `tests/run.sh`、新增 unread-event probe 源码边界、QuickReply integration/Store/Transport/Dock 测试、`git diff --check` 与 RootHide arm64e final 构建通过。包 `packages/com.xcode.meiflow_0.8.8-58_iphoneos-arm64e.deb` 为 `593776` bytes、SHA-256 `c42a68eb2b6a0fecdb48a93db44e568732894cb406feb20827240fa8d75fe3c1`、payload UUID=`A5FB9F7B-466A-3B5B-9F26-16CF1F930C2B`，control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-58`、Architecture=`iphoneos-arm64e`。已通过 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-58.deb`，手机端大小、SHA-256 和 control 三项一致。用户完成安装、重载并按“会话 A 中 B 来消息 → B 绿圈 → 进入 B 清除”流程确认无问题；本轮未额外采集独立 58 日志，因此只记录用户功能验收，不扩写为新的日志时序证据。

### D0. 建立 USB/SSH 实机证据闭环

- **状态**：连接方式已核实；已完成一轮 10:38:45–10:41:00 限时实机采集，当前证据仍留在本文件，未宣称修复。
- **目标**：确认设备、iOS、RootHide、SpringBoard、目标 App/微信精确版本，以及包安装后的启动与 IPC 状态。
- **SSH 约束**：Mac SSH 客户端使用私钥；手机端只保存匹配的公钥（通常在 `authorized_keys`）。私钥不得复制到手机、仓库、日志或聊天内容；key path、host、port 只有设备接通后以本机实际配置为准，禁止猜测。
- **首轮记录**：设备 UDID/型号/iOS、越狱环境、安装包文件名与 SHA-256、安装时间、SpringBoard 重启时间、微信 bundle/version/build、测试动作时间线。
- **最小证据**：一次 server-ready/hello、一次 snapshot/revision/rebind、一次 Barrage 事件拉取、一次 SmallWindow open/reveal/owner 结果、一次 QuickReply click/ACK（按待测功能取子集）。
- **当前实机连接**：USB UDID `<device-udid>` 已配对；本机 `iproxy -u <device-udid> 2222:22` 转发到设备 SSH 22 端口，默认使用 `ssh meiflow-iphone`。该 alias 为 `root@localhost:2222`、专用 `~/.ssh/meiflow_device_ed25519`、`IdentitiesOnly=yes`；设备为 iPhone16,1 / iOS 17.1.1 / 21B91。
- **首轮清理结果**：旧的 MeiFlow `.logarchive`、`.tar`、过滤日志、crash 目录和本轮临时证据已删除；构建缓存、dylib、deb 和项目源码未删除。当前不保留任何未经用户指定时间范围的业务日志。
- **等待条件**：后续仍按问题编号和精确时间取证；抓取完成后只保留能改变判断的原始证据、提取片段、报告和 manifest。

### D0.1 2026-08-13 10:30-10:32 证据状态

- 用户提供了三张截图，但本机此前按约定清理了旧的 MeiFlow 日志归档；设备端也没有可通过 SSH 读取的历史 unified log、`.logarchive`、`.ips` 或 production report。因此当前不能声称已经拿到该两分钟的日志，不能用“日志显示”作为结论。
- 截图 1、2 明确处于 iOS AppSwitcher（可见应用卡片和底部删除区域），微信的列表/聊天内容仍在多任务画面中可见。这足以支持 **B-002 的视觉症状**：小窗或其内容没有按预期完全隐藏；但不能区分 authority 未解析、通知时序、重复 task 还是 Scene 合成问题。
- 截图 1、2 同时呈现会话列表状态与聊天状态，支持 **B-001 的候选症状**：多任务卡片/快照与小窗实时页面可能不是同一时刻；但截图无法证明是否为同一 Scene/task，也无法证明 snapshot 刷新缺失。
- 截图 3 显示桌面中央有一个纯黑的大圆角窗口，支持 **B-007 的视觉症状**；但无法从截图判断进程是否退出、Scene 是否销毁、host layer 是否脱附，或是否只是 client surface 没有恢复。
- 三张截图没有提供 B-004 的触摸开始/取消轨迹，没有提供 B-005 的 A→B 点击前后时序，也没有提供 B-006 的 Dock 禁点状态；这三项仍不能仅靠截图定根因。
- 结论等级：B-001/B-002/B-007 为“截图支持症状、日志缺失”；B-004/B-005/B-006 为“本批截图无直接证据”。后续必须重新复现并在动作前启动限时 `idevicesyslog`，再用精确时间提取设备窗口。

### D0.2 2026-08-13 10:38:45-10:41:00 实机复现证据

- **采集基线**：设备 `iPhone16,1 / iOS 17.1.1 (21B91)`，包 `0.8.8-1+debug`；USB `iproxy` + SSH 私钥连接已验证。原始 relay 日志保留在 `/private/tmp/meiflow-evidence-20260813-repro-103844/raw/idevicesyslog-live.txt`，大小 50,605,862 bytes，SHA-256 `18fbf2542a14c7f6bc3e448dd3c2417eb3ce79c57f5a655035f03f7ccb85eed9`。停止 relay 后的断开尾行不作为业务时间线，主分析窗口截止 10:41:00。
- **证据边界**：以下结论以源码 + 设备日志对时为准；用户操作与日志事件无法逐秒一一映射的部分，仍标为“待隔离复现”，不把截图或单行日志扩大为根因。

| 编号 | 本轮设备事实 | 当前结论与下一步 |
| --- | --- | --- |
| B-001 | 10:39:17、10:40:05 只看到 `task-bridge stage=switcher-sync`，原因是 `floating-surface-committed`，策略为 `ensure-switcher-task-exists`，路由为 `existing-layout-order-preserved`；在这些记录之后未看到页面导航触发的任务快照刷新。 | **已取证待方案**。高概率是实时 surface 已变化而 AppSwitcher 仍沿用旧 task/snapshot；仍需一次只做 A→B→立刻打开多任务的隔离复现，确认是否同一 scene/task 及 snapshot 时间戳，再选刷新点。 |
| B-002 | 10:39:00、10:39:09、10:39:34、10:39:45、10:39:59 等时刻系统已出现 `SBMainSwitcherWindow`，但 MeiFlow 同时记录 `observerInstalled=0`、`classifiedTransitionCount=0`、`active=0`、`occluded=0`、`presenters=0`、`applied=0`。 | **已取证待方案**。当前 iOS 17.1.1 上实际没有形成可用的 switcher authority，因而抑制链路没有执行；具体是 hook 未安装、事件未被分类还是 observer 入口变化，下一步需做窄诊断并交叉核对，禁止先改 windowLevel。 |
| B-003 | 小窗打开阶段 10:39:17、10:40:05 均记录 `shell-revealed`，随后 `presentation-role-z-order-reconciled` 为 `presentationRole=interactive`、`overlayLevel=4.9`、`madeKeyWindow=0`，router invariants=1。 | **部分取证，仍待隔离**。日志证明 MeiFlow 自身完成 reveal/role reconcile，但不能证明系统合成结果确实位于前台 A 之上；需要对时 frontmost、两侧 Scene/host、SurfaceLease 和录屏，再决定是 owner/surface 还是合成顺序问题。 |
| B-004 | 10:40:49 收到 `lightweight-bottom-right-resize-began`，10:40:50 收到 `...resize-ended`，包含 startScale、translation 和最终 shellFrame。 | **部分取证**。底部右角触控链路本轮确实到达并完成；没有找到顶部拖动事件，不能据此判定顶部拖动必坏。代码中交互区域隐藏仍是确定的可见性问题，后续可先做调试可视化命中区，再单独校正顶部拖动。 |
| B-005 | 10:39:31、10:40:21、10:40:27 的 chat-push 均出现 `ack-accepted success=no reason=settle-failed`；另有 10:39:32、10:40:22 的 `reason=native-failed`。同一批 10:39:30、10:40:30、10:40:32 的 list-push 收到 `success=yes reason=completed`。 | **已取证待方案**。失败边界已经闭合为 chat-push 的 native/settled 阶段：不是没有分支，而是 admitted 后 top 未稳定变化或前置 native evidence 不足。下一步必须讨论至少两种兼容方案并保持“一次 native IMP、失败负 ACK”，不能恢复 UIKit pop/猜测回滚。 |
| B-006 | 微信进程在 10:39:09（PID 2551）和 10:40:00（PID 2556）分别完成 `hello-accepted replaced=yes`；新 generation 的 snapshot 从 `revision=1 items=0` 重新开始，再逐步恢复到 3 项。 | **generation/rebind 边界已取证，视觉禁点结果仍待隔离**。日志证明旧 generation 被替换且快照重建，不证明 Dock 当时的 `interactionEnabled` 和用户点击结果；需要一次“杀微信→只从小窗打开→直接点旧头像”的最小复现，补 Dock coordinator/ACK 对时。 |
| B-007 | 10:40:38 附近系统记录的是截图服务和 AppSwitcher 事件；MeiFlow 未出现 lock/unlock、scene destroy、surface detach/freeze/resume 等专用生命周期记录。 | **待实机隔离复现**。本轮不能判断黑屏是进程被杀、Scene 被销毁、client layer 脱附还是 resume 未接通；下一轮只复现锁屏→解锁，并记录进程/Scene/host/surface 四层状态。 |

**本轮保留/清理**：原始 relay 和按模块提取的 `smallwindow.txt`、`switcher.txt`、`wechat.txt`、`meiflow-records.txt` 作为后续取证依据暂保留；重复的全量筛选文件在确认不再提供新信息后删除，不上传仓库。持久报告写入成功事件已在原始日志中留证，设备路径拉取需另做正确的 SSH 命令核对。

### D0.3 B-001 2026-08-13 10:59:23-11:00:50 新一轮实机证据

- **采集基线**：同一台 `iPhone16,1 / iOS 17.1.1 (21B91)`，包 `0.8.8-1+debug`，USB `iproxy` + SSH 私钥连接。原始 relay 日志保留在 `/private/tmp/meiflow-evidence-20260813-b001-105923/raw/idevicesyslog-live.txt`，大小 `38,509,107` bytes，SHA-256 `97ce1479972cff04632a750efc196bdfba49c52188bbe1137388589dd375bb29`。用户标记的业务时间窗口截止 `11:00:50`；停止 relay 产生的 `11:00:50-11:01:30` 尾段只作清理上下文，不纳入用户动作时间线。截图路径已记录在该目录 `manifest.txt`。
- **小窗提交时的任务同步**：`11:00:15` 先后出现 `small-window shell stage=attached`、`host-staged`、`shell-revealed presentationMode=mini`，随后 router 以 `floating-owner-committed` 完成；同一时刻 `task-bridge stage=switcher-sync` 的 `effectivePolicy=ensure-switcher-task-exists`、`reason=floating-surface-committed`、`route=existing-layout-order-preserved`，且 `existingLayoutChecked=1`、`hasExistingLayout=1`、`displayItemSource=scene-handle-display-item`。这证明任务/卡片同步发生在 floating surface 提交阶段。
- **多任务打开时的系统事实**：`11:00:21` 系统明确创建并使 `SBMainSwitcherWindow` 成为 key/application key；但 MeiFlow 仅出现 `task-bridge stage=prepare-before transaction=SBSceneLayoutWorkspaceTransaction pruned=2 protected={sceneID:com.tencent.xin-...}`，没有同一时刻的 `switcher-sync` 或页面内容快照刷新记录。后续 `11:00:38`、`11:00:41` 的同类 `prepare-before` 仍是事务保护，不是内容 snapshot 更新。
- **源码交叉核对**：当前代码中 `MFSmallWindowService.m` 的任务同步调用点是 floating commit（`reason=floating-surface-committed`、`EnsureSwitcherTaskExists`）和关闭前（`reason=close-before-presenter-release`、`SnapshotOnly`）；`MFSmallWindowTaskBridge.m` 的 `prepare-before` hook 只过滤/保护待后台化对象，不执行页面内容 snapshot refresh。源码搜索未发现页面导航或前台切换后重新调用任务同步的路径。这与本轮“11:00:15 有同步、11:00:21 只 prepare-before”的设备日志相互吻合，但还不能替代一次隔离的 A→B 对时复现。
- **与截图的交叉核对**：结束截图处于 AppSwitcher，微信任务卡显示会话列表/旧页面视觉，而小窗/头像 dock 仍可见。它支持“任务卡快照与实时小窗 surface 可能不同步”的症状；但本轮日志没有记录明确的微信 A 页→B 页导航事件或 snapshot 内容 ID，因此不能把截图中的具体卡片内容直接归因到某一次 A→B 操作，也不能宣称唯一根因已经闭合。
- **B-001 当前结论**：**已取证待方案（强候选，不是已修复）**。证据已把问题收窄到“floating surface 提交后，页面变化/进入 AppSwitcher 的路径没有形成可对时的任务快照刷新”；尚需一次更干净的单变量复现来排除本轮同时切换 Aweme/其他 AppSwitcher 卡片造成的干扰。下一步先讨论至少两个窄方案：①在确认页面/host surface 变化后触发受控 task snapshot refresh；②在 AppSwitcher `prepare-before` 且 authority 已确认时刷新/重建受保护 task。未完成竞争方案核对前不改代码。
- **本轮同时强化 B-002 证据**：`11:00:21` 的真实 `SBMainSwitcherWindow` 已可见且为 key，但 MeiFlow 的 `switcher-visual-occlusion` 仍为 hidden-negative-evidence，`authority.active=0`、`observerInstalled=0`、`authorityResolved=0`、`occluded=0`，presenter `beforeOverlayAlpha=1`、`afterOverlayAlpha=1`、`interaction=1`。这里的 `applied=1` 表示“清除/应用 no-occlusion 状态”，不是已成功隐藏小窗；截图中多任务仍能看见小窗与 dock 与此一致。B-002 仍按“已取证待方案”处理，不能先改 windowLevel。
- **证据保留/清理**：manifest 已记录设备、时间、哈希、截图和保留用途；重复的 `extracted/high-signal.txt`（约 3.6 MB）已删除，原始 relay 与 `extracted/meiflow-1100.txt`、`extracted/sb-meiflow-1100.txt` 暂保留，后续问题关闭后再复核。

### D0.4 B-001 2026-08-13 11:13:20-11:13:43 截图补充（无对应日志）

- **输入**：用户提供截图 `/Users/<user>/Library/Containers/com.tencent.xinWeChat/Data/Documents/xwechat_files/wxid_<redacted>/temp/RWTemp/2026-08/9e20f478899dc29eb19741386f9343c8/f83eff9eed6773e0304e9b492dd559d6.jpg`，SHA-256 `42f164608e97247bbd88290b044856c42289f6316483208fab39e19bf3c9aaa6`。
- **日志核对**：本机没有覆盖 `11:13:20-11:13:43` 的正在采集或已保留 `idevicesyslog` 原始文件；现有两份原始 relay 分别只到约 `11:01`。通过当前 USB/SSH 连接核对设备，也没有可读取的历史 `.logarchive`、unified log 导出或对应 production report。因此本段不能写成“日志已证明”。
- **截图事实**：画面处于 iOS AppSwitcher；前景微信任务卡显示会话列表，后方仍可见另一张带实时内容的小窗/窗口及底部 dock。截图再次支持 B-001/B-002 的视觉症状：任务卡内容与实时小窗视觉可能不同步，并且小窗/dock 在多任务界面仍可见。
- **结论等级**：**截图支持症状，不能新增根因证据**。本截图不能证明 A→B 的具体页面时序、Scene/task 是否相同、是否发生 snapshot refresh，也不能区分 B-002 的 authority/hook/事件分类问题。不得用这 23 秒截图替代下一次限时日志采集。
- **后续要求**：下一次复现必须先确认 `idevicesyslog` 正在写入新的 raw 文件，再开始操作；结束后以用户给出的时间截取，并在 manifest 记录 raw 起止、哈希和截图。若只收到截图，继续按本节等级登记。

### D0.5 2026-08-13 11:18:22-11:19:30 实机日志补充（截图时间 11:19:30）

- **采集基线**：本轮原始 relay 已实际持续写入，主窗口为 `11:18:22-11:19:30`，停止 relay 后的尾段不纳入用户动作时间线。原始日志 `/private/tmp/meiflow-evidence-20260813-next-111810/raw/idevicesyslog-live.txt`，大小 `99,792,400` bytes，SHA-256 `8d08ffd7cfeda8e821fdc9e47d4cb7899d5d028fb6d61298dd01498e7a987760`。截图 `/Users/<user>/Library/Containers/com.tencent.xinWeChat/Data/Documents/xwechat_files/wxid_<redacted>/temp/RWTemp/2026-08/9e20f478899dc29eb19741386f9343c8/a4d9d9a414073599c4b3347c62447114.jpg`，SHA-256 `c78655f320fd0135a5fe1ba06b7f2f5cdf3bb2ba3975700ffb525b46cafc4577`。
- **动作序列并非纯 B-001**：日志显示 `11:19:13` 先由底角手势提交微信小窗，shell `attached -> host-staged -> shell-revealed`，router `floating-owner-committed`，并执行唯一一次 `task-bridge switcher-sync`；随后发生微信 native navigation sequence 1（`11:19:16.158-.645`，stack 从主框架到 `BaseMsgContentViewController`，snapshot revision=2/items=1）；`11:19:17.879` 开始 `SBFluidSwitcherGesture`；`11:19:22.256` presenter 被外部优先级接管并 detached；`11:19:28.791` 关闭/重建 AppSwitcher；`11:19:30` 微信 Scene 回到 `ready/running-active`。因此不能把整段截图简单解释为单次 A→B 后立即打开多任务。
- **B-001 的新系统证据**：第一次 AppSwitcher 手势 `11:19:17.879-.950` 明确请求微信同一 Scene `sceneID:com.tencent.xin-B4A1BC00-...` 的 SplashBoard snapshot；日志记录 `async snapshot load`，但随后 `failed to load snapshot image`。这证明系统确实尝试取任务卡快照，且第一次加载失败；它比“完全没有刷新调用”更精确，当前候选收窄为：快照请求时机/缓存内容/小窗 overlay 与系统 snapshot 合成之间存在竞态或失败路径。
- **第二次快照路径**：AppSwitcher 关闭/再次打开期间，`11:19:29.475` 创建 `FBSceneSnapshotAction`，随后 `11:19:29.681`、`11:19:29.686` 生成并写入新的微信 snapshot image；同时 `11:19:29.505` MeiFlow authority 仍为 `active=0`、`observerInstalled=0`、`targetEnvironmentMode=not-app-switcher`。因此不能把 B-001 继续归因成“没有 snapshot refresh”；至少在本轮设备上，系统后来确实完成了 snapshot 写入。
- **截图交叉核对**：截图处于 AppSwitcher，微信卡片显示会话列表，后方仍可见小窗实时内容和 dock。这与 B-002 的小窗未遮挡直接一致；对 B-001 只能说明卡片视觉和小窗视觉可能不同步，不能从截图确定卡片对应 sequence 1 的聊天页还是后续 list-visible 状态。
- **B-002 当前结论强化**：`11:19:17.893` 系统 `SBMainSwitcherWindow` 成为 application key；同一时间 MeiFlow 的 presenter `presentationMode=lightweight`、`overlayHidden=0`、`overlayAlpha=1`、`overlayInteractionEnabled=1`，authority `active=0`、`observerInstalled=0`，仍未执行隐藏。该结论已由真实窗口、输入层和截图三方交叉支持。
- **当前状态**：B-001 保持 **已取证待方案，但根因候选已更新**：不能再使用“无刷新”作为唯一表述；需在下一轮将“单次 A→B→立即 AppSwitcher”与“是否发生 snapshot image load failure”对时。B-002 为 **已取证待方案**，隐藏链路未接通的设备边界已明确。B-005/B-006 本轮虽出现 navigation/snapshot，但没有独立 Dock 点击时刻，不更新其状态。

### D0.5.1 B-004 第一阶段实机验收补充（2026-08-13 12:02:00–12:03:30）

- **测试范围**：仅测试轻量小窗的顶部拖动、左下角缩放、右下角缩放，以及普通内容触控和 Mini/挂载状态下调试区域隐藏；未改变触控区域几何参数。
- **用户结果**：用户反馈本时段所有测试无问题，暂不调整触控区域位置，后续根据使用感受再决定精细化位置。
- **日志证据**：原始 relay `/private/tmp/meiflow-evidence-b004-KSDjfL/raw/idevicesyslog-live.txt`，原始大小 `237971706` bytes，SHA-256 `a8ccd5926be08f2c8ff42c72be74db90edaacb6735204cbc1a3c1b7d82eae663`。按用户窗口提取的 MeiFlow 片段 `/private/tmp/meiflow-evidence-b004-KSDjfL/extracted/b004-meiflow-120200-120330.txt`，SHA-256 `dd634610a43dd0922ba23af1d377afd0eee4fc9fa18121676ff6f7180f33c092`。
- **事件核对**：日志出现顶部拖动 `began/ended` 4 组、左下角缩放 `began/ended` 1 组、右下角缩放 `began/ended` 1 组；未出现对应 cancelled/failed。拖动结束后写入 geometry，说明手势链路和持久化链路均完成。
- **状态结论**：B-004 **第一阶段实机通过**（可视化+现有触控链路）；暂不进入位置精调。该结论不扩展到 Mini/挂载以外的层级问题，也不代表其他 B-001～B-007 已解决。
- **日志保留**：原始日志和 MeiFlow 关键片段暂保留作为本轮唯一证据；156 MB 的通用时间窗口导出仅为误提取的无筛选中间文件，已确认不作为后续分析入口，后续清理。

### D0.6 下一波修复准入矩阵（2026-08-13）

本节是下一波工作的进入条件。当前只完成证据分级，不在本轮修改业务代码、不上传 Git。只有“代码合同明确 + 设备现象已对时 + 改动边界足够窄”的项目才允许直接改行为；其余项目先补取证或讨论方案。

| 编号 | 当前证据能确认什么 | 下一波动作 | 是否允许直接改业务行为 |
| --- | --- | --- | --- |
| **B-004** | 可视化改动后，用户在 `12:02:00–12:03:30` 反馈顶部拖动、左下角缩放、右下角缩放均正常；日志各有 `began/ended`。 | 暂不调整触控区域位置；后续如有体验问题，只做 geometry 参数精调。 | **第一阶段已通过**。不再继续扩大改动范围。 |
| **B-002** | `0.8.8-5` 在 `14:03:30–14:04:10` 完成目标设备验收：精确 AppSwitcher window 成为 application key 后，presenter `overlayAlpha/input=0/0`；resign/hidden 后恢复 `1/1`，用户确认多任务中隐藏、回桌面恢复。 | 已结案；保留精确 application-key visual gate 与语义 authority 的边界，不再扩大层级或 transition 改动。 | **目标设备已通过**。最小证据保留于 `/private/tmp/meiflow-evidence-b002-0885.3bzUKs`。 |
| **B-001** | `0.8.8-7` 已在同一微信 Scene 上完成 `A→B→立即 AppSwitcher`：context-save 异常被独立隔离，`newSnapshot` 与 `SBApplication saveSuspendSnapshot:forSceneHandle:` 成功，系统从 XB cache 加载 B；退出后 B 继续可交互。 | 已结案；保留 snapshot-only、精确 AppSwitcher window 触发、私有调用逐步 ABI gate/异常隔离，以及不增删/重排 AppLayout 的边界。 | **目标设备已通过**。最小证据保留于 `/private/tmp/meiflow-evidence-b001-0887.LBtgpF`。 |
| **B-003** | `18:23:40–18:24:10` 已证明 shell 与 fan 都创建成功；普通 Home→Aweme 全屏 transition 中，保留的 `SBMainSwitcherWindow` 虽为 key，但 authority 明确是 `resolved=1/active=0/target=application`。旧 B-002 key-only 门仍把 Launcher/Shell 设为 `alpha=0/input=0`；底角手势、五项布局和震动继续执行但视觉被隐藏。 | `0.8.8-37` 只做两项窄改动：遮挡必须同时满足 semantic AppSwitcher + exact key window；小窗与可见 Launcher 统一放入 Dock 之上的 MeiFlow 窄层级带。 | **正在开发/待实机**。不是跨 Scene 抢合成，也不改 Scene、owner、SurfaceLease 或 key window。 |
| **B-005** | 36 在两个微信 generation 中完成 24 次 activation，全部 `settled accepted=1`、ACK success；A/B/chat→chat 视觉切换正确，重复 interaction 全部复用原 key。 | 已结案；保留 root-reset、same Scene/window/root、stable identity、sequence、target observation 与 ACK 门。 | **目标设备已通过**。24 次 observation 均 `created=0/recordCount=259`。 |
| **B-006** | 36 两次完整重绑均为 `requested/mapped/persisted=259/259/259`；用户确认无重复头像、固定首位彩虹圈、常用/原生顺序正常，杀微信重开后固定与点击均保留。 | 已结案；不得退回 pointer-only 会话身份或按 handle 局部去重。 | **目标设备已通过**。关键证据保留于 `/private/tmp/meiflow-evidence-08836-20260814.gOqqg8`。 |
| **B-007** | 33 证明 existing-Scene owner-resume；62 两轮日志与用户确认又证明 Interactive Lightweight 的 freeze/raw-unlock/rebind/thaw 已无黑帧。双小窗截图同时证明 Mounted Mini 未被 singular witness 覆盖。 | 63 枚举 Interactive + Mounted 并逐角色恢复；真机分别验证 Lightweight、Mini、侧边小窗，不回退 owner-resume。 | **Interactive 已通过，Mounted 待实机**。不重启 App、不创建第二 Scene、不改变 Registry/SurfaceLease。 |

**当前执行顺序**：B-005/B-006 与 36 的 Dock 产品合同已结案；B-007 的 Interactive 子项在 62 通过，63 只补 Mounted Mini/侧边与本轮明确 UI/键盘边界。所有行为修复以同一 63 包真机验收，不把离线通过写成设备通过，不自动推送 Git。

**`0.8.8-38` 构建/上传状态**：固定全屏缩 Mini 已移除设置门并保留延迟接管/Home 透传保护，旧 `MFQuickReplyPersistentStore` 源码与对应旧测试已删除，设置页底部加入开发者和产品版本。完整 `tests/run.sh`、plist lint、`git diff --check` 与 RootHide arm64e final 构建通过。包 `packages/com.xcode.meiflow_0.8.8-38_iphoneos-arm64e.deb` 为 `546522` bytes，SHA-256 `d673e00d51ec3f997b9e4f871727838af3a6c6c046610f78c113f408f337934f`，control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-38`、Architecture=`iphoneos-arm64e`。Mac 已通过既有 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-38.deb`，设备端大小、SHA-256 与 control 三项一致；当时上传后 `dpkg-query` 仍为 37，2026-08-16 重新连接时已核对实际安装为 38，但尚无 38 新功能的独立真机验收。

### D0.7 B-003 全屏层级隔离证据与 0.8.8-37 合同（2026-08-14）

- **用户合同**：轻量、Mini、挂载小窗与底角扇形菜单统一归入 Dock 之上的 MeiFlow 层级；全屏 App 位于它们下方。这里的“同一层级”是同一窄层级带，不是完全相同的数值：小窗必须稳定在 Dock 之上，可见 fan/More 再高一个极小偏移，避免被小窗自身盖住。真正 AppSwitcher、通知中心、控制中心和锁屏仍是独立遮挡边界。
- **隔离复现**：目标设备 `iPhone16,1 / iOS 17.1.1`、已安装 `0.8.8-36`，用户窗口 `18:23:40–18:24:10`。`18:23:52.208` 是精确 `SBTransitionSwitcherModifierEvent`，目标为 `application`、authority=`resolved=1/active=0`；系统布局同时显示全屏 Aweme level `1`、FloatingDock level `25`。
- **共同断点**：`18:23:52.229` 保留的 `SBMainSwitcherWindow` 成为 application key，旧 key-only 视觉门把 Launcher 与 shell 同时降为 `alpha=0/input=0`，直到 `18:24:03.950` window resign/hidden。`18:23:59` 底角全局触摸已经 latch，系统手势 assertion、五项布局、selection/haptic 都发生，但 Launcher 仍因同一错误遮挡状态不可见。因此“小窗在全屏下层”和“能震动但 fan 看不见”是同一视觉门断点，不是手势未识别，也不是已证明的跨 Scene compositor 失败。
- **证据保留与清理**：最小关键片段 `/private/tmp/meiflow-evidence-b003-08836-20260814.3a96yi/b003-182340-182410-key.txt`，`68971` bytes，SHA-256 `1bf95a78ef07985ef16873129eb3d7078c944a6027e57ccb210fc9b66f13b009`；同目录保留 manifest。原始 `163469815` bytes relay 的 SHA-256 为 `f37e490f07ee4215e61f99161af7921d9165db86985a93e0d64105026fe4722c`，核对后已删除；重复宽时间窗和宽筛选也已删除。
- **`0.8.8-37` 实现边界**：稳定 shell base=`25.01`，startup=`25.02`，Mounted/Edge=`25.03`，可见 fan/More/orb=`25.05`（若实测 Dock 临时高于 25，则 Launcher 取 `dock+0.01`）；透明 Launcher baseline 仍低一档且不抢 key。AppSwitcher 视觉遮挡必须同时满足 `authorityResolved && authorityActive && exactApplicationKeyVisualEvidence`；普通 application/home transition 的 retained key window 必须忽略。实际 AppSwitcher 遮挡时底角手势直接拒绝，不能再只产生隐藏震动。
- **禁止扩大**：不创建第二 Scene、不改变 owner/provider、Registry、SurfaceLease、host surface、B-001 snapshot、B-005/B-006 Dock 或微信导航。不能把数值层级当作 Scene/surface 成功证据；本改动只处理已经确认存在且 reveal 成功的 SpringBoard 窗口视觉顺序。
- **离线/构建/上传结果**：相关 pure policy、source guard、完整本地测试与 `git diff --check` 已通过。候选包 `packages/com.xcode.meiflow_0.8.8-37_iphoneos-arm64e.deb`，Version=`0.8.8-37`、Architecture=`iphoneos-arm64e`、`547142` bytes、SHA-256 `06407273705d04c9fbfebb031f8c7a62d2f08f771a0b98088cd345af177facdf`、payload UUID=`77719EE7-BAFE-3CB7-A890-A25B853E43E4`；包内含 37 的 semantic+key 路由字符串。已通过现有 USB `iproxy` 上传到 `/var/mobile/meiflow-0.8.8-37.deb`，设备端大小、SHA-256、Package/Version/Architecture 与本地完全一致；尚未安装或重载。这些结果只证明合同被编码、打包和传输完整，不等于真机功能通过。
- **最小实机验收**：①全屏 B 中底角展开 fan，五项可见可选；②从 fan 打开 A 小窗，轻量小窗位于 B 全屏之上并可交互；③切 Mini、挂载各一次，仍在全屏之上；④进入真正 AppSwitcher，小窗/fan/Dock 视觉与输入一起隐藏，退出后恢复；⑤通知中心、控制中心各一次确认仍遮挡。记录精确开始/结束时间即可。

### D0.8 B-002 authority 取证结果与修复准入（0.8.8-2）

- **边界**：本轮只验证 B-002 的 AppSwitcher authority 与小窗遮挡。B-001 的 `A→B→任务卡 snapshot` 合同保持独立；`12:27:22` 以后自然出现的微信 navigation/头像事件不用于 B-002 判定。
- **采集与启动合同**：独立目录 `/private/tmp/meiflow-evidence-b002-n4HnHH`。SpringBoard 重载后 PID 2885 在 `12:18:00.290278` 输出 `task-bridge stage=hooks-installed`：`switcherTransitionDescription` 的 `class=SBTransitionSwitcherModifierEvent`、`selector=description`、`expectedTypes="@16@0:8"`，但 `exactClassImplementation=0`、`types=""`、`installed=0`；同一合同中的 front-display、scene、workspace hooks 均为 `installed=1`。
- **两轮正式复现**：第一轮 `12:26:44.868–12:26:58.494`，截图服务事件 `12:26:55.762`；第二轮 `12:27:04.118–12:27:09.014`，截图服务事件 `12:27:06.968`。两轮都是标准 `SBFluidSwitcherGesture / DeckSwipeUp`，`SBMainSwitcherWindow` 成为 application key，截图仍看到轻量小窗及其蓝色/橙色调试触控区。
- **authority/下游对时**：两轮均为 `observerInstalled=0`、`classifiedTransitionCount=0`、`active=0`、有效 `authorityResolved=0`、`occluded=0`；presenter 为 `before/afterOverlayAlpha=1`、`overlayHidden=0`、`interaction=1`。日志内层的 raw `resolved=1` 只是窗口负向状态已解析；对外有效 resolved 由 `stateResolved && observerInstalled` 计算，不能把两者混为一谈。
- **当前结论**：B-002 的视觉症状、系统 AppSwitcher 窗口和 MeiFlow authority 断点已形成证据闭环；问题发生在 authority 建立之前，不是 presenter 已执行 `alpha=0` 后仍被系统合成出来。源码同时显示 `MFSmallWindowTaskBridge` 只要其他任一 lifecycle hook 成功就把汇总 `hooksInstalled` 置真，后续调用直接返回；这与“switcher 类启动时尚不可用、随后不再安装”的设备合同吻合。
- **方案交叉核对**：方案 A 是把 switcher observer 的安装状态从其他 lifecycle hooks 中独立出来，在类/精确 ABI 可用时受控重试，继续使用现有 description 分类器；方案 B 是用 `SBMainSwitcherWindow` 可见/key 直接作为正向 authority；方案 C 是更换为另一套私有 workspace/transition selector。方案 B 会把窗口身份误当语义状态并破坏既有通知中心/控制中心边界，方案 C 的 ABI 面更大且目前无设备证据；当前只准入方案 A。
- **证据文件**：raw `423962540` bytes，SHA-256 `8a9ecaa5d02fd29d983666a733cd3b8aa130a8867bf4f96c05c5fd507548816c`；聚焦片段 `extracted/b002-122630-122730-focused.txt`，SHA-256 `8930051a4c269a77709386d11d253e6d3c5cbb7ff6ec57d092a36fa0bec1cc00`；reload 片段 SHA-256 `cf0b140eefa5108e60ef94aaaa97805ff44b731dcb167a2671985059331b9e88`。原始唯一 relay、两个关键片段和 manifest 暂保留；本目录未生成重复的全量时间导出，无额外大文件需要删除。
- **下一步**：只修改 authority hook 的安装生命周期并补最小源码测试；不得改 presenter、launcher、windowLevel 或窗口身份策略。构建下一序号包后，必须从 `sbreload` 前采集，验证 observer 最终安装、两次 transition 被分类、AppSwitcher 内 `occluded=1/alpha=0/interaction=0`，退出后恢复；通知中心、控制中心各做一次不误隐藏检查。

#### D0.8.1 B-002 第一次窄候选（0.8.8-3，已被设备证据否定）

- **改动边界**：只改 `MFSmallWindowTaskBridge` 的 hook 安装生命周期，并由已验证的 workspace prepare 与真实 `SBMainSwitcherWindow` 通知触发有限 late-class probe；二者都不发布正向 authority。Presenter、Launcher、windowLevel、transition 文本分类器和 B-001 snapshot 合同均未改变。
- **运行合同**：稳定 lifecycle hooks 与 switcher observer 独立；所有 runtime 检查/安装状态在主线程串行；startup 最多 6 次、late event 最多 6 次且 0.25 秒限频；exact method ABI 不符立即拒绝；`MSHookMessageEx` 每进程最多一次，只有 returned original、wrapper publication 与 forwarding target 都通过 post-check 才设置 `observerInstalled=1`，否则隔离并保持 fail-closed。
- **本地验证**：`tests/MFSmallWindowHardBoundarySourceTests.sh` 通过；现有 `tests/run.sh` 全部通过；Theos RootHide `arm64e` final package 编译成功。以上只证明源码/离线/构建合同，不等于设备私有 ABI 或 B-002 已通过。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-3_iphoneos-arm64e.deb`；control metadata `Version=0.8.8-3`、`Architecture=iphoneos-arm64e`；大小 `511504` bytes；SHA-256 `a5e47ce9eb5284ca0e78843a6e3d23c49d44cc42fc39f262dddc6617e4fe0faa`。
- **设备结果**：SpringBoard 重载后，startup 以及 `13:25:10–13:25:30` 正式 AppSwitcher 的 attempts 7–9 均为 `classAvailable=1`、`exactClassImplementation=0`、`types=""`、`mSHookCalled=0`、`observerInstalled=0`。`13:25:16.430467` AppSwitcher window 成为 application key，截图事件在 `13:25:23.200587`，小窗仍可见；`13:25:26.664671` 退出。该候选安全 fail-closed，但没有修复 B-002。
- **否定结论**：设备证据否定“目标类只在启动晚期才出现”这一关键前提；问题进一步收窄为 `description` 的继承 owner/发布方式。`0.8.8-3` 不再做第二轮，不继续消耗 event probe 预算。
- **证据与清理**：目录 `/private/tmp/meiflow-evidence-b002-0883.mybJvD`；raw `378784078` bytes，SHA-256 `d58e93326b5938a71f66bce86b0d1fb2026c8ad251c5fd4ea42668a6c19fc73e`；最小片段 `102591` bytes，SHA-256 `f37c062df4786930ed1954112d123b5aa04238ca134fe2e278af70b80aeff29e`；截图 SHA-256 `0366e491073e9a4248d619ff10175c021467d420ad9b1d671442632d31827fec`。已删除两个重复宽筛选文件，唯一 raw 暂保留至 B-002 关闭。
- **B-001 隔离**：本包没有修改 task/snapshot persistence；验收过程中不导航微信、不点 Dock。自然出现的微信事件只标污染，不用于 B-002 结论。

#### D0.8.2 B-002 继承 owner 候选（0.8.8-4，入口通过、行为失败）

- **方案边界**：遍历真实类继承链并记录所有含 `description` 的 selector/owner/types；如果最终 owner 是 `NSObject` 或 ABI 不等于 `@16@0:8`，立即拒绝且保持 authority 未安装。若 owner 是非 `NSObject` 私有父类且 ABI 精确，使用 Objective-C runtime 的 `class_addMethod` 只在 `SBTransitionSwitcherModifierEvent` 子类自身增加 override，原始父类 IMP 仅作转发目标，不调用 `method_setImplementation`，不影响兄弟类。
- **发布护栏**：`class_addMethod` 每进程最多一次；必须验证目标类出现 exact wrapper 且 forwarding target 有效，才设置 `observerInstalled=1`。任何失败进入 quarantine；现有 direct-method 路径仍保持单次 `MSHookMessageEx` 与 post-check。诊断只记录 owner、ABI 和布尔可用性，不再输出 IMP 地址。
- **本地验证**：针对性 `MFSmallWindowHardBoundarySourceTests.sh` 通过；Theos RootHide arm64e final package 编译成功。本轮未重复执行全量回归，符合最小测试约束。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-4_iphoneos-arm64e.deb`；control metadata `Version=0.8.8-4`、`Architecture=iphoneos-arm64e`；大小 `512328` bytes；SHA-256 `dbf34fd4abcdf1d3817409c8da4e6bc86f17052416dfb639bd600296527eacae`。
- **上传/采集状态**：Mac 已上传为 `/var/mobile/meiflow-0.8.8-4.deb`，设备端大小/SHA 与 Mac 一致；独立 raw 已于 `13:41:17` 从重载前开始写入 `/private/tmp/meiflow-evidence-b002-0884.9mEwSy/raw/idevicesyslog-live.txt`。等待用户手机端安装/重载。
- **实机结果**：`13:42:28.325718` 启动合同已为 `observerInstalled=1`、ABI `@16@0:8`、route `inherited-description-subclass-override-installed`，SpringBoard PID 3158 稳定。正式复现 `13:45:15–13:45:50` 中，`13:45:28.240664` AppSwitcher window 成为 application key，但小窗仍可见，`occluded=0/presenters=1`；截图事件 `13:45:38.928360`。用户明确本轮只看整个小窗是否隐藏，蓝橙触控可视化不单独验收。
- **失败断点**：同一进程在 `13:45:12`、尚无 presenter 时曾偶发成功分类并产生 `occluded=1`，说明子类 override 可被调用；正式进入 `13:45:28` 却没有匹配 description 调用。结论是“安装成功，但系统调用 description 的时机不可靠”，不得继续把日志描述方法当视觉生命周期入口。
- **证据**：`/private/tmp/meiflow-evidence-b002-0884.9mEwSy`；raw `358729401` bytes，SHA-256 `80ec61500bb6cd19c484bdf85c9c231d8fb39ffeab375c5157a9df97bf6786c4`；聚焦片段 `241399` bytes，SHA-256 `32dcc7ef4a9da6c859703a0c023e4880793afc71bb3aae35f6282b7ca7b082ac`；截图 SHA-256 `0eba5176fecf1fbf83b0577c618ed939d07cba889f633d4b6e844ba3169952ae`。唯一 raw 暂保留，relay 已停止。
- **B-001 隔离**：本轮不导航微信、不点 Dock；B-001 task/snapshot 合同未修改。

#### D0.8.3 B-002 精确 key-window 视觉门控（0.8.8-5，目标设备已通过）

- **证据选择**：多轮日志均显示精确 `SBMainSwitcherWindow` 的 retained/visible 状态并不能代表多任务活跃，但其 `did become application key` 与真实多任务截图稳定同步；通知中心和控制中心使用不同的精确 window class。故只把“精确 switcher window + 未隐藏 + alpha>0.01 + application key”作为 MeiFlow overlay 的视觉证据，不发布为 Environment 的语义 authority。
- **改动边界**：只改 Service 的视觉门控。目标 window 成为 key 时，Presenter/Launcher 复用已有可逆 alpha/input 保存逻辑；同一 window resign key 或 hidden 时恢复。不中止 session、不关闭小窗、不冻结/替换 surface、不改 Scene/Registry/任务卡、不改 windowLevel。`description` observer 保留作语义诊断与手势策略，但不再驱动视觉 alpha。
- **本地验证**：针对性 `MFSmallWindowHardBoundarySourceTests.sh` 通过；Theos RootHide arm64e final package 编译成功；未重复全量回归。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-5_iphoneos-arm64e.deb`；Version `0.8.8-5`、Architecture `iphoneos-arm64e`；大小 `512722` bytes；SHA-256 `2531ca5cfdcd3ade033ca5c3bf146a615f30ae7054de91121ecff6a6fcd2d821`。
- **安装/启动**：Mac 上传的 `/var/mobile/meiflow-0.8.8-5.deb` 与本地大小/SHA 一致；用户在手机端安装并于 `14:00:10` 完成 SpringBoard 重载。设备端 `dpkg-query` 为 `0.8.8-5`，SpringBoard PID 3267；启动合同 `observerInstalled=1`，初始 `occluded=0`。
- **目标设备验收**：用户标注窗口 `14:03:30–14:04:10`。正式 AppSwitcher 在 `14:03:52.042061` 成为 application key；`14:03:52.045186` 视觉门控记录 `presenters=1/applied=1`、`overlayAlpha=0`、`overlayInteractionEnabled=0`。`14:03:54.085777` resign 后记录 `overlayAlpha=1`、`overlayInteractionEnabled=1`，随后顶部拖动和右下角缩放均产生 began/ended，支持恢复后的交互仍可用。用户确认“多任务中隐藏、回桌面恢复”，B-002 结案。
- **证据与清理**：目录 `/private/tmp/meiflow-evidence-b002-0885.3bzUKs`。启动片段 `8266` bytes，SHA-256 `dec12e1c38f9a1742b78cffcbd0851859a2265842a682c9365c9445fb7032fd3`；验收片段 `112930` bytes，SHA-256 `34a32b3a20e274d023c82075f3299c096515ccc125250065c27ede416438bcea`。原始 relay 曾为 `364512438` bytes、SHA-256 `90174c358c800ca0c339990caa0941933bdf8f15518dc45fbd8a93773f33c506`；结案后已删除该大体量 raw，只保留 manifest 与两个唯一最小片段。蓝橙触控可视化位置仍按 B-004 后续处理。
- **边界**：通过项仅是 AppSwitcher 内隐藏及退出恢复；不把精确 window 信号升级为 transition 语义 authority，不改变通知中心/控制中心既有类别判断，也不据此宣称 B-001 任务卡快照已同步。

### D0.9 B-001 同 Scene 任务卡快照证据、否定候选与实机结案（0.8.8-5 -> 0.8.8-7）

- **正式复现**：用户标注 `14:12:50–14:13:20`；当前包 `0.8.8-5`，设备 iPhone16,1 / iOS 17.1.1。微信从会话列表进入聊天页后立即打开 AppSwitcher。两张截图分别确认实时轻量小窗为聊天页 B、微信任务卡仍为会话列表 A。
- **同一 Scene 证据**：全过程均为 `sceneID:com.tencent.xin-B4A1BC00-9B83-4FD1-9B2A-33B2F344D880`。`14:13:03.891820` floating owner committed；`14:13:07.481442` native navigation 前为 list/stack=1，`14:13:07.956151` settled 后为 chat/stack=2；`14:13:10.780168` 截图确认聊天页；`14:13:14.887635` 开始 AppSwitcher，`14:13:14.943815` 对同一 Scene 读取 snapshot `F8BC6094-F799-4954-8D80-76258EC91243`，`14:13:14.945542` 明确 `failed to load snapshot image`；`14:13:19.447444` 截图确认任务卡仍为列表页。
- **结论**：B-001 症状、同 Scene、页面先 settled、随后任务 snapshot load failure 已闭环；不是重复 Scene，也不是 B-002 overlay 未隐藏造成的判读。现有代码只在 floating commit 做一次 `ensure-switcher-task-exists`，导航 settled 到 AppSwitcher 前没有任务快照刷新，因此准入窄候选；但“系统为何丢失该 snapshot 文件”的更深层私有实现仍不猜测。
- **证据与清理**：目录 `/private/tmp/meiflow-evidence-b001-0885.MR5wmp`；最小日志 `extracted/b001-141250-141320-minimal.txt` 大小 `825694` bytes、SHA-256 `e76977f6ae759e4a11e4c2649dc6cc394ddbc4a9252ffe44faa3aae144d43c20`；聊天页截图 SHA-256 `fbc4eeec4e3d568640c41f5019d9e2620cf0a5ce837221c9255c9e2bc8db431d`，任务卡截图 SHA-256 `af9a636ab20468a2c39ac2972d7d8fe2b81be773bec5ef0e016910cade13e411`。原始 raw `179500527` bytes 提取并哈希后已删除，只保留 manifest、最小片段和两张截图。
- **候选改动**：TaskBridge 弱引用已受保护的会话；在 `SBSceneLayoutWorkspaceTransaction _prepareScenesForTransition` 调用原实现前，以及精确 `SBMainSwitcherWindow` became-visible/key 兜底处，调用同一现有 ABI-gated snapshot persistence。0.25 秒内重复触发合并；明确不创建 Scene、不执行 task existence mutation、不执行 switcher order mutation。completion 参数的私有 block ABI 未由 method encoding 证明，因此继续传 `nil`，不猜 block 签名。
- **本地验证**：`tests/MFSmallWindowHardBoundarySourceTests.sh` 通过；RootHide arm64e final package 编译成功。候选包 `packages/com.xcode.meiflow_0.8.8-6_iphoneos-arm64e.deb`，Version `0.8.8-6`、大小 `514384` bytes、SHA-256 `9016fee01095a1b95f7f04b5f150eda8e70ae05365cf9a1ca769268adebe08be`。这些只证明源码守卫/构建合同，不等于设备任务卡已更新。
- **上传状态**：已通过现有 USB `iproxy` 上传到 `/var/mobile/meiflow-0.8.8-6.deb`；设备端复核大小 `514384` bytes、SHA-256 `9016fee01095a1b95f7f04b5f150eda8e70ae05365cf9a1ca769268adebe08be`，与 Mac 完全一致。上传成功不等于安装、注入或功能通过。
- **`0.8.8-6` 设备结果（已否定）**：用户窗口 `14:34:40–14:35:50`。同一 Scene 在 `14:34:56.757554` 已 settled 到 chat；`14:35:01.763427` 候选刷新确实触发，`contextCreated=1`，但 `saveSnapshotForSceneHandle:context:completion:` 抛 `NSInvalidArgumentException`，由于旧实现把全部步骤包在同一个 `@try`，导致 `snapshotCreated=0`，两个 suspend-save fallback 均未执行。系统在 `14:35:01.818030` 继续选择创建于 `14:34:50` 的旧 snapshot，并于 `14:35:01.829528` load failure。用户确认任务卡仍为 A；`14:35:15.746692` 退出后 overlay 恢复，小窗保持 B。
- **`0.8.8-6` 证据与清理**：目录 `/private/tmp/meiflow-evidence-b001-0886.ndEzQi`；最小日志 `133637` bytes、SHA-256 `3b91240cc562cdb6a8b6d5bc2b15fa0f9a2f90feba3573564b98db4aadf53810`；任务卡 A 截图 SHA-256 `afa3b8dff11630705458d7008bb76fb7f785d2ab0bd0529ca81cd25c111d0da9`，桌面实时 B 截图 SHA-256 `74f258d07209be3cd3eed1a82cc3661e942444ab1bb630b8b5e0f97e7ff3a3be`。453MB raw、3.1MB focused raw、77MB 宽时间窗和重复 key extract 在哈希/最小证据确认后均已删除。
- **`0.8.8-7` 窄修正**：不增加刷新次数、延时或缓存清理；把 foreground/context/context-save/newSnapshot/application suspend-save/handle suspend-save 拆成六个独立 ABI-gated `@try`，前一步异常不再吞掉后续 fallback，并输出逐步 attempted/succeeded/exception 字段。删除所有 workspace prepare 的宽 snapshot refresh，只保留精确 AppSwitcher window became-visible/key 的去重刷新。
- **`0.8.8-7` 本地验证与上传**：硬边界源码测试通过；RootHide arm64e final package 编译成功。包 `packages/com.xcode.meiflow_0.8.8-7_iphoneos-arm64e.deb`，Version `0.8.8-7`、大小 `515350` bytes、SHA-256 `3f0b89d70855be36fd69a8778ff366d3e4828d645d4e8a12baa46d158b487825`。已通过现有 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-7.deb`，设备端大小和 SHA-256 与 Mac 一致。
- **`0.8.8-7` 安装状态**：用户于 `14:46:40` 确认 SpringBoard 重载完成；设备 `dpkg-query` 为 `0.8.8-7`，新 SpringBoard PID `3518`。bridge/QuickReply server 于 `14:46:25.704` 启动，TaskBridge 于 `14:46:33.826` 建立启动合同，Launcher/SmallWindow service 于 `14:46:34.324` 启动。
- **`0.8.8-7` 目标设备验收**：用户窗口 `14:48:00–14:48:45`。`14:48:11.523936` floating commit；`14:48:16.778740` chat B settled；`14:48:20.167079` 精确 AppSwitcher window 触发 snapshot-only refresh。context-save 仍抛 `NSInvalidArgumentException`，但新异常隔离允许 `newSnapshot` 继续，`snapshotCreated=1`，随后 `SBApplication saveSuspendSnapshot:forSceneHandle:` attempted/succeeded=`1/1`；`14:48:20.208347` AppSwitcher 记录 `image loaded from existing XB cache`。用户确认任务卡显示 B；`14:48:27.618929` 退出后 overlay 恢复，B 正常交互。B-001 结案。
- **成功证据与清理**：证据目录 `/private/tmp/meiflow-evidence-b001-0887.LBtgpF`；最小成功链 `extracted/b001-144811-144827-minimal.txt` 大小 `494976` bytes、SHA-256 `07370b89f7b6603dc2c81ac24eb4138d4d57d383016f8f92ad3a948e648cec0f`。原始 raw `332295760` bytes、SHA-256 `70da41c9692d80cb5ce679e79f4556bf765e721156d6f7ff02d0ab194d6bda90`，最小证据确认后删除。通过项只覆盖同 Scene A->B 后首次 AppSwitcher task card 同步、退出恢复和 B 可交互；不扩展为 B-005/B-006/B-007 已通过。

### D0.10 B-006 持久 Dock 自动重绑定与 B-005 chat-to-chat 边界（0.8.8-7）

- **产品合同（用户确认）**：Dock 不是 generation 临时 UI。手机关机重启、微信被杀或微信进程换代后，历史 Dock 头像仍应保留；再次打开微信小窗时必须自动恢复当前进程可用的会话锚点，不要求用户先进入会话列表或逐个点进聊天。只有头像已显示且已完成当前 generation 原生重绑定时才允许交互；未重绑期间必须明确禁点，不能把旧 handle 发送给新进程。
- **本轮步骤与证据**：用户窗口 `15:10:00–15:11:00`。新微信 PID 3614 在 `15:10:02.802965` 完成 generation replacement，`15:10:04.938793` 首 snapshot 为 `revision=1/items=0`。用户从列表进入 A 后变为 1 项，再进入 B 后变为 2 项，证明当前实现只会在原生聊天导航 observation 后恢复对应持久记录，并未自动重绑定历史 Dock。
- **B-005 最终单击样本**：`15:10:49.701398` Dock activation 入队；`15:10:49.710873` chat-push preflight 全部通过；原生 sequence 6 returned、targetObserved=1、sequenceMatched=1，但调用前后及 450ms settled 均为 stack=2、同一个 top token，`topChanged=0`；`15:10:50.184631` ACK 为 `success=no/reason=settle-failed`。因此点击、IPC、opaque handle、当前锚点、ABI/full-hook 与原生返回均不是本次断点；短 selector 在已有 chat top 上没有替换页面。
- **持久化结构边界**：`sessions-v1.plist` 只保存 device-local keyed HMAC、头像和顺序/计数；HMAC 用于新 `CContact` 出现后的相等匹配，不能反向还原微信用户名或构造 `CContact`。所以“磁盘有头像”不等于“新进程已具备可点击的 targetContact/navigation/manager”。
- **存储所有权已证实错误**：旧 raw 在 `12:04:03.324385/329460` 与 `13:47:00.013066/021020` 两次记录 `WeChat(WCPureExtension.dylib)` 以 `DeleteBizUnknowFile` 删除 `MeiFlowQuickReplyDiagnostics/wechat-stable-identity-hmac-v1.key` 和 `MeiFlowQuickReply/sessions-v1.plist`。这不是“可能丢失”，而是当前设备上的确定清理行为；密钥被删还会使后续 generation 生成不同 HMAC，历史稳定标识也随之失配。因此 B-006 第一阶段必须把密钥和 value-only Dock 快照迁到 SpringBoard/MeiFlow 所有的受保护路径，微信进程只通过已认证握手取得本代计算所需的密钥和历史 opaque handle，不再把长期状态写入微信容器。
- **竞争方案**：A）新进程就绪后有限枚举微信会话对象，对每个对象走现有严格 stable-identity/kind/brand/avatar 证据，再用 HMAC 匹配历史项；B）持久化可逆但设备保护的微信定位值，再由精确 contact manager 查询；C）只在微信会话列表的数据源完成加载后被动批量重绑。A 不新增明文身份持久化、重启可自动完成，但需要证明有限枚举和 service 获取 ABI；B 启动最快但扩大敏感持久化面且仍依赖 contact manager；C 私有调用更少，但是否无需用户显示列表尚无证据。当前优先核实 A，B 不准入，C 作为对照。
- **下一步准入**：先完成不依赖微信私有 ABI 的存储所有权迁移，并做只读、版本钉死、数量有上限的 runtime 合同诊断，确认 `MMServiceCenter` 的 service 获取、`MMNewSessionMgr` 的会话数量/索引和返回 `CContact` 身份；诊断阶段不打开聊天、不改变 active session、不发布可点击状态、不读/记录用户名或消息内容。只有 ABI、对象类型、数量边界、HMAC 匹配率和主线程时序经设备证实后，才实现自动重绑定。视觉恢复与交互恢复分两轮验收，不能因头像已恢复就提前把 Dock 标记可点击。
- **`0.8.8-8` 取证边界**：为避免在一个候选中同时改变存储、握手、快照和交互四层合同，本版只在原有 capability-only 扫描加入 `MMServiceCenter/getService:` 与 `MMNewSessionMgr/GetSessionCount`，并为所有候选记录经过 arm64e pointer-auth strip 后的 image offset。所有新日志保持 `observerOnly=1/privateInvocation=0/contentCaptured=0`；本版不调用这两个 selector、不枚举会话、不迁移文件、不改变头像显示/禁点或聊天导航。因此它只用于决定下一版能否准入存储迁移和自动重绑，不能被描述为 B-006 已修复。
- **`0.8.8-8` 本地验证与上传**：`git diff --check` 与 `./tests/run.sh` 全部通过；RootHide arm64e final package 构建成功。包 `packages/com.xcode.meiflow_0.8.8-8_iphoneos-arm64e.deb`，Version `0.8.8-8`、大小 `515876` bytes、SHA-256 `1d69b084cb7231406f50da4e42e4dc6e92cf491e736e675ff9f331450f076c93`。已通过现有 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-8.deb`，设备端大小与 SHA-256 一致；尚未安装/重载/真机取证。
- **`0.8.8-8` 真机 ABI 结果**：用户标注 `16:45:30–16:45:55`，设备 syslog 实际为 `15:45:30–15:45:55`，两者固定相差一小时；微信 PID 4047 于 `15:45:36.749921` 启动。scan 1/2/3 三次一致：`MMServiceCenter -getService:` 为 `@24@0:8#16`、owner `MMServiceCenter`、image `WeChat`、offset `361439024`；`MMNewSessionMgr -GetSessionCount` 为 `I16@0:8`、image `WeChat`、offset `64871392`；`-GetSessionAtIndex:` 为 `@20@0:8I16`、image `WeChat`、offset `64871456`。全部日志均为 `observerOnly=1/privateInvocation=0/contentCaptured=0`；随后 hello/handshake 成功，首 snapshot 仍为 `revision=1/items=0`。这只准入下一阶段一次性只读调用，尚未证明 service center/manager/索引返回对象的运行时类型。
- **`0.8.8-8` 证据与清理**：目录 `/private/tmp/meiflow-evidence-b006-0888.t0XKjD`；最小证据 `extracted/b006-154530-154555-minimal.txt` 为 `6880` bytes、SHA-256 `8d51b5a9803b1278af0626ffdc994aa284a9f280f02c7d7619dd3b911ed920fc`。raw 曾为 `175874290` bytes、SHA-256 `d566d9f7f373450340a9017f3e1d5466f08b5b7caf1549faed67538367bcb0ac`，核对最小片段后已删除。
- **`0.8.8-9` 一次性只读返回合同**：新增独立 `MFWeChatSessionInventoryProbe`，不放宽 Stage-A capability scanner。仅在 exact WeChat `8.0.75.33`、主线程、`defaultCenter/getService:/GetSessionCount/GetSessionAtIndex:` 的 owner/types/image/offset 全部等于 `0.8.8-8` 三次设备证据时，启动 6 秒后执行一次。它先验证 service center 和 session manager 的 exact runtime class；reported count 超过 4096 立即停止；否则最多抽样前 32 项，只统计 nil、exact `CContact`、其他 runtime class 和异常数量。禁止读取对象字段/KVC、用户名、昵称、头像或消息，禁止发布 snapshot、导航或持久化。此包只决定自动重绑的对象入口，不是 B-006 行为修复。
- **`0.8.8-9` 本地验证与上传**：新增边界源码护栏并纳入 `tests/run.sh`；完整既有测试通过后才由串联 `&&` 进入 RootHide arm64e final build。包 `packages/com.xcode.meiflow_0.8.8-9_iphoneos-arm64e.deb`，Version `0.8.8-9`、大小 `517200` bytes、SHA-256 `f3e9b8b640cc9ef09aad28ed156a3b3206d3416105fc3bb0f7c628d2126d09f9`。已上传 `/var/mobile/meiflow-0.8.8-9.deb`，设备端大小与 SHA-256 一致；尚未安装/重载/真机调用。
- **`0.8.8-9` 真机结果（`16:17:10–16:17:50`）**：微信新进程 PID `4177` 于 `16:17:21.617317` 安排一次性取证，`16:17:27.622446` 完成：`defaultCenterReturned=1`，但 `serviceCenterExactClass=0`，因此 fail-closed，未调用 `getService:`，其后 count/sample 均未执行；`exceptionCount=0`、`snapshotPublished=0`、`navigationMutated=0`。这只证明 exact-class 门不成立，不能在未记录实际类名时猜成子类、代理或错误对象。最小证据 `extracted/b006-161710-161750-minimal.txt` 为 `1602` bytes，SHA-256 `bb91ae7984a81360e5e0896e0f05b48d4a26a9bf1758ebe5471309b5a79de08c`；原始日志 `65718221` bytes、SHA-256 `a3cb54015880edda5ae5603411928779f9d3755699c2364710a59f6caef4c3f1`，提取后删除。
- **`0.8.8-10` 准入边界**：下一版只补 `defaultCenter`/session-manager 实际 runtime class、是否为预期类或其子类及有限 superclass 链。仅当运行时证明对象为预期类族时，才继续沿已验证 ABI 调用下一层；否则继续 fail-closed。仍禁止读取字段/KVC、联系人标识、昵称、头像或消息，禁止发布 Dock snapshot、持久化和导航。该包仍是取证，不是 B-006 修复。
- **`0.8.8-10` 实现、验证与上传**：`MFWeChatSessionInventoryProbe` 记录 service center/session manager 实际 runtime class 和最多 8 层 superclass chain，同时保留 exact-class 字段；下一层私有调用只在 runtime class chain 真实包含预期类时准入，类名相似不构成证据。针对性源码边界测试与现有 `tests/run.sh` 全部通过，RootHide arm64e final 构建成功。包 `packages/com.xcode.meiflow_0.8.8-10_iphoneos-arm64e.deb`，大小 `517668` bytes、SHA-256 `52222259c9fc207704cf11dd9b970569c4045ffcb364de02e4ad4264768a822f`；已上传 `/var/mobile/meiflow-0.8.8-10.deb`，设备端大小及 SHA-256 一致，尚未安装/重载/真机调用。
- **`0.8.8-10` 真机结果（`16:25:00–16:25:30`）**：微信新进程 PID `4263` 于 `16:25:15.072064` 完成一次性取证：`defaultCenterReturned=1`，实际 `serviceCenterClassChain=MMContext>NSObject`，`serviceCenterExactClass=0/serviceCenterClassFamily=0`；因此正确 fail-closed，未调用 `getService:`，无异常、snapshot 发布或导航改动。这已经排除“仅是 MMServiceCenter 普通子类导致 exact 门过严”的候选。最小证据 `extracted/b006-162500-162530-minimal.txt` 为 `1755` bytes、SHA-256 `1532021682df0b33da51773b76566c62925123a9c1880e2163a86420310f637b`；raw 为 `57604614` bytes、SHA-256 `69f6f83e9d44aa31d164bdade42d405f62746b9efd13d90289b8564672f4f67d`，提取后删除。
- **`0.8.8-11` 准入边界**：只在 capability scanner 增加 `MMContext -getService:`，记录其 method 是否存在、直接 owner、types、参数数、实现镜像及 arm64e 归一化偏移；不新增任何私有调用，不枚举对象、不读取字段、不发布 Dock snapshot、不持久化、不导航。只有 `MMContext` 接收者合同经设备确认后，下一版才可讨论一次性 service lookup。
- **`0.8.8-11` 实现、验证与上传**：capability scanner 已加入 `MMContext -getService:`，仍保持 `observerOnly=1/privateInvocation=0/contentCaptured=0`；`0.8.8-10` 的一次性 inventory 继续在 `MMContext` 非 `MMServiceCenter` 类族时 fail-closed。相关 integration/session-inventory 源码护栏通过；本轮未重复刚刚已通过的完整测试集。RootHide arm64e final 构建成功，包 `packages/com.xcode.meiflow_0.8.8-11_iphoneos-arm64e.deb`，大小 `517706` bytes、SHA-256 `5013056445ffa36de3cef07747666126891a25ef6ca3750a80baa2296b127dbb`；已上传 `/var/mobile/meiflow-0.8.8-11.deb`，设备端大小与 SHA-256 一致，尚未安装/重载/真机扫描。
- **`0.8.8-11` 真机结果（`16:32:30–16:33:00`）**：微信新进程 PID `4364` 的 scan 1/2/3 三次一致证明 `MMContext -getService:` 存在，direct owner=`MMContext`、types=`@24@0:8#16`、args=`3`、image=`WeChat`、arm64e 归一化 offset=`361882672`；全程 `observerOnly=1/privateInvocation=0/contentCaptured=0`。这建立了 `MMContext` 接收者自己的调用合同，不能再复用旧 `MMServiceCenter` IMP。最小证据 `extracted/b006-163230-163300-minimal.txt` 为 `3285` bytes、SHA-256 `68858166be054707c2cbfbb0f27719bfd78ca2106aada7533032523517b2229f`；raw 为 `94971798` bytes、SHA-256 `01510cab4830421d7f497b18d81aca5fbca8754a2098ad7afb5315b7750ccd74`，提取后删除。
- **`0.8.8-12` 准入边界**：一次性取证器仍先按已验证的 `MMServiceCenter +defaultCenter` 合同取得返回值，但返回值必须 exact `MMContext`；随后只允许使用设备三次证明的 `MMContext -getService:` 自有 IMP 查询 `MMNewSessionMgr`。返回对象先记录 runtime class chain，只有属于 `MMNewSessionMgr` 类族才读取 count；count 必须不超过 4096，且最多抽样前 32 个对象的 runtime class。禁止字段/KVC、身份、昵称、头像、消息读取，禁止 snapshot、持久化和导航；仍不是 B-006 功能修复。
- **`0.8.8-12` 实现、验证与上传**：一次性取证器已改为 exact `MMContext` receiver + device-proven `MMContext -getService:` IMP/ABI/image/offset；不再把 `MMServiceCenter` 的实例 IMP 用于 `MMContext`。session manager 类族、count 4096 上限和 32 项 runtime-class 抽样门保持不变。`git diff --check`、QuickReply integration 与 session-inventory 源码护栏通过，RootHide arm64e final 构建成功。包 `packages/com.xcode.meiflow_0.8.8-12_iphoneos-arm64e.deb`，大小 `517704` bytes、SHA-256 `3e48fcb9fbe6bff91ab7b0e1af6fb190f3d11f45a6765c40e706698b6cb54c52`；已上传 `/var/mobile/meiflow-0.8.8-12.deb`，设备端大小与 SHA-256 一致，尚未安装/重载/真机调用。
- **`0.8.8-12` 真机结果（`16:45:05–16:45:35`）**：微信新进程 PID `4454` 于 `16:45:23.734686` 完成一次性调用：`contextExactClass=1/getServiceReturned=1`，无异常；返回对象实际为 `MMServiceWrapper>NSProxy`，不属于 `MMNewSessionMgr` 类族，所以 count 和 sample 均被门控阻止。由此已证实微信服务查询返回代理包装器，不能直接把它当真实 manager，也不能跳过类型门。最小证据 `extracted/b006-164505-164535-minimal.txt` 为 `1736` bytes、SHA-256 `861653c51edf64c7091d6e56bf1fe193c3f131f861b7bc4f3e916d8ed1a78f57`；raw 为 `64493760` bytes、SHA-256 `c4ac49d55ea3eb964dc0396ebf5a1170ee090aea9ae51476b98b5a41b9a0ac40`，提取后删除。
- **公开方案交叉核对**：对 GitHub 的 `MMServiceWrapper/MMContext/MMNewSessionMgr` 组合检索没有找到与当前 iOS 微信 exact build 对应、可核验的私有实现，命中主要是无关的微信公开服务端 SDK。因此不采用公开片段推断代理转发语义，继续以设备 runtime ABI 为主。
- **`0.8.8-13` 准入边界**：capability scanner 只新增 `MMServiceWrapper -GetSessionCount/-GetSessionAtIndex:/-methodSignatureForSelector:/-forwardInvocation:` 四项，记录 method availability、direct owner、types、args、image、normalized offset；不调用这四个 selector，不读取 wrapper ivar/target，不枚举会话、不读取内容、不发布 snapshot、不持久化、不导航。仅当设备证明 wrapper 目标 selector 或完整 forwarding surface 后，下一版才讨论一次性代理调用。
- **`0.8.8-13` 实现、验证与上传**：上述四项已加入 capability scanner，原有 `0.8.8-12` inventory 继续在 wrapper 非 `MMNewSessionMgr` 类族时 fail-closed。`git diff --check`、QuickReply integration 与 session-inventory 源码护栏通过，RootHide arm64e final 构建成功。包 `packages/com.xcode.meiflow_0.8.8-13_iphoneos-arm64e.deb`，大小 `518020` bytes、SHA-256 `83c5f189ca8095f31e9a414131e371bbb276d27da3ac1507baba61360b8f5993`；已上传 `/var/mobile/meiflow-0.8.8-13.deb`，设备端大小与 SHA-256 一致，尚未安装/重载/真机扫描。
- **`0.8.8-13` 真机结果（`16:51:30–16:52:00`）**：微信新进程 PID `4540` 的 scan 1/2/3 三次一致：wrapper 不直接实现 `GetSessionCount/GetSessionAtIndex:`；但 direct 实现 `methodSignatureForSelector:`（types=`@24@0:8:16`、owner=`MMServiceWrapper`、image=`WeChat`、offset=`361826088`）和 `forwardInvocation:`（types=`v24@0:8@16`、owner=`MMServiceWrapper`、image=`WeChat`、offset=`361826284`）。这证明存在完整的代理转发表面，但不证明两个目标 selector 一定获准或签名正确。最小证据 `extracted/b006-165130-165200-minimal.txt` 为 `8084` bytes、SHA-256 `ac722c08518e6a5046f421b0924f64c6e17be3be97a6d06bd4267e649bd8f7c3`；raw 为 `120127855` bytes、SHA-256 `832d3d24a797fdee7851c6c9b0bd21b90e8bca9984cd907b91ba2beb9dd8e7e2`，提取后删除。
- **`0.8.8-14` 准入边界**：在 exact wrapper 和 exact `methodSignatureForSelector:` owner/types/image/offset 全相等时，仅查询 `GetSessionCount` 与 `GetSessionAtIndex:` 的 `NSMethodSignature`；只记录是否返回、return type、argument count 和每项 argument type。禁止发送 count/index 消息、禁止手动构造 invocation、禁止读取 wrapper target/ivar、会话身份或内容，禁止 snapshot、持久化和导航。只有两份代理签名与真实 `MMNewSessionMgr` ABI 完全一致后，下一版才讨论一次性 forwarding 调用。
- **`0.8.8-14` 实现、验证与上传**：一次性 inventory 已加入 exact wrapper + device-proven `methodSignatureForSelector:` IMP 合同；只查询 count/index 的 `NSMethodSignature` 并记录类型摘要。实际 count/index 调用仍严格位于 `sessionManagerClassFamily` 门之后，wrapper 不会进入。`git diff --check`、QuickReply integration 与 session-inventory 源码护栏通过，RootHide arm64e final 构建成功。包 `packages/com.xcode.meiflow_0.8.8-14_iphoneos-arm64e.deb`，大小 `517646` bytes、SHA-256 `3a4555dc8a50e6619dc1ff0c4501d46cd0b074b6fb5378e92ac5ca01338d7c25`；已上传 `/var/mobile/meiflow-0.8.8-14.deb`，设备端大小与 SHA-256 一致，尚未安装/重载/真机签名查询。
- **`0.8.8-14` 真机结果（`17:03:10–17:03:30`）**：微信新进程 PID `4639` 于 `17:03:26.983959` 返回两份 exact wrapper 签名：count=`return=I;args=2;types=@,:`，index=`return=@;args=3;types=@,:,I`，分别与真实 manager 的 `I16@0:8` 和 `@20@0:8I16` 完全一致；`exceptionCount=0/countReturned=0/sampledCount=0`，证明本版未调用目标 selector。最小证据 `extracted/b006-170310-170330-minimal.txt` 为 `1913` bytes、SHA-256 `b004ffbd0f253314150b31042c31fdcaa9007366455c692c8455cd3f5325994f`；raw 为 `56350801` bytes、SHA-256 `8483f70edd684e66ab50d74249b45c0739e87c91d5b434af7aaaea56d4cb2e33`，提取后删除。
- **`0.8.8-15` 准入边界**：exact wrapper 且 count/index 两份 runtime signature 完全匹配时，使用正常 `objc_msgSend` 进入 `NSProxy` forwarding，禁止把真实 manager IMP 套到 wrapper。先调用一次 count，异常或 count>4096 立即停止；否则最多 index 前 32 项，仅统计 nil/exact `CContact`/其他 runtime class。禁止字段/KVC、身份、昵称、头像和消息读取，禁止 snapshot、持久化和导航；本版仍只验证枚举对象入口，不是 B-006 自动重绑修复。
- **`0.8.8-15` 实现、验证与上传**：已实现 direct-manager 与 proxy-forwarding 两条互斥路由。wrapper 仅在 exact class 且两份 signature 全匹配时使用 `objc_msgSend` 正常转发；真实 manager 才使用已验证 IMP。count 4096 上限、32 项抽样与无身份/内容读取边界保持不变。`git diff --check`、QuickReply integration 与 session-inventory 源码护栏通过，RootHide arm64e final 构建成功。包 `packages/com.xcode.meiflow_0.8.8-15_iphoneos-arm64e.deb`，大小 `518288` bytes、SHA-256 `16be7b66d2d78b15959f7f2e459423118ed8a79d24a829ca8b6955093816aca4`；已上传 `/var/mobile/meiflow-0.8.8-15.deb`，设备端大小与 SHA-256 一致，尚未安装/重载/真机代理枚举。
- **`0.8.8-15` 真机结果（`17:16:30–17:16:55`）**：微信新进程 PID `4750` 于 `17:16:48.044651` 完成 exact NSProxy forwarding：`reportedCount=258/countWithinBound=1`，最多 32 项抽样全部非 nil，`returnedClasses=MMSessionInfo`、`exactContactCount=0/otherClassCount=32/exceptionCount=0`。这证明 `GetSessionCount/GetSessionAtIndex:` 可安全枚举 `MMSessionInfo`，同时否定“索引直接返回 CContact”的假设；仍未读取身份/内容、发布 snapshot 或改变导航。最小证据 `/private/tmp/meiflow-evidence-b006-08815-20260813-1714/extracted/b006-171630-171655-minimal.txt` 为 `1840` bytes、SHA-256 `0005a35a4e060018084cd69acfcf83becf31edba4613e49d6a287312ba394212`；raw 为 `65137550` bytes、SHA-256 `e8325ac5660680b26fe1ee306a1dc41a0cc099cc8c469ccfa6ad6b645545b58a`，提取后删除，采集器已停止。
- **`0.8.8-16` 准入边界**：仅当 bounded index 抽样实际观察到 exact `MMSessionInfo` 时，读取该类最多 64 个 direct method 与最多 64 个 direct property 的 Objective-C runtime 元数据；方法仅记录 selector/types/argument count/owner/image/normalized offset，属性仅记录 name/attributes，并明确截断状态。禁止调用任何新增 selector、读取 ivar/property 值、身份或内容，禁止 snapshot、持久化和导航。本版只用于确认 `MMSessionInfo -> CContact/稳定身份` 的候选入口，不是自动重绑定实现。
- **`0.8.8-16` 实现、验证与上传**：ABI 元数据盘点只在抽样真实出现 exact `MMSessionInfo` 后运行；方法/属性各自最多检查并输出 64 项，直接 method 记录 selector/types/args/owner/image/normalized offset，property 只记录声明 attributes。源码中没有新增 selector 调用或 value/ivar/身份/内容读取。session-inventory 与 QuickReply integration 源码守卫、`git diff --check` 通过，RootHide arm64e final 构建成功。包 `packages/com.xcode.meiflow_0.8.8-16_iphoneos-arm64e.deb`，Version `0.8.8-16`、大小 `518884` bytes、SHA-256 `4d02c3c649558673c8cb44738938ccc90ed4375cc0b75beb7d0e1c23b9c3598a`；已上传 `/var/mobile/meiflow-0.8.8-16.deb`，设备端大小和 SHA-256 一致，尚未安装/重载/真机 ABI 盘点。
- **`0.8.8-16` 真机结果（`17:31:40–17:32:05`）**：微信新进程 PID `4856` 于 `17:31:58.578–582` 输出 exact `MMSessionInfo` 元数据。关键 direct getter：`m_contact` types=`@16@0:8`、owner=`MMSessionInfo`、image=`WeChat`、normalized offset=`66321956`，对应 property 明确为 `T@"CContact"`；`m_nsUserName` types=`@16@0:8`、owner=`MMSessionInfo`、image=`WeChat`、offset=`66321860`，property 为 `T@"NSString"`。本轮未调用 getter、未读取/记录身份值。完整 bounded ABI 摘录 `/private/tmp/meiflow-evidence-b006-08816-20260813-1730/extracted/b006-173140-173205-abi.txt` 为 `34024` bytes、SHA-256 `0423ca063d4e7a7a4f110b649f8259125c6a3fe341659cf8d0bc791bd3683dd6`；raw 为 `61338202` bytes、SHA-256 `105940bfa0584d0332d0697540bb8eb034f0cb72bbe203e6eadf1ca8361db125`，提取后删除，collector 已退出。
- **username / 昵称产品合同（用户确认）**：`m_nsUserName` 归类为 `internalUsername`，只供内部会话匹配与重绑定；它不是用户昵称，也不是本阶段要获取的用户微信号，当前前端/Dock 不展示。未来可能展示的是独立 `nickname` 字段；`displayName` 只能作为界面派生值，不能代替昵称原始字段。最终内部数据层需保留完整 `internalUsername + nickname`，但禁止日志输出原值、写入会被微信清理的容器或放入 UI accessibility；不采集、不设计微信号字段。二者后续只能进入已认证 IPC 与 SpringBoard 所有的受保护持久层。`CContact` 本体仍只作为当前微信 process generation 的弱原生锚点，不得持久化或跨代传输。
- **`0.8.8-17` 准入边界**：在 exact `MMSessionInfo` receiver 上，`m_contact` 与 `m_nsUserName` 必须分别满足本轮证明的 owner/types/image/offset，才允许最多 32 项一次性 getter 调用。contact 只统计 nil/exact `CContact`/其他 class；internal username 在微信进程内取得完整 `NSString`，但本诊断只输出 nil/type/空值/长度分桶，原值立即丢弃且不记录、不显示、不持久化、不传输。只有实际取得 exact `CContact` 后，才允许对 `CContact/CBaseContact` 做有界 runtime 元数据扫描，候选名仅限包含 `nick` 的 method/property；只记录 selector/types/owner/image/offset 或 property attributes，不调用候选 getter、不读取昵称值，也不搜索微信号/alias。此包只证明自动重绑和后续内部数据接线的值/ABI 合同，不修改 transport/store/UI。
- **`0.8.8-17` 实现、聚焦验证与上传**：已实现上述 exact getter 合同、最多 32 项分类，以及只在返回 exact `CContact` 后运行的 `CContact/CBaseContact` 昵称 ABI 元数据盘点。method/property scan 分别上限 1024/256、只输出名称包含 `nick` 的最多 32 个候选；候选 getter 调用数、昵称值读取数和微信号/alias 目标数均为 0。异常与合法 nil 已分开统计，避免把 getter 异常误写为空值。session-inventory 与 QuickReply integration 两项源码护栏、`git diff --check` 通过，RootHide arm64e final 构建成功。包 `packages/com.xcode.meiflow_0.8.8-17_iphoneos-arm64e.deb`，Version `0.8.8-17`、大小 `521050` bytes、SHA-256 `d7caa4f8289e399a3e82fc8d9d7a9593302527b980caa9236bfbd00b05a0136b`；已上传 `/var/mobile/meiflow-0.8.8-17.deb`，设备端大小和 SHA-256 一致，设备当前仍为 `0.8.8-16`，尚未安装/重载/真机取证。
- **`0.8.8-17` 真机结果（`17:52:10–17:52:30`）**：微信新进程 PID `4959` 于 `17:52:21.556` 完成 exact proxy enumeration：`reportedCount=258/sampledCount=32`；32 项 `m_contact` 全部正常返回 exact `CContact`，32 项 `m_nsUserName` 全部返回非空 `NSString`，零 nil、零非字符串、零异常，原值未记录/展示/持久化/传输。昵称 ABI 元数据完整扫描 `CContact` 376 个 direct method/99 个 property 与 `CBaseContact` 179/47 项且未截断；两层均出现 `m_nsNickName`，其中 `CBaseContact` direct getter types=`@16@0:8`、image=`WeChat`、offset=`13279536`，并声明 `T@"NSString",&,Vm_nsNickName` property。本版未调用昵称 getter，所以只证明候选 ABI，不把昵称值语义写成已验证。最小证据 `/private/tmp/meiflow-evidence-b006-08817-20260813-1750/extracted/b006-175210-175230-minimal.txt` 为 `1224` bytes、SHA-256 `3323950a9b392e3a599d5a025e02778792f7dc481f47d1d6d77dd8eb90570f63`；raw 为 `113631971` bytes、SHA-256 `a5ac2de1231e7c1e656325aea59fd92fbfddea1d77933a31b99853414b3bc990`，collector 退出且大小稳定后删除。
- **B-006 从取证转实际开发的准入结论**：数据入口已足以开始实际功能代码，不再要求新的纯 inventory 包。仍缺的不是会话列表/contact 入口，而是三项产品闭环：① SpringBoard-owned schema 与稳定 handle/头像/internalUsername/nickname 的受保护持久化；② authenticated IPC bootstrap/rebind，把新微信 generation 枚举得到的 `CContact` 绑定到 SpringBoard 长期记录；③ 会话列表状态下可用的当前 generation `navigationController + MMMsgLogicManager` 激活锚点。现有 adapter 在 `activateOpaqueSessionHandle:` 中硬要求 `targetContact + navigationController + manager`；自动枚举只直接补齐第一项，后二者仍来自用户实际进入聊天后的被动 Push observation，正是“必须先手动点一次”的剩余代码原因。
- **`0.8.8-18` 实际功能边界（已实现，待真机）**：新增独立 `MFQuickReplySpringBoardStore` schema v2，生产路径 `/private/var/mobile/Library/Application Support/MeiFlowQuickReplySpringBoard/sessions-v2.plist`；目录/文件权限为 0700/0600、原子写、首次解锁后保护、no-backup、最多 32 条。记录以 `internalUsername` 去重，首次分配 UUID opaque handle，保留 bounded nickname/avatar/activation/order；没有 v1 读取、迁移、HMAC 或双写入口。transport 新增 exact nonce/generation 认证的 `rebind` 操作，批量全有或全无写入 v2，并只返回 `clientRecordID -> opaqueHandle/count/order`。SpringBoard 启动可从 v2 投影头像，但 `revision=0/rebindComplete=NO`，Coordinator 只允许空内存时引导一次持久视觉，交互仍关闭。
- **`0.8.8-18` 微信自动重绑（历史状态）**：`MFWeChatSessionInventoryProbe` 沿 `0.8.8-17` 已验证的 exact 路径最多取得 32 组 `MMSessionInfo.m_contact + m_nsUserName`；adapter 对 exact CContact 重新执行 kind/brand/avatar，并以 exact `CBaseContact.m_nsNickName` WeChat offset `0x00caa130` 取得内部 nickname，不写日志、不进入 UI、不查询微信号。认证 rebind 返回后，adapter 以稳定 handle 建立当前 process generation 的 weak CContact 锚点并发布 value snapshot。当时旧 `MFQuickReplyPersistentStore` 与 StableIdentityProbe 一并退出生产路径；后续版本已完整枚举主列表，并重新以 keyed-HMAC-only 返回边界接入 StableIdentityProbe 来合并 replacement `CContact`。旧微信容器 store 仍未恢复，当前已从仓库删除。
- **`0.8.8-18` 安全边界**：本包故意不把自动枚举当作完整激活合同。它直接补齐历史头像、稳定 handle 和 target CContact，但不凭空制造 `navigationController/MMMsgLogicManager`；`firstNativeObservationComplete/rebindComplete` 仍保持 false，用户未产生经过现有 Push hook 验证的 navigation/manager 前 Dock 禁点。B-006 因此仍未关闭，B-005 也未开始行为修改。
- **`0.8.8-18` 本地验证、上传与安装**：RootHide arm64e final 构建成功；通过 SpringBoard store 值/权限/重载/no-v1-migration/atomic batch 测试、transport wrong-host boundary、session-inventory、QuickReply integration、registry 与 Dock 六项聚焦验证，未运行大规模新增回测。包 `packages/com.xcode.meiflow_0.8.8-18_iphoneos-arm64e.deb`，大小 `525642` bytes，SHA-256 `72bd26d10f6e0fe81160d4668108d5ee9dfeec8b7498713a0948f57142fbad2e`；已通过 USB 转发上传 `/var/mobile/meiflow-0.8.8-18.deb`，设备端大小/哈希一致，用户于 `18:33:20` 完成安装和 SpringBoard 重载。第一阶段真机结果见下文，安装成功本身不等于 B-006 完整通过。
- **旧数据迁移决定（用户确认）**：不继承 `0.8.8-17` 之前的头像、HMAC key、stableIdentifier 或 handle；`0.8.8-18` 从空的 SpringBoard-owned schema 开始建立新记录。允许首次安装后旧头像一次性消失，再由自动枚举重新生成。禁止为了兼容旧微信容器增加迁移、回退或双写分支；这也意味着验收只覆盖 18 以后建立的数据跨杀进程/重启常驻。
- **后续版本门**：`0.8.8-18` 已通过“杀微信后自动生成头像”第一阶段；19–21 又依次关闭集合语义、空 replace、全主列表准入，但 21 的 259 条 mappings 响应超过固定 16 KiB 控制报文边界。22 只修 client 解码端，真机证明 server success reply 编码端仍为 16 KiB；23 只关闭该服务端半边。当时将 B-005 chat→chat 顺延到 `0.8.8-24`；23 验收后的状态重核已改为 24 先做 B-006-B activation-context 窄诊断。现有 B-005 短 Push 证据仍有效，禁止靠放宽 settled/ACK 门控或延长等待冒充成功。
- **`0.8.8-18` 第一阶段真机结果（`18:36:50–18:38:00`）**：用户两次彻底杀微信后打开小窗，均未进入任何会话便自动出现头像。日志第一代 PID 5093 完整交付当时的 32 个采样候选，26 项 accepted/persisted/rebound；第二代 PID 5098 再次自动重绑 24 项，SpringBoard store 仍有 26 项。两代均 `targetContactAnchors>0`，且 `navigationAnchors=0/managerAnchors=0/rebindComplete=0`，所以本轮只确认“视觉自动生成 + 当前代 CContact 重绑”，禁点符合 18 的安全合同。focused 证据 `/private/tmp/meiflow-evidence-b006-08818-20260813-1833/extracted/b006-183650-183800-focused.txt` 为 `155842` bytes、SHA-256 `7c29a1ce0bb976171a6b5ba93465035a0e22f3832f579fda22198c7bbb294dc3`；raw `130440585` bytes、SHA-256 `5fa8914490ffe89f89b930966d94c9fa9222c3e9142c77a6f8b4ea6b76e75dcd`，聚焦核对后已删除。
- **数量合同变更（用户确认，19 实机校正）**：取消 32 条产品上限，目标是呈现微信会话列表中全部可见且合格会话。不能直接把 `reportedCount=258` 全部投影；完整遍历 `GetSessionCount` 报告集合，并以 19 两代真实值分布校正为 exact `isChatSession=YES && isHidden=NO && isInChatBox=NO`，之后才读取 contact/username，再复用 kind/brand/avatar 资格过滤。全链路 registry/IPC/store/coordinator 不再固定截断 32；`4096` 仅是异常 count 安全门，Dock 仍为 5 槽横向滚动。SpringBoard store 以每代非空完整集合原子替换，保留同 username 的 stable handle 并删除已经隐藏/移出列表的旧项；意外空集合必须保留上一份完整 store。
- **`0.8.8-19` 边界**：本包只修改完整可见集合与持久视觉同步，不补 navigation/manager，不改变 `rebindComplete=0`，不修改 B-005 chat→chat 路由。聚焦源码守卫、40 条以上 store/replace 测试、registry 测试和 RootHide arm64e 编译必须通过后才交付。完整列表实机通过后，下一包直接进入 B-006 列表态点击与 B-005 chat→chat；B-005 旧证据已足以定位到短 Push 在 chat top 上返回但 `stack/top` 未改变，不需要重复相同取证，仍禁止放宽 450ms settled/ACK 门冒充成功。
- **`0.8.8-19` 构建、上传与安装**：完整遍历、三项可见性 exact ABI 门、完整映射后才提交、adapter 完整投影门、SpringBoard store 原子 replace、transport/store/registry/coordinator 的共享 `4096` 异常安全门均已接线；会话产品路径不再固定截断 32，头像 32 KiB、聚合 IPC 16 MiB 和持久文件 18 MiB 保护仍保留。session-inventory、QuickReply integration、registry、Dock、SpringBoard store 聚焦测试及 `git diff --check` 通过，RootHide arm64e final 构建成功。包 `packages/com.xcode.meiflow_0.8.8-19_iphoneos-arm64e.deb`，control `Version=0.8.8-19`，大小 `525678` bytes，SHA-256 `0ddbcd0b943f3cfad5b64d0b0b27a6fc091a47bde1d88c52c927ba11c512cd79`。用户明确授权后已通过 USB `iproxy` 上传 `/var/mobile/meiflow-0.8.8-19.deb`，设备端大小与 SHA-256 完全一致；用户于 `19:21:00` 完成重载，随后真机确认下述空集合清库回归。
- **`0.8.8-19` 真机回归（`19:22:30–19:23:30`）**：第一次打开微信小窗先投影 18 留下的持久头像，约 6 秒后全部消失；杀微信后二次打开仍为空。两代 PID 5245/5256 均完整枚举 `reportedCount=258/enumeratedCount=258`，但错误正向 `isInChatBox` 门得到 `visibleChatSessionCount=0/nonChat=87/outsideChatBox=171`，随后把 `candidates=0` 误判为完整映射并执行 `rebind requested=0/persisted=0`。因此根因不是缓存或 UI，而是 `isInChatBox` 语义方向错误与空集合 replace 双重缺陷。最小证据 `/private/tmp/meiflow-evidence-b006-08819-20260813-1921.LUaUHM/extracted/b006-192230-192330-minimal.txt` 为 `7419` bytes、SHA-256 `b5c9c5197a5e72b2bea4782546885e325732d570553fd447f6a579d19596aaba`；raw `186054079` bytes、SHA-256 `dbe492f05b0d6f88d0fc67598318b6134705f2f9fabbacee1d02a4dfdcdc4884`，核对后删除。
- **`0.8.8-20` 修复边界、本地结果、上传与安装**：主列表准入改为 exact `isChatSession && !isHidden && !isInChatBox`；设备数据对应 171 个进入 contact/username/资格投影前的主列表聊天候选。inventory、adapter、transport 和 SpringBoard store 四层拒绝意外空集合：`reportedCount>0` 却零候选时不提交，空 rebind 无法到达 store，store 本身也拒绝空 replace，旧完整集合保留。projection-incomplete 日志补充 invalid/eligibility/avatar/nickname 的有界计数，不记录身份值。session-inventory、QuickReply integration、registry、Dock、SpringBoard store 聚焦测试与 `git diff --check` 通过，RootHide arm64e final 构建成功。包 `packages/com.xcode.meiflow_0.8.8-20_iphoneos-arm64e.deb`，control `Version=0.8.8-20`，大小 `528236` bytes、SHA-256 `cd4388c9b46722178a49d0420b79f782d6dceb202a00274833dee1d8eb9c1232`。2026-08-14 已上传并由用户安装，`10:05:50` 完成重载；真机结论见下一条。此包未补 navigation/manager，未修改 B-005。
- **`0.8.8-20` 真机结果（`10:06:50–10:07:30`）**：空 store 启动后没有头像；PID 6549 完整枚举 `259` 个 exact `MMSessionInfo`，结构门得到 `171 chat + 88 non-chat`，hidden/inChatBox 均为 0。171 条全部取得 exact `CContact` 与非空 internalUsername；adapter 得到 `eligible=170/indeterminate=1/avatarUnavailable=0/nicknameUnavailable=1`，因 nickname 单项失败触发全集合 `projection-incomplete`，未发送 rebind，因此头像没有恢复。日志中没有 `rebind requested=0/persisted=0`，说明 20 的空集合清库保护已生效；当前剩余阻断是把未展示的 nickname 错当成强准入字段，以及 `isChatSession`/kind/brand 业务过滤仍排除 88 条非聊天会话。最小证据 `/private/tmp/meiflow-evidence-b006-08820-20260814-1005.bAzFHN/extracted/b006-100650-100730-minimal.txt` 为 `3463` bytes、SHA-256 `c3ddab70193e324a529f95c507901c86694c80e6d6991059b41f05bcbcaad18e`；raw `276020779` bytes、SHA-256 `e44ee35694453c59390bf414923e2217015f360078e09381d681b40bb2274dbd`，核对后删除。
- **`0.8.8-21` 已确认合同与开发边界**：用户确认 Dock 镜像微信主会话列表存在的全部条目，包括公众号、服务号等。inventory 只保留 `exact MMSessionInfo && !isHidden && !isInChatBox`；`isChatSession` 只计数，adapter 的 enumerated rebind 不再调用 kind/brand 资格探针。exact internalUsername 仍是必需稳定身份；nickname 缺失写空且不阻断；exact avatar 或 exact CContact 不可用时使用统一占位头像并保留视觉记录，但不伪造 native activation anchor。重复身份、缺少 identity、部分枚举、空集合或占位图编码失败仍 fail-closed 并保留上一份完整 store。日志只输出总数、chat/non-chat、contact anchor、placeholder/nickname 计数，不输出任何身份值。该包只改 B-006 数据源，不解决 B-005 chat→chat；21 暴露的响应断点由 22/23 分别修 client/server 两端。当时计划 B-005 使用 24；23 验收后的新证据已把 24 改为 B-006-B 窄诊断。
- **`0.8.8-21` 本地实现、候选包与上传**：已按上述合同修改 inventory、adapter 和对应源码守卫；enumerated value record 即使没有/释放了 `CContact` 也保留视觉投影，activation 仍要求真实 target contact/navigation/manager。session-inventory、QuickReply integration、registry、Dock 四项聚焦源码守卫及 `git diff --check` 通过；RootHide arm64e final 构建成功。候选包 `packages/com.xcode.meiflow_0.8.8-21_iphoneos-arm64e.deb`，control `Version=0.8.8-21`、`Architecture=iphoneos-arm64e`，大小 `526332` bytes、SHA-256 `a42ab2a58fb24ced81cde054f2073de65f917a18735c5643828e7f2c5a77ce1e`。用户明确授权后已通过现有 USB `iproxy` 上传 `/var/mobile/meiflow-0.8.8-21.deb`，设备端大小与 SHA-256 完全一致；当前仍未形成有效安装或 21 的实机验收。
- **`0.8.8-21` 首次测试无效（`10:28:50–10:29:30`）**：用户在微信会话列表停留约 10 秒，视觉上始终无头像；但日志仍输出 20 的 `visibleChatFilter=1`、`knownIneligible` 合同，没有 21 的 `primaryListStructuralFilter=1`/`primaryListStructuralAdmission=1`。后置 SSH 证据显示 dpkg `Version=0.8.8-20`；设备 dylib UUID `CDB12DC6-0A16-3F28-B268-FF60808F1542` 与 20 包内完全相同，而 21 候选 UUID 为 `C9ED1C53-F252-377D-9735-DB761EFF3801`。所以本轮只证明 21 没有安装，不评价新合同。最小日志 `/private/tmp/meiflow-evidence-b006-08821-20260814-1027.ncq8Cq/extracted/b006-102850-102930-runtime-version-mismatch.txt` 为 `3091` bytes、SHA-256 `287e54d105e96a88b1d7dc7f23fcd98db68c2df4998c3302b7cff89f05d96399`；raw `138936755` bytes、SHA-256 `f93025a46230c049657255447864bf01f302ea1bdcd3b53c49dbddd222fe1c39`，提取核对后已删除。下一步只重新安装同一个 21 包，不改业务代码、不递增版本。
- **`0.8.8-21` 有效安装真机结果（`10:37:20–10:37:50`）**：重新安装后 dpkg、dylib UUID 与独有日志合同均确认 21 生效。微信完整枚举 `259` 条：`visiblePrimary=259/chat=171/nonChat=88`，全部取得 exact contact 和 internalUsername；SpringBoard 明确 `rebind-accepted requested=259 mapped=259 persisted=259`，所以用户看到全主列表头像。紧接着微信 `client-failure stage=decode status=-1`，adapter 完成为 `mapped=0/rebound=0/targetContactAnchors=0`，下一 snapshot 又是 `items=0`。代码对照确认 `MFQuickReplyClientSendRequest` 无论请求类型都以 `MFQuickReplyMaximumControlWireBytes=16 KiB` 解码响应，259 条 mappings 已超出该上限；这不是会话准入或 store 失败。最小证据 `/private/tmp/meiflow-evidence-b006-08821-valid-20260814.BcDbDL/extracted/b006-103720-103750-minimal.txt` 为 `4356` bytes、SHA-256 `912c9cc9fa0785833d7ee5dae6a2a4ceab2cabf34f948939775a545b1c42493d`；raw `114109474` bytes、SHA-256 `a20c55368555f3c569c9a5a0aa3c71256bef172dd4f2e9061986e7f32833cccf`，聚焦核对后删除。
- **`0.8.8-22` 修复边界**：只让 rebind 请求的 mappings 响应使用已有 `18 MiB` 大报文解码上限；hello/snapshot/fetch/ack 等控制响应继续保持 `16 KiB`。不得改 259 条准入、store replace、Dock、navigation/manager、ACK 或 B-005 connector。验收必须出现 `mapped=259/rebound=259/targetContactAnchors=259`（以当代实际 count 为准且三者一一对应），不能只看头像出现。22 的服务端半边由 23 补齐，B-005 使用 24。
- **`0.8.8-22` 实现、验证、构建与上传**：新增内部 `MFQuickReplyClientSendRequestWithLimits(requestLimit, replyLimit)`；默认 wrapper 仍固定 `replyLimit=16 KiB`，只有 rebind 初次请求和 session 重握手重试两处使用 `request/reply=18 MiB`。未修改 server、store、inventory、adapter、Dock 或 connector。QuickReply integration source、transport boundary、SpringBoard store 与 `git diff --check` 通过；RootHide arm64e final 构建成功。包 `packages/com.xcode.meiflow_0.8.8-22_iphoneos-arm64e.deb`，control `0.8.8-22/iphoneos-arm64e`，大小 `526292` bytes、SHA-256 `54238fe89ab99d7523f18ef2fbd41a2a6d785d71b37a3d5a993ed74a55be9915`，payload dylib UUID `CCEA59A2-4A65-32F3-AD0C-4BB1C5F3650B`。已通过 USB 上传 `/var/mobile/meiflow-0.8.8-22.deb` 并在设备端复核大小、哈希和 control；尚未安装/重载/实机验收。
- **`0.8.8-22` 真机结果（`10:56:30–10:57:00`）**：用户确认头像持续显示；但这批视觉来自 SpringBoard 的长期 store。日志与 21 一致：server `rebind-accepted requested=259 mapped=259 persisted=259`，client 随后 `stage=decode status=-1`，adapter 仍为 `mapped=0/rebound=0/targetContactAnchors=0` 并发布空 items。代码复核定位到 server 通用 `MFQuickReplyCreateReply` 仍强制 `MFQuickReplyMaximumControlWireBytes=16 KiB`，所以 259 条 mappings 的 success response 在服务端编码阶段已经失败；client 18 MiB 解码修复没有机会收到完整结果。最小证据 `/private/tmp/meiflow-evidence-b006-08822-20260814.5uxkpY/extracted/b006-105630-105700-minimal.txt` 为 `4356` bytes、SHA-256 `522448a04fa1bc6146b1ca9d07e4a68b812d495e98e9ee4cd8e65ee4c7508ae0`；raw `53751919` bytes、SHA-256 `0f3d540de2bfbe9956947b1abfffa13b0f11a6341b5ae458fdcbbd48e5f53de4`，聚焦核对后删除，仅保留 focused 与 manifest。
- **`0.8.8-23` 修复边界、验证、构建与上传**：新增 `MFQuickReplyCreateReplyWithLimit`，默认回复继续固定 `16 KiB`，只有通过认证并成功生成完整 mappings 的 rebind success response 使用已有 `18 MiB` wire 上限；rebind 错误响应不放大。22 的 client request/reply 显式上限保留。未修改 store、inventory、adapter、Dock、navigation/manager、ACK 或 B-005 connector。QuickReply integration source、transport boundary、SpringBoard store 和 `git diff --check` 通过，RootHide arm64e final 构建成功。包 `packages/com.xcode.meiflow_0.8.8-23_iphoneos-arm64e.deb` 大小 `526556` bytes、SHA-256 `e8c44ea2c827519e473a992a5320abd7c059fa080b0f708a7ac1559695a702a2`，control `0.8.8-23/iphoneos-arm64e`，payload UUID `7D1C42FD-0F38-3F30-9EAF-60DC5ED84282`；已上传 `/var/mobile/meiflow-0.8.8-23.deb`，设备端大小、哈希和 control 一致，待用户安装/重载/实机验收。
- **`0.8.8-23` 成功条件**：先用 dpkg 版本、实际注入 dylib UUID 和 23 独有日志三方确认包生效；再要求同一代 server mapped、client mapped、adapter rebound、targetContactAnchors 与实际 inventory count 一致且无 `stage=decode status=-1`。头像持续显示只是视觉前置条件，不足以关闭 B-006；完成当代 contact rebind 后仍需分别验收 navigation/manager 与 Dock 点击，B-005 继续独立。
- **`0.8.8-23` 两代实机结果（`11:11:05–11:12:00`）**：dpkg、实际注入 dylib UUID `7D1C42FD-0F38-3F30-9EAF-60DC5ED84282` 和运行合同三方确认 23 生效。两次杀微信后的 PID 7178/7185 均完整枚举 259 项；每代都得到 `server mapped=259/client mapped=259/rebound=259/targetContactAnchors=259/snapshot items=259`，无 `decode=-1`、rebind reject 或 snapshot reject，用户确认头像持续显示。因此 B-006 的“SpringBoard 持久视觉 + 新微信 generation 自动全量 CContact 重绑”通过。两代仍为 `navigationAnchors=0/managerAnchors=0/rebindComplete=0`，故列表态立即点击、chat→chat 和整机重启继续分别验收，不能把 B-006 总任务写成全部关闭。最小证据 `/private/tmp/meiflow-evidence-b006-08823-20260814.aqdT3r/extracted/b006-111105-111200-minimal.txt` 为 `7269` bytes、SHA-256 `57e58ab38fbeef7c3e79d75d3383670666ff92353b66793b9f567ba00fb83cf5`；raw `234814330` bytes、SHA-256 `358e55a05e654552821add3415831a01f1cf7b5ee7bd7c26f0944eb292c8593d`，聚焦核对后已删除，仅保留 focused 与 manifest。
- **B-006/B-005 状态重核（2026-08-14）**：源码确认 `MFQuickSessionDockCoordinator` 在 generation 变化或 `rebindComplete=0` 时保持 `rebindingGeneration=YES`，并把 Dock snapshot 发布为 `interactionEnabled=NO`；`MFQuickSessionDockView` 随后禁用 avatar control，tap/pin 也会直接返回。23 的两代日志正好都是 `rebindComplete=0/navigationAnchors=0/managerAnchors=0`，所以“自动头像已出现”不等于“点击已开启”，B-006 总任务不得关闭。B-005 的 `settle-failed` 发生在用户手动进聊天、Push observation 已补齐 navigation/manager 之后，因此是下一层独立失败，不是本次禁点造成。
- **`0.8.8-24` 方向校正**：不直接猜 chat→chat selector，也不只把 `firstNativeObservationComplete/rebindComplete` 提前。先做窄诊断：在 exact WeChat 8.0.75.33、主线程、已有列表页可见时，只记录已存在的 application window/root/top/navigation 类型与同一性、以及通过已验证 service path 取得的 manager runtime class/ABI；不点击 Dock、不打开聊天、不调用 Push、不记录身份/内容值。只有证明 list-root navigation 与 exact manager 可稳定获取，才进入 B-006-B 行为修复；首个列表态点击通过后，再用独立证据选择 B-005 chat→chat 路由。
- **`0.8.8-24` 实现、构建、上传与安装（正在取证）**：一次性 inventory 在主线程只读枚举现有 connected `UIWindowScene` 及其窗口，最多 16 个，记录 root/navigation/stack/top 与 settled `NewMainFrameViewController` list-root 候选；同一轮仅复用已验证的 exact `MMContext -getService:` 查询 `MMMsgLogicManager` 服务，若返回 exact `MMServiceWrapper`，再以已验证的 `methodSignatureForSelector:` IMP 读取短/完整 Push selector 的方法签名。代码明确记录 `managerMessageInvoked=0/navigationMutated=0/dockInteractionMutated=0/rebindCompleteMutated=0`，不改变 B-006-B 或 B-005 行为。session-inventory、QuickReply integration 两项聚焦源码守卫及 `git diff --check` 通过；RootHide arm64e final 构建成功。包 `packages/com.xcode.meiflow_0.8.8-24_iphoneos-arm64e.deb`，Version=`0.8.8-24`、Architecture=`iphoneos-arm64e`、大小 `527704` bytes、SHA-256 `f897211868e7878379b8829f5b9484189805b48d67805985a58aba85537c670d`；包内 dylib UUID=`EEC8C4E3-F4E8-3FD1-B2FA-9991AF6549ED`。用户明确授权后已上传并完成安装/重载；Mac 随后核对 dpkg=`0.8.8-24`，设备实际 dylib UUID 与包一致，且包含 24 的 `surface-window/manager-service` 独有日志合同。当前只证明目标二进制生效，尚未取得 B-006-B 诊断结果，不能据此升级功能状态。
- **`0.8.8-24` 真机结果（`12:00:00–12:00:30`）**：微信新进程 PID 7369 在列表页完成一次性诊断。唯一 active/key/visible window 的 root=`MainTabBarViewController`，但 root 既不是 navigation，`root.navigationController` 也为空，故当前浅层检查得到 `navigationPresent=0/listRootCandidate=0`；这不是“微信没有 navigation”，而是证明 navigation 位于 tab/container 子层级，当前代码没有遍历到。manager 分支一次成功：exact `MMContext`、exact `getService` 合同、返回 `MMServiceWrapper>NSProxy`，short/full Push runtime signature 均匹配且 `exceptionCount=0/managerMessageInvoked=0`。同代 inventory/rebind 继续为 259/259，但最终仍为 `navigationAnchors=0/managerAnchors=0/rebindComplete=0`。因此本轮不允许用户进入会话补锚点，也不允许直接解禁 Dock；下一候选只增加 bounded UIKit containment traversal，并单独讨论 wrapper forwarding 的行为门。最小证据 `/private/tmp/meiflow-evidence-b006b-08824-20260814.P0L77f/extracted/b006b-120000-120030-minimal.txt` 为 `5434` bytes、SHA-256 `19742677418309caab33ce9fa76fe23ac2e76195ada704d7116ed8e859ec4230`；raw 为 `73205156` bytes、SHA-256 `40906e69b72b4fa3e71ee6e0df8b64b543458a5ad647700855b55fb48a9e4c6d`，聚焦核对后已删除，仅保留 focused 与 manifest，采集器已停止。
- **`0.8.8-25` 实现、验证、构建、上传与安装**：沿每个现有 scene window 的 `rootViewController` 做 identity-deduplicated UIKit containment 遍历，最多 32 个 controller、深度最多 8；只读取 public `presentedViewController`、`UITabBarController.selectedViewController`、`UINavigationController.visibleViewController` 与 `childViewControllers`。每个节点记录类、route、depth、view 是否属于目标 window、navigation stack/first/top/list-root 条件；candidate 仍必须是同一可见 window、stack=1、first=top=exact list class。禁止私有 selector/KVC、地址/身份/内容读取和任何 navigation/Dock/rebindComplete 修改。session-inventory、QuickReply integration 两项聚焦守卫与 `git diff --check` 通过，RootHide arm64e final 构建成功，未运行大规模回测。包 `packages/com.xcode.meiflow_0.8.8-25_iphoneos-arm64e.deb`，Version=`0.8.8-25`、Architecture=`iphoneos-arm64e`、大小 `529138` bytes、SHA-256 `4c4789fda6b4437c59e39f4acbcd82e7b5b9b7f3dc9576ad551c6566ff922fcf`、payload UUID=`3CA652A6-B076-3271-8737-FFDB60C6465A`。用户安装/重载后，Mac 已确认 dpkg 与设备实际 dylib UUID 均为 25，并确认三条独有容器日志合同；列表态诊断结论见下一条。
- **`0.8.8-25` 真机结果（`12:12:40–12:13:10`）**：微信 PID 7482 的唯一 active/key window root=`MainTabBarViewController`，它是 tab controller；`root.selected` 唯一得到 `StatusBarMonitorNavigationController`，其 view 属于同一 window，stack=1，first=top=`NSKVONotifying_NewMainFrameViewController`，且 `isKindOfClass(NewMainFrameViewController)=YES`。共检查 7 个 controller、未截断，另外两个非 selected `MMUINavigationController` 的 view 不在目标 window，最终 `listRootCandidateCount=1`，因此列表态 navigation 唯一性和 settled surface 合同成立。manager 继续为 exact `MMServiceWrapper>NSProxy`，short/full Push signature 均匹配、无异常且未调用。该证据准入下一候选的 B-006-B 窄行为：只在同一 generation 持有 weak navigation/wrapper，首次列表态点击使用 normal `objc_msgSend` 进入 NSProxy forwarding，并继续以现有页面 settled/ACK 判真；不复用 direct manager IMP，不在同版修改 B-005 chat→chat。最小证据 `/private/tmp/meiflow-evidence-b006b-08825-20260814.HFl8O5/extracted/b006b-121240-121310-minimal.txt` 为 `11355` bytes、SHA-256 `b807623324263e1496c16f19a3b60ee3534d83b590120551b19fb3cbbbc189c2`；raw 为 `65981009` bytes、SHA-256 `625399dc1b8e492465229f67f933c97bb4b5f6b4cf76f5d5f9386d338de886b3`，聚焦核对后已删除，仅保留 focused 与 manifest，采集器已停止。
- **`0.8.8-26` 实现与真机结案**：实现边界、包大小/哈希/UUID 保持上一版记录。用户于 `12:44:25–12:45:00` 完成隔离验收：`12:44:42.925787` handoff 为 `candidates=259/activationContextContract=1/navigationAnchor=1/managerProxyAnchor=1`，`12:44:43.028773` auto-rebind 为 `mapped=259/rebound=259/targetContactAnchors=259/rebindComplete=1`。第一次 list→A 在 `12:44:43.941746–12:44:44.524380`，第二次返回列表后的 list→B 在 `12:44:54.131679–12:44:54.776924`；两轮均为 proxy forwarding、`stack=2/topChanged=1/sequenceMatched=1/targetObserved=1` 和成功 ACK，用户确认进入正确会话且蓝环正常。最小证据 `/private/tmp/meiflow-evidence-b006b-08826-20260814.ZFVQUu/extracted/b006b-124425-124500-minimal.txt` 为 `3962` bytes、SHA-256 `ad952a956c5f340d762a20d3f0c20dc68bc69d4942917289e3db1b23df2aaf4b`；raw 为 `108140239` bytes、SHA-256 `fa20e726dbac3a8b7f5b03caef0922eb51671a6554f25f7d35dd514239db03b5`，聚焦核对后已删除并停止采集器。B-006 结案；不扩展为 B-005 已通过。
- **`0.8.8-27` B-005 方向核对与真机结果（`13:00:40–13:01:10`）**：dpkg 和 27 独有日志确认版本生效。B-006 setup 保持健康：259 项 rebind/context 完整，list→B 成功 ACK。`13:00:59.254734` 的 `GetContact` metadata 为 exact owner=`BaseMsgContentViewController`、types=`@16@0:8`、args=2、direct dispatch、image=`WeChat`、offset=`0x30f4d8`。紧接着 B→A 的旧短 Push full-hook 明确为 `reuse=1`，但 before/after/settled 都是 stack=2、同一 top，用户确认页面未切换，最终负 ACK `settle-failed`。所以六参数 `reuse=YES` 方向被直接否定，不进入行为版。同一进程三次 scan 一致证明 `OpenMsgWindowByContact:jumpToLocationNode:reuse:extraInfo:completion:` 为 exact manager instance method，types=`v52@0:8@16@24B32@36@?44`、args=7、WeChat offset=`0x3d6a308`，准入 28 的高层 open/switch 候选。证据目录 `/private/tmp/meiflow-evidence-b005-08827-20260814.cRa4Nm`；key 摘录 `11140` bytes、SHA-256 `47513877b211e8cc620e940cfa9cadd4472705757005b58430542d421dc47cfe`，focused `115973` bytes、SHA-256 `00984bac43dda391f3a651714331787b56aeb05db89abfe9ad8146af93646a90`；raw `255196143` bytes、SHA-256 `65226e45f722f15c30c5929f8da39525c7b9a67e938327b5fb6389d64f3983da`，提取后已删除，采集器已停止。
- **`0.8.8-28` B-005 行为候选与真机结果（`13:13:30–13:13:55`）**：chat→chat 改为 exact direct manager `OpenMsgWindow...` 一次，参数固定为 target、nil jump、reuse=YES、nil extraInfo、nil completion；list→chat 和 B-006 其余合同未改。包为 `532060` bytes、SHA-256 `afb59c6b5e4e8f5e637ecd84ddd44d698eae72f08442c334951ade95c74c89a5`、payload/设备 UUID=`ABF48AEC-8F35-39D1-A2D0-0A71E312CB60`。用户先完成 list→B 正向链，随后在 B 页两次点击 A；两次均有 `GetContact currentContactMatches=1`、preflight `accepted=1/openContract=1/fullHookAdmission=1`，紧接着均为 `invoke-failed targetObserved=0` 和 `native-failed` ACK，未产生 full navigation sequence，页面未切换。该证据否定“exact Open ABI 成立即可切换”；但 28 的失败日志未记录 `returned/threwException/sequence` 数值，尚不能区分正常 no-op 与 caught exception。证据目录 `/private/tmp/meiflow-evidence-b005-08828-20260814.QBlFsg`；focused `72604` bytes、SHA-256 `05175c19cbf7d990ea1a540936c929b4a692b2613e24b02fc4ec1606d81e1094`，key `8804` bytes、SHA-256 `ce8d51045c228d82be88d263fdeecd4f0d839c63820fddf71fcb5781c0ce1756`；raw `435792967` bytes、SHA-256 `368381c1865eecbe397a917629a370cdd1f661e207232f695924eda008cbdf74`，提取后已删除并停止采集器。
- **`0.8.8-29` B-005 结果诊断与结论（`13:24:00–13:24:25`）**：包 `531870` bytes、SHA-256 `7b85d0030062d25817983e40ddf0abbc9d83bbb8f0ea0fd9716627c9a402509f`、payload/设备 UUID=`58F52F6F-302A-3EBC-A4A4-C3761C6E0A22`，设备 dpkg=`0.8.8-29`。list→B 继续成功；B→A 在 current getter/Open ABI/full-hook preflight 全部通过后得到 `openCallAttempted=1/returned=1/threwException=0/before=1/expected=2/returned=1/sequenceMatched=0/targetObserved=0`，用户确认未切换。结论是 exact `OpenMsgWindow(... reuse=YES ...)` 正常返回但为 navigation no-op，不是异常也不是 ACK/settled 误判；该路线关闭，不尝试 `reuse=NO` 猜测。证据目录 `/private/tmp/meiflow-evidence-b005-08829-20260814.7tPnwS`；focused `152304` bytes、SHA-256 `ffebcd318404424a3119c1903dac6849cbab1e39d9429d7870bb0d2729440a7a`，key `102573` bytes、SHA-256 `28078703745f9159264d6f1ab3604370cf366fe41570821f6b302371037b8cf8`；raw `239646697` bytes、SHA-256 `0edd7fefdce739c04773798565486a5a41d20a9508ddea7b5a7e9826afdf58df`，提取后已删除并停止采集器。
- **微信原生快捷回复路线证据（`13:28:40–13:29:10`）**：用户收到目标消息并进入微信自身快捷回复/全屏入口。sequence 2 的 full Push 调用前，同一 navigation 已为 `stack=1/top=list`，参数为 `animated=0/reuse=0/jump=CMessageWrap/extraInfo=NSDictionary/completion=stack block`；调用后同一 window/scene 为 `stack=2/new BaseMsgContentViewController top`，450ms 后稳定。用户补充其前端观感是旧聊天直接打开新聊天，中间 list root 未呈现。该证据只准入“无动画 root-reset 后再 Push”的产品语义，不授权伪造通知专属 message/dictionary/block。证据目录 `/private/tmp/meiflow-evidence-b005-native-route-20260814.r8LQAX`；route key `8378` bytes、SHA-256 `907da619d31e4b4f9e5d61138853812759174f62a3e4db522a74521bcdcf600d`；raw `74615165` bytes、SHA-256 `24282130816261e7fb8775730d95cf9f0e5380d291b26c7eacb219a7cada6743`，提取后已删除。
- **`0.8.8-30` B-005 实现与真机结案**：Adapter 在不改变 B-006 rebind/store/Dock/list→chat 的前提下，分别向 Connector 传递当前 direct manager 和已验证的 generation-local list proxy，并要求二者使用同一 enumerated navigation。chat preflight 继续验证 current `GetContact`、exact direct manager、proxy short/full signature 和 full hook；随后在同一 `UIView performWithoutAnimation` block 内执行一次 `popToRootViewControllerAnimated:NO`，严格确认 popped current top、stack=1、same root/window/scene 后，才以 proxy short Push(target, navigation, animated=NO, nil jump) 一次。包 `533230` bytes、SHA-256 `fd733ae5ba29c62aaf07c54c5bb1dfe81b5cf7c97dd487b99291a1318cd1eeb7`、payload UUID=`51FF46F7-0B8C-3F02-ADF3-FAFB38550A2D`，设备 dpkg=`0.8.8-30`。用户在 `13:42:40–13:43:30` 确认视觉切换正常；日志先得到一次 list→chat 成功，随后 sequence 2–5 四次 chat→chat 都为 `root-reset attempted=1/matched=1/poppedCount=1`，Push 后 stack=2/new chat top，same root/window/scene、settled target getter、sequence/target 全匹配，并逐次 `ack-accepted success=yes reason=completed`。最小证据 `/private/tmp/meiflow-evidence-b005-08830-20260814.VKi3rn/extracted/b005-134302-134326-minimal.txt` 为 `21256` bytes、SHA-256 `4de70c509c3c102ede70900670455a532691a8d0eabcaa97b0d6df319c476d53`；raw `271397212` bytes 和 focused `119148506` bytes 核对后均已删除，仅保留 key、minimal 与 manifest。B-005 结案并冻结。
- **`0.8.8-30` B-005 耐久性回归（重新打开）**：`13:52:30–13:52:47` 中 sequence 12 仍成功；sequence 13 已完成 root-reset、proxy Push、new chat top，且 `targetObserved=1/sequenceMatched=1/topChanged=1`，但 settled getter 返回的新 `CContact` 对象与 weak target 指针不同，pointer-only `topContactMatches=0` 导致 `settle-failed`。Adapter 因负 ACK 未推进 `publishedActiveKey`，随后多次点击在 connector 前立即 `native-failed`。这不否定 30 的 route，只重新打开“同联系人跨对象 stable identity 判定”和“失败后 active-key 收敛”。证据 `/private/tmp/meiflow-evidence-b007-baseline-08830-20260814.qJpe8q/extracted/b005-endurance-135230-135247-key.txt`，`10857` bytes、SHA-256 `f960c9523e14c79c1b73b3444cd50231a9695e3cec80f839a32254290e7ffb27`。
- **`0.8.8-30` B-005/B-006 循环失效补证（`14:24:12–14:25:55`）**：一次性 inventory/rebind 报告 `259/259` contact anchors 后，`14:24:14/16/17` 连续三次成功；`14:24:21` 已完成 root-reset、new chat top、target sequence 和视觉导航，却因 settled `GetContact` 指针不同而负 ACK。聚焦窗口共 38 次 activation：6 次成功、1 次 `settle-failed`、31 次 `native-failed`，而 connector preflight 只出现 7 次；因此 31 次失败确定发生在 connector 之前，排除 Dock View 全局禁点、pending 4 秒卡死、IPC 未送达和 connector route 本身。`14:25:46` list-visible 清除 selected 后，`14:25:47` 的某目标仍失败，但 `14:25:48` list-push 与 `14:25:52/54` chat-push 目标成功，说明所谓“约两秒恢复”不是统一计时器，而是目标当前 generation weak `CContact` 锚点是否仍可用；精确失败成员仍需 31 的布尔 preflight 证实。证据 `/private/tmp/meiflow-evidence-b005-cycle-08830-20260814.46110c/extracted/b005-b006-cycle-142412-142555-key.txt`，`47052` bytes、SHA-256 `7726bf25771cb2e4f43a45a4bafba1c0b3d717b8090b9f9587ac324b44eabf68`；`151554927`-byte raw（SHA-256 `7bb2a8f9a031e7d1ad419c3ded6f342e9662d304aaafb4626ca67556fa6729c7`）核对后已删除。
- **删除证据保留**：最小摘录保存在 `/private/tmp/meiflow-evidence-b006-storage-ownership/extracted/wechat-container-deletion-evidence.txt`；来源 raw 分别为 `237971706` bytes / SHA-256 `a8ccd5926be08f2c8ff42c72be74db90edaacb6735204cbc1a3c1b7d82eae663` 和 `358729401` bytes / SHA-256 `80ec61500bb6cd19c484bdf85c9c231d8fb39ffeab375c5157a9df97bf6786c4`。对应 B-004/B-002 已关闭，最小证据确认后删除两份 raw，仅保留既有 focused、截图、manifest 与本摘录。
- **证据与清理**：目录 `/private/tmp/meiflow-evidence-b005-0887.De9u3a`；最小链 `extracted/b005-151000-151100-minimal.txt` 大小 `23335` bytes、SHA-256 `5532c9d205aeda63bceb36fdeca0cd56dea6b46f97e98e6013720719d5cc2beb`。raw 大小 `123479954` bytes、SHA-256 `0b14862db09e871a925900e4372190bd0af8cc112aa71d733ab40504b7c84317`，最小证据核实后删除。

### D0.11 B-007 锁屏黑屏证据闭环与下一候选边界（0.8.8-30）

- **用户校正窗口与截图**：有效窗口为 `13:50:00–13:52:00`。截图 `screenshots/b007-unlock-black-1350.jpg` 为 `257456` bytes、SHA-256 `09aea5e9cc2df1635b71be90a89c30a6edadead77389c4ed3aa33b2bd8864bcd`；截图中 shell、Dock 和触控可视区仍在，但 client 内容全黑。
- **进程/Scene 事实**：微信 PID 8099 于 `13:50:04.160` 注册 Scene `sceneID:com.tencent.xin-B4A1BC00-9B83-4FD1-9B2A-33B2F344D880`；`13:50:04.188` shell attached，`13:50:05.419` revealed，`13:50:06.694` content ready，`13:50:06.762` floating owner committed。锁屏发生于 `13:50:17.386`。解锁期间 `13:50:34.499` 同一 Scene 变为 `notReady/Background`，PID 仍存在且只是从 foreground 转 background；没有 scene destroy，也没有 shell detach/rebind。`13:50:36.951` 截图服务与黑屏截图精确对齐。
- **恢复对照**：`13:51:06` 用户双击白条关闭后才出现 shell detached/closed-keepalive；`13:51:07` 同一 PID、Scene 和 handle 恢复 Foreground/ready。结论是 App 和 Scene 没被杀，故不能通过重启 App 或创建第二 Scene 修复；断点在现有 shell 对同一 Scene 的 presentation surface 未随解锁恢复。
- **当时源码边界（已被 32 真机修正）**：`0.8.8-30` 的 `com.apple.springboard.lockstate` callback 只 reload launcher preferences；当时虽存在 Coordinator/session/presenter 的 generation-checked rebind 接口，但尚无证据证明它能恢复被系统降到 Background 的 existing Scene。32 后续证明其中 session presenter-only 路线会触发同 identifier UIKit assertion，不能继续使用。
- **下一候选（仅诊断）**：`0.8.8-31` 先对每次 lockstate 通知记录可读取 state/status，并在 0/250/750ms 记录 active record、coordinator state、同一 session Scene/handle/process、session readiness、presenter host/window/surface binding。未知 state 数值不得直接当“解锁”触发行为。B-005/B-006 联合部分只记录 stable identity 是否等价，以及对象替换前后的 current-generation contact anchor/active key 是否一致；不放宽 pointer gate、不改变 ACK、不写 store/transport/Dock。
- **`0.8.8-31` 实现、安装与身份边界**：已加入 lockstate 三点采样、connector 的 boolean-only stable identity 比较，以及 Adapter 激活前 `target/current record/contact/navigation/manager/avatar/activationContext` 布尔门和完成态日志。weak contact 缺失时还会通过已有 current-generation session proxy 对 `GetSessionByUserName:` 与 exact `MMSessionInfo.m_contact` 做一次只读重解析对照，但明确 `resultApplied=0/anchorMutated=0/navigationMutated=0`。所有新日志不记录 username、nickname、微信号或身份值。相关源码守卫与 `git diff --check` 通过，RootHide arm64e final build 成功。候选包 `packages/com.xcode.meiflow_0.8.8-31_iphoneos-arm64e.deb`，Version=`0.8.8-31`、Architecture=`iphoneos-arm64e`、`539576` bytes、SHA-256 `22311a4d5de56479fba7be6b1455ad6dd0039b54ddedfc4074718623960a5164`、payload UUID=`13B4D777-5264-32CC-B46F-8EB3246357B0`。已由 Mac 经 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-31.deb`；用户完成安装和 SpringBoard 重载后，设备 `dpkg-query` 为 `0.8.8-31`，新 SpringBoard PID 8233 于 `14:46:32.964` 启动，设备实际 dylib UUID 与 payload UUID 一致。安装态 SHA 因 RootHide/签名处理不同，不作为失败判据；功能仍待真机日志与用户视觉验收。
- **`0.8.8-31` B-007 状态语义闭环（`14:51:00–14:52:00`）**：用户再次确认解锁后黑屏。`14:51:24` sequence 2 的 `rawState=1` 对应锁定通知，exact session/Scene/handle 仍在且 `backgrounded=0/contentState=2/foreground=1/layerCount=1`；`14:51:41` sequence 3 转为 `rawState=0` 后，同一 session/Scene/handle 未换代，但 `backgrounded=1/contentState=0/foreground=0`，layer 随后从 1 降到 0。`14:51:43–14:51:44` 的通知抖动最终再次稳定为 `rawState=0`，record/coordinator 仍错误地保持 lightweight，client readiness 未恢复。FrontBoard 同期确认 exact Scene 进入 Background、随后 suspended/None，微信 PID 8287 仍为 running-active Background；因此不再需要为“是否被杀/是否换 Scene/0 与 1 的基本语义”追加一轮日志。
- **32 的历史行为候选（已否定）**：32 只在锁定 witness、稳定解锁 generation debounce、同一身份和 readiness loss 全部成立时进入 Coordinator rebind；这些 admission 条件由设备证明正确，但“只 deactivate 旧 presenter后直接创建同 identifier replacement presenter”的执行段已被 assertion 否定。33 保留 admission，执行段改走旧 presenter release + provider existing-Scene owner-resume；禁止重启微信、创建第二 Scene、改变 Registry/SurfaceLease 或用 shell 可见性代替 readiness。
- **证据与清理**：保留 key 摘录 `/private/tmp/meiflow-evidence-b007-baseline-08830-20260814.qJpe8q/extracted/b007-135000-135107-key.txt`，`13515` bytes、SHA-256 `02e537798e2e4e70a6f448f1dc433639dbfb3207c262e9891a2b33467117f46b`，以及截图和 manifest。原始 relay `263822485` bytes、SHA-256 `ff72f52f0db55ebca56d90a42bf13e037f2f87c83ac4c8b57bbabbcf70d150f2` 和无用中间筛选文件已删除。
- **`0.8.8-31` 证据与清理**：保留目录 `/private/tmp/meiflow-evidence-08831-startup-20260814.MVzLKM`，其中 lockstate summary `1708` bytes / SHA-256 `eebdfcee22340d66859459f49ae77d41f7c30a302544ca39db1abb1949023424`、system Scene key `196796` bytes / SHA-256 `14d464401dbcaf9bd56b5657e02b479690b7170fab7fa5618d38c6c4c7e0701d`、截图 `252557` bytes / SHA-256 `9b92a73c8e0404a034f1a11c12b521daeaf20727cde333a6c1659f13e9d9cddd` 及 manifest。`354429695`-byte raw（SHA-256 `ba4ea29a8e5af8e6621550e3fac2f25f0a38f1ca1a2cf1dd1b17101a4b02bf4c`）和两份冗余 dylib 身份副本已在聚焦核对后删除，目录缩至约 `516K`。shell/surface 字典在 relay 中显示 `<decode: missing data>`，不作为正向证据。
- **`0.8.8-31` B-005/B-006 目标级证据（`15:01:00–15:02:05`）**：17 次 Dock activation 全部 `enqueued` 且全部收到 ACK；5 次 `targetContactPresent=1/connectorInvoked=1` 均通过 Connector，12 次失败均为目标 record/handle/avatar/navigation/logic manager/current contact/activation context 仍在而目标 weak `CContact` 已为 nil，Connector 未进入。12 次现有重解析的 `targetSignatureContract=0/invoked=0`，源码核对发现它误把属于 `MMNewSessionMgr` 的 `GetSessionByUserName:` 发给了 `MMMsgLogicManager` proxy。该窗口排除 Dock 全局禁点、pending TTL 和 transport 丢命令，但不宣称其它运行窗口不可能发生 current contact、navigation、manager 或 generation 级全局失效。
- **B-005/B-006 失效矩阵**：目标 contact weak value 释放只影响对应目标；current contact 释放会使所有“切离当前会话”的点击失败；enumerated navigation/logic manager weak proxy 释放会使整批 target anchor contract 失败；generation/rebind/pending 属于更外层全局门。Inventory 当前为一次性执行，值记录/头像与 native weak anchor 生命周期分离，所以“头像仍显示”不等于“当前代可点击”。32 只验证正确 SessionManager 能否按 internal username 重新取得 exact `MMSessionInfo.m_contact`，结果仍 `resultApplied=0/anchorMutated=0`。
- **`0.8.8-31` B-005/B-006 证据与清理**：保留 `/private/tmp/meiflow-evidence-08831-b005b006-20260814.LvLsng` 的 focused `61803` bytes / SHA-256 `4199302617ff07152ff9ef26dfb1ec4914db2155838abcd65caa87700a767c70`、activation chain `31304` bytes / SHA-256 `76fc6af87c00bb0a0bec980ffc782dc2961d1024f49ef8025a409356e0033e34`、inventory contract `3291` bytes / SHA-256 `d26c0b0735a8806071f4d0bfb9526cbfdc415e11adc28992678b869beb002312` 及 manifest。`162698855`-byte raw（SHA-256 `af4bdc242a131da8c661791703713f64a9c9b468409c087f2730f190aba0be52`）在提取核对后已删除，目录约 `104K`。
- **`0.8.8-32` 实现、构建与上传状态**：B-007 在锁定 `rawState=1` 时只对稳定 floating owner、非 transition、Ready session 建立 exact record/session/Scene/handle/process witness；稳定解锁 `rawState=0` 后经 500ms generation debounce 重新核对同一对象/值身份、Registry/SurfaceLease、coordinator state 和完整 readiness loss，满足时调用旧的 same-Scene presenter-only rebind，不重启 App、不创建 Scene。B-005/B-006 将 session lookup proxy 与 Push logic proxy 分离，Adapter 只读取正确 SessionManager 重解析结果，不安装 contact、不改变 navigation/ACK/active key。包 `packages/com.xcode.meiflow_0.8.8-32_iphoneos-arm64e.deb`，Version=`0.8.8-32`、Architecture=`iphoneos-arm64e`、`873442` bytes、SHA-256 `124980b3f7333c9ff585c331e1ada57c9f3c2e6c472d236862f74df4e071ed9c`、payload UUID=`9930B8FB-1348-412B-8635-B365D2563661`。Mac 已通过既有 USB `iproxy` 上传；用户已安装并重载，设备实际 dylib UUID 与包内一致。
- **`0.8.8-32` B-007 否定证据（`15:40:00–15:40:50`）**：用户观察到解锁瞬间旧内容正常显示约 `200ms`，随后黑屏。`15:40:35.629208` recovery admission 全部通过，same record/session/Scene/handle/process 且 readiness lost；`15:40:35.629294` 开始旧 rebind 后，旧 presenter 被 deactive 但尚未 invalidate，同标识 replacement presenter随即在 `15:40:35.629585` 触发 `UIScenePresentationManager createPresenterWithIdentifier:priority:` assertion；`15:40:35.630641` 以 `success=0/sameIdentityAfter=1` 结束，Scene 仍为 Background/not-ready。故 presenter-only 同标识重建路线已被真机否定，断点不是 PID/Scene 被杀，也不是 recovery admission。
- **`0.8.8-32` 证据与清理**：保留 `/private/tmp/meiflow-evidence-08832-20260814.uAwgah/extracted/b007-154000-154050-key.txt`，`29554` bytes、SHA-256 `c93dd595e67d0e319b40aa30edeee1e67423839efbd5380bcf1e56c5ad3341ac` 及 manifest。原始 relay `201582457` bytes、SHA-256 `384fd6054e1b943d9a1ed500731cf7cf8b1becebe5179d74f394a3fed891cba6` 和宽筛选 `13968405` bytes、SHA-256 `d6d9c61a201cccbfc52b2d293e3f484a2b983a5e36f9d962e0aab68bc7c31011` 在 key 核对后均已删除，目录约 `32K`。
- **`0.8.8-33` existing-Scene owner-resume 结果**：移除无效的 session presenter-only rebind API。Coordinator 先调用旧 session 的 `preserveApplicationTaskWithCompletion:`，释放旧 floating presenter但保留 application/Scene/handle owner；再使用同一个 provider 和同一 request 走既有 hot-owner existing-Scene owner-definition/foreground transaction。设备安装版本和实际 dylib UUID 已与包核对一致。`16:07:32.459523` admission 成立，`16:07:32.600879` client surface rebound，`16:07:32.603042` recovery `success=1/sameSceneObject=1/sameHandleObject=1/ownerResumeUsed=1`，新 session lease 生效且同一 Scene 恢复 foreground/contentState=2/layerCount=1；无 `UIScenePresentationManager` assertion。用户确认短暂约 `200ms` 黑屏后自动恢复正常内容并可交互，并决定 B-007 当前不再调整。包 `545226` bytes、SHA-256 `aeacfa177047a90f74a4907885b503270595768b9a35065b008bb012d7b5f362`、payload/设备 UUID=`985420EE-E0D4-3EC7-9A28-F74584E9BCD0`。
- **`0.8.8-33` B-007 证据与清理**：保留 `/private/tmp/meiflow-evidence-08833-20260814.DDBCie/extracted/b007-160700-160800-key.txt`，`32705` bytes、SHA-256 `43640e18f26ff4c6704611f90bc8f89e0230b9c3090038df6fda24ade26660c2` 及 manifest。原始 relay `166361878` bytes、SHA-256 `efa6cdf78c519d89645cece24821467de43ce7255b1c0f951d0854b8acce152d` 和 `125393`-byte 宽筛选在 key 核对后删除，目录约 `36K`。`16:08` 后的第二组锁屏事件不用于本次验收。
- **`0.8.8-33` B-005/B-006 正确 SessionManager 结果（`16:14:25–16:15:25`）**：当前微信 generation 完整枚举并投影 `259` 项；本窗口每次点击均进入 transport。5 次目标 weak contact 尚存的 activation 均进入 Connector，其中 4 次 chat replacement 成功后 completion 明确为 `currentContactStillPresent=0`。其余 12 次点击均为目标 weak contact 已释放，但正确 `MMNewSessionMgr GetSessionByUserName:` 与 `MMSessionInfo.m_contact` 合同、调用、exact `CContact` 返回全部成立；Adapter 随即仍记录 `resultApplied=0`，继续用旧 nil 目标得到 `targetAnchorsMatch=0/connectorInvoked=0` 和负 ACK。用户描述的 A/B/C/D 递进失效与该目标生命周期一致，但根因结论来自这组日志和源码控制流，而非会话标签。
- **33 根因与下一改动边界**：`keyToObject` 的 weak value 本身是正确的私有对象所有权边界，不能改 strong；冲突在 `MFWeChatAdapterProbeContactReresolution` 只返回布尔字典并丢弃已验证对象，且 `targetAnchorsMatch` 在重解析前计算后不再更新。下一候选只把由目标内部 username 精确查询得到的 exact `CContact` 保留到本次 Connector completion，并在应用前后记录身份/准入布尔；不写回 `keyToObject/objectToKey`、不持久化 native object、不记录/展示 username。Connector pointer-only settled 是另一已知 B-005 边界；本窗口失败均未进入 Connector，所以先不在同一候选中放宽它。
- **33 B-005/B-006 证据与清理**：保留 `/private/tmp/meiflow-evidence-b005b006-08833-20260814.z1H1nY/extracted/b005b006-161425-161525-events.txt`（`179763` bytes，SHA-256 `861524954b051c2daa486c16f5a8ebdd42f95a6d51143959a779592427f29884`）、activation chain（`40035` bytes，SHA-256 `780c9a0e1fb18696606a192cc71cfeacbbc35a12c0c6a081dbdc7b4d3c167bc6`）及 manifest。`118273578`-byte raw（SHA-256 `e347afd02aeb4f7c9ac9be5df32b81a971c4c47dd1e6deb3ae8f2df6cf9eb978`）在聚焦核对后已删除，目录约 `220K`。
- **`0.8.8-34` 窄实现、安装与真机结果**：Adapter 只在目标 weak contact 缺失、正确 SessionManager 返回 exact `CContact` 时，把该对象应用到当前 activation并在 Connector completion 闭包内局部强持有；没有写回 `keyToObject/objectToKey`。包 `545622` bytes、SHA-256 `3f80102371d681a4db63665eb309ee84ddd0b6298797895bf194dcd63f1977ba`、payload/设备 UUID=`64F094C1-BD7B-3732-BBD9-EF08166AE9F0` 已安装并核对。`16:56:40–16:57:30` 共 19 次 activation：4 次成功、15 次负 ACK。`16:57:03.804` 的 missing target 精确重解析得到 `targetResultApplied=1`，确实进入 Connector，并完成 root-reset、new chat、settled 与成功 ACK，证明目标侧改动正确。该次成功后旧 current weak contact 已释放；后续失败中 target/current exact 重解析都成功，但 34 固定 `currentResultApplied=0`，导致 `currentAnchorVerified=0/connectorInvoked=0`。因此 34 只解决目标侧，未完成 005/006 联合耐久性。
- **34 证据与清理**：保留 `/private/tmp/meiflow-evidence-b005b006-08834-20260814.6yvzvU/extracted/b005b006-165640-165730-key.txt`（`683299` bytes，SHA-256 `87e4bcdf9c23fafb735197b0a33d29427c4737330b6faca7bc4e0a83c282b467`）、activation chain（`53517` bytes，SHA-256 `9cd88e9ddc060bbd2fea9e5a19eac64ae219eaf898a4889f30930ff97b2a0b32`）及 manifest。`153234643`-byte raw 与 `127582285`-byte 宽窗口文件核对哈希后已删除，目录约 `728K`。
- **`0.8.8-35` 联合修复与实机结果**：Adapter 对 missing target/current 使用同一正确 SessionManager exact 重解析，并分别以本次 activation 的局部强引用保活到 Connector completion；Connector 以 pointer 或 exact stable identity 判定 current/settled 等价，same root/window/scene、栈、sequence、native target observation 和 ACK 门均保留。包、上传和 UUID 保持原记录。用户确认连续切换可用，日志中 33 次 activation 成功；35 因而关闭 target/current 与 Connector pointer-only 两个断点。它没有关闭 Adapter 会话 key 去重。
- **`0.8.8-35` 重复身份新证据（`17:26:00–17:27:30`）**：完整 rebind 基线为 `recordCount=259`，重复会话交互却多次出现 `created=1`，同一进程增长至 263；统计为 activation enqueued=38、ACK success=33、failure=5、new registry records=7，失败副本落在 `pre-invocation-contract`。源码对应为 `objectToKey` 只按 `CContact` 对象实例查 key，新实例未命中就生成 UUID，而现有 Dock 仅按 handle 去重，无法识别两个 handle 属于同一 internal identity。保留证据目录 `/private/tmp/meiflow-evidence-b005b006-08835-20260814.6mlRrL`：focused `413520` bytes、SHA-256 `048c5e1d8ba0618a0e067a62ddd93afe5232d6ce4bfed90ccf0ccc04b312b9b1` 和 manifest；raw `289406356` bytes、SHA-256 `49bf8574fa196ef26f9401831eb4d19c07c84ec6c46171852ca6a4f8871710ec` 在聚焦与哈希确认后已清理。
- **`0.8.8-36` 实现、上传与安装**：Adapter 新增 generation-local stable-token→session-key 双向映射；增量 observation 在生成 UUID 前先探测 exact stable identity 并复用现有 key，全量 rebind 同步该映射，冲突旧 key 从 registry/anchor 集合移除。Transport snapshot 保留微信完整主列表顺序，Coordinator 统一计算可选一个持久 pin、两个 activationCount 最高常用会话和原生顺序尾部，并用同一 seen 集合全局去重。3 秒长按写入 `com.xcode.meiflow/QuickReplyPinnedOpaqueHandle`；固定项使用彩虹圈且覆盖 selected 蓝圈。Connector、B-007、Scene/栈/sequence/ACK 均未改。`./tests/run.sh`、`git diff --check` 和 final arm64e 编译通过。包 `packages/com.xcode.meiflow_0.8.8-36_iphoneos-arm64e.deb`，`546962` bytes、SHA-256 `c61b727b2c10507b26718be935a378aa02dc5b249e7fae83be682b1174381231`、payload UUID=`521A7D80-3BA1-3594-BD5A-50B9B085FF66`。已上传至 `/var/mobile/meiflow-0.8.8-36.deb`，用户完成安装与 SpringBoard 重载；设备 `dpkg-query` 为 `0.8.8-36`，实际注入 dylib UUID 与 payload 一致。功能验收见下一条，当前已结案。
- **`0.8.8-36` 真机结案（`18:05:00–18:07:00`）**：用户按“杀微信→全量头像→连续 A/B→长按 C 3 秒→继续切换→再杀微信重开”完成验收，确认无重复头像、所有会话切换正确、固定会话始终首位彩虹圈，且新微信 generation 中固定与点击继续有效。两代 rebind 均为 `requested/mapped/persisted=259/259/259`；24 次 activation 全部 `settled accepted=1` 并 ACK success；24 次 `conversation-observed` 全部 `created=0/recordCount=259`，`created=1` 与 ACK failure 均为 0。保留 focused `/private/tmp/meiflow-evidence-08836-20260814.gOqqg8/extracted/b005b006-dock-180500-180700-key.txt`（`105057` bytes，SHA-256 `8c81646e446b227de374a09329180e61a1a66f728ea566cc17ba031fe86871f7`）和 manifest；`155419580`-byte raw（SHA-256 `5b4651576ec810ee014414e24000056b1d15123704847a1c3e6cd438eeb6643f`）完成提取后已删除。B-005、B-006 与 36 的 Dock 唯一身份/排序/固定合同结案。

### D0.7 B-004 第一阶段候选包（0.8.8-2）

- **改动文件**：`SmallWindow/MFFlymeWindowShellPresenter.m`。
- **改动内容**：轻量模式的顶部移动区、左下角缩放区、右下角缩放区沿用原有几何 frame 和 gesture delegate，仅增加蓝色/橙色半透明边框与填充作为临时可视化；`bottomInteractionView` 仍保持隐藏，避免改变底部模式切换区域的视觉和触控语义。
- **没有改动**：没有改变 gesture recognizer 的挂载位置、`shouldReceiveTouch:` 命中判断、输入 ownership、拖动算法、对角缩放算法、presentation 状态机或窗口层级。
- **离线验证**：`./tests/run.sh` 全部通过；Theos arm64e/roothide 构建成功。
- **候选包**：`packages/com.xcode.meiflow_0.8.8-2_iphoneos-arm64e.deb`，SHA-256 `c3569bede3274231bc19be33b5ede0834dc999ddb5ea189611cd6132672a2f2a`。
- **验收状态**：已安装到目标真机并完成 SpringBoard 重载；D0.5.1 已完成 B-004 第一阶段功能验收。当前不调整触控区域位置；若后续需要精调，只调整 geometry 参数，不先改状态机。

#### D0.7.1 Mac Terminal 安装与重载命令

> **历史记录，非当前部署指引。**以下 `0.8.8-2` 原始命令和结果仅保留为当时的取证事实，
> 不得复用为 P1A 或后续候选的操作路径；当前唯一部署/取证合同见
> [`CONSTRAINTS.md` 1.1–1.2](CONSTRAINTS.md#1-真机连接ssh-与日志证据)。

以下命令均在 Mac Terminal 执行。第一个窗口保持 `iproxy` 前台运行；第二个窗口执行文件上传、设备安装和 SpringBoard 重载。SSH 登录用户为 root 时不需要再套 `sudo`，`dpkg` 与 `sbreload` 都是在设备端执行。

```bash
# Terminal 窗口 1：保持运行，不要关闭
iproxy -u <device-udid> 2222:22
```

```bash
# Terminal 窗口 2：从 Mac 上传候选包到手机
scp -P 2222 \
  "/Users/<user>/Library/Mobile Documents/com~apple~CloudDocs/Documents/X_Code/MeiFlow/packages/com.xcode.meiflow_0.8.8-2_iphoneos-arm64e.deb" \
  meiflow-iphone:/var/mobile/meiflow-0.8.8-2.deb

# 设备端安装；这条命令仍在 Mac 执行，但 dpkg 在手机端运行
ssh meiflow-iphone \
  'dpkg -i /var/mobile/meiflow-0.8.8-2.deb'

# 设备端重载 SpringBoard；执行后等待桌面和小窗服务恢复
ssh meiflow-iphone '/usr/bin/sbreload'

# 重载完成后核对安装版本和 dylib 是否存在
ssh meiflow-iphone \
  'dpkg-query -W com.xcode.meiflow; \
   test -f /usr/lib/TweakInject/MeiFlow.dylib && echo "MeiFlow.dylib: present"'
```

上述命令默认读取 `~/.ssh/config` 中的 `meiflow-iphone`；它必须指向私钥
`~/.ssh/meiflow_device_ed25519`，不能把 `.pub` 公钥文件当作 `IdentityFile`。完整部署还必须执行设备端包 hash/control 与重载后实际 UUID 核对，当前规则以 `CONSTRAINTS.md` 1.2 为准。

#### D0.7.2 本次实际安装记录

- **电脑端上传**：通过已存在的 USB `iproxy` 转发，将 `0.8.8-2` 包上传至 `/var/mobile/meiflow-0.8.8-2.deb`；设备端确认文件大小 `809162 bytes`。
- **手机端执行**：用户在手机终端执行 `sudo dpkg -i /var/mobile/meiflow-0.8.8-2.deb && sudo sbreload`。
- **结果**：用户确认 SpringBoard 已重载，随后完成 B-004 第一阶段真机验收。
- **证据边界**：本记录只证明包已上传、安装命令已执行且 SpringBoard 恢复；不证明顶部拖动或左右下角缩放已经通过。

### D1. QuickReply 微信真实链路

- **状态**：目标设备主链已验证；代码仍只允许 `com.tencent.xin` / `WeChat` / `8.0.75` / `8.0.75.33`。B-005/B-006 在 36 结案，未知 handle、超时和旧 generation 继续按现有 fail-closed 合同处理，不作为当前已复现 bug。
- **先验收**：微信启动不再触发 watchdog；hello 的 generation/nonce 正确；首个 native observation 后 `revision>0 && rebindComplete=true`；Dock 旧视觉在 rebinding 期间禁点。
- **再验收**：list-root -> native push 单击；同 surface guarded chat-push 单击；连续切换、未知 handle、负 ACK、超时和旧 generation。
- **必须对时**：Dock 点击时间、transport request/ACK、adapter preflight、WeChat navigation/root/chat 证据、SpringBoard report、录屏画面。
- **不得宣称**：ACK 成功不等于 SmallWindow/Workspace 全局稳定；HMAC value-only rebind 不等于无条件恢复联系人；52 的绿色未读圈本地接线/构建通过不等于目标设备读取、通知标记和清除时序已经验收。

### D2. SmallWindow Scene/surface/输入

- **状态**：待实机；私有 ABI 和 owner/surface 合同必须在设备上验证。
- **最小顺序**：冷态打开一个 App -> 热态复用同一 Scene/handle/process -> Interactive/Mounted 原子交换 -> Mini/EdgeHidden -> WorkspaceFull handoff。
- **每次只改变一个变量**：版本、入口、方向、手势或目标 bundle 不能同时改变。
- **成功条件**：同一 generation 下 process/Scene/handle/presenter/client live surface/input contract/SurfaceLease/Workspace route 全部成立；否则记录失败原因并 fail-closed。
- **重点风险**：空壳/黑屏、第二 Scene、owner 交接中间态、Mini 仍可点到 App 内容、系统手势抢占、SpringBoard reload 后内存记录重建。

### D3. Barrage 前台切换

- **状态**：待实机补证；源码已有 sequence、bounded queue、active scene、横屏和 animation generation 门。
- **最小顺序**：单条通知 -> 突发多条 -> App resign/active -> 横竖屏切换 -> 迟到 completion。
- **成功条件**：事件不因 Darwin 合并而丢失；失活后不残留 overlay/标签/动画；前台现有 host window 不变、不创建第二 App window。

### D4. 版本与包序号治理

- **状态**：规则已确定，发布前执行。
- **规则**：已验证功能基线为 B-001=`0.8.8-7`、B-002=`0.8.8-5`、B-004第一阶段=`0.8.8-2`、B-007恢复链=`0.8.8-33/62`、微信Dock=`0.8.8-36`、微信通知精确会话=`0.8.8-50`、事件驱动未读=`0.8.8-58`。74因SIGSEGV被否定；75闭合安全thread；76/77完成getter与thread关系取证；78 IPC失败；79修IPC并取真实断点；80只接通抖音已访问sessionId row和QQ真实cell/通知身份候选。构建完成不升级已验证基线，不得把80写成QQ/抖音完整Dock或通知激活已经真机支持。
- **核对**：发布前从 `control`、Theos 产物 control metadata、`MFVersion.h` 和实际 `.deb` 文件名四处读取，不凭文件名猜版本；记录 SHA-256。
- **清理**：`packages/` 只保留当前明确候选包，旧包移出前先确认无后续比对用途并在记录中留下文件名/哈希。

## 2.1 用户报告的七项问题（2026-08-12 初始代码核查）

本节记录静态代码基线；D0.2 已补充当前设备证据，但任何问题仍不能写成“已修复”，直到窄改动后的实机验收完成。

| 编号 | 当前判断 | 代码证据 | 能否解决 / 真机要求 |
| --- | --- | --- | --- |

### 七项问题的统一取证原则

1. 一次只复现一个编号；记录设备实际安装版本、设备/iOS、精确动作时间和录屏时间码。
2. 先保留能改变判断的原始日志与报告，提取关键行后删除重复导出、临时解码物和无关大文件；用途/哈希写入本轮 manifest。
3. 代码已确认的限制（B-004 的可见命中区域、B-006 的 generation 禁点合同）可以先讨论窄改动；其余问题在拿到设备三方证据前只保留候选解释，不直接改业务路径。
4. 任何修复都先做最小离线检查，再以用户真机现象作为验收标准；不增加大规模回测，不上传 Git。

## 3. 实机日志与证据工作流

### 3.1 连接原则

设备可用后，再根据实际 USB 网络转发/SSH 配置选择 `ssh -i <本机私钥> <user>@<host> -p <port>`。不要预设 `root`/`mobile`、端口、UDID 或 jailbreak 路径；先用本机已配置的 host/key 和设备枚举结果确认。公钥用于设备授权，私钥只在 Mac 侧用于握手。

每次会话在临时目录保存：

```text
/private/tmp/meiflow-evidence-YYYYMMDD-HHMM/
  command.txt       # 命令、时间、目标进程
  raw/              # 原始日志，仅本轮确实需要的文件
  extracted/        # 经过筛选的关键行/报告
  manifest.txt      # 文件用途、大小、SHA-256、保留期限
```

### 3.2 证据要求

1. 先写“观察到的现象”，再写“可能解释”；没有日志证据不下根因结论。
2. 记录精确时间、进程、bundle、generation、revision、request/operation ID 和 reason code；日志不得写通知正文、联系人姓名、username、私有指针或私钥。
3. 结论至少由两类材料互相核对：例如源码调用顺序 + 设备日志，或 unified log + 持久报告 + 录屏时间线。单一日志行不能替代完整状态合同。
4. 一条方向被证据否定后，立即标为“已否定”，切换到候选方向；不要为迎合旧方案继续堆补丁。
5. 需要外部资料时可以查询 GitHub/官方资料，但必须核对版本、设备和 ABI，不能把第三方代码直接当作当前系统合同。

### 3.3 大体量文件保留与删除

| 文件 | 默认处理 | 说明 |
| --- | --- | --- |
| 原始 crash `.ips`、首次完整日志 | 保留 | 在对应问题关闭前保留；写入 manifest 和哈希 |
| 能改变判断的关键日志片段、报告 plist、录屏 | 保留 | 记录来源、时间范围、脱敏状态和用途 |
| 重复导出、已提取完且不含新信息的日志 | 及时删除 | 删除前确认与原始证据不再有差异 |
| 失败下载、临时解码图片、重复构建中间目录 | 及时删除 | 不放入仓库，不作为后续证据 |
| 当前用于实机测试的 `.deb` | 保留 | 与测试记录和 SHA-256 绑定；下一包替换前再判断是否需要比对 |
| 仍可能回答后续问题的原始文件 | 暂保留 | 在 `manifest.txt` 写“用途/负责人/最晚清理时间”，问题关闭后复核 |

不确定是否有用时不立即删除；先把文件用途写进 manifest。已确认无用的中间文件应在本轮结束前删除。严禁删除唯一原始证据、用户文件或未完成报告。

## 4. 测试与验收边界

- 默认不增加大规模回测、长时间压力测试或全量回归。只运行与当前改动直接相关的静态检查、源码守卫、纯逻辑单测或包结构核对。
- 实机测试是功能验收标准；本地编译/静态测试只能证明代码结构和离线合同，不能把“已接线”写成“已通过”。
- 每个问题采用“一个最小复现 + 一个相邻安全检查”的测试量：例如一次点击/一次切换/一次失活，再确认没有破坏 owner、generation 或输入边界。
- 测试输出必须区分：源码/离线通过、设备日志观察、用户视觉/录屏结果、仍未验证项。
- USB 不可用期间不伪造设备结果；设备可用时也只把已对时日志写成设备事实，其余继续保留为待验证项。

## 5. Git 与发布操作约束

- 默认只在本地工作区修改、查看 `git diff`/`git status`；不自动 `git add`、commit、push、创建 PR、上传 GitHub 或生成远端 release。
- 只有用户明确说“上传/推送/提交/创建 PR”等，才执行相应 Git 操作，并先展示待上传范围、包文件和敏感信息检查结果。
- `.deb`、SSH 私钥、原始设备日志和包含个人数据的报告不得上传；需要共享时先脱敏并由用户明确授权。

## 6. 每个开发任务的记录模板

```markdown
### D-xxxx 标题
- 状态：待取证 / 已取证待方案 / 正在开发 / 待实机 / 已验证 / 已否定
- 版本/设备：
- 用户现象：
- 直接证据：日志路径、关键行、报告键、录屏时间点、SHA-256
- 竞争解释：A / B（各自支持与反证）
- 选择的最小改动：
- 离线检查：
- 实机步骤与预期：
- 实机结果：
- 后续文档：PROJECT / PITFALLS / 继续保留在 DEVELOPMENT
```
