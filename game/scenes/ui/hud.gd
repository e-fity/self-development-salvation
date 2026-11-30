extends CanvasLayer
## 灰盒 HUD：玩家状态、Boss 血量与架势、胜利提示

const BOSS_SCRIPT := preload("res://scenes/enemies/boss.gd")
const BAR_W := 314.0
const BOSS_BAR_W := 640.0
const BOSS_POSTURE_COLOR := Color(0.92, 0.64, 0.24)
const BOSS_BREAK_COLOR := Color(1.0, 0.9, 0.58)

@export var boss: BOSS_SCRIPT

var _player: Node
var _fill: ColorRect
var _label: Label
var _energy_fill: ColorRect
var _skill_label: Label

var _boss_bar: ColorRect
var _boss_bg: ColorRect
var _boss_label: Label
var _boss_posture_bg: ColorRect
var _boss_posture_fill: ColorRect
var _boss_posture_label: Label
var _victory: Label
var _combo_label: Label
var _controls: Label
var _boss_seen := false
var _victory_time := 0.0

const CONTROLS_TEXT := (
	"A/D 移动 · 空格 跳跃 · 左键 攻击 · Shift 闪避 · "
	+ "K 橙闪 · L 逆鳞 · I 零点 · R 重试 · Esc 暂停 · H 隐藏帮助"
)


