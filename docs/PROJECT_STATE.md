# PROJECT_STATE (2026-12-13 · ring road — Poly Haven GLB nature + PBR ground)
## Status: كل موديلات الطبيعة (16) اتحولت لـ GLB مضبوطة ومستوردة بدون أخطاء + 6 أرضيات PBR مربوطة (validate & run CLEAN)
- `assets/models/nature/`: 16 موديل `.glb` self-contained (مش gltf منفصل) بتكستشرات 512px مدمجة جوه كل GLB:
  - plants: `grass_bermuda_01`, `fern_02`, `shrub_01/02/03`, `root_cluster_01`
  - props: `tree_stump_01`, `dead_tree_trunk`, `dry_branches_medium_01`
  - rocks: `boulder_01`, `rock_07`, `rock_face_01`, `rock_moss_set_01`, `stone_01`
  - trees: `quiver_tree_01`, `quiver_tree_02` (بديل خفيف عن `jacaranda_tree` 208MB / 3.86M مثلث)
- ملفات `.gltf`/`.bin`/`textures/` القديمة اتنقلت للـtrash، وكل الـ16 `.glb` مستوردين `valid` في Godot.
- `shaders/vehicle/terrain.gdshader` + `scripts/vehicle/world_gen.gd`: الـ6 أرضيات في `assets/textures/nature/ground/` (`grass_ground`, `forest_ground_04`, `dirt_floor`, `coast_sand_01`, `dry_ground_01`, `gravel_ground_01`) مربوطين كـ `Texture2DArray` 512² بـ mipmaps (diff/nor_gl/arm) + توزيع الموديلات في MultiMesh بالـbiomes.
- تحقق: `project_validate` CLEAN (0 ERR) · `godot_run` `ring_road.tscn` (30 frames) exit 0 بدون أي خطأ تحميل أو شيدر أو سكريبت.
- Autoloads: GameState, AttackTokens, PauseMenu, Net, Lighting, Surfaces, EnvDecals, PostFX, Gfx, SceneGfx, Probe. Layers: 1 world, 2 player, 3 enemy, 4 pickup.
- TODO: شجر Poly Haven خفيف للـCity/Mountain لو حبيت · مطبات/إشارات `bump.glb`/`traffic_light.glb` · لافتات المحلات · تكستشرات 2048² → 512 VRAM Compressed.
- مفتوح (المشروع كله): audio · boss + phase 2 · 3rd enemy · knockdown/getup · weapon props · pause/menu/game over · lock-on · lives.