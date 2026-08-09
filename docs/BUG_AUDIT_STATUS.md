# MeiFlow 0.7.58 Bug 审计状态

## 0.7.58 取证范围

- MF-SW-058-01 / P1 / 待录像与日志闭合：首次冷态小窗真实微信内容先闪现，随后小窗持续白屏；关闭后第二次
  及后续打开可正常显示。该现象不能再描述为“白色启动层先出现”。
- 本版仅补 45 秒系统启动动画只读观察和小窗 host 建立后 6 秒 Surface 时间线；0.7.57 的 owner/process/
  update transaction/presenter/reveal/fullscreen/手势执行顺序全部保持不变。
- 对比证据必须包含两轮独立冷态录屏：正常点击微信图标、魅流入口打开微信小窗。只有视频时间点与
  process/Scene/layer/presentation layer 同步后，才决定修 transaction 边界、Presenter 绑定或启动表示。

## 0.7.57 后续审计结论

- MF-SW-057-01 / P0 / 已确认、修复待真机：0.7.56 在 06:05 和 06:11 的 `edge-gesture`/`settings-test`
  请求都已到达，随后于 0.0003 秒内失败。系统仍有同一后台微信 Scene/handle、process running，readiness 为
  `backgrounded=1/contentState=0/visibility=1/layerCount=0`；唯一阻断是 sbreload 后 lifecycle store 为空。
- 之前结论纠正：把“无 record 后台 Scene 继续安全失败”作为 0.7.56 测试前提，却同时要求用户“不打开设置
  直接使用”，两者互相矛盾。状态球没有失效，失败在 provider Owner 门。
- 修复策略：仅在该分支用已验证的四实参 entity initializer 重建包装；必须严格满足 entity class、现存
  handle 指针、现存 Scene 指针和 identifier 全部相同，才写 record 并复用已闭合的热态 transaction。
- 失败策略：initializer ABI 不完整、抛异常、handle/Scene/identifier 任一不同都停止；不调用 LS open、
  Scene factory、process launch、direct activate。schema 55 保存每项门和异常。
- 本地验证只覆盖编译、测试和静态身份门；initializer 是否返回系统现存 handle、transaction 是否恢复同一
  Scene、是否有 Safe Mode 必须由 0.7.57 真机报告回答。

## 0.7.56 后续审计结论

- MF-SW-056-01 / P1 / 已修复待真机：schema 53 显示 presenter host 在 `layerCount=0` 时已可见，旧 surface
  门只负责移除 cover，不能阻止黑 host 暴露。现 shell 先透明附着，`presenterReady && layerCount>0` 后由
  service 显式 reveal；`contentState=2` 继续作为完整 interactive-ready 证据。
- MF-SW-056-02 / P1 / 已修复待真机：0.7.55 两个目标均记录 `iconAvailable=0`，旧 provider 仍可留下空深色
  card，且 cover level 低于 shell。现 icon 不可用即不创建 cover；可用 cover 位于 staged shell 之上并只在
  host reveal 后淡出。
- MF-SW-056-03 / P1 / 已修复待真机：顶部、底部和下角 recognizer 位于 transformed shell 内，命中范围会
  随 0.7669 等比例缩小，并与真实 App host 手势竞争。现四区移动到 overlay root，以最终视觉 frame 生成
  固定物理命中区；上边全宽，下边和下角互斥。
- MF-SW-056-04 / P2 / 已修复待真机：0.7.55 报告缺少边缘手势事件，无法判断“滑不动”属于未命中、方向
  拒绝还是 action 未执行。schema 54 新增 reveal、top/bottom/resize 的结构化事件及区域 frame。
- MF-SW-055-03 / P1 / 仍未闭合：sbreload 后无 retained Owner record 的后台 Scene transition 没有新证据；
  0.7.56 没有恢复同步 LS open、direct Scene activation 或其他猜测写路径。
- 0.7.55 抖音第二次操作命中 `open-skipped-active`，原因是第一轮底边关闭没有成功；它不是热态复用证据。
  本轮必须先确认关闭事件和终态，再做第二次热态。
- 本地验收边界：纯 C geometry/state 测试、Objective-C lifecycle store 测试、arm64e tweak/prefs 构建与 plist
  校验；黑屏、命中灵敏度、App 启动画面和 Safe Mode 必须由 0.7.56 真机报告闭合。

## 0.7.55 本轮后续审计结论

- MF-SW-055-01 / P1 / 已修复待验证：单一 Owner lease 会被不同 App 相互覆盖。现改为容量 6 的每 bundle
  `MFApplicationLifecycleStore`，并新增 LRU 淘汰测试。
