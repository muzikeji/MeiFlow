# 0.8.8-170 竖屏 Home 打开横屏 App 小窗分析

采集日期：2026-08-27

## 1. 输入证据

- 已安装包：`com.xcode.meiflow 0.8.8-170`
- 测试目标：王者荣耀 `com.tencent.smoba`
- 原始日志：`/private/tmp/meiflow-088170-portrait-landscape-live.8CCgcX/idevicesyslog-full.txt`
- 日志：`143454653` bytes / `900038` lines / `589` 条 MeiFlow 主日志
- 日志 SHA-256：`e79ff635abaf52d4d498dd00e570204c94ed9ef204dd8d32a43f890be2cf5e6a`
- 录屏：`ada6b67887daf93dc0a8f693dc12cf6f.mp4`
- 录屏：`20.229978s` / `592×1280` / `1391771` bytes
- 录屏 SHA-256：`7c711189864c1962c33a68d0ca3c0cdb6f27cd982ba549f2df1ed61e8f169396`
- 一秒抽帧：`/private/tmp/meiflow-088170-portrait-landscape-video.yBGrP0/contact-1s.png`
- 抽帧 SHA-256：`0f4433d756771701eb402f854d30d5c791391f512580a1962289b751df74606b`

## 2. 录屏裁决

Panda 提交后约第 2–3 秒出现局部横向黑卡；桌面其余区域保持可见，没有王者全屏闪现或整屏
遮罩。黑卡持续约 13 秒，没有出现任何王者内容，随后消失回到桌面。黑卡开始/结束与
`host-staged`和`client-native-orientation-surface-timeout`精确对时。

## 3. 第一次冷启动

`16:52:55.641932`路由已为`direct-system-scene/uniqueIdentity=0/workspaceActivation=0`；
方向策略正确读出王者`mask=24/preferred=3/targetAspect=landscape`，当前显示为
`orientation=1/393×852/crossAspect=1`。

`16:52:56.493591`系统server Scene、transition parameter与首代
`_UIScenePresentationView`均为`852×393`。Lightweight Shell也已得到
`{{6.5,280.359},{380,199.282}}`，因此目标识别、server frame、系统Presenter和竖屏中的横向
卡片几何不是本轮主故障。

王者client随后始终为`interfaceOrientation=1/bounds=393×852`。最终状态同时满足
`clientActive=1/clientExact=1/sessionReady=1/liveBinding=1`，但
`clientOrientationMatch=0/clientBoundsMatch=0/nativeSurfaceReady=0`。`16:53:08.521342`
在12.881秒后fail-closed；王者PID未退出，无Crash/Jetsam/watchdog。

## 4. 第二次热复用

`16:53:22.878104`复用同一existing background Scene。`FBUpdateSceneTransaction`完成后，
server/parameter已经是`frame=852×393/interfaceOrientation=3/angle=90/
BSCanonicalOrientationMapResolver`；但新Presenter Host和App client bounds仍为`393×852`。
这排除了“只改frame”“只改orientation数值”“只加orientation map/angle”“只重建Presenter”四条
路线。第二次于`16:53:35.042279`再次以同一client-native timeout失败。

## 5. 为什么opening refresh没有执行

生产refresh要求`!hostAspectMatches && clientWindowGeometryReady && layerPresent`。第一次Host已经
横屏，不能重建；第二次Host不匹配，但client bounds也未达到横屏，仍不得重建。136真机已证明
client未到目标bounds时replacement Presenter仍返回旧`393×852` Host，因此不能放宽该门、增加
次数或固定延时。

## 6. 当前能力缺口

`MFSceneSessionBuildSceneInputs`只写入并读回`displayConfiguration + target frame`，没有证据证明
哪个系统事务可以在SpringBoard主布局保持竖屏时，让单个App client UIWindow原生采用
`852×393`。115/116已经否定App public geometry request和private
`setInterfaceOrientation:`；117否定pixel quarter-turn；136否定Presenter-only refresh。

171因此只观察正常系统全屏启动横屏App时的Workspace参数、Scene/server/client几何与相关类ABI，
不调用候选setter。必须先证明是否存在per-Scene content/layout/presentation authority，才能进入
功能实现。

## 7. 独立微信问题

录屏后`16:54:24`还有一次前台微信→微信小窗事务。微信Surface立即ready并reveal，但路由为
DirectSystemScene、Lease source仍为WorkspaceFull/Prepared；Direct route没有
AcquireTarget/ReleaseSource，最终`surface-lease-commit-failed`并恢复全屏。

171修复为：只有ExactOwnerHandoff可在source仍live时make-before-break；WorkspaceFull + Direct
必须先进入`WaitingWorkspaceRelease`，权威观察source release后再创建Presenter。Home/无source的
Direct route仍立即创建，不影响170已验收竖竖路径。
