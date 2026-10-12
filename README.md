# MeiFlow（魅流）

面向 **iOS 17.1.1 / RootHide / arm64e** 的越狱插件（Theos），在 SpringBoard 中把真实 App 以小窗形式托管，并为微信、QQ、抖音提供会话头像 Dock、通知下拉直达会话和全屏通知弹幕。不是独立 App，不代发消息。

当前包：`0.8.8-353`（工作树源码与该包 source SHA 一致，见 [BASELINE](docs/BASELINE.md)）。

## 能力

| 能力 | 说明 |
| --- | --- |
| 真 App 小窗 | 轻量 / Mini / 贴边三种浮动角色各至多 1 个；竖屏底角手势、横屏小熊猫球、全屏斜划缩 Mini、通知下拉均可打开；支持与系统全屏互相交接 |
| 会话 Dock | 微信 / QQ / 抖音轻量小窗旁显示会话头像；黑名单过滤、1 个固定项、其余按 App 原生顺序；点击由原 App 导航到会话 |
| 通知下拉开窗 | 下拉通知横幅即在小窗中打开对应 App，并尽量定位到具体会话 |
| 通知弹幕 | 微信 / QQ / 抖音 / 抖音极速版的通知在全屏横屏 App 中以弹幕滚过 |
| 相机 / 键盘 | 小窗 App 可继续使用相机；可选“下沉键盘”以全屏尺寸显示键盘 |
| 诊断 | 独立 root 服务按需采集全部系统日志并导出 |

## 交付物

| 产物 | 运行位置 |
| --- | --- |
| `MeiFlow.dylib` | SpringBoard、所有 UIKit 进程、设置 App、QQ / 微信通知扩展 |
| `MeiFlowCamera.dylib` | `mediaserverd` |
| `MeiFlowPrefs.bundle` | 设置 App |
| `meiflow-diagnostics` | LaunchDaemon（root） |

## 目录

| 目录 | 职责 |
| --- | --- |
| `Tweak.xm` | 唯一 `%ctor`：按进程分派各模块 |
| `Runtime/` | 全局 IPC、版本门槛、重置、键盘客户端、相机资格、外部 App 路由 |
| `SmallWindow/` | 小窗：Service / Core / Scene / Presentation / Geometry / Interaction |
| `QuickReply/` | 三平台会话清单、传输、Dock、通知身份 |
| `Barrage/` | 通知弹幕 |
| `prefs/` | 设置页 |
| `Diagnostics/` | 诊断服务 |
| `layout/` | 安装布局、libSandy profile、LaunchDaemon、dpkg 脚本 |
| `tests/`、`tools/`、`scripts/` | 离线测试、审查与打包辅助 |

## 文档

从 [docs/README.md](docs/README.md) 开始。最常用：[ARCHITECTURE](docs/ARCHITECTURE.md)、[BUSINESS-CONTRACTS](docs/BUSINESS-CONTRACTS.md)、[2026-10-12 审查](docs/AUDIT-2026-10-12-CODE-REVIEW.md)、[DEVELOPMENT](docs/DEVELOPMENT.md)。

## 维护命令

```sh
python3 tools/audit_current_architecture.py   # 编译集合与依赖闭包统计
sh tests/run.sh                               # 离线测试
sh build.sh FINALPACKAGE=1                    # 隔离目录构建并打包到 packages/
```

需要 `../theos-roothide` 与 `ldid-procursus`（`build.sh` 会检查）。
