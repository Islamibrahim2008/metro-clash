# PROJECT MAP  root=C:\Users\دبي للحاسبات\Documents\metro-clash\project (2)\project
## PROJECT
name: آخر محطة (Last Station) | main_scene: res://scenes/levels/maasra_level.tscn | features: 4.7, Forward Plus
viewport: 1280x720 stretch:canvas_items scale_mode:
autoloads: GameState=scripts/autoload/game_state.gd, AttackTokens=scripts/autoload/attack_tokens.gd, PauseMenu=scripts/ui/pause_menu.gd, Net=uid://edjaf667cvds, Lighting=scripts/systems/lighting_system.gd, Surfaces=scripts/systems/surfaces.gd, EnvDecals=scripts/systems/env_decals.gd, PostFX=scripts/systems/post_fx.gd, Gfx=scripts/autoload/gfx.gd, SceneGfx=scripts/autoload/scene_gfx.gd, Probe=uid://ddb0pndalhkuq, _mcp_game_helper=addons/godot_ai/runtime/game_helper.gd
input actions: move_forward, move_back, move_left, move_right, jump, run, punch, cam_up, cam_down, cam_left, cam_right, kick, block, dodge, grab, interact, pause, accelerate, brake, steer_left, steer_right, handbrake, toggle_cam, reset_car, toggle_lights, cruise, time_skip, flip_model, traffic_toggle, assists_cycle, trans_toggle, shift_up, shift_down, toggle_abs, toggle_tcs, toggle_steer_assist, toggle_brake_assist, weather_cycle, quality_cycle, next_biome
3d physics layers: 1=world, 2=player, 3=enemy, 4=pickup

