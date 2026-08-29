# 180 后台跨方向 DirectSystemScene 断点

日期：2026-08-28
设备边界：iPhone16,1 / iOS 17.1.1 / `0.8.8-180`

## A/B 控制结论

180 启动日志为 `workspace-orientation-clean-control-v180
activeWorkspaceEvidenceHooks=0`。正常 Home 图标启动王者时，Main Display 最终提交
`landscapeRight (3) / 852×393`，王者 primary frame、App Scene 与 Bridge 均为
`852×393`。因此 179 的“App Scene 横屏、Main Display 竖屏”回归来自 174–179 活动
Workspace 证据 Hook 集合；181 继续保持六个 Hook 不启动。

## Panda 热 Scene 时间线

用户先正常全屏打开王者，再返回 Home 并从 Panda 选择同一 App：

1. `13:29:40.530` 系统释放原生 `852×393` source presenter；当时没有业务
   consumer，Observer 明确记录 `prepare-rejected-v163 reason=no-exact-scene-consumer`。
2. `13:29:42.108` 路由取得同一 Scene/handle/process，
   `exactExistingBackground=1`。
3. `13:29:42.147–42.232` exact owner transaction 把 server Scene 从
   `393×852`更新为`852×393`，`sameScene=1/sameProcess=1/frameMatch=1`。
4. generic `UIScenePresentationManager createPresenterWithIdentifier:`仍返回
   `_UIScenePresentationView 393×852`；App Bridge 为
   `interfaceOrientation=3/bounds=393×852`。
5. Surface gate 为`directHost=0/clientBoundsMatch=0/hostAspectMatch=0/
   refreshAttempted=0`，约12.43秒后以
   `client-native-orientation-surface-timeout`安全中止，Host从未reveal。

这证明后台跨方向请求的断点位于正确原生 Surface 的取得/交接，而不是 Scene identity、
server frame、方向声明、小窗外层几何或进程启动。只放宽 opening refresh 门不是修复；历史
125 已实际执行 same-Scene refresh，但 replacement Host 仍为`393×852`。

## 181 单一问题

181 仅对“Home + exact existing background Scene + constrained cross aspect”预登记
Handoff reservation，然后发起正常 system warm activation。系统 source Surface 到达目标
方向后才建立`WorkspaceFull → MeiFlowFloating` SurfaceLease、把 reservation 升级为 exact
waiter并请求 Home，沿既有 make-before-break owner 路径取证。

181 必须回答：系统 warm activation 成为 primary、Main Display/Bridge目标方向就绪、
Handoff publish、source release与Floating commit之间的准确顺序和可见延迟。它不宣称已经
避免中间全屏，不恢复整屏cover/snapshot，不允许第二Scene、pixel rotation、generic Direct
Presenter或App方向setter。

## 证据身份

- 180正常全屏控制组manifest：
  `/private/tmp/meiflow-088180-live.bS1nZI/manifest.txt`，SHA-256=
  `d02053cd037de26bcf2492d4ede2a6a2d33f47918bed2e90856b8cbae88cf541`。
- 180 Panda focused：
  `/private/tmp/meiflow-088180-hot-panda.HJYtfj/live-hot-panda-focused.txt`，
  SHA-256=`aa12d304ded50f0c86aae1f2c01dfcf4aa056cd24f057c316a741e3f77ca0484`。
- 180 Panda focused logarchive：
  `/private/tmp/meiflow-088180-hot-panda.HJYtfj/archive-meiflow-132800-133105.txt`，
  SHA-256=`7041bf6d7914443bcdff56fe79c39af3722b243d857f757eea1d355d5cd75bfd`。
- 180 Panda final logarchive：
  `/private/tmp/meiflow-088180-hot-panda.HJYtfj/final-logarchive.tar`，
  SHA-256=`ccd7f3611120aa9bfc591dd52fd1e2e110075e2f83640d304eef82415ae8c6a8`。
