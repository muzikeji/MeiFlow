# MeiFlow 当前源码与验证基线

更新时间：2026-09-23。审查对象是包含未提交／未跟踪内容的工作树，不是单独的 HEAD。

## 身份

| 项目 | 当前值 |
| --- | --- |
| control 版本 | `0.8.8-353` |
| 支持环境 | iOS 17.1.1 / RootHide / arm64e |
| HEAD | `24d9935dfd011858a2cc9ef2aa88e7a961d42f84` |
| 工作树与 353 包共同的 source SHA-256 | `200b029acf78836619683f2f30e4dc3beb77c3942bd94cf6cd0932a3643ab2f6` |
| 353 deb SHA-256 | `de05c4098d9e34930a93134cd4795aa57239d8feb8e7b735a0b4b305a2cc7ecc` |
| deb 大小 | 1,039,066 字节 |
| 主插件 UUID | `FAFBD709-5197-3287-9AD4-8C7C258F49C7` |

本轮重新计算 source hash，与已有 353 verification JSON 一致。该摘要按项目脚本覆盖源码／配置／资源，排除 docs、tests、packages 等；它不是整个文件树或全部依赖的可重现构建证明。

## 当前构建统计

由 `python3 tools/audit_current_architecture.py` 在本工作树重算：

| 指标 | 数量 |
| --- | ---: |
| MeiFlow 主 target 编译输入 | 166 |
| MeiFlowCamera 编译输入 | 5 |
| MeiFlowPrefs 编译输入 | 12 |
| meiflow-diagnostics 编译输入 | 5 |
| 四目标去重后的编译单元 | 178 |
| 项目内引号 include 闭包 | 407 文件 / 108,206 行 |
| Service 本体与 20 个 `.inc` | 14,386 行 |
| Service 中 self/worker.context 直接赋值静态匹配 | 259 处 |
| 产品目录内不在该闭包的 `.m/.mm/.c/.xm` | 21 文件 / 12,742 行 |

同一源文件可用于多个 target，四目标数量不能直接当成独立实现总数。引号 include 闭包不处理全部预处理分支，也不是调用可达性或覆盖率。唯一未在工作树解析的引号 include 为 `MFBuildIdentity.generated.h`，由隔离构建生成，不是已确认漏依赖。非生产集合可能仍被测试使用，不自动授权删除。

## 验证分层

**既有 353 发布记录：** 完整回归、Final 构建、包结构及签名校验通过，见 [353 记录](RELEASE-0.8.8-353-PREPARED-RECEIVER.md)。本轮没有重新构建、安装或执行完整设备矩阵。

**本轮重新执行：** RouterWorker source test、WorkerExecution source test、WorkerExecution fixture、PreparedReceiver353、VisualMonitor353、HandoffWorkspaceLifecycle 和 FullscreenWorkspaceIssuance 七个既有脚本均退出 0。前三项不能统称运行时集成测试；WorkerExecution fixture 主要验证自建文本数据和 API 名称。VisualMonitor353 产生 `CADisplayLink` 与 QuartzCore 同名类警告，其结果需注明夹具歧义，不能忽略警告后扩大结论。后两项重新验证了真实生命周期边界与全屏请求派发，不证明设备无黑帧。

**本轮新增审查见证：** [Router 生命周期脚本](evidence/ARCH353-router-lifetime.sh) 提取未改动的实际 `detachWorker:`，受控复现 Router 先释放时 Worker↔facade 保留；normal、same-reregister、replacement 是对照。脚本退出 0 表示预期审查现象被观察到，包含缺陷复现，不是产品通过。

**设备状态：** 用户已反馈 Mini ↔ Lightweight 无黑场，及前序相机、布局等功能正常。原生全屏边界在 352 录屏仍有黑帧，353 为后续修补候选；本轮没有收到／验证 353 新录屏，不声明无缝已验收。

本轮只更新文档和 docs/evidence 内审查见证。生产源码、control、资源、353 包不变；未 commit、tag、push、安装或重载。
