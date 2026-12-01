# 请帮我审查 Garmin Edge 540 Connect IQ (Monkey C) 码表界面代码

你是一位资深 Garmin Connect IQ (Monkey C) 与骑行码表（Edge 540，246×322 px）开发专家。请全面审查下方 `VeloGlance` 项目的全部源码与配置，并按 **P0（必须修复）/ P1（强烈建议）/ P2（锦上添花）** 分级输出具体问题（附文件名与代码位置）及可落地的优化方案：

重点审查维度：
1. **Monkey C 运行时与边界 Bug**：空值、自动暂停/手动暂停、活动重启/切页恢复、传感器掉线、时间跳变、浮点精度。
2. **骑行算法准确性**：3s/1s 功率、NP（30s 滚动四次方）、微分 W′bal（Skiba/Froncioni-Clarke）、40m 距离步进坡度估算、均速与记圈口径。
3. **Edge 540 实机渲染与性能**：WW 国际版与国行 APAC 固件字体回退差异、长数字防重叠、分栏紧凑模式、128 KiB 内存与重绘耗电。
4. **Connect IQ Store 上架合规与交互体验**。

---

## `manifest.xml`

```xml
<?xml version="1.0"?>
<iq:manifest version="3" xmlns:iq="http://www.garmin.com/xml/connectiq">
    <iq:application
        id="8e54c210-6b4f-4d19-9a3e-7f01c2d45401"
        type="datafield"
        name="@Strings.AppName"
        entry="VeloGlanceApp"
        launcherIcon="@Drawables.LauncherIcon"
        minApiLevel="4.2.0">
        <iq:products>
            <iq:product id="edge540"/>
        </iq:products>
        <iq:permissions/>
        <iq:languages>
            <iq:language>eng</iq:language>
            <iq:language>zhs</iq:language>
        </iq:languages>
        <iq:barrels/>
    </iq:application>
</iq:manifest>
```

## `monkey.jungle`

```text
project.manifest = manifest.xml
project.typecheck = 2
base.sourcePath = source
base.resourcePath = resources
```

## `resources/settings/settings.xml`

```xml
<resources>
    <properties>
        <property id="fallbackFtp" type="number">245</property>
        <property id="criticalPower" type="number">245</property>
        <property id="wPrimeJoules" type="number">20000</property>
        <property id="powerWindow" type="number">3</property>
    </properties>

    <settings>
        <setting propertyKey="@Properties.fallbackFtp" title="@Strings.FtpTitle">
            <settingConfig type="numeric" min="50" max="600"/>
        </setting>
        <setting propertyKey="@Properties.criticalPower" title="@Strings.CpTitle">
            <settingConfig type="numeric" min="0" max="600"/>
        </setting>
        <setting propertyKey="@Properties.wPrimeJoules" title="@Strings.WPrimeTitle">
            <settingConfig type="numeric" min="0" max="50000"/>
        </setting>
        <setting propertyKey="@Properties.powerWindow" title="@Strings.PowerModeTitle">
            <settingConfig type="list">
                <listEntry value="3">@Strings.PowerMode3s</listEntry>
                <listEntry value="1">@Strings.PowerMode1s</listEntry>
            </settingConfig>
        </setting>
    </settings>
</resources>
```

## `resources/strings/strings.xml`

```xml
<strings>
    <string id="AppName">VeloGlance</string>
    <string id="FtpTitle">Manual FTP (W)</string>
    <string id="CpTitle">Critical Power - CP (W, 0 to disable W')</string>
    <string id="WPrimeTitle">W' Capacity (Joules, e.g. 20000)</string>
    <string id="PowerModeTitle">Primary Power Window</string>
    <string id="PowerMode3s">3s Average</string>
    <string id="PowerMode1s">Instant (1s)</string>
</strings>
```

## `resources-zhs/strings/strings.xml`

```xml
<strings>
    <string id="AppName">VeloGlance</string>
    <string id="FtpTitle">手动 FTP（瓦）</string>
    <string id="CpTitle">临界功率 CP（瓦，设 0 关闭 W'）</string>
    <string id="WPrimeTitle">W' 容量（焦耳 J，如 20000）</string>
    <string id="PowerModeTitle">主功率平滑窗口</string>
    <string id="PowerMode3s">3 秒平均</string>
    <string id="PowerMode1s">即时功率（1 秒）</string>
</strings>
```

## `source/VeloGlanceApp.mc`

```monkeyc
import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class VeloGlanceApp extends Application.AppBase {
    private var _view as VeloGlanceView?;

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        _view = new VeloGlanceView();
        return [_view as Views];
    }

    function onSettingsChanged() as Void {
        if (_view != null) {
            (_view as VeloGlanceView).reloadSettings();
        }
        WatchUi.requestUpdate();
    }
}
```

## `source/LayoutMetrics.mc`

```monkeyc
import Toybox.Graphics;
import Toybox.Lang;

// VeloGlance v0.9 — Edge 540 (246 x 322 px) Layout & Palette Constants
// Pixel coordinates will be finalized after visual direction selection and simulator verification.
module LayoutMetrics {
    const CANVAS_W = 246;
    const CANVAS_H = 322;
    const CENTER_X = 123;
    const CENTER_Y = 161;

    // Uniform optical outer frame: 9 px left/right, 5 px top/bottom (+ font padding)
    const MARGIN_X = 9;
    const MARGIN_Y = 5;
    const BAR_W = 228;
    const BAR_RIGHT = 237;

    // D3 Pace Balance bar — Direction C: 5px crisp bar + 2x11px end-cap tick
    const D3_Y = 32;
    const D3_H = 5;
    const D3_CENTER_W = 2;
    const D3_CAP_W = 2;
    const D3_CAP_H = 11;
    const D3_HALF_W = 113;
    const D3_RANGE_KMH = 5.0;
    const D3_NEUTRAL_KMH = 0.5;
    const D3_MIN_TIMER_MS = 60000;

    // P2 Seven-Segment Power Zone bar — Direction C: 5px inactive / 15px active
    // Base y=139 -> active top y=124, leaving ~10px clean clearance below speed avg row
    const P2_SEG_COUNT = 7;
    const P2_SEG_W = 30;
    const P2_SEG_GAP = 3;
    const P2_BASE_Y = 139;
    const P2_INACTIVE_H = 5;
    const P2_ACTIVE_H = 15;

    // Day / Night high-contrast palette
    const DAY_BG = 0xF6F6F0;
    const DAY_BAR_BG = 0xE5E5DF;   // Subtle light-gray header/footer status bar background
    const DAY_FG = 0x111111;
    const DAY_MUTED = 0x5A5A56;
    const DAY_NOTCH_BG = 0x0A0A0B; // MacBook Pro style black notch extending from top bezel
    const DAY_NOTCH_FG = 0xFFFFFF; // Crisp white clock text inside notch
    const DAY_HEART = 0xD1342F;    // Crisp red heart icon
    const DAY_SLASH = 0xB8B8B0;    // Clearly visible background grade slash behind black digits
    const DAY_TRACK = 0xD0D0CA;

    const NIGHT_BG = 0x0A0A0B;
    const NIGHT_BAR_BG = 0x1B1C20; // Subtle dark-gray header/footer status bar in night mode
    const NIGHT_FG = 0xF5F5F2;
    const NIGHT_MUTED = 0x9A9A95;
    const NIGHT_NOTCH_BG = 0x050506; // Pure black notch contrasting cleanly against dark-gray top bar
    const NIGHT_NOTCH_FG = 0xFFFFFF; // Crisp white clock text inside notch
    const NIGHT_HEART = 0xF04A44;  // Bright red heart icon in night mode
    const NIGHT_SLASH = 0x484A52;  // Clearly visible background grade slash behind white digits
    const NIGHT_TRACK = 0x333336;

    // W4 low-reserve alert badge
    const W4_BG = 0xC63A30;
    const W4_FG = 0xFFFFFF;

    // P2 fallback zone colors (Z1..Z7)
    const ZONE_COLORS = [
        0x888888, // Z1 Recovery    <= 55%
        0x367DB5, // Z2 Endurance   55-75%
        0x348545, // Z3 Tempo       75-90%
        0xBD8C13, // Z4 Threshold   90-105%
        0xD77522, // Z5 VO2 Max     105-120%
        0xC63A30, // Z6 Anaerobic   120-150%
        0x813E86  // Z7 Neuromusc.  > 150%
    ];
}
```

## `source/PowerEngine.mc`

