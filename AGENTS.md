# AGENTS.md

Strict project rules for `diamond_chaos`:

1. **Pure Dart Simulation (`lib/sim/`)**:
   - `lib/sim/` MUST be pure Dart with **zero** Flutter (`package:flutter/...`, `dart:ui`) or Flame (`package:flame/...`) imports.

2. **World Coordinate System**:
   - All world coordinates are measured in **feet**:
     - `x`: left/right from home plate
     - `y`: distance toward center field (pitcher's mound at `60.5`)
     - `z`: height above ground

3. **Verification Requirement**:
   - Always run `flutter test` and `flutter analyze` after every change before reporting completion. Both must pass with zero errors.

## Directory Layout

- `lib/sim/` — Pure Dart baseball simulation and physics (no Flutter or Flame imports).
- `lib/game/` — Flame game loop, rendering, and simulation-to-view bridge.
- `lib/ui/` — Flutter widgets, menus, overlays, and HUD.
