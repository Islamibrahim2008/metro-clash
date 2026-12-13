# MODELING TODO — قائمة المودلينج (إسلام يعملها)

## حالة الربط (2026-12-13)
- **مربوط وشغال**: sign_maasra (9) · palm (16) · tree (4) · lamppost (11) · globe_lamp (24) · kiosk_small (كشك السطح) — عن طريق _env_model() + ENV_DIR في maasra_station.gd، والـ Props اتعاد بناؤه (LAYOUT_VERSION=4).
- **ناقص ملف**: crate · shop_front · fence_panel → الكود بيرجع للشكل القديم لوحده.
- **اتعمل**: تكستشرات حيطة الرصيف دخلت assets/textures/platform_wall/ ومربوطة بـ UV صح (tile 4.2م) + normal map.
- **اتصلح**: مقاسات lamppost/globe_lamp/kiosk/sign/palm/tree بقت uniform من ارتفاع حقيقي، والإضاءة بتتحسب من bbox الموديل.
- **لسه صناديق**: كشك maasra_dressing · الكراسي · الشنطة · البايب.

قواعد التصدير لكل ملف: Blender → GLB · 1 وحدة = 1 متر · الـ origin في **قاعدة** المجسم في النص (0,0,0) · الوجه الأمامي **+Z** · Apply Transform/Scale · من غير أرماتشر (إلا لو مكتوب) · PS1: ≤400 مثلث للبروب العادي، UV واحد، تكستشر 256 أو 512، بدون normal map.
المسار المقترح: `assets/models/env/` (هزوّد `ENV_DIR` في الكود) — المترو موجود في `assets/models/metro/`.

## P0 — يتكرر كتير وواضح في اللعب
| # | الملف | المقاس المطلوب (X×Y×Z) | عدد النسخ | هوك GLB جاهز؟ |
|---|---|---|---|---|
| 1 | `env/palm.glb` | 4×8×4 (جذع + 9 سعفات) | 16 | لا |
| 2 | `env/tree.glb` | 5×6×5 | 4 | لا |
| 3 | `env/lamppost.glb` | 1.7×7.5×0.2 + ذراع 1.7م | 11 | لا |
| 4 | `env/globe_lamp.glb` | 0.9×4.6×0.5 (كرة يمين وشمال) | 24 | لا |
| 5 | `env/sign_maasra.glb` | 3.4×1.0×0.12 (لوحة + عمودين) | 9 | لا |
| 6 | `env/kiosk_street.glb` | 3.4×2.9×2.2 (شباك + مظلة) | 1 | لا |
| 7 | `env/kiosk_small.glb` | 2.6×2.4×1.2 | 1 | لا |
| 8 | `env/led_board.glb` | 3.2×0.55×0.16 | 2 | لا |
| 9 | `env/crate.glb` | 0.9×0.8×0.8 | 1 | لا |
| 10 | `env/chair.glb` | 0.5×0.9×0.5 (قعدة على 0.45) | ~20 (قابلة للرمي) | لا |
| 11 | `env/bag.glb` | 0.55×0.35×0.28 | 1 | لا |
| 12 | `env/pipe.glb` | طول 6 · قطر 0.18 (المحور X) | 1 | لا |

## P1 — هيكل المحطة (أثقل شغل، بس أكبر أثر بصري)
| # | الملف | المقاس | ملاحظة |
|---|---|---|---|
| 13 | `env/canopy_bay.glb` | 8×4.6×10 (باي واحد: سقف + عمودين + لمبة) | الكود يكرره 5 مرات — أو `canopy_full.glb` 64م لو تحب |
| 14 | `env/platform_wall.glb` | 20×4.2×0.3 | حيطة الرصيف بدل الصناديق |
| 15 | `env/fence_panel.glb` | 2×1.3×0.1 | سور السكة (بدل ~1130 بار) |
| 16 | `env/footbridge.glb` | 2.4×1.4×34 + 2 سلم | كوبري المشاة كامل |
| 17 | `env/station_facade.glb` | 28×7×9 | بديل `_build_station_building` (لو `MasaraBuilding.glb` مش عاجبك) |
| 18 | `env/shop_front.glb` | 8×3×0.5 (شباك + لافتة + مظلة) | 6 شوبات في الشارع |
| 19 | `env/bench_plaza.glb` | 2.1×0.95×0.7 | بديل الـ billboard (نفس مقاس `metro/bench.glb`) |

## P2 — بدل الـ Billboards في `exit_plaza` (30 سبريت 2D)
`env/planter.glb` 1×0.6×1 · `env/bush_planter.glb` 1.4×0.9×1.4 · `env/barrel.glb` 0.9×1.2 · `env/barrier_rw.glb` 2×1.2 · `env/barrier_yb.glb` 2×1.2 · `env/barrier_conc.glb` 2×1.2 · `env/crate_stack.glb` 1.2×1.4×1.2 · `env/fence.glb` 2×1.2 · `env/minaret.glb` 6×34×6 (بعيد = 500 مثلث كفاية).
_(كاليفورنيا: نفس تكستشرات `assets/textures/exterior/*.png` موجودة — ممكن تستخدمها كمرجع مقاسات.)_

## P3 — العمارة البعيدة (Skyline)
الكود بيبني مئات البلوكات بـ atlas. الاقتراح: **4 موديولات** تتكرر بدلهم:
`env/blk_facade_a.glb` (12×14×10) · `blk_facade_b.glb` (12×18×10) · `blk_corner.glb` · `blk_shop_row.glb` (12×5×10).
كل موديول = دور واحد متكرر عموديًا، والكود يكدّس الأدوار.

## اللي مطلوب منك في كل ملف
1. الاسم بالحرف زي الجدول (أنا بدوّر على الاسم في الكود).
2. الـ origin في القاعدة + الوجه لـ +Z + الـ scale = 1.
3. تكستشر واحد مدمج (Godot يطلّعه `name_0.png`) — اسم الماتيريال `mat`.
4. قولّي لما تجهّز ملف أو مجموعة، وأنا أوصّل الهوك (`_load_model` + `_glb_fit` الموجودين في `maasra_station.gd`) وأمسح الشكل الكودي القديم بالفلاج.

## مش محتاج مودل (سيبه كود)
تراب/بخار/مطر/برق · Glow quads و light pools · ديكالز · أسلاك الكهرباء · قضبان السكة و sleepers · درابزين السور الصغير · PostFX والـ dithering · خندق/نفق/قطار المترو (`metro_line.gd`) · عالم `ring_road` بالكامل.
