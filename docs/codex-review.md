已审查全部指定源码，并补查 `monkey.jungle`、字符串、图标资源及本地 Edge 540 SDK 配置。**未发现可确认的 P0；发现多项会影响骑行数据正确性及实机显示的 P1。** 全程未修改文件。

以下行号对应当前源码；“确定”表示可由代码直接推导，“待实机验证”表示存在明确风险但尚未复现。

**P0：暂无可确认问题**

未发现正常输入下必然发生的空值解引用、数组越界或整数四次方溢出。NP 在计算四次方前转换为 `Double`，这一点正确。不能据此确认发布稳定性，仍需 WW／APAC 模拟器及实机验证。

**P1：发布前应处理**

1. **Edge 540 实际无法使用当前矢量字体方案，回退字号破坏布局假设【确定】**  
   位置：[VeloGlanceView.mc:78](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:78)、`:107–116`、`:383–402`、`:459–472`。

   `getVectorFont()` 的官方支持设备不包含 Edge 540，本地设备 API 也未提供该方法。因此 `has` 判断可以避免调用错误，但实际始终走原生字体回退。设计中的速度 44px、坡度 23px、心率／踏频 32px，分别回退到 WW 约 55／35／42px；简中字体又有差异。速度区 `y=39` 与均速行 `y=92` 已没有足够的字体行高余量。

   **方案：**为 Edge 540 直接建立原生字体布局；需要精确字号时使用限定字符集的位图字体。布局同时测量宽度、行高，验证 `+9.9%`、`151.2`、三位踏频及长时间等边界。缓存字体尺寸并不能自动修正固定坐标。[Graphics API](https://developer.garmin.com/connect-iq/api-docs/Toybox/Graphics.html#getVectorFont-instance_function)、[Edge 540 字体表](https://developer.garmin.com/connect-iq/device-reference/edge540/)

2. **只支持全屏坐标，放入分栏数据页会裁掉主要内容【确定】**  
   位置：[LayoutMetrics.mc:7](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/LayoutMetrics.mc:7)、[VeloGlanceView.mc:131](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:131)、`:240–264`、`:587`。

   所有绘制固定使用 `246×322`，没有读取当前 `Dc` 尺寸。本地设备配置中的双字段高度只有 160px，功率及底部数据必然被裁剪。

   **方案：**在 `onLayout()` 按实际宽高选择完整／紧凑布局，小区域优先显示功率和速度。商店安装说明注明推荐单字段整页。Garmin 官方明确要求考虑小区域展示。[数据字段设计指南](https://developer.garmin.com/connect-iq/articles/user-experience-guidelines/Data_Fields.html)

3. **应用重新实例化后，整次骑行统计与 W′ 状态丢失【确定；重启恢复路径待实机验证】**  
   位置：[VeloGlanceApp.mc:12](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceApp.mc:12)、[VeloGlanceView.mc:68](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:68)。

   所有累计状态仅保存在内存。若进行中活动恢复时数据字段重新加载，W′ 回到 100%，NP／均速从加载时刻开始统计；圈时间和圈距离却从活动起点计算，产生统计范围混用。

   **方案：**以活动身份、累计计时和距离校验持久化检查点，恢复 NP 累计量、圈起点及 W′。无法恢复时明确显示“加载后统计”或不可用；不能把未知储备当成满储备。检查点限频保存，并在适当生命周期回调保存。[AppBase 生命周期与存储](https://developer.garmin.com/connect-iq/api-docs/Toybox/Application/AppBase.html)

4. **时间回退的处理不一致，会冻结功率或混入旧活动数据【确定】**  
   位置：[PowerEngine.mc:79](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/PowerEngine.mc:79)、[LapEngine.mc:61](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/LapEngine.mc:61)、[VeloGlanceView.mc:186](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:186)。

   PowerEngine 遇到 `dt<=0` 直接返回，且不更新旧时间；时间回退后，要等计时超过旧值才继续。LapEngine 只比较“当前时间”和“圈起点”，首圈起点为零时，回退不会清掉旧累计量。View 只重置整次均速，其他引擎仍保留旧状态。

   **方案：**统一处理重复时间戳、同活动数据中断、回放 seek、新活动四种情况。重复采样忽略；回退清短窗口并重新建立时间基准；确认新活动才清除全部累计数据。

5. **整次／圈均速是有效样本均值，不能保证与距离、计时口径一致【确定】**  
   位置：[VeloGlanceView.mc:203](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:203)、[LapEngine.mc:83](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/LapEngine.mc:83)、`:104–105`。

   在连续、完整的 1Hz 采样下，样本平均近似合理；但缺测时间被剔除、不等间隔样本权重相同，显示均速就不再对应显示的里程／计时。“与 Garmin 均速方法一致”的注释缺乏依据。

   **方案：**整次均速优先使用经启动有效性检查的 `info.averageSpeed`；圈均速采用同口径的圈距离／圈有效计时。若必须积分，按有效 `dt` 积分，并明确缺测时间如何处理。Garmin 规定 `compute()` 正常每秒调用，问题主要出现在中断和异常边界。[Activity.Info](https://developer.garmin.com/connect-iq/api-docs/Toybox/Activity/Info.html)、[DataField.compute](https://developer.garmin.com/connect-iq/api-docs/Toybox/WatchUi/DataField.html#compute-instance_function)

6. **记圈使用上一秒缓存，圈边界不准确【确定】**  
   位置：[VeloGlanceView.mc:159](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:159)、[LapEngine.mc:40](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/LapEngine.mc:40)。

   `markLap()` 使用最后一次 `compute()` 的时间和距离，而不是记圈事件时刻的数据。正常情况下可能偏移约一个采样周期；距离当时为空时，甚至使用更旧的距离。

   **方案：**在记圈回调读取最新 `Activity.getActivityInfo()`，显式传入时间和距离。距离缺失时标记圈距离基准未建立，避免借用陈旧值。该回调发生在 FIT 圈记录写入之后，不能假定它与 `compute()` 同时触发。[记圈回调说明](https://developer.garmin.com/connect-iq/api-docs/Toybox/WatchUi/DataField.html#onTimerLap-instance_function)

7. **CP／W′ 未配置或设为零，仍生成貌似有效的储备值【确定】**  
   位置：[VeloGlanceView.mc:119](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:119)、[settings.xml:3](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/resources/settings/settings.xml:3)。

   CP 无效时直接用 FTP，W′ 无效时直接用 20000J；配置默认也已填入假定值。这与引擎“不假定 CP=FTP，未配置显示 `--`”的约定相反。设置允许输入零，但零无法禁用估算。

   **方案：**CP／W′ 默认设为未配置，零表示禁用。只有用户明确填写有效参数后才启用；设置中说明 W′ 单位为 J，且 CP 与 FTP 含义不同。

8. **W′bal 实现混合了不同模型，且在 CP 点恢复【确定】**  
   位置：[WPrimeEngine.mc:83](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/WPrimeEngine.mc:83)。

   当前采用线性消耗、瞬时恢复功率计算的经验 `tau`，并称为 differential 模型。严格的 Skiba differential 恢复形式与这里不同。尤其 `p==cp` 进入恢复分支，`tau=862s`：50% 储备在 CP 骑行十分钟会升至约 75%。

   **方案：**明确选择并记录模型版本。若采用 differential 形式，可用  
   `Bnew = Wmax - (Wmax-Bold) × exp(-(CP-P)×dt/Wmax)`，仅在 `P<CP` 时恢复，`P==CP` 保持不变。若保留经验 tau，应标注为变体并独立验证，不能宣称与标准模型完全一致。[研究论文中的模型比较](https://hira.hope.ac.uk/id/eprint/4141/)

9. **W′ 在暂停期间完全冻结，功率缺测后也不标识不确定性【确定】**  
   位置：[WPrimeEngine.mc:58](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/WPrimeEngine.mc:58)、`:71–73`。

   自动暂停或手动暂停时不恢复，且恢复后的首个采样只建立时间基准。长时间休息后依然显示原储备；传感器断连时保留原百分比，看起来仍是当前有效估算。

   **方案：**明确“仅活动计时估算”还是“生理连续估算”。后者需要独立的实际经过时间，并结合有效功率处理暂停；不能直接把缺测当 0W。断连后增加未知／低可信状态，并规定重新建立估算的策略。

10. **坡度缓存太短，低速爬坡时持续无法得到坡度【确定】**  
    位置：[GradeEngine.mc:7](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/GradeEngine.mc:7)、`:15–16`、`:60–74`。

    24 个 1Hz 样本只覆盖约 23 秒。40 米窗口要求速度至少约 `40/23=1.74m/s≈6.26km/h`，但允许的最低速度是 5.4km/h。因此约 5.4～6.26km/h 的持续爬坡，即使数据正常也一直显示空值。

    **方案：**按距离间隔保存样本，保留超过 40 米的历史；或增大缓存，并根据最低速度和采样间隔计算容量。重复距离不要持续挤掉有效历史。

11. **坡度在掉线、暂停及异常跳变时可能保留旧值【确定】**  
    位置：[GradeEngine.mc:36](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/GradeEngine.mc:36)、`:55–57`、`:86–88`。

    空值、NaN、暂停以及超限坡度路径直接返回，没有统一清除 `gradePercent`；低速虽清输出，却保留平滑状态和历史。暂停期间的气压变化可能被带入恢复后的坡度。

    **方案：**区分“内部历史”和“当前输出有效性”；失效立即清输出，超时清历史，恢复时重新预热。增加时间戳，并检查速度的有限性。真实陡坡超出算法范围时显示不可用状态，避免继续展示旧坡度。

12. **功率窗口按样本数而非秒数计，异常间隔会改变 3s／30s 含义【确定】**  
    位置：[PowerEngine.mc:78](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/PowerEngine.mc:78)、`:103–135`。

    例如连续 2 秒间隔不会触发 `>2500ms` 检查，但三个样本已不再代表 3 秒，30 个样本也不是 30 秒。暂停或空值会重置 30 点窗口，频繁中断时后续片段可能完全不贡献 NP。

    **方案：**保留正常 1Hz 快速路径，对漏采、重复、断连明确分段或重采样；记录有效覆盖时间。NP 的四次方计算链本身正确，需修复的是时间轴和中断口径，不应简单把空值补零。[NP 算法说明](https://www.trainingpeaks.com/coach-blog/normalized-power-how-coaches-use/)

**P2：准确性、维护性及上架质量优化**

13. **运行中修改配置未迁移状态**  
    位置：[PowerEngine.mc:41](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/PowerEngine.mc:41)、[WPrimeEngine.mc:20](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/WPrimeEngine.mc:20)。

    `3s→1s→3s` 会重新使用旧短窗口；修改 W′ 容量后保留旧焦耳值，例如满储备 20kJ 改成 40kJ 会立刻变成 50%。

    **方案：**窗口切换清短缓存；CP／W′ 参数修改采用明确的重置或比例迁移策略，并立即约束余额范围。配置读取同时做类型和上下限检查。

14. **“设备 FTP 未设置时回退”的设置说明与实现不符**  
    位置：[VeloGlanceView.mc:120](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:120)、[strings.xml:3](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/resources/strings/strings.xml:3)、[manifest.xml:13](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/manifest.xml:13)。

    实际从未读取设备 FTP，功率区间始终使用应用配置。

    **方案：**直接改为“手动 FTP”；或读取设备 FTP，并为相关 API 增加权限及版本能力检查。当前 `getFunctionalThresholdPower()` 自 API 5.2.2 提供，不能在 `minApiLevel=4.2.0` 下无条件调用。[UserProfile API](https://developer.garmin.com/connect-iq/api-docs/Toybox/UserProfile.html#getFunctionalThresholdPower-instance_function)

15. **功率有效性规则不统一，会污染累计指标**  
    位置：[PowerEngine.mc:98](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/PowerEngine.mc:98)、[WPrimeEngine.mc:77](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/WPrimeEngine.mc:77)、[LapEngine.mc:86](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/LapEngine.mc:86)。

    圈均功率拒绝大于 2500W，另外两个引擎接受；负值在两个引擎中变成零，在圈引擎中被剔除。同一异常数据会得到三种统计解释，NP 的四次方加权会放大尖峰影响。

    **方案：**入口统一验证有效／无效／真实零功率；异常上限需有明确产品依据，避免仅对圈功率硬编码阈值。

16. **坡度公式对距离语义存在未经验证的假设**  
    位置：[GradeEngine.mc:81](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/GradeEngine.mc:81)。

    `sqrt(distance²-rise²)` 假定累计距离是斜面距离。官方仅将 `elapsedDistance` 定义为活动累计距离，不能据此断定各传感器来源均符合该假设。

    **方案：**用已知坡段分别验证 GPS／轮速来源；记录采用的距离语义。以水平距离计算时应直接使用 `rise/distance`，避免重复投影。

17. **长文本、数字增长和单位设置缺少布局策略【待实机验证】**  
    位置：[VeloGlanceView.mc:295](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:295)、`:409`、`:486`、`:583–595`。

    顶部时间区、均速行及底部里程行没有宽度上限；累计距离、爬升或圈时间增大后可能重叠／越界。单位固定为 km/h、km、m。

    **方案：**按区域检测总宽度，超限时减少小数位、缩短标签或切换布局；明确支持公制还是跟随设备单位。字体数字回退还需验证 `+ - . %` 等字符覆盖。

18. **性能与内存缺少测量，尚不能认定存在超限**  
    位置：[VeloGlanceView.mc:240](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/VeloGlanceView.mc:240)、`:448`、`:531–556`。

    每次更新有字符串格式化、临时多层数组、三角函数及全屏重绘。本地设备配置的数据字段内存上限为 **128KiB**；现有 `.prg` 文件大小不能等同于运行时内存占用。

    **方案：**先测内存峰值、GC 和绘制耗时；复用多边形坐标，预计算六个曲柄角度，减少重复字体／字符串工作。当前固定大小缓存总体合理，无需为省内存先重构算法。

19. **测试没有覆盖主要骑行边界**  
    位置：[SpeedSanityTest.mc:6](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/source/SpeedSanityTest.mc:6)、`:30`、`:49`。

    目前只检查速度尖峰、基本重置、NP 非空及 W′ 清零，没有验证 NP 数值、恢复曲线、暂停、回退、坡度或布局。

    **方案：**至少补充以下回归：
    - `0W` 与 `null` 分离；已知功率序列的 3s／NP 数值。
    - 手动暂停、自动暂停、短暂停未落入一次 `compute()` 的情况。
    - 时间回退、漏采、活动恢复及配置切换。
    - `P=CP` 保持、低于 CP 恢复、容量变更。
    - 5.4～6.3km/h 持续爬坡、气压校准跳变。
    - WW／简中、整页／分栏、长数字和昼夜显示。

20. **本地化与商店功能描述需要补齐**  
    位置：[manifest.xml:14](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/manifest.xml:14)、[strings.xml:1](/Users/zhulijian/.gemini/antigravity/scratch/veloglance-540/connectiq/resources/strings/strings.xml:1)。

    声明支持简中，但没有简中资源。当前源码也没有 FIT Contributor，NP／W′ 等仅供屏幕显示，商店描述不能暗示它们会写入活动记录。

    **方案：**补充简中设置、参数说明和安装步骤；如实描述统计范围、模型及传感器要求。空权限列表与当前只读活动数据的功能没有明显冲突，不应为了上架而随意增加权限。适配与性能问题属于审核风险，但仅凭源码不能断言必然拒审。[审核指南](https://developer.garmin.com/connect-iq/articles/app-review-guidelines/Overview.html)

**验证结果与遗留问题**

XML 均可解析；图标为 `35×35`，符合本地设备配置；已核对字体差异、128KiB 内存限制，并计算验证低速窗口及 CP 点恢复问题。未重新编译、运行 Monkey C 测试或进行实机渲染验证，因此字体实际像素边界、活动重启回调顺序、运行时内存峰值及耗电仍待验证；已有二进制不能作为当前源码测试通过的证据。