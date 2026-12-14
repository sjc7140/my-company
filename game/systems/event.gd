extends RefCounted
## M07 EventSystem（T4.3–T4.4）。步骤 8 抽取，效果交给 EffectResolver；选择型事件写 pending_choice。


func _r(k: String) -> float:
	return float(Config.get_value("events.rules." + k, 0.0))


func defs() -> Array:
	return Config.get_value("events.list", [])


func find_def(id: String) -> Dictionary:
	for ev in defs():
		if str(ev["id"]) == id:
			return ev
	return {}


func _st() -> Dictionary:
	var s: Dictionary = GameState.events
	if not s.has("cooldown"):
		s["cooldown"] = {}
	if not s.has("history"):
		s["history"] = []
	if not s.has("neg_streak"):
		s["neg_streak"] = 0
	return s


func roll() -> void:
	Systems.effect_resolver.expire()
	if not Rng.chance(_r("chance"), "event_trigger"):
		return
	var streak := int(_st()["neg_streak"])
	var items: Array = []
	for ev in candidates():
		items.append({"ev": ev, "weight": weight_of(ev, streak)})
	var pick: Variant = Rng.weighted_pick(items, "weight", "event_pick")
	if pick is Dictionary:
		fire(pick["ev"])


## M07 §3 连续 ≥2 次负面后，正面/中性事件权重 ×2。
func weight_of(ev: Dictionary, streak: int) -> float:
	var w := float(ev.get("weight", 1.0))
	if streak >= int(_r("streak_n")) and str(ev.get("polarity", "")) != "neg":
		w *= _r("streak_mult")
	return w


## 候选 = 全池 - 冷却 - 本周互斥组 - 新手期 severe - 条件不满足；
## 审核周且已失败 max-1 次时只保留正面事件；审核周不出选择型事件（避免与奖励选择冲突）。
func candidates() -> Array:
	var w := GameState.week_index
	var cd: Dictionary = _st()["cooldown"]
	var groups := _fired_groups(w)
	var audit_week: bool = GameState.week_of_year() == 52 and TimeController.is_audit_week(w)
	var protect := audit_week and int(GameState.company["audit_fails"]) >= int(Config.get_value("father.max_fails", 3)) - 1
	var out: Array = []
	for ev in defs():
		var id := str(ev["id"])
		if cd.has(id) and w - int(cd[id]) < int(_r("cooldown")):
			continue
		var g := str(ev.get("group", ""))
		if g != "" and g in groups:
			continue
		if w <= int(_r("newbie_weeks")) and str(ev.get("severity", "")) == "severe":
			continue
		if protect and str(ev.get("polarity", "")) != "pos":
			continue
		if audit_week and ev.has("choice"):
			continue
		if cond_ok(ev.get("cond", {})):
			out.append(ev)
	return out


func _fired_groups(w: int) -> Array:
	var out: Array = []
	for h in _st()["history"]:
		if int(h.get("week", -1)) == w and str(h.get("group", "")) != "":
			out.append(str(h["group"]))
	return out


func cond_ok(c: Dictionary) -> bool:
	var co: Dictionary = GameState.company
	if c.has("phase") and projects_in(str(c["phase"])).is_empty():
		return false
	if c.has("has_launched") and not has_launched():
		return false
	if c.has("min_fame") and float(co["fame"]) < float(c["min_fame"]):
		return false
	if c.has("min_emps") and GameState.employees.size() < int(c["min_emps"]):
		return false
	if c.has("min_week") and GameState.week_index < int(c["min_week"]):
		return false
	if c.has("rarity") and emps_of(c["rarity"]).is_empty():
		return false
	return true


func projects_in(phase: String) -> Array:
	return GameState.projects.filter(func(p): return str(p["phase"]) == phase)


func has_launched() -> bool:
	for p in GameState.projects:
		if not (p.get("launch", {}) as Dictionary).is_empty():
			return true
	return false


func emps_of(rarities: Array) -> Array:
	return GameState.employees.filter(func(e): return str(e["rarity"]) in rarities)


func _pick(arr: Array, n: int, tag: String) -> Array:
	var pool := arr.duplicate()
	var out: Array = []
	while out.size() < n and not pool.is_empty():
		var i := Rng.randi_range(0, pool.size() - 1, tag)
		out.append(pool[i])
		pool.remove_at(i)
	return out


func build_ctx(ev: Dictionary) -> Dictionary:
	var ctx := {"reason": "事件 %s %s" % [ev["id"], ev["name"]], "event_id": str(ev["id"])}
	var c: Dictionary = ev.get("cond", {})
	if c.has("phase"):
		var ps := _pick(projects_in(str(c["phase"])), 1, "event_project")
		if not ps.is_empty():
			ctx["project_id"] = int(ps[0]["id"])
	var n := int(ev.get("pick_emps", 0))
	if n > 0:
		var pool: Array = emps_of(c["rarity"]) if c.has("rarity") else GameState.employees
		ctx["emp_ids"] = _pick(pool, n, "event_emp").map(func(e): return int(e["id"]))
	if bool(ev.get("pick_genre", false)):
		var gs := _pick(Config.get_value("genres.list", []), 1, "event_genre")
		ctx["genre"] = str(gs[0]) if not gs.is_empty() else ""
	return ctx


func fire(ev: Dictionary) -> void:
	var s := _st()
	var w := GameState.week_index
	var id := str(ev["id"])
	var ctx := build_ctx(ev)
	s["cooldown"][id] = w
	s["history"].append({"week": w, "id": id, "group": str(ev.get("group", "")), "polarity": str(ev["polarity"])})
	s["neg_streak"] = (int(s["neg_streak"]) + 1) if str(ev["polarity"]) == "neg" else 0
	WeekLog.add("event", "随机事件 %s：%s" % [id, ev["name"]], id)
	if ev.has("choice"):
		var ids: Array = ctx.get("emp_ids", [])
		GameState.pending_choice = {"type": "event", "event_id": id,
			"emp_id": int(ids[0]) if not ids.is_empty() else -1,
			"options": (ev["choice"] as Dictionary).keys()}
		return
	for eff in ev.get("effects", []):
		Systems.effect_resolver.apply(eff, ctx)


func cmd_resolve_choice(option: String) -> Dictionary:
	var pc: Variant = GameState.pending_choice
	if not (pc is Dictionary and pc.get("type", "") == "event"):
		return {"ok": false, "reason": "当前没有待处理的事件选择"}
	var ev := find_def(str(pc["event_id"]))
	var opts: Dictionary = ev.get("choice", {})
	if not opts.has(option):
		return {"ok": false, "reason": "未知选项：%s" % option}
	var ctx := {"reason": "事件 %s %s（%s）" % [ev["id"], ev["name"], option], "emp_ids": [int(pc["emp_id"])]}
	for eff in opts[option]:
		Systems.effect_resolver.apply(eff, ctx)
	GameState.pending_choice = null
	WeekLog.add("event", "事件选择：%s %s" % [ev["id"], option], option)
	return {"ok": true, "reason": ""}
