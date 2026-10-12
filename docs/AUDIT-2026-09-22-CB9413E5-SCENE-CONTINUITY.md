# CB9413E5：350 全屏／轻量／Mini 闪黑专项核对

## 范围

用户已确认其他功能无问题，本次只检查 Scene 保留与展示切换，不调整位置、图标、启动占位或相机。

输入为 `2026-09-22_16-26-49-265__2026-09-22_16-27-15-577_CB9413E5.zip`，SHA-256 `653627f9c281e5330db9e29037a3efc90d645f72049451ae65b8928dd1e32d35`。归档清单 11 项长度／哈希匹配，NDJSON 66,765 条可解析且 collectorSequence 连续，782 条 MeiFlow 记录。采集约 26.311 秒；这只验证收到的数据，不证明系统输出了所有事件或像素连续。

已读取当前代码，工作树、350 安装包和本次设备主插件的源码摘要一致：
`0462026bd4b3bfcced80e8c3206016da4928b02940fb16f395a7cd0697b4481f`。

本次不修改业务代码、版本或测试入口，不重新打包，不操作设备。完整机器证据另附当前对话的 `MeiFlow_CB9413E5_闪黑交接证据.json`，不假定该附件已复制到 Mac 工作区。以下时间为 UTC+8，数组下标从 0 开始。

## 1. 四次回全屏都保留了原生身份

本次实时操作对应 `end-com.xcode.meiflow.production-history.plist[4..7]`；前四项为更早历史，不混入本次分析。

共同身份：

```text
Scene ID = sceneID:com.tencent.xin-B4A1BC00-9B83-4FD1-9B2A-33B2F344D880
Scene    = 0x282fa4fc0
Handle   = 0x708b2d780
Process  = 0x70cff5d50
WeChat PID = 18867
```

| 轮次／历史 | 回全屏准备 | Shell 撤下完成 | 总耗时 |
|---|---|---|---|
| 1／[4] | 16:26:55.473 | 16:26:56.891 | 1.417 秒 |
| 2／[5] | 16:27:01.149 | 16:27:02.715 | 1.566 秒 |
| 3／[6] | 16:27:06.600 | 16:27:08.165 | 1.565 秒 |
| 4／[7] | 16:27:11.263 | 16:27:12.911 | 1.648 秒 |

均有 sameSessionRetained=true，每轮 expectedSessionToken=preservedSessionToken。不同轮包装 Session 地址可以不同，不能据此判定原生 Scene／进程重启。

第二轮明确 Fullscreen→Mini→Lightweight→Fullscreen；后两轮包含 Home 手势放行和 Launcher 打开，不把四轮全称为同一种直接全屏缩 Mini 操作。以上总耗时不是黑屏持续时间。

## 2. 新确认的路径 A：源失去内容，旧壳仍显示

原始位置：`end-com.xcode.meiflow.production-report.plist.scenePresenterOwnerObserver.observationHistory[17]`。

16:26:56.083854，系统替换同一 Scene 的优先 Presenter。旧 Presenter `0x283b85860`、旧 view `0x708d93640` 在 native setter 前后：

- concreteRemoteLayerEvidence：1→0；candidateLayerCount：4→0；contentsLayerCount：0→0。
- rootWindowToken 仍为 `0x70d4eb670`，view/layer 遍历未报告截断。
- 候选计数包含重复 layerToken，不能称作 4 个独立 Surface；关键是旧 view 远程内容证据由有变无。
- 新系统 Presenter `0x283a7e6c0` 有远程图层证据，但赋值时 rootWindowToken 为空，不能证明它已经挂载并上屏。

之后 .56.135、.56.669、.56.881 的 continuity 仍记录源内容物理框 393×852，shellAlpha=1、hostAlpha=1、shellHidden=false、hostHasWindow=true；Session readiness=true，Scene layerCount=1。Shell 到 .56.891185 才完成撤下。

源图层变化观察到撤下完成相隔约 0.807331 秒。这不是已证明的连续黑屏时长：中间未连续观察源／目标所有重绑，也无逐帧视频。但已证明“对象仍保留＋壳可见”不能推导源仍提供有效画面。统一延迟撤下可能让无效旧壳继续遮挡，而非改善视觉。

实时辅助记录：system.ndjson L18298、L18300、L18301、L19604、L19606、L19607；native setter 前后事实来自上述结束报告，不能伪造为实时流行号。

## 3. 路径 B：独立 layer-target Presenter 保留内容到清理

