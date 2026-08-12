# Flyme 交互证据与 MeiFlow 当前映射

更新时间：2026-08-12
当前源码发行版：`0.8.8 / build 808 / schema 68`

本文只说明公开资料可以支持哪些产品意图，以及这些意图在当前 MeiFlow 中如何落地。
实际状态、手势和验收仍以
[`FLYME_INTERACTION_CONTRACT.md`](./FLYME_INTERACTION_CONTRACT.md)、当前源码和有效配置为准。

## 1. 资料边界

- [Flyme 8 官方页面](https://www.flyme.com/flyme8/index.html)：支持在当前界面选择 App
  并打开小窗，以及联系人头像类交互的视觉方向。
- [Flyme 8 小窗模式 2.0 设计历程](https://mwx-page.meizu.com/xiaochuangmoshi02.html)：
  支持“先选 App、再打开小窗”的入口意图。
- [Flyme 9 小窗模式 3.0](https://mwx-page.meizu.com/xiaocmoshi3.html)：支持底角弧形一笔
  选择和 Mini 贴边隐藏的产品方向。
- [Flyme 12.4 小窗模式 5.0 更新说明](https://www.ithome.com/0/896/224.htm)：支持白条、
  移动、缩放和 Mini 等视觉/动作来源。
- [旧版 Flyme 游戏助手评测](https://best.pconline.com.cn/yuanchuang/6983469.html)：只支持
  “横屏游戏内存在熊猫悬浮入口”的历史外观证据。

公开资料不能证明 iOS 的 Scene、Presenter、Surface owner、任务保留、系统手势 ABI、
精确尺寸、阈值、动画或输入路由。Android/Flyme 的状态名也不能直接成为 MeiFlow 状态机。

## 2. 当前产品映射

| 产品面 | MeiFlow 0.8.8 当前映射 | 证据边界 |
| --- | --- | --- |
| 竖屏入口 | 左右底角真实圆弧一笔菜单；More 为弧内独立节点；左右精确镜像 | 生产接线、离线几何覆盖；真机触摸待验证 |
| 横屏入口 | panda orb 与竖屏底角互斥；半隐藏/展开、拖动贴边、位置持久化、共享 More 面板 | 生产接线、离线策略覆盖；真机旋转和游戏冲突待验证 |
| 主小窗 | 唯一 `Interactive`；顶部移动、双底角等比缩放、中央白条上推 Mini/下拉全屏/双击关闭 | 当前产品合同，不沿用 Flyme 的多个主窗状态名 |
| Mini | 唯一 `Mounted` 槽；实时画面、App 内容禁触、单击主窗、换边、EdgeHidden、上推关闭 | 不支持双击全屏、自由停放或内容交互 |
| EdgeHidden | App 内容完全隐藏，只显示独立边缘胶囊；点击/向内拖只恢复 Mini | 精确视觉参数待真机标定 |
| More/App Catalog | App 与 Function 共用最多五个 typed 快捷槽；动态枚举可启动 App | MeiFlow 自有产品合同，不冒充 Flyme 内部限制 |
| Quick Session Dock | 当前只接微信值快照和受限 list-root native push | Flyme 联系人视觉不能证明微信私有导航、稳定身份或消息读取 |

`Interactive`、`Mounted`、`WorkspaceFull` 和 `SurfaceLease` 是 MeiFlow 为 iOS owner
安全建立的合同，不是对 Flyme 内部实现的推断。

## 3. 不得外推的方向

- 不把 Flyme 来源中的 `Lightweight`、`Freeform` 等名称拆成 MeiFlow 新状态。
- 不恢复 Mini 双击全屏、自由移动、第三 App LRU 或全屏兄弟 `FrozenHidden`。
- 不从宣传图推断联系人数量、稳定会话 ID、消息正文、未读数或跨 App 会话能力。
- 不从最终视觉效果推断同一 process/Scene/handle 或实时 Surface owner 已成立。
- 不复制第三方 UI、私有调用序列或运行时依赖；系统 ABI 必须由当前目标环境单独验证。

历史试错、被否定方向和真机证据统一保留在项目同级
`MeiFlow_真机踩坑与技术优化.md`，不得重新升级为当前开发入口。
