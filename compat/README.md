# compat：各系统构建号的私有 ABI 清单

`tools/abi-probe/` 是一个只读探针插件：启动时在 SpringBoard 里核对魅流源码引用的全部私有类、选择子、类型编码与 ivar（由 `extract_contracts.py` 从源码抽取），把结果写到 `/var/mobile/Library/Preferences/com.xcode.meiflow.abi-probe.plist`（RootHide 的 ssh 视图下读 `/rootfs/private/var/mobile/...`）。它不 hook、不调用任何私有方法、不改任何状态。

每个构建号一个目录：

| 目录 | 设备 | 系统 | 越狱 |
| --- | --- | --- | --- |
| `21B91/` | iPhone 15 Pro（iPhone16,1） | iOS 17.1.1 | Dopamine RootHide |
| `20A380/` | iPhone 14 Pro（iPhone15,2） | iOS 16.0.2 | Dopamine RootHide |

文件：`abi-probe.json`（探针输出，v4：合同核对 + 每个类自己的方法表 + 关键选择子全局搜索 + 全量选择子的实现类扫描 `ownerScan`）、`diff-from-21B91.md`（与基线的差异 + 人工整理的适配清单）、`own-method-diff.md`（每个共享类自身方法的增删，v3 时生成，未随 v4 重生成）。

运行时才拿到类名的对象（`[mutableSettings class]`、getter 返回的 Scene / 进程 / 呈现者）写在 `tools/abi-probe/runtime-classes.txt`，`extract_contracts.py` 把它们并进类表；`ownerScan` 则对每个源码里出现的选择子列出 SpringBoard 进程内（SpringBoard 本体与 FrontBoard / FBS / BS / BKS / SBS / UIKitCore 等镜像）自己实现它的类与编码，`diff_reports.py` 的 “Owner scan” 一节给出候选版本上完全没有实现类的选择子——1.0.2-003 的 `_isLegacy`、host reference angle 一对正是由此定位。

## 不经探针的单次核对

`tools/abi-probe/selcheck.m` 是个命令行小工具，按类名逐选择子核对（含 BoardServices 延迟合成的访问器）。在 Dopamine 上只有受信任的二进制能运行，所以首选还是把类名加进 `runtime-classes.txt` 走探针（dpkg 安装、注销后读 plist）。

## 重新生成

```sh
python3 tools/abi-probe/extract_contracts.py . tools/abi-probe        # 从源码抽取合同 → contracts.h / contracts.json
cd tools/abi-probe && THEOS=~/Documents/theos-roothide TARGET_CODESIGN=/opt/homebrew/bin/ldid make package FINALPACKAGE=1
# 装到设备、注销、等约 10 秒，取回 plist，转成 json 存进 compat/<build>/
python3 tools/abi-probe/diff_reports.py compat/21B91/abi-probe.json compat/<build>/abi-probe.json tools/abi-probe/contracts.json compat/<build>/diff-from-21B91.md
```

接入新系统版本的步骤：先跑探针得到差异表，再按表改代码（分代选择子、提供者差异），最后两台设备各做一轮验收。探针只覆盖私有合同；公开 API 的版本差异由构建目标守卫——三个 Makefile 的 `TARGET` 是支持的最低系统（16.0），`-Wunguarded-availability-new` 作为错误把每处更高版本的调用逼到 `@available` 内并配上低版本路线（1.0.2-001 的设置页图标 trait 注册即由此发现）。
