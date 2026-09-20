# 2026-09-19 338 回归与 339 离线稳定性审计

本文以当前工作树的 `Makefile`、filter plist、`control`、`Tweak.xm:%ctor` 和实际生产调用链为准。审计起点是用户对 338 的三个现象描述：SmallWindow 普遍打不开、微信冷启动小窗页面丢失、微信头像 Dock 不显示。设备当前不可连接，因此本文只关闭能够由源码和离线行为夹具证明的问题；不会把构建、包结构或用户自行安装升级成当前设备 E2E。

## 症状与源码结论

| 用户现象 | 源码结论 | 339 处理 | 证据边界 |
| --- | --- | --- | --- |
| SmallWindow 普遍打不开 | `LightweightClientAndShell` 同时要求 `miniTargetEmpty` 与 `miniSystemOwnerArmed`；生产中 Mini owner 在 target 为空时不会 armed，因此正常 Lightweight 在稳定合同阶段必然被拒绝并关闭 | Lightweight 改为要求自己的 bottom-double-tap/lightweight owner；MiniShield 继续要求 Mini owner | 确定源码根因、旧代码 RED、聚焦与完整离线 GREEN；仍需设备打开矩阵 |
| 微信冷启动页面丢失 | 共享 SmallWindow 的上述 Lightweight 拒绝足以解释“页面出现后被关闭”；没有源码证据证明 HookCoordinator 或微信 identity reader 是第二个回归根因 | 由通用 Lightweight 修复覆盖；Scene host ambiguity 继续 fail-closed，没有为微信猜 host | 这是源码因果映射，不是设备时序确认 |
| 微信头像 Dock 不显示 | 首轮 session/username 可完整，但 `CContact` 或真实头像可能暂未就绪；Probe 仍把 `invocationFinished` 置为 YES，之后没有前台/未读/重连事件就不会恢复 | Producer 返回 display projection readiness；metadata-only membership 仍发布但让同一 generation 的 6 次有界启动轮次继续，直到 exact contact + 真实头像就绪或耗尽 | contact/avatar 两类旧代码 RED、生产路径 fixture GREEN；私有 ABI 和真实冷启动耗时待设备验证 |

共享 host selector 仍只接受唯一前台 normal host。它会在多个 key window、无 key 且多个 normal fallback 时拒绝；目前没有设备事实证明微信冷启动当时属于该状态，因此没有为了症状而放宽这一安全边界。

## 同轮关闭的其他源码缺陷

| 缺陷 | 根因 | 修复后的合同 |
| --- | --- | --- |
| Barrage host replacement/geometry 变化可能越界 dequeue | `prepareForegroundOverlayView` 可同步 `cancelAndClear`，调用者却继续删除准备前捕获的 head | 准备后重新验证捕获事件仍是当前 head；TTL 在 label/动画前检查，过期 head 继续 drain，fresh successor 仍可 no-host retry |
| Router retained task 保存后立即丢失 | root/worker façade 已指向 Router 的同一 map，旧双 map cleanup 在 root 保存后又从 worker 视图删除同一 entry | WorkspaceFull retire、closed-keepalive、external takeover 只写/清 canonical Router map；mismatch 与普通 closed 仍显式清理 |
| 隐藏祖先下的 remote layer 被当作 live | SurfaceProbe BFS 只检查节点本身，不传播 view/layer 祖先的 hidden/alpha/opacity | 两条 BFS 都携带 ancestor visibility；staging root 的 reveal 仍由外层 Presenter 合同负责，不在 descendant probe 重复判断 |
| 微信通知 lookup 在可恢复状态被终结 | 空 `notificationIdentityRecords` 一律返回 `not-ready`，transport 只会为 `not-found` 等待更高 revision | never-ready/confirmed-unavailable 仍返回 `not-ready`；publication in-flight 和 confirmed available empty 返回 `not-found`；TTL 与 process generation replacement 仍终结旧请求 |
| 抖音 bootstrap 成功后 inventory 永久不刷新 | native update 在 `douyinGlobalBootstrapComplete/fullSucceeded` 后直接返回，authoritative-empty 分支也因此不可达 | 新的纯 refresh policy 分离 requested/active/committed revision 和持久 full-commit 证据；稳态新增、部分删除、全删都重新收敛，旧 publication 保留到 final-full 提交，旧 callback 不能提交新 revision |

