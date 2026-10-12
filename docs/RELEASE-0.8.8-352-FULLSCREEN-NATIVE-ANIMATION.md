# 352：BF4E85E6 整屏闪黑复核与原生重复动画候选修正

## 范围和证据边界

用户实测 351 在 Lightweight 下拉恢复 fullscreen 时仍有整个屏幕闪黑。本轮仅处理该方向的转场，并补充释放后的目标观察。位置、图标、启动占位、相机、普通 Home 和 Mini 布局不调整；未安装、重载或操作手机。352 是待实机验证候选，不声明全部黑帧已解决。

输入 `2026-09-22_17-22-20-927__2026-09-22_17-22-37-779_BF4E85E6.zip`，SHA-256 `960d011e18147bc8b01973a8234a627318508f2713ae7168cb03245f7e4b309e`。11 个导出清单文件的长度/哈希一致，44517 条系统记录可解析，采集序列连续。当前采样只使用结束历史 [6]、[7]，不把 [0..5] 的历史操作当成本次实时事件。源码基线和设备对应 351：`0e6e713a610825fd7c8f75e5196fae68100dcb2e12a2ac57ab5b9d092dded05d`。

## 本次发现（时间 UTC+8）

1. 两次操作都保留 Scene `0x280e9e640`、Handle `0xc10e6c610`、进程对象 `0xc1794e190` 和微信 PID 19704。包装 Session 不同，但每次交接内 expected/preserved token 一致。
2. 第一次 17:22:28.421 实际触发 `fullscreen-empty-source-canvas-yielded-v351`。准确系统目标已有匹配 context 496178835，源已无远程内容；此时目标物理框仍为 `{{2.5175,27.7251},{383.0342,830.3947}}`，尚在原生动画中。351 并非未生效。该分支隐藏的是 overlayWindow.alpha，而不是 shell.alpha，因此仅看旧的 shellAlpha=1 不能判定未让出覆盖。
3. 第二次 17:22:34.525 提交逻辑归属前，源有远程内容而系统目标尚无匹配 context。释放后 17:22:34.531 的 `visualHandoffAfterRelease` 已记录同一个准确目标获得 context 496178835、物理框 393×852。351 已有一次即时释放后快照，不能说完全没有这项证据，也不能说目标一直黑着。
4. 系统 `system.ndjson:38403` 的 SBAppToAppWorkspaceTransaction 完整审计记录：小窗完成源画面扩展后，经 LSApplicationWorkspace 普通打开路径，系统仍运行 SBUISwitcherAnimationController，17:22:33.730 开始、17:22:34.446 结束，约 0.716 秒。这是重复系统转场阶段，不是测得的黑帧时间，也不是已证实的唯一根因。
5. 两次 completion 快照均 targetDrawable=true，但 targetFirstFrameProven=false。结构图层接力通过不等于每帧连续；无视频，不能确定黑帧发生在启动第二段动画、提前让出覆盖还是释放提交之间的具体刷新帧。

原始定位：`end-com.xcode.meiflow.production-history.plist[6].events[56,65,70,71]`、`[7].events[66,79,80]`；结束报告 `.scenePresenterOwnerObserver.observationHistory[25,28,29]`；系统行 35402、38006、38403、38575。

## 候选修正

### 只禁用准确回全屏请求的第二段系统动画

通过现有 `_executeApplicationTransitionRequest:` 接线的 NativeApplicationRouter 可选 host 预处理，不增加一套全局动画 hook。Service 先验证已启动、解锁、当前 worker/handoff 代际、存活 Session，以及源已经扩展到 fullscreen 目标。事务再验证原生 context、唯一 entity、同一 Scene/Handle/客户端进程、Scene 标识、bundle、SpringBoard 来源、无 URL/动作载荷、已发出的未过期 foreground 请求。

只有所有验证通过且 BOOL getter/setter ABI 可用，才设置这一个 context 的 `setAnimationDisabled:YES` 并读回。一次性消费防重复/重入。Scene、后台状态、原 request、结果回调和激活次数不变。不适用/读回不可用/异常时保留原生执行并记录原因，不假装命中。

实际源码：`MFWorkspaceHandoffTransaction.m:prepareNativeFullscreenRequest:metadata:`；`Service+NativeApplication.inc:prepareOwnedFullscreenTransitionRequest:metadata:`；`Runtime/MFNativeApplicationRouter.m:interceptTransitionRequest:metadata:execute:`。

### 目标释放后观察与窗口级可见性

保留 351 的即时完成快照，新增同步释放后、下一主队列轮次、50ms、200ms 的同目标/同 Scene 检查。只读弱引用、代际约束，不为诊断持有执行 lease，不修改交接等待条件，不作为人为显示延时。

新增 `fullscreen-postrelease-target-v352`；持续日志补充 overlayAlpha/overlayHidden/fullscreenCanvasYielded 和窗口覆盖比例，避免把 shellAlpha 误作整个 overlay 的可见性。

## 验证

- 26 项新原生动画策略测试：运行提取的生产事务/Service 方法和实际 NativeApplicationRouter，系统对象使用受控夹具。覆盖唯一 entity、身份/代际/方向/状态拒绝、后台/载荷/过期/锁定拒绝、坏 ABI、setter 异常/无效、原请求保留及重复消费。
- 全屏 issuance、成对原生显示探测、几何连续性和跨 App 原生路由聚焦测试：退出 0。
- 完整 `bash tests/run.sh`：退出 0，日志 `/tmp/meiflow352-suite.log`。
- Final 构建：退出 0，日志 `/tmp/meiflow352-build.log`。
- 实际安装包验证：退出 0，签名、RootHide 权限、版本、资源、源码摘要通过；351 原包及图标未变。
- 上述不是设备原生 setter/回包已命中证明，也不是逐帧无黑证明。

## 产物

包：`packages/com.xcode.meiflow_0.8.8-352_iphoneos-arm64e.deb`。

- 大小：1033968 bytes。
- SHA-256：`c170e00f16da5ccb16fd8c27b364ce150fd584eec82608ea155d5d3078dca5fc`。
- 源码 SHA-256：`e4c637c92bfdb2d04b74789cd0cbbb32647ada76dfd987456ca022b15dc37195`。
- 主插件 UUID：`CA59F4A5-DB09-3E47-96EA-C777EDC9972E`。
- Camera UUID：`59B5580B-2FFB-387C-A2FF-0464F5FE8B14`。
- Prefs UUID：`AD326495-91C4-31A7-9865-A68EA442C147`。
- Collector UUID：`F3AAA49C-1E24-3D78-BE58-518A87D9B80C`。

## 实机验收

停止采集，安装重载后只测试同一 App 页面：Lightweight→fullscreen；再 fullscreen→Mini→Lightweight→fullscreen，各稳定 2 秒。不要中途杀 App、切方向或输入键盘，不重置其他已正常功能。

提交完整 ZIP，标注哪次下拉发生整屏黑，并尽量带同轮短视频。分析先确认 `fullscreen-native-animation-policy-v352` 的 `applied`、`afterDisabled`、`reason`，再核对 native animation 审计和 `fullscreen-postrelease-target-v352` 同目标上下文。若策略未命中，不得把其结果当作禁用重复动画后的对照；若已命中仍闪黑，继续定位实际合成/显示时序，不能继续靠延长保活或重复改动画时间掩盖。