```monkeyc
import Toybox.Lang;
import Toybox.Math;

// PowerEngine: 3s/1s rolling power (including valid 0W, excluding null/invalid/pause/gaps),
// O(1)-memory Normalized Power (30s rolling 4th-power mean), and 7-zone hysteresis.
class PowerEngine {
    private const MAX_VALID_POWER = 2500;

    private var _ftp as Float?;
    private var _windowSec as Number = 3;

    // 3s buffer
    private var _buf3 as Array<Number> = [0, 0, 0];
    private var _idx3 as Number = 0;
    private var _cnt3 as Number = 0;

    // 30s NP rolling buffer
    private var _buf30 as Array<Number> = new Array<Number>[30];
    private var _idx30 as Number = 0;
    private var _cnt30 as Number = 0;
    private var _sum30 as Float = 0.0;
    private var _npFourthSum as Double = 0.0d;
    private var _npSampleCount as Number = 0;

    // Cached outputs
    public var displayPower as Number? = null;
    public var normalizedPower as Number? = null;
    public var currentZone as Number = 0; // 0 = off/0W/unavailable, 1..7 = Z1..Z7
    public var npZone as Number = 0;
    public var windowLabel as String = "3s";

    private var _lastTimerMs as Number = -1;

    function initialize(ftp as Number?, windowSec as Number) {
        if (ftp != null && ftp > 0) {
            _ftp = ftp.toFloat();
        }
        _windowSec = (windowSec == 1) ? 1 : 3;
        windowLabel = (_windowSec == 1) ? "1s" : "3s";
        resetShortWindow();
    }

    function setConfig(ftp as Number?, windowSec as Number) as Void {
        _ftp = (ftp != null && ftp > 0) ? ftp.toFloat() : null;
        var newWin = (windowSec == 1) ? 1 : 3;
        if (newWin != _windowSec) {
            _windowSec = newWin;
            windowLabel = (_windowSec == 1) ? "1s" : "3s";
            resetShortWindow();
        }
    }

    function resetShortWindow() as Void {
        _idx3 = 0;
        _cnt3 = 0;
        displayPower = null;
        currentZone = 0;
    }

    function resetRolling30() as Void {
        _idx30 = 0;
        _cnt30 = 0;
        _sum30 = 0.0;
    }

    function resetAll() as Void {
        resetShortWindow();
        resetRolling30();
        _npFourthSum = 0.0d;
        _npSampleCount = 0;
        normalizedPower = null;
        npZone = 0;
        _lastTimerMs = -1;
    }

    function update(currentPower as Number?, timerMs as Number?, isRecording as Boolean) as Void {
        if (!isRecording || timerMs == null) {
            resetShortWindow();
            resetRolling30();
            _lastTimerMs = -1;
            return;
        }

        // Handle duplicate timestamps, time rollbacks (e.g. FIT seek), and gaps (> 2.5s)
        if (_lastTimerMs >= 0) {
            var dt = timerMs - _lastTimerMs;
            if (dt == 0) {
                return;
            }
            if (dt < 0 || dt > 2500) {
                resetShortWindow();
                resetRolling30();
            }
        }
        _lastTimerMs = timerMs;

        // Unified power validity check: reject null, negative, or > 2500W spikes; 0W is valid
        if (currentPower == null || currentPower < 0 || currentPower > MAX_VALID_POWER) {
            resetShortWindow();
            resetRolling30();
            return;
        }

        var p = currentPower;

        // 1s or 3s display power
        if (_windowSec == 1) {
            displayPower = p;
        } else {
            _buf3[_idx3] = p;
            _idx3 = (_idx3 + 1) % 3;
            if (_cnt3 < 3) {
                _cnt3 += 1;
            }
            var sum3 = 0;
            for (var i = 0; i < _cnt3; i += 1) {
                sum3 += _buf3[i];
            }
            displayPower = Math.round(sum3.toFloat() / _cnt3.toFloat()).toNumber();
        }

        // 30s rolling mean -> NP (only after full 30s window)
        if (_cnt30 == 30) {
            _sum30 -= _buf30[_idx30].toFloat();
        } else {
            _cnt30 += 1;
        }
        _buf30[_idx30] = p;
        _sum30 += p.toFloat();
        _idx30 = (_idx30 + 1) % 30;

        if (_cnt30 == 30) {
            var avg30 = (_sum30 / 30.0).toDouble();
            var p4 = avg30 * avg30 * avg30 * avg30;
            _npFourthSum += p4;
            _npSampleCount += 1;
            var mean4 = _npFourthSum / _npSampleCount.toDouble();
            normalizedPower = Math.round(Math.pow(mean4, 0.25d)).toNumber();
        }

        // Resolve zones with ~2% FTP hysteresis on current power
        if (displayPower != null && displayPower > 0 && _ftp != null) {
            currentZone = resolveZoneWithHysteresis(displayPower.toFloat(), currentZone);
        } else {
            currentZone = 0;
        }

        if (normalizedPower != null && normalizedPower > 0 && _ftp != null) {
            npZone = resolveZoneRaw(normalizedPower.toFloat());
        } else {
            npZone = 0;
        }
    }

    private function resolveZoneRaw(watts as Float) as Number {
        if (_ftp == null || _ftp <= 0.0 || watts <= 0.0) {
            return 0;
        }
        var ratio = watts / (_ftp as Float);
        if (ratio <= 0.55) { return 1; }
        if (ratio <= 0.75) { return 2; }
        if (ratio <= 0.90) { return 3; }
        if (ratio <= 1.05) { return 4; }
        if (ratio <= 1.20) { return 5; }
        if (ratio <= 1.50) { return 6; }
        return 7;
    }

    private function resolveZoneWithHysteresis(watts as Float, prevZone as Number) as Number {
        var raw = resolveZoneRaw(watts);
        if (prevZone == 0 || raw == prevZone || _ftp == null) {
            return raw;
        }
        var bounds = [0.0, 0.55, 0.75, 0.90, 1.05, 1.20, 1.50];
        var ratio = watts / (_ftp as Float);
        var hyst = 0.02;
        if (raw > prevZone && prevZone >= 1 && prevZone <= 6) {
            if (ratio < bounds[prevZone] + hyst) {
                return prevZone;
            }
        } else if (raw < prevZone && prevZone >= 2 && prevZone <= 7) {
            if (ratio > bounds[prevZone - 1] - hyst) {
                return prevZone;
            }
        }
        return raw;
    }
}
```

## `source/WPrimeEngine.mc`

```monkeyc
import Toybox.Lang;
import Toybox.Math;

// WPrimeEngine: Standard differential W'bal model (Skiba / Froncioni-Clarke differential form).
// - P > CP: linear expenditure  B_new = max(0, B_old - (P - CP) * dt)
// - P == CP: balance remains strictly unchanged (zero false recovery)
// - P < CP: exponential recovery B_new = Wmax - (Wmax - B_old) * exp(-(CP - P) * dt / Wmax)
class WPrimeEngine {
    private const MAX_VALID_POWER = 2500;

    private var _cp as Float? = null;
    private var _wPrimeMax as Float? = null;
    private var _wBal as Float = 0.0;
    private var _lastTimerMs as Number = -1;
    private var _initialized as Boolean = false;

    public var percent as Number? = null;
    public var isLowReserve as Boolean = false; // W4 state: <=20% trigger, >=25% release

    function initialize(cp as Number?, wPrimeJoules as Number?) {
        setConfig(cp, wPrimeJoules);
    }

    function setConfig(cp as Number?, wPrimeJoules as Number?) as Void {
        if (cp != null && cp > 0 && wPrimeJoules != null && wPrimeJoules > 0) {
            var newMax = wPrimeJoules.toFloat();
            if (!_initialized || _wPrimeMax == null || (_wPrimeMax as Float) <= 0.0) {
                _wBal = newMax;
                _initialized = true;
            } else {
                // Preserve percentage reserve proportionally when W' capacity is updated mid-ride
                var ratio = _wBal / (_wPrimeMax as Float);
                if (ratio < 0.0) { ratio = 0.0; }
                if (ratio > 1.0) { ratio = 1.0; }
                _wBal = newMax * ratio;
            }
            _cp = cp.toFloat();
            _wPrimeMax = newMax;
            syncOutputs();
        } else {
            _cp = null;
            _wPrimeMax = null;
            _initialized = false;
            percent = null;
            isLowReserve = false;
        }
    }

    function reset() as Void {
        _lastTimerMs = -1;
        isLowReserve = false;
        if (_cp != null && _wPrimeMax != null) {
            _wBal = _wPrimeMax as Float;
            _initialized = true;
            syncOutputs();
        } else {
            _wBal = 0.0;
            _initialized = false;
            percent = null;
        }
    }

    function update(instantPower as Number?, timerMs as Number?, isRecording as Boolean) as Void {
        if (_cp == null || _wPrimeMax == null || !_initialized) {
            percent = null;
            isLowReserve = false;
            return;
        }
        if (!isRecording || timerMs == null) {
            _lastTimerMs = -1;
            return;
        }
        if (_lastTimerMs < 0) {
            _lastTimerMs = timerMs;
            syncOutputs();
            return;
        }

        var dtMs = timerMs - _lastTimerMs;
        if (dtMs == 0) {
            return;
        }
        _lastTimerMs = timerMs;

        // Ignore time rollbacks, long gaps, or invalid power spikes; never grant free recovery on missing power
        if (dtMs < 0 || dtMs > 5000 || instantPower == null || instantPower < 0 || instantPower > MAX_VALID_POWER) {
            return;
        }

        var dt = dtMs.toFloat() / 1000.0;
        var p = instantPower.toFloat();
        var cp = _cp as Float;
        var wMax = _wPrimeMax as Float;

        if (p > cp) {
            _wBal -= (p - cp) * dt;
            if (_wBal < 0.0) {
                _wBal = 0.0;
            }
        } else if (p < cp) {
            // Standard differential recovery only strictly below CP
            var dcp = cp - p;
            var factor = Math.pow(2.7182818, -(dcp * dt) / wMax).toFloat();
            _wBal = wMax - ((wMax - _wBal) * factor);
        }
        // When p == cp, _wBal stays strictly unchanged

        if (_wBal > wMax) {
            _wBal = wMax;
        }
        syncOutputs();
    }

    private function syncOutputs() as Void {
        if (_wPrimeMax == null || _wPrimeMax <= 0.0) {
            percent = null;
            isLowReserve = false;
            return;
        }
        var pct = Math.round((_wBal / (_wPrimeMax as Float)) * 100.0).toNumber();
        if (pct < 0) { pct = 0; }
        if (pct > 100) { pct = 100; }
        percent = pct;

        // W4 hysteresis: trigger <= 20%, release >= 25%
        if (!isLowReserve && pct <= 20) {
            isLowReserve = true;
        } else if (isLowReserve && pct >= 25) {
            isLowReserve = false;
        }
    }
}
```

