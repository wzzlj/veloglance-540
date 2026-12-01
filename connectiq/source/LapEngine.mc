import Toybox.Lang;
import Toybox.Math;

// LapEngine: Tracks per-lap time, distance, average speed, and time-weighted average power.
// Supports mid-activity seeding (seedFrom) and exact fresh-info lap boundaries (markLap).
class LapEngine {
    private const MAX_VALID_POWER = 2500;
    private const MAX_VALID_SPEED_MPS = 42.0;
    private const MAX_DT_MS = 3000;

    private var _lapStartTimerMs as Number = 0;
    private var _lapStartDistM as Float? = 0.0;
    private var _lapPowerWeightedSum as Double = 0.0d;
    private var _lapPowerTimeMs as Double = 0.0d;
    private var _lapValidDistM as Double = 0.0d;
    private var _lapValidTimeMs as Double = 0.0d;
    private var _lastTimerMs as Number = -1;
    private var _lastDistM as Float? = null;

    private var _latestTimerMs as Number = 0;
    private var _latestDistM as Float? = null;

    public var lapTimeSec as Number = 0;
    public var lapDistanceKm as Float? = null;
    public var lapAvgSpeedKmh as Float? = null;
    public var lapAvgPower as Number? = null;

    function resetAll() as Void {
        _lapStartTimerMs = 0;
        _lapStartDistM = 0.0;
        _lapPowerWeightedSum = 0.0d;
        _lapPowerTimeMs = 0.0d;
        _lapValidDistM = 0.0d;
        _lapValidTimeMs = 0.0d;
        _lastTimerMs = -1;
        _lastDistM = null;
        _latestTimerMs = 0;
        _latestDistM = null;
        lapTimeSec = 0;
        lapDistanceKm = null;
        lapAvgSpeedKmh = null;
        lapAvgPower = null;
    }

    // Mid-activity takeover seeding: start lap baseline from current moment instead of 0
    function seedFrom(tMs as Number?, distM as Float?) as Void {
        resetAll();
        _lapStartTimerMs = (tMs != null) ? tMs : 0;
        _lapStartDistM = distM;
        _lastTimerMs = _lapStartTimerMs;
        _lastDistM = distM;
        _latestTimerMs = _lapStartTimerMs;
        _latestDistM = distM;
        lapDistanceKm = (_lapStartDistM != null) ? 0.0 : null;
    }

    // Accepts fresh timerTime & elapsedDistance from Activity.getActivityInfo() at lap event
    function markLap(freshTimerMs as Number?, freshDistM as Float?) as Void {
        _lapStartTimerMs = (freshTimerMs != null) ? freshTimerMs : _latestTimerMs;
        _lapStartDistM = (freshDistM != null) ? freshDistM : _latestDistM;
        _lapPowerWeightedSum = 0.0d;
        _lapPowerTimeMs = 0.0d;
        _lapValidDistM = 0.0d;
        _lapValidTimeMs = 0.0d;
        _lastTimerMs = _lapStartTimerMs;
        _lastDistM = _lapStartDistM;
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
                    _lapPowerWeightedSum = 0.0d;
                    _lapPowerTimeMs = 0.0d;
                    _lapValidDistM = 0.0d;
                    _lapValidTimeMs = 0.0d;
                }
                _lastTimerMs = timerMs;
                _lastDistM = elapsedDistM;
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

        // Accumulate time-weighted lap power & spike-filtered distance/time lap avg speed
        if (isRecording && timerMs != null && timerMs > 0) {
            if (_lastTimerMs < 0) {
                // First recording tick: use 1000ms nominal weight if speed/power valid
                _lastTimerMs = timerMs;
                _lastDistM = elapsedDistM;
                if (currentPower != null && currentPower >= 0 && currentPower <= MAX_VALID_POWER) {
                    _lapPowerWeightedSum += currentPower.toDouble() * 1000.0d;
                    _lapPowerTimeMs += 1000.0d;
                }
                if (currentSpeedMps != null && currentSpeedMps == currentSpeedMps &&
                    currentSpeedMps >= 0.0 && currentSpeedMps <= MAX_VALID_SPEED_MPS) {
                    _lapValidDistM += currentSpeedMps.toDouble();
                    _lapValidTimeMs += 1000.0d;
                }
            } else if (timerMs > _lastTimerMs) {
                var dtMs = timerMs - _lastTimerMs;
                var prevDist = _lastDistM;
                _lastTimerMs = timerMs;
                _lastDistM = elapsedDistM;

                if (dtMs <= MAX_DT_MS) {
                    var dtSec = dtMs.toDouble() / 1000.0d;
                    if (currentPower != null && currentPower >= 0 && currentPower <= MAX_VALID_POWER) {
                        _lapPowerWeightedSum += currentPower.toDouble() * dtMs.toDouble();
                        _lapPowerTimeMs += dtMs.toDouble();
                    }

                    // Prefer segment delta-distance (consistent with distance/time) with spike filter;
                    // fall back to currentSpeed * dt when elapsedDistance is unavailable
                    var usedDeltaDist = false;
                    if (elapsedDistM != null && prevDist != null) {
                        var dDist = (elapsedDistM - (prevDist as Float)).toDouble();
                        if (dDist >= 0.0d && (dDist / dtSec) <= MAX_VALID_SPEED_MPS.toDouble()) {
                            _lapValidDistM += dDist;
                            _lapValidTimeMs += dtMs.toDouble();
                            usedDeltaDist = true;
                        }
                    }
                    if (!usedDeltaDist && currentSpeedMps != null && currentSpeedMps == currentSpeedMps &&
                        currentSpeedMps >= 0.0 && currentSpeedMps <= MAX_VALID_SPEED_MPS) {
                        _lapValidDistM += currentSpeedMps.toDouble() * dtSec;
                        _lapValidTimeMs += dtMs.toDouble();
                    }
                }
            }
        }

        if (_lapPowerTimeMs > 0.0d) {
            lapAvgPower = Math.round(_lapPowerWeightedSum / _lapPowerTimeMs).toNumber();
        } else {
            lapAvgPower = null;
        }

        if (_lapValidTimeMs > 0.0d) {
            lapAvgSpeedKmh = ((_lapValidDistM / (_lapValidTimeMs / 1000.0d)) * 3.6d).toFloat();
        } else {
            lapAvgSpeedKmh = null;
        }
    }
}
