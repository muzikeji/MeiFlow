# MeiFlow 运行架构

更新日期：2026-08-30

本文只描述当前生产设计及正在执行的迁移边界。历史失败路线、证据包版本和
私有 ABI 试验放在 `PITFALLS.md` 与 `DEVELOPMENT.md`，不得反向驱动生产代码。

## 1. 证据优先级

架构结论按以下顺序成立：

1. 当前设备的完整日志、录屏与实际对象身份；
2. 当前编译入口、调用链、状态机和运行门；
3. 单元测试、源码合同测试、Release 构建与包审计；
4. 文档、注释和历史实现。

源码测试只能证明结构合同，不能替代 SpringBoard、FrontBoard、UIKit 私有
Scene、触摸、键盘和进程生命周期的真机验证。

## 2. 顶层运行域

| 运行域 | 进程 | 唯一职责 | 禁止职责 |
| --- | --- | --- | --- |
| Runtime/Bootstrap | 所有通过精确运行门的注入进程 | 判定进程角色并只启动该角色所需组件 | 保存业务会话、执行小窗路由 |
| Barrage | SpringBoard + 普通前台 App | 传递有界通知事件并在现有前台窗口渲染非交互弹幕 | QuickReply 身份、SmallWindow Scene |
| QuickReply/Dock | SpringBoard + 精确 bundle/process identity 的目标 App | 传递值类型会话投影、头像、未读和一次性激活；每项私有能力独立经 runtime contract 准入 | 以 App version/build 准入；运输消息正文、原生对象或 SmallWindow owner |
| SmallWindow | SpringBoard | 解析打开意图、获得目标 Scene、承载原生 Surface、管理输入和关闭 | 读取聊天业务数据、承担弹幕传输 |
| Preferences | Preferences App | 读写经过约束的用户配置 | 直接调用 SpringBoard 私有 Scene ABI |
| Diagnostics | 对应运行域 | 只读采样、结构化报告和有界取证 | 作为生产成功路径或隐式 fallback |

P1A 的 versionless capability shadow 只记录 receiver-free metadata；shadow admission 不等于
私有调用、publication、route 或 activation 的恢复。`0.8.8-190` 是 observer-only 候选，P1B
保持 **HOLD / STOP**，直至用户审阅 durable evidence 并单独授权。

## 3. SmallWindow 目标职责

SmallWindow 以一个用户意图对应一个有界事务。正式链路如下：

```text
OpenIntent
  -> Router admission
  -> Owner resolution
  -> Scene acquisition
  -> Presentation backend
  -> Surface readiness
  -> Shell geometry and input regions
  -> Registry commit

CloseIntent
  -> Input detach
  -> Shell detach
  -> Presentation release
  -> Scene lifecycle release/background
  -> Registry/report completion
```

### 3.1 组件边界

| 组件 | 唯一职责 | 不允许负责 |
| --- | --- | --- |
| `MFSmallWindowService` | 对外 facade：接收启动、关闭、Mini、恢复请求 | 私有 ABI 枚举、UIKit 几何、报告拼装 |
| Router | 全局单飞、角色选择、每 bundle worker 调度 | 创建 Scene、挂载 UIView |
| OwnerResolver | 从系统对象得到唯一 Scene/handle/process 身份 | 激活 App、创建 Presenter |
| SceneAcquirer | 获得或恢复一个 system-owned App Scene | 决定 Shell 尺寸、显示启动卡 |
| PresentationBackend | 把已确认的 exact Scene 变为一个 HostedSession | App 目录、Launcher、Dock |
| StartupPlaceholder | 只显示目标小窗区域的非交互占位内容 | 截取/覆盖整屏、拥有小窗外输入 |
| SurfaceReadiness | 判断原生 Surface 是否已经可见并稳定 | 改写方向或假造成功 |
| ShellPresenter | 按统一几何显示 Lightweight/Mini/EdgeHidden 并发布输入区域 | Scene acquisition、owner 推断 |
| InputRegionPolicy | 只允许 Shell、白条、Mini、Dock 等明确区域命中 | 以透明全屏根视图吞掉下层输入 |
| CloseCoordinator | 固定顺序释放输入、Shell、Presenter 和 Scene 生命周期 | 再次启动 App、执行隐式 fallback |
| ReportSink | 记录不可变事件快照 | 驱动状态机 |

### 3.2 Scene acquisition 与 presentation 必须分开

