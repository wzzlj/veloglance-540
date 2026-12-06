import Toybox.Lang;
import Toybox.Math;

// PowerEngine: Time-aware 3s/1s rolling power (including valid 0W), exact 1 Hz integer-second
// bucketed Normalized Power (30s rolling 4th-power mean), and 7-zone hysteresis.
class PowerEngine {
    private const MAX_VALID_POWER = 2500;
    private const MAX_BRIEF_DROPOUT_SEC = 5;
    private const ZONE_BOUNDS = [0.0, 0.55, 0.75, 0.90, 1.05, 1.20, 1.50];

    private var _ftp as Float?;
    private var _windowSec as Number = 3;

    // 3s time-aware buffer
    private var _buf3 as Array<Number> = [0, 0, 0];
    private var _ts3 as Array<Number> = [0, 0, 0];
    private var _idx3 as Number = 0;
    private var _cnt3 as Number = 0;

    // 30s NP exact 1 Hz integer-second rolling buffer (integer _sum30 -> zero float drift)
    private var _buf30 as Array<Number> = new Array<Number>[30];
    private var _idx30 as Number = 0;
    private var _cnt30 as Number = 0;
    private var _sum30 as Number = 0;
    private var _npFourthSum as Double = 0.0d;
    private var _npSampleCount as Number = 0;

    // Cached outputs
    public var displayPower as Number? = null;
    public var normalizedPower as Number? = null;
    public var npStale as Boolean = false;
    public var currentZone as Number = 0; // 0 = off/0W/unavailable, 1..7 = Z1..Z7
    public var windowLabel as String = "3s";

    private var _lastTimerSec as Number = -1;
    private var _wasPaused as Boolean = false;
    private var _nullSecCount as Number = 0;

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
        _sum30 = 0;
    }

    function resetAll() as Void {
        resetShortWindow();
        resetRolling30();
        _npFourthSum = 0.0d;
        _npSampleCount = 0;
        normalizedPower = null;
        npStale = false;
        _lastTimerSec = -1;
        _wasPaused = false;
        _nullSecCount = 0;
    }

    function exportNpState() as Array<Object?> {
        return [_npFourthSum, _npSampleCount, normalizedPower, _lastTimerSec];
    }

    function restoreNpState(fourthSum as Double?, sampleCount as Number?, npVal as Number?, lastSec as Number?) as Void {
        if (fourthSum != null && sampleCount != null && sampleCount > 0 && fourthSum >= 0.0d) {
            _npFourthSum = fourthSum;
            _npSampleCount = sampleCount;
            normalizedPower = npVal;
            npStale = (npVal != null);
            if (lastSec != null && lastSec >= 0) {
                _lastTimerSec = lastSec;
            }
        }
    }

    function update(currentPower as Number?, timerMs as Number?, isRecording as Boolean) as Void {
        // When paused / before start: keep live 3s/1s display power working so riders can verify
        // power meter wake-up before rolling out, while FREEZING (not wiping!) _buf30 and _lastTimerSec
        // so Auto Pause snap-backs (<=10s) never double-count or wipe ride NP.
        if (!isRecording || timerMs == null) {
            _wasPaused = true;
            _nullSecCount = 0;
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

        var curSec = timerMs / 1000;

        // Handle power validity BEFORE same-second short-circuit so dropouts immediately clear live power.
        // Brief ANT+ blips (<= 5s) preserve the 30s NP rolling buffer instead of wiping 29s of ride history.
        if (currentPower == null || currentPower < 0 || currentPower > MAX_VALID_POWER) {
            resetShortWindow();
            if (_lastTimerSec >= 0 && (curSec == 0 || (_lastTimerSec - curSec) > 10)) {
                resetAll();
                _lastTimerSec = curSec;
                return;
            }
            if (_lastTimerSec >= 0 && curSec < _lastTimerSec) {
                // Minor <= 10s Auto Pause snap-back: do NOT wipe ride NP
                return;
            }
            var missSec = (_lastTimerSec >= 0 && curSec > _lastTimerSec && !_wasPaused) ? (curSec - _lastTimerSec) : 1;
            _nullSecCount += missSec;
            _lastTimerSec = curSec;
            _wasPaused = false;
            if (_nullSecCount > MAX_BRIEF_DROPOUT_SEC) {
                resetRolling30();
                if (normalizedPower != null) {
                    npStale = true;
                }
            }
            return;
        }

        _nullSecCount = 0;

        // Strict integer-second bucketing eliminates sub-second jitter double-counting (e.g. 1520ms + 480ms = 2s, not 3s)
        var deltaSec = 1;
        if (_lastTimerSec >= 0) {
            deltaSec = curSec - _lastTimerSec;
            if (deltaSec == 0) {
                return;
            }
            if (deltaSec < 0) {
                if (curSec == 0 || (-deltaSec) > 10) {
                    // Real rollback / FIT seek / new activity
                    resetAll();
                    deltaSec = 1;
                } else {
                    // Minor <= 10s Auto Pause timer snap-back: preserve NP & ignore until timer catches up
                    return;
                }
            } else if (_wasPaused) {
                // Clean post-pause resume: advance exactly 1 active second into frozen 30s buffer
                deltaSec = 1;
            } else if (deltaSec > MAX_BRIEF_DROPOUT_SEC) {
                resetShortWindow();
                resetRolling30();
                if (normalizedPower != null) {
                    npStale = true;
                }
                deltaSec = 1;
            }
        }
        _lastTimerSec = curSec;
        _wasPaused = false;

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

        // Exact 1 Hz integer-second 30s rolling mean -> NP (exact integer _sum30, zero drift)
        for (var s = 0; s < deltaSec; s += 1) {
            if (_cnt30 == 30) {
                _sum30 -= _buf30[_idx30];
            } else {
                _cnt30 += 1;
            }
            _buf30[_idx30] = p;
            _sum30 += p;
            _idx30 = (_idx30 + 1) % 30;

            if (_cnt30 == 30) {
                var avg30 = _sum30.toDouble() / 30.0d;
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
