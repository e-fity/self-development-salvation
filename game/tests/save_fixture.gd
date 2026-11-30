extends RefCounted
## 每次验收使用独立的临时存档；调用方持有 DirAccess 直到测试结束。


static func isolate() -> DirAccess:
	var scratch := DirAccess.create_temp("salvation-tests")
	if scratch == null:
		return null

	# 不提前建 save 子目录，便于验证首次写档会自动创建目录。
	Save._set_directory(scratch.get_current_dir().path_join("save"))
	Save.data = Save.default_data()
	Settings.apply()
	return scratch
