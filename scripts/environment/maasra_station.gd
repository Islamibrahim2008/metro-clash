@tool
class_name MaasraStation
extends Node3D
## محطة المعصرة — بيئة ليلية كاملة بستايل PS1/PS2 (سماء، مباني خلفية، شارع، قطار، إضاءة، فوج، بوست-بروسيس).
## كل حاجة بتتبني بالكود وقت التشغيل (وفي الإديتور كمان) تحت نود "Generated" ومش بتتحفظ في السين.
## لتعديل شكل المشهد: غيّر القيم في الـ Inspector ثم فعّل "Rebuild Now".
##
## المحاور: X = اتجاه القضبان (حلوان ← المرج) | Z = عرض المحطة (المبنى في -Z، الشارع في +Z) | Y = لفوق، الرصيف = 0.

const PS1_SHADER := "res://shaders/ps1_lit.gdshader"
const SKY_SHADER := "res://shaders/sky_night_cairo.gdshader"
const POST_SHADER := "res://shaders/ps1_post.gdshader"
const EMIT_SHADER := "res://shaders/ps1_emissive.gdshader"
const GLOW_SHADER := "res://shaders/ps1_glow.gdshader"
const SKYLINE_SHADER := "res://shaders/ps1_skyline.gdshader"
const GLASS_SHADER := "res://shaders/ps1_glass.gdshader"
const BUILDING_PATH := "res://assets/models/environment/MasaraBuilding.glb"
const SKYLINE_PATHS: Array[String] = [
	"res://assets/models/environment/buildings/building_01.glb",
	"res://assets/models/environment/buildings/building_02.glb",
]

# أبعاد موديل المبنى (قبل السكيل) — مقاسة من ملف الـ glb
const B_HALF := Vector3(0.95, 0.2787, 0.53)
const BLD_HALF_W := 14.0       # نصف عرض مبنى المحطة (الكود)

const HALF_LEN := 125.0         # نصف طول الرصيف (الرصيف 250 م)
const GROUND_Y := -1.0          # مستوى الأرض/الشارع/القضبان
const TRACK_A_Z := 0.0
const PLAT_A_Z0 := -17.9 ## عمق رصيف A = 16 م (كان 7.7)
const PLAT_A_Z1 := -1.9
const TRACK_B_Z := 6.2          # مسار B (مسافة كبيرة بين الرصيفين زي الحقيقة)
const PLAT_B_Z0 := 8.1
const PLAT_B_Z1 := 24.1          # عمق رصيف B = 16 م
const BR_X := 44.5              # كوبري المشاة
const BR_H := 6.4               # منسوب سطح الكوبري
## ممر السكة الغربي: مفيش أي عمارة جواه (الخندق + البوابة + مخرج محطة B). x, z, طول, عرض
const RAIL_KEEPOUT: Array[Rect2] = [Rect2(-352.0, -20.0, 232.0, 48.0)]
const LAYOUT_VERSION := 6          # لما يتغير، عناصر Props المحفوظة القديمة بتتبني من جديد
const STREET_DZ := PLAT_B_Z1 - 13.0   # إزاحة الشارع بسبب توسعة الرصيف B
const STREET_LEN := 640.0
const ROAD_JOIN_X := STREET_LEN * 0.5   # the ring road starts where the street ends
const METRO_DIR := "res://assets/models/metro/"
const ENV_DIR := "res://assets/models/environment/"
const WALL_TEX := "res://assets/textures/platform_wall/platform_wall_"
const WALL_TILE := 4.2            # metres per texture tile on the platform wall
const LAMP_H := 7.5               # street lamp height in metres (model scaled by height)
const GLOBE_H := 4.6              # platform globe lamp height
const KIOSK_H := 2.4              # kiosk height
const SIGN_W := 3.4               # station name board width
const LAMP_HEAD_FRAC := Vector3(0.91, 0.985, 0.5)   # lamp head as a fraction of the model bbox
const GLOBE_FRAC := Vector3(0.215, 0.95, 0.5)       # globe centre as a fraction of the model bbox
const VEH_DIRS: Array[String] = [
	"res://assets/models/environment/maasra/", "res://assets/models/environment/",
	"res://assets/models/vehicles/", "res://assets/models/props/",
]
const VEH_NAMES := {"car": ["car", "car_sedan", "car_taxi"], "microbus": ["microbus", "bus"], "tuktuk": ["tuktuk", "tuk_tuk"]}
const ROAD_PATHS: Array[String] = [
	"res://assets/textures/environment/road.jpeg", "res://assets/textures/environment/road.jpg",
	"res://assets/textures/environment/road.png", "res://assets/textures/env/road.jpeg",
	"res://assets/textures/env/road.jpg", "res://assets/textures/road.jpeg",
	"res://assets/textures/road.jpg", "res://assets/textures/road.png",
]
const MOSQUES: Array[Vector3] = [Vector3(75.0, -1.5, -55.5), Vector3(-180.0, -1.5, -55.5)]

@export_group("Generation")
@export var rng_seed: int = 1914
## true = لو \"Generated\" متخبّز (Baked) في السين بيتحمّل زي ما هو وتعدّل عليه بإيدك. false = يتبني بالكود كل مرة.
@export var use_baked: bool = true
## يمسح الـ Baked ويبني Generated بالكود من جديد (هتضيع تعديلاتك على Generated). بعده شغّل tools/bake_level.gd تاني.
@export var rebuild_now: bool = false:
	set(v):
		rebuild_now = false
		if v and is_inside_tree():
			_force_gen = true
			build()
			_force_gen = false

@export_group("Graphics")
## SSR + SSIL + volumetric fog + reflection probes + shadowed lamps. Auto-off on mobile / non Forward+.
@export var hd_effects: bool = true
@export var reflection_probes: bool = true
@export_range(0.0, 0.05, 0.001) var volumetric_fog_density: float = 0.012
## wet floor level / floor gloss: used only when the Gfx autoload is absent (editor preview). In game Gfx.set_weather drives them.
@export_range(0.0, 1.0, 0.01) var ground_wetness: float = 0.45
@export_range(0.0, 1.0, 0.01) var floor_glossiness: float = 0.5
## procedural normal maps generated from the albedo textures (tiles, stone, wood, bark...)
@export var normal_maps: bool = true
@export_range(0.0, 2.0, 0.05) var lamp_specular: float = 0.7

@export_group("Exposure")
## true = لو فيه WorldEnvironment/Camera environment تاني (مثلاً جوه سين اللاعب) بيغلب بيئة المحطة، بنلغيه وقت التشغيل.
@export var override_other_environments: bool = true
## الـ Glow بيحرق الألوان لأبيض لو الإضاءة عالية — سيبه مقفول إلا لو عاوزه.
@export var enable_glow: bool = true
@export var enable_ssao: bool = true
@export_range(0.3, 2.0, 0.01) var exposure: float = 0.9

@export_group("PS1 Look")
@export var enable_post_process: bool = false  ## true = بكسلة الشاشة كلها (ستايل PS1)
@export_range(120, 540, 1) var pixel_height: int = 270
@export_range(8, 64, 1) var color_levels: float = 32.0
@export_range(0, 640, 1) var vertex_snap: float = 0.0  ## 0 = بدون اهتزاز رؤوس
@export_range(0.0, 0.03, 0.001) var fog_density: float = 0.006
@export var fog_color: Color = Color(0.2, 0.13, 0.1)

@export_group("Night")
@export_range(0.0, 1.0, 0.01) var lit_window_ratio: float = 0.42
@export_range(0.0, 4.0, 0.05) var window_glow: float = 0.8  ## لمعان الشبابيك (كان 1.5 وبيحرق الواجهات)
@export_range(0.2, 1.6, 0.01) var skyline_brightness: float = 0.85  ## سطوع عمارات الخلفية
@export_range(0.0, 1.0, 0.01) var cloud_cover: float = 0.5
@export var moon_euler_deg: Vector3 = Vector3(-28.0, 155.0, 0.0)

@export_group("Station Building")
@export var sign_model_labels: bool = false  ## false لو موديل اللافتة عليه الكتابة أصلًا
@export var lamppost_yaw: float = -90.0  ## 180 لو دراع العمود باصص الناحية الغلط
@export var lamppost_arm_offset: float = 0.0  ## يزحزح العمود على Z لحد ما يبقى في مكانه
@export var kiosk_yaw: float = 0.0  ## turn the kiosk model (90/180/270)
@export var shop_model_labels: bool = true  ## false لو موديل المحل عليه اسم أصلًا
@export var use_glb_building: bool = true  ## true = موديل MasaraBuilding.glb بدل المبنى المبني بالكود
@export var fence_blocks_player: bool = false  ## true = سور القضبان يمنع اللاعب من النزول
@export_range(4.0, 30.0, 0.1) var building_scale: float = 14.0  ## بيتستخدم بس لو building_auto_fit = false
## true = المبنى بيتظبط بالمتر من القيم تحت (حتى لو Props محفوظ في السين). false = مكانك اليدوي في Props يفضل زي ما هو.
@export var building_auto_fit: bool = true
@export_range(-60.0, 60.0, 0.1) var building_x: float = 0.0  ## مركز المبنى على محور القضبان
@export_range(-40.0, 0.0, 0.1) var building_front_z: float = -17.8  ## z الواجهة. -17.8 = على حافة الرصيف A الخلفية (الرصيف كله قدامه). حافة القضبان -1.9
@export_range(10.0, 90.0, 0.5) var building_width_m: float = 40.0  ## عرض الواجهة بالمتر
@export_range(4.0, 16.0, 0.1) var building_height_m: float = 8.5  ## ارتفاع المبنى بالمتر (اللاعب 1.8 م)
@export_range(-2.0, 2.0, 0.01) var building_y_offset: float = 0.0  ## رفع/خفض المبنى (سالب = ينزل في الأرض) لو فيه فجوة أو غرق
@export_range(4.0, 16.0, 0.1) var building_depth_m: float = 14.5  ## عمق المبنى ورا الواجهة (مخفي ورا الجدار)
@export_range(-180.0, 180.0, 90.0) var building_yaw_deg: float = 0.0
@export var building_unshaded: bool = false  ## true = المبنى بيتعرض بإضاءته المخبوزة بدون إضاءة المشهد (يمنع الأبيض)
@export_range(0.1, 1.5, 0.01) var building_brightness: float = 0.7  ## سطوع خامة المبنى
@export_range(0.0, 1.5, 0.01) var building_self_light: float = 0.12  ## الإضاءة المخبوزة في خامة المبنى

@export_group("Stair Opening")
## true = فتحة سلم المترو بتتقص في الرصيف A والأرض (بتتفعّل من maasra_level.tscn)
@export var stair_hole_enabled: bool = false
## مستطيل الفتحة بالعالم (x, z, عرض, عمق) = بصمة جدران السلم العلوي من st_mod_c.glb
@export var stair_hole: Rect2 = Rect2(-57.99, -7.538, 10.68, 5.17)
## فتحات إضافية (مثلاً سلم محطة B) بتتقص من الأرض زي stair_hole
@export var extra_holes: Array[Rect2] = []

@export_group("Skyline Models")
## اسحب موديلات العمارات (GLB) هنا. كل عمارة بالكود هتتبدل بموديل منهم (اختيار عشوائي ثابت).
## بعد أي تغيير هنا فعّل reset_props_now. كل عمارة بتظهر كنود "Building" تحت Props/ تقدر تحركها أو تمسحها.
@export var skyline_models: Array[PackedScene] = []
@export_range(0.0, 1.0, 0.01) var skyline_model_ratio: float = 1.0  ## نسبة العمارات اللي تتبدل بموديلات (الباقي بالكود)
## true = عمارات الخلفية بتتولد من الكود كل مرة (بتتجاهل العمارات المحفوظة القديمة في Props). سيبها true.
@export var rebuild_skyline: bool = true
@export_range(0.2, 3.0, 0.01) var skyline_model_scale: float = 1.0  ## مضاعف حجم الموديلات
@export_range(-180.0, 180.0, 90.0) var skyline_model_yaw_offset: float = 0.0  ## لو واجهات الموديلات مش ناحية المحطة

@export_group("Day Night")
## نظام النهار والليل: شمس/قمر/سما/ضباب/أعمدة نور/شبابيك. بيحل محل السما الليلية الثابتة.
@export var day_night_enabled: bool = true
@export_range(0.0, 24.0, 0.25) var start_hour: float = 17.5
@export var day_night_auto: bool = true  ## الوقت بيمشي لوحده وقت اللعب
@export_range(1.0, 120.0, 0.5) var day_length_minutes: float = 10.0
@export_range(-180.0, 180.0, 1.0) var sun_path_yaw_deg: float = 25.0

@export_group("Egyptian Buildings")
## أطلس الخامة (اسحب building_02_0.png هنا). لو سيبتها فاضية بياخده تلقائياً من موديلات الـ glb.
@export var egyptian_atlas: Texture2D
## نسبة العمارات المبنية بالكود (الباقي موديلات glb). 1 = كلها بالكود.
@export_range(0.0, 1.0, 0.01) var egyptian_ratio: float = 0.0

@export_group("Editable Props")
## true = لو فيه نود Props محفوظ في السين بعناصر، يتحمّل زي ما هو (ترتيبك يفضل) بدل ما يتبني من جديد.
@export var keep_saved_props: bool = true
## فعّلها لإعادة بناء كل العناصر من الصفر (مفيدة بعد تغيير use_glb_building / building_scale / building_yaw_deg).
@export var reset_props_now: bool = false:
	set(v):
		reset_props_now = false
		if v and is_inside_tree():
			_force_reset = true
			build()
			_force_reset = false

@export_group("Extras")
@export var anti_alias: bool = true  ## MSAA + FXAA لإلغاء رعشة الخطوط الرفيعة
@export var use_custom_sky_shader: bool = true  ## true = شيدر السما بتاعك بدل السما الليلية المصرية
@export var night_life: bool = true  ## زينة، توك توك، لافتات نيون
@export var show_skyline: bool = true
@export var dust_motes: bool = true
@export var flicker_tube: bool = true
@export var scatter_decals: bool = false  ## true = EnvDecals.scatter_maasra (لازم يتظبط الأول على الرصيف الجديد 250 م)
@export var code_shops: bool = false  ## true = محلات الشارع المبنية بالكود (العمارات فيها محلات أصلاً)

@export_group("Street Vehicles")
## اسحب GLB العربيات هنا. لو سيبتها فاضية بيدور على car / microbus / tuktuk في assets/models/environment/maasra
@export var car_scene: PackedScene
@export var microbus_scene: PackedScene
@export var tuktuk_scene: PackedScene
@export_range(0, 80, 1) var traffic_count: int = 36
@export_range(-180.0, 180.0, 90.0) var vehicle_yaw_offset: float = 0.0  ## لو العربيات ماشية بضهرها غيّرها 180
@export var road_texture: Texture2D
@export_range(1.0, 32.0, 0.5) var road_tile: float = 8.0  ## متر لكل تكرار خامة الأسفلت
@export var road_dashes: bool = true

var _gen: Node3D                   # القسم الحالي اللي بيتبني فيه (Section تحت Generated)
var _world: Node3D                 # جذر "Generated"
var _force_gen: bool = false
var _rng: RandomNumberGenerator
var _ps1: Shader
var _white: ImageTexture
var _tex: Dictionary = {}
var _mats: Dictionary = {}
var _flicker_mat: ShaderMaterial
var _shaders: Dictionary = {}
var _heavy_cache: int = -1
var _flicker_light: Light3D
var _flicker_t: float = 1.0
var _occ: Array[Rect2] = []
var _props: Node3D                 # نود "Props": العناصر القابلة للتحريك (بتتحفظ في السين من الإديتور)
var _reuse_props: bool = false
var _reuse_skyline: bool = false  # true = Props المحفوظ فيه عمارات "Building" جاهزة
var _force_reset: bool = false
var _discard: Array[Node] = []     # عناصر اتبنت بس مش هتتضاف (لما Props المحفوظ بيتحمّل)
var _cur_parent: Node = null       # أب افتراضي مؤقت لدوال _box/_cyl/_glow/... أثناء بناء عنصر



func _ready() -> void:
	_ensure_globals()
	if anti_alias and not Engine.is_editor_hint():
		var vp := get_viewport()
		if vp:
			vp.msaa_3d = Viewport.MSAA_4X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	build()
	_add_drive_car()


## سيارة الركوب (E): بتتحط على Marker3D اسمه DriveCarSpawn لو موجود، وإلا على الرصيف القريب من الشارع.
## الدرايفر على الشمال (-X محلي)، فالباب بيبقى ناحية الشارع.
func _add_drive_car() -> void:
	if Engine.is_editor_hint():
		return
	var c := EnterableCar.new()
	c.name = "HeroCar"
	var link := RoadLink.new()
	link.name = "RoadLink"
	link.station = self
	link.position = Vector3(ROAD_JOIN_X, GROUND_Y, PLAT_B_Z1 + 8.5)
	link.rotation.y = -PI * 0.5      # road forward (-Z) = station +X
	add_child(link)
	c.link = link
	var mk := get_node_or_null("DriveCarSpawn") as Node3D
	if mk != null:
		c.position = mk.position
		c.rotation.y = mk.rotation.y
	else:
		c.position = Vector3(6.0, GROUND_Y, PLAT_B_Z1 + 3.6)
		c.rotation.y = deg_to_rad(-90.0)   # facing the ring road
	add_child(c)


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _flicker_mat == null:
		return
	_flicker_t -= delta
	if _flicker_t <= 0.0:
		var on := randf() > 0.3
		_flicker_t = randf_range(0.6, 3.0) if on else randf_range(0.03, 0.25)
		_flicker_mat.set_shader_parameter("energy", 2.2 if on else 0.1)
		if _flicker_light:
			_flicker_light.light_energy = 1.3 if on else 0.08


# ============================================================ build

func _section(nm: String) -> void:
	var sec := Node3D.new()
	sec.name = nm
	_world.add_child(sec)
	_gen = sec


## Generated متخبّز: بنربط بس العناصر الديناميكية (فلاش النيون) من النودات المحفوظة.
func _bind_baked() -> void:
	var ft := _world.find_child("FlickerTube", true, false) as MeshInstance3D
	if ft != null:
		_flicker_mat = ft.material_override as ShaderMaterial
	_flicker_light = _world.find_child("FlickerLight", true, false) as Light3D


func build() -> void:
	var found: Array[String] = []
	var missing: Array[String] = []
	for m in ["globe_lamp", "palm", "lamppost", "sign_maasra", "tree", "kiosk_small", "crate", "shop_front", "fence_panel"]:
		(found if ResourceLoader.exists(ENV_DIR + m + ".glb") else missing).append(m)
	print("[Maasra v4] found: ", found, " | missing: ", missing, " | wall texture: ", ResourceLoader.exists(WALL_TEX + "basecolor.png"))
	var old_gen := get_node_or_null("Generated")
	var baked := old_gen != null and use_baked and not _force_gen and bool(old_gen.get_meta("baked", false))
	# Props: لو محفوظ في السين وفيه عناصر → نحمّله زي ما هو (إلا لو طلبت Reset)
	_discard.clear()
	_cur_parent = null
	var old_props := get_node_or_null("Props") as Node3D
	var stale_layout := old_props != null and int(old_props.get_meta("layout_v", 0)) != LAYOUT_VERSION
	if old_props != null and (stale_layout or not (keep_saved_props and not _force_reset and old_props.get_child_count() > 0)):
		remove_child(old_props)
		old_props.free()
		old_props = null
	_reuse_props = old_props != null
	_reuse_skyline = _reuse_props and old_props.find_child("Building*", false, false) != null
	if old_props == null:
		old_props = Node3D.new()
		old_props.name = "Props"
		old_props.set_meta("layout_v", LAYOUT_VERSION)
		add_child(old_props)
	_props = old_props
	if _reuse_props:
		_clean_saved_props()
		_reuse_skyline = _props.find_child("Building*", false, false) != null
	if baked and not _reuse_props:
		baked = false  # Props ناقصة/قديمة: لازم إعادة بناء كاملة
	if not baked:
		if old_gen != null:
			remove_child(old_gen)
			old_gen.free()
		_world = Node3D.new()
		_world.name = "Generated"
		add_child(_world)
	else:
		_world = old_gen as Node3D
	_gen = _world
	_tex.clear()
	_mats.clear()
	_occ.clear()
	_occ.append(Rect2(-HALF_LEN - 6.0, PLAT_A_Z0 - 15.6, HALF_LEN * 2.0 + 12.0, (PLAT_B_Z1 + 16.5) - (PLAT_A_Z0 - 15.6)))
	_occ.append_array(RAIL_KEEPOUT)
	_flicker_mat = null
	_flicker_light = null
	_rng = RandomNumberGenerator.new()
	_rng.seed = rng_seed
	var wi := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	wi.fill(Color.WHITE)
	_white = ImageTexture.create_from_image(wi)

	if baked:
		_bind_baked()
	else:
		_section("Environment")
		_build_environment()
		_build_probes()
		_section("Ground_Tracks")
		_build_ground_and_tracks()
		_section("Platforms")
		_build_platforms()
		_section("Catenary")
		_build_catenary()
		_section("StationBuilding_Code")
		_build_station_building()
		_section("Canopies_Footbridge")
		_build_canopies_and_props()
		_section("Street")
		_build_street()
		var _ed := get_node_or_null("/root/EnvDecals")
		if _ed != null and scatter_decals:
			_section("Decals")
			_ed.scatter_maasra(_gen)
		_section("Traffic_Code")
		_build_traffic()
		if night_life:
			_section("NightLife")
			_build_night_life()
		if show_skyline:
			_section("Skyline_Code")
			_build_skyline()
			_section("Mosques")
			_build_mosques()
		if dust_motes:
			_section("Dust")
			_build_dust()
	if enable_post_process and not Engine.is_editor_hint():
		_section("PostFX_Runtime")
		_build_post()
	_finish_props()
	_setup_day_night()
	if override_other_environments and not Engine.is_editor_hint():
		_take_over_environment.call_deferred()