## 架构复核

- 338 的 HookCoordinator、Shell DTO/probe、Router、WorkerExecution 和 FacadeLookup ownership 拆分继续保留；339 没有把 QQ、微信、抖音私有 ABI 合成一个状态机。
- Router 是 retained background task 的唯一 owner。Worker 的兼容属性只是 façade，不是第二份字典。
- `MFSmallWindowSurfaceProbe` 只拥有只读、bounded hierarchy evidence；Presenter 仍是 UIKit mutation owner。
- 微信 native membership、display assets 和 activation readiness 是三种事实。没有头像可以保留成员和通知 identity，但 Dock 不显示该头像；route 未就绪通过 `activationAvailable=false` 表达，不阻止成员显示。
- 抖音 `MFDouyinInventoryRefreshPolicy` 是平台专属纯值合同；它没有改变 QQ/微信 live-v2、抖音 legacy Store 或 native route 的隔离。

## 测试入口清理

`tests/run.sh` 现在只执行一次 HookCoordinator source test，并补入当前生产合同的 SceneHost、SmallWindow validator、WeChat identity reader、Douyin retry/steady refresh、Barrage admission、native application router、retained alias、Surface ancestor、WeChat display readiness 和 notification readiness 测试。

目录中仍存在没有进入当前 runner 的历史/诊断脚本。文件名不是生产证据；例如旧 `MFQuickReplyConversationRegistrySourceTests.sh` 仍要求已退役的 `MFWeChatConversationAdapter.m` 进入 Makefile，`MFAccountScopeMetadataScannerSourceTests.sh` 仍要求已退出生产的 scanner 接线。不得为通过这些休眠断言而把退役实现重新编译进产品。

## 339 验证结果

| 层级 | 结果 |
| --- | --- |
| 源码复现 | 7 条生产缺陷均有旧代码失败证据或确定状态矛盾 |
| 聚焦离线 | SmallWindow、Barrage、Surface、WeChat、Douyin 和 transport 聚焦测试通过 |
| 完整离线 | `env -u DEVELOPER_DIR bash -o pipefail -c 'bash tests/run.sh 2>&1 \| tail -n 120'` 退出 0 |
| Final 构建 | `./build.sh FINALPACKAGE=1` 退出 0 |
| 包 | `packages/com.xcode.meiflow_0.8.8-339_iphoneos-arm64e.deb` |
| SHA256 | `a9b4de6bb63888b2c27fd544d421be2fdccf9a25843e499baabaf8b0264e1955` |
| Embedded production source SHA256 | `1fefb2d1c37380abf4b7911deeb97fb202c01dd1b4e999ef139aa560aff6ac4d`，与当前生产输入重算一致 |
| `MeiFlow.dylib` | arm64e；UUID `C5BC2A46-A493-3D80-97DF-3AD95E7F3CDB` |
| `MeiFlowCamera.dylib` | arm64e；UUID `1CEC5092-1C76-307F-8C1B-ECE61109D5D8` |
| `MeiFlowPrefs` | arm64e；UUID `5991C3BF-AA1B-3D9F-BB88-827546C3B189` |
| 设备 | 未执行；没有 339 loaded UUID、私有 ABI、Surface 首帧或交互结论 |

## Xcode 工具链事实

本机 `xcodebuild -license check`、`xcode-select -p`、`xcrun --find clang` 和 `xcodebuild -version` 均退出 0；当前开发目录为 `/Applications/Xcode.app/Contents/Developer`，clang 来自 Xcode default toolchain，版本为 Xcode 27.0。`xcodebuild -checkFirstLaunchStatus` 仍单独返回 69 且无错误文本，但完整测试和 Final 构建都使用默认 Xcode 工具链成功，因此它不是当前项目的硬性 license/build blocker，也不能再被文档描述成“license 未接受”。

## 仍需设备核对

后续有连接时，应绑定 339 包 SHA/loaded UUID 和连续日志，至少执行：普通 App 冷/热打开为 Lightweight、Mini/EdgeHidden 交换、微信冷启动页面、微信无外部事件的头像恢复、微信 confirmed-empty 通知 lookup、抖音新增/部分删除/全删、Barrage 无 host TTL 与 host replacement。设备失败时再以对应状态日志决定是否调整 timeout、私有 ABI 或 host selection；当前不预先放宽 fail-closed 合同。
