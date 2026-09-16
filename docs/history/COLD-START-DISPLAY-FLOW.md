# 小窗冷启动：系统启动视图与原生Surface

核对基线：329当前源码。328移除了魅流自己加载LaunchScreen storyboard/xib并渲染UIImage的实现，但真机对照发现小窗未完整呈现微信原生冷启动画面。用户进一步明确要求小窗使用全屏原生冷启动画面。329复用系统提供的启动UIView，并保留实际App远程Surface。

```mermaid
flowchart TD
    A[冷启动请求与角色排队] --> B[验证冷进程状态 / 建立原生SceneHandle及参数]
    B --> C[系统原生启动UIView / 挂入最终Shell位置]
    C --> D[启动真实App进程 / 建立Scene与远程Presenter]
    D --> E{系统内容ready与实际窗口几何可用}
    E -->|等待| E
    E -->|满足| F[同一Shell撤下启动UIView / 显示实时Surface]
    F --> G[输入与owner提交 / App后续业务]
```

## 当前画面顺序与责任

1. DirectColdScene确认无现有Scene/进程、完成SceneHandle和原生参数准备后，在进程启动前请求系统启动视图。
2. `SBDeviceApplicationSceneHandle`生成临时原生SceneView及原生启动上下文；其`placeholderContentProvider`返回系统自己的启动UIView。魅流不读取storyboard/xib、不渲染UIImage、不合成图标卡。系统内部选择原生启动表示或恢复表示属于系统职责。
3. 临时SceneView保持默认displayMode=0，不激活Presenter；在进程启动前立即invalidate，解除Scene观察。仅保留系统返回的内容UIView。随后App的实时内容仍由现有唯一活动Presenter提供，不发生两个活动Presenter争用。
4. Coordinator把启动UIView交给原Shell，按Lightweight或初始Mini的最终位置显示。这个阶段`hostRevealed/clientLayerRevealAuthorized`仍为NO，输入合同为None，Dock不出现。取得实际session后复用同一个Shell，将实时Host挂在启动UIView下方。
5. 当原生`ready`及现有Surface绑定、窗口/几何检查通过时，同一Shell撤下启动UIView。几何保持，不再从另一个窗口切入；继续原有输入授权和owner提交。没有固定最短停留时间，不延长App实际启动，也不回放已经过去的动画。
6. 系统未返回可用启动UIView时，记录不可用原因并继续真实Surface流程。已有热进程/Scene以及现有Bootstrap兼容路径保持原有行为；本轮新接线属于DirectColdScene。
7. 取消、失败和关闭会清理已经显示的启动UIView，即使Provider尚未返回session。回调受Coordinator状态、请求对象和操作代际约束；旧回调不能覆盖新请求。Switcher遮挡使用同一Shell现有机制。

## 328真机对照：原生Surface不等于完整原生启动画面

2026-09-10用户提供微信原生全屏与小窗冷启动对照视频。视频前段全屏启动出现“地球和人”，后段从多任务划掉微信、再次小窗启动，首次可见内容为聊天列表。对应日志中全屏微信PID为8873，小窗微信为新PID8876；小窗明确选择`direct-cold-scene`，不是复用上一次微信热进程。设备报告的主库UUID及源码指纹与328候选一致。

小窗时间线为：16:27:05.437选择冷路由，06.531原生Presenter建立，06.791第一次观察到远程图层，07.424客户端窗口证据匹配，07.425显示Shell，07.717原生session ready，07.722提交owner。远程图层被观察到后约0.63秒仍不可见；当时`presenterReady=1/layerCount=1/liveBinding=1`，但`clientExact=0/clientBoundsMatch=0`，因此`nativeSurfaceReady=0`。待当前微信Scene的393×852窗口信息到达才放行。

这证明328仍有“真实Surface已有图层，但显示等待客户端几何”的启动阶段，不能将`startup-timing.liveLayerToReveal=0.001`解释为原始远程图层出现后1毫秒便显示：该字段从所有首层显示条件满足后开始计时。视频和现有日志没有记录隐藏图层的像素内容，也没有证明全屏“地球和人”由App实时图层还是系统启动表示承载，因此不能断言仅提前这0.63秒就能恢复它。

当前结论：静态卡移除及真实Surface直接呈现成立；与原生全屏相同的启动画面/完整时序尚未实现，不能标记验收通过。后续应区分原生启动视觉的可显示条件与App窗口输入/最终owner的可提交条件，并核实系统启动表示的实际归属；不恢复已取消的本地LaunchScreen渲染，也不直接删除几何/输入检查。证据索引见[328真机记录](VALIDATION-2026-09-10-328.md)。

## 实现与验收

329生命周期定向检查覆盖启动视图先显示、真实session交接、session返回前失败/取消及旧代际回调。保留328禁止魅流本地静态渲染的检查。设备原生视图返回及实际视觉结果必须按同候选验证，不能仅以编译通过标记“完整原生冷启动”验收。

- [原生启动UIView、进程与Scene](../../SmallWindow/Scene/MFIOS17SceneSessionProvider.m)
- [准备阶段视觉与取消](../../SmallWindow/Core/MFSmallWindowCoordinator.m)
- [同一Shell交接](../../SmallWindow/Presentation/MFSmallWindowShellPresenter.m)
- [实时Surface就绪与owner提交](../../SmallWindow/Service/MFSmallWindowService+SurfaceReadiness.inc)
- [329验证记录](VALIDATION-2026-09-10-329.md)
