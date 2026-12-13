# PROJECT_STATE (2026-12-13)
## Status: 6 موديلات بيئة مربوطة وشغالة في سطح المعصرة (validate CLEAN)
- في maasra_station.gd: ENV_DIR + _env_model(holder,file,target,collide,offset,yaw,auto_orient) + _fence_panels() MultiMesh + LAYOUT_VERSION=4.
- مربوط: sign_maasra x9 · palm x16 · tree x4 · lamppost x11 · globe_lamp x24 (runtime) · kiosk_small (كشك السطح). Props اتعاد بناؤه: mesh كودي 244→30.
- تيوننج جديد: sign_model_labels · lamppost_yaw · lamppost_arm_offset · shop_model_labels · use_glb_building.
- ناقص ملفات (فولباك كودي شغال): crate.glb · shop_front.glb · fence_panel.glb · assets/textures/platform_wall/{basecolor,normal}.png.
- لسه صناديق: كشك maasra_dressing · كراسي/شنطة/بايب · بلازا الخروج billboards 2D · skyline.
- تقارير: docs/MODEL_AUDIT.md · docs/MODELING_TODO.md (فيه بلوك حالة).
- مخاطر: إضاءة lamppost/globe_lamp على إحداثيات قديمة (لمبة ممكن تطلع جوه/بعيد عن الموديل) · تكستشرات 2048x3 لكل موديل = VRAM تقيل على Intel UHD (يفضل 512 + VRAM + Mips).
- مفيش GODOT_BIN متظبط → مفيش run؛ التحقق static بس.
- Autoloads: GameState, AttackTokens, PauseMenu, Net, Lighting, Surfaces, EnvDecals, PostFX, Gfx, SceneGfx, Probe. Layers: 1 world, 2 player, 3 enemy, 4 pickup.
- TODO next: ظبط لمبة/ذراع العامود بصريًا → crate + shop_front + fence_panel → كشك dressing → P2 billboards → skyline modules.
- مفتوح: audio, boss + phase 2, 3rd enemy, player knockdown/getup, weapon props, pause/menu/game over, lock-on, lives.
