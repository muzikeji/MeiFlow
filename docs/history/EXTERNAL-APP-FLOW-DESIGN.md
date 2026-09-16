# 通用原生A→B→A小窗任务交接

2026-09-10，当前候选328已实施，王者→QQ→王者登录返回已由用户确认通过，实机状态及后台清理限制见[327记录](VALIDATION-2026-09-10-327.md)。322最近任务轮换已由用户确认通过；当前接管在其基础上复用同一角色计划。

## 用户规则

| 场景 | 结果 |
| --- | --- |
| A为全屏，发起调用B | A全程保持原来的Workspace全屏，B成为Lightweight |
| A为Lightweight，发起调用B | A收为Mini，B成为Lightweight；已有旧Mini先退后台 |
| 系统原生发起B→A返回，A原本全屏 | 向A现有Scene静默交付原回调，不再次启动全屏；原生返回结果成功后收起B |
| 系统原生发起B→A返回，A原本轻量 | 通过现有角色交换恢复A轻量，向同一Scene交付回调，原生结果成功后收起B |
| 系统只确认B已经打开 | B继续执行任务，不据此自动关闭 |
| 用户关闭/更换A或重新操作B，原关系失效 | 不操作被替换的新实例；按当前可验证的原生请求处理 |

文件分享、登录及其他业务均按系统原有动作和返回流程运行，代码不添加文件/微信/QQ专用任务判断。原生返回是任务收尾信号；没有返回信号时不通过计时或页面出现猜测任务完成。

## 请求与呈现的分工

接管点为SBMainWorkspace的`_executeApplicationTransitionRequest:`，此时系统已经构建applicationContext和执行实体列表。326以applicationSceneEntities唯一成员为目标；325已证实URLCore路径可缺少activatingEntity，不能再以该可选字段作为准入条件。完整request/actions/context/result由事务保留，系统的URL、Universal Link、文件动作及其访问能力不重建。主队列退栈后请求Root打开目标小窗，避免在系统原调用栈内重入打开。

Root的AppWindow准入抽为共同实现，新增external-application来源并继续使用同一请求ID、角色计划、必要关闭/重放、Surface提交与失败协议。内部兼容字段仍保留notification名称；external来源不参与会话挑战或通知错误UI，不复制另一套窗口就绪规则。

窗口提交后读取Root当前Context/Scene/handle/process证明，与原生目标实体精确匹配，随后只对该Context设置后台执行和禁用系统全屏动画，再派发原生方法一次。21B91原生实现据此进入suspended transaction分支；不是用任意固定延时充当窗口就绪。

A已经在全屏时，返回动作也走后台交付，整个流程没有重新全屏激活A的步骤。其他无关系统Context、后台服务动作和多目标布局事务不整体改写。

## 来源可见性资格（327）

326去程窗口及动作已成功，但系统拒绝QQ回调：浮窗未进入原生可见App判定。327在user-action早期入口检查当前浮窗、bundle、origin PID/Scene PID、输入和系统遮挡状态；符合条件时复制SBActivationSettings并写0x30，再调用原方法。原设置、options/actions/result均保留；不伪造openURL成功，不使用QQ或微信专用分支。Mini只可交付已绑定的原任务返回。

## 返回关系

直接来源可解析时，记录其当前呈现和确切Scene身份。来源为扩展等间接进程时，记录当时可见的Lightweight/全屏Scene候选，等待系统实际返回目标出现后再唯一匹配；不从扩展bundle的前缀推断宿主，不提前把候选称为真正来源。

关系只保留身份值及呈现方式，不长期持有源Scene资源。有效性依赖同一Context、Scene、handle、process及PID，任务较长也不因固定分钟数到期失去关系。关闭B还复核当前operation，避免迟到结果影响新用户操作。

原生`sendActivationResultError:`负责实际结果回调；本机21B91实现自带已发送标记并清除回调block，取消不猜测私有block参数。首次B打开成功与B→A返回成功是两条不同记录，只有后者触发自动收尾。

## 取消和失败

同一原生request对象去重。准备期限为15秒；原生动作未发出前，取消/旧请求被替代/目标不匹配都向原Context报告失败。Root取消严格匹配external请求ID，必要时关闭仅属于本次请求的新窗口。已发出的原生动作不能撤回，结果只作用于原Context。

多目标或无法解析的原生事务沿原系统路径处理。若来源Scene已被用户关闭或替换，不能把另一个同bundle实例当作原来源自动关闭/恢复。系统打开或回调交付成功不被描述为授权成功或文件已发送。

## 验证

定向检查覆盖等待窗口、原请求/动作保留、重复交付、Scene替换、失败一次、通知原有流程、A全屏静默回调、A轻量恢复、间接来源返回、无URL返回及长任务。实机需覆盖全屏A→轻量B→返回，以及轻量A→轻量B→返回。原生ABI安装和包构建通过不代替UI与任务结果验收。

321实际请求证据见[321记录](VALIDATION-2026-09-10-321.md)，TrollOpen二进制参考单独保留在[TrollOpen分析](TROLLOPEN-REFERENCE-2026-09-10.md)，不把参考插件的全局标志或固定延时照搬为当前实现。
