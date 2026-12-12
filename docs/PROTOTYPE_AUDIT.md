# PROTOTYPE AUDIT — آخر محطة

**Date:** 2026-12-07 · **Type:** read-only audit (no code changed) · **Validator:** CLEAN — 35 files, 0 errors, 0 warnings.
**Scope:** player, enemies/AI, hitbox/hurtbox, camera, HUD, autoloads, input, level/gameplay systems, assets, animation contract.
**Runtime:** لم أشغّل Godot binary (غير متاح/مش مطلوب)؛ الفحص static + قراءة فعلية للكود والمشاهد.

## 1) الخلاصة

- أقوى جزء هو **اللاعب**: حركة/جري/قفز/coyote/jump buffer، 3-hit chain، ركلة، block، dodge، grab/throw prop، hang، vault.
- طبقة الأعداء **شغالة كأساس**: FSM + attack tokens + telegraph + block/dodge reaction + knockdown/getup + VFX.
- الـ HUD和生产ية كويسة، لكنها متوصلة في `metro_station.tscn` فقط.
- المشهد الكامل `maasra_level.tscn` موجود (Surface + Underground + Checkpoint + ExitPlaza) لكنه **مش main scene**.
- الفاضي كبير: **صوت صفر، بوس صفر، ثالث عدو، مسك/رمي أعداء، knockdown للاعب، pickups، pause/game over، lock-on**.
- `project_validate` على المشروع كله: **0 ERR / 0 WARN**.

## 2) تصنيف الحالة

### شغال فعلاً
- `player.gd`: movement، jump/coyote/buffer، combo/kick، block، dodge، prop grab/throw، hang، vault.
- `enemy_base.gd` + `enemy1.gd` + `enemy2.gd`: chase/circle/attack/recover/hurt/down/getup/block/special، tokens، telegraph، super armor، retreat.
- `attack_tokens.gd`: max 2 attackers.
- `hud.gd` + `hud.tscn`: portrait/health trail، coins، minimap dots، combo counter/rating/timer، enemy bars، telegraph warning، wave banner، touch buttons.
- `arena_director.gd`: waves، spawn points، max alive، coins on kill.
- `checkpoint.gd`, `fall_guard.gd`, `prop.gd` (backpack), `pipe.gd`, `vault_trigger.gd`.
- PS1 shaders: `ps1_lit`, `ps1_post`, `sky_night_cairo`.

### شبه شغال
- كومبو/input buffer: شغال داخل ATTACK فقط، مش global 0.2s، ومفيش cancel للـ dodge/block.
- Hit feedback: enemy flash/sparks/shake/dissolve شغال؛ player مالوش flash/particles/SFX.
- Hit-stop: global time-scale 0.05، مدة واحدة 0.06 لكل الضربات؛ بيتفعّل على ضرب اللاعب وعلى enemy knockdown/death، مش على إصابة اللاعب.
- Camera: SpringArm آمن ضد الحيطة، لكن 4.0m بدل 5.5، مفيش auto-recenter ولا combat pullback ولا lock-on.
- ArenaDirector: waves شغالة، لكن مفيش قفل مخارج/حدود ساحة ولا ربط بـ exit unlock.
- Checkpoints: شغالة تحت الأرض، السطح فيه واحد في `maasra_level` فقط.

### مكتوب/موجود بس مش متوصل
- `maasra_level.tscn` مش main؛ `project.godot:18` بيحمّل `maasra_station.tscn` (سطح فقط: Player + Backpack + بيئة، بدون HUD/أعداء/Arena/Checkpoint).
- `pause` action موجود في `project.godot:136` لكن مفيش handler/menu.
- `interact` action موجود في `project.godot:131` لكن مفيش استخدام في أي script.
- `next_level_path` في `metro_station.gd` و`plaza_trigger.gd` فاضي افتراضيًا؛ مفيش انتقال مستوى فعلي.
- `exit_plaza.tscn` موجود كـ scene، و`maasra_level.gd::_build_exit_plaza()` بيبني plaza تاني في نفس الإحداثيات تقريبًا (-344 / z≈20.3) — تكرار/زحف محتمل.
- `MetroTrain`/ NavRegion بتتبني runtime من `metro_station.gd`؛ مفيش navmesh على السطح لو هتحط أعداء هناك.

