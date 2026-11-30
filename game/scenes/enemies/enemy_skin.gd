class_name EnemySkin
extends Node2D
## 程序化敌人皮肤：用多边形/圆/线画剪影，不依赖任何图片素材。
## 每种敌人给一个 kind 与调色板；受击闪白用 flash（0..1）混白，不需要单独的 Flash 方块。

const KINDS := ["wanderer", "raven", "warden"]

var kind := "wanderer"
var palette: Dictionary = {}
var kneeling := false:
	set(value):
		if kneeling != value:
			kneeling = value
			queue_redraw()

var flash := 0.0:
	set(value):
		var clamped := clampf(value, 0.0, 1.0)
		if absf(clamped - flash) > 0.01:
			flash = clamped
			queue_redraw()
	get:
		return flash

var _time := 0.0
var _base_y := 0.0
var _step_phase := 0.0
var _stride := 0.0
var _body_lean := 0.0
var _weapon_swing := 0.0


func _ready() -> void:
	z_index = 1
	if palette.is_empty():
		palette = default_palette(kind)
	_time = randf() * TAU   # 让多只敌兵的呼吸不同步
	_base_y = position.y


func _process(delta: float) -> void:
	_time += delta
	position.y = _base_y + sin(_time * 2.1) * 1.6


## 走步、举刀和受击姿态由小怪现有状态驱动。
func animate_motion(delta: float, pace: float, windup: float, strike: float) -> void:
	_step_phase = fposmod(_step_phase + delta * TAU * 2.2 * absf(pace), TAU)
	var stride := lerpf(_stride, sin(_step_phase) * pace, 1.0 - exp(-25.0 * delta))
	var lean := 0.10 * pace - 0.23 * windup + 0.32 * strike - 0.16 * flash
	var swing := 0.50 * windup - 1.05 * strike
	if absf(stride - _stride) + absf(lean - _body_lean) + absf(swing - _weapon_swing) < 0.004:
		return
	_stride = stride
	_body_lean = lean
	_weapon_swing = swing
	queue_redraw()


func _joint(pivot: Vector2, angle: float, offset := Vector2.ZERO) -> Transform2D:
	return Transform2D(angle, pivot - pivot.rotated(angle) + offset)


func _footstep(pivot: Vector2, step: float) -> void:
	draw_set_transform_matrix(_joint(pivot, step * 0.39, Vector2(0, -maxf(0.0, step) * 8.0)))


## 从 JSON 的 skin/palette 段读颜色，缺项或格式不对时用默认值
static func read_palette(source: Dictionary, fallback: Dictionary) -> Dictionary:
	var out := fallback.duplicate()
	var raw = source.get("palette")
	if raw is Dictionary:
		for key in ["primary", "secondary", "accent", "trim"]:
			var value = raw.get(key)
			if value is Array and value.size() >= 3:
				out[key] = Color(float(value[0]), float(value[1]), float(value[2]))
	return out


static func default_palette(skin_kind: String) -> Dictionary:
	match skin_kind:
		"raven":
			return {
				"primary": Color(0.23, 0.21, 0.31),
				"secondary": Color(0.13, 0.13, 0.19),
				"accent": Color(0.94, 0.54, 0.14),
				"trim": Color(0.43, 0.66, 0.78),
			}
		"warden":
			return {
				"primary": Color(0.24, 0.15, 0.29),
				"secondary": Color(0.14, 0.09, 0.17),
				"accent": Color(0.78, 0.42, 1.0),
				"trim": Color(0.62, 0.58, 0.70),
			}
		_:
			return {
				"primary": Color(0.43, 0.29, 0.25),
				"secondary": Color(0.16, 0.17, 0.21),
				"accent": Color(0.88, 0.64, 0.30),
				"trim": Color(0.55, 0.42, 0.32),
			}


func _draw() -> void:
	match kind:
		"raven":
			_draw_raven()
		"warden":
			_draw_warden()
		_:
			_draw_wanderer()


func _tint(color: Color) -> Color:
	return color.lerp(Color(1.0, 1.0, 1.0), flash * 0.85)


func _poly(points: Array, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points), _tint(color))