- MF-SW-055-02 / P1 / 已修复待验证：provider 在 presentation manager 出现后就返回，service 又立即移除
  启动封面，会在 `contentState=1/layerCount=0` 暴露黑屏。现 session 实时公开 readiness，封面只在
  `contentState=2 && layerCount>0` 后淡出，8 秒超时单独落日志。
- MF-SW-055-03 / P1 / 修复中：sbreload 后已有后台 Scene、但没有 retained Owner record 时，旧代码同步调用
  LS open，可能阻塞 SpringBoard并把 App 先切全屏。该 fallback 已删除；schema 53 记录
  `existing-background-owner-contract-required` 后安全失败。系统 Owner transition 尚待下一轮闭合。
- MF-SW-055-04 / P1 / 已修复待验证：service/provider/封面/全屏 handoff 的目标 bundle 分散硬编码微信。
  现全部从 request bundle 传播，设置页可选微信、抖音和 QQ 进入同一个 adapter。
- MF-SW-055-05 / P2 / 已知：一个 bundle 存在多个 main-display Scene 时当前仍安全拒绝，尚未建立
  primary/default/最近使用 Scene 选择策略。
- 本地验证：四组测试通过、arm64e tweak/prefs 构建通过、plist 校验通过；设备行为没有提前声明成功。

本轮真机门：分别验证微信和抖音冷态、同一 SpringBoard 内第二次热态；随后 sbreload 保留后台 Scene，确认
只命中 Owner-record-missing 诊断、无全屏跳转、无 Safe Mode。

## 0.7.54 本轮审计结论

- 已确认架构偏差：当前生产 provider/service/launcher/通知仍以微信为中心，不能直接宣称“支持所有 App”。
- 已确认需求边界：所有 App 共用正常冷启动、热恢复、Scene 身份与 presentation；微信、QQ、抖音的会话条
  属于可选连接器，不进入通用生命周期核心。
- 已加入只读 schema 52 观察器；无 App open、process launch、Scene factory/update/activation 和方法 Hook。
- 本地已通过三组纯逻辑测试与 arm64e 编译；正常图标冷/热轨迹及 SpringBoard 稳定性仍须真机报告确认。
- 审计状态：未闭合。闭合条件为微信与至少一个非微信 App 的两轮 schema 52 报告，且无 Safe Mode。

更新时间：2026-08-08

本轮根据 0.7.52 schema 50 真机历史继续审计。范围限定为“重载后无需设置”的入口生命周期、系统现有
微信 Scene 的采用/恢复、小窗与全屏双向呈现、冷态过渡可见性和可诊断性；不重新放宽 direct FrontBoard
写入禁令，也不把通知和两级挂载的未验收项写成通过。

