# 191 Account-Scope Metadata Discovery Evidence

日期：2026-08-30（Asia/Shanghai）
状态：P1B-1 191 source/package complete；device evidence not collected；192 STOP。

## 范围与非行为边界

本记录只封存提交 `1e6ca71fff62302ff206cdff3d86a8e18c78e9ba` 的源码、macOS host/offline
测试和 Final RootHide arm64e 包审计事实。191 新增的是 receiver-free account-scope runtime metadata
scanner，以及 QQ/抖音各自独立的 metadata probe；它们记录有界的类/成员元数据和终止原因，不读取或记录
账号值，不调用候选 getter/selector，不把结果交给 transport、Store、Dock、route、activation、publication、
eligibility 或 UI 行为。

源码 guard 是静态范围/隐私合同检查；macOS host 可执行测试只证明 scanner 模型在合成 runtime 上的行为；
Final 包审计只证明本地构建产物的身份、结构和链接事实。这些证据都不证明 iOS 私有 ABI 存在、目标 App
触发 probe、callback 到达、设备稳定性或任何产品行为恢复。

本任务没有上传或安装包，没有 SSH、iproxy、syslog、SpringBoard reload，也没有设备或外部状态变更。

## 源码提交与变更文件

- 执行起点：`2883e26681071aba4e6a89574b7eba14bab7596a`
- 191 source/package 提交：`1e6ca71fff62302ff206cdff3d86a8e18c78e9ba`
- 分支：`codex/meiflow-stabilization-08859`
- 构建前 `git status --short`：空
- 构建后、证据文档创建前 `git status --short`：空
- `git diff --check`：exit 0

从执行起点到 191 source/package 提交的实际变更文件共 21 个：

```text
M Makefile
A QuickReply/MFAccountScopeMetadataScanner.h
A QuickReply/MFAccountScopeMetadataScanner.m
A QuickReply/MFDouyinAccountScopeMetadataProbe.h
A QuickReply/MFDouyinAccountScopeMetadataProbe.m
M QuickReply/MFPlatformQuickReplyRuntime.m
A QuickReply/MFQQAccountScopeMetadataProbe.h
A QuickReply/MFQQAccountScopeMetadataProbe.m
M control
A tests/MFAccountScopeMetadata191BoundarySourceTests.sh
A tests/MFAccountScopeMetadataScannerSourceTests.sh
A tests/MFAccountScopeMetadataScannerTests.m
M tests/MFApplicationUnderlayBootstrap186SourceTests.sh
M tests/MFAtomicBootstrapReveal184SourceTests.sh
M tests/MFBootstrapHandoff182SourceTests.sh
M tests/MFColdBootstrapHandoff185SourceTests.sh
M tests/MFCrossAspectPresentation183SourceTests.sh
A tests/MFDouyinAccountScopeMetadataProbeSourceTests.sh
A tests/MFQQAccountScopeMetadataProbeSourceTests.sh
M tests/MFWorkspaceOrientationCleanControlSourceTests.sh
M tests/run.sh
```

## 聚焦与全量验证

验证目录：`/private/tmp/meiflow-088191-verify.03FpiW`。下列命令均在冻结源码提交上新鲜执行并返回 0：
四个 source guard、Task 1 的 scanner host 编译/执行、`./tests/run.sh` 和 `git diff --check`。空日志表示命令
成功且没有标准输出/错误输出，不表示未执行。

| 日志 | bytes | lines | SHA-256 |
| --- | ---: | ---: | --- |
| `scanner-source.log` | 0 | 0 | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` |
| `qq-probe-source.log` | 48 | 1 | `18cf184d76d13f62262b558566d503af485c0c127858292808dfbafff0106cb5` |
| `douyin-probe-source.log` | 52 | 1 | `40916d75b9e4dfc45b5269e3b0117e97680fd80917e4ac0835cbfd63cce5797c` |
| `boundary-source.log` | 55 | 1 | `1438eca83a708d84722c7ff559361ca5333cbc0448c2f06acf1b5b6e6a5c9d4d` |
| `scanner-host.log` | 0 | 0 | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` |
| `tests-run.log` | 55092 | 258 | `4555cdd1a6070a2b533d334620cf22c84001b8df0745eacdb73480dc6d263feb` |
| `build-final.log` | 12133 | 141 | `5d183bc4465b80aca3b1e0bcb740841ca93aed142c7771bc53ecdd6affd836c6` |
| `generated-packages.txt` | 57 | 1 | `f9f9283840791b694b1f066e0c6884002e8f6fec6c13c157618980b41c2cdba8` |

