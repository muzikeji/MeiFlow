# 0.8.8-344：统一诊断采集候选

> 后续状态：用户曾报告 344 诊断工具加载 libroothide 失败，实际签名检查发现缺少 RootHide 基础权限；用户随后确认 344 已安装成功、未测试。345 修复及验证范围见 [345 启动修复记录](RELEASE-0.8.8-345-ROOTHIDE-STARTUP.md)。下文保留 344 发布时的身份和验证范围，不能把旧验包“通过”解释为设备加载依赖已验证。

日期：2026-09-21。此页取代 342/343 的诊断草稿。344 已生成本地安装包并通过产物校验；尚未安装到手机，不宣称设备日志权限、私有日志 ABI、设置操作或相机问题已在本候选上实机通过。

## 产物身份

| 项目 | 值 |
| --- | --- |
| 文件 | `packages/com.xcode.meiflow_0.8.8-344_iphoneos-arm64e.deb` |
| 大小 | 1,010,666 字节 |
| 包 SHA-256 | `ee242ee7af8b597400665ca1676f69de707ce8695fd9317089046aad9ecff826` |
| 源码输入 SHA-256 | `65c43d5c31593f4b210ebb4fca796a83b25f97bb22af5068a09b3ba982e6257d` |
| 主插件 UUID | `66D3B41E-0DB3-3432-AF38-7F07FD14B631` |
| Camera UUID | `95706DDE-0B60-313D-A543-173775C11899` |
| 设置 bundle UUID | `C412F6B2-417F-3288-B5DE-5753F9A07E1C` |
| 采集工具 UUID | `C59E8F54-93E3-34CF-A377-20F4F1B9F028` |

四个二进制均核对为 arm64e、存在代码签名，嵌入版本及源码摘要与当前生产输入相符。12 个 plist、日志 entitlement、受限的设置端 libSandy profile 和安装/卸载脚本权限已检查。可复查：`python3 tools/verify_diagnostic_package.py packages/com.xcode.meiflow_0.8.8-344_iphoneos-arm64e.deb`。机器记录在相同目录下的 `.verification.json`；不把它当作设备 loaded UUID。

## 唯一生产链路

```text
Preferences / MFDiagnosticSettingsUI
  → MFDiagnosticClientTransport（独立串行命令队列）
  → com.xcode.meiflow.diagnostics.ipc（只给 Preferences 授权）
  → root launchd 工具 meiflow-diagnostics / MFDiagnosticCollector
      → 同一可执行文件的 --stream 子进程
      → LoggingSupport 的实际可用 activity-stream / event-decoder ABI
      → stdout/stderr 原始字节先落盘
      → 独立解析索引、状态和来源计数
      → 停止、尾部排空、状态快照、异常报告、SHA-256 清单
  → 按文件、按偏移导出并复核哈希
  → ZIP64 完整归档 → 系统分享菜单
```

没有在 SpringBoard 中运行另一份采集器，没有项目全局 NSLog 重定义，没有相机进程文件 writer。主插件、Camera 和设置仅增加事件驱动的身份报告；Camera 的采集开始快照只读取现有 hook 是否仍为本模块，不重新安装 hook、不改变后台相机放行结果。

`Diagnostics/main.m` 拥有唯一 SessionStore 和子进程生命周期；`MFDiagnosticLogSource` 拥有 pipes、排空和子进程回收；`MFDiagnosticSessionStore` 拥有持久会话与文件；UI 不以偏好开关代替服务器实际状态。旧诊断 IPC、logger、collector 和旧 profile 已退出生产集合，旧设置源码和对应断言已移除。

## 收集范围与完整性

采集不按功能、进程或关键词过滤，请求日志源提供所有进程的 info/debug 记录。MeiFlow 计数是索引标签，不是原始数据过滤条件。原生日志 factory 按实际方法签名探测，优先 `activityEventFromStreamEntry:`，不会复制旧版本私有结构体布局来猜偏移。