# ============================================================ helpers: textures
func _finish(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(maxi(y, 0), mini(y + h, img.get_height())):
		for xx in range(maxi(x, 0), mini(x + w, img.get_width())):
			img.set_pixel(xx, yy, c)


func _tex_noise(key: String, base: Color, amt: float, size: int = 32, grout: int = 0) -> ImageTexture:
	if _tex.has(key):
		return _tex[key] as ImageTexture
	var r := RandomNumberGenerator.new()
	r.seed = key.hash()
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var n := r.randf_range(-amt, amt)
			var c := Color(base.r + n, base.g + n, base.b + n, 1.0)
			if grout > 0 and (x % grout == 0 or y % grout == 0):
				c = c.darkened(0.35)
			img.set_pixel(x, y, c)
	var t := _finish(img)
	_tex[key] = t
	return t


func _tex_wall_band() -> ImageTexture:
	# جدار المحطة: أعلى كريمي، أسفل بني (زي الصورة المرجعية) — 16x32 = 4م × 4م
	if _tex.has("wallband"):
		return _tex["wallband"] as ImageTexture
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var img := Image.create(16, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 16:
			var n := r.randf_range(-0.03, 0.03)
			var c := Color(0.62, 0.53, 0.36)
			if y >= 20:
				c = Color(0.3, 0.2, 0.15)
			if y == 19 or y == 20:
				c = Color(0.2, 0.12, 0.09)
			img.set_pixel(x, y, Color(c.r + n, c.g + n, c.b + n, 1.0))
	var t := _finish(img)
	_tex["wallband"] = t
	return t


@warning_ignore("integer_division")
func _tex_facade(variant: int, wall: Color, brick: bool) -> Array:
	var key := "facade_%d" % variant
	if _tex.has(key):
		return _tex[key] as Array
	var r := RandomNumberGenerator.new()
	r.seed = 7000 + variant
	var W := 64
	var H := 128
	var a := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var e := Image.create(W, H, false, Image.FORMAT_RGBA8)
	e.fill(Color(0, 0, 0, 1))
	for y in H:
		for x in W:
			var n := r.randf_range(-0.035, 0.035)
			var c := Color(wall.r + n, wall.g + n, wall.b + n, 1.0)
			if brick and (y % 3 == 0 or (x + ((y / 3) % 2) * 3) % 6 == 0):
				c = c.darkened(0.25)
			if y % 16 == 0:
				c = c.darkened(0.3)
			if x % 16 == 0:
				c = c.darkened(0.12)
			if (x * 7 + 3) % 29 == 0 and y % 16 > 8:
				c = c.darkened(0.15)
			a.set_pixel(x, y, c)
	var lit_cols: Array[Color] = [
		Color(1.0, 0.78, 0.42), Color(1.0, 0.72, 0.35), Color(0.6, 0.8, 1.0),
		Color(0.8, 1.0, 0.85), Color(1.0, 0.55, 0.3),
	]
	for cy in 8:
		for cx in 4:
			var ox := cx * 16
			var oy := cy * 16
			var roll := r.randf()
			_rect(a, ox + 3, oy + 3, 10, 11, wall.darkened(0.55))
			if roll < lit_window_ratio:
				var lc: Color = lit_cols[r.randi() % lit_cols.size()]
				_rect(a, ox + 4, oy + 4, 8, 9, Color(lc.r * 0.9, lc.g * 0.9, lc.b * 0.9))
				_rect(e, ox + 4, oy + 4, 8, 9, lc)
				if r.randf() < 0.5:  # ستارة
					var cur := Color(lc.r * 0.45, lc.g * 0.4, lc.b * 0.4)
					_rect(a, ox + 4, oy + 4, 8, 3, cur)
					_rect(e, ox + 4, oy + 4, 8, 3, cur)
			elif roll < lit_window_ratio + 0.25:  # شيش مقفول
				for sy in 9:
					var sc := Color(0.18, 0.28, 0.2) if sy % 2 == 0 else Color(0.12, 0.2, 0.14)
					_rect(a, ox + 4, oy + 4 + sy, 8, 1, sc)
			else:
				_rect(a, ox + 4, oy + 4, 8, 9, Color(0.06, 0.08, 0.13))
				_rect(a, ox + 5, oy + 5, 2, 2, Color(0.12, 0.16, 0.26))
			if r.randf() < 0.35:  # بلكونة
				_rect(a, ox + 1, oy + 13, 14, 1, Color(0.1, 0.1, 0.12))
				_rect(a, ox + 1, oy + 14, 14, 2, wall.darkened(0.4))
			if r.randf() < 0.2:  # تكييف
				_rect(a, ox + 12, oy + 10, 3, 3, Color(0.72, 0.72, 0.7))
			if r.randf() < 0.12:  # غسيل منشور
				_rect(a, ox + 2, oy + 6, 3, 5, Color.from_hsv(r.randf(), 0.5, 0.7))
	var res: Array = [_finish(a), _finish(e)]
	_tex[key] = res
	return res


func _tex_train_windows() -> Array:
	if _tex.has("trainwin"):
		return _tex["trainwin"] as Array
	var r := RandomNumberGenerator.new()
	r.seed = 99
	var a := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	var e := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	a.fill(Color(0.8, 0.84, 0.9))
	e.fill(Color(0, 0, 0, 1))
	for wx in [4, 36]:
		var lit := Color(0.85, 0.95, 0.85)
		_rect(a, wx, 5, 24, 19, lit)
		_rect(e, wx, 5, 24, 19, lit)
		_rect(a, wx, 19, 24, 5, Color(0.5, 0.55, 0.5))  # مقاعد
		_rect(e, wx, 19, 24, 5, Color(0.3, 0.33, 0.3))
		if r.randf() < 0.5:  # راكب
			var px: int = wx + r.randi_range(4, 16)
			_rect(a, px, 11, 3, 3, Color(0.1, 0.08, 0.07))
			_rect(a, px - 1, 14, 5, 6, Color(0.15, 0.12, 0.18))
			_rect(e, px, 11, 3, 3, Color(0, 0, 0, 1))
			_rect(e, px - 1, 14, 5, 6, Color(0, 0, 0, 1))
	var res: Array = [_finish(a), _finish(e)]
	_tex["trainwin"] = res
	return res


func _tex_glow() -> ImageTexture:
	if _tex.has("glow"):
		return _tex["glow"] as ImageTexture
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 32.0
			var al := pow(clampf(1.0 - d, 0.0, 1.0), 2.2)
			img.set_pixel(x, y, Color(1, 1, 1, al))
	var t := ImageTexture.create_from_image(img)
	_tex["glow"] = t
	return t


# ============================================================ helpers: materials


func _shader(path: String) -> Shader:
	return load(path) as Shader   # load() already caches; no member cache to lose on @tool reload


func _heavy() -> bool:
	if _heavy_cache < 0:
		var ok := hd_effects and not OS.has_feature("mobile") and not OS.has_feature("web")
		if ok:
			ok = RenderingServer.get_current_rendering_method() == "forward_plus"
		_heavy_cache = 1 if ok else 0
	return _heavy_cache == 1


func _snap() -> Vector2:
	return Vector2(vertex_snap * 4.0, vertex_snap * 2.25) if vertex_snap > 0.0 else Vector2.ZERO


## ps1_lit.gdshader uniform presets per material key (merged over PBR_DEFAULT).
const PBR_DEFAULT := {
	"roughness": 0.8, "specular_strength": 0.4, "normal_strength": 0.6, "wet_amount": 0.6,
	"ao_ground": 0.3, "rim_strength": 0.12, "variation": 0.2, "dust_amount": 0.12, "sand_amount": 0.25, "band_mix": 0.3,
}
const PBR := {
	"flat": {"roughness": 0.85, "specular_strength": 0.3, "sand_amount": 0.12, "variation": 0.12, "dust_amount": 0.08},
	"prop": {"roughness": 0.75, "normal_strength": 0.0, "specular_strength": 0.45, "wet_amount": 0.7, "ao_ground": 0.35, "dust_amount": 0.1, "variation": 0.1},
	"building": {"roughness": 0.88, "normal_strength": 0.0, "specular_strength": 0.3, "ao_ground": 0.35, "dust_amount": 0.14, "variation": 0.1, "sand_amount": 0.2, "wet_amount": 0.5},
	"ground": {"roughness": 0.95, "specular_strength": 0.2, "normal_strength": 0.8, "wet_amount": 0.55, "dust_amount": 0.3, "dust_base_y": -1.0, "ao_ground": 0.0},
	"ballast": {"roughness": 1.0, "specular_strength": 0.15, "normal_strength": 1.3, "wet_amount": 0.4, "dust_amount": 0.25, "dust_base_y": -1.0, "ao_ground": 0.0},
	"pave": {"roughness": 0.36, "specular_strength": 1.0, "normal_strength": 0.55, "wet_amount": 1.0, "dust_amount": 0.06, "variation": 0.3, "ao_ground": 0.1, "sand_amount": 0.12},
	"pstone": {"roughness": 0.85, "normal_strength": 1.0, "wet_amount": 0.8, "dust_amount": 0.18},
	"asphalt": {"roughness": 0.55, "specular_strength": 0.8, "normal_strength": 0.8, "wet_amount": 1.0, "dust_base_y": -1.0, "ao_ground": 0.0, "dust_amount": 0.08},
	"asphalt_tex": {"roughness": 0.55, "specular_strength": 0.8, "normal_strength": 0.0, "wet_amount": 1.0, "dust_base_y": -1.0, "ao_ground": 0.0, "dust_amount": 0.08},
	"sidewalk": {"roughness": 0.7, "specular_strength": 0.5, "wet_amount": 0.8, "dust_base_y": -1.0, "ao_ground": 0.15},
	"cream": {"roughness": 0.9, "normal_strength": 0.8, "ao_ground": 0.45, "dust_amount": 0.18, "wet_amount": 0.5},
	"plaster": {"roughness": 0.92, "normal_strength": 0.7, "ao_ground": 0.4, "dust_amount": 0.16},
	"brownwall": {"roughness": 0.88, "normal_strength": 0.9, "ao_ground": 0.45, "dust_amount": 0.2},
	"wood": {"roughness": 0.6, "specular_strength": 0.6, "normal_strength": 0.8},
	"fascia": {"roughness": 0.85, "normal_strength": 0.9},
	"concrete": {"roughness": 0.8, "normal_strength": 0.9, "dust_amount": 0.15},
	"crate": {"roughness": 0.75, "normal_strength": 1.0},
	"bark": {"roughness": 0.95, "normal_strength": 1.2, "sand_amount": 0.05},
	"leaf": {"roughness": 1.0, "normal_strength": 0.0, "rim_strength": 0.3, "sand_amount": 0.0, "dust_amount": 0.0, "specular_strength": 0.1},
	"grille": {"roughness": 0.35, "metallic": 0.6, "specular_strength": 0.9, "normal_strength": 0.0},
}


## Cheap normal map from the albedo luminance (small procedural textures only; big ones skip).
func _normal_from(tex: Texture2D) -> Texture2D:
	var key := "nrm_%d" % tex.get_instance_id()
	if _tex.has(key):
		return _tex[key] as Texture2D
	if tex.get_width() > 256 or tex.get_height() > 256:
		return null
	var src := tex.get_image()
	if src == null or src.is_empty() or src.get_width() > 256 or src.get_height() > 256:
		return null
	if src.is_compressed():
		src.decompress()
	var w := src.get_width()
	var h := src.get_height()
	var hm := PackedFloat32Array()
	hm.resize(w * h)
	for y in h:
		for x in w:
			var c := src.get_pixel(x, y)
			hm[y * w + x] = c.r * 0.299 + c.g * 0.587 + c.b * 0.114
	var out := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		for x in w:
			var dx := hm[y * w + (x + 1) % w] - hm[y * w + (x - 1 + w) % w]
			var dy := hm[((y + 1) % h) * w + x] - hm[((y - 1 + h) % h) * w + x]
			var n := Vector3(-dx * 6.0, -dy * 6.0, 1.0).normalized()
			out.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	out.generate_mipmaps()
	var t := ImageTexture.create_from_image(out)
	_tex[key] = t
	return t


## Central ps1_lit material builder. mode: 0 = mesh UV, 2 = world triplanar.
func _lit(tex: Texture2D, tile: Vector2, tint: Color, mode: int, key: String = "") -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(PS1_SHADER)
	m.set_shader_parameter("albedo_tex", tex if tex != null else _white)
	m.set_shader_parameter("albedo_color", tint)
	m.set_shader_parameter("mapping_mode", mode)
	m.set_shader_parameter("tile_size", tile)
	m.set_shader_parameter("snap_grid", Vector2.ZERO)
	var p: Dictionary = PBR_DEFAULT.duplicate()
	if PBR.has(key):
		p.merge(PBR[key] as Dictionary, true)
	for k in p:
		m.set_shader_parameter(k, p[k])
	var ns := float(p.get("normal_strength", 0.0))
	var nt: Texture2D = null
	if tex != null and normal_maps and ns > 0.0:
		nt = _normal_from(tex)
	if nt != null:
		m.set_shader_parameter("normal_tex", nt)
	else:
		m.set_shader_parameter("normal_strength", 0.0)
	return m


func _std(key: String, tex: Texture2D, tile: Vector2 = Vector2(2, 2), emit_tex: Texture2D = null,
		emit_e: float = 0.0, triplanar: bool = true, tint: Color = Color.WHITE) -> ShaderMaterial:
	if _mats.has(key):
		return _mats[key] as ShaderMaterial
	var m := _lit(tex, tile if triplanar else Vector2.ONE, tint, 2 if triplanar else 0, key)
	if emit_tex != null and emit_e > 0.0:
		m.set_shader_parameter("emission_tex", emit_tex)
		m.set_shader_parameter("emission_energy", emit_e)
	_mats[key] = m
	return m


func _tiled(key: String, tex: Texture2D, tile: Vector2, _offset: Vector2 = Vector2.ZERO) -> ShaderMaterial:
	return _std(key, tex, tile)




func _flat(col: Color, emit: Color = Color(0, 0, 0), energy: float = 0.0) -> ShaderMaterial:
	var key := "flat_%s_%s_%s" % [col.to_html(), emit.to_html(), energy]
	if _mats.has(key):
		return _mats[key] as ShaderMaterial
	var m: ShaderMaterial
	if energy > 0.0:
		m = ShaderMaterial.new()
		m.shader = _shader(EMIT_SHADER)
		m.set_shader_parameter("albedo_color", col)
		m.set_shader_parameter("emission_color", emit)
		m.set_shader_parameter("energy", energy)
	else:
		m = _lit(null, Vector2.ONE, col, 0, "flat")
	_mats[key] = m
	return m


## Painted/raw metal: rails, poles, wires, bridge steel. Picks up SSR / probe reflections.
func _metal(col: Color, rough: float = 0.38, metal: float = 0.9) -> ShaderMaterial:
	var key := "metal_%s_%s_%s" % [col.to_html(), rough, metal]
	if _mats.has(key):
		return _mats[key] as ShaderMaterial
	var m := _lit(null, Vector2.ONE, col, 0, "flat")
	m.set_shader_parameter("metallic", metal)
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("specular_strength", 1.1)
	m.set_shader_parameter("sand_amount", 0.0)
	m.set_shader_parameter("rim_strength", 0.3)
	_mats[key] = m
	return m


func _glow_mat(col: Color, billboard: bool = true) -> ShaderMaterial:
	var key := "glowmat_%s_%s" % [col.to_html(), billboard]
	if _mats.has(key):
		return _mats[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader(GLOW_SHADER)
	m.set_shader_parameter("glow_color", col)
	m.set_shader_parameter("billboard", billboard)
	m.set_shader_parameter("falloff", 2.2 if billboard else 1.5)
	m.set_shader_parameter("soft_distance", 0.8 if billboard else 0.0)
	m.set_shader_parameter("hdr", 1.5 if billboard else 1.0)
	m.set_shader_parameter("flare_amount", 0.25 if billboard else 0.0)
	_mats[key] = m
	return m


# ============================================================ helpers: nodes
func _parent_or_gen(parent: Node) -> Node:
	if parent != null:
		return parent
	return _cur_parent if _cur_parent != null else _gen


## يعمل نود عنصر (بيفتح في الـ Scene tree باسم واضح) — كل حاجة جواه بتتحرك معاه.
## لو Props محفوظ اتحمّل، العنصر بيتبني في الفراغ وبيتمسح (عشان نحافظ على ترتيبك + نفس تسلسل الـ RNG).
func _new_prop(nm: String, pos: Vector3, yaw: float = 0.0) -> Node3D:
	var h := Node3D.new()
	h.name = nm
	h.position = pos
	h.rotation_degrees.y = yaw
	if _reuse_props and (nm != "Building" or _reuse_skyline):
		h.set_meta("dead", true)
		_discard.append(h)
	else:
		_props.add_child(h, true)
	return h


## لما Props المحفوظ بيتحمّل، العناصر بتتبني على نودات "ميتة" — بنتجاهل إنشاء أي ميش/لمبة عليها
## (عشان منعمل MeshInstance3D بره الشجرة ونمسحه — ده اللي كان بيطلّع أخطاء material is null).
func _dead(parent: Node) -> bool:
	if not _reuse_props:
		return false
	var p: Node = parent if parent != null else _cur_parent
	while p != null:
		if p.has_meta("dead"):
			return true
		p = p.get_parent()
	return false


func _setup_day_night() -> void:
	var old := get_node_or_null("DayNight")
	if old != null:
		remove_child(old)
		old.free()
	if not day_night_enabled or _world == null or not ResourceLoader.exists("res://shaders/sky_day_night.gdshader"):
		return
	var dn := DayNightCycle.new()
	dn.name = "DayNight"
	dn.hour = start_hour
	dn.auto_advance = day_night_auto and not Engine.is_editor_hint()
	dn.day_length_minutes = day_length_minutes
	dn.sun_path_yaw_deg = sun_path_yaw_deg
	dn.cloud_cover = cloud_cover
	add_child(dn)
	var roots: Array[Node] = [_world]
	if _props != null:
		roots.append(_props)
	var mats: Array = []
	for k in _mats:
		var sm := _mats[k] as ShaderMaterial
		if sm != null and sm.shader != null and sm.shader.resource_path == SKYLINE_SHADER:
			mats.append(sm)
	dn.bind(roots, mats)


func _take_over_environment() -> void:
	var mine: WorldEnvironment = null
	if _world != null and is_instance_valid(_world):
		mine = _world.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if mine == null or not is_inside_tree():
		return
	for n in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		if n != mine:
			push_warning("MaasraStation: لقيت WorldEnvironment تاني (%s) بيغلب بيئة المحطة — اتلغى وقت التشغيل" % n.get_path())
			(n as WorldEnvironment).environment = null
			(n as WorldEnvironment).camera_attributes = null
	for c in get_tree().root.find_children("*", "Camera3D", true, false):
		var cam := c as Camera3D
		if cam.environment != null or cam.attributes != null:
			push_warning("MaasraStation: الكاميرا %s عندها Environment/Attributes خاصة — اتلغت وقت التشغيل" % cam.get_path())
			cam.environment = null
			cam.attributes = null


## ينضّف Props المحفوظ في السين: عمارات جوه ممر السكة، قطر قديم، وعناصر الرصيف B/المظلة اللي اتشالت.
func _clean_saved_props() -> void:
	for c in _props.get_children():
		var n := c as Node3D
		if n == null:
			continue
		var nm := String(n.name)
		var p := n.position
		var kill := false
		if nm.begins_with("Building"):
			var fp := Rect2(p.x - 8.0, p.z - 8.0, 16.0, 16.0)
			kill = rebuild_skyline
			for k in RAIL_KEEPOUT:
				if k.intersects(fp):
					kill = true
		elif nm.begins_with("Train"):
			kill = true
		if kill:
			_props.remove_child(n)
			n.free()


func _own_tree(n: Node, root: Node) -> void:
	if n.has_meta("egy_mesh"):
		return  # ميش العمارة بيتعاد بناؤه من الـ meta
	n.owner = root
	if n != _props and n.scene_file_path != "":
		return  # سين متضاف (زي الـ GLB): الجذر بس هو اللي يتحفظ
	for c in n.get_children():
		_own_tree(c, root)


func _finish_props() -> void:
	_cur_parent = null
	for d in _discard:
		if is_instance_valid(d):
			d.queue_free()
	_discard.clear()
	if _reuse_props:
		# خامات PS1 على موديل المبنى مش بتتحفظ (أولاده مش مملوكين للسين) فبنعيد تطبيقها
		var b := _props.find_child("MasaraBuilding", true, false) as Node3D
		if b != null:
			_apply_ps1_to_model(b)
		for sm in _props.find_children("SkylineModel*", "Node3D", true, false):
			_apply_ps1_to_model(sm, skyline_brightness)
		for hb in _props.get_children():
			if hb is Node3D and hb.has_meta("egy") and hb.get_node_or_null("EgyBuilding") == null:
				_egy_attach(hb as Node3D, hb.get_meta("egy") as Dictionary)
		for hv in _props.get_children():
			if hv is Node3D and hv.has_meta("lit_tint"):
				for ch in hv.get_children():
					if ch is Node3D and (ch as Node3D).scene_file_path != "":
						_apply_lit_to_model(ch, hv.get_meta("lit_tint") as Color, "vehicle" if String(hv.name).begins_with("Vehicle") else "prop")
	elif Engine.is_editor_hint() and is_inside_tree() and get_tree().edited_scene_root == self:  # بس لو بتعدّل المحطة نفسها، مش وهي جوه maasra_level (كانت بتعمل Props2 مكرر)
		var r: Node = owner if owner != null else self
		_own_tree(_props, r)


func _solid(pos: Vector3, size: Vector3, parent: Node = null) -> void:
	if _dead(parent):
		return
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	_parent_or_gen(parent).add_child(body)


func _box(pos: Vector3, size: Vector3, mat: Material, collide: bool = false, parent: Node = null,
		rot: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	if _dead(parent):
		return null
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_parent_or_gen(parent).add_child(mi)
	if collide:
		_solid(pos, size, parent)
	return mi


func _cyl(pos: Vector3, r_top: float, r_bot: float, h: float, mat: Material, seg: int = 8,
		parent: Node = null, rot: Vector3 = Vector3.ZERO, shadow: bool = true) -> MeshInstance3D:
	if _dead(parent):
		return null
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_parent_or_gen(parent).add_child(mi)
	return mi


func _glow(pos: Vector3, size: float, col: Color, parent: Node = null) -> void:
	if _dead(parent):
		return
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	mi.material_override = _glow_mat(col)
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_parent_or_gen(parent).add_child(mi)


func _pool(pos: Vector3, size: float, col: Color, parent: Node = null) -> void:
	if _dead(parent):
		return
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	mi.mesh = pm
	mi.material_override = _glow_mat(col, false)
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_parent_or_gen(parent).add_child(mi)


func _omni(pos: Vector3, col: Color, energy: float, rng_m: float, parent: Node = null, shadow: bool = false) -> OmniLight3D:
	if _dead(parent):
		return null
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.4
	l.light_specular = lamp_specular
	l.light_volumetric_fog_energy = 1.0
	l.shadow_enabled = shadow and _heavy()
	if l.shadow_enabled:
		l.shadow_bias = 0.04
		l.shadow_normal_bias = 1.2
	l.distance_fade_enabled = true
	l.distance_fade_begin = 90.0
	l.distance_fade_shadow = 45.0
	l.distance_fade_length = 30.0
	_parent_or_gen(parent).add_child(l)
	return l


func _label(text: String, pos: Vector3, size: int, col: Color, yaw: float = 0.0, parent: Node = null,
		arabic: bool = true, px: float = 0.01) -> Label3D:
	if _dead(parent):
		return null
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if arabic:
		l.language = "ar"
	l.position = pos
	l.rotation_degrees = Vector3(0, yaw, 0)
	_parent_or_gen(parent).add_child(l)
	return l


func _multi(mesh: Mesh, mat: Material, xforms: Array[Transform3D], shadow: bool = false) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	if not shadow:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gen.add_child(mmi)


# ============================================================ environment, sky, lights


func _build_environment() -> void:
	var sky := Sky.new()
	if use_custom_sky_shader and ResourceLoader.exists(SKY_SHADER):
		var sky_mat := ShaderMaterial.new()
		sky_mat.shader = load(SKY_SHADER) as Shader
		var m_basis := Basis.from_euler(Vector3(deg_to_rad(moon_euler_deg.x), deg_to_rad(moon_euler_deg.y), deg_to_rad(moon_euler_deg.z)))
		sky_mat.set_shader_parameter("moon_dir", m_basis.z)
		sky_mat.set_shader_parameter("cloud_cover", cloud_cover)
		sky.sky_material = sky_mat
	else:
		# سما قاهرية: كحلي غامق فوق + سديم برتقالي من إضاءة المدينة عند الأفق + قمر صغير
		var ps := ProceduralSkyMaterial.new()
		ps.sky_top_color = Color(0.015, 0.025, 0.07)
		ps.sky_horizon_color = Color(0.34, 0.2, 0.13)
		ps.sky_curve = 0.14
		ps.ground_bottom_color = Color(0.04, 0.035, 0.04)
		ps.ground_horizon_color = Color(0.3, 0.18, 0.11)
		ps.ground_curve = 0.05
		ps.sun_angle_max = 3.0
		ps.sun_curve = 0.03
		sky.sky_material = ps
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.16, 0.21, 0.36)
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = exposure
	env.fog_enabled = true
	env.fog_light_color = fog_color
	env.fog_density = fog_density
	env.fog_sky_affect = 0.2
	env.glow_enabled = enable_glow
	env.glow_intensity = 0.5
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.5
	env.ssao_enabled = enable_ssao
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.6
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.1
	env.adjustment_contrast = 1.08

	_enhance_env(env)
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	_gen.add_child(we)

	var moon := DirectionalLight3D.new()
	moon.name = "Moonlight"
	moon.rotation_degrees = moon_euler_deg
	moon.light_color = Color(0.55, 0.66, 1.0)
	moon.light_energy = 0.35
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	moon.directional_shadow_max_distance = 90.0
	moon.shadow_bias = 0.06
	moon.shadow_normal_bias = 1.4
	moon.shadow_blur = 1.4
	moon.light_volumetric_fog_energy = 1.0
	_gen.add_child(moon)

	var fill := DirectionalLight3D.new()
	fill.name = "CityGlowFill"
	fill.rotation_degrees = Vector3(-35.0, 0.0, 0.0)
	fill.light_color = Color(0.45, 0.52, 0.8)
	fill.light_energy = 0.12
	fill.shadow_enabled = false
	_gen.add_child(fill)


# ============================================================ graphics: env enhance, probes, globals

func _ensure_globals() -> void:
	# in game the Gfx autoload drives wetness (set_weather); in the editor / without Gfx we set them here
	if get_node_or_null("/root/Gfx") != null:
		return
	var vals := {"wet_level": ground_wetness, "rain_amt": 0.0, "floor_gloss": floor_glossiness}
	for g in vals:
		if ProjectSettings.has_setting("shader_globals/" + String(g)):
			RenderingServer.global_shader_parameter_set(g, vals[g])


## SSR / SSAO / SSIL / HDR glow / volumetric fog. Marks the env so Gfx.enhance_env does not override it.
func _enhance_env(env: Environment) -> void:
	var heavy := _heavy()
	env.ssr_enabled = heavy
	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.25
	env.ssao_enabled = enable_ssao
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.0
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	env.ssao_light_affect = 0.25
	env.ssil_enabled = heavy
	env.ssil_radius = 5.0
	env.ssil_intensity = 0.8
	env.ssil_sharpness = 0.9
	env.glow_enabled = enable_glow
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_intensity = 0.4
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.1
	env.glow_hdr_scale = 1.6
	env.glow_hdr_luminance_cap = 10.0
	env.glow_normalized = false
	var lv := [0.0, 0.5, 1.0, 0.6, 0.8, 0.0, 0.0]
	for i in 7:
		env.set_glow_level(i, lv[i])
	env.volumetric_fog_enabled = heavy and volumetric_fog_density > 0.0
	env.volumetric_fog_density = volumetric_fog_density
	env.volumetric_fog_albedo = Color(0.9, 0.78, 0.66)
	env.volumetric_fog_emission = Color(0.03, 0.02, 0.015)
	env.volumetric_fog_emission_energy = 1.0
	env.volumetric_fog_anisotropy = 0.35
	env.volumetric_fog_length = 96.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_ambient_inject = 0.3
	env.set_meta("gfx", true)


## Static box-projected reflection probes over both platforms + the street (captured once).
func _build_probes() -> void:
	if not reflection_probes or not _heavy():
		return
	var specs: Array = []
	for x in [-93.0, -31.0, 31.0, 93.0]:
		specs.append([Vector3(x, 3.0, -9.5), Vector3(64.0, 14.0, 20.0)])
		specs.append([Vector3(x, 3.0, 16.0), Vector3(64.0, 14.0, 20.0)])
	for x in [-90.0, 0.0, 90.0]:
		specs.append([Vector3(x, 3.0, STREET_DZ + 22.0), Vector3(96.0, 16.0, 34.0)])
	for s in specs:
		var p := ReflectionProbe.new()
		p.position = s[0]
		p.size = s[1]
		p.box_projection = true
		p.interior = false
		p.intensity = 1.0
		p.blend_distance = 4.0
		p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		p.update_mode = ReflectionProbe.UPDATE_ONCE
		_gen.add_child(p)


# ============================================================ ground, tracks

func _build_ground_and_tracks() -> void:
	var ground_mat := _std("ground", _tex_noise("dirt", Color(0.2, 0.19, 0.18), 0.06, 32), Vector2(4, 4))
	for rc in _cut_rect(Rect2(-600.0, -350.0, 600.0 + ROAD_JOIN_X, 700.0)):
		var pm := PlaneMesh.new()
		pm.size = rc.size
		var gi := MeshInstance3D.new()
		gi.mesh = pm
		gi.material_override = ground_mat
		gi.position = Vector3(rc.get_center().x, GROUND_Y - 0.05, rc.get_center().y)
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_gen.add_child(gi)
		_solid(Vector3(rc.get_center().x, GROUND_Y - 0.55, rc.get_center().y), Vector3(rc.size.x, 1.0, rc.size.y))

	# مساران: A (z=0، بيكمل لنفق المترو غرباً) و B (رصيف مقابل بمسافة كبيرة). الزلط قمته y=-0.9.
	var ballast := _std("ballast", _tex_blocks("gravel", Color(0.36, 0.33, 0.3), 0.06, 2, 32, 0.0, false, 0.08), Vector2(2, 2))
	var tx0 := -HALF_LEN - 1.0
	var tx1 := HALF_LEN
	var tlen := tx1 - tx0
	var tcx := (tx0 + tx1) * 0.5
	_box(Vector3(tcx, GROUND_Y - 0.2, 2.9), Vector3(tlen, 0.6, 10.4), ballast, true, null, Vector3.ZERO, false)
	var steel := _metal(Color(0.36, 0.22, 0.16), 0.42, 0.85)
	var sleeper_mat := _flat(Color(0.3, 0.28, 0.27))
	var sleeper_mesh := BoxMesh.new()
	sleeper_mesh.size = Vector3(0.26, 0.14, 2.5)
	var stop_dark := _flat(Color(0.2, 0.2, 0.22))
	var stop_red := _flat(Color(0.7, 0.12, 0.1))
	for tz in [TRACK_A_Z, TRACK_B_Z]:
		var xs: Array[Transform3D] = []
		for i in int(tlen / 0.65):
			xs.append(Transform3D(Basis.IDENTITY, Vector3(tx0 + 0.3 + i * 0.65, GROUND_Y + 0.07, tz)))
		_multi(sleeper_mesh, sleeper_mat, xs)
		for side in [-0.7175, 0.7175]:
			_box(Vector3(tcx, GROUND_Y + 0.22, tz + side), Vector3(tlen, 0.16, 0.07), steel, false, null, Vector3.ZERO, false)
		_box(Vector3(tx1 - 0.6, GROUND_Y + 0.55, tz), Vector3(0.7, 1.1, 2.4), stop_dark, true)
		_box(Vector3(tx1 - 0.94, GROUND_Y + 0.8, tz), Vector3(0.04, 0.5, 2.0), stop_red, false, null, Vector3.ZERO, false)
	# مسار B بيقف عند حيطة الغرب (مصد)
	_box(Vector3(tx0 + 1.6, GROUND_Y + 0.55, TRACK_B_Z), Vector3(0.7, 1.1, 2.4), stop_dark, true)
	_box(Vector3(tx0 + 1.94, GROUND_Y + 0.8, TRACK_B_Z), Vector3(0.04, 0.5, 2.0), stop_red, false, null, Vector3.ZERO, false)

	var wall_h := 12.0
	# حيطة الغرب فيها فتحة لخط المترو (z -2.35..3.85)
	var zlo := PLAT_A_Z0 - 12.4
	var zhi := PLAT_B_Z1 + 25.0
	_solid(Vector3(-HALF_LEN - 1.0, 4.0, (zlo - 2.35) * 0.5), Vector3(2, wall_h, -2.35 - zlo))
	_solid(Vector3(-HALF_LEN - 1.0, 4.0, (3.85 + zhi) * 0.5), Vector3(2, wall_h, zhi - 3.85))
	# the east wall leaves the street open: it is the way out to the ring road
	var gap0 := PLAT_B_Z1 + 0.2
	var gap1 := PLAT_B_Z1 + 17.1
	_solid(Vector3(HALF_LEN + 1.0, 4.0, (zlo + gap0) * 0.5), Vector3(2, wall_h, gap0 - zlo))
	_solid(Vector3(HALF_LEN + 1.0, 4.0, (gap1 + zhi) * 0.5), Vector3(2, wall_h, zhi - gap1))
	_solid(Vector3(0, 4.0, PLAT_A_Z0 - 0.6), Vector3(HALF_LEN * 2.0 + 4.0, wall_h, 1.0))
	_solid(Vector3(0, 4.0, PLAT_B_Z1 + 15.0), Vector3(HALF_LEN * 2.0 + 4.0, wall_h, 1.0))


## يقسم مستطيل (x, z) حوالين فتحة السلم ويرجّع القطع المتبقية (لو الفتحة مش مفعّلة يرجّعه زي ما هو)
func _cut_rect(r: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = [r]
	if not stair_hole_enabled:
		return out
	var holes: Array[Rect2] = [stair_hole]
	holes.append_array(extra_holes)
	for h in holes:
		var nxt: Array[Rect2] = []
		for q in out:
			if not q.intersects(h):
				nxt.append(q)
				continue
			var c := q.intersection(h)
			if c.position.x > q.position.x:
				nxt.append(Rect2(q.position.x, q.position.y, c.position.x - q.position.x, q.size.y))
			if c.end.x < q.end.x:
				nxt.append(Rect2(c.end.x, q.position.y, q.end.x - c.end.x, q.size.y))
			if c.position.y > q.position.y:
				nxt.append(Rect2(c.position.x, q.position.y, c.size.x, c.position.y - q.position.y))
			if c.end.y < q.end.y:
				nxt.append(Rect2(c.position.x, c.end.y, c.size.x, q.end.y - c.end.y))
		out = nxt
	return out


# ============================================================ platforms, walls, fence

func _build_platforms() -> void:
	var yellow := _flat(Color(0.8, 0.62, 0.1))
	var length := HALF_LEN * 2.0
	# كل رصيف = جسم حجر (جدار الحافة) + بلاطة أرضية رفيعة بحافة بارزة 4سم ناحية القضبان
	# → مفيش وش متطابق مع وش تاني = مفيش z-fighting
	for p in [[PLAT_A_Z0, PLAT_A_Z1, 1.0, -2.35], [PLAT_B_Z0, PLAT_B_Z1, -1.0, 8.55]]:
		var z0: float = p[0]
		var z1: float = p[1]
		var edge_dir: float = p[2]
		var zc := (z0 + z1) * 0.5
		var d := z1 - z0
		for rc in _cut_rect(Rect2(-HALF_LEN, z0, length, d)):
			_box(Vector3(rc.get_center().x, -0.51, rc.get_center().y), Vector3(rc.size.x, 0.98, rc.size.y), _m_stone(), false, null, Vector3.ZERO, false)
			_solid(Vector3(rc.get_center().x, -0.5, rc.get_center().y), Vector3(rc.size.x, 1.0, rc.size.y))
		var sz0 := z0 - (0.04 if edge_dir < 0.0 else 0.0)
		var sz1 := z1 + (0.04 if edge_dir > 0.0 else 0.0)
		for rc in _cut_rect(Rect2(-HALF_LEN - 0.04, sz0, length + 0.08, sz1 - sz0)):
			_box(Vector3(rc.get_center().x, -0.025, rc.get_center().y), Vector3(rc.size.x, 0.05, rc.size.y), _m_pave(), false, null, Vector3.ZERO, false)
		var stripe_z: float = p[3]
		for rc in _cut_rect(Rect2(-HALF_LEN, stripe_z - 0.25, length, 0.5)):
			_box(Vector3(rc.get_center().x, 0.01, rc.get_center().y), Vector3(rc.size.x, 0.02, rc.size.y), yellow, false, null, Vector3.ZERO, false)

	_build_track_fence(PLAT_A_Z1 + 0.35)
	_build_track_fence(PLAT_B_Z0 - 0.35)

	# جدار خلف الرصيف A (ملوّن زي الصورة: كريمي + شريط بني)، بيبدأ من حرف المبنى بالظبط
	var cream := _m_cream()
	var stripe := _flat(Color(0.32, 0.17, 0.12))
	var cap := _flat(Color(0.3, 0.2, 0.15))
	var bx := BLD_HALF_W
	var seg_len := HALF_LEN - bx
	for sgn in [-1.0, 1.0]:
		var cx: float = sgn * (bx + seg_len * 0.5)
		_box(Vector3(cx, 1.1, PLAT_A_Z0 - 0.15), Vector3(seg_len, 4.2, 0.3), _m_platform_wall(seg_len, 4.2), true)
		_box(Vector3(cx, 1.2, PLAT_A_Z0 + 0.015), Vector3(seg_len, 0.2, 0.03), stripe, false, null, Vector3.ZERO, false)
		_box(Vector3(cx, 3.25, PLAT_A_Z0 - 0.15), Vector3(seg_len, 0.14, 0.5), cap)

	# جدار + سور حديد خلف الرصيف B (ناحية الشارع)
	var wz := PLAT_B_Z1 + 0.15
	_box(Vector3(0, -0.05, wz), Vector3(length, 1.9, 0.3), _m_platform_wall(length, 1.9), true)
	_box(Vector3(0, 0.45, wz - 0.165), Vector3(length, 0.2, 0.03), stripe, false, null, Vector3.ZERO, false)
	if not _fence_panels(wz, 0.9):
		var rail := _metal(Color(0.14, 0.15, 0.18), 0.35, 0.9)
		_box(Vector3(0, 2.2, wz), Vector3(length, 0.07, 0.07), rail)
		_box(Vector3(0, 1.0, wz), Vector3(length, 0.07, 0.07), rail)
		var bar_mesh := BoxMesh.new()
		bar_mesh.size = Vector3(0.05, 1.3, 0.05)
		var bars: Array[Transform3D] = []
		var n := int(length / 0.22)
		for i in n:
			bars.append(Transform3D(Basis.IDENTITY, Vector3(-HALF_LEN + i * 0.22, 1.6, wz)))
		_multi(bar_mesh, rail, bars)
	_solid(Vector3(0, 1.4, wz), Vector3(length, 3.0, 0.3))
	# ملصقات على جدار A
	for i in 7:
		var px := _rng.randf_range(-HALF_LEN + 6.0, -bx - 1.0) if i % 2 == 0 else _rng.randf_range(bx + 1.0, HALF_LEN - 6.0)
		var pc := Color.from_hsv(_rng.randf(), 0.55, 0.6)
		_box(Vector3(px, 1.8, PLAT_A_Z0 + 0.04), Vector3(0.9, 1.3, 0.02), _flat(pc), false, null, Vector3.ZERO, false)
		_box(Vector3(px, 2.05, PLAT_A_Z0 + 0.06), Vector3(0.7, 0.3, 0.02), _flat(Color(0.9, 0.88, 0.8)), false, null, Vector3.ZERO, false)


# ============================================================ overhead catenary (Line 1 uses overhead wire)
func _build_catenary() -> void:
	var steel := _metal(Color(0.3, 0.32, 0.36), 0.4, 0.9)
	var wire := _metal(Color(0.1, 0.1, 0.11), 0.3, 1.0)
	var x := -HALF_LEN + 4.0
	while x <= HALF_LEN - 3.9:
		_box(Vector3(x, 2.6, 2.9), Vector3(0.24, 7.2, 0.24), steel, true)
		_box(Vector3(x, 5.45, 1.45), Vector3(0.12, 0.14, 3.0), steel)
		_box(Vector3(x, 5.45, 4.55), Vector3(0.12, 0.14, 3.3), steel)
		_box(Vector3(x, 5.0, 5.3), Vector3(0.08, 1.1, 0.08), steel, false, null, Vector3.ZERO, false)
		_box(Vector3(x, 5.0, 0.9), Vector3(0.08, 1.1, 0.08), steel, false, null, Vector3.ZERO, false)
		x += 18.0
	var wlen := HALF_LEN * 2.0 + 1.0
	for tz in [TRACK_A_Z, TRACK_B_Z]:
		_box(Vector3(0, 4.95, tz), Vector3(wlen, 0.06, 0.06), wire, false, null, Vector3.ZERO, false)
		_box(Vector3(0, 5.4, tz), Vector3(wlen, 0.06, 0.06), wire, false, null, Vector3.ZERO, false)
	var hm := BoxMesh.new()
	hm.size = Vector3(0.02, 0.45, 0.02)
	var hs: Array[Transform3D] = []
	var hn := int((HALF_LEN - 4.0) * 2.0 / 6.0) + 1
	for tz in [TRACK_A_Z, TRACK_B_Z]:
		for i in hn:
			hs.append(Transform3D(Basis.IDENTITY, Vector3(-(HALF_LEN - 4.0) + i * 6.0, 5.17, tz)))
	_multi(hm, wire, hs)


# ============================================================ station building (your GLB)

func _build_station_building() -> void:
	if use_glb_building:
		if ResourceLoader.exists(BUILDING_PATH):
			var ps := load(BUILDING_PATH) as PackedScene
			if ps != null:
				_place_glb_building(ps)
				return
		push_warning("MaasraStation: مش لاقي الموديل %s — هستخدم المبنى المبني بالكود" % BUILDING_PATH)

	# ---- مبنى المحطة بالكود: محاور محلية x = عرض | y = ارتفاع | z = للخلف (الواجهة عند z=0)
	var z0 := PLAT_A_Z0
	var h := Node3D.new()
	h.name = "MaasraStationBuilding"
	h.position = Vector3(0, 0, z0)
	_gen.add_child(h)
	var cream := _m_cream()
	var wood := _m_wood()
	var dark := _flat(Color(0.05, 0.04, 0.04))
	var fascia := _std("fascia", _tex_blocks("fascia", Color(0.34, 0.3, 0.27), 0.03, 8, 64, 0.1), Vector2(4, 4))
	var plaster := _std("plaster", _tex_blocks("plaster", Color(0.6, 0.53, 0.4), 0.025, 8, 32), Vector2(2, 2))

	# أرضية/قاعدة المبنى (بنفس بلاط الرصيف عشان الاتصال يبان سلس)
	_bb(h, -BLD_HALF_W, BLD_HALF_W, -1.0, 0.0, -9.0, 0.0, _m_pave(), true, false)

	# 1) الكتلة اليسرى + الشقين الرأسيين
	_two_tone(h, -14.0, -11.4, 6.0, -9.0, 0.0)
	_bb(h, -13.35, -12.95, 1.15, 3.45, -0.02, 0.03, dark, false, false)
	_bb(h, -12.55, -12.1, 1.15, 3.45, -0.02, 0.03, dark, false, false)

	# 2) الكتلة الوسطى: بلاستر + 3 شبابيك بحديد + سور مسنّن + اللوحة
	_two_tone(h, -11.4, -4.5, 5.85, -9.0, 0.0)
	for mx in [-10.9, -8.7, -6.5]:
		_bb(h, mx, mx + 1.9, 5.85, 6.6, -1.0, 0.1, cream)
	for pl in [[-9.475, -8.975], [-7.125, -6.425]]:
		_bb(h, pl[0], pl[1], 0.0, 1.9, -0.3, 0.1, _m_brown())
		_bb(h, pl[0], pl[1], 1.9, 5.9, -0.3, 0.1, cream)
	_bb(h, -11.4, -4.5, 3.25, 3.45, -0.2, 0.06, cream, false)
	for wx in [-10.4, -8.05, -5.5]:
		_win(h, wx, 2.3, 1.85, 1.6)
	_name_plate(h, -8.0, 4.55, 4.8, 1.0)

	# 3) العمود الجانبي
	_two_tone(h, -4.5, -3.0, 5.9, -9.0, 0.12)

	# 4) الجناح الأيمن + مدخل الخروج
	_two_tone(h, -3.0, 1.05, 4.8, -9.0, 0.0)
	_two_tone(h, 7.75, BLD_HALF_W, 4.8, -9.0, 0.0)
	_bb(h, 1.05, 7.75, 3.5, 4.8, -9.0, 0.0, cream)
	_bb(h, 1.05, 7.75, 0.0, 3.5, -9.0, -8.0, cream)
	_win(h, 0.0, 2.1, 0.85, 1.3)
	_win(h, 12.4, 2.3, 1.6, 1.4)
	_name_plate(h, 9.4, 3.9, 2.8, 0.75)
	# إطار الباب الخشب + لافتة خروج
	_bb(h, 1.05, 1.45, 0.0, 3.5, -0.25, 0.15, wood, false)
	_bb(h, 7.35, 7.75, 0.0, 3.5, -0.25, 0.15, wood, false)
	_bb(h, 1.05, 7.75, 3.15, 3.5, -0.25, 0.15, wood, false)
	_bb(h, 3.3, 5.5, 3.2, 3.75, -0.05, 0.22, _flat(Color(0.7, 0.1, 0.1), Color(0.8, 0.1, 0.1), 0.6), false, false)
	_label("خروج", Vector3(4.4, 3.47, 0.23), 48, Color.WHITE, 0.0, h, true, 0.0085)
	# ضلف الباب (مفتوحة)
	var leaf_x := [3.2, 3.95, 4.85, 5.6]
	for i in 4:
		var piv := Node3D.new()
		piv.position = Vector3(leaf_x[i], 0.0, 0.0)
		piv.rotation_degrees.y = 62.0 if i % 2 == 0 else -62.0
		h.add_child(piv)
		_box(Vector3(0.36, 1.6, 0.0), Vector3(0.72, 3.1, 0.06), wood, false, piv, Vector3.ZERO, false)
	# بوابات التذاكر جوه الردهة + إنارة
	var metal := _flat(Color(0.5, 0.52, 0.55))
	var lamp := _flat(Color(0.1, 0.9, 0.4), Color(0.1, 0.9, 0.4), 1.5)
	for gx in [2.0, 2.9, 5.9, 6.8]:
		_bb(h, gx - 0.18, gx + 0.18, 0.0, 1.0, -3.9, -2.5, metal, true, false)
		_bb(h, gx - 0.05, gx + 0.05, 1.0, 1.04, -3.5, -3.3, lamp, false, false)
	_bb(h, 3.2, 5.6, 3.44, 3.5, -4.6, -3.4, _flat(Color(1.0, 0.95, 0.8), Color(1.0, 0.9, 0.7), 2.0), false, false)

	# 5) المظلة المسطحة فوق المدخل + 4 نيون تحتها
	_bb(h, -3.0, BLD_HALF_W, 4.8, 5.95, -9.0, 2.9, fascia, false)
	_bb(h, -3.0, BLD_HALF_W, 4.45, 4.8, -0.05, 2.8, plaster, false, false)
	for tx in [0.85, 4.85, 8.85, 12.85]:
		_tube_light(Vector3(tx, 4.4, z0 + 1.4))
	# الدور العلوي اللي ورا المظلة
	_bb(h, -1.5, 12.5, 5.95, 9.2, -8.5, -3.0, _facade_material(1), false)

	# إضاءة ومساقط نور على الرصيف
	_omni(Vector3(4.4, 3.0, z0 - 3.5), Color(1.0, 0.86, 0.6), 1.8, 10.0)
	_omni(Vector3(4.4, 3.6, z0 + 1.8), Color(1.0, 0.85, 0.6), 2.0, 15.0)
	_omni(Vector3(-8.0, 3.4, z0 + 2.2), Color(1.0, 0.82, 0.55), 1.4, 12.0)
	_pool(Vector3(4.4, 0.05, z0 + 3.0), 16.0, Color(1.0, 0.8, 0.5, 0.3))
	_pool(Vector3(-8.0, 0.05, z0 + 2.5), 12.0, Color(1.0, 0.8, 0.5, 0.18))
	# شجر ورا السور (زي الصورة)
	_tree(Vector3(-17.0, GROUND_Y, z0 - 2.8), 5.5)
	_tree(Vector3(-19.8, GROUND_Y, z0 - 4.0), 4.6)
	_tree(Vector3(18.0, GROUND_Y, z0 - 3.0), 5.0)



func _model_aabb(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != root:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		var bb: AABB = xf * mi.get_aabb()
		if first:
			out = bb
			first = false
		else:
			out = out.merge(bb)
	return out


## يحط MasaraBuilding.glb فعلياً: بيقيس حدود الموديل بنفسه، يوسّطه، يقعده على الأرض (y=0)
## وواجهته على حرف الرصيف A. النود "StationBuilding" تحت Props تقدر تحركه/تدوره/تكبّره بحرية.
func _glb_lights() -> void:
	# الإضاءة بتتحط قدام الواجهة الفعلية (building_front_z) مش على مكان ثابت
	var fz := building_front_z if building_auto_fit else PLAT_A_Z0
	var w := building_width_m if building_auto_fit else 28.0
	var x0 := building_x if building_auto_fit else 0.0
	var warm := Color(1.0, 0.84, 0.58)
	for dx: float in [-0.32, 0.0, 0.32]:
		var lx: float = x0 + w * dx
		_omni(Vector3(lx, 3.6, fz + 2.4), warm, 1.5, 13.0, null, dx == 0.0)
		_pool(Vector3(lx, 0.05, fz + 3.2), 15.0, Color(1.0, 0.8, 0.5, 0.22))
	# لمسة باردة خفيفة من فوق عشان الواجهة تتفصل عن السماء
	_omni(Vector3(x0, 7.2, fz + 5.0), Color(0.7, 0.8, 1.0), 0.5, 18.0)


## يظبط جذر المبنى والموديل والكوليجن بالمتر (width/height/front_z/x). بيشتغل على الجديد وعلى المحفوظ في Props.
func _fit_building(root: Node3D, b: Node3D) -> void:
	var bb := _model_aabb(b)
	if bb.size.length() < 0.001:
		bb = AABB(-B_HALF, B_HALF * 2.0)
	var yaw := deg_to_rad(building_yaw_deg)
	var rot := Basis(Vector3.UP, yaw)
	var swapped := absf(sin(yaw)) > 0.5
	var sy := building_height_m / maxf(bb.size.y, 0.001)
	var sw := building_width_m / maxf(bb.size.z if swapped else bb.size.x, 0.001)
	var sd := building_depth_m / maxf(bb.size.x if swapped else bb.size.z, 0.001)
	var sc := Vector3(sd, sy, sw) if swapped else Vector3(sw, sy, sd)
	var msize := bb.size * sc
	var size := Vector3(msize.z, msize.y, msize.x) if swapped else msize
	var half := size * 0.5
	root.position = Vector3(building_x, building_y_offset, building_front_z - half.z)
	root.rotation = Vector3.ZERO
	root.scale = Vector3.ONE
	b.scale = sc
	b.rotation_degrees = Vector3(0.0, building_yaw_deg, 0.0)
	b.position = Vector3(0.0, half.y, 0.0) - rot * (bb.get_center() * sc)
	_rebuild_building_collision(root, b)


## كوليجن المبنى = Mesh Collider حقيقي (Trimesh) من ميشات الموديل نفسها، بدل البوكس. بيتعمل كل Rebuild (مش بيتحفظ في السين).
func _rebuild_building_collision(root: Node3D, b: Node3D) -> void:
	for c in root.get_children():
		if c is StaticBody3D:  # البوكس القديم
			root.remove_child(c)
			c.queue_free()
	for n in b.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for c in mi.get_children():
			if c is StaticBody3D:
				mi.remove_child(c)
				c.queue_free()
		mi.create_trimesh_collision()
		for c in mi.get_children():
			var body := c as StaticBody3D
			if body != null:
				body.collision_layer = 1
				body.collision_mask = 0


## أساس حجري تحت المبنى (من أرض الشارع -1 لسطح الرصيف 0) عشان مفيش فراغ/طيران بين المبنى والأرض.
func _building_foundation() -> void:
	var d := building_depth_m
	_box(Vector3(building_x, -0.51, building_front_z - d * 0.5), Vector3(building_width_m - 0.1, 0.98, d - 0.1),
			_m_stone(), false, null, Vector3.ZERO, false)


func _place_glb_building(ps: PackedScene) -> void:
	_glb_lights()
	if building_auto_fit:
		_building_foundation()
	var saved_root: Node3D = null
	if _props != null:
		saved_root = _props.find_child("StationBuilding", false, false) as Node3D
	if _reuse_props:
		# المبنى المحفوظ في Props هو اللي بيتستخدم؛ بنظبط مكانه/حجمه بس لو auto_fit
		if building_auto_fit and saved_root != null:
			var sb := saved_root.get_node_or_null("MasaraBuilding") as Node3D
			if sb != null:
				_fit_building(saved_root, sb)
		return
	var b := ps.instantiate() as Node3D
	if b == null:
		return
	b.name = "MasaraBuilding"
	if building_auto_fit:
		var root := _new_prop("StationBuilding", Vector3.ZERO)
		root.add_child(b)
		_fit_building(root, b)
		_apply_ps1_to_model(b)
		return
	var bb := _model_aabb(b)
	if bb.size.length() < 0.001:
		bb = AABB(-B_HALF, B_HALF * 2.0)
	var yaw := deg_to_rad(building_yaw_deg)
	var rot := Basis(Vector3.UP, yaw)
	var size := bb.size * building_scale
	if absf(sin(yaw)) > 0.5:
		size = Vector3(size.z, size.y, size.x)
	var half := size * 0.5
	var root2 := _new_prop("StationBuilding", Vector3(0.0, 0.0, PLAT_A_Z0 - half.z))
	root2.add_child(b)
	b.scale = Vector3.ONE * building_scale
	b.rotation_degrees.y = building_yaw_deg
	b.position = Vector3(0.0, half.y, 0.0) - rot * (bb.get_center() * building_scale)
	_apply_ps1_to_model(b)
	_solid(Vector3(0.0, half.y, 0.0), size, root2)


var _ps1_done: Dictionary = {}


func _is_glass(src: BaseMaterial3D, nm: String, strict: bool) -> bool:
	var words: Array = ["glass"] if strict else ["glass", "window", "windshield", "windscreen"]
	for w in words:
		if nm.contains(String(w)):
			return true
	return src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and src.albedo_color.a < 0.85 and not src.emission_enabled


func _glass_mat(src: BaseMaterial3D) -> ShaderMaterial:
	var g := ShaderMaterial.new()
	g.shader = _shader(GLASS_SHADER)
	var c := src.albedo_color
	g.set_shader_parameter("tint", Color(c.r * 0.3, c.g * 0.3, c.b * 0.3, 1.0))
	return g


## station building (brightness < 0) and glb skyline models (brightness >= 0) -> shader materials
func _model_mat(src: BaseMaterial3D, brightness: float, nm: String) -> ShaderMaterial:
	if _is_glass(src, nm, true):
		return _glass_mat(src)
	var tex: Texture2D = src.albedo_texture
	if brightness >= 0.0:
		var key := "sky_%d" % src.get_instance_id()
		if _mats.has(key):
			return _mats[key] as ShaderMaterial  # shared material = far fewer draw states
		var s := ShaderMaterial.new()
		_mats[key] = s
		s.shader = _shader(SKYLINE_SHADER)
		s.set_shader_parameter("atlas", tex if tex != null else _white)
		s.set_shader_parameter("brightness", brightness)
		return s
	var br := building_brightness
	var m := _lit(tex, Vector2.ONE, Color(br * src.albedo_color.r, br * src.albedo_color.g, br * src.albedo_color.b, 1.0), 0, "building")
	if tex != null:
		m.set_shader_parameter("emission_tex", tex)
		if building_unshaded:
			m.set_shader_parameter("albedo_color", Color(br * 0.2, br * 0.2, br * 0.2, 1.0))
			m.set_shader_parameter("emission_energy", br)
		else:
			m.set_shader_parameter("emission_energy", building_self_light * 0.6)
	return m





func _apply_ps1_to_model(root: Node, brightness: float = -1.0) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		# once per MeshInstance: re-applying replaced the material while it was still in the draw queue
		if _ps1_done.has(mi.get_instance_id()):
			continue
		_ps1_done[mi.get_instance_id()] = true
		for s in mi.mesh.get_surface_count():
			var src_m := mi.get_active_material(s) as BaseMaterial3D
			if src_m == null:
				continue
			var m := _model_mat(src_m, brightness, (src_m.resource_name + " " + String(mi.name)).to_lower())
			if mi.material_override != null:
				mi.material_override = m
			else:
				mi.set_surface_override_material(s, m)


# ============================================================ canopies, lamps, benches, kiosk, signs

func _sign(pos: Vector3, yaw: float) -> void:
	var holder := _new_prop("Sign", pos, yaw)
	var dark := Color(0.07, 0.07, 0.09)
	var board := _env_fit(holder, "sign_maasra", 0, SIGN_W, 0.0, Vector3.ZERO)
	if board != Vector3.ZERO:
		var sy := board.y * 0.5
		var sz := board.z * 0.5 + 0.012
		if sign_model_labels:
			for side in [1.0, -1.0]:
				var ly := 0.0 if side > 0.0 else 180.0
				_label("المعصرة", Vector3(0.72 * side, sy, sz * side), 40, dark, ly, holder, true, 0.0075)
				_label("El Maasra", Vector3(-0.72 * side, sy, sz * side), 30, dark, ly, holder, false, 0.006)
		return
	_box(Vector3.ZERO, Vector3(3.4, 1.0, 0.12), _flat(Color(0.86, 0.85, 0.8), Color(0.9, 0.88, 0.82), 0.2), false, holder, Vector3.ZERO, false)
	_cyl(Vector3.ZERO, 0.3, 0.3, 0.15, _flat(dark), 16, holder, Vector3(90, 0, 0), false)
	_cyl(Vector3.ZERO, 0.22, 0.22, 0.17, _flat(Color(0.75, 0.12, 0.1)), 16, holder, Vector3(90, 0, 0), false)
	_cyl(Vector3.ZERO, 0.08, 0.08, 0.19, _flat(dark), 12, holder, Vector3(90, 0, 0), false)
	for side in [1.0, -1.0]:
		var ry := 0.0 if side > 0.0 else 180.0
		_label("المعصرة", Vector3(0.95 * side, 0.0, 0.075 * side), 56, dark, ry, holder, true, 0.0105)
		_label("El Maasra", Vector3(-0.95 * side, 0.0, 0.075 * side), 40, dark, ry, holder, false, 0.0095)
	_box(Vector3(-1.4, 0.9, 0), Vector3(0.05, 0.8, 0.05), _flat(Color(0.2, 0.2, 0.22)), false, holder, Vector3.ZERO, false)
	_box(Vector3(1.4, 0.9, 0), Vector3(0.05, 0.8, 0.05), _flat(Color(0.2, 0.2, 0.22)), false, holder, Vector3.ZERO, false)



func _bench(pos: Vector3, yaw: float) -> void:
	var hh := _new_prop("Bench", pos, yaw)
	var ps := _load_model(METRO_DIR + "bench.glb")
	if ps != null:
		_glb_fit(hh, ps, Vector3(2.1, 0.95, 0.7), Color(0.9, 0.9, 0.9))
		return
	var conc := _tiled("concrete", _tex_noise("conc", Color(0.4, 0.39, 0.38), 0.05, 32), Vector2(3, 3))
	for sx in [-0.85, 0.85]:
		_box(Vector3(sx, 0.25, 0), Vector3(0.4, 0.5, 0.5), conc, false, hh)
	_box(Vector3(0, 0.55, 0), Vector3(2.1, 0.12, 0.55), conc, false, hh)
	_box(Vector3(0, 0.9, -0.26), Vector3(2.1, 0.55, 0.1), conc, false, hh)
	_solid(Vector3(0, 0.45, 0), Vector3(2.1, 0.9, 0.55), hh)


func _bin(pos: Vector3) -> void:
	var h := _new_prop("Bin", pos)
	var ps := _load_model(METRO_DIR + "trash_can.glb")
	if ps != null:
		_glb_fit(h, ps, Vector3(0.65, 0.9, 0.65), Color(0.9, 0.9, 0.9))
		return
	_cyl(Vector3(0, 0.4, 0), 0.28, 0.24, 0.8, _flat(Color(0.12, 0.3, 0.2)), 10, h)
	_cyl(Vector3(0, 0.82, 0), 0.3, 0.3, 0.06, _flat(Color(0.06, 0.06, 0.07)), 10, h)
	_cyl(Vector3(0, 0.55, 0), 0.275, 0.265, 0.08, _flat(Color(0.8, 0.62, 0.1)), 10, h, Vector3.ZERO, false)


func _globe_lamp(pos: Vector3) -> void:
	var holder := Node3D.new()
	holder.position = pos
	_gen.add_child(holder)
	var fitted := _env_fit(holder, "globe_lamp", 1, GLOBE_H, 0.0, Vector3.ZERO)
	if fitted == Vector3.ZERO:
		var pole := _metal(Color(0.78, 0.8, 0.82), 0.3, 0.95)
		_cyl(Vector3(0, 2.1, 0), 0.07, 0.1, 4.2, pole, 8, holder)
		_box(Vector3(0, 0.1, 0), Vector3(0.5, 0.2, 0.5), _m_stone(), false, holder)
		for gx in [-0.45, 0.45]:
			var mi := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.28
			sm.height = 0.56
			sm.radial_segments = 10
			sm.rings = 5
			mi.mesh = sm
			mi.material_override = _flat(Color(1.0, 0.97, 0.88), Color(1.0, 0.95, 0.8), 1.8)
			mi.position = Vector3(gx, 4.35, 0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mi)
		_box(Vector3(0, 4.15, 0), Vector3(0.9, 0.06, 0.06), pole, false, holder)
	if fitted == Vector3.ZERO:
		fitted = Vector3(0.9, 4.65, 0.5)
	var gxs := fitted.x * GLOBE_FRAC.x
	var gys := fitted.y * GLOBE_FRAC.y
	for s in [-1.0, 1.0]:
		_glow(Vector3(s * gxs, gys, 0), 1.5, Color(1.0, 0.86, 0.62, 0.45), holder)
	_omni(Vector3(0, fitted.y, 0), Color(1.0, 0.82, 0.58), 2.6, 13.0, holder, absf(pos.x) <= 60.0)
	_pool(Vector3(0, 0.035, 0), 7.0, Color(1.0, 0.78, 0.5, 0.16), holder)


## كوبري مشاة معدني فوق المسارين بسلمين (واحد على كل رصيف) — شغل ثابت بيتبني كل مرة (مش Props).
func _build_footbridge() -> void:
	var steel := _metal(Color(0.3, 0.44, 0.6), 0.38, 0.85)
	var deck_m := _flat(Color(0.34, 0.34, 0.36))
	var rail_m := _metal(Color(0.5, 0.31, 0.18), 0.5, 0.6)
	var za := PLAT_A_Z0 + 2.0
	var zb := PLAT_B_Z1 - 0.3
	var zc := (za + zb) * 0.5
	_box(Vector3(BR_X, BR_H - 0.15, zc), Vector3(2.4, 0.3, zb - za), deck_m, true, _gen, Vector3.ZERO, false)
	for cz in [za + 1.5, -3.6, 9.8, zb - 1.5]:
		_box(Vector3(BR_X, 3.05, cz), Vector3(0.5, 6.1, 0.5), _m_stone(), true, _gen)
	# جناب مفتوحة (الجزء الأوسط جمالونات، الأطراف سور خشب عند مدخل السلم)
	var t0 := -5.3
	var t1 := 10.3
	var tl := t1 - t0
	var tc := (t0 + t1) * 0.5
	var bays := int(tl / 1.5)
	var step := tl / float(bays)
	var vm := BoxMesh.new()
	vm.size = Vector3(0.08, 1.4, 0.08)
	var dm := BoxMesh.new()
	dm.size = Vector3(0.07, 0.07, 1.0)
	var vs: Array[Transform3D] = []
	var ds: Array[Transform3D] = []
	var dlen := sqrt(step * step + 1.4 * 1.4)
	var dang := atan2(1.4, step)
	for sx in [-1.15, 1.15]:
		var x: float = BR_X + sx
		_box(Vector3(x, BR_H + 0.05, tc), Vector3(0.12, 0.1, tl), steel, false, _gen, Vector3.ZERO, false)
		_box(Vector3(x, BR_H + 1.45, tc), Vector3(0.14, 0.12, tl), steel, false, _gen, Vector3.ZERO, false)
		_solid(Vector3(x, BR_H + 0.6, tc), Vector3(0.12, 1.2, tl), _gen)
		for i in bays + 1:
			vs.append(Transform3D(Basis.IDENTITY, Vector3(x, BR_H + 0.75, t0 + i * step)))
		for i in bays:
			var a := -dang if i % 2 == 0 else dang
			ds.append(Transform3D(Basis(Vector3.RIGHT, a) * Basis.from_scale(Vector3(1, 1, dlen)), Vector3(x, BR_H + 0.75, t0 + (i + 0.5) * step)))
	_multi(vm, steel, vs)
	_multi(dm, steel, ds)
	# سور مداخل السلم (ركن الهبوط عند كل طرف)
	for seg in [[za, t0], [t1, zb]]:
		var sl: float = absf(seg[1] - seg[0])
		var sc: float = (seg[0] + seg[1]) * 0.5
		_box(Vector3(BR_X - 1.15, BR_H + 0.55, sc), Vector3(0.1, 1.1, sl), rail_m, true, _gen, Vector3.ZERO, false)
	_box(Vector3(BR_X, BR_H + 0.55, za + 0.05), Vector3(2.4, 1.1, 0.1), rail_m, true, _gen, Vector3.ZERO, false)
	_box(Vector3(BR_X, BR_H + 0.55, zb - 0.05), Vector3(2.4, 1.1, 0.1), rail_m, true, _gen, Vector3.ZERO, false)
	_stair(BR_X + 1.2, za + 1.1)
	_stair(BR_X + 1.2, zb - 1.2)


func _stair(xt: float, zc: float) -> void:
	var h := BR_H
	var l := 11.0
	var n := 36
	var w := 2.0
	var rise := h / float(n)
	var run := l / float(n)
	var tread_m := _flat(Color(0.4, 0.38, 0.36))
	var steel := _metal(Color(0.3, 0.44, 0.6), 0.38, 0.85)
	var rail_m := _metal(Color(0.5, 0.31, 0.18), 0.5, 0.6)
	var tm := BoxMesh.new()
	tm.size = Vector3.ONE
	var xs: Array[Transform3D] = []
	for i in n:
		var top := h - i * rise
		xs.append(Transform3D(Basis.from_scale(Vector3(run, 0.08, w)), Vector3(xt + (i + 0.5) * run, top - 0.04, zc)))
	_multi(tm, tread_m, xs)
	var ang := atan2(-h, l)
	var slen := sqrt(l * l + h * h)
	var mid := Vector3(xt + l * 0.5, h * 0.5, zc)
	var nrm := Vector3(h, l, 0.0) / slen
	for sz in [-1.0, 1.0]:
		_box(mid + Vector3(0, -0.15, sz * (w * 0.5)), Vector3(slen, 0.25, 0.1), steel, false, _gen, Vector3(0, 0, rad_to_deg(ang)), false)
		_box(mid + nrm * 0.95 + Vector3(0, 0, sz * (w * 0.5)), Vector3(slen, 0.06, 0.06), rail_m, false, _gen, Vector3(0, 0, rad_to_deg(ang)), false)
		_box(mid + nrm * 0.5 + Vector3(0, 0, sz * (w * 0.5)), Vector3(slen, 0.05, 0.05), rail_m, false, _gen, Vector3(0, 0, rad_to_deg(ang)), false)
	# أرجل دعم كل ~3.7م
	for k in 3:
		var lx := xt + l * (float(k) + 0.5) / 3.0
		var lh := h * (1.0 - (lx - xt) / l)
		for sz in [-1.0, 1.0]:
			_box(Vector3(lx, (lh - 0.3) * 0.5, zc + sz * (w * 0.5)), Vector3(0.2, lh - 0.3, 0.2), steel, false, _gen, Vector3.ZERO, false)
	# كولجن المنحدر (سطح واحد أملس يمشي عليه اللاعب)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(slen + 0.4, 0.2, w)
	cs.shape = sh
	body.add_child(cs)
	body.position = mid - nrm * 0.1
	body.rotation = Vector3(0.0, 0.0, ang)
	_gen.add_child(body)
	# حواجز جانبية على السلم
	for sz in [-1.0, 1.0]:
		var rb := StaticBody3D.new()
		rb.collision_layer = 1
		rb.collision_mask = 0
		var rc := CollisionShape3D.new()
		var rs := BoxShape3D.new()
		rs.size = Vector3(slen, 1.4, 0.1)
		rc.shape = rs
		rb.add_child(rc)
		rb.position = mid + nrm * 0.7 + Vector3(0, 0, sz * (w * 0.5 + 0.05))
		rb.rotation = Vector3(0.0, 0.0, ang)
		_gen.add_child(rb)


func _tube_light(pos: Vector3, flicker: bool = false) -> SpotLight3D:
	var mat := _flat(Color(0.9, 1.0, 0.95), Color(0.85, 1.0, 0.9), 2.2)
	if flicker and flicker_tube:
		mat = mat.duplicate() as ShaderMaterial
		_flicker_mat = mat
	mat.set_shader_parameter("flicker_amount", 0.06)
	var tube := _box(pos, Vector3(1.5, 0.06, 0.22), mat, false, null, Vector3.ZERO, false)
	if flicker and flicker_tube and tube != null:
		tube.name = "FlickerTube"
	_glow(pos + Vector3(0, -0.3, 0), 2.2, Color(0.55, 0.75, 0.65, 0.5))
	var l := SpotLight3D.new()
	l.position = pos + Vector3(0, -0.12, 0)
	l.rotation_degrees = Vector3(-90, 0, 0)
	l.light_color = Color(0.84, 0.95, 1.0)
	l.light_energy = 2.4
	l.spot_range = 7.5
	l.spot_angle = 68.0
	l.spot_angle_attenuation = 1.3
	l.light_specular = lamp_specular
	l.light_volumetric_fog_energy = 1.5
	l.distance_fade_enabled = true
	l.distance_fade_begin = 60.0
	l.distance_fade_length = 20.0
	_parent_or_gen(null).add_child(l)
	return l


func _build_canopies_and_props() -> void:
	var conc := _tiled("concrete", _tex_noise("conc", Color(0.4, 0.39, 0.38), 0.05, 32), Vector2(3, 3))
	var roof_m := _flat(Color(0.22, 0.22, 0.24))
	var cd := 10.0  # عمق المظلة

	# مظلات رصيف B (3 أجزاء على طول الرصيف)
	var bz := PLAT_B_Z0 + 0.2 + cd * 0.5
	for seg in [[-112.0, -52.0], [-32.0, 32.0], [52.0, 112.0]]:
		var a: float = seg[0]
		var b: float = seg[1]
		var mid := (a + b) * 0.5
		_box(Vector3(mid, 4.3, bz), Vector3(b - a, 0.3, cd - 0.4), conc, false)
		_box(Vector3(mid, 4.55, bz), Vector3(b - a, 0.2, cd - 0.2), roof_m, false)
		var cx := a
		while cx <= b + 0.1:
			_box(Vector3(cx, 2.15, bz + cd * 0.5 - 0.6), Vector3(0.4, 4.3, 0.4), conc, true)
			_tube_light(Vector3(cx, 4.1, bz))
			cx += 8.0
		_omni(Vector3(mid, 3.4, bz), Color(0.8, 1.0, 0.9), 0.3, 14.0)
	for sx in [-96.0, -64.0, -32.0, 0.0, 32.0, 64.0, 96.0]:
		_sign(Vector3(sx, 3.4, PLAT_B_Z0 + 0.2), 0.0)

	# مظلتين على رصيف A (بعيد عن ساحة القتال والكوبري)
	var az := PLAT_A_Z1 - 0.3 - cd * 0.5
	var first := true
	for seg in [[-118.0, -72.0], [64.0, 118.0]]:
		var a: float = seg[0]
		var b: float = seg[1]
		var mid := (a + b) * 0.5
		_box(Vector3(mid, 4.0, az), Vector3(b - a, 0.3, cd - 0.4), conc, false)
		_box(Vector3(mid, 4.25, az), Vector3(b - a, 0.2, cd - 0.2), roof_m, false)
		var cx := a
		while cx <= b + 0.1:
			_box(Vector3(cx, 2.0, az - cd * 0.5 + 0.6), Vector3(0.4, 4.0, 0.4), conc, true)
			cx += 6.0
		var nt := int((b - a) / 8.0)
		for k in nt:
			var is_flicker := first and k == int(nt * 0.5)
			var sl := _tube_light(Vector3(a + 4.0 + k * 8.0, 3.8, az), is_flicker)
			if is_flicker:
				_flicker_light = sl
				sl.name = "FlickerLight"
		_omni(Vector3(mid, 3.2, az), Color(1.0, 0.85, 0.6), 0.3, 14.0)
		first = false
		_sign(Vector3(mid + 8.0, 3.2, PLAT_A_Z1 - 1.3), 0.0)

	# إضاءة تعبئة للرصيفين الكبار
	for fx in range(-120, 121, 30):
		_omni(Vector3(float(fx), 3.2, PLAT_A_Z0 + 8.0), Color(0.6, 0.68, 0.9), 0.2, 20.0)
		_omni(Vector3(float(fx), 3.2, PLAT_B_Z0 + 8.0), Color(0.6, 0.68, 0.9), 0.2, 20.0)

	# مقاعد وصناديق زبالة (موديلات المترو)
	for bxp in [-110.0, -96.0, -80.0, -44.0, -30.0, -22.0, 22.0, 36.0, 70.0, 90.0, 110.0]:
		_bench(Vector3(bxp, 0.0, PLAT_A_Z0 + 1.5), 0.0)
	for bxp in [-110.0, -96.0, -80.0, -36.0, -14.0, 16.0, 36.0, 70.0, 90.0, 110.0]:
		_bench(Vector3(bxp, 0.0, PLAT_B_Z1 - 0.7), 180.0)
	for lx in [-118.0, -100.0, -80.0, -52.0, -30.0, -10.0, 10.0, 30.0, 52.0, 80.0, 100.0, 118.0]:
		_globe_lamp(Vector3(lx, 0.0, -2.9))
		_globe_lamp(Vector3(lx, 0.0, PLAT_B_Z0 + 0.5))
	_build_footbridge()
	for bx in [-100.0, -60.0, -18.0, 18.0, 60.0, 100.0]:
		_bin(Vector3(bx, 0.0, PLAT_A_Z0 + 1.0))
	for bx in [-100.0, -60.0, -10.0, 12.0, 60.0, 100.0]:
		_bin(Vector3(bx, 0.0, PLAT_B_Z1 - 0.9))

	# كشك (عنصر مستقل تقدر تحركه)
	var kx := 24.0
	var kz := PLAT_A_Z0 + 2.7
	var kh := _new_prop("Kiosk", Vector3(kx, 0.0, kz))
	if _env_fit(kh, "kiosk_street", 1, KIOSK_H, kiosk_yaw, Vector3.ZERO, true) == Vector3.ZERO \
			and _env_fit(kh, "kiosk_small", 1, KIOSK_H, kiosk_yaw, Vector3.ZERO, true) == Vector3.ZERO:
		_box(Vector3(0, 1.3, 0), Vector3(3.4, 2.6, 2.2), _flat(Color(0.2, 0.42, 0.32)), true, kh)
		_box(Vector3(0, 1.5, 1.12), Vector3(2.5, 1.0, 0.05), _flat(Color(1, 0.8, 0.45), Color(1.0, 0.75, 0.4), 1.6), false, kh, Vector3.ZERO, false)
		_box(Vector3(0, 2.65, 1.7), Vector3(3.9, 0.08, 1.3), _flat(Color(0.7, 0.12, 0.1)), false, kh, Vector3(-10, 0, 0))
		_label("كشك", Vector3(0, 2.35, 1.14), 56, Color(1.0, 0.95, 0.7), 0.0, kh, true, 0.012)
	_omni(Vector3(0, 2.0, 2.0), Color(1.0, 0.75, 0.45), 1.4, 7.0, kh)
	_pool(Vector3(0, 0.03, 2.4), 7.0, Color(1.0, 0.7, 0.4, 0.35), kh)
	var crate := _new_prop("Crate", Vector3(kx + 2.4, 0.0, kz + 0.6))
	if not _env_model(crate, "crate", Vector3(0.9, 0.8, 0.8), true):
		_box(Vector3(0, 0.4, 0), Vector3(0.9, 0.8, 0.8), _tiled("crate", _tex_noise("crate", Color(0.45, 0.3, 0.16), 0.06, 16, 8), Vector2(0.8, 0.8)), true, crate)

	# نخل وشجر ورا جدار الرصيف A
	var bz2 := PLAT_A_Z0 - 1.4
	_palm(Vector3(-22.0, GROUND_Y, bz2), 8.0)
	_palm(Vector3(30.0, GROUND_Y, bz2 - 0.5), 7.0)
	_tree(Vector3(-46.0, GROUND_Y, bz2 - 1.0), 6.0)
	_tree(Vector3(48.0, GROUND_Y, bz2 - 1.5), 5.5)
	_palm(Vector3(-84.0, GROUND_Y, bz2), 7.5)
	_tree(Vector3(-108.0, GROUND_Y, bz2 - 1.0), 6.0)
	_palm(Vector3(80.0, GROUND_Y, bz2), 7.5)
	_tree(Vector3(106.0, GROUND_Y, bz2 - 1.0), 5.8)


func _palm(pos: Vector3, h: float) -> void:
	var bark := _tiled("bark", _tex_noise("bark", Color(0.28, 0.2, 0.13), 0.07, 16, 4), Vector2(1, 1))
	var leaf := _flat(Color(0.1, 0.26, 0.12))
	var root := _new_prop("Palm", pos)
	if _env_fit(root, "palm", 1, h, fposmod(pos.x * 37.0, 360.0)) != Vector3.ZERO:
		return
	_cyl(Vector3(0, h * 0.5, 0), 0.14, 0.28, h, bark, 6, root)
	var crown := Node3D.new()
	crown.position = Vector3(0, h, 0)
	root.add_child(crown)
	for i in 9:
		var piv := Node3D.new()
		piv.rotation_degrees.y = i * 40.0 + _rng.randf_range(-8.0, 8.0)
		crown.add_child(piv)
		_box(Vector3(1.5, -0.25, 0), Vector3(3.0, 0.04, 0.55), leaf, false, piv, Vector3(0, 0, -20.0 - _rng.randf_range(0.0, 12.0)), false)



func _tree(pos: Vector3, h: float) -> void:
	var root := _new_prop("Tree", pos)
	if _env_fit(root, "tree", 1, h, fposmod(pos.x * 53.0, 360.0)) != Vector3.ZERO:
		return
	var bark := _flat(Color(0.2, 0.14, 0.1))
	var leaf := _std("leaf", _tex_blocks("leaf", Color(0.09, 0.24, 0.11), 0.05, 2, 32, 0.0, false, 0.05), Vector2(2, 2))
	_cyl(Vector3(0, h * 0.3, 0), 0.18, 0.3, h * 0.6, bark, 6, root)
	for k in 5:
		if _dead(root):
			_rng.randf_range(-1.0, 1.0)
			_rng.randf_range(-0.9, 0.9)
			continue
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 2.1 - k * 0.22
		sm.height = sm.radius * 1.8
		sm.radial_segments = 8
		sm.rings = 5
		mi.mesh = sm
		mi.material_override = leaf
		mi.position = Vector3(_rng.randf_range(-1.0, 1.0), h * 0.6 + k * 0.7, _rng.randf_range(-0.9, 0.9))
		root.add_child(mi)


# ============================================================ street (Egyptian street at the back of platform B)
func _lamp_post(pos: Vector3, with_light: bool) -> void:
	var h := _new_prop("LampPost", pos)
	var head := Vector3(0, 6.35, 1.6)
	var sz := _env_fit(h, "lamppost", 1, LAMP_H, lamppost_yaw, Vector3.ZERO)
	if sz == Vector3.ZERO:
		var metal := _metal(Color(0.2, 0.21, 0.23), 0.4, 0.85)
		_box(Vector3(0, 2.75, 0), Vector3(0.16, 7.5, 0.16), metal, false, h)
		_box(Vector3(0, 6.45, 0.8), Vector3(0.1, 0.1, 1.7), metal, false, h)
		_box(head, Vector3(0.7, 0.14, 0.38), _flat(Color(1, 0.65, 0.3), Color(1.0, 0.62, 0.25), 2.0), false, h, Vector3.ZERO, false)
	if sz != Vector3.ZERO:
		var arm := Vector3((LAMP_HEAD_FRAC.x - 0.5) * sz.x, LAMP_HEAD_FRAC.y * sz.y, 0.0)
		head = Basis(Vector3.UP, deg_to_rad(lamppost_yaw)) * arm + Vector3(0, 0, lamppost_arm_offset)
	_glow(head + Vector3(0, -0.2, 0), 4.0, Color(1.0, 0.6, 0.25, 0.7), h)
	_pool(Vector3(head.x, 0.09, head.z + 0.5), 12.0, Color(1.0, 0.55, 0.22, 0.45), h)
	if with_light:
		_omni(head + Vector3(0, -0.6, 0), Color(1.0, 0.62, 0.3), 2.2, 15.0, h, true)






func _shop(x: float, z: float, width: float, name_ar: String, glow: Color) -> void:
	var base := GROUND_Y + 0.25
	var holder := Node3D.new()
	holder.position = Vector3(x, base, z)
	_gen.add_child(holder)
	if _env_model(holder, "shop_front", Vector3(width, 3.0, 1.4), false, Vector3.ZERO, 180.0):
		if shop_model_labels:
			_label(name_ar, Vector3(x, base + 2.6, z - 0.35), 48, Color.WHITE, 180.0, null, true, 0.011)
	else:
		holder.queue_free()
		_box(Vector3(x, 1.4, z), Vector3(width, 3.0, 0.5), _flat(Color(0.08, 0.08, 0.1)), false, null, Vector3.ZERO, false)
		_box(Vector3(x, 1.2, z - 0.28), Vector3(width * 0.8, 1.8, 0.05), _flat(glow, glow, 1.5), false, null, Vector3.ZERO, false)
		_box(Vector3(x, 2.85, z - 0.28), Vector3(width * 0.9, 0.65, 0.1), _flat(Color(0.12, 0.12, 0.14), glow, 0.6), false, null, Vector3.ZERO, false)
		_label(name_ar, Vector3(x, 2.85, z - 0.35), 48, Color.WHITE, 180.0, null, true, 0.011)
	_pool(Vector3(x, GROUND_Y + 0.31, z - 2.0), width * 1.1, Color(glow.r, glow.g, glow.b, 0.25))


func _build_street() -> void:
	var pb := PLAT_B_Z1
	var rtex: Texture2D = road_texture if road_texture != null else _find_road_tex()
	var asphalt: ShaderMaterial
	if rtex != null:
		asphalt = _std("asphalt_tex", rtex, Vector2(road_tile, road_tile))
	else:
		asphalt = _tiled("asphalt", _tex_noise("asphalt", Color(0.12, 0.12, 0.13), 0.04, 32), Vector2(4, 4))
	var curb := _tiled("sidewalk", _tex_noise("sidewalk", Color(0.38, 0.37, 0.36), 0.04, 32, 16), Vector2(2, 2))
	# رصيف قريب 2.2 م | أسفلت 12 م (حارتين + ركنة) | رصيف بعيد 2.5 م
	_box(Vector3(0, GROUND_Y - 0.05, pb + 8.5), Vector3(STREET_LEN, 0.1, 12.0), asphalt, true, null, Vector3.ZERO, false)
	_box(Vector3(0, GROUND_Y + 0.125, pb + 1.4), Vector3(STREET_LEN, 0.25, 2.2), curb, true, null, Vector3.ZERO, false)
	_box(Vector3(0, GROUND_Y + 0.125, pb + 15.75), Vector3(STREET_LEN, 0.25, 2.5), curb, true, null, Vector3.ZERO, false)
	if road_dashes:
		var dm := BoxMesh.new()
		dm.size = Vector3(2.2, 0.01, 0.15)
		var ds: Array[Transform3D] = []
		for i in int(STREET_LEN / 6.0):
			ds.append(Transform3D(Basis.IDENTITY, Vector3(-STREET_LEN * 0.5 + 3.0 + i * 6.0, GROUND_Y + 0.07, pb + 8.5)))
		_multi(dm, _flat(Color(0.75, 0.7, 0.4)), ds)

	for lx in [-110.0, -88.0, -66.0, -44.0, -22.0, 0.0, 22.0, 44.0, 66.0, 88.0, 110.0]:
		_lamp_post(Vector3(lx, GROUND_Y, pb + 1.4), absf(lx) == 22.0 or absf(lx) == 66.0)

	if code_shops:
		var shops: Array = [
			["صيدلية", Color(0.3, 1.0, 0.5)], ["سوبر ماركت", Color(1.0, 0.85, 0.5)], ["كشري", Color(1.0, 0.6, 0.35)],
			["مكتبة", Color(0.7, 0.85, 1.0)], ["ورشة", Color(1.0, 0.9, 0.6)], ["عصير قصب", Color(0.6, 1.0, 0.6)],
		]
		for i in shops.size():
			_shop(-37.0 + i * 15.0, pb + 16.9, 8.0, shops[i][0], shops[i][1])
	for px in [-100.0, -50.0, -26.0, 34.0, 52.0, 100.0]:
		_palm(Vector3(px, GROUND_Y, pb + 15.75), _rng.randf_range(6.5, 8.5))


func _find_road_tex() -> Texture2D:
	for p in ROAD_PATHS:
		if ResourceLoader.exists(p):
			return load(p) as Texture2D
	return null


func _load_model(path: String) -> PackedScene:
	if ResourceLoader.exists(path):
		return load(path) as PackedScene
	return null


## Env prop from ENV_DIR. Returns false if the file is missing (caller builds the code shape).
func _env_model(holder: Node3D, file: String, target: Vector3, collide: bool = false,
		offset: Vector3 = Vector3.ZERO, yaw: float = 0.0, auto_orient: bool = false) -> bool:
	var ps := _load_model(ENV_DIR + file + ".glb")
	if ps == null:
		return false
	if _dead(holder):
		return true
	var fin := _glb_fit(holder, ps, target, Color(0.9, 0.9, 0.9), collide, auto_orient)
	if fin == Vector3.ZERO:
		return false
	for c in holder.get_children():
		var n := c as Node3D
		if n != null and n.scene_file_path != "":
			n.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), offset) * n.transform
	return true


## GLB prop scaled UNIFORMLY so its [axis] size == value (0=X width, 1=Y height, 2=Z depth).
## Keeps the model proportions, sits it on y=0, and returns the fitted size (ZERO if the file is missing).
func _env_fit(holder: Node3D, file: String, axis: int, value: float, yaw: float = 0.0,
		offset: Vector3 = Vector3.ZERO, collide: bool = false) -> Vector3:
	var ps := _load_model(ENV_DIR + file + ".glb")
	if ps == null or _dead(holder):
		return Vector3.ZERO
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return Vector3.ZERO
	var bb := _model_aabb(inst)
	var raw := bb.size
	var ref := raw.x if axis == 0 else (raw.y if axis == 1 else raw.z)
	if ref < 0.001:
		inst.free()
		return Vector3.ZERO
	var sc := value / ref
	var spin := Basis(Vector3.UP, deg_to_rad(yaw))
	var c := bb.get_center()
	inst.basis = spin * Basis.from_scale(Vector3.ONE * sc)
	inst.position = spin * (-Vector3(c.x, bb.position.y, c.z) * sc) + offset
	holder.add_child(inst)
	_apply_lit_to_model(inst, Color(0.9, 0.9, 0.9), "prop")
	var fin := raw * sc
	if collide:
		var cs := fin
		if absf(fposmod(yaw, 180.0) - 90.0) < 1.0:
			cs = Vector3(fin.z, fin.y, fin.x)
		_solid(Vector3(0.0, fin.y * 0.5, 0.0), cs, holder)
	return fin


## Repeats fence_panel.glb along the whole platform (one MultiMesh per mesh).
func _fence_panels(z: float, base_y: float) -> bool:
	var ps := _load_model(ENV_DIR + "fence_panel.glb")
	if ps == null:
		return false
	var inst := ps.instantiate() as Node3D
	var bb := _model_aabb(inst)
	if bb.size.y < 0.001:
		inst.free()
		return false
	var rot := Basis(Vector3.UP, PI * 0.5) if bb.size.z > bb.size.x else Basis.IDENTITY
	var sc := Vector3(2.0 / maxf(maxf(bb.size.x, bb.size.z), 0.001), 1.3 / bb.size.y, 1.0)
	var c := bb.get_center()
	var norm := Transform3D(Basis.from_scale(sc) * rot, Vector3.ZERO)
	norm.origin = -(norm.basis * Vector3(c.x, bb.position.y, c.z))
	var count := int(HALF_LEN * 2.0 / 2.0)
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var rel := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != inst:
			if cur is Node3D:
				rel = (cur as Node3D).transform * rel
			cur = cur.get_parent()
		var mesh := mi.mesh.duplicate() as Mesh
		for k in mesh.get_surface_count():
			var src := mi.get_active_material(k) as BaseMaterial3D
			if src != null:
				mesh.surface_set_material(k, _prop_mat(src, Color(0.9, 0.9, 0.9), "prop", "fence"))
		var xfs: Array[Transform3D] = []
		for i in count:
			xfs.append(Transform3D(Basis.IDENTITY, Vector3(-HALF_LEN + 1.0 + i * 2.0, base_y, z)) * norm * rel)
		_multi(mesh, null, xfs, true)
	inst.free()
	return true


## يحط موديل GLB جوه holder: بيتكبّر/يتصغّر ليدخل في target، يقعد على الأرض ومتوسّط، ويتضاف له تصادم بوكس.
## auto_orient = يلف الموديل 90 لو طوله على المحور الغلط (للعربيات). بيرجّع المقاس النهائي.
func _glb_fit(holder: Node3D, ps: PackedScene, target: Vector3, tint: Color, collide: bool = true, auto_orient: bool = false) -> Vector3:
	if holder == null or ps == null or _dead(holder):
		return Vector3.ZERO
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return Vector3.ZERO
	var bb := _model_aabb(inst)
	if bb.size.y < 0.001:
		inst.free()
		return Vector3.ZERO
	var bsz := bb.size
	var rot := Basis.IDENTITY
	if auto_orient and ((bsz.x > bsz.z) != (target.x > target.z)):
		rot = Basis(Vector3.UP, deg_to_rad(90.0))
		bsz = Vector3(bsz.z, bsz.y, bsz.x)
	var sc := minf(minf(target.x / maxf(bsz.x, 0.001), target.y / maxf(bsz.y, 0.001)), target.z / maxf(bsz.z, 0.001))
	var c := bb.get_center()
	inst.basis = rot * Basis.from_scale(Vector3.ONE * sc)
	inst.position = -(rot * Vector3(c.x, bb.position.y, c.z)) * sc
	holder.add_child(inst)
	_apply_lit_to_model(inst, tint, "vehicle" if String(holder.name).begins_with("Vehicle") else "prop")
	holder.set_meta("lit_tint", tint)
	var fin := bsz * sc
	if collide:
		_solid(Vector3(0.0, fin.y * 0.5, 0.0), fin, holder)
	return fin


## خامات PS1 مضاءة (مش Unshaded) لموديلات العناصر: فلتر nearest + لون tint
## props / vehicles: ps1_lit (vehicles: clear-coat-like paint + ps1_glass windows)
func _prop_mat(src: BaseMaterial3D, tint: Color, kind: String, nm: String) -> ShaderMaterial:
	if kind == "vehicle" and _is_glass(src, nm, false):
		return _glass_mat(src)
	var tex: Texture2D = src.albedo_texture
	var c := src.albedo_color
	var m := _lit(tex, Vector2.ONE, Color(c.r * tint.r, c.g * tint.g, c.b * tint.b, 1.0), 0, "prop")
	m.set_shader_parameter("snap_grid", _snap())
	m.set_shader_parameter("dust_base_y", GROUND_Y if kind == "vehicle" else 0.0)
	if kind == "vehicle":
		var tire := false
		for w in ["tire", "tyre", "wheel", "rubber"]:
			if nm.contains(w):
				tire = true
		if tire:
			m.set_shader_parameter("roughness", 1.0)
			m.set_shader_parameter("specular_strength", 0.15)
		else:
			m.set_shader_parameter("metallic", 0.35)
			m.set_shader_parameter("roughness", 0.3)
			m.set_shader_parameter("specular_strength", 1.2)
			m.set_shader_parameter("rim_strength", 0.22)
	if src.emission_enabled:
		m.set_shader_parameter("emission_tex", src.emission_texture if src.emission_texture != null else _white)
		m.set_shader_parameter("emission_tint", src.emission)
		m.set_shader_parameter("emission_energy", src.emission_energy_multiplier)
	return m


func _apply_lit_to_model(root: Node, tint: Color, kind: String = "prop") -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src_m := mi.get_active_material(s) as BaseMaterial3D
			if src_m == null:
				continue
			var m := _prop_mat(src_m, tint, kind, (src_m.resource_name + " " + String(mi.name)).to_lower())
			if mi.material_override != null:
				mi.material_override = m
			else:
				mi.set_surface_override_material(s, m)


func _vehicle_scene(kind: String, exported: PackedScene) -> PackedScene:
	if exported != null:
		return exported
	for d in VEH_DIRS:
		for n in VEH_NAMES[kind]:
			var p: String = d + String(n) + ".glb"
			if ResourceLoader.exists(p):
				return load(p) as PackedScene
	return null


func _vehicle(ps: PackedScene, size: Vector3, pos: Vector3, yaw: float, tint: Color) -> void:
	if ps == null:
		return
	var h := _new_prop("Vehicle", pos, yaw + vehicle_yaw_offset)
	_glb_fit(h, ps, size, tint, true, true)


## مرور ثابت من موديلات GLB (car / microbus / tuktuk): ركنة قدام الرصيف + حارتين + ركنة بعيدة. مفيش عربيات بالكود.
func _build_traffic() -> void:
	if traffic_count <= 0:
		return
	var scenes: Array[PackedScene] = [
		_vehicle_scene("car", car_scene), _vehicle_scene("microbus", microbus_scene), _vehicle_scene("tuktuk", tuktuk_scene),
	]
	var sizes: Array[Vector3] = [Vector3(1.8, 1.5, 4.2), Vector3(1.95, 2.0, 4.9), Vector3(1.3, 1.8, 2.7)]
	var tints: Array[Color] = [
		Color(1, 1, 1), Color(0.8, 0.85, 1.0), Color(1.0, 0.9, 0.7), Color(0.75, 0.75, 0.78), Color(1.0, 0.8, 0.8),
	]
	var fallback := -1
	for j in scenes.size():
		if scenes[j] != null:
			fallback = j
			break
	if fallback < 0:
		push_warning("MaasraStation: مفيش موديلات عربيات (car / microbus / tuktuk) — الشارع هيفضل فاضي. اسحبهم في Street Vehicles.")
		return
	# [z بعد رصيف B, yaw (الواجهة +Z في الموديل), احتمال وجود عربية في الخانة]
	var lanes := [[3.8, -90.0, 0.55], [13.2, 90.0, 0.55]]   # parked only; the middle lanes are live traffic
	var per_lane := int(ceil(traffic_count / 4.0))
	var vr := RandomNumberGenerator.new()
	vr.seed = rng_seed + 4242
	for lane in lanes:
		var x := -150.0 + vr.randf_range(0.0, 10.0)
		var made := 0
		while x < 150.0 and made < per_lane:
			var roll := vr.randf()
			var k := 0 if roll < 0.5 else (1 if roll < 0.8 else 2)
			if scenes[k] == null:
				k = fallback
			var tint: Color = tints[vr.randi() % tints.size()]
			var gap := vr.randf_range(16.0, 34.0)
			if vr.randf() <= float(lane[2]):
				_vehicle(scenes[k], sizes[k], Vector3(x, GROUND_Y, PLAT_B_Z1 + float(lane[0])), float(lane[1]), tint)
				made += 1
			x += gap


# ============================================================ skyline: عمارات القاهرة (طوب أحمر، تكييفات، خزانات سطح)


func _facade_material(variant: int) -> ShaderMaterial:
	var key := "facade_mat_%d" % variant
	if _mats.has(key):
		return _mats[key] as ShaderMaterial
	var walls: Array[Color] = [
		Color(0.5, 0.41, 0.3), Color(0.52, 0.36, 0.2), Color(0.36, 0.36, 0.39),
		Color(0.5, 0.33, 0.29), Color(0.42, 0.18, 0.13), Color(0.34, 0.4, 0.33),
	]
	var pair := _tex_facade(variant, walls[variant % walls.size()].darkened(0.4), variant % walls.size() == 4)
	var b := skyline_brightness
	return _std(key, pair[0] as Texture2D, Vector2(12.8, 24.0), pair[1] as Texture2D, window_glow * 0.8, true, Color(b, b, b * 1.05))


## يحط موديل عمارة GLB مكان بلوك: بيتقاس تلقائياً، يتوسّط، يقعد على الأرض ويبص ناحية المحطة.
## موديلات العمارات: لو skyline_models فاضية في الـ Inspector بيستخدم building_01.glb و building_02.glb
func _skyline_scenes() -> Array[PackedScene]:
	var out: Array[PackedScene] = []
	for ps in skyline_models:
		if ps != null:
			out.append(ps)
	if out.is_empty():
		for path in SKYLINE_PATHS:
			var res := load(path) as PackedScene
			if res != null:
				out.append(res)
	return out


func _place_skyline_model(ps: PackedScene, x: float, z: float, w: float, d: float, h: float) -> bool:
	if ps == null:
		return false
	var yaw := snappedf(rad_to_deg(atan2(-x, -z)), 90.0) + skyline_model_yaw_offset
	var holder := _new_prop("Building", Vector3(x, GROUND_Y - 0.5, z), yaw)
	if _reuse_props and _reuse_skyline:
		return true
	var inst := ps.instantiate() as Node3D
	if inst == null:
		holder.queue_free()
		return false
	inst.name = "SkylineModel"
	var bb := _model_aabb(inst)
	if bb.size.y < 0.001:
		inst.free()
		holder.queue_free()
		return false
	var swap := absf(sin(deg_to_rad(yaw))) > 0.5
	var fw := (d if swap else w) - 0.2
	var fd := (w if swap else d) - 0.2
	var r := RandomNumberGenerator.new()  # own RNG: keeps the city layout sequence unchanged
	r.seed = hash(Vector2(x, z))
	# width fills the lot, depth/height stay within a small stretch so windows keep their shape
	var sx := fw / maxf(bb.size.x, 0.001) * skyline_model_scale
	var sz := clampf(fd / maxf(bb.size.z, 0.001), sx * 0.7, sx * 1.3)
	var total := h * r.randf_range(0.8, 1.3)
	var stacks := clampi(roundi(total / (bb.size.y * sx)), 1, 6)
	var sy := clampf(total / (float(stacks) * bb.size.y), sx * 0.7, sx * 1.45)
	holder.position += holder.basis.z * r.randf_range(-1.2, 1.2)  # uneven street line
	var c := bb.get_center()
	var y := 0.0
	var shrink := 1.0
	for i in stacks:
		var part: Node3D = inst if i == 0 else ps.instantiate() as Node3D
		part.name = "SkylineModel"
		# towers step back near the top
		if stacks >= 3 and i >= stacks - 2:
			shrink *= r.randf_range(0.72, 0.9)
		var sc := Vector3(sx * shrink, sy, sz * shrink)
		part.scale = sc
		part.position = Vector3(-c.x * sc.x, y - bb.position.y * sc.y, -c.z * sc.z)
		holder.add_child(part, true)
		_apply_ps1_to_model(part, skyline_brightness)
		for m in part.find_children("*", "MeshInstance3D", true, false):
			(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # far away: no shadows
		y += bb.size.y * sy * 0.985
	return true


# ============================================================ عمارات مصرية بالكود (بنفس أطلس الـ glb)
#
# كل عمارة = ArrayMesh واحد (سطح للحيطان + سطح للشبابيك المنوّرة) بـ UV من نفس أطلس building_02_0.png:
# محلات بشتر حديد وتندات مقلمة، بلكونات، كرانيش، أدوار علوية بشبابيك، دور أخير طوب أحمر على المسلّح (تحت التشطيب)،
# خزانات مياه، أطباق دش، غرف سطح، تكييفات. الأرقام دي إحداثيات بالـ pixel على الأطلس (2048×2048) — عدّلها لو الأطلس اتغير.

const ATLAS_PX := 2048.0
const R_WALL := Rect2(660, 1630, 310, 120)      # حيطة بيج سادة
const R_WIN_A := Rect2(16, 30, 68, 66)          # شباك بإطار (ضلفتين)
const R_WIN_B := Rect2(96, 30, 68, 66)
const R_WIN_W := Rect2(828, 30, 80, 66)         # شباك عريض
const R_SHUTTER := Rect2(30, 690, 290, 100)     # شتر حديد
const R_AWN := Rect2(1722, 402, 170, 22)        # تندة أحمر/أبيض
const R_CONC := Rect2(950, 870, 350, 150)       # خرسانة رمادي
const R_DARK := Rect2(30, 1620, 540, 380)       # بني غامق سادة
const R_LIGHT := Rect2(1130, 1660, 60, 220)     # بياض/جير فاتح
# مكان الزجاج جوه كل تايل شباك (نسب من 0 لـ 1، من فوق/شمال) — بيتستخدم لوضع النور الليلي
const WIN_TILES: Array[Rect2] = [R_WIN_A, R_WIN_B, R_WIN_W]
const WIN_FRAC: Array[Rect2] = [Rect2(0.09, 0.14, 0.62, 0.68), Rect2(0.11, 0.14, 0.66, 0.68), Rect2(0.12, 0.14, 0.76, 0.68)]
const EGY_TINTS: Array[Color] = [
	Color(1.0, 0.96, 0.88), Color(1.0, 0.88, 0.8), Color(0.92, 0.92, 0.95),
	Color(1.0, 0.92, 0.72), Color(0.95, 0.82, 0.78), Color(0.88, 0.95, 0.88),
]
const EGY_SIGN_COLS: Array[Color] = [
	Color(0.85, 0.22, 0.2), Color(0.22, 0.5, 0.8), Color(0.9, 0.78, 0.22), Color(0.22, 0.6, 0.32), Color(0.9, 0.9, 0.85),
]
const EGY_FLOOR_H := 3.3
const EGY_GROUND_H := 4.4


## مخزن ميش بسيط (مواضع/UV/ألوان/فهارس)
class EgyBuf:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var nrm := PackedVector3Array()
	var idx := PackedInt32Array()

	## p0 تحت-شمال، p1 تحت-يمين، p2 فوق-يمين، p3 فوق-شمال (من برة)
	func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, u: Rect2, col: Color) -> void:
		var b := v.size()
		v.append(p0)
		v.append(p1)
		v.append(p2)
		v.append(p3)
		uv.append(Vector2(u.position.x, u.end.y))
		uv.append(u.end)
		uv.append(Vector2(u.end.x, u.position.y))
		uv.append(u.position)
		var n := (p1 - p0).cross(p3 - p0).normalized()
		for i in 4:
			c.append(col)
			nrm.append(n)
		idx.append_array(PackedInt32Array([b, b + 2, b + 1, b, b + 3, b + 2]))

	func tri(p0: Vector3, p1: Vector3, p2: Vector3, u: Rect2, col: Color) -> void:
		var b := v.size()
		v.append(p0)
		v.append(p1)
		v.append(p2)
		uv.append(u.position)
		uv.append(Vector2(u.end.x, u.position.y))
		uv.append(u.end)
		var n := (p2 - p0).cross(p1 - p0).normalized()
		for i in 3:
			c.append(col)
			nrm.append(n)
		idx.append_array(PackedInt32Array([b, b + 1, b + 2]))

	func box(a: Vector3, b: Vector3, u: Rect2, col: Color) -> void:
		var x0 := minf(a.x, b.x)
		var x1 := maxf(a.x, b.x)
		var y0 := minf(a.y, b.y)
		var y1 := maxf(a.y, b.y)
		var z0 := minf(a.z, b.z)
		var z1 := maxf(a.z, b.z)
		quad(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), u, col)
		quad(Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0), u, col)
		quad(Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), u, col)
		quad(Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), u, col)
		quad(Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0), u, col)
		quad(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1), u, col)