## SCRIPTS (75)  [funcs are name(args)->ret:line]
### scripts/autoload/ambient_fx.gd (223L) extends Node
funcs: _ready:15 | _process:21 | _find_station:31 | _apply_weather:44 | _boost_neon:60 | _add_moths:72 | _add_steam:107 | _add_litter:149 | _particles:183 | _quad:196 | _billboard:203 | _ramp:216
### scripts/autoload/attack_tokens.gd (16L) extends Node
funcs: request:6 | release:14
### scripts/autoload/game_state.gd (62L) extends Node
signals: health_changed(current: int, maximum: int), coins_changed(total: int), player_died
funcs: damage:16 | heal:25 | add_coins:30 | set_checkpoint:35 | revive:40 | hit_stop:46 | reset:56
### scripts/autoload/gfx.gd (560L) extends Node
funcs: _ready:74 | enhance_env:106 | set_mood:163 | _apply_mood:168 | set_weather:180 | set_speed_blur:198 | _apply_weather:203 | _post:214 | _process:224 | _update_shafts:245 | _slow_tick:257 | _setup_probe:276 | _update_probe:288 | _recapture:299 | _fit_probe:313 | _ray:328 | _reach:334 | _dress_lamp:343 | _lamp_color:392 | _has_halo:410 | _glow_quad:420 | _setup_rain:443 | _on_node_added:473 | _flush_queue:478 | _tune_mesh:491 | _is_vehicle:504 | _has_any:520 | _enhanced:527
### scripts/autoload/music_hub.gd (156L) extends Node class:MusicHub
funcs: get_or_create:24 | _enter_tree:34 | _ready:39 | available:49 | ensure_started:53 | is_started:78 | set_rect:82 | set_shown:91 | _apply:98 | _process:112 | _on_ipc:125 | js:132 | toggle:138 | next_track:142 | prev_track:146 | back:150 | reload:154
### scripts/autoload/network_manager.gd (380L) extends Node
signals: roster_changed, session_ended(reason: String), all_level_ready, status_changed(text: String)
enums: Transport{ENET,EOS}
funcs: _ready:39 | _process:51 | _apply_solo_model:58 | _make_host_peer:82 | _make_client_peer:95 | host_game:109 | join_game:125 | leave:136 | request_character:146 | can_start:150 | start_game:154 | key_of:166 | my_key:170 | get_character:174 | holder_of:181 | _prepare_eos:188 | _peer_error:208 | _add_entry:215 | _first_free_character:227 | _push_roster:234 | _register:240 | _set_character:252 | _on_peer_disconnected:268 | report_level_ready:278 | _level_ready_rpc:286 | _mark_level_ready:291 | _sync_roster:301 | _begin:307 | load_round_scene:323 | _begin_scene:331 | _on_connected:347 | _on_conn_failed:353 | _on_server_lost:358 | _load_characters:367
### scripts/autoload/scene_gfx.gd (362L) extends Node
funcs: _ready:65 | _process:70 | _setup_scene:89 | _profile_of:122 | _find_env:137 | _create_env:146 | _grade_env:165 | _shade_sun:184 | _upgrade_materials:198 | _under_character:226 | _make_dust:237 | _apply_dust:286 | _sync_look:297 | _weather:312 | _calm_env:318 | _free_dust:339 | _setup_menu:347
### scripts/autoload/weather_fx.gd (708L) extends Node
signals: weather_changed(kind: String)
funcs: _ready:110 | change:151 | _apply_kind:157 | _on_peer_connected:173 | set_active:179 | get_wind:187 | _unhandled_key_input:191 | _next_kind:203 | _process:218 | _update_wind:246 | _update_fx:254 | _set_emit:316 | _has_roof:321 | _effects_off:326 | _install_sky:343 | _apply_sky:355 | _lightning:397 | _strike:410 | _thunder_stream:426 | _setup_bus:435 | _sounds:447 | _synth:460 | _player:484 | _setup_blur:497 | _update_blur:512 | _particles:527 | _fade_ramp:540 | _setup_rain:549 | _setup_splash:585 | _setup_mist:610 | _setup_debris:654 | _setup_dust:688
### scripts/enemies/enemy1.gd (81L) extends EnemyBase class:Enemy1
funcs: _init:6 | _setup_attacks:14 | _on_aggro:25 | _pick_attack:29 | _try_special:41 | _reaction:54 | _after_block:68 | _defend:74
### scripts/enemies/enemy2.gd (176L) extends EnemyBase class:Enemy2
signals: wall_slam(pos: Vector3, normal: Vector3)
exports: charge_speed, charge_dmg
funcs: _init:18 | _setup_attacks:33 | _on_aggro:41 | _pick_attack:44 | _try_special:50 | _special_process:63 | _end_charge:95 | _post_move:106 | _wave_process:117 | _ready:145 | _check_rage:151 | _clear_line:168 | _fx_wall:174
### scripts/enemies/enemy_base.gd (841L) extends CharacterBody3D class:EnemyBase
signals: died(enemy: Node), damaged(amount: int, from: Vector3, hp: int), knocked_down(enemy: Node), telegraph(time: float), attack_landed(dmg: int), dying(duration: float), attack_started(reach: float, arc: float, time: float, kind: String), shockwave(pos: Vector3, radius: float, speed: float), enraged, grabbed, thrown
exports: max_hp, walk_speed, run_speed, accel, turn_speed, gravity, aggro_range, engage_range, hits_to_knockdown, super_armor, flinch_chance, down_time, loop_clips, aggression, defend_rate, retreat_chance, elite, tint, grabbable, flee_hp
enums: S{IDLE,CHASE,CIRCLE,ATTACK,RECOVER,HURT,DOWN,GETUP,BLOCK,SPECIAL,DEAD,HELD,THROWN}
funcs: _setup_attacks:96 | _on_aggro:97 | _pick_attack:98 | _try_special:105 | _special_process:106 | _reaction:107 | _post_move:108 | _defend:109 | _after_block:112 | _ready:115 | _physics_process:140 | _state_chase:214 | _state_circle:250 | _state_attack:275 | _end_attack:296 | start_attack:308 | _check_hit:322 | _ready_for:337 | take_damage:341 | _knockdown:382 | _die:390 | _start_block:406 | _go:412 | forward:418 | _face:423 | _move:427 | _friction:432 | _separation:436 | _alert_nearby:450 | _player_attacking:456 | _think_defend:459 | _loco_anim:466 | _get_token:470 | _release:476 | _roll:480 | _play:483 | _clip_len:490 | _hitstop:493 | _sanitize_collision:497 | _los_clear:511 | _steer:516 | _facing_ok:540 | _lead_dir:544 | is_dead:553 | knock_down:556 | on_grabbed:567 | on_thrown:580 | on_released:585 | _low_hp:597 | _retreat_p:599 | _pick_side:602 | _target_vel:609 | _fire:614 | _setup_net:629 | _make_sync:647 | _has_clients:660 | _pick_target:664 | _puppet_tick:677 | _puppet_die:695 | _net_hit:705 | _net_knock:709 | _fx_damaged:713 | _fx_attack:717 | _fx_dying:722 | _fx_event:726 | _fx_shock:734 | _fx_proj:739 | _all_players:745 | net_throw:760 | _holder_ok:763 | _net_grab:768 | _net_release:781 | _net_throw:790 | _follow_holder:806 | _thrown_process:818 | _land_thrown:823
### scripts/enemies/enemy_guard.gd (35L) extends EnemyBase class:EnemyGuard
exports: throw_clip, shove_clip, volley
funcs: _init:10 | _ready:19 | _setup_attacks:23 | _try_special:30
### scripts/enemies/enemy_projectile.gd (77L) extends Area3D
funcs: _init:15 | setup:20 | _ready:26 | _physics_process:53 | _on_body:61 | _burst:67
### scripts/enemies/enemy_vfx.gd (538L) extends Node
funcs: shader:115 | tex:123 | pmat:142 | make_particles:159 | set_ramp:186 | _ready:193 | _apply_tint:221 | _physics_process:233 | _burst:257 | _refresh:264 | _glow:268 | _set_amount:275 | _set_aura:280 | _pop:289 | _ring:308 | _word:328 | _shake:350 | _ghost:365 | _make_decal:389 | _hide_decal:400 | _kind_color:404 | _on_attack_started:411 | _on_telegraph:429 | _on_damaged:432 | _on_landed:446 | _on_down:454 | _on_wall:460 | _on_shockwave:468 | _on_enraged:477 | _on_grabbed:487 | _on_thrown:492 | _on_dying:497 | _build_dissolve:518 | _dissolve:536
### scripts/environment/checkpoint.gd (74L) extends Area3D class:Checkpoint
signals: activated
exports: size, respawn_offset, heal_amount, one_shot, show_beacon
funcs: _ready:19 | _build_beacon:36 | _on_body_entered:59
### scripts/environment/maasra_arenas.gd (100L) extends Node3D class:MaasraArenas
funcs: _ready:26 | _build:38 | _set_lock:88 | _free_late_chairs:94
### scripts/environment/maasra_dressing.gd (210L) extends Node3D class:MaasraDressing
exports: wall_z_offset
funcs: P:33 | _ready:37 | _tex:46 | _mat:52 | _box:78 | _quad:90 | _solid:102 | _body:111 | _build_posters:122 | _chair:141 | _build_bag:168 | _build_kiosk:177 | _build_pipe:196
### scripts/environment/maasra_level.gd (385L) extends Node3D class:MaasraLevel
exports: player_start, under_y, surface_y
funcs: _enter_tree:34 | _clean_underground_post:75 | _move_station:86 | _ready:101 | _clip_end_cap:126 | _build_hatch_collision:145 | _add_box:171 | _build_sign:180 | _pmat:194 | _pbox:206 | _build_exit_plaza:224 | _unify_environment:294 | _env_t:317 | _process:324 | _blend:337 | _blend_fog:370
### scripts/environment/maasra_platforming.gd (85L) extends Node3D class:MaasraPlatforming
funcs: _ready:24 | _flat:45 | _block:54 | _gate:75
### scripts/environment/maasra_station.gd (2911L) extends Node3D class:MaasraStation @tool
exports: rng_seed, use_baked, rebuild_now, hd_effects, reflection_probes, volumetric_fog_density, ground_wetness, floor_glossiness, normal_maps, lamp_specular, override_other_environments, enable_glow, enable_ssao, exposure, enable_post_process, pixel_height, color_levels, vertex_snap, fog_density, fog_color, lit_window_ratio, window_glow, skyline_brightness, cloud_cover, moon_euler_deg, use_glb_building, fence_blocks_player, building_scale, building_auto_fit, building_x, building_front_z, building_width_m, building_height_m, building_y_offset, building_depth_m, building_yaw_deg, building_unshaded, building_brightness, building_self_light, stair_hole_enabled, stair_hole, extra_holes, skyline_models, skyline_model_ratio, rebuild_skyline, skyline_model_scale, skyline_model_yaw_offset, egyptian_atlas, egyptian_ratio, keep_saved_props, reset_props_now, anti_alias, use_custom_sky_shader, night_life, show_skyline, dust_motes, flicker_tube, scatter_decals, code_shops, car_scene, microbus_scene, tuktuk_scene, traffic_count, vehicle_yaw_offset, road_texture, road_tile, road_dashes
inner classes: EgyBuf
funcs: _ready:201 | _process:211 | _section:225 | _bind_baked:233 | build:240 | _finish:332 | _rect:337 | _tex_noise:343 | _tex_wall_band:361 | _tex_facade:383 | _tex_train_windows:444 | _tex_glow:470 | _shader:487 | _heavy:491 | _snap:500 | _normal_from:534 | _lit:567 | _std:591 | _tiled:603 | _flat:609 | _metal:627 | _glow_mat:641 | _parent_or_gen:658 | _new_prop:666 | _dead:681 | _take_over_environment:692 | _clean_saved_props:712 | _own_tree:733 | _finish_props:743 | _solid:769 | _box:784 | _cyl:803 | _glow:824 | _pool:837 | _omni:850 | _label:873 | _multi:895 | _build_environment:913 | _ensure_globals:992 | _enhance_env:1003 | _build_probes:1045 | _build_ground_and_tracks:1069 | _cut_rect:1120 | _build_platforms:1147 | _build_catenary:1208 | _build_station_building:1235 | _model_aabb:1330 | _glb_lights:1354 | _fit_building:1369 | _rebuild_building_collision:1393 | _building_foundation:1415 | _place_glb_building:1421 | _is_glass:1466 | _glass_mat:1474 | _model_mat:1483 | _apply_ps1_to_model:1508 | _sign:1530 | _bench:1546 | _bin:1560 | _globe_lamp:1571 | _build_footbridge:1598 | _stair:1646 | _tube_light:1704 | _build_canopies_and_props:1731 | _palm:1821 | _tree:1837 | _lamp_post:1860 | _shop:1877 | _build_street:1885 | _find_road_tex:1920 | _load_model:1927 | _glb_fit:1935 | _prop_mat:1965 | _apply_lit_to_model:1993 | _vehicle_scene:2009 | _vehicle:2020 | _build_traffic:2028 | _facade_material:2070 | _skyline_scenes:2085 | _place_skyline_model:2098 | _uvr:2212 | _cm:2216 | _egy_wall_uv:2221 | _egy_atlas:2228 | _atlas_from_models:2241 | _tex_fill:2265 | _egy_material:2284 | _egy_lit_material:2296 | _egy_commit:2313 | _egy_attach:2327 | _egy_grid:2337 | _egy_build_mesh:2350 | _egy_tank:2519 | _egy_block:2538 | _egy_row:2575 | _build_skyline:2608 | _minaret:2638 | _build_mosques:2663 | _build_dust:2686 | _build_post:2718 | _tex_blocks:2736 | _tex_grille:2764 | _m_cream:2781 | _m_brown:2785 | _m_wood:2789 | _m_stone:2793 | _m_pave:2797 | _tex_checker:2802 | _bb:2823 | _two_tone:2828 | _win:2833 | _name_plate:2839 | _build_track_fence:2852 | _roof_sign:2872 | _led_board:2883 | _build_night_life:2893
### scripts/environment/metro_station.gd (297L) extends Node3D class:MetroStation
signals: exit_reached, train_doors_changed(opened: bool)
exports: train_doors_open_on_start, train_door_delay, train_door_slide, train_arrival, train_arrival_time, ps1_post_process, nearest_filter, fixture_glow, flicker_lights, brightness, toon_look, vertex_snap, ground_y, next_level_path
funcs: _ready:46 | _exit_tree:73 | _process:78 | _prepare_materials:95 | _toon_mat:133 | _setup_standalone_look:153 | _add_reflection_probe:172 | _build_collisions:194 | _collect_doors:215 | open_train_doors:229 | close_train_doors:233 | _slide_doors:237 | _play_train_arrival:248 | _on_exit_body_entered:258 | _under_character:271 | _bake_navmesh:281
### scripts/environment/pipe.gd (71L) extends Node3D class:Pipe
exports: length, radius, end_margin, auto_mesh, ceiling_y, hanger_spacing
funcs: _ready:14 | _build_mesh:20 | axis:61 | closest_point:66
### scripts/environment/plaza_model.gd (58L) extends StaticBody3D class:PlazaModel
exports: brightness, unshaded, auto_ground
funcs: _ready:9 | _aabb:21 | _shade:43
### scripts/environment/plaza_trigger.gd (26L) extends Area3D class:PlazaTrigger
signals: triggered
exports: one_shot, is_goal, next_level_path
funcs: _ready:12 | _on_body:18
### scripts/environment/prop.gd (133L) extends RigidBody3D class:Prop
exports: throw_damage, throw_speed, throw_lift, min_hit_speed, breaks_on_hit, grip_offset, swing_stiffness, swing_damping, swing_gain, max_swing_deg, attach_blend_time
funcs: _ready:38 | is_held:45 | grab:49 | throw:68 | drop:81 | _physics_process:87 | _follow_hand:94 | _on_body_entered:125
### scripts/environment/vault_trigger.gd (38L) extends Area3D class:VaultTrigger
exports: size, landing_distance
funcs: _ready:11 | landing_for:26
### scripts/minigames/minigame_base.gd (196L) extends Node3D class:MinigameBase
exports: title, goal, duration, mode, uses_hp, friendly_fire
enums: Mode{FFA,TEAMS,COOP,DUEL,ONE_V_THREE}
funcs: _enter_tree:32 | _ready:36 | begin:42 | _physics_process:54 | _on_start:75 | _on_tick:79 | _on_timeout:83 | alive_keys:88 | player_node:97 | key_of_node:104 | _default_order:109 | eliminate:123 | _player_out:134 | end_round:157 | end_ffa:166 | end_teams:181 | end_one_v_three:188
### scripts/minigames/test_minigame.gd (13L) extends MinigameBase
funcs: _on_tick:4
### scripts/player/phone_arm_modifier.gd (256L) extends SkeletonModifier3D class:PhoneArmModifier
exports: palm_axis_rest, hold_forward, hold_up, hold_side, head_nod_deg, neck_nod_deg, ear_up, ear_side, ear_fwd, ear_tilt_deg, selfie_forward, selfie_up, selfie_side
funcs: next_gesture:52 | _glide_gesture:56 | _pose_left:69 | _process_modification:109 | _process_modification_with_delta:113 | _bone:117 | _arc:123 | _blend_global:135 | _blend_local:140 | grip_basis:146 | _apply:163
### scripts/player/phone_model.gd (18L) extends Node3D class:PhoneModel
exports: height_m, grip_forward, grip_out, grip_side
funcs: mount:15
### scripts/player/phone_system.gd (201L) extends Node class:PhoneSystem
signals: opened, closed
exports: open_time, close_time, air_grace, phone_scale
enums: Phase{CLOSED,OPENING,OPEN,CLOSING}
funcs: _ready:35 | _set_smile:74 | _set_selfie:91 | _on_selfie_taken:101 | _ensure_action:107 | is_typing:120 | toggle:125 | open_phone:132 | close_phone:145 | _process:153 | _finish_close:183
### scripts/player/player.gd (2504L) extends CharacterBody3D class:Player
signals: punched(step: int), hit_landed(target: Node3D), blocked, died, view_changed(first_person: bool)
exports: walk_speed, run_speed, walk_anim_ref, run_anim_ref, phone_walk_mult, acceleration, deceleration, reverse_boost, air_control, turn_speed, jump_height, rise_gravity, fall_gravity, apex_gravity_mult, jump_cut_mult, max_fall_speed, coyote_time, jump_buffer, lean_forward_deg, lean_side_deg, land_squash, hard_land_speed, hard_land_time, mouse_sensitivity, stick_sensitivity, follow_speed, follow_speed_y, run_fov_add, pitch_min_deg, pitch_max_deg, cam_height, cam_distance, cam_smooth_time, cam_smooth_time_y, cam_look_ahead, run_zoom_out, cam_pull_in, cam_pull_out, cam_dead_zone, cam_dead_side, cam_dead_zone_y, cam_dead_combat_mult, cam_auto_follow, cam_auto_delay, cam_combat_pitch_deg, fp_fov, fp_transition, fp_eye_up, fp_eye_forward, fp_eye_fallback_height, fp_head_follow, fp_pitch_min_deg, fp_pitch_max_deg, fp_bob_amount, fp_bob_speed, fp_strafe_roll_deg, fp_show_arms, fp_face_turn_speed, fp_assist_dot, punch_damage, combo_window, lunge_speed, assist_range, air_lunge_speed, air_attack_lift, hit_stop_time, hurt_time, hurt_invuln, knockdown_time, knockdown_damage, attack_buffer, getup_time, block_damage_mult, block_speed_mult, dodge_speed, dodge_time, dodge_cooldown, hurt_shake, respawn_delay, roll_min_drop, roll_min_fall, roll_time, roll_speed, slide_min_speed, slide_time, slide_speed, slide_height, slide_tilt_deg, wall_slide_speed, wall_cling_max, wall_kick_h, wall_kick_v, wall_cooldown, wall_floor_gap, wallrun_min_speed, wallrun_speed, wallrun_time, wallrun_up, wallrun_tilt_deg, step_height, push_force, cam_clip_radius, combo_cancel_at, approach_speed, attack_stop_dist, parry_window, counter_time, counter_mult, focus_range, focus_zoom, focus_fov, focus_shift, focus_turn, focus_cone_deg, focus_max_targets, focus_spread_zoom, focus_zoom_max, combat_focus_time, grab_range, grab_time, throw_time, throw_release, carry_speed_mult, hold_bone, hold_hand_offset, hold_yaw_deg, hold_offset, enemy_grab_range, enemy_hold_offset, enemy_hold_max, enemy_throw_speed, enemy_throw_lift, enemy_throw_gravity, enemy_throw_damage, enemy_splash_radius, enemy_splash_damage, hang_reach, hang_grab_radius, hang_shimmy_speed, hang_grip_extend, hang_swing_damping, vault_time, vault_height, default_blend, max_elbow_bend_deg, ps1_material
enums: State{MOVE,ATTACK,BLOCK,DODGE,HURT,KNOCKDOWN,GETUP,DEAD,GRAB,CARRY,THROW,HANG,VAULT,ROLL,SLIDE,WALL,WALLRUN}
funcs: _ready:361 | _setup_net_sync:438 | _setup_puppet:454 | _puppet_process:475 | _net_publish:497 | _unhandled_input:508 | _process:530 | _physics_process:537 | _apply_gravity:786 | _apply_horizontal:801 | _check_landing:816 | _update_feel:831 | _update_camera:873 | _scan_focus:1032 | _damp:1048 | _nearest_enemy:1058 | _play:1074 | _update_animation:1089 | _soften_arms:1126 | _blink:1145 | _next_combo:1153 | _start_attack:1159 | _start_air_attack:1192 | _assist_face:1202 | _tick_attack:1223 | is_attacking:1251 | _end_strike:1255 | _start_dodge:1262 | _on_hitbox_body_entered:1278 | take_damage:1306 | _pvp_send:1360 | _net_pvp_hit:1369 | _pvp_deliver:1376 | _net_pvp_stun:1393 | apply_stun:1399 | _net_dead:1428 | knock_down:1434 | _net_take_damage:1447 | _net_knock_down:1453 | _enter_knockdown:1458 | _on_died:1473 | _setup_hold_anchor:1494 | _find_hand_bone:1511 | _try_grab:1526 | _tick_grab:1575 | _tick_grab_enemy:1591 | _tick_carry:1605 | _tick_throw:1639 | _drop_held:1655 | _can_grab_enemy:1668 | _grab_enemy:1680 | _freeze_enemy:1690 | _enemy_clip:1707 | _update_held_enemy:1713 | _release_enemy:1723 | _launch_enemy:1738 | _tick_flying:1756 | _is_flying:1812 | _hurt_enemy:1819 | _land_enemy:1829 | _cache_hand_bones:1852 | _find_side_bone:1862 | _bone_world:1875 | _hands_mid:1885 | _try_hang:1891 | _tick_hang:1927 | _release_hang:1964 | _try_vault:1974 | _tick_vault:2007 | _start_roll:2022 | _start_slide:2056 | _end_slide:2081 | _blocked_above:2088 | _set_slide_shape:2092 | _stand_up:2100 | _try_wall:2106 | _tick_wall:2132 | _wall_jump:2151 | _hit_fx:2170 | _try_wallrun:2177 | _tick_wallrun:2212 | _try_step:2248 | _push_bodies:2265 | _wall_ray:2274 | _find_wall:2282 | _dust:2303 | _apply_ps1_look:2310 | _clamp_pitch:2332 | toggle_first_person:2337 | set_first_person:2341 | is_first_person:2350 | _fp_eye:2357 | _cache_fp:2379 | _find_body_mesh:2391 | _build_fp_arms:2404 | _build_fp_hud:2478 | _ensure_view_action:2494
### scripts/player/player_fx.gd (516L) extends Node class:PlayerFX
exports: intensity, rim_amount, step_distance, soak_speed, dry_speed, trail_color
funcs: attach:49 | soft_tex:59 | _make_tex:63 | _sprite_mat:87 | _curve:107 | _fade:117 | _smoke:127 | _sparks:159 | _particles:188 | _ready:204 | _collect_materials:224 | _build_blob:246 | _rain:267 | _wet_ground:275 | _apply_soak:288 | puff:303 | impact:310 | _burst_sparks:324 | _fire:330 | _flare:337 | _step_puff:361 | _emit:368 | _build_trails:375 | _find_bone:400 | _state:413 | _process:418 | _physics_process:455
### scripts/systems/arena_director.gd (173L) extends Node3D class:ArenaDirector
signals: wave_started(n: int, total: int), wave_cleared(n: int), arena_cleared
exports: auto_start, max_alive, wave_delay, spawn_min, spawn_max, enemy1_scene, enemy2_scene, waves
funcs: _ready:40 | start:49 | remaining:54 | is_running:57 | _alive_count:59 | _next_wave:63 | _physics_process:74 | _spawn:100 | _on_died:137 | _find_point:140
### scripts/systems/character_data.gd (8L) extends Resource class:CharacterData
exports: id, display_name, portrait, player_scene
### scripts/systems/enemy_spawner.gd (74L) extends Node class:EnemySpawner
funcs: get_or_create:14 | when_ready:26 | _ready:33 | spawn_enemy:45 | _make_enemy:58
### scripts/systems/env_decals.gd (111L) extends Node
funcs: _tex:30 | _tint:37 | _pick:47 | _spawn:59 | scatter_floor:79 | scatter_wall:90 | scatter_maasra:104
### scripts/systems/eos_backend.gd (134L) extends RefCounted
signals: finished(ok: bool)
funcs: init_platform:20 | tick:54 | login:59 | _on_device_created:70 | _do_login:75 | _on_login:83 | _on_user_created:99 | make_host_peer:107 | make_client_peer:116 | local_id_string:128 | _log:132
### scripts/systems/fall_guard.gd (30L) extends Node class:FallGuard
exports: fall_y, save_interval
funcs: _physics_process:13
### scripts/systems/gfx.gd (363L) extends Node
funcs: _ready:55 | enhance_env:80 | set_weather:115 | set_speed_blur:133 | _apply_weather:138 | _post:149 | _process:159 | _update_shafts:180 | _slow_tick:192 | _setup_probe:209 | _update_probe:221 | _recapture:232 | _setup_rain:247 | _on_node_added:277 | _flush_queue:282 | _tune_mesh:294 | _is_vehicle:307 | _has_any:323 | _enhanced:330
### scripts/systems/lighting_system.gd (241L) extends Node
funcs: _ready:47 | _on_node_added:63 | _tune_light:72 | _process:100 | _focus_pos:127 | _rim_later:137 | apply_rim:145 | blend_atmosphere:171 | flash:196 | flash_hit:224 | add_sign_light:232
### scripts/systems/metro_line.gd (393L) extends Node3D class:MetroLine
signals: arrived(at_b: bool)
exports: travel_time, dwell_time, first_delay
funcs: y_at:42 | center_at:56 | pose_at:60 | trench_rect:67 | exit_hole:75 | _ready:80 | _tex:88 | _mat:101 | _flat:111 | _st:122 | _q:129 | _wire_h:137 | _build_geometry:141 | _bx:271 | _build_right_of_way:290 | _build_cars:333 | _place:346 | _set_u:351 | _doors:371 | _run:379
### scripts/systems/metro_train.gd (290L) extends Node3D class:MetroTrain
signals: arrived, departed, doors_changed(opened: bool)
exports: car_scene, car_count, auto_loop, approach_distance, depart_distance, arrive_time, depart_time, dwell_time, headway, first_delay, door_slide, cabin_lights, hit_damage, build_collision, prepare_materials, platform_side
enums: State{PARKED,ARRIVING,DWELL,DEPARTING,WAITING}
funcs: _ready:49 | is_stopped:80 | arrive:84 | depart:97 | open_doors:106 | close_doors:110 | _on_stopped:114 | _begin_depart:125 | _on_gone:135 | _park:143 | _set_s:151 | _set_collision:155 | _eject_riders:160 | _build_hit_zone:174 | _set_hit:189 | _physics_process:196 | _add_lights:207 | _prepare_materials:223 | _build_collisions:249 | _collect_doors:269 | _slide_doors:283
### scripts/systems/player_spawner.gd (76L) extends Node class:PlayerSpawner
funcs: _ready:12 | _clear_preplaced:30 | _spawn_all:45 | _spawn_player:60 | _on_peer_left:72
### scripts/systems/post_fx.gd (228L) extends Node
funcs: _ready:62 | _process:81 | _on_node_added:104 | _adopt:109 | _create_layer:130 | _mix:148 | _refresh:157 | blend_grade:176 | set_grade:182 | clear_grade:189 | _fade_override:193 | pulse:203 | set_option:217 | retro:224
### scripts/systems/pvp.gd (45L) extends RefCounted class:PvP
funcs: scene:10 | key_of:14 | is_minigame:19 | uses_hp:23 | can_hit:28 | on_dead:37
### scripts/systems/round_manager.gd (155L) extends Node class:RoundManager
signals: match_changed, round_results(round_points: Dictionary, totals: Dictionary)
funcs: _ready:23 | name_of:29 | register_minigame:34 | notice:38 | reset:42 | start_match:51 | _next_round:62 | _on_scene_ready:74 | finish_round:89 | _end_match:100 | _sync_state:109 | _intro:118 | _go:123 | _results:130 | _final:140 | _return_lobby:146
### scripts/systems/round_overlay.gd (129L) extends CanvasLayer class:RoundOverlay
funcs: _ready:18 | _label:34 | _process:49 | show_intro:74 | show_go:84 | show_results:91 | show_final:100 | _show_panel:109 | notice:116 | hide_all:122
### scripts/systems/spectator_cam.gd (37L) extends Camera3D class:SpectatorCam
exports: speed
funcs: _ready:10 | _unhandled_input:16 | _process:22
### scripts/systems/surfaces.gd (99L) extends Node
funcs: _ready:24 | make:30 | apply:44 | toonify:51 | set_wetness:56 | add_reflection_probe:65 | _set_all:76 | _edit:81
### scripts/ui/character_cards.gd (83L) extends HBoxContainer
signals: picked(char_id: String)
funcs: _init:11 | rebuild:17 | focus_first:69 | _box:76
### scripts/ui/hud.gd (228L) extends CanvasLayer class:GameHUD
exports: portrait, force_touch_ui, minimap_radius, combo_window, combo_bonus_coins
funcs: _ready:52 | _fit:75 | _scan:82 | _hook:85 | _on_health:102 | _on_enemy_damaged:107 | _end_combo:114 | _say:118 | _process:122 | _rating:161 | _update_bars:168 | _update_minimap:190
### scripts/ui/lobby.gd (165L) extends Control
funcs: _ready:20 | _build_ui:33 | _refresh:99 | _fill_picker:123 | _on_mode:135 | _on_host:142 | _on_join:149 | _on_leave:156 | _on_ended:162
### scripts/ui/main_menu.gd (198L) extends Control
funcs: _ready:16 | _fit:63 | _item:69 | _open:101 | _label:114 | _back_button:123 | _close:135 | _unhandled_input:142 | _show_select:148 | _play:158 | _show_settings:163 | _show_controls:182 | _show_credits:194
### scripts/ui/pause_menu.gd (181L) extends CanvasLayer
funcs: _ready:21 | _input:29 | _pause_game:41 | _resume_game:55 | _restart_game:62 | _quit_game:73 | _on_player_died:80 | _recapture_mouse:109 | _build_ui:116 | _make_button:173
### scripts/ui/phone_camera.gd (182L) extends Control
signals: photo_saved(path: String)
funcs: setup:30 | is_selfie:86 | open_app:90 | close_app:100 | _process:108 | _head_position:120 | _update_selfie_lens:131 | _update_lens:150 | take_photo:164
### scripts/ui/phone_gallery.gd (182L) extends Control
funcs: setup:22 | open_app:77 | handle_back:83 | _label:90 | _scan:98 | _show_grid:110 | _thumb:130 | _on_thumb_input:141 | _open_photo:147 | _step:160 | _delete:165 | _set_confirm:177
### scripts/ui/phone_icon.gd (131L) extends Control class:PhoneIcon
signals: pressed
funcs: _init:10 | _gui_input:16 | _draw:26
### scripts/ui/phone_music.gd (72L) extends Control class:PhoneMusic
funcs: setup:13 | open_app:56 | web_rect_in_ui:62 | set_native_rect:66 | set_native_visible:70
### scripts/ui/phone_ui.gd (976L) extends CanvasLayer class:PhoneUI
signals: close_requested, call_started, call_ended, selfie_taken
inner classes: Wallpaper
funcs: _ready:122 | begin_open:146 | begin_close:159 | set_slide:168 | _unhandled_key_input:178 | _build_overlay:189 | apply_screen_material:246 | _layout:280 | _apply_pos:295 | is_selfie:301 | is_typing:306 | _release_focus:313 | _screen_to_ui:320 | _ui_to_screen:337 | _update_native_web:344 | _input:366 | _s:390 | _style:394 | _label:401 | _button:410 | _avatar:423 | _new_page:441 | _load_audio:450 | _load_font:458 | _build:470 | _build_home:593 | _home_icon:639 | _build_contacts:655 | _build_dialer:690 | _build_call:728 | _build_clock:754 | _build_settings:767 | _show:798 | _open_app:825 | _nav_back:837 | _nav_home:848 | _dial_key:856 | _dial_back:861 | _dial_call:865 | _call_contact:876 | _hangup:880 | _wait:885 | _start_call:890 | _end_call:929 | _process:949
### scripts/ui/phone_youtube.gd (197L) extends Control class:PhoneYouTube
funcs: _glass:25 | setup:34 | open_app:100 | close_app:124 | web_rect_in_ui:131 | set_native_rect:136 | _process:147 | set_native_visible:158 | _js:164 | _seek:169 | _go:173
### scripts/ui/player_strip.gd (75L) extends CanvasLayer class:PlayerStrip
funcs: _ready:10 | _process:22 | _make_row:47
### scripts/vehicle/car_controller.gd (513L) extends CharacterBody3D
funcs: _ready:79 | _find_wheels:130 | set_headlights:140 | flip_model:145 | cycle_assists:148 | assists_text:155 | reset_on_road:163 | _just:179 | _drive:182 | _follow_ground:395 | _process:441 | _animate_wheels:463 | _rumble:473 | _fill_audio:490
### scripts/vehicle/car_fx.gd (175L) extends Node3D
funcs: _ready:16 | _soft_texture:44 | _puffs:56 | _sparks:106 | clear:132 | update:135 | _skid:164
### scripts/vehicle/car_hud.gd (88L) extends Control
funcs: _ready:20 | _process:24 | _txt:28 | _aid:32 | _draw:40
### scripts/vehicle/car_util.gd (103L) extends RefCounted
funcs: setup_input:6 | calc_aabb:11 | make_car_model:32 | tint:49 | paint:63 | _placeholder_car:82
### scripts/vehicle/ring_road.gd (279L) extends Node3D
exports: graphics_quality
funcs: _ready:36 | _apply_quality:80 | jump_to:126 | _process:133 | _log_fps:180 | _autopilot:198 | _update_hud:214 | _update_camera:236
### scripts/vehicle/road_geo.gd (151L) extends RefCounted
funcs: tri:5 | quad:15 | begin:20 | mat:25 | glow:32 | _part:39 | _cyl:42 | _ball:51 | pine:59 | crown:66 | trunk:74 | fronds:79 | cactus:92 | rock:103 | grass:116 | bush:126 | dead_tree:133 | flower:141
### scripts/vehicle/road_path.gd (202L) extends RefCounted
funcs: ridge:27 | noise:39 | road_x:47 | road_dx:50 | road_yaw:53 | road_y:56 | biome_weights:60 | biome_at:74 | bridge_w:77 | on_bridge:84 | in_tunnel:91 | tunnel_w:96 | plaza_ds:103 | plaza_push:110 | half_w:113 | lane_u:117 | _relief:121 | terrain_y:150 | ground_y:169 | limits:178 | point:191 | light_state:195
### scripts/vehicle/road_weather.gd (279L) extends Node3D
funcs: _ready:44 | setup:99 | set_quality:112 | cycle_mode:136 | current:139 | label:142 | _make_rain:145 | update:173 | _lightning:254 | _post:263
### scripts/vehicle/road_world.gd (1058L) extends Node3D
funcs: _shader:61 | _leaf:66 | _ready:72 | _noise_tex:131 | _make_horizon:152 | set_horizon:186 | setup:198 | rebuild:206 | _process:219 | set_night:239 | flip_traffic:246 | set_traffic:249 | _update_signals:252 | _update_chunks:264 | _build_chunk:277 | _run_stage:286 | _mesh:305 | _box:315 | _frame:323 | _build_road:329 | _build_terrain:350 | _surface:407 | _multi:421 | _spot:439 | _xf:449 | _collider:452 | _vegetation:463 | _scatter:546 | _colored:606 | _turbine:624 | _lighthouse:641 | _city:672 | _tower:703 | _model_building:752 | _overlay:778 | _countryside:785 | _structures:825 | _guardrails:841 | _lamps:863 | _board:894 | _signs:908 | _bridge_piece:920 | _profile:951 | _tunnel:960 | _portal:988 | _plaza:1000
### scripts/vehicle/traffic_car.gd (208L) extends Node3D
funcs: setup:18 | _lamp:55 | _add:63 | reset:71 | flip:78 | set_enabled:82 | _player_s:90 | _respawn:93 | _idm:113 | _lane_acc:118 | _light_acc:135 | _safe_lane:149 | _process:163 | _place:197
### tools/bake_level.gd (197L) extends EditorScript @tool
funcs: _run:16 | _find_station:44 | _apply_level_holes:54 | _expand_multimeshes:64 | _key:95 | _attach_collision:100 | _prefix:138 | _rename_tree:155 | _externalize_textures:169 | _set_owner:189
### tools/eos_api_dump.gd (66L) extends EditorScript @tool
funcs: _run:9 | _type_name:33 | _args:38 | _dump_class:45 | _dump_consts:60
### tools/scene_probe.gd (448L) extends Node
funcs: _input:17 | run:23 | _walk:56 | _entry:70 | _gbb:112 | _find_focus:116 | _local_bounds:141 | _merge_bounds:160 | _summary:171 | _top_lines:241 | _s:258 | _shots:262 | _run_set:377 | _snap:400 | _layers:412 | _write:421 | _v:428 | _va:432 | _f:436 | _fa:440 | _bb_dict:444

