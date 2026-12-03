extends CanvasLayer
## 灰盒 HUD：玩家状态、Boss 血量与架势、胜利提示。
## 布局在 hud.tscn，脚本只负责把数值写进节点。

const BOSS_SCRIPT := preload("res://scenes/enemies/boss.gd")
const BAR_W := 314.0
const BOSS_BAR_W := 640.0
const BOSS_POSTURE_COLOR := Color(0.92, 0.64, 0.24)
const BOSS_BREAK_COLOR := Color(1.0, 0.9, 0.58)

@export var boss: BOSS_SCRIPT

@onready var _fill: ColorRect = $Fill
@onready var _label: Label = $HP
@onready var _energy_fill: ColorRect = $EnergyFill
@onready var _skill_label: Label = $Skill
@onready var _boss_bar: ColorRect = $BossBar
@onready var _boss_bg: ColorRect = $BossBG
@onready var _boss_label: Label = $BossLabel
@onready var _boss_posture_bg: ColorRect = $BossPostureBG
@onready var _boss_posture_fill: ColorRect = $BossPostureBG/BossPostureFill
@onready var _boss_posture_label: Label = $BossPostureBG/BossPostureLabel
@onready var _victory: Label = $Victory
@onready var _combo_label: Label = $Combo
@onready var _controls: Label = $Controls

var _player: Node
var _boss_seen := false
var _victory_time := 0.0


func _ready() -> void:
	_player = get_tree().get_first_node_in_group("player")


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
