# 0.8.8-168 日志与录屏分析

采集日期：2026-08-27

## 1. 输入证据

- 设备：`<device-udid>`
- 已安装包：`com.xcode.meiflow 0.8.8-168`
- SpringBoard PID：`22846`
- 原始日志：`/private/tmp/meiflow-088168-live.7ZKDQ4/idevicesyslog-full.txt`
- 日志：`263904088` bytes / `1687909` lines
- 日志 SHA-256：`468bde60edfc1ecb7e8d0b9c8f2138b1108d6924e12616af2f61107fe70cf3d7`
- 录屏：`5ada189f47b49be5e5a362b7bd006436.mp4`
- 录屏：`58.397528s` / `592×1280` / `4621969` bytes
- 录屏 SHA-256：`052141cbdda0a74a4225f5b665e3e5c5a9c5d0f19b8c625c6a9ae32fedc8c265`

## 2. 关键时间线

| 时间 | 目标 | 证据 | 结论 |
| --- | --- | --- | --- |
| 13:43:16.164 | 微信冷启动 | `decision=workspace-cold-launch` | 168选择全屏Workspace bootstrap |
| 13:43:16.177 | 微信冷启动 | `startup-underlay-shield-v168 available=1 snapshots=2` | 壁纸/Home像素被复制到cover |
| 13:43:16.219 | 微信冷启动 | `coverObscuresWorkspace=1` | cover明确拥有整屏启动阶段 |
| 13:43:19.368 | 微信冷启动 | exact Scene `393×852`, elapsed `3.179` | App进程和Scene已正常取得 |
| 13:43:22.390 | 微信冷启动 | `handoff was not published before timeout` | 没有实时Floating HostedSession；录屏仍是启动卡 |
| 13:43:25.736 | 微信热启动 | `workspace-warm-activation` | 后台exact Scene仍被提升为Workspace primary |
| 13:43:26.239 | 微信热启动 | exact Scene ready, elapsed `0.458` | Scene acquisition成功 |
| 13:43:29.234 | 微信热启动 | 同一handoff timeout | 不是仅冷启动问题 |
| 13:43:31.001 | 王者冷启动 | Workspace bootstrap | 进入同一外层状态机 |
| 13:43:33.043 | 王者 | `session-ready-v165` + `published-v163` | 横屏exact handoff成立 |
| 13:43:47.558 | 王者关闭 | `background-rejected-v167 route=unavailable` | 视觉关闭不等于系统后台提交成功 |
| 13:43:51.434 | 横屏下打开微信 | warm activation + 4 snapshots | 再次改变真实Workspace/input owner |
| 13:43:55.009 | 微信 | handoff timeout | 横屏显示环境也无法获得竖屏微信实时Surface |
| 13:44:01.611 | 第三横屏App | cold launch | 新一轮Workspace bootstrap |
| 13:44:06.577 | 第三横屏App | handoff timeout | 目标没有形成业务HostedSession |
| 13:44:10.085 | owner hook | `prepare-rejected-v163 reason=no-exact-scene-consumer` | consumer/owner观察存在会合时序或exact Scene归属问题 |

## 3. 已确认问题

### BUG-168-01：整屏启动cover吞掉小窗外输入

直接代码证据：168 的 `showStartupCover...` 在 `obscuresWorkspace=YES` 时把
`window.passThroughBackgroundView` 设为 `nil`。`MFPassThroughWindow` 只能在命中window本身或
指定background view时返回nil，因此透明root/underlay子树会成为整屏hit target。

更深层问题：即使把cover设为pass-through，系统Workspace activation已经把目标App设为真实
primary input owner；snapshot只能保存Home像素，不能让Home重新成为输入owner。

### BUG-168-02：微信显示的是启动卡，不是真实App Surface

两次微信打开均已获得同一个exact Scene/handle/process，但Handoff Registry在timeout前没有收到
published handoff。录屏中的竖长月球/黑色区域来自launch representation，不能解释为微信内容
裁切或微信进程渲染失败。

### BUG-168-03：Handoff生产gate仍是横屏专用

`MFSceneOwnerHandoffController` 的gate包含`sameLandscapeBounds`。王者852×393能够进入
`session-ready/published`，微信393×852没有同等准入条件。文档写“四方向统一Handoff”与实际
代码不一致。

### BUG-168-04：consumer与owner hook会合并非对所有App稳定

第三横屏App出现`no-exact-scene-consumer`。这证明“先注册consumer再等待owner setter”在某些
转场中仍可能错过exact source Scene或Prepare窗口；该路径不能作为无条件fallback。

### BUG-168-05：关闭视觉与系统生命周期未闭合

王者关闭时Presenter/Shell可快速消失，但显式background transaction返回unavailable。若把视觉
消失当作后台成功，会产生错误retained provenance和下一次唤醒分流。

### BUG-168-06：源码测试把错误行为写成了合同

原`MFWorkspaceColdLaunchSourceTests.sh`明确要求
`window.passThroughBackgroundView = obscuresWorkspace ? nil`，并把“cover owns input”当成
正确行为，所以全量测试通过仍无法发现真机输入回归。169已将测试重命名为
`MFDirectSceneLaunchSourceTests.sh`并反向断言外部pass-through。

### BUG-168-07：日志面过大

本轮约3分钟日志达到263.9MB，其中MeiFlow自身约809条主日志，owner/layer证据包含大量多行对象
快照。正式功能日志应继续收敛为Route、Scene identity、Surface readiness、commit/close关键事件；
深层ABI枚举只在证据构建中启用，避免影响SpringBoard主线程和分析可读性。

## 4. 169 源码处理

- 新增`MFSmallWindowOpenRoutePolicy`；
- Home/下层App需要真实交互时使用`DirectSystemScene`；
- 当前全屏且能力已验证的横屏Scene才使用`ExactOwnerHandoff`；
- 删除Workspace cold/warm activation生产状态机；
- 删除`MFStartupUnderlayShield`；
- 抽出`MFStartupPlaceholderProvider/Controller`，只画局部、不可交互、外部pass-through；
- 删除占位移除的额外0.24秒延迟；
- SmallWindow按六层目录重整，Service按职责切片；
- owner mutation类型、Shell、Task lifecycle、Provider名称纠正；
- Runtime Bridge按Barrage/Scene/Keyboard/Conversation diagnostic收窄caller接口；
- 微信/QQ/抖音使用公共平台枚举，但各自私有ABI保持独立。

## 5. 仍待真机

169离线测试和Release编译不能证明：

- DirectSystemScene在四方向均能取得正确实时Surface；
- 微信/QQ冷启动与热启动均能直接显示而非占位timeout；
- 横屏游戏下打开竖屏App时底层游戏真实可操作；
- Lightweight/Mini/白条/Dock/Panda的物理方向与输入一致；
- 关闭后的exact Scene background lifecycle与再次唤醒闭合。

下一轮必须围绕169的`route=selected-v169`、Provider completion、native Surface readiness、
placeholder hide和close lifecycle采集聚焦日志，不能再沿168的整屏snapshot路线补丁。