## SCENES (18)
### scenes/enemies/enemy1.tscn (3n) root:Enemy1(CharacterBody3D) script:scripts/enemies/enemy1.gd
nodes: Collision(CollisionShape3D), Model(>enemy1.glb)
### scenes/enemies/enemy2.tscn (3n) root:Enemy2(CharacterBody3D) script:scripts/enemies/enemy2.gd
nodes: Collision(CollisionShape3D), Model(>enemy2.glb)
### scenes/levels/exit_plaza.tscn (172n) root:ExitPlaza(Node3D)
types: CollisionShape3D x44, StaticBody3D x41, Sprite3D x30, Node3D x18, MeshInstance3D x15, Marker3D x8, Area3D x5, >building_01.glb x4, OmniLight3D x4, >building_02.glb x3
notable: Buildings/Building_01(StaticBody3D)[plaza_model.gd], Buildings/Building_01/Model(>building_01.glb), Buildings/Building_02(StaticBody3D)[plaza_model.gd], Buildings/Building_02/Model(>building_02.glb), Buildings/Building_03(StaticBody3D)[plaza_model.gd], Buildings/Building_03/Model(>building_01.glb), Buildings/Building_04(StaticBody3D)[plaza_model.gd], Buildings/Building_04/Model(>building_02.glb), Buildings/Building_05(StaticBody3D)[plaza_model.gd], Buildings/Building_05/Model(>building_01.glb), Buildings/Building_06(StaticBody3D)[plaza_model.gd], Buildings/Building_06/Model(>building_01.glb), Buildings/Building_07(StaticBody3D)[plaza_model.gd], Buildings/Building_07/Model(>building_02.glb), Encounters/Encounter_Street/Trigger(Area3D)[plaza_trigger.gd] ...+12
### scenes/levels/maasra_level.tscn (5n) root:MaasraLevel(Node3D) script:scripts/environment/maasra_level.gd
nodes: Surface(>maasra_station.tscn), Underground(>metro_station.tscn), SurfaceCheckpoint(Area3D), ExitPlaza(>exit_plaza.tscn)
scripts: SurfaceCheckpoint=checkpoint.gd
### scenes/levels/maasra_station.tscn (691n) root:MaasraStation(Node3D) script:scripts/environment/maasra_station.gd
types: MeshInstance3D x244, Node3D x204, StaticBody3D x65, CollisionShape3D x65, Label3D x41, >bench.glb x21, >car_sedan.glb x14, >trash_can.glb x12, >microbus.glb x9, >tuktuk.glb x7, OmniLight3D x5, Marker3D x1
notable: Player(>player.tscn), Backpack(>backpack.tscn), Props/StationBuilding/MasaraBuilding(>MasaraBuilding.glb), Props/Bench/bench(>bench.glb), Props/Bench2/bench(>bench.glb), Props/Bench3/bench(>bench.glb), Props/Bench4/bench(>bench.glb), Props/Bench5/bench(>bench.glb), Props/Bench6/bench(>bench.glb), Props/Bench7/bench(>bench.glb), Props/Bench8/bench(>bench.glb), Props/Bench9/bench(>bench.glb), Props/Bench10/bench(>bench.glb), Props/Bench11/bench(>bench.glb), Props/Bench12/bench(>bench.glb) ...+51
### scenes/levels/metro_station.tscn (140n) root:MetroStation(Node3D) script:scripts/environment/metro_station.gd
types: >light_fixture.glb x18, OmniLight3D x18, Label3D x12, Node3D x11, Area3D x11, CollisionShape3D x9, >ticket_gate.glb x7, StaticBody3D x7, >column.glb x5, >poster_wall.glb x4, >metro_map.glb x4, >bench.glb x4
notable: Models/Entrance(>st_entrance.glb), Models/PlatformA(>st_mod_a.glb), Models/PlatformB(>st_mod_b.glb), Models/StairHall(>st_mod_c.glb), Models/StairsUp(>stairs_up.glb), Models/Enemy2(>enemy2.tscn), Train/Car1(>train_car.glb), Train/Car2(>train_car.glb), Props/column_1(>column.glb), Props/column_2(>column.glb), Props/column_3(>column.glb), Props/column_4(>column.glb), Props/column_5(>column.glb), Props/poster_wall_6(>poster_wall.glb), Props/poster_wall_7(>poster_wall.glb) ...+59
### scenes/levels/ring_road.tscn (1n) root:RingRoad(Node3D) script:scripts/vehicle/ring_road.gd
nodes: 
### scenes/levels/test_station.tscn (13n) root:TestStation(Node3D)
nodes: WorldEnvironment(WorldEnvironment), Sun(DirectionalLight3D), Floor(StaticBody3D), Floor/Mesh(MeshInstance3D), Floor/Shape(CollisionShape3D), Crate1(StaticBody3D), Crate1/Mesh(MeshInstance3D), Crate1/Shape(CollisionShape3D), Crate2(StaticBody3D), Crate2/Mesh(MeshInstance3D), Crate2/Shape(CollisionShape3D), Player(>player.tscn)
### scenes/minigames/test_arena.tscn (9n) root:TestArena(Node3D) script:scripts/minigames/test_minigame.gd
nodes: Floor(StaticBody3D), Floor/Shape(CollisionShape3D), Floor/Mesh(MeshInstance3D), Sun(DirectionalLight3D), Spawn1(Marker3D), Spawn2(Marker3D), Spawn3(Marker3D), Spawn4(Marker3D)
### scenes/player/phone.tscn (3n) root:PhoneModel(Node3D) script:scripts/player/phone_model.gd
nodes: Model(>phone.glb), Glow(OmniLight3D)
### scenes/player/player.tscn (9n) root:Player(CharacterBody3D) script:scripts/player/player.gd
nodes: CollisionShape3D(CollisionShape3D), Visuals(Node3D), Visuals/Model(>islam_rigged.glb), Visuals/HitBox(Area3D), Visuals/HitBox/CollisionShape3D(CollisionShape3D), CameraPivot(Node3D), CameraPivot/SpringArm3D(SpringArm3D), CameraPivot/SpringArm3D/Camera3D(Camera3D)
### scenes/player/seif.tscn (9n) root:Player(CharacterBody3D) script:scripts/player/player.gd
nodes: CollisionShape3D(CollisionShape3D), Visuals(Node3D), Visuals/Model(>seif_rigged.glb), Visuals/HitBox(Area3D), Visuals/HitBox/CollisionShape3D(CollisionShape3D), CameraPivot(Node3D), CameraPivot/SpringArm3D(SpringArm3D), CameraPivot/SpringArm3D/Camera3D(Camera3D)
### scenes/player/yousef.tscn (9n) root:Player(CharacterBody3D) script:scripts/player/player.gd
nodes: CollisionShape3D(CollisionShape3D), Visuals(Node3D), Visuals/Model(>yousef_rigged.glb), Visuals/HitBox(Area3D), Visuals/HitBox/CollisionShape3D(CollisionShape3D), CameraPivot(Node3D), CameraPivot/SpringArm3D(SpringArm3D), CameraPivot/SpringArm3D/Camera3D(Camera3D)
### scenes/props/backpack.tscn (3n) root:Backpack(RigidBody3D) script:scripts/environment/prop.gd
nodes: Model(>backpack.glb), CollisionShape3D(CollisionShape3D)
### scenes/ui/enemy_bar.tscn (3n) root:EnemyBar(Control)
nodes: Bar(TextureProgressBar), Warn(TextureRect)
### scenes/ui/hud.tscn (44n) root:HUD(CanvasLayer) script:scripts/ui/hud.gd
types: TextureRect x14, Control x9, TextureButton x9, Label x6, TextureProgressBar x3, CanvasLayer x1, NinePatchRect x1, ColorRect x1
### scenes/ui/lobby.tscn (1n) root:Lobby(Control) script:scripts/ui/lobby.gd
nodes: 
### scenes/ui/main_menu.tscn (1n) root:MainMenu(Control) script:scripts/ui/main_menu.gd
nodes: 