func _uvr(rc: Rect2) -> Rect2:
	return Rect2((rc.position + Vector2(1.0, 1.0)) / ATLAS_PX, (rc.size - Vector2(2.0, 2.0)) / ATLAS_PX)


func _cm(col: Color, k: float) -> Color:
	return Color(col.r * k, col.g * k, col.b * k, 1.0)


## جزء عشوائي من منطقة الأطلس بكثافة بكسلات ثابتة تقريباً (≈23 بكسل/متر زي تايل الشباك)
func _egy_wall_uv(r: RandomNumberGenerator, wm: float, hm: float) -> Rect2:
	var sz := Vector2(minf(wm * 23.0, R_WALL.size.x - 4.0), minf(hm * 23.0, R_WALL.size.y - 4.0))
	var pos := R_WALL.position + Vector2(r.randf() * (R_WALL.size.x - sz.x), r.randf() * (R_WALL.size.y - sz.y))
	return _uvr(Rect2(pos, sz))


## أطلس العمارات: (1) egyptian_atlas من الـ Inspector (2) أكتر خامة مليانة في موديلات الـ glb (3) خامة بديلة بالكود
func _egy_atlas() -> Texture2D:
	if _mats.has("egy_atlas"):
		return _mats["egy_atlas"] as Texture2D
	var tex: Texture2D = egyptian_atlas
	if tex == null:
		tex = _atlas_from_models()
	if tex == null:
		var pair := _tex_facade(0, Color(0.2, 0.16, 0.12), false)
		tex = pair[0] as Texture2D
	_mats["egy_atlas"] = tex
	return tex


