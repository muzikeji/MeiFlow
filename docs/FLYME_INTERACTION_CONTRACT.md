# MeiFlow × Flyme 小窗交互合同

更新时间：2026-08-12
当前源码发行版：**0.8.8 / build 808 / schema 68（产品合同，待真机验证）**

本文件是当前产品交互的唯一裁决源。用户在 2026-08-09 冻结的合同优先于旧文档、
旧枚举名和已存在的诊断代码。Flyme 只决定外观和动作；iOS Scene、Presenter、
系统手势、任务表示及 Workspace 交接必须由当前源码和目标环境证据独立证明。

## 1. 核心模型

系统只维护三个正交角色：

| 角色 | 数量 | 语义 |
| --- | ---: | --- |
| `Base` | 1 | Home 或一个系统全屏 App；不占 floating slot |
| `Interactive` | 0 或 1 | 唯一可操作的主小窗，中文可称“主小窗/轻量小窗” |
| `Mounted` | 0 或 1 | 唯一挂载槽，形态只能是 `Mini` 或 `EdgeHidden` |

每个 App 的 floating presentation 只有 `Interactive / Mini / EdgeHidden` 三种。
`Freeform` **不再是独立状态**；Flyme 5.0 的“自由小窗”在 MeiFlow 中就是唯一
`Interactive` 主小窗，不存在 Lightweight → Freeform 的中间转换。

`Opening / Closing` 是事务，`WorkspaceFull` 是系统 Surface owner，Launcher 是全局入口，
均不是 floating presentation。

## 2. 不可破坏的系统合同

- 同一个 App 同时只有一个 process、一个 Scene、一个 scene handle 和一张系统任务卡；
- 同一个 App 同时只有一个实时 Surface owner：`WorkspaceFull` 或 `MeiFlowFloating`；
- 角色转换只迁移同一任务身份，不得重新启动、复制 Scene 或跳回 App 主页；
- 最多两个不同 App 处于 floating：一个 `Interactive`，一个 `Mounted`；
- Mini 必须保持实时画面，但 App 内容完全不可交互；其输入由 Shell 接管；
- EdgeHidden 完全隐藏 App 内容，只保留独立边缘胶囊；
- 关闭 floating presentation 只撤壳并保留后台任务，不强杀 App；
- AppLayout、snapshot、Home completion、普通 open 返回和 presenter activate 都不能单独
  证明实时 owner 已完成交接；
- 任何 owner、身份或 live-surface 证据不完整的状态都不得 reveal 黑壳。

### 2.1 0.8.8 typed 稳定态硬边界（schema 68）

- 可见稳定态只能由 Coordinator、Presenter、Registry 和 SurfaceLease 四层
  typed 状态共同证明；尺寸、frame、alpha 与窗口位置不是状态真源；
- `Interactive/Lightweight` 最小可见 scale 为 `0.70`；`Mini` 为 `0.34`，
  禁止把缩小的 Interactive 当成 Mini；
- Mini 必须同时满足：独立 SpringBoard 输入盾接管 tap/pan，托管 App host
  内容输入被显式禁用；缺任一项都不得 commit Mini；
- 白条上/下与 Mini/Edge 手势越过方向阈值后锁定 sticky intent，松手前
  小幅回撤不将已经明确的状态意图降级为 `none`；
- 迟到的动画/异步回调只能在 generation 和 typed mode 仍匹配时生效；转换
  任一层不匹配必须回滚，不能证明回滚完成时 fail-closed。

## 3. 竖屏系统全局入口

- 桌面和普通全屏 App 内均启用左右下角系统级手势；安全系统界面 fail-closed；
- 采用 Flyme 3.0 底角真实弧形菜单，左右严格镜像，系统真实 App 图标与蓝色 `…`
  的视觉 frame、磁吸 frame 和提交 frame 必须同源；
