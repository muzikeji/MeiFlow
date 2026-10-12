# 历史快照：原 DEVELOPMENT.md（2026-09-23 整理前）

保留整理前原文；相对链接以原位置解释。本文不作为当前导航或验证结论。

当前 **353** 限定全屏 → 小窗及轻量 → 全屏；不将 Mini ↔ 轻量当作缺陷或重新设计。准备、原生激活、内容就绪及输入授权分别处理，具体见 [353 记录](RELEASE-0.8.8-353-PREPARED-RECEIVER.md)。

当前 352 候选：只针对 Lightweight→fullscreen 的重复原生转场，验证准确活跃 Scene/Handle/进程和代际后设置单次动画标志；释放后持续观察不持有 Scene lease。下一步先核对实机策略命中及视频，不重测已正常位置/图标/冷启动，不宣称整屏闪黑已全部修复。见 [352 记录](RELEASE-0.8.8-352-FULLSCREEN-NATIVE-ANIMATION.md)。

当前批次351只修补全屏/轻量/Mini显示交接。成对 native/source view 探测、离屏源拒绝、Edge恢复代际、视觉退让、native释放与外壳撤下提交分组已接入；仍需设备验证黑帧是否消失，不能将 Scene 存活、窗口挂载或 CATransaction 提交当成像素首帧。见 [351记录](RELEASE-0.8.8-351-SCENE-VISUAL-TRANSFER.md)。

当前350完成旧横向偏好的显式局部恢复入口与原生启动缺失原因；先验收横屏位置恢复，再取真正占位缺失样本和全屏闪黑视频。P2无时序改动，见 [350核对](RELEASE-0.8.8-350-PERSISTED-PLACEMENT-STARTUP.md)。以下旧版本条目不覆盖当前状态。

**当前批次 349：P0/P1 已确认代码修正，P2 日志补充待实测。** 先验收横屏两方向和两类内容的最终位置、占位→live、Mini 恢复，再独立录制同一 App 双向全屏切换。不得继续修改间距常量掩盖最终赋值覆盖，也不得把 Session 存活当作首帧已上屏。修正、回归与具体步骤见 [349 记录](RELEASE-0.8.8-349-PRESENTATION-CONTINUITY.md)。大范围 Router/Service 解耦仍按 347 计划分批，不在此版混入。

**当前批次 348：修复安装 113、迁移旧横屏默认 X、校验新默认间距在恢复坐标后仍生效。** 见 [348 发布与验收](RELEASE-0.8.8-348-INSTALL-DEFAULT-PLACEMENT.md)。设置图标已获用户确认，本轮不再改动。先完成同一版本安装、间距和采集验收；核心状态解耦仍按 [架构复核的阶段 0–4](ARCHITECTURE-REVIEW-0.8.8-347.md) 分批推进，不夹带大规模重构。

## 以下为346及更早候选的历史状态

**当前候选：0.8.8-346。** 44EDDEBE 发现的诊断错误误分类和进程内镜像身份覆盖已修正，本次打包交用户测试其他问题；产物与验证见 [346 发布记录](RELEASE-0.8.8-346-DIAGNOSTIC-ACCURACY.md)。沿用 [345 启动修复](RELEASE-0.8.8-345-ROOTHIDE-STARTUP.md)，不改变已可用的相机和小窗业务。以下旧候选状态仅作历史。

> 342 诊断采集候选尚未发布：完整离线测试与主/Camera/设置的 iOS 编译链接通过，打包受并行新增安装脚本和未接入工具子项目阻断。相机四步对照及日志入口实施见 [当前诊断记录](DIAGNOSTIC-CAPTURE-2026-09-21.md)。本轮没有修改相机授权决策或把旧设备成功结果外推到新候选。

## 最新实机反馈与当前待办

