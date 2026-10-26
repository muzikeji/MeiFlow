# MeiFlow（魅流）

面向 **iOS 16.0–17.x / RootHide（含 Dopamine RootHide）/ arm64e** 的越狱插件（Theos），在 SpringBoard 中把真实 App 以小窗形式托管，并为微信、QQ、抖音提供会话头像 Dock、通知下拉直达会话和横屏全屏通知弹幕。不是独立 App，不代发消息。

真机验证：iPhone 15 Pro iOS 17.1.1（21B91）与 iPhone 14 Pro iOS 16.0.2（20A380）。每个支持的系统构建号都有私有 ABI 清单与差异表（`compat/`），差异处按方法合同分代、运行时选择，一个包同时覆盖两代系统。

当前版本见 `control`（身份与统计见 [BASELINE](docs/BASELINE.md)）。安装包通过越狱源发布：`https://27445688.github.io/MeiFlow-repo/`（仓库 `27445688/MeiFlow-repo`，只有 deb 与索引）。

## 安装

1. 设备：iOS 16.0–17.x，RootHide 或 Dopamine RootHide 越狱，arm64e（iPhone XS / XR 及之后的机型）。依赖 `mobilesubstrate`（ElleKit 提供）、`com.opa334.libsandy`、`preferenceloader`。
2. Sileo / Zebra → 源 → 添加 `https://27445688.github.io/MeiFlow-repo/`，搜索 MeiFlow 安装后注销；以后的更新会出现在“更新”里。
3. 设置 → 魅流 MeiFlow 里开关各项能力；诊断日志默认关闭。
4. 如果某个 App 打不开小窗：先确认该 App 没有被 RootHide 的 App 黑名单或 Choicy 排除在插件注入之外（竖屏 App 的冷启动小窗需要 MeiFlow 在该 App 内的客户端）。

## 交流

| 微信群 | QQ 群 |
| --- | --- |
| <img src="docs/community/wechat-group.png" alt="MeiFlow 微信群二维码" width="240"> | <img src="docs/community/qq-group.jpg" alt="MeiFlow QQ 群二维码" width="240"> |
| 群聊：MeiFlow 小窗优化（二维码 7 天有效，过期后在群内或 Issue 里索取新码） | 群号：1126270914（长期有效） |

问题反馈请附：系统版本与构建号、越狱类型、MeiFlow 版本（设置页脚）、复现步骤；设备上的记录文件 `com.xcode.meiflow.production-history.plist` 能说明每次开窗在哪一步停下。

## 赞赏

MeiFlow 免费提供，源码公开。两台真机、两代系统的适配与每一轮排查都是业余时间完成的；如果它帮到了你，愿意的话可以请作者喝杯咖啡。赞赏完全自愿，不影响任何功能，也不换取优先支持。

<img src="docs/community/wechat-pay.jpg" alt="微信支付赞赏码" width="240">

微信扫码即可；群里打个招呼会更开心。

## 能力

