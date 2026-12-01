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
    const D3_RANGE_KMH = 5.0;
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
    const DAY_BAR_BG = 0xE5E5DF;   // Subtle light-gray header/footer status bar background
    const DAY_FG = 0x111111;
    const DAY_MUTED = 0x5A5A56;
    const DAY_NOTCH_BG = 0x0A0A0B; // MacBook Pro style black notch extending from top bezel
    const DAY_NOTCH_FG = 0xFFFFFF; // Crisp white clock text inside notch
    const DAY_HEART = 0xD1342F;    // Crisp red heart icon
    const DAY_SLASH = 0x989890;    // MIP-visible background grade slash behind black digits
    const DAY_TRACK = 0xD0D0CA;

    const NIGHT_BG = 0x0A0A0B;
    const NIGHT_BAR_BG = 0x1B1C20; // Subtle dark-gray header/footer status bar in night mode
    const NIGHT_FG = 0xF5F5F2;
    const NIGHT_MUTED = 0x9A9A95;
    const NIGHT_NOTCH_BG = 0x050506; // Pure black notch contrasting cleanly against dark-gray top bar
    const NIGHT_NOTCH_FG = 0xFFFFFF; // Crisp white clock text inside notch
    const NIGHT_HEART = 0xF04A44;  // Bright red heart icon in night mode
    const NIGHT_SLASH = 0x484A52;  // Clearly visible background grade slash behind white digits
    const NIGHT_TRACK = 0x333336;

    // W4 low-reserve alert badge
    const W4_BG = 0xC63A30;
    const W4_FG = 0xFFFFFF;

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
