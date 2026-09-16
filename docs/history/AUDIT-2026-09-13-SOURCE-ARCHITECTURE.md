# 2026-09-13 当前源码架构与业务审计

本文按当前工作树（`com.xcode.meiflow` / `0.8.8-331`、HEAD `301a9b1`）重建，不把目录中的历史实现、旧验证文件或测试夹具当成生产入口。工作树已有大量未提交修改；以下结论针对这棵树，不能外推到 HEAD 或旧包。

## 入口、编译和进程边界

`Makefile` 的主 target 是 RootHide `arm64e` tweak，deployment target 为 17.1；`MeiFlow_FILES` 实际由 `Tweak.xm`、`Runtime`、`Barrage`、`QuickReply`、`SmallWindow` 分组组成，共 146 个 `.m/.c` 加 1 个 `Tweak.xm`。`MeiFlowCamera_FILES` 是 4 个 Foundation/IPC 实现，单独注入 `mediaserverd`。`MeiFlow.plist` 注入 SpringBoard、Preferences、`com.apple.UIKit`、QQ 通知服务和微信通知扩展；`MeiFlowCamera.plist` 只注入 `mediaserverd`。

`Tweak.xm:%ctor`（约 255 行起）先执行精确的 iOS 17.1.1 运行门和 factory-reset preparation。非 SpringBoard 进程的实际顺序是：

1. exact QQ/微信通知扩展身份命中后只安装 identity probe 并立即返回；
2. 普通 UIKit 进程按能力启动 Barrage、Scene、生命周期和键盘 client；
3. Preferences 只接设置图标 hook 后返回；
4. 微信主进程启动 `MFWeChatQuickReplyProbe`，QQ/抖音主进程启动 `MFPlatformQuickReplyRuntime`。

SpringBoard 分支先注册相机状态、诊断、Barrage server、Platform QuickReply server、Dock、键盘和系统 hook，再延迟约 2 秒启动 `MFSmallWindowService` 并绑定 `MFNativeApplicationRouter`。`MFExternalApplicationDiagnostics start` 当前在 SpringBoard 分支调用两次（早期一次、绑定 native router 后一次）；其内部有幂等保护，但第一次安装时 router 尚未绑定，文档和诊断不能把两次调用写成两个独立服务。

## IPC 实际拓扑

Runtime、Barrage、Scene 和 Keyboard **不是独立的底层端口**：它们都通过 `Runtime/MFInterprocessBridgeCore.m` 创建的 `com.xcode.meiflow.ipc` CFMessagePort，使用不同 message ID 和状态字段分域。Camera、键盘、diagnostic、foreground/Scene 和 Barrage 请求都走这条底层 port；Darwin notification 只承担唤醒或撤销，不承载可靠 payload。

Platform QuickReply 是另一套真正独立的端口组：`MFPlatformQuickReplyTransport.m` 为 QQ、微信、抖音分别维护端口和 generation；其内部同时承载 live-v2 publication 与抖音 legacy Store，但两种 schema 的状态和清理规则不能合并。

因此正确的架构表述是“一个通用 IPC port，按 message ID/状态域隔离；三个平台 QuickReply 端口独立”，而不是“每个 Runtime 模块各有独立 port”。

## SmallWindow 实际调用链

```text
Tweak.xm:%ctor
  → SpringBoard MFSmallWindowService(root)
  → workersByBundle[Bundle] / SessionContext
  → Coordinator / OpenTransaction
  → exact Scene + handle + process + owner resolution
  → Provider / OwnerHandoff / Surface readiness
  → ShellPresenter + VisualTransition
  → stable role commit / report
```

`MFSmallWindowService.m` 通过约 18 个 `.inc` 文件拼为一个编译单元；`.inc` 是职责分片，不是对象边界。Root Service 持有跨 bundle 的 worker、Registry、角色计划和全局队列；worker 绑定单一 bundle 的 context、coordinator、presenter 和 Workspace 事务。Lightweight、Mini、EdgeHidden 各自最多一个，浮动记录总上限为 3；WorkspaceFull retained 不占浮动槽位。

