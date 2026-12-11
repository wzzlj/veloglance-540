// [INPUT]: 依赖 Toybox.Graphics/Lang、TelemetrySession、RenderMetrics 与 LayoutMetrics 调色板常量
// [OUTPUT]: 导出无状态 PowerDeckRenderer 模块（Zwift 6 区时间堆叠条、drawHero 与 drawSubRow），严控 Edge 540 VM 栈深度
// [POS]: connectiq/source 的功率主区专用渲染模块，由 VeloGlanceView.onUpdate 直接扁平调度，并向 TelemetryBands 提供堆叠条绘制
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Graphics;
import Toybox.Lang;

module PowerDeckRenderer {
    // Reusable scratch buffers for zero-allocation 6-zone bar width allocation
    var _barEff as Array<Number> = [0, 0, 0, 0, 0, 0];
    var _barRems as Array<Number> = [0, 0, 0, 0, 0, 0];
    var _barWidths as Array<Number> = [0, 0, 0, 0, 0, 0];

    // Allocates exact integer pixel widths summing to totalW (0 if no active/ridden zones yet).
    // Guarantees >=3px for ridden inactive zones and >=12px (8px on narrow compact) for the active zone.
    function computeZoneBarWidths(
        zoneSec as Array<Number>,
        activeZone as Number,
        totalW as Number,
        outWidths as Array<Number>
    ) as Number {
        var activeSlot = (activeZone >= 1) ? ((activeZone >= 6) ? 5 : (activeZone - 1)) : -1;
        var totalSec = 0;
        for (var i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
            var sec = (i < zoneSec.size() && zoneSec[i] > 0) ? zoneSec[i] : 0;
            if (i == activeSlot && sec == 0) {
                sec = 1;
            }
            _barEff[i] = sec;
            totalSec += sec;
            outWidths[i] = 0;
            _barRems[i] = 0;
        }
        if (totalSec <= 0 || totalW <= 0) {
            return 0;
        }

        var minActive = (totalW >= 120) ? 12 : 8;
        var minInactive = (totalW >= 120) ? 3 : 2;
        var baseSum = 0;
        for (var i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
            if (_barEff[i] > 0) {
                var minW = (i == activeSlot) ? minActive : minInactive;
                outWidths[i] = minW;
                baseSum += minW;
            }
        }

        if (baseSum > totalW) {
            var excess = baseSum - totalW;
            for (var i = 0; i < LayoutMetrics.P2_BAR_ZONES && excess > 0; i += 1) {
                if (outWidths[i] > 1) {
                    var cut = (outWidths[i] - 1 < excess) ? (outWidths[i] - 1) : excess;
                    outWidths[i] -= cut;
                    excess -= cut;
                }
            }
            return totalW;
        }

        var remain = totalW - baseSum;
        var assigned = 0;
        for (var i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
            if (_barEff[i] > 0) {
                var num = _barEff[i].toLong() * remain.toLong();
                var add = (num / totalSec.toLong()).toNumber();
                outWidths[i] += add;
                assigned += add;
                _barRems[i] = (num % totalSec.toLong()).toNumber();
            }
        }

        var leftover = remain - assigned;
        while (leftover > 0) {
            var bestIdx = -1;
            var bestRem = -1;
            for (var i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
                if (_barEff[i] > 0 && _barRems[i] > bestRem) {
                    bestRem = _barRems[i];
                    bestIdx = i;
                }
            }
            if (bestIdx < 0) { break; }
            outWidths[bestIdx] += 1;
            _barRems[bestIdx] = -1;
            leftover -= 1;
        }
        return totalW;
    }