func _atlas_from_models() -> Texture2D:
	var best: Texture2D = null
	var best_fill := 0.0
	for ps in _skyline_scenes():
		var inst := ps.instantiate()
		if inst == null:
			continue
		for n in inst.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			for s in mi.mesh.get_surface_count():
				var bm := mi.mesh.surface_get_material(s) as BaseMaterial3D
				if bm == null or bm.albedo_texture == null:
					continue
				var f := _tex_fill(bm.albedo_texture)
				if f > best_fill:
					best_fill = f
					best = bm.albedo_texture
		inst.free()
	return best if best_fill > 0.6 else null


## نسبة البكسلات غير السودا (الأطلس الكامل ≈ مليان، شريط building_01 شبه فاضي)
func _tex_fill(tex: Texture2D) -> float:
	var img := tex.get_image()
	if img == null or img.is_empty():
		return 0.0
	if img.is_compressed():
		img.decompress()
	if img.get_width() < 1024:
		return 0.0
	var cnt := 0
	for yi in 24:
		for xi in 24:
			var px := int((float(xi) + 0.5) / 24.0 * float(img.get_width()))
			var py := int((float(yi) + 0.5) / 24.0 * float(img.get_height()))
			var col := img.get_pixel(px, py)
			if col.r + col.g + col.b > 0.06:
				cnt += 1
	return float(cnt) / 576.0


