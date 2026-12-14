extends RefCounted
## M07 EffectResolver（T4.2）。统一效果格式 {target, op, value, duration}；
## 可选：base（value × 该统计量）、cond {key, gte} + else_value（条件不满足时用 else_value）。
## ctx 由 EventSystem 提供：reason、emp_ids、project_id、genre。


func _rule(k: String) -> float:
	return float(Config.get_value("events.rules." + k, 0.0))


func apply(effect: Dictionary, ctx: Dictionary) -> void:
	var v := value_of(effect, ctx)
	var t := str(effect.get("target", ""))
	var op := str(effect.get("op", "add"))
	var why := str(ctx.get("reason", "事件"))
	match t:
		"cash":
			_cash(v, why)
		"father_favor":
			var cur := float(GameState.company["father_favor"])
			Systems.reputation.change("father_favor", favor_delta(cur, v, _rule("favor_floor")), why)
		"fame", "reputation", "corp_rating":
			Systems.reputation.change(t, v, why)
		"emp":
			for id in ctx.get("emp_ids", []):
				_emp(op, v, int(id), why)
		"project":
			_project(op, v, int(ctx.get("project_id", -1)), why)
		"heat":
			Systems.market.add_temp(str(ctx.get("genre", "")), v, int(effect.get("duration", 0)), why)
		"rent":
			_rent(v, int(effect.get("duration", 0)), why)
		_:
			push_error("[effect] 未知 target：%s" % t)


func value_of(effect: Dictionary, ctx: Dictionary) -> float:
	var v := float(effect.get("value", 0.0))
	var c: Variant = effect.get("cond")
	if c is Dictionary and stat(str(c.get("key", "")), ctx) < float(c.get("gte", 0.0)):
		v = float(effect.get("else_value", 0.0))
	var b := str(effect.get("base", ""))
	if b != "":
		v *= stat(b, ctx)
	return v


func stat(key: String, _ctx: Dictionary) -> float:
	match key:
		"fixed_cost":
			return float(Systems.economy.fixed_cost())
		"week_sales":
			return week_sales()
		"cash_weeks":
			var fc := float(Systems.economy.fixed_cost())
			return float(GameState.company["cash"]) / fc if fc > 0.0 else 0.0
		"last_quality":
			return last_quality()
	push_error("[effect] 未知统计量：%s" % key)
	return 0.0


## 本周销售实收（步骤 5 已入账）。
func week_sales() -> float:
	var s := 0.0
	for e in GameState.ledger:
		if int(e["week"]) == GameState.week_index and e["type"] == "income" and e["category"] == "sales":
			s += float(e["amount"])
	return s


func last_quality() -> float:
	var best := -1
	var q := 0.0
	for p in GameState.projects:
		var l: Dictionary = p.get("launch", {})
		if not l.is_empty() and int(l.get("week", 0)) > best:
			best = int(l.get("week", 0))
			q = float(l.get("quality", 0.0))
	return q


## M07 §3 现金损失 ≤ min(配置值, 现金×10%)。
static func cap_loss(loss: float, cash: float, ratio: float) -> float:
	return clampf(loss, 0.0, maxf(cash * ratio, 0.0))


## M07 §3 父亲好感最低保留 floor。
static func favor_delta(cur: float, v: float, floor_v: float) -> float:
	if v >= 0.0:
		return v
	return minf(0.0, maxf(v, floor_v - cur))


func _cash(v: float, why: String) -> void:
	if v < 0.0:
		v = -cap_loss(-v, float(GameState.company["cash"]), _rule("cash_loss_ratio"))
	if v == 0.0:
		return
	Systems.economy.add("income" if v > 0.0 else "expense", "event", absf(v), 0, why)


func _emp(op: String, v: float, id: int, why: String) -> void:
	var e: Dictionary = {}
	for x in GameState.employees:
		if int(x["id"]) == id:
			e = x
	if e.is_empty():
		return
	match op:
		"stress_add":
			e["stress"] = clampf(float(e["stress"]) + v, 0.0, 100.0)
		"zero_next", "boost_next":
			var nw := GameState.week_index + 1
			var f: Dictionary = e.get("event_flags", {})
			if int(f.get("week", -1)) != nw:
				f = {"week": nw}
			f["zero" if op == "zero_next" else "boost"] = true
			e["event_flags"] = f
		"salary_mul":
			e["salary"] = float(e["salary"]) * v
		"remove":
			GameState.employees.erase(e)
		_:
			push_error("[effect] 未知员工 op：%s" % op)
			return
	WeekLog.add("event", "%s：%s %s" % [why, e["name"], op], v)


func _project(op: String, v: float, id: int, why: String) -> void:
	var p: Dictionary = Systems.project.find(id)
	if p.is_empty():
		return
	match op:
		"dev_ratio":
			p["dev_done"] = clampf(float(p["dev_done"]) + float(p["dev_need"]) * v, 0.0, float(p["dev_need"]))
		"bug_ratio":
			p["bug_fixed"] = clampf(float(p["bug_fixed"]) - float(p["bug_total"]) * v, 0.0, float(p["bug_total"]))
		"tail_mul":
			p["launch"]["tail_mult"] = float(p["launch"]["tail_mult"]) * v
		_:
			push_error("[effect] 未知项目 op：%s" % op)
			return
	WeekLog.add("event", "%s：%s %s" % [why, p["name"], op], v)


func _timed() -> Array:
	if not GameState.events.has("timed"):
		GameState.events["timed"] = []
	return GameState.events["timed"]


func _rent(v: float, dur: int, why: String) -> void:
	var o: Dictionary = GameState.company["office"]
	var d := float(o["rent"]) * v
	o["rent"] = float(o["rent"]) + d
	_timed().append({"target": "rent", "delta": d, "until": GameState.week_index + dur})
	WeekLog.add("event", "%s：租金 %+.2f 万，持续 %d 周" % [why, d, dur], d)


## 到期恢复（步骤 8 开头调用）。
func expire() -> void:
	var kept: Array = []
	for t in _timed():
		if int(t["until"]) > GameState.week_index:
			kept.append(t)
			continue
		if str(t["target"]) == "rent":
			var o: Dictionary = GameState.company["office"]
			o["rent"] = float(o["rent"]) - float(t["delta"])
			WeekLog.add("event", "事件租金上涨到期，恢复", float(o["rent"]))
	GameState.events["timed"] = kept
