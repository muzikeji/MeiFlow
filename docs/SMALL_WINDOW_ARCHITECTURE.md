# MeiFlow 真 App 小窗架构

更新时间：2026-08-03
当前实现基线：0.4.1

## 一、项目整体结论

MeiFlow 当前已经有一条真机验证过的通知弹幕链路，但它的渲染宿主是“当前前台 App
现有 key window 中的透明 view”。真 App 小窗不能复用这条 UI 路径：小窗需要由
SpringBoard 托管目标 App 的真实 Scene，并同时处理触摸、键盘、方向、前后台状态和
RunningBoard 生命周期。

0.4.1 先实现控制面与只读探针：统一请求、单窗口状态协调、失败回收、运行时能力快照。
这一版不执行任何私有 Scene 调用，目的是为 iOS 17.1.1 的第一个真 Scene 原型取得准确
类、selector 和 ABI 证据。

## 二、项目目录与模块职责

### 当前已编译模块

| 模块 | 进程 | 职责 |
| --- | --- | --- |
| `MFSmallWindowRequest` | 公共模型 | 统一弹幕、通知按钮、边缘手势和设置测试请求 |
| `MFSmallWindowState` | 纯逻辑 | 定义 closed/opening/interactive/minimized/fullscreen/closing |
| `MFSmallWindowCoordinator` | SpringBoard（未来入口） | 串行化准备、激活、状态转移、取消和释放；只允许一个活动请求 |
| `MFSmallWindowPresenting` | SpringBoard 外壳协议 | 挂载/移除 host view；挂载成功后 coordinator 才激活 Scene |
| `MFSceneHosting` | 协议 | 隔离私有 Scene 获取、host view 创建、激活与释放 |
| `MFSmallWindowRuntimeCapabilities` | SpringBoard | 读取类、selector 和 type encoding，形成能力快照 |
| `MFSmallWindowRuntimeProbe` | SpringBoard | 启动 3 秒后执行一次只读日志，不调用私有 selector |
| `MFConversationConnector` | 应用 connector 协议 | 读取最近会话和打开稳定会话 ID |

### 下一阶段模块

| 模块 | 进程 | 职责 |
| --- | --- | --- |
| `MFSceneHostAdapter_iOS17` | SpringBoard | 只封装真机确认的 iOS 17.1.1 Scene host 调用 |
| `MFSceneHostAdapter_iOS14_16` | SpringBoard | 后续按真实系统能力分别实现，不用版本号硬猜 selector |
| `MFFlymeWindowShellController` | SpringBoard | 小窗外壳、拖动、缩放、贴边、最小化、全屏和关闭 |
| `MFConversationStore` | SpringBoard 内存 | 最近会话顺序、未读数、选中状态和最多 5 个首屏头像 |
| `MFSmallWindowCommandTransport` | 跨进程 | 前台弹幕点击向 SpringBoard 发送最小打开命令 |
| `MFWeChatConnector` | WeChat | 当前版本会话 ID、头像和会话导航 |
| `MFQQConnector` | QQ | QQ 独立会话能力 |
| `MFAwemeConnector` | Aweme | 抖音私信能力；不足时只声明 App Scene 能力 |

## 三、核心调用链路

### 现有弹幕链路（保持不变）

```text
SpringBoard / BBServer
  -> MFNotificationEvent
  -> MFBridgeTransport 内存事件缓冲
  -> 当前前台 App / MFForegroundBarrageClient
  -> App 已有 key window 中的 MFBarrageController overlay view
```

### 目标小窗链路

```text
通知“小窗打开” / 点击弹幕 / 边缘手势 / 设置测试
  -> MFSmallWindowRequest
  -> SpringBoard / MFSmallWindowCoordinator
  -> MFSceneHosting 版本适配器
  -> 找到或启动目标 App 的真实 FBScene
  -> 创建 scene layer host view
  -> MFFlymeWindowShellController 挂载 host view
  -> Scene 状态 + RunningBoard assertion + 键盘 host
  -> interactive
```

### 会话切换链路

```text
BBBulletin
  -> 尽可能解析稳定会话提示（没有则为空）
  -> MFConversationStore
  -> 小窗底部头像条
  -> 用户点击头像
  -> 对应 App connector IPC
  -> 同一个 App Scene 导航到稳定会话 ID
```

当前 `MFBridgeTransport` 是 SpringBoard 到前台 App 的事件拉取通道，不应直接扩成一个
无类型的万能双向服务。弹幕点击命令和各 App connector 应使用独立 message ID、结构和
权限表，避免通知正文通道与控制指令耦合。

## 四、关键业务流程详解

### 1. 打开

1. 入口生成不可变 `MFSmallWindowRequest`；必须有 request ID 和 bundle ID。
2. coordinator 只在 `closed` 接受请求，进入 `opening`；其他请求返回 busy。
3. adapter 准备目标 Scene，任何缺失能力或超时都进入失败清理。
4. adapter 返回真实 host view，shell 先完成挂载。
5. coordinator 激活 hosted scene 并进入 `interactive`；挂载失败时先清理外壳再释放 Scene。

0.4.1 已完成 1、2 以及失败回收控制逻辑，但没有接入第 3 步的私有 adapter。

### 2. 最小化、恢复与全屏

- `interactive -> minimized -> interactive`
- `interactive -> fullscreen -> interactive`

状态机不负责动画；shell 负责视觉变换，adapter 负责 Scene 生命周期。只有动画和 Scene
操作都完成后才提交最终状态，避免 UI 看似关闭但 assertion 仍然存活。

