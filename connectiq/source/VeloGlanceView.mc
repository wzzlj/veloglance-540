import Toybox.Activity;
import Toybox.Application.Properties;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

// VeloGlanceView: Edge 540 Complex DataField (246 x 322 px)
// Features MacBook Pro notch clock, full-width D3 & P2 bars, layered Grade slash,
// zone-colored Power hero, inline NP/LP/W', animated HR/Cadence icons, and inline bottom bar.
class VeloGlanceView extends WatchUi.DataField {
    private var _powerEngine as PowerEngine;
    private var _wPrimeEngine as WPrimeEngine;
    private var _gradeEngine as GradeEngine;
    private var _lapEngine as LapEngine;

    // Resolved fonts (VectorFont when supported, otherwise largest native fonts)
    private var _fPower as Graphics.FontType = Graphics.FONT_NUMBER_THAI_HOT;
    private var _fSpeed as Graphics.FontType = Graphics.FONT_NUMBER_HOT;
    private var _fHrCad as Graphics.FontType = Graphics.FONT_NUMBER_MEDIUM;
    private var _fGrade as Graphics.FontType = Graphics.FONT_NUMBER_MILD;
    private var _fSubVal as Graphics.FontType = Graphics.FONT_NUMBER_MILD;
    private var _fSpdSub as Graphics.FontType = Graphics.FONT_MEDIUM;
    private var _fEdge as Graphics.FontType = Graphics.FONT_MEDIUM;
    private var _fLbl as Graphics.FontType = Graphics.FONT_SMALL;
    private var _fMicro as Graphics.FontType = Graphics.FONT_XTINY;
    private var _fUnitBold as Graphics.FontType = Graphics.FONT_MEDIUM;

    // Cached render state (populated in compute, read in onUpdate)
    private var _speedKmh as Float? = null;
    private var _avgSpeedKmh as Float? = null;
    private var _speedDeltaKmh as Float? = null;
    private var _showD3 as Boolean = false;
    private var _heartRate as Number? = null;
    private var _cadence as Number? = null;
    private var _distanceKm as Float? = null;
    private var _ascentM as Number? = null;
    private var _timerSec as Number = 0;

    // Spike-filtered segment distance/time ride speed accumulator (consistent with distance & timer)
    private var _rideValidDistM as Double = 0.0d;
    private var _rideValidTimeMs as Double = 0.0d;
    private var _lastSpeedTimerMs as Number = -1;
    private var _lastRideDistM as Float? = null;
    private var _baselineReady as Boolean = false;
    private var _is24Hour as Boolean = true;
    private var _heartPulse as Boolean = false;
    private var _crankStep as Number = 0; // 0..5 -> precomputed 60-deg crank arm offsets
    private const CRANK_DX = [5, 9, 5, -5, -9, -5];
    private const CRANK_DY = [-8, 0, 8, 8, 0, -8];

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
    private var _hLbl as Number = 12;
    private var _hMicro as Number = 11;
    private var _hUnitBold as Number = 18;
    private var _wUnitCol as Number = 16;
    private var _wLpMicro as Number = 14;
    private var _wAvgMicro as Number = 24;
    private var _wNpMicro as Number = 16;
    private var _wWPrimeMicro as Number = 14;
    private var _wSlashMicro as Number = 6;
    private var _wSlashEdge as Number = 8;

    function initialize() {
        DataField.initialize();
        _powerEngine = new PowerEngine(245, 3);
        _wPrimeEngine = new WPrimeEngine(245, 20000);
        _gradeEngine = new GradeEngine();
        _lapEngine = new LapEngine();
        initFonts();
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
        _fLbl      = loadVec(txtFaces, 12, Graphics.FONT_SMALL);
        _fMicro    = loadVec(txtFaces, 11, Graphics.FONT_XTINY);
        _fUnitBold = loadVec(numFaces, 18, Graphics.FONT_MEDIUM);
    }

