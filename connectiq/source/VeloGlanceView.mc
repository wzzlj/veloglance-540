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

// VeloGlanceView: Edge 540 Complex DataField (246 x 322 px) — v2.3
// Obsidian bezel-merged 18px top bar, Speed-left / Grade-right (no D3 bar, zero gridlines),
// sculpted Power Engine deck (P2 7-seg + optical Barlow Bold Power + Z-badge + inline NP/LP/W'),
// symmetric Heart+HR & Crank+Cadence, and 3-icon slash footer (Distance / Ascent / Altitude).
class VeloGlanceView extends WatchUi.DataField {
    private var _powerEngine as PowerEngine;
    private var _wPrimeEngine as WPrimeEngine;
    private var _gradeEngine as GradeEngine;
    private var _lapEngine as LapEngine;

    // Resolved fonts: 5 optical-proportional Barlow Bold BMFonts + cohesive system text fonts
    private var _fPower as Graphics.FontType = Graphics.FONT_NUMBER_THAI_HOT;
    private var _fPower4 as Graphics.FontType = Graphics.FONT_NUMBER_HOT;
    private var _fSpeed as Graphics.FontType = Graphics.FONT_NUMBER_HOT;
    private var _fBio as Graphics.FontType = Graphics.FONT_NUMBER_MEDIUM;
    private var _fGrade as Graphics.FontType = Graphics.FONT_NUMBER_MILD;
    private var _fEdge as Graphics.FontType = Graphics.FONT_MEDIUM;
    private var _fSubVal as Graphics.FontType = Graphics.FONT_MEDIUM;
    private var _fSpdSub as Graphics.FontType = Graphics.FONT_SMALL;
    private var _fBottom as Graphics.FontType = Graphics.FONT_SMALL;
    private var _fUnitBold as Graphics.FontType = Graphics.FONT_SMALL;
    private var _fZoneBadge as Graphics.FontType = Graphics.FONT_SMALL;
    private var _fHrZone as Graphics.FontType = Graphics.FONT_XTINY;
    private var _fLbl as Graphics.FontType = Graphics.FONT_XTINY;
    private var _fMicro as Graphics.FontType = Graphics.FONT_XTINY;

    // Cached render state (populated in compute, read in onUpdate)
    private var _speedKmh as Float? = null;
    private var _avgSpeedKmh as Float? = null;
    private var _heartRate as Number? = null;
    private var _hrZone as Number = 0; // 0 = unavailable, 1..5 = Z1..Z5
    private var _hrZones as Array<Number> = [95, 115, 134, 152, 171, 190];
    private var _cadence as Number? = null;
    private var _distanceKm as Float? = null;
    private var _ascentM as Number? = null;
    private var _altitudeM as Number? = null;
    private var _timerSec as Number = 0;

    // Spike-filtered segment distance/time ride speed fallback accumulator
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

    // Cached canvas size, font heights, label widths & measurement-driven Y coordinates
    private var _metricsCached as Boolean = false;
    private var _canvasW as Number = LayoutMetrics.CANVAS_W;
    private var _canvasH as Number = LayoutMetrics.CANVAS_H;
    private var _topBarH as Number = 28;
    private var _speedY as Number = 38;
    private var _spdSubY as Number = 86;
    private var _deckY as Number = 114;
    private var _deckH as Number = 130;
    private var _p2BaseY as Number = 134;
    private var _powerY as Number = 142;
    private var _powerSubY as Number = 215;
    private var _hrY as Number = 255;
    private var _bottomY as Number = 296;

    private var _hPower as Number = 60;
    private var _hPower4 as Number = 48;
    private var _hSpeed as Number = 42;
    private var _hBio as Number = 30;
    private var _hGrade as Number = 24;
    private var _hEdge as Number = 18;
    private var _hSubVal as Number = 17;
    private var _hSpdSub as Number = 16;
    private var _hBottom as Number = 16;
    private var _hUnitBold as Number = 15;
    private var _hZoneBadge as Number = 14;
    private var _hHrZone as Number = 13;
    private var _hLbl as Number = 12;
    private var _hMicro as Number = 11;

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

        // Optical-proportional Barlow Bold BMFonts (consistent across WW & APAC, zero '1' kerning gap)
        _fPower  = WatchUi.loadResource(Rez.Fonts.FontPower60) as Graphics.FontType;
        _fPower4 = WatchUi.loadResource(Rez.Fonts.FontPower48) as Graphics.FontType;
        _fSpeed  = WatchUi.loadResource(Rez.Fonts.FontSpeed42) as Graphics.FontType;
        _fBio    = WatchUi.loadResource(Rez.Fonts.FontBio30) as Graphics.FontType;
        _fGrade  = WatchUi.loadResource(Rez.Fonts.FontGrade22) as Graphics.FontType;

