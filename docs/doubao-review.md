# VeloGlance 复审：P0 / P1 / P2

**审查范围**：`connectiq/source/*.mc`、`manifest.xml`、`monkey.jungle`、`resources/`、`resources-zhs/`，并对照 `docs/design-spec-v0.9.md`、`docs/pixel-budget.md`、`direction-approved.md`。
**方法**：静态审查 + 本地 Connect IQ SDK 9.3.0 与 `Devices/edge540` 设备配置反证（字体集映射、datafield 内存上限、固件 API 符号表、编译产物资源表）。**未修改任何源码**，行号对应当前工作区文件。

**结论**：3 项 P0、9 项 P1、12 项 P2。算法骨架比上一轮评审时明显更好（W′ 在 P=CP 保持、坡度按距离步进、记圈取实时 info 都已真正修好）。当前最大隐患不是公式，而是两件事：**统计只在字段被显示时推进**，以及**排版锚点没有由实测字高驱动**。

---

## 一、先说已达标的部分（不再重复报告）

这几项我逐行复核过，确实修好了，不必再改：

1. W′ 在 `P == CP` 严格不恢复（`WPrimeEngine.mc:95-106`），恢复只在 `P < CP` 用 `Wmax-(Wmax-B)·exp(-(CP-P)dt/Wmax)`，与 GoldenCheetah 的 W′bal differential 形式一致。
2. 坡度改为距离步进采样（`GradeEngine.mc:81-90`），40 槽 × ≥2m 保证慢爬有 ≥80m 历史，5.4–6.3 km/h 死区消失。
3. `0W` 与 `null` 明确分离（`PowerEngine.mc:98-102`、`142-146`），0W 有效、区间灯熄灭。
4. NP 的四次方链路在 `Double` 上运算（`PowerEngine.mc:132-139`），没有整型溢出。
5. 记圈读实时 `Activity.getActivityInfo()`（`VeloGlanceView.mc:166-171`），圈边界不再落后一个采样周期。
6. 已有 compact 分支（`VeloGlanceView.mc:269`、`284-322`），分栏不会完全裁掉。

---

## 二、P0（必须修复）

### P0-1　NP / AVG / W′ 全部依赖“字段正在显示”，切一次页就失真

**位置**：`VeloGlanceView.mc:190-232`（compute 的累计逻辑）、`PowerEngine.mc:85-95` 与 `132-139`、`WPrimeEngine.mc:69-72, 86-88`、`LapEngine.mc:96-108`。

**现象**：Garmin 数据字段只在**被系统显示**时收到 `compute()`（官方文档明确：`onUpdate()` 仅在字段被显示时调用）。骑手切到地图页再切回来，`timerTime` 已连续推进很多秒，于是：

- `PowerEngine.mc:90` 的 `dt > 2500` 分支把 30s 滚动窗口清空，NP 需要再预热 30 个样本；这 30s 内 `normalizedPower` **不清空**，继续显示切页前的旧值（`132` 行的 `if (_cnt30 == 30)` 是唯一更新点）。
- 每次切页都清零窗口 ⇒ 频繁看地图的骑行，NP 可能永远停在第一个 30s 区块算出的值。
- AVG 与 LP 是“可见帧的算术平均”，隐藏时段权重为 0 ⇒ 均速被可见时段重新加权。
- W′ 靠 `dt > 5000` 直接丢弃（`WPrimeEngine.mc:86`），隐藏期间的消耗完全不计，余额偏高。

**为什么是 P0**：NP 与 W′bal 是这个产品的核心卖点，而“骑到路口看地图”是公路车的默认行为。这不是边界情况，是常态。

**方案**（按代价从低到高）：

1. **最小改动**：为 NP 增加 `npStale` 标志。gap 重置窗口时置 `true`，重新集满 30 个样本后清除；`drawPowerBlock` 里 `npStale` 为真时用 `muted` 画 `~123` 而不是假装它是当前值。诚实比好看重要。
2. **口径修正**：AVG 换为“距离/计时”口径（见 P1-1），这样隐藏时段虽然缺功率，但距离与计时是连续的，均速仍然正确。
3. **跨可见性续算**：`PersistentStore` 每 30s 写一次检查点（`_npFourthSum`、`_npSampleCount`、`_wBal`、圈起点、均速累计量，附 `startTime` + `timerTime` 做身份校验），实例重建或切页恢复时读回；无法恢复时进入“从此刻统计”状态并在 UI 标注。

