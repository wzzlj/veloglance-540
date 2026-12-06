import Toybox.Activity;
import Toybox.Application.Properties;
import Toybox.Application.Storage;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.UserProfile;
import Toybox.WatchUi;

// VeloGlanceView: Edge 540 Complex DataField (246 x 322 px) — v2.0
// Clean notch-free top bar, green/red D3 pace bar, Option A ClimbPro grade wedge,
// 7-segment P2 bar, zone-colored Power hero, inline NP/LP/W', enlarged HR (with zone inside)
// & rotating Crank icons, and collision-guarded Lap/Ride bottom bar.
class VeloGlanceView extends WatchUi.DataField {
    private var _powerEngine as PowerEngine;
    private var _wPrimeEngine as WPrimeEngine;
    private var _gradeEngine as GradeEngine;
    private var _lapEngine as LapEngine;

    // Resolved fonts (VectorFont when supported, otherwise native fonts with budget guards)
    private var _fPower as Graphics.FontType = Graphics.FONT_NUMBER_THAI_HOT;
    private var _fSpeed as Graphics.FontType = Graphics.FONT_NUMBER_HOT;
    private var _fHrCad as Graphics.FontType = Graphics.FONT_NUMBER_MEDIUM;
    private var _fGrade as Graphics.FontType = Graphics.FONT_NUMBER_MILD;
    private var _fSubVal as Graphics.FontType = Graphics.FONT_MEDIUM;
    private var _fSpdSub as Graphics.FontType = Graphics.FONT_MEDIUM;
    private var _fEdge as Graphics.FontType = Graphics.FONT_MEDIUM;
    private var _fBottom as Graphics.FontType = Graphics.FONT_SMALL;
    private var _fLbl as Graphics.FontType = Graphics.FONT_SMALL;
    private var _fHrZone as Graphics.FontType = Graphics.FONT_XTINY;
    private var _fMicro as Graphics.FontType = Graphics.FONT_XTINY;
    private var _fUnitBold as Graphics.FontType = Graphics.FONT_MEDIUM;

    // Cached render state (populated in compute, read in onUpdate)
    private var _speedKmh as Float? = null;
    private var _avgSpeedKmh as Float? = null;
    private var _speedDeltaKmh as Float? = null;
    private var _showD3 as Boolean = false;
    private var _heartRate as Number? = null;
    private var _hrZone as Number = 0; // 0 = unavailable, 1..5 = Z1..Z5
    private var _hrZones as Array<Number> = [95, 115, 134, 152, 171, 190];
    private var _cadence as Number? = null;
    private var _distanceKm as Float? = null;
    private var _ascentM as Number? = null;
    private var _timerSec as Number = 0;

    // Spike-filtered segment distance/time ride speed accumulator (consistent with distance & timer)
    private var _rideValidDistM as Double = 0.0d;
    private var _rideValidTimeMs as Double = 0.0d;
    private var _lastSpeedTimerMs as Number = -1;
    private var _maxSeenTimerMs as Number = -1;
    private var _lastRideDistM as Float? = null;
    private var _baselineReady as Boolean = false;
    private var _lapExplicitlyMarked as Boolean = false;
    private var _lastCheckpointMs as Number = -1;
    private const CHECKPOINT_KEY = "vg_ckpt_v1";
    private const CHECKPOINT_INTERVAL_MS = 30000;
    private var _is24Hour as Boolean = true;

    // Cached canvas size, font heights, constant label widths & measurement-driven Y coordinates
    private var _metricsCached as Boolean = false;
    private var _canvasW as Number = LayoutMetrics.CANVAS_W;
    private var _canvasH as Number = LayoutMetrics.CANVAS_H;
    private var _d3Y as Number = LayoutMetrics.D3_Y;
    private var _speedY as Number = 39;
    private var _spdSubY as Number = 92;
    private var _p2BaseY as Number = LayoutMetrics.P2_BASE_Y;
    private var _powerY as Number = 146;
    private var _powerSubY as Number = 213;
    private var _hrY as Number = 247;
    private var _bottomY as Number = 296;
    private var _hPower as Number = 66;
    private var _hSpeed as Number = 44;
    private var _hHrCad as Number = 32;
    private var _hGrade as Number = 23;
    private var _hSubVal as Number = 18;
    private var _hSpdSub as Number = 18;
    private var _hEdge as Number = 18;
    private var _hBottom as Number = 16;
    private var _hLbl as Number = 12;
    private var _hHrZone as Number = 14;
    private var _hMicro as Number = 11;
    private var _hUnitBold as Number = 18;
    private var _wUnitCol as Number = 16;
    private var _wLpMicro as Number = 14;
    private var _wAvgMicro as Number = 24;
    private var _wNpMicro as Number = 16;
    private var _wWPrimeMicro as Number = 14;
    private var _wSlashMicro as Number = 6;
    private var _wSlashEdge as Number = 8;
    private var _wSlashBottom as Number = 7;

    function initialize() {
        DataField.initialize();
        _powerEngine = new PowerEngine(250, 3);
        _wPrimeEngine = new WPrimeEngine(250, 20000);
        _gradeEngine = new GradeEngine();
        _lapEngine = new LapEngine();
        initFonts();
        loadHrZones();
        reloadSettings();
    }

    private function loadVec(faces as Array<String>, size as Number, fallback as Graphics.FontType) as Graphics.FontType {
        if (Graphics has :getVectorFont) {
            var vf = Graphics.getVectorFont({ :face => faces, :size => size });
            if (vf != null) {
                return vf;
            }
        }
        return fallback;
    }

    private function initFonts() as Void {
        var numFaces = [
            "Garmin_Roboto_Bold",
            "RobotoBold",
            "Roboto-Bold",
            "BionicBold",
            "RobotoCondensedBold",
            "DejaVuSans_Cd_SemiBold_WGL4",
            "Roboto-Medium"
        ];
        var txtFaces = [
            "DejaVuSans_Cd_SemiBold_WGL4",
            "Roboto-Medium",
            "RobotoRegular",
            "Garmin_Roboto_Bold"
        ];

        // Refined typographic hierarchy:
        // Power (66) > Speed (44) > HR/Cad (32) > Grade (23) > Secondary & Edge bars (18)
        _fPower    = loadVec(numFaces, 66, Graphics.FONT_NUMBER_THAI_HOT);
        _fSpeed    = loadVec(numFaces, 44, Graphics.FONT_NUMBER_HOT);
        _fHrCad    = loadVec(numFaces, 32, Graphics.FONT_NUMBER_MEDIUM);
        _fGrade    = loadVec(numFaces, 23, Graphics.FONT_NUMBER_MILD);
        _fSubVal   = loadVec(numFaces, 18, Graphics.FONT_MEDIUM);
        _fSpdSub   = loadVec(numFaces, 18, Graphics.FONT_MEDIUM);
        _fEdge     = loadVec(txtFaces, 18, Graphics.FONT_MEDIUM);
        _fBottom   = loadVec(txtFaces, 16, Graphics.FONT_SMALL);
        _fLbl      = loadVec(txtFaces, 12, Graphics.FONT_SMALL);
        _fHrZone   = loadVec(numFaces, 14, Graphics.FONT_XTINY);
        _fMicro    = loadVec(txtFaces, 11, Graphics.FONT_XTINY);
        _fUnitBold = loadVec(numFaces, 18, Graphics.FONT_MEDIUM);
    }

