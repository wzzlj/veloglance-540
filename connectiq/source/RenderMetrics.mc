// [INPUT]: 依赖 Toybox.Graphics、Toybox.Lang、Toybox.System、Toybox.WatchUi、Rez.Fonts 与 LayoutMetrics 几何常量
// [OUTPUT]: 导出 RenderMetrics 类，管理 9 套 7.5° 赛车斜体 BMFont、0..322px 纵向锚点、公/英制单位缓存与斜体悬伸补偿
// [POS]: connectiq/source 的字体、单位与度量缓存层，由 VeloGlanceView 持有并传入 PowerDeckRenderer 与 TelemetryBands
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

class RenderMetrics {
    // Static lookup table — zero per-frame String formatting for zone pills
    static const POWER_ZONE_LABELS = ["--", "Z1", "Z2", "Z3", "Z4", "Z5", "Z6", "Z7"];

    // 9 custom 7.5-deg motorsport Bold-Italic Barlow BMFonts (100% identical across WW & APAC)
    public var fPower as Graphics.FontType = Graphics.FONT_NUMBER_THAI_HOT;
    public var fPower4 as Graphics.FontType = Graphics.FONT_NUMBER_HOT;
    public var fSpeed as Graphics.FontType = Graphics.FONT_NUMBER_HOT;
    public var fBio as Graphics.FontType = Graphics.FONT_NUMBER_MEDIUM;
    public var fGrade as Graphics.FontType = Graphics.FONT_NUMBER_MILD;
    public var fZoneBadge as Graphics.FontType = Graphics.FONT_MEDIUM;
    public var fSubVal as Graphics.FontType = Graphics.FONT_SMALL;
    public var fLbl as Graphics.FontType = Graphics.FONT_XTINY;
    public var fMicro8 as Graphics.FontType = Graphics.FONT_XTINY;

    // Cached canvas size, device settings (12/24h & Metric/Statute) & 0..322px deckless anchors
    public var metricsCached as Boolean = false;
    public var unitsMeasured as Boolean = false;
    public var canvasW as Number = LayoutMetrics.CANVAS_W;
    public var canvasH as Number = LayoutMetrics.CANVAS_H;
    public var is24Hour as Boolean = true;
    public var isStatuteDist as Boolean = false;
    public var isStatuteElev as Boolean = false;
    public var distUnitStr as String = "km";
    public var elevUnitStr as String = "m";
    public var spdCompactUnitStr as String = "km/h";

    public var topBarH as Number = 23;
    public var speedBarY as Number = 23;
    public var speedY as Number = 33;
    public var spdSubY as Number = 85;
    public var p2Y as Number = 113;
    public var powerY as Number = 127;
    public var powerSubY as Number = 203;
    public var dividerY as Number = 230;
    public var hrY as Number = 247;
    public var bottomY as Number = 301;

    // Cached font heights & baselines matching actual BMFont common headers
    public var hPower as Number = 70;
    public var hPower4 as Number = 52;
    public var hSpeed as Number = 46;
    public var hBio as Number = 38;
    public var hGrade as Number = 27;
    public var hZoneBadge as Number = 20;
    public var bZoneBadge as Number = 19; // barlow_zone.fnt: lineHeight=20, base=19
    public var hSubVal as Number = 20;
    public var bSubVal as Number = 15;    // barlow_sub_17.fnt: lineHeight=20, base=15
    public var hLbl as Number = 16;
    public var bLbl as Number = 12;       // barlow_lbl_13.fnt: lineHeight=16, base=12
    public var hMicro8 as Number = 10;
    public var bMicro8 as Number = 9;     // barlow_micro_8.fnt: lineHeight=10, base=9

    // Cached static label & punctuation pixel widths (zero per-frame measurement churn)
    public var wZoneBadgeMax as Number = 30;
    public var wLpMicro as Number = 17;
    public var wAvgMicro as Number = 27;
    public var wNpMicro as Number = 19;
    public var w30sMicro as Number = 23;
    public var wWPrimeMicro as Number = 17;
    public var wSlashMicro as Number = 7;
    public var wSlashSub as Number = 8;
    public var wPctLbl as Number = 10;
    public var wWattLbl as Number = 12;
    public var wDistUnit as Number = 19;
    public var wElevUnit as Number = 12;

    // Cached power window unit string ("3s W" / "10s W" / "30s W") & measured width
    private var _cachedWinLabel as String = "";
    private var _winUnitReady as Boolean = false;
    public var winUnitStr as String = "3s W";
    public var wWinUnit as Number = 36;

    function initialize() {
        initFonts();
        refreshDeviceSettings();
    }

    // Optical spacing cushion for zero-clip 7.5-deg italic BMFonts (xoffset + width <= xadvance)
    static function italicOverhang(fontH as Number) as Number {
        return (fontH >= 40) ? 2 : 1;
    }

    private function initFonts() as Void {
        fPower     = WatchUi.loadResource(Rez.Fonts.FontPower68) as WatchUi.FontResource;
        fPower4    = WatchUi.loadResource(Rez.Fonts.FontPower50) as WatchUi.FontResource;
        fSpeed     = WatchUi.loadResource(Rez.Fonts.FontSpeed44) as WatchUi.FontResource;
        fBio       = WatchUi.loadResource(Rez.Fonts.FontBio36) as WatchUi.FontResource;
        fGrade     = WatchUi.loadResource(Rez.Fonts.FontGrade24) as WatchUi.FontResource;
        fZoneBadge = WatchUi.loadResource(Rez.Fonts.FontZoneBadge) as WatchUi.FontResource;
        fSubVal    = WatchUi.loadResource(Rez.Fonts.FontSub17) as WatchUi.FontResource;
        fLbl       = WatchUi.loadResource(Rez.Fonts.FontLbl13) as WatchUi.FontResource;
        fMicro8    = WatchUi.loadResource(Rez.Fonts.FontMicro8) as WatchUi.FontResource;
    }

