# MeiFlow 长期开发约束

版本：`1.0`
生效日期：2026-08-12
适用范围：MeiFlow 源码、构建、实机取证、文档、发布和 Git 操作

> 本文承载用户确认的长期约束，除非用户明确修改，否则后续任务默认持续适用。它与动态文档分工如下：`PROJECT.md` 写已确认的当前项目事实，`DEVELOPMENT.md` 写待开发/正在开发，`PITFALLS.md` 写有证据的失败方向和踩坑；三者都不得违反本文。

## 1. 真机连接、SSH 与日志证据

1. 用户通过 USB 连接真机后，才开始设备取证。SSH 客户端在 Mac 侧使用私钥；真机只保存匹配的公钥（通常在 `authorized_keys`）。私钥不得复制到真机、仓库、日志、报告或聊天内容。
2. 设备接通前不猜 host、端口、用户名、UDID、越狱路径或 key 路径。连接时以本机已有 SSH 配置、设备枚举和实际握手结果为准。
3. 每次取证先记录设备型号、iOS、越狱环境、目标 App/微信精确版本、已安装包文件名与 SHA-256、SpringBoard 重启时间和测试动作时间线。
4. 开发判断必须建立在确切证据上：统一日志、SSH 输出、crash `.ips`、持久诊断报告、截图/录屏或可复现步骤至少形成可对时的证据链。没有证据只能写“假设/待取证”，不能写成“根因/已修复”。

### 1.1 当前已核实的连接方式（2026-08-30）

- 本机已确认使用 USB 配对，不走手机局域网 IP：`idevice_id` 能发现设备，`idevicepair validate` 返回成功。
- 唯一当前转发方式是 `iproxy -u <device-udid> 2222:22`。Mac 默认通过 SSH alias `meiflow-iphone` 连接；alias 固定为 `root@localhost:2222`、`IdentityFile ~/.ssh/meiflow_device_ed25519`、`IdentitiesOnly yes`、`StrictHostKeyChecking yes`。
- 当前专用 ED25519 公钥指纹为 `SHA256:2DyanQ8ZRRa1ceX3znR5TEi0x66SVndjKzH/XE/Yly0`，注释 `meiflow-device-2026-08-17`。私钥权限必须为 `0600`，只保留在 Mac 的 `~/.ssh/meiflow_device_ed25519`；手机 root/mobile 仅保存公钥。不得把私钥正文写入仓库、设备、文档、日志或聊天。
- 当前核实设备基线：iPhone16,1，iOS 17.1.1，Build 21B91；RootHide 的 `/var/jb`、`/usr/lib/libsandy.dylib` 和 `/usr/lib/TweakInject/MeiFlow.dylib` 存在。
- `2222` 已有同一 UDID 的 `iproxy` 监听时，先用 `lsof -nP -iTCP:2222 -sTCP:LISTEN` 核对并复用；不得杀掉未知监听进程或另起端口造成证据混淆。只有确认无监听时，才为上述同一 UDID 启动 `iproxy -u <device-udid> 2222:22`。
- 每次操作都以 `ssh meiflow-iphone -o BatchMode=yes` 走专用密钥，并必须核对远端 `id -u` 输出为 `0`。禁止 `22222`、密码直登、口令猜测、临时 `root@127.0.0.1` 目标或绕过 alias 的身份替换。
- 2026-08-13 首轮基线日志和旧 MeiFlow 日志归档已按“确认无后续用途后及时删除”规则清理；后续必须等用户给出精确复现时间，再建立新的限时证据目录和采集窗口。
- 当前设备侧可用的 `idevicesyslog` 是 USB 实时 relay，不是历史日志查询接口。精确时间只能筛选“当时已启动并保存”的采集文件；事后才提供时间、而采集文件已不存在时，不能恢复普通运行日志，也不得用截图或猜测补齐日志证据。

### 1.2 默认候选包上传、安装与重载流程

- **适用授权**：用户已明确要求后续 MeiFlow 候选采用本次验证通过的全流程。当任务包含“执行、上传、安装或重载”时，Mac agent 默认负责上传、设备端验包、`dpkg -i`、`sbreload` 和重载后身份核对，不再要求用户在手机终端重复执行。纯源码分析/开发且未要求部署时，仍不得自动改设备。
- **上传前**：只允许上传从已冻结代码提交构建并已记录大小、SHA-256、control、主 dylib UUID 和 Prefs UUID 的唯一候选。先以 `idevice_id -l` 确认唯一 UDID；按 1.1 复用或建立 `2222` 转发，并以 BatchMode/UID 0 门确认专用密钥连接。
- **上传与设备验包**：使用 alias 把包传到 `/var/mobile/meiflow-<版本>.deb`。设备端在安装前必须重新读取大小、SHA-256、`dpkg-deb -f` 的 Package/Version/Architecture/Depends/Installed-Size；任一字段与本地不一致即停止，不执行安装。文件大小只能用 `wc -c < file` 或 GNU `stat -c %s file` 读取，不使用 macOS `stat -f`。
- **安装与重载**：设备端验包一致后，先单独执行 `dpkg -i`，再以 `dpkg-query -s com.xcode.meiflow | sed -n ...` 核对 `Status`、`Version` 与 `Architecture`；确认后才单独执行 `/usr/bin/sbreload`。不得将安装和重载串成一个命令，也不得使用会被远端 zsh 展开的自定义 `dpkg-query -f '${Status}'` 格式。
- **重载后强制核对**：重新 SSH 连接，要求 `launchctl print system/com.apple.SpringBoard` 为 `state=running` 并记录新 PID；设备上不以 `pgrep`/`ps` 推断 SpringBoard。只读复制设备实际 `/usr/lib/TweakInject/MeiFlow.dylib` 和 `/Library/PreferenceBundles/MeiFlowPrefs.bundle/MeiFlowPrefs` 到 Mac 临时目录，用 `dwarfdump --uuid`、`vtool -show-build` 与候选 payload 比较。随后检查重载时间后的 SpringBoard/MeiFlow crash。dpkg 版本、实际 UUID、候选身份三者任一不一致时不得进入功能验收。

#### 1.2.1 可复制的部署命令与连续性门

以下示例以 P1A 的 `0.8.8-190` 为例。路径和包的本地大小/SHA-256 必须先与本轮审计记录一致；示例不会把口令或密钥内容写入命令或日志。`iproxy` 是阻塞的前台 controller 进程，不能与 SSH/SCP 写在同一顺序命令块中。

**Terminal A — proxy controller（只在 `lsof` 确认没有监听时使用；保持前台，不继续执行 Terminal B 命令）：**

```sh
iproxy -u <device-udid> 2222:22
```

**Terminal B — Mac 操作终端（先执行 listener/身份门，再执行上传、验包、安装和重载）：**

```sh
# 有监听即复用并保留它；没有监听时，先在 Terminal A 启动上面的 controller 命令。
lsof -nP -iTCP:2222 -sTCP:LISTEN
ssh meiflow-iphone -o BatchMode=yes 'id -u'

# 上传到明确的设备路径。
scp -o BatchMode=yes \
  packages/com.xcode.meiflow_0.8.8-190_iphoneos-arm64e.deb \
  meiflow-iphone:/var/mobile/meiflow-0.8.8-190.deb

# 设备端安装前读取实际大小、哈希和 control；结果必须逐项匹配本地审计。
ssh meiflow-iphone -o BatchMode=yes \
  'wc -c < /var/mobile/meiflow-0.8.8-190.deb; \
   sha256sum /var/mobile/meiflow-0.8.8-190.deb; \
   dpkg-deb -f /var/mobile/meiflow-0.8.8-190.deb Package Version Architecture Depends Installed-Size'

# 三个独立阶段：安装、已安装状态、SpringBoard 重载/身份。
ssh meiflow-iphone -o BatchMode=yes 'dpkg -i /var/mobile/meiflow-0.8.8-190.deb'
ssh meiflow-iphone -o BatchMode=yes \
  "dpkg-query -s com.xcode.meiflow | sed -n '/^Status:/p;/^Version:/p;/^Architecture:/p'"
ssh meiflow-iphone -o BatchMode=yes '/usr/bin/sbreload'
ssh meiflow-iphone -o BatchMode=yes \
  "launchctl print system/com.apple.SpringBoard | sed -n '/state = /p;/pid = /p'"
```

`iproxy` 只在 Terminal A、且仅在 Terminal B 的 `lsof` 确认没有监听时启动；不得杀掉预先存在的未知监听。远端 zsh 脚本不得给只读名称 `status` 赋值。若本轮场景要求从干净 App 进程开始，使用显式绝对路径的 `/usr/bin/killall -TERM <进程名>`；其 exit `1` 表示目标本已不存在，可记录为前置状态，不得把它当成安装、重载或功能失败。

#### 1.2.2 USB syslog 的持有、连续性与封存

正式 `idevicesyslog` 必须由 controller 自己持有的**前台**会话持续运行；不得通过 `&`、orphan/background child、`nohup` 或会随父 `exec` 退出的子进程写 raw。以下步骤让每个终端使用同一份明确路径。

**Terminal B — 创建唯一目录，确认目录存在，并打印可直接粘贴到 Terminal C 的四条 shell assignment：**

```sh
MEIFLOW_LIVE_DIR="$(mktemp -d /private/tmp/meiflow-088190-live.XXXXXX)"
MEIFLOW_RAW="$MEIFLOW_LIVE_DIR/idevicesyslog-full.txt"
MEIFLOW_SAMPLES="$MEIFLOW_LIVE_DIR/continuity-samples.txt"
MEIFLOW_MANIFEST="$MEIFLOW_LIVE_DIR/manifest.txt"
test -d "$MEIFLOW_LIVE_DIR"
printf "MEIFLOW_LIVE_DIR='%s'\n" "$MEIFLOW_LIVE_DIR"
printf "MEIFLOW_RAW='%s'\n" "$MEIFLOW_RAW"
printf "MEIFLOW_SAMPLES='%s'\n" "$MEIFLOW_SAMPLES"
printf "MEIFLOW_MANIFEST='%s'\n" "$MEIFLOW_MANIFEST"
```

**Terminal C — syslog controller（先直接粘贴并执行 Terminal B 打印的四条 assignment，不得用
`XXXXXX` 模板或自行重推路径；随后确认复制后的 raw/sample/manifest 父目录存在，最后一行保持前台直到封存）：**

```sh
# 在执行本段前，先执行 Terminal B 实际输出的四条 assignment。
test -d "$(dirname "$MEIFLOW_RAW")"
test -d "$(dirname "$MEIFLOW_SAMPLES")"
test -d "$(dirname "$MEIFLOW_MANIFEST")"
printf 'capture_started_at=' > "$MEIFLOW_MANIFEST"
date '+%Y-%m-%dT%H:%M:%S%z' >> "$MEIFLOW_MANIFEST"
idevicesyslog > "$MEIFLOW_RAW"
printf 'capture_stopped_at=' >> "$MEIFLOW_MANIFEST"
date '+%Y-%m-%dT%H:%M:%S%z' >> "$MEIFLOW_MANIFEST"
```

**Terminal B — 每次连续性采样（在 mutation 前连续执行两次；重载后、第一项用户 UI 前再连续执行两次；每对样本的 bytes、lines、tail 时间均须前进）：**

```sh
{
  printf 'sampled_at='; date '+%Y-%m-%dT%H:%M:%S%z'
  printf 'bytes='; wc -c < "$MEIFLOW_RAW"
  printf 'lines='; wc -l < "$MEIFLOW_RAW"
  printf 'tail='; tail -n 1 "$MEIFLOW_RAW"
} >> "$MEIFLOW_SAMPLES"
tail -n 4 "$MEIFLOW_SAMPLES"
```

用户完成后，先在 Terminal B 再执行一次上面的采样，并确认 `tail=` 的设备时间覆盖用户完成时刻；不覆盖即保留为失败 raw，不得进入成功分类。然后在 Terminal C 对前台 `idevicesyslog` 按 `Ctrl-C`，**等待该前台命令退出并回到提示符**；它会紧接着向 manifest 追加不可覆盖的 `capture_stopped_at`。最后回到 Terminal B 执行封存：

```sh
if lsof "$MEIFLOW_RAW"; then
  echo 'raw still has an open handle; do not seal' >&2
  exit 1
fi
chmod 0444 "$MEIFLOW_RAW"
{
  printf 'sealed_at='; date '+%Y-%m-%dT%H:%M:%S%z'
  printf 'bytes='; wc -c < "$MEIFLOW_RAW"
  printf 'lines='; wc -l < "$MEIFLOW_RAW"
  printf 'tail='; tail -n 1 "$MEIFLOW_RAW"
  sha256sum "$MEIFLOW_RAW"
} >> "$MEIFLOW_MANIFEST"
chmod 0444 "$MEIFLOW_SAMPLES" "$MEIFLOW_MANIFEST"
```