### ناقص
- Audio كامل: `assets/audio/sfx` و`music` فيهم `.gdkeep` فقط، ومفيش أي `AudioStreamPlayer` أو bus في الكود.
- Boss: مفيش script/scene/HP bar/phase 2.
- ثالث نوع عدو: الموجود 2 rig فقط + variants إحصائية (thug/runner/bruiser/brute).
- مسك/رمي أعداء (clinch/throw)، وplayer knockdown/getup/grabbed.
- أسلحة/بروبس (كرسي/صندوق/ماسورة) + break، وصوت/feedback للضرب.
- Pickups: عملات/health objects؛ العملات بتتضاف مباشرة من kills.
- Lives / game over / continue / pause menu / settings.
- Lock-on أو soft target switching.
- Save/checkpoint persistence (الحالة in-memory فقط).

## 3) جدول الميكانيكس

| الميكانيك | الحالة | أهمية البروتوتايب | الحجم | ملاحظات |
|---|---|---|---|---|
| حركة أساسية: مشي/جري/قفز/coyote/jump buffer | موجود | Must | S | `player.gd:14-22, 191-227`؛ run 7.5 بدل 7.0 في الديزاين. |
| كومبو 3 ضربات وتسلسل | ضعيف | Must | S | `COMBO` 3 steps لكن punch1/punch2/kick فقط؛ السلسلة عند 40% من recovery؛ مفيش cancel لـ dodge/block. |
| Input buffer | ضعيف | Must | S | buffer للـ punch/kick داخل ATTACK فقط (`player.gd:446-470`)؛ jump buffer 0.12؛ مفيش 0.2s global queue لـ dodge/grab/block. |
| Hit-stop | ضعيف | Must | S | `GameState.hit_stop` بيحط `Engine.time_scale=0.05`؛ مدة واحدة 0.06؛ مش متفعّل على إصابة اللاعب. |
| Knockback / knockdown / getup | ضعيف | Must | M | العدو عنده knockback/knockdown/getup invuln؛ اللاعب عنده HURT فقط ومفيش down/getup. |
| Hit feedback: flash/sparks/shake | ضعيف | Must | M | `enemy_vfx.gd` كويس للأعداء؛ اللاعب مالوش flash/particles/SFX؛ الكاميرا shake جاي من enemy VFX. |
| Block / guard | موجود | Must | S | لاعب: 80% reduction frontal؛ عدو: 70%؛ مفيش guard break/blockstun/feedback صوتي. |
| Dodge / roll | موجود | Must | S | 0.35s / 9m/s / i-frames 0.4 / cooldown 0.85؛ شغال من MOVE/BLOCK؛ مفيش afterimage/SFX. |
| جري/قفز/vault/تعليق | موجود | Should | M | vault zones + pipes في metro؛ hang pendulum شغال؛ مفيش stamina/تكلفة. |
| مسك ورمي بروبس | ضعيف | Must | M | backpack فقط؛ throw_damage 10 بدل 20؛ مفيش pickup prompt/weapon swing. |
| مسك ورمي أعداء | ناقص | Should | L | مفيش clinch/throw enemy؛ اللاعب بياخد hits كـ HURT فقط. |
| أسلحة وبروبس | ناقص | Must | L | مفيش كرسي/صندوق/ماسورة/break؛ طبقة Jackie-Chan الأساسية مش موجودة. |
| أنواع أعداء | ضعيف | Must | M | 2 rigs + stat variants؛ مفيش knife/shooter/ranged. |
| Enemy AI | موجود | Must | S | chase/circle/token/defend/retreat/telegraph/lead؛ مفيش patrol/ranged/flank coordination. |
| Attack tokens | موجود | Must | S | max 2 (`attack_tokens.gd:3`)؛ specials ممكن تتخطى token؛ مفيش debug view. |
| Boss phases | ناقص | Must | L | مفيش BossBase/scene، مفيش HP bar، مفيش phase 2 at 50%. |
| Health/lives/checkpoints | ضعيف | Must | M | HP + checkpoint شغالين؛ مفيش lives/game over/health pickups؛ الموت respawn أو reload. |
| Coins/pickups | ضعيف | Should | M | coins من kills/combo؛ مفيش coin/health objects؛ العداد ملهوش spend. |
| كاميرا آمنة | ضعيف | Must | M | SpringArm mask world + excluded player؛ 4.0m؛ مفيش recenter/pullback/lock-on. |
| Lock-on / targeting | ضعيف | Should | M | aim assist 3m + cone فقط؛ مفيش target switch/lock. |
| HUD | موجود | Must | S | HUD غني في metro؛ مش موجود في main scene؛ ناقص boss bar/lives/pause. |
| صوت وjuice | ناقص | Must | M | صفر audio؛ VFX فقط؛ مفيش punch/kick/hit/block/coin/telegraph sounds. |
| موت / respawn / game over | ضعيف | Must | M | respawn عند checkpoint + revive؛ مفيش lives/continue/game over screen؛ reload fallback. |
| Pause / menu | ناقص | Must | S | `pause` action موجود، مفيش handler أو menu. |
| إحساس الحركة / root motion | ضعيف | Should | S | accel 35، anim speed scale؛ مفيش root motion؛ walk/run binary blend، احتمال foot slide. |
| Encounter flow | ضعيف | Must | M | ArenaDirector 4 waves افتراضي، max 4 alive؛ مفيش قفل مخارج/trigger boundary. |
| Level flow/transition | ضعيف | Must | M | maasra_level موجود لكنه مش main؛ exit path فاضي؛ مفيش انتقال فعلي. |
| Save/checkpoint persistence | ناقص | Nice | S | in-memory فقط؛ مفيش `user://` save. |
| Mobile/touch | موجود | Nice | S | touch buttons مربوطة بـ Input actions؛ force_touch_ui. |
| PS1 identity/performance | موجود | Should | S | post shader/fog/nearest/vertex snap؛ مفيش 3D scale؛ builder ضخم runtime. |

