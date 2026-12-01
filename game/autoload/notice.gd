extends CanvasLayer
## 全局提示条：存档失败、账号服务异常等需要玩家知道的问题显示在屏幕顶部。
## 不拦截输入；错误停留 8 秒，警告停留 5 秒，多条按顺序显示。

var _panel: PanelContainer
var _label: Label
var _timer: Timer
var _queue: Array[Dictionary] = []
var _showing := false


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	Log.user_error.connect(_on_error)
	Log.user_warning.connect(_on_warning)


func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_TOP_WIDE)
	center.offset_left = 0
	center.offset_right = 0
	center.offset_top = 24
	center.offset_bottom = 170
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(760, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.26, 0.09, 0.10, 0.96)
	style.border_color = Color(0.85, 0.38, 0.36, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_panel)

	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.90))
	_panel.add_child(_label)

	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_hide_current)
	add_child(_timer)


func show_message(text: String, is_error := true, seconds := 8.0) -> void:
	_queue.append({"text": text, "error": is_error, "seconds": seconds})
	if not _showing:
		_show_next()


func message_text() -> String:
	return _label.text if _label != null else ""


## 测试或切场景时清空队列，避免旧提示残留
func clear() -> void:
	_queue.clear()
	_timer.stop()
	_showing = false
	if _panel != null:
		_panel.visible = false


func is_showing() -> bool:
	return _showing


func _on_error(message: String, detail: String) -> void:
	show_message(_compose(message, detail), true, 8.0)


func _on_warning(message: String, detail: String) -> void:
	show_message(_compose(message, detail), false, 5.0)


func _compose(message: String, detail: String) -> String:
	if detail.is_empty():
		return message
	return "%s\n%s" % [message, detail]


func _show_next() -> void:
	if _queue.is_empty():
		_showing = false
		_panel.visible = false
		return
	var item: Dictionary = _queue.pop_front()
	_showing = true
	_label.text = str(item["text"])
	var is_error := bool(item["error"])
	var style: StyleBoxFlat = _panel.get_theme_stylebox("panel")
	style.bg_color = Color(0.26, 0.09, 0.10, 0.96) if is_error else Color(0.12, 0.18, 0.26, 0.96)
	style.border_color = Color(0.85, 0.38, 0.36, 0.95) if is_error else Color(0.45, 0.65, 0.90, 0.95)
	_panel.visible = true
	_timer.start(float(item["seconds"]))


func _hide_current() -> void:
	_showing = false
	_show_next()
