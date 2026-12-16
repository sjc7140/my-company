extends Node
## 文本资源库：加载 res://data/text/<类型>/*.json，纯展示文案，不参与数值结算。
## 文件格式：{"pools": {"<key>": ["文本 {var}", ...]}}；同一类型下多个文件的同名 key 合并。
## 抽取统一走 Rng 并带 tag，保证同种子可复现。

const TEXT_DIR := "res://data/text"

var pools: Dictionary = {}   # category -> {key -> Array[String]}
var errors: Array = []


func _init() -> void:
	reload()


func reload() -> void:
	pools.clear()
	errors.clear()
	for cat in DirAccess.get_directories_at(TEXT_DIR):
		pools[cat] = {}
		for file in DirAccess.get_files_at(TEXT_DIR + "/" + cat):
			if file.get_extension() == "json":
				_load_file(cat, TEXT_DIR + "/" + cat + "/" + file)


func _load_file(cat: String, path: String) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary and (parsed as Dictionary).get("pools") is Dictionary):
		_err("文本解析失败：%s" % path)
		return
	var dst: Dictionary = pools[cat]
	for key in parsed["pools"]:
		var arr: Variant = parsed["pools"][key]
		if not (arr is Array):
			_err("%s 的 %s 不是数组" % [path, key])
			continue
		if not dst.has(key):
			dst[key] = []
		for s in arr:
			(dst[key] as Array).append(str(s))


func has_pool(cat: String, key: String) -> bool:
	return pools.has(cat) and (pools[cat] as Dictionary).has(key) and not (pools[cat][key] as Array).is_empty()


func pool(cat: String, key: String) -> Array:
	return pools[cat][key] if has_pool(cat, key) else []


## 随机抽一条并替换 {var}；池不存在时返回 fallback。
func pick(cat: String, key: String, vars: Dictionary = {}, fallback: String = "") -> String:
	var arr := pool(cat, key)
	if arr.is_empty():
		return fill(fallback, vars)
	var i := Rng.randi_range(0, arr.size() - 1, "text_%s_%s" % [cat, key])
	return fill(str(arr[i]), vars)


## 不重复抽 n 条。
func pick_n(cat: String, key: String, n: int, vars: Dictionary = {}) -> Array:
	var rest := pool(cat, key).duplicate()
	var out: Array = []
	while out.size() < n and not rest.is_empty():
		var i := Rng.randi_range(0, rest.size() - 1, "text_%s_%s" % [cat, key])
		out.append(fill(str(rest[i]), vars))
		rest.remove_at(i)
	return out


func fill(s: String, vars: Dictionary) -> String:
	for k in vars:
		s = s.replace("{%s}" % k, str(vars[k]))
	return s


## 按 key_id 稳定选取（不消耗 Rng，UI 刷新不影响结算随机序列）。
func pick_stable(cat: String, key: String, key_id: int, vars: Dictionary = {}) -> String:
	var arr := pool(cat, key)
	if arr.is_empty():
		return ""
	return fill(str(arr[posmod(hash("%s|%s|%d" % [cat, key, key_id]), arr.size())]), vars)


func _err(msg: String) -> void:
	errors.append(msg)
	push_error("[text] " + msg)