只可停止本轮自己创建且已识别的 forwarding；不得杀掉预先存在或归属不明的 `iproxy`。失败 raw、空窗口或不连续报告属于历史证据：保留其实际状态、原因和 hash，不得改写或补造为成功采集。
- **证据边界**：上传、安装、重载、UUID 一致和 SpringBoard running 只证明候选正确生效，不等于 Mini、侧边小窗、键盘、通知或 QuickReply 业务功能已通过；功能仍需用户动作与对应日志/视觉证据。
- **当前目标设备基线**：设备已运行161独有路径并证明prepare-time current layer、fresh target唯一matcher、fresh presenter同Scene/同bounds及系统owner setter成立；失败仅因fresh identifier`meiflow-prepare-layer-*`不在通用证据分类，setter时view traversal被跳过，未承认真实owner/Host。162禁止扩展第二套白名单，fresh identifier必须是canonical且与early不同的`meiflow-pre-release-layer-prepare-<context>-<generation>`；gate要求canonical/distinct，owner证据要求`viewTraversalSkippedByIdentifier=0`及真实Context Host。161 current-Surface绑定、160 TaskBridge lease、禁止FBUpdate/RBS assertion/modify context/source presenter持有/Shell reveal/Scene或几何修改等合同保持不变。

### 1.2.3 P1A 190 observer-only 停止边界

[`190_VERSIONLESS_CAPABILITY_SHADOW_ANALYSIS.md`](evidence/190_VERSIONLESS_CAPABILITY_SHADOW_ANALYSIS.md)
记录 P1A 190 的版本无关 capability shadow 证据。190 是 observer-only：不得恢复 Dock sessions 或 routes，
不得把 admitted row 用于 publication、eligibility、activation 或任何行为。fixed offsets 只保留为历史
diagnostic，绝非 production policy。P1B 必须 HOLD/STOP，直至用户审阅 190 证据并另行授权；微信
`isBrandContact` 的 image provenance 未解决前，full publication/eligibility 仍为 STOP。QQ/微信 activation
也仍须各自独立的 authority，不能从本 ledger 推导。

### 1.3 统一原生小窗长期合同（128 起）