用户提交 14:21:42–14:22:22 的 44EDDEBE 报告，并反馈相机冷启动小窗已正常。已核验采集归档、345 主插件与设置身份、344 Camera 模块仍驻留、两次 existing-scene 入窗及关闭/回全屏提交；详见 [44EDDEBE 核对](AUDIT-2026-09-21-142142-LOG.md)。诊断字段修正纳入 346，345 安装包保持不变。快照兼容分支异常尚未修复；等用户用新包记录明确操作再逐项定位，不将普通系统警告直接当作业务缺陷。

## 以下为相机问题的历史排查状态

按 [相机专项设备证据与分阶段计划](CAMERA-BLACKSCREEN-2026-09-21.md) 推进。USB 归档已确认一次系统相机采集被媒体侧 `Backgrounded / No Apps` 与 `shouldRun:0` 阻断；已确认 Camera 中的 341 主镜像，但尚未确认媒体子模块的加载/hook/live scope。先完成全屏→小窗→全屏对照及最小修复，再分离 `Service+Diagnostics.inc` 中的只读诊断和相机授权范围发布。此次未修改生产代码，SSH 自动登录尚未完成，不把离线 hook 测试当成设备验证。

核对日期：2026-09-21；当前源码候选为 `0.8.8-341`。本轮以实际接线和代码核对架构，并只修改文档，未修改生产逻辑、测试入口或版本号。源码统计、重复逻辑、业务纠错、解耦缺口和验收条件见 [`AUDIT-2026-09-21-CODE-ARCHITECTURE.md`](AUDIT-2026-09-21-CODE-ARCHITECTURE.md)。历史产物与本轮验证分别记录，不覆盖当前源码。

## 当前基线

- 支持范围：iOS `17.1.1`、RootHide、`arm64e`。
- 主包身份：`com.xcode.meiflow`，主动态库 target 为 `MeiFlow`。
- 独立媒体 target：`MeiFlowCamera`，仅注入 `mediaserverd`。
- 设置 bundle：PreferenceLoader 子项目。
- 主 IPC：`com.xcode.meiflow.ipc`；QuickReply 另有 QQ、微信、抖音三组平台端口。
- SmallWindow：SpringBoard root/worker/registry，当前按 bundle 保存单一 Session 记录。
- 当前平台边界：微信、QQ、抖音支持 QuickReply；抖音极速版仅作为 Barrage 来源。
- Preferences：只走设置图标 hook 窄分支，不进入通用 Scene/Lifecycle/Keyboard/Barrage client admission。

精确接线见 [`ARCHITECTURE.md`](ARCHITECTURE.md)，业务状态和取消合同见 [`BUSINESS-CONTRACTS.md`](BUSINESS-CONTRACTS.md)，长期约束见 [`CONSTRAINTS.md`](CONSTRAINTS.md)。候选身份、源码摘要、验证和包信息见 [`BASELINE.md`](BASELINE.md)。

## 当前实现与历史演进

- 当前生产接线是 Makefile/filter plist/`Tweak.xm:%ctor`，不是目录中所有类和历史文档的并集。
- 通用 IPC 是一个 `com.xcode.meiflow.ipc` CFMessagePort，以 message ID 分域；QuickReply 才是三平台独立 endpoint。
- QQ、微信、抖音的 identity、inventory、unread、empty-state 和 native route 仍保持隔离；不能为了 DRY 合并平台 ABI 或 Store。
- 338 ownership 拆分后暴露的 Lightweight owner 矛盾、retained map alias cleanup 和 Surface ancestor visibility 已由 339 的行为测试锁定并修复。
- 微信冷启动 contact/avatar readiness 现在执行同代有界恢复；notification lookup 把可恢复 `not-found` 与真正 `not-ready` 分开。没有合并 producer、inventory、route 或平台 ABI 状态。
- 抖音 bootstrap success 后的 native update 不再失效；新增/部分删除/全删通过平台专属 pure refresh revision policy 收敛，steady refresh 不发布 prefix 半成品。
- Barrage 准备阶段清队列后不会再对旧 head 执行越界 dequeue；no-host 队列按事件时间 3 秒 TTL drain。
- 335→338 引入 HookCoordinator、Shell geometry/input/surface probes、Router typed registry、WorkerExecution 和无存储 façade lookup。这些边界有效，但不等于完整单写入者架构：Service 仍直接写 Context，Router 返回可变集合，Worker 仍有 Presenter/Coordinator setter，内部 lock witness 仍依赖 façade。
- 340 保留 SpringBoard 原生 cold placeholder，只修方向未决时的首次横屏 workspace 选择；同时把横屏 fresh Mini entry/白条预览统一到左上或右上，保留已有 Mini 拖动 Y。详见 [`AUDIT-2026-09-19-LANDSCAPE-COLD-MINI.md`](AUDIT-2026-09-19-LANDSCAPE-COLD-MINI.md)。
- 当前仍有旧 profile/source tests 混杂、独立 host chooser、同一 retained map 双重清理、Camera 控制状态与诊断写入耦合等问题。AppCatalog 的三项初始元数据不是能力白名单，MorePanel 实际调用 QuickItemProvider 动态枚举安装应用；首次快捷栏为空是明确设计。弹幕在前台 App 的现有 window 内绘制，通知小窗控制器是通知观察的并行分支。

