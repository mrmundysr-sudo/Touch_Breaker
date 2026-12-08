# Architecture

```
scenes/main.tscn -> src/main.gd            screen manager (title / levels / settings / game), settings fan-out
autoload Save      src/core/save.gd        versioned JSON store (src/core/save_store.gd), run snapshot
autoload AudioHub  src/audio/audio_hub.gd  SFX voice pool, music cache + crossfade, ducking, external-audio policy

addons/touch_paddle_engine/                input (game-independent)
src/game/    field_spec, level_def, breaker_sim (all rules), bot (autopilot), board_view (rendering)
src/levels/  level_gen (patterns, sector mixes, validation + repair)
src/gfx/     stroke_font, themes, gfx, fx (particles), bg_view
src/audio/   synth, music, audio_hub
src/ui/      ui_kit (widgets/screens), title/level_select/settings screens, game_layout, game_screen (HUD + overlays)
shaders/     brick, paddle, panel, bg
tests/       headless suite (tests/run_tests.gd)
```

## Simulation is separate from presentation
`BreakerSim` is a deterministic, orientation-agnostic fixed-step simulation in "field units" (`FieldSpec`:
12 columns, portrait 720 wide or a landscape field). It emits events (`brick_break`, `paddle`, `pickup`, ...)
that `GameScreen` turns into particles, sound, haptics and popups. The same sim runs headless in tests and
under the bot. Orientation change calls `set_field()`, which remaps every position proportionally.

## Physics
Sub-stepping caps ball travel per substep at 0.45 r, so there is no tunnelling at any speed. Ball vs brick is
circle-vs-AABB through a grid lookup; obstacles are capsules; the boss is a circle. Paddle top-face rebound
angle = `offset * 1.08 rad` (+ optional `paddle_influence * paddle_vx`, bounded). Anti-loop: minimum |vy| and
|vx| fractions, random perturbation when idle, and aim-assist steering after 7 s without progress.

## Input path
Touch events -> `TouchPaddleController` (`_input`, un-accumulated) -> `TPEMapper` (screen px -> field units) ->
`GameScreen._process` reads `ctl.paddle_x()` and passes it to `sim.step`. The control zone lies below the
paddle and spans the full width; `GameLayout` guarantees it for every size/aspect/safe-area.

## Rendering
`BoardView` is a stack of `Node2D` layers (plate, bricks, actors, paddle, ball glow, ball core, additive FX,
popups). Bricks are one shader-driven mesh-less draw path; material, damage and flash are packed into the
vertex-colour alpha. The background renders at 22-45 % resolution (quality dependent) into a SubViewport.
Quality setting scales particle density, background resolution/FPS and ambient effects.

## Audio
All streams are `AudioStreamWAV` generated in code. SFX are synthesised in a worker thread at start-up;
music tracks are rendered once per version and cached in `user://`. Music/SFX buses are created at runtime.
On Android, `AudioManager.isMusicActive()` is queried through `AndroidRuntime` JNI; if another app is playing,
music is muted (setting "Yield to other music").