func _egy_material() -> ShaderMaterial:
	if _mats.has("egy_mat"):
		return _mats["egy_mat"] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader(SKYLINE_SHADER)
	m.set_shader_parameter("atlas", _egy_atlas())
	m.set_shader_parameter("brightness", skyline_brightness)
	_mats["egy_mat"] = m
	return m


## lit windows of the procedural buildings: HDR emissive, per-window brightness variation + TV flicker
func _egy_lit_material() -> ShaderMaterial:
	if _mats.has("egy_lit"):
		return _mats["egy_lit"] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader(EMIT_SHADER)
	m.set_shader_parameter("use_vertex_color", true)
	m.set_shader_parameter("energy", clampf(window_glow, 0.6, 1.6) * 2.8)
	m.set_shader_parameter("interior", 0.5)
	m.set_shader_parameter("lights_off", 0.0)
	m.set_shader_parameter("cell_size", 3.3)
	m.set_shader_parameter("cell_variation", 0.45)
	m.set_shader_parameter("tv_flicker", 0.35)
	m.set_shader_parameter("fresnel_boost", 0.0)
	_mats["egy_lit"] = m
	return m


func _egy_commit(mesh: ArrayMesh, buf: EgyBuf, mat: Material) -> void:
	if buf.v.size() == 0:
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = buf.v
	arr[Mesh.ARRAY_TEX_UV] = buf.uv
	arr[Mesh.ARRAY_COLOR] = buf.c
	arr[Mesh.ARRAY_NORMAL] = buf.nrm
	arr[Mesh.ARRAY_INDEX] = buf.idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