func _shadow(width: float) -> void:
	draw_set_transform(Vector2(0, 0), 0.0, Vector2(width / 34.0, 1.0))
	draw_circle(Vector2.ZERO, 34.0, Color(0.0, 0.0, 0.0, 0.22))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_wanderer() -> void:
	var primary: Color = palette.get("primary", Color(0.43, 0.29, 0.25))
	var secondary: Color = palette.get("secondary", Color(0.16, 0.17, 0.21))
	var accent: Color = palette.get("accent", Color(0.88, 0.64, 0.30))
	var trim: Color = palette.get("trim", Color(0.55, 0.42, 0.32))
	_shadow(52.0)
	# 两条腿以髋部为支点交替摆动。
	_footstep(Vector2(-11, -74), _stride)
	_poly([Vector2(-17, -74), Vector2(-4, -74), Vector2(-6, -6), Vector2(-19, -6)], secondary)
	_poly([Vector2(-21, -8), Vector2(-4, -8), Vector2(-4, 0), Vector2(-22, 0)], trim)
	_footstep(Vector2(11, -74), -_stride)
	_poly([Vector2(4, -74), Vector2(17, -74), Vector2(19, -6), Vector2(6, -6)], secondary)
	_poly([Vector2(4, -8), Vector2(21, -8), Vector2(22, 0), Vector2(4, 0)], trim)
	var torso := _joint(Vector2(0, -74), _body_lean)
	draw_set_transform_matrix(torso)
	# 破旧外套：上身宽、下摆散开
	_poly([
		Vector2(-30, -152), Vector2(30, -152), Vector2(24, -84),
		Vector2(34, -66), Vector2(26, -58), Vector2(20, -70),
		Vector2(12, -62), Vector2(6, -74), Vector2(-6, -66),
		Vector2(-14, -76), Vector2(-22, -64), Vector2(-30, -74),
	], primary)
	# 衣领与腰带
	_poly([Vector2(-14, -152), Vector2(0, -132), Vector2(14, -152), Vector2(0, -142)], trim)
	draw_line(Vector2(-24, -92), Vector2(22, -92), _tint(accent), 3.0)
	# 双臂：一只手握着短刃
	_poly([Vector2(-34, -146), Vector2(-26, -142), Vector2(-32, -96), Vector2(-40, -100)], primary)
	draw_set_transform_matrix(torso * _joint(Vector2(30, -144), _weapon_swing))
	_poly([Vector2(26, -142), Vector2(34, -146), Vector2(40, -100), Vector2(32, -96)], primary)
	_poly([Vector2(36, -112), Vector2(62, -120), Vector2(64, -114), Vector2(38, -104)], trim)
	draw_set_transform_matrix(torso)
	# 兜帽下的头与一只发光眼
	draw_circle(Vector2(0, -168), 20.0, _tint(secondary))
	_poly([Vector2(-22, -168), Vector2(0, -196), Vector2(22, -168)], primary)
	draw_circle(Vector2(7, -170), 5.5, _tint(accent))
	draw_circle(Vector2(7, -170), 11.0, Color(accent.r, accent.g, accent.b, 0.18))
	# 拖在背后的围巾
	_poly([Vector2(-18, -150), Vector2(-34, -142), Vector2(-58, -128), Vector2(-46, -136)], trim)
	draw_set_transform(Vector2.ZERO)


func _draw_raven() -> void:
	var primary: Color = palette.get("primary", Color(0.23, 0.21, 0.31))
	var secondary: Color = palette.get("secondary", Color(0.13, 0.13, 0.19))
	var accent: Color = palette.get("accent", Color(0.94, 0.54, 0.14))
	var trim: Color = palette.get("trim", Color(0.43, 0.66, 0.78))
	_shadow(46.0)
	# 细腿随逼近或后撤交替摆动。
	_footstep(Vector2(-7, -52), _stride)
	_poly([Vector2(-11, -52), Vector2(-3, -52), Vector2(-5, -4), Vector2(-13, -4)], secondary)
	_footstep(Vector2(7, -52), -_stride)
	_poly([Vector2(3, -52), Vector2(11, -52), Vector2(13, -4), Vector2(5, -4)], secondary)
	draw_set_transform_matrix(_joint(Vector2(0, -52), _body_lean))
	# 肩部羽饰：三根向下的羽片，让雨鸦与近战杂兵一眼可分
	for i in 3:
		var x0 := -30.0 + 30.0 * float(i)
		_poly([
			Vector2(x0 - 6.0, -150.0), Vector2(x0 + 6.0, -150.0),
			Vector2(x0 + 14.0, -128.0), Vector2(x0 - 2.0, -136.0),
		], secondary)
	# 斗篷：肩窄、下摆宽且有破口
	_poly([
		Vector2(-22, -148), Vector2(22, -148), Vector2(30, -96),
		Vector2(40, -62), Vector2(30, -66), Vector2(24, -52),
		Vector2(16, -62), Vector2(8, -48), Vector2(0, -60),
		Vector2(-10, -46), Vector2(-18, -60), Vector2(-26, -50),
		Vector2(-32, -64), Vector2(-40, -58), Vector2(-30, -98),
	], primary)
	# 雨水打湿的下摆高光
	draw_line(Vector2(-34, -60), Vector2(34, -60), _tint(trim), 2.0)
	# 兜帽、鸟喙与眼
	draw_circle(Vector2(0, -160), 22.0, _tint(secondary))
	_poly([Vector2(-24, -160), Vector2(0, -192), Vector2(24, -160)], primary)
	_poly([Vector2(12, -166), Vector2(40, -158), Vector2(12, -150)], trim)
	draw_circle(Vector2(8, -164), 5.0, _tint(accent))
	draw_circle(Vector2(8, -164), 12.0, Color(accent.r, accent.g, accent.b, 0.22))
	# 背后垂下的布条
	_poly([Vector2(-18, -140), Vector2(-28, -104), Vector2(-22, -70), Vector2(-14, -108)], secondary)
	draw_set_transform(Vector2.ZERO)


