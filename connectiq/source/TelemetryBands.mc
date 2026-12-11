// [INPUT]: 依赖 Toybox.Graphics/Lang/Math/System、TelemetrySession、RenderMetrics、VectorIcons、PowerDeckRenderer 与 LayoutMetrics
// [OUTPUT]: 导出无状态 TelemetryBands 渲染模块（顶栏含 12h AM/PM 与佳明上标小时圈时、速度、坡度、E3 悬浮心率折线/心率踏频、底栏与分屏紧凑布局）
// [POS]: connectiq/source 的扁平带级绘制层，由 VeloGlanceView.onUpdate 逐段直接调度以严控 VM 栈深度
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;

module TelemetryBands {
    const KMH_TO_MPH = 0.621371;
    const M_TO_FT = 3.28084;

    // Module-level formatted string caches (rebuild only when minute/second changes)
    var _lastClockKey as Number = -1;
    var _cachedClockStr as String = "00:00";
    var _cachedAmPmStr as String = "";
    var _lastLapSec as Number = -1;
    var _cachedLapHrStr as String = "";
    var _cachedLapMsStr as String = "0:00";
    var _lastRideSec as Number = -1;
    var _cachedRideStr as String = "0:00:00";

    function toDisplaySpeed(kmh as Float?, isStatute as Boolean) as Float? {
        if (kmh == null) { return null; }
        return isStatute ? ((kmh as Float) * KMH_TO_MPH) : kmh;
    }

    function toDisplayDist(km as Float?, isStatute as Boolean) as Float? {
        if (km == null) { return null; }
        return isStatute ? ((km as Float) * KMH_TO_MPH) : km;
    }

    function toDisplayElev(meters as Number?, isStatute as Boolean) as Number? {
        if (meters == null) { return null; }
        return isStatute ? Math.round((meters as Number).toFloat() * M_TO_FT).toNumber() : meters;
    }

    function formatDuration(sec as Number, forceHours as Boolean) as String {
        var sVal = (sec < 0) ? 0 : sec;
        var h = sVal / 3600;
        var m = (sVal % 3600) / 60;
        var s = sVal % 60;
        if (forceHours || h > 0) {
            return h.format("%d") + ":" + m.format("%02d") + ":" + s.format("%02d");
        }
        return m.format("%d") + ":" + s.format("%02d");
    }

    function formatClockStr(hour24 as Number, min as Number, is24Hour as Boolean) as String {
        var hr = hour24;
        if (!is24Hour) {
            hr = hr % 12;
            if (hr == 0) { hr = 12; }
        }
        return hr.format(is24Hour ? "%02d" : "%d") + ":" + min.format("%02d");
    }

    function formatAmPmStr(hour24 as Number, is24Hour as Boolean) as String {
        if (is24Hour) { return ""; }
        return (hour24 >= 12) ? "PM" : "AM";
    }

    function syncClockCache(is24Hour as Boolean) as Void {
        var clock = System.getClockTime();
        var key = (is24Hour ? 10000 : 0) + (clock.hour * 60) + clock.min;
        if (key != _lastClockKey) {
            _lastClockKey = key;
            _cachedClockStr = formatClockStr(clock.hour, clock.min, is24Hour);
            _cachedAmPmStr = formatAmPmStr(clock.hour, is24Hour);
        }
    }

    // Garmin-native Lap Timer split: <1h -> ("", "M:SS"); >=1h -> ("H", "MM:SS") for upper-left micro hour
    function formatLapHourStr(sec as Number) as String {
        var sVal = (sec < 0) ? 0 : sec;
        var h = sVal / 3600;
        return (h > 0) ? h.format("%d") : "";
    }

    function formatLapMinSecStr(sec as Number) as String {
        var sVal = (sec < 0) ? 0 : sec;
        var h = sVal / 3600;
        var m = (sVal % 3600) / 60;
        var s = sVal % 60;
        return (h > 0) ? (m.format("%02d") + ":" + s.format("%02d")) : (m.format("%d") + ":" + s.format("%02d"));
    }

    function syncLapCache(sec as Number) as Void {
        if (sec != _lastLapSec) {
            _lastLapSec = sec;
            _cachedLapHrStr = formatLapHourStr(sec);
            _cachedLapMsStr = formatLapMinSecStr(sec);
        }
    }

