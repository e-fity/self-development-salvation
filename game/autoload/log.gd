extends Node
## 运行日志：每次启动轮转，保留最近 3 份；引擎错误和游戏层错误写同一份文件。
## 日志目录默认 user://logs，可用 SALVATION_LOG_DIR 覆盖；
## 设置 SALVATION_SAVE_DIR 时默认写到该目录下的 logs/，便于沙箱和测试。

signal user_error(message: String, detail: String)
signal user_warning(message: String, detail: String)

const KEEP := 3

var _dir := "user://logs"
var _path := "user://logs/game.log"
var _writer: RefCounted
var _engine_logger: Logger
var _closed := false


func _ready() -> void:
	_dir = _resolve_dir()
	_path = _dir.path_join("game.log")
	var abs_dir := ProjectSettings.globalize_path(_dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var unclean := _previous_run_unclean()
	_rotate()
	_writer = preload("res://autoload/log_writer.gd").new(_path)
	_engine_logger = preload("res://autoload/engine_logger.gd").new(_writer)
	OS.add_logger(_engine_logger)
	info("启动 版本=%s 平台=%s" % [
		str(ProjectSettings.get_setting("application/config/version", "?")),
		OS.get_name(),
	])
	if unclean:
		warn("上次运行未正常退出，可能是崩溃或被强制结束；上次日志见 game.1.log")


func _resolve_dir() -> String:
	var explicit := OS.get_environment("SALVATION_LOG_DIR").strip_edges()
	if not explicit.is_empty():
		return explicit.replace("\\", "/").trim_suffix("/")
	var save_dir := OS.get_environment("SALVATION_SAVE_DIR").strip_edges()
	if not save_dir.is_empty():
		return save_dir.replace("\\", "/").trim_suffix("/").path_join("logs")
	return "user://logs"


func _previous_run_unclean() -> bool:
	if not FileAccess.file_exists(_path):
		return false
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		return false
	var text := file.get_as_text()
	file.close()
	var lines := text.strip_edges().split("\n", false)
	if lines.is_empty():
		return false
	return not String(lines[lines.size() - 1]).contains("正常退出")


## game.log 每次启动滚成 game.1.log，最老的 game.3.log 删除
func _rotate() -> void:
	var dir := DirAccess.open(_dir)
	if dir == null:
		return
	dir.remove("game.%d.log" % KEEP)
	for index in range(KEEP - 1, 0, -1):
		if dir.file_exists("game.%d.log" % index):
			dir.rename("game.%d.log" % index, "game.%d.log" % (index + 1))
	if dir.file_exists("game.log"):
		dir.rename("game.log", "game.1.log")


func info(text: String) -> void:
	_write("INFO", text)


func warn(text: String) -> void:
	_write("WARN", text)


## 写错误日志；notify=true 时同时发给玩家可见的错误浮层
func report_error(message: String, detail := "", notify := true) -> void:
	_write("ERROR", message if detail.is_empty() else "%s（%s）" % [message, detail])
	if notify:
		user_error.emit(message, detail)


## 可恢复的问题：写日志并提示玩家，但不当作崩溃
func report_warning(message: String, detail := "") -> void:
	_write("WARN", message if detail.is_empty() else "%s（%s）" % [message, detail])
	user_warning.emit(message, detail)


func _write(level: String, text: String) -> void:
	if _writer == null or _closed:
		return
	_writer.write(level, text)


## 当前日志路径（user:// 形式）和可直接打开的绝对路径
func log_path() -> String:
	return _path


func abs_log_path() -> String:
	return ProjectSettings.globalize_path(_path)


func log_dir() -> String:
	return _dir


## 读取当前日志尾部，供错误提示或问题反馈使用
func tail(count := 40) -> String:
	if not FileAccess.file_exists(_path):
		return ""
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		return ""
	var lines := file.get_as_text().split("\n", false)
	file.close()
	var start := maxi(lines.size() - count, 0)
	return "\n".join(PackedStringArray(lines.slice(start)))


func _exit_tree() -> void:
	_shutdown()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_shutdown()


func _shutdown() -> void:
	if _closed:
		return
	_closed = true
	if _writer != null:
		_writer.write("INFO", "正常退出")
	if _engine_logger != null:
		OS.remove_logger(_engine_logger)
		_engine_logger = null
	if _writer != null:
		_writer.close()
		_writer = null
