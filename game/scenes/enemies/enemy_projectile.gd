extends Node2D
## 远程敌人的直线投射物：走世界坐标，每物理帧用圆形查询玩家层，命中即结算。
## 形状/查询对象复用（RectQuery），不逐帧 new。

const LIFETIME := 3.0

var speed := 460.0
var damage := 7.0
var radius := 9.0
var direction := Vector2.RIGHT

var _ttl := LIFETIME
var _rect := RectQuery.new()


func _ready() -> void:
	add_to_group("projectile")


func setup(dir: Vector2, spd: float, dmg: float, rad: float) -> void:
	direction = dir.normalized()
	speed = spd
	damage = dmg
	radius = rad
	rotation = direction.angle()


func _draw() -> void:
	draw_circle(Vector2.ZERO, radius * 2.0, Color(0.95, 0.62, 0.30, 0.18))
	draw_circle(Vector2.ZERO, radius, Color(0.95, 0.62, 0.30, 0.95))
	draw_line(Vector2(-radius * 2.6, 0.0), Vector2.ZERO, Color(0.95, 0.62, 0.30, 0.35), 2.0)


func _physics_process(delta: float) -> void:
	position += direction * speed * delta
	_ttl -= delta
	if _ttl <= 0.0:
		queue_free()
		return
	var space := get_world_2d().direct_space_state
	for body in _rect.circle_bodies(space, global_position, radius, 1, 4):
		if body.has_method("take_damage"):
			body.take_damage(damage, signi(int(direction.x)))
			queue_free()
			return