func _egy_attach(holder: Node3D, p: Dictionary) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "EgyBuilding"
	mi.set_meta("egy_mesh", true)  # الميش بيتعاد بناؤه من الـ meta، فمش بنحفظه في السين
	mi.mesh = _egy_build_mesh(p)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)


## شبكة حيطان (جوانب/ضهر) بخلايا ~6م وجزء عشوائي من الحيطة في كل خلية
func _egy_grid(B: EgyBuf, r: RandomNumberGenerator, p0: Vector3, ud: Vector3, vd: Vector3, col: Color) -> void:
	if ud.length() < 0.1 or vd.length() < 0.1:
		return
	var nu := maxi(1, roundi(ud.length() / 6.0))
	var nv := maxi(1, roundi(vd.length() / 6.0))
	var du := ud / float(nu)
	var dv := vd / float(nv)
	for i in nu:
		for j in nv:
			var a := p0 + du * float(i) + dv * float(j)
			B.quad(a, a + du, a + du + dv, a + dv, _egy_wall_uv(r, du.length(), dv.length()), _cm(col, r.randf_range(0.92, 1.0)))


func _egy_build_mesh(p: Dictionary) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = int(p["seed"])
	var w: float = float(p["w"])
	var d: float = float(p["d"])
	var n: int = int(p["floors"])
	var style: int = int(p["style"])
	var tint: Color = p["tint"]
	var B := EgyBuf.new()
	var L := EgyBuf.new()
	var hw := w * 0.5
	var hd := d * 0.5
	var gf := EGY_GROUND_H
	var fh := EGY_FLOOR_H
	var H := gf + float(n - 1) * fh
	var setback := 2.4 if (style == 2 and n >= 6) else 0.0
	var top_z := hd - setback
	var base_set := gf + float(n - 2) * fh  # بداية الدور المتراجع
	var bays := maxi(2, roundi(w / 3.0))
	var bw := w / float(bays)
	var wt := r.randi() % 3
	var alt := r.randf() < 0.5
	var bal_off := r.randi() % 2
	var has_bal := r.randf() < 0.65
	var lit := clampf(lit_window_ratio * 1.25, 0.0, 0.8)
	var u_conc := _uvr(R_CONC)
	var u_dark := _uvr(R_DARK)
	var u_light := _uvr(R_LIGHT)
	var u_awn := _uvr(R_AWN)
	var u_shut := _uvr(R_SHUTTER)

	# ---------- الدور الأرضي: محلات + مدخل العمارة
	var groups := int(bays * 0.5)
	var door_at := r.randi() % maxi(1, groups)
	var b := 0
	var gi := 0
	while b < bays:
		var nb := 2
		if bays - b == 3:
			nb = 3
		var x0 := -hw + float(b) * bw
		var x1 := x0 + float(nb) * bw
		var roll := r.randf()
		var sign_col: Color = EGY_SIGN_COLS[r.randi() % EGY_SIGN_COLS.size()]
		var z := hd
		var body_top := gf - 1.0
		if gi == door_at:
			B.quad(Vector3(x0, 0, z), Vector3(x1, 0, z), Vector3(x1, body_top, z), Vector3(x0, body_top, z), _egy_wall_uv(r, x1 - x0, body_top), _cm(tint, 0.85))
			var cx := (x0 + x1) * 0.5
			B.quad(Vector3(cx - 0.9, 0, z + 0.04), Vector3(cx + 0.9, 0, z + 0.04), Vector3(cx + 0.9, 2.9, z + 0.04), Vector3(cx - 0.9, 2.9, z + 0.04), u_dark, Color(0.6, 0.6, 0.6))
			L.quad(Vector3(cx - 0.35, 2.95, z + 0.08), Vector3(cx + 0.35, 2.95, z + 0.08), Vector3(cx + 0.35, 3.25, z + 0.08), Vector3(cx - 0.35, 3.25, z + 0.08), Rect2(0, 0, 1, 1), Color(1.0, 0.85, 0.5))
		elif roll < 0.5:
			B.quad(Vector3(x0, 0, z), Vector3(x1, 0, z), Vector3(x1, body_top, z), Vector3(x0, body_top, z), u_shut, _cm(tint, 0.95))
		else:
			B.quad(Vector3(x0, 0, z), Vector3(x1, 0, z), Vector3(x1, body_top, z), Vector3(x0, body_top, z), _egy_wall_uv(r, x1 - x0, body_top), _cm(tint, 0.85))
			B.quad(Vector3(x0 + 0.3, 0, z + 0.03), Vector3(x1 - 0.3, 0, z + 0.03), Vector3(x1 - 0.3, body_top - 0.2, z + 0.03), Vector3(x0 + 0.3, body_top - 0.2, z + 0.03), u_dark, Color(0.55, 0.55, 0.55))
			L.quad(Vector3(x0 + 0.6, 0.5, z + 0.07), Vector3(x1 - 0.6, 0.5, z + 0.07), Vector3(x1 - 0.6, body_top - 0.6, z + 0.07), Vector3(x0 + 0.6, body_top - 0.6, z + 0.07), Rect2(0, 0, 1, 1), Color.from_hsv(fposmod(float(p["seed"]) * 0.137 + x0 * 0.21, 1.0), 0.6, 1.0))
		# لافتة المحل
		B.quad(Vector3(x0, body_top, z + 0.02), Vector3(x1, body_top, z + 0.02), Vector3(x1, gf, z + 0.02), Vector3(x0, gf, z + 0.02), _egy_wall_uv(r, x1 - x0, 1.0), _cm(sign_col, 0.75))
		# تندة مقلمة
		if gi != door_at and roll > 0.2:
			B.quad(Vector3(x0 + 0.1, gf - 1.7, z + 1.4), Vector3(x1 - 0.1, gf - 1.7, z + 1.4), Vector3(x1 - 0.1, gf - 0.55, z + 0.05), Vector3(x0 + 0.1, gf - 0.55, z + 0.05), u_awn, Color(1, 1, 1))
			B.quad(Vector3(x0 + 0.1, gf - 2.05, z + 1.4), Vector3(x1 - 0.1, gf - 2.05, z + 1.4), Vector3(x1 - 0.1, gf - 1.7, z + 1.4), Vector3(x0 + 0.1, gf - 1.7, z + 1.4), u_awn, Color(0.95, 0.95, 0.95))
		# عمود فاصل بين المحلات
		B.box(Vector3(x0 - 0.2, 0, z - 0.1), Vector3(x0 + 0.2, gf, z + 0.18), u_light, _cm(tint, 0.9))
		b += nb
		gi += 1
	B.box(Vector3(hw - 0.2, 0, hd - 0.1), Vector3(hw + 0.2, gf, hd + 0.18), u_light, _cm(tint, 0.9))
	# كورنيش فوق الدور الأرضي
	B.box(Vector3(-hw - 0.15, gf, hd - 0.1), Vector3(hw + 0.15, gf + 0.4, hd + 0.4), u_conc, _cm(tint, 0.85))

	# ---------- الأدوار العلوية
	for f in range(1, n):
		var y0 := gf + float(f - 1) * fh
		var y1 := y0 + fh
		var zf := hd
		if setback > 0.0 and f >= n - 1:
			zf = top_z
		var brick := style == 1 and f == n - 1
		var ft := _cm(tint, r.randf_range(0.93, 1.0))
		for bb in bays:
			var bx0 := -hw + float(bb) * bw
			var bx1 := bx0 + bw
			if brick:
				B.quad(Vector3(bx0, y0, zf), Vector3(bx1, y0, zf), Vector3(bx1, y1, zf), Vector3(bx0, y1, zf), _egy_wall_uv(r, bw, fh), Color(1.0, 0.52, 0.4))
				if bb % 2 == 0:
					B.quad(Vector3(bx0 + 0.7, y0 + 0.5, zf + 0.04), Vector3(bx1 - 0.7, y0 + 0.5, zf + 0.04), Vector3(bx1 - 0.7, y1 - 0.6, zf + 0.04), Vector3(bx0 + 0.7, y1 - 0.6, zf + 0.04), u_dark, Color(0.45, 0.45, 0.45))
				continue
			var ti := (wt + (bb & 1 if alt else 0)) % 3
			B.quad(Vector3(bx0, y0, zf), Vector3(bx1, y0, zf), Vector3(bx1, y1, zf), Vector3(bx0, y1, zf), _uvr(WIN_TILES[ti]), ft)
			if r.randf() < lit:
				var fr: Rect2 = WIN_FRAC[ti]
				var lx0 := bx0 + bw * (fr.position.x + 0.04)
				var lx1 := bx0 + bw * (fr.end.x - 0.04)
				var ly1 := y1 - fh * (fr.position.y + 0.04)
				var ly0 := y1 - fh * (fr.end.y - 0.04)
				var lc := Color(1.0, 0.82, 0.5) if r.randf() < 0.7 else Color(0.75, 0.88, 1.0)
				L.quad(Vector3(lx0, ly0, zf + 0.07), Vector3(lx1, ly0, zf + 0.07), Vector3(lx1, ly1, zf + 0.07), Vector3(lx0, ly1, zf + 0.07), Rect2(0, 0, 1, 1), lc)
			if has_bal and bb % 2 == bal_off and f >= 2:
				var ax0 := bx0 + 0.2
				var ax1 := bx1 - 0.2
				var zo := zf + 1.1
				B.box(Vector3(ax0, y0 - 0.05, zf), Vector3(ax1, y0 + 0.18, zo), u_conc, _cm(tint, 0.9))
				var rail := _cm(tint, 0.55)
				B.quad(Vector3(ax0, y0 + 0.18, zo), Vector3(ax1, y0 + 0.18, zo), Vector3(ax1, y0 + 1.05, zo), Vector3(ax0, y0 + 1.05, zo), u_dark, rail)
				B.quad(Vector3(ax0, y0 + 0.18, zf), Vector3(ax0, y0 + 0.18, zo), Vector3(ax0, y0 + 1.05, zo), Vector3(ax0, y0 + 1.05, zf), u_dark, rail)
				B.quad(Vector3(ax1, y0 + 0.18, zo), Vector3(ax1, y0 + 0.18, zf), Vector3(ax1, y0 + 1.05, zf), Vector3(ax1, y0 + 1.05, zo), u_dark, rail)
			elif r.randf() < 0.1:
				B.box(Vector3(bx0 + 0.4, y0 + 0.5, zf), Vector3(bx0 + 1.1, y0 + 1.0, zf + 0.45), u_light, Color(0.9, 0.9, 0.9))
	# بلاطة التراس لو الدور الأخير متراجع
	if setback > 0.0:
		B.box(Vector3(-hw, base_set - 0.2, top_z), Vector3(hw, base_set, hd + 0.25), u_conc, _cm(tint, 0.85))
		B.box(Vector3(-hw, base_set, hd - 0.2), Vector3(hw, base_set + 0.95, hd), _egy_wall_uv(r, w, 1.0), _cm(tint, 0.9))

	# ---------- الجوانب والضهر (حيطان مشتركة)
	var side := _cm(tint, 0.8)
	var yb := base_set if setback > 0.0 else H
	_egy_grid(B, r, Vector3(-hw, 0, -hd), Vector3(0, 0, d), Vector3(0, yb, 0), side)
	_egy_grid(B, r, Vector3(hw, 0, hd), Vector3(0, 0, -d), Vector3(0, yb, 0), side)
	if setback > 0.0:
		_egy_grid(B, r, Vector3(-hw, yb, -hd), Vector3(0, 0, d - setback), Vector3(0, H - yb, 0), side)
		_egy_grid(B, r, Vector3(hw, yb, top_z), Vector3(0, 0, -(d - setback)), Vector3(0, H - yb, 0), side)
	_egy_grid(B, r, Vector3(hw, 0, -hd), Vector3(-w, 0, 0), Vector3(0, H, 0), side)

	# ---------- السطح
	B.quad(Vector3(-hw, H, top_z), Vector3(hw, H, top_z), Vector3(hw, H, -hd), Vector3(-hw, H, -hd), u_conc, _cm(tint, 0.6))
	var par := _cm(tint, 0.9)
	var par_h := 0.9
	B.box(Vector3(-hw, H, top_z - 0.3), Vector3(hw, H + par_h, top_z), _egy_wall_uv(r, w, 1.0), par)
	B.box(Vector3(-hw, H, -hd), Vector3(hw, H + par_h, -hd + 0.3), _egy_wall_uv(r, w, 1.0), par)
	B.box(Vector3(-hw, H, -hd), Vector3(-hw + 0.3, H + par_h, top_z), _egy_wall_uv(r, d, 1.0), par)
	B.box(Vector3(hw - 0.3, H, -hd), Vector3(hw, H + par_h, top_z), _egy_wall_uv(r, d, 1.0), par)
	var rx := hw - 1.6
	var rz_front := top_z - 1.6
	var rz_back := -hd + 1.6
	if style == 1:
		# أعمدة خرسانة وأسياخ حديد طالعة (دور تحت التشطيب)
		var rust := Color(0.9, 0.45, 0.3)
		for cxp in [-rx, 0.0, rx]:
			for czp in [rz_back, rz_front]:
				B.box(Vector3(cxp - 0.2, H, czp - 0.2), Vector3(cxp + 0.2, H + 2.6, czp + 0.2), u_conc, _cm(tint, 0.75))
				B.box(Vector3(cxp - 0.05, H + 2.6, czp - 0.05), Vector3(cxp + 0.05, H + 4.0, czp + 0.05), u_dark, rust)
	else:
		if r.randf() < 0.75:
			_egy_tank(B, r.randf_range(-rx, rx), H + par_h * 0.0, r.randf_range(rz_back, rz_front), r, u_dark, u_conc)
		if r.randf() < 0.55:
			var cx2 := r.randf_range(-rx + 1.6, rx - 1.6)
			var cz2 := r.randf_range(rz_back + 1.0, rz_front - 1.0)
			B.box(Vector3(cx2 - 1.5, H, cz2 - 1.3), Vector3(cx2 + 1.5, H + 2.7, cz2 + 1.3), _egy_wall_uv(r, 3.0, 2.7), _cm(tint, 0.85))
			B.quad(Vector3(cx2 - 0.5, H, cz2 + 1.33), Vector3(cx2 + 0.5, H, cz2 + 1.33), Vector3(cx2 + 0.5, H + 2.0, cz2 + 1.33), Vector3(cx2 - 0.5, H + 2.0, cz2 + 1.33), u_dark, Color(0.6, 0.6, 0.6))
	if r.randf() < 0.55:
		var dx := r.randf_range(-rx, rx)
		var dz := r.randf_range(rz_back, rz_front)
		B.box(Vector3(dx - 0.04, H, dz - 0.04), Vector3(dx + 0.04, H + 0.9, dz + 0.04), u_dark, Color(0.6, 0.6, 0.6))
		var dc := Vector3(dx, H + 1.2, dz)
		B.quad(dc + Vector3(-0.45, -0.4, 0), dc + Vector3(0.45, -0.4, 0), dc + Vector3(0.45, 0.4, 0.35), dc + Vector3(-0.45, 0.4, 0.35), u_light, Color(0.95, 0.95, 0.92))
	if r.randf() < 0.4:
		var ax := r.randf_range(-rx, rx)
		var az := r.randf_range(rz_back, rz_front)
		B.box(Vector3(ax - 0.04, H, az - 0.04), Vector3(ax + 0.04, H + 5.5, az + 0.04), u_dark, Color(0.5, 0.5, 0.5))
		B.box(Vector3(ax - 0.9, H + 4.4, az - 0.03), Vector3(ax + 0.9, H + 4.5, az + 0.03), u_dark, Color(0.5, 0.5, 0.5))

	var mesh := ArrayMesh.new()
	_egy_commit(mesh, B, _egy_material())
	_egy_commit(mesh, L, _egy_lit_material())
	return mesh


