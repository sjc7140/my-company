extends SceneTree
## T1.7 单元测试：薪资公式、产出公式、压力阈值、熟悉期、工资防重复、income_sum 口径、工位限制。
## godot --headless --path game -s res://tests/unit/test_m1.gd

var _fails := 0
var _done := false


func _process(_d: float) -> bool:
	if _done:
		return true
	_done = true
	_run()
	if _fails == 0:
		print("OK: M1 单元测试通过")
	quit(1 if _fails > 0 else 0)
	return true


func _eq(name: String, got: Variant, want: Variant, eps: float = 0.0001) -> void:
	var ok: bool = absf(float(got) - float(want)) <= eps if (got is float or want is float) else got == want
	if not ok:
		_fails += 1
		printerr("FAIL %s: got=%s want=%s" % [name, str(got), str(want)])


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var sys: Node = root.get_node("Systems")
	var emp: RefCounted = sys.employee
	var eco: RefCounted = sys.economy
	# 薪资公式 M03 §2
	_eq("salary_lo", emp.salary_formula(0.8, 30, 55, 30, 0.85, 0.30), 0.68)
	_eq("salary_hi", emp.salary_formula(0.8, 30, 55, 55, 0.85, 0.30), 0.92)
	_eq("salary_mid", emp.salary_formula(1.3, 45, 70, 57, 0.85, 0.30), 1.3 * (0.85 + 0.30 * 12.0 / 25.0))
	# 压力阈值 M03 §6
	_eq("state39", emp.state_for(39.0), "happy")
	_eq("state40", emp.state_for(40.0), "normal")
	_eq("state70", emp.state_for(70.0), "down")
	_eq("state90", emp.state_for(90.0), "quitting")
	# 意愿 M03 §4.5（初始风评50、知名度10）
	gs.new_game(1)
	_eq("will_apply", emp.willingness("apply"), 80.0)
	_eq("will_site", emp.willingness("site"), 55.0)
	_eq("init_count", gs.employees.size(), 7)
	# 产出公式 M03 §3：能力 50、normal、无特质 → 开发 20
	var e: Dictionary = {"id": 9999, "role": "dev", "ability": 50, "state": "normal", "traits": [],
		"familiar_weeks": 2, "assignment": null}
	_eq("dev_out", emp.weekly_output(e, "dev"), 20.0)
	_eq("art_out", emp.weekly_output(e, "art"), 12.5)
	_eq("qa_out", emp.weekly_output(e, "qa"), 4.0)
	e["state"] = "happy"
	_eq("happy_out", emp.weekly_output(e, "dev"), 21.0)
	e["traits"] = ["P01"]
	_eq("trait_out", emp.weekly_output(e, "dev"), 23.1)
	# 熟悉期：第 1、2 周 0，第 3 周正常
	e["traits"] = []
	e["familiar_weeks"] = 0
	_eq("fam0", emp.weekly_output(e, "dev"), 0.0)
	e["familiar_weeks"] = 1
	_eq("fam1", emp.weekly_output(e, "dev"), 0.0)
	e["familiar_weeks"] = 2
	_eq("fam2", emp.weekly_output(e, "dev") > 0.0, true)
	# 工资一周只扣一次 M02 §7
	var cash0: float = gs.company["cash"]
	var fc: float = eco.fixed_cost()
	eco.pay_costs()
	_eq("pay_once", gs.company["cash"], cash0 - fc)
	eco.pay_costs()  # 预期 push_error 并跳过
	_eq("pay_dedup", gs.company["cash"], cash0 - fc)
	# income_sum 不含父亲援助
	eco.add("income", "father_aid", 150.0)
	eco.add("income", "outsource", 1.5)
	_eq("income_sum", eco.income_sum(52), 1.5)
	# 工位满拒绝
	gs.company["office"]["seats"] = gs.employees.size()
	var c: Dictionary = gs.candidates[0]
	var r: Dictionary = emp.cmd_hire(int(c["id"]), false)
	_eq("seat_full", r["ok"], false)
	_eq("seat_reason", str(r["reason"]).begins_with("工位已满"), true)
