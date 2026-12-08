import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.Test;
import Toybox.UserProfile;

// Regression tests run inside the official Garmin Edge 540 Simulator VM (monkeyc -t / monkeydo -t)
module SpeedSanityTest {
    (:test)
    function testHrZonesSanityAndMonotonicGuard(logger as Test.Logger) as Boolean {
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
        lap.update(50, 10.0, 500.0, null, 200, null, 0, true);
        if (lap.lapAvgSpeedKmh != null) {
            logger.error("Expected seed tick to leave lapAvgSpeedKmh null");
            return false;
        }
        lap.update(1050, 100.0, 500.0, 500.0, 200, null, 0, true); // 90m/s & 500m/s spike -> rejected
        if (lap.lapAvgSpeedKmh != null) {
            logger.error("Expected spike to be rejected, got: " + (lap.lapAvgSpeedKmh as Float).toString());
            return false;
        }
        // Lap 1 aligns with nativeAvgSpeed=9.5 m/s (34.2 km/h) & nativeAvgPower=215W
        lap.update(2050, 110.0, 10.0, 9.5, 220, 215, 2, true);
        if (lap.lapAvgPower != 215 || lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 34.2).abs() > 0.1) {
            logger.error("Expected Lap 1 nativeAvgPower=215 & nativeAvgSpeed=34.2 km/h");
            return false;
        }
        logger.debug("LapEngine spike guard & Lap 1 native alignment passed");
        return true;
    }

    (:test)
    function testLapResetWithFreshAndNullBoundary(logger as Test.Logger) as Boolean {
        var lap = new LapEngine();
        lap.update(1000, 100.0, 10.0, 10.0, 250, 250, 10, true);
        lap.update(2000, 110.0, 10.0, 10.0, 250, 250, 15, true);
        // Sub-second lap mark with exact fresh boundary -> switches to Lap 2+ local speed & power
        lap.markLap(2500, 115.0, 18);
        if (lap.lapAvgSpeedKmh != null || lap.lapAvgPower != null || lap.lapTimeSec != 0 || lap.lapAscentM != 0) {
            logger.error("Expected markLap() to reset lap metrics");
            return false;
        }
        lap.update(3000, 120.0, 10.0, 5.0, 180, 240, 23, true); // Lap 2 ignores ride nativeAvgSpeed=5 & nativeAvgPower=240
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
        lap.update(5000, 130.0, 10.0, 10.0, 200, 220, 30, true);
        if (lap.lapAscentM != 0) {
            logger.error("Expected first valid post-lap tick to seed lapAscentM=0, got: " + lap.lapAscentM);
            return false;
        }
        lap.update(6000, 140.0, 10.0, 10.0, 200, 220, 34, true);
        if (lap.lapAscentM != 4) {
            logger.error("Expected lapAscentM=4 after +4m climb, got: " + lap.lapAscentM);
            return false;
        }
        // Auto Pause + 1s timer snap-back (6000 -> 5000): lapTime tracks live timer & snap-back does not double-count 500W
        lap.update(6000, 140.0, 0.0, 10.0, 0, 220, 34, false);
        lap.update(5000, 140.0, 0.0, 10.0, 500, 220, 34, true);
        if (lap.lapTimeSec != 1 || lap.lapAvgPower != 200) {
            logger.error("Expected snap-back lapTimeSec=1 & power preserved at 200, got t=" + lap.lapTimeSec + " p=" + lap.lapAvgPower);
            return false;
        }
        // Resume past high-water mark (7000ms): exact lapAvgSpeedKmh = 20m / 3s = 24.0 km/h
        lap.update(7000, 150.0, 10.0, 10.0, 200, 220, 34, true);
        if (lap.lapAvgSpeedKmh == null || ((lap.lapAvgSpeedKmh as Float) - 24.0).abs() > 0.2) {
            logger.error("Expected pause-resilient exact lapAvgSpeedKmh ~24.0, got: " + lap.lapAvgSpeedKmh);
            return false;
        }
        logger.debug("Lap fresh, null boundary, snap-back & pause-resilient avg passed");
        return true;
    }

    (:test)
    function testPowerTimeBucketsRollbackAndFtpRefresh(logger as Test.Logger) as Boolean {
        var pe = new PowerEngine(250, 3);
        pe.update(0, 1000, true);
        if (pe.displayPower != 0 || pe.currentZone != 0) {
            logger.error("Expected valid 0W to display 0 with zone 0");
            return false;
        }
        pe.update(null, 1000, true);
        if (pe.displayPower != null) {
            logger.error("Expected same-tick null sensor to clear displayPower");
            return false;
        }
        pe.resetAll();
        for (var t = 1; t <= 16; t += 1) {
            pe.update(310, t * 2000, true); // 310 / 250 = 1.24 -> Z6
        }
        if (pe.normalizedPower != 310 || pe.currentZone != 6) {
            logger.error("Expected 2s-bucketed NP=310 & Z6, got NP=" + pe.normalizedPower + " Z=" + pe.currentZone);
            return false;
        }
        pe.update(180, 32000, false);
        if (pe.displayPower != 180 || pe.npStale) {
            logger.error("Expected pause to keep live displayPower=180 and freeze NP");
            return false;
        }
        pe.update(310, 30000, true);
        if (pe.normalizedPower != 310) {
            logger.error("Expected <=10s Auto Pause snap-back to preserve NP=310, got: " + pe.normalizedPower);
            return false;
        }
        pe.update(400, 33000, true);
        if (pe.npStale || pe.normalizedPower == null || (pe.normalizedPower as Number) <= 310) {
            logger.error("Expected NP to immediately reflect post-pause 400W");
            return false;
        }
        pe.setConfig(400, 3);
        if (pe.currentZone != 4) {
            logger.error("Expected immediate zone refresh to Z4 (400/400), got: " + pe.currentZone);
            return false;
        }
        pe.update(260, 2000, true);
        if (pe.displayPower != 260 || pe.normalizedPower != null) {
            logger.error("Expected rollback to clear old NP and show fresh 260W");
            return false;
        }
        pe.setConfig(250, 1);
        if (!pe.windowLabel.equals("1s") || pe.displayPower != null) {
            logger.error("Expected window switch to clear short buffer and set '1s'");
            return false;
        }
        logger.debug("Power time-bucket, rollback & FTP refresh tests passed");
        return true;
    }

    (:test)
    function testWPrimeDifferentialPauseRecoveryAndRollback(logger as Test.Logger) as Boolean {
        var wp = new WPrimeEngine(200, 10000);
        for (var s = 1; s <= 51; s += 1) {
            wp.update(300, s * 1000, s * 1000, true, false);
        }
        if (!wp.isEnabled || wp.percent != 50) {
            logger.error("Expected enabled & 50% after 50s at CP+100W, got: " + wp.percent);
            return false;
        }
        // Riding at P == CP for 60s MUST NOT recover W'
        for (var s = 52; s <= 112; s += 1) {
            wp.update(200, s * 1000, s * 1000, true, false);
        }
        if (wp.percent != 50) {
            logger.error("Expected W' to hold strictly at 50% when P==CP, got: " + wp.percent);
            return false;
        }
        // Long manual café rest (10 min single sleep step = 600000ms) MUST recover W' cleanly to ~100%
        wp.update(0, 112000, 112000, false, true);
        wp.update(0, 112000, 712000, false, true);
        if ((wp.percent as Number) < 99) {
            logger.error("Expected 10-min sleep pause step to recover W' to ~100%, got: " + wp.percent);
            return false;
        }
        // First active resume second with 1200W sprint (-1000J = -10%) MUST NOT be skipped!
        wp.update(1200, 113000, 713000, true, false);
        if ((wp.percent as Number) > 92) {
            logger.error("Expected first post-pause sprint second to deplete W' to ~90%, got: " + wp.percent);
            return false;
        }
        // Disable W' then re-enable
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
        // Real >10s rollback restores 100%
        wp.update(400, 120000, 720000, true, false);
        wp.update(400, 125000, 725000, true, false);
        wp.update(400, 10000, 10000, true, false);
        if (wp.percent != 100) {
            logger.error("Expected time rollback to reset W' to 100%, got: " + wp.percent);
            return false;
        }
        logger.debug("WPrime differential, 10-min pause recovery, resume sprint & rollback passed");
        return true;
    }

    (:test)
    function testGradeFast25mWindowJitterPauseAndJumpGuard(logger as Test.Logger) as Boolean {
        var ge = new GradeEngine();
        // Faster 25m window: climbing 30m at 1.0 m/s (3.6 km/h, 15% wall!) already produces ~15% grade!
        var dist = 0.0;
        var alt = 100.0;
        for (var s = 1; s <= 32; s += 1) {
            dist += 1.0;
            alt += 0.15;
            ge.update(alt, dist, 1.0, s * 1000, true);
        }
        if (ge.gradePercent == null || ((ge.gradePercent as Float) - 15.0).abs() > 1.0) {
            logger.error("Expected ~15% grade within 32m on faster 25m window, got: " + ge.gradePercent);
            return false;
        }
        // Single 1s null altitude blip & tiny -0.2m GPS jitter MUST NOT wipe grade!
        ge.update(null, dist, 1.0, 33000, true);
        ge.update(alt, dist - 0.2, 1.0, 34000, true);
        if (ge.gradePercent == null || ((ge.gradePercent as Float) - 15.0).abs() > 1.0) {
            logger.error("Expected brief 1s null/jitter not to blank grade");
            return false;
        }
        // Auto Pause (!isRecording) MUST clear buffer
        ge.update(alt, dist, 0.0, 34000, false);
        ge.update(alt + 0.15, dist + 2.0, 2.0, 35000, true);
        if (ge.gradePercent != null) {
            logger.error("Expected Auto Pause to reset grade buffer until 25m post-resume");
            return false;
        }
        // Barometer calibration jump (+20m in 1s) must reset and clear stale grade
        for (var s2 = 36; s2 <= 55; s2 += 1) {
            dist += 2.0;
            alt += 0.2;
            ge.update(alt, dist, 2.0, s2 * 1000, true);
        }
        ge.update(alt + 20.0, dist + 2.0, 2.0, 56000, true);
        if (ge.gradePercent != null) {
            logger.error("Expected barometer jump to reset stale grade");
            return false;
        }
        logger.debug("GradeEngine 25m window, jitter tolerance, pause & jump guard passed");
        return true;
    }

    (:test)
    function testCheckpointPersistenceAndNpStale(logger as Test.Logger) as Boolean {
        // 1. Round-trip NP, W', and Lap state through Toybox.Application.Storage!
        var pe = new PowerEngine(250, 3);
        for (var t = 1; t <= 31; t += 1) {
            pe.update(250, t * 1000, true);
        }
        var wp = new WPrimeEngine(200, 10000);
        for (var s = 1; s <= 26; s += 1) {
            wp.update(300, s * 1000, s * 1000, true, false); // -2500J = 75%
        }
        var lap = new LapEngine();
        lap.markLap(10000, 500.0, 20);
        lap.update(20000, 600.0, 10.0, 10.0, 240, 200, 25, true);

        var npArr = pe.exportNpState();
        var wpArr = wp.exportState();
        var lpArr = lap.exportState();
        var ckpt = {
            "np4" => npArr[0], "npc" => npArr[1], "npv" => npArr[2], "npt" => npArr[3],
            "wb" => wpArr[0], "wt" => wpArr[1],
            "lt" => lpArr[0], "ld" => lpArr[1], "la" => lpArr[2],
            "lps" => lpArr[3], "lpt" => lpArr[4], "l1" => lpArr[5], "ll" => lpArr[6]
        };
        Storage.setValue("vg_test_ckpt", ckpt as Storage.ValueType);
        var loaded = Storage.getValue("vg_test_ckpt") as Dictionary;
        Storage.deleteValue("vg_test_ckpt");

        var peRestored = new PowerEngine(250, 3);
        peRestored.restoreNpState(loaded.get("np4") as Double?, loaded.get("npc") as Number?, loaded.get("npv") as Number?, loaded.get("npt") as Number?);
        var wpRestored = new WPrimeEngine(200, 10000);
        wpRestored.restoreState(loaded.get("wb") as Float?, loaded.get("wt") as Number?);
        var lapRestored = new LapEngine();
        lapRestored.restoreState(
            loaded.get("lt") as Number?, loaded.get("ld") as Float?, loaded.get("la") as Number?,
            loaded.get("lps") as Double?, loaded.get("lpt") as Double?, loaded.get("l1") as Boolean?, loaded.get("ll") as Number?
        );
        lapRestored.update(30000, 700.0, 10.0, 10.0, 240, 200, 32, true);

        if (peRestored.normalizedPower != 250 || wpRestored.percent != 75 ||
            lapRestored.lapTimeSec != 20 || lapRestored.lapAscentM != 12) {
            logger.error("Expected Storage checkpoint round-trip NP=250, W'=75%, lapTime=20s, lapAscent=12m");
            return false;
        }

        // 2. Brief 1s ANT+ blip preserves 30s buffer; >5s disconnect sets npStale=true
        pe.update(null, 32000, true);
        if (pe.npStale) {
            logger.error("Expected 1s ANT+ blip to preserve 30s buffer without marking npStale");
            return false;
        }
        for (var d = 33; d <= 38; d += 1) {
            pe.update(null, d * 1000, true);
        }
        if (!pe.npStale) {
            logger.error("Expected npStale=true after >5s power disconnect");
            return false;
        }
        for (var t2 = 39; t2 <= 69; t2 += 1) {
            pe.update(250, t2 * 1000, true);
        }
        if (pe.npStale) {
            logger.error("Expected npStale=false after 30 valid recovery samples");
            return false;
        }
        // 3. Same-second jitter must not double-count into 30s NP
        var pe2 = new PowerEngine(250, 3);
        for (var j = 1; j <= 28; j += 1) {
            pe2.update(200, j * 1000, true);
        }
        pe2.update(200, 29520, true);
        pe2.update(200, 29990, true);
        if (pe2.normalizedPower != null) {
            logger.error("Expected same-second jitter not to double-count into 30s NP prematurely");
            return false;
        }
        pe2.update(200, 30000, true);
        if (pe2.normalizedPower != 200) {
            logger.error("Expected NP=200 on exact 30th integer second");
            return false;
        }
        logger.debug("Storage checkpoint round-trip, brief blip, npStale & jitter bucket tests passed");
        return true;
    }

    (:test)
    function testExtremeGlancePaletteFontsAndLap1State(logger as Test.Logger) as Boolean {
        // 1. Verify pure-white MIP Day substrate, obsidian top bar, sculpted deck & exact MIP dark DAY_ZONE_COLORS
        if (LayoutMetrics.DAY_BG != 0xFFFFFF || LayoutMetrics.DAY_FG != 0x000000 ||
            LayoutMetrics.DAY_BAR_BG != 0x111111 || LayoutMetrics.DAY_DECK_BG != 0xF2F2EE) {
            logger.error("Expected pure white/black MIP Day substrate, obsidian top bar & soft deck");
            return false;
        }
        var expectedDay = [0x555555, 0x0055AA, 0x007722, 0xAA5500, 0xCC3300, 0xAA0000, 0x660088];
        if (LayoutMetrics.DAY_ZONE_COLORS.size() != 7 || LayoutMetrics.NIGHT_ZONE_COLORS.size() != 7) {
            logger.error("Expected 7-segment Day & Night zone palettes");
            return false;
        }
        for (var i = 0; i < 7; i += 1) {
            if (LayoutMetrics.DAY_ZONE_COLORS[i] != expectedDay[i]) {
                logger.error("Unexpected DAY_ZONE_COLORS[" + i + "]");
                return false;
            }
        }
        // 2. Verify Lap 1 vs Lap 2+ flag drives Speed sub-row deduplication cleanly
        var lap = new LapEngine();
        if (!lap.isLap1()) {
            logger.error("Expected fresh LapEngine to report isLap1()=true");
            return false;
        }
        lap.markLap(10000, 100.0, 5);
        if (lap.isLap1()) {
            logger.error("Expected marked lap to report isLap1()=false");
            return false;
        }
        lap.resetAll();
        if (!lap.isLap1()) {
            logger.error("Expected resetAll() to restore isLap1()=true");
            return false;
        }
        logger.debug("Extreme-glance MIP palette & Lap 1 state guard passed");
        return true;
    }
}
