extends CharacterBody2D
## 远程敌人「雨鸦」：保持 300–450 距离，0.6s 前摇后打直线投射物；被打会硬直 0.3s。
## 数值来自 data/enemies.json 的 ranged 段。

const PROJECTILE_SCENE := preload("res://scenes/enemies/enemy_projectile.tscn")

var gravity := 1400.0
var juggle_gravity := 900.0
var launch_threshold := 100.0
var launch_velocity := -400.0
var sight_range := 620.0
var move_speed := 80.0
var preferred_min := 300.0
var preferred_max := 450.0
var windup_time := 0.6
var attack_cooldown := 2.2
var projectile_speed := 460.0
var projectile_radius := 9.0
var stagger_time := 0.3
var damage := 7.0
var gold_reward := 12

@export var max_hp := 28.0
@export var defense := 2.0
@export var flash_time := 0.08

var hp := 0.0

var _knockback := 0.0
var _flash := 0.0
var _dead := false
var _launched := false
var _atk_cd := 0.0
var _winding := false
var _windup := 0.0
var _stagger := 0.0
var _facing := 1
var _lean := 0.0
var _move_vx := 0.0
var _muzzle: Polygon2D
var _shot_recoil := 0.0
var _player: Node2D
var _skin: EnemySkin

@onready var visual: Node2D = $Visual
@onready var collision: CollisionShape2D = $Collision


func _ready() -> void:
	add_to_group("enemy")
	_load_data()
	hp = max_hp
	_build_skin()
	_muzzle = Polygon2D.new()
	_muzzle.polygon = PackedVector2Array([
		Vector2(18.0, -124.0), Vector2(52.0, -120.0),
		Vector2(52.0, -110.0), Vector2(18.0, -108.0),
	])
	_muzzle.color = Color(0.85, 0.55, 0.25)
	visual.add_child(_muzzle)


func _build_skin() -> void:
	var source: Dictionary = Data.enemies.get("ranged", {})
	_skin = EnemySkin.new()
	_skin.kind = str(source.get("skin", "raven"))
	_skin.palette = EnemySkin.read_palette(source, EnemySkin.default_palette(_skin.kind))
	visual.add_child(_skin)
	for child_name in ["Body", "Eye", "Flash"]:
		var node := visual.get_node_or_null(NodePath(child_name))
		if node is CanvasItem:
			node.visible = false


func _load_data() -> void:
	var d: Dictionary = Data.enemies.get("ranged", {})
	max_hp = Data.num(d, "max_hp", max_hp)
	defense = Data.num(d, "defense", defense)
	damage = Data.num(d, "damage", damage)
	sight_range = Data.num(d, "sight", sight_range)
	move_speed = Data.num(d, "move_speed", move_speed)
	preferred_min = Data.num(d, "preferred_min", preferred_min)
	preferred_max = Data.num(d, "preferred_max", preferred_max)
	windup_time = Data.num(d, "windup", windup_time)
	attack_cooldown = Data.num(d, "cooldown", attack_cooldown)
	projectile_speed = Data.num(d, "projectile_speed", projectile_speed)
	projectile_radius = Data.num(d, "projectile_radius", projectile_radius)
	stagger_time = Data.num(d, "stagger", stagger_time)
	gravity = Data.num(d, "gravity", gravity)
	juggle_gravity = Data.num(d, "juggle_gravity", juggle_gravity)
	launch_threshold = Data.num(d, "launch_threshold", launch_threshold)
	launch_velocity = Data.num(d, "launch_velocity", launch_velocity)
	gold_reward = int(Data.num(d, "gold", float(gold_reward)))
	flash_time = Data.num(d, "flash_time", flash_time)


## 保持距离的走位意图：太远追、太近退、带内不动。纯函数，便于测试。
func _desired_vx(dx: float) -> float:
	var dist := absf(dx)
	var dir := signf(dx)
	if dist > preferred_max:
		return dir * move_speed
	if dist < preferred_min:
		return -dir * move_speed
	return 0.0


