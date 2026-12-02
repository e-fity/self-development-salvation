extends Control
## 标题页：选择登录或访客身份后进入游戏菜单
## 「继续」只在有进行中的检查点进度时可用；「开始游戏」会清空进度重开

const LEVEL_SCENE := "res://scenes/levels/level.tscn"
const TRIAL_SCENE := "res://scenes/levels/rain_trial.tscn"
const SETTINGS_PANEL := preload("res://scenes/ui/settings_panel.tscn")
## 版本号只在 project.godot 维护一份，界面直接读
const FALLBACK_VERSION := "0.2.0"

var _continue_btn: Button
var _start_btn: Button
var _trial_btn: Button
var _settings_btn: Button
var _settings_open := false
var _account_form: VBoxContainer
var _game_menu: VBoxContainer
var _identity_label: Label
var _email_field: LineEdit
var _otp_field: LineEdit
var _remember_check: CheckBox
var _request_code_btn: Button
var _verify_code_btn: Button
var _guest_btn: Button
var _logout_btn: Button
var _export_btn: Button
var _delete_btn: Button
var _mailbox_btn: Button
var _account_status: Label
var _menu_status: Label
var _delete_dialog: ConfirmationDialog
var _account_busy := false


func _ready() -> void:
	_build()
	_report_state()
	_restore_session()
	Audio.hook_buttons(self)
	Audio.start_music()


func _restore_session() -> void:
	if Accounts.has_identity():
		return
	_set_account_busy(true)
	_account_status.text = "正在恢复上次登录…"
	var restored := await Accounts.restore_session()
	if not is_inside_tree():
		return
	_set_account_busy(false)
	if restored:
		Save.set_profile(Accounts.user_id())
		Settings.apply()
		_refresh_identity_menu()
	else:
		_account_status.text = ""


func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	# 夜色底
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.043, 0.055, 0.086)
	add_child(bg)

	# 霓虹装饰：两条细竖线 + 一道地平线
	for x in [430.0, 1490.0]:
		var bar := ColorRect.new()
		bar.position = Vector2(x, 250)
		bar.size = Vector2(2, 520)
		bar.color = Color(0.184, 0.42, 0.847, 0.35)
		add_child(bar)

	var horizon := ColorRect.new()
	horizon.position = Vector2(430, 700)
	horizon.size = Vector2(1062, 2)
	horizon.color = Color(0.941, 0.541, 0.141, 0.35)
	add_child(horizon)

	var box := VBoxContainer.new()
	box.position = Vector2(620, 252)
	box.custom_minimum_size = Vector2(680, 0)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	add_child(box)

	var title := Label.new()
	title.text = "自我开发——拯救"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.90, 0.93, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var sub := Label.new()
	sub.text = "Self-Development: Salvation  ·  竖切片"
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", Color(0.55, 0.60, 0.72))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 40)
	box.add_child(gap)

	_build_account_form()
	box.add_child(_account_form)

	_game_menu = VBoxContainer.new()
	_game_menu.add_theme_constant_override("separation", 18)
	box.add_child(_game_menu)
	_identity_label = Label.new()
	_identity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_identity_label.add_theme_color_override("font_color", Color(0.70, 0.80, 0.95))
	_identity_label.add_theme_font_size_override("font_size", 20)
	_game_menu.add_child(_identity_label)

	_menu_status = Label.new()
	_menu_status.custom_minimum_size = Vector2(560, 0)
	_menu_status.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_menu_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_menu_status.add_theme_font_size_override("font_size", 17)
	_menu_status.add_theme_color_override("font_color", Color(0.62, 0.70, 0.84))
	_game_menu.add_child(_menu_status)

	_start_btn = _make_button("开始游戏", 26, Color(0.184, 0.42, 0.847))
	_start_btn.pressed.connect(_on_start)
	_game_menu.add_child(_start_btn)

	_continue_btn = _make_button("继续", 22, Color(0.16, 0.18, 0.24))
	_continue_btn.pressed.connect(_on_continue)
	_game_menu.add_child(_continue_btn)

	_trial_btn = _make_button("雨巷试炼", 22, Color(0.15, 0.32, 0.35))
	_trial_btn.pressed.connect(_on_trial)
	_game_menu.add_child(_trial_btn)

	_settings_btn = _make_button("设置", 22, Color(0.16, 0.18, 0.24))
	_settings_btn.pressed.connect(_on_settings)
	_game_menu.add_child(_settings_btn)

	_logout_btn = _make_button("退出登录", 20, Color(0.20, 0.15, 0.19))
	_logout_btn.custom_minimum_size = Vector2(360, 50)
	_logout_btn.pressed.connect(_on_logout)
	_game_menu.add_child(_logout_btn)

	_export_btn = _make_button("导出账号数据", 18, Color(0.16, 0.22, 0.30))
	_export_btn.custom_minimum_size = Vector2(360, 46)
	_export_btn.pressed.connect(_on_export_data)
	_game_menu.add_child(_export_btn)

	_delete_btn = _make_button("删除账号", 18, Color(0.34, 0.14, 0.16))
	_delete_btn.custom_minimum_size = Vector2(360, 46)
	_delete_btn.pressed.connect(_on_delete_account)
	_game_menu.add_child(_delete_btn)

	var quit := _make_button("退出", 22, Color(0.16, 0.18, 0.24))
	quit.pressed.connect(func() -> void: get_tree().quit())
	box.add_child(quit)

	var foot := Label.new()
	var version := str(ProjectSettings.get_setting("application/config/version", FALLBACK_VERSION))
	foot.text = "v%s 灰盒 M1" % version
	foot.add_theme_font_size_override("font_size", 16)
	foot.add_theme_color_override("font_color", Color(0.38, 0.42, 0.52))
	foot.position = Vector2(0, 1000)
	foot.size = Vector2(1920, 30)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(foot)

	_refresh_identity_menu()

