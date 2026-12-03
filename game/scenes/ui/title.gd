extends Control
## 标题页：选择登录或访客身份后进入游戏菜单
## 「继续」只在有进行中的检查点进度时可用；「开始游戏」会清空进度重开
## 布局在 title.tscn，脚本只负责身份状态、异步请求和按钮跳转。

const LEVEL_SCENE := "res://scenes/levels/level.tscn"
const TRIAL_SCENE := "res://scenes/levels/rain_trial.tscn"
const SETTINGS_PANEL := preload("res://scenes/ui/settings_panel.tscn")
## 版本号只在 project.godot 维护一份，界面直接读
const FALLBACK_VERSION := "0.2.2"

@onready var _continue_btn: Button = $Box/GameMenu/Continue
@onready var _start_btn: Button = $Box/GameMenu/Start
@onready var _trial_btn: Button = $Box/GameMenu/Trial
@onready var _settings_btn: Button = $Box/GameMenu/Settings
@onready var _account_form: VBoxContainer = $Box/AccountForm
@onready var _game_menu: VBoxContainer = $Box/GameMenu
@onready var _identity_label: Label = $Box/GameMenu/IdentityLabel
@onready var _email_field: LineEdit = $Box/AccountForm/EmailRow/EmailField
@onready var _otp_field: LineEdit = $Box/AccountForm/OtpRow/OtpField
@onready var _remember_check: CheckBox = $Box/AccountForm/RememberCheck
@onready var _request_code_btn: Button = $Box/AccountForm/EmailRow/RequestCode
@onready var _verify_code_btn: Button = $Box/AccountForm/OtpRow/VerifyCode
@onready var _guest_btn: Button = $Box/AccountForm/Guest
@onready var _logout_btn: Button = $Box/GameMenu/Logout
@onready var _export_btn: Button = $Box/GameMenu/Export
@onready var _delete_btn: Button = $Box/GameMenu/Delete
@onready var _mailbox_btn: Button = $Box/AccountForm/Mailbox
@onready var _account_status: Label = $Box/AccountForm/AccountStatus
@onready var _menu_status: Label = $Box/GameMenu/MenuStatus
@onready var _foot: Label = $Foot

var _settings_open := false
var _delete_dialog: ConfirmationDialog
var _account_busy := false


func _ready() -> void:
	_foot.text = "v%s 灰盒 M1" % str(
		ProjectSettings.get_setting("application/config/version", FALLBACK_VERSION)
	)
	_report_state()
	_refresh_identity_menu()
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


func _on_email_submitted(_text: String) -> void:
	_on_request_code()


func _on_otp_submitted(_text: String) -> void:
	_on_verify_code()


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


func _on_quit() -> void:
	get_tree().quit()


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
