# MeiFlow 魅族小窗需求基线

更新时间：2026-08-12
当前源码发行版：**0.8.8 / build 808 / schema 68（产品合同，待真机验证）**
真机基线：iPhone 15 Pro / iOS 17.1.1 / Relaxin RootHide / arm64e

交互细节以 [`FLYME_INTERACTION_CONTRACT.md`](./FLYME_INTERACTION_CONTRACT.md) 为唯一
产品基线。本文件定义实现边界和可验收结果，不能用旧代码名改变产品合同。

## 1. 产品目标

MeiFlow 是系统层面的真 App 小窗：小窗、全屏、后台任务和系统多任务卡片始终是同一个
App task。内容不是截图、镜像页面或第二个 App 实例。通用核心至少覆盖微信、抖音和 QQ；
聊天会话导航只能作为按 App 隔离的 connector 增强。

## 2. 强制身份与 owner 语义

- 每 bundle 唯一 process、Scene、scene handle、系统任务卡；
- 每 App 唯一实时 Surface owner：`WorkspaceFull` 或 `MeiFlowFloating`；
- 角色切换不得冷启动同一 App、创建第二 Scene、丢页面或跳主页；
- owner 交接期间 source 未释放前不能 commit target；
- LiveSurfaceBinding 必须验证 exact presenter、presentationView、Shell host 与 client surface；
- Home、route、frontmost、AppLayout、snapshot 或 API completion 单项不能证明 owner 成功；
- 关闭 presentation 保留后台任务，不等于强杀 App；
- 任一身份、ABI、owner 或 live-surface 门不成立时 fail-closed，不 reveal 黑壳。
- Coordinator、Presenter、Registry 与 SurfaceLease 必须在每个稳定点提供一致的
  typed 状态；几何不得作为状态真源；
- 状态转换中任一层校验失败必须回滚；回滚结果无法证明时 fail-closed，
  不得对外提交半交换或伪稳定态。

## 3. 唯一角色模型

| 角色 | 上限 | 内容与输入 |
| --- | ---: | --- |
| Base | 1 | Home 或系统全屏 App |
| Interactive | 1 | 实时、可交互主小窗 |
| Mounted | 1 | Mini 或 EdgeHidden |

当前 floating presentation 只有 `Interactive / Mini / EdgeHidden`。独立 `Freeform` 状态已
删除；`Opening/Closing` 属于事务，`WorkspaceFull` 属于 owner，Launcher 属于全局入口。

## 4. 竖屏 Launcher

- 在桌面及任意普通全屏 App 内均可从左右下角呼出；
- 采用左右镜像的真实弧形一笔菜单；视觉、高亮、磁吸和提交使用同一 geometry；
- 左底角蓝色 `…` 固定在近左低位，其余图标在独立圆弧上按已添加顺序从上到下排列；
  右底角是精确水平镜像；`…` 用于打开 AppPicker，设置页与 AppPicker
  共用 App Catalog；
- 未命中松手立即取消，不能留菜单后二次点击；
- 通知中心、控制中心、系统多任务、锁屏可见时，Launcher 输入 fail-closed；已有小窗只被
  系统层遮挡，不能因此关闭或改变形态；
- assertion 在结束、取消、reset、watchdog 和析构路径对称释放。

## 5. Interactive 主小窗需求

- 整条顶部边缘拖动窗口；内容区继续由 App 接收输入；
- 左右底角以对侧上角为锚点执行对角等比缩放；
- 底部中央白条向上时按最终左/右目标进入对应上角 Mini；
- 白条向下把同一 App/Scene/页面交给 Workspace 全屏；
- 双击中央白条执行 keepalive close，只撤主小窗并让 App 任务继续留后台；
- 窗外点击穿透给下层 Home/App，不关闭主小窗；
- 下拉全屏时 Mounted 槽保持可见，禁止冻结隐藏全部兄弟浮窗。
- 主小窗可见缩放比例不得低于 `0.70`，不得以缩小主小窗伪装 Mini。

## 6. Mounted 需求

### Mini

- 仅锚定左上或右上；画面实时；可见 scale 固定为 `0.34`；App 内容完全不可操作；
- 独立 SpringBoard 输入盾必须覆盖 Mini 可见区并接管 tap/pan，App host 内容输入
  必须同时显式禁用；恢复 Interactive 后才重新开放内容输入；
- 单击成为 Interactive；若已有 Interactive，则两 App 原子交换角色；
- 横拖越过屏幕中线切换上角；向锚定侧外推进入 EdgeHidden；
- 上推关闭 presentation并保留后台任务；
- 不支持双击全屏、自由停放或把 Mini 当内容小窗操作。

### EdgeHidden

- 完全隐藏 App 内容；只显示同侧半透明灰色竖胶囊和浅色竖线；
- 点击或向内拖只恢复同侧 Mini；
- 左右镜像，精确参数须真机标定。

## 7. 两角色交换与新 App 准入

- `Interactive=A + Mounted=B`：点击/选择 B 或 A 白条上推时，B → Interactive、
  A → Mini，必须原子提交并可完整回滚；
- 两槽都空：新 D → Interactive；
- 仅 Interactive=A：A → Mini，D → Interactive；
- 仅 Mounted=B：B 不变，D → Interactive；
- Interactive=A + Mounted=B：只 keepalive close A，D → Interactive，B 不变；
- 旧“第三 App 按 LRU 淘汰任意浮窗”需求已废止。