- 左底角触发时，蓝色 `…` 固定在近左低位，快捷项在独立圆弧上按“已添加”顺序
  从上到下排列；右底角为精确水平镜像；
- 交互严格一笔：底角按下、沿弧选择、在目标上松手提交；未命中立即取消，
  不保留二次点击菜单；
- `…` 打开“更多应用”面板：顶部“已添加”是底角扇形快捷项的唯一有序来源，管理态
  可用红色减号移除、绿色加号添加，并长按拖动排序；App 与 Function 共用最多 5 个
  typed 快捷槽位，但执行边界严格分离；
- “应用”页每次打开都异步刷新当前设备所有可见、已安装且系统允许启动的 App，按
  A–Z/# 分组并提供右侧 `★/A–Z/#` 索引；LaunchServices 原始内部服务必须再经过
  SpringBoard 图标模型门禁，枚举失败只保留上次易失快照，不得清空已添加顺序；
- “功能”页与 App 使用同一添加/移除/排序语义；首个功能是经当前目标微信二进制验证的
  `weixin://scanqrcode/`，只通过独立 typed Function dispatcher 调用，禁止伪装成 bundle ID
  进入 SessionRegistry/Scene Router；
- 旧固定 20% 热区、单射线图标链、桌面专用按钮和第三方绿色图标底均不属于合同。

## 4. Interactive 主小窗

- App 内容实时且可点击、滚动、输入；
- 整条顶部边缘用于移动主小窗，可在合法屏幕区域内自由定位；
- 左下角和右下角分别进行对角等比缩放，缩放时对侧上角固定；
- 底部中央短白条只负责状态动作：
  - 向上拖向左上区域：进入左侧 Mini；
  - 向上拖向右上区域：进入右侧 Mini；
  - 向下拖：同一 App/Scene/页面交给 Workspace 全屏；
- 双击中央白条：keepalive close 当前主小窗 presentation，App 任务仍留后台；
- 窗外点击穿透给下层 Home/App，不关闭主小窗；
- 主小窗下拉全屏时，另一个 App 的 Mounted 槽保持可见；不得使用旧
  `FrozenHidden`“冻结并隐藏所有兄弟浮窗”策略。

## 5. Mini

- 始终锚定左上角或右上角，不能停留在任意坐标；
- 画面实时，但整个 App 内容区不可操作，所有触摸由 Shell 手势层接收；
- 单击：成为 `Interactive`；如果已有主小窗，则与其执行原子角色交换；
- 横向拖过屏幕中线：切换到另一侧上角并自动吸附；
- 从当前锚定侧向屏幕外推：进入同侧 `EdgeHidden`；
- 向上推：关闭该 floating presentation，保留 App 后台任务；
- **没有双击全屏**，也没有屏幕内自由移动或纵向回弹合同。

## 6. EdgeHidden

- App 真实内容完全隐藏；
- 只显示同侧半透明灰色竖胶囊，内部是一条浅色竖线；
- 点击或向内拖只恢复同侧 Mini，不直接跨级成为 `Interactive`；
- 左右行为镜像，精确 alpha、阈值和动画曲线以真机标定为准。

## 7. 两个 floating 角色的确定性规则

设当前 `Interactive=A`、`Mounted=B`：

### 7.1 已有 App

- 选择 A：聚焦/保持 A，不创建第二个 A；
- 点击或选择 B：B → Interactive、A → Mini，单次事务原子交换；
- A 白条上推且 B 已占 Mounted：A → Mini、B → Interactive，仍是同一次原子交换；
- 交换失败时保持交换前两个角色，不能只完成一半。

### 7.2 新 App

| 选择新 App D 前 | 结果 |
| --- | --- |
| 两槽都空 | D → Interactive |
| 仅 Interactive=A | A → Mini，D → Interactive |
| 仅 Mounted=B | B 保持，D → Interactive |
| Interactive=A 且 Mounted=B | 只关闭 A 的 floating presentation并保留后台；D → Interactive；B 保持 |

