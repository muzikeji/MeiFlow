# Flyme 小窗证据与 MeiFlow 设计映射

更新时间：2026-08-08

本文记录证据来源和产品映射，不自行定义手势。发生冲突时以
[`FLYME_INTERACTION_CONTRACT.md`](./FLYME_INTERACTION_CONTRACT.md) 为唯一当前合同。
不同 Flyme 世代的交互不能拼成一套“官方原样”后再反向覆盖已冻结的目标版本。
**当前基线是“Flyme 12.4 小窗模式 5.0 presentation + Flyme 9 小窗 3.0 底角弧形
Launcher”**。两个世代职责明确：3.0 只定义单笔选 App 的竖屏入口并提供 EdgeHidden
历史证据，5.0 资料提供打开后窗口、白条、缩放和 Mini 的行为来源；资料中的
Lightweight / Freeform 名称在 MeiFlow 当前产品里合并为唯一 `Interactive` 主小窗，
不再映射成两个运行状态。

## 一、资料来源与用途

### 魅族官方

- [Flyme 8 官方页面](https://www.flyme.com/flyme8/index.html)：任意界面从屏幕边缘
  主动呼出 App 小窗、平行小窗和通知联系人气泡；
- [Flyme 8 小窗模式 2.0 设计历程](https://mwx-page.meizu.com/xiaochuangmoshi02.html)：
  “先选 App、再打开小窗”的边缘菜单演进；
- [Flyme 9 小窗模式 3.0](https://mwx-page.meizu.com/xiaocmoshi3.html)：当前竖屏
  底角弧形单笔选 App 入口，以及 Mini 贴边隐藏的历史形态；不用于覆盖 5.0 presentation；
- [魅族 20 PRO / Flyme 10 小窗模式 4.0](https://www.meizu.com/20pro/summary)：
  新世代自由缩放与手势跟随；
- [魅族 22 官方页面](https://m.meizu.com/22/summary)：当前硬件世代的小窗展示形态。

### 当前版本更新资料

- [Flyme 12.4 小窗模式 5.0 更新说明](https://www.ithome.com/0/896/224.htm)：
  Lightweight 底部白色指示条轻微上推进入 Freeform、下滑进入 Fullscreen；Freeform
  顶部操控条移动、底部白色指示条调整大小；Mini 与 Lightweight/Freeform 可切换；
  底角菜单最多容纳多个 App；
- [Flyme AIOS 2 发布信息](https://m.ithome.com/html/883061.htm)：小窗模式 5.0 所在的
  当前系统世代背景。

更新资料用于确认 Flyme 12.4 小窗模式 5.0 的状态与动作；没有逐帧公开证据的尺寸、
阈值、动画时长和透明度仍标记为待真机校准，不从宣传语猜参数。

### 横屏熊猫参考

- [旧版 Flyme 游戏助手评测](https://best.pconline.com.cn/yuanchuang/6983469.html)：
  横屏游戏内小熊猫悬浮入口的历史实机形态。

小熊猫不是 Flyme 12.4 小窗模式 5.0 竖屏底角菜单的同一份官方规范。MeiFlow 明确把它作为横屏入口
复用同一个 AppPicker，以避免横屏底角与 Home/游戏操作竞争；图形资产使用重新绘制的
透明素材，不直接复制魅族截图。

## 二、证据可以确认什么

| 证据 | 可以确认 | 不能据此确认 |
| --- | --- | --- |
| Flyme 8 官方 | App 小窗可在当前界面全局呼出；入口先选择 App | iOS 的具体系统手势半径和 assertion ABI |
| Flyme 9 官方资料 | 底角菜单为同一笔手势内的弧形选 App；Mini 可向物理边缘形成 EdgeHidden | 5.0 白条阈值、iOS 任务保留及私有 owner 实现 |
| Flyme 12.4 更新 | Lightweight 白色指示条轻微上滑→Freeform、下滑→Fullscreen；Freeform 顶部操控条移动、底部白条缩放；Mini 可切换 | 白条左右区域选择上角、精确阈值/alpha、Android 任务保留方式 |
| 魅族 22 图片 | 当前世代圆角窗口与自由窗视觉方向 | 精确圆角、阴影、宽高、动画曲线 |
| 旧游戏助手 | 横屏熊猫悬浮入口的形态和使用场景 | 它属于当前小窗 5.0 官方入口体系 |
| TrollOpen 本机证据 | iOS Scene/Presenter/手势注册/任务桥机制 | MeiFlow 的 Flyme UI 与产品手势 |

## 三、竖屏 Launcher 映射

Flyme 8 的设计历程确认最终路径不是“先打开空壳再选 App”，而是：

```text
屏幕底角连续斜滑
  -> 同一滑动中显示快捷 App 和更多按钮
  -> 松手命中 App
  -> 打开该 App 的真实小窗
```

历史：MeiFlow 0.8.1 Launcher 映射：

- 左右底角只在竖屏启用；
- App 使用系统真实图标和圆角矩形，不采用 TrollOpen 绿色圆底；
- 最靠物理角固定为蓝色 `…`；
- `…` 与 App 沿真实圆弧排列，左右镜像，禁止固定 43° 单射线；
- 严格一笔：按下、沿弧选中、在图标上松手提交；未命中立即取消且不能二次点击；
- `…` 打开白色圆角“更多应用”面板；
- 普通点击 App 本次临时打开，不要求先加入快捷菜单；
- 设置页与面板管理共同读写 `MFSmallWindowAppCatalog`；
- 触发 geometry、图标 frame 和高亮 frame 必须一致，取消时完整复位系统手势。

schema 66 对这份映射作工程收紧：底角菜单不再沿无界斜竖链排布，而是使用左右镜像的
真实圆弧，蓝色 `…` 在近角端，视觉/磁吸/提交 frame 同源；手势 assertion
的 watchdog 只负责丢失终止事件，合法 `Began/Changed` 持续刷新活动时间；打开请求进入
Provider 前，frontmost 和 handles 必须分别通过 app/home-nil/unresolved 与 enumerable/
getter-success-nil/unavailable 三态分类，精确 ABI、无异常 `nil` 还要经过有界复核。
这三项是 MeiFlow 在 iOS 上对 Flyme 交互的安全实现合同，不冒充魅族公开的内部参数。

当前 Launcher 采用 Flyme 9 小窗 3.0 的底角弧形单笔入口语义，但 `…` 面板、具体图标
大小、弧形半径、iOS 命中扩展和 assertion 仍是 MeiFlow 的实现参数，必须真机校准，
不能冒充魅族公开的内部常量。

当前方向合同已由对照图冻结：右底角 More 在近左低位、快捷 App 向右上展开；左底角
为精确镜像，More 在近右低位、快捷 App 向左上展开。

## 四、横屏 Launcher 映射

MeiFlow 将入口按方向完全互斥：

```text
竖屏：左右底角
横屏：贴边小熊猫
```

熊猫球默认半藏贴边并约 50% 透明；第一次点击只完整展开，第二次才打开与竖屏 `…`
相同的 AppPicker。它支持自由拖动、换边和归一化位置持久化。横屏判定来自前台 App
活动 Scene 与 host bounds，信号未知时关闭入口。旋转时必须原子切换，不能出现底角和熊猫同时可触摸，也不能把旧竖屏 `MF`
方块状态球继续当作正式入口。

这是 MeiFlow 的产品组合，不伪装成魅族官方“小窗 5.0 横屏必须使用熊猫球”的结论。

## 五、Flyme 12.4 小窗模式 5.0 展示状态映射

本节只保留 Flyme 来源资料本身的状态名与动作证据，不是 MeiFlow 当前运行状态机。
MeiFlow 已将 Lightweight/Freeform 合并为唯一 Interactive，并以中央白条双击关闭、窗外
点击穿透取代下述来源资料中的窗外关闭动作；当前产品裁决只看交互合同。

### 1. Lightweight

- App 首次稳定 reveal 后进入；
- 窗外首次点击关闭并消费触摸；
- 底部中央短白色指示条轻微向上进入 Freeform；
- 同一白色指示条向下把同一 Scene 交给 Workspace 全屏。

### 2. Freeform

- 顶部操控条移动窗口；
- 底部白色指示条等比调节大小；
- App 内容区保持真实点击、滚动、输入和键盘；
- 窗外触摸可操作下层全屏 App；
- 底部白条继续向上越过阈值并产生一次触觉反馈后进入 Mini，回退到阈值内取消；
- 顶部操控条 `…` 显式提供全屏、Mini、关闭。

### 3. Mini

- 单击恢复 Freeform，双击同 Scene 全屏；
- 屏幕内自由拖动；
- 横向越过左/右物理边缘进入 EdgeHidden；
- 纵向越过上/下物理边缘回弹到合法 Mini 范围，不关闭。

### 4. EdgeHidden

- App 内容完全隐藏，不把内容裁切成边缘露出；
- 左右边缘显示独立的半透明灰色竖胶囊，内部只有浅色竖线；
- 点击胶囊或向内拖只回 Mini；
- MeiFlow 仍要求同一个 process/Scene/handle，不通过截图建立第二任务；这是 iOS
  产品与 owner 合同，不是由 Android/Flyme 宣传资料证明的任务实现细节。

### 5. 公开资料尚未证明的细节

- 底部白色指示条的左/右区域是否分别选择左上/右上 Mini；
- 白条、Mini 退出屏幕和 EdgeHidden 恢复的精确距离、速度与动画曲线；
- EdgeHidden 胶囊的精确 alpha，包含“约 50%”在内的数值都只能作为视觉调校候选；
- Flyme/Android 关闭或贴边后如何保留系统任务，不能直接推出 iOS process/Scene 合同。

## 六、旧交互如何处理

0.7.50–0.7.65 曾按用户早期描述实现：整条顶部移动、拖到上角最小化、左右下角
对角缩放、底边上滑关闭/下滑全屏、竖屏 MF 状态球。它们对于定位命中区、触摸竞争、
Scene owner 和关闭后二开问题仍有历史价值，但用户已经明确要求放弃旧指定交互，当前
不再作为验收合同。

旧 `interactive -> minimized -> edgeHidden` 也必须改读为历史术语；当前状态名统一是：

```text
Opening -> Lightweight -> Freeform -> Mini -> EdgeHidden
                         \-> WorkspaceFull
```

系统层允许最多两个不同 App 的 floating session，但最多一个处于 Lightweight/Freeform；
第二个必须是 Mini/EdgeHidden/Frozen。第三个 App 先对最久未聚焦会话执行 keepalive close，
成功后才可复用 slot。每个 App 内仍严格保持唯一 process/Scene/handle 与唯一实时 owner。

## 七、联系人气泡的后续边界

Flyme 8 官方素材证明当前 App 的联系人头像可以位于真实聊天内容下方，且小窗仍保留
App 自身输入区。但宣传图中头像数量不能直接解释成硬上限。MeiFlow 后续设计为首屏最多
5 个、其余进入溢出列表，只显示当前小窗 App 的会话；这是 MeiFlow 产品决定，不冒充
Flyme 内部限制。

跨 App 会话气泡、静音和媒体控制保持独立阶段。缺少稳定会话 ID/导航能力时只提供通用
App 小窗，不根据通知标题猜聊天数据库键。

## 八、实现与视觉优先级

1. P0：每 App 唯一 process/Scene/handle、唯一 live Surface owner、真实内容可交互；
2. P0：竖屏底角与横屏熊猫互斥、取消复位和普通系统手势无回归；
3. P0：Lightweight / Freeform / Mini / EdgeHidden 状态与输入优先级正确；
4. P0：Lightweight/Freeform 白色指示条可见且动作正确；EdgeHidden 独立胶囊可见、
   App 内容完全隐藏并可逐级恢复；
5. P1：系统 App 图标、蓝色 `…`、白色 AppPicker、圆角和阴影真机校准；
6. P1：两个 floating slot、单大窗/LRU、系统多任务、关闭后二开、旋转和键盘完整回归；
7. P2：当前 App 联系人气泡、会话 connector 和溢出列表；
8. P3：跨 App 气泡、静音和媒体控制，单独评审后再实现。
