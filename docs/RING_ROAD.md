# Ring Road — driving / chase mode (phase 1)

Standalone drivable scene ported into the project: `scenes/levels/ring_road.tscn`.
Run it with F6. Controls are real project actions (`project.godot` → Input Map), so they
can be rebound in the editor.

## Controls
| Action | Keyboard | Pad |
|---|---|---|
| accelerate / brake-reverse | W / S | RT / LT |
| steer | A / D | left stick X |
| handbrake (drift) | Space | A |
| camera (chase / far / roof) | C | X |
| reset on road | R | Back |
| lights auto→on→off | L | — |
| cruise control | Q | Y |
| traffic on-off | V | — |
| auto / manual gearbox | M | D-pad up |
| shift up / down (manual) | Shift or E / Ctrl or Z | RB / LB |
| assists preset / ABS / TCS / steer / brake | G / 1 / 2 / 3 / 4 | D-pad down |
| weather / graphics quality | N / O | — |
| next area (biome) | B | — |
| +1 hour | T | — |
| pause | Esc / P | Start |

## Files
- `scripts/vehicle/ring_road.gd` — scene root: day/night clock, camera, HUD wiring.
- `scripts/vehicle/car_controller.gd` — arcade-sim driving model (grip circle, ABS, TCS, gearbox).
- `scripts/vehicle/road_path.gd` — shape of the world (road spline, terrain height, biomes).
- `scripts/vehicle/road_world.gd` — streaming scenery (road mesh, terrain, buildings, tunnels).
- `scripts/vehicle/traffic_car.gd`, `road_geo.gd`, `road_weather.gd`, `car_fx.gd`, `car_hud.gd`.
- `shaders/vehicle/` — road, terrain, facade, sky, water, post shaders.
- `assets/models/highway/` — `car_sedan.glb` (already used by ΟO§O�Oc ΟO�O_O�OcΟ…), `building_01/02.glb`.

## Rules kept
- Car is simulated in `_process` (render rate) and has `physics_interpolation_mode = OFF`.
- Post-processing = the project's `PostFX` autoload only (the bundled `post.gdshader` is off)
  so the PS1 grade is never applied twice.
- Shader globals: `wetness`, `rain_amt`, `night` (declared in `project.godot`).

## Performance (measured on Islam's laptop: Intel UHD, 1280×720, Forward+)
- Drive scene: ~30 fps / 33 ms, ~450 draw calls, 0 script errors.
- For comparison the same machine runs `maasra_level.tscn` at ~11 fps (90 ms) — the
  laptop, not the code, is the ceiling here.
- Preset `graphics_quality` (0 default / 1 / 2, key **O** in game):
  0 = 0.6× internal render scale, no SSAO/SSR/SSIL/SDFGI/volumetric fog/glow, 55 m shadows,
  1200 rain particles, 8 traffic cars, 5 chunks ahead, emissive-only street lamps,
  PostFX motion blur off; 1/2 raise all of it back.
- Car simulation is fixed-step (≤1/60 s, max 4 steps/frame) so handling is identical at
  30 or 144 fps, and `physics_interpolation_mode = OFF` on the car so the mesh can never
  lag the camera.
- Profiling: run the scene with `-- --fps-log` and add `--dbg=nopost,noshadow,noworld,nosky,noautoloads`.

## Next phases
2. Cairo re-skin + real integration: Ring Road chase as a story level / minigame
   (`MinigameBase`, co-op driver + shooters, checkpoints, Arabic HUD, our buildings).
3. Combat: chase boss, ramming HP, damage feedback, audio, cutscene hook.