func _build_account_form() -> void:
	_account_form = VBoxContainer.new()
	_account_form.add_theme_constant_override("separation", 14)
	_request_code_btn = _make_button("发送验证码", 22, Color(0.16, 0.24, 0.38))
	_request_code_btn.pressed.connect(_on_request_code)
	_email_field = _add_account_row("邮箱地址", 254, _request_code_btn)
	_email_field.text_submitted.connect(func(_text: String) -> void: _on_request_code())

	_verify_code_btn = _make_button("登录 / 注册", 22, Color(0.184, 0.42, 0.847))
	_verify_code_btn.pressed.connect(_on_verify_code)
	_otp_field = _add_account_row("6 位验证码", 6, _verify_code_btn)
	_otp_field.text_submitted.connect(func(_text: String) -> void: _on_verify_code())

	_remember_check = CheckBox.new()
	_remember_check.text = "记住登录（本机加密保存）"
	_remember_check.button_pressed = false
	_remember_check.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_remember_check.add_theme_font_size_override("font_size", 18)
	_account_form.add_child(_remember_check)

	_account_status = Label.new()
	_account_status.custom_minimum_size = Vector2(560, 32)
	_account_status.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_account_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_account_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_account_status.add_theme_color_override("font_color", Color(0.78, 0.83, 0.94))
	_account_status.add_theme_font_size_override("font_size", 19)
	_account_form.add_child(_account_status)

	_mailbox_btn = _make_button("打开测试收件箱", 21, Color(0.16, 0.22, 0.34))
	_mailbox_btn.pressed.connect(_on_open_mailbox)
	_mailbox_btn.hide()
	_account_form.add_child(_mailbox_btn)

	_guest_btn = _make_button("访客进入", 24, Color(0.15, 0.32, 0.35))
	_guest_btn.pressed.connect(_on_guest)
	_account_form.add_child(_guest_btn)


func _add_account_row(placeholder: String, limit: int, action: Button) -> LineEdit:
	var row := HBoxContainer.new()
	row.custom_minimum_size.x = 560
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.add_theme_constant_override("separation", 12)
	_account_form.add_child(row)
	var field := LineEdit.new()
	field.placeholder_text = placeholder
	field.max_length = limit
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.add_theme_font_size_override("font_size", 24)
	row.add_child(field)
	action.custom_minimum_size.x = 172
	row.add_child(action)
	return field


