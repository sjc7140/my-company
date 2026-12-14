extends Node
## M10 §2 存档（M0 最小实现；备份/迁移/哈希校验由 qa 在 T6.1 完成）。

const SAVE_PATH := "user://save_auto.json"
const BAK_PATH := "user://save_auto.bak.json"


func autosave() -> bool:
	if FileAccess.file_exists(SAVE_PATH):
		_write(BAK_PATH, FileAccess.get_file_as_string(SAVE_PATH))
	return _write(SAVE_PATH, JSON.stringify(GameState.to_dict()))


func load_auto() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not (d is Dictionary):
		push_error("[save] 存档解析失败")
		return false
	GameState.from_dict(d)
	return true


func _write(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("[save] 无法写入 %s" % path)
		return false
	f.store_string(text)
	f.close()
	return true