```monkeyc
// PowerEngine 内
public var npStale as Boolean = false;

// update() 的 gap 分支
if (dt < 0 || dt > 2500) {
    resetShortWindow();
    resetRolling30();
    npStale = true;              // 保留旧值但标记不可信
}
// 收满 30 个样本后
if (_cnt30 == 30) { npStale = false; /* ...原有 NP 计算... */ }
```

### P0-2　实例重建 / 首次显示时没有基线播种，圈数据静默算错

**位置**：`LapEngine.mc:26-40`（`resetAll()` 把圈起点写死为 0 / 0.0）、`VeloGlanceView.mc:72-80`、`190-205`。

**现象**：`_lapStartTimerMs = 0`、`_lapStartDistM = 0.0` 意味着“第一圈从活动起点开始”。这在中途创建实例的场景全部为假：应用更新后活动恢复、崩溃后重载、字段第一次被显示而活动已进行 40 分钟。此时：

- 圈时间 = 整段计时（40 分钟），不是当前圈；
- 圈距离 = 整段里程（因为 `elapsedDist - 0`）；
- 圈均功率 / 圈均速只从实例创建那一刻开始采样。

底部栏同时显示“整段距离 / 整段爬升 / 整段距离当圈距离”，三个数字互相矛盾，且界面没有任何提示。同类问题也存在于 NP（从 0 开始累加）与 W′（直接 100%，把未知储备当成满储备）。

**方案**：在第一次 `compute()` 做一次“基线播种”，后续判断用标志位：

```monkeyc
private var _baselineReady as Boolean = false;

// compute() 开头
if (!_baselineReady) {
    _baselineReady = true;
    if (timerMs != null && timerMs > 1000) {
        // 中途接管：把当前时刻作为统计起点，而不是假装从 0 开始
        _lapEngine.seedFrom(timerMs, info.elapsedDistance);
        _powerEngine.resetAll();        // NP 明确从此刻起算
        _wPrimeEngine.markUnknown();    // W' 不显示 100%，显示 "W' ?"
    } else {
        _lapEngine.resetAll();           // 真正的活动起点
    }
}
```

`LapEngine` 增加：

```monkeyc
function seedFrom(tMs as Number?, distM as Float?) as Void {
    resetAll();
    _lapStartTimerMs = (tMs != null) ? tMs : 0;
    _lapStartDistM = (distM != null) ? distM : 0.0;
    _latestTimerMs = _lapStartTimerMs;
    _latestDistM = distM;
    lapDistanceKm = (_lapStartDistM != null) ? 0.0 : null;
}
```

同理，`onTimerReset()` 之后必须重置 `_baselineReady = false`，否则新骑行会被当成“中途接管”。

### P0-3　排版前提在 Edge 540 上不成立：没有矢量字体，实测字高只用于块内对齐

**位置**：`VeloGlanceView.mc:82-121`（`loadVec` 整条路径）、`:516-526`（`pTopY = 146`、`unitX = 212`）、`:529`（`subY = 213`）、`:620`（`numY = 247`）、`:441`（`spdY = 39`）、`:458`（`rowY = 92`）；常量见 `LayoutMetrics.mc:7-36`。

**证据（本地 `Devices/edge540` 固件与设备配置）**：

- 固件符号表里没有 `getVectorFont` 这个符号（`getFontHeight`、`drawText`、`fillPolygon` 都在），官方 API 文档里 `getVectorFont` 的 Supported Devices 列表也**不含 Edge 540**。所以 `Graphics has :getVectorFont` 恒为 false，`:132` 行的 66/44/32/23 全部拿不到，设计稿字号在实机上根本不存在。
- 同一常量在两套固件解析到**不同字体族**：