    private function isValidHrZones(z as Array<Number>?) as Boolean {
        if (z == null || z.size() < 6 || z[0] <= 0 || z[5] > 230) {
            return false;
        }
        // Strictly monotonic check catches Garmin's uninitialized 0xFF (255) sport MaxHR bug
        // (e.g. [128, 153, 179, 204, 230, 185] where z[4] > z[5]).
        for (var i = 0; i < 5; i += 1) {
            if (z[i] >= z[i + 1]) {
                return false;
            }
        }
        return true;
    }

    private function loadHrZones() as Void {
        if (UserProfile has :getHeartRateZones) {
            var sport = (UserProfile has :getCurrentSport)
                ? UserProfile.getCurrentSport()
                : UserProfile.HR_ZONE_SPORT_BIKING;
            var z = UserProfile.getHeartRateZones(sport);
            if (!isValidHrZones(z)) {
                z = UserProfile.getHeartRateZones(UserProfile.HR_ZONE_SPORT_GENERIC);
            }
            if (isValidHrZones(z)) {
                _hrZones = z;
            }
        }
    }

    // Any active HR (> 0) maps cleanly to Z1..Z5; boundary integers roll up to the higher zone.
    private function resolveHrZone(hr as Number?) as Number {
        if (hr == null || hr <= 0) {
            return 0;
        }
        if (hr < _hrZones[1]) { return 1; }
        if (hr < _hrZones[2]) { return 2; }
        if (hr < _hrZones[3]) { return 3; }
        if (hr < _hrZones[4]) { return 4; }
        return 5;
    }

    function reloadSettings() as Void {
        var ftp = Properties.getValue("fallbackFtp") as Number?;
        var enableWp = Properties.getValue("enableWPrime") as Boolean?;
        var cp = Properties.getValue("criticalPower") as Number?;
        var wPrime = Properties.getValue("wPrimeJoules") as Number?;
        var win = Properties.getValue("powerWindow") as Number?;
        if (ftp == null || ftp <= 0) { ftp = 250; }
        _powerEngine.setConfig(ftp, (win != null) ? win : 3);

        // Dedicated toggle prevents stale 0 values in legacy .SET files from silently disabling W';
        // CP = 0 means follow FTP so updating FTP automatically updates CP.
        if (enableWp != null && !(enableWp as Boolean)) {
            _wPrimeEngine.setConfig(null, null);
        } else {
            var cpVal = (cp != null && cp > 0) ? cp : ftp;
            var wpVal = (wPrime != null && wPrime > 0) ? wPrime : 20000;
            _wPrimeEngine.setConfig(cpVal, wpVal);
        }
        loadHrZones();
    }

    function onLayout(dc as Graphics.Dc) as Void {
        cacheMetrics(dc);
    }

    private function cacheMetrics(dc as Graphics.Dc) as Void {
        _canvasW = dc.getWidth();
        _canvasH = dc.getHeight();
        _is24Hour = System.getDeviceSettings().is24Hour;
        _hPower    = dc.getFontHeight(_fPower);
        _hSpeed    = dc.getFontHeight(_fSpeed);
        _hHrCad    = dc.getFontHeight(_fHrCad);
        _hGrade    = dc.getFontHeight(_fGrade);
        _hSubVal   = dc.getFontHeight(_fSubVal);
        _hSpdSub   = dc.getFontHeight(_fSpdSub);
        _hEdge     = dc.getFontHeight(_fEdge);
        _hBottom   = dc.getFontHeight(_fBottom);
        _hLbl      = dc.getFontHeight(_fLbl);
        _hHrZone   = dc.getFontHeight(_fHrZone);
        _hMicro    = dc.getFontHeight(_fMicro);
        _hUnitBold = dc.getFontHeight(_fUnitBold);

        var kmW = dc.getTextWidthInPixels("km", _fMicro);
        var hW  = dc.getTextWidthInPixels("/h", _fMicro);
        _wUnitCol     = (kmW > hW) ? kmW : hW;
        _wLpMicro     = dc.getTextWidthInPixels("LP", _fMicro);
        _wAvgMicro    = dc.getTextWidthInPixels("AVG", _fMicro);
        _wNpMicro     = dc.getTextWidthInPixels("NP", _fMicro);
        _wWPrimeMicro = dc.getTextWidthInPixels("W'", _fMicro);
        _wSlashMicro  = dc.getTextWidthInPixels("/", _fMicro);
        _wSlashEdge   = dc.getTextWidthInPixels("/", _fEdge);
        _wSlashBottom = dc.getTextWidthInPixels("/", _fBottom);

        // Measurement-driven vertical coordinates (zero overlap on both WW vector & APAC bitmap fonts)
        var topBarH = _hEdge + 7;
        _d3Y = topBarH + 6;
        if (_d3Y < LayoutMetrics.D3_Y) { _d3Y = LayoutMetrics.D3_Y; }
        _speedY = _d3Y + 7;
        _spdSubY = _speedY + _hSpeed + 2;
        if (_spdSubY < 92) { _spdSubY = 92; }

        _p2BaseY = _spdSubY + _hSpdSub + LayoutMetrics.P2_ACTIVE_H + 5;
        if (_p2BaseY < LayoutMetrics.P2_BASE_Y) { _p2BaseY = LayoutMetrics.P2_BASE_Y; }

        _bottomY = _canvasH - LayoutMetrics.MARGIN_Y - _hBottom;
        _hrY = _bottomY - _hHrCad - 8;

        // No NP triangle under P2 bar -> clean 4px top margin for Power block
        var midTop = _p2BaseY + 4;
        var midAvail = _hrY - midTop - 4;
        var powerBlockH = _hPower + 3 + _hSubVal;

        // Vertical budget guard for taller APAC bitmap fonts: step down Power / SubVal font so rows never intrude
        if (midAvail < powerBlockH) {
            if (_fSubVal == Graphics.FONT_MEDIUM) {
                _fSubVal = Graphics.FONT_SMALL;
                _hSubVal = dc.getFontHeight(_fSubVal);
                powerBlockH = _hPower + 3 + _hSubVal;
            }
            if (midAvail < powerBlockH && _fPower == Graphics.FONT_NUMBER_THAI_HOT) {
                _fPower = Graphics.FONT_NUMBER_HOT;
                _hPower = dc.getFontHeight(_fPower);
                powerBlockH = _hPower + 3 + _hSubVal;
            }
        }

        var powerPad = (midAvail > powerBlockH) ? ((midAvail - powerBlockH) / 2) : 0;
        _powerY = midTop + powerPad;
        _powerSubY = _powerY + _hPower + 3;
        if (_powerSubY + _hSubVal > _hrY - 2) {
            _powerSubY = _hrY - _hSubVal - 2;
        }

        _metricsCached = true;
    }

