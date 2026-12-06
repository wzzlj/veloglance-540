import Toybox.Graphics;
import Toybox.Lang;

// VeloGlance v0.9 — Edge 540 (246 x 322 px) Layout & Palette Constants
// Pixel coordinates will be finalized after visual direction selection and simulator verification.
module LayoutMetrics {
    const CANVAS_W = 246;
    const CANVAS_H = 322;
    const CENTER_X = 123;
    const CENTER_Y = 161;

    // Uniform optical outer frame: 9 px left/right, 5 px top/bottom (+ font padding)
    const MARGIN_X = 9;
    const MARGIN_Y = 5;
    const BAR_W = 228;
    const BAR_RIGHT = 237;

    // D3 Pace Balance bar — Direction C: 5px crisp bar + 2x11px end-cap tick
    const D3_Y = 32;
    const D3_H = 5;
    const D3_CENTER_W = 2;
    const D3_CAP_W = 2;
    const D3_CAP_H = 11;
    const D3_HALF_W = 113;
    const D3_RANGE_KMH = 10.0;
    const D3_NEUTRAL_KMH = 0.5;
    const D3_MIN_TIMER_MS = 60000;

    // P2 Seven-Segment Power Zone bar — Direction C: 5px inactive / 15px active
    // Base y=139 -> active top y=124, leaving ~10px clean clearance below speed avg row
    const P2_SEG_COUNT = 7;
    const P2_SEG_W = 30;
    const P2_SEG_GAP = 3;
    const P2_BASE_Y = 139;
    const P2_INACTIVE_H = 5;
    const P2_ACTIVE_H = 15;

    // Day / Night high-contrast palette
    const DAY_BG = 0xF6F6F0;
    const DAY_BAR_BG = 0xE5E5DF;   // Subtle light-gray top status bar background
    const DAY_FG = 0x111111;
    const DAY_MUTED = 0x5A5A56;
    const DAY_HEART = 0xD1342F;    // Crisp red heart icon (high contrast for white HR zone digit)
    const DAY_TRACK = 0xD0D0CA;
    const DAY_D3_FAST = 0x2E8B46;  // Green pace bar right of 0 (faster than avg)
    const DAY_D3_SLOW = 0xC63A30;  // Red pace bar left of 0 (slower than avg)

    // ClimbPro-inspired semantic grade wedge colors (Day / Night)
    const DAY_GRADE_FLAT  = 0x9A9A92; // |g| < 1%
    const DAY_GRADE_DOWN  = 0x367DB5; // Downhill <= -1%
    const DAY_GRADE_MILD  = 0x6A8D73; // Uphill 1..3%
    const DAY_GRADE_MOD   = 0x348545; // Uphill 3..6% (Green)
    const DAY_GRADE_STEEP = 0xD77522; // Uphill 6..9% (Orange)
    const DAY_GRADE_HARD  = 0xC63A30; // Uphill 9..12% (Red)
    const DAY_GRADE_EXTR  = 0x813E86; // Uphill >= 12% (Deep purple)

    const NIGHT_BG = 0x0A0A0B;
    const NIGHT_BAR_BG = 0x1B1C20; // Subtle dark-gray top status bar in night mode
    const NIGHT_FG = 0xF5F5F2;
    const NIGHT_MUTED = 0x9A9A95;
    const NIGHT_HEART = 0xF04A44;  // Bright red heart icon in night mode
    const NIGHT_TRACK = 0x333336;
    const NIGHT_D3_FAST = 0x3FB950; // Bright green pace bar right of 0 in night mode
    const NIGHT_D3_SLOW = 0xF04A44; // Bright red pace bar left of 0 in night mode
    const NIGHT_GRADE_FLAT  = 0x585A62;
    const NIGHT_GRADE_DOWN  = 0x4FA3E3;
    const NIGHT_GRADE_MILD  = 0x5E8C6A;
    const NIGHT_GRADE_MOD   = 0x3FB950;
    const NIGHT_GRADE_STEEP = 0xEB8B38;
    const NIGHT_GRADE_HARD  = 0xF04A44;
    const NIGHT_GRADE_EXTR  = 0xB266B8;

    // White zone digit inside heart icon & W4 low-reserve alert badge
    const HEART_TEXT = 0xFFFFFF;
    const W4_BG = 0xC63A30;
    const W4_FG = 0xFFFFFF;

    // 5-zone HR heart icon colors (Z1..Z5, deep saturated for crisp white digit contrast on MIP)
    const HR_ZONE_COLORS = [
        0x6E7175, // Z1 Warm-up    (Slate Gray)
        0x2B73B3, // Z2 Endurance  (Cobalt Blue)
        0x2E8540, // Z3 Aerobic    (Forest Green)
        0xD46B17, // Z4 Threshold  (Burnt Orange)
        0xC63229  // Z5 Maximum    (Crimson Red)
    ];

    // P2 fallback zone colors (Z1..Z7)
    const ZONE_COLORS = [
        0x888888, // Z1 Recovery    <= 55%
        0x367DB5, // Z2 Endurance   55-75%
        0x348545, // Z3 Tempo       75-90%
        0xBD8C13, // Z4 Threshold   90-105%
        0xD77522, // Z5 VO2 Max     105-120%
        0xC63A30, // Z6 Anaerobic   120-150%
        0x813E86  // Z7 Neuromusc.  > 150%
    ];
}