## 当前验证状态

本轮已执行并退出 0：

```text
bash tests/run.sh
```

本轮未重新打包、验包或核对工具链安装状态。2026-09-19 的 340 构建、包 SHA/UUID 和工具链检查只保留为历史记录，见 [`BASELINE.md`](BASELINE.md)。总 runner 的 `230` 行已调用微信 V2 source test，明确检查新 profile 的 App 和 endpoint；不能再写成 V2 profile 完全未测。实际缺口是当前与旧 Transport/profile 仍混合编译和断言，且静态检查不证明设备 libSandy 授权或端口可达。

## 仍然不能从本地构建推出的结论

本地测试不能证明 RootHide/libSandy 授权、私有 Scene/FrontBoard ABI、真实 Surface 首帧、方向/输入 owner、跨 App 返回、相机私有 hook 或当前候选设备 E2E。本轮未核对 341 loaded UUID，未执行横屏 cold placeholder、Mini 上角、头像恢复、多 Scene/host replacement、三平台 route/Back 等设备矩阵。旧 334 设备回执不升级为当前证据。

## 优化顺序

1. **先治理验证拓扑。** 生成规范化 target/include/profile manifest，分离 current、legacy、ABI experiment 标签；先证明新生产集合可独立编译，再迁移旧测试和资源，不通过删断言制造绿色。
2. **先收窄写入 API，再搬事务。** 从 retained task、pending queues、transition command 开始，以不可变 snapshot 和 exact command 替代公开可变集合；随后收敛 Context/Worker 的 Presenter、Coordinator 和 callback generation 写入。覆盖迟到 callback、同 bundle 替换、重复 close、取消、lock/unlock 和角色交换失败。
3. **治理 host 与资源生命周期。** 共享候选枚举/身份校验，保留原生导航容器所属 window 的强约束；补 Router 释放/重注册的强环清理测试，并区分 Camera 控制状态与诊断写入。相关条件性风险未在本轮复现，不能当作已发生线上故障。继续保持平台私有 ABI、lease 和 UIKit mutation 的单 owner。
4. **完成业务和同候选设备矩阵。** 先核对实际待测包版本、SHA/loaded UUID，不固定安装历史 340；验证首次空快捷栏→更多→添加普通 App、三平台加载/空列表/头像缺失、通知到达、角色轮换、横屏、键盘和 Camera。账号切换成为需求后再引入 account epoch 与清理合同；不能把 processGeneration 改名就宣称完成账号隔离。

## 测试拓扑说明

`tests/run.sh` 是当前发布门槛；当前生产合同测试已接入且 HookCoordinator 不重复执行。`tests/` 中未被 runner 引用的旧 source scripts 可能对应已退出 Makefile 的实验 adapter/scanner，不能按文件名推断为当前覆盖，也不能为了让旧文本断言通过而重新接线生产代码。
