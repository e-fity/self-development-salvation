extends Node
## 账号身份只在本次游戏进程保留。邮箱验证码交由账号服务验证。
## 登录后由 Save 按账号 id 切换独立存档；退出登录会清空本地身份并回到访客存档。

signal identity_changed(user_id: String)

const DEFAULT_ORIGIN := "http://127.0.0.1:8787"
const CONNECT_ERROR := "连接账号服务失败，请重试或选择访客进入。"
const RESPONSE_ERROR := "账号服务响应异常，请重试。"

var _origin := DEFAULT_ORIGIN
var _request: HTTPRequest
var _guest := false
var _email := ""
var _user_id := ""
var _session_token := ""
var _session_path := "user://account-session.dat"


func _ready() -> void:
	var configured := OS.get_environment("SALVATION_ACCOUNTS_ORIGIN").strip_edges()
	if not configured.is_empty():
		_origin = configured.trim_suffix("/")
	var save_dir := OS.get_environment("SALVATION_SAVE_DIR").strip_edges()
	var base := save_dir.replace("\\", "/").trim_suffix("/") if not save_dir.is_empty() else "user://"
	_session_path = base.path_join("account-session.dat")
	_request = HTTPRequest.new()
	_request.timeout = 5.0
	_request.max_redirects = 0
	_request.body_size_limit = 16384
	add_child(_request)


func has_identity() -> bool:
	return _guest or not _session_token.is_empty()


func has_account() -> bool:
	return not _session_token.is_empty()


func user_id() -> String:
	return _user_id


func email() -> String:
	return _email


func choose_guest() -> void:
	if not has_identity():
		_guest = true
		_clear_session_file()
		identity_changed.emit("")


func identity_text() -> String:
	return "访客" if _guest else "已登录 · %s" % _email


func test_mailbox() -> String:
	if _origin != DEFAULT_ORIGIN:
		return ""
	var root := ProjectSettings.globalize_path("res://")
	return root.path_join("../server/accounts/.data/mailbox").simplify_path()


## 空字符串表示操作成功。
func send_code(email: String) -> String:
	var reply := await _post(
		"/email-otp/send-verification-otp", {"email": email, "type": "sign-in"}
	)
	var problem: String = reply["error"]
	if not problem.is_empty():
		return problem
	return "" if reply["data"].get("success") == true else RESPONSE_ERROR


func verify_code(email: String, otp: String, remember := false) -> String:
	var reply := await _post("/sign-in/email-otp", {"email": email, "otp": otp})
	var problem: String = reply["error"]
	if not problem.is_empty():
		return problem
	var token := _header(reply["headers"], "set-auth-token")
	var user: Variant = reply["data"].get("user")
	if token.is_empty() or not user is Dictionary:
		return RESPONSE_ERROR
	var verified_email := str(user.get("email", ""))
	var verified_id := str(user.get("id", ""))
	if verified_email.is_empty() or verified_id.is_empty():
		return RESPONSE_ERROR
	if not has_identity():
		_session_token = token
		_email = verified_email
		_user_id = verified_id
		if remember:
			_save_session()
		else:
			_clear_session_file()
		identity_changed.emit(_user_id)
	return ""


## 退出登录：无论服务端是否响应成功，本地身份都会清空。
func logout() -> String:
	if _session_token.is_empty():
		return ""
	var token := _session_token
	var reply := await _post("/sign-out", {}, token)
	_session_token = ""
	_email = ""
	_user_id = ""
	_clear_session_file()
	identity_changed.emit("")
	return str(reply.get("error", ""))


## 删除账号：服务端确认成功后清空本地身份。空字符串表示成功。
func delete_account() -> String:
	if _session_token.is_empty():
		return "尚未登录。"
	var reply := await _post("/delete-user", {}, _session_token)
	var problem: String = reply["error"]
	if not problem.is_empty():
		return problem
	if reply["data"].get("success") != true:
		return RESPONSE_ERROR
	_session_token = ""
	_email = ""
	_user_id = ""
	_clear_session_file()
	identity_changed.emit("")
	return ""


## 启动时恢复「记住登录」的会话；没有会话文件时立即返回，不发请求。
func restore_session() -> bool:
	if has_account():
		return true
	var saved := _read_session_file()
	var token := str(saved.get("token", ""))
	if token.is_empty():
		return false
	var reply := await _get_json("/get-session", token)
	if not str(reply.get("error", "")).is_empty():
		if int(reply.get("status", 0)) in [401, 403]:
			_clear_session_file()
		return false
	var data: Variant = reply.get("data")
	if not data is Dictionary:
		_clear_session_file()
		return false
	var user: Variant = data.get("user")
	if not user is Dictionary or str(user.get("id", "")).is_empty():
		_clear_session_file()
		return false
	_session_token = token
	_email = str(user.get("email", saved.get("email", "")))
	_user_id = str(user.get("id"))
	_guest = false
	identity_changed.emit(_user_id)
	return true


