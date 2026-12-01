class_name PlayerAttackState
extends RefCounted
## 普攻三连与跳攻的状态实现。
## 只由 player.gd 在 State.ATTACK 期间驱动；共享的命中追踪仍留在玩家身上。

const BUFFER_WINDOW := 0.15   # 攻击输入缓冲窗口：硬直结束前 0.15s 内按才有效

var player
var index := 0
var total := 0.0
var active_from := 0.0
var active_to := 0.0
var buffered := false
var combo_next := 0
var grace := 0.0
var definition: Dictionary = {}
var air_mode := false
var air_attacks := 0


func start(idx: int) -> void:
	if player.thunder_ready:
		index = player.attacks.size() - 1
	else:
		index = clampi(idx, 0, player.attacks.size() - 1)
	player.thunder_ready = false
	air_mode = false
	definition = player.attacks[index]
	_begin()


func start_air() -> void:
	air_mode = true
	air_attacks += 1
	definition = player.air_attack
	_begin()


func _begin() -> void:
	var a: Dictionary = definition
	var startup: float = float(a["startup"]) / player.fps
	var active: float = float(a["active"]) / player.fps
	var recover: float = float(a["recover"]) / player.fps

	player._state_time = 0.0
	total = startup + active + recover
	active_from = startup
	active_to = startup + active
	buffered = false
	player._hit_done = false
	player._hit_ids.clear()
	player.state = player.State.ATTACK
	if not air_mode:
		player.velocity.x = 0.0
	player.slash.visible = false
	var heavy: bool = float(a.get("mult", 1.0)) >= 1.2
	Audio.play_varied("swing_heavy" if heavy else "swing_light", -7.0)


func process(delta: float) -> void:
	player._state_time += delta

	if not player.is_on_floor():
		player.velocity.y += player.gravity * delta

	var in_active: bool = player._state_time >= active_from and player._state_time < active_to
	if in_active and not player._hit_done:
		player._hit_done = true
		var a: Dictionary = definition
		player._do_hit(float(a["mult"]), float(a["knockback"]), player.hitbox_offset)

	player.slash.visible = in_active

	# 收招阶段可以取消进闪避（PRD 5.3「第 6 帧起可接闪避」）
	if player._state_time >= active_to and Input.is_action_just_pressed("dodge") \
			and player.dodge_cd <= 0.0 and player.is_on_floor():
		player._start_dodge(player._input_dir())
		return

	# 收招阶段保留移动与跳跃：出招后不用「松手再按」，按住方向直接走（R15 手感）
	if player._state_time >= active_to:
		var axis := Input.get_axis("move_left", "move_right")
		player.velocity.x = player._recover_vx(axis) + player._knock
		player._knock = move_toward(player._knock, 0.0, 900.0 * delta)
		if not is_zero_approx(axis):
			player._facing = signi(int(axis))
			player.visual.scale.x = player._facing
		if player.is_on_floor() and Input.is_action_just_pressed("jump"):
			player.velocity.y = player.jump_velocity
			player._jumps_left = player.max_jumps - 1
			Audio.play_varied("jump", -9.0, 0.04)
			player._end_action()
			player.move_and_slide()
			return

	# 只有地面三连才吃输入缓冲；空中要一按一段
	if accepts_buffer(player._attack_pressed()):
		buffered = true

	if player._state_time >= total:
		player.slash.visible = false
		if not air_mode and buffered:
			start((index + 1) % player.attacks.size())
			return
		player._end_action()
		if not air_mode:
			combo_next = (index + 1) % player.attacks.size()
			grace = player.combo_grace

	player.move_and_slide()


## 纯判断版本（不读 Input），便于冒烟测试直接驱动
func accepts_buffer(pressed: bool) -> bool:
	if air_mode or not pressed:
		return false
	return player._state_time >= total - BUFFER_WINDOW
