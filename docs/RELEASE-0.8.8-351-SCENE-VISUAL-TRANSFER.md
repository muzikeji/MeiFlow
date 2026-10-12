# 0.8.8-351：Scene 显示交接修补

## 范围和依据

仅处理全屏、Lightweight、Mini 之间的显示连续性。输入为 CB9413E5（350）及同摘要源码，基线 `0462026bd4b3bfcced80e8c3206016da4928b02940fb16f395a7cd0697b4481f`。不改变默认布局、头像 Dock、图标、相机授权、原生启动占位、安装服务策略或日志采集/导出配额。

已确认两种出窗现场：普通 Scene Presenter 被系统替换后，旧 view 已无远程层但旧壳仍可见；独立 layer-target Presenter 则保留远程层直到清理。Scene 层非空不能替代任一具体 view 的显示内容。另有两次入窗将完全离屏的 Home 过渡内容作为源，并借通用动画的 offscreen 豁免通过绑定。

## 修补

1. `MFSmallWindowInteractiveShrink.captureSourceView:` 先撤销旧 pose 授权，拒绝未挂载、隐藏、透明、非有限或完全离屏的源；四角映射使用同一 model/presentation 树。部分可见的有效手势源继续可用。失败只放弃错误的动画起点，不销毁 Scene、不重复启动 App。原有 exact-Scene 获取、就绪和 underlay 交接继续执行。
2. `restoringOffscreenGeometry` 限定为明确的 Edge 恢复代际，并要求该视觉动画仍活动；普通 Full→floating 动画不能借用此豁免。Mini↔Lightweight 保留原实例和原有位置/尺寸合同。
3. 在原 `MFSceneOwnerHandoffController` setter shadow 上提供只读、唯一、精确 Scene 的 native Presenter 查询，不新增状态映射，不伪造 getter readback，不为查询创建 Presenter。
4. `MFWorkspaceVisualHandoffSnapshot` 分别观察源/系统目标实际 presentationView，检查窗口和物理可见范围，以 CALayerHost 的 context ID 匹配该 Scene 的当前 FBSceneLayer。Scene.layerCount 本身不再作为目标显示就绪条件。未知 ABI、重复 native 候选、错误 Scene/context、隐藏窗口及遍历截断不被当作 drawable。
5. 已观察到本次 Workspace route，且精确 native 目标可见并具有匹配内容，而旧源已失去内容时，只让旧浮窗视觉覆盖退出；Scene、Session 和执行保护继续保留到逻辑接管完成。普通 AppSwitcher 的后续可见性回调不能重新盖回这个空壳。
6. 系统 owner 确认后，分开 targetPrepared 与 targetDrawable。独立源仍有内容时，允许向已准备好的 native canvas 交出层优先级，避免“目标必须先有层、源又不让层”的相互等待。源和目标都不可用时继续等待，但 deadline 在所有分支生效；超时只按已确认的系统 owner 清理并明确记录视觉证据缺失，不把超时伪装为像素成功。
7. Coordinator 使用 Presenter 的同步 `performWorkspaceVisualTransfer:`：在同一 CATransaction（关闭隐式动画）中先释放 native 浮窗 Presenter，再撤下外壳。异步 completion 不跨越这个 UI transaction。保留执行保护到 native 释放之后，成功路径的 Session 保护在 cleanup callback 再解除。completion 带操作代际和 Session 身份检查，并拒绝重复完成。

CATransaction 是一次本地提交分组，不是 GPU/显示器首帧保证。`targetFirstFrameProven=false` 继续如实保留。没有加入固定等待、永久后台保护、录屏、截图覆盖、私有上下文强制修改或重复启动路径。

## 诊断

- `fullscreen-owner-observation.visualHandoff`：源/目标 Presenter、view/window、物理框、context 匹配以及 prepared/drawable。
- `fullscreen-empty-source-canvas-yielded-v351`：仅视觉退让，Scene 未关闭，执行保护未提前撤销。
- `fullscreen-owner-adopted-awaiting-surface`：以成对 view 证据等待，不再以 Scene readiness 冒充目标。
- `fullscreen-visual-evidence-deadline-v351`：独立截止期限，不做视觉成功声明。
- 完成事件的 `visualHandoffAfterRelease`：保留原生 Scene 后再次读取系统目标；与源端旧 layer count 分开。
- `fullscreen-source-geometry-captured.captureFailureReason`：解释为何舍弃离屏等无效动画起点。

## 验证与交付

新增实际生产方法回归先在旧实现复现离屏源误接受（退出134），再验证修补。`MFWorkspaceVisualHandoffTests` 运行实际探测/候选方法；UIKit 显示和私有类发现边界使用隔离夹具，不冒充设备帧验证。

Service 行为测试覆盖源有层/目标无层、源无层/目标有层、目标等待及 deadline、视觉提前退让但不结束 Scene、旧请求取消和迟到返回。实际 Coordinator/Session/lease 测试验证 native release→execution lease end→shell detach 的顺序、同一 UI 提交边界、原生身份保持、无后台化、重复清理及错误边界。原有 hard-boundary 静态顺序检查随此已验证合同更新，未删除同步清理和身份约束。

验证完成：`bash tests/run.sh` 退出0；Final 构建退出0；`tools/verify_diagnostic_package.py` 对实际 deb 的版本、架构、签名、RootHide 权限、资源和源码摘要校验退出0。额外检查确认351新交接代码确实嵌入主插件，六张设置图标与350一致。350包保留；未操作手机，不以夹具结果替代实机视觉验收。

| 产物 | 身份 |
|---|---|
| 包 | `packages/com.xcode.meiflow_0.8.8-351_iphoneos-arm64e.deb` |
| 字节数 | 1,030,742 |
| 包 SHA-256 | `89ac4824234cc2fa6acf25c6d2938afe79a701f1faa99d28284d8ac5f3e04678` |
| 源码 SHA-256 | `0e6e713a610825fd7c8f75e5196fae68100dcb2e12a2ac57ab5b9d092dded05d` |
| 主插件 UUID | `8FAD3F99-B083-3445-BB38-C5AF2BB8D396` |
| 采集服务 UUID | `4EAD00B6-DA38-3C19-BAD2-AC0D47B4AE28` |

机器校验记录在安装包同名 `.verification.json`。最终测试日志 `/tmp/meiflow351-final-suite.log`，构建日志 `/tmp/meiflow351-final-build.log`。这些是Mac验证，不是设备帧测量。

## 实机验收

停止采集后覆盖安装351，确认安装成功再按原流程重载并重开设置与目标 App。无需清空或恢复其他设置。

先采集首次打开的 Lightweight→Fullscreen，再在同一 App 同一页面测试 Fullscreen→Mini→Lightweight→Fullscreen 和 Fullscreen→Lightweight→Fullscreen，往返三轮，中间等待约两秒。不混入杀进程、旋转或键盘，避免改变源关系。随后另采一份 Mini↔Lightweight、贴边隐藏/恢复的回归。

提交完整 ZIP；同轮视频可区分源退让时刻和实际黑帧。标记哪一方向、哪一轮出现异常。新证据必须核对351源码摘要与 loaded UUID，不将仍在内存的350当作351。
