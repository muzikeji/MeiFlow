# MeiFlow 真 App 小窗模块

当前发行版：**0.8.8 / build 808 / schema 68（源码接线，待真机验证）**。产品动作和当前
状态以 [`PROJECT.md`](../docs/PROJECT.md) 为准；长期工作规则见
[`CONSTRAINTS.md`](../docs/CONSTRAINTS.md)，任务见 [`DEVELOPMENT.md`](../docs/DEVELOPMENT.md)，
失败方向见 [`PITFALLS.md`](../docs/PITFALLS.md)。

## 1. 当前运行模型

```text
Base(Home 或 WorkspaceFull App)
  + Interactive(0..1，唯一可操作主小窗)
  + Mounted(0..1，Mini 或 EdgeHidden)
```

`Freeform` 已从当前产品模型删除。主小窗可顶部移动、双底角等比缩放，底部白条上推
进入左右 Mini、下拉交给 Workspace 全屏。Mini 保持实时内容但禁用 App 输入，只支持
单击成为主小窗、横向跨中线换边、向外贴边隐藏和上推关闭；没有双击全屏和自由停放。
EdgeHidden 点击或向内拖只恢复 Mini。

## 2. 真实调用链

```text
系统级竖屏底角手势
  -> MFSmallWindowLauncherController
  -> MFSmallWindowAppCatalog
  -> MFSmallWindowService（根路由/角色事务）
  -> MFSmallWindowSessionRegistry（Interactive + Mounted）
  -> per-bundle MFSmallWindowSessionContext / worker
  -> MFSmallWindowOpenTransaction
  -> MFSceneSessionProviderIOS17
  -> MFHostedSceneSession
  -> MFFlymeWindowShellPresenter
  -> MFSmallWindowCoordinator
  -> MFSmallWindowSurfaceLease / MFWorkspaceHandoffTransaction
  -> MFSmallWindowTaskBridge / MFSmallWindowReportStore
```

职责：

- `MFSmallWindowService` 串行执行跨 bundle 的选中、替换、交换和 Workspace owner 交接；
- `MFSmallWindowSessionRegistry` 每 bundle 唯一，只保存一个 Interactive 与一个 Mounted；
- `MFFlymeWindowShellPresenter` 管理可见几何和输入屏蔽，不证明 Scene owner 成功；
- `MFSmallWindowCoordinator` 只接受合法 presentation 转换；
- `MFSceneSessionProviderIOS17` 冷态走正常任务启动、热态复用同一 process/Scene/handle；
- `MFSmallWindowSurfaceLease` 保证同一 App 只有 Workspace 或 floating 一个实时 owner；
- `MFSmallWindowTaskBridge` 只维护系统任务表示，AppLayout/snapshot 不是实时 owner；
- `MFSmallWindowReportStore` 写 schema 68 current/history，报告只取证，不驱动状态。

## 3. 角色规则

### 3.1 主小窗与挂载窗

- `Interactive=A`、`Mounted=B` 时点击 B：B 成为主小窗，A 变为 Mini；
- A 白条上推且 B 已挂载时执行同一原子交换；
- 交换的 UI、owner 与 Registry 必须全成或全不成，禁止半交换；
- 主小窗下拉全屏时 B 继续可见，不执行旧“冻结并隐藏兄弟浮窗”。

### 3.2 选择新 App

| 现有角色 | 新 App D |
| --- | --- |
| 空 | D → Interactive |
| 仅 Interactive=A | A → Mini；D → Interactive |
| 仅 Mounted=B | B 不变；D → Interactive |
| A 主 + B 挂载 | keepalive close A；D → Interactive；B 不变 |

这取代了旧 LRU 泛化淘汰。

### 3.3 当前全屏 App 缩回的产品矩阵

| 现有 floating | 产品结果 |
| --- | --- |
| 空 | 当前全屏 X → Mini；Base=Home |
| 仅 Interactive=A | A → Mini；X → Interactive；Base=Home |
| 仅 Mounted=A | A 不变；X → Interactive；Base=Home |
| Interactive=A + Mounted=B | X 不加入；普通返回 Home；A/B 不变 |

`MFFullscreenShrinkGestureGeometry` 当前仅是诊断几何；开发开关
`FullscreenShrinkGestureEnabled` 默认 `NO`，只允许在四格矩阵与 Home 回归的独立诊断轮次
临时开启。上述表是产品裁决，不代表该专用手势已经生产可用。

## 4. Shell 输入合同

- Interactive 顶边：移动；
- Interactive 左/右底角：以对侧上角为锚点等比缩放；
- Interactive 白条：上推按落点决定左/右 Mini，下拉全屏；中央白条双击执行
  keepalive close；
