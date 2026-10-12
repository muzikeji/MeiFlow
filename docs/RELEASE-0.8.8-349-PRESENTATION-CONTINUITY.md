# 0.8.8-349：横屏最终布局、冷启动连续性修正与全屏交接证据

核对日期：2026-09-22。范围限定为用户提出的 P0/P1，以及 P2 的只读诊断；不安装、重载手机，不修改相机放行、Scene 所有权或三平台会话业务。

## 基线和输入

连接已恢复到 `/Users/<user>/Documents/MeiFlow`。修改前实际源码输入摘要为 `72f49ed276552d9c943ce126bcfaa028feffe5665b4c7a4d64fe713519eafebd`，与包 348 及用户上传的 30F8C546 日志一致。不是用旧 345 相机记录推断本次代码。

输入：`2026-09-22_14-21-59-037__2026-09-22_14-22-26-231_30F8C546.zip`，SHA-256 `f24580adda325ca02e14b2a35e476fdcbcf1f4b8aa95b5d4f68744685127b9f2`。该上传文件在对话运行环境，不把本文当作原始日志备份。

该次微信已有 Scene 入窗的计划 content X=112.0751828695 pt，最终物理框却为 `{{326.1911843121,6},{199.6176313757,381}}`，scale=0.994778067885，中心为横屏显示中心 `(426,196.5)`。后打开 com.tencent.jkchess，不能据此认定后者导致先前微信的位置异常。横屏目标冷启动占位壳为最终尺寸的 0.70 倍，随后重绑和 live 显示改变了位置、缩放。

## P0：修正最终 reflow 对正确位置的覆盖

`MFSmallWindowShellPresenter.m` 的 `updateForSceneSize:reason:` 先生成几何并执行 `reloadGlobalLightweightGeometry`，随后 `contentGeometry.valid` 分支又恢复另一份内存 profile，或取 x/y=0.5，并执行另一套减 12pt 的安全区缩放。该分支按旧源码执行时，测试重现 x=326.19118431，与设备值一致。

349 保留内容尺寸和原生布局更新，但横屏 workspace 不再执行后面的 portrait content-profile 定位块。横屏位置由同一产品计划/已保存横屏位置恢复负责；内容到达不是重新居中的用户意图。不会通过再次减少 Dock 间距常量或销毁 Scene 修位置。

明确的保存位置、缩放、Mini 和竖屏配置不清空。不把所有 x=0.5 自动认定为错误保存值；若某设备此前已将错误位置写入磁盘，先根据新报告的 profile 字段判断，不能抹掉用户手动位置。现有按内容方向隔离的键和 348 一次迁移语义保留。

## P1：修正占位到 live 的确定性不连续

1. 首次 attach 尚未将 root 加入 window，旧 restore 通过 `root.window.screen` 读取零安全区域，错误地将合法计划缩放夹至 0.70。349 在无稳定挂载坐标时不执行该恢复。
2. window 挂载、layout 完成后，壳仍为透明；从原 physical plan 重新转换默认中心，再恢复偏好、缩放和 Mini 目标。不能复用挂载前的 provisional local center，否则物理 Y 仍会错位。
3. 内容重排期间，只要仍有 native startup view 且不是 EdgeHidden，维持占位可见。`hostRevealed` 与 `clientLayerRevealAuthorized` 不因此设为 YES，输入准入不放宽。
4. 替换 live host 时，不先 remove 当前 native startup view；live 插在底层，已有授权 reveal 路径再移除占位。保留系统提供的原生视图，没有新造截图或启动卡。

这修正了已复现的比例、坐标和 alpha/移除顺序问题，不承诺系统旋转或原生内容尺寸真正改变时绝无所有类型的视觉变化。设备上仍需检查占位、重绑、首帧和稳定显示四阶段。

## P2：先补证据，不能误称当前完全没有 readiness 检查

新读到的 `Service+FullscreenHandoff.inc` 已有：准确 session/Scene/handle 校验，live 全屏视觉目标准备，串行系统请求，事务代际和 issuance gate，owner adoption，`presentationReadiness.ready && layerCount>0` 检查，以及系统提交后清理浮窗并保留原会话。

关键区别：这段 readiness 来自当前托管 session 的 `diagnosticSnapshot`。`MFExistingSceneSessionProvider` 读取其 presentation lease、Scene 层及前台状态；`MFSceneSurfaceHandoffSession` 读取其 handoff presentation/execution lease 与 presentation view。它不是已证明的系统全屏目标首帧。

本版不删除检查，不加固定延迟，不延长永久保活，不改系统接管或源资源释放时序。尚未确定用户闪黑发生在目标首帧、源载体解绑、旋转还是其他阶段。

## 新诊断字段

`presentation-continuity-v349` 按 geometry/profile/visibility/session/operation 分段输出，并在对应事件报告中附带同一事实。覆盖启动占位、重绑、live reveal、内容 reflow 提交、交互收缩、全屏请求/观察/提交，以及 shell detach 前。

记录模型和 presentation 层的物理内容框、当前 plan X、角色 scale、壳/host 身份、坐标挂载状态、位置键和查询结果、原会话身份、readiness 来源及 request/handoff 代际。字段 `targetFirstFrameProven=false` 表示此诊断没有测量系统目标首帧，不表示目标一定未显示。

