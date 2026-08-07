# Flyme 小窗官方原型证据与 MeiFlow 设计映射

更新时间：2026-08-04

本文只使用魅族官方页面和官方图片作为 UI/交互事实来源。第三方评测只用于辅助理解，
不作为精确视觉参数。MeiFlow 不复制魅族资源；源码中只保留官方链接和观察结论。

## 一、官方资料

- [Flyme 7 官方页面](https://www.flyme.com/flyme7/)
- [Flyme 8 官方页面](https://www.flyme.com/flyme8/index.html)
- [Flyme 8 小窗模式 2.0 设计历程](https://mwx-page.meizu.com/xiaochuangmoshi02.html)
- [Flyme 9 小窗模式 3.0](https://mwx-page.meizu.com/xiaocmoshi3.html)

## 二、Flyme 8：入口与通知气泡

### 1. 触发顺序

魅族官方设计历程明确放弃“先打开空小窗、再选择 App”，最终采用：

```text
屏幕侧边滑动触发 -> 在扇形菜单选择 App -> 打开对应 App 小窗
```

官方原型图：
[触发、选择、开启](https://cimg-mwx-res.meizu.com/page/20191014/1571022104503203.png)；
[扇形菜单比较](https://cimg-mwx-res.meizu.com/page/20191014/1571022136570152.png)。

MeiFlow 映射：边缘入口后置到 Scene host、触摸和清理通过之后；首版设置测试按钮直接
生成 `MFSmallWindowRequestSourceSettingsTest`，不提前实现全局手势。

### 2. 通知联系人气泡

官方设计说明：联系人头像代表未读通知，位于小窗下方；正式逻辑只显示当前小窗 App
的联系人，避免其他 App 气泡干扰。

官方原型图：
[多通知痛点](https://cimg-mwx-res.meizu.com/page/20191014/1571022209840843.png)；
[当前 App 联系人气泡](https://cimg-mwx-res.meizu.com/page/20191014/1571022235152426.png)。

从原型图可以确认的布局：

- 小窗内容保留 App 自己的输入区；
- 头像条由小窗外壳绘制，位于内容卡片下方；
- 最左侧是展开/全屏类控制；
- 联系人使用圆形头像、水平排列；
- 原型展示 7 个头像，不代表程序硬上限。

MeiFlow 决定：首屏最多 5 个联系人，更多进入溢出列表；只显示当前小窗 App 的联系人。

### 3. 跨 App 气泡属于后续探索

[带来源 App 角标的跨 App 气泡](https://cimg-mwx-res.meizu.com/page/20191014/1571022260978962.png)
在魅族官方文章中被描述为未来探索，并指出仍有干扰和数量过多问题。

因此 MeiFlow 首版不在微信小窗下显示 QQ/抖音联系人，也不点击头像直接替换整个 App
Scene。跨 App 切换以后由独立的 App 小窗选择器解决。

## 三、Flyme 9：外壳与窗口状态

### 1. 主小窗外观

[Flyme 8 与 Flyme 9 外观对比](https://cimg-mwx-res.meizu.com/page/20210402/1617342761126385.jpg)
显示 Flyme 9 的小窗更加整体和平衡：真实 App 内容被裁成圆角卡片，没有传统桌面窗口
标题栏；联系人气泡仍在内容卡片下方；底部有短横条作为状态控制提示。

MeiFlow 首版外壳：

- 不增加仿 macOS 标题栏；
- Scene 内容卡片圆角裁剪；
- 阴影属于 shell，不修改 host view 的 App 内容；
- 底部控制条与联系人条属于 SpringBoard shell；
- 具体圆角、阴影、宽高比先按设备比例生成，再由真机截图校准。

### 2. 横屏轻量打开

[横屏轻量打开](https://cimg-mwx-res.meizu.com/page/20210402/1617342819278252.jpg)
确认在横屏视频/分享场景中保持横屏背景并打开竖向内容小窗，不强制整个设备切回竖屏。

MeiFlow 映射：shell 使用当前前台 Scene 的 coordinate space；目标 App 内容方向由目标 Scene
和 adapter 管理，禁止重新使用弹幕阶段失败过的固定竖屏坐标加手工 ±90° 旋转。

### 3. 悬浮与多任务

[悬浮小窗示例](https://cimg-mwx-res.meizu.com/page/20210402/1617342876806469.jpg)
显示小型实时 App 画面可以覆盖在另一个 App 上方。

MeiFlow 状态映射：

```text
interactive -> minimized/floating -> interactive
interactive -> fullscreen -> interactive
```

“悬浮”不是截图缩略图，而是同一 hosted Scene 的缩放外壳状态。

### 4. 长按尺寸与静音

[长按悬浮小窗](https://cimg-mwx-res.meizu.com/page/20210402/1617342892413082.jpg)
确认长按可提供窗口尺寸和静音控制。

MeiFlow 分期：尺寸预设进入 shell；静音涉及目标 App 音频会话/媒体控制，不纳入 Scene host
首版，防止把 UI 验证与媒体策略耦合。

### 5. 贴边隐藏

[拖出屏幕贴边隐藏](https://cimg-mwx-res.meizu.com/page/20210402/1617342908970830.jpg)
确认悬浮小窗拖到左右屏幕外后保留窄把手，并维持 App 运行/声音。

MeiFlow 状态机新增设计语义 `edgeHidden`，实现时可作为 minimized 的子状态或独立状态；
必须在关闭时和锁屏时清理，不允许留下不可见 assertion。

## 四、实现阶段中的视觉优先级

1. P0：真实 Scene 画面、正确裁剪、前后台 App 均不变形。
2. P0：触摸、滚动、键盘、旋转与释放。
3. P1：圆角卡片、阴影、底部短横条、拖动与尺寸切换。
4. P1：当前 App 联系人头像条、选中态、未读态和溢出列表。
5. P2：扇形边缘 App 选择器、贴边隐藏和全屏转场。
6. P3：跨 App 气泡、静音等探索能力，单独评审后再决定。
