extends RefCounted
## 把一行日志写进当前日志文件；同时被 Log 和引擎 Logger 复用。

var _file: FileAccess


func _init(path: String) -> void:
	_file = FileAccess.open(path, FileAccess.WRITE)


func write(level: String, text: String) -> void:
	if _file == null:
		return
	var stamp := Time.get_datetime_string_from_system()
	_file.store_line("%s [%s] %s" % [stamp, level, text])
	_file.flush()


func close() -> void:
	if _file == null:
		return
	_file.close()
	_file = null
