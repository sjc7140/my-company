extends SceneTree
## M4 单元测试：热度、EffectResolver、抽取规则（新手保护、冷却、保底、审核保护）、E01 上限、E07 选择。
## godot --headless --path game -s res://tests/unit/test_m4.gd

var _fails := 0
var _done := false


func _process(_d: float) -> bool:
	if _done:
		return true
	_done = true
	_run()
	if _fails == 0:
		print("OK: M4 单元测试通过")
	quit(1 if _fails > 0 else 0)
	return true


func _eq(n: String, got: Variant, want: Variant, eps: float = 0.0001) -> void:
	var ok: bool = absf(float(got) - float(want)) <= eps if (got is float or want is float) else got == want
	if not ok:
		_fails += 1
		printerr("FAIL %s: got=%s want=%s" % [n, str(got), str(want)])


func _ok(n: String, cond: bool) -> void:
	if not cond:
		_fails += 1
		printerr("FAIL %s" % n)


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tc: Node = root.get_node("TimeController")
	var cfg: Node = root.get_node("Config")
	var sys: Node = root.get_node("Systems")
	var mk: RefCounted = sys.market
	var er: RefCounted = sys.effect_resolver
	var ev: RefCounted = sys.event
	_ok("config", cfg.errors.is_empty())
	_eq("events_n", (cfg.get_value("events.list") as Array).size(), 30)  # M8 扩充 E19–E30
	# T4.1 热度
	gs.new_game(11)
	for g in gs.market["heat"]:
		var h: float = gs.market["heat"][g]
		_ok("init_" + str(g), h >= 0.85 and h <= 1.15)
	_eq("drift", mk.drift_formula(1.0, 0.1, 0.2, 0.7, 1.3), 1.08)
	_eq("drift_clamp", mk.drift_formula(1.3, 0.12, 0.2, 0.7, 1.3), 1.3)
	gs.week_index = 26
	mk.tick()
	for g in gs.market["heat"]:
		var h2: float = gs.market["heat"][g]
		_ok("tick_" + str(g), h2 >= 0.7 and h2 <= 1.3)
	gs.week_index = 30
	var h0: float = gs.market["heat"]["RPG"]
	mk.add_temp("RPG", 0.2, 13, "测试")
	_eq("temp_on", gs.market["heat"]["RPG"], h0 + 0.2)
	gs.week_index = 42
	mk.tick()
	_eq("temp_keep", gs.market["heat"]["RPG"], h0 + 0.2)
	gs.week_index = 43
	mk.tick()
	_eq("temp_off", gs.market["heat"]["RPG"], h0)
	_eq("label_hot", mk.label(1.2), "火热")
	_eq("label_low", mk.label(0.8), "低迷")
	# T4.2 EffectResolver
	_eq("cap", er.cap_loss(100.0, 200.0, 0.1), 20.0)
	gs.company["cash"] = 100.0
	er.apply({"target": "cash", "op": "add", "value": -50}, {})
	_eq("cash_cap", gs.company["cash"], 90.0)
	gs.company["father_favor"] = 3.0
	er.apply({"target": "father_favor", "op": "add", "value": -10}, {})
	_eq("favor_floor", gs.company["father_favor"], 1.0)
	_eq("cond_else", er.value_of({"value": 3, "else_value": -3, "cond": {"key": "last_quality", "gte": 70}}, {}), -3.0)
	var rent0: float = gs.company["office"]["rent"]
	ev.fire(ev.find_def("E17"))
	_eq("rent_up", gs.company["office"]["rent"], rent0 * 1.1)
	gs.week_index += 26
	er.expire()
	_eq("rent_back", gs.company["office"]["rent"], rent0)
	# E01 损失不超过现金 10%
	gs.new_game(13)
	gs.week_index = 10
	gs.projects = [{"id": 900, "name": "P", "phase": "live", "launch": {"tail_mult": 1.0, "week": 9, "quality": 60.0}}]
	sys.economy.add("income", "sales", 500.0)
	gs.company["cash"] = 100.0
	ev.fire(ev.find_def("E01"))
	_eq("E01_cap", gs.company["cash"], 90.0)
	ev.fire(ev.find_def("E12"))
	_eq("E12", gs.projects[0]["launch"]["tail_mult"], 1.2)
	var c0: float = gs.company["cash"]
	ev.fire(ev.find_def("E02"))
	_eq("E02", gs.company["cash"], c0 + 2.0 * float(sys.economy.fixed_cost()))
	# 保底权重
	_eq("w_pos", ev.weight_of(ev.find_def("E02"), 2), 2.0)
	_eq("w_neg", ev.weight_of(ev.find_def("E01"), 2), 1.0)
	_eq("w_norm", ev.weight_of(ev.find_def("E02"), 1), 1.0)
	# 审核保护：审核周已失败 2 次时只出正面事件
	gs.week_index = 104
	gs.company["audit_fails"] = 2
	gs.events["cooldown"] = {}
	for e in ev.candidates():
		_ok("protect_" + str(e["id"]), str(e["polarity"]) == "pos")
	gs.company["audit_fails"] = 0
	# E07 选择型
	gs.new_game(12)
	gs.employees[1]["rarity"] = "blue"
	var n: int = gs.employees.size()
	ev.fire(ev.find_def("E07"))
	_ok("E07_pending", gs.pending_choice is Dictionary and gs.pending_choice["type"] == "event")
	_eq("E07_block", tc.end_week()["ok"], false)
	_eq("E07_bad", ev.cmd_resolve_choice("xx")["ok"], false)
	_eq("E07_release", ev.cmd_resolve_choice("release")["ok"], true)
	_eq("E07_left", gs.employees.size(), n - 1)
	_eq("E07_clear", gs.pending_choice, null)
	# 前 4 周不出 severe
	var severe := 0
	for s in 200:
		gs.new_game(1000 + s)
		for w in range(1, 5):
			gs.week_index = w
			ev.roll()
			gs.pending_choice = null
		for h3 in gs.events["history"]:
			if str(ev.find_def(str(h3["id"])).get("severity", "")) == "severe":
				severe += 1
	_eq("no_severe_newbie", severe, 0)
	# 1000 周模拟：同一事件 26 周内不重复
	gs.new_game(7)
	gs.company["fame"] = 50.0
	for w in range(1, 1001):
		gs.week_index = w
		ev.roll()
		if gs.pending_choice != null:
			ev.cmd_resolve_choice("raise")
	var last := {}
	var dup := 0
	for h4 in gs.events["history"]:
		var id := str(h4["id"])
		if last.has(id) and int(h4["week"]) - int(last[id]) < 26:
			dup += 1
		last[id] = int(h4["week"])
	_eq("no_repeat_26", dup, 0)
	_ok("fired_enough", gs.events["history"].size() > 100)
