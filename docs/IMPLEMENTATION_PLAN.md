# MeiFlow 0.8.8 后续实施顺序

更新日期：2026-08-12
当前发行版：`0.8.8` / build `808` / schema `68`

本文件只安排当前源码之后的开发，不保留逐版本实验流水账。旧版本症状、错误方向、
真机结论和永久护栏已迁移到项目同级的
[`MeiFlow_真机踩坑与技术优化.md`](../../MeiFlow_真机踩坑与技术优化.md)。

## 1. 当前冻结基线

- 运行入口以 `Tweak.xm:%ctor` 为准；Barrage、SmallWindow、QuickReply 分属独立状态和传输边界。
- SmallWindow 固定为 `Base + Interactive(0..1) + Mounted(0..1)`；Mounted 只能是 Mini/EdgeHidden。
- 同一 App 固定一个 process、Scene、handle、任务表示和实时 Surface owner。
- QuickReply 当前只接微信 `8.0.75 / 8.0.75.33`，且只允许 list-root -> native push。
- QuickReply 跨进程只传 opaque handle、32 KiB 内头像、activation/sequence/selected 值字段。
- `MFWeChatStableIdentityProbe`、message activity、QQ/抖音 QuickReply 和 restart catch-up 未接线。
- 通知下拉小窗与 `FullscreenShrinkGestureEnabled` 不属于已闭合生产能力。
- 第三方小窗实现不是运行时依赖；旧探针、旧版本包和旧架构不得恢复为开发前提。

## 2. 发布前固定门

每次版本发布必须按顺序执行：

```sh
./tests/run.sh
git diff --check
./build.sh
```

随后核验：

1. `MFVersion.h`、`control`、PreferenceBundle 和运行时报告版本一致；schema 单独管理。
2. `packages/` 只保留本次版本 `.deb`。
3. 用 `ar` 和对应 `tar` 解包 control/data，确认包版本、架构、依赖和安装路径。
4. 扫描当前文档，不得把旧版本、未接线探针或历史能力写成当前事实。
5. 本地结果标记为“离线通过/构建通过”，设备结果必须另有日志、报告和录屏。

## 3. 真机回归顺序

### 阶段 A：安装与进程边界

- 安装唯一新包，记录设备、系统、微信版本、包 hash 和 SpringBoard 重启时间。
- 验证 SpringBoard、普通 App、微信三个 `%ctor` 分支没有误启动其他进程能力。
- 验证两份 libSandy profile、两个 CFMessagePort 和 Darwin notification 名称互不串线。
- 检查无 Safe Mode、无注入循环、无明显 SpringBoard 主线程阻塞。

### 阶段 B：Barrage

- 在至少两个横屏 App 验证现有 host view 绘制、窗口比例和普通触摸不变。
- 验证单条、突发、超容量、3 秒过期、前后台瞬时切换和 `cancelAndClear`。
- 对时确认迟到 animation completion 不复活旧标签，通知正文不进入日志或持久化。

### 阶段 C：SmallWindow

- 分开测试冷态、热态、sbreload 后现存 Scene；记录 process/Scene/handle/owner token。
- 依次测试 Launcher、More、Interactive 移动/缩放、Mini、EdgeHidden、A/B 交换、第三 App 准入。
- 再测试 Workspace full handoff、keepalive close、Switcher/NC/CC/Lock 遮挡与恢复。
- 最后测试键盘、旋转、连续多 App、失败注入；任一层必须完整回滚或 fail-closed。
- 每次提交同时核对 Coordinator、Presenter、Registry、SurfaceLease 和 schema 68 报告。

### 阶段 D：Quick Session Dock

- 先验证 hello、process generation、双 nonce、snapshot revision 和 32 KiB 头像上限。
- 再验证 list-root -> native push 单次点击、settled 检查、ACK、负 ACK 和 TTL。
- 连续压力验证五槽投影、32 候选容量、保护 key 和 evidence/activation 淘汰顺序。
- 单独验证 SpringBoard/微信各自重启；当前预期允许空 Dock 窗口，不宣称自动 catch-up。
- chat-to-chat、stable rebind 和 message activity 未接线前不得加入验收成功项。

## 4. 后续开发优先级

### P1：闭合当前已接线能力

1. 取得 0.8.8 SmallWindow 的完整设备报告、统一日志和录屏，优先处理真实 owner/Surface/输入失败。
2. 取得 QuickReply list-push、头像、ACK 和候选压力证据；不在证据前扩大微信私有 ABI。
3. 复核 Barrage 前台资格瞬时切换与有界丢弃，确认是否满足产品期望。

### P2：恢复能力和兼容性

1. 如产品要求 SpringBoard 重启后自动恢复 Dock，先设计显式 server-ready/re-hello/re-publish 协议和测试；
   不持久化 `CContact`、nav、私有指针或旧 opaque handle。
2. 分别验证 iOS 14-16 的 BulletinBoard、SpringBoard Scene/Workspace 和 RootHide 边界；最低部署号不
   代表兼容完成。
3. 收敛 Barrage 通配 profile/注入面的调用方边界，但不得破坏未知前台 App 渲染需求。

### P3：新增能力，必须单独立项

- stable identity/rebind：先确定隐私、持久化和冲突模型，再接入生产 key。
- message activity：必须有版本化、只读、无正文的可信 producer，不能用 activation time 冒充。
- QQ/抖音 QuickReply：各自建立独立 Adapter/Connector/版本门，不复用微信私有 ABI。
- 通知下拉小窗、全屏缩 Mini：先闭合系统手势 owner 和回滚事务，再打开生产 gate。

## 5. 禁止方向

- 不创建第二个前台 Barrage `UIWindow`，不手工旋转跨 Scene 窗口。
- 不把 Darwin notification 当消息载体或可靠队列。
- 不恢复 owner-less Scene factory、direct `FBScene` activate/deactivate、全类扫描或固定延时交接。
- 不用 AppLayout、snapshot、Home completion、frame/alpha 或最终画面单独证明 owner 成功。
- 不把 Mini 当缩小的 Interactive，不恢复 Freeform、第三 App LRU 或 FrozenHidden。
- 不恢复 chat-to-chat pop/push 猜测回滚，不把 nonce/claimed bundle 称为 audit-token 认证。
- 不把探针文件、预留协议或平台枚举写成生产能力。
- 不在仓库当前文档重新堆叠旧版本流水账；历史只更新同级踩坑文档和 Git 历史。

## 6. 完成定义

一项功能只有同时满足以下条件才可标为“完成”：

1. 入口和生产注册可从 `Tweak.xm`/Makefile/有效配置追到实现；
2. 数据、状态 owner、失败回滚和外部边界明确；
3. 相关离线单测与源码守卫通过；
4. arm64e RootHide 包构建及元数据核验通过；
5. 目标设备日志、schema 68 报告和同步录屏共同证明行为；
6. 当前文档、注释和设置文案不扩大能力范围。