这套规则取代“第三 App 按 LRU 淘汰任意浮窗”。Mounted 槽满时只替换当前主小窗，
不得淘汰已挂载 Mini/EdgeHidden。

## 8. Base 与 Workspace 交接

- A 全屏时从 Launcher 打开 B：`Base=A`，`Interactive=B`；
- B 主小窗下拉全屏：B 成为系统全屏，之前的 Base App 进入后台；Mounted 仍可见；
- B 全屏后再把 B 收回 floating：Base 固定为 Home，不自动恢复更早的 A；
- A/B 在 Interactive 与 Mounted 之间反复交换时，Base C 保持不变；
- 关闭 Interactive 或 Mounted 只撤对应 presentation，不改变另一个 floating 角色和
  当前 Base，除非一次明确的 Workspace owner 交接要求切换 Base。

### 8.1 当前全屏 App 的“缩回”占位矩阵

以下矩阵定义产品结果；专用的“屏幕底部上滑并拖向上角”全局手势仍是默认关闭的
诊断实验，见第 12 节，不能据此宣称生产入口已经闭合。

| floating 占用 | 当前全屏 X 缩回后的结果 | Base |
| --- | --- | --- |
| 无 | X → Mini（按手势落点选择左右） | Home |
| 仅 Interactive=A | A → Mini，X → Interactive | Home |
| 仅 Mounted=A | A 保持，X → Interactive | Home |
| Interactive=A + Mounted=B | X 不加入 floating；按普通 Home 手势返回，A/B 不变 | Home |

若目标 bundle 已在某个 floating 角色，优先执行第 7.1 节的已有 App 规则，禁止复制任务。

## 9. 关键转移表

| 当前角色 | 手势/事件 | 结果 |
| --- | --- | --- |
| Interactive | 顶边拖动 | 移动主小窗 |
| Interactive | 左/右底角拖动 | 对角等比缩放 |
| Interactive | 白条上推到左/右 | Mini（空槽）或与 Mounted 原子交换 |
| Interactive | 白条下拉 | 同页 WorkspaceFull；Mounted 保持可见 |
| Interactive | 中央白条双击 | keepalive close，只撤主小窗 |
| Interactive | 窗外点击 | 穿透给下层 Home/App，主小窗保持 |
| Mini | 单击 | Interactive 或与现主小窗原子交换 |
| Mini | 横拖过中线 | 切换左右上角 |
| Mini | 向锚定侧外推 | EdgeHidden |
| Mini | 上推 | keepalive close |
| EdgeHidden | 点击/向内拖 | 同侧 Mini |

## 10. 系统遮挡与多任务

- 通知中心、控制中心、系统多任务和真实锁屏统一视为系统遮挡；它们不属于
  `Presentation` 状态机；
- 系统层出现时自然位于 Lightweight / Mini / EdgeHidden 之上并独占输入，小窗的 Coordinator、
  Registry、Scene/handle/process、SurfaceLease、几何和锚点均不得写入；
- 收起系统层或解锁后，同一个 shell、host 和实时 Scene 在原几何直接继续，不 freeze、不 detach、
  不重建，也不发起“恢复”事务；
- 仅点任务卡导致系统权威接管同一 Scene，或系统真正销毁任务时，才走已有全屏接管或 terminal
  合同。普通进入/退出 Switcher 不得改变 floating 角色；
- NC、CC、Lock 与 AppSwitcher 都只允许改变视觉遮挡和输入归属，绝不写 Registry、Coordinator、
  SurfaceLease 或几何。Switcher 透明区域会透出较低窗口，不能只靠 `windowLevel`；确证的
  `SBMainSwitcherWindow` 可见时临时关闭最终 overlay window 的 alpha/input，隐藏后恢复捕获值，
  且不得撤销 Mini system-global owner；
- 每个 App 只能有一张与当前页面一致的系统任务卡。

## 11. 通知与横屏

