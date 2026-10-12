# MeiFlow 当前基线

更新：2026-10-12。只记录可复算的身份与统计；架构见 [ARCHITECTURE](ARCHITECTURE.md)，问题见 [2026-10-12 审查](AUDIT-2026-10-12-CODE-REVIEW.md)。

## 身份

| 项目 | 值 | 复算方式 |
| --- | --- | --- |
| control 版本 | `0.8.8-353` | `control` |
| `MFVersion.h` | `0.8.8` / report schema `68`（未使用的 build `808` 已于清理时删除） | 手写常量，与 control 不同步 |
| 支持环境 | iOS 17.1.1 / RootHide / arm64e | `MFRuntimeSupport.m`、`control` |
| HEAD | `24d9935dfd011858a2cc9ef2aa88e7a961d42f84`（工作树另有 136 处未提交改动） | `git rev-parse HEAD`、`git status --short` |
| 工作树 source SHA-256 | `200b029acf78836619683f2f30e4dc3beb77c3942bd94cf6cd0932a3643ab2f6` | `scripts/generate_build_identity.py` 的同一算法（483 个文件） |
| 353 deb SHA-256 | `de05c4098d9e34930a93134cd4795aa57239d8feb8e7b735a0b4b305a2cc7ecc` | `shasum -a 256 packages/*.deb` |
| 主插件 UUID | `FAFBD709-5197-3287-9AD4-8C7C258F49C7` | 沿用 353 发布记录 |

2026-10-12 文档重写时重新计算 source SHA，与 353 包一致。随后同日执行了阶段 0 清理（见下文“清理后”与审查报告 §11），工作树源码已不再等于 353 包，下一次 `build.sh` 会生成新的 source SHA。

## 构建统计

| 指标 | 数值 |
| --- | ---: |
| `MeiFlow.dylib` 编译输入 | 166（审查脚本不计 `Tweak.xm`；含它为 167） |
| `MeiFlowCamera.dylib` / `MeiFlowPrefs` / `meiflow-diagnostics` | 5 / 12 / 5 |
| 四目标去重编译单元 | 178 |
| 引号 include 闭包 | 407 文件 / 108,206 行 |
| `MFSmallWindowService` 本体 + 20 个 `.inc` | 1,182 + 13,204 = 14,386 行 |
| `MFPlatformQuickReplyRuntime` 本体 + 8 个 `.inc` | 2,355 + 5,164 = 7,519 行 |
| 产品目录内未编译的源文件 | 21 个 / 12,742 行 |
| 未被 include 的 `.inc` | 1 个 / 492 行 |
| 编译但无调用方的源文件 | 2 个 / 510 行 |
| 主 dylib 中 `NSLog` 调用 | 678 |

前四行由 `python3 tools/audit_current_architecture.py` 输出；其余由审查报告 §10 的命令复算。

## 测试现状

| 指标 | 数值 |
| --- | ---: |
| `tests/*.sh` | 286（含 `run.sh`） |
| 其中编译真实源码的脚本 | 约 174 |
| 只对源码做 grep / sed 文本检查的脚本 | 约 111 |
| 未被 `tests/run.sh` 调用的脚本 | 49 |
| 依赖已不在 `packages/` 的历史 deb（213–221）的脚本 | 9 |

本轮未运行测试、未构建、未安装。设备验收状态沿用 353 发布记录：Mini ↔ Lightweight 无黑场已获用户确认；原生全屏边界的 353 修补仍待同包实机录屏验收。

## 2026-10-12 清理后

| 指标 | 清理前 | 清理后 |
| --- | ---: | ---: |
| `MeiFlow.dylib` 编译输入（审查脚本口径） | 166 | 163 |
| 四目标去重编译单元 | 178 | 175 |
| 引号 include 闭包 | 407 文件 / 108,206 行 | 403 文件 / 106,983 行 |
| 产品目录内未编译源文件 | 21 / 12,742 行 | 0 |
| 未被 include 的 `.inc` / 无调用方的编译单元 | 1 / 2 | 0 / 0 |
| 主 dylib 中 `NSLog` | 678 | 666 |
| `tests/*.sh`（含 `run.sh`） | 286 | 252 |
| 未被 `run.sh` 调用的脚本 | 49 | 15 |
| 依赖缺失历史 deb 的脚本 | 9 | 0 |

清理后工作树 source SHA-256（同一算法，434 个文件）：`c51b4035e7ae7d11a78277166692b56887d2079861187f1ce123710397f39578`。

清理后未在 Mac 上构建或运行 `tests/run.sh`；这是下一步的必做项。