    function reloadSettings() as Void {
        var ftp = Properties.getValue("fallbackFtp") as Number?;
        var enableWp = Properties.getValue("enableWPrime") as Boolean?;
        var cp = Properties.getValue("criticalPower") as Number?;
        var wPrime = Properties.getValue("wPrimeJoules") as Number?;
        var win = Properties.getValue("powerWindow") as Number?;
        if (ftp == null || ftp <= 0) { ftp = 245; }
        _powerEngine.setConfig(ftp, (win != null) ? win : 3);

        // Dedicated toggle prevents stale 0 values in legacy .SET files from silently disabling W'
        if (enableWp != null && !(enableWp as Boolean)) {
            _wPrimeEngine.setConfig(null, null);
        } else {
            var cpVal = (cp != null && cp > 0) ? cp : ftp;
            var wpVal = (wPrime != null && wPrime > 0) ? wPrime : 20000;
            _wPrimeEngine.setConfig(cpVal, wpVal);
        }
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
        _hLbl      = dc.getFontHeight(_fLbl);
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

        // Measurement-driven vertical coordinates (zero overlap on both WW vector & APAC bitmap fonts)
        var topBarH = _hEdge + 3;
        _d3Y = topBarH + 7;
        if (_d3Y < LayoutMetrics.D3_Y) { _d3Y = LayoutMetrics.D3_Y; }
        _speedY = _d3Y + 7;
        _spdSubY = _speedY + _hSpeed + 2;
        if (_spdSubY < 92) { _spdSubY = 92; }

        _p2BaseY = _spdSubY + _hSpdSub + LayoutMetrics.P2_ACTIVE_H + 5;
        if (_p2BaseY < LayoutMetrics.P2_BASE_Y) { _p2BaseY = LayoutMetrics.P2_BASE_Y; }

        _bottomY = _canvasH - LayoutMetrics.MARGIN_Y - _hEdge;
        _hrY = _bottomY - _hHrCad - 8;

        var midTop = _p2BaseY + 8;
        var midAvail = _hrY - midTop - 4;
        var powerBlockH = _hPower + 2 + _hSubVal;
        var powerPad = (midAvail > powerBlockH) ? ((midAvail - powerBlockH) / 2) : 0;
        _powerY = midTop + powerPad;
        _powerSubY = _powerY + _hPower + 2;
        if (_powerSubY + _hSubVal > _hrY - 2) {
            _powerSubY = _hrY - _hSubVal - 2;
        }

        _metricsCached = true;
    }

    function onTimerLap() as Void {
        var info = Activity.getActivityInfo();
        var tMs = (info != null) ? info.timerTime : null;
        var distM = (info != null) ? info.elapsedDistance : null;
        _lapEngine.markLap(tMs, distM);
    }

