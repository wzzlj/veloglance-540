import Toybox.Lang;
import Toybox.Math;

// WPrimeEngine: Standard differential W'bal model (Skiba / Froncioni-Clarke differential form).
// - P > CP: linear expenditure  B_new = max(0, B_old - (P - CP) * dt)
// - P == CP: balance remains strictly unchanged (zero false recovery)
// - P < CP: exponential recovery B_new = Wmax - (Wmax - B_old) * exp(-(CP - P) * dt / Wmax)
// - Paused (Auto Pause / red light): real-time 0W physiological recovery via elapsedTime
class WPrimeEngine {
    private const MAX_VALID_POWER = 2500;
    private const MAX_PAUSE_STEP_MS = 3600000; // Up to 1h sleep/rest step so long manual pauses recover smoothly
    private const M_E = 2.7182818;

    private var _cp as Float? = null;
    private var _wPrimeMax as Float? = null;
    private var _wBal as Float = 0.0;
    private var _lastTimerMs as Number = -1;
    private var _lastPauseElapsedMs as Number = -1;
    private var _wasPaused as Boolean = false;
    private var _initialized as Boolean = false;

    public var isEnabled as Boolean = false;
    public var percent as Number? = null;
    public var isLowReserve as Boolean = false; // W4 state: <=20% trigger, >=25% release

    function initialize(cp as Number?, wPrimeJoules as Number?) {
        setConfig(cp, wPrimeJoules);
    }

    function setConfig(cp as Number?, wPrimeJoules as Number?) as Void {
        // Always break sampling timestamps on config toggle/update to avoid bridging across disabled intervals
        _lastTimerMs = -1;
        _lastPauseElapsedMs = -1;
        _wasPaused = false;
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
            isEnabled = true;
            syncOutputs();
        } else {
            _cp = null;
            _wPrimeMax = null;
            _initialized = false;
            isEnabled = false;
            percent = null;
            isLowReserve = false;
        }
    }

    function reset() as Void {
        _lastTimerMs = -1;
        _lastPauseElapsedMs = -1;
        _wasPaused = false;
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

    function exportState() as Array<Object?> {
        return [_wBal, _lastTimerMs];
    }

    function restoreState(wBal as Float?, lastTimerMs as Number?) as Void {
        if (!isEnabled || _wPrimeMax == null || wBal == null) {
            return;
        }
        var wMax = _wPrimeMax as Float;
        var clamped = wBal;
        if (clamped < 0.0) { clamped = 0.0; }
        if (clamped > wMax) { clamped = wMax; }
        _wBal = clamped;
        _initialized = true;
        if (lastTimerMs != null && lastTimerMs >= 0) {
            _lastTimerMs = lastTimerMs;
        }
        _wasPaused = true;
        syncOutputs();
    }

    function update(instantPower as Number?, timerMs as Number?, elapsedMs as Number?, isRecording as Boolean, isPaused as Boolean) as Void {
        if (_cp == null || _wPrimeMax == null || !_initialized) {
            percent = null;
            isLowReserve = false;
            return;
        }

        // Real-time physiological recovery at 0W during Auto Pause / traffic light stops (TIMER_STATE_PAUSED)
        if (!isRecording) {
            _wasPaused = true;
            if (isPaused && elapsedMs != null) {
                if (_lastPauseElapsedMs < 0) {
                    _lastPauseElapsedMs = elapsedMs;
                } else if (elapsedMs > _lastPauseElapsedMs) {
                    var pauseDtMs = elapsedMs - _lastPauseElapsedMs;
                    _lastPauseElapsedMs = elapsedMs;
                    if (pauseDtMs <= MAX_PAUSE_STEP_MS) {
                        var cp = _cp as Float;
                        var wMax = _wPrimeMax as Float;
                        var pDt = pauseDtMs.toFloat() / 1000.0;
                        var pFactor = Math.pow(M_E, -(cp * pDt) / wMax).toFloat();
                        _wBal = wMax - ((wMax - _wBal) * pFactor);
                        if (_wBal > wMax) { _wBal = wMax; }
                        syncOutputs();
                    }
                }
            } else {
                _lastPauseElapsedMs = -1;
            }
            return;
        }

        _lastPauseElapsedMs = -1;
        if (timerMs == null) {
            return;
        }
        if (_lastTimerMs < 0) {
            _lastTimerMs = timerMs;
            _wasPaused = false;
            syncOutputs();
            return;
        }

        var dtMs = timerMs - _lastTimerMs;
        if (dtMs == 0) {
            return;
        }
        if (dtMs < 0) {
            if (timerMs == 0 || (-dtMs) > 10000) {
                // Real time rollback (FIT seek / new activity): reset W' balance cleanly
                reset();
                _lastTimerMs = timerMs;
            }
            // Minor <= 10s Auto Pause snap-back: preserve W' balance and wait for timer to catch up
            return;
        }
        _lastTimerMs = timerMs;
        if (_wasPaused) {
            // Include the first post-pause active second (capped at 1s) so hard green-light sprints are never skipped
            _wasPaused = false;
            if (dtMs > 1000) {
                dtMs = 1000;
            }
        }

        // Ignore long gaps or invalid power spikes; never grant free recovery on missing power
        if (dtMs > 5000 || instantPower == null || instantPower < 0 || instantPower > MAX_VALID_POWER) {
            return;
        }

        var dt = dtMs.toFloat() / 1000.0;
        var p = instantPower.toFloat();
        var cp2 = _cp as Float;
        var wMax2 = _wPrimeMax as Float;

        if (p > cp2) {
            _wBal -= (p - cp2) * dt;
            if (_wBal < 0.0) {
                _wBal = 0.0;
            }
        } else if (p < cp2) {
            // Standard differential recovery only strictly below CP
            var dcp = cp2 - p;
            var factor = Math.pow(M_E, -(dcp * dt) / wMax2).toFloat();
            _wBal = wMax2 - ((wMax2 - _wBal) * factor);
        }
        // When p == cp, _wBal stays strictly unchanged

        if (_wBal > wMax2) {
            _wBal = wMax2;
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