后面三轮的源为 `meiflow-pre-release-layer-prepare-1713431463-1` 类型的独立展示目标。

| 轮次 | 新系统目标最初赋值 | 最初目标 remote 证据 | 源清理 remote 1→0 |
|---|---|---|---|
| 2 | 16:27:01.865 | 0 | 16:27:02.709 |
| 3 | 16:27:07.324 | 0 | 16:27:08.159 |
| 4 | 16:27:11.926 | 0 | 16:27:12.890 |

原始 observationHistory：目标 [20]/[24]/[28]，源释放 [21]/[25]/[29]。

最初目标为 0 不证明直到清理时一直为 0；缺少同一个系统目标在清理前后的配对呈现证据。此路径需要处理展示权接力，不能盲目要求“目标先有内容且源一直不让出”，也不能假定先撤唯一有效画面后目标会立即填补。

第二轮清理实时辅助记录 L36884、L36886、L36925、L36927、L36929、L36933；第三轮 L51224、L51226、L51227、L54146、L54210、L54212、L54214、L54218。

## 4. 代码中确认的语义缺口

`Service+FullscreenHandoff.inc:238–314` 的 targetSurfaceReady 实际读取 `expectedSession.diagnosticSnapshot.presentationReadiness`：

- `MFIOS17SceneSessionProvider.m:636–706`：读取 Scene／进程前台状态、contentState 和 Scene.layerManager.layers，而非正在显示的旧 view 或新系统 view。首次源已没层时 Scene 仍有层，可以继续 ready=true。
- `MFSceneSurfaceHandoffSession.m:108–164`：读取自身 presentationLease/executionLease 与自身 presentationView；是旧浮窗，不是系统全屏目标。

不能说没有 readiness 检查；应准确说检查对象不是变量名声称的目标全屏画面。

现有成功收尾：Workspace 逻辑接管→上述检查→提交 WorkspaceFull→stopProtectingSession→Coordinator 先 detach shell→Session 再 relinquish 浮窗 Presenter。`MFSmallWindowCoordinator.m:722–807`、`MFSceneSurfaceHandoffSession.m:247–280`、`MFSceneSurfaceHandoff.m:63–93`。它保持原生 Scene，不背景化系统已接管的对象，但尚未独立证明源退出时目标已可见。

Lightweight/Mini/EdgeHidden 的角色方法见 `MFSmallWindowCoordinator.m:217–319`，保留 activeSession，调用 Presenter 切换几何和输入，不在这些方法中重启进程。本次未完整覆盖 EdgeHidden 的视觉验证；enterFullscreen 当前只接受 Lightweight，不将 Mini→Lightweight→Fullscreen 描述为直接 Mini→Fullscreen。

## 5. 后续只收敛展示交接

1. 保留原生身份、operation/generation、单一所有者与迟到回调保护。分别记录 ownerCommitted、sourceHasDrawableContent、targetPresentationReady、visualTransferCommitted，不用一个 success/ready 替代全部事实。
2. 将当前系统目标 Presenter 纳入原有观察链，与本次 Scene/context 关联；在目标变化、源内容变化和清理前后配对观察。view/window/图层匹配仍不是像素首帧证明。
3. 分开视觉退出与最终资源清理：源已失效时不应仅为等待逻辑收尾保持空壳；源仍持有独立展示权时遵循原生交接，不制造相互等待或无画面间隙。执行保护、展示权和壳可见性各自承担责任。
4. 回归必须包含“Scene有层、源view无层”和“源有层、目标无层”两种情况，覆盖首次回全屏、之后反复往返、Mini恢复、取消和过期清理。

不通过固定延时、重复启动、永久后台保护或默认截图遮盖解决。当前证据已足以确定修改范围，无需再重复相同日志确认是否重启；准确黑帧时点需最终配对视频验证。

## 6. 实际验证

```sh
sh tests/MFFullscreenWorkspaceIssuanceTests.sh adopted adopted-relayout cleared replacement issued-late-return
sh tests/MFHandoffWorkspaceLifecycleTests.sh
sh tests/MFFullscreenDeferredHandoffTests.sh
```

组合命令退出 0。覆盖原生身份延续、全屏后不背景化、旧激活取消、迟到回调拒绝、Mini手势保留及清理错误边界；使用 Mac 隔离夹具，不证明设备显示无黑帧。本轮未执行完整项目 suite 或重新构建，350 保持原样。
