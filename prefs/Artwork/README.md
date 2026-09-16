# 设置图标原图

两张 PNG 是用户于 2026-09-09 提供的 1254×1254 原图，逐字节保留：

- `icon.png`：白底黑色 MF 标识；313 按用户要求用于深色外观。SHA256 `71261069e35bebecf289e03957d4a6f103cdb185f50ac942a790f2d0469ba590`。
- `icon-dark.png`：黑底白色 MF 标识；313 按用户要求用于浅色外观。SHA256 `728d3ab181201f39de06e102332562328df8846d00022a47dc7eda5237452805`。

本目录不属于 `MeiFlowPrefs` 的 Resources，原图不进入 deb。设置列表使用 29pt 图标；`../Resources` 下两个主题各有 29×29、58×58、87×87 的 PNG，文件后缀分别为无后缀、`@2x`、`@3x`。保留整张画布、背景、标识位置和比例，只进行分辨率适配。

在项目根目录可用 macOS 原生 `sips` 重新生成资源：

```python
from pathlib import Path
import subprocess

for name in ("icon", "icon-dark"):
    for scale in (1, 2, 3):
        suffix = "" if scale == 1 else f"@{scale}x"
        subprocess.run([
            "sips", "-z", str(29 * scale), str(29 * scale),
            str(Path("prefs/Artwork") / f"{name}.png"),
            "--out", str(Path("prefs/Resources") / f"{name}{suffix}.png"),
        ], check=True)
```

运行时选择与外观监听在 `../../Runtime/MFSettingsIconHooks.inc`，仅通过 `Tweak.xm` 的 Preferences 分支启用；设置入口保持原延迟加载路径；不能仅替换单张 `icon.png` 后声称已经具备深色适配。构建源码指纹不包含 PNG，验包需要另核对六张实际资源及完整 deb 的 SHA256。
