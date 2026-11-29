# Regression checks

From the repository root with Godot 4 on PATH:

```powershell
godot --headless --path godot --editor --import
godot --headless --path godot res://tests/RaceRegression.tscn
godot --headless --path godot res://tests/SwipeRegression.tscn
godot --headless --path godot res://tests/GarageRegression.tscn
godot --headless --path godot res://tests/RewardsRegression.tscn
godot --headless --path godot res://tests/FeaturesRegression.tscn
godot --headless --path godot res://tests/FixesRegression.tscn
godot --headless --path godot res://tests/AdsRegression.tscn
godot --headless --path godot res://tests/GfxRegression.tscn
godot --headless --path godot res://tests/PhysicsRegression.tscn
godot --headless --path godot res://tests/AudioRegression.tscn
godot --headless --path godot res://tests/RoadRegression.tscn
godot --headless --path godot res://tests/VehicleShadows.tscn
godot --headless --path godot res://tests/BrakeRegression.tscn
godot --headless --path godot res://tests/SmokeRegression.tscn
godot --headless --path godot res://tests/DrivingFxRegression.tscn
godot --headless --path godot res://tests/BrandRegression.tscn
godot --headless --path godot res://tests/LifecycleRegression.tscn
```

`GfxRegression` (0.8.0) covers the graphics preset table, the Auto benchmark
mapping, the dynamic-resolution state machine and applying every preset to a
live Game. `PhysicsRegression` covers tyre grip by surface (dry / wet /
puddle / aquaplaning), wet vs dry braking, braking at 30/60/120/144 FPS,
same-seed determinism, SLIP1 codes racing with the legacy physics, that the
render systems never consume `run_rng`, and the seeded fog banks.