此处的 profile 查询是 global→legacy bundle→default 解析值，不是“存在值就证明用户拖动”。`storedValueProvesUserGesture=false` 明确保留此边界。位置来源进一步区分和歧义恢复可在后续明确需求后做，不在本次强制迁移。

日志没有新增定时轮询、录屏、录音、截图、自动上传或采集/导出配额。可选诊断缺失或序列化失败被明确标记，不因诊断错误抛出异常打断切换。事件采样不能替代每帧视频；需要用户同时描述画面或提供录屏。

## 回归与验证边界

`tests/MFPresentationContinuityTests.sh` 提取并执行实际 restore、挂载后提交、最终 reflow 的完整后段（包括旧覆盖块）、stage、replace 以及只读 snapshot。UIKit 窗口挂载和坐标环境为受控夹具，不宣称完整 iOS 端到端。

先在旧实现中失败：最终 X=326.19118431；冷启动 scale=0.70；占位被隐藏；另补挂载前后坐标基准变化，发现默认物理 Y 也需重新转换。修正后覆盖两个横屏基准、两个内容方向、延迟内容、其他方向 profile、明确保存位置和 scale、Mini 恢复、占位保持、live 重绑及 JSON/plist 序列化，均通过。诊断不可用、异常读取和非法 JSON 也不能改变业务状态。

最终输入的完整 `bash tests/run.sh` 退出 **0**（`FINAL_SUITE_EXIT=0`），Final 构建退出 **0**，实际包验证退出 **0**。运行日志分别为本机 `/tmp/meiflow349-suite-final.log`、`/tmp/meiflow349-build.log`；这些临时日志不承诺跨系统重启保留。机器验包记录在包旁的 `.verification.json` 中。`git diff --check` 通过。离线 UIKit 夹具与包校验不能代替手机上的加载、视觉或触控验收。

## 最终安装候选

| 项目 | 值 |
| --- | --- |
| 文件 | `packages/com.xcode.meiflow_0.8.8-349_iphoneos-arm64e.deb` |
| 字节数 | 1,025,448 |
| 包 SHA-256 | `f0f9194267cdf3730dd8636b0c897bf1456a123affa7e5d47ca7139fb21b816d` |
| 源码 SHA-256 | `0b9ae8e824ab8a698f9672e17f0cb19cb6c639419c866ede0b873f930a2501e8` |
| MeiFlow.dylib UUID | `DA064B6D-3AEF-3F33-AC32-A4E6045C33C0` |
| MeiFlowCamera.dylib UUID | `82F6AA59-BEF5-35C2-8918-156CE6936DB1` |
| MeiFlowPrefs UUID | `1CFE6826-1CFD-36BA-A751-05533CA77AB0` |
| meiflow-diagnostics UUID | `F407D698-0342-3CE5-BA86-6AC00FDEF47C` |

四个实际二进制均为 arm64e、带当前版本和相同源码摘要；采集工具的六项 RootHide/logging 权限、共享安装策略、12 个 plist 校验通过。六张设置图标与 348 字节哈希一致。348 原包保持不变。未执行手机安装、重载或采集。

## 供用户执行的三组设备测试

每组先开采集并确认计数增长，结束后关采集、等待归档并导出原 ZIP。无需清空设置；每组分别描述 App、方向、动作时间和异常。不要在采集中间安装或重载。

**A 位置和恢复**：横屏背景 App 保持不变，打开已运行的微信竖屏小窗，停 3 秒；Mini→Lightweight，停 3 秒；关闭后二开。随后分别做“横屏内容 App→关闭→竖屏内容 App”和反向顺序。左右两种横屏各做一份。明确手动拖动的保存位置另做对照，不把它当默认间距测试。

**B 冷启动**：仅从多任务结束待测目标 App，保留背景横屏 App，开采集后打开目标小窗；首次出现到 live 显示至少等待 5 秒，不先拖动。分别测试竖屏目标和横屏目标。附屏幕录制或其他设备拍摄更容易判定具体跳变/黑帧，不要求自动录制。

**C 双向全屏**：先竖屏、同一微信会话或固定页面，开采集；全屏→小窗，停 3 秒；小窗→全屏，停 3 秒，重复 3 轮；不杀 App、不发消息、不混入旋转。记录哪一方向、手指释放前后、黑的是内容卡还是整个屏幕、页面/滚动位置是否保留。之后再单独做横屏与旋转用例，避免第一份日志混杂变量。

## 构建环境

此前临时 RootHide Theos 路径和默认相邻目录本次均不存在。已从 RootHide 官方 Theos 及其固定子模块恢复工作区内 `outputs/toolchains/theos-roothide` 构建依赖；没有使用通用 rootless 工具链代替，没有安装 Bootstrap、改变主机登录配置或手机状态。工具链 commit `88506b2c22e9e07dd4ed055f23c9e398a117a2c7`，与旧包构建工具链是否完全一致不能从旧记录证明；实际包已重新验证 RootHide 依赖、arm64e、签名和安装合同。构建命令为 `THEOS_ROOTHIDE="$PWD/outputs/toolchains/theos-roothide" bash build.sh FINALPACKAGE=1`。
