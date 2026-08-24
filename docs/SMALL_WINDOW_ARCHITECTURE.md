# SmallWindow 统一原生架构

状态：`0.8.8-128` 源码合同；离线测试与 arm64e final 构建通过，目标设备四场景待验收。

## 1. 不变量

一个 bundle 的稳定托管关系固定为：

```text
one process
  -> one exact FBScene / SBDeviceApplicationSceneHandle
  -> one retained owner lease
  -> one UIScenePresentationManager
  -> one active _UIScenePresenter
  -> one native presentationView / client CAContext
  -> one MeiFlow shell
```

Lightweight、Mini、EdgeHidden 是同一个 Shell/host 的角色，不是新的 Scene 或 Surface。禁止稳定截图、
第二 Scene、client-pixel rotation、非等比缩放和可见 Workspace bootstrap。

## 2. 文件职责

| 文件/模块 | 唯一职责 | 不允许负责 |
| --- | --- | --- |
| `MFSmallWindowInstalledOrientationPolicy` | 读取并校验安装 App 允许的方向集合 | 改写 Scene、决定 Shell 位置 |
| `MFSmallWindowNativeSceneGeometry` | 将 fixed display + 方向证据解析为目标原生 Scene frame | UIKit 私有调用、展示缩放 |
| `MFSceneSessionProviderIOS17` | owner/process/Scene/Presenter 私有 ABI 与 exact identity | 产品槽位、Mini/Dock 布局 |
| `MFSmallWindowPresentationGeometry` | 四场景 slot/aspect-fit/Lightweight/Mini 纯值快照 | UIView、Scene、输入副作用 |
| `MFSmallWindowLightweightGeometry` | 旧通用入口到统一 geometry 的兼容适配 | 独立比例算法 |
| `MFSmallWindowNativeLandscapeGeometry` | portrait-display/landscape-target 槽位适配 | 固定内容比例、旋转 host |
| `MFSmallWindowLandscapeWorkspaceGeometry` | landscape product slot 适配 | 独立 aspect-fit 算法 |
| `MFSmallWindowDisplayCoordinateMapper` | 用 UIKit coordinate space 求物理 display basis | 猜测旋转正负号 |
| `MFFlymeWindowShellPresenter` | 把纯值快照绑定到一个 Shell/host/input role | 证明 Scene owner、创建目标 Scene |
| `MFSmallWindowCoordinator` | `Closed/Opening/Lightweight/Mini/EdgeHidden/Closing` 合法转换 | 私有 ABI、几何策略 |
| `MFSmallWindowService` | Router、owner resolution、handoff、close、report 串行事务 | 重复实现几何或客户端方向 |
| `MFAppSceneStatePublisher` | 事件驱动发布 exact App Scene/activity/orientation/bounds | 弹幕 UI、永久 timer |
| `MFForegroundBarrageClient` | 接收弹幕并管理弹幕 UI 生命周期 | Scene 状态采样实现 |

## 3. 两个正交方向

`display aspect` 与 `target Scene aspect` 必须独立：

| display | target | native Scene | presentation slot |
| --- | --- | --- | --- |
| portrait | portrait | short × long | portrait slot / portrait card |
| portrait | landscape | long × short | portrait slot / landscape card |
| landscape | portrait | short × long | landscape left vertical slot |
| landscape | landscape | long × short | landscape left horizontal-content slot |

目标原生 frame 的证据优先级：受限安装策略 > exact existing Scene 真实方向 > 冷态当前显示兜底。
插件不调用 `setInterfaceOrientation:`；App 的第一次 client settings/layer 提交是最终方向权威。

## 4. 严格 aspect-fit

统一展示内核只允许：

```text
scale = min(slotWidth / nativeWidth,
            availableContentHeight / nativeHeight)

content = nativeSize * scale
shellHeight = contentHeight + sharedChromeHeight
```

App 按原生全屏 frame 布局，系统 presentationView 在 compositor 侧统一等比缩小。内容 frame 的
宽高比必须与 native Scene 一致；用户红框只约束大致位置和占用范围，不是固定 viewport。竖屏
承载横屏 App 时宽度大约 380pt，内容高度严格由原生比例推导，再追加共享 chrome；不得为了凑
固定高度添加 letterbox、裁掉原生内容或非等比拉伸。

## 5. 角色同步

`MFSmallWindowPresentationGeometry` 是当前 display generation 的共享快照：

- Lightweight 使用 snapshot 的 content/shell/center 和 Lightweight role scale；
- Mini 使用同一 shell bounds、同一 display basis、固定 Mini role scale 和物理左右锚点；
- EdgeHidden 保留同一 snapshot，只隐藏 Shell 并展示 edge capsule；
- display 稳定变化时，三种角色都更新 snapshot；真实 pan、handoff/freeze、Dock transition 期间延迟，
  手势结束后再原子提交；
- 所有 `shellView.transform` 必须经过 `shellTransformForScale:`，禁止角色内裸
  `CGAffineTransformMakeScale` 绕过横屏 display basis。

## 6. 打开、关闭与重唤醒

冷启动：owner entity/handle → process launch → native Scene frame → `FBUpdateSceneTransaction` →
client direction/layer → Presenter → ready gate → reveal/input。

热复用：exact Scene/handle/process → retained owner resume → native frame update → same-Scene Presenter
generation → replacement layer → reveal。不得创建第二 Scene。

关闭：停止 floating input → Presenter deactivate/invalidate → exact Scene ForegroundFocal 降级 →
system background readback → 保留 owner/process/Scene。普通关闭不 kill App，不 destroy system Scene。

重唤醒优先使用 retained task；只有 owner 身份不可证明时才 fail-closed，不能用全屏 Workspace 绕过。

## 7. 前台状态与性能

`MFAppSceneStatePublisher` 仅在 App/Scene/window/方向/bounds 语义变化时发送 value-only 状态；没有
永久 1 秒 heartbeat。SmallWindow reveal 同时要求 exact bridge identity、目标方向/bounds、系统
Scene/presenter/layer readiness，因此不能只凭一个时间戳或一条 App 自报状态放行。

稳定态只有原生 App 自身渲染与 WindowServer 合成；MeiFlow 不逐帧截图、不轮询重新布局、不重绘
App 内容。打开失败路径的 50ms readiness/timeline 仍有 generation 和最长时间边界，后续只有取得
同等身份证据的系统事件时才允许继续收敛。

## 8. 验收矩阵

每个四场景都执行：Lightweight direct open → Mini → Mini 中切换底层 display → restore → close →
reopen。必须同时满足：

- 主 display primary 不发生错误 Home/目标全屏切换；
- target Scene bounds 与 native aspect 一致，只有一个 target Scene/handle/process；
- host bounds、client orientation、layer generation 和 Surface binding 一致后才 reveal；
- 内容完整、正向、可滑动，触摸与视觉同向；
- Mini 与 Lightweight 使用同一方向，Dock/Panda/rail 在物理轴上；
- 关闭后 Presenter 释放、target Scene 降后台、底层 Scene/ForegroundFocal 保持；
- 无 Safe Mode、SpringBoard/目标 App crash、watchdog、第二任务卡或黑/白空壳。

源码测试、构建和包审计不等于上述真机验收。
