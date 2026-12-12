# PROJECT_STATE (2026-12-12)
## Status: RING ROAD drive mode ported + profiled (q0 ≈ 30 fps on Intel UHD; main level ≈ 11 fps)
- Repo: git + LFS "metro-clash" (1 GB free LFS = ~3-4 full clones/month). Setup: docs/GIT_SETUP.md.
- New scene: scenes/levels/ring_road.tscn (F6) — car physics, streaming road/world, traffic, weather/day-night.
- Ported to scripts/vehicle/* (car_controller, road_path, road_world, traffic_car, road_weather, car_fx, car_hud, ring_road, road_geo, car_util) + shaders/vehicle/* + assets/models/highway/*.
- Perf preset: ring_road.graphics_quality (0 default / 1 / 2, key O) → 0.6x render scale, no SSAO/SSR/SDFGI/volumetric/glow, 8 traffic, 5 chunks, emissive lamps.
- Feel: car is fixed-step (<=1/60 s, max 4 substeps) + physics_interpolation_mode OFF → identical handling at any fps.
- Post: only the project PostFX stack; bundled post.gdshader is OFF (never grade twice). Motion blur off in this scene.
- 23 car input actions live in project.godot [input] (accelerate, brake, steer_*, handbrake, cruise, shift_*, toggle_*, reset_car, traffic_toggle, weather_cycle, quality_cycle, next_biome, time_skip, flip_model, toggle_lights, toggle_cam).
- Shader globals added: wetness, night (rain_amt existed).
- Fixed: removed dead autoload _mcp_game_helper (addon missing → 3 errors every launch).
- Full loop exists: maasra_level.tscn (Surface + Underground + checkpoint + ExitPlaza).
- Missing still: audio, boss + phase 2, 3rd enemy, player knockdown/getup, weapon props, pause/menu/game over, lock-on, lives.
- Autoloads: GameState, AttackTokens, PauseMenu, Net, Lighting, Surfaces, EnvDecals, PostFX, Gfx, SceneGfx, Probe.
- Collision: 1 world, 2 player, 3 enemy, 4 pickup.
- TODO next: wire the drive scene into the game (MinigameBase co-op chase or story level), Cairo re-skin, Arabic HUD, chase boss.