## خزان مياه على سطح: 4 رجول + أسطوانة 8 أضلاع
func _egy_tank(B: EgyBuf, cx: float, y: float, cz: float, r: RandomNumberGenerator, u_dark: Rect2, u_conc: Rect2) -> void:
	var rad := 0.95
	var col := Color(0.55, 0.58, 0.62) if r.randf() < 0.5 else Color(0.28, 0.28, 0.3)
	for sx in [-0.6, 0.6]:
		for sz in [-0.6, 0.6]:
			B.box(Vector3(cx + sx - 0.07, y, cz + sz - 0.07), Vector3(cx + sx + 0.07, y + 0.9, cz + sz + 0.07), u_dark, Color(0.5, 0.5, 0.5))
	var y0 := y + 0.9
	var y1 := y0 + 1.6
	var c_top := Vector3(cx, y1, cz)
	for i in 8:
		var a0 := TAU * float(i) / 8.0
		var a1 := TAU * float(i + 1) / 8.0
		var p0 := Vector3(cx + cos(a0) * rad, y0, cz + sin(a0) * rad)
		var p1 := Vector3(cx + cos(a1) * rad, y0, cz + sin(a1) * rad)
		B.quad(p1, p0, Vector3(p0.x, y1, p0.z), Vector3(p1.x, y1, p1.z), u_dark, col)
		B.tri(Vector3(p0.x, y1, p0.z), Vector3(p1.x, y1, p1.z), c_top, u_conc, col)


