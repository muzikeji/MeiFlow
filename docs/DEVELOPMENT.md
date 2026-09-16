# MeiFlow 当前开发状态

核对日期：2026-09-16。当前基线候选为 `0.8.8-332`；本页描述当前工作树和本次重新验证结果。旧候选、旧包和旧设备结论只通过 [`history/`](history/) 引用，不覆盖当前源码。

## 当前基线

- 支持范围：iOS `17.1.1`、RootHide、`arm64e`。
- 主包身份：`com.xcode.meiflow`，主动态库 target 为 `MeiFlow`。
- 独立媒体 target：`MeiFlowCamera`，仅注入 `mediaserverd`。
- 设置 bundle：PreferenceLoader 子项目。
- 主 IPC：`com.xcode.meiflow.ipc`；QuickReply 另有 QQ、微信、抖音三组平台端口。
- SmallWindow：SpringBoard root/worker/registry，当前按 bundle 保存单一 Session 记录。
- 当前平台边界：微信、QQ、抖音支持 QuickReply；抖音极速版仅作为 Barrage 来源。

精确接线见 [`ARCHITECTURE.md`](ARCHITECTURE.md)，业务状态和取消合同见 [`BUSINESS-CONTRACTS.md`](BUSINESS-CONTRACTS.md)，长期约束见 [`CONSTRAINTS.md`](CONSTRAINTS.md)。候选身份、源码摘要、验证和包信息见 [`BASELINE.md`](BASELINE.md)。

## 本轮整理

- 将工作树身份从 `0.8.8-331` 收口为 `0.8.8-332`。
- 把当前事实、历史证据、设备边界和构建身份分开记录。
- 删除已完成且无当前入口引用的旧执行计划；保留唯一设备/ABI/失败证据。
- 保留 QQ、微信、抖音的 identity、inventory、unread、empty-state 和 native route 隔离。
- 不把历史 330/331 包或设备记录外推为 332 结果。

## 当前验证状态

本轮已经执行：

```text
sh -n build.sh tests/run.sh
DEVELOPER_DIR=/Library/Developer/CommandLineTools /usr/bin/git diff --check
sh tests/MFResponsibilitySliceSourceTests.sh
sh tests/MFSmallWindowUnifiedArchitectureSourceTests.sh
sh tests/MFBarrageAdmissionDedupSourceTests.sh
```

2026-09-16 本轮完整 `DEVELOPER_DIR=/Library/Developer/CommandLineTools bash tests/run.sh` 已退出 0。当前工作树已完成一次 332 Final 构建；为让最终包嵌入唯一基线 HEAD，提交后还会从同一源码重新构建，最终包回执见 [`BASELINE.md`](BASELINE.md)。

## 仍然不能从本地构建推出的结论

本地源码测试和包构建不能证明 RootHide/libSandy 授权、私有 Scene/FrontBoard ABI、真实 Surface 首帧、方向/输入 owner、跨 App 返回、相机私有 hook 或当前候选设备 E2E。332 的设备验收必须绑定包文件、主 dylib UUID、设备安装记录、连续日志窗口和操作步骤。

## 后续风险

历史架构审计中列出的重复启动责任、微信 transient-unready、抖音 full-load 重试与 authoritative-empty、Barrage admission 前去重、多 Scene 可见控制器选择等问题仍按源码逐项复核；它们不能因为文档整理或包生成而被标记为已修复。
