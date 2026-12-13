# MODEL AUDIT — إيه اللي متولّد بالكود في كل مشهد

_تاريخ: 2026-12-13 · قراءة فقط للكود (مفيش تعديل)_

## الخلاصة
- المشاهد الحقيقية **6**: `maasra_level` (السطح + التحت + البلازا) · `maasra_station` · `metro_station` · `exit_plaza` · `ring_road` · `hud/ui`.
- الشارع والحارة **مش GLB**: 244 MeshInstance (Box/Cylinder/Sphere/Plane/Quad) + 40 Label3D متولّدين من `maasra_station.gd` (2911 سطر) و `maasra_level.gd`.
- اللي **GLB بالفعل**: اللاعبين الثلاثة، العدوين، التليفون، الشنطة، 13 موديل مترو (تحت الأرض)، عربيات الشارع (سيدان/ميكروباص/توك توك)، مبنى المحطة `MasaraBuilding.glb`.
- 3 عناصر عندها هوك GLB جاهز في الكود (`bench`, `trash_can`, المبنى) — الباقي كله مبني بالكود ومحتاج هوك لما موديلاته تجهز.

## 1) `scenes/levels/maasra_station.tscn` — سطح المعصرة (الأكبر)

### محفوظ جوه المشهد (مولّد بـ @tool وبعدين اتحفظ)
| المجموعة | العدد | إيه ده |
|---|---|---|
| `Props/Sign` | 9 | لوحة المحطة: صندوق 3.4×1.0 + 3 اسطوانات (اللوجو) + 2 Label3D (المعصرة / El Maasra) |
| `Props/Palm` | 10 | نخلة: اسطوانة جذع 6 أضلاع + 9 سعفات صناديق (20 node لكل نخلة) |
| `Props/Tree` | 4 | شجرة: جذع اسطوانة + 5 كور SphereMesh ورق |
| `Props/LampPost` | 11 | عامود شارع 7.5م + ذراع 1.7م + كشاف + Glow quad + OmniLight |
| `Props/Kiosk` | 1 | كشك: صندوق 3.4×2.6×2.2 + شباك إضاءة + Label3D + مظلة |
| `Props/LedBoard` | 2 | لوحة LED: صندوق + Label3D أحمر |
| `Props/Crate` | 1 | صندوق خشب (BoxMesh + noise texture) |
| `Props/Bench` | 21 | **GLB** `metro/bench.glb` |
| `Props/Bin` | 12 | **GLB** `metro/trash_can.glb` |
| `Props/Vehicle*` | 30 | **GLB** sedan 14 / microbus 9 / tuktuk 7 |
| `Props/StationBuilding` | 1 | **GLB** `environment/MasaraBuilding.glb` |
| `Label3D` | 41 | كل النصوص العربية (لافتات/شوبات/كشك) — نص 3D مش texture |
| `StaticBody3D` + shape | 65 | كوليزرات صناديق غير مرئية |
| `OmniLight3D` | 5 | إضاءة |

### متولّد كل مرة (قسم `Generated`، بيتبني في `build()`)
| Section | الدالة | إيه اللي بيتولد |
|---|---|---|
| `Environment` | `_build_environment` | Sky shader + Fog + Glow + SSAO + exposure |
| `Ground_Tracks` | `_build_ground_and_tracks` | أرض plane 950×700 بـ noise texture + 2 سكة (sleepers ~380/سكة MultiMesh + قضبان + صدّادات + ballast) + كوليزر أرض |
| `Platforms` | `_build_platforms` | رصيفين 250م (حجر مربعات + بلاط + شريط أصفر) + سور حماية (~1130 بار) + حوائط + 7 بوسترات ملونة صناديق |
| `Catenary` | `_build_catenary` | أعمدة + أسلاك كهرباء علوية |
| `StationBuilding_Code` | `_build_station_building` | ~60 صندوق (واجهة المحطة: شبابيك/أبواب/لافتة/مظلة) — **يستبدلها GLB لو `use_glb_building`** |
| `Canopies_Footbridge` | `_build_canopies_and_props` | 5 مظلات (سقف + أعمدة) + ~20 لمبة نيون + كوبري مشاة (بلكونة + 4 أعمدة + درابزين) + 2 سلم 36 درجة |
| `Street` | `_build_street` | أسفلت 640م + أرصفة + 11 عامود + 6 محلات (صندوق + Label3D) + 6 نخل |
| `Traffic_Code` | `_build_traffic` | 30 عربية GLB بتلف |
| `NightLife` | `_build_night_life` | ~280 لمبة متوهجة (MultiMesh) + 2 LED board |
| `Skyline_Code` | `_build_skyline` | 18 صف مبانٍ = مئات البلوكات (Box + atlas متولّد) |
| `Mosques` | `_build_mosques` | 2 جامع: صندوق + SphereMesh نصف كورة + 2 مأذنة (اسطوانات + Torus هلال + Glow) |
| `Dust` | `_build_dust` | GPUParticles3D (تراب) |
| `Decals` | `EnvDecals.scatter_maasra` | ديكالز متوزعة بالكود |
| `PostFX_Runtime` | `_build_post` | PostFX |