## RESOURCES (12)
resources/baked/MaasraLevel/ (9): tex_001.res:?, tex_002.res:?, tex_003.res:?, tex_004.res:?, tex_005.res:?, tex_006.res:?, tex_007.res:?, tex_008.res:?, tex_009.res:?
resources/characters/ (3): islam.tres:CharacterData, seif.tres:CharacterData, yousef.tres:CharacterData

## SHADERS (22)
shaders/motion_blur.gdshader [spatial] uniforms: screen_tex, depth_tex, cur_vp, prev_vp, strength, sharp_distance
shaders/ps1_emissive.gdshader [spatial] uniforms: albedo_color, emission_color, energy, emission_tex, use_tex, use_vertex_color, flicker_amount, flicker_speed, pulse_amount, pulse_speed
shaders/ps1_glass.gdshader [spatial] uniforms: rain_amt, tint, base_alpha, fresnel_power, glass_roughness, grime
shaders/ps1_glow.gdshader [spatial] uniforms: depth_tex, glow_color, intensity, hdr, falloff, billboard, flare_amount, pulse, pulse_speed, soft_distance
shaders/ps1_grime.gdshader [spatial] uniforms: seed, mode, stain_color, strength, sheen
shaders/ps1_led.gdshader [spatial] uniforms: led_color, overlay, grid, energy, gap_alpha
shaders/ps1_lit.gdshader [spatial] uniforms: from, albedo_tex, emission_tex, normal_tex, albedo_color, emission_tint, emission_energy, mapping_mode, tile_size, uv_offset
shaders/ps1_post.gdshader [canvas_item] uniforms: is, screen_tex, pixel_height, color_levels, dither_strength, scanlines, fxaa_strength, sharpen, bloom_strength, bloom_threshold
shaders/ps1_skyline.gdshader [spatial] uniforms: atlas, tint, brightness, albedo_k, self_glow, haze_color, haze_amount, haze_height, ground_y
shaders/sky_night_cairo.gdshader [sky] uniforms: zenith_color, mid_color, horizon_color, glow_color, glow_strength, moon_dir, moon_color, moon_size, star_density, star_brightness
shaders/sky_station.gdshader [sky] uniforms: zenith_color, mid_color, horizon_color, city_color, moon_dir, moon_brightness, star_brightness, cloud_cover, sky_energy
shaders/vehicle/backdrop.gdshader [spatial] uniforms: rock, haze, depth_mix, fog_amount, snow
shaders/vehicle/common.gdshaderinc [?] uniforms: wetness, rain_amt, night
shaders/vehicle/facade.gdshader [spatial] uniforms: size, wall, seed
shaders/vehicle/foliage.gdshader [spatial] uniforms: base_color, sway
shaders/vehicle/post.gdshader [canvas_item] uniforms: screen_tex, speed_blur, sun_uv, shafts, shaft_color, lens_rain, night_amt, high_quality
shaders/vehicle/road.gdshader [spatial] uniforms: 
shaders/vehicle/sky.gdshader [sky] uniforms: top_color, horizon_color, sun_color, sun_dir, cloud_cover, night_amt, flash, cloud_offset
shaders/vehicle/terrain.gdshader [spatial] uniforms: tex_fine, tex_cell, nrm_fine, nrm_cell
shaders/vehicle/tunnel.gdshader [spatial] uniforms: arch_len
shaders/vehicle/water.gdshader [spatial] uniforms: 
shaders/vehicle/windows_overlay.gdshader [spatial] uniforms: 

