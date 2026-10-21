# compat：各系统构建号的私有 ABI 清单

`tools/abi-probe/` 是一个只读探针插件：启动时在 SpringBoard 里核对魅流源码引用的全部私有类、选择子、类型编码与 ivar（由 `extract_contracts.py` 从源码抽取），把结果写到 `/var/mobile/Library/Preferences/com.xcode.meiflow.abi-probe.plist`（RootHide 的 ssh 视图下读 `/rootfs/private/var/mobile/...`）。它不 hook、不调用任何私有方法、不改任何状态。

每个构建号一个目录：

| 目录 | 设备 | 系统 | 越狱 |
| --- | --- | --- | --- |
| `21B91/` | iPhone 15 Pro（iPhone16,1） | iOS 17.1.1 | Dopamine RootHide |
| `20A380/` | iPhone 14 Pro（iPhone15,2） | iOS 16.0.2 | Dopamine RootHide |

文件：`abi-probe.json`（探针输出，v3：合同核对 + 每个类自己的方法表 + 关键选择子全局搜索）、`diff-from-21B91.md`（与基线的差异 + 人工整理的适配清单）、`own-method-diff.md`（每个共享类自身方法的增删）。

## 重新生成

```sh
python3 tools/abi-probe/extract_contracts.py . tools/abi-probe        # 从源码抽取合同 → contracts.h / contracts.json
cd tools/abi-probe && THEOS=~/Documents/theos-roothide TARGET_CODESIGN=/opt/homebrew/bin/ldid make package FINALPACKAGE=1
# 装到设备、注销、等约 10 秒，取回 plist，转成 json 存进 compat/<build>/
python3 tools/abi-probe/diff_reports.py compat/21B91/abi-probe.json compat/<build>/abi-probe.json tools/abi-probe/contracts.json compat/<build>/diff-from-21B91.md
```

接入新系统版本的步骤：先跑探针得到差异表，再按表改代码（分代选择子、提供者差异），最后两台设备各做一轮验收。