`generated-packages.txt` 只有一行：
`packages/com.xcode.meiflow_0.8.8-191_iphoneos-arm64e.deb`。构建前历史包清单为 26 行（166–190，
含 188 debug），`1490` bytes，SHA-256
`3671021c34f40fe863894d492c70539ba866634e21e98572d72a3de3f2cd451b`；构建后清单为 27 行，
`1547` bytes，SHA-256 `4ea040a027b6826dad45b661d3cc8e43b3126f2e6036e3511e846e192e1fe80d`。
历史路径缺失差异为 `0` bytes / `0` lines / SHA-256
`e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`。

## Final 191 包身份与结构

- 构建命令：`./build.sh FINALPACKAGE=1`
- 包路径：`packages/com.xcode.meiflow_0.8.8-191_iphoneos-arm64e.deb`
- 大小：`810170` bytes
- SHA-256：`2cf332570bdd93a91abc83de74b08ead28553f5b797b24c7e3a3a64ccc1e59ae`
- 审计目录：`/private/tmp/meiflow-088191-package-audit.8rJqj8`
- 审计工具边界：只用 `ar` + `tar` 展开；没有调用 `dpkg-deb`

`ar t` 实际成员与预期逐行相同，差异为空：

```text
debian-binary
control.tar.gz
data.tar.lzma
```

control 的实际字段：

```text
Package: com.xcode.meiflow
Depends: firmware (>= 17.1.1), firmware (<< 17.1.2), mobilesubstrate, com.opa334.libsandy, preferenceloader
Architecture: iphoneos-arm64e
Version: 0.8.8-191
Installed-Size: 2828
```

## Mach-O、plist 与符号审计

主 dylib 和 Prefs executable 均由 `file` 识别为 `Mach-O 64-bit dynamically linked shared library arm64e`：

| 目标 | UUID | platform | minOS | SDK |
| --- | --- | --- | --- | --- |
| `Library/MobileSubstrate/DynamicLibraries/MeiFlow.dylib` | `9FFF4450-8478-3082-B831-3DB842F2AB34` | IOS | 17.1 | 26.2 |
| `Library/PreferenceBundles/MeiFlowPrefs.bundle/MeiFlowPrefs` | `8C3A2D0B-1104-3B5C-B5A4-6937A41CB1FC` | IOS | 17.1 | 26.2 |

从 target tar 动态发现并以 `plutil -lint` 检查的 8 个 plist 全部返回 `OK`：

```text
Library/MobileSubstrate/DynamicLibraries/MeiFlow.plist
Library/PreferenceBundles/MeiFlowPrefs.bundle/Info.plist
Library/PreferenceBundles/MeiFlowPrefs.bundle/Root.plist
Library/PreferenceLoader/Preferences/MeiFlowPrefs.plist
Library/libSandy/MeiFlow.plist
Library/libSandy/MeiFlowQuickReply.plist
Library/libSandy/MeiFlowQuickReplyDouyin.plist
Library/libSandy/MeiFlowQuickReplyQQ.plist
```

原计划符号谓词搜索字面量 `MFAccountScopeMetadataScanner`，实际首次返回的 probe 行中没有该字面量，
随后 `> 0` 门禁返回非零。冻结源码的 scanner 是 free functions + model classes，没有名为
`MFAccountScopeMetadataScanner` 的 umbrella class/function；同一构建日志实际包含
`Compiling QuickReply/MFAccountScopeMetadataScanner.m (arm64e)`，同一 dylib 的 raw `nm -m` 也包含
`_MFAccountScopeMetadataScanRuntime` 和 scanner models/constants/functions。因此没有修改源码或重建包；修正后的
精确导出门禁在同一 dylib 上得到以下 5 行，且每种要求的 exact count 均为 1：