func take_hit(dmg: float, dir: int, force: float) -> bool:
	if _dead:
		return false
	hp -= dmg
	_knockback = dir * force
	_flash = flash_time
	# 被打断：清前摇并进入硬直，给玩家一段安全窗口
	_winding = false
	_windup = 0.0
	_stagger = stagger_time
	if force >= launch_threshold and not _launched:
		_launched = true
		velocity.y = launch_velocity
	print("[雨鸦] 本段打了 %.0f，剩余 %.0f / %.0f" % [dmg, maxf(hp, 0.0), max_hp])
	if hp <= 0.0:
		_die()
	return dmg > 0.0


func _process(delta: float) -> void:
	var pace := clampf(velocity.x * _facing / maxf(move_speed, 1.0), -1.0, 1.0)
	if not is_on_floor() or _dead or _stagger > 0.0:
		pace = 0.0
	var windup := 1.0 - _windup / maxf(windup_time, 0.01) if _winding else 0.0
	_muzzle.position.x = -18.0 * _shot_recoil
	_skin.animate_motion(delta, pace, windup, -_shot_recoil)
	_shot_recoil = move_toward(_shot_recoil, 0.0, delta / 0.16)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y += (juggle_gravity if _launched else gravity) * delta
	elif _launched and velocity.y >= 0.0:
		_launched = false

	if Debug.freeze_ai:
		_move_vx = 0.0
		velocity.x = 0.0
		_winding = false
		_windup = 0.0
		move_and_slide()
		return

	velocity.x = _knockback + _move_vx
	_knockback = move_toward(_knockback, 0.0, 1800.0 * delta)
	move_and_slide()

	if _flash > 0.0:
		_flash -= delta
		_skin.flash = _flash / maxf(flash_time, 0.01)
	else:
		_skin.flash = 0.0

	if _dead:
		return
	if _launched:
		_winding = false
		_windup = 0.0
		_move_vx = 0.0
		return

	_stagger = maxf(0.0, _stagger - delta)
	_atk_cd = maxf(0.0, _atk_cd - delta)
	_update_ranged(delta)


func _find_player() -> Node2D:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node2D
	return _player


func _update_ranged(delta: float) -> void:
	var player := _find_player()
	if player == null:
		return
	var dx: float = player.global_position.x - global_position.x
	var dy: float = player.global_position.y - global_position.y
	if absf(dx) > 4.0:
		_facing = signi(int(dx))
		visual.scale.x = _facing

	if _winding:
		_move_vx = 0.0
		_windup -= delta
		_lean = lerpf(_lean, _facing * 5.0, 10.0 * delta)
		visual.position.x = _lean
		modulate = Color(1.55, 0.95, 0.7)
		if _windup <= 0.0:
			_winding = false
			modulate = Color.WHITE
			_fire(player)
			_atk_cd = attack_cooldown
		return

	_lean = lerpf(_lean, 0.0, 10.0 * delta)
	visual.position.x = _lean

	if _stagger > 0.0:
		_move_vx = 0.0
		return
	if absf(dy) > 200.0:
		_move_vx = 0.0
		return
	_move_vx = _desired_vx(dx) if absf(dx) <= sight_range else 0.0
	if _atk_cd <= 0.0 and absf(dx) <= sight_range:
		_winding = true
		_windup = windup_time
		Audio.play_varied("swing_light", -16.0)


func _fire(player: Node2D) -> void:
	var muzzle := global_position + Vector2(_facing * 36.0, -112.0)
	var aim := player.global_position + Vector2(0.0, -90.0)
	var dir := (aim - muzzle).normalized()
	var shot := PROJECTILE_SCENE.instantiate()
	var host := get_parent()
	if host == null:
		return
	host.add_child(shot)
	shot.global_position = muzzle
	shot.call("setup", dir, projectile_speed, damage, projectile_radius)
	_shot_recoil = 1.0
	Audio.play_varied("swing_heavy", -14.0)


func _die() -> void:
	_dead = true
	Audio.play_varied("enemy_die", -5.0)
	collision.set_deferred("disabled", true)
	var parent := get_parent()
	if parent != null and parent.has_method("add_gold"):
		parent.add_gold(gold_reward)
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.25)
	tw.tween_callback(queue_free)
