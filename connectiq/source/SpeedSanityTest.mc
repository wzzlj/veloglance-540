import Toybox.Lang;
import Toybox.Test;

// Regression tests run inside the official Garmin Edge 540 Simulator VM (monkeyc -t / monkeydo -t)
module SpeedSanityTest {
    (:test)
    function testLapEngineRejectsStartupSpeedSpike(logger as Test.Logger) as Boolean {
        var lap = new LapEngine();
        lap.update(50, 10.0, 500.0, 200, true);
        if (lap.lapAvgSpeedKmh != null) {
            logger.error("Expected spike to be rejected, got: " + (lap.lapAvgSpeedKmh as Float).toString());
            return false;
        }
        lap.update(1050, 20.0, 10.0, 220, true);
        if (lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 36.0).abs() > 0.2) {
            logger.error("Expected ~36.0 km/h after valid sample");
            return false;
        }
        logger.debug("LapEngine spike guard passed");
        return true;
    }

    (:test)
    function testLapResetWithFreshBoundary(logger as Test.Logger) as Boolean {
        var lap = new LapEngine();
        lap.update(1000, 100.0, 10.0, 250, true);
        lap.update(2000, 110.0, 10.0, 250, true);
        lap.markLap(2500, 115.0);
        if (lap.lapAvgSpeedKmh != null || lap.lapAvgPower != null || lap.lapTimeSec != 0) {
            logger.error("Expected markLap() to reset lap metrics");
            return false;
        }
        lap.update(3500, 125.0, 8.0, 180, true);
        if (lap.lapAvgPower != 180 || lap.lapDistanceKm == null || ((lap.lapDistanceKm as Float) - 0.01).abs() > 0.002) {
            logger.error("Expected fresh lap boundary distance 0.01 km & power 180");
            return false;
        }
        logger.debug("Lap fresh boundary passed");
        return true;
    }

    (:test)
    function testPowerRollbackAndZeroVsNull(logger as Test.Logger) as Boolean {
        var pe = new PowerEngine(245, 3);
        pe.update(0, 1000, true);
        if (pe.displayPower != 0 || pe.currentZone != 0) {
            logger.error("Expected valid 0W to display 0 with zone 0");
            return false;
        }
        pe.update(null, 2000, true);
        if (pe.displayPower != null) {
            logger.error("Expected null sensor to clear displayPower");
            return false;
        }
        // Time rollback (e.g. FIT seek) must NOT freeze power
        pe.update(250, 5000, true);
        pe.update(260, 2000, true);
        if (pe.displayPower != 260) {
            logger.error("Expected power to recover immediately after time rollback");
            return false;
        }
        // Window switch 3s -> 1s -> 3s clears short window
        pe.setConfig(245, 1);
        if (!pe.windowLabel.equals("1s") || pe.displayPower != null) {
            logger.error("Expected window switch to clear short buffer and set '1s'");
            return false;
        }
        pe.setConfig(245, 3);
        for (var t = 1; t <= 32; t += 1) {
            pe.update(300, t * 1000, true);
        }
        if (pe.normalizedPower != 300) {
            logger.error("Expected constant 300W NP == 300, got: " + pe.normalizedPower);
            return false;
        }
        pe.resetAll();
        if (pe.normalizedPower != null || pe.displayPower != null) {
            logger.error("Expected resetAll() to clear NP & power");
            return false;
        }
        logger.debug("Power rollback, 0W/null, and NP tests passed");
        return true;
    }

    (:test)
    function testWPrimeDifferentialAndCpHold(logger as Test.Logger) as Boolean {
        // Drain W' to 50% (CP=200, W'=10000 -> 300W for 50s = -5000J = 50%)
        var wp = new WPrimeEngine(200, 10000);
        for (var s = 1; s <= 51; s += 1) {
            wp.update(300, s * 1000, true);
        }
        if (wp.percent != 50) {
            logger.error("Expected 50% after 50s at CP+100W, got: " + wp.percent);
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
        // Updating W' capacity from 10kJ -> 20kJ preserves 50% ratio
        wp.setConfig(200, 20000);
        if (wp.percent != 50) {
            logger.error("Expected capacity resize to preserve 50% ratio, got: " + wp.percent);
            return false;
        }
        // Riding below CP (100W) recovers W'
        for (var s = 113; s <= 150; s += 1) {
            wp.update(100, s * 1000, true);
        }
        if (wp.percent == null || (wp.percent as Number) <= 50) {
            logger.error("Expected recovery below CP");
            return false;
        }
        wp.reset();
        if (wp.percent != 100 || wp.isLowReserve) {
            logger.error("Expected reset() to restore 100%");
            return false;
        }
        logger.debug("WPrime differential & P==CP hold tests passed");
        return true;
    }

    (:test)
    function testGradeSlowClimbAndJumpGuard(logger as Test.Logger) as Boolean {
        var ge = new GradeEngine();
        // Slow steep climb at 1.6 m/s (5.76 km/h, inside old 5.4-6.26 km/h dead zone!), 10% grade
        var dist = 0.0;
        var alt = 100.0;
        for (var s = 1; s <= 35; s += 1) {
            dist += 1.6;
            alt += 0.16; // 10% grade
            ge.update(alt, dist, 1.6, s * 1000, true);
        }
        if (ge.gradePercent == null || ((ge.gradePercent as Float) - 10.0).abs() > 1.0) {
            logger.error("Expected ~10% grade during 5.76 km/h slow climb");
            return false;
        }
        // Barometer calibration jump (+20m in 1s) must reset and clear stale grade
        ge.update(alt + 20.0, dist + 2.0, 2.0, 36000, true);
        if (ge.gradePercent != null) {
            logger.error("Expected barometer jump to reset stale grade");
            return false;
        }
        logger.debug("GradeEngine slow climb & jump guard passed");
        return true;
    }

    (:test)
    function testMidActivitySeedAndNpStale(logger as Test.Logger) as Boolean {
        // Mid-activity takeover at 40 min / 20 km must seed lap baseline to 0s / 0.0km
        var lap = new LapEngine();
        lap.seedFrom(2400000, 20000.0);
        lap.update(2401000, 20010.0, 10.0, 220, true);
        if (lap.lapTimeSec != 1 || lap.lapDistanceKm == null || ((lap.lapDistanceKm as Float) - 0.01).abs() > 0.002) {
            logger.error("Expected mid-activity seedFrom to yield 1s / 0.01km");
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
