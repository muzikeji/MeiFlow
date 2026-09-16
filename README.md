# MeiFlow（魅流）

MeiFlow 是面向 **iOS 17.1.1 / RootHide / arm64e** 的 Theos tweak。主动态库注入 SpringBoard、普通 UIKit App、微信/QQ/抖音主进程及对应通知扩展；另有独立 `MeiFlowCamera` `mediaserverd` target 和 PreferenceLoader 设置 bundle。项目没有后端服务，也不是独立 App。

当前基线、项目身份和证据标签以 [`docs/BASELINE.md`](docs/BASELINE.md) 为准；源码架构、启动责任和跨进程边界以 [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) 为准；用户动作和平台差异以 [`docs/BUSINESS-CONTRACTS.md`](docs/BUSINESS-CONTRACTS.md) 为准；未闭环问题和优化顺序以 [`docs/DEVELOPMENT.md`](docs/DEVELOPMENT.md) 为准。长期不变量和历史根因分别见 [`docs/CONSTRAINTS.md`](docs/CONSTRAINTS.md) 与 [`docs/PITFALLS.md`](docs/PITFALLS.md)。完整文档索引见 [`docs/README.md`](docs/README.md)。当前候选包身份由基线页记录，旧候选包不代表当前工作树。

## 功能边界

- **SmallWindow**：SpringBoard 管理真实 App Scene/remote Surface、Lightweight、Mini、EdgeHidden 和 Workspace 全屏交接。入口来自 Launcher、通知和系统原生跨 App 请求；App catalog 是快捷入口投影，通用小窗路由不由平台列表硬编码限制。
- **QuickReply / Dock**：微信、QQ、抖音分别读取自己的会话、头像、未读和原生导航能力；共享 Dock 外壳和值协议，平台 identity、inventory、空集合语义、Store 和 native route 保持隔离。当前是每 App 单账号、每 bundle 单 Session 合同。
- **Barrage**：支持微信、QQ、抖音及抖音极速版通知来源；仅当目标 App 是系统全屏横屏宿主时渲染单行弹幕。失去准入、宿主或布局时按当前 fail-drop 合同清理待发内容。
- **Runtime / IPC**：Runtime、Barrage、Scene、Keyboard 和 Camera 状态共用 `com.xcode.meiflow.ipc` CFMessagePort，以 message ID 和状态域隔离；QuickReply 为 QQ、微信、抖音各自独立端口。
- **Preferences**：设置页维护总开关、布局、固定/黑名单和恢复默认请求；数据清理只覆盖魅流自有域。

## 启动和能力摘要

`Tweak.xm:%ctor` 先经过 iOS 17.1.1 运行时门，再按 bundle/process 分派。SpringBoard 启动通用 Runtime/Barrage/Keyboard/Camera server、三平台 QuickReply transport、Dock 和诊断；SmallWindow root 与原生路由在延迟准备后启动。通知扩展只安装精确 identity probe 后返回，不继续启动主 App 业务。

抖音极速版目前只有 Barrage 来源，不提供 QuickReply Dock 或会话原生导航。系统相机、微信/QQ 扫一扫和其他 App 的小窗能力属于独立的系统/Scene 合同，不能用平台会话支持列表推断。

## 验证边界

```sh
./tests/run.sh
./build.sh FINALPACKAGE=1
```

离线测试和 Final 构建只证明源码、纯逻辑和产物边界；不能代替 RootHide 私有 ABI、跨进程端口、真实 Surface 首帧、跨 App 返回、方向/输入或同候选设备 E2E。设备和 ABI 历史证据保存在 [`docs/history/`](docs/history/)，不会被当作当前状态。
