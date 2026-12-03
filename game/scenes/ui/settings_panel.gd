extends CanvasLayer
## 设置面板：音乐/音效音量、震屏强度、伤害数字、教学提示
## 布局在 settings_panel.tscn；改一项立刻生效，关闭时统一写盘（拖动滑条时不写文件）

signal closed

const VALUE_SCALE := 0.01

@onready var _bgm_slider: HSlider = $Panel/Margin/Box/BgmRow/Slider
@onready var _bgm_value: Label = $Panel/Margin/Box/BgmRow/Value
@onready var _sfx_slider: HSlider = $Panel/Margin/Box/SfxRow/Slider
@onready var _sfx_value: Label = $Panel/Margin/Box/SfxRow/Value
@onready var _shake_slider: HSlider = $Panel/Margin/Box/ShakeRow/Slider
@onready var _shake_value: Label = $Panel/Margin/Box/ShakeRow/Value
@onready var _numbers_check: CheckButton = $Panel/Margin/Box/NumbersCheck
@onready var _tutorial_check: CheckButton = $Panel/Margin/Box/TutorialCheck
@onready var _keys: Button = $Panel/Margin/Box/Keys
@onready var _logs: Button = $Panel/Margin/Box/Logs
@onready var _back: Button = $Panel/Margin/Box/Back


func _ready() -> void:
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	Audio.hook_buttons(self)
	_bind_slider(_bgm_slider, _bgm_value, "bgm")
	_bind_slider(_sfx_slider, _sfx_value, "sfx")
	_bind_slider(_shake_slider, _shake_value, "shake")
	_bind_check(_numbers_check, "numbers")
	_bind_check(_tutorial_check, "tutorial")
	_keys.pressed.connect(_open_keys)
	_logs.pressed.connect(_open_logs)
	_back.pressed.connect(_close)
	_back.grab_focus()


## 滑条范围在 .tscn 里（0–100 / 0–150），存盘值 = 滑条值 * VALUE_SCALE
func _bind_slider(slider: HSlider, value_label: Label, key: String) -> void:
	slider.value = float(Save.get_setting(key, 1.0)) / VALUE_SCALE
	slider.value_changed.connect(func(v: float) -> void:
		var stored := v * VALUE_SCALE
		Save.set_setting(key, stored)
		Settings.apply()
		_refresh_label(value_label, stored))
	_refresh_label(value_label, slider.value * VALUE_SCALE)


func _refresh_label(label: Label, stored: float) -> void:
	label.text = "%d%%" % int(round(stored * 100.0))


func _bind_check(check: CheckButton, key: String) -> void:
	check.button_pressed = bool(Save.get_setting(key, true))
	check.toggled.connect(func(on: bool) -> void:
		Save.set_setting(key, on)
		Settings.apply())


func _open_keys() -> void:
	var panel := preload("res://scenes/ui/keybindings_panel.tscn").instantiate()
	add_child(panel)


func _open_logs() -> void:
	var error := OS.shell_open(ProjectSettings.globalize_path(Log.log_dir()))
	if error != OK:
		Log.report_error("无法打开日志目录。", Log.abs_log_path())


func _close() -> void:
	Save.save_data()
	Settings.apply()
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_close()
