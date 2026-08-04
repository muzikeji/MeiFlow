# MeiFlow（魅流）

作者：张小生

MeiFlow 是面向越狱 iPhone 的 Flyme 风格通知弹幕与真 App 小窗项目。最低部署版本为 iOS 14.0；当前端到端真机基线仍是 iPhone 15 Pro、iOS 17.1.1、Relaxin RootHide 和 Sileo。

详细设计和阶段状态：

- [项目架构](docs/ARCHITECTURE.md)
- [实施方案](docs/IMPLEMENTATION_PLAN.md)
- [魅族小窗需求基线](docs/SMALL_WINDOW_REQUIREMENTS.md)
- [小窗真实架构](docs/SMALL_WINDOW_ARCHITECTURE.md)
- [小窗模块说明](SmallWindow/README.md)

## 当前范围（0.4.1）

- 在 `SpringBoard` 的 `BBServer -publishBulletin:destinations:` 捕获 iOS 已投递通知；原始实现 `%orig` 始终优先。
- 观察微信、抖音、抖音极速版和 QQ；QQ 的当前版本 section ID 样本仍待真机验证。
- 通过有界内存 IPC 将通知送入当前前台 UIKit App，不创建共享消息文件。
- 只向现有横屏 host window 添加不可交互透明 `UIView`；不创建第二个 `UIWindow`，不修改游戏窗口 frame、根控制器或方向。
- 多条消息可并行跟随；支持 1 至 3 条弹道，速度改变时几何调度会预留防追尾距离。
- 字体来自 `preferredFontForTextStyle`，跟随设备当前系统字体与 Dynamic Type。
- 超长内容默认限制为 80 个组合字符和 host 宽度的 68%，保持单行并尾部省略。
- 运行日志不包含通知标题、联系人或正文；0.2.x SpringBoard 窗口、手工旋转、fixed-space 映射和拓扑日志已从编译路径删除。
- 已建立真 App 小窗的请求模型、状态协调器、Scene hosting 协议和应用会话连接器协议。
- SpringBoard 启动 3 秒后会运行一次有界只读能力探针，记录 Scene host 和 RunningBoard 相关类、selector 与 ABI 是否存在；它不实例化私有类，也不打开任何小窗。

目标应用 section ID：

- 微信：`com.tencent.xin`
- 抖音：`com.ss.iphone.ugc.Aweme`
- 抖音极速版：`com.ss.iphone.ugc.aweme.lite`
- QQ（候选、未验证）：`com.tencent.mqq`

## 设置页面

安装后在系统“设置”中进入“魅流 MeiFlow”。当前可配置：

| 配置 | 默认值 | 范围 |
| --- | --- | --- |
| 弹幕轨道数 | 1 条 | 1、2、3 条 |
| 滚动速度 | 正常 | 极慢、慢、正常、快、超快 |
| 内容颜色 | 纯白色 | 纯白色、彩虹渐变 |
| 弹幕高度 | 16% | 屏幕高度的 5% 至 70% |

彩虹模式会为每条消息随机选择起始色相，并按组合字符从左到右铺开一轮色相渐变。多弹道靠近底部安全区时会整体上移。

当前源码、类和函数统一使用 `MF` 前缀；Debian 包 ID、preferences domain 和 Mach service 使用 `com.xcode.meiflow`，libSandy profile 使用 `MeiFlow`。新包通过 `Provides/Conflicts/Replaces` 声明接管旧 `com.xcode.notificationbridge`，历史诊断文档中的旧名称不做伪造性重写。

## 构建与安装

项目位于含空格的 iCloud 路径，`build.sh` 会复制到无空格的临时目录后执行 Theos 构建，并把 deb 放回 `packages/`：

```sh
./build.sh
```

发布构建：

```sh
./build.sh FINALPACKAGE=1
```

构建目标为 `iphone:clang:latest:14.0`、`arm64e` 和 RootHide scheme。脚本需要新版 ldid：

```sh
brew install ldid-procursus
```

0.4.1 真机诊断包安装命令：

```sh
sudo dpkg -r com.xcode.notificationbridge 2>/dev/null || true
sudo dpkg -i /var/mobile/com.xcode.meiflow_0.4.1-1+debug_iphoneos-arm64e.deb
sudo sbreload
```

安装后 0.3.7 已验证的弹幕行为保持不变；0.4.1 只增加一次延迟小窗运行时能力日志，不会创建小窗 UI。

## 日志与验收

设备端 zsh 的 `log` 可能是 shell builtin，建议在 Mac 端通过 USB 查看不含正文的统一日志：

```sh
idevicesyslog -u <UDID> | grep --line-buffered '\[MeiFlow\]'
```

最低版本设置为 iOS 14.0 只表示编译目标和安装依赖允许 iOS 14 及以上；目前只在 iOS 17.1.1/arm64e/RootHide 完成端到端验证。iOS 14 至 16、其他越狱方案和其他 CPU 架构仍需逐版本构建与真机回归。

## 已知边界

- 普通 App 的 `UNUserNotificationCenter` 权限不能读取微信或抖音通知；MeiFlow 读取的是系统已经交给 BulletinBoard 的对象。
- 用户关闭通知预览时，系统对象可能只包含脱敏文本。
- `BulletinBoard`、Scene hosting 和 RunningBoard 都属于私有边界，小版本变化可能改变运行时类和方法。
- 当前弹幕不可点击；真 App Scene host、联系人头像条、会话切换和应用私有连接器仍未进入稳定运行链路。
- PreferenceBundle 已在 0.3.6 修复选择与保存；0.3.7 由 SpringBoard 读取配置快照并随既有 IPC 交给前台 renderer，避免沙盒 App 无法读取其他 preferences domain。
- 0.3.7 已在 iOS 17.1.1 王者荣耀中真机确认 `3 条 / 超快 / 彩虹 / 30%` 生效，三条突发消息分配至有效弹道且游戏进程未重启。