func _draw_warden() -> void:
	var primary: Color = palette.get("primary", Color(0.24, 0.15, 0.29))
	var secondary: Color = palette.get("secondary", Color(0.14, 0.09, 0.17))
	var accent: Color = palette.get("accent", Color(0.78, 0.42, 1.0))
	var trim: Color = palette.get("trim", Color(0.62, 0.58, 0.70))
	_shadow(96.0)
	if kneeling:
		draw_set_transform(Vector2(0, -5), 0.0, Vector2(1.0, 0.72))
	# 披风：从肩部拖到地面，边缘有锯齿
	_poly([
		Vector2(-58, -226), Vector2(58, -226), Vector2(74, -150),
		Vector2(92, -40), Vector2(70, -48), Vector2(54, -26),
		Vector2(34, -44), Vector2(12, -20), Vector2(-12, -44),
		Vector2(-34, -22), Vector2(-56, -46), Vector2(-74, -30),
		Vector2(-92, -52), Vector2(-72, -156),
	], secondary)
	draw_set_transform(Vector2.ZERO)
	if kneeling:
		_poly([
			Vector2(-25, -66), Vector2(-3, -63), Vector2(16, -10),
			Vector2(9, -3), Vector2(-46, -3), Vector2(-46, -15), Vector2(-10, -17),
		], secondary)
		_poly([
			Vector2(12, -69), Vector2(58, -57), Vector2(52, -15),
			Vector2(72, -12), Vector2(72, -3), Vector2(34, -3),
			Vector2(39, -45), Vector2(17, -46),
		], trim)
		draw_set_transform(Vector2(8, 46), 0.06)
	else:
		_poly([Vector2(-30, -110), Vector2(-8, -110), Vector2(-10, -6), Vector2(-34, -6)], secondary)
		_poly([Vector2(8, -110), Vector2(30, -110), Vector2(34, -6), Vector2(10, -6)], secondary)
	# 躯干与胸甲
	_poly([Vector2(-46, -224), Vector2(46, -224), Vector2(36, -108), Vector2(-36, -108)], primary)
	_poly([Vector2(-30, -208), Vector2(30, -208), Vector2(22, -132), Vector2(-22, -132)], trim)
	# 肩甲
	_poly([Vector2(-64, -226), Vector2(-34, -232), Vector2(-26, -196), Vector2(-58, -194)], trim)
	_poly([Vector2(34, -232), Vector2(64, -226), Vector2(58, -194), Vector2(26, -196)], trim)
	# 面具、双角与双瞳
	_poly([Vector2(-24, -252), Vector2(-40, -278), Vector2(-12, -258)], trim)
	_poly([Vector2(24, -252), Vector2(40, -278), Vector2(12, -258)], trim)
	draw_circle(Vector2(0, -244), 22.0, _tint(secondary))
	_poly([Vector2(-20, -252), Vector2(20, -252), Vector2(16, -234), Vector2(-16, -234)], trim)
	draw_line(Vector2(-14, -247), Vector2(14, -247), _tint(primary), 2.0)
	draw_circle(Vector2(-8, -241), 4.6, _tint(accent))
	draw_circle(Vector2(8, -241), 4.6, _tint(accent))
	draw_circle(Vector2(0, -242), 22.0, Color(accent.r, accent.g, accent.b, 0.12))
	# 胸口能量核心
	draw_circle(Vector2(0, -180), 7.0, _tint(accent))
	draw_circle(Vector2(0, -180), 16.0, Color(accent.r, accent.g, accent.b, 0.16))
	draw_set_transform(Vector2.ZERO)