## 2) `scenes/levels/metro_station.tscn` — محطة تحت الأرض
- **موديلات GLB فقط**: `st_entrance`, `st_mod_a/b/c`, `stairs_up`, `train_car`×2, `column`×5, `light_fixture`×18, `ticket_gate`×7, `ticket_machine`×2, `vending_machine`×2, `metro_map`×4, `poster_wall`×4, `bench`×4, `trash_can`×4.
- بالكود: `Structure/ServiceBlock` + `ServiceDoor N/S` + `CapEnd` (Box/Quad) · 12 Label3D لافتات · 18 OmniLight · HUD.
- `scripts/systems/metro_line.gd` يبني بالكود: خندق/نفق (ArrayMesh + SurfaceTool) + القطار (MultiMesh) + الأسلاك واللمبات — **ده مش مودل، ده مسار حركة**.

## 3) `scenes/levels/exit_plaza.tscn` — بلازا الخروج
- **Billboards 2D** (`Sprite3D` مش موديلات): 5 شجر · 4 كشاف · كشك · 2 مقعد · 2 زبالة · 2 حوض · 2 حوض بشجر · 3 حواجز · 2 كراتين · 2 برميل · لافتة · سور · 2 مأذنة · قمر = 30 سبريت بتكستشر `assets/textures/exterior/*.png`.
- بالكود: أسفلت/أرصفة/حوائط صناديق + 9 بوسترات + مبنى `building_01`×4 + `building_02`×3 (GLB).
- ⚠️ `maasra_level.gd::_build_exit_plaza` بيبني بلازا **تانية** بصناديق وقت التشغيل — يعني فوق بعض (تشييك مطلوب، مش خطر).

## 4) `scenes/levels/ring_road.tscn` — الطريق الدائري (درايف)
- **100% كود**: `scripts/vehicle/road_world.gd` يبني chunks: أسفلت، تراب، أشجار، مدينة (أبراج)، أنفاق، كباري، لوحات، عامود نور، سور، بحر/أفق، عربيات ترافيك. مفيش أي GLB في المشهد.
- مش هدف للمودلينج دلوقتي — ده ميني جيم مستقبلًا.

## 5) مشاهد مساعدة
| المشهد | الحالة |
|---|---|
| `player/player|seif|yousef` | GLB رِج + كوليزر يدوي + كاميرا (الكود بيعمل الكاميرا والحركة) |
| `enemies/enemy1|enemy2` | GLB + كوليزر (الـ VFX بالكود: `enemy_vfx.gd`) |
| `props/backpack`, `player/phone` | GLB |
| `ui/hud`, `lobby`, `main_menu` | كود + تكستشرات PNG في `assets/ui` |
| `test_station`, `test_arena` | مشاهد تجارب بصناديق — تتحذف أو تتساب |

## 6) متولّد بالكود ومش محتاج مودل (سيبه)
- Particles: تراب/ بخار/ عث/ مطر/ برق (`ambient_fx`, `weather_fx`, `scene_gfx`, `enemy_vfx`).
- Glow quads + light pools + halos (`gfx.gd::_glow_quad`) — دي إضاءة مش مجسمات.
- Decals (`EnvDecals`) وديكالز الطين/الجرافيتي.
- الأسلاك، القضبان، sleepers، درابزين السور — رخيصة ومتكررة، الأفضل تفضل procedural.
- الـ PostFX والـ dithering والـ shaders.

## 7) تكستشرات بتتولد بالكود (`maasra_station.gd`)
`_tex_noise` · `_tex_blocks` · `_tex_grille` · `_tex_checker` · `_tex_facade` · `_tex_wall_band` · `_tex_train_windows` · `_tex_glow` · `_egy_atlas` (أطلس 2048 للعمارة).
يعني كل حاجة تراب/شقة/حجر/زجاج **مش** تكستشرات حقيقية — دي noise بـ seed. لو عايز لوك PS1 يدوي، دي أهم حاجة تتغير بعد الموديلات.

## 8) ديون لاحظتها
1. `Props` محفوظ من آخر تشغيل tool — أي تغيير في `LAYOUT_VERSION` يمسحه ويعيد بناءه.
2. بلازتين فوق بعض (بند 3).
3. 41 Label3D نص بدل لافتات متكستشرة — بتقفل شكل المحطة.
4. `scripts/environment/maasra_platforming.gd` غير مستخدم (dead code).
5. `maasra_station.gd` = 2911 سطر في ملف واحد؛ أي مودلينج جديد لازم يتحط كهوك صغير جواه.

_قائمة المودلينج العملية في `docs/MODELING_TODO.md`._
