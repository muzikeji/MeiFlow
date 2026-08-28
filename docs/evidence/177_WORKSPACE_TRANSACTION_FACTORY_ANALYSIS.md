# 0.8.8-177 Workspace transaction factory 真机裁决

日期：2026-08-28  
状态：已验证、候选入口已否定  
设备：iPhone16,1 / iOS 17.1.1 (21B91)

## 1. 单一问题与测试合同

177只回答一个问题：正常的竖屏Home冷启动横屏App时，
`-[SBMainWorkspace _transactionForTransitionRequest:]`是否接收目标
`SBMainWorkspaceTransitionRequest`，以及它返回的transaction是否已经持有完整横屏
application context/layout。

本轮不是小窗功能验收。设备只执行一次“从竖屏Home正常冷启动王者并等待至少6秒”，
不点击Panda、不调用任何额外transaction候选。

## 2. 包、进程与二进制身份

- 包：`packages/com.xcode.meiflow_0.8.8-177_iphoneos-arm64e.deb`
- 大小：`745330` bytes
- SHA-256：`97d613ad31218de77715bd186ec0600267840f5d8e16d46bae2be0eb572d9aad`
- 设备实际主dylib UUID：`18DE380E-C0C1-316A-8101-7BDD41532B3A`
- SpringBoard PID：`29848`
- 王者冷启动PID：`29896`

启动归档于`11:25:43.170035`证明exact hook成立：

```text
selector=_transactionForTransitionRequest:
types=@24@0:8@16
installed=1
exactClassMethod=1
originalAvailable=1
requestForwardedUnchanged=1
originalCallCount=1
transactionForwardedUnchanged=1
businessMutation=0
```

## 3. 决定性结果

实时流与最终设备logarchive结果一致：整个采集期只有一次177调用。

```text
11:28:59.370
sequence=1
request=SBMainWorkspaceTransitionRequest@0x28106e440
bundles=
transaction=SBAppToAppWorkspaceTransaction@0x7eb934e90
transactionContext=nil
contextMatchesTransaction=0
interesting=0
```

它发生在王者真正启动前约10秒；bundle为空，request token也不属于随后任何王者
request。王者路径在175 observer中出现16次target modify、14个request token，均未与
`0x28106e440`重合。因此唯一的177调用不是目标事务。

王者系统原生冷启动链则完整成立：

| 时间 | 边界 | 结果 |
| --- | --- | --- |
| `11:29:09.319` | RunningBoard launch request | 请求启动`com.tencent.smoba` |
| `11:29:09.369` | MainTransition Prepare | Portrait → LandscapeRight，ID=`CD1E14D7-A882-40C3-98D8-C5374506B48A` |
| `11:29:09.374` | process tracked | PID=`29896`，running-active |
| `11:29:09.414` | FrontBoard Scene | `sceneID:com.tencent.smoba-default`创建并激活 |
| `11:29:10.510` | `_UIScenePresenterOwner` setter | system remote Presenter/CALayerHost=`852×393` |
| `11:29:10.601` | orientation rendezvous | bundle=`com.tencent.smoba`，横屏准入 |
| `11:29:10.608` | current Main layout | orientation=3、space=1、environment=3、elements=1、contentOrientation=3、sizingPolicy=2 |
| `11:29:10.627` | App Bridge | active=yes、landscape=yes、orientation=3、bounds=`852×393` |
| `11:29:14.789` | bounded sampling complete | 7/7稳定样本，无取消 |

同一时间窗没有王者process exit、Watchdog、Jetsam或Crash证据。诊断Presenter在30秒
保留期结束后的bounded invalidate不是王者退出，也不能解释为业务Scene释放。

## 4. 裁决与当前规则

本设备、本系统版本和这条Home→App冷启动路径上：

1. `modifyApplicationContext:`会加入App entity，但返回时没有完整横屏layout；
2. `layoutStateForApplicationTransitionContext:`不被调用；
3. `_transactionForTransitionRequest:`也不接收目标王者request；
4. 系统随后仍能建立正确的原生横屏Scene、Presenter、CALayerHost和App client。

因此否定的是上述三个候选selector，不是“系统原生Scene等比显示”总体路线。不得在
`_transactionForTransitionRequest:`上增加request/layout mutation、主动执行transaction或
Workspace commit。

177源码继续保留为版本化ABI验证代码，但从178开始不再由SpringBoard Service主动启动；
这不是兼容fallback，也不参与生产打开链。

## 5. 保存的证据

- 启动归档：`/private/tmp/meiflow-088177-live.2m6Fk0/startup-logarchive.tar`，
  SHA-256=`25119bd24bc003a94b058198b41055175ce4416d376ff1e6d5a70a9d13f6`
- 启动聚焦：`/private/tmp/meiflow-088177-live.2m6Fk0/startup-meiflow.txt`，
  `163112` bytes / `874`行，
  SHA-256=`866f36e0ba557af9e9f60a8e576b638fb3aa4b81fb1029c623d664df9b258855`
- 原始实时流：`/private/tmp/meiflow-088177-live.2m6Fk0/idevicesyslog-full.txt`，
  `96065013` bytes / `633183`行，
  SHA-256=`d5c2280bbd73024927c93dd64bb79ef92d731150ece73bcf581404704e12a0c6`
- 最终设备归档：`/private/tmp/meiflow-088177-live.2m6Fk0/final-logarchive.tar`，
  SHA-256=`4a7a3954667dd255519916f7fee82bd592f4c3fa11177d3de5daaec84de40ad2`
- 归档MeiFlow时间窗：
  `/private/tmp/meiflow-088177-live.2m6Fk0/archive-meiflow-112845-112950.txt`，
  `297292` bytes / `1750`行，
  SHA-256=`8750d1ce5caff46cd2c13b712caeafeebaffc7689c48cb3e2b0f23e239913f6d`
- 目标聚焦：`/private/tmp/meiflow-088177-live.2m6Fk0/target-focused.txt`，
  `36534` bytes / `128`行，
  SHA-256=`7aeb9196b0c006535cd1a9f045106c148a0b21e45cd54a0de3711228760ea77e`

仓库不复制这些大体积raw/logarchive；本文保存测试合同、身份、时间线、裁决和内容哈希。
在唯一原始证据仍有后续核对价值时，不按普通重复实时流清理。

## 6. 下一证据边界

178只观察同一`SBMainWorkspace` App Activation链上的三个相邻入口：

```text
_executeApplicationTransitionRequest:
    -> _selectTransactionForAppActivationRequest:
    -> _setCurrentTransactionForRequest:fallbackProvider:
```

三处均要求本类direct method与exact ABI成立，原参数不替换、original一次、原返回值不变；
observer不调用fallback block、不执行额外transaction、不修改Scene/layout/presentation，也不
进入Direct provider。一次相同冷启动按request token判断真实调用顺序和layout population
所处边界。
