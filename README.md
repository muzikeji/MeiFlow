# MeiFlow（魅流）

面向 **iOS 16.0–17.x / RootHide / arm64e** 的越狱插件（Theos；真机验证 17.1.1 与 16.0.2，各系统构建号的私有 ABI 清单见 `compat/`），在 SpringBoard 中把真实 App 以小窗形式托管，并为微信、QQ、抖音提供会话头像 Dock、通知下拉直达会话和横屏全屏通知弹幕。不是独立 App，不代发消息。

当前版本见 `control`（身份与统计见 [BASELINE](docs/BASELINE.md)）。

## 能力

| 能力 | 说明 |
| --- | --- |
| 真 App 小窗 | 轻量 / Mini / 贴边三种浮动角色各至多 1 个；竖屏底角手势、横屏小熊猫球、Launcher 快捷栏、通知下拉均可打开 |
| 全屏 ↔ 浮窗 | 全屏 App（竖屏或横屏）中从 Home 条区域斜划，卡片跟手连续缩成 Mini；轻量小窗白条下拉放大为系统全屏 |
| 会话 Dock | 微信 / QQ / 抖音轻量小窗旁显示会话头像；黑名单过滤、1 个固定项、其余按 App 原生顺序；点击由原 App 导航到会话 |
| 通知下拉开窗 | 下拉通知横幅即在小窗中打开对应 App，并尽量定位到具体会话 |
| 通知弹幕 | 微信 / QQ / 抖音 / 抖音极速版的通知在横屏全屏 App 中滚过；SpringBoard 合成单行文本，跟随系统“显示预览”，录屏 / 投屏时只显示应用名，连发自动合并；点按文字以小窗打开对应会话 |
| 相机 / 键盘 | 小窗 App 可继续使用相机；可选“下沉键盘”以全屏尺寸显示键盘 |
| 诊断 | 独立 root 服务按需采集全部系统日志并导出；详细日志默认关闭 |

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
| `Tweak.xm` | 唯一 `%ctor`：按进程分派各模块并做跨模块接线；hook 只转交给各模块（如 `BBServer` → `Barrage/MFBarrageSpringBoardPipeline`） |
| `Runtime/` | 全局 IPC、版本门槛、重置、键盘客户端、相机资格、外部 App 路由 |
| `SmallWindow/` | 小窗：Service / Core / Scene / Presentation / Geometry / Interaction |
| `QuickReply/` | 三平台会话清单、传输、Dock、通知身份 |
| `Barrage/` | 通知弹幕 |
| `prefs/` | 设置页 |
| `Diagnostics/` | 诊断服务 |
| `layout/` | 安装布局、libSandy profile、LaunchDaemon、dpkg 脚本 |
| `tests/`、`tools/`、`scripts/` | 离线测试、审查与打包辅助 |

## 文档

从 [docs/README.md](docs/README.md) 开始。最常用：[ARCHITECTURE](docs/ARCHITECTURE.md)、[BUSINESS-CONTRACTS](docs/BUSINESS-CONTRACTS.md)、[2026-10-19 审查](docs/AUDIT-2026-10-19-ARCHITECTURE-REVIEW.md)、[DEVELOPMENT](docs/DEVELOPMENT.md)。

## 维护命令

```sh
python3 tools/audit_current_architecture.py   # 编译集合与依赖闭包统计
python3 tools/audit_coupling.py               # 模块依赖边与重复代码窗口
python3 tools/audit_tests.py                  # 测试分层与未被 run.sh 调用的脚本
sh tests/run.sh                               # 离线测试（约 5–7 分钟）
python3 scripts/bump.py 1.0.1-002 '<组成>'     # 改 control 版本并刷新 BASELINE 的 source SHA（组成可省略）
sh build.sh FINALPACKAGE=1                    # 隔离目录构建并打包到 packages/
python3 tools/abi-probe/extract_contracts.py . tools/abi-probe   # 私有 ABI 合同抽取（探针与 compat/ 差异表，见 compat/README.md）
```

需要 `../theos-roothide`（或环境变量 `THEOS_ROOTHIDE`）与 `ldid-procursus`（`build.sh` 会检查）。
