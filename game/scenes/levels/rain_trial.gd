extends "res://scenes/levels/level.gd"
## 清空入口房后选择战斗路线，取得对应强化，再前往夜巡。

enum Stage { ENTRY, CHOOSE_ROUTE, BRANCH, CHOOSE_BOSS, BOSS }
enum Route { ALLEY, ROOF }

const PLAYER_SCRIPT := preload("res://scenes/player/player.gd")
const MELEE_SCENE := preload("res://scenes/enemies/enemy_dummy.tscn")
const RANGED_SCENE := preload("res://scenes/enemies/enemy_ranged.tscn")
const BOSS_SCENE := preload("res://scenes/enemies/boss.tscn")
const TITLE_SCENE := "res://scenes/ui/title.tscn"

var _stage := Stage.ENTRY
var _route := Route.ALLEY
var _enemies: Array[Node2D] = []
var _shown_remaining := -1
var _room_name := ""
var _reward := ""

@onready var _entry: Node2D = $Entry
@onready var _alley: Node2D = $Alley
@onready var _roof: Node2D = $Roof
@onready var _boss_room: Node2D = $BossRoom
@onready var _choice: CanvasLayer = $Choice
@onready var _status: Label = %TrialStatus
@onready var _thunder_notice: Label = %ThunderNotice
@onready var _choice_title: Label = %ChoiceTitle
@onready var _choice_detail: Label = %ChoiceDetail
@onready var _route_buttons: HBoxContainer = %RouteButtons
@onready var _alley_choice: Button = %AlleyChoice
@onready var _roof_choice: Button = %RoofChoice
@onready var _boss_choice: Button = %FightBoss


func _ready() -> void:
	record_result = false
	_player = $Player
	_alley_choice.text = "残巷\n1 流浪者 · 1 雨鸦\n%s" % _reward_text(Route.ALLEY)
	_roof_choice.text = "断桥\n2 流浪者 · 2 雨鸦\n%s" % _reward_text(Route.ROOF).replace("，", "\n")
	_alley_choice.pressed.connect(_select_route.bind(Route.ALLEY))
	_roof_choice.pressed.connect(_select_route.bind(Route.ROOF))
	_boss_choice.pressed.connect(_enter_boss_room)
	%LeaveTrial.pressed.connect(_leave_trial)
	Audio.hook_buttons(_choice)
	Audio.start_music()
	_enter_arena(_entry, "雨巷入口")


func _process(delta: float) -> void:
	tick(delta)
	if _stage == Stage.BOSS:
		_thunder_notice.visible = _player.thunder_ready
		_track_boss()
		return
	if _stage != Stage.ENTRY and _stage != Stage.BRANCH:
		return

	var remaining := 0
	for enemy in _enemies:
		if is_instance_valid(enemy) and not enemy.get("_dead"):
			remaining += 1
	if remaining != _shown_remaining:
		_shown_remaining = remaining
		_status.text = "%s    剩余敌人 %d" % [_room_name, remaining]
	if remaining == 0 and not _player.is_dead():
		_offer_next_room()


func _enter_arena(arena: Node2D, room_name: String) -> void:
	_clear_previous_room()
	_place_player(arena)
	_room_name = room_name
	for child in arena.get_children():
		if not child is Marker2D or child.name == "Arrival":
			continue
		var scene := RANGED_SCENE if String(child.name).begins_with("Ranged") else MELEE_SCENE
		var enemy := scene.instantiate() as Node2D
		enemy.position = to_local(child.global_position)
		add_child(enemy)
		_enemies.append(enemy)
	_shown_remaining = _enemies.size()
	_status.text = "%s    剩余敌人 %d" % [_room_name, _shown_remaining]


func _place_player(arena: Node2D) -> void:
	var arrival: Marker2D = arena.get_node("Arrival")
	respawn_point = arrival.global_position
	_player._end_action()
	_player.global_position = respawn_point
	_player.velocity = Vector2.ZERO
	var camera: Camera2D = _player.get_node("Camera2D")
	camera.reset_smoothing()


func _clear_previous_room() -> void:
	for enemy in _enemies:
		if is_instance_valid(enemy):
			remove_child(enemy)
			enemy.queue_free()
	_enemies.clear()
	for shot in get_tree().get_nodes_in_group("projectile"):
		if shot.get_parent() == self:
			remove_child(shot)
			shot.queue_free()


func _offer_next_room() -> void:
	var choosing_route := _stage == Stage.ENTRY
	_stage = Stage.CHOOSE_ROUTE if choosing_route else Stage.CHOOSE_BOSS
	if choosing_route:
		_choice_title.text = "选择下一间"
		_choice_detail.text = "清空所选房间后获得本局强化"
	else:
		_apply_reward()
		_choice_title.text = "获得本局强化"
		_choice_detail.text = _reward
	_route_buttons.visible = choosing_route
	_boss_choice.visible = not choosing_route
	_choice.show()
	get_tree().paused = true
	if choosing_route:
		_alley_choice.grab_focus()
	else:
		_boss_choice.grab_focus()


func _select_route(route: Route) -> void:
	if _stage != Stage.CHOOSE_ROUTE:
		return
	_stage = Stage.BRANCH
	_route = route
	if _route == Route.ALLEY:
		_enter_arena(_alley, "残巷")
	else:
		_enter_arena(_roof, "断桥")
	_close_choice()


func _reward_text(route: Route) -> String:
	if route == Route.ALLEY:
		return "余烬 · 逆鳞命中后刷新闪避"
	return "雷痕 · 橙闪命中后，下次地面普攻直接打出第三段"


func _apply_reward() -> void:
	_player.trial_upgrade = (PLAYER_SCRIPT.TrialUpgrade.EMBERS if _route == Route.ALLEY
			else PLAYER_SCRIPT.TrialUpgrade.THUNDER)
	_reward = _reward_text(_route)


func _enter_boss_room() -> void:
	if _stage != Stage.CHOOSE_BOSS:
		return
	_stage = Stage.BOSS
	_clear_previous_room()
	_place_player(_boss_room)
	_player.hp = _player.max_hp
	_player.energy = _player.max_energy
	var spawn: Marker2D = _boss_room.get_node("BossSpawn")
	_boss = BOSS_SCENE.instantiate() as Node2D
	_boss.position = to_local(spawn.global_position)
	add_child(_boss)
	$HUD.boss = _boss
	_boss_seen = true
	_status.text = "夜巡    %s" % _reward
	_close_choice()


func _close_choice() -> void:
	_choice.hide()
	get_tree().paused = false


func _leave_trial() -> void:
	_close_choice()
	get_tree().change_scene_to_file(TITLE_SCENE)