    private function clearCheckpoint() as Void {
        _lastCheckpointMs = -1;
        try {
            Storage.deleteValue(CHECKPOINT_KEY);
        } catch (e) {
            // Ignore storage errors on constrained devices
        }
    }

    private function saveCheckpoint(startSec as Number, timerMs as Number) as Void {
        var np = _powerEngine.exportNpState();
        var wp = _wPrimeEngine.exportState();
        var lp = _lapEngine.exportState();
        var payload = {
            "s" => startSec,
            "t" => timerMs,
            "np4" => np[0],
            "npc" => np[1],
            "npv" => np[2],
            "npt" => np[3],
            "wb" => wp[0],
            "wt" => wp[1],
            "lt" => lp[0],
            "ld" => lp[1],
            "la" => lp[2],
            "lps" => lp[3],
            "lpt" => lp[4],
            "l1" => lp[5],
            "ll" => lp[6]
        };
        try {
            Storage.setValue(CHECKPOINT_KEY, payload as Storage.ValueType);
            _lastCheckpointMs = timerMs;
        } catch (e) {
            // Never disrupt rendering if storage write fails
        }
    }

    private function tryRestoreCheckpoint(startSec as Number, timerMs as Number) as Boolean {
        try {
            var raw = Storage.getValue(CHECKPOINT_KEY);
            if (!(raw instanceof Dictionary)) {
                return false;
            }
            var d = raw as Dictionary;
            var savedStart = d.get("s") as Number?;
            var savedTimer = d.get("t") as Number?;
            if (savedStart == null || savedTimer == null || savedStart != startSec || savedTimer > (timerMs + 10000)) {
                return false;
            }
            _powerEngine.restoreNpState(
                d.get("np4") as Double?,
                d.get("npc") as Number?,
                d.get("npv") as Number?,
                d.get("npt") as Number?
            );
            _wPrimeEngine.restoreState(
                d.get("wb") as Float?,
                d.get("wt") as Number?
            );
            _lapEngine.restoreState(
                d.get("lt") as Number?,
                d.get("ld") as Float?,
                d.get("la") as Number?,
                d.get("lps") as Double?,
                d.get("lpt") as Double?,
                d.get("l1") as Boolean?,
                d.get("ll") as Number?
            );
            _lastCheckpointMs = savedTimer;
            return true;
        } catch (e) {
            return false;
        }
    }

    private function resetActivityState() as Void {
        _powerEngine.resetAll();
        _wPrimeEngine.reset();
        _lapEngine.resetAll();
        _gradeEngine.reset();
        clearCheckpoint();
        _rideValidDistM = 0.0d;
        _rideValidTimeMs = 0.0d;
        _lastSpeedTimerMs = -1;
        _maxSeenTimerMs = -1;
        _lastRideDistM = null;
        _baselineReady = false;
        _lapExplicitlyMarked = false;
        _speedKmh = null;
        _avgSpeedKmh = null;
        _speedDeltaKmh = null;
        _showD3 = false;
        _heartRate = null;
        _hrZone = 0;
        _cadence = null;
        _distanceKm = null;
        _ascentM = null;
        _timerSec = 0;
    }

    function onTimerStart() as Void {
        // Refresh HR zones once the cycling activity context is active
        loadHrZones();
    }

    function onTimerLap() as Void {
        _lapExplicitlyMarked = true;
        var info = Activity.getActivityInfo();
        var tMs = (info != null) ? info.timerTime : null;
        var distM = (info != null) ? info.elapsedDistance : null;
        var ascM = (info != null) ? info.totalAscent : null;
        _lapEngine.markLap(tMs, distM, ascM);
        if (info != null && info.startTime != null && tMs != null && tMs > 0) {
            saveCheckpoint((info.startTime as Toybox.Time.Moment).value(), tMs);
        }
    }

    function onTimerReset() as Void {
        resetActivityState();
    }

    private function isValidSpeedMps(spd as Float?) as Boolean {
        if (spd == null) { return false; }
        // Reject NaN, negative, or physically impossible cycling speeds (> 42 m/s = 151.2 km/h)
        return (spd == spd) && (spd >= 0.0) && (spd <= 42.0);
    }

