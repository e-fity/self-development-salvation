class_name PlayerSkillState
extends RefCounted
## 逆鳞（L）与零点（I）的时序。
##
## 两个技能都是「起手 → 判定帧 → 收招」，判定分别走圆形/矩形查询；
## 玩家只保留公共命中、能量与视觉资源。
## 注意：这里直接读写玩家的战斗字段，和 Attack/Evade 状态保持一致。

var player: Node
## 零点实际使用的倍率（含连击加成），供测试与调试读取
var ult_mult_applied := 0.0


# ---------------- 逆鳞（L） ----------------
func start_skill2() -> void:
	player.state = player.State.SKILL2
	player._state_time = 0.0
	player._hit_done = false
	player._hit_ids.clear()
	player.velocity.x = 0.0
	player.slash.visible = false
	player._super_armor = player.skill2_armor      # 2 秒霸体：起手即生效
	Audio.play_varied("swing_heavy", -5.0, 0.9)


func process_skill2(delta: float) -> void:
	player._state_time += delta
	if not player.is_on_floor():
		player.velocity.y += player.gravity * delta

	var active_from: float = float(player.skill2_startup) / player.fps
	var active_to: float = float(player.skill2_startup + player.skill2_active) / player.fps
	var in_active: bool = player._state_time >= active_from \
			and player._state_time < active_to

	if in_active and not player._hit_done:
		player._hit_done = true
		# 判定帧才消耗冷却：起手被打断不产生伤害，也不该进 CD（PRD 4.3 硬规则 3）
		player.skill2_cd = player.skill2_cooldown
		player._play_ring()
		player._hit_circle(player.skill2_mult, player.skill2_knockback,
				player.global_position, player.skill2_radius, 12, player.skill2_hitstop)

	player.slash.visible = in_active

	# 余烬命中时，判定结束即可兑现预按的闪避。常规逆鳞仍从第 8 帧起可取消。
	var followup: bool = player._trial_skill_hit and player._trial_followup_buffered \
			and player._state_time >= active_to
	var normal_cancel: bool = player._state_time >= float(8) / player.fps \
			and Input.is_action_just_pressed("dodge")
	if (followup or normal_cancel) and player.dodge_cd <= 0.0 and player.is_on_floor():
		player._end_action()
		player._start_dodge(player._input_dir())
		return

	if player._state_time >= float(player.skill2_frames) / player.fps:
		player._end_action()

	player.move_and_slide()


# ---------------- 零点（I） ----------------
func start_ultimate() -> void:
	player.state = player.State.ULTIMATE
	player._state_time = 0.0
	player._hit_done = false
	player._hit_ids.clear()
	ult_mult_applied = player.ult_mult
	player.velocity.x = 0.0
	player.slash.visible = false
	Audio.play_varied("swing_heavy", -2.0, 0.7)


func process_ultimate(delta: float) -> void:
	player._state_time += delta
	if not player.is_on_floor():
		player.velocity.y += player.gravity * delta

	var active_from: float = float(player.ult_startup) / player.fps
	var active_to: float = float(player.ult_startup + player.ult_active) / player.fps
	var in_active: bool = player._state_time >= active_from \
			and player._state_time < active_to
	player.invulnerable = in_active           # 7–12 帧无敌（PRD 4.3 / 4.5）
	player._apply_visual_alpha()

	if in_active and not player._hit_done:
		player._hit_done = true
		var bonus: float = minf(float(player.combo) * player.ult_combo_bonus,
				player.ult_combo_cap)
		ult_mult_applied = player.ult_mult * (1.0 + bonus)
		player._play_ult_bar()
		player._hit_rect(ult_mult_applied, player.ult_knockback, player.global_position,
				Vector2(player.ult_width, player.ult_height), 64, player.ult_hitstop)
		# 判定帧清空能量；放在命中之后，避免把这一刀的 +6 又收回来
		player.energy = 0.0

	player.slash.visible = in_active

	if player._state_time >= float(player.ult_frames) / player.fps:
		player._end_action()

	player.move_and_slide()
