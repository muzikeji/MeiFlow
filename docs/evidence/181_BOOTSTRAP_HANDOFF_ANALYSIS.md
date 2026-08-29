# 181 System Bootstrap → Exact Handoff 真机裁决

日期：2026-08-28
设备：iPhone16,1 / iOS 17.1.1 / `0.8.8-181`

## 结论

181连续两轮完成同一后台王者Scene的system warm activation与exact owner Handoff。
source/target Presenter、CALayerHost和App内容均为原生`852×393`，无第二Scene、generic Direct
Presenter或client pixel rotation。录屏轮从Panda route到Floating commit为`1.634s`；第一轮为
`1.661s`，结果可重复。

正确性成立，但当前体验不是无缝：FBS在点击后约`114ms`已把目标App设为Main Display primary，
正确`852×393` source Presenter约`220ms`才首次出现；纯Home layout约`1.557s`后恢复。因此
Placeholder是否pass-through不等于Home始终是真实input owner，整屏cover/snapshot不能解决该
owner事实。

## 录屏轮时间线

以`14:48:54.576847 selected-v181`为T0：

| 相对T0 | 事件 |
| ---: | --- |
| `+0ms` | route=`cross-aspect-warm-handoff-evidence` |
| `+0.032ms` | reservation armed |
| `+114ms` | FBS目标App primary，暂为portrait/393×852 |
| `+220ms` | 系统source Presenter assign，View/CALayerHost=`852×393`、remote=1 |
| `+448ms` | 181 Main Display/Bridge/lifecycle ready |
| `+804ms` | FBS正式landscapeRight/852×393 |
| `+927ms` | target owner assignment + Handoff publish |
| `+956ms` | Shell attach，native Host=`852×393` |
| `+995ms` | live Surface reveal |
| `+1.457s` | source owner release-to-nil |
| `+1.557s` | FBS恢复纯Home |
| `+1.658s` | Floating commit（内部elapsed=`1.634s`） |

Handoff本身不是性能瓶颈：publish到reveal约`68ms`。主要成本是等待system bootstrap达到完整
Main Display/Bridge ready，再开始App→Home事务。

## 视觉

录屏证明目标App全屏中间态真实可见。大块Startup Placeholder又以错误尺寸覆盖画面：
`shellDelta=52.980/aligned=0`，返回Home后先见局部黑块，下一采样才显示live App。该Placeholder
既不能保护Home owner，也增加视觉和合成开销，方案A的assignment-time Handoff应删除它。

## 关闭旁证

白条双击到Shell detach约`4.7ms`，视觉关闭合同健康；随后exact system background事务仍
`background-rejected-v167/systemLifecycle=0`。这是独立Close lifecycle问题，不影响181打开
成功，但在方案A推广前必须单列修复。

## 方案裁决

- **方案A（当前实施）**：保留system bootstrap，但在source Presenter第一次满足
  exact Scene + `852×393` + unique contextID + remote Host时立即通过Registry握手：Service先准备
  SurfaceLease/provider waiter，Owner再激活target；target acquire后立即请求Home。不等待Main
  Display/Bridge complete，不显示大块Placeholder。
- **方案B（未来研究）**：在Home仍为primary时生成跨方向原生CAContext。现有Direct/generic
  Presenter未做到，当前无已验证ABI；只保留研究合同，不进入182生产路径。

## 证据身份

- raw：`/private/tmp/meiflow-088181-live.AqqK24/idevicesyslog-full.txt`，
  `231703771` bytes / `1470775`行，SHA-256=
  `01533b2ff0691177cac09c9f82932fe0ddf496247402a80607406071310b297a`。
- focused：`/private/tmp/meiflow-088181-live.AqqK24/meiflow-focused.txt`，
  SHA-256=`8bc6833e40beae8f7f47364e917df93cf0fd0e3fbf2328e90b513715e0d9a7e7`。
- 录屏轮关键56行：`/private/tmp/meiflow-088181-live.AqqK24/recorded-run-key.txt`，
  SHA-256=`3a4051210aff09d263d4ffe40207a96bd49e86788ec5d28c5e506c55e24df142`。
- 录屏：`692342dbfb45e304f5da90695a19e57d.mp4`，`1406578` bytes / `10.541202s` /
  `592×1280`，SHA-256=`41db195428222bce3ab71cb6288e87a49978d3047a901211830d16b484c11684`。
