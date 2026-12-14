extends SceneTree
## M3 单元测试：审核分项手算、奖励三选一、失败顺序、年度大奖规则、空跑破产（idle）。
## godot --headless --path game -s res://tests/unit/test_m3.gd

var _fails := 0
var _done := false


func _process(_d: float) -> bool:
	if _done:
		return true
	_done = true
	_run()
	if _fails == 0:
		print("OK: M3 单元测试通过")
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
	var sys: Node = root.get_node("Systems")
	var fa: RefCounted = sys.father
	var aw: RefCounted = sys.award
	# 年度目标
	_eq("target1", fa.year_target(1), 100.0)
	_eq("target4", fa.year_target(4), 100.0 * pow(1.55, 3))
	# 手算：新档无结算周 → avg_flow=0 → flow=(0+0.3F)/(0.55F)=0.545；储备满分(1) → health=0.75+0.25×0.545=0.886
	# 知名度 10、声誉 50、风评 50、成长 0 → 60×0.886+0+1+5+2.5 = 61.68
	gs.new_game(3)
	gs.company["cash"] = 1000.0
	_eq("score_fail", fa.preview_score()["total"], 61.6818181818182)
	_eq("weak", fa.preview_score()["weak"], ["growth", "fame"])  # 失分：成长 15 > 知名度 9 > 现金健康 6.8
	sys.economy.add("income", "sales", 100.0)
	_eq("score_pass", fa.preview_score()["total"], 76.6818181818182)
	fa.audit()
	_eq("favor_pass", gs.company["father_favor"], 70.0)
	_eq("pending", gs.pending_choice != null, true)
	_eq("blocked", tc.end_week()["ok"], false)
	var cash0: float = gs.company["cash"]
	_eq("choose", fa.cmd_choose_reward("cash")["ok"], true)
	_eq("cash_aid", gs.company["cash"], cash0 + 150.0)
	_eq("aid_not_income", sys.economy.income_sum(52), 100.0)
	_eq("choose_twice", fa.cmd_choose_reward("cash")["ok"], false)
	# 审核失败无奖励
	gs.company["cash"] = 0.0
	fa.audit()
	_eq("no_reward_on_fail", gs.pending_choice, null)
	_eq("fails", gs.company["audit_fails"], 1)
	# 失败检查顺序：破产优先
	gs.company["audit_fails"] = 3
	gs.company["cash"] = -1.0
	fa.check_lose()
	_eq("lose_bankrupt", gs.lose_reason, "bankrupt")
	gs.phase = "playing"
	gs.company["cash"] = 10.0
	fa.check_lose()
	_eq("lose_audit", gs.lose_reason, "audit_fail")
	# 大奖：品质 90 的 S 项目只拿精品；另一个 S 82 拿独立
	gs.new_game(4)
	gs.week_index = 52
	gs.company["fame"] = 50.0
	gs.company["reputation"] = 70.0
	gs.projects = [_proj(101, 90.0, "S", "live"), _proj(102, 82.0, "S", "ended"), _proj(103, 70.0, "S", "live")]
	aw.run()
	_eq("awards_n", gs.awards.size(), 2)
	_eq("best", gs.awards[0]["project_id"], 101)
	_eq("indie", gs.awards[1]["project_id"], 102)
	_eq("fame_award", gs.company["fame"], 74.0)
	_eq("tail_live", gs.projects[0]["launch"]["tail_mult"], 1.25)
	_eq("tail_ended", gs.projects[1]["launch"]["tail_mult"], 1.0)
	# idle：无操作应在第 2 次审核前失败（M10 §4）
	gs.new_game(5)
	var guard := 0
	while gs.phase == "playing" and guard < 520:
		if gs.pending_choice != null:
			if gs.pending_choice["type"] == "reward":
				fa.cmd_choose_reward("cash")
			else:
				sys.event.cmd_resolve_choice("raise")
		tc.end_week()
		guard += 1
	_eq("idle_lost", gs.phase, "lost")
	_eq("idle_before_104", gs.week_index < 104, true)
	print("idle：第 %d 周失败，原因 %s" % [gs.week_index, gs.lose_reason])


func _proj(id: int, q: float, size: String, phase: String) -> Dictionary:
	return {"id": id, "name": "P%d" % id, "size": size, "phase": phase, "award": null,
		"launch": {"week": 10, "quality": q, "first_sales": 1000, "tail_mult": 1.0}}
