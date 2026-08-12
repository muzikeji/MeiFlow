# MeiFlow 真 App 小窗架构

更新时间：2026-08-12
当前源码发行版：**0.8.8 / build 808 / schema 68（源码接线，待真机验证）**
真机基线：iPhone 15 Pro / iOS 17.1.1 / Relaxin RootHide / arm64e

本文描述当前架构目标与真实模块边界。逐版本 ABI 取证和已废止实验统一保存在项目同级
`MeiFlow_真机踩坑与技术优化.md`；[`IMPLEMENTATION_PLAN.md`](./IMPLEMENTATION_PLAN.md)
只安排后续开发。

## 1. 架构结论

MeiFlow 不创建“缩小版 App”，而是在同一 App task 上迁移 presentation owner。产品状态、
系统 owner、异步事务和任务身份必须分离：

```text
AppTaskIdentity = bundle + process + Scene + handle

Base             = Home | WorkspaceFull(App)
FloatingRole     = Interactive(0..1) + Mounted(0..1)
Presentation     = Interactive | Mini | EdgeHidden
SurfaceOwner     = None | WorkspaceFull | MeiFlowFloating | Transferring
Transaction      = Idle | Opening | Closing
```

独立 `Freeform` 已从产品层删除。Mini/EdgeHidden 共享 Mounted 槽；通知中心、控制中心、
Switcher 与 LockScreen 是正交系统遮挡，不是第四种 presentation，也不产生 surface freeze 状态。

## 2. 运行拓扑

```text
SpringBoard / Tweak.xm
  -> MFSmallWindowService
     -> MFSmallWindowLauncherController
        -> MFSystemCornerPanGestureRecognizer
        -> MFSmallWindowAppCatalog
     -> MFSmallWindowSessionRegistry
        -> MFSmallWindowSessionContext(bundle A)
        -> MFSmallWindowSessionContext(bundle B)
     -> per-bundle MFSmallWindowOpenTransaction
     -> MFSceneSessionProviderIOS17
        -> MFApplicationLifecycleStore
        -> MFHostedSceneSession
     -> MFFlymeWindowShellPresenter
     -> MFSmallWindowCoordinator
     -> MFSmallWindowSurfaceLease
     -> MFWorkspaceHandoffTransaction
     -> MFSmallWindowTaskBridge
     -> MFSmallWindowReportStore
```

### 模块职责

| 模块 | 唯一职责 | 禁止承担 |
| --- | --- | --- |
| LauncherController | 竖屏底角、横屏 panda、方向路由、圆弧菜单、AppPicker | Scene 创建、owner 判定 |
| AppCatalog | 快捷 App 配置与同步 | 生命周期策略 |
| Service | 根路由、角色事务、跨 bundle owner 写入串行化 | Shell 局部几何 |
| SessionRegistry | Interactive/Mounted 唯一性与原子 commit | 先于实际 UI/owner 写入 |
| SessionContext | 固定 bundle 的 generation、identity 与事务引用 | 换绑另一个 bundle |
| OpenTransaction | 单 bundle 打开/关闭 token | 产品视觉状态 |
| SceneProvider | 冷态正常启动或热态同 Scene 恢复 | 创建重复 task |
| ShellPresenter | 主窗/Mini/Edge 几何与输入屏蔽 | 宣称 owner 成功 |
| Coordinator | presentation 合法转移与回滚 | Workspace 系统事实 |
| SurfaceLease | 同 App 唯一实时 owner | 用 AppLayout 代替 owner |
| TaskBridge | Switcher 任务表示与 snapshot | 抢占 Workspace Surface |
| ReportStore | schema 68 有界取证 | 反向驱动业务 |

### 2.1 唯一 typed 四层稳定态

任一可见稳定 presentation 都必须由四层同时证明：

| 稳定形态 | Coordinator | Presenter | Registry | SurfaceLease |
| --- | --- | --- | --- | --- |
| Lightweight | `Lightweight` | `Lightweight` + `LightweightSplit` | `Interactive` | `Floating/Idle` |
| Mini | `Mini` | `Mini` + `MiniShield` | `Mounted/Mini` | `Floating/Idle` |
| EdgeHidden | `EdgeHidden` | `EdgeHidden` + `EdgeCapsule` | `Mounted/EdgeHidden` | `Floating/Idle` |
| WorkspaceFull | 无 floating coordinator | 无 floating presenter | `None + workspaceFullRetained` | `WorkspaceFull/Idle` |