“App 进程已运行”“Scene 已 foreground”“Surface 已能小窗显示”是三个不同事实。
Scene acquisition 的成功不能直接提交 UI；presentation timeout 也不能被启动卡伪装成
成功。

生产后端必须声明能力：

- `DirectSystemScene`：直接获得/复用 system-owned Scene，保持当前 Home 或下层 App
  的 Workspace/input owner；用于需要小窗外继续交互的启动。
- `ExactOwnerHandoff`：从已经存在的 exact Scene 做 make-before-break owner handoff；
  只有当前设备 ABI、方向与 consumer 都通过时才能使用。
- `Rejected`：能力不完整时明确失败；Diagnostics 可以继续采样，但不得接管生产。

不得再把只在横屏 852×393 验证过的 owner-handoff gate 当成竖屏 393×852 的通用后端。

## 4. 启动视觉与输入合同

启动占位内容只能出现在最终小窗可视区域，并满足：

- 占位视图及其全部视觉子树 `userInteractionEnabled = NO`；
- 承载窗口在小窗区域外必须返回 `nil`，让真实下层窗口处理触摸；
- 不创建整屏黑色、壁纸截图或 Home 截图 fallback；
- 不用整屏截图伪造一个仍可交互的 Home；
- 原生 Surface ready 后原位替换占位内容；失败时立即移除占位内容；
- Lightweight、MiniLeft、MiniRight 使用同一份角色几何快照。

如果某个 Scene acquisition 方法必然把目标 App 设为系统 Workspace primary，则它不能
同时宣称“Home 仍真实可交互”。该矛盾必须通过选择另一 acquisition 后端解决，不能靠
透明 cover 或触摸转发掩盖。

## 5. 四方向与 Mini 合同

显示方向和目标 App 原生方向分别取证，组合为：

1. portrait display -> portrait target；
2. portrait display -> landscape target；
3. landscape display -> portrait target；
4. landscape display -> landscape target。

目标 App 始终使用自己的原生 Scene bounds；Shell 只做等比缩放，不改变 App 内部
布局基准。Lightweight 与左右 Mini 都从相同的 native-size + display-basis 快照计算，
禁止分别猜旋转方向或维护独立尺寸常量。

## 6. 当前 168 已确认问题

以下结论来自 2026-08-27 的 168 真机日志与录屏，不是推测：

- 启动 cover 在 `obscuresWorkspace=YES` 时把 `passThroughBackgroundView` 设为 `nil`，
  且日志记录 `coverObscuresWorkspace=1`；这会让全屏透明根视图吞掉小窗外触摸。
- 冷启动和后台热激活微信均到达 exact Scene ready，但随后因
  `exact Scene handoff was not published before timeout` 失败；录屏中保留的是启动卡，
  不是微信实时 Surface。
- owner-handoff 的生产 gate 要求 `sameLandscapeBounds`，所以已经验证的横屏王者可以
  `session-ready/published`，竖屏微信不具备同一成功条件。
- 第三横屏 App 出现 `prepare-rejected-v163 reason=no-exact-scene-consumer`，说明
  consumer/observer 会合还有时序或 exact Scene 归属问题，不能作为透明 fallback。
- 关闭王者时系统后台 transaction 返回 `route=unavailable`；当前关闭视觉快，但系统
  生命周期提交尚未形成通用成功合同。

## 7. 文件与类型迁移规则

本次重构采用以下规则：

- 品牌名只保留在品牌功能中；通用 Shell 不再使用 `Flyme` 命名；
- 名称为 `Observer` 的类型必须只读，能够改变 owner 的类型必须命名为
  `HandoffController` 或 `Transaction`；
- `Provider` 只负责获得对象，`Presenter` 只负责显示，`Coordinator` 只负责顺序；
- `.inc` 仅允许纯生成代码；业务实现迁移为可单独编译的 `.m` 或独立对象；
- Diagnostics 不得由生产 Router 当作 fallback；
- 删除生产错误路线时，仍有价值的 ABI 读取器和日志格式迁入 Diagnostics，并保留
  对应负路径测试。

## 8. 验证标准

每个迁移阶段至少满足：

1. `git diff --check`；
2. 相关单元测试和源码合同测试；
3. 完整 `tests/run.sh`；
4. arm64e Release 构建和包结构审计；
5. 真机按四方向 Lightweight、左右 Mini、冷/热启动、关闭和下层触摸矩阵验证。

只有第 5 项通过，才能把私有 Scene、Surface、触摸或关闭标记为功能完成。