### 3. 关闭与失败回收

正确的目标释放顺序需要用真机原型最终确认，初始设计约束为：

1. 禁止新触摸和 connector 命令。
2. 结束键盘焦点并移除 keyboard host。
3. 从 shell 分离 scene host view。
4. 恢复目标 scene 原设置。
5. invalidate RunningBoard assertion。
6. 移除 shell/window，清空请求与会话临时状态。
7. `closing -> closed`。

0.4.1 coordinator 在抽象层保证取消异步 opening 后，迟到回调不会重新激活已关闭窗口。

### 4. 会话头像

头像条属于小窗外壳；微信/QQ connector 只返回有界、版本化的会话描述。首版可见 5 个，
超出后进入展开列表。切换头像只导航一个现有 App Scene，不能创建多个微信窗口。

## 五、数据流与状态流分析

### 小窗请求

```text
requestIdentifier        去重与取消异步回调
bundleIdentifier         Scene 和 connector 路由
conversationIdentifier   可空；只能来自已验证 connector
source                   barrage / notification / edge / settings
createdAt                过期控制
```

请求不携带通知正文、联系人头像二进制或应用私有对象。

### 小窗状态

```text
closed -> opening -> interactive -> minimized -> interactive
                         |              |
                         +-> fullscreen-+
opening/interactive/minimized/fullscreen -> closing -> closed
```

首版只允许一个活动请求。`operationGeneration` 使被取消的异步 prepare 回调失效，防止关闭
后又把 host view 加回界面。

### 运行时能力

0.4.1 只读取以下符号，不调用：

- Scene manager：`SBMainWorkspace`、`FBSceneManager`、`SBSceneManager`
- App/Scene：`SBApplicationController`、`FBScene`
- Scene host：`_UISceneLayerHostContainerView`
- Layer/键盘：`_UIContextLayerHostView`、`_UIKeyboardLayerHostView`
- 保活：`RBSAssertion`、`RBSTarget`

能力探针把 class、selector 和 type encoding 一并记录。下一版 adapter 必须同时匹配选择器
存在性与 ABI，不能只因 `NSClassFromString` 非空就调用。

## 六、注释与真实代码不一致

- 旧文档曾把小窗描述为“协议骨架”；0.4.1 已增加请求、协调器和只读能力探针，但真
  Scene host 仍未实现。
- `MFSceneHosting` 的方法名表达目标接口，不证明当前系统存在对应公开 API；实际 adapter
  仍必须通过 runtime 包装私有调用。
- 最低部署版本 iOS 14.0 只代表构建/安装下限；目前小窗真机基线仍只有 iOS 17.1.1。
- 官方素材展示 5 个头像，不代表 Flyme 内部硬上限；5 是 MeiFlow 首屏设计决定。

## 七、当前架构优点

- 弹幕渲染与真 App 小窗宿主完全分离，不会为开发小窗破坏已验证的游戏画面比例。
- 公共模块不包含微信、QQ、抖音私有类名。
- coordinator 统一处理单窗口约束、非法状态和迟到异步回调。
- 私有 API 被限制在版本 adapter，运行时探针不实例化或调用私有对象。
- 请求不携带消息正文，IPC 可以按最小权限设计。
- 真机失败时可以停在“无小窗”状态，不影响原生通知和弹幕。

## 八、风险点

1. Scene 显示成功不等于触摸、键盘或方向正确；四项必须分别验收。
2. 同时让游戏保持真实前台、微信保持可交互 hosted foreground，可能触发 Scene 或
   RunningBoard 状态冲突。
3. 创建错误层级的 SpringBoard window 会遮挡系统 UI，或重现过去的裁剪/方向问题。
4. assertion 释放遗漏会造成目标 App 异常保活和耗电。
5. 微信私有导航会随版本变化；错误 selector 可能直接崩溃微信。
6. 当前 `MeiFlow.plist` 的 `com.apple.UIKit` 注入面和 libSandy `AllowedProcesses = *` 仍偏广，
   在 connector 阶段必须缩小。
7. 参考项目 MilkyWayReborn 没有明确许可证，且其广泛 ivar 扫描与周期性强制 foreground
   策略不能直接进入 MeiFlow 稳定代码。

## 九、建议与下一步

1. 安装 0.4.1，取得目标设备一次完整 `small-window probe` 日志。
2. 根据真实 selector 与 type encoding，只实现一个 iOS 17.1.1 adapter。
3. 首个原型托管无聊天数据的测试 App，入口只放在设置测试按钮。
4. 按“画面 -> 触摸 -> 键盘 -> 旋转 -> 保活 -> 清理”逐项验收，一次只启用一项能力。
5. 技术原型稳定后再做 Flyme 外壳；视觉参数从官方素材比例建立基线，并由真机截图微调。
6. 微信 connector 另开只读诊断阶段，先记录真实对象和会话 ID，再实现导航。
7. 最后增加弹幕点击、通知按钮和边缘呼出，不把入口开发与 Scene host 风险混在同一包。

技术参考：

- [Flyme 7 官方页面](https://www.flyme.com/flyme7/)
- [Flyme 8 官方页面](https://www.flyme.com/flyme8/index.html)
- [MilkyWayReborn 仓库](https://github.com/34306/MilkyWayReborn)
- [MWSceneHelper.m](https://github.com/34306/MilkyWayReborn/blob/main/MWSceneHelper.m)
- [MWWindowView.m](https://github.com/34306/MilkyWayReborn/blob/main/MWWindowView.m)
