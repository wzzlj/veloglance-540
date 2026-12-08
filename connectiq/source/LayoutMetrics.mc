import Toybox.Graphics;
import Toybox.Lang;

// VeloGlance v2.3 — Edge 540 (246 x 322 px) Apex Telemetry Layout & MIP Palette
module LayoutMetrics {
    const CANVAS_W = 246;
    const CANVAS_H = 322;
    const CENTER_X = 123;
    const CENTER_Y = 161;

    // Optical outer frame: 12 px primary side margins, 9 px wide-bar bounds, 8 px bottom margin
    const MARGIN_X = 12;
    const MARGIN_RIGHT = 234;
    const BAR_MARGIN_X = 9;
    const BAR_W = 228;
    const BAR_RIGHT = 237;
    const MARGIN_Y = 8;

    // Sculpted Power Deck card geometry (zero borders, zero internal horizontal lines)
    const DECK_X = 8;
    const DECK_W = 230;
    const DECK_RADIUS = 8;

    // P2 Seven-Segment Power Zone bar inside Power Deck (4px inactive / 12px active)
    const P2_SEG_COUNT = 7;
    const P2_SEG_X = 16;
    const P2_SEG_W = 28;
    const P2_SEG_GAP = 3;
    const P2_INACTIVE_H = 4;
    const P2_ACTIVE_H = 12;

    // Day palette — pure white MIP substrate, obsidian bezel-merged top bar, subtle sculpted Power deck
    const DAY_BG = 0xFFFFFF;
    const DAY_DECK_BG = 0xF2F2EE;    // Soft architectural lift for Power Engine card (no borders)
    const DAY_BAR_BG = 0x111111;     // Obsidian top bar blends seamlessly into Edge 540 black glass bezel
    const DAY_BAR_FG = 0xFFFFFF;
    const DAY_BAR_SUB = 0xC8C8C4;
    const DAY_BAR_SLASH = 0x7A7A76;
    const DAY_FG = 0x000000;
    const DAY_MUTED = 0x484844;      // Crisp charcoal for metric labels & icons
    const DAY_SLASH = 0x8E8E88;      // Signature quiet "/" separator
    const DAY_TRACK = 0xD4D4CE;      // Clean inactive P2 bar track on soft deck

    // ClimbPro-inspired semantic grade wedge colors (Day — MIP high contrast)
    const DAY_GRADE_FLAT  = 0x777777; // |g| < 1%
    const DAY_GRADE_DOWN  = 0x0055AA; // Downhill <= -1%
    const DAY_GRADE_MILD  = 0x3A7A4C; // Uphill 1..3%
    const DAY_GRADE_MOD   = 0x007722; // Uphill 3..6%
    const DAY_GRADE_STEEP = 0xCC5500; // Uphill 6..9%
    const DAY_GRADE_HARD  = 0xAA0000; // Uphill 9..12%
    const DAY_GRADE_EXTR  = 0x660088; // Uphill >= 12%

    // Night palette — pure obsidian substrate & high-luminance legibility
    const NIGHT_BG = 0x000000;
    const NIGHT_DECK_BG = 0x16161A;
    const NIGHT_BAR_BG = 0x1C1C20;
    const NIGHT_BAR_FG = 0xFFFFFF;
    const NIGHT_BAR_SUB = 0xB0B0AC;
    const NIGHT_BAR_SLASH = 0x666664;
    const NIGHT_FG = 0xFFFFFF;
    const NIGHT_MUTED = 0xB4B4AE;
    const NIGHT_SLASH = 0x6E6E6A;
    const NIGHT_TRACK = 0x38383E;
    const NIGHT_GRADE_FLAT  = 0x666870;
    const NIGHT_GRADE_DOWN  = 0x4FA3E3;
    const NIGHT_GRADE_MILD  = 0x5E9E6E;
    const NIGHT_GRADE_MOD   = 0x3FB950;
    const NIGHT_GRADE_STEEP = 0xEB8B38;
    const NIGHT_GRADE_HARD  = 0xF04A44;
    const NIGHT_GRADE_EXTR  = 0xC278CC;

    // Alert badge & icon ink
    const HEART_TEXT = 0xFFFFFF;
    const W4_BG = 0xCC0000;
    const W4_FG = 0xFFFFFF;
    const HR_Z5_BG = 0xCC0000;
    const HR_Z5_FG = 0xFFFFFF;

    // 5-zone HR Heart colors (Z1..Z5, MIP-native saturated dark tones for white digit contrast)
    const HR_ZONE_COLORS = [
        0x555555, // Z1 Warm-up    (Slate)
        0x0055AA, // Z2 Endurance  (MIP Blue)
        0x007722, // Z3 Aerobic    (MIP Green)
        0xCC5500, // Z4 Threshold  (MIP Orange)
        0xCC0000  // Z5 Maximum    (MIP Crimson)
    ];

    // P2 & Power Hero Day zone colors (Z1..Z7 — MIP-native high-saturation dark palette)
    const DAY_ZONE_COLORS = [
        0x555555, // Z1 Recovery    <= 55%
        0x0055AA, // Z2 Endurance   55-75%
        0x007722, // Z3 Tempo       75-90%
        0xAA5500, // Z4 Threshold   90-105%
        0xCC3300, // Z5 VO2 Max     105-120%
        0xAA0000, // Z6 Anaerobic   120-150%
        0x660088  // Z7 Neuromusc.  > 150%
    ];

    // P2 & Power Hero Night zone colors (Z1..Z7 — high-luminance tones on black)
    const NIGHT_ZONE_COLORS = [
        0xAAAAAA, // Z1 Recovery    <= 55%
        0x4FA3E3, // Z2 Endurance   55-75%
        0x3FB950, // Z3 Tempo       75-90%
        0xE5B526, // Z4 Threshold   90-105%
        0xF08833, // Z5 VO2 Max     105-120%
        0xF04A44, // Z6 Anaerobic   120-150%
        0xC278CC  // Z7 Neuromusc.  > 150%
    ];
}
