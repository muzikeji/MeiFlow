# TrollOpen 技术机制、Flyme 产品交互与 MeiFlow 实现对齐

更新时间：2026-08-09
当前目标：**0.8.3 / schema 68（待真机验证）**

Flyme 决定产品动作，TrollOpen 提供 iOS 私有机制证据，MeiFlow 在已验证 ABI 与 owner
边界内独立实现。当前交互唯一真源是
[`FLYME_INTERACTION_CONTRACT.md`](./FLYME_INTERACTION_CONTRACT.md)。

## 1. 当前裁决

1. floating 只有一个 `Interactive` 主槽与一个 `Mounted` 槽；Mounted 只能是 Mini/EdgeHidden；
2. `Freeform` 不再是独立状态，旧 Lightweight → Freeform → Mini 链废止；
3. 主小窗顶部移动、双底角对角缩放、白条上推 Mini/下拉全屏；
4. Mini 实时但 App 输入完全屏蔽；单击主、跨中线换边、向外 Edge、上推关闭；无双击全屏；
5. A/B 主挂载切换是原子角色交换；新 App 在空 Mounted 时降级旧主，满槽时只替换主；
6. 主小窗全屏时 Mounted 仍显示，不使用全屏兄弟 FrozenHidden；
7. 通知下拉合同保留但暂不开发；横屏本轮暂不处理；
8. 全屏底部缩 Mini 只有默认关闭的诊断几何，不能写成生产能力。
9. 可见稳定态必须由 Coordinator、Presenter、Registry 和 SurfaceLease 唯一 typed
   四层对齐；失配就回滚，无法证明回滚时 fail-closed；
10. Lightweight 不小于 `0.70`，Mini 固定 `0.34`并使用独立输入盾禁止 App
    内容触摸；手势意图越过阈值后 sticky。
11. Lightweight 窗外点击穿透且不关闭；中央白条双击 keepalive close，上/下滑仍分别为
    Mini/WorkspaceFull。

## 2. 三层职责

### Flyme 产品层

- 竖屏底角弧形一笔 Launcher；
- 右底角 More 在近左低位、弧线向右上；左底角为精确镜像；
- Interactive/Mini/EdgeHidden 的外观、输入区和转移；
- 主槽与挂载槽的交换语义；
- Base=Home/全屏 App 时的用户可见结果。

### TrollOpen 机制参考层

- `_UISystemGestureManager` 与 main-display identity 的全局手势注册；
- process/Scene/entity/handle 的冷态创建与热态复用；
- `UIScenePresentationManager`、`_UIScenePresenter` 与真实 presentation view；
- Workspace transition/deactivation protection；
- task/AppLayout/snapshot 与系统多任务表示；
- 同一 Scene 在 floating presenter 与 Workspace 之间的 owner 交接。

TrollOpen 的绿色 UI、单 App 图标、斜竖菜单、尺寸、混淆类和运行依赖均不复制。

### MeiFlow 实现层

- `MFSmallWindowLauncherController`：竖屏系统入口与 AppPicker；
- `MFSmallWindowAppCatalog`：设置和 SpringBoard 的共享目录；
- `MFSmallWindowService`：根路由、角色事务与 Workspace 交接；
- `MFSmallWindowSessionRegistry`：唯一 Interactive、唯一 Mounted、每 bundle 唯一；
- `MFSmallWindowSessionContext`：per-bundle generation、transaction 与 owner 身份；
- `MFFlymeWindowShellPresenter`：主窗/Mini/Edge 几何与输入屏蔽；
- `MFSmallWindowSurfaceLease`：唯一实时 Surface owner；
- `MFSmallWindowTaskBridge`：系统任务表示，不冒充实时 owner。

## 3. 状态与身份对齐

| 事实面 | 当前状态 | 所有者 |
| --- | --- | --- |
| Base | Home / WorkspaceFull(App) | 系统 Workspace |
| Floating role | None / Interactive / Mounted | SessionRegistry |
| Presentation | None / Lightweight / Mini / EdgeHidden | Coordinator + typed Presenter mode |
| Input contract | None / LightweightSplit / MiniShield / EdgeCapsule | Presenter |
| Owner | None / WorkspaceFull / MeiFlowFloating / Transferring | SurfaceLease |
| Transaction | Idle / Opening / Closing | OpenTransaction |
| Identity | process + Scene + handle | per-bundle context |

`Opening/Closing` 不能冒充 UI；WorkspaceFull 不能写进 floating presentation；系统遮挡不能
冒充 Mounted 或写入 presentation；角色、Presenter mode/input 与 owner 必须在同一稳定点通过验证。
几何尺寸和位置不是状态真源。

## 4. 入口调用链

```text
底角 touch-down
  -> 主显示坐标锁存左右侧
  -> 同一弧形 geometry 生成显示/磁吸/提交 frame
  -> 一笔滑选 App 或 `…`
  -> App：提交 bundle request
  -> `…`：打开共享 AppPicker
  -> 未命中/取消：释放 assertion并回 Idle
```

这是系统全局入口，不能依赖桌面 view。横屏小熊猫代码可以保留为后续方向，但 schema 68
本轮不把横屏列入完成范围。

## 5. 角色事务

### 5.1 交换

