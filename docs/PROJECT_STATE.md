# PROJECT_STATE (2026-12-12)
## Status: REPO READY (git + LFS "metro-clash") — game code unchanged since audit
- Repo: git "main", first commit 984771a, 823 files / 253 MB, 242 MB via LFS (266 files). Setup: docs/GIT_SETUP.md.
- Ignored: .godot/, probe_out/, *.patch, *.zip, eos_config.cfg, tools/rigging/islam_static*, non-Windows addon bins.
- eos_config.cfg is secret -> teammates get eos_config.cfg.example + private copy.
- Audit: docs/PROTOTYPE_AUDIT.md (30 mechanics, phases, clips, decisions).
- Validate: CLEAN — 35 files, 0 errors, 0 warnings.
- Main scene: maasra_station.tscn (Surface only: Player + Backpack, no HUD/enemies/arena/checkpoint).
- Full loop exists: maasra_level.tscn (Surface + Underground + checkpoint + ExitPlaza) but is NOT main.
- Working: player core (move/run/jump/vault/hang, combo/kick/block/dodge, prop grab/throw), 2 enemy rigs + FSM/tokens/telegraph/VFX, HUD, arena waves, checkpoints, PS1 shaders.
- Semi: input buffer/combo cancel, hit feedback (no player flash/SFX), camera (no lock-on), encounter lock, checkpoints only underground.
- Missing: audio entirely, boss + phase 2, 3rd enemy, enemy grab/throw, player knockdown/getup, weapon props/pickups, pause/menu/game over, lock-on, lives.
- Autoloads: GameState, AttackTokens.
- Input actions: move_*, jump, run, punch, kick, block, dodge, grab(F), interact(E unused), pause(P unused), cam_*.
- Collision: 1 world, 2 player, 3 enemy, 4 pickup. Player body mask=1 (asymmetric vs enemy mask=3).
- Clips present: player idle walk run punch1 punch2 kick jump fall hit death block dodge grab throw hang vault; enemy1/enemy2 combat sets complete.
- TODO next: Phase 1 = wire maasra_level.tscn as main with HUD/enemies/checkpoints/exit; then audio, boss/3rd enemy, hit feedback, pause/game over.
- Do not start world/story until Phase 1–3 pass.