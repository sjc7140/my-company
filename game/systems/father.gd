extends RefCounted
## M06 FatherSystem（T3.1–T3.3）。审核公式公开、无随机。

const REWARDS := ["cash", "talent", "boost"]


func _f(k: String) -> Variant:
	return Config.get_value("father." + k)


func _c(k: String) -> float:
	return float(GameState.company.get(k, 0.0))


## M06 §2 审核总分及分项；weak = 与满分差距最大的两项。
func preview_score() -> Dictionary:
	var sc: Dictionary = _f("score")
	var eco: RefCounted = Systems.economy
	var F := maxf(float(eco.fixed_cost()), 1.0)
	var reserve := clampf(_c("cash") / F / float(sc["reserve_weeks"]), 0.0, 1.0)
	var avg := float(eco.avg_net_flow(int(sc["flow_weeks"])))
	var flow := clampf((avg + float(sc["flow_offset"]) * F) / maxf(float(sc["flow_span"]) * F, 1.0), 0.0, 1.0)
	var health := float(sc["health_reserve_w"]) * reserve + float(sc["health_flow_w"]) * flow
	var target := year_target(GameState.year())
	var growth := clampf(float(eco.income_sum(int(sc["income_weeks"]))) / target, 0.0, 1.0)
	var norm := {"health": health, "growth": growth, "fame": _c("fame") / 100.0,
		"reputation": _c("reputation") / 100.0, "corp_rating": _c("corp_rating") / 100.0}
	var w: Dictionary = sc["weights"]
	var total := 0.0
	var gaps: Array = []
	for k in norm:
		total += float(w[k]) * float(norm[k])
		gaps.append({"key": k, "gap": float(w[k]) * (1.0 - float(norm[k]))})
	gaps.sort_custom(func(a, b): return float(a["gap"]) > float(b["gap"]))
	var weak: Array = []
	for i in mini(int(sc["weak_count"]), gaps.size()):
		weak.append(gaps[i]["key"])
	norm.merge({"reserve": reserve, "flow": flow, "target": target, "fixed_cost": F})
	return {"total": total, "parts": norm, "weak": weak}


## M06 §2 年度目标 = 100 × 1.55^(年份-1)
func year_target(year: int) -> float:
	var sc: Dictionary = _f("score")
	return float(sc["target_base"]) * pow(float(sc["target_growth"]), year - 1)


func audit() -> void:
	var s := preview_score()
	var passed := float(s["total"]) >= float(_f("pass_score"))
	GameState.audits.append({"week": GameState.week_index, "year": GameState.year(),
		"total": s["total"], "parts": s["parts"], "weak": s["weak"], "passed": passed})
	WeekLog.add("audit", "父亲审核 %.1f 分：%s" % [s["total"], "通过" if passed else "未通过"], s["total"],
		"60×现金健康 + 15×成长 + 10×知名度 + 10×声誉 + 5×风评")
	if passed:
		Systems.reputation.change("father_favor", float(_f("favor_pass")), "审核通过")
		GameState.pending_choice = {"type": "reward", "options": REWARDS.duplicate()}
	else:
		Systems.reputation.change("father_favor", float(_f("favor_fail")), "审核失败")
		GameState.company["audit_fails"] = int(GameState.company["audit_fails"]) + 1


## M06 §4 奖励三选一。
func cmd_choose_reward(id: String) -> Dictionary:
	var pc: Variant = GameState.pending_choice
	if not (pc is Dictionary and pc.get("type", "") == "reward"):
		return {"ok": false, "reason": "当前没有待选择的奖励"}
	if not (id in REWARDS):
		return {"ok": false, "reason": "未知奖励：%s" % id}
	var r: Dictionary = _f("rewards." + id)
	match id:
		"cash":
			Systems.economy.add("income", "father_aid", float(r["amount"]), 0, "审核奖励")
		"talent":
			GameState.candidates.append(_talent(r))
		"boost":
			GameState.company["buffs"].append({"id": "boost", "effect": "output", "value": float(r["mult"]),
				"until_week": GameState.week_index + int(r["weeks"])})
	GameState.pending_choice = null
	WeekLog.add("audit", "选择审核奖励：%s" % id, id)
	return {"ok": true, "reason": ""}


func _talent(r: Dictionary) -> Dictionary:
	var emp: RefCounted = Systems.employee
	var ab := Rng.randi_range(int(r["ability_min"]), int(r["ability_max"]), "talent_ability")
	var c: Dictionary = emp.create_employee(emp._roll_role(), str(r["rarity"]), ab)
	c["traits"] = c["traits"].filter(func(t): return Systems.trait_resolver.get_trait(str(t)).get("polarity", "") != "neg")
	c["shown_ability"] = ab
	c["source"] = "father"
	c["will"] = float(r["will"])
	c["expire_week"] = GameState.week_index + int(r["keep_weeks"])
	return c


## M06 §6 失败检查（按顺序）。
func check_lose() -> void:
	var reason := ""
	if _c("cash") < 0.0 and Systems.economy.available_financing().is_empty():
		reason = "bankrupt"
	elif int(GameState.company["audit_fails"]) >= int(_f("max_fails")):
		reason = "audit_fail"
	elif _c("father_favor") <= 0.0:
		reason = "father_zero"
	if reason != "":
		GameState.phase = "lost"
		GameState.lose_reason = reason
		GameState.pending_choice = null
		WeekLog.add("result", "游戏失败：%s" % reason, reason)


## M06 §7 通关结算评价与 ending_tag。
func final_result() -> Dictionary:
	var f: Dictionary = _f("final")
	var passed := GameState.audits.filter(func(a): return a.get("passed", false)).size()
	var n_audit: int = (_f("audit_weeks") as Array).size()
	var n_award := GameState.awards.size()
	var score := float(f["w_cash"]) * clampf(_c("cash") / float(f["cash_ref"]), 0.0, 1.0) \
		+ float(f["w_rep"]) * _c("reputation") / 100.0 + float(f["w_fame"]) * _c("fame") / 100.0 \
		+ float(f["w_audit"]) * passed / maxf(n_audit, 1.0) \
		+ float(f["w_award"]) * mini(n_award, int(f["award_cap"])) / float(f["award_cap"]) \
		+ float(f["w_favor"]) * _c("father_favor") / 100.0
	var grade := "D"
	for g in f["grades"]:
		if score >= float(g["min"]):
			grade = str(g["grade"])
			break
	var com := _c("cash") >= float(f["commercial_cash"])
	var qual := _c("reputation") >= float(f["quality_rep"]) and n_award >= int(f["quality_awards"])
	var tag := "both" if com and qual else ("commercial" if com else ("quality" if qual else "none"))
	return {"score": score, "grade": grade, "ending_tag": tag, "audits_passed": passed, "awards": n_award}