## يبني عمارة مصرية (أو موديل glb لو egyptian_ratio < 1) في خانة الصف. الواجهة الأمامية = +Z المحلي، والـ yaw بيوجهها للشارع.
func _egy_block(cx: float, cz: float, span: float, depth: float, floors: int, face_yaw: float, tint: Color, style: int, sd: int, use_model: bool, pick: int) -> bool:
	var swap := absf(sin(deg_to_rad(face_yaw))) > 0.5
	var fx := depth if swap else span
	var fz := span if swap else depth
	var fp := Rect2(cx - fx * 0.5 + 0.05, cz - fz * 0.5 + 0.05, fx - 0.1, fz - 0.1)
	for rc in _occ:
		if rc.intersects(fp):
			return false
	_occ.append(fp)
	var h := EGY_GROUND_H + float(floors - 1) * EGY_FLOOR_H
	if use_model:
		var sky_list := _skyline_scenes()
		if not sky_list.is_empty() and _place_skyline_model(sky_list[pick % sky_list.size()], cx, cz, fx, fz, h):
			return true
	var params := {"w": span, "d": depth, "floors": floors, "style": style, "seed": sd, "tint": tint}
	var holder := _new_prop("Building", Vector3(cx, GROUND_Y - 0.5, cz), face_yaw)
	holder.set_meta("egy", params)
	if not (_reuse_props and _reuse_skyline):
		_egy_attach(holder, params)
	var top := GROUND_Y - 0.5 + h
	# لافتة نيون على السطح (للصفوف اللي قدام/ورا المحطة بس)
	var rs := RandomNumberGenerator.new()
	rs.seed = sd ^ 0x5A5A
	var sign_roll := rs.randf()
	if night_life and h < 46.0 and absf(cz) > 20.0 and absf(cx) < 220.0 and not swap and sign_roll < 0.16:
		var texts := ["صيدلية", "مستشفى", "شقق للبيع", "كافيه", "مكتب", "عصير", "مطعم", "ورشة"]
		var cols: Array[Color] = [Color(0.2, 1.0, 0.4), Color(1.0, 0.25, 0.2), Color(0.3, 0.9, 1.0), Color(1.0, 0.75, 0.2), Color(1.0, 0.3, 0.8)]
		var face := 1.0 if cz < 0.0 else -1.0
		_roof_sign(cx, top + 2.2, cz + face * (depth * 0.5 - 0.4), face, texts[rs.randi() % texts.size()], cols[rs.randi() % cols.size()])
	if h > 42.0:
		_box(Vector3(cx, top + 0.3, cz), Vector3(0.4, 0.4, 0.4), _flat(Color(1, 0.1, 0.1), Color(1, 0.1, 0.1), 2.5), false, null, Vector3.ZERO, false)
		_glow(Vector3(cx, top + 0.5, cz), 5.0, Color(1.0, 0.1, 0.1, 0.8))
	return true


## صف عمارات منظم: نفس الـ setback، حيطان مشتركة، عرض 9/12/15م، وأزقة بين "بلوكات" من 3-6 عمارات
## كل بلوك ليه ارتفاع أساسي ±1 دور (سكاي لاين متدرج مش عشوائي).
func _egy_row(fixed: float, along_x: bool, from: float, to: float, fmin: int, fmax: int, depth: float, alley: float, face_yaw: float) -> void:
	var widths: Array[float] = [8.0, 10.0, 12.0, 12.0, 15.0, 18.0]
	var p := from
	var base := _rng.randi_range(fmin, fmax)
	var block_target := _rng.randi_range(3, 6)
	var in_block := 0
	while p < to:
		var w: float = widths[_rng.randi() % widths.size()]
		var f := clampi(base + _rng.randi_range(-1, 1), fmin, fmax)
		var tint: Color = EGY_TINTS[_rng.randi() % EGY_TINTS.size()]
		var sr := _rng.randf()
		var style := 1 if sr < 0.42 else (2 if sr < 0.6 else 0)
		if style == 2 and f < 7:
			style = 0
		var sd := _rng.randi()
		var use_model := _rng.randf() >= egyptian_ratio
		var pick := _rng.randi()
		if p + w > to + 2.0:
			break
		var c := p + w * 0.5
		if along_x:
			_egy_block(c, fixed, w, depth, f, face_yaw, tint, style, sd, use_model, pick)
		else:
			_egy_block(fixed, c, w, depth, f, face_yaw, tint, style, sd, use_model, pick)
		p += w
		in_block += 1
		if in_block >= block_target:
			in_block = 0
			block_target = _rng.randi_range(3, 6)
			base = _rng.randi_range(fmin, fmax)
			p += alley


func _build_skyline() -> void:
	# الواجهة دايماً ناحية المحطة: شمال yaw 0 | جنوب 180 | شرق -90 | غرب 90
	# صف أول واطي (4-7 أدوار) وبيعلى تدريجياً لأبراج بعيدة (لحد 60 دور)
	for mp in MOSQUES:
		_occ.append(Rect2(mp.x - 9.0, mp.z - 9.0, 18.0, 18.0))
	# keep the road corridor and the start of the ring road free of station blocks
	_occ.append(Rect2(HALF_LEN - 5.0, PLAT_B_Z1, ROAD_JOIN_X - HALF_LEN + 40.0, 16.5))
	_occ.append(Rect2(ROAD_JOIN_X - 8.0, -400.0, 100.0, 800.0))
	var wx := HALF_LEN + 170.0
	var sz := STREET_DZ + 3.0
	# شمال (خلف مبنى المحطة)
	_egy_row(-40.0, true, -wx, wx, 4, 7, 12.0, 5.0, 0.0)
	_egy_row(-73.0, true, -wx - 20.0, wx + 20.0, 6, 11, 16.0, 6.0, 0.0)
	_egy_row(-111.0, true, -wx - 40.0, wx + 40.0, 10, 17, 18.0, 8.0, 0.0)
	_egy_row(-153.0, true, -wx - 45.0, wx + 45.0, 16, 30, 20.0, 10.0, 0.0)
	_egy_row(-200.0, true, -wx - 45.0, wx + 45.0, 24, 42, 22.0, 12.0, 0.0)
	_egy_row(-255.0, true, -wx - 45.0, wx + 45.0, 34, 60, 24.0, 14.0, 0.0)
	# جنوب (عبر الشارع): الصف الأول متصل قدام المحطة عشان المحلات
	_egy_row(34.0 + sz, true, -150.0, 150.0, 4, 7, 14.0, 0.0, 180.0)
	_egy_row(34.0 + sz, true, -wx, -150.0, 4, 8, 14.0, 5.0, 180.0)
	_egy_row(34.0 + sz, true, 150.0, wx, 4, 8, 14.0, 5.0, 180.0)
	_egy_row(62.0 + sz, true, -wx - 20.0, wx + 20.0, 6, 11, 16.0, 6.0, 180.0)
	_egy_row(100.0 + sz, true, -wx - 40.0, wx + 40.0, 10, 17, 18.0, 8.0, 180.0)
	_egy_row(140.0 + sz, true, -wx - 45.0, wx + 45.0, 16, 30, 20.0, 10.0, 180.0)
	_egy_row(186.0 + sz, true, -wx - 45.0, wx + 45.0, 24, 42, 22.0, 12.0, 180.0)
	_egy_row(241.0 + sz, true, -wx - 45.0, wx + 45.0, 34, 60, 24.0, 14.0, 180.0)
	# شرق وغرب (الغرب فيه ممر السكة المحجوز)
	_egy_row(-(HALF_LEN + 34.0), false, -80.0, 90.0, 4, 8, 14.0, 5.0, 90.0)
	_egy_row(HALF_LEN + 34.0, false, -80.0, 90.0, 4, 8, 14.0, 5.0, -90.0)
	_egy_row(-(HALF_LEN + 77.0), false, -90.0, 95.0, 8, 16, 16.0, 6.0, 90.0)
	_egy_row(HALF_LEN + 77.0, false, -90.0, 95.0, 8, 16, 16.0, 6.0, -90.0)


func _minaret(pos: Vector3, h: float) -> void:
	var stone := _flat(Color(0.5, 0.46, 0.38))
	var green := _flat(Color(0.2, 1.0, 0.45), Color(0.2, 1.0, 0.45), 2.4)
	var base := pos.y
	_cyl(Vector3(pos.x, base + h * 0.3, pos.z), 1.5, 1.7, h * 0.6, stone, 8, null, Vector3.ZERO, false)
	_cyl(Vector3(pos.x, base + h * 0.62, pos.z), 2.1, 2.1, 0.6, stone, 8, null, Vector3.ZERO, false)
	_cyl(Vector3(pos.x, base + h * 0.78, pos.z), 1.0, 1.2, h * 0.32, stone, 8, null, Vector3.ZERO, false)
	_cyl(Vector3(pos.x, base + h * 0.96, pos.z), 0.01, 1.2, h * 0.1, stone, 8, null, Vector3.ZERO, false)
	for k in 4:
		_cyl(Vector3(pos.x, base + h * (0.18 + k * 0.1), pos.z), 1.62, 1.62, 0.18, green, 8, null, Vector3.ZERO, false)
	var cres := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.35
	tm.outer_radius = 0.55
	tm.rings = 10
	tm.ring_segments = 5
	cres.mesh = tm
	cres.material_override = green
	cres.position = pos + Vector3(0, h * 1.03, 0)
	cres.rotation_degrees = Vector3(90, 0, 0)
	cres.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gen.add_child(cres)
	_glow(pos + Vector3(0, h * 1.03, 0), 9.0, Color(0.2, 1.0, 0.45, 0.6))


func _build_mosques() -> void:
	var stone := _flat(Color(0.5, 0.46, 0.38))
	var dome := _flat(Color(0.28, 0.4, 0.34))
	for mp in MOSQUES:
		_box(mp + Vector3(0, 5.0, 0), Vector3(16, 11, 16), stone, false, null, Vector3.ZERO, false)
		_box(mp + Vector3(0, 5.5, 8.05), Vector3(10, 6, 0.1), _flat(Color(1, 0.85, 0.5), Color(1, 0.8, 0.45), 1.0), false, null, Vector3.ZERO, false)
		var dm := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 6.0
		sm.height = 6.0
		sm.is_hemisphere = true
		sm.radial_segments = 12
		sm.rings = 5
		dm.mesh = sm
		dm.material_override = dome
		dm.position = mp + Vector3(0, 10.5, 0)
		dm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_gen.add_child(dm)
		_minaret(mp + Vector3(10.5, 0, 6.5), 34.0)
		_minaret(mp + Vector3(-10.5, 0, 6.5), 34.0)


# ============================================================ dust motes, post-process
func _build_dust() -> void:
	var p := GPUParticles3D.new()
	p.amount = 320
	p.lifetime = 10.0
	p.preprocess = 10.0
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-135, -2, -35), Vector3(270, 10, 80))
	p.position = Vector3(0, 2.0, 3.1)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(118.0, 3.0, 21.0)
	pm.direction = Vector3(1, 0.1, 0.3)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.25
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	var m := ShaderMaterial.new()
	m.shader = _shader(GLOW_SHADER)
	m.set_shader_parameter("glow_color", Color(1.0, 0.9, 0.7, 0.9))
	m.set_shader_parameter("falloff", 1.2)
	m.set_shader_parameter("hdr", 1.0)
	m.set_shader_parameter("pulse", 0.4)
	q.material = m
	p.draw_pass_1 = q
	_gen.add_child(p)


func _build_post() -> void:
	var layer := CanvasLayer.new()
	layer.name = "PS1PostProcess"
	layer.layer = 10  # الـ HUD لازم يكون أعلى (layer > 10) عشان ميتبكسلش
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load(POST_SHADER) as Shader
	m.set_shader_parameter("pixel_height", float(pixel_height))
	m.set_shader_parameter("color_levels", color_levels)
	rect.material = m
	layer.add_child(rect)
	_gen.add_child(layer)


# ============================================================ helpers: textures / materials / building parts
@warning_ignore("integer_division")
func _tex_blocks(key: String, base: Color, vary: float, cell: int, size: int, mortar: float = 0.0,
		stagger: bool = false, speck: float = 0.025) -> ImageTexture:
	if _tex.has(key):
		return _tex[key] as ImageTexture
	var r := RandomNumberGenerator.new()
	r.seed = key.hash()
	var n: int = size / cell
	var shade: Array[float] = []
	for i in n * n:
		shade.append(r.randf_range(-vary, vary))
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		var row: int = y / cell
		for x in size:
			var xs: int = x
			if stagger and row % 2 == 1:
				xs = x + cell / 2
			var col: int = (xs / cell) % n
			var s: float = shade[row * n + col] + r.randf_range(-speck, speck)
			var c := Color(base.r + s, base.g + s, base.b + s * 0.9, 1.0)
			if mortar > 0.0 and (y % cell == 0 or xs % cell == 0):
				c = c.darkened(mortar)
			img.set_pixel(x, y, c)
	var t := _finish(img)
	_tex[key] = t
	return t


func _tex_grille() -> ImageTexture:
	if _tex.has("grille"):
		return _tex["grille"] as ImageTexture
	var img := Image.create(32, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.78, 0.78, 0.74))
	_rect(img, 1, 1, 30, 22, Color(0.5, 0.55, 0.6))
	_rect(img, 4, 4, 6, 4, Color(0.66, 0.7, 0.74))
	var bar := Color(0.07, 0.07, 0.08)
	for x in range(2, 31, 3):
		_rect(img, x, 1, 1, 22, bar)
	for y in [8, 15]:
		_rect(img, 1, y, 30, 1, bar)
	var t := _finish(img)
	_tex["grille"] = t
	return t


func _m_cream() -> ShaderMaterial:
	return _std("cream", _tex_blocks("cream", Color(0.78, 0.68, 0.46), 0.035, 4, 64, 0.14, true), Vector2(4, 4))


## Platform wall PBR textures; falls back to the cream blocks if missing.
func _m_platform_wall(len: float = 20.0, hgt: float = 4.2) -> ShaderMaterial:
	var key := "platwall_%d_%d" % [int(round(len)), int(round(hgt * 10.0))]
	if _mats.has(key):
		return _mats[key] as ShaderMaterial
	if not ResourceLoader.exists(WALL_TEX + "basecolor.png"):
		return _m_cream()
	# uv = UV * tile_size, so tile ~= 4.2 m of wall per texture repeat
	var tile := Vector2(clampf(len / WALL_TILE, 1.0, 90.0), clampf(hgt / WALL_TILE, 0.2, 4.0))
	var m := _lit(load(WALL_TEX + "basecolor.png") as Texture2D, tile, Color.WHITE, 0)
	m.set_shader_parameter("roughness", 0.9)
	if normal_maps and ResourceLoader.exists(WALL_TEX + "normal.png"):
		m.set_shader_parameter("normal_tex", load(WALL_TEX + "normal.png"))
		m.set_shader_parameter("normal_strength", 1.0)
	_mats[key] = m
	return m


func _m_brown() -> ShaderMaterial:
	return _std("brownwall", _tex_blocks("brownwall", Color(0.38, 0.26, 0.19), 0.05, 4, 64, 0.18, true), Vector2(4, 4))


func _m_wood() -> ShaderMaterial:
	return _std("wood", _tex_blocks("wood", Color(0.36, 0.21, 0.13), 0.04, 4, 32, 0.25), Vector2(2, 2))


func _m_stone() -> ShaderMaterial:
	return _std("pstone", _tex_blocks("pstone", Color(0.4, 0.37, 0.34), 0.07, 8, 64), Vector2(4, 4))


func _m_pave() -> ShaderMaterial:
	return _std("pave", _tex_checker(), Vector2(2, 2))


## بلاط الرصيف: كاروهات بينك/بيج زي الصور
func _tex_checker() -> ImageTexture:
	if _tex.has("checker"):
		return _tex["checker"] as ImageTexture
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var a := Color(0.62, 0.4, 0.37)
	var b := Color(0.66, 0.55, 0.47)
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var c := a if ((x / 16) + (y / 16)) % 2 == 0 else b
			var n := r.randf_range(-0.025, 0.025)
			c = Color(c.r + n, c.g + n, c.b + n, 1.0)
			if x % 16 == 0 or y % 16 == 0:
				c = c.darkened(0.2)
			img.set_pixel(x, y, c)
	var t := _finish(img)
	_tex["checker"] = t
	return t


func _bb(h: Node3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, mat: Material,
		collide: bool = true, shadow: bool = true) -> void:
	_box(Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5), Vector3(x1 - x0, y1 - y0, z1 - z0), mat, collide, h, Vector3.ZERO, shadow)


func _two_tone(h: Node3D, x0: float, x1: float, y1: float, z0: float, z1: float, base_h: float = 1.9) -> void:
	_bb(h, x0, x1, 0.0, base_h, z0, z1, _m_brown())
	_bb(h, x0, x1, base_h, y1, z0, z1, _m_cream())


func _win(h: Node3D, x: float, y: float, w: float, ht: float) -> void:
	var gm := _std("grille", _tex_grille(), Vector2(1, 1), _tex_grille(), 0.3, false)
	_box(Vector3(x, y, 0.02), Vector3(w, ht, 0.12), gm, false, h, Vector3.ZERO, false)
	_bb(h, x - w * 0.5 - 0.06, x + w * 0.5 + 0.06, y - ht * 0.5 - 0.12, y - ht * 0.5, -0.05, 0.22, _m_cream(), false, false)


func _name_plate(h: Node3D, x: float, y: float, w: float, ht: float) -> void:
	var s := w / 4.8
	var black := Color(0.07, 0.07, 0.09)
	_box(Vector3(x, y, 0.03), Vector3(w + 0.12, ht + 0.12, 0.08), _flat(Color(0.2, 0.2, 0.22)), false, h, Vector3.ZERO, false)
	_box(Vector3(x, y, 0.06), Vector3(w, ht, 0.08), _flat(Color(0.86, 0.85, 0.8), Color(0.9, 0.88, 0.82), 0.2), false, h, Vector3.ZERO, false)
	var r := ht * 0.4
	_cyl(Vector3(x, y, 0.105), r, r, 0.03, _flat(black), 16, h, Vector3(90, 0, 0), false)
	_cyl(Vector3(x, y, 0.115), r * 0.74, r * 0.74, 0.03, _flat(Color(0.75, 0.12, 0.1)), 16, h, Vector3(90, 0, 0), false)
	_cyl(Vector3(x, y, 0.125), r * 0.27, r * 0.27, 0.03, _flat(black), 12, h, Vector3(90, 0, 0), false)
	_label("El Maasra", Vector3(x - w * 0.27, y, 0.115), 40, black, 0.0, h, false, 0.0095 * s)
	_label("المعصرة", Vector3(x + w * 0.27, y, 0.115), 52, black, 0.0, h, true, 0.0095 * s)


func _build_track_fence(z: float) -> void:
	# سور حديد على الزلط قدام جدار الرصيف (زي الصورة): أعمدة رمادية + سكتين
	var post_m := _metal(Color(0.2, 0.42, 0.7), 0.45, 0.7)
	var rail_m := _metal(Color(0.18, 0.19, 0.22), 0.35, 0.9)
	var length := HALF_LEN * 2.0
	var pm := BoxMesh.new()
	pm.size = Vector3(0.16, 0.85, 0.16)
	var xs: Array[Transform3D] = []
	var x := -HALF_LEN
	while x <= HALF_LEN + 0.01:
		xs.append(Transform3D(Basis.IDENTITY, Vector3(x, -0.475, z)))
		x += 4.5
	_multi(pm, post_m, xs, true)
	for ry in [-0.25, -0.55]:
		_box(Vector3(0, ry, z), Vector3(length, 0.06, 0.06), rail_m, false, null, Vector3.ZERO, false)
	if fence_blocks_player:
		_solid(Vector3(0, 0.5, z), Vector3(length, 2.0, 0.3))


# ============================================================ حياة الليل المصري
func _roof_sign(x: float, y: float, z: float, face: float, text: String, col: Color) -> void:
	var dark := _flat(Color(0.05, 0.05, 0.06))
	_box(Vector3(x, y, z), Vector3(7.0, 2.2, 0.2), dark, false, null, Vector3.ZERO, false)
	_box(Vector3(x - 2.5, y - 1.6, z), Vector3(0.2, 1.0, 0.2), dark, false, null, Vector3.ZERO, false)
	_box(Vector3(x + 2.5, y - 1.6, z), Vector3(0.2, 1.0, 0.2), dark, false, null, Vector3.ZERO, false)
	_label(text, Vector3(x, y, z + 0.13 * face), 96, col, 0.0 if face > 0.0 else 180.0, null, true, 0.02)
	_glow(Vector3(x, y, z + 0.8 * face), 10.0, Color(col.r, col.g, col.b, 0.3))




func _led_board(pos: Vector3) -> void:
	var holder := _new_prop("LedBoard", pos)
	_box(Vector3.ZERO, Vector3(3.2, 0.55, 0.16), _flat(Color(0.03, 0.03, 0.04)), false, holder, Vector3.ZERO, false)
	for side in [1.0, -1.0]:
		var ry := 0.0 if side > 0.0 else 180.0
		_label("المحطة التالية: حلوان", Vector3(0, 0.0, 0.09 * side), 40, Color(1.0, 0.15, 0.1), ry, holder, true, 0.0085)
	_box(Vector3(-1.4, 0.55, 0), Vector3(0.04, 0.6, 0.04), _flat(Color(0.2, 0.2, 0.22)), false, holder, Vector3.ZERO, false)
	_box(Vector3(1.4, 0.55, 0), Vector3(0.04, 0.6, 0.04), _flat(Color(0.2, 0.2, 0.22)), false, holder, Vector3.ZERO, false)


func _build_night_life() -> void:
	# زينة لمبات ملونة معلقة عرض الشارع
	var cols: Array[Color] = [Color(1.0, 0.2, 0.15), Color(1.0, 0.85, 0.2), Color(0.2, 0.9, 0.35), Color(0.3, 0.6, 1.0)]
	var lists: Array = []
	for k in 4:
		var a: Array[Transform3D] = []
		lists.append(a)
	for sx in [-105.0, -93.0, -83.0, -71.0, -61.0, -49.0, -39.0, -27.0, -17.0, -5.0, 5.0, 17.0, 27.0, 39.0, 49.0, 61.0, 71.0, 83.0, 93.0, 105.0]:
		for i in 14:
			var t := float(i) / 13.0
			var yy := GROUND_Y + 6.8 - 1.1 * (1.0 - pow(2.0 * t - 1.0, 2.0))
			lists[i % 4].append(Transform3D(Basis.IDENTITY, Vector3(sx, yy, lerpf(PLAT_B_Z1 + 0.6, PLAT_B_Z1 + 15.0, t))))
	var bulb := BoxMesh.new()
	bulb.size = Vector3(0.2, 0.2, 0.2)
	for k in 4:
		_multi(bulb, _flat(cols[k], cols[k], 2.5), lists[k])
	_led_board(Vector3(-16.0, 3.6, 8.3))
	_led_board(Vector3(16.0, 3.6, 8.3))
