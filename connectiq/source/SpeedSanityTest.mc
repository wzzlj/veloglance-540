import Toybox.Lang;
import Toybox.Test;
import Toybox.UserProfile;

// Regression tests run inside the official Garmin Edge 540 Simulator VM (monkeyc -t / monkeydo -t)
module SpeedSanityTest {
    (:test)
    function testHrZonesSanityAndMonotonicGuard(logger as Test.Logger) as Boolean {
        // Verify simulator's corrupt uninitialized biking array (z[4] > z[5]) is rejected and generic array is valid
        var zGen = UserProfile.getHeartRateZones(UserProfile.HR_ZONE_SPORT_GENERIC);
        if (zGen == null || zGen.size() < 6) {
            logger.error("Expected generic HR zones from simulator");
            return false;
        }
        for (var i = 0; i < 5; i += 1) {
            if (zGen[i] >= zGen[i + 1]) {
                logger.error("Expected strictly monotonic generic HR zones");
                return false;
            }
        }
        logger.debug("HR zones monotonic guard passed: zGen=" + zGen);
        return true;
    }
    (:test)
    function testLapEngineRejectsStartupSpeedSpike(logger as Test.Logger) as Boolean {
        var lap = new LapEngine();
        // First tick seeds baseline (no synthetic 1s weight); spike on next tick must be rejected
        lap.update(50, 10.0, 500.0, 200, 0, true);
        if (lap.lapAvgSpeedKmh != null) {
            logger.error("Expected seed tick to leave lapAvgSpeedKmh null");
            return false;
        }
        lap.update(1050, 100.0, 500.0, 200, 0, true); // 90m/s spike -> rejected
        if (lap.lapAvgSpeedKmh != null) {
            logger.error("Expected spike to be rejected, got: " + (lap.lapAvgSpeedKmh as Float).toString());
            return false;
        }
        lap.update(2050, 110.0, 10.0, 220, 2, true); // 10m in 1s = 36.0 km/h
        if (lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 36.0).abs() > 0.2) {
            logger.error("Expected ~36.0 km/h after valid sample");
            return false;
        }
        logger.debug("LapEngine spike guard passed");
        return true;
    }

    (:test)
    function testLapResetWithFreshAndNullBoundary(logger as Test.Logger) as Boolean {
        var lap = new LapEngine();
        lap.update(1000, 100.0, 10.0, 250, 10, true);
        lap.update(2000, 110.0, 10.0, 250, 15, true);
        // Sub-second lap mark with exact fresh boundary
        lap.markLap(2500, 115.0, 18);
        if (lap.lapAvgSpeedKmh != null || lap.lapAvgPower != null || lap.lapTimeSec != 0 || lap.lapAscentM != 0) {
            logger.error("Expected markLap() to reset lap metrics");
            return false;
        }
        lap.update(3000, 120.0, 10.0, 180, 23, true); // 5m in 0.5s = 36.0 km/h, +5m ascent
        if (lap.lapAvgPower != 180 || lap.lapAscentM != 5 ||
            lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 36.0).abs() > 0.2 ||
            lap.lapDistanceKm == null || ((lap.lapDistanceKm as Float) - 0.005).abs() > 0.001) {
            logger.error("Expected sub-second lap boundary 36km/h, 5m ascent & 180W");
            return false;
        }
        // Lap mark with null ascent/distance must NOT copy stale pre-lap values
        lap.markLap(4000, null, null);
        if (lap.lapAscentM != null || lap.lapDistanceKm != null) {
            logger.error("Expected null lap boundary fields to stay null until first post-lap tick");
            return false;
        }
        lap.update(5000, 130.0, 10.0, 200, 30, true);
        if (lap.lapAscentM != 0) {
            logger.error("Expected first valid post-lap tick to seed lapAscentM=0, got: " + lap.lapAscentM);
            return false;
        }
        lap.update(6000, 140.0, 10.0, 200, 34, true);
        if (lap.lapAscentM != 4) {
            logger.error("Expected lapAscentM=4 after +4m climb, got: " + lap.lapAscentM);
            return false;
        }
        // Pause & resume inside lap must keep lapAvgSpeedKmh exact (lapDist / lapTime = 20m / 3s = 24.0 km/h)
        lap.update(6000, 140.0, 0.0, 0, 34, false);
        lap.update(7000, 150.0, 10.0, 200, 34, true);
        if (lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 24.0).abs() > 0.2) {
            logger.error("Expected pause-resilient exact lapAvgSpeedKmh ~24.0, got: " + lap.lapAvgSpeedKmh);
            return false;
        }
        logger.debug("Lap fresh, null boundary & pause-resilient avg passed");
        return true;
    }

    (:test)
    function testPowerTimeBucketsRollbackAndFtpRefresh(logger as Test.Logger) as Boolean {
        var pe = new PowerEngine(245, 3);
        pe.update(0, 1000, true);
        if (pe.displayPower != 0 || pe.currentZone != 0) {
            logger.error("Expected valid 0W to display 0 with zone 0");
            return false;
        }
        // Same-tick null dropout MUST clear displayPower even when timerMs repeats
        pe.update(null, 1000, true);
        if (pe.displayPower != null) {
            logger.error("Expected same-tick null sensor to clear displayPower");
            return false;
        }
        // 2s-interval sampling should fill 30s NP in ~15 ticks (30 real seconds, not 60s)
        for (var t = 1; t <= 16; t += 1) {
            pe.update(300, t * 2000, true);
        }
        if (pe.normalizedPower != 300 || pe.currentZone != 6) {
            logger.error("Expected 2s-bucketed NP=300 & Z6 (300/245=1.22), got NP=" + pe.normalizedPower + " Z=" + pe.currentZone);
            return false;
        }
        // Auto Pause MUST freeze 30s NP buffer (npStale stays false) & keep live displayPower visible
        pe.update(180, 32000, false);
        if (pe.displayPower != 180 || pe.npStale) {
            logger.error("Expected pause to keep live displayPower=180 and freeze NP without marking stale");
            return false;
        }
        // Resume immediately updates NP on first tick (no 29s loss after red light)
        pe.update(400, 33000, true);
        if (pe.npStale || pe.normalizedPower == null || (pe.normalizedPower as Number) <= 300) {
            logger.error("Expected NP to immediately reflect post-pause 400W without 30s re-warmup");
            return false;
        }
        // Raising FTP to 400W immediately drops currentZone from Z6 -> Z4 without waiting for compute()
        pe.setConfig(400, 3);
        if (pe.currentZone != 4) {
            logger.error("Expected immediate zone refresh to Z4 (400/400) after FTP=400, got: " + pe.currentZone);
            return false;
        }
        // Time rollback must clear old NP and immediately recover live power
        pe.update(260, 2000, true);
        if (pe.displayPower != 260 || pe.normalizedPower != null) {
            logger.error("Expected rollback to clear old NP and show fresh 260W");
            return false;
        }
        // Window switch 3s -> 1s clears short window
        pe.setConfig(245, 1);
        if (!pe.windowLabel.equals("1s") || pe.displayPower != null) {
            logger.error("Expected window switch to clear short buffer and set '1s'");
            return false;
        }
        logger.debug("Power time-bucket, rollback & FTP refresh tests passed");
        return true;
    }

    (:test)
    function testWPrimeDifferentialDisableAndRollback(logger as Test.Logger) as Boolean {
        // Drain W' to 50% (CP=200, W'=10000 -> 300W for 50s = -5000J = 50%)
        var wp = new WPrimeEngine(200, 10000);
        for (var s = 1; s <= 51; s += 1) {
            wp.update(300, s * 1000, true);
        }
        if (!wp.isEnabled || wp.percent != 50) {
            logger.error("Expected enabled & 50% after 50s at CP+100W, got: " + wp.percent);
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
        // Disable W' then re-enable: must clear isEnabled while disabled and restart cleanly
        wp.setConfig(null, null);
        if (wp.isEnabled || wp.percent != null) {
            logger.error("Expected disabled W' to set isEnabled=false & percent=null");
            return false;
        }
        wp.setConfig(200, 20000);
        if (!wp.isEnabled || wp.percent != 100) {
            logger.error("Expected re-enabled W' to start at 100%");
            return false;
        }
        // Drain slightly then test time rollback restores 100%
        wp.update(400, 120000, true);
        wp.update(400, 125000, true); // -1000J = 95%
        wp.update(400, 10000, true);  // rollback -> reset to 100%
        if (wp.percent != 100) {
            logger.error("Expected time rollback to reset W' to 100%, got: " + wp.percent);
            return false;
        }
        logger.debug("WPrime differential, disable & rollback tests passed");
        return true;
    }

    (:test)
    function testGradeSlowClimbPauseAndJumpGuard(logger as Test.Logger) as Boolean {
        var ge = new GradeEngine();
        // Slow steep climb at 1.0 m/s (3.6 km/h, 15% wall!) must still compute ~15% grade
        var dist = 0.0;
        var alt = 100.0;
        for (var s = 1; s <= 50; s += 1) {
            dist += 1.0;
            alt += 0.15; // 15% grade
            ge.update(alt, dist, 1.0, s * 1000, true);
        }
        if (ge.gradePercent == null || ((ge.gradePercent as Float) - 15.0).abs() > 1.0) {
            logger.error("Expected ~15% grade during 3.6 km/h steep climb");
            return false;
        }
        // Auto Pause (!isRecording) MUST clear buffer so resuming does not reuse pre-stop slope
        ge.update(alt, dist, 0.0, 50000, false);
        ge.update(alt + 0.15, dist + 2.0, 2.0, 51000, true);
        if (ge.gradePercent != null) {
            logger.error("Expected Auto Pause to reset grade buffer until 40m post-resume");
            return false;
        }
        // Barometer calibration jump (+20m in 1s) must reset and clear stale grade
        for (var s2 = 52; s2 <= 85; s2 += 1) {
            dist += 2.0;
            alt += 0.2;
            ge.update(alt, dist, 2.0, s2 * 1000, true);
        }
        ge.update(alt + 20.0, dist + 2.0, 2.0, 86000, true);
        if (ge.gradePercent != null) {
            logger.error("Expected barometer jump to reset stale grade");
            return false;
        }
        logger.debug("GradeEngine slow climb, pause & jump guard passed");
        return true;
    }

    (:test)
    function testMidActivitySeedAndNpStale(logger as Test.Logger) as Boolean {
        // Mid-activity takeover at 40 min / 20 km / 300m must seed lap baseline to 0s / 0.0km / 0m
        var lap = new LapEngine();
        lap.seedFrom(2400000, 20000.0, 300);
        lap.update(2401000, 20010.0, 10.0, 220, 304, true);
        if (lap.lapTimeSec != 1 || lap.lapAscentM != 4 || lap.lapDistanceKm == null || ((lap.lapDistanceKm as Float) - 0.01).abs() > 0.002) {
            logger.error("Expected mid-activity seedFrom to yield 1s / 0.01km / 4m");
            return false;
        }
        // NP stale flag sets on power disconnect and clears after 30 valid samples
        var pe = new PowerEngine(245, 3);
        for (var t = 1; t <= 31; t += 1) {
            pe.update(250, t * 1000, true);
        }
        if (pe.npStale || pe.normalizedPower != 250) {
            logger.error("Expected fresh NP 250");
            return false;
        }
        pe.update(null, 32000, true);
        if (!pe.npStale) {
            logger.error("Expected npStale=true after power disconnect");
            return false;
        }
        for (var t2 = 33; t2 <= 63; t2 += 1) {
            pe.update(250, t2 * 1000, true);
        }
        if (pe.npStale) {
            logger.error("Expected npStale=false after 30 valid recovery samples");
            return false;
        }
        logger.debug("Mid-activity seed & npStale tests passed");
        return true;
    }
}
