# 独立诊断采集

核对日期：2026-09-23。当前只有一套用户采集入口，不再使用 342/343 的并行草稿作为部署说明。

## 接线

```text
Preferences：MFDiagnosticSettingsUI / MFDiagnosticClientTransport
    ↔ 诊断 CFMessagePort 与专用 libSandy profile
    ↔ meiflow-diagnostics 独立服务
        ├─ MFDiagnosticSessionStore：原始输出、索引、状态、快照
        └─ MFDiagnosticLogSource → 本机原生日志源子进程
报告分块读取 → Settings 侧 ZIP64 归档与文件长度/哈希清单
```

日志开关启动的是设备时段采集，不是仅相机或仅 MeiFlow 文本过滤。退出设置不结束会话；关闭时先停源、排空尾部再完成报告。不设置产品时长、累计字节、报告数量和导出配额，不自动删除旧报告。消息／读取分块仍有安全边界，不等于裁剪完整报告。

SpringBoard production-report/history 是业务状态快照，不是第二个诊断 service。系统日志、插件事件与状态快照互补，不应因为都含事件就删除其中一类。

## 失败与验收

采集状态必须区分等待日志源、已收到可读事件、停止中、完成与 partial。磁盘、日志源退出或无法读取附件不能静默伪装成功。校验清单仅保证已归档文件的一致性，不证明 OS 每条内部信息都可获得。

不自动上传、不录屏录音；原始设备日志仍可能包含其他进程输出的私人信息。删除和全量重置需要用户明确操作。

构建由本目录 Makefile 和根 build.sh 接入。postinst 的 preflight、共享 service-control 与版本/源码/UUID 健康检查属于部署层，不等于真正采集或业务成功。当前身份与验证见 [BASELINE](../docs/BASELINE.md)。