| 能力 | 说明 |
| --- | --- |
| 真 App 小窗 | 轻量 / Mini / 贴边三种浮动角色各至多 1 个；竖屏底角手势、横屏小熊猫球、Launcher 快捷栏、通知下拉均可打开 |
| 全屏 ↔ 浮窗 | 全屏 App（竖屏或横屏）中从 Home 条区域斜划，卡片跟手连续缩成 Mini；轻量小窗白条下拉放大为系统全屏；白条双击关闭，开启“双击窗外关闭小窗”后窗外快速点两下也关闭 |
| 会话 Dock | 微信 / QQ / 抖音轻量小窗旁显示会话头像；黑名单过滤、1 个固定项、其余按 App 原生顺序；点击由原 App 导航到会话 |
| 通知下拉开窗 | 下拉通知横幅即在小窗中打开对应 App，并尽量定位到具体会话 |
| 通知弹幕 | 微信 / QQ / 抖音 / 抖音极速版的通知在横屏全屏 App 中滚过；SpringBoard 合成单行文本，跟随系统“显示预览”，录屏 / 投屏时只显示应用名，连发自动合并；点按文字以小窗打开对应会话 |
| 相机 / 键盘 | 小窗 App 可继续使用相机；可选“悬浮键盘”以全屏尺寸显示键盘 |
| 诊断 | 独立 root 服务按需采集全部系统日志并导出；详细日志默认关闭 |
| 使用说明 | 装机后第一次打开设置自动弹出的翻页卡片（8 页，含每个开关的作用），设置页顶部“使用说明”随时重开 |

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
| `Runtime/` | 全局 IPC、版本门槛、重置、键盘客户端、相机资格、外部 App 路由、偏好读写、锁屏观察、私有 ABI 共用物 |
| `SmallWindow/` | 小窗：Service / Core / Scene / Presentation / Geometry / Interaction / System |
| `QuickReply/` | 三平台会话清单、传输、Dock、通知身份（按进程分 Shared / SpringBoard / WeChat / App / Extension） |
| `Notification/` | 通知下拉与弹幕点按到小窗的入口、会话查找、横幅收起 |
| `Barrage/` | 通知弹幕 |
| `prefs/` | 设置页 |
| `Diagnostics/` | 诊断服务 |
| `layout/` | 安装布局、libSandy profile、LaunchDaemon、dpkg 脚本 |
| `tests/`、`tools/`、`scripts/` | 离线测试、审查与打包辅助 |

## 文档

从 [docs/README.md](docs/README.md) 开始。最常用：[ARCHITECTURE](docs/ARCHITECTURE.md)、[BUSINESS-CONTRACTS](docs/BUSINESS-CONTRACTS.md)、[2026-10-21 审查](docs/AUDIT-2026-10-21-ARCHITECTURE-REVIEW.md)、[DEVELOPMENT](docs/DEVELOPMENT.md)。

## 维护命令

```sh
python3 tools/audit_current_architecture.py   # 编译集合与依赖闭包统计
python3 tools/audit_coupling.py               # 模块依赖边与重复代码窗口
python3 tools/audit_tests.py                  # 测试分层与未被 run.sh 调用的脚本
sh tests/run.sh                               # 离线测试（约 5–7 分钟）
python3 scripts/bump.py 1.0.2-005 '<组成>'     # 改 control 版本并刷新 BASELINE 的 source SHA（组成可省略）
sh build.sh FINALPACKAGE=1                    # 隔离目录构建并打包到 packages/
python3 scripts/make_repo.py <MeiFlow-repo 检出目录> packages/com.xcode.meiflow_<版本>_iphoneos-arm64e.deb   # 生成越狱源索引（Packages / Release），再 push 该仓库
python3 tools/abi-probe/extract_contracts.py . tools/abi-probe   # 私有 ABI 合同抽取（探针与 compat/ 差异表，见 compat/README.md）
```

需要 `../theos-roothide`（或环境变量 `THEOS_ROOTHIDE`）与 `ldid-procursus`（`build.sh` 会检查）。

## 接入新的系统版本

只读探针 `tools/abi-probe` 在目标设备的 SpringBoard 里核对源码引用的全部私有类、选择子、类型编码与 ivar，并扫描每个选择子的实现类；`tools/abi-probe/diff_reports.py` 生成与基线（21B91）的差异表。按差异表把每处不同的合同分代（有哪一代就走哪一代，都没有则拒绝并记录），两台真机各做一轮验收。步骤与记录见 [compat/README.md](compat/README.md) 与 [DEVELOPMENT](docs/DEVELOPMENT.md) 的 1.0.2 各行。

## 许可

本仓库采用自定义的 [MeiFlow 源码许可 1.0](LICENSE)（不是 OSI 开源许可证）：

- **允许**：在 GitHub 上查看与 Fork；个人、非商业目的的学习、修改、本地构建与在自己设备上安装；在自己的 GitHub Fork 中保存修改（保留许可与版权声明，并标注为非官方修改版）。
- **禁止**：任何商业用途；在 GitHub 之外的任何平台、软件源、群组或网盘二次分发源码或二进制（含 `.deb`）；去除版权与许可声明；以 MeiFlow / 魅流名义发布修改版。

超出以上范围的使用须事先取得作者书面授权。版权所有 (c) 2026 张小生。
