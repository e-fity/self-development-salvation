class_name InputBindings
## 输入绑定：键盘沿用 project.godot，手柄默认值在这里补齐。
## 重绑定只覆盖同设备类型的默认事件，鼠标攻击键保留；写 user://input_bindings.cfg。

const ACTIONS: Array[String] = [
	"move_left", "move_right", "jump", "attack", "skill1",
	"skill2", "ultimate", "dodge", "pause", "retry",
]
const ACTION_LABELS := {
	"move_left": "左移",
	"move_right": "右移",
	"jump": "跳跃",
	"attack": "攻击",
	"skill1": "逆鳞",
	"skill2": "零点",
	"ultimate": "终极",
	"dodge": "闪避",
	"pause": "暂停",
	"retry": "重试",
}
const PAD_DEFAULTS := {
	"move_left": [["button", 13], ["axis", 0, -1.0]],
	"move_right": [["button", 14], ["axis", 0, 1.0]],
	"jump": [["button", 0]],
	"attack": [["button", 2]],
	"skill1": [["button", 3]],
	"skill2": [["button", 10]],
	"ultimate": [["axis", 5, 1.0]],
	"dodge": [["button", 1]],
	"pause": [["button", 6]],
	"retry": [["button", 4]],
}
const PAD_NAMES := {
	0: "A", 1: "B", 2: "X", 3: "Y", 4: "Back", 5: "Guide", 6: "Start",
	7: "LS", 8: "RS", 9: "LB", 10: "RB", 11: "D↑", 12: "D↓", 13: "D←", 14: "D→",
}
const UI_PAD_DEFAULTS := {
	"ui_accept": [["button", 0]],
	"ui_cancel": [["button", 1]],
	"ui_left": [["button", 13], ["axis", 0, -1.0]],
	"ui_right": [["button", 14], ["axis", 0, 1.0]],
	"ui_up": [["button", 11], ["axis", 1, -1.0]],
	"ui_down": [["button", 12], ["axis", 1, 1.0]],
}


static func apply() -> void:
	InputMap.load_from_project_settings()
	_add_pad_defaults(PAD_DEFAULTS)
	_add_pad_defaults(UI_PAD_DEFAULTS)
	var cfg := _load()
	for action in ACTIONS:
		if cfg.has_section_key("keys", action):
			_replace_key(action, int(cfg.get_value("keys", action)))
		if cfg.has_section_key("pads", action):
			_replace_pad(action, int(cfg.get_value("pads", action)))


static func set_key(action: String, physical_keycode: int) -> void:
	if not ACTIONS.has(action):
		return
	var cfg := _load()
	cfg.set_value("keys", action, physical_keycode)
	cfg.save(_config_path())
	apply()


static func set_pad(action: String, button_index: int) -> void:
	if not ACTIONS.has(action):
		return
	var cfg := _load()
	cfg.set_value("pads", action, button_index)
	cfg.save(_config_path())
	apply()


static func reset() -> void:
	var path := _config_path()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	apply()


static func describe(action: String) -> String:
	var parts: Array[String] = []
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
			parts.append(OS.get_keycode_string(code))
		elif event is InputEventJoypadButton:
			parts.append(str(PAD_NAMES.get(event.button_index, "按键%d" % event.button_index)))
		elif event is InputEventJoypadMotion:
			parts.append(_axis_name(event.axis, event.axis_value))
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			parts.append("鼠标左键")
	return " / ".join(parts)


static func has_pad(action: String) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			return true
	return false


static func _add_pad_defaults(defaults: Dictionary) -> void:
	for action in defaults:
		for spec in defaults[action]:
			if spec[0] == "button":
				var button := InputEventJoypadButton.new()
				button.button_index = int(spec[1])
				InputMap.action_add_event(action, button)
			else:
				var motion := InputEventJoypadMotion.new()
				motion.axis = int(spec[1])
				motion.axis_value = float(spec[2])
				InputMap.action_add_event(action, motion)


static func _replace_key(action: String, physical_keycode: int) -> void:
	_erase_device_events(action, "key")
	var event := InputEventKey.new()
	event.physical_keycode = physical_keycode
	InputMap.action_add_event(action, event)


static func _replace_pad(action: String, button_index: int) -> void:
	_erase_device_events(action, "pad")
	var event := InputEventJoypadButton.new()
	event.button_index = button_index
	InputMap.action_add_event(action, event)


static func _erase_device_events(action: String, kind: String) -> void:
	for event in InputMap.action_get_events(action):
		if kind == "key" and event is InputEventKey:
			InputMap.action_erase_event(action, event)
		elif kind == "pad" and (event is InputEventJoypadButton or event is InputEventJoypadMotion):
			InputMap.action_erase_event(action, event)


static func _axis_name(axis: int, value: float) -> String:
	if axis == 0:
		return "左摇杆←" if value < 0.0 else "左摇杆→"
	if axis == 1:
		return "左摇杆↑" if value < 0.0 else "左摇杆↓"
	if axis == 4 and value > 0.0:
		return "LT"
	if axis == 5 and value > 0.0:
		return "RT"
	return "轴%d" % axis


static func _config_path() -> String:
	var base := OS.get_environment("SALVATION_SAVE_DIR")
	if base.is_empty():
		base = "user://"
	elif not base.ends_with("/") and not base.ends_with("\\"):
		base += "/"
	return base.path_join("input_bindings.cfg")


static func _load() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(_config_path())
	return cfg