```text
before: Interactive=A, Mounted=B
event: tap/select B 或 A 白条上推
prepare: 锁定 A/B exact record + generation + Scene identity
UI: B 恢复主窗；A 定位 Mini
commit: Registry 一次交换 A/B role
failure: UI 与 Registry 全部回到 before
```

不能先写 Registry 再尝试 UI，也不能一半成功后把失败的一侧 keepalive close。

### 5.2 新 App

```text
empty                      -> D Interactive
A Interactive              -> A Mini + D Interactive
B Mounted                  -> B unchanged + D Interactive
A Interactive + B Mounted  -> close A presentation + D Interactive + B unchanged
```

这不是 LRU。满槽时 Mounted B 受保护，只替换 Interactive A。

## 6. Workspace 对齐

- A 全屏打开 B：保留 A 为 Base，B 进入 Interactive；
- B 下拉全屏：同一 B Scene 被 Workspace 采用，A 后台，Mounted 保持显示；
- B 全屏再次收回：先确认同一 identity 释放 Workspace owner，Base=Home，再恢复 floating；
- Base C 上 A/B 交换只改变浮窗角色，不重新 open C；
- close 只撤 floating presenter并保留系统任务，不能依赖 AppLayout move-front 假装后台成功。

当前全屏 X 的缩回业务矩阵：空槽时 X→Mini；仅主时旧主→Mini、X→主；仅挂载时
挂载保持、X→主；两槽满时 X 普通回 Home、A/B 不变。`MFFullscreenShrinkGestureGeometry`
只验证候选轨迹，尚未接入生产全局手势和 owner 事务。

## 7. Live surface 与输入

- reveal 必须绑定 exact presenter、presentationView、Shell host 和可见 client surface；
- Mini 与 Interactive 共享同一实时 Scene surface，但 Mini 上方必须有完整输入屏蔽；
- Mini 屏蔽必须是独立 Shell 输入窗，同时禁用 host 内容触摸；Lightweight 才恢复
  host 内容输入；
- Lightweight scale 下限 `0.70`，Mini scale `0.34`；手势越过意图阈值后 sticky，
  迟到完成回调必须再验证 generation/mode；
- EdgeHidden 不裁切显示 App 内容，只显示独立胶囊；
- 通知中心、控制中心、系统多任务和锁屏只由系统层自然遮挡；不冻结、不重建，也不隐藏
  或改写 Mounted；
- NC/CC/Lock/AppSwitcher 遮挡只改视觉 z-order 与输入归属，不写 Registry、Coordinator、
  SurfaceLease 或几何；SpringBoard ZStack band 不是 `UIWindowLevel`，Switcher 可见时读取
  `SBMainSwitcherWindow.windowLevel` 临时下压稳定层，隐藏后恢复；
- 点击、pan、resize 与 App 内容 recognizer 必须按区域互斥，移动超过 slop 后取消 tap。

## 8. 通知边界

通知向下拖动打开对应 App 小窗是保留合同，不改成通知按钮；schema 68 可继续 hard-off，
普通通知点击走 iOS 原生全屏。只有主/挂载角色、owner 交接和关闭后二开稳定后，才单独
接入通知 recognizer。

## 9. 证据等级

| 等级 | 证据 | 允许结论 |
| --- | --- | --- |
| E0 | 文档、字符串、selector 存在 | 候选能力 |
| E1 | metadata、反汇编、精确 ABI | 静态签名与调用点 |
| E2 | 原实现优先的只读运行时观察 | 当前设备真实对象与顺序 |
| E3 | MeiFlow 日志、同步录像与重复验收 | 当前设备/版本功能成立 |

构建成功、几何单测、方法返回、AppLayout 存在或一次视觉成功都不能替代 E3。

## 10. schema 68 验收

1. 竖屏全局一笔 Launcher 在 Home 与普通全屏 App 中稳定；
2. 主小窗顶边移动、底角缩放、白条 Mini/全屏/双击 close 成立，窗外点击穿透且不关闭；
3. Mini 实时不可交互，单击/换边/Edge/上推 close 成立且无双击全屏；
4. A/B 原子交换和新 App 四种准入全部闭合；
5. Mounted 在主小窗转全屏后仍显示；
6. 每个 App 全程唯一 identity/owner/任务卡，关闭后二开不重启、不丢页；
7. schema 68 日志与录屏能对齐 role transaction、四层 typed 稳定态、owner transfer、
   LiveSurfaceBinding 和 close；
8. Lightweight/Mini 尺寸分界、Mini 独立输入盾/内容禁触和 sticky intent 均有
   对时录屏与日志证据；
9. 失败注入只产生完整回滚或 fail-closed，不留半角色、半 owner 或输入泄漏。
10. 系统四类遮挡前后角色与几何不变，Switcher 下压依据当次真实 window level；左右底角
    More 与快捷 App 的展开方向符合精确镜像合同。

## 11. 历史废止项

0.8.1 及更早文档中的独立 Freeform、Mini 双击全屏/自由移动、第三 App LRU、全屏兄弟
FrozenHidden 和“全屏缩 Mini 已完成”均为旧方案，不再参与当前裁决。

### 上一轮基线：0.8.2 / schema 67

0.8.2 / schema 67 保留为角色模型与原子交换的历史取证。本轮不改其
产品语义，但稳定态、输入盾、尺寸分界、sticky intent 和回滚结论只接受
schema 68 证据。
