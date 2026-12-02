extends CanvasLayer
## 暂停菜单：Esc 呼出 / 再按关闭
## 布局在 pause_menu.tscn；结算页也是 paused=true，那种情况下本菜单不抢 Esc

const TITLE_SCENE := "res://scenes/ui/title.tscn"
const SETTINGS_PANEL := preload("res://scenes/ui/settings_panel.tscn")

var _open := false
var _settings_open := false

@onready var _first_button: Button = $Panel/Box/Continue
@onready var _restart: Button = $Panel/Box/Restart
@onready var _settings: Button = $Panel/Box/Settings
@onready var _to_title: Button = $Panel/Box/ToTitle
@onready var _quit: Button = $Panel/Box/Quit


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	Audio.hook_buttons(self)
	_first_button.pressed.connect(_close)
	_restart.pressed.connect(_on_restart)
	_settings.pressed.connect(_on_settings)
	_to_title.pressed.connect(_on_title)
	_quit.pressed.connect(func() -> void: get_tree().quit())
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause"):
		return
	# 设置面板开着时，Esc 归它管
	if _settings_open:
		return
	# 树已被别人暂停（结算页）时不要抢输入
	if get_tree().paused and not _open:
		return
	get_viewport().set_input_as_handled()
	_toggle()


func _toggle() -> void:
	_open = not _open
	visible = _open
	get_tree().paused = _open
	if _open:
		_first_button.grab_focus()


func _close() -> void:
	_open = false
	visible = false
	get_tree().paused = false


func _on_restart() -> void:
	_close()
	get_tree().reload_current_scene()


## 设置面板盖在暂停菜单上；关掉后回到暂停菜单（树仍保持暂停）
func _on_settings() -> void:
	_settings_open = true
	visible = false
	var panel := SETTINGS_PANEL.instantiate()
	add_child(panel)
	panel.closed.connect(func() -> void:
		_settings_open = false
		visible = _open
		_first_button.grab_focus())


func _on_title() -> void:
	_close()
	get_tree().change_scene_to_file(TITLE_SCENE)
