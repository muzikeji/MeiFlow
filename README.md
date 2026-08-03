# NotificationBridge

面向 iPhone 15 Pro / iOS 17.1.1 / Relaxin RootHide 环境的 Flyme 风格通知与应用小窗插件。

详细设计和分阶段状态：

- [项目架构](docs/ARCHITECTURE.md)
- [实施方案](docs/IMPLEMENTATION_PLAN.md)

## 当前范围（0.3.4）

- 在 `SpringBoard` 捕获通知；在当前前台 UIKit App 中运行最小弹幕渲染客户端。
- Hook `BBServer -publishBulletin:destinations:`。
- 观察微信、抖音、抖音极速版和 QQ 已经投递给 iOS 的通知；QQ 尚未完成当前设备真机样本验证。
- 系统日志只输出 section ID、bulletin ID、IPC 序号、弹道和边界等运行诊断，不输出标题或正文。
- 将目标通知标准化为内部不可变事件，并进行有界去重和短时有序排队。
- 通过 3 秒短生命周期内存 IPC 把最多 40 条带序号事件交给前台 App，不创建共享消息文件。
- 只把不可交互透明 `UIView` 添加到前台 App 已有的横屏 host window；不创建第二个 `UIWindow`，不修改游戏窗口尺寸、根控制器或方向。
- 默认使用 3 条弹道和最早可进入 lane allocator；同一弹道后一条在前一条尾部保持 28pt 间距跟随。
- 字体通过 `preferredFontForTextStyle` 获取，跟随当前系统字体描述和 Dynamic Type。
- 超长内容默认限制为 80 个字符和屏幕宽度的 68%，保留单行尾部省略。
- 0.2.x SpringBoard 窗口、手工旋转、fixed-space 映射和拓扑日志已从运行代码删除。
- 不修改系统原通知，不在应用进程捕获通知，不上传通知内容。

目标应用的 section ID：

- 微信：`com.tencent.xin`
- 抖音：`com.ss.iphone.ugc.Aweme`
- 抖音极速版：`com.ss.iphone.ugc.aweme.lite`
- QQ（候选、未验证）：`com.tencent.mqq`

## 构建

当前 iCloud 工作区路径包含空格，而 Theos 不支持带空格的项目路径。使用构建脚本将源码临时复制到无空格目录进行编译，最终只把 deb 复制回项目：

```sh
./build.sh
```

发布构建：

```sh
./build.sh FINALPACKAGE=1
```

生成的 deb 位于 `packages/`。脚本默认使用同级目录下的 `theos-roothide/`，并要求当前 `PATH` 中存在新版 `ldid`。安装命令：

```sh
brew install ldid-procursus
```

脚本会拒绝工作区中旧版、仅支持简单 `-S` 参数的 ldid，避免生成 iOS 17/arm64e 无法注入的旧格式 CodeDirectory。`THEOS_PACKAGE_SCHEME=roothide` 会将包架构设置为 `iphoneos-arm64e`，用于 Relaxin 的 RootHide bootstrap。

## 设备验证

安装 deb 后重启 SpringBoard。设备端 zsh 的 `log` 可能是 shell builtin，RootHide 环境也未必提供 `/usr/bin/log`；建议在 Mac 端通过 USB 查看日志：

```sh
idevicesyslog -u <UDID> | grep --line-buffered '\[NotificationBridge\]'
```

诊断版还会尝试把加载状态和目标通知写入：

```text
/var/mobile/Library/NotificationBridge.log
```

分别让另一台设备给微信和抖音账号发送消息，确认统一日志出现对应 section ID 和连续序号。然后将目标设备切到横屏，验证三条弹道不重叠且透明 view 不会拦截当前应用的触摸。

## 弹幕配置键

当前尚未提供 PreferenceBundle UI，renderer 会从 `com.xcode.notificationbridge`
preferences domain 读取以下可选值：

| Key | 默认值 | 范围/可选值 |
| --- | --- | --- |
| `BarrageLaneCount` | `3` | `1...3` |
| `BarrageMaximumCharacters` | `80` | `20...160` |
| `BarrageMaximumWidthRatio` | `0.68` | `0.35...0.80` |
| `BarrageDisplayFormat` | `app-sender-message` | `app-sender-message` / `sender-message` / `message-only` |

## 已知边界

- 普通 App 的 `UNUserNotificationCenter` 权限只能管理本 App 的通知，不能读取微信或抖音的通知。
- 本插件读取的是 iOS 实际收到并交给系统展示的通知。如果用户关闭了通知预览，系统对象中可能只有脱敏文本。
- `BulletinBoard` 是私有框架，iOS 小版本可能改变方法签名。本地编译通过不等于已在 iOS 17.1.1 真机验证。
- 通知正文可能包含隐私信息。它仅在 SpringBoard 内存和前台 renderer 短暂存在，不写入持久诊断文件。
- 0.3.4 仍只有非交互横屏弹幕层；真 App 小窗、点击、联系人头像和会话切换尚未实现。
