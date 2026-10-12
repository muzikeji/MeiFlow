# 历史快照：原 README.md（2026-09-23 整理前）

保留整理前原文；相对链接以原位置解释。本文不作为当前导航或验证结论。

当前候选 **0.8.8-353**：仅修正原生全屏边界的接收端预挂载、准确内容授权和画面让出时机；用户已确认正常的 Mini ↔ Lightweight 保持不动。见 [353 交接修补记录](docs/RELEASE-0.8.8-353-PREPARED-RECEIVER.md)。以下为历史发布说明，不代替本次实机验收。

当前候选 **0.8.8-352**：针对 351 仍有整屏闪黑，准确回全屏事务禁用第二段系统 App 打开动画，扩充同一目标释放后只读观察；完整回归、Final 构建、包内校验通过，未实机安装验证。范围、原始证据和包身份见 [352 专项记录](docs/RELEASE-0.8.8-352-FULLSCREEN-NATIVE-ANIMATION.md)。以下版本为历史状态。

当前候选 **0.8.8-351**：仅修补 Scene 的源/目标显示交接、离屏过渡起点和清理顺序；保留原生实例，不调整已验收的其他功能。见 [351 交付与测试](docs/RELEASE-0.8.8-351-SCENE-VISUAL-TRANSFER.md)。下列旧版本说明作为历史。

当前候选 **0.8.8-350**：349 的新归档已确认旧横向偏好仍恢复居中；新增用户确认的局部位置恢复和通用原生占位结果诊断。相机、冷启动几何及全屏交接策略不改，详见 [350 实机核对与发布](docs/RELEASE-0.8.8-350-PERSISTED-PLACEMENT-STARTUP.md)。以下候选介绍保留历史。

当前开发候选 **0.8.8-349**：已对齐 30F8C546 的 348 实机源码基线，修正横屏位置被后续内容 reflow 居中覆盖、未挂载坐标下的冷启动缩放/中心、占位隐藏与重绑移除；全屏双向交接只补只读证据，不改变 owner/lease/保活时序。见 [349 发布与分组测试](docs/RELEASE-0.8.8-349-PRESENTATION-CONTINUITY.md)。下述旧候选说明作为历史保留。

当前候选 **0.8.8-348** 修复安装脚本漏处理的缺失服务 113，以及旧横屏默认坐标覆盖新间距的问题。默认位置按头像可见边缘到小窗的距离减半；图标、相机和原生会话逻辑保持不变。包与验证见 [348 发布记录](docs/RELEASE-0.8.8-348-INSTALL-DEFAULT-PLACEMENT.md)，后续解耦仍按 [架构计划](docs/ARCHITECTURE-REVIEW-0.8.8-347.md) 分批进行。

> 用户反馈相机冷启动小窗可用，已提交44EDDEBE日志；该归档的已观察加载身份与行为见 [实机核对](docs/AUDIT-2026-09-21-142142-LOG.md)。347由用户安装重载，本轮不远程操作设备。342/343的并行实现与打包阻断仅为 [历史记录](docs/DIAGNOSTIC-CAPTURE-2026-09-21.md)，历史审计不替代当前候选验收。

MeiFlow 是面向 **iOS 17.1.1 / RootHide / arm64e** 的 Theos tweak。主动态库注入 SpringBoard、普通 UIKit App、微信/QQ/抖音主进程及对应通知扩展；另有独立 `MeiFlowCamera` 媒体target、PreferenceLoader设置bundle和本地launchd诊断工具。项目没有远端后端服务，也不是独立App。

2026-09-21初次架构审计对应341，最新347复核已更新目标集合与职责状态。项目身份和验证范围见 [`docs/BASELINE.md`](docs/BASELINE.md)；实际链路见 [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)；业务语义见 [`docs/BUSINESS-CONTRACTS.md`](docs/BUSINESS-CONTRACTS.md)；历史审计见 [`docs/AUDIT-2026-09-21-CODE-ARCHITECTURE.md`](docs/AUDIT-2026-09-21-CODE-ARCHITECTURE.md)。当前待办见 [`docs/DEVELOPMENT.md`](docs/DEVELOPMENT.md)，完整索引见 [`docs/README.md`](docs/README.md)。旧包或设备记录不代表当前候选已通过真机验收。

## 功能边界

- **SmallWindow**：SpringBoard 管理真实 App Scene/remote Surface、Lightweight、Mini、EdgeHidden 和 Workspace 全屏交接。入口来自 Launcher、通知和系统原生跨 App 请求。“更多”面板通过 QuickItemProvider 动态发现安装应用；AppCatalog 的三项初始元数据不是能力白名单。默认 quick items 为空，仍保留“更多”入口。
- **QuickReply / Dock**：微信、QQ、抖音分别读取自己的会话、头像、未读和原生导航能力；共享 Dock 外壳和值协议，平台 identity、inventory、空集合语义、Store 和 native route 保持隔离。当前没有文本发送入口，且是每 App 单账号、每 bundle 单 SmallWindow Session 合同；`processGeneration` 只是进程代际，不代表账号切换。
- **Barrage**：支持微信、QQ、抖音及抖音极速版通知来源；仅当目标 App 是系统全屏横屏宿主时渲染单行弹幕。资格、方向、窗口替换或布局失效时清理；暂时没有 host 时保留待发事件最多 3 秒并重试。
- **Runtime / IPC**：Runtime、Barrage、Scene、Keyboard 和 Camera 状态共用 `com.xcode.meiflow.ipc` CFMessagePort，以 message ID 和状态域隔离；QuickReply 为 QQ、微信、抖音各自独立端口。QuickReply visible-surface、Scene publisher 和 Barrage 使用共用 host selection；QQ passive route 和 GlobalDock 仍有独立 chooser，不能描述为所有路径已统一。
- **Preferences**：设置页维护总开关、布局、固定/黑名单和恢复默认请求；注入进程只安装设置图标 hook，不启动通用 Scene/Lifecycle/Keyboard/Barrage client；数据清理只覆盖魅流自有域。

## 启动和能力摘要

`Tweak.xm:%ctor` 先经过 iOS 17.1.1 运行时门，再按 bundle/process 分派。SpringBoard 启动通用 Runtime/Barrage/Keyboard/Camera server、三平台 QuickReply transport、Dock 和诊断；SmallWindow root 与原生路由在延迟准备后启动。通知扩展只安装精确 identity probe 后返回，不继续启动主 App 业务。

抖音极速版目前只有 Barrage 来源，不提供 QuickReply Dock 或会话原生导航。系统相机、微信/QQ 扫一扫和其他 App 的小窗能力属于独立的系统/Scene 合同，不能用平台会话支持列表推断。

## 验证边界

本轮 `bash tests/run.sh` 已退出 0；本轮仅更新文档，未重新构建、验包、安装或执行真机矩阵。Router/Worker 已收敛部分存储与操作入口，但公开可变状态、Service 聚合事务和双向 UI 依赖仍在，不能将“分文件”当作“完全解耦”。以下是项目验证命令，不是本轮均已执行的声明。

```sh
./tests/run.sh
./build.sh FINALPACKAGE=1
```

离线测试和 Final 构建只证明源码、纯逻辑和产物边界；不能代替 RootHide 私有 ABI、跨进程端口、真实 Surface 首帧、跨 App 返回、方向/输入或同候选设备 E2E。设备和 ABI 历史证据保存在 [`docs/history/`](docs/history/)，不会被当作当前状态。
