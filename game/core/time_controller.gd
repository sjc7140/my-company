extends Node
## M01 §3 周结算顺序（禁止调换）。时间只能由 end_week() 推进。

signal week_settled(summary: Dictionary)


func end_week() -> Dictionary:
	# 步骤 0：前置校验
	if GameState.pending_choice != null:
		return {"ok": false, "reason": "有待处理的选择，无法结束本周"}
	if GameState.phase != "playing":
		return {"ok": false, "reason": "当前阶段不可结束本周：%s" % GameState.phase}
	_step1_begin()
	_step(2, "员工状态", func(): Systems.employee.update_status())
	_step(3, "外包收入与产出", func():
		Systems.employee.outsource_income()
		Systems.project.produce())
	_step(4, "阶段推进与上线", func():
		Systems.project.update_phases()
		Systems.project.process_launches())
	_step(5, "销售结算", func(): Systems.project.settle_sales())
	_step(6, "支付成本", func(): Systems.economy.pay_costs())
	_step(7, "本周收支汇总", func(): Systems.economy.close_week())
	_step(8, "随机事件", func(): Systems.event.roll())
	_step(9, "招聘刷新/市场/清理", _step9_cleanup)
	_step(10, "年度大奖与审核", _step10_award_audit)
	_step(11, "失败检查", _step11_check_lose)
	_step(12, "通关检查", _step12_check_win)
	return _step13_finish()


func _step(n: int, title: String, fn: Callable) -> void:
	WeekLog.add("settle", "步骤%d：%s" % [n, title], n)
	fn.call()


func _step1_begin() -> void:
	GameState.phase = "settling"
	GameState.log.clear()
	WeekLog.add("settle", "第 %d 年第 %d 周结算开始" % [GameState.year(), GameState.week_of_year()], GameState.week_index)


func _step9_cleanup() -> void:
	Systems.employee.advance_week()
	Systems.employee.refresh_candidates()
	Systems.market.tick()
	Systems.reputation.weekly_tick()
	var kept: Array = []
	for b in GameState.company["buffs"]:
		if int(b.get("until_week", 0)) > GameState.week_index:
			kept.append(b)
	GameState.company["buffs"] = kept
	GameState.reset_week_actions()


## 大奖先于审核（M08、M01 §6 验收第 3 条）。
func _step10_award_audit() -> void:
	if GameState.week_of_year() != 52:
		return
	WeekLog.add("award", "年度大奖评选", GameState.year())
	Systems.award.run()
	if is_audit_week(GameState.week_index):
		WeekLog.add("audit", "父亲审核", GameState.week_index)
		Systems.father.audit()


## JSON 读入的数字是 float，不能直接用 int in Array 判断。
func is_audit_week(w: int) -> bool:
	for x in Config.get_value("father.audit_weeks", []):
		if int(x) == w:
			return true
	return false


func _step11_check_lose() -> void:
	Systems.father.check_lose()
	if GameState.phase == "lost":
		GameState.game_over.emit(GameState.lose_reason)


func _step12_check_win() -> void:
	if GameState.phase == "lost":
		return
	if GameState.week_index >= int(Config.get_value("initial.total_weeks")):
		GameState.phase = "won"
		var result: Dictionary = Systems.father.final_result()
		WeekLog.add("result", "通关结算", result)
		GameState.game_won.emit(result)


func _step13_finish() -> Dictionary:
	WeekLog.add("settle", "步骤13：收尾", 13)
	var settled_week := GameState.week_index
	if GameState.phase == "settling":
		GameState.phase = "playing"
		GameState.week_index += 1
	SaveSystem.autosave()
	var summary: Dictionary = {"week": settled_week, "phase": GameState.phase}
	if not GameState.weekly_summary.is_empty():
		summary.merge(GameState.weekly_summary[GameState.weekly_summary.size() - 1])
	week_settled.emit(summary)
	GameState.state_changed.emit()
	return {"ok": true, "reason": "", "summary": summary}