func _ready() -> void:
	_player = get_tree().get_first_node_in_group("player")
	layer = 10

	var bg := ColorRect.new()
	bg.position = Vector2(24, 64)
	bg.size = Vector2(BAR_W + 6, 24)
	bg.color = Color(0.04, 0.05, 0.07, 0.85)
	add_child(bg)

	_fill = ColorRect.new()
	_fill.position = Vector2(27, 67)
	_fill.size = Vector2(BAR_W, 18)
	_fill.color = Color(0.85, 0.22, 0.26)
	add_child(_fill)

	_label = Label.new()
	_label.position = Vector2(24, 28)
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_color", Color(0.9, 0.93, 1.0))
	add_child(_label)

	# 能量条：血条正下方，橙黄；满能量时零点可用
	var eb := ColorRect.new()
	eb.position = Vector2(24, 92)
	eb.size = Vector2(BAR_W + 6, 16)
	eb.color = Color(0.04, 0.05, 0.07, 0.85)
	add_child(eb)

	_energy_fill = ColorRect.new()
	_energy_fill.position = Vector2(27, 95)
	_energy_fill.size = Vector2(0, 10)
	_energy_fill.color = Color(0.95, 0.62, 0.18)
	add_child(_energy_fill)

	# 右下角：逆鳞冷却 / 零点能量状态（PRD 战斗 HUD）
	_skill_label = Label.new()
	_skill_label.position = Vector2(1360, 1000)
	_skill_label.size = Vector2(520, 40)
	_skill_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skill_label.add_theme_font_size_override("font_size", 22)
	_skill_label.add_theme_color_override("font_color", Color(0.92, 0.94, 1.0))
	add_child(_skill_label)

	# Boss 血条（屏幕上方居中）
	_boss_bg = ColorRect.new()
	_boss_bg.position = Vector2(640, 40)
	_boss_bg.size = Vector2(BOSS_BAR_W + 6, 22)
	_boss_bg.color = Color(0.04, 0.05, 0.07, 0.85)
	_boss_bg.visible = false
	add_child(_boss_bg)

	_boss_bar = ColorRect.new()
	_boss_bar.position = Vector2(643, 43)
	_boss_bar.size = Vector2(BOSS_BAR_W, 16)
	_boss_bar.color = Color(0.72, 0.18, 0.24)
	_boss_bar.visible = false
	add_child(_boss_bar)

	_boss_label = Label.new()
	_boss_label.position = Vector2(640, 12)
	_boss_label.add_theme_font_size_override("font_size", 18)
	_boss_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.2))
	_boss_label.visible = false
	add_child(_boss_label)

	_boss_posture_bg = ColorRect.new()
	_boss_posture_bg.position = Vector2(640, 66)
	_boss_posture_bg.size = Vector2(BOSS_BAR_W + 6, 12)
	_boss_posture_bg.color = _boss_bg.color
	_boss_posture_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_posture_bg.hide()
	add_child(_boss_posture_bg)

	_boss_posture_fill = ColorRect.new()
	_boss_posture_fill.position = Vector2(3, 3)
	_boss_posture_fill.size = Vector2(0, 6)
	_boss_posture_fill.color = BOSS_POSTURE_COLOR
	_boss_posture_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_posture_bg.add_child(_boss_posture_fill)

	_boss_posture_label = Label.new()
	_boss_posture_label.position = Vector2(3, 12)
	_boss_posture_label.size.x = BOSS_BAR_W
	_boss_posture_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_posture_label.add_theme_font_size_override("font_size", 16)
	_boss_posture_bg.add_child(_boss_posture_label)

	_victory = Label.new()
	_victory.position = Vector2(700, 470)
	_victory.add_theme_font_size_override("font_size", 84)
	_victory.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	_victory.text = "VICTORY"
	_victory.visible = false
	add_child(_victory)

	# 连击数（右上）
	_combo_label = Label.new()
	_combo_label.position = Vector2(1600, 64)
	_combo_label.size = Vector2(280, 60)
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_label.add_theme_font_size_override("font_size", 40)
	_combo_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.4))
	_combo_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_combo_label.add_theme_constant_override("outline_size", 8)
	_combo_label.visible = false
	add_child(_combo_label)

	# 左下角常驻操作提示：教学 3 秒就淡出，忘了按键时按 H 还能找回来
	_controls = Label.new()
	_controls.position = Vector2(40, 1040)
	_controls.size = Vector2(1500, 30)
	_controls.text = CONTROLS_TEXT
	_controls.add_theme_font_size_override("font_size", 18)
	_controls.add_theme_color_override("font_color", Color(0.78, 0.82, 0.9, 0.75))
	add_child(_controls)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
		_controls.visible = not _controls.visible
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if is_instance_valid(_player):
		var ratio: float = clampf(_player.hp / _player.max_hp, 0.0, 1.0)
		_fill.size.x = BAR_W * ratio
		_label.text = "HP  %d / %d" % [int(ceil(_player.hp)), int(_player.max_hp)]

		var max_energy: float = _player.max_energy if "max_energy" in _player else 100.0
		var energy: float = _player.energy if "energy" in _player else 0.0
		_energy_fill.size.x = BAR_W * clampf(energy / maxf(max_energy, 1.0), 0.0, 1.0)
		var ready := energy >= max_energy
		var cd: float = _player.skill2_cd if "skill2_cd" in _player else 0.0
		_skill_label.text = "L 逆鳞 %s    ·    I 零点 %s" % [
			"就绪" if cd <= 0.0 else "%.1fs" % cd,
			"就绪" if ready else "%.0f%%" % (energy / maxf(max_energy, 1.0) * 100.0),
		]
		_skill_label.add_theme_color_override(
			"font_color", Color(1.0, 0.86, 0.4) if ready else Color(0.92, 0.94, 1.0)
		)

		if _player.combo >= 2:
			_combo_label.visible = true
			_combo_label.text = "%d 连击" % _player.combo
		else:
			_combo_label.visible = false

	_update_boss()

	if _victory_time > 0.0:
		_victory_time -= delta
		_victory.visible = true
		if _victory_time <= 0.0:
			_victory.visible = false


func _update_boss() -> void:
	# 夜巡倒下后仍会淡出，血量归零时就收起血条和架势条。
	var engaged := (
		is_instance_valid(boss) and boss.is_inside_tree() and boss.active and boss.hp > 0.0
	)

	if engaged:
		_boss_seen = true
		_boss_bg.visible = true
		_boss_bar.visible = true
		_boss_label.visible = true
		var ratio: float = clampf(boss.hp / boss.max_hp, 0.0, 1.0)
		_boss_bar.size.x = BOSS_BAR_W * ratio
		_boss_label.text = "夜巡    阶段 %d / 3" % boss.phase
		var staggered: bool = boss.is_staggered()
		_boss_posture_bg.show()
		_boss_posture_fill.size.x = BOSS_BAR_W * boss.posture_ratio()
		_boss_posture_fill.color = BOSS_BREAK_COLOR if staggered else BOSS_POSTURE_COLOR
		_boss_posture_label.text = "破防" if staggered else "架势"
	elif _boss_seen:
		_boss_seen = false
		_boss_bg.visible = false
		_boss_bar.visible = false
		_boss_label.visible = false
		_boss_posture_bg.hide()
		_victory_time = 3.0