| 常量 | WW 国际版 | 国行 APAC（`apac_chn`） |
|---|---|---|
| `FONT_NUMBER_THAI_HOT` | `Garmin_Roboto_Bold` TTF 26.54 | `GARMIN_ROBOTO_BOLD_42`（42 px 位图） |
| `FONT_NUMBER_HOT` | `Garmin_Roboto_Bold` 21.48 | `GARMIN_ROBOTO_BOLD_34` |
| `FONT_NUMBER_MEDIUM` | `Garmin_Roboto_Bold` 16.43 | `GARMIN_ROBOTO_BOLD_26` |
| `FONT_NUMBER_MILD` | `Garmin_Roboto_Bold` 13.90（narrow） | `GARMIN_ROBOTO_BOLD_22N` |
| `FONT_MEDIUM` | `DejaVuSans_Cd_SemiBold` 8.54 | `NOTO_SANS_SC_MEDIUM_CHS_17` |
| `FONT_SMALL` | `DejaVuSans_Cd_SemiBold` 7.32 | `NOTO_SANS_SC_MEDIUM_CHS_15` |
| `FONT_XTINY` | `DejaVuSans_Cd_SemiBold` 4.88 | `NOTO_SANS_SC_MEDIUM_CHS_10` |

（TTF 的数值单位是 pt，位图数值是像素，两者不可直接比较——这正是必须实测量的原因。）

**真正的缺陷不是字号偏小，而是叠压阈值已经很薄**。`cacheMetrics()` 已经量到真实字高，但只用于块内基线（`523`、`452`、`432`、`620`、`530`、`576`），**块与块的锚点仍然写死**，于是可算出硬阈值：

| 相邻块 | 固定间距 | 一旦 `dc.getFontHeight()` 超过该值就叠压 |
|---|---:|---|
| 功率块 146 → NP 行 213 | 67 px | `_hPower > 67` |
| 速度块 39 → LP/AVG 行 92 | 53 px | `_hSpeed > 53` |
| HR/Cad 247 → 底栏 ≈298 | 51 px | `_hHrCad > 51` |

WW 的 26.54 pt 换算约 57 px，距离 67 只剩 10 px 余量；而 `getFontHeight()` 返回的是 ascent+descent（含行距），通常会大于 em 值。**也就是说 WW 上已经是临界，国行 42 px 位图反而留下 25 px 空洞——同一条设计线，两种完全不同的纵向节奏。**

**方案**（推荐 A，B 作为设计保真方案）：

1. **A：改成“测量驱动栈式排版”**。删掉 `pTopY/subY/numY/rowY/spdY` 常量，由字高推导区块顶边，再把中段（P2 + 功率 + NP 行）在剩余空间里整体垂直居中：

```monkeyc
// cacheMetrics() 末尾
var topH  = _hEdge + 2;
_d3Y      = topH + 10;
_speedY   = _d3Y + 10;
_subRowY  = _speedY + _hSpeed + 6;                 // LP 25.8 / AVG 20.1 行
_p2BaseY  = _subRowY + _hSpdSub + 12;

var bottomY = _canvasH - 4 - _hEdge;               // 底栏顶边
var hrY     = bottomY - _hHrCad - 6;               // HR 行顶边
var midTop  = _p2BaseY + 10;
var midH    = hrY - midTop - 8;
var powerH  = _hPower + 4 + _hSubVal;              // 主功率 + NP 行
_powerY     = midTop + ((midH - powerH) > 0 ? (midH - powerH) / 2 : 0);
_subY       = _powerY + _hPower + 4;
```

2. **B：`W` 与 `3s` 跟随数字收拢**。`unitX = 212` 固定，2 位数时数字与单位之间会空出 70 px，实机看起来像“数字和单位不相关”：

```monkeyc
var pW = dc.getTextWidthInPixels(pStr, _fPower);
var unitX = LayoutMetrics.CENTER_X + (pW / 2) + 6;
if (unitX > 214) { unitX = 214; }        // 4 位数 + W 不越右边界
```

3. **如果要锁定设计字号**：用 `Rez.Fonts` 引入自定义 ttf/位图字体（`filter="0123456789+-.%W'"`），但必须实测内存（datafield 上限 **131072 字节**，见本地 `compiler.json`；`bin/VeloGlance.prg` 的 127 KB 是文件体积，不是运行内存）。