    function refreshDeviceSettings() as Void {
        var ds = System.getDeviceSettings();
        is24Hour = ds.is24Hour;
        var newStatDist = (ds.distanceUnits == System.UNIT_STATUTE);
        var newStatElev = (ds.elevationUnits == System.UNIT_STATUTE);
        if (!unitsMeasured || newStatDist != isStatuteDist || newStatElev != isStatuteElev) {
            isStatuteDist = newStatDist;
            isStatuteElev = newStatElev;
            distUnitStr = isStatuteDist ? "mi" : "km";
            elevUnitStr = isStatuteElev ? "ft" : "m";
            spdCompactUnitStr = isStatuteDist ? "mph" : "km/h";
            unitsMeasured = false;
        }
    }

    function syncUnitWidths(dc as Graphics.Dc) as Void {
        if (!unitsMeasured) {
            wDistUnit = dc.getTextWidthInPixels(distUnitStr, fLbl);
            wElevUnit = dc.getTextWidthInPixels(elevUnitStr, fLbl);
            unitsMeasured = true;
        }
    }

    function cacheMetrics(dc as Graphics.Dc) as Void {
        canvasW = dc.getWidth();
        canvasH = dc.getHeight();
        refreshDeviceSettings();
        _winUnitReady = false;

        hPower     = dc.getFontHeight(fPower);
        hPower4    = dc.getFontHeight(fPower4);
        hSpeed     = dc.getFontHeight(fSpeed);
        hBio       = dc.getFontHeight(fBio);
        hGrade     = dc.getFontHeight(fGrade);
        hZoneBadge = dc.getFontHeight(fZoneBadge);
        hSubVal    = dc.getFontHeight(fSubVal);
        hLbl       = dc.getFontHeight(fLbl);
        hMicro8    = dc.getFontHeight(fMicro8);

        var dZone = Graphics.getFontDescent(fZoneBadge);
        if (dZone < 0) { dZone = 0; }
        bZoneBadge = hZoneBadge - dZone;
        var dSub = Graphics.getFontDescent(fSubVal);
        if (dSub < 0) { dSub = 0; }
        bSubVal = hSubVal - dSub;
        var dLbl = Graphics.getFontDescent(fLbl);
        if (dLbl < 0) { dLbl = 0; }
        bLbl = hLbl - dLbl;
        var dMicro = Graphics.getFontDescent(fMicro8);
        if (dMicro < 0) { dMicro = 0; }
        bMicro8 = hMicro8 - dMicro;

        wZoneBadgeMax = dc.getTextWidthInPixels("Z4", fZoneBadge);
        wLpMicro      = dc.getTextWidthInPixels("LP", fLbl);
        wAvgMicro     = dc.getTextWidthInPixels("AVG", fLbl);
        wNpMicro      = dc.getTextWidthInPixels("NP", fLbl);
        w30sMicro     = dc.getTextWidthInPixels("30s", fLbl);
        wWPrimeMicro  = dc.getTextWidthInPixels("W'", fLbl);
        wSlashMicro   = dc.getTextWidthInPixels("/", fLbl);
        wSlashSub     = dc.getTextWidthInPixels("/", fSubVal);
        wPctLbl       = dc.getTextWidthInPixels("%", fLbl);
        wWattLbl      = dc.getTextWidthInPixels("W", fLbl);
        syncUnitWidths(dc);

        // Deterministic 0..322px deckless motorsport vertical rhythm (bSubVal=15)
        topBarH = hZoneBadge + 3; // 20 + 3 = 23px obsidian top bar
        speedBarY = topBarH;      // 23..25: exact 2px slanted Live Speed accent bar
        speedY = speedBarY + LayoutMetrics.SPEED_BAR_H + 8; // 33..79 (ink 34..78)
        spdSubY = speedY + hSpeed + 6;                      // 85..105 (ink 86..99)

        p2Y = spdSubY + bSubVal + 13;                       // 113..119: 6px Zwift stacked bar (111..121 active)
        powerY = p2Y + LayoutMetrics.P2_BAR_H + 8;          // 127..197: 68px giant italic Power
        powerSubY = powerY + hPower + 6;                    // 203..223 (ink 204..217)
        dividerY = powerSubY + bSubVal + 12;                // 230: crisp 1px horizontal divider

        // Bottom 3-icon bar anchored 6px above bottom edge; HR x Cadence mathematically centered in corridor
        bottomY = canvasH - LayoutMetrics.MARGIN_Y - bSubVal; // 322 - 6 - 15 = 301 (ink 302..315)
        var bottomInkTop = bottomY + 1;
        var corridorTop = dividerY + 1;
        var hrInkH = hBio - 2; // barlow_36 ink spans [+1..+36] = 36px
        var hrInkTop = corridorTop + ((bottomInkTop - corridorTop - hrInkH) / 2);
        hrY = hrInkTop - 1;    // 247 (ink 248..283 -> symmetric ~17px above / 18px below)

        metricsCached = true;
    }

    // Lazily updates cached "<winLabel> W" string and pixel width only when window setting changes
    function syncWindowUnit(dc as Graphics.Dc, winLabel as String) as Void {
        if (!_winUnitReady || !_cachedWinLabel.equals(winLabel)) {
            _cachedWinLabel = winLabel;
            winUnitStr = winLabel + " W";
            wWinUnit = dc.getTextWidthInPixels(winUnitStr, fLbl);
            _winUnitReady = true;
        }
    }
}
