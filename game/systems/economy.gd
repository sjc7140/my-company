extends RefCounted
## M02 EconomySystem（T1.1）。金钱单位：万。

const OPERATING_INCOME := ["sales", "outsource"]  # M02 §4 income_sum 口径


## M02 §2 唯一写入口，同时更新 company.cash。
func add(type: String, category: String, amount: float, ref_id: int = 0, note: String = "") -> void:
	if is_nan(amount) or is_inf(amount):
		push_error("[economy] 非法金额：%s %s" % [category, str(amount)])
		return
	var amt := absf(amount)
	GameState.ledger.append({"week": GameState.week_index, "type": type, "category": category,
		"amount": amt, "ref_id": ref_id, "note": note})
	var sign := 1.0 if type == "income" else -1.0
	GameState.company["cash"] = float(GameState.company["cash"]) + sign * amt
	WeekLog.add("economy", "%s %s %.2f 万 %s" % ["收入" if sign > 0 else "支出", category, amt, note], sign * amt)


## M02 §4 fixed_cost = Σ工资 + 租金（当前时刻）。
func fixed_cost() -> float:
	return salary_total() + float(GameState.company["office"].get("rent", 0.0))


func salary_total() -> float:
	var total := 0.0
	for e in GameState.employees:
		total += float(e.get("salary", 0.0))
	return total


## M02 §4 最近 n 个已结算周 net 平均（不足 n 按已有周数，0 周为 0）。
func avg_net_flow(n: int = 12) -> float:
	var ws: Array = GameState.weekly_summary
	var cnt := mini(n, ws.size())
	if cnt <= 0:
		return 0.0
	var s := 0.0
	for i in range(ws.size() - cnt, ws.size()):
		s += float(ws[i].get("net", 0.0))
	return s / cnt


## M02 §4【补全】只统计 sales + outsource，不含父亲援助。
func income_sum(n: int = 52) -> float:
	var s := 0.0
	var from_week := GameState.week_index - n
	for e in GameState.ledger:
		if e["type"] == "income" and e["category"] in OPERATING_INCOME and int(e["week"]) > from_week:
			s += float(e["amount"])
	return s


## M02 §4 预计收入 - 固定支出。销售预测由 project 在 M2 提供 forecast_sales()。
func forecast_next_week() -> float:
	var income := 0.0
	if Systems.project.has_method("forecast_sales"):
		income += float(Systems.project.forecast_sales())
	if Systems.employee.has_method("forecast_outsource"):
		income += float(Systems.employee.forecast_outsource())
	return income - fixed_cost()


## M02 §3 步骤 6：工资、租金为刚性支出，强制扣，可为负。
## 防重复（M01 §3）：员工记录 salary_settled_week，公司记录 rent_settled_week。
func pay_costs() -> void:
	var w := GameState.week_index
	for e in GameState.employees:
		if int(e.get("salary_settled_week", 0)) == w:
			push_error("[economy] 第 %d 周工资重复结算：员工 %d" % [w, int(e["id"])])
			continue
		e["salary_settled_week"] = w
		add("expense", "salary", float(e["salary"]), int(e["id"]), str(e.get("name", "")))
	var c: Dictionary = GameState.company
	if int(c.get("rent_settled_week", 0)) == w:
		push_error("[economy] 第 %d 周租金重复结算" % w)
		return
	c["rent_settled_week"] = w
	add("expense", "rent", float(c["office"]["rent"]), 0, str(c["office"]["id"]))


## M02 §5 步骤 7：汇总净现金流，写 weekly_summary，标记破产风险。
func close_week() -> void:
	var w := GameState.week_index
	var income := 0.0
	var expense := 0.0
	for e in GameState.ledger:
		if int(e["week"]) != w:
			continue
		if e["type"] == "income":
			income += float(e["amount"])
		else:
			expense += float(e["amount"])
	var cash := float(GameState.company["cash"])
	var risk := cash < 0.0
	GameState.weekly_summary.append({"week": w, "income": income, "expense": expense,
		"net": income - expense, "fixed_cost": fixed_cost(), "cash": cash, "bankrupt_risk": risk})
	WeekLog.add("economy", "本周净现金流 %.2f 万" % (income - expense), income - expense, "收入-支出")
	if risk:
		WeekLog.add("economy_alert", "现金为负：破产风险", cash)


## M02 §5 预警：cash - fixed_cost + 预计收入 < 0。
func cash_warning() -> bool:
	return float(GameState.company["cash"]) + forecast_next_week() < 0.0


func available_financing() -> Array:
	return []  # P1 接口，P0 恒为空