## `source/GradeEngine.mc`

```monkeyc
import Toybox.Lang;
import Toybox.Math;

// GradeEngine: Distance-thinned 40m window grade estimator & Dynamic Grade Slash angle mapper.
// Distance-thinned sampling (>= 2m per slot across 40 slots = >= 80m history) guarantees
// continuous grade readout even during very slow steep climbs (5.4 - 6.3 km/h).
class GradeEngine {
    private const BUF_SIZE = 40;
    private const MIN_SAMPLE_STEP_M = 2.0;
    private const WINDOW_M = 40.0;
    private const MIN_SPEED_MPS = 1.5;    // ~5.4 km/h
    private const MAX_STEP_DIST_M = 150.0;
    private const MAX_STEP_ALT_M = 12.0;  // Reject barometer calibration / FIT seek jumps
    private const MAX_GAP_MS = 10000;     // Reset after >10s pause to avoid barometer drift
    private const MAX_VALID_GRADE = 25.0;
    private const MAX_SLOPE_PCT = 12.0;
    private const MAX_VISUAL_DEG = 32.0;

    private var _distBuf as Array<Float> = new Array<Float>[BUF_SIZE];
    private var _altBuf as Array<Float> = new Array<Float>[BUF_SIZE];
    private var _idx as Number = 0;
    private var _cnt as Number = 0;
    private var _lastSampledDist as Float? = null;
    private var _lastDist as Float? = null;
    private var _lastAlt as Float? = null;
    private var _lastTimerMs as Number = -1;
    private var _smoothedGrade as Float? = null;

    public var gradePercent as Float? = null;
    public var slashAngleDeg as Float = 0.0;

    function reset() as Void {
        _idx = 0;
        _cnt = 0;
        _lastSampledDist = null;
        _lastDist = null;
        _lastAlt = null;
        _lastTimerMs = -1;
        _smoothedGrade = null;
        gradePercent = null;
        slashAngleDeg = 0.0;
    }

    function update(altitudeM as Float?, distanceM as Float?, speedMps as Float?, timerMs as Number?, isRecording as Boolean) as Void {
        if (!isRecording || altitudeM == null || distanceM == null || speedMps == null) {
            gradePercent = null;
            return;
        }
        if (altitudeM != altitudeM || distanceM != distanceM || speedMps != speedMps) {
            gradePercent = null;
            return;
        }

        // Detect long pause (>10s) or time rollback
        if (timerMs != null) {
            if (_lastTimerMs >= 0) {
                var dt = timerMs - _lastTimerMs;
                if (dt < 0 || dt > MAX_GAP_MS) {
                    reset();
                }
            }
            _lastTimerMs = timerMs;
        }

        // Detect distance rollback, FIT seek, or sudden barometer calibration jump
        if (_lastDist != null && _lastAlt != null) {
            var dStep = distanceM - (_lastDist as Float);
            var aStep = (altitudeM - (_lastAlt as Float)).abs();
            if (dStep < 0.0 || dStep > MAX_STEP_DIST_M || aStep > MAX_STEP_ALT_M) {
                reset();
            }
        }
        _lastDist = distanceM;
        _lastAlt = altitudeM;

        if (speedMps < MIN_SPEED_MPS) {
            gradePercent = null;
            return;
        }

        // Distance-thinned buffer insertion: only append when moved >= 2.0 m so slow climbs keep >= 80m history
        if (_lastSampledDist == null || (distanceM - (_lastSampledDist as Float)) >= MIN_SAMPLE_STEP_M) {
            _distBuf[_idx] = distanceM;
            _altBuf[_idx] = altitudeM;
            _idx = (_idx + 1) % BUF_SIZE;
            if (_cnt < BUF_SIZE) {
                _cnt += 1;
            }
            _lastSampledDist = distanceM;
        }

        // Find the NEAREST sample that is at least WINDOW_M behind current distance
        var bestDist = 999999.0;
        var bestAlt = 0.0;
        var found = false;
        for (var i = 0; i < _cnt; i += 1) {
            var dDelta = distanceM - _distBuf[i];
            if (dDelta >= WINDOW_M && dDelta < bestDist) {
                bestDist = dDelta;
                bestAlt = _altBuf[i];
                found = true;
            }
        }

        if (found) {
            var rise = altitudeM - bestAlt;
            var runSq = (bestDist * bestDist) - (rise * rise);
            var run = (runSq > 1.0) ? Math.sqrt(runSq).toFloat() : bestDist;
            var raw = (rise / run) * 100.0;

            // Reject physically impossible spikes and clear stale grade rather than freezing
            if (raw.abs() > MAX_VALID_GRADE) {
                gradePercent = null;
                return;
            }

            if (_smoothedGrade == null) {
                _smoothedGrade = raw;
            } else {
                _smoothedGrade = ((_smoothedGrade as Float) * 0.65) + (raw * 0.35);
            }
            gradePercent = _smoothedGrade;

            var clamped = _smoothedGrade as Float;
            if (clamped > MAX_SLOPE_PCT) { clamped = MAX_SLOPE_PCT; }
            if (clamped < -MAX_SLOPE_PCT) { clamped = -MAX_SLOPE_PCT; }
            slashAngleDeg = (clamped / MAX_SLOPE_PCT) * MAX_VISUAL_DEG;
        } else {
            gradePercent = null;
        }
    }
}
```

## `source/LapEngine.mc`

