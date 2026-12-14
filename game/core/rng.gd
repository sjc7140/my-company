extends Node
## M01 §4 统一随机数。所有调用带 tag 并写入 debug 日志（[rng] tag=value）。

const LOG_MAX := 2000

var rng := RandomNumberGenerator.new()
var draw_log: Array = []


func set_seed(s: int) -> void:
	rng.seed = s
	draw_log.clear()


## 存档用：seed/state 以字符串保存，避免 JSON 浮点丢失 64 位精度。
func get_state_dict() -> Dictionary:
	return {"seed": str(rng.seed), "state": str(rng.state)}


func set_state_dict(d: Dictionary) -> void:
	rng.seed = str(d.get("seed", "0")).to_int()
	rng.state = str(d.get("state", "0")).to_int()


func randf(tag: String = "") -> float:
	return _log(tag, rng.randf())


func randf_range(a: float, b: float, tag: String = "") -> float:
	return _log(tag, rng.randf_range(a, b))


func randi_range(a: int, b: int, tag: String = "") -> int:
	return _log(tag, rng.randi_range(a, b))


func chance(p: float, tag: String = "") -> bool:
	var hit := rng.randf() < p
	_log(tag, hit)
	return hit


## M01 §4：weighted_pick(list, weight_key)。
## 兼容：items 为 Dictionary（键 -> 权重）时返回被选中的键。
func weighted_pick(items: Variant, weight_key: String = "weight", tag: String = "") -> Variant:
	var keys: Array = []
	var weights: Array = []
	if items is Dictionary:
		for k in items:
			keys.append(k)
			weights.append(maxf(float(items[k]), 0.0))
	elif items is Array:
		for it in items:
			keys.append(it)
			weights.append(maxf(float(it.get(weight_key, 0.0)), 0.0) if it is Dictionary else 0.0)
	var total := 0.0
	for w in weights:
		total += w
	if total <= 0.0:
		_log(tag, null)
		return null
	var r := rng.randf() * total
	for i in keys.size():
		r -= weights[i]
		if r < 0.0:
			return _log(tag, keys[i])
	return _log(tag, keys[keys.size() - 1])


func _log(tag: String, value: Variant) -> Variant:
	draw_log.append("[rng] %s=%s" % [tag, str(value)])
	if draw_log.size() > LOG_MAX:
		draw_log.pop_front()
	return value
