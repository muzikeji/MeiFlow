# 0.8.8-171 微信修复验收、正常横屏控制与 Probe 覆盖缺口

采集日期：2026-08-27

## 1. 证据身份

- 原始日志：`/private/tmp/meiflow-088171-live.hVjlU7/idevicesyslog-full.txt`
- 日志：`382245756` bytes / `2467551` lines / `995` 条 MeiFlow 主日志
- SHA-256：`843a658790b7cb731451a4bf91c07a334648aac899773a80940b2ba1a66ff9dd`
- 目标进程：SpringBoard `24113`；微信/王者在各自阶段保持稳定
- Crash/Jetsam/watchdog/`0x8BADF00D`：0

## 2. 前台微信到同一微信小窗

`17:39:56.951101`进入`source-release-first-v171`，Lease为
`WorkspaceFull -> Floating / Prepared / providerCreated=0`。`17:39:58.820559`同一
Scene/handle/process连续两次权威release sample成立，随后Lease为`SourceReleased`才创建Presenter。
`17:39:59.034577`微信client/Host均为`393×852`且`nativeSurfaceReady=1/liveBinding=1`，下一毫秒
完成Mini reveal、input contract与Floating commit。170的`Prepared`阶段提前reveal/commit失败没有复现。

## 3. 正常系统全屏王者控制

正常图标启动先出现Main Display=`393×852/portrait/Home primary`。成功链由系统原始
`FBSDisplayLayout`证明整体切换为`852×393/landscapeRight/referenceBounds=393×852`，王者
`sceneID:com.tencent.smoba-default`同步成为`852×393/primary`；回Home后整个Main Display恢复
portrait。该证据证明正常成功不只是单Scene frame变化，而包含Main Display/Layout orientation
authority。

## 4. Panda Direct 对照

`17:45:45.675680`冷Direct route启动。server Scene与首代Host均为`852×393`，但App Bridge于
`17:45:46.451865`报告同一exact Scene仍为`orientation=1/bounds=393×852`。layer/session/live
binding均存在，`nativeSurfaceReady=0`，`17:45:58.719525`以client-native orientation timeout
结束。Main Display在整个Direct事务中保持portrait。

## 5. 171 Probe 未命中原因

三个`workspace-orientation-*v171`标记计数均为0。桌面图标启动直接进入FrontBoard bootstrap，
没有经过`MFWorkspaceRouteObserver`挂接的三个open-request方法；Probe本身未运行，不能把0条日志
解释成系统对象不存在。

同轮日志同时证明现有`MFSystemMainTransitionPrepareDidObserveNotification`已经覆盖真实图标启动：
exact MainTransition包含`home-screen -> application`、`portrait -> landscapeRight`和王者
toAppLayout；随后front-display回调可解析exact frontmost bundle。因此172不新增/放宽AppSwitcher
状态通知，而把现有Prepare与front display在2秒纯值门内会合，再复用171七点Probe。Prepare通知
额外携带description中已经存在的`fromOrientation/toOrientation`只读字段，用于避免显示resolver在同一
转场帧先更新产生漏判，不参与AppSwitcher或业务决策。

## 6. 172边界

- 新增纯C`MFSceneOrientationEvidenceRendezvousAllowed`；
- 必须exact Prepare、主线程、Home→Application、frontmost App、目标受约束横屏、Prepare时竖屏、
  `0...2s`会合且非重复；
- front display触发后记录同一Scene、settings、client、`uiPresentationManager`、
  `defaultPresentationContext`、`resizesHostedContext`、`hostTransformer`与layer overrides；
- 仍为getter-only，不调用任何setter，不修改AppSwitcher active bit、小窗业务或App client。
