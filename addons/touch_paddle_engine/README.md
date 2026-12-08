# Touch Paddle Engine (TPE)

Game-independent touch → paddle mapping for Godot 4. No dependency on Touch Breaker; copy the folder.

| File | Role |
| --- | --- |
| `tpe_mapper.gd` (`TPEMapper`) | Pure `RefCounted` logic: screen pixels in, game units out. Unit-testable without a scene tree. |
| `tpe_controller.gd` (`TouchPaddleController`) | Node: routes `InputEventScreenTouch/Drag`, cancels fingers on focus loss/pause, haptics, latency/FPS stats. |
| `tpe_diagnostics.gd` (`TPEDiagnostics`) | Optional overlay: touch position, paddle position, FPS, tracking error, estimated software latency. |
| `tpe_evaluation.gd` (`TPEEvaluation`) | Synthetic scenario scorer used to pick the default mode. |

## Usage

```gdscript
var ctl := TouchPaddleController.new()
add_child(ctl)
ctl.configure(TPEMapper.Mode.HYBRID, 1.0, 0.0, 0 /*right*/, true /*haptics*/)
ctl.set_layout(control_zone_rect, map_left_px, map_right_px, paddle_min_x, paddle_max_x)
ctl.action.connect(func(pos, source): launch_ball())   # tap / second finger
# each frame:
paddle.x = ctl.paddle_x()
```

The paddle is updated inside `_input` (with `Input.use_accumulated_input = false`) so the value read in
`_process` already reflects the newest touch sample.

## Modes

- **Absolute** – paddle = finger position mapped across the zone, with a 5 % per-side `edge_reach` inset so
  edges are reachable without sliding off the screen. Jumps to the finger on touch-down.
- **Relative** – paddle moves by finger delta x sensitivity; a clutch shifts the anchor at the edges.
  No jump, but needs repeated swipes for long travel.
- **Hybrid (default)** – no jump on touch-down; the offset between finger and paddle decays in proportion to
  finger travel (`hybrid_catch_rate`), faster near the edges, so the paddle ends up under the finger.

Common behaviour: first finger in the zone owns the paddle; extra fingers never steal it (a second-finger
tap emits `action`); a short, short-path tap emits `action`; release / cancel / focus loss clears state and
re-engagement works immediately. Sensitivity < 1 only affects Relative; Absolute/Hybrid use max(sens, 1).
Optional smoothing is exponential (ms), off by default. Left-handed layout mirrors the HUD/pause button; the
control zone always spans the full width.

## Evaluation (synthetic - not a physical-device study)

`TPEEvaluation` replays scripted finger streams (engage far from paddle, long drags, thumb sweeps to both
edges, rapid reversals, re-engagement) on a 1080 px-wide zone. Results (`godot --headless -s` on the evaluator):

| Mode | Engage jump | Re-engage jump | Edge reach | Rapid-reversal deviation | Residual offset after 40 % drag | Score |
| --- | --- | --- | --- | --- | --- | --- |
| Absolute | 63 % of travel | 66 % | 94 % | 0 | 0 | 0.65 |
| Relative | 0 | 0 | 79 % | ~0 | 39 % | 0.70 |
| **Hybrid** | **0** | **0** | **91 %** | **~0** | 39 % | **0.73** |

Hybrid wins by avoiding the jump (which in a brick breaker teleports the paddle away from the ball) while
retaining most of Absolute's reach. The residual offset is the trade-off of "no jump"; it converges as the
finger keeps moving. Absolute is available in Settings for players who prefer 1:1 mapping. A test asserts that
`best_mode()` is Hybrid. Real-device tuning of `hybrid_catch_rate` is the first thing to do with hardware.

## Latency

Software latency is estimated as time from `_input` event timestamp to `RenderingServer.frame_post_draw`.
It excludes the touch digitiser, OS input pipeline and display scan-out, which cannot be measured from inside
the engine. The diagnostics overlay (Settings -> Diagnostics) shows it live.