---

## 三、P1（强烈建议）

**P1-1　均速与圈均速是“样本算术平均”，与同屏显示的圈距离/圈时间口径不一致**（`VeloGlanceView.mc:207-232`、`LapEngine.mc:116-120`）。同一个圈可能显示 `LP 25.8` 而底部 `2.0km / 4:40` 折算为 25.7，稍有缺帧就明显分叉。改为距离/计时口径，且自动复用同屏数字，天然自洽：

```monkeyc
// LapEngine：直接由已算出的圈距离/圈时间导出，保证与底栏一致
private function computeLapAvgSpeed() as Float? {
    if (lapTimeSec < 3 || lapDistanceKm == null) { return null; }
    return ((lapDistanceKm as Float) * 1000.0) / lapTimeSec.toFloat() * 3.6;
}
```

整次 AVG 同理：累加 `ΣΔdist / ΣΔt`（`Δt` 取 `timerTime` 差，`0 < Δt ≤ 3000ms`，`Δdist ≥ 0` 且 `Δdist/Δt ≤ 42m/s`），而不是累加 `currentSpeed` 样本。

**P1-2　功率掉线后界面状态自相矛盾**（`PowerEngine.mc:142-152`、`VeloGlanceView.mc:532-539`）。`currentPower == null` 时主数字变 `--`、区间灯归 0，但 `normalizedPower`、`npZone`、`W'` 百分比都保留旧值：功率计拔线 10 分钟，屏幕仍显示 `NP 268`、三角指针仍指 Z4、`W' 62%`。需要一个统一的 `powerStale`（按 `lastValidPowerMs` 判超时），同一帧里要么一起可用、要么一起降级。

**P1-3　自动/手动暂停时主功率显示 `--`（`PowerEngine.mc:77-82`）**。设计规范是“0W 有效、显示 0”，但 `isRecording=false` 时 `displayPower` 被清空成 `--`，红灯停车和“功率计掉线”在屏幕上无法区分。建议暂停态显示 `0`（或灰掉的上一次值）+ 暂停提示，掉线才用 `--`。

**P1-4　圈功率是“可见样本均值”，不等于设备的圈均功率**（`LapEngine.mc:96-114`）。设备是时间加权、含 0W；这里是样本算术平均、跳过不可见秒。同一圈里 LP 与码表原生“圈均功率”会对不上，用户会怀疑数据。改为 `Σ(P·dt)/Σdt`（只在 `isRecording` 且 `dt ≤ 2000` 时累计），并接受“隐藏时段不可知”的事实，UI 上不要声称等价。

**P1-5　3s / 30s 窗口按“样本数”而非“秒数”**（`PowerEngine.mc:106-139`）。`dt` 落在 1000–2500 ms 时不会被判为缺测，3 个样本可能覆盖 6 秒，`3s 平均` 名不副实；30 个样本也可能不是 30 秒。建议窗口内记录 `Σdt`，`Σdt` 偏离 `3×1000` 超过 ±40% 就按缺测处理。

**P1-6　`resources-zhs` 没有进入编译，manifest 却声明了 zhs**（`monkey.jungle:4`、`manifest.xml:16`）。`base.resourcePath = resources` 显式覆盖了默认的 `resources-*` 自动发现；我核对了生成产物 `bin/gen/006-B4061-00/source/Rez.mcgen`，里面**没有任何中文串**（`resources-zhs/strings/strings.xml:3` 的“手动 FTP”不存在）。国行用户在 Garmin Connect 的设置页看到的仍是英文标题。改为：

```text
base.resourcePath = resources;resources-zhs
```

**P1-7　全屏绘制仍用常量而非 `dc` 尺寸**（`VeloGlanceView.mc:350`、`373`、`642`、`LayoutMetrics.mc:7-8`）。底栏 y 用了 `CANVAS_H=322`，一旦实际字段高度不是 322（不同分区/固件保留状态栏），底栏直接画到画布外。`_canvasW/_canvasH` 已经缓存了，改为全部由它推导，compact 阈值也改成三档（≥300 全幅 / 150–300 精简 / <150 极简）。

