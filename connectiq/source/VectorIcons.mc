// [INPUT]: 依赖 Toybox.Graphics、Toybox.Lang、Toybox.Math 与 LayoutMetrics 调色板常量
// [OUTPUT]: 导出零帧分配的矢量图元绘制函数（顶栏斜切速度条、心电波形心形、曲柄、里程、爬升、海拔、ClimbPro 坡度楔）
// [POS]: connectiq/source 的无状态矢量图元渲染模块，被 TelemetryBands 调用
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

module VectorIcons {
    // Reusable scratch vertices & polygon views mutated in-place (0 per-frame Array allocations)
    var _p0 as Graphics.Point2D = [0, 0];
    var _p1 as Graphics.Point2D = [0, 0];
    var _p2 as Graphics.Point2D = [0, 0];
    var _p3 as Graphics.Point2D = [0, 0];
    var _tri as Array<Graphics.Point2D>? = null;
    var _quad as Array<Graphics.Point2D>? = null;

    function fillTri(
        dc as Graphics.Dc,
        x0 as Number,
        y0 as Number,
        x1 as Number,
        y1 as Number,
        x2 as Number,
        y2 as Number
    ) as Void {
        _p0[0] = x0; _p0[1] = y0;
        _p1[0] = x1; _p1[1] = y1;
        _p2[0] = x2; _p2[1] = y2;
        if (_tri == null) {
            _tri = [_p0, _p1, _p2] as Array<Graphics.Point2D>;
        }
        dc.fillPolygon(_tri as Array<Graphics.Point2D>);
    }

    function fillQuad(
        dc as Graphics.Dc,
        x0 as Number,
        y0 as Number,
        x1 as Number,
        y1 as Number,
        x2 as Number,
        y2 as Number,
        x3 as Number,
        y3 as Number
    ) as Void {
        _p0[0] = x0; _p0[1] = y0;
        _p1[0] = x1; _p1[1] = y1;
        _p2[0] = x2; _p2[1] = y2;
        _p3[0] = x3; _p3[1] = y3;
        if (_quad == null) {
            _quad = [_p0, _p1, _p2, _p3] as Array<Graphics.Point2D>;
        }
        dc.fillPolygon(_quad as Array<Graphics.Point2D>);
    }

    // Exact 2px slanted Live Speed accent bar flush under the obsidian top bar (0..50 km/h -> 0..canvasW)
    function drawSpeedBar(
        dc as Graphics.Dc,
        speedKmh as Float?,
        y as Number,
        canvasW as Number,
        isNight as Boolean
    ) as Void {
        if (speedKmh == null) {
            return;
        }
        var spd = speedKmh as Float;
        if (spd <= 0.1) {
            return;
        }
        var ratio = spd / LayoutMetrics.SPEED_BAR_MAX_KMH;
        if (ratio > 1.0) { ratio = 1.0; }
        var barW = Math.round(ratio * canvasW.toFloat()).toNumber();
        if (barW < 4) { barW = 4; }

        var barCol = isNight ? LayoutMetrics.NIGHT_SPD_BAR_BASE : LayoutMetrics.DAY_SPD_BAR_BASE;
        dc.setColor(barCol, Graphics.COLOR_TRANSPARENT);
        if (barW >= canvasW) {
            dc.fillRectangle(0, y, canvasW, LayoutMetrics.SPEED_BAR_H);
        } else {
            // Two exact 1px horizontal rows with crisp 1px slant tip (avoids CIQ polygon +1px inclusive-edge bloat)
            dc.fillRectangle(0, y, barW, 1);
            dc.fillRectangle(0, y + 1, (barW > 1) ? (barW - 1) : barW, 1);
        }
    }

    // Vibrant 5-zone colored Heart icon (22x21px) with crisp 1px ECG pulse waveform inside
    function drawHeartIcon(
        dc as Graphics.Dc,
        cx as Number,
        cy as Number,
        col as Number,
        ecgCol as Number
    ) as Void {
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx - 5, cy - 3, 6);
        dc.fillCircle(cx + 5, cy - 3, 6);
        dc.fillRectangle(cx - 5, cy - 3, 10, 4);
        fillTri(dc, cx - 10, cy, cx + 10, cy, cx, cy + 11);

