# VeloGlance v2.0 审查报告

**未发现可确认的 P0。发布前优先修复三类 P1：简中位图下的底栏碰撞，计圈及活动重载后的统计口径，以及 W′ 在缺少功率历史时仍显示可信百分比。** 界面升级最值得做的一处替换，是将 D3 的「相对全程均速」改成「相对训练目标」，并腾出一个速度副栏位置给 30 秒功率或爬升速率。

本次审查以当前工作树为准，覆盖 `connectiq/` 的 8 个 Monkey C 文件、Jungle、manifest、设置、两套字符串和图标资源。已检查 XML 语法、工作树差异及现有构建产物，并用本机 SDK 的 Edge 540 简中字体数据复算布局。此次环境为只读，未重新构建或运行 Monkey C 测试，也未验证真机像素、固件事件顺序和耗电。

## 一、代码审查与待修复问题

**P0** 指可确认的启动崩溃、活动记录损坏或核心页面完全不可用。本次未发现此级问题。

### P1 · 发布前修复

| 问题 | 证据与影响 | 最小修复 |
|---|---|---|
| **底栏两级收紧后仍会相撞** · [VeloGlanceView.mc:779](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:779) · [LayoutMetrics.mc:12](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/LayoutMetrics.mc:12) | 圈距与总距均为 `100.0 km`、圈爬升与总爬升均为 `1000 m` 时，用简中 `FONT_MEDIUM` 字形推进宽度估算，二级收紧后两组仍需约 **240 px**，超过 **228 px** 内容区约 **12 px**。单圈百公里活动就能触发。第 816 行之后直接绘制。 | 二级后再量一次。超宽时整行换小一档字体并重算宽度、斜杠和纵向位置。极端值仍超宽时降距离精度，保证左右组至少留 6 px。 |
| **功率区纵向预算不足时，副栏被推回主功率行** · [VeloGlanceView.mc:120](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:120) · [VeloGlanceView.mc:182](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:182) | 用简中位图字体头的行高代入，主功率行框约为 `y=156–223`，副栏从 `y=214` 开始，行框侵入约 **10 px**。这是静态行框结果，墨迹是否相碰取决于数字、单位和低 W′ 底色。当前 SDK 的 Edge 540 API 描述未列出 `getVectorFont`，官方设备页也未列可缩放字体，国际版需要按可能走系统字体回退验收。 | 在 `cacheMetrics()` 发现预算不足时把主功率降一档，再计算主、副栏坐标。为 NP 三角和低 W′ 底色预留实际像素，保留现有 `has` 与 `null` 回退。[Edge 540 字体参考](https://developer.garmin.com/connect-iq/device-reference/edge540/) · [Garmin 字体能力说明](https://developer.garmin.com/connect-iq/articles/core-topics/Graphics.html) |
| **活动边界处理不一致，计时回拨后混入旧数据** · [VeloGlanceView.mc:209](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:209) · [PowerEngine.mc:78](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/PowerEngine.mc:78) · [WPrimeEngine.mc:74](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/WPrimeEngine.mc:74) · [LapEngine.mc:84](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/LapEngine.mc:84) | FIT 回放回拨时，骑行均速清零，NP 的四次方累计和 W′ 余额保留。回拨仍落在同一圈内时，圈均值也会保留已回拨区间的累计量。`onTimerReset()` 还留下旧的 D3 和部分显示缓存，等下一次 `compute()` 才覆盖。 | 由 View 统一判定新活动、回放回拨和暂停。新活动或回拨走同一个清理入口并清显示缓存。暂停保留累计值，只断开采样基线。`onTimerStart()` 也会在活动中途加载时触发，需结合已有计时和活动起点判断。[DataField 生命周期](https://developer.garmin.com/connect-iq/api-docs/Toybox/WatchUi/DataField.html) |
| **中途加载和不完整计圈快照会被当成真实圈界** · [VeloGlanceView.mc:209](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:209) · [VeloGlanceView.mc:236](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:236) · [LapEngine.mc:51](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/LapEngine.mc:51) | 中途加载用 `timerMs > 2000` 猜测，圈从加载点起算。若 Lap 事件先于第一次 `compute()`，初始化还可能覆盖真实圈界。计圈时爬升或距离读到 `null`，会复用任意旧快照，随后可能把上一圈末尾增量算到新圈。Garmin 只保证 Lap 回调发生在 FIT 圈记录写入后。 | 一个明确的 Lap 事件应优先于首次播种。中途接管标示为部分圈，直到下一次真实 Lap。圈界字段缺失时检查快照新鲜度，无法确认就保留未知基线，从首个有效样本重新计量并保留部分圈状态。[Garmin Lap 回调契约](https://developer.garmin.com/connect-iq/api-docs/Toybox/WatchUi/DataField.html#onTimerLap-instance_function) |
| **D3、全程均速与圈均速的来源会误导配速** · [VeloGlanceView.mc:264](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:264) · [LapEngine.mc:135](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/LapEngine.mc:135) | 中途加载后，`AVG` 只覆盖加载后的采样，D3 却用活动已满 60 秒来放行。40 分钟时加载，首个有效样本就可能显示中线，随后拿几秒数据当全程基准。两套均速还给首样本补了固定 1 秒，圈开始时同样会影响短段统计。暂停后首段可拿暂停前的距离基线计算。 | `AVG` 优先采用有效的 `info.averageSpeed`，接受其设备定义。保留本地滤波版本时用有效覆盖时长放行 D3，并标识部分统计。首样本只播种，暂停恢复后重建测量基线。缺数据时把 D3 的中线也弱化，区别于真实零差值。[Activity.Info 均速定义](https://developer.garmin.com/connect-iq/api-docs/Toybox/Activity/Info.html#averageSpeed-var) |
| **3 秒功率和 NP 按样本数计窗，失联后 NP 标记还亮着** · [PowerEngine.mc:89](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/PowerEngine.mc:89) · [PowerEngine.mc:117](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/PowerEngine.mc:117) · [VeloGlanceView.mc:632](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:632) | 例如每隔 2 秒收到一个有效样本，30 个样本横跨约 58 秒，仍被当成 30 秒窗。重复时间戳会在检查 `null` 前返回。暂停、失联后的 `npStale` 只让文字变灰，P2 三角仍显示旧区间。中途加载的 NP 也只代表本地覆盖段。 | 按 `timerTime` 规范到 1 Hz 时间桶。缺桶重新预热或明确标记覆盖缺失，保留有效 `0 W`。无效功率优先于重复时间戳处理。过期时隐藏 NP 三角，中途加载时给活动级 NP 标示部分覆盖。[TrainingPeaks NP 定义](https://help.trainingpeaks.com/hc/en-us/articles/204071804-Normalized-Power) |
| **W′ 开关、配置及有效状态脱节** · [settings.xml:3](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/resources/settings/settings.xml:3) · [VeloGlanceView.mc:134](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:134) · [VeloGlanceView.mc:675](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:675) · [WPrimeEngine.mc:25](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/WPrimeEngine.mc:25) | 全屏关闭后仍绘制 `W′ --` 和分隔符。开关重开、中途加载、从未收到功率时，都可显示 `100%`。掉线时旧值和低余额告警仍保留，同一次骑行甚至可能用旧时间戳跨过禁用区间。另有一个容易忽视的默认值：只把 FTP 改成 300 W，默认 CP 仍为 245 W。 | 将「关闭」「历史不足或断连」「有效」作为明确状态。关闭时移除槽位，历史不足时抑制百分比和红徽标。切换配置时清采样时间，CP 变更从明确的新边界生效。新配置可用 `CP=0` 表达跟随 FTP，保留已有显式 CP。 |
| **英文设置资源被简中覆盖** · [monkey.jungle:4](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/monkey.jungle:4) · [manifest.xml:14](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/manifest.xml:14) · [构建产物](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/bin/VeloGlance-settings.json) | `resources-zhs` 被并入基础资源路径。现有设置产物中的 `zhs` 和默认 `valyrian` 两套字典都为中文。 | `base.resourcePath` 只保留 `resources`，由 SDK 的 `base.lang.zhs` 加载 `resources-zhs`。重建后分别核对默认字典和简中字典，并打开两种语言的设置页验收。 |

### P2 · 边界、可读性与性能

| 问题 | 原因与最小修复 |
|---|---|
| **暂停、停走和超低速爬坡的坡度行为** · [GradeEngine.mc:44](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/GradeEngine.mc:44) · [GradeEngine.mc:109](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/GradeEngine.mc:109) | 暂停和传感器缺样只清显示，保留距离环。`timerTime` 在 Auto Pause 期间冻结时，停很久也可能绕过 5 秒间隔判断，恢复后把停车前的坡喂给新楔形。低于 5.4 km/h 持续无读数，1.5 m/s 时攒够 40 m 约需 27 秒。用暂停/恢复事件断开坡度窗口。低速场景改用连续有效的距离与海拔增量判断，拒绝异常坡度时同步清平滑状态。 |
| **无刘海顶栏和坡度楔形还缺最后一道几何约束** · [VeloGlanceView.mc:417](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:417) · [VeloGlanceView.mc:510](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:510) | 顶栏未比较左侧时钟的右缘和右侧时间组的左缘，12 小时制也没有上午/下午提示。楔形的 12 px 最低高度可能反向突破数字下方的实际预算，`+9.96%` 还可能排成 `+10.0%`。量完两侧再分配顶栏宽度。楔形高度只用可用空间，数字与百分号按字体基线排，先舍入再决定小数位。楔形来自本地估算坡度，原生 ClimbPro 的剩余坡长与爬升由路线功能提供。[Garmin ClimbPro](https://www8.garmin.com/manuals/webhelp/GUID-17DE938E-466A-4746-BDBF-7A6FC1B3A32C/EN-US/GUID-EBAEC138-B55A-4730-8C10-DF21A40302A9.html) |
| **分屏只按高度选版式，单位会放大溢出** · [VeloGlanceView.mc:351](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:351) · [VeloGlanceView.mc:386](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:386) | 122 px 窄栏下，用简中位图推进宽度估算，`1200 W` 约 124 px。较矮栏位还可能截掉主数字。全屏的速度、坡度和固定 `W` 锚点同样缺少各自的宽度上限。按宽、高及实际字宽选字体，窄栏先缩单位，再缩数字，空间很小时只画功率。全屏对子模块保留各自的宽度预算。[Edge 540 栏位尺寸](https://developer.garmin.com/connect-iq/device-reference/edge540/) |
| **设置刷新、心率和踏频存在短暂的语义错位** · [VeloGlanceApp.mc:17](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceApp.mc:17) · [PowerEngine.mc:44](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/PowerEngine.mc:44) · [VeloGlanceView.mc:316](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:316) | 改 FTP 后立即请求重绘，但功率区间和 NP 区间仍按旧 FTP，直到有效 `compute()` 重算。心跳图标每个样本翻转，曲柄每个样本转固定 60°，与 bpm/rpm 无关。设置生效时立即重算区间或清标记。图标改成静态，保留 `0 rpm`，无效心率用占位。 |
| **热路径有可省的分配，耗电影响待测** · [VeloGlanceView.mc:334](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:334) · [PowerEngine.mc:181](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/PowerEngine.mc:181) · [GradeEngine.mc:128](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/GradeEngine.mc:128) | 采样环和累计量的空间都是固定的。本机设备包的 Data Field 内存上限为 **128 KiB**。每次绘制会重建多边形点数组、格式化字符串并量宽，跨功率区间时还会新建阈值数组。先复用阈值和几何点，缓存变化慢的时钟和文本宽度，删除已无读者的旧坡度斜线计算和刘海常量。用 `freeMemory`、`peakMemory` 和帧耗时实测收益。[Garmin System.Stats](https://developer.garmin.com/connect-iq/api-docs/Toybox/System/Stats.html) |

**回归验收。** [SpeedSanityTest.mc:6](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/SpeedSanityTest.mc:6) 有 6 项测试。现有圈界测试在按圈后恰好隔 1 秒才采样，且未断言圈均速。NP 用恒定功率测试，难以发现窗长错误。优先补测半秒计圈、计圈时爬升为 `null`、不等间隔变功率、回拨前后 NP/W′、Auto Pause 恢复、掉线重连，以及开关关闭后再打开。布局用英文和简中各验收一次全屏与窄栏，至少包含 `100.0 km / 1000 m`、四位功率、负坡和低 W′ 红徽标。已有测试包早于当前 View 的最后修改，当前结论来自源码推演与静态复算。

## 二、骑行数据优先级与替换建议

### 四种骑行场景怎么取舍

| 场景 | 最先看 | 最适合让位 |
|---|---|---|
| **间歇训练** | 3 秒功率、目标功率或偏差、圈时间、圈均功率。冲刺专项可选 1 秒功率。心率适合看较长间歇和组间恢复。 | D3、圈均速、圈爬升。短间歇用圈均功率衡量执行，圈 NP 对几十秒到几分钟的组参考价值有限。[TrainingPeaks 短时 NP 说明](https://help.trainingpeaks.com/hc/en-us/articles/204071804-Normalized-Power) |
| **长距离爬坡** | 3 秒功率控当下，30 秒功率判断是否持续超目标，坡度和踏频帮助选挡。需要安排何时加力时，剩余坡长和爬升更有用。 | 全程均速和 D3。同样的输出遇到坡度变化，速度差就会明显变化。圈爬升只有在入坡手动按圈、重复爬坡或做爬升任务时，才值得常驻。 |
| **团骑拉扯** | 实时速度用于观察队伍节奏，3 秒功率用于控制接力和跟车后的输出。CP/W′ 已个体化且采样连续时，W′ 可辅助判断重复拉扯。 | 圈均速、圈爬升、全程 NP 的区间三角。跟风、侧风和坡度都会改变速度与功率的关系。W′ 的恢复预测在不同骑手和强度下存在偏差。[W′ 恢复模型实测](https://pubmed.ncbi.nlm.nih.gov/32555021/) |
| **耐力巡航** | 3 秒功率或功率区间、实际心率与骑行心率区间、总时间、总距离。长途有导航时看剩余距离，电量偏低时再提到主屏。 | 圈均速、圈距离和圈爬升。若只是看巡航趋势，保留一个全程均速已足够。D3 是对这项均值的再次表达。 |

最先释放的空间是**速度双均值中的圈均速**，其次是**全程 NP 三角**。后者把已经显示的 NP 再映射一遍，而且会让骑手同时解读两个功率区间。时钟和总爬升有明确的长途价值，适合继续放在边栏。

### Edge 540 上值得考虑的数据

Edge 540 的原生数据字段清单比 Connect IQ 的 `Activity.Info` 成员表更广。设计时按实际来源选字段，否则很容易把原生有显示的功能当成第三方可以直接读取的量。[Edge 540 原生字段手册](https://www8.garmin.com/manuals/webhelp/GUID-17DE938E-466A-4746-BDBF-7A6FC1B3A32C/EN-US/GUID-53FC7978-187F-4E53-AA33-04853F86B05F.html) · [Connect IQ Activity.Info](https://developer.garmin.com/connect-iq/api-docs/Toybox/Activity/Info.html)

| 指标 | 来源与优先级 |
|---|---|
| **目标功率 / 偏差** | **高，结构化训练首选。** `Activity.getCurrentWorkoutStep()` 可读当前步骤及目标信息，支持 Edge 540。先支持可明确解析为瓦数的目标范围，无课程时可用手动目标。它能直接回答该加力还是收力。[WorkoutStepInfo](https://developer.garmin.com/connect-iq/api-docs/Toybox/Activity/WorkoutStepInfo.html) |
| **30 秒功率 / 圈 NP** | **30 秒功率高，圈 NP 按场景选。** 30 秒功率复用修正后的滚动均值，适合长间歇和爬坡。圈 NP 从圈界建立独立统计，适合较长且输出变化大的圈。短圈优先圈均功率。 |
| **实时心率区间 / W/kg** | **心率区间高，W/kg 中。** 心率来自 `currentHeartRate`，以 `UserProfile` 的骑行阈值映射，适合耐力强度上限。W/kg 用平滑功率除以骑手体重，`Profile.weight` 以克返回，两者使用用户档案均需 `UserProfile` 权限。体重固定时 W/kg 与瓦数信息重复，适合作为预设目标的显示方式。[心率区间 API](https://developer.garmin.com/connect-iq/api-docs/Toybox/UserProfile.html) · [体重单位](https://developer.garmin.com/connect-iq/api-docs/Toybox/UserProfile/Profile.html#weight-var) |
| **VAM / 剩余距离 / 电量** | **持续爬坡或长途时高。** 30–60 秒 VAM 可用有效海拔增量和活动计时本地估算，先滤气压跳变。`distanceToDestination`、`distanceToNextPoint` 可直接读取，导航缺值时留空，标签写明终点或下一点。坡段剩余爬升适合看原生 ClimbPro。设备电量用 `System.getSystemStats().battery`，可低频刷新。[Activity.Info 导航字段](https://developer.garmin.com/connect-iq/api-docs/Toybox/Activity/Info.html#distanceToDestination-var) · [电量 API](https://developer.garmin.com/connect-iq/api-docs/Toybox/System/Stats.html#battery-var) |
| **IF / TSS** | **IF 中，TSS 低。** 两项可本地估算，`IF = NP / FTP`，`TSS = 100 × 活动小时数 × IF²`。先保证 FTP、NP 和时长来自一致的覆盖范围。IF 有助于判断长途整体强度，TSS 更适合负荷预算和骑后复盘。两项共用同一个可配置槽位即可。[TrainingPeaks 指标定义](https://www.trainingpeaks.com/learn/articles/normalized-power-intensity-factor-training-stress/) |
| **左右功率平衡** | **常驻优先级低。** 可评估 `AntPlus.BikePower.getPedalPowerBalance()`，需兼容功率计，并验证数据字段和原生连接共存时的行为。适合设备诊断、偏侧训练或康复观察。普通团骑与长坡中，很少据此改变当下输出。[Garmin BikePower API](https://developer.garmin.com/connect-iq/api-docs/Toybox/AntPlus/BikePower.html#getPedalPowerBalance-instance_function) |

### 两套原位替换方案

1. **训练预设。** 保留 3 秒大功率、实时速度、圈时间和圈均功率。D3 原位改为**目标功率偏差条**，中心为目标区间，超出才向左右填充，两端同用偏离色。速度副栏只留一个短字段，默认 `30s 248 W`，可选 `目标 245–260 W`。训练目标无效时，条带保留为空轨。W′ 仅在配置与采样都有效时占一个副栏槽位。
2. **长途／爬坡预设。** 保留大功率、坡度楔形、实时速度、心率和踏频。速度副栏固定一个槽位，可手动选 `VAM` 或 `AVG`。底栏保留**总里程和总爬升**，有导航及有效值时可配置用剩余距离替代总里程。把心跳动画换成心率旁的小号 `Z2`。垂直空间吃紧时，取下 D3，把高度还给功率主、副栏。

这两套都可以用固定槽位实现，无需增加行数。先修复数据边界与字体预算，再做替换，新增指标才有可靠的显示基础。