import Toybox.Lang;
import Toybox.Math;

// WPrimeEngine: Standard differential W'bal model (Skiba / Froncioni-Clarke differential form).
// - P > CP: linear expenditure  B_new = max(0, B_old - (P - CP) * dt)
// - P == CP: balance remains strictly unchanged (zero false recovery)
// - P < CP: exponential recovery B_new = Wmax - (Wmax - B_old) * exp(-(CP - P) * dt / Wmax)
class WPrimeEngine {
    private const MAX_VALID_POWER = 2500;
    private const M_E = 2.7182818;

    private var _cp as Float? = null;
    private var _wPrimeMax as Float? = null;
    private var _wBal as Float = 0.0;
    private var _lastTimerMs as Number = -1;
    private var _initialized as Boolean = false;

    public var isEnabled as Boolean = false;
    public var percent as Number? = null;
    public var isLowReserve as Boolean = false; // W4 state: <=20% trigger, >=25% release

    function initialize(cp as Number?, wPrimeJoules as Number?) {
        setConfig(cp, wPrimeJoules);
    }

    function setConfig(cp as Number?, wPrimeJoules as Number?) as Void {
        // Always break sampling timestamp on config toggle/update to avoid bridging across disabled intervals
        _lastTimerMs = -1;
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
        if (dtMs < 0) {
            // Time rollback (FIT seek / new activity): reset W' balance cleanly
            reset();
            _lastTimerMs = timerMs;
            return;
        }
        _lastTimerMs = timerMs;

        // Ignore long gaps or invalid power spikes; never grant free recovery on missing power
        if (dtMs > 5000 || instantPower == null || instantPower < 0 || instantPower > MAX_VALID_POWER) {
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
            var factor = Math.pow(M_E, -(dcp * dt) / wMax).toFloat();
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
