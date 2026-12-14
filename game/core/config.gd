extends Node
## M10 §1 Config：启动时加载 res://data/*.json 并校验必填字段。
## 键名格式：<文件>.<键路径>，例如 Config.get_value("initial.company.cash")。
## 注：文档写作 Config.get()，但 Node 已有内置 get()，不能覆盖，故命名为 get_value()。

const DATA_DIR := "res://data"

## 必填字段 -> 缺失时使用的默认值（缺失会 push_error）。
const REQUIRED := {
	"initial.total_weeks": 520,
	"initial.start_year": 2015,
	"initial.company.cash": 500.0,
	"initial.company.fame": 10.0,
	"initial.company.reputation": 50.0,
	"initial.company.corp_rating": 50.0,
	"initial.company.father_favor": 60.0,
	"initial.office.id": "small",
	"initial.office.seats": 8,
	"initial.office.rent": 2.0,
	"initial.staff.roles": ["director", "dev", "dev", "art", "qa", "hr", "market"],
	"initial.staff.ability_min": 45,
	"initial.staff.ability_max": 65,
	"initial.staff.blue_threshold": 60,
	"rarity.white.ability_min": 30,
	"rarity.white.ability_max": 55,
	"rarity.white.base_salary": 0.8,
	"rarity.blue.ability_min": 45,
	"rarity.blue.ability_max": 70,
	"rarity.blue.base_salary": 1.3,
	"rarity.salary_k0": 0.85,
	"rarity.salary_k1": 0.30,
	"balance.output.familiar_weeks": 2,
	"balance.market.heat_init_min": 0.85,
	"balance.market.heat_init_max": 1.15,
	"father.audit_weeks": [52, 104, 208, 312, 416, 520],
	"genres.list": ["RPG", "ACT", "SLG", "SIM", "ADV", "CAS"],
}

var data: Dictionary = {}
var errors: Array = []


func _init() -> void:
	reload()


func reload() -> void:
	data.clear()
	errors.clear()
	for file in DirAccess.get_files_at(DATA_DIR):
		if file.get_extension() != "json":
			continue
		var text := FileAccess.get_file_as_string(DATA_DIR + "/" + file)
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Dictionary:
			data[file.get_basename()] = parsed
		else:
			_err("配置解析失败：%s" % file)
	_validate()


func _validate() -> void:
	for path in REQUIRED:
		if not has_value(path):
			_err("缺少必填配置：%s，使用默认值" % path)
			_set_path(path, REQUIRED[path])


func has_value(path: String) -> bool:
	var cur: Variant = data
	for part in path.split("."):
		if cur is Dictionary and (cur as Dictionary).has(part):
			cur = cur[part]
		elif cur is Array and part.is_valid_int() and int(part) < (cur as Array).size():
			cur = cur[int(part)]
		else:
			return false
	return true


func get_value(path: String, default: Variant = null) -> Variant:
	var cur: Variant = data
	for part in path.split("."):
		if cur is Dictionary and (cur as Dictionary).has(part):
			cur = cur[part]
		elif cur is Array and part.is_valid_int() and int(part) < (cur as Array).size():
			cur = cur[int(part)]
		else:
			if default == null:
				push_warning("[config] 未找到键：%s" % path)
			return default
	return cur


func _set_path(path: String, value: Variant) -> void:
	var parts := path.split(".")
	var cur: Dictionary = data
	for i in parts.size() - 1:
		if not (cur.get(parts[i]) is Dictionary):
			cur[parts[i]] = {}
		cur = cur[parts[i]]
	cur[parts[parts.size() - 1]] = value


func _err(msg: String) -> void:
	errors.append(msg)
	push_error("[config] " + msg)