```monkeyc
import Toybox.Lang;
import Toybox.Math;

// LapEngine: Tracks per-lap time, distance, average speed, and average power.
// Supports exact lap boundaries via fresh Activity.getActivityInfo() in markLap().
class LapEngine {
    private const MAX_VALID_POWER = 2500;
    private const MAX_VALID_SPEED_MPS = 42.0;

    private var _lapStartTimerMs as Number = 0;
    private var _lapStartDistM as Float? = 0.0;
    private var _lapPowerSum as Double = 0.0d;
    private var _lapPowerCount as Number = 0;
    private var _lapSpeedSumMps as Double = 0.0d;
    private var _lapSpeedCount as Number = 0;
    private var _lastTimerMs as Number = -1;

    private var _latestTimerMs as Number = 0;
    private var _latestDistM as Float? = null;

    public var lapTimeSec as Number = 0;
    public var lapDistanceKm as Float? = null;
    public var lapAvgSpeedKmh as Float? = null;
    public var lapAvgPower as Number? = null;

    function resetAll() as Void {
        _lapStartTimerMs = 0;
        _lapStartDistM = 0.0;
        _lapPowerSum = 0.0d;
        _lapPowerCount = 0;
        _lapSpeedSumMps = 0.0d;
        _lapSpeedCount = 0;
        _lastTimerMs = -1;
        _latestTimerMs = 0;
        _latestDistM = null;
        lapTimeSec = 0;
        lapDistanceKm = null;
        lapAvgSpeedKmh = null;
        lapAvgPower = null;
    }

    // Accepts fresh timerTime & elapsedDistance from Activity.getActivityInfo() at lap event
    function markLap(freshTimerMs as Number?, freshDistM as Float?) as Void {
        _lapStartTimerMs = (freshTimerMs != null) ? freshTimerMs : _latestTimerMs;
        if (freshDistM != null) {
            _lapStartDistM = freshDistM;
        } else {
            _lapStartDistM = _latestDistM;
        }
        _lapPowerSum = 0.0d;
        _lapPowerCount = 0;
        _lapSpeedSumMps = 0.0d;
        _lapSpeedCount = 0;
        _lastTimerMs = _lapStartTimerMs;
        lapTimeSec = 0;
        lapDistanceKm = (_lapStartDistM != null) ? 0.0 : null;
        lapAvgSpeedKmh = null;
        lapAvgPower = null;
    }

    function update(timerMs as Number?, elapsedDistM as Float?, currentSpeedMps as Float?, currentPower as Number?, isRecording as Boolean) as Void {
        if (timerMs != null) {
            // Handle time rollback cleanly (e.g. FIT seek or new activity)
            if (_lastTimerMs >= 0 && timerMs < _lastTimerMs) {
                if (timerMs < _lapStartTimerMs) {
                    _lapStartTimerMs = 0;
                    _lapStartDistM = (elapsedDistM != null) ? elapsedDistM : 0.0;
                    _lapPowerSum = 0.0d;
                    _lapPowerCount = 0;
                    _lapSpeedSumMps = 0.0d;
                    _lapSpeedCount = 0;
                }
                _lastTimerMs = timerMs;
            }
            _latestTimerMs = timerMs;
        }
        if (elapsedDistM != null) {
            _latestDistM = elapsedDistM;
            if (_lapStartDistM == null) {
                _lapStartDistM = elapsedDistM;
            }
        }

        var lapMs = _latestTimerMs - _lapStartTimerMs;
        if (lapMs < 0) { lapMs = 0; }
        lapTimeSec = lapMs / 1000;

        if (elapsedDistM != null && _lapStartDistM != null) {
            var lapDistM = elapsedDistM - (_lapStartDistM as Float);
            if (lapDistM < 0.0) { lapDistM = 0.0; }
            lapDistanceKm = lapDistM / 1000.0;
        } else {
            lapDistanceKm = null;
        }

        // Accumulate lap power and lap speed once per advancing recording tick
        if (isRecording && timerMs != null && timerMs > 0 && timerMs != _lastTimerMs) {
            _lastTimerMs = timerMs;
            if (currentPower != null && currentPower >= 0 && currentPower <= MAX_VALID_POWER) {
                _lapPowerSum += currentPower.toDouble();
                _lapPowerCount += 1;
            }
            if (currentSpeedMps != null && currentSpeedMps == currentSpeedMps &&
                currentSpeedMps >= 0.0 && currentSpeedMps <= MAX_VALID_SPEED_MPS) {
                _lapSpeedSumMps += currentSpeedMps.toDouble();
                _lapSpeedCount += 1;
            }
        }

        if (_lapPowerCount > 0) {
            lapAvgPower = Math.round(_lapPowerSum / _lapPowerCount.toDouble()).toNumber();
        } else {
            lapAvgPower = null;
        }

        if (_lapSpeedCount > 0) {
            lapAvgSpeedKmh = ((_lapSpeedSumMps / _lapSpeedCount.toDouble()) * 3.6d).toFloat();
        } else {
            lapAvgSpeedKmh = null;
        }
    }
}
```

## `source/VeloGlanceView.mc`