## 4) أخطاء وديون تقنية — بالترتيب

**P0 — قبل أي محتوى جديد**
1. **Main scene/flow غلط:** `project.godot:18` بيحمّل `maasra_station.tscn` (سطح فقط)؛ الـ loop الحقيقي في `maasra_level.tscn`. لازم قرار وربط: إما main = `maasra_level` أو إضافة HUD/Arena/Checkpoint للـ surface. (S)
2. **مفيش audio subsystem:** مفيش bus/AudioStreamPlayer/SFX hooks؛ كل impact صامت. (M)
3. **مفيش pause/game over:** `pause` action مش متقرأ؛ الموت بيعمل respawn/reload فقط. (S/M)
4. **Player hit feedback ناقص:** إصابة اللاعب مالهاش flash/particles/SFX/hit-stop؛ الكاميرا shake متأخرة عن الـ enemy signal. (M)
5. **Global buffer/cancel rules مش موجودة:** الـ buffer محصور في ATTACK؛ مفيش dodge-cancel/block-cancel/guard-break. (S)

**P1 — قبل لعب الـ 5–10 دقايق**
6. **Player لا يملك knockdown/getup/grabbed:** أي ضربة قوية = HURT ثابت؛ مش مناسب لبوس/بيهيمي. (M)
7. **Enemy grab/throw غائب:** مفيش clinch أو رمي عدو، وده جزء أساسي من الجينر. (L)
8. **ArenaDirector لا يقفل المخارج/الساحة:** waves بتشتغل لكن مفيش encounter boundary/exit unlock. (M)
9. **Checkpoints/exit غير مكتملين على السطح:** checkpoint واحد + next_level_path فاضي؛ مفيش game completion. (S)
10. **Player hitbox واحد لكل الضربات:** box ثابت 1.2×1.4×1.1؛ kick مش أطول من punch؛ مفيش AttackData resource. (S/M)
11. **Collision masks غير متماثلة:** player body mask=1 (world فقط)، enemy mask=3 (world+player)؛ التصادم بينهم معتمد على mask العدو، وprop/pickup layer 4. (S)
12. **Tuning drift عن `references/game_design.md`:** run/damage/dodge/hit-stop أرقام مختلفة؛ لازم source of truth واحد. (S)
13. **تكرار ExitPlaza:** scene + procedural builder في نفس المكان تقريبًا؛ احتمال z-fighting/collision مكرر. (S)
14. **@tool builder ضخم:** `maasra_station.gd` 2358 سطر يبني geometry/materials runtime؛ مخاطرة أداء/editor rebuild. (M)
15. **مفيش save persistence:** checkpoint/coins in-memory؛ لو اللعبة اتقفلت يروح. (S)
16. **مفيش navmesh على السطح:** لو هتحط أعداء في `maasra_station`، `_steer` هيحتاج NavigationRegion. (M)

