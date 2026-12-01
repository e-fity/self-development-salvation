class_name PlayerEvadeState
extends RefCounted
## 闪避（Shift）与橙闪（U）的时序。
##
## 两者都是「锁定方向 + 按剩余距离推进 + 无敌帧 + 结束回调」，
## 所以放在同一个状态对象里；玩家只负责分派与视觉/命中。
## 注意：这里直接读写玩家的公共战斗字段，和 PlayerAttackState 保持一致。

var player: Node
var action_dir := 1
var move_remaining := 0.0


# ---------------- 闪避 ----------------
func start_dodge(direction: int) -> void:
	player.state = player.State.DODGE
	player._state_time = 0.0
	action_dir = direction
	player._facing = direction
	player.visual.scale.x = player._facing
	player.dodge_cd = player.dodge_cooldown
	player.velocity.x = 0.0
	player.slash.visible = false
	move_remaining = player.dodge_distance
	player._spawn_ghosts(direction)
	Audio.play_varied("dodge", -7.0)


func process_dodge(delta: float) -> void:
	player._state_time += delta
	var frame := int(player._state_time * player.fps)

	player.invulnerable = frame >= player.dodge_invuln_from - 1 \
			and frame <= player.dodge_invuln_to - 1
	player._apply_visual_alpha()

	# 按「剩余距离」推进，保证正好 160px（按时间结束会少算一帧）
	var speed: float = player.dodge_distance / (float(player.dodge_frames) / player.fps)
	var step := minf(speed * delta, move_remaining)
	move_remaining -= step
	player.velocity.x = action_dir * (step / delta) if delta > 0.0 else 0.0

	# 先走完这一帧，再判断结束（否则最后一帧的速度会被 _end_action 清零）
	player.move_and_slide()

	if move_remaining <= 0.01 or player._state_time >= float(player.dodge_frames + 1) / player.fps:
		var followup: bool = player._trial_followup_buffered \
				and player.skill2_cd <= 0.0 and player.is_on_floor()
		player._end_action()
		if followup:
			player._start_skill2()


# ---------------- 橙闪 ----------------
func start_dash() -> void:
	player.state = player.State.DASH
	player._state_time = 0.0
	action_dir = player._facing
	player.dash_cd = player.dash_cooldown
	player._hit_done = false
	player._hit_ids.clear()
	player.velocity.x = 0.0
	player.slash.visible = true
	move_remaining = player.dash_distance
	Audio.play("dash", -3.0)


func process_dash(delta: float) -> void:
	player._state_time += delta
	var frame := int(player._state_time * player.fps)

	player.invulnerable = frame >= player.dash_invuln_from - 1 \
			and frame <= player.dash_invuln_to - 1
	player._apply_visual_alpha()

	# 正好推进 220px，推进完立刻停住
	if move_remaining > 0.01 \
			and player._state_time < float(player.dash_move_frames + 1) / player.fps:
		var speed: float = player.dash_distance / (float(player.dash_move_frames) / player.fps)
		var step := minf(speed * delta, move_remaining)
		move_remaining -= step
		player.velocity.x = action_dir * (step / delta) if delta > 0.0 else 0.0
	else:
		player.velocity.x = 0.0
		player.slash.visible = false

	if player.invulnerable and not player._hit_done:
		player._hit_done = true
		player._do_hit(player.dash_mult, player.dash_knockback, player.hitbox_offset)

	var finished: bool = player._state_time >= float(player.dash_frames) / player.fps
	if finished:
		player.velocity.x = 0.0
	player.move_and_slide()

	# 雷痕命中后保留无敌帧，结束时可以用重斩取消余下收招。
	if player._trial_skill_hit and player._trial_followup_buffered \
			and not player.invulnerable and player.is_on_floor():
		player._end_action()
		player._facing = player._input_dir()
		player.visual.scale.x = player._facing
		player._start_attack(0)
	elif finished:
		player._end_action()