Registry 的底层 key 是 `recordsByBundle[bundleIdentifier]`（`MFSmallWindowSessionRegistry.m:104-160`），所以同一 App 当前只能有一个 Session/浮窗记录；同一 App 多 Scene 或多账号并存不是现行合同。若未来要支持它，key 必须升级为 bundle+scene/account，并同步修改角色、路由和清理语义，不能只替换字典。

打开成功必须同时满足业务请求仍为 current、Scene/handle/process/owner identity 未漂移、Surface readiness 达标并完成稳定角色提交。动画结束、Coordinator 状态、Shell 可见或 `presentationReadiness` 都不能单独证明 Workspace owner 或目标 Surface 首帧已完成。

## QuickReply、Barrage 与能力矩阵

QQ、微信和抖音共享 Dock 外壳，但 inventory、identity、unread、native route、空列表语义和清理状态分别实现。QQ/微信使用 current-generation live-v2；抖音使用 legacy Store，并有 current-prefix/final-full 两阶段发布。`processGeneration` 是 App 进程代际，不是账号代际；当前业务仍是单账号，没有多账号切换隔离。

能力边界由不同代码列表决定：Barrage 监控微信、QQ、抖音和抖音极速版；QuickReply 只实现微信、QQ、抖音；SmallWindow app catalog 与通知小窗也只列三者。因此抖音极速版当前只有弹幕来源，不能写成支持 Dock、小窗或原生会话导航。

Barrage 在无横屏 host、资格撤销、宿主窗口更换或布局失效时会 `cancelAndClear`，当前语义是 fail-drop；如果业务要求“旋转后继续显示”，需要单独设计 TTL/重试，而不是把现有清理写成暂存。

## 重复逻辑和业务偏离