```monkeyc
import Toybox.Activity;
import Toybox.Application.Properties;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

// VeloGlanceView: Edge 540 Complex DataField (246 x 322 px)
// Features MacBook Pro notch clock, full-width D3 & P2 bars, layered Grade slash,
// zone-colored Power hero, inline NP/LP/W', animated HR/Cadence icons, and inline bottom bar.
class VeloGlanceView extends WatchUi.DataField {
    private var _powerEngine as PowerEngine;
    private var _wPrimeEngine as WPrimeEngine;
    private var _gradeEngine as GradeEngine;
    private var _lapEngine as LapEngine;

    // Resolved fonts (VectorFont when supported, otherwise largest native fonts)
    private var _fPower as Graphics.FontType = Graphics.FONT_NUMBER_THAI_HOT;
    private var _fSpeed as Graphics.FontType = Graphics.FONT_NUMBER_HOT;
    private var _fHrCad as Graphics.FontType = Graphics.FONT_NUMBER_MEDIUM;
    private var _fGrade as Graphics.FontType = Graphics.FONT_NUMBER_MILD;
    private var _fSubVal as Graphics.FontType = Graphics.FONT_NUMBER_MILD;
    private var _fSpdSub as Graphics.FontType = Graphics.FONT_MEDIUM;
    private var _fEdge as Graphics.FontType = Graphics.FONT_MEDIUM;
    private var _fLbl as Graphics.FontType = Graphics.FONT_SMALL;
    private var _fMicro as Graphics.FontType = Graphics.FONT_XTINY;
    private var _fUnitBold as Graphics.FontType = Graphics.FONT_MEDIUM;

    // Cached render state (populated in compute, read in onUpdate)
    private var _speedKmh as Float? = null;
    private var _avgSpeedKmh as Float? = null;
    private var _speedDeltaKmh as Float? = null;
    private var _showD3 as Boolean = false;
    private var _heartRate as Number? = null;
    private var _cadence as Number? = null;
    private var _distanceKm as Float? = null;
    private var _ascentM as Number? = null;
    private var _timerSec as Number = 0;

    // Clean per-second ride speed accumulator (guards against Garmin startup averageSpeed spikes)
    private var _rideSpeedSumMps as Double = 0.0d;
    private var _rideSpeedCount as Number = 0;
    private var _lastSpeedTimerMs as Number = -1;
    private var _heartPulse as Boolean = false;
    private var _crankStep as Number = 0; // 0..5 -> precomputed 60-deg crank arm offsets
    private const CRANK_DX = [6, 8, 4, -4, -8, -4];
    private const CRANK_DY = [-6, 0, 7, 7, 0, -7];

    // Cached canvas size, font heights & constant label widths (computed once in onLayout)
    private var _metricsCached as Boolean = false;
    private var _canvasW as Number = LayoutMetrics.CANVAS_W;
    private var _canvasH as Number = LayoutMetrics.CANVAS_H;
    private var _hPower as Number = 66;
    private var _hSpeed as Number = 44;
    private var _hHrCad as Number = 32;
    private var _hGrade as Number = 23;
    private var _hSubVal as Number = 18;
    private var _hSpdSub as Number = 18;
    private var _hEdge as Number = 18;
    private var _hLbl as Number = 12;
    private var _hMicro as Number = 11;
    private var _hUnitBold as Number = 18;
    private var _wUnitCol as Number = 16;
    private var _wLpMicro as Number = 14;
    private var _wAvgMicro as Number = 24;
    private var _wNpMicro as Number = 16;
    private var _wWPrimeMicro as Number = 14;
    private var _wSlashMicro as Number = 6;
    private var _wSlashEdge as Number = 8;

    function initialize() {
        DataField.initialize();
        _powerEngine = new PowerEngine(245, 3);
        _wPrimeEngine = new WPrimeEngine(245, 20000);
        _gradeEngine = new GradeEngine();
        _lapEngine = new LapEngine();
        initFonts();
        reloadSettings();
    }

    private function loadVec(faces as Array<String>, size as Number, fallback as Graphics.FontType) as Graphics.FontType {
        if (Graphics has :getVectorFont) {
            var vf = Graphics.getVectorFont({ :face => faces, :size => size });
            if (vf != null) {
                return vf;
            }
        }
        return fallback;
    }

    private function initFonts() as Void {
        var numFaces = [
            "Garmin_Roboto_Bold",
            "RobotoBold",
            "Roboto-Bold",
            "BionicBold",
            "RobotoCondensedBold",
            "DejaVuSans_Cd_SemiBold_WGL4",
            "Roboto-Medium"
        ];
        var txtFaces = [
            "DejaVuSans_Cd_SemiBold_WGL4",
            "Roboto-Medium",
            "RobotoRegular",
            "Garmin_Roboto_Bold"
        ];

        // Refined typographic hierarchy:
        // Power (66) > Speed (44) > HR/Cad (32) > Grade (23) > Secondary & Edge bars (18)
        _fPower    = loadVec(numFaces, 66, Graphics.FONT_NUMBER_THAI_HOT);
        _fSpeed    = loadVec(numFaces, 44, Graphics.FONT_NUMBER_HOT);
        _fHrCad    = loadVec(numFaces, 32, Graphics.FONT_NUMBER_MEDIUM);
        _fGrade    = loadVec(numFaces, 23, Graphics.FONT_NUMBER_MILD);
        _fSubVal   = loadVec(numFaces, 18, Graphics.FONT_MEDIUM);
        _fSpdSub   = loadVec(numFaces, 18, Graphics.FONT_MEDIUM);
        _fEdge     = loadVec(txtFaces, 18, Graphics.FONT_MEDIUM);
        _fLbl      = loadVec(txtFaces, 12, Graphics.FONT_SMALL);
        _fMicro    = loadVec(txtFaces, 11, Graphics.FONT_XTINY);
        _fUnitBold = loadVec(numFaces, 18, Graphics.FONT_MEDIUM);
    }

    function reloadSettings() as Void {
        var ftp = Properties.getValue("fallbackFtp") as Number?;
        var cp = Properties.getValue("criticalPower") as Number?;
        var wPrime = Properties.getValue("wPrimeJoules") as Number?;
        var win = Properties.getValue("powerWindow") as Number?;
        if (ftp == null || ftp <= 0) { ftp = 245; }
        // Respect explicit 0 in CP or W' to let users disable W'bal estimation
        var cpOpt = (cp != null && cp > 0) ? cp : null;
        var wpOpt = (wPrime != null && wPrime > 0) ? wPrime : null;
        _powerEngine.setConfig(ftp, (win != null) ? win : 3);
        _wPrimeEngine.setConfig(cpOpt, wpOpt);
    }

    function onLayout(dc as Graphics.Dc) as Void {
        cacheMetrics(dc);
    }

    private function cacheMetrics(dc as Graphics.Dc) as Void {
        _canvasW = dc.getWidth();
        _canvasH = dc.getHeight();
        _hPower    = dc.getFontHeight(_fPower);
        _hSpeed    = dc.getFontHeight(_fSpeed);
        _hHrCad    = dc.getFontHeight(_fHrCad);
        _hGrade    = dc.getFontHeight(_fGrade);
        _hSubVal   = dc.getFontHeight(_fSubVal);
        _hSpdSub   = dc.getFontHeight(_fSpdSub);
        _hEdge     = dc.getFontHeight(_fEdge);
        _hLbl      = dc.getFontHeight(_fLbl);
        _hMicro    = dc.getFontHeight(_fMicro);
        _hUnitBold = dc.getFontHeight(_fUnitBold);

        var kmW = dc.getTextWidthInPixels("km", _fMicro);
        var hW  = dc.getTextWidthInPixels("/h", _fMicro);
        _wUnitCol     = (kmW > hW) ? kmW : hW;
        _wLpMicro     = dc.getTextWidthInPixels("LP", _fMicro);
        _wAvgMicro    = dc.getTextWidthInPixels("AVG", _fMicro);
        _wNpMicro     = dc.getTextWidthInPixels("NP", _fMicro);
        _wWPrimeMicro = dc.getTextWidthInPixels("W'", _fMicro);
        _wSlashMicro  = dc.getTextWidthInPixels("/", _fMicro);
        _wSlashEdge   = dc.getTextWidthInPixels("/", _fEdge);
        _metricsCached = true;
    }

    function onTimerLap() as Void {
        var info = Activity.getActivityInfo();
        var tMs = (info != null) ? info.timerTime : null;
        var distM = (info != null) ? info.elapsedDistance : null;
        _lapEngine.markLap(tMs, distM);
    }

    function onTimerReset() as Void {
        _powerEngine.resetAll();
        _wPrimeEngine.reset();
        _lapEngine.resetAll();
        _gradeEngine.reset();
        _rideSpeedSumMps = 0.0d;
        _rideSpeedCount = 0;
        _lastSpeedTimerMs = -1;
        _avgSpeedKmh = null;
    }

    private function isValidSpeedMps(spd as Float?) as Boolean {
        if (spd == null) { return false; }
        // Reject NaN, negative, or physically impossible cycling speeds (> 42 m/s = 151.2 km/h)
        return (spd == spd) && (spd >= 0.0) && (spd <= 42.0);
    }

    function compute(info as Activity.Info) as Void {
        var timerState = info.timerState;
        var isRecording = (timerState == Activity.TIMER_STATE_ON);
        var timerMs = info.timerTime;
        _timerSec = (timerMs != null) ? (timerMs / 1000) : 0;

        if (timerMs != null && (timerMs == 0 || (_lastSpeedTimerMs >= 0 && timerMs < _lastSpeedTimerMs))) {
            _rideSpeedSumMps = 0.0d;
            _rideSpeedCount = 0;
            _lastSpeedTimerMs = -1;
        }

        _powerEngine.update(info.currentPower, timerMs, isRecording);
        _wPrimeEngine.update(info.currentPower, timerMs, isRecording);
        _gradeEngine.update(info.altitude, info.elapsedDistance, info.currentSpeed, timerMs, isRecording);
        _lapEngine.update(timerMs, info.elapsedDistance, info.currentSpeed, info.currentPower, isRecording);

        // Speed & spike-proof Ride AVG Speed (integrated directly from valid currentSpeed samples,
        // avoiding Garmin's elapsedDistance/timerTime spikes during start or FIT playback)
        var curSpd = info.currentSpeed;
        var validCur = isValidSpeedMps(curSpd);
        _speedKmh = validCur ? ((curSpd as Float) * 3.6) : null;

        if (isRecording && timerMs != null && timerMs > 0 && timerMs != _lastSpeedTimerMs && validCur) {
            _lastSpeedTimerMs = timerMs;
            _rideSpeedSumMps += (curSpd as Float).toDouble();
            _rideSpeedCount += 1;
        }

        if (_rideSpeedCount > 0) {
            _avgSpeedKmh = ((_rideSpeedSumMps / _rideSpeedCount.toDouble()) * 3.6d).toFloat();
        } else {
            _avgSpeedKmh = null;
        }

        if (isRecording && timerMs != null && timerMs >= LayoutMetrics.D3_MIN_TIMER_MS &&
            _speedKmh != null && _avgSpeedKmh != null) {
            _speedDeltaKmh = (_speedKmh as Float) - (_avgSpeedKmh as Float);
            _showD3 = true;
        } else {
            _speedDeltaKmh = null;
            _showD3 = false;
        }

        _heartRate = info.currentHeartRate;
        if (_heartRate != null && (_heartRate as Number) > 0) {
            _heartPulse = !_heartPulse;
        } else {
            _heartPulse = false;
        }
        _cadence = info.currentCadence;
        if (_cadence != null && (_cadence as Number) > 0) {
            _crankStep = (_crankStep + 1) % 6;
        }
        var dist = info.elapsedDistance;
        var asc = info.totalAscent;
        _distanceKm = (dist != null) ? (dist / 1000.0) : null;
        _ascentM = (asc != null) ? asc.toNumber() : null;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        if (!_metricsCached) {
            cacheMetrics(dc);
        }
        var isNight = (getBackgroundColor() == Graphics.COLOR_BLACK);
        var bg = isNight ? LayoutMetrics.NIGHT_BG : LayoutMetrics.DAY_BG;
        var barBg = isNight ? LayoutMetrics.NIGHT_BAR_BG : LayoutMetrics.DAY_BAR_BG;
        var fg = isNight ? LayoutMetrics.NIGHT_FG : LayoutMetrics.DAY_FG;
        var muted = isNight ? LayoutMetrics.NIGHT_MUTED : LayoutMetrics.DAY_MUTED;
        var notchBg = isNight ? LayoutMetrics.NIGHT_NOTCH_BG : LayoutMetrics.DAY_NOTCH_BG;
        var notchFg = isNight ? LayoutMetrics.NIGHT_NOTCH_FG : LayoutMetrics.DAY_NOTCH_FG;
        var heartCol = isNight ? LayoutMetrics.NIGHT_HEART : LayoutMetrics.DAY_HEART;
        var slashCol = isNight ? LayoutMetrics.NIGHT_SLASH : LayoutMetrics.DAY_SLASH;
        var track = isNight ? LayoutMetrics.NIGHT_TRACK : LayoutMetrics.DAY_TRACK;

        dc.setColor(fg, bg);
        dc.clear();

        // Compact split-screen fallback when placed in a non-full-screen data field (< 260 px tall)
        if (_canvasH < 260) {
            drawCompactLayout(dc, fg, muted, track);
            return;
        }

        drawTopTimeBar(dc, fg, barBg, notchBg, notchFg);
        drawD3PaceBar(dc, fg, track);
        drawSpeedAndGrade(dc, fg, muted, slashCol, track);
        drawP2PowerZoneBar(dc, fg, track);
        drawPowerBlock(dc, fg, muted);
        drawHrAndCadence(dc, fg, muted, heartCol);
        drawBottomDistanceBar(dc, fg, muted);
    }

    // Compact layout for split-screen data fields (e.g. 246x160 dual field on Edge 540)
    private function drawCompactLayout(dc as Graphics.Dc, fg as Number, muted as Number, track as Number) as Void {
        var cx = _canvasW / 2;
        var margin = 8;
        var usableW = _canvasW - (margin * 2);
        var segGap = 2;
        var segW = (usableW - (segGap * 6)) / 7;
        if (segW < 4) { segW = 4; }

        // Mini P2 7-segment bar across top
        var curZ = _powerEngine.currentZone;
        var barBaseY = 18;
        for (var i = 0; i < LayoutMetrics.P2_SEG_COUNT; i += 1) {
            var sx = margin + i * (segW + segGap);
            var active = (curZ == (i + 1));
            var sh = active ? 11 : 4;
            dc.setColor(active ? LayoutMetrics.ZONE_COLORS[i] : track, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(sx, barBaseY - sh, segW, sh);
        }

        // Primary zone-colored Power centered
        var pStr = (_powerEngine.displayPower != null) ? (_powerEngine.displayPower as Number).format("%d") : "--";
        var powerCol = (curZ >= 1 && curZ <= LayoutMetrics.P2_SEG_COUNT) ? LayoutMetrics.ZONE_COLORS[curZ - 1] : fg;
        var pFont = (_canvasH >= 130) ? _fSpeed : _fHrCad;
        var pH = dc.getFontHeight(pFont);
        var pY = ((_canvasH - pH) / 2) - 4;
        if (pY < 22) { pY = 22; }
        dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, pY, pFont, pStr + " W", Graphics.TEXT_JUSTIFY_CENTER);

        // Secondary compact footer: Speed | HR | W' (if height allows)
        if (_canvasH >= 110) {
            var spdStr = (_speedKmh != null) ? ((_speedKmh as Float).format("%.1f") + "km/h") : "--";
            var hrStr = (_heartRate != null) ? ((_heartRate as Number).format("%d") + "bpm") : "--";
            var wStr = (_wPrimeEngine.percent != null) ? ("W'" + (_wPrimeEngine.percent as Number).format("%d") + "%") : "";
            var footer = spdStr + " / " + hrStr + ((wStr.length() > 0) ? (" / " + wStr) : "");
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, _canvasH - _hEdge - 4, _fEdge, footer, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    private function formatDuration(sec as Number, forceHours as Boolean) as String {
        var h = sec / 3600;
        var m = (sec % 3600) / 60;
        var s = sec % 60;
        if (forceHours || h > 0) {
            return h.format("%d") + ":" + m.format("%02d") + ":" + s.format("%02d");
        }
        return m.format("%d") + ":" + s.format("%02d");
    }

    // Top bar: Light-gray status strip + MacBook Pro black notch with 12h/24h Clock
    private function drawTopTimeBar(dc as Graphics.Dc, fg as Number, barBg as Number, notchBg as Number, notchFg as Number) as Void {
        var clock = System.getClockTime();
        var hr = clock.hour;
        if (!System.getDeviceSettings().is24Hour) {
            hr = hr % 12;
            if (hr == 0) { hr = 12; }
        }
        var clockStr = hr.format("%02d") + ":" + clock.min.format("%02d");
        var rideStr = formatDuration(_timerSec, true);
        var lapStr = formatDuration(_lapEngine.lapTimeSec, false);

        var barH = _hEdge + 1;

        // Subtle gray top status bar background
        dc.setColor(barBg, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, 0, LayoutMetrics.CANVAS_W, barH);

        // Fixed-width top-attached notch (64 px wide, generous room for 12:34:56 rides)
        var notchW = 64;
        var notchH = barH;
        var notchX = LayoutMetrics.CENTER_X - (notchW / 2);
        dc.setColor(notchBg, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(notchX, -8, notchW, notchH + 8, 7);

        // White clock centered inside the notch
        dc.setColor(notchFg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(LayoutMetrics.CENTER_X, -1, _fEdge, clockStr, Graphics.TEXT_JUSTIFY_CENTER);

        // Ride Time (left) & Lap Time (right)
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(LayoutMetrics.MARGIN_X, 0, _fEdge, rideStr, Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(LayoutMetrics.BAR_RIGHT, 0, _fEdge, lapStr, Graphics.TEXT_JUSTIFY_RIGHT);
    }

    private function drawD3PaceBar(dc as Graphics.Dc, fg as Number, track as Number) as Void {
        var y = LayoutMetrics.D3_Y;
        var h = LayoutMetrics.D3_H;
        dc.setColor(track, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(LayoutMetrics.MARGIN_X, y, LayoutMetrics.BAR_W, h);

        // Center zero marker (2 x 11 px)
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(LayoutMetrics.CENTER_X - 1, y - 3, LayoutMetrics.D3_CENTER_W, LayoutMetrics.D3_CAP_H);

        if (_showD3 && _speedDeltaKmh != null) {
            var delta = _speedDeltaKmh as Float;
            if (delta.abs() >= LayoutMetrics.D3_NEUTRAL_KMH) {
                var clamped = delta;
                if (clamped > LayoutMetrics.D3_RANGE_KMH) { clamped = LayoutMetrics.D3_RANGE_KMH; }
                if (clamped < -LayoutMetrics.D3_RANGE_KMH) { clamped = -LayoutMetrics.D3_RANGE_KMH; }
                var px = Math.round((clamped.abs() / LayoutMetrics.D3_RANGE_KMH) * LayoutMetrics.D3_HALF_W).toNumber();
                if (clamped < 0) {
                    var startX = LayoutMetrics.CENTER_X - 1 - px;
                    dc.fillRectangle(startX, y, px, h);
                    dc.fillRectangle(startX, y - 3, LayoutMetrics.D3_CAP_W, LayoutMetrics.D3_CAP_H);
                } else {
                    dc.fillRectangle(LayoutMetrics.CENTER_X + 1, y, px, h);
                    dc.fillRectangle(LayoutMetrics.CENTER_X + 1 + px - LayoutMetrics.D3_CAP_W, y - 3, LayoutMetrics.D3_CAP_W, LayoutMetrics.D3_CAP_H);
                }
            }
        }
    }

    // Left: Grade zone (x=9..72) | Hairline divider (x=84) | Right: Speed zone (x=92..237) with lowercase km /h
    private function drawSpeedAndGrade(dc as Graphics.Dc, fg as Number, muted as Number, slashCol as Number, track as Number) as Void {
        // 1. Left Layered Grade Module (strictly contained in x=9..72, center gx=41, gy=78)
        var gx = 41;
        var gy = 78;

        // Always include explicit "+" or "-" sign so width never jitters across 0.0%
        var gStr = "+--%";
        if (_gradeEngine.gradePercent != null) {
            var gv = _gradeEngine.gradePercent as Float;
            var sign = (gv < 0.0) ? "-" : "+";
            var mag = gv.abs();
            gStr = (mag >= 10.0) ? (sign + Math.round(mag).toNumber().format("%d") + "%") : (sign + mag.format("%.1f") + "%");
        }

        // Background layer: bold extended slope slash strictly within x=11..71
        if (_gradeEngine.gradePercent != null) {
            var rad = Math.toRadians(-_gradeEngine.slashAngleDeg);
            var halfLen = 30.0;
            var dx = Math.round(Math.cos(rad) * halfLen).toNumber();
            var dy = Math.round(Math.sin(rad) * halfLen).toNumber();
            dc.setPenWidth(10);
            dc.setColor(slashCol, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(gx - dx, gy - dy, gx + dx, gy + dy);
            dc.setPenWidth(1);
        } else {
            dc.setPenWidth(8);
            dc.setColor(slashCol, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(gx - 26, gy, gx + 26, gy);
            dc.setPenWidth(1);
        }

        // Foreground layer: always-signed 23px grade text anchored inside MARGIN_X = 9
        dc.setColor((_gradeEngine.gradePercent != null) ? fg : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(LayoutMetrics.MARGIN_X, gy - (_hGrade / 2), _fGrade, gStr, Graphics.TEXT_JUSTIFY_LEFT);

        // Quiet 1px vertical separator at x = 84 to cleanly split Grade and Speed modules
        dc.setColor(track, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(84, 44, 1, 68);

        // 2. Right Speed Module: strictly within x=92..237 (center spdCx = 166)
        var spdCx = 166;
        var spdStr = (_speedKmh != null) ? (_speedKmh as Float).format("%.1f") : "--.-";
        var spdY = 39;
        var spdW = dc.getTextWidthInPixels(spdStr, _fSpeed);
        var spdGap = 5;
        var spdTotalW = spdW + spdGap + _wUnitCol;
        var spdStartX = spdCx - (spdTotalW / 2);

        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(spdStartX, spdY, _fSpeed, spdStr, Graphics.TEXT_JUSTIFY_LEFT);

        // Stacked 2-line lowercase unit: "km" over "/h"
        var unitX = spdStartX + spdW + spdGap;
        var unitBotY = spdY + _hSpeed - _hMicro - 5;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(unitX, unitBotY - _hMicro + 2, _fMicro, "km", Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(unitX, unitBotY, _fMicro, "/h", Graphics.TEXT_JUSTIFY_LEFT);

        // Centered below Speed: airy 18px LP 25.8 / AVG 20.1
        var rowY = 92;
        var lblY = rowY + _hSpdSub - _hMicro - 2;
        var lapStr = (_lapEngine.lapAvgSpeedKmh != null) ? (_lapEngine.lapAvgSpeedKmh as Float).format("%.1f") : "--.-";
        var avgStr = (_avgSpeedKmh != null) ? (_avgSpeedKmh as Float).format("%.1f") : "--.-";

        var lapValW = dc.getTextWidthInPixels(lapStr, _fSpdSub);
        var avgValW = dc.getTextWidthInPixels(avgStr, _fSpdSub);

        var rowTotalW = _wLpMicro + 3 + lapValW + 6 + _wSlashMicro + 6 + _wAvgMicro + 3 + avgValW;
        var rx = spdCx - (rowTotalW / 2);

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY, _fMicro, "LP", Graphics.TEXT_JUSTIFY_LEFT);
        rx += _wLpMicro + 3;

        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, rowY, _fSpdSub, lapStr, Graphics.TEXT_JUSTIFY_LEFT);
        rx += lapValW + 6;

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY, _fMicro, "/", Graphics.TEXT_JUSTIFY_LEFT);
        rx += _wSlashMicro + 6;

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY, _fMicro, "AVG", Graphics.TEXT_JUSTIFY_LEFT);
        rx += _wAvgMicro + 3;

        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, rowY, _fSpdSub, avgStr, Graphics.TEXT_JUSTIFY_LEFT);
    }

    private function drawP2PowerZoneBar(dc as Graphics.Dc, fg as Number, track as Number) as Void {
        var curZ = _powerEngine.currentZone;
        var npZ = _powerEngine.npZone;

        for (var i = 0; i < LayoutMetrics.P2_SEG_COUNT; i += 1) {
            var segX = LayoutMetrics.MARGIN_X + i * (LayoutMetrics.P2_SEG_W + LayoutMetrics.P2_SEG_GAP);
            var isActive = (curZ == (i + 1));
            var h = isActive ? LayoutMetrics.P2_ACTIVE_H : LayoutMetrics.P2_INACTIVE_H;
            var y = LayoutMetrics.P2_BASE_Y - h;
            dc.setColor(isActive ? LayoutMetrics.ZONE_COLORS[i] : track, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(segX, y, LayoutMetrics.P2_SEG_W, h);

            if (npZ == (i + 1)) {
                var cx = segX + (LayoutMetrics.P2_SEG_W / 2);
                var ty = LayoutMetrics.P2_BASE_Y + 2;
                dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
                dc.fillPolygon([[cx, ty], [cx - 5, ty + 6], [cx + 5, ty + 6]]);
            }
        }
    }

    // Power hero (colored by active P2 zone) + centered inline NP / LP / W'
    private function drawPowerBlock(dc as Graphics.Dc, fg as Number, muted as Number) as Void {
        var pStr = (_powerEngine.displayPower != null) ? (_powerEngine.displayPower as Number).format("%d") : "--";
        var curZ = _powerEngine.currentZone;
        var powerCol = (curZ >= 1 && curZ <= LayoutMetrics.P2_SEG_COUNT) ? LayoutMetrics.ZONE_COLORS[curZ - 1] : fg;

        var pTopY = 146;
        // Strictly centered on screen x = 123; FIXED "3s/1s + W" at x = 212 clears even 4-digit power
        dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(LayoutMetrics.CENTER_X, pTopY, _fPower, pStr, Graphics.TEXT_JUSTIFY_CENTER);

        // FIXED right baseline-aligned "W" + dynamic window label ("3s" or "1s") at x = 212
        var unitX = 212;
        var wY = pTopY + _hPower - _hUnitBold - 8;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(unitX, wY - _hLbl + 1, _fLbl, _powerEngine.windowLabel, Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(unitX, wY, _fUnitBold, "W", Graphics.TEXT_JUSTIFY_LEFT);

        // Secondary row: Centered inline format NP 300 / LP 270 / W' 100% (18px values + 11px labels)
        var subY = 213;
        var lblY = subY + _hSubVal - _hMicro - 2;

        var npValStr = (_powerEngine.normalizedPower != null) ? (_powerEngine.normalizedPower as Number).format("%d") : "--";
        var lpValStr = (_lapEngine.lapAvgPower != null) ? (_lapEngine.lapAvgPower as Number).format("%d") : "--";
        var wValStr  = (_wPrimeEngine.percent != null) ? ((_wPrimeEngine.percent as Number).format("%d") + "%") : "--";

        var npValW = dc.getTextWidthInPixels(npValStr, _fSubVal);
        var lpValW = dc.getTextWidthInPixels(lpValStr, _fSubVal);
        var wValW  = dc.getTextWidthInPixels(wValStr, _fSubVal);
        var wPad   = _wPrimeEngine.isLowReserve ? 3 : 0;

        var lblGap = 2;
        var sepGap = 4;
        var totalW = _wNpMicro + lblGap + npValW + sepGap + _wSlashMicro + sepGap + _wLpMicro + lblGap + lpValW + sepGap + _wSlashMicro + sepGap + (wPad * 2) + _wWPrimeMicro + lblGap + wValW;
        var cx = LayoutMetrics.CENTER_X - (totalW / 2);

        // NP 300
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, lblY, _fMicro, "NP", Graphics.TEXT_JUSTIFY_LEFT);
        cx += _wNpMicro + lblGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, _fSubVal, npValStr, Graphics.TEXT_JUSTIFY_LEFT);
        cx += npValW + sepGap;

        // /
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, lblY, _fMicro, "/", Graphics.TEXT_JUSTIFY_LEFT);
        cx += _wSlashMicro + sepGap;

        // LP 270
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, lblY, _fMicro, "LP", Graphics.TEXT_JUSTIFY_LEFT);
        cx += _wLpMicro + lblGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, _fSubVal, lpValStr, Graphics.TEXT_JUSTIFY_LEFT);
        cx += lpValW + sepGap;

        // /
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, lblY, _fMicro, "/", Graphics.TEXT_JUSTIFY_LEFT);
        cx += _wSlashMicro + sepGap;

        // W' 100% (with W4 red highlight box when low reserve)
        if (_wPrimeEngine.isLowReserve) {
            var badgeW = _wWPrimeMicro + lblGap + wValW + (wPad * 2);
            dc.setColor(LayoutMetrics.W4_BG, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(cx, subY - 1, badgeW, _hSubVal + 2, 2);
            dc.setColor(LayoutMetrics.W4_FG, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx + wPad, lblY, _fMicro, "W'", Graphics.TEXT_JUSTIFY_LEFT);
            dc.drawText(cx + wPad + _wWPrimeMicro + lblGap, subY, _fSubVal, wValStr, Graphics.TEXT_JUSTIFY_LEFT);
        } else {
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, lblY, _fMicro, "W'", Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx + _wWPrimeMicro + lblGap, subY, _fSubVal, wValStr, Graphics.TEXT_JUSTIFY_LEFT);
        }
    }

    private function drawHeartIcon(dc as Graphics.Dc, cx as Number, cy as Number, col as Number, expanded as Boolean) as Void {
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        if (expanded) {
            dc.fillCircle(cx - 4, cy - 2, 5);
            dc.fillCircle(cx + 4, cy - 2, 5);
            dc.fillPolygon([[cx - 9, cy - 1], [cx + 9, cy - 1], [cx, cy + 8]]);
        } else {
            dc.fillCircle(cx - 4, cy - 2, 4);
            dc.fillCircle(cx + 4, cy - 2, 4);
            dc.fillPolygon([[cx - 8, cy - 1], [cx + 8, cy - 1], [cx, cy + 7]]);
        }
    }

    private function drawCrankIcon(dc as Graphics.Dc, cx as Number, cy as Number, col as Number, step as Number) as Void {
        var endX = cx + CRANK_DX[step];
        var endY = cy + CRANK_DY[step];

        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawCircle(cx, cy, 6);
        dc.fillCircle(cx, cy, 2);
        // Rotating crank arm + always-horizontal pedal bar at the tip
        dc.drawLine(cx, cy, endX, endY);
        dc.drawLine(endX - 3, endY, endX + 3, endY);
        dc.setPenWidth(1);
    }

    private function drawHrAndCadence(dc as Graphics.Dc, fg as Number, muted as Number, heartCol as Number) as Void {
        // HC2: Semantic icons (pulsing red Heart + rotating Crank) + 32px HR/Cadence
        var hrActive = (_heartRate != null && (_heartRate as Number) > 0);
        var hrStr = (_heartRate != null) ? (_heartRate as Number).format("%d") : "--";
        var cadStr = (_cadence != null) ? (_cadence as Number).format("%d") : "--";
        var numY = 247;
        var iconCy = numY + (_hHrCad / 2) - 1;

        // Left: FIXED Pulsing Red Heart at x = 18, HR LEFT-aligned at x = 34
        var heartCx = 18;
        drawHeartIcon(dc, heartCx, iconCy, hrActive ? heartCol : muted, hrActive && _heartPulse);
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(34, numY, _fHrCad, hrStr, Graphics.TEXT_JUSTIFY_LEFT);

        // Right: FIXED Rotating Crank at x = 148, Cadence LEFT-aligned at x = 166 (zero icon jitter)
        var crankCx = 148;
        drawCrankIcon(dc, crankCx, iconCy, muted, _crankStep);
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(166, numY, _fHrCad, cadStr, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Bottom bar: Transparent background, centered inline format: 2.6km/▲549m/2.0km
    private function drawBottomDistanceBar(dc as Graphics.Dc, fg as Number, muted as Number) as Void {
        var distStr = (_distanceKm != null) ? ((_distanceKm as Float).format("%.1f") + "km") : "--km";
        var ascStr = (_ascentM != null) ? ((_ascentM as Number).format("%d") + "m") : "--m";
        var lapDistStr = (_lapEngine.lapDistanceKm != null) ? ((_lapEngine.lapDistanceKm as Float).format("%.1f") + "km") : "--km";

        var y = LayoutMetrics.CANVAS_H - LayoutMetrics.MARGIN_Y - _hEdge;
        var distW = dc.getTextWidthInPixels(distStr, _fEdge);
        var ascW = dc.getTextWidthInPixels(ascStr, _fEdge);
        var lapW = dc.getTextWidthInPixels(lapDistStr, _fEdge);
        var triW = 8;
        var triGap = 2;

        var totalW = distW + _wSlashEdge + triW + triGap + ascW + _wSlashEdge + lapW;
        var x = LayoutMetrics.CENTER_X - (totalW / 2);

        // 2.6km
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, _fEdge, distStr, Graphics.TEXT_JUSTIFY_LEFT);
        x += distW;

        // /
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, _fEdge, "/", Graphics.TEXT_JUSTIFY_LEFT);
        x += _wSlashEdge;

        // Crisp vector ▲ triangle (guaranteed on all WW & APAC firmwares)
        var triMidX = x + (triW / 2);
        var triBotY = y + _hEdge - 5;
        var triTopY = triBotY - 7;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[triMidX, triTopY], [x, triBotY], [x + triW, triBotY]]);
        x += triW + triGap;

        // 549m
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, _fEdge, ascStr, Graphics.TEXT_JUSTIFY_LEFT);
        x += ascW;

        // /
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, _fEdge, "/", Graphics.TEXT_JUSTIFY_LEFT);
        x += _wSlashEdge;

        // 2.0km
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, _fEdge, lapDistStr, Graphics.TEXT_JUSTIFY_LEFT);
    }
}
```

