import Toybox.Lang;
import Toybox.Math;

// GradeEngine: Distance-thinned 40m window grade estimator.
// Resilient to brief 1s sensor nulls, tiny GPS distance jitter, and <=10s Auto Pause snap-backs,
// while still resetting cleanly on real stops, long gaps, or barometer calibration jumps.
class GradeEngine {
    private const BUF_SIZE = 40;
    private const MIN_SAMPLE_STEP_M = 2.0;
    private const WINDOW_M = 25.0;        // Faster 25m window (~35-40% snappier climb response, closer to Edge 540 native)
    private const MIN_SPEED_MPS = 0.8;    // ~2.9 km/h (keeps steep 12-18% slow climbs active while filtering stops)
    private const MAX_STEP_DIST_M = 150.0;
    private const MAX_STEP_ALT_M = 12.0;  // Reject barometer calibration / FIT seek jumps
    private const MAX_GAP_MS = 5000;      // Reset after >5s gap to avoid barometer drift
    private const MAX_VALID_GRADE = 25.0;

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

    function reset() as Void {
        _idx = 0;
        _cnt = 0;
        _lastSampledDist = null;
        _lastDist = null;
        _lastAlt = null;
        _lastTimerMs = -1;
        _smoothedGrade = null;
        gradePercent = null;
    }

    function update(altitudeM as Float?, distanceM as Float?, speedMps as Float?, timerMs as Number?, isRecording as Boolean) as Void {
        if (!isRecording) {
            // Break window completely on pause / Auto Pause so barometer drift during stop never pollutes resuming grade
            reset();
            return;
        }
        // Single-tick sensor null/NaN glitch: ignore frame without wiping the 40m buffer (long outages hit MAX_GAP_MS)
        if (altitudeM == null || distanceM == null || speedMps == null ||
            altitudeM != altitudeM || distanceM != distanceM || speedMps != speedMps) {
            return;
        }

        // Detect real time rollback (>10s) or long gap (>5s); ignore minor <=10s snap-backs / duplicate ticks
        if (timerMs != null) {
            if (_lastTimerMs >= 0) {
                var dt = timerMs - _lastTimerMs;
                if (dt < -10000 || dt > MAX_GAP_MS) {
                    reset();
                } else if (dt <= 0) {
                    return;
                }
            }
            _lastTimerMs = timerMs;
        }

        // Detect real distance rollback (<-10m), FIT seek (>150m), or barometer calibration jump (>12m);
        // ignore tiny GPS/wheel-sensor negative jitter (-0.1m..-10m) without wiping 40m history
        if (_lastDist != null && _lastAlt != null) {
            var dStep = distanceM - (_lastDist as Float);
            var aStep = (altitudeM - (_lastAlt as Float)).abs();
            if (dStep < -10.0 || dStep > MAX_STEP_DIST_M || aStep > MAX_STEP_ALT_M) {
                reset();
            } else if (dStep < 0.0) {
                return;
            }
        }
        _lastDist = distanceM;
        _lastAlt = altitudeM;

        if (speedMps < MIN_SPEED_MPS) {
            // Clear stale smoothed grade so resuming after a hill-top stop never drags old grade
            _smoothedGrade = null;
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

            // Reject physically impossible spikes and clear stale smoothed state
            if (raw.abs() > MAX_VALID_GRADE) {
                _smoothedGrade = null;
                gradePercent = null;
                return;
            }

            if (_smoothedGrade == null) {
                _smoothedGrade = raw;
            } else {
                _smoothedGrade = ((_smoothedGrade as Float) * 0.55) + (raw * 0.45);
            }
            gradePercent = _smoothedGrade;
        } else {
            gradePercent = null;
        }
    }
}
