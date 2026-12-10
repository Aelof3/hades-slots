# Effects overhaul

Presentation changes live in `scripts/visual/impact_fx.gd`, `stage.gd`,
`reel_view.gd`, `soul_flow.gd`, `scripts/ui/control_feedback.gd`, and their
screen/audio integration points. The simulation and content balance are unchanged.

- Spin commitment: rising chord, intake particles, hand-to-machine energy arcs,
  animated ritual circle, commitment caption, and Hades eye pulse.
- Reels: staggered deceleration, velocity trails, landing rebound, stop sounds,
  bounded impact particles, and short camera impulses.
- Results: color-coded bursts, full-salvation sigil, gate-directed arcs,
  refund/rescue/edit callouts, rising trigger tones, and floating Grace rewards.
- Soul routing: denser bounded procession, fading trails, gate arrival bursts.
- Victories: large ritual circle, multiburst finale, and outcome caption.
- UI: spring hover/focus/press feedback for buttons and cards, staggered boon
  reveals, screen fades, commitment pitch changes, animated salvation meter.

Effects do not consume the seeded gameplay RNG. Particle count is capped at
320, route sprites at 160, and transient captions/rings/arcs also have limits.
Reduced-motion disables travel/rotation in the new impact effects and button
scaling; reduced-flash settings attenuate the new effects. Presentation speed
and quick-resolve settings apply to effect lifetimes and UI tweens.

Validation:
- Core regression suite: 18 tests, 20,960 checks passed.
- UI smoke tour: 22 spins, 7 boons, 2 shops; SMOKE OK.
- Rendered effect preview: charge, salvation, routing, victory.
- Effect preview checks particle bounds, expiration, and accessibility paths.

Commands:

```sh
godot --headless --path . -s res://tests/test_runner.gd
godot --headless --path . -- --smoke
godot --path . -- --smoke --fx-preview
```

The effects preview uses isolated smoke saves and 10% audio volume. Its result
is synthetic to exercise a strong combination independently of random outcomes;
the HUD is not a simulated twelve-soul round. Screenshots are written to
`/tmp/hades-fx-*.png`. `effects-salvation.png` is a captured rendering.

## Flame and routing revision

Fire now uses persistent overlapping roots and layered curling silhouettes,
rather than rising particle sprites. Soul delivery follows each chute then a
continuous Bezier path inside its destination. Souls are larger, fade only near
their final destination, and are not respawned as duplicate portal sprites.
The verdict panel is hidden during delivery to uncover the upper chute. Gameplay
waits for every displayed route to finish before showing boons or round results.
The preview exercises all three routes and checks their terminal positions.

## Surface-fire shader revision

The attached polygon ribbons have been replaced by `shaders/clinging_fire.gdshader`.
`GhostFlames` builds and caches a soft fuel mask from the cabinet sprite's alpha
contours, including crown, spires, lever, feet, and reel openings. Upward-advected
noise produces irregular translucent fire and smoke from these actual surfaces.
A single restrained outcome palette replaces stacked rainbow-colored emitters.
Reduced-motion and reduced-flash settings are passed into the shader. The rendered
FX preview passed with the new shader; `surface-fire.png` shows the revised look.

## Fire-free reward presentation

Fire is no longer instantiated or called by Stage, gameplay, or the smoke drivers.
The prior fire implementation remains available as unused source for future work.

ImpactFX now supports count-up rewards with a brief scale pop, upward drift,
outlined text, delayed entrances, and fade-out. Distinct positions keep saved
souls, Grace, refunds, and rescues apart. Full salvation, large harvests, and
multi-effect chains receive callouts. Same-position captions replace previous
messages rather than piling up. Actual result values drive all numbers; no
simulation changes were made. Reduced motion shows stable final values.

Rendered preview: `floating-rewards.png` (synthetic demonstration).