    function compute(info as Activity.Info) as Void {
        var timerState = info.timerState;
        var isRecording = (timerState == Activity.TIMER_STATE_ON);
        var timerMs = info.timerTime;
        // Include BOTH Auto Pause (TIMER_STATE_PAUSED) and manual Stop-button pause (TIMER_STATE_STOPPED with timer > 0)
        var isPaused = (timerState == Activity.TIMER_STATE_PAUSED) ||
                       (timerState == Activity.TIMER_STATE_STOPPED && timerMs != null && timerMs > 0);
        var startSec = (info.startTime != null) ? (info.startTime as Toybox.Time.Moment).value() : null;

        // Unified rollback / new-activity reset using pause-independent _maxSeenTimerMs.
        // Ignore minor <= 10s Auto Pause timer snap-backs on Edge 540 so NP/W'/Lap are never wiped mid-ride!
        if (timerMs != null) {
            if (_maxSeenTimerMs > 0 && (timerMs == 0 || (_maxSeenTimerMs - timerMs) > 10000)) {
                resetActivityState();
            }
            if (timerMs > _maxSeenTimerMs) {
                _maxSeenTimerMs = timerMs;
            }
        }

        _timerSec = (timerMs != null) ? (timerMs / 1000) : 0;

        // First-compute baseline seeding: try restoring same-activity Storage checkpoint first;
        // otherwise fall back to mid-activity seedFrom (> 5s) or fresh Lap 1 reset.
        if (!_baselineReady && timerMs != null) {
            _baselineReady = true;
            if (!_lapExplicitlyMarked) {
                var restored = false;
                if (startSec != null && timerMs > 5000) {
                    restored = tryRestoreCheckpoint(startSec, timerMs);
                }
                if (!restored) {
                    if (timerMs > 5000) {
                        _lapEngine.seedFrom(timerMs, info.elapsedDistance, info.totalAscent);
                    } else {
                        _lapEngine.resetAll();
                    }
                }
            }
        }

        _powerEngine.update(info.currentPower, timerMs, isRecording);
        _wPrimeEngine.update(info.currentPower, timerMs, info.elapsedTime, isRecording, isPaused);
        _gradeEngine.update(info.altitude, info.elapsedDistance, info.currentSpeed, timerMs, isRecording);
        _lapEngine.update(timerMs, info.elapsedDistance, info.currentSpeed, info.averageSpeed, info.currentPower, info.averagePower, info.totalAscent, isRecording);

        // Low-frequency (every 30s) activity checkpoint persistence for mid-ride reload recovery
        if (isRecording && startSec != null && timerMs != null && timerMs >= 15000 &&
            (_lastCheckpointMs < 0 || (timerMs - _lastCheckpointMs) >= CHECKPOINT_INTERVAL_MS)) {
            saveCheckpoint(startSec, timerMs);
        }

        // Speed & spike-filtered segment distance/time Ride AVG Speed
        var curSpd = info.currentSpeed;
        var validCur = isValidSpeedMps(curSpd);
        _speedKmh = validCur ? ((curSpd as Float) * 3.6) : null;

        if (!isRecording) {
            // Break segment baseline on pause so resuming never integrates across paused distance
            _lastSpeedTimerMs = -1;
            _lastRideDistM = null;
        } else if (timerMs != null && timerMs > 0) {
            if (_lastSpeedTimerMs < 0) {
                // Seed clean baseline without injecting synthetic 1s weight
                _lastSpeedTimerMs = timerMs;
                _lastRideDistM = info.elapsedDistance;
            } else if (timerMs > _lastSpeedTimerMs) {
                var dtMs = timerMs - _lastSpeedTimerMs;
                var prevDist = _lastRideDistM;
                _lastSpeedTimerMs = timerMs;
                _lastRideDistM = info.elapsedDistance;
                if (dtMs <= 3000) {
                    var dtSec = dtMs.toDouble() / 1000.0d;
                    var usedDist = false;
                    if (info.elapsedDistance != null && prevDist != null) {
                        var dDist = ((info.elapsedDistance as Float) - (prevDist as Float)).toDouble();
                        if (dDist >= 0.0d && (dDist / dtSec) <= 42.0d) {
                            _rideValidDistM += dDist;
                            _rideValidTimeMs += dtMs.toDouble();
                            usedDist = true;
                        }
                    }
                    if (!usedDist && validCur) {
                        _rideValidDistM += (curSpd as Float).toDouble() * dtSec;
                        _rideValidTimeMs += dtMs.toDouble();
                    }
                }
            }
        }

        // Ride AVG Speed:
        // 1. Primary: Garmin native info.averageSpeed (exact match with Edge 540 Avg Speed across pauses/reloads)
        // 2. Secondary: elapsedDistance / timerTime (when valid & <= 42 m/s)
        // 3. Fallback: spike-filtered local segment accumulator (guards against simulator FIT seek spikes)
        var usedNativeAvg = false;
        var nativeAvg = info.averageSpeed;
        if (timerMs != null && timerMs >= 1000 && isValidSpeedMps(nativeAvg)) {
            _avgSpeedKmh = (nativeAvg as Float) * 3.6;
            usedNativeAvg = true;
        } else if (timerMs != null && timerMs >= 1000 && info.elapsedDistance != null) {
            var calcMps = ((info.elapsedDistance as Float).toDouble() / (timerMs.toDouble() / 1000.0d)).toFloat();
            if (isValidSpeedMps(calcMps)) {
                _avgSpeedKmh = calcMps * 3.6;
                usedNativeAvg = true;
            }
        }
        if (!usedNativeAvg) {
            if (_rideValidTimeMs > 0.0d) {
                _avgSpeedKmh = ((_rideValidDistM / (_rideValidTimeMs / 1000.0d)) * 3.6d).toFloat();
            } else {
                _avgSpeedKmh = null;
            }
        }

        // Gate D3 on >= 60s full-ride timer (when native avg is active) or >= 60s local coverage (fallback)
        var d3Ready = usedNativeAvg
            ? (timerMs != null && timerMs >= LayoutMetrics.D3_MIN_TIMER_MS)
            : (_rideValidTimeMs >= LayoutMetrics.D3_MIN_TIMER_MS.toDouble());
        if (isRecording && d3Ready && _speedKmh != null && _avgSpeedKmh != null) {
            _speedDeltaKmh = (_speedKmh as Float) - (_avgSpeedKmh as Float);
            _showD3 = true;
        } else {
            _speedDeltaKmh = null;
            _showD3 = false;
        }

        _heartRate = info.currentHeartRate;
        _hrZone = resolveHrZone(_heartRate);
        _cadence = info.currentCadence;

        var dist = info.elapsedDistance;
        var asc = info.totalAscent;
        _distanceKm = (dist != null) ? (dist / 1000.0) : null;
        _ascentM = (asc != null) ? asc.toNumber() : null;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        if (!_metricsCached) {
            cacheMetrics(dc);
        }
        var isNight = (getBackgroundColor() == Graphics.COLOR_BLACK);
        var bg = isNight ? LayoutMetrics.NIGHT_BG : LayoutMetrics.DAY_BG;
        var barBg = isNight ? LayoutMetrics.NIGHT_BAR_BG : LayoutMetrics.DAY_BAR_BG;
        var fg = isNight ? LayoutMetrics.NIGHT_FG : LayoutMetrics.DAY_FG;
        var muted = isNight ? LayoutMetrics.NIGHT_MUTED : LayoutMetrics.DAY_MUTED;
        var track = isNight ? LayoutMetrics.NIGHT_TRACK : LayoutMetrics.DAY_TRACK;
        var d3Fast = isNight ? LayoutMetrics.NIGHT_D3_FAST : LayoutMetrics.DAY_D3_FAST;
        var d3Slow = isNight ? LayoutMetrics.NIGHT_D3_SLOW : LayoutMetrics.DAY_D3_SLOW;

        dc.setColor(fg, bg);
        dc.clear();

        // Compact split-screen fallback when placed in a non-full-screen or narrow field
        if (_canvasH < 260 || _canvasW < 180) {
            drawCompactLayout(dc, fg, muted, track);
            return;
        }

        drawTopTimeBar(dc, fg, muted, barBg);
        drawD3PaceBar(dc, fg, track, d3Fast, d3Slow);
        drawSpeedAndGrade(dc, fg, muted, track, isNight);
        drawP2PowerZoneBar(dc, track);
        drawPowerBlock(dc, fg, muted);
        drawHrAndCadence(dc, fg, muted);
        drawBottomDistanceBar(dc, fg, muted);
    }

