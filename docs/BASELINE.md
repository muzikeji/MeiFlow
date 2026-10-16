# MeiFlow 当前基线

更新：2026-10-16。只记录可复算的身份与统计；架构见 [ARCHITECTURE](ARCHITECTURE.md)，问题见 [2026-10-16 审查](AUDIT-2026-10-16-CODE-REVIEW.md)。

## 身份

| 项目 | 值 | 复算方式 |
| --- | --- | --- |
| control 版本 | `0.8.8-436` | `control` |
| 组成 | `7f9e8e8`（391）→ `7a76856`（392–402）→ `46a3019`（403）→ `fcbf91c`（404）→ 审查后逐项修复（405–411）→ 设备排查修复（412–416）→ 横屏悬浮球自定义图标（417–418）→ 更多面板索引与功能小窗（419–420）→ 功能快捷操作请求加固（421）→ 诊断日志收口（422）→ 抖音弹幕定位会话与提示居中（423）→ 通知 → 会话查找收口（424）→ 抖音会话假名化（425）→ 抖音冷启动完整 Dock（426）→ 弹幕高度滑块整数显示（427）→ 接口取证日志收口（428）→ 删除明文会话 Store 与按句柄偏好（429）→ 抖音黑名单预览（430）→ App 端开关快照与取证门控（431）→ App 内键盘 hook 与弹幕客户端按开关安装（432）→ 取证与逐次状态日志收口（433） → QQ / 抖音共享 live 发布（434） → 假名密钥统一（435） → 通知身份信封与能力表统一（436，见 DEVELOPMENT） | `git log --oneline` |
| `MFVersion.h` | report schema `68` | 只剩报告 schema；报告与诊断里的 `packageVersion` 一律是生成的包版本（410 起） |
| 支持环境 | iOS 17.1.1 / RootHide / arm64e | `Runtime/MFRuntimeSupport.m`、`control` |
| 当前 source SHA-256 | `0c9a3c4c73a85ced869213a0d1878442d7eac08716ddb8e4ae91cbd904f5923b`（480 个文件） | `scripts/generate_build_identity.py` 的同一算法（不含 `docs/`、`tests/`） |
| 404 source SHA-256（对照） | `9c2880a4b1912fa6dfe4a3f19cb7806197e859133f7a97ac0a2a868ada2ec500`（456 个文件） | 同上 |
| 403 source SHA-256（对照） | `71e4d3b004bcfebb9617b29beb487abbb1af0c0abe3d3bec5e689fe92455c721`（454 个文件） | 同上 |
| 391 source SHA-256（对照） | `ffbfe0899c1b8c8abfffee9ee6d30a844a4a1a75ea7d7a9e8863ad797f8229b1`（453 个文件） | 同上，对 `git archive 7f9e8e8` 计算 |

设备验收：2026-10-15 用户确认 `0.8.8-409` 包功能验收通过（未附日志对时）。

deb SHA 与 loaded UUID 不进仓库：deb SHA 用 `shasum -a 256 packages/*.deb` 复算，loaded UUID 以安装后诊断服务的 identity 报告（`com.xcode.meiflow.diagnostics.identity-request`）为准。

## 构建统计（436）

| 指标 | 数值 |
| --- | ---: |
| `MeiFlow.dylib` / `MeiFlowCamera.dylib` / `MeiFlowPrefs` / `meiflow-diagnostics` 编译单元 | 178 / 5 / 16 / 5 |
| 四目标去重编译单元 | 195 |
| 引号 include 闭包 | 447 文件 / 111,400 行 |
| 主 dylib 编译单元行数（不含 `.inc`） | 79,327 |
| `.inc` 切片 | SmallWindow/Service 21 个 / 13,555 行；QuickReply 10 个 / 5,648 行；Runtime 1 个 / 38 行 |
| `MFSmallWindowService` 本体 + 21 个 `.inc` | 14,738 行 |
| 产品目录内未进入闭包的源文件 | 0 |
| 主 dylib 中常开 `NSLog` / 受开关控制的 `MFVerboseLog`（编译单元 + `.inc`） | 576 / 162 |

“编译单元 / 闭包 / 未进入闭包 / Service 行数”由 `python3 tools/audit_current_architecture.py` 输出；依赖边与重复窗口由 `python3 tools/audit_coupling.py` 输出；其余由审查报告 §11 的命令复算。

## 测试现状（429）

| 指标 | 数值 |
| --- | ---: |
| `tests/` 文件 | 458 |
| `tests/*.sh`（含 `run.sh`） | 270 |
| 其中编译真实源码 | 163（83 个先从生产源码文本切出函数体） |
| 只对源码做文本检查 | 106 |
| 未被 `run.sh` 触达的脚本 | 0（3 个 `.m.in` 模板由 `MFBusinessIntentRegressionTests.sh` 按名字循环使用） |
| 完整 `sh tests/run.sh` | 2026-10-16 在 429 上通过（约 6 分钟） |

“编译真实源码 / 文本检查”按脚本是否调用 `cc` / `clang` 编译划分，切片按脚本是否先读取生产源码并 `index` / `sed` 截取判断；与 404 的统计口径不完全相同。

构建：`sh build.sh FINALPACKAGE=1`（默认 Theos 路径 `../theos-roothide`，可用 `THEOS_ROOTHIDE` 覆盖）。本机 Theos 2026-10-16 重装在仓库外的 `~/Documents/theos-roothide`（roothide/theos + Xcode 的 iPhoneOS SDK），`vendor/logos` 固定在 `a623700`，原因见 PITFALLS“新版 Logos”。
