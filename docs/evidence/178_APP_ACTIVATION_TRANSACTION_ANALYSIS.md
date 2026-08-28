# 0.8.8-178 App Activation transaction 真机裁决

日期：2026-08-28  
状态：已验证、下游事务顺序已闭合、Layout生成点仍在上游  
设备：iPhone16,1 / iOS 17.1.1 (21B91)

## 1. 问题与补充症状

178原问题是：正常Home→App冷启动是否经过`SBMainWorkspace`的application execute、
transaction select与set-current，以及完整横屏request是在这些方法内部还是更早形成。

用户随后补充一个最近版本的全局症状：SpringBoard重载后所有App可能暂时无法通过图标启动，
需要多次点击或等待；一旦任一App成功启动，其他App也随之恢复。178日志确实记录到多次真实
图标点击及对应的空Layout request，因此179必须同时覆盖全局Workspace首次启动门，不能只按
王者特例处理。

## 2. 安装与Hook身份

- 包：`packages/com.xcode.meiflow_0.8.8-178_iphoneos-arm64e.deb`
- 包SHA-256：`f9ffd8a0b12696239d4bb08ca90b84835d62dc14de49590da0c00b4630f98665`
- 设备实际主dylib UUID：`7C12FB9A-4131-3E7C-91B6-1414B46B4F69`
- SpringBoard PID：`31505`
- 王者冷启动PID：`31560`

启动归档于`12:13:58.430`证明三个本类direct method全部匹配并all-or-nothing安装：

```text
_executeApplicationTransitionRequest:               B24@0:8@16
_selectTransactionForAppActivationRequest:          @24@0:8@16
_setCurrentTransactionForRequest:fallbackProvider:  B32@0:8@16@?24

installed=1
executeOriginalAvailable=1
selectOriginalAvailable=1
setCurrentOriginalAvailable=1
fallbackProviderInvokedByObserver=0
originalCallCount=1
businessMutation=0
```

## 3. 调用计数与透传合同

最终logarchive中：

| 边界 | enter | return |
| --- | ---: | ---: |
| application execute | 20 | 20 |
| set-current | 20 | 20 |
| transaction select | 19 | 19 |

20次execute与set-current全部`result=1`；19次select全部返回
`SBAppToAppWorkspaceTransaction`，其zero-argument `transitionContext`均为nil。目标成功request的
参数、fallback block及所有原返回值均原样透传，无额外transaction、setter或Workspace commit。

## 4. 最终成功request

最终成功冷启动的对象身份：

```text
request     = 0x281487b60
context     = 0x28197f700
layoutState = 0x2817f21c0
transaction = SBAppToAppWorkspaceTransaction@0x6337aab30
transition  = 97EE5188-0FC7-4631-80BF-F04AEE5EB3B8
```

真实嵌套顺序：

```text
12:15:25.303 execute-enter      sequence=59
12:15:25.303 set-current-enter  sequence=60
12:15:25.303 select-enter       sequence=61
12:15:25.310 select-return      sequence=61
12:15:25.372 set-current-return sequence=60
12:15:25.372 execute-return     sequence=59
```

在最早的`execute-enter`之前，request已经完整：

```text
bundle=com.tencent.smoba
contextOrientation=3
entities=1
layoutOrientation=3
layoutSpace=1
layoutEnvironment=3
layoutElements=1
layoutAttributes=1
```

这些值及三个对象token直到execute返回都没有改变。其后系统才发生：

```text
12:15:25.330 MainTransition Portrait -> LandscapeRight
12:15:25.333 RunningBoard launch request
12:15:25.388 新进程PID 31560
12:15:25.412 新Scene创建并激活
12:15:26.297 orientation rendezvous admitted
12:15:26.309 current Main layout完整横屏
12:15:26.326 App Bridge orientation=3/bounds=852x393
```

因此execute/select/set-current是完整request的消费链，不是Layout生成点。

## 5. 首次启动不响应的可观测边界

本轮记录了17次真实`Icon tapped`，也记录了17次带`com.tencent.smoba`的execute-enter，两者
一一对应，排除Observer自身递归执行request。

- 前16次：`contextOrientation=0/layoutOrientation=1/space=0/environment=1/elements=0/attributes=0`；
- 最后1次：首次变为`3/3/1/3/1/1`，随后出现唯一MainTransition、RunningBoard launch和新进程；
- 前16次select-return时的request快照已无target entity，且没有进程启动；
- 17次点击前系统均调用`fetchOrCreateApplicationSceneHandleForRequest:`并创建TRANSIENT handle；
- 最后成功request没有出现在175 `modifyApplicationContext:`日志中，说明它采用了不同的上游
  population路径；
- 当前时间窗没有旧王者process-exit/termination，上一轮系统launch event早在`12:02:22`结束；
  但这些事实仍不足以把前16次no-op归因于某一个具体系统状态。

该重复entity-only形态在177取证中也已出现，不是178三个新Hook之后才首次产生。

## 6. 裁决与179边界

已否定：

1. 在`_selectTransactionForAppActivationRequest:`中生成完整Layout；
2. 从`SBAppToAppWorkspaceTransaction.transitionContext`读取目标request context；
3. 在execute/set-current/select处直接补写方向或Layout。

仍待区分的三个上游入口已经由174 runtime metadata与178系统日志共同证明存在：

```text
SBMainDisplaySceneManager
  fetchOrCreateApplicationSceneHandleForRequest:       @24@0:8@16

SBMainWorkspace
  _executeTransitionRequest:options:validator:         B40@0:8@16Q24@?32
  _preflightTransitionRequest:forExecution:            B28@0:8@16B24
```

179只观察这三个入口的before/after、returned handle和SceneManager current layout；保留178作为
下游request-token锚点。175/176/177源码继续保留，但从179开始全部退出Service主动启动。179不
调用validator、不修改request/handle/layout/Scene/Presenter、不执行额外transaction。

## 7. 证据文件

- manifest：`/private/tmp/meiflow-088178-live.bISBBA/manifest.txt`，
  SHA-256=`b65b1502366cec3620d895d2a46ed6ba0c80358c4e9f74ad11d7f95749e1ac30`
- raw：`/private/tmp/meiflow-088178-live.bISBBA/idevicesyslog-full.txt`，
  `71440368` bytes/`455994`行，
  SHA-256=`2b027b2209a7ccc2dfb3927fd7a412e6f08a4300bf5148e1b13fb1413dd73701`
- 启动归档：`/private/tmp/meiflow-088178-live.bISBBA/startup-logarchive.tar`，
  SHA-256=`aa420b2edce2310b4984a962622320c241bfe499b6d3cbe040beafa5b5aac504`
- 最终归档：`/private/tmp/meiflow-088178-live.bISBBA/final-logarchive.tar`，
  SHA-256=`2565be6d0e357e0dd0f158598b84d59436fc5f6cd3090be1232b3d91b31c10df`
- 聚焦归档：`/private/tmp/meiflow-088178-live.bISBBA/archive-meiflow-121505-121610.txt`，
  `398985` bytes/`1935`行，
  SHA-256=`c52cc356d3b096c145ffbc4f6558687bdb1b0b1fd1a88abe6a3c6a409d3d4cd1`

仓库只保存版本化结论、身份、时间线和哈希，不复制大体积raw/logarchive。
