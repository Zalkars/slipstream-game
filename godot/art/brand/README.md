# SLIPSTREAM identity

`icon_master.png` is the approved S + flat red car artwork, copied unchanged
from `docs/design/icon-concepts/2026-11-29/01-airflow-car-white.png`.
The S is neutral white with gray bevel shadows; keep all shader highlights
neutral white, without cream or yellow tint.
The design and edit prompts are stored alongside those concepts. The concepts
were made with the built-in imagegen tool.

Production assets are reproducible using Godot 4.7.2, from the repository root:

```powershell
godot --headless --path godot --script ../tools/bake_brand.gd
godot --headless --path godot --editor --import
```

The bake exports the opaque launcher icons, the 512 px RuStore icon, a clean
logo for the UI and boot screen, and separate body, upper trail and car layers.
The Android adaptive foreground includes padding so the entire mark fits
inside the central 66 dp safe circle, including the long lower-left sweep.
The charcoal background is a separate opaque layer. Leave the master opaque.

`lower_ribbons_mask.svg` preserves the geometric coverage of the shaded red
corner: dark red shading must never become a hole because of its brightness.
The car silhouette is extracted separately with its black windows filled;
its complete rectangle above the S is excluded from the fixed layers.

`scripts/startup/logo_mark.gd` draws a static mark in the menu and animates the
same layers in the opening: the S fades in with a highlight, the car enters
along a cubic curve from the left, reveals its red trail, and settles above S.
The mark then holds during slow loading. The native Android opening uses
the same layers, path and timing; its clock continues in Godot at handoff.
Its animation clock starts when the Android system splash exits, and a custom
dark splash theme avoids a white screen before the opening.
The native cover hands over after the car has settled, without crossfading
two independently sampled sprites. Both car renderers use bilinear sampling.
`tools/prepare_android_build.ps1` packages the layers and the wordmark font.

Validation and a graphical animation recording:

```powershell
godot --headless --path godot res://tests/BrandRegression.tscn
godot --path godot res://tests/BrandRegression.tscn -- --shots
```

The recording is written to `godot/shots/brand/frames/`. The visual comparison
and animated preview for this change live under
`docs/design/icon-concepts/2026-11-29/`.