**P1-8　默认设置让 W′ 在“用户从未配置”时也显示满值**（`resources/settings/settings.xml:3-5`、`VeloGlanceView.mc:123-134`）。`criticalPower=245`、`wPrimeJoules=20000` 是硬编码假定，等于宣称“你的 CP 就是 245W”。W′ 报错比不显示更危险（会让人误判还能冲刺多久）。建议默认 `0`（禁用），由用户显式填写；`W'` 组在禁用时整段从 NP 行移除，而不是显示 `W' --`。

**P1-9　坡度失效路径不一致，恢复时混入旧平滑值**（`GradeEngine.mc:76-79`、`:117-121`）。速度低于 1.5 m/s 只清输出、保留 `_smoothedGrade` 与历史；山顶停车 30 秒再起步，前 3 秒的读数仍是旧坡度往新值收敛。建议低速/暂停同时清 `_smoothedGrade`（保留缓冲区），并把 `MAX_GAP_MS` 改为 3s 级别，恢复后重新预热。

**P1-10　时间基准失效的处理散落在四个模块**（`PowerEngine.mc:85-95`、`LapEngine.mc:62-76`、`VeloGlanceView.mc:196-200`、`WPrimeEngine.mc:86-88`）。同一个事件（回退、FIT seek、新活动）在四处得到不同结果，将来任何一处改动都会打破其余三处的假设。建议抽成 `onTimeDiscontinuity(kind)` 由 View 单点分发，`kind ∈ {duplicate, gap, seek, newActivity}`，并在文档里写死每种 kind 的清算表。

**P1-11　极值文案没有收敛策略**（`VeloGlanceView.mc:638-682`、`:440-455`）。底栏三段居中，`248.6km / ▲4850m / 42.3km` 在 WW 18px 下已接近 228 px 上限；`100.0 km/h`、`12:34:56`、`1999 W` 都没有自动降级。建议按区做“总宽 > 预算时依次降级”：距离保 1 位 → 爬升用 `4.9k` → 圈距离省略；速度 > 100 时去掉小数位。

---

## 四、P2（锦上添花，按性价比排序）

1. `System.getDeviceSettings()` 每帧调用（`VeloGlanceView.mc:338`）：在 `initialize`/`onLayout` 缓存 `is24Hour`，时钟仍每帧读。
2. 心形与曲柄动画在 `compute` 里翻转（`234-243`），掉线时停在半帧。掉线分支里把 `_heartPulse=false`、`_crankStep=0` 复位成静态。
3. 每帧构造临时数组：`fillPolygon` 4 处（`505`、`593`、`597`、`667`）可提为类常量字段复用；`fillCircle` 每帧 5 次可接受，但不必再算。
4. 负 y 的圆角缺口（`357`）与 y=-1 的时钟（`361`）会让时钟上沿被裁 1 px；改成 `fillRectangle(notchX, 0, w, barH)` + 左右各一个小三角，或者把时钟 y 改 +1。
5. 常量与设计文档不一致：`D3_H=5` vs 方向定稿 4 px、`D3_CAP_H=11` vs 10 px、`P2_BASE_Y=139` vs 134（`LayoutMetrics.mc:18-36`）。建议把 design token 生成到 `LayoutMetrics`，或加一条脚本校验，避免手改漂移。
6. `direction-approved.md` 定的是 **HC1**（数字 + 克制大写 `BPM`/`RPM`），实现是 **HC2**（图标替单位），且没有任何单位文字（`615-634`）。要么改回 HC1，要么更新定稿文档，两者不能并存。
7. 顶部栏与 `design-spec-v0.9.md` 不一致：规范写“左时钟 / 右时长”，实现是“中缺口时钟 + 左时长 + 右圈时”（`335-367`）；规范明确“首版不含 Lap 数据”，实现含 `LP` 速度、`LP` 功率、圈时间、圈距离。功能可以加，但基线文档要同步，否则后续迭代没有裁判。
8. `formatDuration(forceHours=false)` 的分钟可超过 59（`324-332`），长圈会显示 `75:12`。要么上限处理，要么固定 `H:MM:SS`。
9. `Math.pow(2.7182818, x)`（`WPrimeEngine.mc:103`）建议提取常量 `M_E`，避免魔数散落。
10. `monkey.jungle:2` 的 `project.typecheck = 2` 建议升到 3（pedantic）跑一次，能抓出 `new Array<Number>[30]` 这类隐式空元素与 Double/Float 混算（`Math.pow(mean4, 0.25d)`）。
11. 测试只覆盖 4 条路径（`SpeedSanityTest.mc`），缺 NP 数值矩阵、暂停/回退、W′ 恢复曲线、坡度窗口、布局越界。更值钱的是**几何回归**：把排版算成纯函数 `computeBoxes(w,h,fontHeights)` 返回各块包围盒，测试里断言“互不重叠 + 都在画布内”，这样 WW/国行两套字高都能自动拦住叠压。
12. 商店文案：当前没有 FIT Contributor，NP / W′ 只上屏、不写活动记录，描述里不能暗示会写入；同时要写清“统计仅在字段显示时推进”。

