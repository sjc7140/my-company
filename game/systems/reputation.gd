extends RefCounted
## M05 ReputationSystem（T2.6）。所有写入先 clamp 0..100 再写日志。


func _r(k: String) -> Variant:
	return Config.get_value("balance.reputation." + k)


func change(stat: String, delta: float, reason: String) -> void:
	if delta == 0.0:
		return
	var v := clampf(float(GameState.company.get(stat, 0.0)) + delta, 0.0, 100.0)
	GameState.company[stat] = v
	WeekLog.add("reputation", "%s %+.1f（%s）" % [stat, delta, reason], v)


## M05 §1.1 声誉逐项目累加；§1.2 知名度本周合计 min(Σ, 8)。
func on_launch(projects: Array) -> void:
	var fame_sum := 0.0
	for p in projects:
		var l: Dictionary = p["launch"]
		var q := float(l["quality"])
		var before := float(GameState.company["reputation"])
		change("reputation", rep_delta(q, float(l["bug_ratio"]), float(l["match"]), str(l["price_tier"])),
			"%s 上线（品质 %.1f）" % [p["name"], q])
		if _redeem_ok(before, q, float(l["bug_ratio"])):
			change("reputation", float(_r("redeem.delta")), "浪子回头")
			GameState.company["rep_redeem_last_week"] = GameState.week_index
		var aud := float(Config.get_value("project_sizes.%s.audience" % p["size"]))
		fame_sum += fame_gain(q, int(l["first_sales"]), aud)
	change("fame", minf(fame_sum, float(_r("fame.week_cap"))), "本周新作上线")


func rep_delta(q: float, bug_r: float, heat: float, tier: String) -> float:
	var d := 0.0
	for row in _r("launch_table"):
		if q >= float(row["min"]):
			d = float(row["delta"])
			break
	if bug_r > float(_r("bug_ratio_bad")):
		d += float(_r("bug_ratio_delta"))
	if heat < float(_r("match_bad")):
		d += float(_r("match_delta"))
	if tier == "low" and q >= float(_r("low_price_q")):
		d += float(_r("low_price_delta"))
	if tier == "high" and q < float(_r("high_price_q")):
		d += float(_r("high_price_delta"))
	return d


func _redeem_ok(before: float, q: float, bug_r: float) -> bool:
	var c: Dictionary = GameState.company
	return before < float(_r("redeem.rep_below")) and q >= float(_r("redeem.q_min")) \
		and bug_r <= float(_r("redeem.bug_max")) \
		and GameState.week_index - int(c["rep_redeem_last_week"]) >= int(_r("redeem.cooldown"))


func fame_gain(q: float, first: int, audience: float) -> float:
	var f := float(_r("fame.base"))
	if q >= float(_r("fame.q1")):
		f += float(_r("fame.q1_add"))
	if q >= float(_r("fame.q2")):
		f += float(_r("fame.q2_add"))
	if first >= audience:
		f += float(_r("fame.hit_add"))
	return f


## 步骤 9：知名度衰减（M05 §2）与企业风评周期判定（M05 §4）。
func weekly_tick() -> void:
	var c: Dictionary = GameState.company
	var w := GameState.week_index
	var floor_v := float(_r("decay.floor"))
	if w - int(c["last_launch_week"]) >= int(_r("decay.idle_weeks")) and float(c["fame"]) > floor_v:
		var nv := maxf(float(c["fame"]) + float(_r("decay.per_week")), floor_v)
		change("fame", nv - float(c["fame"]), "长期无新作")
	_corp_tick(w)


func _corp_tick(w: int) -> void:
	var emps: Array = GameState.employees
	if not emps.is_empty() and w % int(_r("corp.down_period")) == 0:
		var n := 0
		for e in emps:
			if e["state"] in ["down", "quitting"]:
				n += 1
		if float(n) / emps.size() > float(_r("corp.down_ratio")):
			change("corp_rating", float(_r("corp.down_delta")), "员工普遍低落")
	if not emps.is_empty() and w % int(_r("corp.calm_period")) == 0:
		var s := 0.0
		for e in emps:
			s += float(e["stress"])
		if s / emps.size() < float(_r("corp.calm_stress")):
			change("corp_rating", float(_r("corp.calm_delta")), "团队氛围良好")
	if GameState.week_of_year() == 52 and _year_cash_ok():
		change("corp_rating", float(_r("corp.year_cash_delta")), "全年现金始终为正")


func _year_cash_ok() -> bool:
	var ws: Array = GameState.weekly_summary
	for i in range(maxi(ws.size() - 52, 0), ws.size()):
		if float(ws[i].get("cash", 0.0)) < 0.0:
			return false
	return not ws.is_empty()
