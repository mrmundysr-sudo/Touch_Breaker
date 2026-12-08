# Development notes

## Tests
```bash
godot --headless --path . --import     # once, and after adding new `class_name` scripts
tools/test.sh [filter]                 # custom runner: tests/run_tests.gd discovers tests/test_*.gd
```
Coverage: TPE (positioning, sensitivity, re-engagement, rapid reversals, boundaries, orientation, extra fingers,
cancel, evaluation winner), sim (collisions, high-speed/no-tunnelling, multiball, power-ups, explosions, boss,
save/restore incl. across orientation), level generation (all 100 levels valid, deterministic, obstacle and boss
clearances), bot playthroughs in both orientations (unreachable-brick and loop detection), save store, layout.

Known test noise: at headless shutdown the AudioHub worker thread may log "Thread destroyed without being
realised"/script errors - harmless and not part of the test result.

## Screenshots
```bash
xvfb-run -a godot --path . --rendering-driver opengl3 res://tools/shot_app.tscn -- <title|levels|settings|game|boss|pause|complete|failed> <portrait|landscape> out.png [frames] [level]
```
Software rendering (llvmpipe) - good for layout/visual checks, not for performance numbers.

## Android build
Needs: Godot 4.3 export templates in `~/.local/share/godot/export_templates/4.3.stable`, JDK 17+, Android SDK
(`platform-tools`, `build-tools;34.0.0`, `platforms;android-34`), and editor settings
`export/android/java_sdk_path` + `export/android/android_sdk_path`. The preset (`export_presets.cfg`) exports
arm64-v8a only, package `studio.mundymorning.touchbreaker`, VIBRATE permission, immersive mode, sensor orientation.

## Performance notes
- Target 60 FPS, higher on high-refresh panels (`run/max_fps=0`, vsync on). Sim is fixed-step with an accumulator-free
  substep loop; `dt` is clamped to 1/20 s.
- Brick drawing is one batched shader pass; particles are pooled (max 420); the background is low-res.
- Not measured on hardware. The CI/software-render environment cannot give meaningful frame times.

## Known limitations
- No physical touchscreen / device validation was possible; see README "Honest status".
- JNI external-audio detection and haptic amplitudes are unverified on a device (they fail safe).
- Dev keystore only; no Play-store signing.
- iOS: architecture is portable (no Android-only code outside guarded calls) but no iOS export was built.