func _save_session() -> void:
	var payload := {
		"token": _session_token,
		"email": _email,
		"user_id": _user_id,
		"saved_at": Time.get_datetime_string_from_system(true),
	}
	var file := FileAccess.open_encrypted_with_pass(
		_session_path, FileAccess.WRITE, _session_secret()
	)
	if file == null:
		Log.report_warning("无法保存登录状态，下次启动需要重新登录。", _session_path)
		return
	file.store_string(JSON.stringify(payload))
	file.close()


func _read_session_file() -> Dictionary:
	if not FileAccess.file_exists(_session_path):
		return {}
	var file := FileAccess.open_encrypted_with_pass(
		_session_path, FileAccess.READ, _session_secret()
	)
	if file == null:
		_clear_session_file()
		return {}
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		_clear_session_file()
		return {}
	return json.data


func _clear_session_file() -> void:
	if FileAccess.file_exists(_session_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_session_path))


## 本机加密密钥：设备 ID 派生。能挡住直接翻明文令牌，不能替代系统凭据库。
func _session_secret() -> String:
	var machine := OS.get_unique_id().strip_edges()
	if machine.is_empty():
		machine = "%s|%d" % [OS.get_name(), OS.get_processor_count()]
	return ("salvation-session|" + machine).sha256_text()


func _get_json(path: String, bearer: String) -> Dictionary:
	var headers := PackedStringArray(["Origin: " + _origin])
	if not bearer.is_empty():
		headers.append("Authorization: Bearer " + bearer)
	var sent := _request.request(_origin + "/api/auth" + path, headers, HTTPClient.METHOD_GET)
	if sent != OK:
		return {"error": CONNECT_ERROR, "status": 0}
	var response: Array = await _request.request_completed
	if response[0] != HTTPRequest.RESULT_SUCCESS:
		return {"error": CONNECT_ERROR, "status": 0}
	var status: int = response[1]
	var body: PackedByteArray = response[3]
	var json := JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK:
		return {"error": RESPONSE_ERROR, "status": status}
	if status != 200:
		var code := str(json.data.get("code", "")) if json.data is Dictionary else ""
		return {"error": _error_text(code), "status": status}
	return {"error": "", "data": json.data, "status": status}


func _post(path: String, fields: Dictionary, bearer := "") -> Dictionary:
	var headers := PackedStringArray(["Origin: " + _origin, "Content-Type: application/json"])
	if not bearer.is_empty():
		headers.append("Authorization: Bearer " + bearer)
	var sent := _request.request(
		_origin + "/api/auth" + path, headers, HTTPClient.METHOD_POST, JSON.stringify(fields)
	)
	if sent != OK:
		return {"error": CONNECT_ERROR}
	var response: Array = await _request.request_completed
	if response[0] != HTTPRequest.RESULT_SUCCESS:
		return {"error": CONNECT_ERROR}

	var status: int = response[1]
	var response_headers: PackedStringArray = response[2]
	if status == 429:
		var delay := _header(response_headers, "x-retry-after").to_int()
		if delay > 0:
			return {"error": "操作太频繁，请 %d 秒后再试。" % delay}
		return {"error": "操作太频繁，请稍后再试。"}

	var body: PackedByteArray = response[3]
	var json := JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return {"error": RESPONSE_ERROR}
	var data: Dictionary = json.data
	if status != 200:
		return {"error": _error_text(str(data.get("code", "")))}
	return {"error": "", "data": data, "headers": response_headers}


func _header(headers: PackedStringArray, name: String) -> String:
	var prefix := name + ":"
	for line in headers:
		if line.to_lower().begins_with(prefix):
			return line.substr(prefix.length()).strip_edges()
	return ""


func _error_text(code: String) -> String:
	match code:
		"INVALID_EMAIL":
			return "请输入有效邮箱。"
		"INVALID_OTP":
			return "验证码错误或已使用，请检查后重试。"
		"OTP_EXPIRED", "TOO_MANY_ATTEMPTS":
			return "验证码已失效，请重新获取。"
		"SESSION_EXPIRED":
			return "登录已超过 24 小时，请退出后重新登录再删除。"
		"FAILED_TO_DELETE_USER":
			return "账号删除失败，请重试。"
		_:
			return "账号服务暂时无法处理请求，请重试。"