        // Crisp readable top bar (17px Bold, sleek height), bottom bar (16px), and clean inline slash rows
        _fEdge      = loadVec(numFaces, 17, Graphics.FONT_MEDIUM);
        _fSubVal    = loadVec(numFaces, 17, Graphics.FONT_MEDIUM);
        _fSpdSub    = loadVec(numFaces, 16, Graphics.FONT_SMALL);
        _fBottom    = loadVec(txtFaces, 16, Graphics.FONT_SMALL);
        _fUnitBold  = loadVec(numFaces, 15, Graphics.FONT_SMALL);
        _fZoneBadge = loadVec(numFaces, 14, Graphics.FONT_SMALL);
        _fHrZone    = loadVec(numFaces, 13, Graphics.FONT_XTINY);
        _fLbl       = loadVec(numFaces, 12, Graphics.FONT_XTINY);
        _fMicro     = loadVec(txtFaces, 11, Graphics.FONT_XTINY);
    }

    private function isValidHrZones(z as Array<Number>?) as Boolean {
        if (z == null || z.size() < 6 || z[0] <= 0 || z[5] > 230) {
            return false;
        }
        // Strictly monotonic check catches Garmin's uninitialized 0xFF (255) sport MaxHR bug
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

        _hPower     = dc.getFontHeight(_fPower);
        _hPower4    = dc.getFontHeight(_fPower4);
        _hSpeed     = dc.getFontHeight(_fSpeed);
        _hBio       = dc.getFontHeight(_fBio);
        _hGrade     = dc.getFontHeight(_fGrade);
        _hEdge      = dc.getFontHeight(_fEdge);
        _hSubVal    = dc.getFontHeight(_fSubVal);
        _hSpdSub    = dc.getFontHeight(_fSpdSub);
        _hBottom    = dc.getFontHeight(_fBottom);
        _hUnitBold  = dc.getFontHeight(_fUnitBold);
        _hZoneBadge = dc.getFontHeight(_fZoneBadge);
        _hHrZone    = dc.getFontHeight(_fHrZone);
        _hLbl       = dc.getFontHeight(_fLbl);
        _hMicro     = dc.getFontHeight(_fMicro);

        _wLpMicro     = dc.getTextWidthInPixels("LP", _fMicro);
        _wAvgMicro    = dc.getTextWidthInPixels("AVG", _fMicro);
        _wNpMicro     = dc.getTextWidthInPixels("NP", _fMicro);
        _wWPrimeMicro = dc.getTextWidthInPixels("W'", _fMicro);
        _wSlashMicro  = dc.getTextWidthInPixels("/", _fMicro);
        _wSlashEdge   = dc.getTextWidthInPixels("/", _fEdge);
        _wSlashBottom = dc.getTextWidthInPixels("/", _fBottom);

        // Measurement-driven harmonious vertical rhythm (sleek ~24px obsidian top bar, generous breathing room)
        _topBarH = _hEdge + 2;
        if (_topBarH < 23) { _topBarH = 23; }
        if (_topBarH > 26 && _hEdge <= 24) { _topBarH = 26; }

        _speedY = _topBarH + 10;
        _spdSubY = _speedY + _hSpeed + 5;

        // Bottom-up anchors: 8px bottom margin, clean air between footer & symmetric HR/Cadence
        _bottomY = _canvasH - LayoutMetrics.MARGIN_Y - _hBottom;
        _hrY = _bottomY - _hBio - 12;

        // Floating Power Deck centered cleanly between Speed band and Bio band
        var deckTopMin = _spdSubY + _hSpdSub + 9;
        var deckBotMax = _hrY - 10;
        var availDeckH = deckBotMax - deckTopMin;
        var p2TopPad = 8;
        var p2ToPowerGap = 8;
        var powerToSubGap = 11;
        var subBotPad = 9;
        var neededDeckH = p2TopPad + LayoutMetrics.P2_ACTIVE_H + p2ToPowerGap + _hPower + powerToSubGap + _hSubVal + subBotPad;

        // Vertical budget guard for taller APAC bitmap system fonts
        if (availDeckH < neededDeckH) {
            if (_fSubVal == Graphics.FONT_MEDIUM) {
                _fSubVal = Graphics.FONT_SMALL;
                _hSubVal = dc.getFontHeight(_fSubVal);
                neededDeckH = p2TopPad + LayoutMetrics.P2_ACTIVE_H + p2ToPowerGap + _hPower + powerToSubGap + _hSubVal + subBotPad;
            }
            if (availDeckH < neededDeckH) {
                p2ToPowerGap = 5;
                powerToSubGap = 7;
                subBotPad = 6;
                neededDeckH = p2TopPad + LayoutMetrics.P2_ACTIVE_H + p2ToPowerGap + _hPower + powerToSubGap + _hSubVal + subBotPad;
            }
            if (availDeckH < neededDeckH) {
                _fPower = _fPower4;
                _hPower = _hPower4;
                neededDeckH = p2TopPad + LayoutMetrics.P2_ACTIVE_H + p2ToPowerGap + _hPower + powerToSubGap + _hSubVal + subBotPad;
            }
        }

        _deckH = (availDeckH > neededDeckH) ? neededDeckH : availDeckH;
        _deckY = deckTopMin + ((availDeckH > _deckH) ? ((availDeckH - _deckH) / 2) : 0);
        _p2BaseY = _deckY + p2TopPad + LayoutMetrics.P2_ACTIVE_H;
        _powerY = _p2BaseY + p2ToPowerGap;
        _powerSubY = _powerY + _hPower + powerToSubGap;
        if (_powerSubY + _hSubVal > (_deckY + _deckH - 4)) {
            _powerSubY = (_deckY + _deckH) - _hSubVal - 4;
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
        _heartRate = null;
        _hrZone = 0;
        _cadence = null;
        _distanceKm = null;
        _ascentM = null;
        _altitudeM = null;
        _timerSec = 0;
    }

    function onTimerStart() as Void {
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
        return (spd == spd) && (spd >= 0.0) && (spd <= 42.0);
    }

    function compute(info as Activity.Info) as Void {
        var timerState = info.timerState;
        var isRecording = (timerState == Activity.TIMER_STATE_ON);
        var timerMs = info.timerTime;
        var isPaused = (timerState == Activity.TIMER_STATE_PAUSED) ||
                       (timerState == Activity.TIMER_STATE_STOPPED && timerMs != null && timerMs > 0);
        var startSec = (info.startTime != null) ? (info.startTime as Toybox.Time.Moment).value() : null;

        // Ignore minor <= 10s Auto Pause timer snap-backs on Edge 540 so NP/W'/Lap are never wiped mid-ride
        if (timerMs != null) {
            if (_maxSeenTimerMs > 0 && (timerMs == 0 || (_maxSeenTimerMs - timerMs) > 10000)) {
                resetActivityState();
            }
            if (timerMs > _maxSeenTimerMs) {
                _maxSeenTimerMs = timerMs;
            }
        }

        _timerSec = (timerMs != null) ? (timerMs / 1000) : 0;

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

        if (isRecording && startSec != null && timerMs != null && timerMs >= 15000 &&
            (_lastCheckpointMs < 0 || (timerMs - _lastCheckpointMs) >= CHECKPOINT_INTERVAL_MS)) {
            saveCheckpoint(startSec, timerMs);
        }

        // Speed & spike-filtered segment distance/time Ride AVG Speed fallback
        var curSpd = info.currentSpeed;
        var validCur = isValidSpeedMps(curSpd);
        _speedKmh = validCur ? ((curSpd as Float) * 3.6) : null;

        if (!isRecording) {
            _lastSpeedTimerMs = -1;
            _lastRideDistM = null;
        } else if (timerMs != null && timerMs > 0) {
            if (_lastSpeedTimerMs < 0) {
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

        _heartRate = info.currentHeartRate;
        _hrZone = resolveHrZone(_heartRate);
        _cadence = info.currentCadence;

        var dist = info.elapsedDistance;
        var asc = info.totalAscent;
        var alt = info.altitude;
        _distanceKm = (dist != null) ? (dist / 1000.0) : null;
        _ascentM = (asc != null) ? asc.toNumber() : null;
        _altitudeM = (alt != null && alt == alt) ? Math.round(alt as Float).toNumber() : null;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        if (!_metricsCached) {
            cacheMetrics(dc);
        }
        var isNight = (getBackgroundColor() == Graphics.COLOR_BLACK);
        var bg = isNight ? LayoutMetrics.NIGHT_BG : LayoutMetrics.DAY_BG;
        var deckBg = isNight ? LayoutMetrics.NIGHT_DECK_BG : LayoutMetrics.DAY_DECK_BG;
        var barBg = isNight ? LayoutMetrics.NIGHT_BAR_BG : LayoutMetrics.DAY_BAR_BG;
        var barFg = isNight ? LayoutMetrics.NIGHT_BAR_FG : LayoutMetrics.DAY_BAR_FG;
        var barSub = isNight ? LayoutMetrics.NIGHT_BAR_SUB : LayoutMetrics.DAY_BAR_SUB;
        var barSlash = isNight ? LayoutMetrics.NIGHT_BAR_SLASH : LayoutMetrics.DAY_BAR_SLASH;
        var fg = isNight ? LayoutMetrics.NIGHT_FG : LayoutMetrics.DAY_FG;
        var muted = isNight ? LayoutMetrics.NIGHT_MUTED : LayoutMetrics.DAY_MUTED;
        var slashCol = isNight ? LayoutMetrics.NIGHT_SLASH : LayoutMetrics.DAY_SLASH;
        var track = isNight ? LayoutMetrics.NIGHT_TRACK : LayoutMetrics.DAY_TRACK;
        var zoneColors = isNight ? LayoutMetrics.NIGHT_ZONE_COLORS : LayoutMetrics.DAY_ZONE_COLORS;

        dc.setColor(fg, bg);
        dc.clear();

        // Compact split-screen fallback when placed in a non-full-screen or narrow field
        if (_canvasH < 260 || _canvasW < 180) {
            drawCompactLayout(dc, fg, muted, track, zoneColors);
            return;
        }

        drawTopTimeBar(dc, barFg, barSub, barSlash, barBg);
        drawSpeedAndGrade(dc, fg, muted, slashCol, track, isNight);
        drawPowerDeck(dc, fg, muted, slashCol, deckBg, track, zoneColors);
        drawHrAndCadence(dc, fg, muted);
        drawBottomTelemetryBar(dc, fg, muted, slashCol);
    }

    // Compact layout for split-screen / narrow data fields (e.g. 246x160 or 122x100 on Edge 540)
    private function drawCompactLayout(dc as Graphics.Dc, fg as Number, muted as Number, track as Number, zoneColors as Array<Number>) as Void {
        var cx = _canvasW / 2;
        var margin = (_canvasW >= 160) ? 8 : 4;
        var usableW = _canvasW - (margin * 2);
        var segGap = 2;
        var segW = (usableW - (segGap * 6)) / 7;
        if (segW < 4) { segW = 4; }

        var curZ = _powerEngine.currentZone;
        var barBaseY = 18;
        for (var i = 0; i < LayoutMetrics.P2_SEG_COUNT; i += 1) {
            var sx = margin + i * (segW + segGap);
            var active = (curZ == (i + 1));
            var sh = active ? 11 : 4;
            dc.setColor(active ? zoneColors[i] : track, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(sx, barBaseY - sh, segW, sh);
        }

        var pRaw = (_powerEngine.displayPower != null) ? (_powerEngine.displayPower as Number).format("%d") : "--";
        var powerCol = (curZ >= 1 && curZ <= LayoutMetrics.P2_SEG_COUNT) ? zoneColors[curZ - 1] : fg;
        var pFont = (_canvasH >= 130 && _canvasW >= 160) ? _fPower4 : _fBio;
        if (dc.getTextWidthInPixels(pRaw, pFont) > usableW) {
            pFont = _fGrade;
        }
        var pH = dc.getFontHeight(pFont);
        var pY = ((_canvasH - pH) / 2) - 4;
        if (pY < 22) { pY = 22; }
        var pW = dc.getTextWidthInPixels(pRaw, pFont);
        var wUnitW = dc.getTextWidthInPixels("W", _fLbl);
        if (pW + 4 + wUnitW <= usableW) {
            var startX = cx - ((pW + 4 + wUnitW) / 2);
            dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX, pY, pFont, pRaw, Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX + pW + 4, pY + pH - _hLbl, _fLbl, "W", Graphics.TEXT_JUSTIFY_LEFT);
        } else {
            dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, pY, pFont, pRaw, Graphics.TEXT_JUSTIFY_CENTER);
        }

        if (_canvasH >= 110 && _canvasW >= 160) {
            var spdStr = (_speedKmh != null) ? ((_speedKmh as Float).format("%.1f") + "km/h") : "--";
            var hrStr = (_heartRate != null) ? ((_heartRate as Number).format("%d") + "bpm") : "--";
            var wStr = (_wPrimeEngine.isEnabled && _wPrimeEngine.percent != null) ? ("W'" + (_wPrimeEngine.percent as Number).format("%d") + "%") : "";
            var footer = spdStr + " / " + hrStr + ((wStr.length() > 0) ? (" / " + wStr) : "");
            var fFont = (dc.getTextWidthInPixels(footer, _fBottom) <= usableW) ? _fBottom : _fLbl;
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

    // 1. Obsidian bezel-merged 18px Top Time Bar — Left: Clock (HH:MM) | Right: Lap / Ride (4:04 / 0:42:18)
    private function drawTopTimeBar(dc as Graphics.Dc, barFg as Number, barSub as Number, barSlash as Number, barBg as Number) as Void {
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

        var barH = _topBarH;
        dc.setColor(barBg, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, 0, _canvasW, barH);

        // Width guard between left clock and right Lap/Ride group (10h+ rides & APAC bitmap safety)
        var tFont = _fEdge;
        var slashPad = 3;
        var slashW = _wSlashEdge;
        var clockW = dc.getTextWidthInPixels(clockStr, tFont);
        var lapW = dc.getTextWidthInPixels(lapStr, tFont);
        var rideW = dc.getTextWidthInPixels(rideStr, tFont);
        var rightW = lapW + (slashPad * 2) + slashW + rideW;
        var usableW = LayoutMetrics.MARGIN_RIGHT - LayoutMetrics.MARGIN_X;

        if (clockW + rightW + 10 > usableW) {
            slashPad = 2;
            rightW = lapW + (slashPad * 2) + slashW + rideW;
        }
        if (clockW + rightW + 8 > usableW) {
            tFont = _fBottom;
            slashW = dc.getTextWidthInPixels("/", tFont);
            clockW = dc.getTextWidthInPixels(clockStr, tFont);
            lapW = dc.getTextWidthInPixels(lapStr, tFont);
            rideW = dc.getTextWidthInPixels(rideStr, tFont);
            rightW = lapW + (slashPad * 2) + slashW + rideW;
        }
        var tFontH = dc.getFontHeight(tFont);
        var textY = ((barH - tFontH) / 2) + 1;
        if (textY < 2) { textY = 2; }

        // Left: Crisp white Clock
        dc.setColor(barFg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(LayoutMetrics.MARGIN_X, textY, tFont, clockStr, Graphics.TEXT_JUSTIFY_LEFT);

        // Right: Lap (soft white) / Ride (pure white), right-aligned at MARGIN_RIGHT
        var rideX = LayoutMetrics.MARGIN_RIGHT - rideW;
        var slashX = rideX - slashPad - slashW;
        var lapRightX = slashX - slashPad;

        dc.setColor(barFg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(LayoutMetrics.MARGIN_RIGHT, textY, tFont, rideStr, Graphics.TEXT_JUSTIFY_RIGHT);
        dc.setColor(barSlash, Graphics.COLOR_TRANSPARENT);
        dc.drawText(slashX, textY, tFont, "/", Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(barSub, Graphics.COLOR_TRANSPARENT);
        dc.drawText(lapRightX, textY, tFont, lapStr, Graphics.TEXT_JUSTIFY_RIGHT);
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

    // 2. Motion Band (Speed LEFT + LP/AVG slash row | pure air | Grade RIGHT + ClimbPro wedge, zero lines)
    private function drawSpeedAndGrade(dc as Graphics.Dc, fg as Number, muted as Number, slashCol as Number, track as Number, isNight as Boolean) as Void {
        // Left: Optical Barlow 42px Speed + flush stacked "km /h"
        var spdStr = "--.-";
        if (_speedKmh != null) {
            var sv = _speedKmh as Float;
            spdStr = (sv >= 99.95) ? Math.round(sv).toNumber().format("%d") : sv.format("%.1f");
        }
        var spdX = LayoutMetrics.MARGIN_X;
        var spdY = _speedY;
        var spdW = dc.getTextWidthInPixels(spdStr, _fSpeed);

        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(spdX, spdY, _fSpeed, spdStr, Graphics.TEXT_JUSTIFY_LEFT);

        var unitX = spdX + spdW + 5;
        var unitBotY = spdY + _hSpeed - _hMicro;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(unitX, unitBotY - _hMicro + 1, _fMicro, "km", Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(unitX, unitBotY, _fMicro, "/h", Graphics.TEXT_JUSTIFY_LEFT);

        // Directly under Speed: signature single-line "LP 35.1 / AVG 34.2" (width-guarded to stay clear of Grade)
        var rowY = _spdSubY;
        var lapStr = (_lapEngine.lapAvgSpeedKmh != null) ? (_lapEngine.lapAvgSpeedKmh as Float).format("%.1f") : "--.-";
        var avgStr = (_avgSpeedKmh != null) ? (_avgSpeedKmh as Float).format("%.1f") : "--.-";
        var sFont = _fSpdSub;
        var lapValW = dc.getTextWidthInPixels(lapStr, sFont);
        var avgValW = dc.getTextWidthInPixels(avgStr, sFont);
        var sepGap = 5;
        var rowTotalW = _wLpMicro + 2 + lapValW + sepGap + _wSlashMicro + sepGap + _wAvgMicro + 2 + avgValW;
        if (rowTotalW > 148) {
            sepGap = 3;
            rowTotalW = _wLpMicro + 2 + lapValW + sepGap + _wSlashMicro + sepGap + _wAvgMicro + 2 + avgValW;
        }
        if (rowTotalW > 152) {
            sFont = _fZoneBadge;
            lapValW = dc.getTextWidthInPixels(lapStr, sFont);
            avgValW = dc.getTextWidthInPixels(avgStr, sFont);
        }
        var sFontH = dc.getFontHeight(sFont);
        var lblY = rowY + sFontH - _hMicro - 2;
        var rx = LayoutMetrics.MARGIN_X;

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY, _fMicro, "LP", Graphics.TEXT_JUSTIFY_LEFT);
        rx += _wLpMicro + 2;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, rowY, sFont, lapStr, Graphics.TEXT_JUSTIFY_LEFT);
        rx += lapValW + sepGap;

        dc.setColor(slashCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY - 1, _fMicro, "/", Graphics.TEXT_JUSTIFY_LEFT);
        rx += _wSlashMicro + sepGap;

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY, _fMicro, "AVG", Graphics.TEXT_JUSTIFY_LEFT);
        rx += _wAvgMicro + 2;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, rowY, sFont, avgStr, Graphics.TEXT_JUSTIFY_LEFT);

        // Right: Grade number + "%" right-aligned at MARGIN_RIGHT (234), ClimbPro wedge flush with LP/AVG baseline
        var gNumStr = "+--";
        var hasGrade = (_gradeEngine.gradePercent != null);
        if (hasGrade) {
            var gv = _gradeEngine.gradePercent as Float;
            var sign = (gv < 0.0) ? "-" : "+";
            var mag = gv.abs();
            gNumStr = (mag >= 9.95) ? (sign + Math.round(mag).toNumber().format("%d")) : (sign + mag.format("%.1f"));
        }

        var numW = dc.getTextWidthInPixels(gNumStr, _fGrade);
        var pctW = dc.getTextWidthInPixels("%", _fLbl);
        var pctGap = 1;
        var gStartX = LayoutMetrics.MARGIN_RIGHT - (numW + pctGap + pctW);
        var gNumY = _speedY + 3;
        var gPctY = gNumY + _hGrade - _hLbl - 1;

        dc.setColor(hasGrade ? fg : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(gStartX, gNumY, _fGrade, gNumStr, Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(gStartX + numW + pctGap, gPctY, _fLbl, "%", Graphics.TEXT_JUSTIFY_LEFT);

        var wedgeL = 172;
        var wedgeR = LayoutMetrics.MARGIN_RIGHT;
        var wedgeBaseY = _spdSubY + _hSpdSub - 2;
        var baseThick = 3;
        var maxWedgeH = wedgeBaseY - (gNumY + _hGrade) - 6;
        if (maxWedgeH < baseThick + 2) { maxWedgeH = baseThick + 2; }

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
    }

    // 3. Sculpted Floating Power Engine Deck (soft rounded surface, zero borders, zero internal horizontal lines)
    private function drawPowerDeck(
        dc as Graphics.Dc,
        fg as Number,
        muted as Number,
        slashCol as Number,
        deckBg as Number,
        track as Number,
        zoneColors as Array<Number>
    ) as Void {
        // Soft rounded instrument surface lifting Power Engine above white substrate
        dc.setColor(deckBg, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(LayoutMetrics.DECK_X, _deckY, LayoutMetrics.DECK_W, _deckH, LayoutMetrics.DECK_RADIUS);

        // Top edge inside deck: P2 7-segment Power Zone bar (4px inactive / 12px active)
        var curZ = _powerEngine.currentZone;
        for (var i = 0; i < LayoutMetrics.P2_SEG_COUNT; i += 1) {
            var segX = LayoutMetrics.P2_SEG_X + i * (LayoutMetrics.P2_SEG_W + LayoutMetrics.P2_SEG_GAP);
            var isActive = (curZ == (i + 1));
            var h = isActive ? LayoutMetrics.P2_ACTIVE_H : LayoutMetrics.P2_INACTIVE_H;
            var y = _p2BaseY - h;
            dc.setColor(isActive ? zoneColors[i] : track, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(segX, y, LayoutMetrics.P2_SEG_W, h, 1);
        }

        // Hero Power Row: Optically center [Power + 10px + Coaxial Z-Badge/3s W stack] around x = 123
        var pStr = (_powerEngine.displayPower != null) ? (_powerEngine.displayPower as Number).format("%d") : "--";
        var hasZone = (curZ >= 1 && curZ <= LayoutMetrics.P2_SEG_COUNT);
        var powerCol = hasZone ? zoneColors[curZ - 1] : fg;
        var is4Digit = (pStr.length() >= 4);
        var pFont = is4Digit ? _fPower4 : _fPower;
        var pTopY = is4Digit ? (_powerY + ((_hPower - _hPower4) / 2)) : _powerY;

        var pW = dc.getTextWidthInPixels(pStr, pFont);
        var winUnitStr = _powerEngine.windowLabel + " W";
        var winUnitW = dc.getTextWidthInPixels(winUnitStr, _fUnitBold);
        var badgeW = 40;
        var badgeH = 22;
        var rightColW = (badgeW > winUnitW) ? badgeW : winUnitW;
        var colGap = 10;
        var groupW = pW + colGap + rightColW;
        var groupStartX = LayoutMetrics.CENTER_X - (groupW / 2);
        if (groupStartX < 16) { groupStartX = 16; }

        dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(groupStartX, pTopY, pFont, pStr, Graphics.TEXT_JUSTIFY_LEFT);

        // Coaxial right stack: solid Z-badge (top-flush) & "3s W" (bottom-flush) locked on exact same center axis
        var rightColCx = groupStartX + pW + colGap + (rightColW / 2);
        var badgeX = rightColCx - (badgeW / 2);
        var badgeY = _powerY + 2;
        dc.setColor(hasZone ? powerCol : track, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(badgeX, badgeY, badgeW, badgeH, 5);
        dc.setColor(hasZone ? LayoutMetrics.HEART_TEXT : muted, Graphics.COLOR_TRANSPARENT);
        var zLabel = hasZone ? ("Z" + curZ.format("%d")) : "--";
        dc.drawText(rightColCx, badgeY + ((badgeH - _hZoneBadge) / 2), _fZoneBadge, zLabel, Graphics.TEXT_JUSTIFY_CENTER);

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rightColCx, _powerY + _hPower - _hUnitBold + 1, _fUnitBold, winUnitStr, Graphics.TEXT_JUSTIFY_CENTER);

        // Deck Bottom Row: Signature single-line slash telemetry "NP 236 / LP 240 / W' 81%" (zero horizontal line!)
        var subY = _powerSubY;
        var showWPrime = _wPrimeEngine.isEnabled;
        var npValStr = (_powerEngine.normalizedPower != null) ? (_powerEngine.normalizedPower as Number).format("%d") : "--";
        var lpValStr = (_lapEngine.lapAvgPower != null) ? (_lapEngine.lapAvgPower as Number).format("%d") : "--";
        var wValStr  = (_wPrimeEngine.percent != null) ? ((_wPrimeEngine.percent as Number).format("%d") + "%") : "--";

        var vFont = _fSubVal;
        var npValW = dc.getTextWidthInPixels(npValStr, vFont);
        var lpValW = dc.getTextWidthInPixels(lpValStr, vFont);
        var wValW  = showWPrime ? dc.getTextWidthInPixels(wValStr, vFont) : 0;
        var wPad   = (showWPrime && _wPrimeEngine.isLowReserve) ? 4 : 0;

        var lblGap = 2;
        var sepGap = 6;
        var totalW = _wNpMicro + lblGap + npValW + sepGap + _wSlashMicro + sepGap + _wLpMicro + lblGap + lpValW;
        if (showWPrime) {
            totalW += sepGap + _wSlashMicro + sepGap + (wPad * 2) + _wWPrimeMicro + lblGap + wValW;
        }
        // Width guard inside 214px deck interior
        if (totalW > 214) {
            sepGap = 4;
            totalW = _wNpMicro + lblGap + npValW + sepGap + _wSlashMicro + sepGap + _wLpMicro + lblGap + lpValW;
            if (showWPrime) {
                totalW += sepGap + _wSlashMicro + sepGap + (wPad * 2) + _wWPrimeMicro + lblGap + wValW;
            }
        }
        if (totalW > 214) {
            vFont = _fSpdSub;
            npValW = dc.getTextWidthInPixels(npValStr, vFont);
            lpValW = dc.getTextWidthInPixels(lpValStr, vFont);
            wValW  = showWPrime ? dc.getTextWidthInPixels(wValStr, vFont) : 0;
            totalW = _wNpMicro + lblGap + npValW + sepGap + _wSlashMicro + sepGap + _wLpMicro + lblGap + lpValW;
            if (showWPrime) {
                totalW += sepGap + _wSlashMicro + sepGap + (wPad * 2) + _wWPrimeMicro + lblGap + wValW;
            }
        }

        var vFontH = dc.getFontHeight(vFont);
        var lblY = subY + vFontH - _hMicro - 2;
        var cx = LayoutMetrics.CENTER_X - (totalW / 2);

        // NP
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, lblY, _fMicro, "NP", Graphics.TEXT_JUSTIFY_LEFT);
        cx += _wNpMicro + lblGap;
        dc.setColor(_powerEngine.npStale ? muted : fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, vFont, npValStr, Graphics.TEXT_JUSTIFY_LEFT);
        cx += npValW + sepGap;

        // /
        dc.setColor(slashCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, lblY - 1, _fMicro, "/", Graphics.TEXT_JUSTIFY_LEFT);
        cx += _wSlashMicro + sepGap;

        // LP
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, lblY, _fMicro, "LP", Graphics.TEXT_JUSTIFY_LEFT);
        cx += _wLpMicro + lblGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, vFont, lpValStr, Graphics.TEXT_JUSTIFY_LEFT);
        cx += lpValW + sepGap;

        if (showWPrime) {
            // /
            dc.setColor(slashCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, lblY - 1, _fMicro, "/", Graphics.TEXT_JUSTIFY_LEFT);
            cx += _wSlashMicro + sepGap;

            // W' 81% (with W4 red alert pill when <= 20%)
            if (_wPrimeEngine.isLowReserve) {
                var wBadgeW = _wWPrimeMicro + lblGap + wValW + (wPad * 2);
                dc.setColor(LayoutMetrics.W4_BG, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(cx, subY - 2, wBadgeW, vFontH + 4, 4);
                dc.setColor(LayoutMetrics.W4_FG, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx + wPad, lblY, _fMicro, "W'", Graphics.TEXT_JUSTIFY_LEFT);
                dc.drawText(cx + wPad + _wWPrimeMicro + lblGap, subY, vFont, wValStr, Graphics.TEXT_JUSTIFY_LEFT);
            } else {
                dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, lblY, _fMicro, "W'", Graphics.TEXT_JUSTIFY_LEFT);
                dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx + _wWPrimeMicro + lblGap, subY, vFont, wValStr, Graphics.TEXT_JUSTIFY_LEFT);
            }
        }
    }

    // Smooth, steady 5-zone colored Heart icon (22x21px) with crisp centered HR Zone digit (1-5)
    private function drawHeartIcon(dc as Graphics.Dc, cx as Number, cy as Number, col as Number, txtCol as Number, zone as Number) as Void {
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx - 5, cy - 3, 6);
        dc.fillCircle(cx + 5, cy - 3, 6);
        dc.fillRectangle(cx - 5, cy - 3, 10, 4);
        dc.fillPolygon([[cx - 10, cy], [cx + 10, cy], [cx, cy + 11]]);
        if (zone >= 1 && zone <= 5) {
            dc.setColor(txtCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy - (_hHrZone / 2) - 1, _fHrZone, zone.format("%d"), Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    // Static classic single-arm bicycle Crank + horizontal pedal bar icon (steady 1:30 pose)
    private function drawCrankIcon(dc as Graphics.Dc, cx as Number, cy as Number, col as Number) as Void {
        var endX = cx + 6;
        var endY = cy - 9;

        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawCircle(cx, cy + 1, 6);
        dc.fillCircle(cx, cy + 1, 2);
        dc.drawLine(cx, cy + 1, endX, endY);
        dc.setPenWidth(3);
        dc.drawLine(endX - 4, endY, endX + 4, endY);
        dc.setPenWidth(1);
    }

    // 4. Symmetrical HR x Cadence Band (same 30px Barlow Bold & shared flat baseline, zero horizontal line)
    private function drawHrAndCadence(dc as Graphics.Dc, fg as Number, muted as Number) as Void {
        var hrStr = (_heartRate != null) ? (_heartRate as Number).format("%d") : "--";
        var cadStr = (_cadence != null) ? (_cadence as Number).format("%d") : "--";
        var numY = _hrY;
        var iconCy = numY + (_hBio / 2);
        var isZ5 = (_hrZone == 5);

        if (isZ5) {
            // Symmetric crimson Z5 redline pill tightly fitted to Heart + HR digits
            var hrW = dc.getTextWidthInPixels(hrStr, _fBio);
            var pillW = 36 + hrW + 10;
            if (pillW > 122) { pillW = 122; }
            dc.setColor(LayoutMetrics.HR_Z5_BG, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(LayoutMetrics.MARGIN_X, numY - 5, pillW, _hBio + 10, 6);
            drawHeartIcon(dc, 29, iconCy, LayoutMetrics.HR_Z5_FG, LayoutMetrics.HR_Z5_BG, _hrZone);
            dc.setColor(LayoutMetrics.HR_Z5_FG, Graphics.COLOR_TRANSPARENT);
            dc.drawText(46, numY, _fBio, hrStr, Graphics.TEXT_JUSTIFY_LEFT);
        } else {
            var heartCol = (_hrZone >= 1 && _hrZone <= 5) ? LayoutMetrics.HR_ZONE_COLORS[_hrZone - 1] : muted;
            drawHeartIcon(dc, 28, iconCy, heartCol, LayoutMetrics.HEART_TEXT, _hrZone);
            dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(46, numY, _fBio, hrStr, Graphics.TEXT_JUSTIFY_LEFT);
        }

        // Right half: identical 30px baseline & ink weight for harmonious bilateral balance
        drawCrankIcon(dc, 152, iconCy, muted);
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(171, numY, _fBio, cadStr, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Crisp vector Distance route icon (11x10px: bottom-left origin dot -> winding route -> top-right destination dot)
    private function drawDistIcon(dc as Graphics.Dc, x as Number, midY as Number, col as Number) as Void {
        var topY = midY - 4;
        var botY = midY + 4;
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x + 2, botY - 1, 2);
        dc.fillCircle(x + 9, topY + 1, 2);
        dc.setPenWidth(2);
        dc.drawLine(x + 2, botY - 1, x + 5, midY + 1);
        dc.drawLine(x + 5, midY + 1, x + 6, midY - 1);
        dc.drawLine(x + 6, midY - 1, x + 9, topY + 1);
        dc.setPenWidth(1);
    }

    // Crisp vector Ascent icon (8x8px solid upward triangle ▲)
    private function drawAscentIcon(dc as Graphics.Dc, x as Number, midY as Number, col as Number) as Void {
        var topY = midY - 4;
        var botY = midY + 4;
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[x + 4, topY], [x, botY], [x + 8, botY]]);
    }

    // Crisp vector Altitude icon (12x9px twin-peak mountain silhouette, unmistakably distinct from ▲ ascent)
    private function drawAltitudeIcon(dc as Graphics.Dc, x as Number, midY as Number, col as Number) as Void {
        var topY = midY - 4;
        var botY = midY + 4;
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        // Primary tall left peak + secondary right shoulder peak
        dc.fillPolygon([[x, botY], [x + 4, topY], [x + 8, botY]]);
        dc.fillPolygon([[x + 5, botY], [x + 9, topY + 3], [x + 12, botY]]);
    }

    // 5. Bottom 3-Icon Slash Telemetry Bar: [Dist Icon] 24.8km / [▲] 549m / [⛰] 328m
    private function drawBottomTelemetryBar(dc as Graphics.Dc, fg as Number, muted as Number, slashCol as Number) as Void {
        var distVal = _distanceKm;
        var distStr = (distVal != null) ? ((distVal as Float).format("%.1f") + "km") : "--km";
        var ascStr  = (_ascentM != null) ? ((_ascentM as Number).format("%d") + "m") : "--m";
        var altStr  = (_altitudeM != null) ? ((_altitudeM as Number).format("%d") + "m") : "--m";

        var bFont = _fBottom;
        var distIconW = 11;
        var ascIconW  = 8;
        var altIconW  = 12;
        var iconGap   = 3;
        var slashPad  = 5;
        var slashW    = _wSlashBottom;

        var distW = dc.getTextWidthInPixels(distStr, bFont);
        var ascW  = dc.getTextWidthInPixels(ascStr, bFont);
        var altW  = dc.getTextWidthInPixels(altStr, bFont);

        var totalW = distIconW + iconGap + distW + (slashPad * 2) + slashW +
                     ascIconW  + iconGap + ascW  + (slashPad * 2) + slashW +
                     altIconW  + iconGap + altW;

        // Tier 1 condense: tighten slash & icon gaps cleanly
        if (totalW > LayoutMetrics.BAR_W) {
            slashPad = 3;
            iconGap = 2;
            totalW = distIconW + iconGap + distW + (slashPad * 2) + slashW +
                     ascIconW  + iconGap + ascW  + (slashPad * 2) + slashW +
                     altIconW  + iconGap + altW;
        }
        // Tier 2 condense: drop decimal on >= 100 km rides
        if (totalW > LayoutMetrics.BAR_W && distVal != null && (distVal as Float) >= 99.95) {
            distStr = Math.round(distVal as Float).toNumber().format("%d") + "km";
            distW = dc.getTextWidthInPixels(distStr, bFont);
            totalW = distIconW + iconGap + distW + (slashPad * 2) + slashW +
                     ascIconW  + iconGap + ascW  + (slashPad * 2) + slashW +
                     altIconW  + iconGap + altW;
        }
        // Tier 3 condense (wide APAC bitmap with 100km+ & 1000m+ & 1000m+): step down font gracefully
        if (totalW > LayoutMetrics.BAR_W) {
            bFont = _fZoneBadge;
            slashPad = 2;
            slashW = dc.getTextWidthInPixels("/", bFont);
            distW = dc.getTextWidthInPixels(distStr, bFont);
            ascW  = dc.getTextWidthInPixels(ascStr, bFont);
            altW  = dc.getTextWidthInPixels(altStr, bFont);
            totalW = distIconW + iconGap + distW + (slashPad * 2) + slashW +
                     ascIconW  + iconGap + ascW  + (slashPad * 2) + slashW +
                     altIconW  + iconGap + altW;
        }

        var bFontH = dc.getFontHeight(bFont);
        var y = _bottomY + ((_hBottom - bFontH) / 2);
        var iconMidY = y + (bFontH / 2);
        var x = LayoutMetrics.CENTER_X - (totalW / 2);
        if (x < LayoutMetrics.BAR_MARGIN_X) { x = LayoutMetrics.BAR_MARGIN_X; }

        // 1. Distance
        drawDistIcon(dc, x, iconMidY, muted);
        x += distIconW + iconGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, bFont, distStr, Graphics.TEXT_JUSTIFY_LEFT);
        x += distW + slashPad;

        // /
        dc.setColor(slashCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, bFont, "/", Graphics.TEXT_JUSTIFY_LEFT);
        x += slashW + slashPad;

        // 2. Ascent
        drawAscentIcon(dc, x, iconMidY, muted);
        x += ascIconW + iconGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, bFont, ascStr, Graphics.TEXT_JUSTIFY_LEFT);
        x += ascW + slashPad;

        // /
        dc.setColor(slashCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, bFont, "/", Graphics.TEXT_JUSTIFY_LEFT);
        x += slashW + slashPad;

        // 3. Altitude
        drawAltitudeIcon(dc, x, iconMidY, muted);
        x += altIconW + iconGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, bFont, altStr, Graphics.TEXT_JUSTIFY_LEFT);
    }
}