## OTHER FILES (assets, tools, data) (307)
./ (11): .gitattributes, .gitignore, eos_api_dump.txt, eos_config.cfg, eos_config.cfg.example, icon.svg, last_stop_audit_20261212_162414.zip, last_stop_scan.py, opencode.json, phone_selfie_phase3.patch, player_movement_phase1.patch
assets/audio/music/ (1): .gdkeep
assets/audio/sfx/ (1): .gdkeep
assets/fonts/ (1): .gdkeep
assets/models/ (3): phone.glb, phone_0.png, phone_1.png
assets/models/enemies/ (9): .gdkeep, enemy1.glb, enemy1_0.png, enemy1_1.png, enemy1_2.png, enemy2.glb, enemy2_0.png, enemy2_1.png, enemy2_2.png
assets/models/environment/ (5): .gdkeep, MasaraBuilding.glb, MasaraBuilding_0.png, MasaraBuilding_1.png, MasaraBuilding_2.png
assets/models/environment/buildings/ (8): building_01.glb, building_01_normal.png, building_01_texture_0.png, building_01_texture_0_metallic_roughness.png, building_02.glb, building_02_0.png, building_02_1.png, building_02_2.png
assets/models/environment/maasra/ (12): car_sedan.glb, car_sedan_0.png, car_sedan_1.png, car_sedan_2.png, microbus.glb, microbus_0.png, microbus_1.png, microbus_2.png, tuktuk.glb, tuktuk_0.jpg, tuktuk_1.png, tuktuk_2.png
assets/models/highway/ (12): building_01.glb, building_01_normal.png, building_01_texture_0.png, building_01_texture_0_metallic_roughness.png, building_02.glb, building_02_0.png, building_02_1.png, building_02_2.png, car_sedan.glb, car_sedan_0.png, car_sedan_1.png, car_sedan_2.png
assets/models/metro/ (66): bench.glb, bench_Chair.png, column.glb, column_ConcreteBare.png, column_tile_tile.jpg, light_fixture.glb, light_fixture_light.png, metro_map.glb, metro_map_metro_map.png, poster_wall.glb, poster_wall_Posters.png, st_entrance.glb, st_entrance_ConcreteBare.png, st_entrance_Door_01.jpg, st_entrance_TactilePaving.png ...+51
assets/models/player/ (12): islam_rigged.glb, islam_rigged_0.png, islam_rigged_1.png, islam_rigged_2.png, seif_rigged.glb, seif_rigged_0.png, seif_rigged_1.png, seif_rigged_2.png, yousef_rigged.glb, yousef_rigged_0.png, yousef_rigged_1.png, yousef_rigged_2.png
assets/models/props/ (3): .gdkeep, backpack.glb, backpack_0.png
assets/textures/ (3): .gdkeep, backpack.png, islam_smile.png
assets/textures/decals/ (13): dirt_streak_a.png, dirt_streak_b.png, dirt_streak_c.png, graffiti_buff.png, graffiti_stencil.png, graffiti_tag.png, patch_a.png, patch_b.png, stain_a.png, stain_b.png, stain_c.png, wear_a.png, wear_b.png
assets/textures/env/ (8): bag_cloth.png, chair_blue.png, kiosk_awning.png, kiosk_body.png, kiosk_front.png, kiosk_sign.png, pillar_paint.png, pipe_rust.png
assets/textures/exterior/ (29): barrel_a.png, barrel_b.png, barrier_conc.png, barrier_rw.png, barrier_yb.png, bench.png, bush_planter.png, crate.png, crate_stack.png, curb.png, fence.png, kiosk.png, lamp.png, minaret_a.png, minaret_b.png ...+14
assets/textures/metro/ (2): Door.png, tile_tile.jpg
assets/textures/posters/ (4): poster_01.png, poster_02.png, poster_03.png, poster_04.png
assets/ui/ (2): .gdkeep, menu_bg.png
assets/ui/hud/ (27): bar_fill.png, bar_trail.png, bar_under.png, btn_circle.png, btn_circle_pressed.png, coin.png, dot_brute.png, dot_enemy.png, dot_player.png, dpad_btn.png, dpad_btn_pressed.png, enemy_bar_fill.png, enemy_bar_under.png, frame_portrait.png, icon_arrow_down.png ...+12
assets/ui/portraits/ (3): portrait_islam.png, portrait_seif.png, portrait_yousef.png
docs/ (1): concept_art.png
probe_out/ (2): scene_dump.json, summary.txt
probe_out/shots/ (10): 01_ov_top.png, 02_ov_front.png, 03_ov_back.png, 04_ov_left.png, 05_ov_right.png, 06_ov_corner_a.png, 07_ov_corner_b.png, 08_ov_corner_c.png, 09_ov_corner_d.png, index.txt
probe_out/shots/01_player_eye/ (8): 01_eye_000.jpg, 02_eye_045.jpg, 03_eye_090.jpg, 04_eye_135.jpg, 05_eye_180.jpg, 06_eye_225.jpg, 07_eye_270.jpg, 08_eye_315.jpg
probe_out/shots/02_player_third/ (4): 01_third_000.jpg, 02_third_090.jpg, 03_third_180.jpg, 04_third_270.jpg
probe_out/shots/03_station_wide/ (6): 01_wide_030.jpg, 02_wide_090.jpg, 03_wide_150.jpg, 04_wide_210.jpg, 05_wide_270.jpg, 06_wide_330.jpg
probe_out/shots/04_station_mid/ (6): 01_mid_000.jpg, 02_mid_060.jpg, 03_mid_120.jpg, 04_mid_180.jpg, 05_mid_240.jpg, 06_mid_300.jpg
probe_out/shots/05_closeup/ (4): 01_close_045.jpg, 02_close_135.jpg, 03_close_225.jpg, 04_close_315.jpg
probe_out/shots/06_top_ortho/ (4): 01_top_full.jpg, 02_top_roofless.jpg, 03_top_roofless_zoom30.jpg, 04_top_roofless_zoom14.jpg
probe_out/shots/07_side_section/ (4): 01_side_east_cut.jpg, 02_side_west_cut.jpg, 03_side_south_cut.jpg, 04_side_north_cut.jpg
probe_out/shots/08_high_angle/ (3): 01_high_0.jpg, 02_high_1.jpg, 03_high_2.jpg
resources/ (1): .gdkeep
scenes/enemies/ (1): .gdkeep
scenes/props/ (1): .gdkeep
scenes/ui/ (1): .gdkeep
scripts/enemies/ (1): .gdkeep
scripts/systems/ (1): .gdkeep
scripts/ui/ (1): .gdkeep
tools/models/ (1): make_backpack.py
tools/rigging/ (12): anim.py, cutarm.py, export.py, islam_static.glb, islam_static_0.png, islam_static_1.png, islam_static_2.png, load.py, make_enemy_rigs.py, make_hero_rigs.py, preview2.py, rig.py