不开产品层面的时长、大小、报告数量和导出配额。不自动清理旧报告。无效 UTF-8、超长行或索引解析失败不会删除已收到的原始字节；解析问题、源端 loss 记录、序列缺口和写入失败保留在报告中。关闭开关后先请求日志源停止，等待其结束和两条 pipe 排空，不再固定两秒强杀尾部。

报告包含 `system.ndjson`、`system-stderr.log`、开始—结束时间命名的事件索引 `.log`、`metadata.json`、`export-manifest.json` 和操作说明。能够读取时附加开始/结束的 MeiFlow camera-state、production-report/history 快照；停止时检查相关时段的顶层系统异常报告。未找到、无权限、延迟产生的附件明确属于证据缺口，不能认为系统没有发生异常。

导出使用流式分块、ZIP64 和每个原始文件的长度/SHA-256 核对，不把大日志一次装进设置进程内存。32 KiB 是传输块大小，不是导出上限。查看页面展示报告来源与完整性元数据；完整日志走归档分享，不用有限文本预览冒充全量。

`complete=true` 仅表示该次采集器正常停止、已收到可读事件、未观察到解码错误/序列缺口/源端 loss，且保存与哈希核对完成；它不证明 OS 输出了每一个事件。原始文件是该日志源实际输出的完整字节，不是系统内部尚未输出的二进制日志存储。系统脱敏、权限不足、源端丢失、磁盘故障、进程异常和重启尾部不能被保证恢复。不会改变系统隐私配置，不录音、不录屏、不自动上传。

## 验证

- `sh tests/MFDiagnosticCaptureTests.sh`：真实 Store、pipe、CFMessagePort collector 请求/回包、旧会话 stop 拒绝、异常源退出、原始字节和哈希检查通过。
- `MF_DIAGNOSTIC_LARGE_TEST=1 sh tests/MFDiagnosticCaptureTests.sh`：4 GiB + 37 字节的实际 ZIP64 归档及 CRC/文件大小读回通过；不是只检查常量是否设为零。
- 本机 LoggingSupport 自进程 smoke test：实际收到测试 marker、退出 0、无 decoder error；只验证 Mac 上的日志 SPI，不替代手机测试。
- iOS 构建已产出上述包，产物验证脚本退出 0。安装脚本权限在隔离 build copy 中处理，独立工具的 signing entitlement 路径已修正。
- 完整 `bash tests/run.sh` 最终退出 **0**，记录：`device-access/offline-344-tests-final.log`。新增相机身份 reporter 需要同时链接进旧测试夹具；已补齐测试接线，生产包不依赖该夹具。`git diff --check`、安装脚本 shell 语法和当前 release 链接检查通过。

## 安装与第一轮测试

1. 安装 344 的完整 deb，确认安装器没有 postinst 错误，再按现有 RootHide 流程重载并重新打开设置和目标 App。不在采集过程中重载。
2. 设置 → MeiFlow → 诊断日志采集，开启。等待状态显示“采集中”和系统事件计数后开始操作；“等待系统日志源”不等于已经收到日志。
3. 先测一次已知相机对照：全屏正常 → Lightweight 保持到异常出现 → 切回全屏 → 退出。记录每步和首次异常的相对秒数，无须重新填写已知硬件信息。
4. 返回设置关闭开关，等报告离开“归档中”，进入诊断日志报告，分享完整 ZIP。部分采集也应导出，stderr/来源字段能解释采集本身为何失败。
5. 仅重载 SpringBoard 不证明 mediaserverd 已重新加载 Camera dylib。报告中的发送方 UUID/身份才是证据；不把新文件存在等同于加载成功。先保留首次报告，再决定是否需要针对媒体进程重载。

本候选的目的为建立可复核的证据链，未声称修复“小窗相机约两秒后模糊/疑似停帧”。相机真实放行、Scene 所有权和角色业务逻辑保持不变。
