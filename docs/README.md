# MeiFlow 文档入口

更新：2026-11-25。现行文档按 `1.0.4-016`（`main` `9686b5b`，iOS 16.0–17.x）的代码核对；本轮逐条核对的不符项与改正记录见 [2026-11-25 审查](AUDIT-2026-11-25-ARCHITECTURE-REVIEW.md) §4，上一轮问题的现状见其 §5。

## 现行文档

| 文档 | 内容 |
| --- | --- |
| [项目说明](../README.md) | 是什么、交付物、目录、维护命令 |
| [ARCHITECTURE](ARCHITECTURE.md) | 交付物、`%ctor` 分派、目录职责、IPC 端口表、持久化、SmallWindow / QuickReply / Barrage 结构与主流程、依赖 |
| [BUSINESS-CONTRACTS](BUSINESS-CONTRACTS.md) | 用户能力、入口、设置键、规则与限制、隐私数据（`tests/MFSettingsLayoutTests.sh` 校验其中的设置键） |
| [2026-11-25 审查](AUDIT-2026-11-25-ARCHITECTURE-REVIEW.md) | 现行审查（基线 `1.0.4-014`，修复随 `1.0.4-015` 发布，状态见其 §12）：规模、文档不符项 M33–M47、上一轮问题状态、解耦 D23–D26、重复逻辑 R30–R32、业务偏差 B39–B42、缺陷 / 死代码 / 工具 F12–F18（含桥核心加锁回归 F12 的离线复现）、优化方案；编号与旧审查连续 |
| 2026-10-21 审查（已移出工作树） | 上一轮审查（基线 `1.0.4-001`）及其后记（至 `1.0.4-009` 六批改动的逐项记录）；现行文档里的 D1–D22、R1–R29、B1–B38、F1–F11、M1–M32 编号出自它。读取：`git show 9c83d06:docs/AUDIT-2026-10-21-ARCHITECTURE-REVIEW.md`（更早的 2026-10-19 审查 `git show ae701c7:docs/AUDIT-2026-10-19-ARCHITECTURE-REVIEW.md`，2026-10-16 审查 `git show 07827e3:docs/AUDIT-2026-10-16-CODE-REVIEW.md`） |
| [DEVELOPMENT](DEVELOPMENT.md) | 当前状态、待办优先级与验收标准 |
| [HISTORY](HISTORY.md) | 404 起的逐包记录：版本、内容、验收要点（2026-10-22 从 DEVELOPMENT 搬出） |
| [BASELINE](BASELINE.md) | 版本、source SHA、构建与测试统计 |
| [CONSTRAINTS](CONSTRAINTS.md) | 跨版本长期约束 |
| [PITFALLS](PITFALLS.md) | 已知失败方向与禁止回退的路线 |
| [compat/README](../compat/README.md) | 各系统构建号的私有 ABI 清单与差异表（只读探针 `tools/abi-probe`），接入新系统版本的步骤 |
| 越狱源 | 公开仓库 `27445688/MeiFlow-repo`（GitHub Pages，`https://27445688.github.io/MeiFlow-repo/`）只放 deb 与索引；索引由 `scripts/make_repo.py` 从 deb 的 control 生成（Packages / .gz / .bz2 / Release），每次发版：bump → 构建 → 跑脚本 → push |
| [community/](community/) | 用户群二维码（微信群、QQ 群 1126270914）与微信支付赞赏码，见项目说明的“交流”“赞赏”两节 |

模块文档：[Runtime](../Runtime/README.md)、[SmallWindow](../SmallWindow/README.md)、[Notification](../Notification/README.md)、[QuickReply](../QuickReply/README.md)、[Barrage](../Barrage/README.md)、[Diagnostics](../Diagnostics/README.md)、[prefs](../prefs/README.md)。

## 历史记录

2026-10-15 起不再在仓库里保留逐包发布记录、旧审查、旧计划和设备证据快照（共 165 个文件，清单见 2026-10-15 审查 §10）。需要时从 Git 历史读取，例如：

```sh
git show 7f9e8e8:docs/RELEASE-0.8.8-353-PREPARED-RECEIVER.md
git show 7f9e8e8:docs/AUDIT-2026-10-12-CODE-REVIEW.md
git ls-tree -r --name-only 7f9e8e8 docs/history
```

## 维护规则

1. 改构建或运行接线 → 更新 ARCHITECTURE；改用户可见行为或设置键 → 更新 BUSINESS-CONTRACTS；出新包 → `python3 scripts/bump.py <版本> [组成]` 更新 `control` 与 BASELINE 的身份行；当前缺陷与待验收项 → DEVELOPMENT。
2. 引用代码用“文件 + 函数 / 方法名”，不写行号。
3. 文中的数量必须能用 BASELINE 或审查报告 §11 的命令复算（`tools/audit_current_architecture.py`、`tools/audit_coupling.py`、`tools/audit_tests.py`）。
4. 测试要标明层级：编译并执行真实代码 / 自建模型 / 源码文本检查。
5. 出包在 HISTORY 加一行；一次性的排查记录写进提交说明或 PITFALLS，不再新增独立文件。
