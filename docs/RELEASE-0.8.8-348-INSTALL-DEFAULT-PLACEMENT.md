# 0.8.8-348：安装 113 与横屏默认位置修复

日期：2026-09-21。用户明确要求以截图红框中的头像可见边缘到小窗左边缘为准，将横屏默认距离缩短一半。347 图标已由用户确认正常，本轮不重画图标、不改 Camera 放行或会话业务。

## 产物身份

| 项目 | 值 |
| --- | --- |
| 文件 | `packages/com.xcode.meiflow_0.8.8-348_iphoneos-arm64e.deb` |
| 字节数 | 1,021,320 |
| 包 SHA-256 | `dcdc475f371626b74e6e83ded69302a31330f2813a2af26f42ba3b07c2300462` |
| 源码输入 SHA-256 | `72f49ed276552d9c943ce126bcfaa028feffe5665b4c7a4d64fe713519eafebd` |
| 主插件 UUID | `B34C6347-9477-396C-9F2D-E06BE49EDCC1` |
| Camera UUID | `42559A25-9B8F-3187-9ED4-E6FF01881B4A` |
| 设置 bundle UUID | `ADA9B470-F61D-302B-9003-888E58D993C5` |
| 采集工具 UUID | `A006BCCD-ED85-3CA5-9192-79D2A52CCC96` |

Final 构建、实际包校验和最终完整回归均退出 **0**。构建日志：`device-access/offline-348-build-final.log`；完整回归：`device-access/offline-348-tests-complete.log`；机器清单：相邻 `.verification.json`。未远程安装、重载手机，不能把本机测试当作实机通过。

## 安装失败的准确边界

用户提交的 347 输出已进入新工具 preflight，库加载和可读性均成立；失败是控制脚本查询服务返回 113，内容明确为 `Could not find service "com.xcode.meiflow.diagnostics" in domain for uid: 501`。这是 347 漏掉的真实返回分支，不是新的 dyld 故障，也不能称作无影响的 Warning。

共享 `layout/DEBIAN/prerm`（构建后同时作为 `usr/libexec/meiflow-service-control`）现在只在以下条件均成立时把 113 解释为服务不存在：查询的是本插件精确服务名；错误文本明确是该服务不存在；所属域可以再次成功查询。随后跳过多余 bootout，进入 bootstrap 和已有的进程身份健康检查。

权限错误、其他服务名、未知 113、域消失以及停止后仍残留的服务不会被吞掉。已有 3/ESRCH、服务已停止、并发停止及 failed-upgrade 恢复行为继续覆盖。安装不会启动采集，不改变日志配额或删除证据。

## 默认距离必须在恢复坐标后仍然成立

347 已在纯几何函数内缩短默认间距，但 Presenter 随后会恢复旧 `LandscapeWorkspacePortraitContentCenterXRatio` 或 `LandscapeWorkspaceLandscapeContentCenterXRatio`，从而覆盖新的默认中心。并且 347 的配置失败意味着截图不能单独证明新主插件已加载。

348 新增 `MFSmallWindowResolveLandscapeRestoredPlacement`，在实际 `reloadGlobalLightweightGeometry` 路径中识别与旧默认锚点一致的保存坐标，并一次性迁移到缩短后的间距。迁移只更新横坐标与 `HorizontalGapRevision=348`，旧默认值保留为诊断备份；宽高、纵向位置、缩放和 Mini/竖屏偏好不重置。明确偏离默认的用户位置保留；迁移后再次手动拖动也不被强制复位。

没有保存 X 但保留了缩放时，默认以可见左边缘定位，不能直接复用 scale=1 的中心。X 和 revision 在稳定显示坐标下成组写入，避免只写全局 revision 后又回读旧 App 专属 X；临时未稳定的坐标不落盘。`landscape-dock-spacing-v348` 另记录实际 contentLeftPt、avatarRightPt、visibleGapPt/Px、screenScale 和 defaultGapPt，不用编译时理论值冒充设备已渲染的位置。

在 852×393 pt 参考布局、portrait scale=0.915、landscape role scale=1 下，默认可见间距为 **19.0412 → 9.5206 pt**，按 3× 换算为 **57.1236 → 28.5618 px**。这是代码计算与测试结果，不是对用户压缩截图的精确像素测量。其他缩放按实际头像与内容尺寸计算；极小缩放的触摸区域隔离仍保留。

## 本轮测试

- 真实安装脚本隔离夹具：原始设备 113 文本、错误服务名、未知 113、权限失败、域失效、重复/并发停止、bootstrap 失败和升级恢复。
- 提取真实 Presenter 恢复方法执行：旧默认保存坐标、首次空偏好、保留缩放但无 X、重复恢复、新版本手动位置、347 已生效位置、非零原点、竖/横内容比例和临时坐标拒绝写入。
- 新增“无 X 的保留缩放”和 X/revision 成组持久化断言先复现失败，修改后专项测试通过；不依靠只检查源文件包含某个字符串证明布局正确。
- Final 编译、签名及包内检查通过；六张图标哈希与 347 一致，旧 347 包不覆盖。
- 完整 `bash tests/run.sh` 最终退出 **0**，已补齐受新恢复/诊断方法影响的旧 Mini、初始布局和 Dock 可见性夹具成员与函数接线；旧行为断言继续执行，没有跳过这些测试。早期失败日志保留，最终证据为 `device-access/offline-348-tests-complete.log` 和命令回包 `SUITE_EXIT=0`。

## 用户安装与验收

本轮追加核对：`outputs/offline-348-tests-verified.log` 对应完整 `tests/run.sh` 命令回包 `SUITE_EXIT=0`；最终源码摘要、deb哈希和六张图标再次核对一致。`tests/MFDiagnosticTerminalRecoveryTests.py` 使用隔离的假dpkg验证附带恢复脚本的root/哈希/版本保护、带空格路径、unpack先于configure和失败停止，测试通过，未执行真实安装。

347 曾 postinst 失败，Sileo 若再次先配置旧 347，会在还没解包 348 时重复失败。此时先解包实际的 348 文件，再配置 `com.xcode.meiflow`；不反复运行旧包 configure、不删除维护脚本或 dpkg 数据库。

同目录 `packages/install-meiflow-348.sh` 提供可选的手机 root 终端恢复：查找本地348包，校验SHA-256/包名/版本/架构，先unpack再configure并核对installed状态。无下载、无密码保存、无自动重载、不修改数据库或维护脚本；找不到包或校验失败就停止。脚本文件所在目录排除于生产源码摘要，不打入插件运行时。

成功配置后按现有流程重载并重新打开微信。先记录横屏默认位置与头像间距，再关闭/重新打开、左右横屏切换和竖屏往返；不需要清空全部设置。保留完整 ZIP 和截图，对齐新主插件 UUID 与迁移事件 `landscape-placement-restore-v348`，再判断默认距离是否实机生效。