| ID | 严重度 | 证据与影响 | 处理状态 | 仍需验证 |
| --- | --- | --- | --- | --- |
| MF-SW-050-01 | P1 | 全屏透明 `UIWindow` 若按普通 window 命中，会吞掉前台 App 全屏触摸 | 已关闭：0.7.50 真机普通桌面、App、通知触摸无异常 | 无 |
| MF-SW-050-02 | P1 | 关闭、锁屏和全屏 handoff 可能同时进入异步 close，产生重复 detach | 已修复：service 按 coordinator 身份与 `Closing` 状态去重 | 快速连点关闭/锁屏 |
| MF-SW-050-03 | P1 | 非法状态若先执行 presenter 动画再发现状态不可转移，会造成 UI 与状态机分裂 | 已修复：coordinator 先检查合法转移，再调用 presenter | 最小化/贴边/恢复快速交错 |
| MF-SW-050-04 | P1 | 继续自动启动 TrollOpen observer 会与第三方方法替换和系统启动时序冲突 | 已修复：生产编译链和 runtime startup 均移除 observer | 关闭 TrollOpen 后冷/热打开 |
| MF-SW-050-05 | P1 | launcher 或小窗使用普通全屏 overlay 会影响游戏、桌面和通知正常触摸 | 已关闭：0.7.50 真机未出现普通触摸干扰 | 无 |
| MF-SW-050-06 | P2 | Preferences 每次读取都同步磁盘会放大手势热路径开销 | 已修复：仅启动和 preferences.changed 时同步 | 设置开关即时生效 |
| MF-SW-050-07 | P2 | 左右底角透明捕获区过大会抢系统 Home/返回手势 | 已关闭：0.7.50 左右底角入口正常，普通触摸无异常 | 无 |
| MF-SW-050-08 | P2 | 通知短视图私有类或 section 对象链变化会导致微信下滑无响应 | 已确认：0.7.50 被系统快捷回复 pan 抢占；转入 MF-SW-051-02 | 0.7.51 微信通知下滑 |
| MF-SW-050-09 | P2 | 全屏 handoff 私有 ABI 变化可能导致调用错误 | ABI 门有效；0.7.50 目视全屏成功但 `BOOL` 返回 false 导致报告误判，转入 MF-SW-051-03 | 0.7.51 报告终态 |
| MF-SW-050-10 | P2 | 旋转后旧中心/缩放可能把窗口移出屏幕 | 已修复：Scene 尺寸变化时重新夹取 scale/center 并持久化 | 横竖屏往返 |
| MF-PREF-050-01 | P2 | PreferenceLoader 列表无头像，且旧深色资源在黑色设置页不可辨识 | 已关闭：0.7.50 真机头像显示 | 无 |
| MF-ARCH-050-01 | P3 | 弹幕实现散落项目根目录，职责与 SmallWindow 不对称 | 已修复：迁入 `Barrage/`，同步 Makefile 和测试引用 | arm64e 构建已通过 |
| MF-SW-051-01 | P1 | 0.7.50 用按钮/pinch 表达缩放、最小化和贴边，与用户确认的魅族区域手势冲突 | 部分关闭：0.7.51 真机已通过上边移动、上角最小化/恢复、下边上下动作和两个对角锚点缩放；可见横条/角标与二级挂载转入 MF-SW-052-01 | 0.7.52 无标记命中区与二级挂载 |
| MF-SW-051-02 | P1 | recognizer 虽附着 short-look，但 schema 47 只有 `attached`，没有 `should-begin/triggered`；系统快捷回复仍取得手势 | 0.7.51 修复未成立，转入 MF-SW-052-02；不能再通过降低阈值猜测 | schema 49 必须出现宿主、系统 pan 优先级、方向门和 triggered |
| MF-SW-051-03 | P1 | 0.7.51 全屏最终可见，但 `fullscreen-prepared` 到 handoff 约 10–11 秒且先暴露桌面 | 报告语义修复不等于交接正确，转入 MF-SW-052-03 | 现有 Scene 在 workspace open 前后 token 不变，桌面不暴露，耗时显著收敛 |
| MF-SW-051-04 | P2 | 最小化或贴边时若持久化当前 compact/hidden center，重启后正常窗口会落在错误位置 | 已修复：compact/edge 状态只持久化 `normalCenter` | 最小化/贴边恢复位置 |
| MF-SW-051-05 | P3 | RootHide 下 `/var/mobile` 直接报告镜像未生成，文档却把路径写成权威报告 | 已修复：明确 CFPreferences 三个 key 为权威数据，文件镜像仅 best-effort | 无 |
| MF-SW-052-01 | P1 | 0.7.51 仍显示顶部横条和底部箭头/斜线；最小化后只有点击恢复，无法继续向边缘拖入官方 Flyme 的 edge-hidden 状态 | 已实现：shell bounds 等于真实内容，全部可见控制标记移除；整条顶部 36pt、底部中点和两下角使用互斥透明命中区；状态固定为 `interactive -> minimized -> edgeHidden`，隐藏态点击先回 minimized | 真机检查无标记、下角位置、两级挂载左右对称 |
| MF-SW-052-02 | P1 | 通知 pan 绑定 `NCNotificationShortLookView` 后从未收到 begin，说明触摸宿主/失败关系仍归错 | 已实现：改绑 `NCNotificationViewController.view`，沿 look-view/宿主/祖先与有限子树收集系统 pan，并显式令系统 pan 等待 MeiFlow pan 失败；保留最近 24 条 schema 49 历史 | 微信下滑不出现快捷回复并打开小窗；普通点击及非微信通知不回归 |
| MF-SW-052-03 | P1 | 全屏先关闭 presenter/session 再 `openApplicationWithBundleID:`，同 Scene 热交接被人为打断 | 已实现：先保持 presenter 和 Scene 可见并调用精确 ABI 的系统 workspace open route，记录前后 Scene token/调用耗时，再延迟 0.24 秒对称关闭小窗 presenter；仍不调用 direct `FBScene activate/deactivate` | 小窗到微信全屏视觉秒切、无桌面闪现、同 Scene token、无 Safe Mode |
| MF-SW-052-04 | P1 | 冷态要等 update transaction completion 后才创建 presenter，真实 LaunchScreen 阶段已经结束，因此等待后直接出现微信主页 | 已实现：update `begin` 同步得到 Scene 后，以 20ms 只读轮询精确 `uiPresentationManager` 合同；manager 可用即走既有 presenter 链，completion 仍是安全后备；不伪造聊天页、不直接激活 Scene | 清除微信后打开小窗，能看到真实微信启动阶段再进入主页；报告命中 early-manager 事件 |
| MF-SW-053-01 | P1 | schema 50 中设置入口成功，而底角和状态球在同轮均立即失败；provider 把 Settings Scene/后台轮询这一安全探针错误保留成生产启动门 | 已修复：生产 provider 从统一请求直接解析 main-display 微信 Scene，`requiresSettingsScene=false`；设置只保留测试入口 | sbreload 后不打开设置，从底角和状态球分别冷态打开 |
| MF-SW-053-02 | P1 | 进程内 Owner lease 在 sbreload 后必然丢失；把 lease 当成现有系统 Scene 的资格证明，会拒绝正常全屏/后台微信 | 0.7.55纠正：LS workspace open不是小窗Owner恢复合同，旧“已修复”结论撤销；转 MF-SW-055-03 | 获取无record后台Scene的系统Owner transition合同 |
| MF-SW-053-03 | P1 | 冷启动调用成立但用户在真实 host 到达前看不到任何反馈，且不能用伪造聊天页掩盖等待 | 已实现：请求开始立即显示只含系统微信图标的 pass-through 过渡封面；host ready、失败、关闭或 8 秒保护超时均移除 | 冷态立即可见、真实内容到达后无残留，普通触摸不回归 |
| MF-SW-053-04 | P1 | “小窗和全屏是同一 App 的两种呈现”尚缺双向真机闭环；只验证最终能打开不能证明页面/Scene 保持 | 已实现同一入口解析与 workspace-before-close 顺序，schema 51 记录交接前后 token/耗时 | 小窗→全屏与全屏→小窗连续 5 次，页面状态保持、无桌面闪现、无 Safe Mode |
| MF-SW-053-05 | P2 | service 过去只保存包装后的错误文字，入口立即失败时看不到 provider 内部具体门 | 已修复：schema 51 保存有界 error chain、provider events、failure context 和 interactive session snapshot；不含通知内容 | 任一失败报告可定位到 cold/adopt/resume 具体阶段 |

