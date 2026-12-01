extends Logger
## 接收引擎自己的错误/脚本错误，写入同一条滚动日志；游戏层日志由 Log 负责。

var _writer: RefCounted


func _init(writer: RefCounted) -> void:
	_writer = writer


func _log_error(
		function: String,
		file: String,
		line: int,
		code: String,
		rationale: String,
		_editor_notify: bool,
		_error_type: int,
		script_backtraces: Array[ScriptBacktrace]
) -> void:
	if _writer == null:
		return
	var text := "%s:%d %s(): %s" % [file, line, function, rationale]
	if not code.is_empty():
		text += "\n" + code
	for backtrace in script_backtraces:
		text += "\n" + backtrace.format()
	_writer.write("ENGINE", text)


func _log_message(message: String, error: bool) -> void:
	if _writer != null and error:
		_writer.write("ENGINE", message)
