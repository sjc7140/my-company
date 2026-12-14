extends RefCounted
## M08 AwardSystem（T3.4）。每年第 52 周步骤 10，在审核之前。


func _a(k: String) -> Variant:
	return Config.get_value("father.award." + k)


func run() -> void:
	var year := GameState.year()
	var c: Dictionary = GameState.company
	var miss: Array = []
	if float(c["fame"]) < float(_a("fame_min")):
		miss.append("知名度未达 %d" % int(_a("fame_min")))
	if float(c["reputation"]) < float(_a("rep_min")):
		miss.append("玩家声誉未达 %d" % int(_a("rep_min")))
	var nominees := nominees_of(year)
	if nominees.is_empty():
		miss.append("本年没有品质 ≥%d 的上线作品" % int(_a("q_min")))
	if not miss.is_empty():
		WeekLog.add("award", "第 %d 年无缘大奖：%s" % [year, "；".join(miss)], year)
		return
	var won := pick_winners(nominees, rival_score(year))
	for w in won:
		_grant(w["project"], str(w["award"]), year)
	if won.is_empty():
		WeekLog.add("award", "第 %d 年入围但未获奖" % year, year)


## 当年上线、品质 ≥75 的项目。
func nominees_of(year: int) -> Array:
	var out: Array = []
	var first := (year - 1) * 52 + 1
	for p in GameState.projects:
		var l: Dictionary = p.get("launch", {})
		if l.is_empty():
			continue
		var w := int(l["week"])
		if w >= first and w < first + 52 and float(l["quality"]) >= float(_a("q_min")):
			out.append(p)
	return out


## M08 §2：年度精品（≥85，同分取首周销量高者）→ 年度独立作品（S 且 ≥80，排除精品）。每项目 1 奖，每年最多 2 奖。
func pick_winners(nominees: Array, rival: float) -> Array:
	var pool := nominees.duplicate()
	pool.sort_custom(func(a, b):
		var qa := float(a["launch"]["quality"])
		var qb := float(b["launch"]["quality"])
		return qa > qb if qa != qb else int(a["launch"]["first_sales"]) > int(b["launch"]["first_sales"]))
	var won: Array = []
	var used := {}
	for p in pool:
		var q := float(p["launch"]["quality"])
		if q >= float(_a("best_q")) and q > rival:
			won.append({"project": p, "award": "best"})
			used[p["id"]] = true
		break
	for p in pool:
		if won.size() >= int(_a("max_per_year")):
			break
		var q := float(p["launch"]["quality"])
		if not used.has(p["id"]) and str(p["size"]) == str(_a("indie_size")) and q >= float(_a("indie_q")) and q > rival:
			won.append({"project": p, "award": "indie"})
			break
	return won


func _grant(p: Dictionary, award: String, year: int) -> void:
	var rep: RefCounted = Systems.reputation
	var label := "年度精品" if award == "best" else "年度独立作品"
	rep.change("fame", float(_a("fame_add")), "获得%s" % label)
	rep.change("reputation", float(_a("rep_add")), "获得%s" % label)
	rep.change("father_favor", float(_a("favor_add")), "获得%s" % label)
	if str(p["phase"]) == "live":
		p["launch"]["tail_mult"] = float(p["launch"]["tail_mult"]) * float(_a("tail_mult"))
	p["award"] = award
	GameState.awards.append({"year": year, "award": award, "project_id": p["id"], "name": p["name"],
		"quality": p["launch"]["quality"]})
	WeekLog.add("award", "%s 获得%s" % [p["name"], label], year)


func rival_score(_year: int) -> float:
	return 0.0  # P0 返回 0
