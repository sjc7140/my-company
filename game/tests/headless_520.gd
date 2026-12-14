extends SceneTree
## M0 验收：无头运行 520 次 end_week，不报错、不出现 NaN。
## godot --headless --path game -s res://tests/headless_520.gd

const WEEKS := 520
const SEED := 20160101
var _done := false


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	quit(_run())
	return true


func _run() -> int:
	var gs: Node = root.get_node("GameState")
	var tc: Node = root.get_node("TimeController")
	var cfg: Node = root.get_node("Config")
	if not cfg.errors.is_empty():
		return _fail("配置错误：%s" % str(cfg.errors))
	gs.new_game(SEED)
	if gs.employees.size() != 7:
		return _fail("初始员工数应为 7，实际 %d" % gs.employees.size())
	for i in WEEKS:
		var r: Dictionary = tc.end_week()
		if not r.get("ok", false):
			return _fail("第 %d 次 end_week 失败：%s" % [i + 1, r.get("reason", "")])
		if _has_nan(gs.to_dict()):
			return _fail("第 %d 周出现 NaN" % (i + 1))
	if gs.phase != "won" or gs.week_index != WEEKS:
		return _fail("结束状态异常：phase=%s week=%d" % [gs.phase, gs.week_index])
	var before := JSON.stringify(gs.to_dict())
	gs.from_dict(JSON.parse_string(before))
	# JSON 往返会把 int 变成 float，两边都经过一次 parse 再比较，消除类型差异
	var after := JSON.stringify(gs.to_dict())
	if JSON.stringify(JSON.parse_string(after)) != JSON.stringify(JSON.parse_string(before)):
		return _fail("存档往返不一致")
	print("OK: 520 周通过")
	return 0


func _has_nan(v: Variant) -> bool:
	if v is float:
		return is_nan(v) or is_inf(v)
	if v is Dictionary:
		for k in v:
			if _has_nan(v[k]):
				return true
	if v is Array:
		for x in v:
			if _has_nan(x):
				return true
	return false


func _fail(msg: String) -> int:
	printerr("FAIL: " + msg)
	return 1