- 一个 bundle 在稳定态只允许一个目标进程、一个 exact Scene/handle、一个 floating Presenter 和一个原生 hostView；presentation owner与Scene execution/visibility必须分别建模。owner handoff允许同一Scene的source/target短暂make-before-break overlap，只有target owner、真实Host和execution lease同时验证后才能释放source。Lightweight、Mini、EdgeHidden只是同一Shell/host的展示角色，禁止角色切换创建第二Scene、第二host或稳定截图。
- 目标 Scene frame 由 fixed display 的短/长边和目标 App 原生 aspect 解析；当前底层 Workspace 方向不得覆盖目标 App 方向。受限安装策略优先，混合方向已有 Scene 的真实 `interfaceOrientation` 次之，冷态无法解析才使用当前显示 aspect 兜底。
- 四场景（竖→竖、竖→横、横→竖、横→横）必须共用 `MFSmallWindowPresentationGeometry` 的严格 aspect-fit；App 始终按完整原生 frame 布局，Presenter 只能统一等比缩放，不得裁切、非等比拉伸或旋转 client pixels。
- 物理 display 只负责 Panda、快捷 rail、头像 Dock、Shell slot、Mini 锚点和输入坐标；所有角色共享 UIKit coordinate-space basis。Mini 不得使用绕过 display basis 的裸 scale；稳定 Mini/EdgeHidden 必须响应 display 变化，只有真实手势/transition/freeze 期间允许延迟 geometry snapshot。
- Scene acquisition 与 presentation 必须分开。同方向且目标不是当前全屏owner时使用`DirectSystemScene`；受约束跨方向不得回退Direct。Home或exact全屏App underlay下的跨方向冷/热目标必须先由正常Workspace生成原生方向Presenter，再恢复点击前冻结的exact Home/App underlay；只有underlay权威、target source release、live Surface和184 Atomic Reveal合同同时成立才提交。目标App已经是当前全屏owner且exact handoff能力通过时使用`ExactOwnerHandoff`。不得以启动卡代替实时Surface。
- 白条关闭的视觉合同与后台事务解耦：手势提交后必须同步detach整个Shell，不得等待后台结果时留下空黑卡；随后只允许共享显式Scene background transaction提交`foreground=0/backgrounded=1`并有界验证exact Scene/handle/process与系统lifecycle。除owner不可证明的fail-closed外，不kill App、不销毁系统已有Scene；后台失败不得恢复黑Shell或发布retained provenance。
- 启动视觉只能使用最终小窗区域内的 `MFStartupPlaceholderController`。禁止整屏壁纸/Home snapshot、黑/白 fallback、透明 input shield 或触摸转发模拟 Home。占位及其视觉子树不可交互，小窗外必须由真实下层窗口处理触摸；原生 Surface 失败时立即移除并让事务失败。
- DirectSystemScene 是同方向生产后端，不是跨方向fallback。它必须获得system-owned Scene/handle/process/HostedSession，并继续通过exact identity、native bounds、live layer和Surface binding gate；不得创建synthetic Surface、跳过readiness或把不完整Session标记成功。185实机已经否定“普通全屏App underlay下跨方向目标继续Direct”的旧约束。
- **`0.8.8-186` App-underlay Bootstrap长期合同**：Router在目标Workspace调用前分类Home/Application/Unresolved underlay；Application只有唯一exact Scene/handle/process时准入。TargetAcquired后只请求一次预期underlay；Application恢复后必须仍是同一三元身份，连续两个样本与target exact source-owner release会合后才能ReleaseSource和Atomic Reveal。第三App、预期App期间Home成为稳定owner、身份漂移或恢复拒绝均保留当前owner并fail-closed；禁止回落Direct。方案B继续搁置，close background不在186中混修。
- **`0.8.8-187` 横屏目标Mini几何合同**：仅当物理显示竖屏且目标Scene原生横屏时，Mini对同一完整aspect-fit Shell使用`0.45`统一比例，默认中心高度为显示高度`0.12`，左右锚点保留10pt边距，并读写独立`LandscapeMiniCenterYRatio`；标准Mini仍使用`0.34/MiniCenterYRatio`。启动占位、live Shell、Mini手势命中与EdgeHidden过渡必须消费同一`presentationGeometry.miniRoleScale`；不得借此修改Router、Scene owner、Surface、Lightweight、client像素方向或186 underlay事务。
- 普通 UIKit 前台状态以 App/Scene/window/方向事件驱动；禁止永久 1 秒 heartbeat。相同 bundle/Scene/activity/orientation/bounds 不得重复 IPC；SmallWindow 必须用 exact identity + Scene readiness 判真，不能只依赖时间戳 freshness。
- **`0.8.8-78` 当前状态**：代码 commit=`3b92b01020fa6e0277374e8648ab5325c25b0ab3`、tag=`meiflow-0.8.8-78-code`；包 `623102` bytes、SHA-256=`dee973d6ce2ee92e741b1df2fe1b6d2df448ffaa1e43417737b9e96f365b2b87`，主/Prefs UUID=`BB885C1D-A81C-3CE5-A761-207B18D7C136` / `DFC45DB8-6838-3C2A-9FD8-3CB0C574562F`。用户自行安装后真机确认两个 adapter/hook/page identity 正常，但 `libsandy-profile result=-1/mappings=0`；QQ还缺真实 connector anchor，抖音列表模型 `accepted=0`。78 已否定为功能候选。
- **`0.8.8-79` 当前状态**：代码 commit=`15379e3e85545f8bb67b0ae15ae98d18f397d49e`、tag=`meiflow-0.8.8-79-code`；包 `625298` bytes、SHA-256=`b4a1e9a70fcd81c2b43110081db84d06c56f5f58453634d46ed371ca38ce4d00`，主/Prefs UUID=`FFC6158A-AF69-3581-9E87-CD939E401C55` / `C4DF9F9F-98E2-3937-8EE3-DFABFADA9AF3`。用户已安装并完成真机：IPC/Store/snapshot通过，QQ/抖音手动会话各显示一项但15次点击均not-ready；QQ头像为placeholder且通知uniqueHandle=0，抖音头像/通知身份正确、row identity失败。79不作为功能通过版本。
- **`0.8.8-80` 当前状态**：代码 commit=`33dba67a40d09d405709b6ef1ce5231ca0f90a49`、tag=`meiflow-0.8.8-80-code`；包 `628382` bytes、SHA-256=`44b2aa625cc51ddde206a92e38e492ff360455d2ab4f3010b6c5bf447bfb3e47`，主/Prefs UUID=`28400CE2-FAC2-3767-AAAF-B3D7EA741956` / `DC4E93E3-51C4-3FFC-ADB3-1C5198BD7735`。用户已安装并完成正式复验：QQ真实cell头像与通知unique handle通过，但native/connector anchor仍为0；抖音A/B sessionId与settled conversationID exact绑定通过，所有激活因把child ChatList误当navigation stack成员而在row解析前 `not-ready`。80不是QQ/抖音功能通过版。
- **`0.8.8-81` 当前状态**：用户验收的既有工作树先冻结为 `02ef0e5175ad4844194984882b6e01ce928bf2af`；81代码 commit=`84e2391090d2c5a8c1ca5cc305b7f296f3ebf0e3`、tag=`meiflow-0.8.8-81-code`。包 `563250` bytes、SHA-256=`a7ba72638fc5e79b1fc35bfc591949bccf5f82f520d59b7e4f1844e53ffadfcd`，主/Prefs UUID=`B7E9799B-E244-3CB9-9B7E-87C8ABE0AACB` / `01BA92BB-7087-3018-8229-8F6172314E2F`。用户已自行安装/重载并完成复验：两平台冷启全量仍为空；抖音列表、聊天、通知三次均在runtime exact root门负ACK；QQ手动选择才出现单条且connector仍not-ready。81不是功能通过版本。
- **`0.8.8-82` 当前状态**：代码commit=`73485b1c3eb152094335615bd67bf73255b78ed3`、tag=`meiflow-0.8.8-82-code`。包 `562662` bytes、SHA-256=`b005168dfde1d9a8713f12a4cfdc60afcd919b6d7221d79206bba065d7b5eed8`，主/Prefs UUID=`07852F14-80BE-3133-8181-8882C0C68195` / `72577EDA-5EFE-330D-91F8-164907B460B1`，control=`0.8.8-82/iphoneos-arm64e/Installed-Size 1948/firmware >=17.1.1 && <17.1.2`。用户已安装并完成取证：QQ `raw=76/accepted=66` 后未进入publish，抖音私信列表手动刷新后发布39条但大量占位；已有抖音进程通知可精确路由，冷进程通知落主页。82不作为功能通过版本。
- **`0.8.8-83` 当前状态**：代码commit=`e429de3f9f83a0173f6d279215cd4c17beb58e4d`、tag=`meiflow-0.8.8-83-code`。包 `567716` bytes、SHA-256=`3a96f7cba84010a52b5a83c4ed8d469791a7cc51f7ce92fa1fc7376de2cf94e0`，主/Prefs UUID=`F06501F1-1AF1-3856-913C-B9C0BA3485FC` / `1FC8943E-575E-377B-83E7-3DB0D540117B`，control=`0.8.8-83/iphoneos-arm64e/Installed-Size 1964/firmware >=17.1.1 && <17.1.2`。83只增加QQ值域/归一化闭环、抖音进程级只读库存与双原生路由、头像保真异步补齐及事件驱动settle；不强制App `loadSessions`，不改微信、键盘或小窗生命周期。全量离线测试和final验包通过，尚未上传/安装/重载，不能写成真机通过。
- **`0.8.8-97` 当前状态**：代码commit=`8da91e5`、tag=`meiflow-0.8.8-97-code`。包`591822` bytes、SHA-256=`a79d623a996edfe6269ea9782df7eaca73a7023c79bbb5ece79f6ba557344237`，主/Prefs UUID=`111DB101-D66C-3E19-9BF3-2A3B93E00911` / `9217FDFE-F9E8-3E7B-98E2-AE4ABEE6A02D`。用户已安装并完成首页单变量：抖音PID=`35481`，manager存在但`candidatePresent=0/candidateClass=nil/loadInvoked=0/storePublished=0/navigationInvoked=0`；SpringBoard PID不变且无目标crash。通用getter无法区分合同失败、异常与正常nil，因此97不是最终receiver结论。
- **`0.8.8-98` 当前状态**：代码commit=`ed91674`、tag=`meiflow-0.8.8-98-code`。包`592770` bytes、SHA-256=`1619b4a7d6eeffccfa48342dbb928462c8bbe10742164f424c19ff8719ba9537`，主/Prefs UUID=`FA1BDF0E-F510-3B5B-B320-97F4F18D1A3B` / `478E0C1A-A5E5-3B78-A50E-9C163CA26ACE`。用户已安装并完成两轮：首页factory exact offset=`283840316`、合同和调用均通过、无异常但正常返回nil，managerCount=67、load/Store/navigation均为0。98完成诊断，不是全量功能版。
- **`0.8.8-99` 当前状态**：代码commit=`ab05fec`、tag=`meiflow-0.8.8-99-code`。包`592258` bytes、SHA-256=`02fee97c43c3c986b8fa44c085d3ef77af8d98d4b6fc3113aed07be98ee99c16`，主/Prefs UUID=`07374605-415A-3C9D-8BBE-98AE5013AD37` / `4E6CF564-F4D9-3F9F-BB69-2F00783EE26C`。用户已安装并进入真实私信列表；setter/getter binding未取得controller，manager query/load/Store/navigation均为0。99安全完成并否定页面属性路线，不是全量功能版。
- **`0.8.8-100` 当前状态**：代码commit=`84b8b7c`、tag=`meiflow-0.8.8-100-code`。包`591804` bytes、SHA-256=`9e5669c564c7eff5267babea5c57c8e4ed39e266d96837d44445cdcb1f84fe99`，主/Prefs UUID=`CE141AC7-CBC9-3C7A-9A16-F04A98D50EC4` / `9B5C0037-F1A8-3855-A9AC-364142087F6F`。用户已安装并完成首页只读诊断，Base→Refactor receiver、依赖和调用前置全部闭合；create/setup/load/Store/navigation为0。100成功完成准入，不是全量功能版。
- **`0.8.8-101` 当前状态**：代码commit=`26a3fa8`、tag=`meiflow-0.8.8-101-code`。包`packages/com.xcode.meiflow_0.8.8-101_iphoneos-arm64e.deb`为`593640` bytes、SHA-256=`4d51ec288112634c7c08526345d8a59fed21d31dd5b4146b36f0637ad06e9552`，主/Prefs UUID=`6964813C-7CB6-33F1-BEE0-5F0BF9EEB8F0` / `A60DF90A-2D12-3D96-8C47-85F5DE348DC4`。用户已安装并完成有效重采；一次Base高层load得到Base 20→40、global/refactor 67不变、completion hasMore=1，证明一调用只推进一页。无create/setup/identity/Store/navigation和目标crash；101诊断已完成，不能写成全量功能通过。
- **`0.8.8-102` 当前状态**：代码commit=`72fb58f`、tag=`meiflow-0.8.8-102-code`。包`packages/com.xcode.meiflow_0.8.8-102_iphoneos-arm64e.deb`为`595970` bytes、SHA-256=`f06f0f2c6853c1bd3d0205574f865d660200a4c45d718b03dba4374c3dafb140`，主/Prefs UUID=`0EDEDE7E-D65F-3753-B5FA-3486D8FDCB29` / `7BC67B82-F3BD-3857-AFCA-03481E3D755B`。用户已安装并完成首页单变量；8页全部真实增长，Base 20→166、global/Refactor 20→161，App completion最终hasMore=0。无发布、导航或目标异常；102诊断已完成，不是正式功能版。
- **`0.8.8-103` 当前状态**：代码commit=`b61fe17`、tag=`meiflow-0.8.8-103-code`。包`packages/com.xcode.meiflow_0.8.8-103_iphoneos-arm64e.deb`为`595894` bytes、SHA-256=`ebecc6aae50e557e00b25f4bcc7f6c47d768d9bcc0df8f9e349eb4438d196ed4`，主/Prefs UUID=`DE7E9514-D042-374B-892F-A73AAD64F848` / `F04B1FDC-3051-311A-846B-F7B3D044380A`。用户已安装并完成首页测试；161条完整库存和155个real cache通过，但激活仅9/74成功，另有43次type100 native-failed、22次weak model not-ready，返回首页蓝圈不清且成功激活重复累计/发布。103不作为完成版。
- **`0.8.8-104` 当前状态**：代码commit=`c57760d`、tag=`meiflow-0.8.8-104-code`。包`packages/com.xcode.meiflow_0.8.8-104_iphoneos-arm64e.deb`为`597476` bytes、SHA-256=`1dc9d210b12689af89e0f68f037d0a1d751369ff7ca855bedfb415cb50d9ee1c`，主/Prefs UUID=`E599EF89-2A13-352A-BE01-987EA798EE5D` / `7EFDB1ED-1D7D-381A-AA48-5650741E94B9`。104只修抖音路由/选择态：TIM1/2映射native0/1、weak model释放后复用完整commit验证值、可见聊天surface清蓝圈、Dock/manual activation单次累计。设备运行中库存保持161，16次激活全部成功且无目标crash/Safe Mode/系统thermal升级；用户已结束抖音专项。103全量加载和头像、QQ/微信/通知、键盘和小窗均未改。
- **`0.8.8-105` 当前状态**：代码commit=`b779880a32ea7358aabfed934132b636cc04eb23`、tag=`meiflow-0.8.8-105-code`。包`packages/com.xcode.meiflow_0.8.8-105_iphoneos-arm64e.deb`为`604538` bytes、SHA-256=`90f49dc9b636b74ed5ab95ef6b23adc1cee2be8efa17916b54fb0f9598a24d2c`，主/Prefs UUID=`24C924FE-E300-36CE-9451-4CCCB358BE51` / `441DC28D-7DDF-3E7A-9860-1E9F8585DB00`。用户已安装并完成真机：QQ/微信均证明非消息Tab失败来自同一健康消息Navigation未被选中；QQ OCI sync list始终nil，微信可安全切回Tab；QQ后台handle通过，抖音161条前台unread getter通过但replacement class和早期bulletin thread仍需修正。完整证据/ABI/反汇编manifest=`/private/tmp/meiflow-105-global-transfer-analysis.15YHTy/EVIDENCE_MANIFEST.md`，SHA-256=`0379b99357b3bd2f2b0fc1ca6953e04011896fa743210f3b7ebfd52e04f920cb`。105仍未调用任何候选global jump或写平台未读。
- **`0.8.8-106` 当前状态**：代码commit=`a86f3c74247e5c76bc814fd53b53c2a7aebe4a03`、tag=`meiflow-0.8.8-106-code`。包`packages/com.xcode.meiflow_0.8.8-106_iphoneos-arm64e.deb`为`610014` bytes、SHA-256=`7e3afe3a84c9d3fa9e2d3ba61f333cf81c5104be6b00624cd2330c644a15acf9`，主/Prefs UUID=`9922D3BA-3620-359F-B5E8-64A924301551` / `EAE89112-7C3A-31EB-9F35-0EC70EAF79FC`。106只观察微信`CAppViewControllerManager/QuickReplyFullscreen`与QQ`RemoteNotificationCommonUtil/JumpManager`的App原生调用参数class、originType、页面前后和settled；不主动调用候选路由、不改变Dock/Store/未读/导航。105 QQ高频sync诊断已关闭。完整测试、final build和验包通过，尚未上传/安装/重载。
- **`0.8.8-107` 当前状态**：代码commit=`1f76b9b9540ddd884cebaa43aeb400fcc5925dbe`、tag=`meiflow-0.8.8-107-code`。包`packages/com.xcode.meiflow_0.8.8-107_iphoneos-arm64e.deb`为`609270` bytes、SHA-256=`25b04344be570711f2123de602c9a53fa236d9a5033bfdb948103d32ed477ba2`，主/Prefs UUID=`DC425C15-496D-3175-9144-90D5F4702191` / `6E921D7A-0794-3C80-B961-8BF8E2D03D47`。107按106裁决实现唯一公共UIKit surface Coordinator；微信/QQ reveal后分别只复用existing connector/NTMsgList selection，抖音保持direct transfer。QQ/抖音绿圈使用authenticated handle-only delta、前台native getter和后台唯一notification resolver，成功ACK确定性清除。106 observer和105 QQ sync/jump诊断已删除；完整回归、final build和验包通过，尚未上传/安装/重载。
- **`0.8.8-108` 当前状态**：107真机已证明QQ 67条、抖音162条库存成功，但完整publish因`@(BOOL && BOOL)`把C `int`装箱成普通NSNumber，未通过`hasUnread CFBoolean`门而整批拒绝。108改为显式`@YES/@NO`并增加回归门禁；代码commit=`5d6a0f51dbca9f119615762d06fb1f7bdb705a64`、tag=`meiflow-0.8.8-108-code`。包`packages/com.xcode.meiflow_0.8.8-108_iphoneos-arm64e.deb`为`609190` bytes、SHA-256=`2337cdc96dfc76f40f4e91ca3e50a7f07be702d4dbeb129d92f0b1eb5e615cc5`，主/Prefs UUID=`863E923E-BC51-3693-B9BB-AE2D292D77F6` / `34EBC3BC-C509-3FBF-823A-D376D5B18F8D`。用户已安装、重载并确认QQ/抖音Dock恢复，新消息通知和QQ/微信其他页面全局Dock进入会话通过；当前只剩微信/QQ返回来源页与抖音连续会话返回栈问题。
- **`0.8.8-109` 当前状态**：代码commit=`36c467c12c15b3699f4a2e997cd1176ecc5ec943`、tag=`meiflow-0.8.8-109-code`。包`packages/com.xcode.meiflow_0.8.8-109_iphoneos-arm64e.deb`为`613856` bytes、SHA-256=`6f533d7e507b6b845a07c7335ad97c0f83c6b817ab5d784c701607f344ad17f2`，主/Prefs UUID=`71FAE39A-F6A8-343B-BE9F-0616E130B42F` / `D0745A94-5CD5-37C1-AEE1-48B98E638157`。109为微信/QQ增加同window/scene、weak、一次性来源Tab返回事务，连续会话替换期间抑制提前恢复；抖音只补high-level transfer前/settled后/返回时的值域与栈结构摘要，固定`navigationMutated=0`。完整测试、debug/final构建和验包通过，尚未上传/安装/重载。
- **`0.8.8-110` 当前状态**：109真机已证明微信3次、QQ2次跨Tab来源事务均`contract=1/restored=1`，但用户不接受消息列表中间视觉且不采用截图遮罩；该项冻结为未来App-native global route计划，110不改微信/QQ。抖音日志闭合同一Navigation首页`1→2`、C1内`2→3`、Back回栈2旧会话。110将matched身份子controller绑定exact外层chat top，只在成功settled且精确`[S,C1,C2]`时压平为`[S,C2]`，并验证/失败回滚。代码commit=`a9fc3ba762b0e3d2f15cf5e05d9e7c33dd60691a`、tag=`meiflow-0.8.8-110-code`；包`packages/com.xcode.meiflow_0.8.8-110_iphoneos-arm64e.deb`为`614920` bytes、SHA-256=`ed8519b6675ed8a02642b769dc4e77c3e95348e1fd8f211f6d871ad30aa6ea11`，主/Prefs UUID=`99E4B07A-EAEA-3431-8734-836129FD92FF` / `D00F62FA-3D17-3747-BF61-616BE97951DF`。完整测试、debug/final构建和验包通过，尚未上传/安装/重载。
- **`0.8.8-111` 当前状态**：110真机两次精确准入压平均因发生在外层C2 `viewDidAppear`前约244ms而`accepted=0/rollback=1`，没有错误改栈或crash；110不能作为功能完成版。111保留同一`[S,C1,C2]`合同，但把修改延后为C2 `viewDidAppear`、原生transition completion后的下一主周期一次性执行，带1秒有界超时、二次前验和后验/回滚。代码commit=`4a085276b508db7367ab1be937924bf914327c08`、tag=`meiflow-0.8.8-111-code`；包`packages/com.xcode.meiflow_0.8.8-111_iphoneos-arm64e.deb`为`615838` bytes、SHA-256=`9c9b9d7313d6b1a9f081ac364fba531476a7d659c1bf540b91605fb710fb1cc2`，主/Prefs UUID=`A230F4EC-E41C-36F1-B35C-745E42A95CFA` / `72352F3C-B791-3853-9035-B78F01635CAE`。完整测试、debug/final构建和验包通过，尚未上传/安装/重载；微信/QQ零修改。
- **`0.8.8-112` 当前状态**：111真机high-level连续Dock compaction三次全部`accepted=1/3→2/Back回来源stack1`，无timeout/rollback/exception；感知失败全部来自进入过私信列表后保留的detached ChatList仍驱动row-selection，隐藏list Navigation看不到前台C1并重复push。112只收紧route admission：ChatList必须真实挂window才可list-selection，`listAttached=0`统一走111 high-level global transfer；可见私信列表原生route不变。代码commit=`55838f72cfefce01858f91c5e67bfd72b401f265`、tag=`meiflow-0.8.8-112-code`；包`packages/com.xcode.meiflow_0.8.8-112_iphoneos-arm64e.deb`为`616040` bytes、SHA-256=`4e13c3ff1d302137665ee68f8fd105ee4e9ae0a057ce39e1d1a931a5ab878912`，主/Prefs UUID=`76E595AC-3197-3B33-AC57-5ABF5DCA4304` / `AC20E3B5-0A11-3912-9A0C-1F911C660DEC`。完整测试、debug/final构建和验包通过，尚未上传/安装/重载；微信/QQ零修改。
- **`0.8.8-113` 当前状态**：112真机证明detached ChatList禁令两组通过，但真实私信列表C1仍由list-selection创建，随后C2切high-level时缺失上一Dock目标，形成跨路由事务断裂并Back回C1。113删除抖音Dock的程序化列表导航、row resolver/materialize/root-reset和route fallback，所有Dock命令统一`AWEIMTransferUtility` high-level；ChatList只做库存/头像/顺序/手动点击观察。增加visible→navigation top规范化、route in-flight门和origin返回清理，high-level失败不回退列表。代码commit=`acda57b29f60361b97ba62f54990a97951c03a49`、tag=`meiflow-0.8.8-113-code`；包`packages/com.xcode.meiflow_0.8.8-113_iphoneos-arm64e.deb`为`614462` bytes、SHA-256=`8c2ca7dfd9ccfab6ceb8f057da0266264858dd249cfa2961f746702687175bd5`，主/Prefs UUID=`7362BF08-5585-32BC-84BC-B372E10BB33F` / `718FE451-6A7A-3E49-A2E3-0233BACEEB2B`。净删225行；完整测试、debug/final构建和验包通过。用户已自行安装、重载并明确确认真机测试验收结束；本次最终确认无新增USB日志或设备UUID复读，微信/QQ零修改。
- **`0.8.8-115/116` 横屏路线已否定**：115 的 frame + App public request 未能统一 Scene server/client/host；116 虽精确读到王者 landscape mask 24 且 private orientation setter/readback 报成功，真实 host 仍为 `393×852`，shell 因旧 aspect hard gate 未 reveal并超时，后续出现 server/client orientation 分裂。不得恢复 `requestGeometryUpdate...` 重试或预打开 `setInterfaceOrientation:`。
- **`0.8.8-117` 已否定**：真机日志与录屏证明 target/App window 已横屏但 system host 仍竖屏，90° adapter 旋转了 stale host 及其内部 portrait 裁剪，造成 `235×130pt` 小卡、黑块、局部画面、内容反向；物理横屏 Panda/rail/More 也因坐标转换后再次手工旋转而反向。不得恢复 hosted-surface transposition/quarter-turn 或仅交换正负号。
- **`0.8.8-118` 已否定**：真机证明红框 `380×215pt`、零client rotation和exact App witness生效，但 window先变`852×393`且interfaceOrientation仍1时，opening误用stable `preserveApplicationTask/system-background` rebind。旧presenter已移除后严格background事务rejected，shell随即detach并`floating-open-aborted`，视觉为黑卡闪退；SpringBoard/王者进程未崩溃。不得在opening恢复该stable rebind或放宽其background readback。
- **`0.8.8-170` 竖横边界**：冷启动虽已得到server/parameter/Host=`852×393`，王者client仍为`393×852/orientation=1`；热复用即使server/parameter=`orientation=3/frame=852×393/angle=90/map canonical`，新Host/client bounds仍为`393×852`。不得把server frame、orientation getter、map/angle或Presenter replacement单独当作client原生横屏成功。171只能从正常系统全屏控制样本读取per-Scene/layout/presentation authority，未取得exact setter ABI与行为证据前不得生产调用。
- **`0.8.8-171/172` 控制样本触发边界**：桌面图标启动不经过三个Workspace open-request hook，171对应Probe计数为0。172只能用现有exact Home→Application MainTransition Prepare与随后front-display exact bundle在2秒内会合；不得放宽AppSwitcher active-state分类、把targetMode为空的事件当业务状态、或仅凭任一单边事件开始采样。
- **`0.8.8-173` 紧凑日志边界**：172正常全屏王者已证明Scene/server保留canonical `393×852` frame并以orientation 3、angle 90、canonical map配合`852×393` Main Display；不得恢复Scene frame宽高交换。173只允许把完整对象快照保留在进程内诊断，把syslog改为有界core/presentation/client字段和scheduled/emitted/cancelled对账；不得据此提前调用任何setter、owner mutation或生产fallback。
- **`0.8.8-174` layout builder取证边界**：173进一步证明正常系统在App进程启动前已由`SBMainWorkspaceTransitionRequest.applicationContext/layoutState`建立overall/primary/per-element orientation、content layout attributes与full space；实际`UIScenePresentationContext`全程`resizesHostedContext=0/hostTransformer=nil/layerOverrides=nil`。174只能枚举method/ivar/property元数据，以及读取现有Direct provider通用request/context的exact零参数getter；禁止获得IMP、读写ivar值、调用builder/setter、创建额外request或提交Workspace transaction。
- **`0.8.8-175` application-context builder观察边界**：174已证明Direct通用context为`contextOrientation=0/layoutOrientation=1/elements=map=attributes=0`，但系统存在`modifyApplicationContext:`、requested entity/space/environment/attributes及`layoutStateForApplicationTransitionContext:`候选。175只允许对exact `SBWorkspaceTransitionRequest -modifyApplicationContext:` (`v24@0:8@?16`)安装一个透传hook：原block同指针传递、original仅一次、前后只读值快照；禁止包裹/替换block、调用requested setter/builder、修改Direct request或执行Workspace transaction。
- **`0.8.8-176` layout-state builder观察边界**：175已证明正常系统`modifyApplicationContext:`只令王者entity `0→1`，返回时context/layout仍`0/1`且requested space/environment/attributes均0；约0.413秒后Prepare才得到完整横屏。176只能对exact `SBWorkspaceTransitionRequest -layoutStateForApplicationTransitionContext:` (`@24@0:8@16`)安装一个透传hook：原context同指针、original一次、原返回state同指针返回；禁止替换context/return、调用额外builder/setter、修改Direct request或提交Workspace。
- **`0.8.8-177` transaction factory否定边界**：177启动归档证明exact hook为`installed=1/originalAvailable=1`；但目标王者冷启动前后，实时流与最终logarchive都只有一次提前约10秒、bundle为空且request token不匹配的调用，真正目标路径调用0。禁止主动复用`SBMainWorkspace -_transactionForTransitionRequest:`，也不得把唯一`SBAppToAppWorkspaceTransaction`样本冒充王者事务。源码可保留作ABI验证，但从178起不得由Service主动启动。
- **`0.8.8-178` App Activation transaction selection观察边界**：只允许在`_executeApplicationTransitionRequest:`、`_selectTransactionForAppActivationRequest:`、`_setCurrentTransactionForRequest:fallbackProvider:`均为`SBMainWorkspace`本类direct method且ABI精确匹配时all-or-nothing安装三个透传hook。每个original恰好一次，原request/fallback block/返回BOOL或transaction均不替换；observer不得调用fallback、额外transaction、builder/setter或commit，不得修改Scene/layout/presentation，也不得进入Direct provider。178仅用于定位真实transaction selection与layout population边界，不是小窗功能修复。
- **`0.8.8-179` 全局首次App启动取证边界**：178已证明成功request在App Activation下游入口前完整，但重载后17次真实图标点击中前16次只有entity-only request、最后一次成功且其他App随后恢复。179只允许对exact `fetchOrCreateApplicationSceneHandleForRequest:`、`_executeTransitionRequest:options:validator:`、`_preflightTransitionRequest:forExecution:`安装三个all-or-nothing透传Hook，并读取request及SceneManager current layout的零参数getter。不得调用validator、自动重复启动、固定延时解锁、伪造layout、替换handle/参数/返回值或把该症状先写成王者特例。175/176/177源码保留但不再主动启动；178只作下游对照。
- **`0.8.8-180` clean-control边界**：179已证明正常全屏王者也可出现App Scene/client横屏而Main Display/系统通知/白条竖屏，用户重装并以王者首App仍复现；首次点击问题不再处理。180必须让174–179全部Workspace证据源码保持链接但不import/start，启动日志精确声明`activeWorkspaceEvidenceHooks=0`，只保留既有只读orientation timeline。不得在控制包新增handle inventory、方向setter、request/layout mutation、App自动重试、通知/白条旋转或小窗业务修复；只有先完成正常全屏王者方向A/B，才允许决定下一步生产修复。
- **`0.8.8-181` 后台跨方向取证边界**：180已确认正常全屏控制恢复，同时确认Home下exact后台跨方向Scene的server frame可到目标比例但generic Presenter/client仍保持container比例。181只能在`Home + exactExistingBackground + constrained cross aspect`启用system warm activation；必须在调用前建立有界Handoff reservation，source目标方向ready后才建立WorkspaceFull→Floating Lease并请求Home。不得影响同方向Direct、Scene absent/cold、当前全屏ExactOwnerHandoff；不得使用整屏cover/snapshot/black fallback、第二Scene、client pixel rotation、frame交换、orientation setter或opening refresh放宽。reservation、未claim Handoff、Lease和局部Placeholder必须在10秒内或任一失败路径清理并恢复Home。181真机只裁决primary可见、source-ready、Handoff publish/release/commit的顺序，不得在录屏/日志前宣称无全屏接管或功能完成。
- **`0.8.8-182` 方案A边界**：只在`Home + exactExistingBackground + constrained cross aspect`预登记assignment source handler。Owner必须先证明系统source Presenter属于exact Scene、native bounds目标比例、唯一`contextId`、remote CALayerHost和精确lifecycle ABI；它只能offer activation block。Service先准备`WorkspaceFull→Floating` Lease并用provider把reservation升级为waiter，Registry之后才能下一主周期授权Owner激活；TargetAcquired后立即请求Home。不得等待Main Display/Bridge ready作为业务门，不得保留181 slow fallback或Bootstrap大块Placeholder。失败有界恢复Home。
- **`0.8.8-183` 显示收敛边界**：Bootstrap目标在SourceReleased前临时成为系统Workspace owner属于该route的预期步骤，不得被旧`workspace-reacquired`保护误判；source release后以及Direct/ExactOwnerHandoff继续保留保护。显示reflow可以在事务或Surface freeze中延迟，但每个deferral必须记录pending，并分别在transition active→inactive或client thaw时对同一Shell/Host同步重放。Bootstrap不得在display basis仍transitional时提交；最终Bootstrap Floating稳定合同除Scene/Surface/Input外还必须验证当前workspace mode、portrait-landscape card和pending状态。该新硬门不得扩散到锁恢复或其他既有settled路径，禁止用后续白条、Mini或任意用户手势补齐首次提交几何。
- **`0.8.8-184` 首次呈现边界**：Bootstrap首层Surface可附着但Shell必须保持`alpha=0/hostRevealed=0`。Reveal准入必须在同一主线程样本同时证明SourceReleased、同步frontmost为Home、当前basis匹配点击前捕获的Home canvas、UIScreen/overlay/root最终canvas可用、原生层仍live，并连续两次成立；任一失败计数归零。隐藏prepare前后必须是同一Shell/Host、完整display contract satisfied、pending0且仍未Reveal，之后只允许一次Reveal。retryable保持隐藏并复用12秒有界轮询；terminal立即清理。禁止用cover、snapshot、第二Scene、像素旋转或提前显示错误Shell掩盖Bootstrap。方案B暂不进入生产。
- **`0.8.8-185` 冷预登记边界**：只有SceneManager getter/枚举完整、contract failure为0、目标handle明确为0、owner disposition为SceneAbsent、frontmost为Home、无retained session且安装方向与Home跨aspect时才可进入ColdBootstrap；`uniqueIdentity=0`单独不是证据。Registry全局只允许一个bundle reservation，必须早于Workspace launch；Owner无reservation时不得执行新增getter，有reservation时也只能提交候选，不能激活owner。Service必须先权威解析并一次性冻结Scene/handle/process，再建立WorkspaceFull→Floating Lease与exact waiter；绑定前禁止Shell/Placeholder/Direct provider，失败禁止Direct回退、第二Scene、方向setter、截图或像素旋转。若用户已切到另一App，清理不得覆盖新的Workspace owner。首次冷App client是否原生目标方向只能由185真机日志和录屏裁决。
- **方案B未来研究边界**：目标是在Home仍为primary/input owner时生成跨方向原生CAContext。当前无已验证ABI，不得把generic Direct、第二Scene、snapshot、pixel rotation、frame/orientation setter、整屏cover或后台常驻预热写成方案B实现。任何研究必须独立证据包、零生产fallback，并在exact设备ABI成立后再讨论接入。
- **WorkspaceFull source顺序**：`ExactOwnerHandoff`是唯一允许source仍live时stage target的make-before-break路线；`DirectSystemScene`仅在无source时立即stage。当前WorkspaceFull owner若只能走Direct，必须先权威观察source release，再创建Presenter。禁止恢复170的“Direct先reveal、Lease仍Prepared再commit”顺序。
- **`0.8.8-119` 当前状态**：opening改为独立 same-Scene presenter refresh：释放旧floating presenter后下一主周期直接从同一Scene建立replacement，不写foreground/backgrounded；Session+Coordinator双层验证Scene/handle/application/client process，随后沿用118 replacement contextID、native orientation、host aspect、display mapping/live binding reveal门。稳定态锁屏rebind零修改。完整测试、debug/final arm64e构建、六个plist和stripped包审计通过；包 `packages/com.xcode.meiflow_0.8.8-119_iphoneos-arm64e.deb` 为 `635286` bytes、SHA-256=`bc1c7bca5c5bb32a64840b42c5fba9e1aa9af9a16c810b50e7e734e98617befa`，主/Prefs UUID=`DDF24E93-97FA-359F-AF5E-2AB4C5DC562D` / `0AC1EE82-86AE-353D-86CA-087A50F02F26`。尚未上传、安装、重载或真机验收。
- **`0.8.8-24` 上传/安装/真机状态**：包 `packages/com.xcode.meiflow_0.8.8-24_iphoneos-arm64e.deb` 已通过既有 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-24.deb`；Mac 与设备端均为 `527704` bytes、SHA-256 `f897211868e7878379b8829f5b9484189805b48d67805985a58aba85537c670d`，设备端 control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-24`、Architecture=`iphoneos-arm64e`，包内及设备实际 dylib UUID 均为 `EEC8C4E3-F4E8-3FD1-B2FA-9991AF6549ED`。`12:00:00–12:00:30` 证明 key window root=`MainTabBarViewController`、浅层 navigation 缺失，同时 exact manager wrapper 与 short/full Push 签名均成立；本包未调用 manager/Push、未改变 navigation/Dock/rebindComplete。最小证据保留，73 MB raw 已删除；B-006-B 仍未通过。
- **`0.8.8-25` 上传/安装/真机状态**：包 `packages/com.xcode.meiflow_0.8.8-25_iphoneos-arm64e.deb` 已通过 USB 上传为 `/var/mobile/meiflow-0.8.8-25.deb`；Mac 与设备端均为 `529138` bytes、SHA-256 `4c4789fda6b4437c59e39f4acbcd82e7b5b9b7f3dc9576ad551c6566ff922fcf`，control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-25`、Architecture=`iphoneos-arm64e`，payload/设备实际 UUID=`3CA652A6-B076-3271-8737-FFDB60C6465A`。`12:12:40–12:13:10` 在 7 个 controller/未截断遍历中得到唯一 list-root candidate；manager wrapper/签名也再次成立，全程无 Push/navigation/Dock/rebindComplete 修改。最小证据保留，66 MB raw 已删除；25 完成行为准入但不是功能修复。
- **`0.8.8-26` 构建/安装/真机状态**：本包只接通 B-006-B list→chat：Inventory/Adapter 建立 generation-level weak navigation + wrapper manager，上下文完整后才发布 `rebindComplete=1`；Connector 仅允许列表态通过 normal `objc_msgSend` 进入 NSProxy forwarding。包 `/var/mobile/meiflow-0.8.8-26.deb` 为 `530718` bytes、SHA-256 `01d7cf180dad1eea041582659478368755f276c5663d91ceb96b88c97ae544b8`，payload/设备实际 UUID=`F3571A12-C40C-3D78-81AB-34EFDAEC3679`。`12:44:25–12:45:00` 同一微信 generation 得到 `candidates/mapped/rebound/target anchors=259`、`navigationAnchors=1/managerAnchors=1/rebindComplete=1`；list→A 和返回列表后的 list→B 均为 `stack 1->2/topChanged=1/sequenceMatched=1/targetObserved=1`，两次 ACK 成功，用户确认头像自动出现、进入正确会话和蓝环正常。B-006 结案并冻结；该结论不包含 B-005 chat→chat。
- **`0.8.8-27` 安装/真机状态**：本包只增加 B-005 chat top `GetContact` 的 metadata-only ABI 日志；包 `/var/mobile/meiflow-0.8.8-27.deb` 的 Mac/设备大小均为 `531376` bytes、SHA-256 `addffda13b88ab0992d9169d05ed08b13f1ab77f8e791953bdba7df12e3eeed8`，control Version=`0.8.8-27`、Architecture=`iphoneos-arm64e`，payload/设备实际 UUID=`1255192D-6FE2-3FDC-870E-3BA106C6EC9C`。`13:00:40–13:01:10` 中 B-006 的 259 项重绑与 list→B 保持健康；B→A 点击已到达 connector，旧短 Push 的 full forwarding 明确带 `reuse=1`，但 top/contact 未切换并负 ACK。由此直接否定“改六参数并传 reuse=YES”。同轮钉死 `GetContact` 与 `OpenMsgWindow...` 的当前微信 exact ABI，准入 28 的高层 open 候选。focused/key 证据已保留，约 255 MB raw 核对后删除。
- **`0.8.8-28` 安装/真机状态**：本包只修改 B-005 chat→chat，exact Open 调用和 B-006 隔离边界同构建记录。包为 `532060` bytes、SHA-256 `afb59c6b5e4e8f5e637ecd84ddd44d698eae72f08442c334951ade95c74c89a5`，payload/设备 UUID=`ABF48AEC-8F35-39D1-A2D0-0A71E312CB60`。`13:13:30–13:13:55` 先完成 list→B 成功链，随后两次 B→A 均通过 current `GetContact`、Open ABI 与 full-hook preflight，却立即 `invoke-failed targetObserved=0`、负 ACK且页面未切换；没有 full navigation sequence。28 因日志字段不足尚不能区分正常 no-op 与 caught exception。focused/key 与 manifest 已保留，约 435.8 MB raw 已删除。
- **`0.8.8-29` 安装/真机状态**：本包只补 28 Open 结果位；包为 `531870` bytes、SHA-256 `7b85d0030062d25817983e40ddf0abbc9d83bbb8f0ea0fd9716627c9a402509f`，payload/设备 UUID=`58F52F6F-302A-3EBC-A4A4-C3761C6E0A22`。`13:24:00–13:24:25` 得到决定性结果：`openCallAttempted=1/returned=1/threwException=0/before=1/expected=2/returned=1/sequenceMatched=0/targetObserved=0`，用户确认 B 未切到 A。exact Open(reuse=YES) 因此是正常 navigation no-op；该路线关闭。focused/key/manifest 已保留，约 239.6 MB raw 已删除。下一步必须采集微信原生 chat→chat 路线，不得猜 `reuse=NO` 或放宽判真。
- **B-005 原生视觉/栈合同**：`13:29:02` 微信快捷回复原生样本在 full Push 前已将同一 navigation 恢复为 `stack=1/top=list`，Push 后为 `stack=2/new chat top`；参数带通知专属 `CMessageWrap/NSDictionary/completion`。用户确认前端呈现为旧聊天直接打开目标聊天，中间 list 不可见。后续只可复用“同 main-loop、无动画 root-reset→已验证 list Push”的语义，不得伪造通知专属对象。
- **`0.8.8-30` 安装/真机状态**：包身份、短程通过证据和 route 合同保持不变；但 B-005 不再写成完全结案。`13:52:30–13:52:47` 的 sequence 13 已产生 new chat top，随后仅因 settled `CContact` 对象指针不同而 `topContactMatches=0/settle-failed`，并引发 active key 未推进、后续点击 `native-failed`。B-007 在 `13:50:00–13:52:00` 同包上确认 PID/Scene 未销毁，解锁后同一 Scene content=`notReady/Background` 而 shell 未 rebind，截图黑屏。两项最小证据与 manifest 保留于 `/private/tmp/meiflow-evidence-b007-baseline-08830-20260814.qJpe8q`，263822485-byte raw 核对哈希后已删除。
- **`0.8.8-31` 安装/取证状态**：只增加 B-007 lockstate/surface 三点采样、B-005 stable identity 布尔对照和 B-005/B-006 activation-anchor 布尔门日志；weak contact 缺失时旧诊断会尝试 `GetSessionByUserName:`/exact `MMSessionInfo.m_contact`，但结果不写回、不参与导航。包已由 Mac 经 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-31.deb`；Mac 与设备端均为 `539576` bytes、SHA-256 `22311a4d5de56479fba7be6b1455ad6dd0039b54ddedfc4074718623960a5164`。安装后 `dpkg-query` 为 `0.8.8-31`，新 SpringBoard PID 8233 于 `14:46:32.964` 启动，设备实际 dylib 与包内 payload UUID 均为 `13B4D777-5264-32CC-B46F-8EB3246357B0`。`14:51:00–14:52:00` 已确认 B-007：锁定 `rawState=1` 时同一 Scene ready，稳定解锁 `rawState=0` 后同一 session/Scene/handle 变为 Background/contentState=0/layer=0但 shell/coordinator 留存，截图黑屏；微信进程未死。`15:01:00–15:02:05` 又确认 17 次 Dock 点击全部到达 transport/ACK，12 次失败均为目标 weak contact 已释放；旧重解析因误用 `MMMsgLogicManager` proxy 而 12 次全部 signature=0，不能据此判定目标确实无法重新取得。32 才改为正确 `MMNewSessionMgr` 只读取证。
- **`0.8.8-32` 安装与否定证据**：包只增加 B-007 presenter-only same-Scene rebind 与 B-005/B-006 正确 SessionManager 只读取证；包为 `873442` bytes、SHA-256 `124980b3f7333c9ff585c331e1ada57c9f3c2e6c472d236862f74df4e071ed9c`、payload UUID=`9930B8FB-1348-412B-8635-B365D2563661`，用户已安装/重载且设备实际 UUID 一致。`15:40:00–15:40:50` 确认 admission 和同一 Scene/handle/process 均成立，但旧 presenter deactive 后以相同 identifier 创建 replacement 时触发 UIKit assertion，恢复失败并黑屏；该路线关闭。B-005/B-006 的新诊断尚未单独实机取证。
- **`0.8.8-33` 安装与真机状态**：包为 `545226` bytes、SHA-256 `aeacfa177047a90f74a4907885b503270595768b9a35065b008bb012d7b5f362`、payload UUID=`985420EE-E0D4-3EC7-9A28-F74584E9BCD0`；设备 `dpkg-query=0.8.8-33` 且实际 dylib UUID 与 payload 一致。B-007 在 `16:07:00–16:08:00` 的 owner-resume 为 `success=1/sameSceneObject=1/sameHandleObject=1/ownerResumeUsed=1`，恢复 foreground/contentState=2/layer=1、无 UIKit assertion，用户确认最终内容正常可交互并接受约 `200ms` 解锁闪烁。B-005/B-006 的正确 SessionManager 只读取证保持不变，尚需独立取证。
- **`0.8.8-33` B-005/B-006 独立取证**：`16:14:25–16:15:25` 中 5 次 live target 进入 Connector，4 次成功替换后 completion 均证明旧 current weak contact 已释放；12 次 missing target 的 `GetSessionByUserName:`、`MMSessionInfo.m_contact` 与 exact `CContact` 返回全部成功、无异常，但 Adapter 固定记录 `resultApplied=0`，下一行仍是 `targetContactPresent=0/connectorInvoked=0`。因此允许 34 使用本次 activation 内的 ephemeral resolved target，不允许把 NSMapTable value 改 strong、写回长期 anchor、持久化 native object或显示/记录 raw username。保留目录 `/private/tmp/meiflow-evidence-b005b006-08833-20260814.z1H1nY` 的 focused/chain/manifest；`118273578`-byte raw 已删除。
- **`0.8.8-34` 安装/真机状态**：包 `packages/com.xcode.meiflow_0.8.8-34_iphoneos-arm64e.deb` 已通过既有 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-34.deb`；Mac/设备均为 `545622` bytes、SHA-256 `3f80102371d681a4db63665eb309ee84ddd0b6298797895bf194dcd63f1977ba`，payload/设备实际 UUID=`64F094C1-BD7B-3732-BBD9-EF08166AE9F0`，设备安装版本已核对为 34。`16:56:40–16:57:30` 的 19 次 activation 中，missing target 在 `targetResultApplied=1` 后成功进入 Connector 并完成一次切换；此后 target/current exact 重解析继续成功，但 34 固定 `currentResultApplied=0`，15 次失败均在 `currentAnchorVerified=0` 处、Connector 未进入。故 34 只关闭 target 子断点，不是 005/006 联合结案。
- **`0.8.8-35` 安装/真机状态**：包 `packages/com.xcode.meiflow_0.8.8-35_iphoneos-arm64e.deb` 已通过既有 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-35.deb`；两端均为 `545996` bytes、SHA-256 `b153b330c285a07250444725e175aab2c285be296e89a52e3a22bb430ddb8f30`，payload/设备 UUID=`AB44AB7F-471D-3445-8F3F-F7A790FB6A40`。target/current 对称重解析与 stable-identity Connector 路线已由用户连续切换确认可用；但 `17:26:00–17:27:30` 暴露另一个身份层 bug：完整重绑后 registry 本应为 259 项，重复交互却出现多次 `created=1` 并增长到 263，同一业务会话产生了不同 handle，后续副本出现 `pre-invocation-contract` 失败。
- **`0.8.8-36` 安装与验收状态**：候选包 `packages/com.xcode.meiflow_0.8.8-36_iphoneos-arm64e.deb`，Version=`0.8.8-36`、Architecture=`iphoneos-arm64e`、`546962` bytes、SHA-256 `c61b727b2c10507b26718be935a378aa02dc5b249e7fae83be682b1174381231`、payload UUID=`521A7D80-3BA1-3594-BD5A-50B9B085FF66`。本地完整测试、final 编译、包 control/UUID/独有字符串核对通过；设备 `dpkg-query` 与实际 dylib UUID 一致。`18:05:00–18:07:00` 的两代 259 项重绑、24 次切换和用户视觉验收已关闭 B-005/B-006 与 Dock 唯一身份/排序/固定合同。
- **B-003 统一层级长期合同（用户确认）**：轻量、Mini、挂载小窗与底角 fan/More/orb 统一归入 FloatingDock 之上的 MeiFlow 窄层级带，并统一位于普通全屏 App 之上；可见 Launcher 控件允许比 shell 高一个最小内部偏移，避免被小窗遮挡，不要求完全相同数值。所有窗口保持 non-key。真正 AppSwitcher、通知中心、控制中心、锁屏是正交遮挡边界，不得通过无限抬高 level 穿透；AppSwitcher 隐藏必须同时有 semantic active 与 exact application-key visual evidence。普通 application/home transition 中 retained `SBMainSwitcherWindow` 即使为 key也不得隐藏小窗或 fan。
- **B-003 `0.8.8-37` 候选状态**：`0.8.8-36` 的 `18:23:40–18:24:10` 已用设备日志确认旧 key-only 门同时隐藏 shell/fan；最小证据与 manifest 保留于 `/private/tmp/meiflow-evidence-b003-08836-20260814.3a96yi`，163469815-byte raw 核对 SHA-256 后已删除。37 源码按 above-Dock 层级与 semantic+key 双证据门完成；候选包 `packages/com.xcode.meiflow_0.8.8-37_iphoneos-arm64e.deb` 为 `547142` bytes，SHA-256 `06407273705d04c9fbfebb031f8c7a62d2f08f771a0b98088cd345af177facdf`，payload UUID=`77719EE7-BAFE-3CB7-A890-A25B853E43E4`。Mac 已通过 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-37.deb`；设备端大小、SHA-256 与 control 的 Package=`com.xcode.meiflow`、Version=`0.8.8-37`、Architecture=`iphoneos-arm64e` 均一致。当前 `dpkg-query` 已核对安装版本为 37，但 B-003 仍未完成目标设备功能验收，安装状态不得扩大为功能通过。
- **`0.8.8-38` 状态**：包 `packages/com.xcode.meiflow_0.8.8-38_iphoneos-arm64e.deb` 已通过既有 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-38.deb`；Mac/设备均为 `546522` bytes、SHA-256 `d673e00d51ec3f997b9e4f871727838af3a6c6c046610f78c113f408f337934f`，设备端 control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-38`、Architecture=`iphoneos-arm64e`。2026-08-16 重新连接时 `dpkg-query` 已核对设备安装为 `0.8.8-38`；安装不自动代表 38 新功能已通过实机。
- **`0.8.8-39` 状态**：包 `packages/com.xcode.meiflow_0.8.8-39_iphoneos-arm64e.deb` 已通过既有 USB `iproxy` 上传为 `/var/mobile/meiflow-0.8.8-39.deb`；Mac/设备均为 `553868` bytes、SHA-256 `c61ad55a972fe3b635ad4e6ac0fcbaea10b0e8ed764734533cb706f4b02397ef`，设备端 control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-39`、Architecture=`iphoneos-arm64e`，payload UUID=`615B2109-FE7F-3B7F-8E74-79B4083EED21`。用户重载后确认通知下拉可正常打开对应 App Lightweight；13:17 截图同时证明键盘仍缩在小窗宽度内，39 的键盘外置未通过。
- **`0.8.8-40` 状态**：包 `packages/com.xcode.meiflow_0.8.8-40_iphoneos-arm64e.deb` 已通过 USB 上传为 `/var/mobile/meiflow-0.8.8-40.deb`；Mac/设备均为 `554090` bytes、SHA-256 `e97879e77a97d010d7c3e45ff1968c14bb21d71bbeb088f0aa184d40b0226a64`，control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-40`、Architecture=`iphoneos-arm64e`，payload/设备实际 dylib UUID=`983CA8B6-8393-3B7F-ACC4-123B28CFC371`。设备 `dpkg-query` 已核对为 40，设置 bundle 已核对“下沉键盘”默认关闭；TrollOpenJB/TrollOpenKeyboard 仍禁用。用户重载并开启后，13:37 实时日志证明偏好、SpringBoard state、微信 exact Scene 接收和 393pt 键盘 frame 回传均成功，但视觉仍限制在小窗宽度，因此 40 未通过下沉键盘验收。
- **`0.8.8-41` 状态**：包 `packages/com.xcode.meiflow_0.8.8-41_iphoneos-arm64e.deb` 已通过 USB 上传为 `/var/mobile/meiflow-0.8.8-41.deb`；Mac/设备均为 `554416` bytes、SHA-256 `10cc172b5173243df7ddd1df245fc25f7cc03d236c729fb1a906738ed43ce48b`，control 为 Package=`com.xcode.meiflow`、Version=`0.8.8-41`、Architecture=`iphoneos-arm64e`，payload/设备实际 dylib UUID=`EB67A01F-B710-3200-BC7C-D3EB6A77D16D`。用户已重载并确认视觉仍未全宽；13:48 日志证明 physical reference=393×852、portrait intersection=241 均已命中，因此 41 未通过，UIKit 逻辑几何缓存假设被否定。
- **`0.8.8-42` 状态**：包 `packages/com.xcode.meiflow_0.8.8-42_iphoneos-arm64e.deb` 已通过 USB 上传并安装；两端 SHA-256 均为 `f761cecabe61b8c77c9aa9e7b4356ebe2e517bac6b27d3badc3d050223f5f72a`，大小 `557286` bytes，payload/设备实际 dylib UUID=`AF672A0D-E007-35F2-AA37-EB11C684F142`。用户重载并开启下沉键盘后出现透明键盘和输入阻断，SpringBoard 在 14:18:32、14:19:52 两次 watchdog；第二份 stackshot 符号化到 Presenter 的 keyboard layer host 注册/重挂载路径。42 已否定，不得作为安全基线继续使用。
- **`0.8.8-43` 状态**：安全回退同时移除 SpringBoard `_UIKeyboardLayerHostView` hook/重挂载和小窗临时上移，不改通知下拉、固定全屏斜滑缩 Mini 或 QuickReply。包 `packages/com.xcode.meiflow_0.8.8-43_iphoneos-arm64e.deb` 为 `553718` bytes、SHA-256 `f956e714a4337a2497d42002806f9fdffd0cd5fe638d1663da86c87ed116ccd2`、payload UUID=`8713BB13-167C-3DB3-A3F7-5574A70A286C`；完整测试、plist lint、diff check、arm64e final 构建和包内危险字符串反向检查通过，尚未上传或安装。后续独立键盘承载从 44 起递增。
- **`0.8.8-44` 状态**：独立 `MFKeyboardCarrierController` 已接线。host hook 只在 `%orig` 后登记，层级变更异步执行；carrier 使用键盘 host 自己的 `UIWindowScene`、非 key、键盘矩形外穿透，并在 identity/frame、Mini/Edge/全屏、锁屏、Switcher 或设置关闭时恢复原层级。Presenter 不持有键盘状态，App shell 不上移。包 `packages/com.xcode.meiflow_0.8.8-44_iphoneos-arm64e.deb` 为 `560618` bytes、SHA-256 `32c44fb328b12cce6ff0d5b3cd37bf4b114c2a44071d1c4d11a8ef6859f310d5`、payload UUID=`CFA12116-F767-36D5-831B-E562D0DB8688`；2026-08-16 已上传、安装并由用户重载，用户确认键盘已经独立下沉显示。长期反复恢复、Switcher 与 watchdog 仍需作为回归项。
- **`0.8.8-45` 状态**：主小窗与键盘 carrier 统一使用本地坐标乘当前 scale 的交互几何：顶边总高 `40pt`（上、下各 `20pt`），左右底角为本地 `64pt × 20pt` 竖/横双臂 L 形热区；键盘支持顶边移动及双底角等比缩放，App shell 不移动。白条保持 `48×4pt`，上下间距均改为 `10pt`。包 `packages/com.xcode.meiflow_0.8.8-45_iphoneos-arm64e.deb` 为 `564392` bytes、SHA-256 `a7c3876cf149b212ce3ec2af7801b2b0f9957f7b87786661c3cd0a539f2b6ec4`、payload UUID=`45900A54-BE83-3F68-AD7D-C0140B703001`；完整离线测试、RootHide final 构建和包内 control/symbol 核对通过。已通过 USB 上传为 `/var/mobile/meiflow-0.8.8-45.deb` 并安装，设备端包哈希一致、`dpkg-query=0.8.8-45`、实际 dylib UUID 与 payload 一致；用户随后已重载，新增交互位置结果见下一条。
- **`0.8.8-45` 真机补充**：用户已重载。截图证明键盘默认 frame 过大并向右越屏、顶部移动区不可见；主小窗底角横臂锚定 shell 白条底边而偏下。45 的新增交互位置未通过验收，不能再标为“尚未重载”。
- **`0.8.8-64` 真机补充**：用户手动安装并重载。全局位置持久化存在，但 21:08 视频和红线截图证明抖音内部键盘仍按短 source frame 裁成三排，透明顶边在 guide 改为不可交互、pan 改挂 root 后无法移动；不得再把 64 写成待安装或键盘跨 App 已通过。
- **`0.8.8-65` 候选**：冻结代码 `54d14dbcd6beba78b71c424675b09d12e464d255`、tag=`meiflow-0.8.8-65-code`。包 `packages/com.xcode.meiflow_0.8.8-65_iphoneos-arm64e.deb` 为 `593422` bytes、SHA-256=`2c776b40bc254326f6fde7c773d488d8e20cce2ec3cb41b158064484cba85786`，主/Prefs UUID 分别为 `22A10A00-2332-3400-AB1F-19080CABC5B7`、`A78B9A0A-D5A1-3179-908F-7A19784DF185`。它只恢复透明 top guide 的真实命中身份，并把短 source crop 扩展到 iOS 17.1.1 原生参考高度；QQ/微信 exact 路由不改，当前待安装验收。
- **`0.8.8-65` 顺延边界**：设备交付前用户补充 QQ Lightweight 的键盘会让微信 Mini 会话无效上移；该组合只是全局缺口的首个证据，65 尚未隔离任意非目标 bundle/Scene 的系统 keyboard intersection，因此由 66 接替。65 的包身份保留用于审计，不覆盖、不作为当前交付候选。
- **`0.8.8-66` 候选**：冻结代码 `593d59574be7cc39cb45fd2ea623cd0d0c5fd3ef`、tag=`meiflow-0.8.8-66-code`。包 `packages/com.xcode.meiflow_0.8.8-66_iphoneos-arm64e.deb` 为 `594036` bytes、SHA-256=`4289a4a3c2bce64ecd07d017b1c14c1dc953191b90c3abe07ef5915829642091`，主/Prefs UUID 分别为 `E7CA73AE-F271-3504-A606-3BE89C387658`、`A24527AE-4ED7-3CDE-A406-6B10766CBC55`。生产策略按任意 bundle+Scene context 隔离外来键盘 avoidance，无 App 特判且不改变 responder；继承 65 的透明命中面与短 source crop 修正，待真机验收。
- **`0.8.8-66` 真机补充**：非目标 context suppression 已由日志证明生效；但不同 App 的首次 intent 被旧 manual-close owner poll 阻塞约 5 秒，抖音只有早期 `77.333pt` visible frame而未 externalize，重叠小窗的中央键盘顶边无 carrier 事件。66 因此由 67 接替，包身份保留用于审计。
- **`0.8.8-67` 候选**：冻结代码 `ca15f8de233813db9b817f6d40b2c7be7c2f5ad8`、tag=`meiflow-0.8.8-67-code`。包 `packages/com.xcode.meiflow_0.8.8-67_iphoneos-arm64e.deb` 为 `594274` bytes、SHA-256=`cef8d73bffe615b21b0a02145cb71d75d20861317e7648e53e9d00a699393681`，主/Prefs UUID 分别为 `824B58CE-FB38-340A-87D6-D57DEF6A8F3C`、`27E46379-7F9C-39FC-8EAF-375D801DC58C`。它只增加 Launcher-superseded Presenter-release fast terminal、系统最终 keyboard frame 通知和既有 top region 的跨窗口 hit-test 优先；不改变普通 owner poll、96pt 门、bundle/Scene identity 或视觉层级，待真机验收。
- **`0.8.8-67` 真机补充**：DidShow/DidChange和 Lightweight fast close 生效，但抖音高 raw frame仍裁掉底排、中央重叠没有进入 pass-through、Mini close仍走 5 秒 poll、retained current App可能误进 Home owner timeout。67 由 68 接替，包身份保留审计。
- **`0.8.8-68` 候选**：冻结代码 `8d6482f94d8dbdb999f37969791caa7f9350553c`、tag=`meiflow-0.8.8-68-code`。包 `packages/com.xcode.meiflow_0.8.8-68_iphoneos-arm64e.deb` 为 `596978` bytes、SHA-256=`01eaf1bc45ff4eea69b1e888634df3fb6d50c497fac148e41f43296b9af264c0`，主/Prefs UUID 分别为 `18907F07-3C6B-39AB-8FFA-4CE609221B3A`、`47325881-B428-371C-8837-3AF28429CE43`。它统一三态、同/异 bundle 的 keepalive supersede，增加 retained exact hot restore、固定 native keyboard crop、shell 输入树 proxy 和小窗移动 exact keyboard dismiss；用户已安装并取证，结论见下一条，不能继续作为当前候选。
- **`0.8.8-68` 真机补充**：固定 crop与 exact keyboard dismiss 生效，但 shell root proxy没有取得 Hosted Scene中央重叠触摸；更严重的是 Presenter fast terminal在 App Scene仍 foreground时就发布 retained task，抖音声音继续、后续微信误进 owner timeout并呈现全屏。68 不得再作为当前候选。
- **`0.8.8-69` 候选**：冻结代码 `ef0247f8033d7871e8a7eab440a25f992eaf3578`、tag=`meiflow-0.8.8-69-code`。包 `packages/com.xcode.meiflow_0.8.8-69_iphoneos-arm64e.deb` 为 `597560` bytes、SHA-256=`cb51e52fc921a3d4b778fdd0e1ce01a0d041d5ec373c60c1a6fcfb44d107c1fa`，主/Prefs UUID 分别为 `C4D96B34-7235-366F-9BCC-A81485F1153A`、`6E5BAD3B-3B32-3197-95FB-709F2476B2D2`。用户已手动安装并重载，设备dpkg确认69；Lightweight仍因旧五秒Parked保留前台声音，shell顶层键盘view仍拿不到中央触摸，69不得继续作为当前候选。
- **`0.8.8-70` 候选**：冻结代码 `2b9df5a88a9fa98dadea0580abbaa055be42e0f4`、tag=`meiflow-0.8.8-70-code`。包 `packages/com.xcode.meiflow_0.8.8-70_iphoneos-arm64e.deb` 为 `595008` bytes、SHA-256=`cc4acdc48ea0eea1c73cbf708ecf8947719af81890141608b4a0d1f43f4f6255`，主/Prefs UUID分别为 `1E36D884-EB33-33AB-BA90-406FD48E7BA7`、`50576A4E-1299-3C68-842C-BA57C3847E13`。删除全部 manual-close Parked合同，三态从手势提交即进入同一后台事务；键盘顶边只有 `_UISystemGestureManager`主显示 recognizer一个owner，Carrier本地pan与shell proxy均删除。完整离线测试和验包通过，尚未上传、安装、重载或真机验收。
- **`0.8.8-70` Safe Mode**：用户手动安装重载后，SpringBoard在dylib initializer内调用`MFRegisterSystemGlobalGestureRecognizer -> MFMainDisplayIdentity -> mainDisplaySceneManager`，触发`SBFaceContactExpectationManager`启动断言并两次`EXC_BREAKPOINT/SIGTRAP`。70不得再次安装；该崩溃与小窗关闭业务无关。
- **`0.8.8-71` 候选**：冻结代码`4a6ab96`、tag=`meiflow-0.8.8-71-code`。包`packages/com.xcode.meiflow_0.8.8-71_iphoneos-arm64e.deb`为`595016` bytes、SHA-256=`22b6c511f1612185723016e05e48e82859ea2a1bd9ecdb3b758c737304513dc1`，主/Prefs UUID=`901666EC-5ACB-3488-AC31-BEDFD8194F5D`、`CAB16ABF-8238-3154-A1B3-38461363E784`。只把系统手势注册从Carrier `start`延后到有真实键盘输入的`reconcileForReason:`；用户已手动安装并重载，Safe Mode消失且键盘顶边中央/左右拖动通过，键盘阶段冻结。关闭性能日志暴露的5秒owner poll由72接替。
- **`0.8.8-72` 候选**：冻结代码`a2cd65a12bc4d25c93afb09d92b4225c292f77ef`、tag=`meiflow-0.8.8-72-code`。包`packages/com.xcode.meiflow_0.8.8-72_iphoneos-arm64e.deb`为`597636` bytes、SHA-256=`f0dd0fccabebadff6aa54ee5e35d37346c55f01a83570ad7f0063ee607c25a5b`，主/Prefs UUID=`93DC66D3-2B6E-3511-A0BB-DEF5862976FA`、`A943D7CA-B5B2-3B29-90D4-8150C5F25B48`。三态关闭改为exact FBScene settings系统后台提交并删除`100×50ms` keepalive owner poll；关闭/切换期间普通用户open/focus/shrink只保留latest-wins一个，内部replacement replay独立。键盘、QuickReply、锁屏与全屏门禁不改。完整测试、final build和验包通过；按用户要求未上传、安装或重载，功能与性能仍待真机。
- **`0.8.8-73` 候选**：冻结代码`98d6b678553da07427585f274ca887ea9fd0bbe4`、tag=`meiflow-0.8.8-73-code`。包`packages/com.xcode.meiflow_0.8.8-73_iphoneos-arm64e.deb`为`597752` bytes、SHA-256=`509bfa7a57663f7b5a93e2a0175330f7c4bba536ecea4db226d409b5d1522bca`，主/Prefs UUID=`2FF54DB7-F7DA-3F88-89E1-4C1DC35E5E78`、`A32D706B-1DD4-36C9-8A2C-6374EBF77E7D`。只优化稳定态开销：Surface timeline在保留一个committed样本后停止；非终态root report使用50ms单飞合并且stable/terminal仍立即写；1秒foreground heartbeat继续刷新freshness但相同语义不再通知Launcher。72关闭、键盘、QuickReply、锁屏、三态和首帧/全屏门禁不改。完整测试、final build和验包通过，未上传/安装/重载。
- **`0.8.8-74` QQ/抖音诊断候选**：冻结代码=`16f0a8c97d47909f965ce618c75cab03431371e5`、tag=`meiflow-0.8.8-74-code`。包 `packages/com.xcode.meiflow_0.8.8-74_iphoneos-arm64e.deb` 为 `603414` bytes、SHA-256=`1e301816b16fb81dcc15951e85b4b09439c6632fffb7d7747155181697a94212`，主/Prefs UUID=`A66D3D8F-9D0A-31E0-A9A8-7238F9678193`、`DD5FEDC7-75CD-376E-87FF-2020CDE8733F`，均为 `arm64e/minos 17.1/SDK 26.2`；control=`0.8.8-74/iphoneos-arm64e/Installed-Size 1944/firmware >=17.1.1 && <17.1.2`。App探针只对 QQ `9.3.35.609` 和抖音 `399017` 精确门生效，只记录公共UIKit页面/列表类与Objective-C方法元数据；通知只记录路径/类型/长度schema。不得调用App私有selector、读取或记录身份/昵称/头像/正文、写Dock/store、改变navigation或执行notification action。完整测试、final build和验包通过；用户随后手动安装并完成页面/QQ通知取证，抖音通知崩溃结论见下一条。它不是生产功能包。
- **`0.8.8-74` 真机否定**：QQ/抖音全屏与Lightweight A/B页面ABI、QQ三次通知schema均已取得；抖音首条通知于`14:47:49.200`触发SpringBoard `EXC_BAD_ACCESS 0x10/SIGSEGV`。Crash UUID与74主dylib一致，faulting queue/stack精确进入`MFWeChatNotificationIdentityDiagnostic`，根因为nil matcher在percent-decoded分支被无条件调用。74不得继续安装或重复通知测试，已取得页面证据由75保留使用。
- **`0.8.8-75` 抖音通知安全候选与真机结果**：冻结代码=`3f48ad06ec9ac8a1c4117f23d4ca0032ba815a97`、tag=`meiflow-0.8.8-75-code`。包 `packages/com.xcode.meiflow_0.8.8-75_iphoneos-arm64e.deb` 为 `598070` bytes、SHA-256=`91c381297bd6977968aacb0e3a09cdf224d5f7dccb3c7b9a93e04492a41a6ff9`，主/Prefs UUID=`D65F88B1-7BE7-3A6D-9881-B0C81889AD26`、`8A29B1A3-138D-30C9-AF9F-1087BBB3DAC0`，均为`arm64e/minos 17.1/SDK 26.2`；control=`0.8.8-75/iphoneos-arm64e/Installed-Size 1912/firmware >=17.1.1 && <17.1.2`。App页面probe已退出Tweak/Makefile，QQ schema停止；只修nil matcher并对抖音身份形路径输出最多24条SpringBoard进程内随机key HMAC指纹。用户安装后设备UUID一致；A/B/A三条通知期间SpringBoard PID始终25059且无新crash，threadIdentifier指纹满足X/Y/X，系统侧抖音会话键确认。指纹不可持久、不是opaque handle；该结果不代表App侧getter、Dock或激活已支持。
- **`0.8.8-76` getter诊断候选与真机结果**：冻结代码=`2efe648370b62e1421e3266050b53292911cfd6a`、tag=`meiflow-0.8.8-76-code`。包 `packages/com.xcode.meiflow_0.8.8-76_iphoneos-arm64e.deb` 为 `603646` bytes、SHA-256=`3e80583d599b7075b6d8da4260bc2f23dec0a2a0c99a6a59ee95712b0ddee831`，主/Prefs UUID=`CE1D5E78-0C22-3E6D-B60D-07F58E1BF55D`、`A5CD748B-0D52-3621-9878-67182B58FF52`。用户安装后UUID一致、SpringBoard PID25286全程不变且无新crash；抖音conversationID返回33字符NSString、shortID返回NSNumber，QQ current context getter为`NTAIOChatViewController -getAIOChatContext @16@0:8`/offset134031840。共享key一次性准备与keyboard profile apply竞争后未重试，且无banner transition导致无thread fingerprint，所以跨进程equality未通过。76不得写成最后诊断已完成，更不得写成Dock/激活支持。
- **`0.8.8-77` 最终关系诊断候选**：冻结代码=`c4243f32afe033b812aee436cd21d68e274657b9`、tag=`meiflow-0.8.8-77-code`。包 `packages/com.xcode.meiflow_0.8.8-77_iphoneos-arm64e.deb` 为 `606488` bytes、SHA-256=`ca432e2659ebec1205d7ad8fa5bbe59b5d7a4f22e675f1a3f5ad43f3744ad020`，主/Prefs UUID=`9FC8CE2A-2AEE-32FB-9B95-6B69568926C5`、`EBC8CF87-E5A7-3E21-8C7D-0B223FB03D80`，均为`arm64e/minos17.1/SDK26.2`；control=`0.8.8-77/iphoneos-arm64e/Installed-Size1944/firmware>=17.1.1&&<17.1.2`。只补4次profile重试、ShortID NSNumber、QQ context/peer三getter、banner thread 120秒内存记录及exact/prefix/suffix/contains关系；原值不日志/落盘，禁止navigation/jump/store/Dock/action。完整测试/final build/验包通过，未上传/安装/重载。
- **`0.8.8-46` 状态**：已上传、安装并由用户重载。目标 viewport `{17,530,359,231}` 正确，但 19:10 实时日志显示 host 原 transform 已含约 `0.5725` 的 App 小窗缩放，46 又拼接 `0.9135`，并得到异常中心 `{319.2,-218.6}`，造成键盘内容二次缩小右移。顶部蓝区上方部分因 `MFPassThroughWindow` 返回 nil 穿透，下方部分又与内容 pan 竞争，App 拖动仍偶发失败。46 未通过本轮验收。
- **`0.8.8-47` 真机状态**：App 与键盘顶部统一为本地上 `20pt`、下 `20pt`、总 `40pt`，键盘原 transform 只供恢复，外置期间只应用一次 carrier scale。包 `packages/com.xcode.meiflow_0.8.8-47_iphoneos-arm64e.deb` 为 `566110` bytes、SHA-256 `f7ef572dd5209c46702324f93e8543f7a616084f8efee7896a3ca1da17fba11d`、payload UUID=`F956537B-4615-33AA-ABDF-EEF70385218B`；已安装、重载并完成 2026-08-17 实时取证。日志证明 carrier 错用先到的 37pt 临时 frame 挂载且未消费后续 278pt 正式 frame；截屏服务令系统收回 host 后没有再次 mounted。47 的 frame/ownership 生命周期未通过。
- **`0.8.8-48` 候选**：首次挂载拒绝临时底部条，正式 frame 变化会动态重排；系统收回 host 后只在 exact identity/Scene/frame 继续成立时执行有界延迟重获取，最多三次尝试、连续收回最多三轮，稳定挂载 3 秒才重置预算。包 `packages/com.xcode.meiflow_0.8.8-48_iphoneos-arm64e.deb` 为 `568676` bytes、SHA-256 `f29180102a813886d6d022bb293221edc90c85673ea6bdf2647258fd89145841`、payload UUID=`2876E532-0B67-3E33-A419-34F10D79491A`；完整测试、diff check、RootHide arm64e final 构建与验包通过，未上传、安装或重载。
- **Dock 固定/常用/原生顺序长期合同**：一个 stable identity 在同一 generation 只能对应一个 session key/opaque handle，即使微信返回新的 `CContact` 实例也必须复用；线性 Dock 顺序固定为“可选的一个持久固定会话 → 排除固定后的两个 activationCount 最高常用会话 → 微信当前完整主列表原生顺序”，全链只能出现一次。没有固定会话时直接从两个常用会话开始。长按头像 3 秒设为唯一固定会话；固定状态跨 SpringBoard/微信 generation 持久，只有完整持久 inventory 明确不再包含该 handle 时才清除。固定头像始终只显示彩虹圈，当前 selected 蓝圈与未读绿圈都不得覆盖或替换彩虹圈；只有未固定未读头像显示绿圈。未读状态不参与排序。排序不读取、不展示消息正文、username、nickname 或微信号。
- **`0.8.8-17` 上传状态**：候选包已上传至 `/var/mobile/meiflow-0.8.8-17.deb`，电脑端与设备端均为 `521050` bytes、SHA-256 `d7caa4f8289e399a3e82fc8d9d7a9593302527b980caa9236bfbd00b05a0136b`；设备尚未安装，当前仍为 `0.8.8-16`。手机端仍由用户执行 `sudo dpkg -i /var/mobile/meiflow-0.8.8-17.deb && sudo sbreload`。
- **B-006 旧数据边界**：用户明确不要求继承 `0.8.8-17` 以前的头像或 handle。`0.8.8-18` 必须从空的 SpringBoard-owned store 建立新记录，不读取、不迁移、不兼容微信容器中的旧 HMAC key/sessions plist，也不增加双写回退；后续常驻合同以 18 首次自动枚举生成的数据为起点。
- **`0.8.8-18` 上传/安装状态**：Mac 已通过现有 USB `iproxy` 上传 `/var/mobile/meiflow-0.8.8-18.deb`；电脑端与设备端均为 `525642` bytes、SHA-256 `72bd26d10f6e0fe81160d4668108d5ee9dfeec8b7498713a0948f57142fbad2e`。手机端由用户执行 `sudo dpkg -i /var/mobile/meiflow-0.8.8-18.deb && sudo sbreload`，并于 `18:33:20` 确认重载；`18:36:50–18:38:00` 两次杀微信后无需进入会话即可自动出现头像，第一阶段通过，但 navigation/manager、点击和关机重启仍未验收，B-006 未关闭。
- **B-006 全主列表镜像合同（用户确认，19/20 实机校正）**：Dock 数据源不得固定截断为 32 条；应完整遍历微信会话管理器报告的集合，只用 `exact MMSessionInfo && isHidden=NO && isInChatBox=NO` 三项结构条件准入。`isChatSession`、conversation kind 和 brand 只允许作为诊断元数据，不得排除公众号、服务号或其他真实存在于主会话列表的条目。exact `internalUsername` 是每条记录必须具备的稳定内部身份；nickname 是不展示的可选内部字段，缺失时写空且不得阻断全集合；exact avatar 不可用时使用统一占位头像，不得删除该会话。缺少 exact `CContact` 的条目可以显示但不得伪造可点击 native anchor。`4096` 仅作为 ABI 损坏/异常返回的 fail-closed 安全门，不是产品展示上限；单头像、聚合 IPC 和持久文件仍保留字节上限。任何 `reportedCount>0` 却得到零候选、身份映射不完整或重复身份的结果必须保留旧 store，adapter/transport 也必须拒绝空 rebind。Dock 仍为 5 个可见槽位，通过横向滚动访问完整集合。
- **`0.8.8-19` 上传状态**：用户明确授权后，Mac 已通过现有 USB `iproxy` 上传 `/var/mobile/meiflow-0.8.8-19.deb`；电脑端与设备端均为 `525678` bytes、SHA-256 `0ddbcd0b943f3cfad5b64d0b0b27a6fc091a47bde1d88c52c927ba11c512cd79`。本次只上传并校验，未代替用户执行安装或 `sbreload`，不得把上传成功当作实机通过。
- **`0.8.8-20` 上传/安装状态**：用户于 2026-08-14 明确要求重新连接 USB 并上传；重新枚举确认 UDID `<device-udid>`、既有 `iproxy 2222:22`、SSH 目标 `iPhone16,1` 和设备已安装版本 `0.8.8-19` 一致。Mac 已上传 `/var/mobile/meiflow-0.8.8-20.deb`，电脑端与设备端均为 `528236` bytes、SHA-256 `cd4388c9b46722178a49d0420b79f782d6dceb202a00274833dee1d8eb9c1232`；用户于 `10:05:50` 完成重载。`10:06:50–10:07:30` 的真机结果证明空 replace 保护生效，但 nickname/聊天类型资格门仍阻断全量投影，不能把 20 写成 B-006 已通过。
- **`0.8.8-21` 安装/真机状态**：用户于 2026-08-14 明确要求上传；Mac 将候选包上传为 `/var/mobile/meiflow-0.8.8-21.deb`，两端均为 `526332` bytes、SHA-256 `a42ab2a58fb24ced81cde054f2073de65f917a18735c5643828e7f2c5a77ce1e`。首次 `10:27:40` 只重载、实际仍是 20，已判无效；重新安装后由 dpkg `0.8.8-21`、dylib UUID `C9ED1C53-F252-377D-9735-DB761EFF3801` 和 21 独有日志合同三方确认。`10:37:20–10:37:50` 视觉头像出现，inventory/server 完整处理 259 条，但客户端用 16 KiB 控制响应上限解码 rebind mappings，产生 `decode=-1`、`mapped/rebound/targetContactAnchors=0`。因此 21 只通过全主列表视觉持久化，不通过当前代可点击重绑；22/23 分别处理 client 解码与 server 编码，B-005 当前顺延至 24。
- **`0.8.8-22` 安装/真机状态**：本包只修改 QuickReply client 对 rebind mappings 响应的解码上限；rebind 使用现有 `18 MiB` 上限，其他控制响应继续 `16 KiB`。包 `/var/mobile/meiflow-0.8.8-22.deb` 两端均为 `526292` bytes、SHA-256 `54238fe89ab99d7523f18ef2fbd41a2a6d785d71b37a3d5a993ed74a55be9915`，payload UUID `CCEA59A2-4A65-32F3-AD0C-4BB1C5F3650B`。安装后 `10:56:30–10:57:00` 用户确认头像持续显示，但日志仍重复 `rebind-accepted requested=259 mapped=259 persisted=259 -> client decode=-1 -> mapped/rebound/targetContactAnchors=0`。代码复核确认 server 的 `MFQuickReplyCreateReply` 仍以 `16 KiB` 编码成功 mappings 响应，故 22 只修了解码端、未修编码端，B-006 未通过。
- **`0.8.8-23` 构建/安装/真机状态**：只为 server 成功 rebind mappings 响应新增显式 `18 MiB` 编码上限；错误响应和 hello/snapshot/fetch/ack 等控制响应继续 `16 KiB`，22 的 client reply 上限修复保留。包 `/var/mobile/meiflow-0.8.8-23.deb` 两端均为 `526556` bytes、SHA-256 `e8c44ea2c827519e473a992a5320abd7c059fa080b0f708a7ac1559695a702a2`，payload UUID `7D1C42FD-0F38-3F30-9EAF-60DC5ED84282`；dpkg 与实际注入 UUID 已确认 23 生效。`11:11:05–11:12:00` 两次杀微信后，PID 7178/7185 均完成 `inventory=259 -> server mapped=259 -> client mapped=259 -> rebound=259 -> targetContactAnchors=259 -> snapshot items=259`，用户确认头像持续显示且无 decode/rebind/snapshot failure。该结果通过“持久视觉 + 当代 contact 自动重绑”，不把 `navigationAnchors=0/managerAnchors=0/rebindComplete=0` 扩大为点击已通过。

5. 日志只记录必要的时间、进程、bundle、generation、revision、request/operation ID、状态和 reason code；不得记录通知正文、联系人姓名、username、私有指针、凭据或私钥。
6. 分析期间产生的大体量中间文件按“用途—保留期限—哈希”管理：
   - 已确认重复、失败下载、临时解码文件、无新信息的导出和无后续用途的中间日志，及时删除；
   - 能改变结论的原始 crash、完整首轮日志、报告 plist、录屏和实机候选包，暂时保留；
   - 暂不确定是否有用的文件不直接删除，写入 manifest 说明用途、负责人和最晚复核时间；
   - 不删除唯一原始证据、用户文件或尚未完成的报告；问题关闭后再复核是否清理。
7. 设备不可用期间（例如当前 USB 无法连接）不伪造实机结果，不把本地编译或静态测试写成 E2E 通过。

### 1.3 系统运行门与历史 App version/build gate（PITFALLS，2026-08-17）

- 当前产品正式支持范围收窄为 iPhone16,1 / iOS 17.1.1（21B91）目标基线；这表示当前私有 ABI、Scene owner、手势、键盘和微信证据只对该系统版本负责，不再把旧 `TARGET=14.0` 当作运行兼容承诺。
- 主 tweak 与 prefs 的 deployment target 为 iOS 17.1；包 control 要求 `firmware >= 17.1.1` 且 `< 17.1.2`；所有注入进程还必须在 `%ctor` 最前通过精确 17.1.1 运行门。其他系统版本 fail-closed，不启动 hook、transport、Launcher 或 SmallWindow service。
- iOS 14–16 或其他 iOS 17/18 版本若要恢复支持，必须先增加独立 Provider/ABI 证据、负路径、设备验收和版本分派；不得仅删除运行门或复用 `MFIOS17SceneSessionProvider` 即宣称兼容。
- **历史 PITFALLS（非当前规则）**：微信曾以 `com.tencent.xin / WeChat / 8.0.75 / 8.0.75.33`
  作为 exact App version/build gate；QQ/抖音的 113 源码曾以
  `com.tencent.mqq / QQ / 9.3.35 / 9.3.35.609` 与
  `com.ss.iphone.ugc.Aweme / Aweme / 39.9.0 / 399017` 准入。这些值和当时的 Dock/route
  结果保留为历史证据，不能恢复为 production 或 diagnostic policy。
- **当前 QuickReply 规则**：只接受 exact bundle/process identity（并拒绝 extension）；App
  version/build 不得被 production 或 P1A compiled diagnostic 读取、比较、传输、记录或作为
  分支。最终 190 compiled artifact 的 target-App version/build token 为 `0`。每项私有能力
  必须独立通过 runtime class/owner/type/argument/image/receiver/postcondition contract，失败
  fail-closed，不调用相似 selector。P1A shadow 不恢复行为；P1B 为 **HOLD / STOP**，等待用户
  审阅 190 durable evidence 后另行授权。

## 2. Git 与外部上传

1. 默认只做本地修改和只读检查；不自动上传、push、创建 PR、发布 GitHub release 或把设备日志/包发送到远端。
2. 只有用户明确要求“上传/推送/提交/创建 PR”等外部操作时，才执行对应 Git 操作；执行前列出待上传文件、版本、包哈希和敏感信息检查结果。
3. SSH 私钥、原始真机日志、含个人数据的报告和未脱敏录屏永不上传。`.deb` 只有在用户明确授权且确认是目标候选包时才可上传。

## 3. 测试规模与实机标准

1. 不主动增加过大回测、长时间压力测试或与当前改动无关的全量回归。
2. 默认只运行与改动直接相关的静态检查、源码守卫、纯逻辑单测、文档链接检查和必要的包结构核对。
3. 功能验收以用户真机测试为标准。离线测试只能证明源码结构/协议合同，不能替代私有 ABI、触摸、Scene、surface、RootHide 权限或真实 App 行为。
4. 每个问题使用最小测试面：一个最小复现，加一个相邻安全检查；除非用户另行要求，不扩大测试矩阵。
5. 报告必须分开写“源码/离线结果”“设备日志结果”“录屏/视觉结果”“仍未验证项”。

## 4. 文档体系与状态流转

仓库只保留四份开发权威文档：

- [`PROJECT.md`](PROJECT.md)：当前源码架构、配置、调用链和已确认产品事实；
- [`DEVELOPMENT.md`](DEVELOPMENT.md)：待开发、正在开发、实机待验收和任务记录；
- [`PITFALLS.md`](PITFALLS.md)：有证据的历史/当前踩坑、错误方向和永久护栏；
- [`CONSTRAINTS.md`](CONSTRAINTS.md)：本文，长期不变的工作约束。

状态流转固定为：

```text
新想法/症状 -> DEVELOPMENT
有确切失败证据 -> PITFALLS
方案确定后窄改动 -> DEVELOPMENT（正在开发）
目标设备确定性通过 -> PROJECT
```

1. 新功能不得先写成 `PROJECT.md` 的已完成能力。
2. 只有确定性功能完成实机测试，并能由日志/报告/录屏对时，才更新 `PROJECT.md`。
3. 方向被证据否定后，及时写入 `PITFALLS.md` 并切换方向；不为维护旧假设继续追加补丁。
4. 同级旧历史文档可作为取证来源，但不是后续开发入口；已被四份权威文档覆盖且无独立用途的文档应删除或改为明确的专题附录。

## 5. 不猜测与多方案核对

1. 先查实际代码入口、调用顺序、状态和外部边界，再看文档和注释；文档与源码冲突时先记录冲突。
2. 对任何 bug 先写观察事实、证据路径和至少两个候选解释；每个解释都列支持证据、反证和最小验证动作。
3. 需要外部资料时，可以检索 GitHub、官方文档或其他一手资料，但必须核对目标 iOS、App 精确版本和 ABI；第三方实现只能作为候选线索，不能直接当作运行合同。
4. 选择方案时优先行为保持、fail-closed、可回滚和可观测性；不要因为一个方向“看起来合理”就跳过证据。
5. 如果新证据否定当前方向，立即停止该方向，保留否定证据，改走经过交叉核对的候选方案。

## 6. 版本序号规则

1. `0.8.8-44` 已由用户确认独立键盘下沉显示；45–69依次收敛几何、宿主、跨App键盘context、关闭owner与跨Scene触摸，但本地window/shell方案未取得中央重叠触摸。70删除Parked并改为主显示系统recognizer，却因initializer过早解析主显示manager触发Safe Mode；71延迟到真实键盘reconcile后注册，用户确认Safe Mode消失且键盘顶边中央/左右拖动通过，键盘阶段冻结。72改为exact系统Scene后台提交并删除关闭递归poll；73只合并稳定态诊断/报告/heartbeat开销；74只增加QQ/抖音metadata-only诊断。未完成目标设备矩阵前，72/73不得写成量化性能已验证，74不得写成生产功能。runtime产品版本仍是`0.8.8`，现有build/schema以源码实际值为准。
2. `0.8.8-8` 至 `0.8.8-26` 完成 B-006 基础链；`0.8.8-27` 至 `0.8.8-35` 完成 B-005 chat→chat、weak contact 重解析与 Connector stable identity 耐久性；36 完成 session-key 唯一性、Dock 固定/常用/原生顺序和全局去重；37–48 收敛层级、通知入口和独立键盘；49–50 完成微信通知身份与精确会话；51–58 完成 Dock 固定/常用/黑名单和事件驱动未读；59–64 收敛运行门、Launcher、锁屏双角色、设置和全局几何；65–71收敛跨App键盘、三态关闭与系统显示手势；72–73收敛系统Scene后台提交和稳定态性能；74开始QQ/抖音的只读ABI取证。
3. 版本序号递增不自动意味着可以改变产品版本、runtime build、report schema 或协议；这些字段如需变化必须先在 `DEVELOPMENT.md` 讨论并取得用户确认。
4. 每个候选包都要记录实际 `.deb` 文件名、control metadata、架构、构建时间和 SHA-256；不能只凭文件名或旧文档中的哈希判断当前包。

## 7. 约束优先级

发生冲突时按以下顺序处理：

1. 用户对本文件的最新明确修改；
2. 当前设备的可对时证据；
3. 当前实际源码；
4. `PROJECT.md` 的已确认事实；
5. `DEVELOPMENT.md` 的方案和假设；
6. `PITFALLS.md` 的历史解释；
7. 注释、README、旧包和第三方资料。