        // Crisp 1px ECG pulse line (lead-in -> R-peak -> S-dip -> rebound -> lead-out)
        dc.setColor(ecgCol, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawLine(cx - 7, cy, cx - 4, cy);
        dc.drawLine(cx - 4, cy, cx - 2, cy - 4);
        dc.drawLine(cx - 2, cy - 4, cx + 1, cy + 4);
        dc.drawLine(cx + 1, cy + 4, cx + 3, cy - 1);
        dc.drawLine(cx + 3, cy - 1, cx + 7, cy);
    }

    // Static classic single-arm bicycle Crank + horizontal pedal bar icon (steady 1:30 pose)
    function drawCrankIcon(dc as Graphics.Dc, cx as Number, cy as Number, col as Number) as Void {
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

    // Crisp vector Distance route icon (11x10px: bottom-left origin dot -> winding route -> top-right destination dot)
    function drawDistIcon(dc as Graphics.Dc, x as Number, midY as Number, col as Number) as Void {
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

    // Crisp vector Ascent icon (8x8px solid upward triangle)
    function drawAscentIcon(dc as Graphics.Dc, x as Number, midY as Number, col as Number) as Void {
        var topY = midY - 4;
        var botY = midY + 4;
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        fillTri(dc, x + 4, topY, x, botY, x + 8, botY);
    }

    // Crisp vector Altitude icon (12x9px twin-peak mountain silhouette, distinct from ascent triangle)
    function drawAltitudeIcon(dc as Graphics.Dc, x as Number, midY as Number, col as Number) as Void {
        var topY = midY - 4;
        var botY = midY + 4;
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        fillTri(dc, x, botY, x + 4, topY, x + 8, botY);
        fillTri(dc, x + 5, botY, x + 9, topY + 3, x + 12, botY);
    }

    // 7-tier ClimbPro-inspired semantic color mapping for slope wedges
    function getGradeWedgeColor(gv as Float, isNight as Boolean) as Number {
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

    // Draws uphill/downhill/flat ClimbPro slope wedge or null-grade baseline track
    function drawGradeWedge(
        dc as Graphics.Dc,
        gradeVal as Float?,
        wedgeL as Number,
        wedgeR as Number,
        wedgeBaseY as Number,
        maxWedgeH as Number,
        trackCol as Number,
        isNight as Boolean
    ) as Void {
        var baseThick = 3;
        var capH = maxWedgeH;
        if (capH < baseThick + 2) {
            capH = baseThick + 2;
        }

        if (gradeVal != null) {
            var gv = gradeVal as Float;
            var wedgeCol = getGradeWedgeColor(gv, isNight);
            var clampedMag = gv.abs();
            if (clampedMag > 12.0) {
                clampedMag = 12.0;
            }
            var riseH = baseThick + Math.round((clampedMag / 12.0) * (capH - baseThick).toFloat()).toNumber();

            dc.setColor(wedgeCol, Graphics.COLOR_TRANSPARENT);
            if (gv >= 1.0) {
                fillQuad(
                    dc,
                    wedgeL, wedgeBaseY,
                    wedgeR, wedgeBaseY,
                    wedgeR, wedgeBaseY - riseH,
                    wedgeL, wedgeBaseY - baseThick
                );
            } else if (gv <= -1.0) {
                fillQuad(
                    dc,
                    wedgeL, wedgeBaseY,
                    wedgeR, wedgeBaseY,
                    wedgeR, wedgeBaseY - baseThick,
                    wedgeL, wedgeBaseY - riseH
                );
            } else {
                dc.fillRectangle(wedgeL, wedgeBaseY - baseThick, wedgeR - wedgeL, baseThick);
            }
        } else {
            dc.setColor(trackCol, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(wedgeL, wedgeBaseY - 2, wedgeR - wedgeL, 2);
        }
    }
}
