extends RefCounted
## M02 EconomySystem（接口签名见 AI 协作说明 §4；业务在 T1.1 实现）

const OPERATING_INCOME := ["sales", "outsource"]  # M02 §4 income_sum 口径


## M02 §2 唯一写入口，同时更新 company.cash。
func add(type: String, category: String, amount: float, ref_id: int = 0, note: String = "") -> void:
	GameState.ledger.append({"week": GameState.week_index, "type": type, "category": category,
		"amount": absf(amount), "ref_id": ref_id, "note": note})
	var sign := 1.0 if type == "income" else -1.0
	GameState.company["cash"] = float(GameState.company["cash"]) + sign * absf(amount)


func fixed_cost() -> float:
	var total := float(GameState.company["office"].get("rent", 0.0))
	for e in GameState.employees:
		total += float(e.get("salary", 0.0))
	return total


func avg_net_flow(n: int = 12) -> float:
	var ws: Array = GameState.weekly_summary
	var cnt := mini(n, ws.size())
	if cnt == 0:
		return 0.0
	var s := 0.0
	for i in range(ws.size() - cnt, ws.size()):
		s += float(ws[i].get("net", 0.0))
	return s / cnt


func income_sum(n: int = 52) -> float:
	var s := 0.0
	for e in GameState.ledger:
		if e["type"] == "income" and e["category"] in OPERATING_INCOME and int(e["week"]) > GameState.week_index - n:
			s += float(e["amount"])
	return s


func forecast_next_week() -> float:
	return -fixed_cost()  # TODO T1.1：加入预计销售与外包收入


func pay_costs() -> void:
	pass  # TODO T1.1：工资、租金（刚性支出）


func close_week() -> void:
	var w := GameState.week_index
	var income := 0.0
	var expense := 0.0
	for e in GameState.ledger:
		if int(e["week"]) == w:
			if e["type"] == "income":
				income += float(e["amount"])
			else:
				expense += float(e["amount"])
	GameState.weekly_summary.append({"week": w, "income": income, "expense": expense,
		"net": income - expense, "fixed_cost": fixed_cost()})
	if float(GameState.company["cash"]) < 0.0:
		WeekLog.add("economy", "现金为负：破产风险", GameState.company["cash"])


func available_financing() -> Array:
	return []  # P1 接口，P0 恒为空