    function onTimerReset() as Void {
        _powerEngine.resetAll();
        _wPrimeEngine.reset();
        _lapEngine.resetAll();
        _gradeEngine.reset();
        _rideValidDistM = 0.0d;
        _rideValidTimeMs = 0.0d;
        _lastSpeedTimerMs = -1;
        _lastRideDistM = null;
        _baselineReady = false;
        _avgSpeedKmh = null;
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
        _timerSec = (timerMs != null) ? (timerMs / 1000) : 0;

        // First-compute baseline seeding: if field loads mid-activity (timer > 2s), seed lap from now
        if (!_baselineReady && timerMs != null) {
            _baselineReady = true;
            if (timerMs > 2000) {
                _lapEngine.seedFrom(timerMs, info.elapsedDistance);
            } else {
                _lapEngine.resetAll();
            }
        }

        if (timerMs != null && (timerMs == 0 || (_lastSpeedTimerMs >= 0 && timerMs < _lastSpeedTimerMs))) {
            _rideValidDistM = 0.0d;
            _rideValidTimeMs = 0.0d;
            _lastSpeedTimerMs = -1;
            _lastRideDistM = info.elapsedDistance;
        }

        _powerEngine.update(info.currentPower, timerMs, isRecording);
        _wPrimeEngine.update(info.currentPower, timerMs, isRecording);
        _gradeEngine.update(info.altitude, info.elapsedDistance, info.currentSpeed, timerMs, isRecording);
        _lapEngine.update(timerMs, info.elapsedDistance, info.currentSpeed, info.currentPower, isRecording);

        // Speed & spike-filtered segment distance/time Ride AVG Speed
        var curSpd = info.currentSpeed;
        var validCur = isValidSpeedMps(curSpd);
        _speedKmh = validCur ? ((curSpd as Float) * 3.6) : null;

        if (isRecording && timerMs != null && timerMs > 0) {
            if (_lastSpeedTimerMs < 0) {
                _lastSpeedTimerMs = timerMs;
                _lastRideDistM = info.elapsedDistance;
                if (validCur) {
                    _rideValidDistM += (curSpd as Float).toDouble();
                    _rideValidTimeMs += 1000.0d;
                }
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

        if (_rideValidTimeMs > 0.0d) {
            _avgSpeedKmh = ((_rideValidDistM / (_rideValidTimeMs / 1000.0d)) * 3.6d).toFloat();
        } else {
            _avgSpeedKmh = null;
        }

        if (isRecording && timerMs != null && timerMs >= LayoutMetrics.D3_MIN_TIMER_MS &&
            _speedKmh != null && _avgSpeedKmh != null) {
            _speedDeltaKmh = (_speedKmh as Float) - (_avgSpeedKmh as Float);
            _showD3 = true;
        } else {
            _speedDeltaKmh = null;
            _showD3 = false;
        }

        _heartRate = info.currentHeartRate;
        if (_heartRate != null && (_heartRate as Number) > 0) {
            _heartPulse = !_heartPulse;
        } else {
            _heartPulse = false;
        }
        _cadence = info.currentCadence;
        if (_cadence != null && (_cadence as Number) > 0) {
            _crankStep = (_crankStep + 1) % 6;
        } else {
            _crankStep = 0;
        }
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
        var notchBg = isNight ? LayoutMetrics.NIGHT_NOTCH_BG : LayoutMetrics.DAY_NOTCH_BG;
        var notchFg = isNight ? LayoutMetrics.NIGHT_NOTCH_FG : LayoutMetrics.DAY_NOTCH_FG;
        var heartCol = isNight ? LayoutMetrics.NIGHT_HEART : LayoutMetrics.DAY_HEART;
        var slashCol = isNight ? LayoutMetrics.NIGHT_SLASH : LayoutMetrics.DAY_SLASH;
        var track = isNight ? LayoutMetrics.NIGHT_TRACK : LayoutMetrics.DAY_TRACK;

        dc.setColor(fg, bg);
        dc.clear();

        // Compact split-screen fallback when placed in a non-full-screen data field (< 260 px tall)
        if (_canvasH < 260) {
            drawCompactLayout(dc, fg, muted, track);
            return;
        }

        drawTopTimeBar(dc, fg, barBg, notchBg, notchFg);
        drawD3PaceBar(dc, fg, track);
        drawSpeedAndGrade(dc, fg, muted, slashCol, track);
        drawP2PowerZoneBar(dc, fg, track);
        drawPowerBlock(dc, fg, muted);
        drawHrAndCadence(dc, fg, muted, heartCol);
        drawBottomDistanceBar(dc, fg, muted);
    }

    // Compact layout for split-screen data fields (e.g. 246x160 dual field on Edge 540)
    private function drawCompactLayout(dc as Graphics.Dc, fg as Number, muted as Number, track as Number) as Void {
        var cx = _canvasW / 2;
        var margin = 8;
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

        // Primary zone-colored Power centered
        var pStr = (_powerEngine.displayPower != null) ? (_powerEngine.displayPower as Number).format("%d") : "--";
        var powerCol = (curZ >= 1 && curZ <= LayoutMetrics.P2_SEG_COUNT) ? LayoutMetrics.ZONE_COLORS[curZ - 1] : fg;
        var pFont = (_canvasH >= 130) ? _fSpeed : _fHrCad;
        var pH = dc.getFontHeight(pFont);
        var pY = ((_canvasH - pH) / 2) - 4;
        if (pY < 22) { pY = 22; }
        dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, pY, pFont, pStr + " W", Graphics.TEXT_JUSTIFY_CENTER);

        // Secondary compact footer: Speed | HR | W' (if height allows)
        if (_canvasH >= 110) {
            var spdStr = (_speedKmh != null) ? ((_speedKmh as Float).format("%.1f") + "km/h") : "--";
            var hrStr = (_heartRate != null) ? ((_heartRate as Number).format("%d") + "bpm") : "--";
            var wStr = (_wPrimeEngine.percent != null) ? ("W'" + (_wPrimeEngine.percent as Number).format("%d") + "%") : "";
            var footer = spdStr + " / " + hrStr + ((wStr.length() > 0) ? (" / " + wStr) : "");
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, _canvasH - _hEdge - 4, _fEdge, footer, Graphics.TEXT_JUSTIFY_CENTER);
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

    // Top bar: Light-gray status strip + MacBook Pro black notch with 12h/24h Clock
    private function drawTopTimeBar(dc as Graphics.Dc, fg as Number, barBg as Number, notchBg as Number, notchFg as Number) as Void {
        var clock = System.getClockTime();
        var hr = clock.hour;
        if (!_is24Hour) {
            hr = hr % 12;
            if (hr == 0) { hr = 12; }
        }
        var clockStr = hr.format("%02d") + ":" + clock.min.format("%02d");
        var rideStr = formatDuration(_timerSec, true);
        var lapStr = formatDuration(_lapEngine.lapTimeSec, false);

        var barH = _hEdge + 3;

        // Subtle gray top status bar background
        dc.setColor(barBg, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, 0, _canvasW, barH);

        // Fixed-width top-attached notch (64 px wide, generous room for 12:34:56 rides)
        var notchW = 64;
        var notchH = barH;
        var notchX = LayoutMetrics.CENTER_X - (notchW / 2);
        dc.setColor(notchBg, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(notchX, -8, notchW, notchH + 8, 7);

        // White clock centered inside the notch
        dc.setColor(notchFg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(LayoutMetrics.CENTER_X, 1, _fEdge, clockStr, Graphics.TEXT_JUSTIFY_CENTER);

        // Ride Time (left) & Lap Time (right)
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(LayoutMetrics.MARGIN_X, 1, _fEdge, rideStr, Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(LayoutMetrics.BAR_RIGHT, 1, _fEdge, lapStr, Graphics.TEXT_JUSTIFY_RIGHT);
    }

    private function drawD3PaceBar(dc as Graphics.Dc, fg as Number, track as Number) as Void {
        var y = _d3Y;
        var h = LayoutMetrics.D3_H;
        dc.setColor(track, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(LayoutMetrics.MARGIN_X, y, LayoutMetrics.BAR_W, h);

        // Center zero marker (2 x 11 px)
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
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
                    dc.fillRectangle(startX, y, px, h);
                    dc.fillRectangle(startX, y - 3, LayoutMetrics.D3_CAP_W, LayoutMetrics.D3_CAP_H);
                } else {
                    dc.fillRectangle(LayoutMetrics.CENTER_X + 1, y, px, h);
                    dc.fillRectangle(LayoutMetrics.CENTER_X + 1 + px - LayoutMetrics.D3_CAP_W, y - 3, LayoutMetrics.D3_CAP_W, LayoutMetrics.D3_CAP_H);
                }
            }
        }
    }

    // Left: Grade zone (x=9..72) | Hairline divider (x=84) | Right: Speed zone (x=92..237) with lowercase km /h
    private function drawSpeedAndGrade(dc as Graphics.Dc, fg as Number, muted as Number, slashCol as Number, track as Number) as Void {
        // 1. Left Layered Grade Module (centered within x=9..84, vertically centered in Speed band)
        var gx = 45;
        var gy = (_speedY + _spdSubY + _hSpdSub) / 2;

        // Always include explicit "+" or "-" sign so width never jitters across 0.0%
        var gStr = "+--%";
        if (_gradeEngine.gradePercent != null) {
            var gv = _gradeEngine.gradePercent as Float;
            var sign = (gv < 0.0) ? "-" : "+";
            var mag = gv.abs();
            gStr = (mag >= 10.0) ? (sign + Math.round(mag).toNumber().format("%d") + "%") : (sign + mag.format("%.1f") + "%");
        }

        // Background layer: bold extended slope slash centered within x=15..75
        if (_gradeEngine.gradePercent != null) {
            var rad = Math.toRadians(-_gradeEngine.slashAngleDeg);
            var halfLen = 30.0;
            var dx = Math.round(Math.cos(rad) * halfLen).toNumber();
            var dy = Math.round(Math.sin(rad) * halfLen).toNumber();
            dc.setPenWidth(10);
            dc.setColor(slashCol, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(gx - dx, gy - dy, gx + dx, gy + dy);
            dc.setPenWidth(1);
        } else {
            dc.setPenWidth(8);
            dc.setColor(slashCol, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(gx - 26, gy, gx + 26, gy);
            dc.setPenWidth(1);
        }

        // Foreground layer: always-signed 23px grade text optically centered at gx = 45
        dc.setColor((_gradeEngine.gradePercent != null) ? fg : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(gx, gy - (_hGrade / 2), _fGrade, gStr, Graphics.TEXT_JUSTIFY_CENTER);

        // Quiet 1px vertical separator at x = 84 to cleanly split Grade and Speed modules
        dc.setColor(track, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(84, _speedY + 4, 1, (_spdSubY + _hSpdSub) - _speedY - 8);

        // 2. Right Speed Module: strictly within x=92..237 (center spdCx = 166)
        var spdCx = 166;
        var spdStr = (_speedKmh != null) ? (_speedKmh as Float).format("%.1f") : "--.-";
        var spdY = _speedY;
        var spdW = dc.getTextWidthInPixels(spdStr, _fSpeed);
        var spdGap = 5;
        var spdTotalW = spdW + spdGap + _wUnitCol;
        var spdStartX = spdCx - (spdTotalW / 2);

        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(spdStartX, spdY, _fSpeed, spdStr, Graphics.TEXT_JUSTIFY_LEFT);

        // Stacked 2-line lowercase unit: "km" over "/h" with crisp 2px breathing room
        var unitX = spdStartX + spdW + spdGap;
        var unitBotY = spdY + _hSpeed - _hMicro - 5;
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
        dc.drawText(rx, lblY, _fMicro, "/", Graphics.TEXT_JUSTIFY_LEFT);
        rx += _wSlashMicro + 6;

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY, _fMicro, "AVG", Graphics.TEXT_JUSTIFY_LEFT);
        rx += _wAvgMicro + 3;

        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, rowY, _fSpdSub, avgStr, Graphics.TEXT_JUSTIFY_LEFT);
    }

    private function drawP2PowerZoneBar(dc as Graphics.Dc, fg as Number, track as Number) as Void {
        var curZ = _powerEngine.currentZone;
        var npZ = _powerEngine.npZone;

        for (var i = 0; i < LayoutMetrics.P2_SEG_COUNT; i += 1) {
            var segX = LayoutMetrics.MARGIN_X + i * (LayoutMetrics.P2_SEG_W + LayoutMetrics.P2_SEG_GAP);
            var isActive = (curZ == (i + 1));
            var h = isActive ? LayoutMetrics.P2_ACTIVE_H : LayoutMetrics.P2_INACTIVE_H;
            var y = _p2BaseY - h;
            dc.setColor(isActive ? LayoutMetrics.ZONE_COLORS[i] : track, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(segX, y, LayoutMetrics.P2_SEG_W, h);

            if (npZ == (i + 1)) {
                var cx = segX + (LayoutMetrics.P2_SEG_W / 2);
                var ty = _p2BaseY + 2;
                dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
                dc.fillPolygon([[cx, ty], [cx - 5, ty + 6], [cx + 5, ty + 6]]);
            }
        }
    }

    // Power hero (colored by active P2 zone) + centered inline NP / LP / W'
    private function drawPowerBlock(dc as Graphics.Dc, fg as Number, muted as Number) as Void {
        var pStr = (_powerEngine.displayPower != null) ? (_powerEngine.displayPower as Number).format("%d") : "--";
        var curZ = _powerEngine.currentZone;
        var powerCol = (curZ >= 1 && curZ <= LayoutMetrics.P2_SEG_COUNT) ? LayoutMetrics.ZONE_COLORS[curZ - 1] : fg;

        var pTopY = _powerY;
        // Strictly centered on screen x = 123; FIXED "3s/1s + W" closer at x = 204 (zero jitter)
        dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(LayoutMetrics.CENTER_X, pTopY, _fPower, pStr, Graphics.TEXT_JUSTIFY_CENTER);

        // FIXED right baseline-aligned "W" + dynamic window label ("3s" or "1s") at x = 196
        var unitX = 196;
        var wY = pTopY + _hPower - _hUnitBold - 8;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(unitX, wY - _hLbl + 1, _fLbl, _powerEngine.windowLabel, Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(unitX, wY, _fUnitBold, "W", Graphics.TEXT_JUSTIFY_LEFT);

        // Secondary row: Centered inline format NP 300 / LP 270 / W' 100% (18px values + 11px labels)
        var subY = _powerSubY;
        var lblY = subY + _hSubVal - _hMicro - 2;

        var npValStr = (_powerEngine.normalizedPower != null) ? (_powerEngine.normalizedPower as Number).format("%d") : "--";
        var lpValStr = (_lapEngine.lapAvgPower != null) ? (_lapEngine.lapAvgPower as Number).format("%d") : "--";
        var wValStr  = (_wPrimeEngine.percent != null) ? ((_wPrimeEngine.percent as Number).format("%d") + "%") : "--";

        var npValW = dc.getTextWidthInPixels(npValStr, _fSubVal);
        var lpValW = dc.getTextWidthInPixels(lpValStr, _fSubVal);
        var wValW  = dc.getTextWidthInPixels(wValStr, _fSubVal);
        var wPad   = _wPrimeEngine.isLowReserve ? 3 : 0;

        var lblGap = 2;
        var sepGap = 6;
        var totalW = _wNpMicro + lblGap + npValW + sepGap + _wSlashMicro + sepGap + _wLpMicro + lblGap + lpValW + sepGap + _wSlashMicro + sepGap + (wPad * 2) + _wWPrimeMicro + lblGap + wValW;
        var cx = LayoutMetrics.CENTER_X - (totalW / 2);

        // NP 300 (muted when stale after gap/disconnect so stale NP never masquerades as live)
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

        // LP 270
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, lblY, _fMicro, "LP", Graphics.TEXT_JUSTIFY_LEFT);
        cx += _wLpMicro + lblGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, _fSubVal, lpValStr, Graphics.TEXT_JUSTIFY_LEFT);
        cx += lpValW + sepGap;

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

    private function drawHeartIcon(dc as Graphics.Dc, cx as Number, cy as Number, col as Number, expanded as Boolean) as Void {
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        if (expanded) {
            dc.fillCircle(cx - 4, cy - 2, 5);
            dc.fillCircle(cx + 4, cy - 2, 5);
            dc.fillPolygon([[cx - 9, cy - 1], [cx + 9, cy - 1], [cx, cy + 8]]);
        } else {
            dc.fillCircle(cx - 4, cy - 2, 4);
            dc.fillCircle(cx + 4, cy - 2, 4);
            dc.fillPolygon([[cx - 8, cy - 1], [cx + 8, cy - 1], [cx, cy + 7]]);
        }
    }

    private function drawCrankIcon(dc as Graphics.Dc, cx as Number, cy as Number, col as Number, step as Number) as Void {
        var endX = cx + CRANK_DX[step];
        var endY = cy + CRANK_DY[step];

        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawCircle(cx, cy, 5);
        dc.fillCircle(cx, cy, 2);
        // Rotating crank arm + wider always-horizontal pedal bar at the tip
        dc.drawLine(cx, cy, endX, endY);
        dc.drawLine(endX - 4, endY, endX + 4, endY);
        dc.setPenWidth(1);
    }

    private function drawHrAndCadence(dc as Graphics.Dc, fg as Number, muted as Number, heartCol as Number) as Void {
        // HC2: Semantic icons (pulsing red Heart + rotating Crank) + 32px HR/Cadence
        var hrActive = (_heartRate != null && (_heartRate as Number) > 0);
        var hrStr = (_heartRate != null) ? (_heartRate as Number).format("%d") : "--";
        var cadStr = (_cadence != null) ? (_cadence as Number).format("%d") : "--";
        var numY = _hrY;
        var iconCy = numY + (_hHrCad / 2) - 1;

        // Left half balanced anchor: FIXED Pulsing Red Heart at x = 28, HR LEFT-aligned at x = 44
        var heartCx = 28;
        drawHeartIcon(dc, heartCx, iconCy, hrActive ? heartCol : muted, hrActive && _heartPulse);
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(44, numY, _fHrCad, hrStr, Graphics.TEXT_JUSTIFY_LEFT);

        // Right half balanced anchor: FIXED Rotating Crank at x = 144, Cadence LEFT-aligned at x = 162
        var crankCx = 144;
        drawCrankIcon(dc, crankCx, iconCy, muted, _crankStep);
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(162, numY, _fHrCad, cadStr, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Bottom bar: Transparent background, centered inline format: 2.6km / ▲549m / 2.0km
    private function drawBottomDistanceBar(dc as Graphics.Dc, fg as Number, muted as Number) as Void {
        var distStr = (_distanceKm != null) ? ((_distanceKm as Float).format("%.1f") + "km") : "--km";
        var ascStr = (_ascentM != null) ? ((_ascentM as Number).format("%d") + "m") : "--m";
        var lapDistStr = (_lapEngine.lapDistanceKm != null) ? ((_lapEngine.lapDistanceKm as Float).format("%.1f") + "km") : "--km";

        var y = _bottomY;
        var distW = dc.getTextWidthInPixels(distStr, _fEdge);
        var ascW = dc.getTextWidthInPixels(ascStr, _fEdge);
        var lapW = dc.getTextWidthInPixels(lapDistStr, _fEdge);
        var triW = 8;
        var triGap = 2;
        var slashPad = 4;

        var totalW = distW + (slashPad * 2) + _wSlashEdge + triW + triGap + ascW + (slashPad * 2) + _wSlashEdge + lapW;
        var x = LayoutMetrics.CENTER_X - (totalW / 2);

        // 2.6km
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, _fEdge, distStr, Graphics.TEXT_JUSTIFY_LEFT);
        x += distW + slashPad;

        // /
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, _fEdge, "/", Graphics.TEXT_JUSTIFY_LEFT);
        x += _wSlashEdge + slashPad;

        // Crisp vector ▲ triangle vertically centered with digits (guaranteed on all WW & APAC firmwares)
        var triMidX = x + (triW / 2);
        var triBotY = y + _hEdge - 7;
        var triTopY = triBotY - 7;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[triMidX, triTopY], [x, triBotY], [x + triW, triBotY]]);
        x += triW + triGap;

        // 549m
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, _fEdge, ascStr, Graphics.TEXT_JUSTIFY_LEFT);
        x += ascW + slashPad;

        // /
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, _fEdge, "/", Graphics.TEXT_JUSTIFY_LEFT);
        x += _wSlashEdge + slashPad;

        // 2.0km
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, _fEdge, lapDistStr, Graphics.TEXT_JUSTIFY_LEFT);
    }
}
