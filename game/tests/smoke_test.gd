extends Node2D
## 冒烟测试：不依赖画面，验证核心系统的关键不变量
##
## 运行：
##   godot --headless --path game res://tests/smoke_test.tscn
## 退出码：0 = 全部通过，1 = 有失败项
##
## 覆盖范围：
##   Data     数值表加载 / 缺省兜底 / 类型兜底
##   Save     读写往返 / 坏档回落 / 战绩累积规则
##   Results  评价档位（S ≥ 90、A ≥ 70、否则 B）
##   Player   受伤、无敌帧、数值来源、输入缓冲窗口
##   Enemy    受击扣血、死亡标记
##   Level    战斗计时按 delta 累计、结算后停止
##   Boss     血量、阶段转换、转换期无敌与锁定出招、判定盒尺寸
##   Audio    BGM 走流内循环，不靠 finished 重播
##   Debug    无敌 / 冻结 AI / 控制台命令 / 秒杀
##   Splash   启动页标题与「按任意键」入口

const PLAYER_SCRIPT := preload("res://scenes/player/player.gd")
const SAVE_FIXTURE := preload("res://tests/save_fixture.gd")

var _save_fixture: DirAccess
var _passed := 0
var _failed := 0


func _ready() -> void:
	_save_fixture = SAVE_FIXTURE.isolate()
	if _save_fixture == null:
		push_error("无法创建冒烟测试的临时存档目录")
		get_tree().quit(1)
		return
	await get_tree().process_frame

	print("========== 冒烟测试开始 ==========")

	_check_data()
	_check_save()
	_check_save_isolation()
	_check_identity_signal()
	_check_input_bindings()
	_check_save_migrations()
	_check_log_notice()
	_check_progress()
	_check_results()
	await _check_player()
	await _check_enemy()
	await _check_ranged()
	_check_level()
	await _check_level_resume()
	await _check_trial_routes()
	await _check_title_continue()
	await _check_splash()
	await _check_settings_panel()
	await _check_pause_menu()
	await _check_hud()
	await _check_boss()
	await _check_boss_posture()
	_check_audio()
	await _check_debug()

	# 留一帧给延迟 free / tween / 计时器收尾，避免退出时报对象泄漏
	await get_tree().create_timer(1.1, true, false, true).timeout
	await get_tree().process_frame

	print("========== 结果：%d 通过 / %d 失败 ==========" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


# ---------------- 断言 ----------------
func _check(ok: bool, what: String) -> void:
	if ok:
		_passed += 1
		print("  [PASS] %s" % what)
	else:
		_failed += 1
		print("  [FAIL] %s" % what)


func _check_eq(actual: Variant, expected: Variant, what: String) -> void:
	_check(actual == expected, "%s（实际 %s，期望 %s）" % [what, var_to_str(actual), var_to_str(expected)])


# ---------------- Log / Notice ----------------
func _check_log_notice() -> void:
	print("[Log] 运行日志与错误提示")
	_check(FileAccess.file_exists(Log.log_path()), "日志文件已创建")
	_check(Log.tail(500).contains("启动"), "日志包含启动记录")
	Notice.clear()
	var messages: Array[String] = []
	var capture := func(message: String, _detail: String) -> void:
		messages.append(message)
	Log.user_error.connect(capture)
	Log.report_error("冒烟测试错误提示", "仅测试")
	Log.user_error.disconnect(capture)
	_check(messages.size() == 1, "错误日志发出用户提示信号")
	_check(Notice.message_text().contains("冒烟测试错误提示"), "错误提示条显示内容")
	Notice.clear()


# ---------------- Data ----------------
func _check_data() -> void:
	print("[Data] 数值表")
	_check(not Data.player.is_empty(), "player.json 已加载")
	_check(Data.enemies.has("melee"), "enemies.json 含 melee")
	_check(Data.boss.has("combo"), "boss.json 含 combo")
	_check_eq(Data.player["attacks"].size(), 3, "玩家三段普攻")
	_check_eq(Data.num(Data.enemies["melee"], "attack_range", 0.0), 70.0, "木桩攻击距离取自 JSON")
	_check_eq(Data.num(Data.player["energy"], "max", 0.0), 100.0, "能量上限取自 JSON")
	_check_eq(Data.num(Data.player["skill2"], "cooldown", 0.0), 10.0, "逆鳞冷却取自 JSON")
	_check_eq(Data.num(Data.player["ultimate"], "mult", 0.0), 4.0, "零点倍率取自 JSON")

	# 类型兜底：字符串不该被当成数字
	_check_eq(Data.num({"v": "坏值"}, "v", 5.0), 5.0, "num() 拒绝字符串")
	_check_eq(Data.num({"v": 7}, "v", 5.0), 7.0, "num() 接受整数")
	_check_eq(Data.flag({"b": false}, "b", true), false, "flag() 读取布尔")
	_check_eq(Data.flag({"b": "yes"}, "b", true), true, "flag() 拒绝非布尔")

	# 缺失键回落到内置默认值：删文件也不能崩
	var fallback: Dictionary = Data._load("res://data/__missing__.json", Data.DEFAULT_PLAYER)
	_check_eq(float(fallback.get("fps", 0.0)), 15.0, "缺文件回落到内置默认值")

	# 默认表与 JSON 重叠字段必须同值（规约 DATA-6），否则删掉 JSON 后手感会变
	_check(_same_value(Data.player, Data.DEFAULT_PLAYER), "player.json 与默认表同值")
	_check(_same_value(Data.enemies, Data.DEFAULT_ENEMIES), "enemies.json 与默认表同值")
	_check(_same_value(Data.boss, Data.DEFAULT_BOSS), "boss.json 与默认表同值")

	# 默认表就是 schema：字段拼错、类型写错都必须被 check 出来
	_check(Data.validation_errors.is_empty(), "数值表字段与类型均有定义")
	var typo := Data.validate_overrides(Data.DEFAULT_PLAYER, {"move": {"speeed": 1.0}})
	_check(typo.size() == 1 and typo[0].contains("speeed"), "未知字段被校验拒绝")
	var wrong_type := Data.validate_overrides(Data.DEFAULT_PLAYER, {"move": {"speed": "快"}})
	_check(wrong_type.size() == 1 and wrong_type[0].contains("类型"), "类型错误被校验拒绝")

	# _merge 类型校验：标量不能覆盖字典，否则 player.gd 的 Dictionary 取值会崩
	var scalar_over_dict: Dictionary = Data._merge(
			Data.DEFAULT_PLAYER.duplicate(true), {"move": 5, "stats": "坏"})
	_check_eq(typeof(scalar_over_dict.get("move")), TYPE_DICTIONARY, "标量不能覆盖 move 字典")
	_check_eq(float(scalar_over_dict["move"]["speed"]), 220.0, "被拒的标量不污染默认值")

	# 数组长度 / 元素结构不对时保留默认数组；合法元素则深合并
	var wrong_size: Dictionary = Data._merge(
			Data.DEFAULT_PLAYER.duplicate(true), {"attacks": [1, 2]})
	_check_eq(wrong_size["attacks"].size(), 3, "数组长度不符时保留默认数组")
	var partial: Dictionary = Data._merge(Data.DEFAULT_PLAYER.duplicate(true), {
		"attacks": [
			{"startup": 1},
			{},
			{"mult": 2.0, "active": 1, "recover": 3, "knockback": 60.0},
		],
	})
	_check_eq(int(partial["attacks"][0].get("startup", 0)), 1, "数组元素按字典深合并")
	_check_eq(int(partial["attacks"][0].get("active", 0)), 1, "数组元素缺键保留默认值")


# ---------------- Save ----------------
func _check_save() -> void:
	print("[Save] 存档")
	var backup: Dictionary = Save.data.duplicate(true)

	var save_dir := Save.abs_save_path().get_base_dir()
	_check(not DirAccess.dir_exists_absolute(save_dir), "首次写档前存档子目录不存在")
	_check(Save.save_data(), "目录不存在时自动建目录并写档")
	_check(FileAccess.file_exists(Save.abs_save_path()), "主档已生成")

	Save.data["gold"] = 321
	Save.data["clears"] = 2
	_check(Save.save_data(), "写入存档")
	Save.load_data()
	_check_eq(int(Save.data.get("gold", 0)), 321, "金币读写往返")
	_check_eq(int(Save.data.get("clears", 0)), 2, "通关次数读写往返")

	# 第二次写档：旧主档应降级为 save.bak（此时 gold=321）
	Save.data["gold"] = 654
	_check(Save.save_data(), "第二次写入")
	_check(FileAccess.file_exists(Save.abs_bak_path()), "旧档降级为 save.bak")
	_check(not FileAccess.file_exists(Save.abs_old_path()), "成功写档后不残留 save.old")

	# 主档损坏 → 从 bak 恢复上一份
	_write_text(Save.abs_save_path(), "{ 这不是 JSON ")
	Save.load_data()
	_check_eq(int(Save.data.get("gold", 0)), 321, "主档损坏时从 save.bak 恢复")

	# 主档与备份都不可用 → 从 save.old 恢复（模拟改名后、新主档就位前崩溃）
	var dir := DirAccess.open(Save.abs_save_path().get_base_dir())
	dir.remove("save.json")
	dir.remove("save.bak")
	_write_json(Save.abs_old_path(), {"gold": 777})
	Save.load_data()
	_check_eq(int(Save.data.get("gold", 0)), 777, "主档和备份都缺失时从 save.old 恢复")

	# settings 被写成字符串：不能崩，其余字段照读，settings 回落默认
	_write_json(Save.abs_save_path(), {"gold": 55, "settings": "坏"})
	Save.load_data()
	_check_eq(int(Save.data.get("gold", 0)), 55, "settings 损坏时其余字段仍可读")
	_check_eq(typeof(Save.data.get("settings")), TYPE_DICTIONARY, "settings 非字典时回落默认字典")
	_check_eq(float(Save.get_setting("bgm", -1.0)), 1.0, "settings 损坏时 get_setting 返回默认")

	# settings 内部值类型错误：逐键丢弃，合法键保留
	_write_json(Save.abs_save_path(), {"gold": 1, "settings": {
		"bgm": "大声", "numbers": "yes", "tutorial": false,
	}})
	Save.load_data()
	_check_eq(float(Save.get_setting("bgm", 0.0)), 1.0, "settings.bgm 类型错误回落默认")
	_check_eq(Save.get_setting("numbers", false), true, "settings.numbers 类型错误回落默认")
	_check_eq(Save.get_setting("tutorial", true), false, "settings 合法布尔保留")

	# 顶层字段类型错误也不能崩
	_write_json(Save.abs_save_path(), {"gold": "很多", "best_time": []})
	Save.load_data()
	_check_eq(int(Save.data.get("gold", 0)), 0, "gold 类型错误回落默认")
	_check_eq(float(Save.data.get("best_time", -1.0)), 0.0, "best_time 类型错误回落默认")

	# 战绩累积规则：金币累加、评价取高、最快用时取小
	Save.data["gold"] = 0
	Save.data["clears"] = 0
	Save.data["best_grade"] = ""
	Save.data["best_time"] = 0.0
	Save.record_run(120.0, "A", 10)
	Save.record_run(200.0, "B", 5)
	_check_eq(int(Save.data.get("gold", 0)), 15, "金币累加")
	_check_eq(int(Save.data.get("clears", 0)), 2, "通关次数累加")
	_check_eq(String(Save.data.get("best_grade", "")), "A", "评价只升不降")
	_check_eq(float(Save.data.get("best_time", 0.0)), 120.0, "最快用时取最小")

	Save.data = backup
	Save.save_data()


# ---------------- Save：账号存档隔离（P0-3） ----------------
func _check_save_isolation() -> void:
	print("[Save] 账号存档隔离")
	var backup: Dictionary = Save.data.duplicate(true)

	Save.set_profile("")
	Save.data = Save.default_data()
	Save.data["gold"] = 11
	_check(Save.save_data(), "访客存档写入")

	Save.set_profile("alpha")
	_check_eq(int(Save.data.get("gold", -1)), 0, "新账号从默认档开始")
	Save.data["gold"] = 22
	_check(Save.save_data(), "账号 alpha 存档写入")

	Save.set_profile("beta")
	_check_eq(int(Save.data.get("gold", -1)), 0, "账号 beta 不读 alpha 的档")
	Save.data["gold"] = 33
	Save.save_data()

	Save.set_profile("alpha")
	_check_eq(int(Save.data.get("gold", -1)), 22, "切回 alpha 读回自己的档")
	Save.set_profile("beta")
	_check_eq(int(Save.data.get("gold", -1)), 33, "切回 beta 读回自己的档")
	Save.set_profile("")
	_check_eq(int(Save.data.get("gold", -1)), 11, "切回访客读回访客档")

	Save.set_profile("../逃逸")
	_check(
		Save.abs_save_path().replace("\\", "/").contains("/accounts/u_"),
		"不安全账号 id 哈希成安全目录"
	)

	Save.set_profile("")
	Save.data = backup
	Save.save_data()


# ---------------- Accounts：身份切换信号 ----------------
func _check_identity_signal() -> void:
	print("[Accounts] 身份切换信号")
	var backup: Dictionary = Save.data.duplicate(true)

	Save.set_profile("")
	Accounts.identity_changed.emit("signal-probe")
	_check_eq(Save.profile_id(), "signal-probe", "身份信号切换账号存档")
	_check(
		Save.abs_save_path().replace("\\", "/").contains("/accounts/signal-probe/"),
		"身份信号切换到账号目录"
	)
	Accounts.identity_changed.emit("")
	_check_eq(Save.profile_id(), "", "身份信号切回访客存档")

	Save.data = backup
	Save.save_data()


# ---------------- Input：手柄默认值与重绑定 ----------------
func _check_input_bindings() -> void:
	print("[Input] 手柄与重绑定")
	var all_pad := true
	for action in InputBindings.ACTIONS:
		if not InputBindings.has_pad(action):
			all_pad = false
	_check(all_pad, "10 个动作都有手柄默认绑定")
	var ui_pad := false
	for event in InputMap.action_get_events("ui_accept"):
		if event is InputEventJoypadButton and event.button_index == 0:
			ui_pad = true
	_check(ui_pad, "手柄 A 可确认 UI")
	var before := InputBindings.describe("jump")

	InputBindings.set_key("jump", KEY_Q)
	var has_q := false
	for event in InputMap.action_get_events("jump"):
		if event is InputEventKey and event.physical_keycode == KEY_Q:
			has_q = true
	_check(has_q, "键盘重绑定写入 InputMap")

	InputBindings.set_pad("jump", 2)
	var has_x := false
	for event in InputMap.action_get_events("jump"):
		if event is InputEventJoypadButton and event.button_index == 2:
			has_x = true
	_check(has_x, "手柄重绑定写入 InputMap")

	InputBindings.reset()
	_check_eq(InputBindings.describe("jump"), before, "恢复默认绑定")


# ---------------- Save：版本迁移链 ----------------
func _check_save_migrations() -> void:
	print("[Save] 版本迁移")
	var v1 := {"version": 1, "gold": 7}
	var migrated: Dictionary = Save.migrate_data(v1)
	_check_eq(int(migrated.get("version", 0)), Save.VERSION, "v1 迁移到当前版本")
	_check_eq(int(migrated.get("gold", 0)), 7, "迁移保留已有字段")
	_check_eq(typeof(migrated.get("progress")), TYPE_DICTIONARY, "v1 补齐 progress 段")
	_check_eq(int(migrated["progress"].get("checkpoint", 99)), -1, "progress 默认无进度")

	var v0 := Save.migrate_data({})
	_check_eq(int(v0.get("version", 0)), Save.VERSION, "无版本号旧档迁移到当前版本")

	var future := Save.migrate_data({"version": 99, "gold": 3})
	_check_eq(int(future.get("version", 0)), Save.VERSION, "未来版本按当前版本读取")
	_check_eq(int(future.get("gold", 0)), 3, "未来版本仍保留可读字段")


# ---------------- Save：检查点进度（R11） ----------------
func _check_progress() -> void:
	print("[Save] 检查点进度")
	var backup: Dictionary = Save.data.duplicate(true)

	Save.data = Save.default_data()
	Save.save_data()
	_check_eq(Save.checkpoint(), -1, "默认没有检查点进度")
	_check(not Save.has_progress(), "默认没有可继续的进度")

	Save.save_progress(0, false)
	_check_eq(Save.checkpoint(), 0, "记录第一个检查点")
	Save.load_data()
	_check_eq(Save.checkpoint(), 0, "检查点进度写入后能读回")
	_check(Save.has_progress(), "有进度时 has_progress 为真")

	Save.save_progress(0, true)
	Save.load_data()
	_check(Save.shrine_taken(), "神龛已领取标记能读回")

	# 旧版 v1 存档没有 progress 字段：迁移后补默认值，旧字段不能丢
	_write_json(Save.abs_save_path(), {"version": 1, "gold": 42})
	Save.load_data()
	_check_eq(int(Save.data.get("version", 0)), 2, "v1 存档迁移到 v2")
	_check_eq(int(Save.data.get("gold", 0)), 42, "迁移保留旧字段")
	_check_eq(Save.checkpoint(), -1, "迁移补出默认进度")

	# progress 被写坏时整段回落默认，不能崩
	_write_json(Save.abs_save_path(), {"version": 2, "progress": "坏"})
	Save.load_data()
	_check_eq(typeof(Save.data.get("progress")), TYPE_DICTIONARY, "progress 非字典回落默认")
	_check_eq(Save.checkpoint(), -1, "坏 progress 的检查点用默认值")

	# 通关记账要清空进行中的进度，避免下次「继续」回到已通关的关卡
	Save.save_progress(1, true)
	Save.record_run(100.0, "A", 0)
	_check(not Save.has_progress(), "通关后清空进行中进度")

	Save.save_progress(0, false)
	Save.reset_progress()
	_check(not Save.has_progress(), "reset_progress 清空进度")

	Save.data = backup
	Save.save_data()


# ---------------- Results ----------------
func _check_results() -> void:
	print("[Results] 评价档位与结算页")
	var screen: CanvasLayer = load("res://scenes/ui/results.tscn").instantiate()
	add_child(screen)
	screen.setup({"time": 45.0, "hits": 0, "max_combo": 40}, false)
	_check_eq(screen.call("_grade"), "S", "完美局评 S")
	_check_eq(screen._title.text, "试炼完成", "未记账时标题为试炼完成")
	_check_eq(screen._grade_label.text, "S", "结算页显示评级")
	_check(
		screen._row_time.text.contains("45.0 秒"),
		"结算页显示用时（实际 %s）" % screen._row_time.text
	)
	_check(not screen._row_total_gold.visible, "试炼不显示累计金币")
	_check_eq(screen._again.text, "再来一次", "结算页按钮来自 .tscn")

	screen.set("_stats", {"time": 200.0, "hits": 0, "max_combo": 15})
	_check_eq(screen.call("_grade"), "A", "中局评 A")
	screen.set("_stats", {"time": 400.0, "hits": 9, "max_combo": 0})
	_check_eq(screen.call("_grade"), "B", "差局评 B")
	screen.queue_free()
	await get_tree().process_frame


# ---------------- Player ----------------
func _check_player() -> void:
	print("[Player] 受伤与无敌帧")
	var player = load("res://scenes/player/player.tscn").instantiate()
	player.position = Vector2(0, -200)
	add_child(player)
	await get_tree().physics_frame

	_check_eq(
			float(player.max_hp),
			float(Data.num(Data.player["stats"], "max_hp", 0.0)),
			"max_hp 取自数值表"
	)
	_check_eq(float(player.hp), float(player.max_hp), "初始满血")
	_check_eq(float(player.hurt_knockback), 240.0, "feedback 击退取自 player.json")
	_check_eq(float(player.combo_reset_time), 3.0, "feedback 连击窗口取自 player.json")
	_check_eq(float(player.skill2_cooldown), 10.0, "逆鳞冷却取自 player.json")
	_check_eq(float(player.ult_mult), 4.0, "零点倍率取自 player.json")
	_check_eq(float(player.skill2_hitstop), 0.04, "逆鳞顿帧取自 player.json")
	_check_eq(float(player.ult_hitstop), 0.08, "零点顿帧取自 player.json")

	# 收招阶段可直接移动（R15 手感：不用松手再按方向）
	_check_eq(float(player.attack_move_scale), 0.55, "收招移速比例取自 player.json")
	_check_eq(float(player._recover_vx(1.0)), 220.0 * 0.55, "收招右移速度 = 移速 × 比例")
	_check_eq(float(player._recover_vx(0.0)), 0.0, "不收招移动时不漂移")

	# 能量：初始 0、命中 +6、上限 100、受击 −10（PRD 4.5）
	_check_eq(float(player.energy), 0.0, "初始能量为 0")
	player.call("_gain_energy", 6.0)
	_check_eq(float(player.energy), 6.0, "命中一次 +6 能量")
	player.call("_gain_energy", 1000.0)
	_check_eq(float(player.energy), float(player.max_energy), "能量封顶 100")

	player.take_damage(10.0, 1)
	_check_eq(float(player.hp), float(player.max_hp) - 10.0, "受伤扣血")
	_check_eq(int(player.hits_taken), 1, "受伤计数")
	_check_eq(float(player.energy), 90.0, "受击 −10 能量")
	player.take_damage(10.0, 1)
	_check_eq(float(player.hp), float(player.max_hp) - 10.0, "无敌帧内二次受伤被忽略")

	# 等受击无敌结束（真实时间，轮询而不是固定等 0.6s，避开命中停顿造成的抖动）
	var waited := 0.0
	while float(player.get("_hurt_invuln")) > 0.0 and waited < 2.0:
		await get_tree().create_timer(0.05, true, false, true).timeout
		waited += 0.05
	player.take_damage(10.0, 1)
	_check_eq(float(player.hp), float(player.max_hp) - 20.0, "无敌结束后可再次受伤")

	# P2-2：伤害公式只认目标自己的 defense，缺省按 0，不能藏硬编码的 3
	var plain := Node2D.new()
	_check_eq(player.call("_damage_against", 1.0, plain), 12.0, "目标无 defense 时按 0 计算")
	plain.free()
	var armed := ArmedTarget.new()
	_check_eq(player.call("_damage_against", 1.0, armed), 7.0, "目标 defense 参与减伤")
	_check(is_equal_approx(player.call("_damage_against", 1.2, armed), 9.4), "逆鳞倍率参与伤害")
	armed.free()

	# 逆鳞：判定帧才消耗冷却，起手期 2s 霸体
	player.call("_start_skill2")
	_check_eq(int(player.state), int(player.State.SKILL2), "逆鳞进入起手状态")
	_check(player.get("_super_armor") > 1.5, "逆鳞起手即有 2s 霸体")
	player.set("_state_time", float(player.skill2_startup) / float(player.fps))
	player.call("_process_skill2", 0.0)
	_check_eq(float(player.skill2_cd), 10.0, "逆鳞判定帧消耗 10s 冷却")

	# 零点：判定帧清空能量，20 连击时 4.0 × 1.1 = 4.4 倍
	player.set("state", player.State.IDLE)
	player.set("energy", player.max_energy)
	player.set("combo", 20)
	player.call("_start_ultimate")
	player.set("_state_time", float(player.ult_startup) / float(player.fps))
	player.call("_process_ultimate", 0.0)
	_check_eq(float(player.energy), 0.0, "零点判定帧清空能量")
	_check(is_equal_approx(float(player.ultimate_mult()), 4.4), "零点吃 20 连击加成到 4.4 倍")

	# 收尾：回到待机，避免影响后面的闪避/红闪断言
	player.set("state", player.State.IDLE)
	player.invulnerable = false
	player.set("energy", 0.0)
	player.set("combo", 0)
	player.call("_apply_visual_alpha")

	# P2-5：红闪在闪避/橙闪期间到期时，不能把红色残留到动作结束
	player.set("_hurt_invuln", 0.05)
	player.call("_start_dodge", 1)
	await get_tree().create_timer(0.2, true, false, true).timeout
	_check(is_equal_approx(player.visual.modulate.r, 1.0), "闪避中红闪到期后不再泛红")
	await get_tree().create_timer(0.3, true, false, true).timeout
	_check(is_equal_approx(player.visual.modulate.a, 1.0), "闪避结束后恢复不透明")

	# R12：特效节点预建、播放可见、播完隐藏；残影池固定 3 个
	_check(player.get("_ring") != null and player.get("_ult_bar") != null, "逆鳞环与零点横斩已预建")
	_check_eq(player.get("_ghosts").size(), 3, "残影池固定 3 个")
	player.call("_play_ring")
	player.call("_play_ult_bar")
	_check(player.get("_ring").visible and player.get("_ult_bar").visible, "技能特效播放时可见")
	await get_tree().create_timer(0.45, true, false, true).timeout
	_check(
			not player.get("_ring").visible and not player.get("_ult_bar").visible,
			"技能特效播完自动隐藏"
	)
	player.call("_start_dodge", 1)
	await get_tree().physics_frame
	var ghost_visible := 0
	for ghost in player.get("_ghosts"):
		if ghost.visible:
			ghost_visible += 1
	_check_eq(ghost_visible, 3, "闪避时 3 个残影可见")

	# 输入缓冲：只在硬直结束前 0.15s 内接受（PRD 5.3）
	player._attack.air_mode = false
	player._attack.total = 0.4
	player.set("_state_time", 0.1)
	_check(not player.call("_accepts_buffer", true), "硬直早期按攻击不进缓冲")
	player.set("_state_time", 0.3)
	_check(bool(player.call("_accepts_buffer", true)), "结束前 0.15s 内按攻击进缓冲")
	_check(not player.call("_accepts_buffer", false), "没有按键时不进缓冲")
	player._attack.air_mode = true
	_check(not player.call("_accepts_buffer", true), "空中攻击不吃缓冲")
	player._attack.air_mode = false

	player.queue_free()
	await get_tree().process_frame


# ---------------- Enemy ----------------
func _check_enemy() -> void:
	print("[Enemy] 受击与死亡")
	var enemy = load("res://scenes/enemies/enemy_dummy.tscn").instantiate()
	enemy.position = Vector2(2000, 0)
	add_child(enemy)
	await get_tree().physics_frame

	var full: float = enemy.max_hp
	var rect_before = enemy.get("_rect")
	enemy.call("_hits_player")
	enemy.call("_hits_player")
	_check(
			enemy.get("_rect") == rect_before,
			"判定查询对象复用，不逐帧重建"
	)
	_check_eq(rect_before.shape.size, Vector2(70.0, 200.0), "判定盒尺寸取 enemies.json")
	var melee_skin: EnemySkin = _find_skin(enemy)
	_check(melee_skin != null, "近战敌人挂了程序化皮肤")
	if melee_skin != null:
		_check_eq(melee_skin.kind, "wanderer", "皮肤类型取自 enemies.json")
		_check_eq(
			melee_skin.palette.get("primary"),
			Color(0.46, 0.31, 0.26),
			"皮肤主色取自 enemies.json"
		)
	_check(not enemy.get_node("Visual/Body").visible, "占位方块已隐藏，只留皮肤")
	enemy.take_hit(10.0, 1, 0.0)
	_check_eq(float(enemy.hp), full - 10.0, "木桩受击扣血")
	enemy.take_hit(9999.0, 1, 9999.0)
	_check(bool(enemy.get("_dead")), "木桩血量归零后死亡")

	enemy.queue_free()
	await get_tree().process_frame


# ---------------- Ranged：远程敌人 ----------------
func _check_ranged() -> void:
	print("[Ranged] 远程敌人")
	var d: Dictionary = Data.enemies.get("ranged", {})
	_check_eq(Data.num(d, "max_hp", 0.0), 28.0, "ranged 血量取表")

	var enemy: Node = load("res://scenes/enemies/enemy_ranged.tscn").instantiate()
	enemy.position = Vector2(2600, 0)
	add_child(enemy)
	await get_tree().physics_frame
	_check_eq(float(enemy.get("preferred_min")), 300.0, "ranged 距离带下限取表")
	_check_eq(float(enemy.get("windup_time")), 0.6, "ranged 前摇 0.6s 取表")
	_check_eq(float(enemy.call("_desired_vx", 800.0)), 80.0, "超过上限时向玩家靠近")
	_check_eq(float(enemy.call("_desired_vx", 100.0)), -80.0, "低于下限时后退")
	_check_eq(float(enemy.call("_desired_vx", 380.0)), 0.0, "距离带内站定")
	var ranged_skin: EnemySkin = _find_skin(enemy)
	_check(ranged_skin != null, "雨鸦挂了程序化皮肤")
	if ranged_skin != null:
		_check_eq(ranged_skin.kind, "raven", "雨鸦皮肤类型取表")
		_check_eq(
			ranged_skin.palette.get("accent"),
			Color(0.95, 0.55, 0.16),
			"雨鸦重点色取表"
		)

	var target := Node2D.new()
	target.global_position = enemy.global_position + Vector2(350.0, 0.0)
	add_child(target)
	var before: int = get_child_count()
	enemy.call("_fire", target)
	_check_eq(get_child_count(), before + 1, "开火生成投射物节点")
	target.queue_free()
	enemy.queue_free()
	await get_tree().process_frame

	var player: Node = load("res://scenes/player/player.tscn").instantiate()
	add_child(player)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var hp0: float = player.hp

	var shot: Node = load("res://scenes/enemies/enemy_projectile.tscn").instantiate()
	add_child(shot)
	shot.global_position = (player as Node2D).global_position + Vector2(0.0, -90.0)
	shot.call("setup", Vector2.RIGHT, 460.0, 7.0, 9.0)
	player.invulnerable = true
	shot.call("_physics_process", 0.0)
	_check_eq(float(player.hp), hp0, "无敌帧内投射物不造成伤害")
	player.invulnerable = false

	var shot2: Node = load("res://scenes/enemies/enemy_projectile.tscn").instantiate()
	add_child(shot2)
	shot2.global_position = (player as Node2D).global_position + Vector2(0.0, -90.0)
	shot2.call("setup", Vector2.RIGHT, 460.0, 7.0, 9.0)
	shot2.call("_physics_process", 0.0)
	_check_eq(float(player.hp), hp0 - 7.0, "投射物命中扣 7 血")

	player.queue_free()
	await get_tree().process_frame


# ---------------- Boss ----------------
func _check_boss() -> void:
	print("[Boss] 阶段转换")
	var boss = load("res://scenes/enemies/boss.tscn").instantiate()
	boss.position = Vector2(3000, 0)
	add_child(boss)
	await get_tree().physics_frame

	_check_eq(float(boss.max_hp), 600.0, "Boss 血量取自数值表")
	_check_eq(int(boss.phase), 1, "初始为第一阶段")
	_check_eq(boss._combo_size(), Vector2(120.0, 160.0), "三连斩判定用 combo_height")
	_check_eq(boss._jump_size(), Vector2(280.0, 180.0), "跳劈判定用 jump_height")
	var boss_skin: EnemySkin = _find_skin(boss)
	_check(boss_skin != null, "Boss 挂了程序化皮肤")
	if boss_skin != null:
		_check_eq(boss_skin.kind, "warden", "Boss 皮肤类型取表")
		_check_eq(
			boss_skin.palette.get("accent"),
			Color(0.8, 0.44, 1.0),
			"Boss 皮肤重点色取表"
		)

	# 600 → 350 = 58.3%，越过 66% 阈值 → 进二阶段并无敌
	boss.take_hit(250.0, 1, 0.0)
	_check_eq(float(boss.hp), 350.0, "Boss 受伤扣血")
	_check_eq(int(boss.phase), 2, "血量过阈值进二阶段")
	_check(boss._invuln and not boss._busy, "阶段转换期间禁止出招")
	boss.take_hit(50.0, 1, 0.0)
	_check_eq(float(boss.hp), 350.0, "阶段转换无敌期不吃伤害")

	await get_tree().create_timer(1.1, true, false, true).timeout
	_check(not boss._invuln, "转换结束后解除无敌")
	_check(not boss._busy, "转换结束后解除出招锁")

	boss.queue_free()
	await get_tree().process_frame


func _check_boss_posture() -> void:
	print("[Boss] 架势与破防")
	var boss: Node2D = load("res://scenes/enemies/boss.tscn").instantiate()
	add_child(boss)
	var has_posture := boss.has_method("posture_ratio")
	_check(has_posture, "Boss 提供架势进度")
	if not has_posture:
		boss.queue_free()
		return

	boss.gravity = 0.0
	boss.active = true
	boss.combo_telegraph = 0.08
	var player: Node2D = load("res://scenes/player/player.tscn").instantiate()
	player.position.x = 40.0
	add_child(player)
	player.set_physics_process(false)
	var hud: Node = load("res://scenes/ui/hud.tscn").instantiate()
	hud.boss = boss
	add_child(hud)
	await get_tree().physics_frame

	_check_eq(float(boss.max_posture), float(Data.boss["posture"]["max"]), "架势上限取自数值表")
	_check_eq(float(boss.posture_ratio()), 0.0, "架势初始为空")
	boss._face(player)
	boss._choose_attack(player)
	_check(boss._aim.visible, "三连斩开始前摇")

	get_tree().paused = true
	await get_tree().create_timer(0.15, true, false, true).timeout
	_check(boss._aim.visible, "暂停期间前摇不推进")
	get_tree().paused = false

	boss.take_hit(15.0, 1, 0.0)
	hud._update_boss()
	_check_eq(float(boss.posture), 15.0, "有效命中积累架势")
	_check(
		is_equal_approx(hud._boss_posture_fill.size.x, 640.0 * boss.posture_ratio()),
		"HUD 进度跟随架势值"
	)
	boss._physics_process(boss.posture_decay_delay)
	boss._physics_process(0.1)
	_check(boss.posture < 15.0 and boss.posture > 0.0, "停攻超过延迟后架势逐步回落")

	var player_hp: float = player.hp
	boss.take_hit(boss.max_posture, 1, 0.0)
	hud._update_boss()
	_check(boss.is_staggered() and not boss._busy and not boss._aim.visible, "破防打断三连斩")
	_check(boss._skin.kneeling, "破防时夜巡跪地")
	_check_eq(float(boss.posture_ratio()), 1.0, "破防期间架势条保持满格")
	_check_eq(hud._boss_posture_label.text, "破防", "HUD 提示破防")

	var break_left: float = boss._stagger_left
	var boss_hp: float = boss.hp
	boss.take_hit(5.0, 1, 0.0)
	_check_eq(float(boss.hp), boss_hp - 5.0, "破防窗口仍可造成伤害")
	_check_eq(float(boss._stagger_left), break_left, "破防期间命中不会延长破防")
	get_tree().paused = true
	await get_tree().create_timer(0.15, true, false, true).timeout
	_check_eq(float(boss._stagger_left), break_left, "暂停期间破防时间不流逝")
	get_tree().paused = false
	await get_tree().create_timer(0.15, true, false, true).timeout
	_check_eq(float(player.hp), player_hp, "被打断的前摇不会结算伤害")

	boss._physics_process(boss.stagger_duration)
	_check(not boss.is_staggered() and not boss._skin.kneeling, "破防结束后恢复站姿")
	_check_eq(float(boss.posture_ratio()), 0.0, "恢复后架势清空")
	boss._physics_process(0.0)
	_check(boss._busy and boss._aim.visible, "破防后恢复出招")
	boss.hp = boss.max_hp * float(boss.phase_thresholds[0]) + 4.0
	boss.take_hit(boss.max_posture, 1, 0.0)
	_check(boss.phase == 2 and boss._invuln and not boss.is_staggered(), "同一击优先切阶段")
	_check(not boss._aim.visible and boss.posture == 0.0, "切阶段也取消招式并重置架势")
	player.position.x = -1000.0
	boss.active = false
	await get_tree().create_timer(1.1, true, false, true).timeout
	_check(not boss._busy and not boss._invuln, "阶段转换后旧招式不会恢复出招锁")

	boss.summon_chance = 0.0
	boss.jump_telegraph = 0.03
	boss.jump_air_time = 0.22
	player.position.x = 400.0
	boss._choose_attack(player)
	await get_tree().create_timer(0.10, true, false, true).timeout
	_check(boss._jumping, "跳劈已起跳")
	boss.take_hit(boss.max_posture, 1, 0.0)
	_check(boss.is_staggered() and not boss._jumping, "破防打断空中的跳劈")
	_check_eq(boss.velocity, Vector2.ZERO, "空中破防停止突进和上升")

	boss.position = Vector2.ZERO
	player.position.x = 40.0
	await get_tree().create_timer(0.3, true, false, true).timeout
	_check_eq(float(player.hp), player_hp, "被打断的跳劈不会补算落点伤害")

	hud.queue_free()
	player.queue_free()
	boss.queue_free()
	await get_tree().process_frame


# ---------------- Level ----------------
func _check_level() -> void:
	print("[Level] 战斗计时")
	var level = load("res://scenes/levels/level.gd").new()
	level.tick(0.25)
	level.tick(0.25)
	_check(is_equal_approx(level.elapsed, 0.5), "计时按帧 delta 累计（不受暂停墙钟影响）")
	level.set("_finished", true)
	level.tick(10.0)
	_check(is_equal_approx(level.elapsed, 0.5), "结算后停止累计")

	# P2-10：检查点坐标从场景里的 Checkpoint* 节点读取，而不是脚本里另抄一份
	var probe = load("res://scenes/levels/level.gd").new()
	var cp1 := Node2D.new()
	cp1.name = "Checkpoint1"
	cp1.position = Vector2(600, 0)
	probe.add_child(cp1)
	var cp2 := Node2D.new()
	cp2.name = "Checkpoint2"
	cp2.position = Vector2(1600, 0)
	probe.add_child(cp2)
	probe.call("_collect_checkpoints")
	_check_eq(probe.checkpoints.size(), 2, "检查点数量取自场景节点")
	_check_eq(probe.checkpoints[0], 600.0, "检查点按 x 排序")
	_check_eq(probe.checkpoints[1], 1600.0, "第二个检查点位置取自场景")
	probe.free()

	# R11：过检查点写档、神龛只记一次、恢复位置可校验
	Save.data = Save.default_data()
	Save.save_data()
	var runner = load("res://scenes/levels/level.gd").new()
	runner.checkpoints.assign([600.0, 1600.0])
	runner.call("_record_checkpoint", 0)
	_check_eq(Save.checkpoint(), 0, "过检查点写入存档")
	_check_eq(runner.respawn_point, Vector2(600, 0), "重生点取检查点位置")
	_check_eq(int(runner.get("_taken")), 1, "检查点计数前移")
	runner.call("_record_checkpoint", 1)
	_check(Save.shrine_taken(), "神龛领取标记落盘")

	# R13：Boss 战阵亡回到神龛并回满；非 Boss 战不额外回能量
	var fake := FakePlayer.new()
	runner.add_child(fake)
	runner.set("_boss_seen", true)
	var stub_boss := DeadBoss.new()
	runner.add_child(stub_boss)
	runner.set("_boss", stub_boss)
	runner.call("on_player_respawn", fake)
	_check_eq(fake.hp, 100.0, "Boss 战复活回满血")
	_check_eq(fake.energy, 100.0, "Boss 战复活回满能量")
	runner.set("_boss_seen", false)
	fake.hp = 10.0
	fake.energy = 10.0
	runner.call("on_player_respawn", fake)
	_check_eq(fake.energy, 10.0, "非 Boss 战复活不额外回能量")
	stub_boss.free()
	fake.free()

	var resumed = load("res://scenes/levels/level.gd").new()
	resumed.checkpoints.assign([600.0, 1600.0])
	_check(resumed.call("_apply_resume", 1), "恢复索引合法")
	_check_eq(resumed.respawn_point, Vector2(1600, 0), "恢复后重生点正确")
	_check_eq(int(resumed.get("_taken")), 2, "恢复后检查点计数正确")
	_check(not resumed.call("_apply_resume", 9), "越界索引被拒绝")
	resumed.free()
	runner.free()
	Save.reset_progress()

	level.free()


# ---------------- Level：从存档继续（R11） ----------------
func _check_level_resume() -> void:
	print("[Level] 从存档继续")
	Save.data = Save.default_data()
	Save.save_progress(1, false)
	Save.pending_checkpoint = 1

	var scene: Node = load("res://scenes/levels/level.tscn").instantiate()
	add_child(scene)
	await get_tree().physics_frame
	await get_tree().physics_frame

	var player := get_tree().get_first_node_in_group("player") as Node2D
	_check(player != null, "关卡里能找到玩家")
	if player != null:
		_check(
				absf(player.global_position.x - 1600.0) < 1.0,
				"继续时玩家落在第二个检查点（x 实际 %.0f）" % player.global_position.x)
	_check_eq(int(scene.get("_taken")), 2, "继续后检查点计数为 2")
	_check_eq(Save.pending_checkpoint, -1, "跳转意图用后清空")

	# HUD 左下角常驻操作提示：教学淡出后还能查键位（H 可隐藏）
	var hud := scene.get_node_or_null("HUD")
	_check(hud != null, "关卡里有 HUD")
	if hud != null:
		var controls: Label = hud.get("_controls")
		_check(controls != null and controls.text.contains("Shift") and controls.text.contains("闪避"),
				"HUD 常驻提示含闪避键")
		_check(controls != null and controls.visible, "HUD 常驻提示默认可见")

		var boss: Node2D = scene.get_node("Boss")
		boss.active = true
		hud._update_boss()
		_check(hud._boss_bar.visible and hud._boss_posture_bg.visible, "原关卡开战显示夜巡状态")
		boss.take_hit(boss.max_hp, 1, 0.0)
		hud._process(0.0)
		_check(
			is_instance_valid(boss) and hud._victory.visible
				and not hud._boss_bar.visible and not hud._boss_posture_bg.visible,
			"原关卡夜巡倒下即切换到胜利提示"
		)

	scene.queue_free()
	await get_tree().process_frame
	Save.reset_progress()


# ---------------- 雨巷试炼 ----------------
func _check_trial_routes() -> void:
	print("[Trial] 清场、路线、强化与结算")
	var saved: Dictionary = Save.data.duplicate(true)
	Save.save_progress(0, false)
	var campaign: Dictionary = Save.data.duplicate(true)
	var save_hash := FileAccess.get_sha256(Save.abs_save_path())

	for route in 2:
		var trial: Node = load("res://scenes/levels/rain_trial.tscn").instantiate()
		add_child(trial)
		var player: Node2D = trial.get_node("Player")
		var cooldown: float = player.skill2_cooldown
		var dash: float = player.dash_mult
		_check(
			player.trial_upgrade == PLAYER_SCRIPT.TrialUpgrade.NONE and not player.thunder_ready,
			"新开试炼无上局强化"
		)
		_check_eq(trial._enemies.size(), 2, "雨巷入口有两只敌人")
		_check_eq(get_tree().get_first_node_in_group("boss"), null, "进入前不生成夜巡")
		var hud: CanvasLayer = trial.get_node("HUD")
		var other_boss: Node2D = load("res://scenes/enemies/boss.tscn").instantiate()
		add_child(other_boss)
		other_boss.active = true
		hud._update_boss()
		_check(not hud._boss_bar.visible, "试炼 HUD 忽略房间外的夜巡")
		remove_child(other_boss)
		other_boss.queue_free()
		_check(not trial._choice.visible, "未清场时隐藏选择界面")
		trial._enemies[0].take_hit(99999.0, 1, 0.0)
		trial._process(0.0)
		_check(not get_tree().paused, "有敌人存活时继续战斗")
		trial._enemies[1].take_hit(99999.0, 1, 0.0)
		trial._process(0.0)
		_check(trial._choice.visible and get_tree().paused, "清场后显示路线并暂停")

		var shot: Node = load("res://scenes/enemies/enemy_projectile.tscn").instantiate()
		trial.add_child(shot)
		var button: Button = trial._alley_choice if route == 0 else trial._roof_choice
		button.pressed.emit()
		_check(not trial._choice.visible and not get_tree().paused, "选路线后恢复")
		_check(not shot.is_inside_tree(), "转场清理上一房间的弹丸")
		_check_eq(trial._enemies.size(), 2 if route == 0 else 4, "路线决定刷怪组合")
		var room: String = "Alley" if route == 0 else "Roof"
		var spawn: Marker2D = trial.get_node(room + "/Arrival")
		_check_eq(player.global_position, spawn.global_position, "进入所选房间")
		_check_eq(trial.respawn_point, spawn.global_position, "房间入口成为重生点")
		_check_eq(player.trial_upgrade, PLAYER_SCRIPT.TrialUpgrade.NONE, "路线奖励在清场后生效")

		if route == 0:
			player.global_position += Vector2(120, 0)
			player.take_damage(player.max_hp, 1)
			player._retry_now()
			_check_eq(player.global_position, spawn.global_position, "试炼阵亡回本房入口")

		for enemy in trial._enemies:
			enemy.take_hit(99999.0, 1, 0.0)
		trial._process(0.0)
		_check(trial._choice.visible and trial._boss_choice.visible, "清场后确认强化")
		var expected_upgrade := (PLAYER_SCRIPT.TrialUpgrade.EMBERS if route == 0
				else PLAYER_SCRIPT.TrialUpgrade.THUNDER)
		_check_eq(player.trial_upgrade, expected_upgrade, "清场发放对应路线强化")
		_check(
			player.skill2_cooldown == cooldown and player.dash_mult == dash,
			"领取强化后保留基础冷却与伤害倍率"
		)
		_check(not player.thunder_ready, "领取时未储存雷痕重斩")

		player.hp = 25.0
		player.energy = 0.0
		trial._boss_choice.pressed.emit()
		var boss: Node2D = get_tree().get_first_node_in_group("boss")
		_check(boss != null and boss.get_parent() == trial, "两条路线都通往夜巡")
		_check(not get_tree().paused and not trial._choice.visible, "进入 Boss 房后恢复战斗")
		_check(player.hp == player.max_hp and player.energy == player.max_energy, "神龛回满")
		_check_eq(player.trial_upgrade, expected_upgrade, "本局强化带进夜巡战")
		if boss != null:
			boss.active = true
			hud._update_boss()
			_check(
				hud._boss_bar.visible and hud._boss_posture_bg.visible,
				"试炼开战显示本房间夜巡的血条与架势"
			)
			var targets: Array[Node] = [boss]
			var no_targets: Array[Node] = []
			player.dodge_cd = 1.0
			if route == 0:
				player._start_skill2()
				player._apply_hits(no_targets, player.skill2_mult, player.skill2_knockback)
				_check_eq(player.dodge_cd, 1.0, "余烬在逆鳞打空时不刷新")
				boss._invuln = true
				player._apply_hits(targets, player.skill2_mult, player.skill2_knockback)
				_check_eq(player.dodge_cd, 1.0, "余烬在夜巡无敌时不刷新")
				boss._invuln = false
				player._start_skill2()
				player._apply_hits(targets, player.skill2_mult, player.skill2_knockback)
				_check_eq(player.dodge_cd, 0.0, "余烬在逆鳞命中夜巡后立即刷新闪避")
				player._start_dash()
				player._apply_hits(targets, player.dash_mult, player.dash_knockback)
				_check(not player.thunder_ready, "残巷的橙闪不会储存重斩")
			else:
				player._start_dash()
				player._apply_hits(no_targets, player.dash_mult, player.dash_knockback)
				_check(not player.thunder_ready, "雷痕在橙闪打空时不蓄力")
				boss._invuln = true
				player._apply_hits(targets, player.dash_mult, player.dash_knockback)
				_check(not player.thunder_ready, "雷痕在夜巡无敌时不蓄力")
				boss._invuln = false
				player._start_dash()
				player._apply_hits(targets, player.dash_mult, player.dash_knockback)
				_check(player.thunder_ready, "雷痕在橙闪命中夜巡后储存重斩")
				trial._process(0.0)
				_check(trial._thunder_notice.visible, "雷痕重斩就绪时显示提示")
				player._start_air_attack()
				_check(player.thunder_ready, "跳攻保留雷痕重斩")
				player._start_attack(0)
				_check(
					player._attack.definition == player.attacks[2] and not player.thunder_ready,
					"地面普攻消耗雷痕并打出第三段"
				)
				trial._process(0.0)
				_check(not trial._thunder_notice.visible, "雷痕消耗后隐藏提示")
				player._start_attack(0)
				_check_eq(player._attack.index, 0, "雷痕消耗后恢复普通起手")
				player._start_skill2()
				player._apply_hits(targets, player.skill2_mult, player.skill2_knockback)
				_check_eq(player.dodge_cd, 1.0, "断桥的逆鳞不会刷新闪避")
			player._end_action()
			boss.take_hit(99999.0, 1, 0.0)
			hud._process(0.0)
			_check(
				is_instance_valid(boss) and hud._victory.visible
					and not hud._boss_bar.visible and not hud._boss_posture_bg.visible,
				"试炼夜巡倒下即切换到胜利提示"
			)
		await get_tree().create_timer(3.0, true, false, true).timeout
		_check(trial._finished and get_tree().paused, "击败夜巡后进入试炼结算")
		_check_eq(Save.data, campaign, "试炼保留原关卡检查点和战绩")
		_check_eq(FileAccess.get_sha256(Save.abs_save_path()), save_hash, "试炼结算不写入存档")

		get_tree().paused = false
		trial.queue_free()
		await get_tree().process_frame

	Save.data = saved
	Save.save_data()


# ---------------- Title：继续按钮（R11） ----------------
func _check_title_continue() -> void:
	print("[Title] 继续按钮状态")
	Save.data = Save.default_data()
	var title: Node = load("res://scenes/ui/title.tscn").instantiate()
	add_child(title)
	await get_tree().process_frame

	_check(title._account_form.is_visible_in_tree(), "新启动先显示身份选择")
	_check(
		title.get_node_or_null("Box/TitleLabel") != null and title._email_field.max_length == 254,
		"标题页布局来自 .tscn"
	)
	_check(
		not title._start_btn.is_visible_in_tree() and not title._continue_btn.is_visible_in_tree()
			and not title._trial_btn.is_visible_in_tree(),
		"身份选择前隐藏所有游戏入口"
	)
	Save.pending_checkpoint = -1
	Save.save_progress(0, false)
	var current := get_tree().current_scene
	title._on_start()
	title._on_continue()
	title._on_trial()
	_check(
		get_tree().current_scene == current and Save.checkpoint() == 0
			and Save.pending_checkpoint == -1,
		"未选身份不能进关，也不会改动检查点"
	)
	Save.reset_progress()
	title._guest_btn.pressed.emit()
	_check(
		title._start_btn.is_visible_in_tree() and title._continue_btn.is_visible_in_tree()
			and title._trial_btn.is_visible_in_tree(),
		"选择访客后显示三个游戏入口"
	)
	_check(not title._logout_btn.is_visible_in_tree(), "访客不显示退出登录")
	_check(
		title.get_node("Box/GameMenu/Start").is_visible_in_tree()
			and title._identity_label.text.begins_with("访客"),
		"访客菜单来自场景"
	)

	title.call("_on_settings")
	await get_tree().process_frame
	var settings_panel = title.get_node_or_null("SettingsPanel")
	_check(settings_panel != null and settings_panel.get_node_or_null("Panel") != null,
			"标题页从 .tscn 打开设置面板")
	if settings_panel != null:
		settings_panel.call("_close")
	await get_tree().process_frame
	_check(not title._settings_open, "关闭设置面板后恢复标题页")

	var btn: Button = title.get("_continue_btn")
	_check(not title._trial_btn.disabled, "标题页提供独立雨巷试炼入口")
	title.call("_report_state")
	_check(btn.disabled, "没有进度时「继续」禁用")

	Save.save_progress(0, false)
	title.call("_report_state")
	_check(not btn.disabled, "有进度时「继续」可用")
	_check(String(btn.text).contains("第 1 检查点"), "继续按钮显示检查点序号")

	title.queue_free()
	await get_tree().process_frame
	Save.reset_progress()


# ---------------- Splash：启动页 ----------------
func _check_splash() -> void:
	print("[Splash] 启动页")
	var scene: Node = load("res://scenes/ui/splash.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame

	var title: Label = scene.get_node_or_null("TitleMain")
	var hint: Label = scene.get_node_or_null("Hint")
	_check(scene.has_method("_go_title"), "启动页有进入入口")
	_check(title != null and title.text.contains("拯救"), "启动页标题正确")
	_check(hint != null and hint.text.contains("按任意键"), "启动页有进入提示")

	scene.queue_free()
	await get_tree().process_frame


# ---------------- Settings ----------------
func _check_settings_panel() -> void:
	print("[Settings] 设置面板")
	Save.set_setting("bgm", 1.0)
	Save.set_setting("numbers", true)
	var panel: CanvasLayer = load("res://scenes/ui/settings_panel.tscn").instantiate()
	add_child(panel)
	await get_tree().process_frame

	var bgm: HSlider = panel.get_node_or_null("Panel/Margin/Box/BgmRow/Slider")
	var numbers: CheckButton = panel.get_node_or_null("Panel/Margin/Box/NumbersCheck")
	var panel_box: PanelContainer = panel.get_node_or_null("Panel")
	_check(bgm != null and numbers != null, "设置面板节点来自 .tscn")
	_check(panel_box != null and panel_box.size.x >= 600.0 and panel_box.size.y > 0.0,
			"面板布局已计算")
	var keys: Button = panel.get_node_or_null("Panel/Margin/Box/Keys")
	_check(keys != null, "设置面板有按键入口")
	panel.call("_open_keys")
	await get_tree().process_frame
	var key_panel: CanvasLayer = panel.get_node_or_null("KeybindingsPanel")
	_check(key_panel != null and key_panel.get_node("Panel/Margin/Box/Rows").get_child_count() == 10,
			"按键面板列出 10 个动作")
	if key_panel != null:
		key_panel.queue_free()
	await get_tree().process_frame
	_check_eq(bgm.value if bgm != null else -1.0, 100.0, "滑条读取存档音量")

	var closed := [false]
	panel.closed.connect(func() -> void: closed[0] = true)
	if bgm != null:
		bgm.value = 50.0
	if numbers != null:
		numbers.button_pressed = false
	_check_eq(float(Save.get_setting("bgm", 0.0)), 0.5, "拖动滑条立即写入设置")
	_check_eq(bool(Save.get_setting("numbers", true)), false, "开关立即写入设置")

	panel.call("_close")
	_check(closed[0], "关闭设置面板发出 closed 信号")

	Save.set_setting("bgm", 1.0)
	Save.set_setting("numbers", true)
	Settings.apply()
	await get_tree().process_frame


# ---------------- Pause ----------------
func _check_pause_menu() -> void:
	print("[Pause] 暂停菜单")
	var pause: CanvasLayer = load("res://scenes/ui/pause_menu.tscn").instantiate()
	add_child(pause)
	await get_tree().process_frame

	_check(pause.get_node_or_null("Panel/Box/Continue") != null, "暂停菜单节点来自 .tscn")
	_check(not pause.visible, "暂停菜单默认隐藏")
	pause.call("_toggle")
	_check(pause.visible and get_tree().paused, "打开暂停菜单并暂停树")
	pause.call("_close")
	_check(not pause.visible and not get_tree().paused, "继续游戏关闭暂停")

	pause.call("_on_settings")
	await get_tree().process_frame
	var panel = pause.get_node_or_null("SettingsPanel")
	_check(panel != null, "暂停菜单从 .tscn 打开设置面板")
	if panel != null:
		panel.call("_close")
	await get_tree().process_frame
	_check(not pause._settings_open, "关闭设置后回到暂停菜单")

	pause.queue_free()
	await get_tree().process_frame


# ---------------- HUD ----------------
func _check_hud() -> void:
	print("[HUD] 血条、能量与 Boss 条")
	var hud: CanvasLayer = load("res://scenes/ui/hud.tscn").instantiate()
	add_child(hud)
	await get_tree().process_frame

	_check(
		hud.get_node_or_null("Fill") != null
			and hud.get_node_or_null("BossPostureBG/BossPostureFill") != null,
		"HUD 节点来自 .tscn"
	)
	_check_eq(hud.layer, 10, "HUD 固定在第 10 层")
	_check_eq(hud._fill.size.x, 314.0, "血条满宽")
	_check(not hud._boss_bar.visible and not hud._boss_posture_bg.visible, "未开战时隐藏 Boss 条")
	_check(not hud._combo_label.visible, "连击标签默认隐藏")
	_check(hud._controls.visible and hud._controls.text.contains("Esc 暂停"), "操作提示默认可见且含暂停键")

	hud.queue_free()
	await get_tree().process_frame


# ---------------- Audio ----------------
func _check_audio() -> void:
	print("[Audio] BGM 循环")
	Audio.start_music()
	var stream: AudioStream = null
	if Audio._music != null:
		stream = Audio._music.stream
	_check(stream is AudioStreamWAV, "BGM 素材已加载")
	if stream is AudioStreamWAV:
		_check_eq(
				(stream as AudioStreamWAV).loop_mode,
				AudioStreamWAV.LOOP_FORWARD,
				"BGM 使用流内前向循环"
		)
	Audio.stop_music()


# ---------------- Debug ----------------
func _check_debug() -> void:
	print("[Debug] 调试开关与控制台")
	Debug.reset()
	_check(
			not Debug.invincible and not Debug.freeze_ai and not Debug.hitboxes_visible,
			"调试开关默认全关"
	)
	var player = load("res://scenes/player/player.tscn").instantiate()
	player.position = Vector2(0, -200)
	add_child(player)
	await get_tree().physics_frame
	_check(player != null, "测试场景里有玩家")

	# F2 无敌：开启后 take_damage 直接返回
	if player != null:
		var hp_before := float(player.hp)
		Debug.invincible = true
		player.take_damage(99.0, 1)
		_check_eq(float(player.hp), hp_before, "无敌开启后不掉血")
		Debug.invincible = false

	# F5 冻结 AI：木桩不推进冷却、不走动
	var dummy = load("res://scenes/enemies/enemy_dummy.tscn").instantiate()
	dummy.position = Vector2(600, -100)
	add_child(dummy)
	await get_tree().physics_frame
	dummy.set("_atk_cd", 5.0)
	Debug.freeze_ai = true
	dummy.call("_physics_process", 0.1)
	_check_eq(float(dummy.get("_atk_cd")), 5.0, "冻结 AI 时不推进攻击冷却")
	_check(is_zero_approx(float(dummy.velocity.x)), "冻结 AI 时不走动")
	Debug.freeze_ai = false

	# 控制台：warp 改坐标、非法参数与未知命令有提示
	_check_eq(Debug.warp_to_x("1234"), "已传送到 x=1234", "warp 命令移动玩家")
	if player != null:
		_check(is_equal_approx(player.global_position.x, 1234.0), "玩家 x 变为 1234")
	_check(Debug.warp_to_x("abc").begins_with("用法："), "warp 非法参数被拒绝")
	_check(Debug.run_command("help").begins_with("命令："), "help 列出命令")
	_check(Debug.run_command("nope").begins_with("未知命令"), "未知命令给出提示")
	_check(Debug.warp_to_boss() == "Boss 不在场", "场景无 Boss 时传送有提示")

	# F3 秒杀：木桩在附近时 kill 生效
	_check(Debug.run_command("kill").begins_with("已秒杀"), "kill 命中最近敌人")
	_check(bool(dummy.get("_dead")), "被秒杀的木桩进入死亡")

	Debug.reset()
	dummy.queue_free()
	player.queue_free()
	await get_tree().process_frame


# ---------------- 测试辅助 ----------------
## 视觉子树里找程序化皮肤节点（各敌人场景结构相同，都挂在 Visual 下）
func _find_skin(body: Node) -> EnemySkin:
	var visual := body.get_node_or_null("Visual")
	if visual == null:
		return null
	for child in visual.get_children():
		if child is EnemySkin:
			return child
	return null


## 默认表里的每个键，实际数据（JSON 合并结果）都必须同类型同值
func _same_value(actual: Variant, defaults: Variant) -> bool:
	if typeof(defaults) == TYPE_DICTIONARY:
		if typeof(actual) != TYPE_DICTIONARY:
			return false
		for key in defaults.keys():
			if not actual.has(key) or not _same_value(actual[key], defaults[key]):
				return false
		return true
	if typeof(defaults) == TYPE_ARRAY:
		if typeof(actual) != TYPE_ARRAY or actual.size() != defaults.size():
			return false
		for i in actual.size():
			if not _same_value(actual[i], defaults[i]):
				return false
		return true
	if typeof(defaults) == TYPE_FLOAT or typeof(defaults) == TYPE_INT:
		if typeof(actual) != TYPE_FLOAT and typeof(actual) != TYPE_INT:
			return false
		return is_equal_approx(float(actual), float(defaults))
	return actual == defaults


func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_check(false, "写测试文件 %s" % path)
		return
	f.store_string(text)
	f.close()


func _write_json(path: String, d: Dictionary) -> void:
	_write_text(path, JSON.stringify(d, "\t"))


## 带防御值的假目标，用来验证伤害公式不会自带默认防御
class ArmedTarget:
	extends Node2D

	var defense := 5.0


## 关卡回满逻辑用的假玩家：只需要 hp / energy 两组字段
class FakePlayer:
	extends Node2D

	var hp := 10.0
	var max_hp := 100.0
	var energy := 0.0
	var max_energy := 100.0


## 关卡判断「Boss 还活着」用的假 Boss
class DeadBoss:
	extends Node2D

	var _dead := false
