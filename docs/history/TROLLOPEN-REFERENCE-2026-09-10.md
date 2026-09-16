# 本机TrollOpen 1.3.7参考分析

## 来源与边界

用户要求查看本机TrollOpen并明确：所有App发起的跨App跳转均希望以小窗展示，包括文件分享进入微信，不限QQ/微信登录。

USB设备安装包为com.charlieleung.trollopenjb 1.3.7。TrollOpenJB、TrollOpenCamera、TrollOpenKeyboard三个动态库目前均以.disabled文件存在；本轮仅复制分析，未启用或改配置。参考文件、SHA256清单及静态反汇编在`device-access/trollopen-1.3.7-reference/`，不纳入Git。无源码，仅将可核对的二进制控制流作为参考，不把字符串出现等同于执行或当前设备效果。

分析工具为lipo/otool/nm及本地注释脚本。注释脚本的跨基本块寄存器推导只能辅助定位；最终结论核对原始指令和selector表。尤其不能把某一旧页寄存器的注释当成真实block字段语义。

## 相机路径（已核对条件与回退分支）

- TrollOpenCamera.plist仅注入mediaserverd。两个hook目标为FigCaptureClientSessionMonitorClient和FigCaptureClientApplicationStateMonitorClient的hasBackgroundCameraAccess。
- 两个替代函数（arm64e地址0x45b4、0x4610）均调用判定函数0x466c：命中返回1，不命中调用各自原IMP。
- 判定读取经libroot路径转换的/var/mobile/TrollOpenJB/split_state.plist，要求active为真且bundleID为非空字符串。
- 对照applicationID、extensionRootHostApplicationID、applicationIDToInheritAppStateFrom；还检查avconferenceClientApplicationIDs数组。匹配当前小窗bundle才授予后台相机访问能力。
- 这不是相机画面复制或UIImage预览替换，也不是替用户授权TCC。317设备已证明相机TCC允许而媒体因No Apps判为Backgrounded，机制相符。
- 此参考状态是一个当前bundle，不宜直接套用MeiFlow的三个角色；MeiFlow需要由现有Registry发布范围，并覆盖启动期限、关闭、贴边、锁屏、AppSwitcher和SpringBoard进程失效。

## 通用打开请求（已核对安装入口及原调用保留）

TrollOpenJB在SpringBoard注入。安装的入口包括：

- SBMainWorkspace _handleOpenApplicationRequest:options:activationSettings:origin:withResult:（替代函数0x5a240）。
- 同类trusted/untrusted分支（0x5bd28、0x5bebc）。
- SpringBoard _openURLCore:display:animating:activationSettings:origin:withResult:（0x5c070）。
- SBWorkspaceApplicationSceneTransitionContext setBackground:、setAnimationDisabled:（0x5ce50、0x5ce6c）。

来源解析使用__PayloadOptions中的UIApplicationLaunchOptionsSourceApplicationKey，并检查originator的bundleIdentifier；保留__Actions、__PayloadURL等数据。代码有开关、排除列表、通知/Spotlight/快捷动作等分支，因此不能写成“所有请求无条件小窗”。

0x5b5f4之后的一个分支把原始self、selector、request/options/settings/origin/result完整保留到约0.5秒后；block 0x5e630调用原IMP。另有同步原调用分支。转场setter将原参数与一个临时字节标志做OR后交给原实现。以上证明它保留原请求、控制转场；**不能把固定0.5秒当作Scene已就绪的证明，也不把全局临时标志当作MeiFlow的安全事务边界。**

还观察到source/target反向配对及回到原App时关闭浮窗的逻辑/日志路径。未逐一实测TrollOpen所有跳转、文件权限和回调结果。

## MeiFlow设计范围

统一处理真正进入另一个App的系统打开请求，覆盖URL scheme、Universal Link、原生open actions、文档打开与分享后唤起主App。目标是否微信/QQ不作为范围条件。

分享扩展和目标主App启动是两个不同系统路径：只显示分享扩展、没有拉起主App时，不能丢弃其文件/安全作用域和回调，再重建一个空的微信首页。需要先识别实际请求类型。

交付事务应保留原请求对象及原结果回调，在当前目标Scene/宿主真正就绪后交付原动作；原动作只能发送一次。窗口受理、Scene就绪、动作发出和任务完成分别记录。返回既有来源App时恢复其原呈现关系；不能用新目标规则把回调错误地再次循环打开。

同向多次请求、取消、目标已经有小窗、同App内部导航、目标失败、来源退出、文件分享扩展、返回配对均须覆盖。MeiFlow不采用按包名重开App替代原请求，不采用固定时间或无对象范围的转场标志替代已有Context/代际。

319增加媒体能力桥并采集通用SpringBoard请求与实际转场Context字段；通用跳转业务尚未启用，需据实机字段把抑制系统全屏和已有小窗事务绑定。

## 325失败后的再次核对

本轮再次读取USB上的TrollOpenJB.disabled，SHA256仍为`f8dea346d8e350a53adc3abec8a28d8a1aef5136c12f80347af225baa87df4c2`，安装版本仍为1.3.7，与本地分析副本一致。未启用TrollOpen。

重新核对0x5bd28/0x5bebc、0x5b5f4、0x5ce50/0x5ce6c及0x5e630的原始指令：trusted入口保留原参数；untrusted在启用分支还设置activationSettings的0x30/0x2f标志；一个分支延后0.5秒后将保留的全部参数交回原IMP；两个转场setter仍是原值与临时字节标志按位OR。0x30/0x2f的业务语义没有仅凭数字推断，不据此复制为本次修复。

TrollOpen从打开请求目标参数判断目标，没有把可为空的activatingEntity当作准入条件。325两个实机样本正是在该字段读取失败后完全没有进入小窗准备。326据此结合原生执行器自身遍历applicationSceneEntities的代码，修正目标解析；不把TrollOpen静态机制或326本地通过写成设备成功。

## 326登录失败：0x30的实际分支已核对

额外采集的326系统日志已明确出现QQ“neither visible nor entitled”的拒绝。21B91的`_handleUntrustedOpenRequest...`排入eventQueue后实际调用`_handleUserActionRequest...`。后者在0x1d3038b78读取activation setting 0x30；未满足可见性/视图服务等条件时，于0x1d3038fec构造同一错误，检查的能力名为`com.apple.springboard.openurlinbackground`。因此TrollOpen写0x30与本次失败存在直接分支依据。

`SBActivationSettings.copyWithZone:`分配同类新实例并apply原设置；327据此只在当前真实可见小窗、origin PID与Scene PID匹配、未锁屏/遮挡时给这一请求的设置副本写0x30，不改原设置、不修改App签名能力。Mini只支持已绑定原任务返回，其余背景调用沿系统原路径。0x2f仍未作为本次修复的一部分。