    // Compact layout for split-screen / narrow data fields (e.g. 246x160 or 122x100 on Edge 540)
    private function drawCompactLayout(dc as Graphics.Dc, fg as Number, muted as Number, track as Number) as Void {
        var cx = _canvasW / 2;
        var margin = (_canvasW >= 160) ? 8 : 4;
        var usableW = _canvasW - (margin * 2);
        var segGap = 2;
        var segW = (usableW - (segGap * 6)) / 7;
        if (segW < 4) { segW = 4; }

        // Mini P2 7-segment bar across top
        var curZ = _powerEngine.currentZone;
        var barBaseY = 18;
        for (var i = 0; i < LayoutMetrics.P2_SEG_COUNT; i += 1) {
            var sx = margin + i * (segW + segGap);
            var active = (curZ == (i + 1));
            var sh = active ? 11 : 4;
            dc.setColor(active ? LayoutMetrics.ZONE_COLORS[i] : track, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(sx, barBaseY - sh, segW, sh);
        }

        // Primary zone-colored Power centered with width guard for 122px narrow cells
        var pRaw = (_powerEngine.displayPower != null) ? (_powerEngine.displayPower as Number).format("%d") : "--";
        var pText = pRaw + " W";
        var powerCol = (curZ >= 1 && curZ <= LayoutMetrics.P2_SEG_COUNT) ? LayoutMetrics.ZONE_COLORS[curZ - 1] : fg;
        var pFont = (_canvasH >= 130 && _canvasW >= 160) ? _fSpeed : _fHrCad;
        if (dc.getTextWidthInPixels(pText, pFont) > usableW) {
            pText = pRaw;
        }
        if (dc.getTextWidthInPixels(pText, pFont) > usableW) {
            pFont = _fGrade;
        }
        var pH = dc.getFontHeight(pFont);
        var pY = ((_canvasH - pH) / 2) - 4;
        if (pY < 22) { pY = 22; }
        dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, pY, pFont, pText, Graphics.TEXT_JUSTIFY_CENTER);

        // Secondary compact footer: Speed | HR | W' (only when both width & height allow)
        if (_canvasH >= 110 && _canvasW >= 160) {
            var spdStr = (_speedKmh != null) ? ((_speedKmh as Float).format("%.1f") + "km/h") : "--";
            var hrStr = (_heartRate != null) ? ((_heartRate as Number).format("%d") + "bpm") : "--";
            var wStr = (_wPrimeEngine.isEnabled && _wPrimeEngine.percent != null) ? ("W'" + (_wPrimeEngine.percent as Number).format("%d") + "%") : "";
            var footer = spdStr + " / " + hrStr + ((wStr.length() > 0) ? (" / " + wStr) : "");
            var fFont = (dc.getTextWidthInPixels(footer, _fEdge) <= usableW) ? _fEdge : _fLbl;
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, _canvasH - dc.getFontHeight(fFont) - 4, fFont, footer, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    private function formatDuration(sec as Number, forceHours as Boolean) as String {
        var h = sec / 3600;
        var m = (sec % 3600) / 60;
        var s = sec % 60;
        if (forceHours || h > 0) {
            return h.format("%d") + ":" + m.format("%02d") + ":" + s.format("%02d");
        }
        return m.format("%d") + ":" + s.format("%02d");
    }

    // Top bar (v2.0): Clean notch-free status strip — Left: Clock (HH:MM) | Right: Lap / Ride (5:00 / 1:30:55)
    private function drawTopTimeBar(dc as Graphics.Dc, fg as Number, muted as Number, barBg as Number) as Void {
        var clock = System.getClockTime();
        var hr = clock.hour;
        if (!_is24Hour) {
            hr = hr % 12;
            if (hr == 0) { hr = 12; }
        }
        var clockStr = hr.format("%02d") + ":" + clock.min.format("%02d");
        var displayLapSec = (_lapEngine.lapTimeSec > _timerSec) ? _timerSec : _lapEngine.lapTimeSec;
        var lapStr = formatDuration(displayLapSec, false);
        var rideStr = formatDuration(_timerSec, true);

        var topPad = 4;
        var barH = _hEdge + 7;

        // Subtle gray top status bar background
        dc.setColor(barBg, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, 0, _canvasW, barH);

        // Width guard between left clock and right Lap/Ride group (protects APAC bitmap & 10h+ rides)
        var tFont = _fEdge;
        var slashPad = 3;
        var slashW = _wSlashEdge;
        var clockW = dc.getTextWidthInPixels(clockStr, tFont);
        var lapW = dc.getTextWidthInPixels(lapStr, tFont);
        var rideW = dc.getTextWidthInPixels(rideStr, tFont);
        var rightW = lapW + (slashPad * 2) + slashW + rideW;

        if (clockW + rightW + 8 > LayoutMetrics.BAR_W) {
            slashPad = 1;
            rightW = lapW + (slashPad * 2) + slashW + rideW;
        }
        if (clockW + rightW + 6 > LayoutMetrics.BAR_W) {
            tFont = _fLbl;
            slashW = dc.getTextWidthInPixels("/", tFont);
            rideW = dc.getTextWidthInPixels(rideStr, tFont);
        }
        var textY = topPad + ((_hEdge - dc.getFontHeight(tFont)) / 2);

        // Left: Current Clock
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(LayoutMetrics.MARGIN_X, textY, tFont, clockStr, Graphics.TEXT_JUSTIFY_LEFT);

        // Right: Lap Time / Ride Time (e.g. 5:00 / 1:30:55), right-aligned at BAR_RIGHT
        var rideX = LayoutMetrics.BAR_RIGHT - rideW;
        var slashX = rideX - slashPad - slashW;
        var lapRightX = slashX - slashPad;

        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(LayoutMetrics.BAR_RIGHT, textY, tFont, rideStr, Graphics.TEXT_JUSTIFY_RIGHT);
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(slashX, textY, tFont, "/", Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(lapRightX, textY, tFont, lapStr, Graphics.TEXT_JUSTIFY_RIGHT);
    }

    private function drawD3PaceBar(dc as Graphics.Dc, fg as Number, track as Number, d3Fast as Number, d3Slow as Number) as Void {
        var y = _d3Y;
        var h = LayoutMetrics.D3_H;
        dc.setColor(track, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(LayoutMetrics.MARGIN_X, y, LayoutMetrics.BAR_W, h);

        // Center zero marker (muted when inactive/warming up, crisp fg when D3 is active)
        dc.setColor(_showD3 ? fg : track, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(LayoutMetrics.CENTER_X - 1, y - 3, LayoutMetrics.D3_CENTER_W, LayoutMetrics.D3_CAP_H);

        if (_showD3 && _speedDeltaKmh != null) {
            var delta = _speedDeltaKmh as Float;
            if (delta.abs() >= LayoutMetrics.D3_NEUTRAL_KMH) {
                var clamped = delta;
                if (clamped > LayoutMetrics.D3_RANGE_KMH) { clamped = LayoutMetrics.D3_RANGE_KMH; }
                if (clamped < -LayoutMetrics.D3_RANGE_KMH) { clamped = -LayoutMetrics.D3_RANGE_KMH; }
                var px = Math.round((clamped.abs() / LayoutMetrics.D3_RANGE_KMH) * LayoutMetrics.D3_HALF_W).toNumber();
                if (clamped < 0) {
                    var startX = LayoutMetrics.CENTER_X - 1 - px;
                    dc.setColor(d3Slow, Graphics.COLOR_TRANSPARENT);
                    dc.fillRectangle(startX, y, px, h);
                    dc.fillRectangle(startX, y - 3, LayoutMetrics.D3_CAP_W, LayoutMetrics.D3_CAP_H);
                } else {
                    dc.setColor(d3Fast, Graphics.COLOR_TRANSPARENT);
                    dc.fillRectangle(LayoutMetrics.CENTER_X + 1, y, px, h);
                    dc.fillRectangle(LayoutMetrics.CENTER_X + 1 + px - LayoutMetrics.D3_CAP_W, y - 3, LayoutMetrics.D3_CAP_W, LayoutMetrics.D3_CAP_H);
                }
            }
        }
    }

    private function getGradeWedgeColor(gv as Float, isNight as Boolean) as Number {
        if (gv <= -1.0) {
            return isNight ? LayoutMetrics.NIGHT_GRADE_DOWN : LayoutMetrics.DAY_GRADE_DOWN;
        }
        if (gv < 1.0) {
            return isNight ? LayoutMetrics.NIGHT_GRADE_FLAT : LayoutMetrics.DAY_GRADE_FLAT;
        }
        if (gv < 3.0) {
            return isNight ? LayoutMetrics.NIGHT_GRADE_MILD : LayoutMetrics.DAY_GRADE_MILD;
        }
        if (gv < 6.0) {
            return isNight ? LayoutMetrics.NIGHT_GRADE_MOD : LayoutMetrics.DAY_GRADE_MOD;
        }
        if (gv < 9.0) {
            return isNight ? LayoutMetrics.NIGHT_GRADE_STEEP : LayoutMetrics.DAY_GRADE_STEEP;
        }
        if (gv < 12.0) {
            return isNight ? LayoutMetrics.NIGHT_GRADE_HARD : LayoutMetrics.DAY_GRADE_HARD;
        }
        return isNight ? LayoutMetrics.NIGHT_GRADE_EXTR : LayoutMetrics.DAY_GRADE_EXTR;
    }

    // Left: Grade zone (x=9..79) Option A ClimbPro Wedge + clean upper number | Hairline (x=84) | Right: Speed (x=90..237)
    private function drawSpeedAndGrade(dc as Graphics.Dc, fg as Number, muted as Number, track as Number, isNight as Boolean) as Void {
        // 1. Left Grade Module (x=9..79, optical center gx=44): Number above, solid ClimbPro wedge below
        var gx = 44;
        var gNumStr = "+--";
        var hasGrade = (_gradeEngine.gradePercent != null);
        if (hasGrade) {
            var gv = _gradeEngine.gradePercent as Float;
            var sign = (gv < 0.0) ? "-" : "+";
            var mag = gv.abs();
            // Round-aware threshold (9.95) so +9.96% formats as +10%, never +10.0%
            gNumStr = (mag >= 9.95) ? (sign + Math.round(mag).toNumber().format("%d")) : (sign + mag.format("%.1f"));
        }

        // Upper typography: 23px bold number + 12px muted "%" tightly paired & vertically balanced
        var numW = dc.getTextWidthInPixels(gNumStr, _fGrade);
        var pctW = dc.getTextWidthInPixels("%", _fLbl);
        var pctGap = 1;
        var gTotalW = numW + pctGap + pctW;
        var gStartX = gx - (gTotalW / 2);
        var gNumY = _speedY + 9;
        var gPctY = gNumY + _hGrade - _hLbl - 4;

        dc.setColor(hasGrade ? fg : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(gStartX, gNumY, _fGrade, gNumStr, Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(gStartX + numW + pctGap, gPctY, _fLbl, "%", Graphics.TEXT_JUSTIFY_LEFT);

        // Lower graphic: ClimbPro solid slope wedge (±1.0% flat threshold eliminates 1px staircase jag; 12% full scale)
        var wedgeL = 13;
        var wedgeR = 75;
        var wedgeBaseY = _spdSubY + _hSpdSub - 4;
        var baseThick = 3;
        var maxWedgeH = wedgeBaseY - (gNumY + _hGrade - 4) - 3;
        if (maxWedgeH < baseThick + 1) { maxWedgeH = baseThick + 1; }

        if (hasGrade) {
            var gv2 = _gradeEngine.gradePercent as Float;
            var wedgeCol = getGradeWedgeColor(gv2, isNight);
            var clampedMag = gv2.abs();
            if (clampedMag > 12.0) { clampedMag = 12.0; }
            var riseH = baseThick + Math.round((clampedMag / 12.0) * (maxWedgeH - baseThick).toFloat()).toNumber();

            dc.setColor(wedgeCol, Graphics.COLOR_TRANSPARENT);
            if (gv2 >= 1.0) {
                dc.fillPolygon([
                    [wedgeL, wedgeBaseY],
                    [wedgeR, wedgeBaseY],
                    [wedgeR, wedgeBaseY - riseH],
                    [wedgeL, wedgeBaseY - baseThick]
                ]);
            } else if (gv2 <= -1.0) {
                dc.fillPolygon([
                    [wedgeL, wedgeBaseY],
                    [wedgeR, wedgeBaseY],
                    [wedgeR, wedgeBaseY - baseThick],
                    [wedgeL, wedgeBaseY - riseH]
                ]);
            } else {
                dc.fillRectangle(wedgeL, wedgeBaseY - baseThick, wedgeR - wedgeL, baseThick);
            }
        } else {
            dc.setColor(track, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(wedgeL, wedgeBaseY - 2, wedgeR - wedgeL, 2);
        }

        // Quiet 1px vertical separator at x = 84 to cleanly split Grade and Speed modules
        dc.setColor(track, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(84, _speedY + 5, 1, (_spdSubY + _hSpdSub) - _speedY - 9);

        // 2. Right Speed Module: strictly within x=90..237 (center spdCx = 165)
        // +3px optical nudge compensates for muted "km /h" weight so digits sit dead-center over LP/AVG
        var spdCx = 165;
        var spdStr = (_speedKmh != null) ? (_speedKmh as Float).format("%.1f") : "--.-";
        var spdY = _speedY;
        var spdW = dc.getTextWidthInPixels(spdStr, _fSpeed);
        var spdGap = 5;
        var spdTotalW = spdW + spdGap + _wUnitCol;
        var spdStartX = spdCx - (spdTotalW / 2) + 3;

        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(spdStartX, spdY, _fSpeed, spdStr, Graphics.TEXT_JUSTIFY_LEFT);

        // Stacked 2-line lowercase unit: "km" over "/h" baseline-aligned with Speed digits
        var unitX = spdStartX + spdW + spdGap;
        var unitBotY = spdY + _hSpeed - _hMicro - 9;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(unitX, unitBotY - _hMicro, _fMicro, "km", Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(unitX, unitBotY, _fMicro, "/h", Graphics.TEXT_JUSTIFY_LEFT);

        // Centered below Speed: airy 18px LP 25.8 / AVG 20.1
        var rowY = _spdSubY;
        var lblY = rowY + _hSpdSub - _hMicro - 2;
        var lapStr = (_lapEngine.lapAvgSpeedKmh != null) ? (_lapEngine.lapAvgSpeedKmh as Float).format("%.1f") : "--.-";
        var avgStr = (_avgSpeedKmh != null) ? (_avgSpeedKmh as Float).format("%.1f") : "--.-";

        var lapValW = dc.getTextWidthInPixels(lapStr, _fSpdSub);
        var avgValW = dc.getTextWidthInPixels(avgStr, _fSpdSub);

        var rowTotalW = _wLpMicro + 3 + lapValW + 6 + _wSlashMicro + 6 + _wAvgMicro + 3 + avgValW;
        var rx = spdCx - (rowTotalW / 2);

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY, _fMicro, "LP", Graphics.TEXT_JUSTIFY_LEFT);
        rx += _wLpMicro + 3;

        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, rowY, _fSpdSub, lapStr, Graphics.TEXT_JUSTIFY_LEFT);
        rx += lapValW + 6;

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY - 1, _fMicro, "/", Graphics.TEXT_JUSTIFY_LEFT);
        rx += _wSlashMicro + 6;

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY, _fMicro, "AVG", Graphics.TEXT_JUSTIFY_LEFT);
        rx += _wAvgMicro + 3;

        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, rowY, _fSpdSub, avgStr, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // P2 7-segment Power Zone Bar (clean bar only — NP triangle removed in v2.0)
    private function drawP2PowerZoneBar(dc as Graphics.Dc, track as Number) as Void {
        var curZ = _powerEngine.currentZone;

        for (var i = 0; i < LayoutMetrics.P2_SEG_COUNT; i += 1) {
            var segX = LayoutMetrics.MARGIN_X + i * (LayoutMetrics.P2_SEG_W + LayoutMetrics.P2_SEG_GAP);
            var isActive = (curZ == (i + 1));
            var h = isActive ? LayoutMetrics.P2_ACTIVE_H : LayoutMetrics.P2_INACTIVE_H;
            var y = _p2BaseY - h;
            dc.setColor(isActive ? LayoutMetrics.ZONE_COLORS[i] : track, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(segX, y, LayoutMetrics.P2_SEG_W, h);
        }
    }

    // Power hero (colored by active P2 zone) + centered inline NP / LP (/ W' when enabled)
    private function drawPowerBlock(dc as Graphics.Dc, fg as Number, muted as Number) as Void {
        var pStr = (_powerEngine.displayPower != null) ? (_powerEngine.displayPower as Number).format("%d") : "--";
        var curZ = _powerEngine.currentZone;
        var powerCol = (curZ >= 1 && curZ <= LayoutMetrics.P2_SEG_COUNT) ? LayoutMetrics.ZONE_COLORS[curZ - 1] : fg;

        var pTopY = _powerY;
        // Strictly centered on screen x = 123; FIXED "3s/1s + W" at x = 196 (zero jitter)
        dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(LayoutMetrics.CENTER_X, pTopY, _fPower, pStr, Graphics.TEXT_JUSTIFY_CENTER);

        // FIXED right baseline-aligned "W" + tightly stacked window label ("3s" or "1s") at x = 196
        var unitX = 196;
        var wY = pTopY + _hPower - _hUnitBold - 8;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(unitX, wY - _hLbl + 4, _fLbl, _powerEngine.windowLabel, Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(unitX, wY, _fUnitBold, "W", Graphics.TEXT_JUSTIFY_LEFT);

        // Secondary row: Centered inline NP / LP / W' (omits W' slot cleanly when explicitly disabled)
        var subY = _powerSubY;
        var lblY = subY + _hSubVal - _hMicro - 2;
        var showWPrime = _wPrimeEngine.isEnabled;

        var npValStr = (_powerEngine.normalizedPower != null) ? (_powerEngine.normalizedPower as Number).format("%d") : "--";
        var lpValStr = (_lapEngine.lapAvgPower != null) ? (_lapEngine.lapAvgPower as Number).format("%d") : "--";
        var wValStr  = (_wPrimeEngine.percent != null) ? ((_wPrimeEngine.percent as Number).format("%d") + "%") : "--";

        var npValW = dc.getTextWidthInPixels(npValStr, _fSubVal);
        var lpValW = dc.getTextWidthInPixels(lpValStr, _fSubVal);
        var wValW  = showWPrime ? dc.getTextWidthInPixels(wValStr, _fSubVal) : 0;
        var wPad   = (showWPrime && _wPrimeEngine.isLowReserve) ? 3 : 0;

        var lblGap = 2;
        var sepGap = 6;
        var totalW = _wNpMicro + lblGap + npValW + sepGap + _wSlashMicro + sepGap + _wLpMicro + lblGap + lpValW;
        if (showWPrime) {
            totalW += sepGap + _wSlashMicro + sepGap + (wPad * 2) + _wWPrimeMicro + lblGap + wValW;
        }
        var cx = LayoutMetrics.CENTER_X - (totalW / 2);

        // NP (muted when stale after gap/disconnect so stale NP never masquerades as live)
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, lblY, _fMicro, "NP", Graphics.TEXT_JUSTIFY_LEFT);
        cx += _wNpMicro + lblGap;
        dc.setColor(_powerEngine.npStale ? muted : fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, _fSubVal, npValStr, Graphics.TEXT_JUSTIFY_LEFT);
        cx += npValW + sepGap;

        // /
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, lblY, _fMicro, "/", Graphics.TEXT_JUSTIFY_LEFT);
        cx += _wSlashMicro + sepGap;

        // LP
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, lblY, _fMicro, "LP", Graphics.TEXT_JUSTIFY_LEFT);
        cx += _wLpMicro + lblGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, _fSubVal, lpValStr, Graphics.TEXT_JUSTIFY_LEFT);
        cx += lpValW + sepGap;

        if (showWPrime) {
            // /
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, lblY, _fMicro, "/", Graphics.TEXT_JUSTIFY_LEFT);
            cx += _wSlashMicro + sepGap;

            // W' 100% (with W4 red highlight box when low reserve)
            if (_wPrimeEngine.isLowReserve) {
                var badgeW = _wWPrimeMicro + lblGap + wValW + (wPad * 2);
                dc.setColor(LayoutMetrics.W4_BG, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(cx, subY - 1, badgeW, _hSubVal + 2, 2);
                dc.setColor(LayoutMetrics.W4_FG, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx + wPad, lblY, _fMicro, "W'", Graphics.TEXT_JUSTIFY_LEFT);
                dc.drawText(cx + wPad + _wWPrimeMicro + lblGap, subY, _fSubVal, wValStr, Graphics.TEXT_JUSTIFY_LEFT);
            } else {
                dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, lblY, _fMicro, "W'", Graphics.TEXT_JUSTIFY_LEFT);
                dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx + _wWPrimeMicro + lblGap, subY, _fSubVal, wValStr, Graphics.TEXT_JUSTIFY_LEFT);
            }
        }
    }

    // Smooth, steady 5-zone colored Heart icon (22x21px) with crisp white HR Zone digit (1-5) inside
    private function drawHeartIcon(dc as Graphics.Dc, cx as Number, cy as Number, col as Number, zone as Number) as Void {
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx - 5, cy - 3, 6);
        dc.fillCircle(cx + 5, cy - 3, 6);
        dc.fillRectangle(cx - 5, cy - 3, 10, 4);
        dc.fillPolygon([[cx - 10, cy], [cx + 10, cy], [cx, cy + 11]]);
        if (zone >= 1 && zone <= 5) {
            dc.setColor(LayoutMetrics.HEART_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy - (_hHrZone / 2) - 1, _fHrZone, zone.format("%d"), Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    // Static single-arm bicycle Crank + horizontal pedal bar icon (steady classic 1:30 pose)
    private function drawCrankIcon(dc as Graphics.Dc, cx as Number, cy as Number, col as Number) as Void {
        var endX = cx + 6;
        var endY = cy - 10;

        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawCircle(cx, cy, 7);
        dc.fillCircle(cx, cy, 2);
        dc.drawLine(cx, cy, endX, endY);
        dc.setPenWidth(3);
        dc.drawLine(endX - 5, endY, endX + 5, endY);
        dc.setPenWidth(1);
    }

    private function drawHrAndCadence(dc as Graphics.Dc, fg as Number, muted as Number) as Void {
        // HC2: Steady 5-zone colored Heart (with zone digit inside) + static single-arm Crank + 32px HR/Cadence
        var hrStr = (_heartRate != null) ? (_heartRate as Number).format("%d") : "--";
        var cadStr = (_cadence != null) ? (_cadence as Number).format("%d") : "--";
        var numY = _hrY;
        var iconCy = numY + (_hHrCad / 2) - 1;

        var heartCol = (_hrZone >= 1 && _hrZone <= 5) ? LayoutMetrics.HR_ZONE_COLORS[_hrZone - 1] : muted;

        // Left half golden anchor (3-digit HR optical center ~60): Heart at x = 30, HR LEFT-aligned at x = 48
        drawHeartIcon(dc, 30, iconCy, heartCol, _hrZone);
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(48, numY, _fHrCad, hrStr, Graphics.TEXT_JUSTIFY_LEFT);

        // Right half golden anchor (2-digit Cad center ~181, 3-digit <= 231): Crank at x = 156, Cad LEFT-aligned at x = 177
        drawCrankIcon(dc, 156, iconCy, muted);
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(177, numY, _fHrCad, cadStr, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Bottom bar (v2.1): Airy 16px Left: Lap / Ride Dist (10.9km / 98.9km) | Right: ▲ Lap / Total Ascent (▲50m / 549m)
    // 3-tier anti-collision guard guarantees >= 6px gap even on APAC bitmap fonts at 100km+ & 1000m+
    private function drawBottomDistanceBar(dc as Graphics.Dc, fg as Number, muted as Number) as Void {
        var lapDistVal = _lapEngine.lapDistanceKm;
        var rideDistVal = _distanceKm;
        var lapDistRaw = (lapDistVal != null) ? (lapDistVal as Float).format("%.1f") : "--";
        var rideDistRaw = (rideDistVal != null) ? (rideDistVal as Float).format("%.1f") : "--";
        var lapAscRaw = (_lapEngine.lapAscentM != null) ? (_lapEngine.lapAscentM as Number).format("%d") : "--";
        var totalAscStr = (_ascentM != null) ? ((_ascentM as Number).format("%d") + "m") : "--m";

        var lapDistStr = lapDistRaw + "km";
        var rideDistStr = rideDistRaw + "km";
        var lapAscStr = lapAscRaw + "m";

        var bFont = _fBottom;
        var triW = 7;
        var triGap = 2;
        var slashPad = 3;
        var slashW = _wSlashBottom;

        var lapDistW = dc.getTextWidthInPixels(lapDistStr, bFont);
        var rideDistW = dc.getTextWidthInPixels(rideDistStr, bFont);
        var lapAscW = dc.getTextWidthInPixels(lapAscStr, bFont);
        var totalAscW = dc.getTextWidthInPixels(totalAscStr, bFont);

        var leftW = lapDistW + (slashPad * 2) + slashW + rideDistW;
        var rightW = triW + triGap + lapAscW + (slashPad * 2) + slashW + totalAscW;

        // Tier 1 condense: tighten slash padding & omit lap ascent "m"
        if (leftW + rightW + 6 > LayoutMetrics.BAR_W) {
            lapAscStr = lapAscRaw;
            lapAscW = dc.getTextWidthInPixels(lapAscStr, bFont);
            slashPad = 1;
            leftW = lapDistW + (slashPad * 2) + slashW + rideDistW;
            rightW = triW + triGap + lapAscW + (slashPad * 2) + slashW + totalAscW;
        }
        // Tier 2 condense: also omit lap distance "km"
        if (leftW + rightW + 6 > LayoutMetrics.BAR_W) {
            lapDistStr = lapDistRaw;
            lapDistW = dc.getTextWidthInPixels(lapDistStr, bFont);
            leftW = lapDistW + (slashPad * 2) + slashW + rideDistW;
        }
        // Tier 3 condense (APAC bitmap / 100km+ & 1000m+): drop decimals on >=100km and step down font if needed
        if (leftW + rightW + 6 > LayoutMetrics.BAR_W) {
            if (lapDistVal != null && (lapDistVal as Float) >= 99.95) {
                lapDistStr = Math.round(lapDistVal as Float).toNumber().format("%d");
            }
            if (rideDistVal != null && (rideDistVal as Float) >= 99.95) {
                rideDistStr = Math.round(rideDistVal as Float).toNumber().format("%d") + "km";
            }
            lapDistW = dc.getTextWidthInPixels(lapDistStr, bFont);
            rideDistW = dc.getTextWidthInPixels(rideDistStr, bFont);
            leftW = lapDistW + (slashPad * 2) + slashW + rideDistW;
        }
        if (leftW + rightW + 6 > LayoutMetrics.BAR_W) {
            bFont = _fLbl;
            slashW = dc.getTextWidthInPixels("/", bFont);
            lapDistW = dc.getTextWidthInPixels(lapDistStr, bFont);
            rideDistW = dc.getTextWidthInPixels(rideDistStr, bFont);
            lapAscW = dc.getTextWidthInPixels(lapAscStr, bFont);
            totalAscW = dc.getTextWidthInPixels(totalAscStr, bFont);
            leftW = lapDistW + (slashPad * 2) + slashW + rideDistW;
            rightW = triW + triGap + lapAscW + (slashPad * 2) + slashW + totalAscW;
        }

        var bFontH = dc.getFontHeight(bFont);
        var y = _bottomY + ((_hBottom - bFontH) / 2);

        // Left: 10.9km / 98.9km
        var lx = LayoutMetrics.MARGIN_X;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(lx, y, bFont, lapDistStr, Graphics.TEXT_JUSTIFY_LEFT);
        lx += lapDistW + slashPad;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(lx, y, bFont, "/", Graphics.TEXT_JUSTIFY_LEFT);
        lx += slashW + slashPad;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(lx, y, bFont, rideDistStr, Graphics.TEXT_JUSTIFY_LEFT);

        // Right: ▲ 50m / 549m (right-aligned at BAR_RIGHT, ▲ vertically aligned with digits)
        var rx = LayoutMetrics.BAR_RIGHT - rightW;
        var triMidX = rx + (triW / 2);
        var triBotY = y + bFontH - 7;
        var triTopY = triBotY - 6;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[triMidX, triTopY], [rx, triBotY], [rx + triW, triBotY]]);
        rx += triW + triGap;

        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, y, bFont, lapAscStr, Graphics.TEXT_JUSTIFY_LEFT);
        rx += lapAscW + slashPad;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, y, bFont, "/", Graphics.TEXT_JUSTIFY_LEFT);
        rx += slashW + slashPad;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, y, bFont, totalAscStr, Graphics.TEXT_JUSTIFY_LEFT);
    }
}
