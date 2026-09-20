# Ownership migration package ledger

核对日期：2026-09-19。以下版本按实际 `Makefile`、调用链、source guard、离线套件和本地产物记录；335→338 是 ownership 迁移，339 是迁移后的离线稳定性候选，340 修正横屏 cold placeholder 和 fresh Mini entry 几何。包内 UUID/SHA 只证明本地 artifact，不证明设备已经加载。设备证据仍单独看 `device-access/`，不能由用户自行安装的描述替代。

## 版本顺序

| 版本 | 已落地的边界 | 仍明确保留的兼容面 |
|---|---|---|
| 335 | `MFPlatformQuickReplyHookCoordinator` 接管 hook、original IMP、admission、associated keys；Runtime 只做 sink。QuickReply value probe、Shell geometry/input/surface probe、Router/Worker 初始组成同时接线。 | Service 仍有 root forwarding；Router/Worker 还未成为唯一 façade lookup。 |
| 336 | Shell geometry/input DTO/evaluator 完整接入；Router 持有 root queues/registry/generation 和诊断状态；Service 不再存 root backing ivar。 | Router 仍保留旧 façade index；Worker execution 只完成初始 composition。 |
| 337 | `MFSmallWindowWorkerExecution` 接管 bundle-local identity validation、Presenter binding、report command 和 callback-generation；Router 的 typed Worker registry 成为唯一 canonical map；旧 `workersByBundle` 变成无存储派生视图，`legacyWorkersByBundle` 已删除。 | `routerMode` 仍作为无状态角色兼容 selector；Service `.inc` 仍是 façade 的跨边界协调实现。 |
| 338 | 派生 façade lookup 独立为 `MFSmallWindowFacadeLookup` 编译单元；lock-recovery witness 改为 typed `MFSmallWindowWorker`；Service façade 行数回到 source guard 阈值以内；文档与最终包身份更新。 | 私有 ABI/Scene/Surface 的真实设备矩阵仍需独立验证；Service 事务方法仍是 façade 协调层，不复制 Worker 状态。 |
| 339 | 迁移后稳定性修复：Lightweight owner、Router retained map alias、Surface ancestor visibility；同时补齐微信冷启动 display readiness、notification lookup、Barrage queue/TTL 和抖音 steady full refresh。 | 335→338 ownership 不回退；339 没有新增通用平台 ABI owner，设备矩阵仍独立验证。 |
| 340 | Direct Cold 在方向 API 短暂无结果、但 Scene/display bounds 已共同证明横屏时采用 provisional landscape workspace；横屏 fresh Mini entry 和白条预览统一到左上/右上。 | SpringBoard placeholder provider、Surface/input/owner gate、左右侧选择、Mini 自由拖动 Y 均保持原 owner；真机视频复测仍独立验证。 |

## 包身份

### 335 — Hook/value/Shell/初始 Router-Worker boundary

| 字段 | 值 |
|---|---|
| Package | `com.xcode.meiflow_0.8.8-335_iphoneos-arm64e.deb` |
| SHA256 | `064abb816a3b48c2563f406ec8b647fec2def0aeff18c2b8ba81449e686c0d32` |
| `MeiFlow.dylib` UUID | `8F4C8D71-61AD-3302-ACAD-DCD47FA1B535` |
| `MeiFlowCamera.dylib` UUID | `FA3FBDC0-97B2-36E1-AAA6-A190AC34BD8F` |
| Build | `./build.sh FINALPACKAGE=1`（本地产物） |

### 336 — Shell DTO + Router root state

| 字段 | 值 |
|---|---|
| Package | `com.xcode.meiflow_0.8.8-336_iphoneos-arm64e.deb` |
| SHA256 | `969e9e2222f0d43e69cb67a86df33363995edb2f8217fa220b8b3a086c9e29e1` |
| `MeiFlow.dylib` UUID | `00ACD216-8E98-3740-9B97-C6A0E6D2950A` |
| `MeiFlowCamera.dylib` UUID | `23CA7157-BCB6-31AC-8827-CB765CE01FB0` |
| Validation | Hook/Shell/Router focused tests通过；后续 337/338 全套回归覆盖当前最终代码 |

