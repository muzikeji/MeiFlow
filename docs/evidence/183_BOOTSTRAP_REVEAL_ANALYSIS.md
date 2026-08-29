# 183 Bootstrap Reveal 真机分析

更新日期：2026-08-28

## 结论

`0.8.8-183` 已证明同一后台横屏 Scene 的原生 `852×393` Surface 可以在约
`1.55s` 内完成 assignment-time Handoff、Home 恢复、自动 display reflow 和
Floating commit；不再依赖用户拖动白条。但录屏证明 Shell 在最终 reflow 前已经可见：
系统 Bootstrap 全屏阶段和 Home 返回后的约 `1.1s` 内仍能看到竖长错误 Shell，随后在一个
视频帧内跳为正确 `380×175.28` 横向内容卡片。因此 183 是功能闭环，不是首次呈现体验闭环。

## 日志证据

- raw：`/private/tmp/meiflow-088183-live.S21tZ0/idevicesyslog-full.txt`
  - `213403706` bytes / `1323131` 行
  - SHA-256：`3d3340e338fb871863638f421644f4a0c93d7dc6108b179c399924ec213c8287`
- focused：`/private/tmp/meiflow-088183-live.S21tZ0/meiflow-focused.txt`
  - `192469` bytes / `479` 行
  - SHA-256：`bb3fd018314ee971b04bd06fa6e20e2dff56a73f4dc9f93498b437c002e46125`

完整事务从 `17:20:27.528` 开始：assignment source约`184ms`、TargetAcquired约
`217ms`；`17:20:28.852` Home/Display已回竖屏但reflow因transition仍pending；
`17:20:28.919` exact source release；`17:20:29.059` 由
`transition-deferral-cleared-v183`自动将Shell从竖长物理frame重排为
`shell=380×199.2817/content=380×175.2817`，Shell/Host identity均保持；最终
`displayWorkspaceStable=1`并在`1.550s`提交。

## 录屏证据

- 文件：`fd1a25e407620835622e720261845044.mp4`
- 时长：`5.572131s`，分辨率：`592×1280`
- SHA-256：`b0e1b62c6c37b3eb410fa5281c61220522a014b240208c628c52123084a177cc`

录屏与上述日志不是同一时钟事务，但用户确认视觉效果一致。约`1.8s`首次出现竖长App
内容；`1.9–2.2s`为系统全屏Bootstrap黑色/模糊过渡；`2.3–2.92s` Home已返回但
竖长Shell仍可见；`2.94s`才原地跳为正确横向卡片。该现象与183的
`early reveal → pending reflow → transition clear`顺序一致。

## 184 裁决

方案A保留系统Bootstrap，因此不能承诺完全消除目标App临时primary的系统过渡；但MeiFlow
自己的Shell不得提前可见。184只做hidden staging：首层Surface到达后保持`alpha=0`，等待
SourceReleased、同步Home authority、点击前Home canvas aspect、UIScreen/overlay/root最终
画布收敛且连续两个readiness样本成立；在隐藏状态对同一Shell/Host准备最终几何和输入合同，
随后唯一一次Reveal。retryable几何继续走既有12秒有界轮询。禁止全屏cover、桌面snapshot、
第二Scene和client pixel rotation。方案B非primary原生Surface继续搁置，仅作未来研究。
