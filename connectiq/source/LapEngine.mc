import Toybox.Lang;
import Toybox.Math;

// LapEngine: Tracks per-lap time, distance, ascent, average speed, and time-weighted average power.
// Supports mid-activity seeding (seedFrom), pause baseline breaks, and clean fresh-info lap boundaries (markLap).
class LapEngine {
    private const MAX_VALID_POWER = 2500;
    private const MAX_VALID_SPEED_MPS = 42.0;
    private const MAX_DT_MS = 3000;

    private var _lapStartTimerMs as Number = 0;
    private var _lapStartDistM as Float? = 0.0;
    private var _lapStartAscentM as Number? = 0;
    private var _lapPowerWeightedSum as Double = 0.0d;
    private var _lapPowerTimeMs as Double = 0.0d;
    private var _lapValidDistM as Double = 0.0d;
    private var _lapValidTimeMs as Double = 0.0d;
    private var _lastTimerMs as Number = -1;
    private var _lastDistM as Float? = null;

    private var _latestTimerMs as Number = 0;

    public var lapTimeSec as Number = 0;
    public var lapDistanceKm as Float? = null;
    public var lapAscentM as Number? = null;
    public var lapAvgSpeedKmh as Float? = null;
    public var lapAvgPower as Number? = null;

    function resetAll() as Void {
        _lapStartTimerMs = 0;
        _lapStartDistM = 0.0;
        _lapStartAscentM = 0;
        _lapPowerWeightedSum = 0.0d;
        _lapPowerTimeMs = 0.0d;
        _lapValidDistM = 0.0d;
        _lapValidTimeMs = 0.0d;
        _lastTimerMs = -1;
        _lastDistM = null;
        _latestTimerMs = 0;
        lapTimeSec = 0;
        lapDistanceKm = null;
        lapAscentM = null;
        lapAvgSpeedKmh = null;
        lapAvgPower = null;
    }

    // Break segment integration baseline on pause without clearing lap totals
    function onPause() as Void {
        _lastTimerMs = -1;
        _lastDistM = null;
    }

    // Mid-activity takeover seeding: start lap baseline from current moment instead of 0
    function seedFrom(tMs as Number?, distM as Float?, ascentM as Number?) as Void {
        resetAll();
        _lapStartTimerMs = (tMs != null) ? tMs : 0;
        _lapStartDistM = distM;
        _lapStartAscentM = ascentM;
        _lastTimerMs = (tMs != null) ? tMs : -1;
        _lastDistM = distM;
        _latestTimerMs = _lapStartTimerMs;
        lapDistanceKm = (_lapStartDistM != null) ? 0.0 : null;
        lapAscentM = (_lapStartAscentM != null) ? 0 : null;
    }

    // Accepts fresh timerTime, elapsedDistance & totalAscent from Activity.getActivityInfo() at lap event.
    // Missing fields remain null (never copy stale pre-lap snapshots) and seed from the first valid post-lap tick.
    function markLap(freshTimerMs as Number?, freshDistM as Float?, freshAscentM as Number?) as Void {
        _lapStartTimerMs = (freshTimerMs != null) ? freshTimerMs : _latestTimerMs;
        _lapStartDistM = freshDistM;
        _lapStartAscentM = freshAscentM;
        _lapPowerWeightedSum = 0.0d;
        _lapPowerTimeMs = 0.0d;
        _lapValidDistM = 0.0d;
        _lapValidTimeMs = 0.0d;
        _lastTimerMs = (freshTimerMs != null) ? freshTimerMs : -1;
        _lastDistM = freshDistM;
        lapTimeSec = 0;
        lapDistanceKm = (_lapStartDistM != null) ? 0.0 : null;
        lapAscentM = (_lapStartAscentM != null) ? 0 : null;
        lapAvgSpeedKmh = null;
        lapAvgPower = null;
    }

    function update(timerMs as Number?, elapsedDistM as Float?, currentSpeedMps as Float?, currentPower as Number?, totalAscentM as Number?, isRecording as Boolean) as Void {
        if (!isRecording) {
            onPause();
        }

        if (timerMs != null) {
            // Handle time rollback cleanly (e.g. FIT seek or new activity): full reset to avoid mixing old lap sums
            if (_lastTimerMs >= 0 && timerMs < _lastTimerMs) {
                resetAll();
                _lapStartDistM = elapsedDistM;
                _lapStartAscentM = totalAscentM;
            }
            _latestTimerMs = timerMs;
        }
        if (elapsedDistM != null && _lapStartDistM == null) {
            _lapStartDistM = elapsedDistM;
        }
        if (totalAscentM != null && _lapStartAscentM == null) {
            _lapStartAscentM = totalAscentM;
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

        if (totalAscentM != null && _lapStartAscentM != null) {
            var dAsc = (totalAscentM as Number) - (_lapStartAscentM as Number);
            if (dAsc < 0) { dAsc = 0; }
            lapAscentM = dAsc;
        } else {
            lapAscentM = null;
        }

        // Accumulate time-weighted lap power & spike-filtered segment distance/time lap avg speed
        if (isRecording && timerMs != null && timerMs > 0) {
            if (_lastTimerMs < 0) {
                // First recording tick or first tick after pause: seed clean baseline without fake nominal weight
                _lastTimerMs = timerMs;
                _lastDistM = elapsedDistM;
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
