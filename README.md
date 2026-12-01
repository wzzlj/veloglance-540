# VeloGlance 540

A Garmin **Edge 540** (`246 × 322 px`) Connect IQ Complex DataField built around Swiss editorial typography and single-glance high-contrast readability on MIP reflective displays.

## Highlights

- **Top Status Bar**: Ride Time (`H:MM:SS`) · MacBook-style black notch Clock (`HH:MM`, 12h/24h aware) · Lap Time (`M:SS` / `H:MM:SS`).
- **D3 Pace Balance Bar**: Full-width (`228 px`) monochrome bar showing live speed delta vs. ride average (`±5.0 km/h`, neutral deadband `< 0.5 km/h`, active after 60 s).
- **Speed × Grade Band**: Layered slope slash behind always-signed Grade (`+4.0%`, `-12%`) paired with `44 px` Instant Speed (`km/h`) and inline `LP / AVG` speed.
- **P2 Power Zone Bar & Power Hero**: 7-segment Z1–Z7 colored zone bar with NP triangle marker, zone-colored `66 px` 3s/1s Power centered with fixed-anchor `3s / W`, and inline `NP / LP / W'` (`W'` differential balance model with `≤ 20%` low-reserve alert).
- **HR × Cadence Band**: Fixed-anchor pulsing heart icon + `32 px` HR and rotating bicycle crank icon + `32 px` Cadence.
- **Bottom Bar**: Centered inline `Total Distance / ▲ Total Ascent / Lap Distance` with vector `▲`.
- **Day & Night Themes + Compact Split-Screen Fallback**: Automatically adapts to Edge 540 light/dark mode and non-full-screen layouts (`height < 260 px`).

## Repository Structure

```text
veloglance-540/
├── connectiq/                 # Garmin Connect IQ Monkey C project
│   ├── manifest.xml           # Edge 540 target, eng & zhs locales
│   ├── monkey.jungle          # Strict typecheck=2, resources + resources-zhs
│   ├── source/                # View, LayoutMetrics, Power/W'/Grade/Lap engines & unit tests
│   ├── resources/             # English strings, settings, launcher icon
│   ├── resources-zhs/         # Simplified Chinese settings strings
│   └── bin/VeloGlance.prg     # Compiled Edge 540 deliverable
├── prototype/                 # Offline interactive 246x322 pixel design workbench
├── design-demos/              # Early visual direction explorations (A / B / C)
└── docs/                      # Design spec, pixel budget, and code review records
```

## Build & Test

Requires **Connect IQ SDK 9.3.0+** (with `edge540` device package), **OpenJDK 21**, and a Garmin developer signing key (`.der`).

```bash
# Build VeloGlance.prg for Edge 540
monkeyc -d edge540 \
  -f connectiq/monkey.jungle \
  -o connectiq/bin/VeloGlance.prg \
  -y /path/to/developer_key.der \
  -w

# Run unit tests in Edge 540 simulator
monkeyc -t -d edge540 \
  -f connectiq/monkey.jungle \
  -o connectiq/bin/VeloGlance-test.prg \
  -y /path/to/developer_key.der
monkeydo connectiq/bin/VeloGlance-test.prg edge540 -t
```

## Sideloading to Edge 540

Copy `connectiq/bin/VeloGlance.prg` to `Garmin/Apps/` on your Edge 540, then add **Connect IQ → VeloGlance** as a full-screen 1-field data screen in your cycling activity profile.
