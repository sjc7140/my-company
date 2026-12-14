extends RefCounted
## M03 §8 TraitResolver（T1.6）。效果格式 {stat, op:"mul"|"add"|"set", value, condition}。
## condition：空=总是；"role:<职业>"；"overtime"（ctx.overtime=true 时生效）。

var _by_id: Dictionary = {}


func _ensure() -> void:
	if not _by_id.is_empty():
		return
	for t in Config.get_value("traits.list", []):
		_by_id[str(t["id"])] = t


func get_trait(id: String) -> Dictionary:
	_ensure()
	return _by_id.get(id, {})


func ids(polarity: String, severities: Array = []) -> Array:
	_ensure()
	var out: Array = []
	for id in _by_id:
		var t: Dictionary = _by_id[id]
		if t.get("polarity", "") != polarity:
			continue
		if not severities.is_empty() and not (t.get("severity", "") in severities):
			continue
		out.append(id)
	out.sort()
	return out


## 将员工全部特质中针对 stat 的效果依次作用到 base 上。
func resolve(emp: Dictionary, stat: String, base: float, ctx: Dictionary = {}) -> float:
	var v := base
	for tid in emp.get("traits", []):
		for eff in get_trait(str(tid)).get("effects", []):
			if eff.get("stat", "") != stat or not _cond_ok(emp, str(eff.get("condition", "")), ctx):
				continue
			v = apply_op(v, str(eff.get("op", "mul")), float(eff.get("value", 1.0)))
	return v


static func apply_op(v: float, op: String, value: float) -> float:
	match op:
		"mul": return v * value
		"add": return v + value
		"set": return value
	return v


func has_stat(emp: Dictionary, stat: String) -> bool:
	for tid in emp.get("traits", []):
		for eff in get_trait(str(tid)).get("effects", []):
			if eff.get("stat", "") == stat:
				return true
	return false


func _cond_ok(emp: Dictionary, cond: String, ctx: Dictionary) -> bool:
	if cond == "":
		return true
	if cond.begins_with("role:"):
		return emp.get("role", "") == cond.substr(5)
	if cond == "overtime":
		return bool(ctx.get("overtime", false))
	return false