## `source/SpeedSanityTest.mc`

```monkeyc
import Toybox.Lang;
import Toybox.Test;

// Regression tests run inside the official Garmin Edge 540 Simulator VM (monkeyc -t / monkeydo -t)
module SpeedSanityTest {
    (:test)
    function testLapEngineRejectsStartupSpeedSpike(logger as Test.Logger) as Boolean {
        var lap = new LapEngine();
        lap.update(50, 10.0, 500.0, 200, true);
        if (lap.lapAvgSpeedKmh != null) {
            logger.error("Expected spike to be rejected, got: " + (lap.lapAvgSpeedKmh as Float).toString());
            return false;
        }
        lap.update(1000, 20.0, 10.0, 220, true);
        if (lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 36.0).abs() > 0.2) {
            logger.error("Expected ~36.0 km/h after valid sample");
            return false;
        }
        logger.debug("LapEngine spike guard passed");
        return true;
    }

    (:test)
    function testLapResetWithFreshBoundary(logger as Test.Logger) as Boolean {
        var lap = new LapEngine();
        lap.update(1000, 100.0, 10.0, 250, true);
        lap.update(2000, 110.0, 10.0, 250, true);
        lap.markLap(2500, 115.0);
        if (lap.lapAvgSpeedKmh != null || lap.lapAvgPower != null || lap.lapTimeSec != 0) {
            logger.error("Expected markLap() to reset lap metrics");
            return false;
        }
        lap.update(3500, 125.0, 8.0, 180, true);
        if (lap.lapAvgPower != 180 || lap.lapDistanceKm == null || ((lap.lapDistanceKm as Float) - 0.01).abs() > 0.002) {
            logger.error("Expected fresh lap boundary distance 0.01 km & power 180");
            return false;
        }
        logger.debug("Lap fresh boundary passed");
        return true;
    }

    (:test)
    function testPowerRollbackAndZeroVsNull(logger as Test.Logger) as Boolean {
        var pe = new PowerEngine(245, 3);
        pe.update(0, 1000, true);
        if (pe.displayPower != 0 || pe.currentZone != 0) {
            logger.error("Expected valid 0W to display 0 with zone 0");
            return false;
        }
        pe.update(null, 2000, true);
        if (pe.displayPower != null) {
            logger.error("Expected null sensor to clear displayPower");
            return false;
        }
        // Time rollback (e.g. FIT seek) must NOT freeze power
        pe.update(250, 5000, true);
        pe.update(260, 2000, true);
        if (pe.displayPower != 260) {
            logger.error("Expected power to recover immediately after time rollback");
            return false;
        }
        // Window switch 3s -> 1s -> 3s clears short window
        pe.setConfig(245, 1);
        if (!pe.windowLabel.equals("1s") || pe.displayPower != null) {
            logger.error("Expected window switch to clear short buffer and set '1s'");
            return false;
        }
        pe.setConfig(245, 3);
        for (var t = 1; t <= 32; t += 1) {
            pe.update(300, t * 1000, true);
        }
        if (pe.normalizedPower != 300) {
            logger.error("Expected constant 300W NP == 300, got: " + pe.normalizedPower);
            return false;
        }
        pe.resetAll();
        if (pe.normalizedPower != null || pe.displayPower != null) {
            logger.error("Expected resetAll() to clear NP & power");
            return false;
        }
        logger.debug("Power rollback, 0W/null, and NP tests passed");
        return true;
    }

    (:test)
    function testWPrimeDifferentialAndCpHold(logger as Test.Logger) as Boolean {
        // Drain W' to 50% (CP=200, W'=10000 -> 300W for 50s = -5000J = 50%)
        var wp = new WPrimeEngine(200, 10000);
        for (var s = 1; s <= 51; s += 1) {
            wp.update(300, s * 1000, true);
        }
        if (wp.percent != 50) {
            logger.error("Expected 50% after 50s at CP+100W, got: " + wp.percent);
            return false;
        }
        // Riding at P == CP for 60s MUST NOT recover W'
        for (var s = 52; s <= 112; s += 1) {
            wp.update(200, s * 1000, true);
        }
        if (wp.percent != 50) {
            logger.error("Expected W' to hold strictly at 50% when P==CP, got: " + wp.percent);
            return false;
        }
        // Updating W' capacity from 10kJ -> 20kJ preserves 50% ratio
        wp.setConfig(200, 20000);
        if (wp.percent != 50) {
            logger.error("Expected capacity resize to preserve 50% ratio, got: " + wp.percent);
            return false;
        }
        // Riding below CP (100W) recovers W'
        for (var s = 113; s <= 150; s += 1) {
            wp.update(100, s * 1000, true);
        }
        if (wp.percent == null || (wp.percent as Number) <= 50) {
            logger.error("Expected recovery below CP");
            return false;
        }
        wp.reset();
        if (wp.percent != 100 || wp.isLowReserve) {
            logger.error("Expected reset() to restore 100%");
            return false;
        }
        logger.debug("WPrime differential & P==CP hold tests passed");
        return true;
    }

    (:test)
    function testGradeSlowClimbAndJumpGuard(logger as Test.Logger) as Boolean {
        var ge = new GradeEngine();
        // Slow steep climb at 1.6 m/s (5.76 km/h, inside old 5.4-6.26 km/h dead zone!), 10% grade
        var dist = 0.0;
        var alt = 100.0;
        for (var s = 1; s <= 35; s += 1) {
            dist += 1.6;
            alt += 0.16; // 10% grade
            ge.update(alt, dist, 1.6, s * 1000, true);
        }
        if (ge.gradePercent == null || ((ge.gradePercent as Float) - 10.0).abs() > 1.0) {
            logger.error("Expected ~10% grade during 5.76 km/h slow climb");
            return false;
        }
        // Barometer calibration jump (+20m in 1s) must reset and clear stale grade
        ge.update(alt + 20.0, dist + 2.0, 2.0, 36000, true);
        if (ge.gradePercent != null) {
            logger.error("Expected barometer jump to reset stale grade");
            return false;
        }
        logger.debug("GradeEngine slow climb & jump guard passed");
        return true;
    }
}
```