- Interactive 窗外：触摸穿透给下层 Home/App，不关闭主小窗；
- Mini：实时画面 + 全面输入屏蔽；tap/pan 由唯一 system-global input owner 接管；
- EdgeHidden：App 内容完全隐藏，只保留独立边缘胶囊；
- 通知中心、控制中心、Switcher 与 LockScreen 只由系统层遮挡并接管输入，不产生新的
  presentation 或 surface freeze，也不写 Registry/Coordinator/几何。Switcher 的系统窗含透明区域，
  因而不能只靠更低 `windowLevel` 保证不可见；其可见期间仅把最终小窗 `UIWindow` 的 alpha/input
  临时关闭，隐藏后精确恢复，原 shell、host、形态、几何和 Mini generation 全程不变。

### 4.1 0.8.8 硬边界（沿用 schema 68 产品合同）

- Coordinator、Presenter、Registry 和 SurfaceLease 在每个稳定点必须对齐同一
  typed 状态；几何尺寸和位置只是呈现，不得反推业务状态；
- Lightweight 最小可见 scale 固定为 `0.70`，Mini 固定为 `0.34`，两个形态不得重叠；
- Mini 独立输入盾覆盖可见区并拥有 tap/pan，托管 App host 同时显式禁用内容输入；
- Lightweight 白条和 Mini/Edge 手势在越过阈值后锁定 sticky intent，松手前小幅回撤不取消；
- 动画完成和异步回调必须通过 generation/mode 门；任一层校验失败就回滚，
  回滚无法证明时 fail-closed，不提前释放输入或对外声明成功。

## 5. 入口边界

- 竖屏使用左右底角真实圆弧一笔 Launcher；App 圆弧以物理底角为圆心，
  `…` 是弧内独立节点，快捷项按“已添加”顺序从圆弧上端向下排列，左右严格镜像；
  扇形展开层仅比实时 FloatingDock 高 `0.01`，允许图标覆盖 Dock，但仍远低于
  CoverSheet、Control Center 与 LockScreen；
- `…` 打开最终 More 面板：顶部“已添加”统一控制最多 5 个底角快捷项，管理态支持
  App/Function 加减与长按拖动排序；App 页每次打开动态刷新当前设备可见可启动应用，
  按 A–Z/# 分组，Function 页当前提供需真机烟测的微信“扫一扫”；设置页仍保留三 App
  兼容开关；
- 通知下拉产品方向保留，但当前生产入口 hard-off；
- 横屏 panda orb 已进入生产编译链：前台方向解析成功后替代竖屏底角入口，支持
  展开/半隐藏、拖动贴边、位置持久化和打开同一 More 面板；源码与离线策略测试已覆盖，
  真机视觉、触摸、横竖屏切换和游戏内手势竞争仍待验证。

## 6. 永久 owner 护栏

- 同 bundle 唯一 process/Scene/handle/任务卡；
- 同 App 唯一实时 Surface owner；
- owner transfer 成功前不拆 source presenter，live binding 成立前不 reveal；
- Home completion、route、frontmost、AppLayout 或 snapshot 单项都不是成功证据；
- close 只撤 floating presentation并保留后台任务，失败必须回滚原稳定角色；
- 迟到回调必须通过 exact context、generation 和 record 身份门。

## 7. schema 68 真机门

1. 竖屏底角在 Home 和普通 App 全屏均可一笔选择，且无 Safe Mode；
2. 主小窗移动、双底角缩放、白条左右 Mini、下拉全屏、白条双击关闭全部成立，
   窗外点击穿透且不关闭；
3. Mini 实时不可操作，单击/换边/EdgeHidden/上推关闭成立，无双击全屏；
4. A/B 原子交换和四种新 App admission 结果一致；
5. 主小窗全屏后 Mounted 保持可见；
6. 关闭后二开保持原页面、唯一系统任务，无黑/白壳；
7. schema 68 日志与同步录屏能够证明四层 typed 稳定态、角色 commit 与 owner commit 对齐；
8. 真机证明 Mini 内容不可操作但输入盾的单击/拖动可用，Lightweight 与 Mini 尺寸不混淆；
9. 阈值后小幅回撤仍执行 sticky intent，失败路径只能回滚或 fail-closed，不出现半稳定态。

## 8. 文档边界

模块细节以源码为准；项目事实、任务状态、长期约束和已证实坑分别维护在
[`PROJECT.md`](../docs/PROJECT.md)、[`DEVELOPMENT.md`](../docs/DEVELOPMENT.md)、
[`CONSTRAINTS.md`](../docs/CONSTRAINTS.md) 和 [`PITFALLS.md`](../docs/PITFALLS.md)。

历史中的独立 Freeform、Mini 双击全屏/自由移动、第三 App LRU 和全屏兄弟
FrozenHidden 均已废止，不得反向影响当前发行版。
