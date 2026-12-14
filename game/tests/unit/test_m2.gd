extends SceneTree
## T2.7 单元测试：品质公式、系数、声誉表、立项校验、项目完整闭环（开发→测试→上线→8 周销售）。
## godot --headless --path game -s res://tests/unit/test_m2.gd

var _fails := 0
var _done := false


func _process(_d: float) -> bool:
	if _done:
		return true
	_done = true
	_run()
	if _fails == 0:
		print("OK: M2 单元测试通过")
	quit(1 if _fails > 0 else 0)
	return true


func _eq(n: String, got: Variant, want: Variant, eps: float = 0.0001) -> void:
	var ok: bool = absf(float(got) - float(want)) <= eps if (got is float or want is float) else got == want
	if not ok:
		_fails += 1
		printerr("FAIL %s: got=%s want=%s" % [n, str(got), str(want)])


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var tc: Node = root.get_node("TimeController")
	var cfg: Node = root.get_node("Config")
	var sys: Node = root.get_node("Systems")
	var pj: RefCounted = sys.project
	var rep: RefCounted = sys.reputation
	cfg.data["events"]["rules"]["chance"] = 0.0  # 关闭随机事件，保证流程确定
	var q: Dictionary = cfg.get_value("project_sizes.quality")
	var s: Dictionary = cfg.get_value("balance.sales")
	# 品质 M04 §5
	_eq("q_base", pj.quality_formula(55, 55, 50, 0, 38, q), 58.75)
	_eq("q_no_test", pj.quality_formula(55, 55, 50, 38, 38, q), 18.75)
	# 系数 M04 §8
	_eq("fame10", pj.fame_coef(10.0, s), 0.35 + 1.15 * pow(0.1, 0.75))
	_eq("qual60", pj.quality_coef(60.0, s), 0.96)
	_eq("rep50", pj.rep_coef(50.0, s), 1.0)
	_eq("rep85", pj.rep_coef(85.0, s), 1.25)
	_eq("mkt", pj.marketing_coef(20.0, 20.0, s), 1.5)
	_eq("mkt_cap", pj.marketing_coef(100.0, 20.0, s), 2.0)
	# 声誉表 M05 §1.1
	_eq("rep_d80", rep.rep_delta(80.0, 0.05, 1.0, "standard"), 7.0)   # launch_table 调优后 q≥80 +7
	_eq("rep_d40_bad", rep.rep_delta(40.0, 0.5, 0.8, "high"), -12.0)  # -4-4-2-2
	_eq("fame_gain", rep.fame_gain(85.0, 60000, 50000.0), 9.0)  # base 2 + q1 2 + q2 3 + hit 2
	# 立项校验 M04 §11
	gs.new_game(7)
	var dir: Dictionary = {}
	for e in gs.employees:
		if e["role"] == "director":
			dir = e
	dir["ability"] = 40
	_eq("m_reject", pj.cmd_create("中作", "RPG", "M", int(dir["id"]))["ok"], false)
	dir["ability"] = 60
	var genre: String = str(dir["director_genres"][0])
	var r: Dictionary = pj.cmd_create("小作", genre, "S", int(dir["id"]))
	_eq("s_create", r["ok"], true)
	var pid: int = int(r.get("project_id", 0))
	_eq("dir_busy", pj.cmd_create("第二作", genre, "S", int(dir["id"]))["ok"], false)
	for e in gs.employees:
		if e["role"] in ["dev", "art", "qa"]:
			pj.cmd_assign(int(e["id"]), pid, str(e["role"]))
	var p: Dictionary = pj.find(pid)
	var guard := 0
	while p["phase"] != "ready" and guard < 120:
		tc.end_week()
		guard += 1
	_eq("reached_ready", p["phase"], "ready")
	_eq("preview_ok", pj.preview_launch(pid, "standard", 20.0, "indie")["ok"], true)
	_eq("bad_channel", pj.cmd_launch(pid, "standard", 20.0, "major")["ok"], false)
	_eq("bad_step", pj.cmd_launch(pid, "standard", 7.0, "indie")["ok"], false)
	_eq("launch_ok", pj.cmd_launch(pid, "standard", 20.0, "indie")["ok"], true)
	for i in 8:
		tc.end_week()
	_eq("ended", p["phase"], "ended")
	_eq("sold", int(p["sales_total"]) > 0, true)
	_eq("revenue", float(p["revenue_total"]) > 0.0, true)
	_eq("released", gs.employees.filter(func(e): return e["assignment"] != null).size(), 0)
	print("小项目：%d 周完成，品质 %.1f，首周 %d，总销量 %d，收入 %.1f 万，现金 %.1f 万" % [guard,
		p["launch"]["quality"], p["launch"]["first_sales"], p["sales_total"], p["revenue_total"], gs.company["cash"]])