func _refresh_identity_menu() -> void:
	var chosen := Accounts.has_identity()
	_account_form.visible = not chosen
	_game_menu.visible = chosen
	if chosen:
		var account := Accounts.has_account()
		_identity_label.text = Accounts.identity_text()
		_logout_btn.visible = account
		_export_btn.visible = account
		_delete_btn.visible = account
		_menu_status.text = ""
		_report_state()
		_start_btn.grab_focus()
	else:
		_email_field.grab_focus()


func _set_menu_busy(busy: bool) -> void:
	_start_btn.disabled = busy
	_trial_btn.disabled = busy
	_settings_btn.disabled = busy
	_logout_btn.disabled = busy
	_export_btn.disabled = busy
	_delete_btn.disabled = busy
	if busy:
		_continue_btn.disabled = true
	else:
		_report_state()


func _set_account_busy(busy: bool) -> void:
	_account_busy = busy
	_request_code_btn.disabled = busy
	_verify_code_btn.disabled = busy
	_guest_btn.disabled = busy
	_remember_check.disabled = busy
	_email_field.editable = not busy
	_otp_field.editable = not busy


func _on_request_code() -> void:
	if _account_busy or Accounts.has_identity():
		return
	var email := _email_field.text.strip_edges()
	if not email.contains("@"):
		_account_status.text = "请输入有效邮箱。"
		return
	_set_account_busy(true)
	_mailbox_btn.hide()
	_account_status.text = "正在获取验证码…"
	var problem := await Accounts.send_code(email)
	if not is_inside_tree():
		return
	_set_account_busy(false)
	if not problem.is_empty():
		_account_status.text = problem
		return
	var mailbox := Accounts.test_mailbox()
	_mailbox_btn.visible = not mailbox.is_empty() and DirAccess.dir_exists_absolute(mailbox)
	_account_status.text = (
		"打开测试收件箱，查看刚生成的邮件里的 otp。" if _mailbox_btn.visible
		else "验证码已生成，请查看收件箱。"
	)
	_otp_field.clear()
	_otp_field.grab_focus()


func _on_verify_code() -> void:
	if _account_busy or Accounts.has_identity():
		return
	var email := _email_field.text.strip_edges()
	var otp := _otp_field.text.strip_edges()
	if not email.contains("@"):
		_account_status.text = "请输入有效邮箱。"
		return
	if otp.length() != 6 or not otp.is_valid_int():
		_account_status.text = "请输入 6 位验证码。"
		return
	_set_account_busy(true)
	_account_status.text = "正在验证…"
	var problem := await Accounts.verify_code(email, otp, _remember_check.button_pressed)
	if not is_inside_tree():
		return
	_set_account_busy(false)
	if problem.is_empty():
		_otp_field.clear()
		Save.set_profile(Accounts.user_id())
		Settings.apply()
		_account_status.text = "已登录，账号存档已切换。"
		_refresh_identity_menu()
	else:
		_account_status.text = problem


func _on_logout() -> void:
	if _account_busy or not Accounts.has_account():
		return
	_account_busy = true
	_logout_btn.disabled = true
	await Accounts.logout()
	if not is_inside_tree():
		return
	_account_busy = false
	_logout_btn.disabled = false
	Save.set_profile("")
	Settings.apply()
	_account_status.text = "已退出登录。"
	_refresh_identity_menu()


func _on_export_data() -> void:
	if _account_busy or not Accounts.has_account():
		return
	var payload := {
		"exported_at": Time.get_datetime_string_from_system(true),
		"account": {"id": Accounts.user_id(), "email": Accounts.email()},
		"save": Save.data,
	}
	var path := Save.abs_save_path().get_base_dir().path_join("account-export.json")
	if not DirAccess.dir_exists_absolute(path.get_base_dir()):
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_menu_status.text = "导出失败：无法写入账号数据。"
		return
	file.store_string(JSON.stringify(payload, "  "))
	file.close()
	_menu_status.text = "已导出到 " + path


