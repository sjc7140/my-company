extends SceneTree
## M0 验收：无头运行 520 次 end_week，不报错、不出现 NaN，存档往返一致。
## 无操作空跑会按设计破产（M10 §4 idle），因此这里模拟调试面板“加资金”维持现金为正，
## 并在审核通过时自动选择奖励，以便完整覆盖 520 周的结算、大奖、审核流程。
## godot --headless --path game -s res://tests/headless_520.gd

const WEEKS := 520
const SEED := 20160101
const DEBUG_CASH := 100.0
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
	var cmd: Node = root.get_node("Commands")
	if not cfg.errors.is_empty():
		return _fail("配置错误：%s" % str(cfg.errors))
	gs.new_game(SEED)
	if gs.employees.size() != 7:
		return _fail("初始员工数应为 7，实际 %d" % gs.employees.size())
	for i in WEEKS:
		if gs.pending_choice != null:
			var is_reward: bool = str(gs.pending_choice.get("type", "")) == "reward"
			var c: Dictionary = cmd.choose_reward("cash") if is_reward else cmd.resolve_choice("raise")
			if not c["ok"]:
				return _fail("第 %d 周选择奖励失败：%s" % [i + 1, c["reason"]])
		if float(gs.company["cash"]) < 2.0 * float(root.get_node("Systems").economy.fixed_cost()):
			gs.company["cash"] = float(gs.company["cash"]) + DEBUG_CASH  # 调试加资金（M10 §3）
		# 调试“设置属性”（M10 §3）：空跑无收入必然审核失败，清零失败次数、保持好感，保证跑满 520 周
		gs.company["audit_fails"] = 0
		gs.company["father_favor"] = maxf(float(gs.company["father_favor"]), 30.0)
		var r: Dictionary = tc.end_week()
		if not r.get("ok", false):
			return _fail("第 %d 次 end_week 失败：%s" % [i + 1, r.get("reason", "")])
		if _has_nan(gs.to_dict()):
			return _fail("第 %d 周出现 NaN" % (i + 1))
		if gs.phase == "lost" and i + 1 < WEEKS:
			return _fail("第 %d 周意外失败：%s" % [i + 1, gs.lose_reason])
	if gs.phase != "won" or gs.week_index != WEEKS:
		return _fail("结束状态异常：phase=%s week=%d" % [gs.phase, gs.week_index])
	if gs.audits.size() != 6:
		return _fail("审核次数应为 6，实际 %d" % gs.audits.size())
	# 存档往返：JSON 会把 int 变 float，两边都经过 parse 再比较
	var before := JSON.stringify(gs.to_dict())
	gs.from_dict(JSON.parse_string(before))
	var after := JSON.stringify(gs.to_dict())
	if JSON.stringify(JSON.parse_string(after)) != JSON.stringify(JSON.parse_string(before)):
		return _fail("存档往返不一致")
	print("结局：%s" % str(root.get_node("Systems").father.final_result()))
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