    function getRideDurationStr(sec as Number) as String {
        if (sec != _lastRideSec) {
            _lastRideSec = sec;
            _cachedRideStr = formatDuration(sec, true);
        }
        return _cachedRideStr;
    }

    function formatSpeed(kmh as Float?) as String {
        if (kmh == null) {
            return "--.-";
        }
        var sv = kmh as Float;
        return (sv >= 99.95) ? Math.round(sv).toNumber().format("%d") : sv.format("%.1f");
    }

    // Compact layout for split-screen / narrow data fields (e.g. 246x160 or 122x100 on Edge 540)
    function drawCompactLayout(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        track as Number,
        zoneColors as Array<Number>,
        isNight as Boolean
    ) as Void {
        var cx = rm.canvasW / 2;
        var margin = (rm.canvasW >= 160) ? 8 : 4;
        var usableW = rm.canvasW - (margin * 2);

        var curZ = session.powerZone;
        PowerDeckRenderer.drawZoneTimeBar(dc, session.zoneSec, curZ, margin, 9, usableW, track, zoneColors, isNight);

        var pRaw = (session.powerVal != null) ? (session.powerVal as Number).format("%d") : "--";
        var powerCol = (curZ >= 1 && curZ <= LayoutMetrics.POWER_ZONE_COUNT) ? zoneColors[curZ - 1] : fg;
        var pFont = rm.fBio;
        var pH = rm.hBio;
        if (rm.canvasH >= 130 && rm.canvasW >= 160) {
            pFont = rm.fPower4;
            pH = rm.hPower4;
        } else if (rm.canvasH < 72) {
            pFont = rm.fGrade;
            pH = rm.hGrade;
        }
        var pW = dc.getTextWidthInPixels(pRaw, pFont);
        if (pW > usableW) {
            pFont = rm.fGrade;
            pH = rm.hGrade;
            pW = dc.getTextWidthInPixels(pRaw, pFont);
        }

        var pY = ((rm.canvasH - pH) / 2) - 4;
        if (pY < 20) { pY = 20; }
        var over = RenderMetrics.italicOverhang(pH);
        if (pW + over + 4 + rm.wWattLbl <= usableW) {
            var startX = cx - ((pW + over + 4 + rm.wWattLbl) / 2);
            dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX, pY, pFont, pRaw, Graphics.TEXT_JUSTIFY_LEFT);
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX + pW + over + 4, pY + pH - 2 - rm.bLbl, rm.fLbl, "W", Graphics.TEXT_JUSTIFY_LEFT);
        } else {
            dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, pY, pFont, pRaw, Graphics.TEXT_JUSTIFY_CENTER);
        }

        if (rm.canvasH >= 110 && rm.canvasW >= 160) {
            var dispSpd = toDisplaySpeed(session.speedKmh, rm.isStatuteDist);
            var spdNum = formatSpeed(dispSpd);
            var hrNum = (session.hrVal != null) ? (session.hrVal as Number).format("%d") : "--";
            var spdStr = (dispSpd != null) ? (spdNum + rm.spdCompactUnitStr) : "--";
            var hrStr = (session.hrVal != null) ? (hrNum + "bpm") : "--";
            var wStr = (session.wPrimeEnabled && session.wPrimePct != null)
                ? ("W'" + (session.wPrimePct as Number).format("%d") + "%")
                : "";
            var footer = spdStr + " / " + hrStr + ((wStr.length() > 0) ? (" / " + wStr) : "");
            var fFont = rm.fSubVal;
            var fBase = rm.bSubVal;
            if (dc.getTextWidthInPixels(footer, fFont) > usableW) {
                fFont = rm.fLbl;
                fBase = rm.bLbl;
            }
            if (wStr.length() > 0 && dc.getTextWidthInPixels(footer, fFont) > usableW) {
                footer = spdStr + " / " + hrStr;
            }
            if (dc.getTextWidthInPixels(footer, fFont) > usableW) {
                footer = spdNum + " / " + hrNum;
            }
            dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, rm.canvasH - fBase - 5, fFont, footer, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    // 1. Obsidian Top Time Bar (0..23) — Full-size clock (+8px AM/PM in 12h) & Garmin superscript-hour Lap / Ride
    function drawTopTimeBar(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        isNight as Boolean
    ) as Void {
        syncClockCache(rm.is24Hour);
        var clockStr = _cachedClockStr;
        var amPmStr = _cachedAmPmStr;
        var clampedLapSec = (session.lapTimeSec > session.timerSec) ? session.timerSec : session.lapTimeSec;
        syncLapCache(clampedLapSec);
        var lapHrStr = _cachedLapHrStr;
        var lapMsStr = _cachedLapMsStr;
        var rideStr = getRideDurationStr(session.timerSec);

        var barH = rm.topBarH;
        dc.setColor(isNight ? LayoutMetrics.NIGHT_BAR_BG : LayoutMetrics.DAY_BAR_BG, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, 0, rm.canvasW, barH);
        if (isNight) {
            dc.setColor(LayoutMetrics.NIGHT_BAR_DIVIDER, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(0, barH - 1, rm.canvasW, barH - 1);
        }

        // Clock ALWAYS retains full-size fZoneBadge (never shrinks in 12h or 10h+ mode)
        var clkFont = rm.fZoneBadge;
        var clockW = dc.getTextWidthInPixels(clockStr, clkFont);
        var amPmW = (amPmStr.length() > 0) ? (2 + dc.getTextWidthInPixels(amPmStr, rm.fMicro8)) : 0;
        var leftTotalW = clockW + amPmW;

        var tFont = rm.fSubVal;
        var tBase = rm.bSubVal;
        var slashPad = 3;
        var slashW = rm.wSlashSub;
        var lapHrW = (lapHrStr.length() > 0) ? (dc.getTextWidthInPixels(lapHrStr, rm.fMicro8) + 1) : 0;
        var lapMsW = dc.getTextWidthInPixels(lapMsStr, tFont);
        var rideW = dc.getTextWidthInPixels(rideStr, tFont);
        var rightW = lapHrW + lapMsW + (slashPad * 2) + slashW + rideW;
        var rightMargin = LayoutMetrics.MARGIN_RIGHT - 2;
        var usableW = rightMargin - LayoutMetrics.MARGIN_X;

        if (leftTotalW + rightW + 8 > usableW) {
            slashPad = 2;
            rightW = lapHrW + lapMsW + (slashPad * 2) + slashW + rideW;
        }
        if (leftTotalW + rightW + 6 > usableW) {
            tFont = rm.fLbl;
            tBase = rm.bLbl;
            slashW = rm.wSlashMicro;
            slashPad = 1;
            lapMsW = dc.getTextWidthInPixels(lapMsStr, tFont);
            rideW = dc.getTextWidthInPixels(rideStr, tFont);
        }

        var clkY = 2;
        var tY = (clkY + rm.bZoneBadge) - tBase;
        if (tY < 2) { tY = 2; }

        var barFg = isNight ? LayoutMetrics.NIGHT_BAR_FG : LayoutMetrics.DAY_BAR_FG;
        var barSub = isNight ? LayoutMetrics.NIGHT_BAR_SUB : LayoutMetrics.DAY_BAR_SUB;
        dc.setColor(barFg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(LayoutMetrics.MARGIN_X, clkY, clkFont, clockStr, Graphics.TEXT_JUSTIFY_LEFT);
        if (amPmStr.length() > 0) {
            var amPmY = (clkY + rm.bZoneBadge) - rm.bMicro8;
            dc.setColor(barSub, Graphics.COLOR_TRANSPARENT);
            dc.drawText(LayoutMetrics.MARGIN_X + clockW + 2, amPmY, rm.fMicro8, amPmStr, Graphics.TEXT_JUSTIFY_LEFT);
        }

        var slashX = rightMargin - rideW - slashPad - slashW;
        dc.setColor(barFg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rightMargin, tY, tFont, rideStr, Graphics.TEXT_JUSTIFY_RIGHT);
        dc.setColor(isNight ? LayoutMetrics.NIGHT_BAR_SLASH : LayoutMetrics.DAY_BAR_SLASH, Graphics.COLOR_TRANSPARENT);
        dc.drawText(slashX, tY, tFont, "/", Graphics.TEXT_JUSTIFY_LEFT);

        var lapRightX = slashX - slashPad;
        dc.setColor(barSub, Graphics.COLOR_TRANSPARENT);
        dc.drawText(lapRightX, tY, tFont, lapMsStr, Graphics.TEXT_JUSTIFY_RIGHT);
        if (lapHrStr.length() > 0) {
            // Garmin-native superscript hour anchored in upper-left corner of Lap MM:SS
            dc.drawText(lapRightX - lapMsW - 1, 2, rm.fMicro8, lapHrStr, Graphics.TEXT_JUSTIFY_RIGHT);
        }
    }

    // 2a. Left Motion Band: 44px Italic Speed + stacked italic "km /h" (or "mi /h") + "LP / AVG" slash row
    function drawSpeed(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        divCol as Number
    ) as Void {
        var spdStr = formatSpeed(toDisplaySpeed(session.speedKmh, rm.isStatuteDist));
        var spdW = dc.getTextWidthInPixels(spdStr, rm.fSpeed);

        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(LayoutMetrics.MARGIN_X, rm.speedY, rm.fSpeed, spdStr, Graphics.TEXT_JUSTIFY_LEFT);

        var unitX = LayoutMetrics.MARGIN_X + spdW + RenderMetrics.italicOverhang(rm.hSpeed) + 3;
        var unitBotY = rm.speedY + rm.hSpeed - 2 - rm.bLbl;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(unitX, unitBotY - rm.bLbl - 1, rm.fLbl, rm.distUnitStr, Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(unitX, unitBotY, rm.fLbl, "/h", Graphics.TEXT_JUSTIFY_LEFT);

        var lapStr = formatSpeed(toDisplaySpeed(session.lapAvgSpeedKmh, rm.isStatuteDist));
        var avgStr = formatSpeed(toDisplaySpeed(session.avgSpeedKmh, rm.isStatuteDist));
        var sFont = rm.fSubVal;
        var sBase = rm.bSubVal;
        var lapValW = dc.getTextWidthInPixels(lapStr, sFont);
        var avgValW = dc.getTextWidthInPixels(avgStr, sFont);
        var sepGap = 5;
        var lblGap = 3;
        var rowTotalW = rm.wLpMicro + lblGap + lapValW + (sepGap * 2) + rm.wSlashMicro + rm.wAvgMicro + lblGap + avgValW;

        // Tier 1 tighten keeps standard 4-char speeds (e.g. 34.2 / 33.8 = 157px) crisp in 14px fSubVal with 8px gap before wedge@177
        if (rowTotalW > 158) {
            sepGap = 2;
            lblGap = 2;
            rowTotalW = rm.wLpMicro + lblGap + lapValW + (sepGap * 2) + rm.wSlashMicro + rm.wAvgMicro + lblGap + avgValW;
        }
        if (rowTotalW > 161) {
            sFont = rm.fLbl;
            sBase = rm.bLbl;
            sepGap = 2;
            lblGap = 2;
            lapValW = dc.getTextWidthInPixels(lapStr, sFont);
        }

        var lblY = rm.spdSubY + sBase - rm.bLbl;
        var rx = LayoutMetrics.MARGIN_X;

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY, rm.fLbl, "LP", Graphics.TEXT_JUSTIFY_LEFT);
        rx += rm.wLpMicro + lblGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, rm.spdSubY, sFont, lapStr, Graphics.TEXT_JUSTIFY_LEFT);
        rx += lapValW + sepGap;

        dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY, rm.fLbl, "/", Graphics.TEXT_JUSTIFY_LEFT);
        rx += rm.wSlashMicro + sepGap;

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, lblY, rm.fLbl, "AVG", Graphics.TEXT_JUSTIFY_LEFT);
        rx += rm.wAvgMicro + lblGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rx, rm.spdSubY, sFont, avgStr, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // 2b. Right Motion Band: 24px Italic Grade + "%" + ClimbPro slope wedge
    function drawGrade(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        track as Number,
        isNight as Boolean
    ) as Void {
        var gNumStr = "--";
        var hasGrade = (session.gradeVal != null);
        if (hasGrade) {
            var gv = session.gradeVal as Float;
            var mag = gv.abs();
            if (mag < 0.05) {
                gNumStr = "0.0";
            } else {
                var sign = (gv < 0.0) ? "-" : "+";
                gNumStr = (mag >= 9.95) ? (sign + Math.round(mag).toNumber().format("%d")) : (sign + mag.format("%.1f"));
            }
        }

        var numW = dc.getTextWidthInPixels(gNumStr, rm.fGrade);
        var gOver = RenderMetrics.italicOverhang(rm.hGrade);
        var gStartX = LayoutMetrics.MARGIN_RIGHT - 2 - (numW + gOver + 2 + rm.wPctLbl);
        var gNumY = rm.speedY + 2;

        dc.setColor(hasGrade ? fg : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(gStartX, gNumY, rm.fGrade, gNumStr, Graphics.TEXT_JUSTIFY_LEFT);
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(gStartX + numW + gOver + 2, gNumY + (rm.hGrade - 2) - rm.bLbl, rm.fLbl, "%", Graphics.TEXT_JUSTIFY_LEFT);

        var wedgeBaseY = rm.spdSubY + rm.bSubVal;
        VectorIcons.drawGradeWedge(dc, session.gradeVal, 177, LayoutMetrics.MARGIN_RIGHT, wedgeBaseY, wedgeBaseY - (gNumY + rm.hGrade) - 5, track, isNight);
    }

    // 4a. Floating E3 36s HR Zone Sparkline (no gray horizontal baseline; dynamic >=20bpm span; 1 Hz endpoint pulse)
    function drawHrSparkline(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        isNight as Boolean
    ) as Void {
        var cnt = session.hrHistCnt;
        if (cnt <= 0) {
            return;
        }
        var hrPalette = isNight ? LayoutMetrics.NIGHT_HR_ZONE_COLORS : LayoutMetrics.HR_ZONE_COLORS;
        var cap = TelemetrySession.HR_HIST_SIZE;
        var startIdx = (cnt < cap) ? 0 : session.hrHistIdx;
        var xLeft = LayoutMetrics.MARGIN_X;
        var spanW = LayoutMetrics.MARGIN_RIGHT - xLeft;
        var yTop = rm.dividerY - 6;
        var plotH = 12;

        if (cnt == 1) {
            var h0 = session.hrHist[startIdx];
            var z0 = session.resolveHrZone(h0);
            var c0 = (z0 >= 1 && z0 <= 5) ? hrPalette[z0 - 1] : (isNight ? LayoutMetrics.NIGHT_MUTED : LayoutMetrics.DAY_MUTED);
            dc.setColor(c0, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(LayoutMetrics.MARGIN_RIGHT, rm.dividerY, 2);
            return;
        }

        // Dynamic auto-range over visible samples with minimum 20 bpm vertical span
        var minH = 999;
        var maxH = 0;
        for (var i = 0; i < cnt; i += 1) {
            var v = session.hrHist[(startIdx + i) % cap];
            if (v < minH) { minH = v; }
            if (v > maxH) { maxH = v; }
        }
        var spanH = maxH - minH;
        if (spanH < 20) {
            var pad = (20 - spanH) / 2;
            minH -= pad;
            spanH = 20;
        }

        var denom = (cnt > 1) ? (cnt - 1) : 1;
        var prevX = xLeft;
        var firstV = session.hrHist[startIdx];
        var prevY = yTop + plotH - (((firstV - minH) * plotH) / spanH);

        dc.setPenWidth(2);
        var lastCol = isNight ? LayoutMetrics.NIGHT_MUTED : LayoutMetrics.DAY_MUTED;
        for (var k = 1; k < cnt; k += 1) {
            var v = session.hrHist[(startIdx + k) % cap];
            var curX = xLeft + ((k * spanW) / denom);
            var curY = yTop + plotH - (((v - minH) * plotH) / spanH);
            if (curY < yTop) { curY = yTop; }
            if (curY > yTop + plotH) { curY = yTop + plotH; }
            var z = session.resolveHrZone(v);
            lastCol = (z >= 1 && z <= 5) ? hrPalette[z - 1] : (isNight ? LayoutMetrics.NIGHT_MUTED : LayoutMetrics.DAY_MUTED);
            dc.setColor(lastCol, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(prevX, prevY, curX, curY);
            prevX = curX;
            prevY = curY;
        }
        dc.setPenWidth(1);

        // 1 Hz subtle breathing heartbeat dot at rightmost live HR sample
        var pulseR = ((session.hrHistIdx % 2) == 0) ? 3 : 2;
        dc.setColor(lastCol, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(prevX, prevY, pulseR);
    }

    // 4. Floating E3 HR Sparkline + Symmetrical 36px Italic HR (ECG Heart) / Tall AA Slash / Cadence (Crank)
    function drawHrAndCadence(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        divCol as Number,
        isNight as Boolean
    ) as Void {
        drawHrSparkline(dc, session, rm, isNight);

        var hrStr = (session.hrVal != null) ? (session.hrVal as Number).format("%d") : "--";
        var cadStr = (session.cadenceVal != null) ? (session.cadenceVal as Number).format("%d") : "--";
        var numY = rm.hrY;
        var iconCy = numY + (rm.hBio / 2);
        var hrZone = session.hrZone;

        // Guard 200+ bpm wide digits (e.g. "204" = 81px in fBio) so Z5 pill & HR text never exceed x=116 before '/' at x=118
        var hrFont = rm.fBio;
        var hrTextY = numY;
        var hrW = dc.getTextWidthInPixels(hrStr, hrFont);
        if (hrW > 71) {
            hrFont = rm.fGrade;
            hrTextY = numY + ((rm.hBio - rm.hGrade) / 2);
            hrW = dc.getTextWidthInPixels(hrStr, hrFont);
        }

        if (hrZone == 5) {
            var pillX = LayoutMetrics.MARGIN_X - 2;
            var pillW = (39 - pillX) + hrW + 6;
            if (pillW > 106) { pillW = 106; }
            dc.setColor(LayoutMetrics.HR_Z5_BG, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(pillX, numY - 4, pillW, rm.hBio + 7, 6);
            VectorIcons.drawHeartIcon(dc, 24, iconCy, LayoutMetrics.HR_Z5_FG, LayoutMetrics.HR_Z5_BG);
            dc.setColor(LayoutMetrics.HR_Z5_FG, Graphics.COLOR_TRANSPARENT);
            dc.drawText(39, hrTextY, hrFont, hrStr, Graphics.TEXT_JUSTIFY_LEFT);
        } else {
            var hrPalette = isNight ? LayoutMetrics.NIGHT_HR_ZONE_COLORS : LayoutMetrics.HR_ZONE_COLORS;
            var heartCol = (hrZone >= 1 && hrZone <= 5) ? hrPalette[hrZone - 1] : muted;
            VectorIcons.drawHeartIcon(dc, 23, iconCy, heartCol, LayoutMetrics.getHeartTextColor(isNight));
            dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(39, hrTextY, hrFont, hrStr, Graphics.TEXT_JUSTIFY_LEFT);
        }

        // Tall antialiased motorsport diagonal slash '/' from FontBio36 separating HR & Cadence
        dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(125, numY, rm.fBio, "/", Graphics.TEXT_JUSTIFY_CENTER);

        var cadFont = rm.fBio;
        var cadTextY = numY;
        var cadW = dc.getTextWidthInPixels(cadStr, cadFont);
        var cadOver = RenderMetrics.italicOverhang(rm.hBio);
        if (cadW > 71) {
            cadFont = rm.fGrade;
            cadTextY = numY + ((rm.hBio - rm.hGrade) / 2);
            cadW = dc.getTextWidthInPixels(cadStr, cadFont);
            cadOver = RenderMetrics.italicOverhang(rm.hGrade);
        }
        var cadX = 165;
        var crankCx = 148;
        if (cadX + cadW + cadOver > LayoutMetrics.MARGIN_RIGHT) {
            cadX = LayoutMetrics.MARGIN_RIGHT - cadW - cadOver;
            crankCx = cadX - 17;
            if (crankCx < 143) { crankCx = 143; }
        }
        VectorIcons.drawCrankIcon(dc, crankCx, iconCy, muted);
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cadX, cadTextY, cadFont, cadStr, Graphics.TEXT_JUSTIFY_LEFT);
    }

    // 5. Bottom 3-Icon Telemetry Bar: [Route] 4.6km | [▲] 257m | [⛰] 240m (or mi / ft, <= 226px)
    function drawBottomTelemetryBar(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        divCol as Number
    ) as Void {
        var distVal = toDisplayDist(session.distanceKm, rm.isStatuteDist);
        var distNum = "--";
        if (distVal != null) {
            var dv = distVal as Float;
            distNum = (dv >= 99.95) ? Math.round(dv).toNumber().format("%d") : dv.format("%.1f");
        }
        var dispAsc = toDisplayElev(session.ascentM, rm.isStatuteElev);
        var dispAlt = toDisplayElev(session.altitudeM, rm.isStatuteElev);
        var ascNum = (dispAsc != null) ? (dispAsc as Number).format("%d") : "--";
        var altNum = (dispAlt != null) ? (dispAlt as Number).format("%d") : "--";

        var bFont = rm.fSubVal;
        var bBase = rm.bSubVal;
        var iconGap = 3;
        var sepPad = 6;
        var unitsW = rm.wDistUnit + (rm.wElevUnit * 2);

        var distW = dc.getTextWidthInPixels(distNum, bFont);
        var ascW = dc.getTextWidthInPixels(ascNum, bFont);
        var altW = dc.getTextWidthInPixels(altNum, bFont);
        var totalW = 33 + unitsW + (iconGap * 3) + distW + ascW + altW + (sepPad * 4);

        // Tier 1 condense: tighten gaps cleanly
        if (totalW > 226) {
            iconGap = 2;
            sepPad = 4;
            totalW = 33 + unitsW + (iconGap * 3) + distW + ascW + altW + (sepPad * 4);
        }
        // Tier 2 condense: step numbers down to 11px italic FontLbl13 (999km/mi | 9999m/32800ft | 4500m/14500ft <= 226px)
        if (totalW > 226) {
            bFont = rm.fLbl;
            bBase = rm.bLbl;
            iconGap = 2;
            sepPad = 3;
            distW = dc.getTextWidthInPixels(distNum, bFont);
            ascW = dc.getTextWidthInPixels(ascNum, bFont);
            altW = dc.getTextWidthInPixels(altNum, bFont);
            totalW = 33 + unitsW + (iconGap * 3) + distW + ascW + altW + (sepPad * 4);
        }

        var y = rm.bottomY + ((rm.bSubVal - bBase) / 2);
        var uY = y + bBase - rm.bLbl;
        var iconMidY = y + (bBase / 2) + 1;
        var x = LayoutMetrics.CENTER_X - (totalW / 2);
        if (x < LayoutMetrics.BAR_MARGIN_X) { x = LayoutMetrics.BAR_MARGIN_X; }

        VectorIcons.drawDistIcon(dc, x, iconMidY, muted);
        x += 11 + iconGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, bFont, distNum, Graphics.TEXT_JUSTIFY_LEFT);
        x += distW;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, uY, rm.fLbl, rm.distUnitStr, Graphics.TEXT_JUSTIFY_LEFT);
        x += rm.wDistUnit + sepPad;

        dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(x, y + 2, x, y + bBase - 1);
        x += 1 + sepPad;

        VectorIcons.drawAscentIcon(dc, x, iconMidY, muted);
        x += 8 + iconGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, bFont, ascNum, Graphics.TEXT_JUSTIFY_LEFT);
        x += ascW;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, uY, rm.fLbl, rm.elevUnitStr, Graphics.TEXT_JUSTIFY_LEFT);
        x += rm.wElevUnit + sepPad;

        dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(x, y + 2, x, y + bBase - 1);
        x += 1 + sepPad;

        VectorIcons.drawAltitudeIcon(dc, x, iconMidY, muted);
        x += 12 + iconGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, bFont, altNum, Graphics.TEXT_JUSTIFY_LEFT);
        x += altW;
        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, uY, rm.fLbl, rm.elevUnitStr, Graphics.TEXT_JUSTIFY_LEFT);
    }
}