## DOCS (read on demand)
AGENTS.md (38L): آخر محطة (Last Stop) — Agent Operating Brief / Language & tone / Hard constraints / Operating loop (every task) / Definition of done / Design decisions / Debug mode (he pasted an error) / Credits low
README.md (22L): آخر محطة (Last Station) — Godot 4 / الكنترول / الأنيميشن / الهيكل / ملاحظات التشغيل
docs/GIT_SETUP.md (24L): Repo setup — metro-clash / First time on a new machine / What lives where / Rules
docs/PROJECT_STATE.md (16L): PROJECT_STATE (2026-12-12) / Status: RING ROAD drive mode ported + profiled (q0 ≈ 30 fps on Intel UHD; main level ≈ 11 fps)
docs/PROTOTYPE_AUDIT.md (169L): PROTOTYPE AUDIT — آخر محطة / 1) الخلاصة / 2) تصنيف الحالة / 3) جدول الميكانيكس / 4) أخطاء وديون تقنية — بالترتيب / 5) تعريف "البروتوتايب خلصان" / 6) خطة المراحل (كل مرحلة M) / 7) Animation clips: الموجود والمطلوب
docs/RING_ROAD.md (58L): Ring Road — driving / chase mode (phase 1) / Controls / Files / Rules kept / Performance (measured on Islam's laptop: Intel UHD, 1280×720, Forward+) / Next phases
docs/game_idea.md (6L): آخر محطة — Game Idea
tools/rigging/README.md (5L): 

## ADDONS: gd-eos, godot_wry