## 8. Base 与全屏交互

- A 全屏打开 B：Base=A，B=Interactive；
- B 主小窗下拉全屏：B 接管 Base，原 A 后台；Mounted 仍显示；
- B 全屏再收回：Base=Home，不自动恢复 A；
- Base=C 时 A/B 的主挂载交换不改变 C；
- 当前全屏 X 的产品缩回矩阵：

| floating 占用 | 结果 |
| --- | --- |
| 无 | X → Mini；Base=Home |
| 仅 Interactive=A | A → Mini；X → Interactive；Base=Home |
| 仅 Mounted=A | A 保持；X → Interactive；Base=Home |
| Interactive=A + Mounted=B | X 普通返回 Home；A/B 不变 |

专用全屏底部缩回手势由开发诊断开关 `FullscreenShrinkGestureEnabled` 控制，默认 `NO`。
它尚未闭合生产 recognizer、Home 手势仲裁和完整 owner 事务，因此普通用户不得开启，
本轮不宣称该手势已经可用。

## 9. 系统遮挡与多任务

- 通知中心、控制中心、系统多任务和真实锁屏是同一类正交系统遮挡，不是新的
  small-window presentation；
- 系统层出现期间，原 Lightweight / Mini / EdgeHidden 对象、角色、Scene 身份、位置、缩放和
  左右锚点保持不变，输入被系统层接管；
- 系统层收起或解锁后，同一个 shell 与 host 在原位置直接显现，不执行 freeze、detach、重建或
  “恢复小窗”事务；
- 只有系统明确接管同一 Scene 为全屏，或任务被系统真正销毁时，才进入相应 owner / terminal
  事务；仅进入或退出 Switcher 不得改变 floating 状态。
- NC、CC、Lock 与 AppSwitcher 的处理都只能改变视觉遮挡/输入归属，绝不写
  Registry、Coordinator、SurfaceLease 或窗口几何；AppSwitcher 透明区域会透出更低层窗口，
  因而不能以 `windowLevel` 排序作为不可见证明。`SBMainSwitcherWindow` 可见时必须临时关闭
  最终 overlay window 的像素和输入，隐藏后恢复进入前捕获值；Lightweight、Mini、EdgeHidden
  的对象、角色、Mini owner、generation 与几何必须逐项保持一致。

## 10. App Catalog、通知与横屏

- 设置与 SpringBoard 共用 `MFSmallWindowAppCatalog`，当前至少有微信、抖音、QQ；
- 旧 `SmallWindowTestBundleIdentifier` 与“设置页直接打开测试 App”入口已从设置 UI 删除；
  正式目标只来自 App Catalog 与系统 Launcher；
- 通知向下拖动打开小窗的合同保留，当前生产入口 hard-off；普通点击继续原生全屏；
- 横屏 panda orb 已进入生产编译链；方向路由确定时替代竖屏底角入口，支持展开/半隐藏、
  拖动贴边、位置持久化和同一 More 面板。路由不确定时 fail-closed；离线覆盖不能替代
  真机视觉、触摸、旋转切换与游戏内手势竞争验证。

## 11. schema 68 验收清单

1. 安装与重载后无 Safe Mode，不打开设置也能使用竖屏底角；
2. Home、微信、抖音、QQ 全屏内左右各连续触发，严格一笔且命中一致；
3. 主小窗顶边移动、双底角缩放、白条左右 Mini、下拉全屏、白条双击关闭成立；窗外点击
   穿透且不关闭；
4. Mini 实时不可操作，单击/换边/EdgeHidden/上推关闭成立，无双击全屏；
5. A/B 原子交换、四种新 App 准入结果成立，失败注入无半交换；
6. 主小窗下拉全屏后 Mounted 仍可见；
7. Base C 在 A/B 角色交换中不变；单独临时开启全屏缩回诊断后，四格矩阵和 Home 回退
   结果一致，完成后重新关闭；
8. 每 App 唯一 process/Scene/handle/任务卡/实时 owner并保持页面；
9. 关闭后二开至少五轮无需划后台，无黑/白壳和输入泄漏；
10. schema 68 current/history、统一日志和同步录屏能对齐每次角色、四层 typed
    稳定态与 owner commit；
11. Lightweight 不小于 `0.70`，Mini 固定 `0.34`；Mini 内容无法点击/滚动，
    但独立输入盾的单击与拖动动作完整可用；
12. 白条和 Mini/Edge 越过阈值后的小幅回撤不取消 sticky intent；失败注入
    只能恢复原稳定态或 fail-closed，不留半状态。
13. NC、CC、Lock 与 AppSwitcher 遮挡/恢复均保留原形态和几何；Switcher 可见期间小窗零像素、
    零输入，退出后同一 Presenter/host/Mini generation 原样恢复；左右底角菜单的固定 More
    锚点、App 圆弧与上到下顺序符合精确水平镜像。
14. 横屏 panda orb 的展开、拖动换边、贴边、More 面板和横竖屏往返不残留错误入口、
    错误位置或输入 owner。

## 12. 已废止需求

独立 Freeform、Lightweight → Freeform 中间态、Mini 双击全屏、Mini 自由移动、Mini
纵向回弹、泛化 LRU、全屏兄弟 FrozenHidden、旧彩色手势条均只属于历史，不再验收；
历史解释统一见同级 `MeiFlow_真机踩坑与技术优化.md`。