## 本轮审计状态记录

- 审计类型：后续审计；继承 0.7.49 Owner 冷创建证据和 0.7.51 已通过的真实输入/区域动作。
- 检查范围：统一入口→service→provider 的真实调用链、系统 Scene 枚举、无 lease 采用、后台系统恢复、
  presenter 生命周期、双向全屏交接和 schema 51；未重审弹幕、通知 pan 和 Flyme 两级挂载实现。
- 证据来源：0.7.52 用户反馈、schema 50 生产历史、当前源码和已闭合的 iOS 17.1.1 精确 ABI。
- 状态变化：新增 MF-SW-053-01 至 05；源码层均已处理，但没有提前声明真机通过。
- 本地验证：弹幕 geometry、small-window 状态机、interaction geometry 三组测试与 arm64e Debug 编译通过；
  plist、deb 和设备行为在最终构建阶段再次校验。
- 未闭合：0.7.53 sbreload 后冷态、系统后台恢复可能出现的全屏闪帧、全屏↔小窗页面保持、连续切换、
  Safe Mode；0.7.52 的通知与两级挂载也仍未由新报告闭合。
- 下一轮起点：只读取 schema 51 生产历史；若 `resume-existing-system-scene` 失败或闪全屏，先依据 readiness/
  token/耗时定位，不恢复 direct `FBScene activate/deactivate` 或未知 FrontBoard transaction。

## 0.7.55 审计状态记录

【已排查模块】
- 模块名：统一入口、生产 service、iOS 17 provider、session readiness、Owner 引用生命周期、设置测试路由。
- 排查深度：详细。
- 已发现问题：MF-SW-055-01 至 MF-SW-055-05。
- 是否需要下一轮继续：需要，重点是无 record 后台 Scene 的系统 Owner transition。

【未排查模块】
- 模块名：通知 pan、Flyme 两级挂载、会话 connector、任意已安装 App 目录。
- 原因：本轮只重构主体生命周期，避免把输入/UI问题混入 Owner 单变量测试。
- 建议优先级：Owner transition 后依次 P1、P2、P2、P2。

【已确认 Bug】
- Bug 编号：MF-SW-055-01、02、03、04、05。
- 严重等级：P1、P1、P1、P1、P2。
- 当前状态：01/02/04 已修复待验证；03 修复中；05 已知。

【待验证问题】
- 问题描述：通用冷创建是否对微信/抖音均成立；surface 门是否消除中间黑屏；LRU record 是否支持两 App
  交替热态；sbreload 后无 record 分支是否只失败、不跳全屏且无 Safe Mode。
- 需要什么日志、测试或代码上下文：schema 53 生产历史和用户目视结果。
- 建议验证方式：按 0.7.55 测试顺序，不测试全屏和通知，避免多变量。

【下一轮建议入口】
- 建议从哪个模块开始：`MFSceneSessionProviderIOS17` 的 `existing-background-owner-contract-required`。
- 建议重点看哪些调用链：existing handle/Scene -> SpringBoard owner request/transition -> 同 Scene foreground client。
- 建议重点验证哪些性能问题：所有 owner 调用必须异步或有界，禁止再次在 SpringBoard 主线程同步 LS open。
