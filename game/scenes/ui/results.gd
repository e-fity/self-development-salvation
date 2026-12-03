extends CanvasLayer
## 结算页：评价 S/A/B、用时、受伤、最高连击、金币。
## 布局在 results.tscn，脚本负责评级、写成绩和按钮跳转。

@onready var _panel: PanelContainer = $Panel
@onready var _title: Label = $Panel/Box/Title
@onready var _grade_label: Label = $Panel/Box/Grade
@onready var _row_time: Label = $Panel/Box/RowTime
@onready var _row_hits: Label = $Panel/Box/RowHits
@onready var _row_combo: Label = $Panel/Box/RowCombo
@onready var _row_gold: Label = $Panel/Box/RowGold
@onready var _row_total_gold: Label = $Panel/Box/RowTotalGold
@onready var _row_best_grade: Label = $Panel/Box/RowBestGrade
@onready var _breakdown: Label = $Panel/Box/Breakdown
@onready var _again: Button = $Panel/Box/Buttons/Again
@onready var _to_title: Button = $Panel/Box/Buttons/ToTitle

var _stats := {}
var _recorded_run := true


func _ready() -> void:
	_again.pressed.connect(_on_again)
	_to_title.pressed.connect(_on_title)


func setup(stats: Dictionary, record_run := true) -> void:
	_stats = stats
	_recorded_run = record_run
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 50
	# 记账：金币累加、评价取最好、最快用时取最小（内部原子写盘）
	if _recorded_run:
		Save.record_run(float(_stats.get("time", 0.0)), _grade(), int(_stats.get("gold", 0)))
	_apply_stats()
	Audio.play("victory", -4.0)
	Audio.hook_buttons(self)


func _apply_stats() -> void:
	var grade := _grade()
	var grade_color := _grade_color(grade)
	_title.text = "关卡完成" if _recorded_run else "试炼完成"
	_grade_label.text = grade
	_grade_label.add_theme_color_override("font_color", grade_color)
	var style := _panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	if style != null:
		style.border_color = grade_color
		_panel.add_theme_stylebox_override("panel", style)

	var time_s: float = _stats.get("time", 0.0)
	_set_row(_row_time, "用时", _time_text(time_s))
	_set_row(_row_hits, "受伤", "%d 次" % int(_stats.get("hits", 0)))
	_set_row(_row_combo, "最高连击", "%d" % int(_stats.get("max_combo", 0)))
	_set_row(_row_gold, "本局金币", "%d" % int(_stats.get("gold", 0)))

	_row_total_gold.visible = _recorded_run
	_row_best_grade.visible = _recorded_run
	if _recorded_run:
		_set_row(_row_total_gold, "累计金币", "%d" % int(Save.data.get("gold", 0)))
		_set_row(_row_best_grade, "最好评价", String(Save.data.get("best_grade", "—")))

	var score := _score()
	_breakdown.text = "评分 %d · 时间 %d / 受伤 %d / 连击 %d" % [
		int(score["total"]), int(score["time"]), int(score["hits"]), int(score["combo"])]


func _set_row(label: Label, name: String, value: String) -> void:
	label.text = "%-8s %s" % [name, value]


func _time_text(time_s: float) -> String:
	if time_s < 60.0:
		return "%.1f 秒" % time_s
	return "%d 分 %02d 秒" % [int(time_s) / 60, int(time_s) % 60]


func _grade_color(grade: String) -> Color:
	match grade:
		"S":
			return Color(1.0, 0.82, 0.2)
		"A":
			return Color(0.55, 0.85, 1.0)
		_:
			return Color(0.7, 0.72, 0.78)


## 三维度加权：时间 40 + 受伤 35 + 连击 25
func _score() -> Dictionary:
	var time_s: float = _stats.get("time", 999.0)
	var hits: int = int(_stats.get("hits", 99))
	var combo: int = int(_stats.get("max_combo", 0))

	var time_score := 40.0 if time_s <= 150.0 else (24.0 if time_s <= 240.0 else 10.0)
	var hit_score := 35.0 if hits == 0 else (24.0 if hits <= 3 else 10.0)
	var combo_score := 25.0 if combo >= 30 else (17.0 if combo >= 15 else 8.0)

	return {
		"total": time_score + hit_score + combo_score,
		"time": time_score,
		"hits": hit_score,
		"combo": combo_score,
	}


func _grade() -> String:
	var total: float = _score()["total"]
	if total >= 90.0:
		return "S"
	if total >= 70.0:
		return "A"
	return "B"


func _on_again() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_title() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/ui/title.tscn")
