extends CanvasLayer
## 按键设置：列出 10 个动作，点「修改」后捕获下一个键盘键或手柄键。
## 绑定写 user://input_bindings.cfg；恢复默认会删掉配置并重载 project.godot。

signal closed

@onready var _rows: VBoxContainer = $Panel/Margin/Box/Rows
@onready var _hint: Label = $Panel/Margin/Box/Hint
@onready var _reset_btn: Button = $Panel/Margin/Box/Bottom/Reset
@onready var _back_btn: Button = $Panel/Margin/Box/Bottom/Back

var _capture_action := ""
var _capture_row := -1


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in _rows.get_child_count():
		var row := _rows.get_child(i)
		row.get_node("Name").text = InputBindings.ACTION_LABELS[InputBindings.ACTIONS[i]]
		row.get_node("Edit").pressed.connect(_start_capture.bind(i))
	_reset_btn.pressed.connect(_reset_bindings)
	_back_btn.pressed.connect(_close)
	_refresh()
	_back_btn.grab_focus()
	Audio.hook_buttons(self)


func _start_capture(index: int) -> void:
	_capture_row = index
	_capture_action = InputBindings.ACTIONS[index]
	_hint.text = "按下要绑定到「%s」的键或手柄键…（Esc 取消）" % InputBindings.ACTION_LABELS[_capture_action]
	_rows.get_child(index).get_node("Edit").text = "等待…"
	# 释放焦点，避免手柄 A/B 被按钮当成 ui_accept/ui_cancel 吞掉
	get_viewport().gui_release_focus()


func _unhandled_input(event: InputEvent) -> void:
	if _capture_action.is_empty():
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			_close()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE:
			_cancel_capture()
		else:
			var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
			InputBindings.set_key(_capture_action, code)
			_finish_capture()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed:
		InputBindings.set_pad(_capture_action, event.button_index)
		_finish_capture()
		get_viewport().set_input_as_handled()


func _finish_capture() -> void:
	_capture_action = ""
	_capture_row = -1
	_hint.text = "已保存。点「修改」可继续调整；Esc 关闭。"
	_refresh()
	_back_btn.grab_focus()


func _cancel_capture() -> void:
	var index := _capture_row
	_capture_action = ""
	_capture_row = -1
	_hint.text = "已取消，未改动绑定。"
	_refresh()
	if index >= 0 and index < _rows.get_child_count():
		_rows.get_child(index).get_node("Edit").grab_focus()


func _refresh() -> void:
	for i in _rows.get_child_count():
		var action: String = InputBindings.ACTIONS[i]
		_rows.get_child(i).get_node("Binding").text = InputBindings.describe(action)
		_rows.get_child(i).get_node("Edit").text = "修改"


func _reset_bindings() -> void:
	InputBindings.reset()
	_hint.text = "已恢复默认绑定（键盘 + 手柄）。"
	_refresh()
	_back_btn.grab_focus()


func _close() -> void:
	closed.emit()
	queue_free()