Menu and garage review at phone resolution (1080×2340, graphical, writes
`godot/shots/ui_*.png`, never touches the player's save). It also prints the
garage preview height for every car, which must stay constant:

```powershell
godot --path godot res://tests/UiShots.tscn
```

Visual QA for the renderer (graphical, writes `godot/shots`, git-ignored):

```powershell
godot --path godot --fixed-fps 60 res://tests/GfxShots.tscn -- --presets=0,1,2,3
godot --path godot res://tests/GfxShots.tscn -- --presets=0,1,2,3 --perf=1
```

Car normal-map atlases (`art/race/cars_N_n.png`) are regenerated with
`godot --path godot res://tests/BakeRaceNormals.tscn -- --bake-race-normals`.
Lamp anchors for every car class in both art modes (`art/race/lamps.gd`) are
measured from the 3D models and the 2D paintings with
`godot --path godot res://tests/BakeRaceLamps.tscn -- --bake-race-lamps`;
rerun after changing `car_model.gd`, `traffic_model.gd` or the car drawing in
`art.gd`.

Extra QA modes of `GfxShots.tscn`: `--cars2d=1` (painted cars),
`--surfaces=8` (one shot per road-surface segment and transition, stitched into
`shots/surfaces.png`), and `--perf=1 --scene=night_storm|day_clear` (frame,
GPU, render-system CPU, `Game._draw` CPU, draw calls per preset).

`RaceRegression` covers touch ownership and cancellation, pause/resume, focus
loss, tutorial timing and hints, traffic appearances, and 2D/3D atlas lifetimes.

`SwipeRegression` checks held sideways steering at 30/60/120/144 FPS,
L-shaped brake-and-steer gestures, reversing and returning to neutral without
lifting, touch ownership, cancellation, pause, control-mode changes and crashes.
`GarageRegression` reproduces a narrow startup layout before restoring the
phone width and changing banner heights. Every car's preview and purchase/drive
actions must fit after the wrapped labels settle. It uses the persistence-free fixture.

`RewardsRegression` covers repeated coin collection and real tutorial rewinds,
equal slipstream scores and particle emission over equal durations at
30/60/120/144 FPS, Back through settings and pause during a lesson, and the
menu version matching project settings. Brake, overheat, slipstream and rain
particles are tested separately with a fixed random seed. The navigation fixture
intercepts persistence so a failed test cannot mark the user's tutorial complete.
Neither suite writes the player's save file.

`AdsRegression` drives `AdsService` with a fake Yandex plugin: demo units in
debug builds, rewarded preload and retry, the top banner on the menu, garage
and finish screen (UI moved down by its measured height) and during the race
(HUD below the height reserved at race start; a late, failing or taller banner
never moves it mid-race), and the revive offer: 5 s countdown, accept/decline/Back, once per run,
none in duels or the Daily Challenge, none without a loaded ad. The Android
SDK itself is not exercised on desktop.

Use Godot 4.7.2 (the version `build_apk.bat` builds with).

`RoadRegression` covers traffic lane changes (spontaneous rate, an indicator
only for a move checked as safe and then completed or switched off at once,
no lane change into the space ahead of or beside the player with a gap scaled
by closing speed, a 45 s seeded run), the staged road-works zone (sign/arrows/
cones/STOP layout scaled by speed, knocking cones and signs for points, STOP
barrier crash with Chrono-Shield and revive, traffic waiting behind the
closure, same-seed determinism) and the Auto graphics choice (GPU tiers,
vsync-bound frames, the loading spike).
`AudioRegression` checks the bus layout and routing (every game bus follows
the SFX volume/mute), that all baked OGG assets load with loops flagged, engine
data for all nine cars, the rpm/gear model, a driven race through rain, storm,
nitro, braking and a crash with traffic voices assigned, and the volume
settings. It cannot judge how anything sounds.

For a graphical frame-time sample on the current computer:

```powershell
godot --path godot res://tests/RaceRegression.tscn --disable-vsync --fixed-fps 60 -- --benchmark
```

Desktop checks do not substitute for testing performance and input on Android.

`BrandRegression` checks launcher dimensions, the adaptive mark inside Android's
safe circle, opaque car windows, the car entering from outside the logo and
settling in the final position even during slow loading, and the static menu
mark avoiding a per-frame animation. Use `-- --shots` with a graphical run to
record the opening in `godot/shots/brand/frames/`.
It also checks the dark lower ribbon remains opaque while its neighbouring
gaps stay clear, that fixed layers have no ghost car, and (with `--shots`) that
the rendered car does not change appearance when its animation settles.

`VehicleShadows` checks all eleven vehicle classes in both art modes, Low and
Ultra, dawn/noon/dusk/night, turning relative to the world-space sun, fog,
shader uniform budgets and pooled caster lifetime. For a visual survey of
all classes at five lighting/weather states (ten images in `godot/shots`):

```powershell
godot --path godot --fixed-fps 60 res://tests/VehicleShadows.tscn -- --shots
```

Vehicle solar shadows project simplified body, sloped cabin, tyre, mirror and
spoiler volumes using the shared 3D model dimensions every frame. They use a
single bounded quad per visible car, with a union of rounded silhouettes and
height/weather-dependent penumbrae; no per-car 3D viewport or texture readback.

`BrakeRegression` checks the initial 0.26 s rubber trace, no continuous marks
while holding the pedal, no low-speed lockup, matching deposition at
30/60/120/144 FPS, restrained body settling, release, rewind, and alignment
of the moving body with its lights and shadow. The response is cosmetic and
does not change the collision path or recorded race physics. Sliding rubber
uses feathered strips with fine striations and a smooth fade along the road.

```powershell
godot --path godot --fixed-fps 60 res://tests/BrakeRegression.tscn -- --shots
```

This writes dry/wet 2D/3D frames near brake application, after the short bite,
and while the pedal remains held, plus the accumulated rubber mask.

`SmokeRegression` checks a dense dry-braking cloud, emission consistency at
30/60/120/144 FPS, particle growth, no fresh smoke once the car holds its
braked speed, a cloud that lingers and then fully disperses, pause/rewind, no
dry rubber smoke during wet/gentle braking, simulation RNG isolation, flow
around cars (pushed out of the body, carried in the wake, parted sideways by
the nose) and live quality presets. Smoke is emitted while the tyres shed
speed (the initial bite and the deceleration after it, with a short hot tail),
lives 5–7.5 s and moves with the local air: wind, a divergence-free swirl and
the wakes of every car. Particles are splatted into a low-resolution density
buffer (Low/Medium/High/Ultra: 90/170/280/400 particles, buffer at
0.25/0.33/0.5/0.5 of the screen) and one composite pass over the cloud's
bounds adds road-anchored billow detail, sun self-shadowing (2/3/4/5 taps),
gradient shading, ambient occlusion, lamp and headlight scattering, a cast
shadow and occlusion by the car bodies. Nothing renders while there is no smoke.

```powershell
godot --path godot --fixed-fps 60 res://tests/SmokeRegression.tscn -- --render
godot --path godot --fixed-fps 60 res://tests/SmokeShots.tscn -- --preset=3 --tod=0.2 --perf
```

The graphical check renders an isolated cloud unlit, in sunlight, in a pair of
headlights and over a car body, and saves two images in `godot/shots`.
`SmokeShots` records a hard stop from top speed while a faster car drives
through the cloud next to the player (`shots/smoke_<tag>_*.png` plus crops);
`--perf` prints desktop GPU frame time with and without the smoke pass.

`DrivingFxRegression` reproduces cruising with traffic on dry/damp asphalt,
detached water spray, and nitro followed by hard braking through the actual
render stack and audio director. It also checks that boundary noise is a quiet
continuous layer rather than a one-shot from every guard-rail post.

```powershell
godot --path godot --fixed-fps 60 res://tests/DrivingFxRegression.tscn -- --render --capture
```

This compares final frames with/without tyre decals to measure their visible
contrast, verifies vehicle occlusion separately, and records the actual Master
mix to `shots/driving_audio_mix.wav`, checking nonzero cruise and brake/tyre PCM.
Tyres use their own unfiltered SFX child bus; paused/queued loop resumption is
covered by `AudioRegression`. Capture uses real audio wall time at 60 FPS.