---

## 五、口径矩阵（拿这张表对齐“设备显示 vs 本应用显示”）

| 显示值 | 当前口径 | 设备原生口径 | 结论 |
|---|---|---|---|
| 3s 功率 | 最近 3 个样本算术平均 | 3 秒时间窗 | 缺帧时不等价 |
| 1s 功率 | 当前采样 | 即时 | 一致 |
| NP | 30s 均值四次方，自 t=30s 起逐秒累加 | 同 | 公式正确，改“缺帧/可见性” |
| AVG | 可见帧 `currentSpeed` 平均 | 距离/计时 | 改距离口径 |
| LP 速度 | 可见帧 `currentSpeed` 平均 | 圈距离/圈计时 | 改距离口径 |
| LP 功率 | 可见帧 `currentPower` 平均 | 时间加权含 0W | 改 Σ(P·dt) |
| W′bal | 微分模型，仅活动计时内 | — | 断连/暂停需标不可信 |
| 坡度 | 40m 距离窗口 + EMA(0.65/0.35) | 设备坡度字段 | 口径需实测比对 |
| 圈距离/圈时间 | 圈起点差值 | 设备圈 | 实例重建后会错 |

---

## 六、实机/模拟器验证清单（建议做成一次回归）

1. `monkeyc -f monkey.jungle -d edge540 -o bin/VeloGlance.prg -y <developer key>`，再 `monkeydo bin/VeloGlance.prg edge540`。
2. 在 `onLayout` 打印 `dc.getWidth/Height` 与 `_hPower/_hSpeed/_hHrCad/_hGrade/_hEdge/_hMicro`，**WW 与国行两套字库各跑一遍**，得到实测表；重点确认 `_hPower ≤ 67`、`_hSpeed ≤ 53`、`_hHrCad ≤ 51`。
3. 极限矩阵按 `pixel-budget.md` 第 4 节逐项截图：`1999 W`、`100.0 km/h`、`-12.5%`、`128 rpm`、`12:34:56`、`100%`、全 `--`。
4. 三种分区各截一张：1 分区（全幅）、2 分区（246×160）、4 分区（极简）；确认没有半截文字。
5. 行为回归：开始骑行 → 切到地图页 3 分钟 → 切回（看 NP/AVG 是否还在说谎）；红灯自动暂停 30s；记圈；活动保存后开新骑行；模拟器模拟功率计断连。
6. 内存与耗时：`datafield` 上限 131072 字节（本地 `compiler.json` 确认）；用 `System.getTimer()` 包住 `onUpdate` 统计耗时，确认 1Hz 下留有余量；不要用 `.prg` 体积代替运行内存。

---

## 七、建议的落地顺序

- **第一批（半天，修掉 P0）**：P0-2 基线播种 + P0-1 的 `npStale` + P1-6 jungle 一行修正。这三处改完，日常骑行的数字才“敢看”。
- **第二批（一天）**：把排版改成测量驱动（P0-3A/B），删掉矢量字体死代码，按实测表重新对齐五段节奏。
- **第三批（一天）**：均速/圈均速/圈功率统一口径（P1-1、P1-4），把 P1-2/P1-3 的状态位收敛成一个 `PowerState`，再补几何回归测试。
