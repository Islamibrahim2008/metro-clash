# آخر محطة (Last Station) — Godot 4

افتح المجلد في Godot 4.3+ (Import → project.godot) وشغّل (F5).

## الكنترول
- WASD: حركة | Shift: جري | Space: قفز | J أو كليك شمال: ضرب (3 ضربات كومبو)
- الماوس / الأسهم: الكاميرا | Esc: إظهار الماوس
- جيمباد: عصا شمال حركة، عصا يمين كاميرا، A قفز، X ضرب، RB جري

## الأنيميشن
الموديل `islam_rigged.glb` فيه عظام (17 bone) وأنيميشنز: idle, walk, run, punch1, punch2, kick, jump, fall, hit, death.
الكومبو: لكمة يمين ← لكمة شمال ← ركلة. سكريبتات التوليد في `tools/rigging/`.

## الهيكل
assets/ (models, textures, audio, fonts, ui) · scenes/ (player, enemies, levels, ui, props)
scripts/ (autoload, player, enemies, ui, systems) · resources/ · addons/ · docs/

## ملاحظات التشغيل
- أول فتح للمشروع: Godot هيعيد استيراد الموديلات (دقيقة تقريبًا) — استنى لحد ما يخلص.
- اللوج بيتحفظ تلقائيًا في: `%APPDATA%\Godot\app_userdata\آخر محطة (Last Station)\logs\godot.log`
- مشهد المترو: `scenes/levels/metro_station.tscn` (F6). المشهد الرئيسي (F5): المعصرة.