| 发现 | 代码证据 | 影响 | 建议 |
| --- | --- | --- | --- |
| 通用 IPC 被文档误写成多端口 | `MFInterprocessBridgeCore.m:8-24, 664-724, 1197-1230, 1281-1300` | 误判故障隔离和端口重启边界 | 文档改为单 port + message-ID 分域；保持逻辑状态隔离 |
| 普通 UIKit App 重复启动 Scene publisher | `Tweak.xm:%ctor` 启动 `MFForegroundBarrageClient` 后，client 内又启动 `MFAppSceneStatePublisher`，随后 `%ctor` 再次启动 | 当前有幂等 guard，但启动责任分散，未来改动容易失去幂等 | 统一由一个 owner 启动，保留 publisher 自身幂等作为防线 |
| SpringBoard 诊断 start 两次 | `Tweak.xm` SpringBoard 分支早期和 native router 绑定后各一次 | 第一次 hook 期间没有 router，日志容易被误读 | 明确“早期仅安装诊断，后期绑定 router”；后续收敛调用责任 |
| WeChat 身份提取重复 | `MFWeChatLiveDisplayProducer.m:93-160` 与 `MFWeChatSourceRelativeRouter.m:103-207` 均读取 GetContact/m_nsUsrName 并做签名/长度校验 | ABI 漂移时 producer 和 route 可能得出不同身份 | 抽只读、平台专属 ABI helper；不合并 route 行为 |
| QQ inventory 有旧 wrapper 和 live-v2 主路径 | `MFQQQuickReplyAdapter+Inventory.inc:258-456, 458-758` | 维护者容易把 wrapper 当第二套业务实现 | 在入口和文档标明前者仅重试包装，后者是生产 live-v2 |
| Service 多处重复 identity/generation/owner 校验 | `RoleContracts.inc`、`RolePresentation.inc`、`FullscreenHandoff.inc`、`LockRecovery.inc` 等 | 失败原因、字段命名和 stale 判定可能漂移 | 抽无副作用 validator；不能合并不同 owner、恢复和业务状态 |
| 热/冷启动重复计算方向和 display basis | `OpenPipeline.inc`、`BootstrapHandoff.inc`、`ColdBootstrapHandoff.inc` | fallback/unknown 处理差异会造成场景漂移 | 抽统一 `resolveTargetAspect/displayBasis` 纯策略函数并加值测试 |
| 微信单条坏数据会清空整个 Dock | `MFWeChatLiveDisplayProducer.m:442-445`，inventory probe 的 ABI/mapping 不完整分支 | 短暂私有 ABI 波动导致所有会话消失，用户看到空 Dock | 区分 transient-unready、authoritative-empty；短 TTL 保留上一 confirmed snapshot |
| 抖音分页失败被永久标记 finished | `MFPlatformQuickReplyRuntime.m:1199-1203, 1460-1470` | 临时分页超时后只剩 prefix，后续更新不再自动 full retry | 将 succeeded/failed 分开，使用有界指数退避；full 仍严格校验 |
| 抖音多个 hook 触发同一全量扫描 | `MFPlatformQuickReplyRuntime.m:2905-2957` → `observeDouyinChatsDidUpdate` | 页面更新密集时重复扫描和 publication | 对同一 generation 做 debounce/coalesce，保留 latest-wins |
| 平台头像编码和占位判定不一致 | `MFPlatformQuickReplyRuntime.m:884-949` 会拒绝近纯色图；`MFWeChatAvatarProvider.m:126-163` 仅缩放/JPEG | 同一类默认头像在不同平台的可用性不同 | 先在文档明确平台差异；若产品要统一，再抽共享 detail policy |
| 无 bulletin ID 时事件 ID 不稳定 | `Tweak.xm:111-116` 用 `sectionID + NSDate description` | 重发、跨进程或时区变化时去重边界不稳 | 优先使用稳定 record ID；否则使用固定格式时间戳或哈希，并保留短 TTL |
| WeChat route capability 只缓存首次结果 | `MFWeChatSourceRelativeRouter.m:119-160` 的 `dispatch_once` | 首次 image/class 尚未加载时永久缓存 NO，后续 ready 也不能恢复 | 在已确认 manager 后再探测，或按 class/IMP fingerprint 做有限重试 |
| 抖音从有会话变为空时没有明确清理合同 | `MFDouyinQuickReplyAdapter.inc:1938-1985` 空字典只尝试一次 load；Runtime full-load 预检又要求 globalCount>0 | 账号会话全部消失时旧 Dock/handle 可能残留 | 增加 account-generation 或可证明的 authoritative-empty；在此之前文档必须标明这是未闭环边界 |
| WeChat producer 的 started 是 fail-once | `MFWeChatQuickReplyProbe.m:264-272` 先置 `started=YES` 且忽略 producer start 返回值 | App Group/key material 或 hook 暂时不可用时，后续不会自动重试 producer | 拆分 attempted/ready，允许连接或前台事件触发有界重试 |
| Barrage 在 admission 前记录去重 ID | `MFBarrageController.m:224-240, 405-413` 先加入 recent set，竖屏/无 host 时随后丢弃 | 同一 bulletin 稍后恢复横屏再投递会被去重，用户永远看不到 | 若继续 fail-drop，明确这是产品语义；否则只在 admission 成功后记去重，或给 dropped 事件短 TTL 重试 |
| 多 Scene 可见控制器选择不稳定 | `MFQuickReplyVisibleSurface.m:3-30` 遍历 connectedScenes，命中第一个 foregroundActive normal window | 多个 active Scene 时 Dock/route 可能绑定到错误 Scene | 用 key-window/激活时间/目标 process 做唯一化；无法证明时 fail-closed |

这些问题中，前五项主要是结构和维护风险；后四项会直接改变用户可见业务，优先级更高。平台身份、空列表和 native route 不应为了 DRY 被强行统一。

## 验证边界

当前 `bash tests/run.sh` 在本工作树退出 0，说明完整离线测试入口通过；测试输出包含大量 focused/source/纯逻辑夹具，不等于私有 ABI、跨进程端口、Surface 首帧或设备 E2E 已通过。331 现有包文件存在，但同候选设备动画视频和完整跨 App 返回矩阵仍需绑定包身份、加载镜像 UUID、操作窗口和连续日志后才能关闭。

## 推荐实施顺序

1. 先修正文档和启动责任清单，明确单通用 port、三平台端口、能力矩阵和 331 设备缺口。
2. 抽取不改变业务语义的 `identity/generation/expiry` 与方向纯函数，先用现有 focused tests 锁定行为。
3. 处理微信 transient-unready 保留策略、抖音 full-load 失败重试和统一 debounce；每项单独验证空列表、迟到回调和用户可见结果。
4. 最后再评估拆分 `MFPlatformQuickReplyRuntime`/`Transport` 大文件。拆分只能改善边界，不能把三平台 ABI、live-v2 与 legacy Store 合并。