### 337 — Worker execution + canonical typed registry

| 字段 | 值 |
|---|---|
| Package | `com.xcode.meiflow_0.8.8-337_iphoneos-arm64e.deb` |
| SHA256 | `e8ad7a2894e50d8d9e10332f30061835e1f1f6faeea4013f05ee0e129811280a` |
| `MeiFlow.dylib` UUID | `AF73F477-1DC2-37EC-A241-9A4B2FCD04DD` |
| `MeiFlowCamera.dylib` UUID | `424C166B-BBD0-3B35-8B40-36CF5F38687F` |
| Validation | WorkerExecution/Router source guards、fixture、HardBoundary、构建通过；337 后续被 338 的 façade lookup/typed witness 增量取代 |

### 338 — Final façade lookup and typed lock witness

| 字段 | 值 |
|---|---|
| Package | `com.xcode.meiflow_0.8.8-338_iphoneos-arm64e.deb` |
| SHA256 | `d20c4c3f589649e6680fe079c0fa8bc75ad7d42a728da522fac74afc2e864d5d` |
| `MeiFlow.dylib` UUID | `710D9F9F-BF7C-3E86-B68E-349BBCC45BDE` |
| `MeiFlowCamera.dylib` UUID | `80623C26-23B4-3DF1-A3F8-F08F226039DC` |
| Validation | `unset DEVELOPER_DIR; bash tests/run.sh` exit 0；`./build.sh FINALPACKAGE=1` exit 0；`git diff --check` 通过 |

### 339 — Post-migration offline stabilization

| 字段 | 值 |
|---|---|
| Package | `com.xcode.meiflow_0.8.8-339_iphoneos-arm64e.deb` |
| SHA256 | `a9b4de6bb63888b2c27fd544d421be2fdccf9a25843e499baabaf8b0264e1955` |
| `MeiFlow.dylib` UUID | `C5BC2A46-A493-3D80-97DF-3AD95E7F3CDB` |
| `MeiFlowCamera.dylib` UUID | `1CEC5092-1C76-307F-8C1B-ECE61109D5D8` |
| `MeiFlowPrefs` UUID | `5991C3BF-AA1B-3D9F-BB88-827546C3B189` |
| Validation | 完整 `tests/run.sh` exit 0；Final 构建 exit 0；control/payload/arm64e/SHA/UUID 已核对 |

### 340 — Landscape cold startup and Mini entry geometry

| 字段 | 值 |
|---|---|
| Package | `com.xcode.meiflow_0.8.8-340_iphoneos-arm64e.deb` |
| SHA256 | `4aa6a9f692a3bcadd32ac21db588155e2874b791b59897fa6ca203eb4ab49242` |
| Embedded production source SHA256 | `2c6992c450783df3629113d16628c6df9b662f6cc8ff8b047b2bb98039c9747a` |
| `MeiFlow.dylib` UUID | `0C8A38C0-B468-3B43-9878-FD5DE01A52CE` |
| `MeiFlowCamera.dylib` UUID | `AA76005E-5566-340B-AACC-5418516F26C6` |
| `MeiFlowPrefs` UUID | `37367202-7683-3624-9208-9CEAE1BC834B` |
| Validation | TDD RED/GREEN、SmallWindow focused、完整 `tests/run.sh`、Final 构建、control/payload/arm64e/SHA/UUID 均通过 |

## 证据边界

- 本地 source/focused/full tests 证明源码和离线 fixture 的行为合同。
- Final build/package UUID/SHA 证明本地产物身份。
- 当前没有 340 对应的独立设备 loaded UUID、横屏 cold placeholder 首帧、横屏 Mini 上角、私有 ABI、方向/输入和跨 App E2E 回执，因此不能把本地包通过升级成真机通过。
- Xcode/Apple SDK license 已由用户接受，默认 `xcrun --find clang` 和默认 build 已可用；这解决的是本机工具链准入，不改变 RootHide、私有 ABI 或设备验证边界。
