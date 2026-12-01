class_name PlayerPose
extends RefCounted
## 玩家立绘/占位图的程序化姿态。
## 只读 player 的状态快照，不碰碰撞、刀光、相机和伤害结算。

var time := 0.0
var land_left := 0.0


func update(pose_node: Node2D, player: Node, delta: float) -> void:
	time += delta
	land_left = maxf(0.0, land_left - delta)

	var offset := Vector2.ZERO
	var stretch := Vector2.ONE
	var tilt := 0.0

	if player.state == player.State.ATTACK:
		var last_ground_hit: bool = not player._air_mode \
				and player._atk_index == player.attacks.size() - 1
		var force := 1.3 if last_ground_hit else 1.0
		if player._state_time < player._active_from:
			var windup: float = player._state_time / maxf(player._active_from, 0.001)
			offset = Vector2(-8.0, 0.0) * windup * force
			tilt = -0.15 * windup * force
		else:
			var recovery: float = maxf(0.0, player._state_time - player._active_to)
			var follow: float = 1.0 - clampf(
				recovery / maxf(player._atk_total - player._active_to, 0.001), 0, 1)
			offset = Vector2(15.0, 0.0) * follow * force
			tilt = 0.21 * follow * force
	elif player.state == player.State.DODGE or player.state == player.State.DASH:
		stretch = Vector2(1.12, 0.78)
		tilt = 0.22 * float(player.action_dir() * player._facing)
	elif player.state == player.State.IDLE:
		if not player.is_on_floor():
			var rising: bool = player.velocity.y < 0.0
			stretch = Vector2(0.94, 1.05) if rising else Vector2(1.03, 0.96)
			tilt = -0.06 if rising else 0.10
		elif land_left > 0.0:
			stretch = Vector2.ONE.lerp(Vector2(1.12, 0.88), land_left / 0.12)
		elif absf(player.velocity.x) > 10.0:
			var step := sin(time * 23.0)
			offset.y = -absf(step) * 7.0
			stretch.y += step * 0.025
			tilt = (0.11 + step * 0.03) * signf(player.velocity.x * player._facing)
		else:
			stretch.y += sin(time * 2.8) * 0.014

	var weight := 1.0 - exp(-28.0 * delta)
	pose_node.position = pose_node.position.lerp(offset, weight)
	pose_node.rotation = lerpf(pose_node.rotation, tilt, weight)
	pose_node.scale = pose_node.scale.lerp(stretch, weight)