func _on_delete_account() -> void:
	if _account_busy or not Accounts.has_account() or _delete_dialog != null:
		return
	_delete_dialog = ConfirmationDialog.new()
	_delete_dialog.title = "删除账号"
	_delete_dialog.dialog_text = "将永久删除账号及其登录会话，无法撤销。\n本地存档不会自动删除。"
	_delete_dialog.ok_button_text = "永久删除"
	_delete_dialog.cancel_button_text = "取消"
	_delete_dialog.confirmed.connect(_on_delete_confirmed)
	_delete_dialog.canceled.connect(_on_delete_canceled)
	add_child(_delete_dialog)
	_delete_dialog.popup_centered(Vector2i(620, 220))


func _on_delete_confirmed() -> void:
	if _delete_dialog != null:
		_delete_dialog.queue_free()
		_delete_dialog = null
	_account_busy = true
	_set_menu_busy(true)
	_menu_status.text = "正在删除账号…"
	var problem := await Accounts.delete_account()
	if not is_inside_tree():
		return
	_account_busy = false
	_set_menu_busy(false)
	if problem.is_empty():
		Save.set_profile("")
		Settings.apply()
		_account_status.text = "账号已删除，已回到访客身份。"
		_refresh_identity_menu()
	else:
		_menu_status.text = problem


func _on_delete_canceled() -> void:
	if _delete_dialog != null:
		_delete_dialog.queue_free()
		_delete_dialog = null


func _on_open_mailbox() -> void:
	if OS.shell_open(Accounts.test_mailbox()) != OK:
		_account_status.text = "请到项目的 server/accounts/.data/mailbox 查看。"


func _on_guest() -> void:
	if not _account_busy:
		Accounts.choose_guest()
		Save.set_profile("")
		Settings.apply()
		_refresh_identity_menu()


func _make_button(text: String, font_size: int, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(360, 62)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", font_size)

	var normal := StyleBoxFlat.new()
	normal.bg_color = color
	normal.set_corner_radius_all(10)

	var hover := StyleBoxFlat.new()
	hover.bg_color = color.lightened(0.18)
	hover.set_corner_radius_all(10)

	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_stylebox_override("pressed", hover)
	return b


## 「继续」显示可恢复的检查点；没有进度时禁用
func _report_state() -> void:
	if not Save.has_progress():
		_continue_btn.text = "继续（没有进行中的进度）"
		_continue_btn.disabled = true
		return
	var index := Save.checkpoint()
	_continue_btn.text = "继续  ·  第 %d 检查点  ·  %d 金币" % [
		index + 1, int(Save.data.get("gold", 0))]
	_continue_btn.disabled = false


func _on_start() -> void:
	if not Accounts.has_identity():
		return
	# 新开一局：清掉上次的检查点进度，否则关卡会从老位置开始
	Save.reset_progress()
	Save.pending_checkpoint = -1
	get_tree().change_scene_to_file(LEVEL_SCENE)


func _on_continue() -> void:
	if not Accounts.has_identity() or not Save.has_progress():
		return
	Save.pending_checkpoint = Save.checkpoint()
	get_tree().change_scene_to_file(LEVEL_SCENE)


func _on_trial() -> void:
	if not Accounts.has_identity():
		return
	get_tree().change_scene_to_file(TRIAL_SCENE)


func _on_settings() -> void:
	# 设置面板是模态的：期间禁用标题按钮，避免 Enter 触到仍有焦点的「开始」
	_settings_open = true
	_start_btn.disabled = true
	_continue_btn.disabled = true
	_trial_btn.disabled = true
	var panel := SETTINGS_PANEL.instantiate()
	panel.closed.connect(_on_settings_closed)
	add_child(panel)


func _on_settings_closed() -> void:
	_settings_open = false
	_start_btn.disabled = false
	_trial_btn.disabled = false
	_report_state()
	_start_btn.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if _settings_open or _delete_dialog != null or not Accounts.has_identity():
		return
	if get_viewport().gui_get_focus_owner() != null:
		return
	if event.is_action_pressed("ui_accept"):
		_on_start()