## 5) تعريف "البروتوتايب خلصان"

- ليفل grey-box واحد 40–70م: دخول → 3 waves → checkpoint → بوس → خروج، من غير load scenes.
- 3 أنواع أعداء + بوس بمرحلتين (50% phase 2)، كل strong attack عليه telegraph ≥0.5s.
- كل أفعال اللاعب شغالة: مشي/جري/قفز/vault/hang، 3-hit combo + finisher، kick، block، dodge، grab/throw prop.
- مسك/رمي عدو واحد على الأقل (أو قرار موثق إنه Should) + player knockdown/getup.
- feedback كامل: hit-stop متدرج، flash، sparks، camera shake، SFX punch/kick/hit/block/coin، وblockstun.
- HUD: HP/coins/combo/enemy bars + boss bar + pause + game over/retry.
- كاميرا ما بتدخلش في الحيطة، وقراءة القتال واضحة مع 4 أعداء.
- 5–10 دقايق لعب متواصل، 0 ERR، 60fps target، ومن غير crash.

## 6) خطة المراحل (كل مرحلة M)

| المرحلة | الهدف | معيار الخروج |
|---|---|---|
| **Phase 1** | **Playable loop wiring:** قرار main scene، HUD + Arena + Checkpoints + Exit في نفس المسار، player start/fall guard. | F5 يفتح ليفل فيه HUD وأعداء وwaves وcheckpoint وخروج؛ الموت يرجع checkpoint. |
| Phase 2 | Combat contract & feel: AttackData، hitboxes لكل ضربة، 0.2s buffer queue، cancel windows، hit-stop tiers، blockstun، player hurt flash + knockdown/getup. | 3-hit combo + kick + block + dodge + دمج prop يحسّوا consistent؛ إصابة اللاعب ليها feedback. |
| Phase 3 | Enemy roster & boss: ثالث عدو (knife runner)، BossBase بمرحلتين، boss HP bar، token debug، encounter lock/unlock. | 3 أنواع + بوس يشتغلوا في نفس الليفل مع 2 attackers max. |
| Phase 4 | Environment/props/pickups: كرسي/صندوق/ماسورة، pickup prompt، throw damage، break after 2، coin/health pickups، Jackie-Chan gag واحد. | 3 بروبس قابلة للاستخدام + pickup + gag واحد شغال. |
| Phase 5 | Audio & UI polish: audio autoload/buses، SFX/music placeholders، pause، game over/continue، boss bar، volume settings. | كل action مسموعة، pause/game over شغالين، مفيش صمت في القتال. |
| Phase 6 | Grey-box level + tuning: 40–70م Maasra loop، 3 encounters + boss، secret، checkpoint، camera/perf/playtest. | معايير "البروتوتايب خلصان" كلها تتحقق في جلسة واحدة. |