以上任一格不一致都不是稳定成功。几何、frame、alpha 和窗口层级不能反推
状态。Service 只能在四层验证通过后释放转场输入并报告 commit；失败就回滚，
无法证明回滚成功时 fail-closed。

## 3. Registry 角色模型

Registry 不是“最多两个 record + LRU”的通用容器，而是两个有名角色：

```text
interactiveRecord: 0..1
mountedRecord:     0..1  // Mini 或 EdgeHidden
```

不变量：

- 同一 bundle 不能同时出现在两角色；
- 不同 record 的 process/Scene/handle 不能冲突；
- Interactive 与 Mounted 的交换必须单次原子 commit；
- UI/owner 操作成功后才能 commit Registry；失败恢复原 record 和 Shell；
- 满槽新 App 只替换 Interactive，Mounted 不参加 LRU 淘汰。

### 准入表

| before | request D | after |
| --- | --- | --- |
| empty | D | D Interactive |
| Interactive A | D | A Mini + D Interactive |
| Mounted B | D | D Interactive + B Mounted |
| A Interactive + B Mounted | D | close A presentation + D Interactive + B Mounted |

已有 Mounted 被选择或主小窗白条上推到已占用挂载槽时，执行 A/B 原子交换。

## 4. Shell 架构

### Interactive

- 顶部整条命中层移动窗口；
- 左/右底角命中层做对角等比缩放；
- 底部中央白条识别垂直状态动作与关闭动作：上推 Mini、下拉 full、双击 keepalive close；
- 上推的最终横向位置决定左/右 Mini；
- 中央白条的双击手势发起 keepalive close，且与白条纵向 pan 仲裁；
- 窗外触摸由穿透根视图交给下层 Home/App，不发起 close。

### Mini

- host surface 继续实时更新，但 App 内容上覆盖独立 SpringBoard 输入盾；
- 输入盾拥有 tap/pan，host 内容触摸同时显式禁用；恢复 Lightweight 才恢复 host 输入；
- Lightweight 最小 scale 为 `0.70`，Mini 为 `0.34`，禁止几何重叠和伪 Mini；
- tap 恢复 Interactive/交换；pan 负责换边、EdgeHidden 和上推关闭；
- 只允许左/右上角锚点，settle 不能停在中间；
- 不安装双击全屏 recognizer。

### EdgeHidden

- 隐藏 host 内容，只保留独立边缘胶囊；
- tap/向内拖恢复同侧 Mini；不能直接恢复 Interactive。

Shell 只改变几何和输入，不调用 bundle open，也不生成新 Scene。
白条与 Mini/Edge pan 越过阈值后锁定 sticky intent；动画完成必须再通过
generation/mode 门，迟到回调不能更改后续状态。

## 5. Workspace owner 事务

### WorkspaceFull → floating

1. 唯一解析 exact process/Scene/handle；
2. 记录当前 Workspace source 与目标角色；
3. 需要 Home underlay 时请求 Home，但 completion 只作进度；
4. 确认 source owner 释放后恢复同一 Scene lifecycle；
5. 创建/恢复 floating presenter并验证 LiveSurfaceBinding；
6. reveal 后 commit SurfaceLease 与 Registry；
7. 失败按 source 是否释放回滚到原全屏或安全 Home，不露空壳。

### Interactive → WorkspaceFull

1. 锁定同一 AppTaskIdentity；
2. Workspace 开始采用同一 task，floating presenter 暂不拆；
3. exact route/frontmost/lifecycle 连续成立后释放 floating owner；
4. preserve-task cleanup 只撤目标主小窗；
5. Mounted 兄弟保持显示，不能执行旧 FrozenHidden；
6. commit WorkspaceFull；失败时恢复原 Interactive。

### keepalive close

