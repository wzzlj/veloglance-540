import Toybox.Lang;
import Toybox.Math;

// LapEngine: Tracks per-lap time, distance, ascent, average speed, and time-weighted average power.
// On Lap 1 (unseeded), aligns Lap Avg Power directly with Edge 540 native info.averagePower;
// on Lap 2+, uses pause-resilient, snap-back-safe time-weighted accumulation.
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
    private var _wasPaused as Boolean = false;
    private var _isLap1Unseeded as Boolean = true;

    private var _latestTimerMs as Number = 0;

    public var lapTimeSec as Number = 0;
    public var lapDistanceKm as Float? = null;
    public var lapAscentM as Number? = null;
    public var lapAvgSpeedKmh as Float? = null;
    public var lapAvgPower as Number? = null;

    public function isLap1() as Boolean {
        return _isLap1Unseeded;
    }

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
        _wasPaused = false;
        _isLap1Unseeded = true;
        _latestTimerMs = 0;
        lapTimeSec = 0;
        lapDistanceKm = null;
        lapAscentM = null;
        lapAvgSpeedKmh = null;
        lapAvgPower = null;
    }

    // Preserve high-water _lastTimerMs across pause so <=10s Auto Pause snap-backs never double-count power
    function onPause() as Void {
        _wasPaused = true;
        _lastDistM = null;
    }

    // Mid-activity takeover seeding: start lap baseline from current moment instead of 0
    function seedFrom(tMs as Number?, distM as Float?, ascentM as Number?) as Void {
        resetAll();
        _isLap1Unseeded = false;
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
        _isLap1Unseeded = false;
        _lapStartTimerMs = (freshTimerMs != null) ? freshTimerMs : _latestTimerMs;
        _lapStartDistM = freshDistM;
        _lapStartAscentM = freshAscentM;
        _lapPowerWeightedSum = 0.0d;
        _lapPowerTimeMs = 0.0d;
        _lapValidDistM = 0.0d;
        _lapValidTimeMs = 0.0d;
        _lastTimerMs = (freshTimerMs != null) ? freshTimerMs : -1;
        _lastDistM = freshDistM;
        _wasPaused = false;
        lapTimeSec = 0;
        lapDistanceKm = (_lapStartDistM != null) ? 0.0 : null;
        lapAscentM = (_lapStartAscentM != null) ? 0 : null;
        lapAvgSpeedKmh = null;
        lapAvgPower = null;
    }

    function exportState() as Array<Object?> {
        return [
            _lapStartTimerMs,
            _lapStartDistM,
            _lapStartAscentM,
            _lapPowerWeightedSum,
            _lapPowerTimeMs,
            _isLap1Unseeded,
            _lastTimerMs
        ];
    }

    function restoreState(
        startTimerMs as Number?,
        startDistM as Float?,
        startAscentM as Number?,
        pwrSum as Double?,
        pwrTimeMs as Double?,
        isLap1 as Boolean?,
        lastTimerMs as Number?
    ) as Void {
        resetAll();
        _lapStartTimerMs = (startTimerMs != null && startTimerMs >= 0) ? startTimerMs : 0;
        _lapStartDistM = startDistM;
        _lapStartAscentM = startAscentM;
        _lapPowerWeightedSum = (pwrSum != null && pwrSum >= 0.0d) ? pwrSum : 0.0d;
        _lapPowerTimeMs = (pwrTimeMs != null && pwrTimeMs >= 0.0d) ? pwrTimeMs : 0.0d;
        _isLap1Unseeded = (isLap1 != null) ? isLap1 : false;
        _lastTimerMs = (lastTimerMs != null && lastTimerMs >= 0) ? lastTimerMs : _lapStartTimerMs;
        _latestTimerMs = _lastTimerMs;
        _wasPaused = true;
        if (_lapPowerTimeMs > 0.0d) {
            lapAvgPower = Math.round(_lapPowerWeightedSum / _lapPowerTimeMs).toNumber();
        }
    }

    function update(
        timerMs as Number?,
        elapsedDistM as Float?,
        currentSpeedMps as Float?,
        nativeAvgSpeedMps as Float?,
        currentPower as Number?,
        nativeAvgPower as Number?,
        totalAscentM as Number?,
        isRecording as Boolean
    ) as Void {
        if (!isRecording) {
            onPause();
        }

        if (timerMs != null) {
            // Check real rollback (> 10s or reset to 0) against _latestTimerMs;
            // ignore minor <= 10s Auto Pause timer snap-backs so lap totals are never wiped mid-ride!
            if (_latestTimerMs > 0 && (timerMs == 0 || (_latestTimerMs - timerMs) > 10000)) {
                resetAll();
                _lapStartDistM = elapsedDistM;
                _lapStartAscentM = totalAscentM;
            }
            if (timerMs > _latestTimerMs) {
                _latestTimerMs = timerMs;
            }
        }
        if (elapsedDistM != null && _lapStartDistM == null) {
            _lapStartDistM = elapsedDistM;
        }
        if (totalAscentM != null && _lapStartAscentM == null) {
            _lapStartAscentM = totalAscentM;
        }

        // Use live timerMs so lapTime stays strictly aligned with top-bar rideTime during Auto Pause snap-backs
        var curTimerMs = (timerMs != null) ? timerMs : _latestTimerMs;
        var lapMs = curTimerMs - _lapStartTimerMs;
        if (lapMs < 0) { lapMs = 0; }
        lapTimeSec = lapMs / 1000;

        var lapDistM = -1.0;
        if (elapsedDistM != null && _lapStartDistM != null) {
            lapDistM = elapsedDistM - (_lapStartDistM as Float);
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
                _lastTimerMs = timerMs;
                _lastDistM = elapsedDistM;
                _wasPaused = false;
                if (currentPower != null && currentPower >= 0 && currentPower <= MAX_VALID_POWER) {
                    _lapPowerWeightedSum += currentPower.toDouble() * 1000.0d;
                    _lapPowerTimeMs += 1000.0d;
                }
            } else if (timerMs > _lastTimerMs) {
                var dtMs = timerMs - _lastTimerMs;
                var prevDist = _lastDistM;
                _lastTimerMs = timerMs;
                _lastDistM = elapsedDistM;

                if (_wasPaused) {
                    // Clean post-pause resume past high-water mark: include active 1s power without bridging paused distance
                    _wasPaused = false;
                    if (currentPower != null && currentPower >= 0 && currentPower <= MAX_VALID_POWER) {
                        var resumeMs = (dtMs <= MAX_DT_MS) ? dtMs.toDouble() : 1000.0d;
                        _lapPowerWeightedSum += currentPower.toDouble() * resumeMs;
                        _lapPowerTimeMs += resumeMs;
                    }
                } else if (dtMs <= MAX_DT_MS) {
                    var dtSec = dtMs.toDouble() / 1000.0d;
                    if (currentPower != null && currentPower >= 0 && currentPower <= MAX_VALID_POWER) {
                        _lapPowerWeightedSum += currentPower.toDouble() * dtMs.toDouble();
                        _lapPowerTimeMs += dtMs.toDouble();
                    }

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
            // Note: when timerMs <= _lastTimerMs (Auto Pause snap-back), skip accumulation cleanly!
        }

        // Lap Avg Power: On Lap 1 (unseeded), align 100% with Edge 540 native info.averagePower;
        // on Lap 2+ (or when nativeAvgPower is null), use local snap-back-safe time-weighted average.
        if (_isLap1Unseeded && nativeAvgPower != null && nativeAvgPower >= 0 && nativeAvgPower <= MAX_VALID_POWER) {
            lapAvgPower = nativeAvgPower;
        } else if (_lapPowerTimeMs > 0.0d) {
            lapAvgPower = Math.round(_lapPowerWeightedSum / _lapPowerTimeMs).toNumber();
        } else {
            lapAvgPower = null;
        }

        // Lap Avg Speed:
        // 1. On Lap 1 (unseeded), align 100% with Edge 540 native info.averageSpeed (prevents LP/AVG 0.1 mismatch)
        // 2. On Lap 2+, prefer exact lapDistance / lapTime across pauses/gaps
        // 3. Fallback: spike-filtered segment accumulator
        var usedExactLapAvg = false;
        if (_isLap1Unseeded && timerMs != null && timerMs >= 1000 &&
            nativeAvgSpeedMps != null && nativeAvgSpeedMps == nativeAvgSpeedMps &&
            nativeAvgSpeedMps >= 0.0 && nativeAvgSpeedMps <= MAX_VALID_SPEED_MPS) {
            lapAvgSpeedKmh = (nativeAvgSpeedMps as Float) * 3.6;
            usedExactLapAvg = true;
        } else if (lapDistM >= 0.0 && lapMs >= 1000) {
            var exactMps = lapDistM.toDouble() / (lapMs.toDouble() / 1000.0d);
            if (exactMps >= 0.0d && exactMps <= MAX_VALID_SPEED_MPS.toDouble()) {
                lapAvgSpeedKmh = (exactMps * 3.6d).toFloat();
                usedExactLapAvg = true;
            }
        }
        if (!usedExactLapAvg) {
            if (_lapValidTimeMs > 0.0d) {
                lapAvgSpeedKmh = ((_lapValidDistM / (_lapValidTimeMs / 1000.0d)) * 3.6d).toFloat();
            } else {
                lapAvgSpeedKmh = null;
            }
        }
    }
}