- 用户明确保留“通知向下拖动打开对应 App 小窗”，不改为通知按钮；当前生产入口 hard-off，
  普通通知点击继续走 iOS 原生全屏；
- 横屏 panda orb 已进入生产编译链：只有前台方向路由得到确定证据时才显示，并替代竖屏
  底角入口；支持展开/半隐藏、拖动贴边、位置持久化和打开同一 More 面板。路由不确定时
  fail-closed；源码和离线策略测试已覆盖，真机视觉、触摸、旋转切换与游戏冲突仍待验证。

## 12. 默认关闭的诊断实验

`MFFullscreenShrinkGestureGeometry` 只定义“从系统全屏底部上滑、拖向左/右上角”的
候选几何和离线测试。开发诊断开关 `FullscreenShrinkGestureEnabled` 默认 `NO`；普通用户
不得开启。它尚未闭合生产全局 recognizer、系统 Home 手势仲裁和完整 owner
事务。只有完成系统手势冲突、四格占位矩阵、
失败回滚及真机连续验证后，才能作为正式入口启用。

## 13. 0.8.8 / schema 68 真机完成门

1. 无 Safe Mode；竖屏桌面及微信/抖音/QQ 全屏内左右底角均可严格一笔打开；
2. 主小窗顶边移动、双底角等比缩放、白条左右上推 Mini、白条下拉同页全屏和白条双击关闭
   成立；窗外点击穿透且不关闭；
3. Mini 实时但完全不可操作；单击主小窗、跨中线换边、向外 EdgeHidden、上推关闭成立；
4. Mini 双击不再触发全屏，Mini 不能自由停放；EdgeHidden 只恢复 Mini；
5. 覆盖 A/B 原子交换，新 App 在空 Mounted 时降级旧主、满槽时只替换主；
6. 主小窗下拉全屏后 Mounted 仍显示且可通过 Shell 点击，不能被兄弟冻结策略隐藏；
7. 默认关闭 `FullscreenShrinkGestureEnabled`；在独立诊断轮次临时开启，覆盖第 8.1 节
   四格产品结果和未命中时 Home 手势回退，完成后重新关闭；
8. 每个 App 全程唯一 process/Scene/handle/任务卡/实时 owner，关闭后二开无需划后台；
9. 无黑/白壳、重复任务、输入泄漏、Home/返回/控制中心回归；
10. schema 68 current/history、统一日志和同步录屏对齐同一次角色事务、四层
    typed 稳定态和 owner 交接；
11. Lightweight 全程不小于 `0.70`，Mini 固定 `0.34`；Mini 内容触摸无法透传，
    输入盾的单击、换边、Edge 和上推可稳定识别；
12. 阈值后小幅反向回撤仍执行 sticky intent；故障注入不会留下半交换、
    伪 Mini 或提前恢复 App 输入。
13. NC/CC/Lock/AppSwitcher 覆盖前后形态与几何不变；AppSwitcher 可见时三种小窗均零像素、
    零输入，退出后 exact Presenter/Scene/frame/anchor/generation 不变；左底角 More/有序 App
    圆弧与右底角保持精确水平镜像。
14. 横屏 panda orb 只在确定的横屏前台路由显示；展开、拖动换边、贴边、More 面板及横竖屏
    往返不残留错误入口或输入 owner。

## 14. 已废止的旧合同

以下内容不属于当前状态机、设置测试说明或验收门；历史解释只保留在同级踩坑汇总中：

- 独立 `Freeform` 状态和 Lightweight → Freeform → Mini 链；
- Mini 双击全屏、自由拖动、纵向回弹；
- 第三个 App 的泛化 LRU 淘汰；
- 主小窗转全屏时 `FrozenHidden` 全部兄弟浮窗；
- 彩色诊断手势条、顶部 `…` 三动作菜单、旧竖屏状态球；
- 把全屏缩 Mini 的候选几何写成已经生产闭合。