1. 只对目标 presentation 加关闭 generation；
2. 释放 Shell/presenter并观察同一 Scene/handle 的后台归属；
3. 成功后 snapshot-only 保留任务表示、Registry 移除目标角色；
4. 失败恢复原角色，不杀 App、不 move-front 伪造后台；
5. terminal 入队后 transaction 回 Idle，保证立即二开。

## 6. Base 与角色组合

- A 全屏 + B Interactive：Base=A；
- B 下拉全屏：Base=B、A 后台，Mounted 继续显示；
- B 全屏收回：Base=Home；
- Base=C 时 A/B 主挂载交换不影响 C；
- 当前全屏 X 缩回的产品矩阵为：空→X Mini；仅主→旧主 Mini + X 主；仅挂载→
  挂载保持 + X 主；两槽满→X 普通回 Home、A/B 不变。

`MFFullscreenShrinkGestureGeometry` 当前只是一组默认关闭的候选轨迹函数与离线测试。
生产 recognizer、Home 手势仲裁、四格路由和失败回滚未全部闭合前，不得启用或宣称完成。

## 7. 输入与系统入口

- 竖屏底角使用 `_UISystemGestureManager` + main-display identity 注册一个全局 recognizer；
- touch-down 锁存主显示坐标和左右侧；显示/磁吸/提交共用圆弧 geometry；
- App geometry 以物理底角为圆心，More 为弧内独立节点；快捷项按持久顺序从
  圆弧上端向下排列，左右由同一函数精确水平镜像；扇形层仅在展开期间高于
  实时 FloatingDock，允许节点覆盖 Dock 而不抬高 More 面板；
- Launcher 只在底角起点取得竞争权，取消/结束/reset/dealloc 对称释放 assertion；
- AppPicker 与遮罩打开时由其独占输入；
- 横屏 panda orb 与竖屏底角入口互斥；方向证据不完整时两者都 fail-closed。panda 支持
  展开/半隐藏、拖动贴边、归一化位置持久化和共享 More 面板；
- Shell 的移动/缩放/白条/Mini 盾按局部区域仲裁，不能靠透明全屏窗口吞 App 输入；
- 通知中心、控制中心、Switcher 与 LockScreen 可见时，Launcher/Mini 输入 fail-closed；已有
  floating presentation 只被系统层遮挡并保持原状态。

## 8. 系统遮挡与多任务

通知中心、控制中心、Switcher 与 LockScreen 出现时由系统遮挡并接管输入，不写
Coordinator/Registry/SurfaceLease/几何，也不 detach、freeze 或重建 hosted Scene。NC/CC/Lock
使用已验证的系统遮挡门。Switcher 的承载窗有透明区域，较低 `windowLevel` 仍可能显示下层像素；
Service 只识别确证的 `SBMainSwitcherWindow` 可见/隐藏边沿，并通过 Presenter 正交标志把最终
overlay window 的 alpha/input 临时置为 0/禁用，隐藏后恢复捕获值。不得改 `hidden`、shell/host、
Mini system-global owner、presentation generation 或业务状态。系统层消失后，同一 floating shell
在原状态原位置直接显现。点击任务卡造成 Workspace 权威接管、或系统真正销毁任务，才进入
已有 owner/terminal 事务。

## 9. 诊断与验收边界

schema 68 current/history 至少记录：request token、bundle、interactive/mounted before/after、
角色 plan、UI stage、Registry commit、AppTaskIdentity、SurfaceLease owner、Workspace handoff、
LiveSurfaceBinding、四层 typed 稳定态、Presenter input contract、sticky intent、close terminal
和回滚/fail-closed 原因。不得记录通知正文或聊天内容。

本地 C/Objective-C 测试、plist lint、arm64e 构建和几何单测只能证明离线边界；最终结果
必须由同步日志、录屏和系统多任务卡共同验证。

## 10. 已废止架构

- 独立 Freeform 与 Lightweight → Freeform 状态链；
- 泛化两 record + 焦点 LRU admission；
- `FrozenHidden` 作为全屏兄弟策略；
- Mini 双击全屏、自由坐标与内容可交互；
- 把 AppLayout、snapshot 或 presenter activate 当 owner success；
- 把默认关闭的全屏缩回几何当成生产全局入口。

历史解释统一见同级 `MeiFlow_真机踩坑与技术优化.md`，不能反向改变本架构。
