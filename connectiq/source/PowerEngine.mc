import Toybox.Lang;
import Toybox.Math;

// PowerEngine: Time-aware 3s/1s rolling power (including valid 0W, excluding null/invalid/pause/gaps),
// O(1)-memory 1 Hz-bucketed Normalized Power (30s rolling 4th-power mean), and 7-zone hysteresis.
class PowerEngine {
    private const MAX_VALID_POWER = 2500;
    private const ZONE_BOUNDS = [0.0, 0.55, 0.75, 0.90, 1.05, 1.20, 1.50];

    private var _ftp as Float?;
    private var _windowSec as Number = 3;

    // 3s time-aware buffer
    private var _buf3 as Array<Number> = [0, 0, 0];
    private var _ts3 as Array<Number> = [0, 0, 0];
    private var _idx3 as Number = 0;
    private var _cnt3 as Number = 0;

    // 30s NP 1 Hz rolling buffer
    private var _buf30 as Array<Number> = new Array<Number>[30];
    private var _idx30 as Number = 0;
    private var _cnt30 as Number = 0;
    private var _sum30 as Float = 0.0;
    private var _npFourthSum as Double = 0.0d;
    private var _npSampleCount as Number = 0;

    // Cached outputs
    public var displayPower as Number? = null;
    public var normalizedPower as Number? = null;
    public var npStale as Boolean = false;
    public var currentZone as Number = 0; // 0 = off/0W/unavailable, 1..7 = Z1..Z7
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
        } else if (displayPower != null && (displayPower as Number) > 0 && _ftp != null) {
            // Recompute zone immediately on FTP change so UI reflects new threshold right away
            currentZone = resolveZoneRaw((displayPower as Number).toFloat());
        } else {
            currentZone = 0;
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
        npStale = false;
        _lastTimerMs = -1;
    }

    function update(currentPower as Number?, timerMs as Number?, isRecording as Boolean) as Void {
        // When paused / before start: keep live 3s/1s display power working so riders can verify
        // power meter wake-up before rolling out, while FREEZING (not wiping!) the 30s NP rolling buffer
        // so Auto Pause at traffic lights never drops 29s of post-stop acceleration from NP.
        if (!isRecording || timerMs == null) {
            _lastTimerMs = -1;
            _idx3 = 0;
            _cnt3 = 0;
            if (currentPower == null || currentPower < 0 || currentPower > MAX_VALID_POWER) {
                resetShortWindow();
            } else {
                displayPower = currentPower;
                if (currentPower > 0 && _ftp != null) {
                    currentZone = resolveZoneWithHysteresis(currentPower.toFloat(), currentZone);
                } else {
                    currentZone = 0;
                }
            }
            return;
        }

        // Handle power validity BEFORE duplicate-timestamp short-circuit so same-tick dropouts clear display
        if (currentPower == null || currentPower < 0 || currentPower > MAX_VALID_POWER) {
            resetShortWindow();
            resetRolling30();
            if (normalizedPower != null) {
                npStale = true;
            }
            _lastTimerMs = timerMs;
            return;
        }

        // Handle duplicate timestamps, time rollbacks (e.g. FIT seek), and gaps (> 2.5s)
        var dt = 1000;
        if (_lastTimerMs >= 0) {
            dt = timerMs - _lastTimerMs;
            if (dt == 0) {
                return;
            }
            if (dt < 0) {
                resetAll();
                dt = 1000;
            } else if (dt > 2500) {
                resetShortWindow();
                resetRolling30();
                if (normalizedPower != null) {
                    npStale = true;
                }
                dt = 1000;
            }
        }
        _lastTimerMs = timerMs;

        var p = currentPower;

        // 1s or time-bounded 3s display power (only includes samples within last 3.5s)
        if (_windowSec == 1) {
            displayPower = p;
        } else {
            _buf3[_idx3] = p;
            _ts3[_idx3] = timerMs;
            _idx3 = (_idx3 + 1) % 3;
            if (_cnt3 < 3) {
                _cnt3 += 1;
            }
            var sum3 = 0;
            var valid3 = 0;
            for (var i = 0; i < _cnt3; i += 1) {
                if ((timerMs - _ts3[i]) <= 3500) {
                    sum3 += _buf3[i];
                    valid3 += 1;
                }
            }
            displayPower = (valid3 > 0) ? Math.round(sum3.toFloat() / valid3.toFloat()).toNumber() : p;
        }

        // 1 Hz time-bucketed 30s rolling mean -> NP (a 2s tick fills 2x 1s buckets so 30 slots == 30 real seconds)
        var steps = Math.round(dt.toFloat() / 1000.0).toNumber();
        if (steps < 1) { steps = 1; }
        if (steps > 2) { steps = 2; }
        for (var s = 0; s < steps; s += 1) {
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
                npStale = false;
            }
        }

        // Resolve active power zone with ~2% FTP hysteresis
        if (displayPower != null && (displayPower as Number) > 0 && _ftp != null) {
            currentZone = resolveZoneWithHysteresis((displayPower as Number).toFloat(), currentZone);
        } else {
            currentZone = 0;
        }
    }

    private function resolveZoneRaw(watts as Float) as Number {
        if (_ftp == null || (_ftp as Float) <= 0.0 || watts <= 0.0) {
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
        var ratio = watts / (_ftp as Float);
        var hyst = 0.02;
        if (raw > prevZone && prevZone >= 1 && prevZone <= 6) {
            if (ratio < ZONE_BOUNDS[prevZone] + hyst) {
                return prevZone;
            }
        } else if (raw < prevZone && prevZone >= 2 && prevZone <= 7) {
            if (ratio > ZONE_BOUNDS[prevZone - 1] - hyst) {
                return prevZone;
            }
        }
        return raw;
    }
}