**نبدأ بـ Phase 1 فورًا** — لأن باقي المراحل بدون main loop صح = شغل على الرمل.

## 7) Animation clips: الموجود والمطلوب

**موجود فعلاً في الـ GLBs:**
- Player: `idle, walk, run, punch1, punch2, kick, jump, fall, hit, death, block, dodge, grab, throw, hang, vault`.
- Enemy1: `idle, walk, run, attack1, attack2, flip_kick, slide_kick, cartwheel, handstand_kick, taunt, hit, knockdown, block, death, getup`.
- Enemy2: `idle, walk, run, charge, attack1, attack2, charge_windup, charge_stun, taunt, hit, knockdown, block, death, getup`.

**ناقص/مطلوب (أسماء العقد اللي الكود هيتوقعها):**
- Player: `air_kick` (الكود بيطلبه اختياريًا ويرجع لـ kick)، `punch3` (finisher)، `hurt_heavy`، `knockdown`، `getup`، `grabbed`، `thrown`، `weapon_swing`، `pickup`، `victory`.
- Player لو هنمسك أعداء: `grab_enemy`, `throw_enemy`.
- ثالث عدو (لو rig جديد): `idle, walk, run, attack1, attack2, hit, knockdown, block, death, getup` (+ `shoot`/`reload` لو shooter).
- Boss: `boss_idle, boss_walk, boss_attack1, boss_attack2, boss_special, boss_phase2_roar, boss_stagger, boss_death` (يمكن إعادة استخدام enemy2 في الأساس).
- Props: مفيش clips مطلوبة؛ يكفي `break`/particles/SFX.

## 8) قرارات حسمتها

- الـ prototype scene = `maasra_level.tscn` (Surface + Underground + Exit) مش `maasra_station.tscn`؛ Phase 1 يظبط الـ main.
- الكاميرا تفضل free-camera + soft target على الضربة، بدون hard lock-on في البروتوتايب.
- ثالث عدو = knife runner على rig enemy1 (سرعة/مدى قصير)؛ shooter يتأجل لما بعد البروتوتايب.
- البوس = `BossBase extends EnemyBase`، rig enemy2، phase 2 عند 50%، signature charge/slam.
- Attack tokens تفضل 2 في البروتوتايب (3 في ليفلات متأخرة).
- مسك/رمي الأعداء = Should في البروتوتايب، Must قبل content lock؛ البروبس = Must.
- Hit-stop tiers: 0.04 light / 0.07 heavy / 0.10 finisher أو boss، مع cooldown ومنع stacking.
- الأرقام النهائية من `references/game_design.md`؛ أي رقم في الكود يتراجع ليه في Phase 2/6.
- الصوت placeholder generated WAV (retro) + buses SFX/Music؛ مفيش licensed assets.
- pause/game over = overlay بسيط (Resume/Restart/Quit) وليس menu كامل.
- root motion off؛ الحركة velocity-driven مع anim speed sync.
- ليفل واحد Maasra grey-box 40–70م هو نطاق البروتوتايب؛ مفيش عالم/قصة جديدة قبل ما يخلص.

## 9) تحقق

- `project_validate` على المشروع كله: **CLEAN — 35 files, 0 errors, 0 warnings**.
- تم التأكد من أسماء clips الفعلية بقراءة GLB JSON (player/enemy1/enemy2).
- لم يتم تشغيل اللعبة (لا يوجد Godot binary run في هذه الجلسة)؛ أي حكم على الإحساس النهائي يحتاج playtest واحد بعد Phase 1.
