# 0.8.8-179 Main Display / App Scene 方向分裂裁决

日期：2026-08-28  
状态：方向分裂已验证；首次点击锁本轮未复现；handle request类型仍未取得  
设备：iPhone16,1 / iOS 17.1.1 (21B91)

## 1. 设备与测试结果

- 包：`packages/com.xcode.meiflow_0.8.8-179_iphoneos-arm64e.deb`
- 包SHA-256：`a8f74b5731876143fbf884fc9952ce616e57ce68a87f54a6bdcf102edc436075`
- 设备实际主dylib UUID：`120CB08B-A1D1-33D2-8BBA-0245E7E1DFE9`
- SpringBoard PID：`31672`
- 王者PID：`31732`

启动归档证明179上游三Hook、178下游三Hook均exact/all-or-nothing安装；175未启动。
设置第一次点击即成功，王者冷/热启动均成功，微信一次图标点击后Scene创建并ready。用户随后
重新安装/重载179并以王者作为第一个App，仍为竖屏Main Display基准且第一次点击成功；该补充
没有新的独立raw，只作为用户可复现现象记录。

因此本轮不再追“重载后所有App暂时点不开”；“第一个竖屏App播种方向”的跨轮假设也被用户
反向顺序复验否定。

## 2. 设置控制样本

设置request=`0x281db17c0`在generic execute最早入口已经完整：

```text
bundle=com.apple.Preferences
layoutOrientation=1
space=1
environment=3
elements=1
attributes=1
preflight result=1
```

Main Display为`portrait (1)/393x852`，设置Scene正常创建并一次启动。

## 3. 王者冷/热启动request

冷启动request=`0x281d54460`、热启动request=`0x281d0c3c0`。两者在generic execute之前
都已经是：

```text
contextOrientation=0
layoutOrientation=1
space=1
environment=3
elements=1
attributes=1
```

preflight均`result=1`且前后不变；generic execute、178 application execute/set-current/select也
没有改变方向。MainTransition日志的`from/to`为空，display始终为orientation 1。

## 4. Main Display与App Scene分裂

系统`FBSDisplayLayout`在王者冷/热启动及运行期间始终记录：

```text
Main Display bounds=393x852
Main Display interfaceOrientation=portrait (1)
com.tencent.smoba primary frame=393x852
```

同一时刻王者Scene与App Bridge为：

```text
serverOrientation=3
clientOrientation=3
client bounds=852x393
angleFromHostReferenceUprightDirection=90
orientationMap=BSCanonicalOrientationMapResolver
```

因此系统把正确的横屏App内容以90°映射放入竖屏Main Display。SpringBoard拥有的通知、Dynamic
Island和白条服从portrait Main Display；App内内容和MeiFlow前台弹幕服从landscape Scene。该
分裂同时由系统日志与录屏逐帧证明，不是通知模块单独判断错。

## 5. 录屏边界

- 视频：`1ef4e1b77ef41c21a791591dbe0f89e7.mp4`
- 时长：`12.445238`秒
- 编码尺寸：`592x1280`
- SHA-256：`f3726e6546351fc58b3c56248a5f8d1502c96b1412f1ae8b9c9f5c4f13302624`

ReplayKit于`12:51:12.187`调用`setWindowRotationLocked:1`，`12:51:24.721`解除，解释固定的
竖屏视频编码画布；但王者在`12:49:54`冷启动和`12:50:20`热启动时Main Display已经是
portrait，因此ReplayKit不是最初根因，只是锁定并记录既有分裂。

## 6. 179上游结论与缺口

计数：

```text
generic execute enter/return = 23/23
preflight enter/return       = 23/23
178 application execute      = 9/9
178 transaction select       = 9/9
179 handle enter/return      = 0/0
系统原生handle事件           = 27
```

Hook安装成功、sequence未到128上限、同一Observer的其他边界正常，因此handle日志为0只能说明
`fetchOrCreateApplicationSceneHandleForRequest:`的参数在该阶段不是
`SBMainWorkspaceTransitionRequest`，被179的main-request类门过滤。系统先处理另一种handle
request，再由caller构造已经带`layoutOrientation=1`的`SBMainWorkspaceTransitionRequest`。

剩余未知边界是该实际handle request class及其到MainWorkspace request的转换，不是generic
execute/preflight/transaction selection。

## 7. 为什么180先做干净控制

用户再次重装179并让王者作为第一个App后仍为portrait Main Display，排除首App顺序解释。
174–179近期版本连续在多个Workspace私有方法上安装证据Hook；即使源码合同都是透传，也必须
先用无这些Hook的控制包验证正常系统全屏横屏路径，才能区分：

1. 证据Hook本身改变了私有方法调度/时序；
2. 方向问题来自更早的生产代码；
3. 方向问题来自设备系统/外部状态。

180因此不增加handle inventory Hook。它退役174–179全部主动Workspace证据入口，只保留源码、
测试与`MFSceneOrientationAuthorityProbe`既有只读时间线，并发布唯一clean-control启动标记。先验证
竖屏Home正常全屏启动王者是否恢复Main Display orientation 3；控制路径未恢复前不准写小窗方向
mutation。

## 8. 保存证据

- manifest：`/private/tmp/meiflow-088179-live.Se64Ut/manifest.txt`，
  SHA-256=`db792d222c39e0141378bf9e035b17fb9e264dede88424c6289bd2ad7d13e6b4`
- raw：`/private/tmp/meiflow-088179-live.Se64Ut/idevicesyslog-full.txt`，
  `270149356` bytes/`1706061`行，
  SHA-256=`86447b2be00c6122fee4d49e71cb6fb7efdf97c7b6d4a4e283701d814c0b294a`
- final logarchive：`/private/tmp/meiflow-088179-live.Se64Ut/final-logarchive.tar`，
  SHA-256=`d61acbbb59f21918baaa73ec7e0b2a9386a0b614c51921d4474b67a467cfc60f`
- 聚焦归档：`/private/tmp/meiflow-088179-live.Se64Ut/archive-meiflow-124711-125315.txt`，
  `361617` bytes/`2812`行，
  SHA-256=`3c3929795daaa8a7d2c53cccff07eada18477a5452c01374fe7e01bb48ab73d4`
- Workspace关键链：`/private/tmp/meiflow-088179-live.Se64Ut/workspace-179-key.txt`，
  SHA-256=`2d9cd21152775d423e6d1748b48e65817664871248b3194da0630e8eaf6e58a0`
- Main Display分裂：`/private/tmp/meiflow-088179-live.Se64Ut/display-orientation-split.txt`，
  SHA-256=`9078d2c10aa13a17009496ea81d59fcc1312eb2d9f24630191e415af456daa7c`
- 视频联系表：`/private/tmp/meiflow-088179-live.Se64Ut/video-contact-sheet.png`，
  SHA-256=`ce0c93ade44788e9208c2d987b45c160a8172ef6e26718ef31bfc376e92930c1`

仓库只保存版本化裁决、用户补充边界和哈希，不复制大体积raw、logarchive或视频。
