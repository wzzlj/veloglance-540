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
    private const MAX_GAP_MS = 5000;      // Reset after >5s pause to avoid barometer drift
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
            _smoothedGrade = null;
            gradePercent = null;
            return;
        }
        if (altitudeM != altitudeM || distanceM != distanceM || speedMps != speedMps) {
            _smoothedGrade = null;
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
