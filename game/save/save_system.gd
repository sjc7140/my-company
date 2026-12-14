extends Node
## M10 §2 存档：user://save_auto.json，每周结算自动保存；上一份备份为 save_auto.bak.json；
## version 迁移 migrate(v)；保存后立即读回文件文本校验哈希（防磁盘损坏/截断）。

const SAVE_PATH := "user://save_auto.json"
const BAK_PATH := "user://save_auto.bak.json"
const CURRENT_VERSION := GameState.VERSION


func autosave() -> bool:
	var d: Dictionary = GameState.to_dict()
	var text := JSON.stringify(d, "", false, true)
	if FileAccess.file_exists(SAVE_PATH):
		_write(BAK_PATH, FileAccess.get_file_as_string(SAVE_PATH))
	if not _write(SAVE_PATH, text):
		return false
	return _verify_text_hash(text)


## 读档：解析 → migrate → from_dict。
func load_auto() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not (d is Dictionary):
		push_error("[save] 存档解析失败")
		return false
	d = migrate(d)
	GameState.from_dict(d)
	return true


## 版本迁移链：v < CURRENT_VERSION 时逐版迁移。新增版本时在链尾追加。
func migrate(d: Dictionary) -> Dictionary:
	var v := int(d.get("version", 1))
	if v >= CURRENT_VERSION:
		return d
	# v1 -> v2: （示例格式）d["new_field"] = default
	WeekLog.add("save", "存档迁移：v%d -> v%d" % [v, CURRENT_VERSION])
	d["version"] = CURRENT_VERSION
	return d


## 状态哈希（规范化数值后哈希；供调试/比对使用）。
func state_hash(d: Dictionary) -> int:
	var src: Dictionary = d if not d.is_empty() else GameState.to_dict()
	return JSON.stringify(_canonicalize(src), "", false, true).hash()


## 保存后立即读回文件文本，与写入文本哈希比对（防磁盘损坏）。
func _verify_text_hash(written: String) -> bool:
	var read := FileAccess.get_file_as_string(SAVE_PATH)
	if read.hash() != written.hash():
		push_error("[save] 存档文件哈希不一致：写入 %d，读回 %d" % [written.hash(), read.hash()])
		return false
	return true


## 深拷贝并把所有数值统一为 float（规范化用）。
func _canonicalize(v: Variant) -> Variant:
	if v is float or v is int:
		return float(v)
	if v is Array:
		var out: Array = []
		for x in v:
			out.append(_canonicalize(x))
		return out
	if v is Dictionary:
		var out_d: Dictionary = {}
		for k in v.keys():
			out_d[k] = _canonicalize(v[k])
		return out_d
	return v


func _write(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("[save] 无法写入 %s" % path)
		return false
	f.store_string(text)
	f.close()
	return true