    // Draws Zwift-style 6-zone time-stacked bar with Style A active pop-out (Day: black+white double frame; Night: white frame)
    function drawZoneTimeBar(
        dc as Graphics.Dc,
        zoneSec as Array<Number>,
        activeZone as Number,
        x0 as Number,
        baseY as Number,
        totalW as Number,
        track as Number,
        zoneColors as Array<Number>,
        isNight as Boolean
    ) as Void {
        var baseH = LayoutMetrics.P2_BAR_H;
        var r = LayoutMetrics.P2_BAR_R;
        var sumW = computeZoneBarWidths(zoneSec, activeZone, totalW, _barWidths);
        if (sumW <= 0) {
            dc.setColor(track, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(x0, baseY, totalW, baseH, r);
            return;
        }

        // Find first & last visible segments for crisp rounded pill ends without DC clip
        var firstIdx = -1;
        var lastIdx = -1;
        for (var i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
            if (_barWidths[i] > 0) {
                if (firstIdx < 0) { firstIdx = i; }
                lastIdx = i;
            }
        }

        var cx = x0;
        for (var i = 0; i < LayoutMetrics.P2_BAR_ZONES; i += 1) {
            var sw = _barWidths[i];
            if (sw <= 0) { continue; }
            dc.setColor(zoneColors[i], Graphics.COLOR_TRANSPARENT);
            if (i == firstIdx && i == lastIdx) {
                dc.fillRoundedRectangle(cx, baseY, sw, baseH, r);
            } else if (i == firstIdx) {
                if (sw >= r * 2) {
                    dc.fillRoundedRectangle(cx, baseY, sw, baseH, r);
                    dc.fillRectangle(cx + sw - r, baseY, r, baseH);
                } else {
                    dc.fillRectangle(cx, baseY, sw, baseH);
                }
            } else if (i == lastIdx) {
                if (sw >= r * 2) {
                    dc.fillRoundedRectangle(cx, baseY, sw, baseH, r);
                    dc.fillRectangle(cx, baseY, r, baseH);
                } else {
                    dc.fillRectangle(cx, baseY, sw, baseH);
                }
            } else {
                dc.fillRectangle(cx, baseY, sw, baseH);
            }
            cx += sw;
        }

        // Style A active zone highlight: height bump (6px -> 10px) + Day outer-black/inner-white frame or Night white frame
        if (activeZone >= 1 && activeZone <= LayoutMetrics.POWER_ZONE_COUNT) {
            var activeSlot = (activeZone >= 6) ? 5 : (activeZone - 1);
            var aw = _barWidths[activeSlot];
            if (aw > 0) {
                var ax = x0;
                for (var k = 0; k < activeSlot; k += 1) {
                    ax += _barWidths[k];
                }
                var activeH = LayoutMetrics.P2_BAR_ACTIVE_H;
                var activeY = baseY - ((activeH - baseH) / 2);
                var activeCol = zoneColors[activeZone - 1];

                if (!isNight) {
                    dc.setColor(0x000000, Graphics.COLOR_TRANSPARENT);
                    dc.fillRectangle(ax - 1, activeY, aw + 2, activeH);
                    dc.setColor(0xFFFFFF, Graphics.COLOR_TRANSPARENT);
                    dc.fillRectangle(ax, activeY + 1, aw, activeH - 2);
                    dc.setColor(activeCol, Graphics.COLOR_TRANSPARENT);
                    var innerW = (aw > 2) ? (aw - 2) : 1;
                    dc.fillRectangle(ax + 1, activeY + 2, innerW, activeH - 4);
                } else {
                    dc.setColor(0xFFFFFF, Graphics.COLOR_TRANSPARENT);
                    dc.fillRectangle(ax - 1, activeY, aw + 2, activeH);
                    dc.setColor(activeCol, Graphics.COLOR_TRANSPARENT);
                    dc.fillRectangle(ax, activeY + 1, aw, activeH - 2);
                }
            }
        }
    }

    // 3a. Zwift 6-zone time-stacked bar + 68px italic hero power + baseline-grounded Z-pill & "<win> W"
    function drawHero(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        track as Number,
        zoneColors as Array<Number>,
        isNight as Boolean
    ) as Void {
        var curZ = session.powerZone;
        drawZoneTimeBar(
            dc,
            session.zoneSec,
            curZ,
            LayoutMetrics.P2_BAR_X,
            rm.p2Y,
            LayoutMetrics.P2_BAR_W,
            track,
            zoneColors,
            isNight
        );

        var pStr = (session.powerVal != null) ? (session.powerVal as Number).format("%d") : "--";
        var hasZone = (curZ >= 1 && curZ <= LayoutMetrics.POWER_ZONE_COUNT);
        var powerCol = hasZone ? zoneColors[curZ - 1] : fg;
        var pFont = (pStr.length() >= 4) ? rm.fPower4 : rm.fPower;
        var pFontH = (pStr.length() >= 4) ? rm.hPower4 : rm.hPower;

        rm.syncWindowUnit(dc, session.powerWinLabel);
        var pW = dc.getTextWidthInPixels(pStr, pFont);
        var pOverhang = RenderMetrics.italicOverhang(pFontH);
        var badgeH = rm.hZoneBadge + ((pFontH <= 52) ? 6 : 8);
        var badgeW = rm.wZoneBadgeMax + 15;
        if (badgeW < 46) { badgeW = 46; }
        var rightColW = (badgeW > rm.wWinUnit) ? badgeW : rm.wWinUnit;
        var colGap = 8;
        var groupW = pW + pOverhang + colGap + rightColW;
        if (groupW > 224) {
            colGap = 5;
            groupW = pW + pOverhang + colGap + rightColW;
        }
        if (groupW > 224) {
            pFont = rm.fSpeed;
            pFontH = rm.hSpeed;
            pW = dc.getTextWidthInPixels(pStr, pFont);
            pOverhang = RenderMetrics.italicOverhang(pFontH);
            groupW = pW + pOverhang + colGap + rightColW;
        }

        var groupStartX = LayoutMetrics.CENTER_X - (groupW / 2);
        if (groupStartX < 10) { groupStartX = 10; }
        if (groupStartX + groupW > 236) {
            groupStartX = 236 - groupW;
            if (groupStartX < 10) { groupStartX = 10; }
        }
        var pTopY = rm.powerY + ((rm.hPower - pFontH) / 2);

        dc.setColor(powerCol, Graphics.COLOR_TRANSPARENT);
        dc.drawText(groupStartX, pTopY, pFont, pStr, Graphics.TEXT_JUSTIFY_LEFT);

        // Baseline-grounded right stack: "<win> W" flush with hero numeral baseline, bold italic Z-pill closely above
        var rightColCx = groupStartX + pW + pOverhang + colGap + (rightColW / 2);
        var unitY = (pTopY + pFontH - 2) - rm.bLbl;
        var badgeY = unitY - ((pFontH <= 52) ? 4 : 6) - badgeH;
        if (badgeY < pTopY) { badgeY = pTopY; }

        dc.setColor(hasZone ? powerCol : track, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(rightColCx - (badgeW / 2), badgeY, badgeW, badgeH, 6);
        dc.setColor(hasZone ? LayoutMetrics.getZoneBadgeTextColor(curZ, isNight) : muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            rightColCx,
            badgeY + ((badgeH - rm.hZoneBadge) / 2),
            rm.fZoneBadge,
            RenderMetrics.POWER_ZONE_LABELS[hasZone ? curZ : 0],
            Graphics.TEXT_JUSTIFY_CENTER
        );

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(rightColCx, unitY, rm.fLbl, rm.winUnitStr, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // 3b. Power Sub-Row: single-line vertical-pipe telemetry "NP 192 | LP 256 | W' 96%" (or "30s")
    function drawSubRow(
        dc as Graphics.Dc,
        session as TelemetrySession,
        rm as RenderMetrics,
        fg as Number,
        muted as Number,
        divCol as Number
    ) as Void {
        var subY = rm.powerSubY;
        var showWp = session.wPrimeEnabled;
        var is30s = (session.powerSubSlot == 1);
        var wMidLbl = is30s ? rm.w30sMicro : rm.wLpMicro;
        var midRaw = is30s ? session.power30s : session.lapAvgPower;

        var npStr = (session.npVal != null) ? (session.npVal as Number).format("%d") : "--";
        var midStr = (midRaw != null) ? (midRaw as Number).format("%d") : "--";
        var wStr = (session.wPrimePct != null) ? ((session.wPrimePct as Number).format("%d") + "%") : "--";

        var vFont = rm.fSubVal;
        var vBase = rm.bSubVal;
        var npW = dc.getTextWidthInPixels(npStr, vFont);
        var midW = dc.getTextWidthInPixels(midStr, vFont);
        var wW = showWp ? dc.getTextWidthInPixels(wStr, vFont) : 0;
        var wPad = (showWp && session.wPrimeLowAlert) ? 4 : 0;
        var lblGap = 3;
        var sepGap = 7;

        var totalW = rm.wNpMicro + lblGap + npW + (sepGap * 2) + 1 + wMidLbl + lblGap + midW;
        if (showWp) { totalW += (sepGap * 2) + 1 + (wPad * 2) + rm.wWPrimeMicro + lblGap + wW; }
        if (totalW > 222) {
            sepGap = 5;
            lblGap = 2;
            totalW = rm.wNpMicro + lblGap + npW + (sepGap * 2) + 1 + wMidLbl + lblGap + midW;
            if (showWp) { totalW += (sepGap * 2) + 1 + (wPad * 2) + rm.wWPrimeMicro + lblGap + wW; }
        }
        if (totalW > 222) {
            vFont = rm.fLbl;
            vBase = rm.bLbl;
            sepGap = 4;
            npW = dc.getTextWidthInPixels(npStr, vFont);
            midW = dc.getTextWidthInPixels(midStr, vFont);
            wW = showWp ? dc.getTextWidthInPixels(wStr, vFont) : 0;
            totalW = rm.wNpMicro + lblGap + npW + (sepGap * 2) + 1 + wMidLbl + lblGap + midW;
            if (showWp) { totalW += (sepGap * 2) + 1 + (wPad * 2) + rm.wWPrimeMicro + lblGap + wW; }
        }

        var lblY = subY + vBase - rm.bLbl;
        var cx = LayoutMetrics.CENTER_X - (totalW / 2);
        if (cx < 10) { cx = 10; }

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, lblY, rm.fLbl, "NP", Graphics.TEXT_JUSTIFY_LEFT);
        cx += rm.wNpMicro + lblGap;
        dc.setColor(session.npStale ? muted : fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, vFont, npStr, Graphics.TEXT_JUSTIFY_LEFT);
        cx += npW + sepGap;

        dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(cx, subY + 2, cx, subY + vBase - 1);
        cx += 1 + sepGap;

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, lblY, rm.fLbl, is30s ? "30s" : "LP", Graphics.TEXT_JUSTIFY_LEFT);
        cx += wMidLbl + lblGap;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, subY, vFont, midStr, Graphics.TEXT_JUSTIFY_LEFT);
        cx += midW + sepGap;

        if (showWp) {
            dc.setColor(divCol, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(cx, subY + 2, cx, subY + vBase - 1);
            cx += 1 + sepGap;

            if (session.wPrimeLowAlert) {
                dc.setColor(LayoutMetrics.W4_BG, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(cx, subY - 1, rm.wWPrimeMicro + lblGap + wW + (wPad * 2), vBase + 3, 4);
                dc.setColor(LayoutMetrics.W4_FG, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx + wPad, lblY, rm.fLbl, "W'", Graphics.TEXT_JUSTIFY_LEFT);
                dc.drawText(cx + wPad + rm.wWPrimeMicro + lblGap, subY, vFont, wStr, Graphics.TEXT_JUSTIFY_LEFT);
            } else {
                dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, lblY, rm.fLbl, "W'", Graphics.TEXT_JUSTIFY_LEFT);
                dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx + rm.wWPrimeMicro + lblGap, subY, vFont, wStr, Graphics.TEXT_JUSTIFY_LEFT);
            }
        }
    }
}