```text
external _MFAccountScopeMetadataScanRuntime
external _OBJC_CLASS_$_MFDouyinAccountScopeMetadataProbe
external _OBJC_CLASS_$_MFQQAccountScopeMetadataProbe
external _OBJC_METACLASS_$_MFDouyinAccountScopeMetadataProbe
external _OBJC_METACLASS_$_MFQQAccountScopeMetadataProbe
```

Makefile/source guards 同时保持 scanner、QQ probe、Douyin probe 的 compile-once/source-membership 证据；链接符号只
证明对应对象进入该包，不证明设备 runtime 执行。

审计文本输出的完整性：

| 文件 | bytes | lines | SHA-256 |
| --- | ---: | ---: | --- |
| `ar-members.txt` | 43 | 3 | `8a229182dbf5b153e4284ff555cc2c218102dafb4d0a0ea8a6e5366ded45c6b8` |
| `expected-ar-members.txt` | 43 | 3 | `8a229182dbf5b153e4284ff555cc2c218102dafb4d0a0ea8a6e5366ded45c6b8` |
| `ar-members.diff` | 0 | 0 | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` |
| `control-fields.txt` | 205 | 5 | `af6faa2abe4041b3bd85698de4004e52643e55b33b261e2826def01baf90eaab` |
| `payload-plists.txt` | 843 | 8 | `ba7300534661a09230890d4c5733373b46df53dc5cd49dc479d24f6d4cadaf25` |
| `plutil-lint.txt` | 875 | 8 | `480abe28298c342aadad463b37193bc6a5fecc7c74c7004ff7d786bd758ddef2` |
| `file.txt` | 344 | 2 | `89974da47540d9b59ade992f872583c297d5187e4d6bded71f85417849401935` |
| `uuid.txt` | 332 | 2 | `3a921d1b02df349149d4044ad2fbee886f6f2b64f16c8ec7e6abd4e0fe76dd76` |
| `main-vtool.txt` | 255 | 10 | `db7decfef27f6881e775951cc975f1bba5c79fc5936fb6cf99dc4f3852e1d95f` |
| `prefs-vtool.txt` | 259 | 10 | `07a8bc155c5f3c0292ca0602e231f2191416c1c767e7d974cd59bca1fc04cf3c` |
| `account-scope-symbols.txt` | 457 | 5 | `779baa6df62958a57efc8e95118b331ff3339289396b4bbd729fc5d3100a74e3` |
| `package-bytes.txt` | 66 | 1 | `e44cad877ab8ccd2af5f90d9010210d86d0808b77adf8f6e85f6db6db62a4a8b` |
| `package.sha256` | 123 | 1 | `1b7f8e90fdfebdd7ddd40e63392c1f26ad9c5af71fac382ac5042cf3b4c71876` |
| `protected-domain.diff.txt` | 0 | 0 | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` |
| `nm-raw-diagnostic.txt` | 72039 | 863 | `da2e9fe4128ad705c9d4b0df8a177a4983861432ecb59060c87c671c840d4fea` |
| `nm-stderr-diagnostic.txt` | 0 | 0 | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` |

## 受保护域差异

针对 baseline `f887deaa4bb19cc7e344b1992ed1230237ac772b` 和计划列出的 transport、Store、Dock、
微信 adapter/probe、QQ/Douyin 既有 adapter pipeline、SmallWindow、`Tweak.xm`、`MFVersion.h` 运行
`git diff --name-only`，实际输出为空（`0` bytes / `0` lines；SHA-256 为标准空文件哈希
`e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`）。

## 设备证据与平台分类

- Device evidence state: **not collected**.
- QQ classification state: **not classified**.
- Douyin classification state: **not classified**.
- Per-platform classification state: **not classified**.

以上是当前精确状态，不是 account candidate 结论；本记录不包含候选类、selector、property 或账号值猜测。

## 192 hard stop

**192 STOP。** 当前没有设备证据、没有 QQ/抖音逐平台分类，也没有 192 的源码、构建、安装、上传或设备操作。
191 的 source/offline/package 完成状态不授权进入 192，也不授权任何 behavior mutation。
