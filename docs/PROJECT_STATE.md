# PROJECT_STATE (2026-12-13 · ring road phase 2.1 — إصلاح شكل العربيات)
## Status: دهان العربيات اتصلح + ليل الطريق بيّن + فوانيس اللاعب بتنوّر (validate CLEAN)
- `shaders/vehicle/car_paint.gdshader` (اتعادت كتابته): تكستشر `car_sedan` **مش غامق** — الأجزاء الفاتحة بيضاء والتريم غامق، والماتيريال الأصلية metallic=1 فالبدن كان بيعكس السما ويبان بقع أبيض/أزرق. دلوقتي: mask من اللمعان (0.10→0.30) بيدهن الألواح بس، metallic 0.12، roughness 0.30، التريم زجاج غامق (trim_rough 0.50 + SPECULAR 0.28) والنورمال ماب depth 0.25.
- التكستشر مش بيتلوّن بالكامل تاني — الكاوتش/الزجاج/الشبكة بيفضلوا من الأطلس الأصلي فالعربية بتبان عربية مش لطخة.
- `car_util.build_lights`: فوانيس الفرامل اتظبط مقاسها (0.13×0.055 من الجسم) على ±0.37 → بقت شرايط صغيرة زي الحقيقي مش مربعات.
- `car_controller.gd`: بيستخدم `build_lights` للاعب كمان → فوانيس فرامل/نور بتنوّر بالليل (`emission 4.5` فرامل / 1.1 نور) + `flip_model()` بيقلبها مع الجسم. قبل كده كانت علب سودة مش بتنوّر.
- `road_world._lamps`: أعمدة النور بقت في **كل الـbiomes** (كانت سيتي/كوست بس → ليل الصحرا كان طريق أسود تمامًا). أعمدة/لمبات/Omni من `lamppost.glb` موجودة في صحرا/كوست/جسر كذلك.
- `road_weather.gd`: `ambient_light_energy` ليل 1.6→2.1 و`moon.light_energy` 0.22→0.32 → جسم العربية والطريق واضحين بالليل من غير ما الليل يبقى نهار.
- أدوات تجربة جديدة (CLI): `-- --tod=21.5` (ساعة البداية) و`-- --quality=0|1|2` مع `-- --dbg=auto,fps-log`.
- تحقق: 3 لقطات فعلية بـ Godot 4.7.2 (`--write-movie`) نهار 12:30 و16:36 وليل 21:36 على quality 1 → عربية حمرا نضيفة، زجاج غامق، فرامل بتنوّر، أعمدة نور بتنوّر الطريق. مفيش SCRIPT/SHADER ERROR.
- ملاحظة: quality=2 (SDFGI) بيرمي Vulkan OOM على Intel UHD عند 720p → استخدم 1 على الجهاز ده.
- الموديلات: car_sedan · building_01/02 · lamppost · palm · tree · kiosk_small. باقي الطريق/الجسور/الأنفاق كود.
- Autoloads: GameState, AttackTokens, PauseMenu, Net, Lighting, Surfaces, EnvDecals, PostFX, Gfx, SceneGfx, Probe. Layers: 1 world, 2 player, 3 enemy, 4 pickup.
- TODO: مطبات/إشارات محتاجة `bump.glb`/`traffic_light.glb` · لافتات فوق المحلات · skyline موديلات · نيون/بخار الشارع بالليل · تكستشرات 2048² → 512 VRAM Compressed.
- مفتوح (المشروع كله): audio · boss + phase 2 · 3rd enemy · knockdown/getup · weapon props · pause/menu/game over · lock-on · lives.
