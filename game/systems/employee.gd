extends RefCounted
## M03 EmployeeSystem（T1.2–T1.5）。数值全部来自 Config，随机全部走 Rng。


func _bf(k: String) -> float:
	return float(Config.get_value("balance." + k, 0.0))


func _bi(k: String) -> int:
	return int(Config.get_value("balance." + k, 0))


func _tr() -> RefCounted:
	return Systems.trait_resolver


func _c(k: String) -> float:
	return float(GameState.company.get(k, 0.0))


func _ok(extra: Dictionary = {}) -> Dictionary:
	var r := {"ok": true, "reason": ""}
	r.merge(extra)
	return r


func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


func _find(arr: Array, id: int) -> Dictionary:
	for x in arr:
		if int(x.get("id", -1)) == id:
			return x
	return {}


# ================= 生成（M03 §1 §2 §8） =================
func create_employee(role: String, rarity: String, ability: int = -1) -> Dictionary:
	return _build(role, rarity, ability, true)


## M03 §2：初始员工稀有度按能力取（≥阈值蓝，否则白），无负面特质，开局即可产出。
func create_initial(role: String, ability: int) -> Dictionary:
	var rarity := "blue" if ability >= int(Config.get_value("initial.staff.blue_threshold")) else "white"
	var emp := _build(role, rarity, ability, false)
	emp["familiar_weeks"] = _bi("output.familiar_weeks")
	emp["hire_week"] = 0
	return emp


func _build(role: String, rarity: String, ability: int, allow_neg: bool) -> Dictionary:
	var r: Dictionary = Config.get_value("rarity." + rarity, {})
	var lo := int(r.get("ability_min", 1))
	var hi := int(r.get("ability_max", 100))
	if ability < 0:
		ability = Rng.randi_range(lo, hi, "emp_ability")
	ability = clampi(ability, 1, 100)
	var id: int = GameState.new_id()
	var emp := {
		"id": id, "name": _pick_name(role, id), "role": role, "rarity": rarity,
		"ability": ability, "shown_ability": ability, "salary": 0.0,
		"stress": 0.0, "state": state_for(0.0), "familiar_weeks": 0,
		"traits": _roll_traits(r, allow_neg),
		"assignment": null, "outsourcing": false, "hire_week": GameState.week_index,
		"director_genres": [],
	}
	var base := salary_formula(float(r.get("base_salary", 0.0)), lo, hi, ability,
		float(Config.get_value("rarity.salary_k0")), float(Config.get_value("rarity.salary_k1")))
	emp["salary"] = float(_tr().resolve(emp, "salary", base))
	emp["shown_ability"] = clampi(int(_tr().resolve(emp, "shown_ability", float(ability))), 1, 100)
	if role == "director":
		emp["director_genres"] = _pick_director_genres(ability)
	return emp


## M03 §2 周薪 = 基础周薪 × (k0 + k1 × (能力-下限)/(上限-下限))
static func salary_formula(base: float, lo: int, hi: int, ability: int, k0: float, k1: float) -> float:
	var span := maxf(float(hi - lo), 1.0)
	return base * (k0 + k1 * clampf(float(ability - lo) / span, 0.0, 1.0))


func _pick_name(role: String, id: int) -> String:
	var pool: Array = []
	for t in Config.get_value("candidates.templates", []):
		if t.get("role", "") == role:
			pool.append(str(t["name"]))
	if pool.is_empty():
		return "员工%d" % id
	return str(pool[Rng.randi_range(0, pool.size() - 1, "emp_name")])


func _roll_traits(r: Dictionary, allow_neg: bool) -> Array:
	var out: Array = []
	var pr: Array = r.get("pos_traits", [0, 0])
	_pick_into(out, _tr().ids("pos"), Rng.randi_range(int(pr[0]), int(pr[1]), "trait_pos_n"))
	if allow_neg:
		var nr: Array = r.get("neg_traits", [0, 0])
		var n := Rng.randi_range(int(nr[0]), int(nr[1]), "trait_neg_n")
		_pick_into(out, _tr().ids("neg", r.get("neg_severity", [])), n)
	return out


func _pick_into(out: Array, pool: Array, n: int) -> void:
	var p := pool.duplicate()
	for x in out:
		p.erase(x)
	for i in n:
		if p.is_empty():
			return
		var j := Rng.randi_range(0, p.size() - 1, "trait_pick")
		out.append(p[j])
		p.remove_at(j)


## M04 §3 总监擅长类型数按能力档位。
func _pick_director_genres(ability: int) -> Array:
	var count := 0
	for tier in Config.get_value("balance.project.director_genres", []):
		if ability >= int(tier["min_ability"]):
			count = int(tier["count"])
	var pool: Array = (Config.get_value("genres.list") as Array).duplicate()
	var out: Array = []
	_pick_into(out, pool, count)
	return out


# ================= 产出（M03 §3） =================
func weekly_output(emp: Dictionary, kind: String) -> float:
	if not _can_produce(emp):
		return 0.0
	var f: Dictionary = emp.get("week_flags", {})
	if int(f.get("week", -1)) == GameState.week_index and (f.get("zero", false) or f.get("absent", false)):
		return 0.0
	var ef: Dictionary = emp.get("event_flags", {})
	if int(ef.get("week", -1)) == GameState.week_index and ef.get("zero", false):
		return 0.0  # M07 E04 员工生病
	return float(emp["ability"]) * _bf("output.%s_rate" % kind) * personal_mult(emp, kind)


## 个人倍率 = 状态效率 × 特质倍率 × buff × 加班 × 灵感
func personal_mult(emp: Dictionary, kind: String) -> float:
	var eff := float(_tr().resolve(emp, "state_eff", _bf("state_eff." + str(emp["state"]))))
	var m := eff * float(_tr().resolve(emp, "output", 1.0)) * float(_tr().resolve(emp, kind + "_output", 1.0))
	if kind in ["dev", "art"]:
		for b in GameState.company["buffs"]:
			if b.get("effect", "") == "output":
				m *= float(b.get("value", 1.0))
	if is_overtime(emp):
		m *= float(_tr().resolve(emp, "overtime_mult", _bf("output.overtime_mult")))
	var f: Dictionary = emp.get("week_flags", {})
	if int(f.get("week", -1)) == GameState.week_index and f.get("boost", false):
		m *= _bf("output.inspire_mult")
	var ef: Dictionary = emp.get("event_flags", {})
	if int(ef.get("week", -1)) == GameState.week_index and ef.get("boost", false):
		m *= _bf("output.inspire_mult")  # M07 E05 灵感爆发
	return m


## familiar_weeks < 2 → 0；P08 导师：同项目熟悉期员工第 2 周即产出。
func _can_produce(emp: Dictionary) -> bool:
	var fam := _bi("output.familiar_weeks")
	var fw := int(emp.get("familiar_weeks", 0))
	if fw >= fam:
		return true
	return fw >= fam - 1 and _has_mentor(emp)


func _has_mentor(emp: Dictionary) -> bool:
	var a: Variant = emp.get("assignment")
	if not (a is Dictionary):
		return false
	for o in GameState.employees:
		var oa: Variant = o.get("assignment")
		if o["id"] != emp["id"] and oa is Dictionary and int(oa["project_id"]) == int(a["project_id"]):
			if _tr().has_stat(o, "mentor"):
				return true
	return false


func is_overtime(emp: Dictionary) -> bool:
	var a: Variant = emp.get("assignment")
	if not (a is Dictionary):
		return false
	var p := _find(GameState.projects, int(a.get("project_id", -1)))
	return bool(p.get("overtime", false))


# ================= 压力、状态、离职（M03 §6，步骤 2） =================
func update_status() -> void:
	var hr := hr_total()
	var leaving: Array = []
	for e in GameState.employees:
		_roll_week_flags(e)
		e["stress"] = clampf(float(e["stress"]) + stress_delta(e), 0.0, 100.0)
		_update_state(e, hr)
		if float(e["stress"]) >= 100.0:
			var p := quit_prob(hr) * float(_tr().resolve(e, "quit_mult", 1.0))
			if Rng.chance(p, "quit_%d" % int(e["id"])):
				leaving.append(e)
	for e in leaving:
		_remove(e, "离职")
		Systems.reputation.change("corp_rating", _bf("quit.corp_rating"), "员工离职")


func _roll_week_flags(e: Dictionary) -> void:
	e["week_flags"] = {
		"week": GameState.week_index,
		"zero": Rng.chance(float(_tr().resolve(e, "zero_chance", 0.0)), "slack"),
		"absent": Rng.chance(float(_tr().resolve(e, "absent_chance", 0.0)), "absent"),
		"boost": Rng.chance(float(_tr().resolve(e, "boost_chance", 0.0)), "inspire"),
	}


## 本周压力变化 = 基础(+3 忙 / -4 闲) + 加班 + 外包，增长部分 × 特质修正，再加固定项与刺头。
func stress_delta(e: Dictionary) -> float:
	var ot := is_overtime(e)
	var outs := bool(e.get("outsourcing", false))
	var busy: bool = e.get("assignment") != null or outs
	var d := _bf("stress.working") if busy else _bf("stress.idle")
	if ot:
		d += _bf("stress.overtime")
	if outs:
		d += _bf("stress.outsource")
	if d > 0.0:
		d = float(_tr().resolve(e, "stress_gain", d))
	d = float(_tr().resolve(e, "stress_flat", d, {"overtime": ot}))
	return d + _team_stress(e)


func _team_stress(e: Dictionary) -> float:
	var a: Variant = e.get("assignment")
	if not (a is Dictionary):
		return 0.0
	var s := 0.0
	for o in GameState.employees:
		var oa: Variant = o.get("assignment")
		if o["id"] != e["id"] and oa is Dictionary and int(oa["project_id"]) == int(a["project_id"]):
			s += float(_tr().resolve(o, "team_stress", 0.0))
	return s


func state_for(stress: float) -> String:
	var th: Dictionary = Config.get_value("balance.stress.state_thresholds", {})
	if stress >= float(th.get("quitting", 90)):
		return "quitting"
	if stress >= float(th.get("down", 70)):
		return "down"
	if stress >= float(th.get("normal", 40)):
		return "normal"
	return "happy"


func _update_state(e: Dictionary, hr: int) -> void:
	var prev := str(e.get("state", ""))
	e["state"] = state_for(float(e["stress"]))
	if e["state"] == "quitting" and prev != "quitting":
		_on_breakdown(e, hr)


## 首次进入 ≥90：化压力为动力，否则 20% 获得负面特质。
func _on_breakdown(e: Dictionary, hr: int) -> void:
	var p := minf(_bf("stress.motivate_base") + hr / _bf("stress.motivate_hr_div"), _bf("stress.motivate_max"))
	if Rng.chance(p, "motivate"):
		e["stress"] = _bf("stress.motivate_reset")
		e["state"] = state_for(float(e["stress"]))
		_add_trait(e, "pos")
	elif Rng.chance(_bf("stress.neg_trait_chance"), "breakdown_neg"):
		_add_trait(e, "neg")


func _add_trait(e: Dictionary, polarity: String) -> void:
	var before: int = e["traits"].size()
	_pick_into(e["traits"], _tr().ids(polarity), 1)
	if e["traits"].size() > before:
		WeekLog.add("employee", "%s 获得特质 %s" % [e["name"], e["traits"][before]], e["id"])


func quit_prob(hr: int) -> float:
	return maxf(_bf("stress.quit_base") - hr / _bf("stress.quit_hr_div"), _bf("stress.quit_min"))


func _remove(e: Dictionary, reason: String) -> void:
	GameState.employees.erase(e)
	WeekLog.add("employee", "%s %s" % [e["name"], reason], e["id"])


## 步骤 9：熟悉期计数（产出之后加，保证入职当周与第二周产出 0）。
func advance_week() -> void:
	for e in GameState.employees:
		e["familiar_weeks"] = int(e["familiar_weeks"]) + 1


# ================= 外包（M03 §5，步骤 3） =================
func outsource_income() -> void:
	for e in GameState.employees:
		if bool(e.get("outsourcing", false)) and _can_outsource(e):
			Systems.economy.add("income", "outsource", outsource_value(e), int(e["id"]), str(e["name"]))


func forecast_outsource() -> float:
	var s := 0.0
	for e in GameState.employees:
		if bool(e.get("outsourcing", false)) and _can_outsource(e):
			s += outsource_value(e)
	return s


func outsource_value(e: Dictionary) -> float:
	return float(e["ability"]) * _bf("outsource.rate")


func _can_outsource(e: Dictionary) -> bool:
	return int(e.get("familiar_weeks", 0)) >= _bi("output.familiar_weeks")


# ================= 招聘（M03 §4，步骤 9） =================
func refresh_candidates() -> void:
	var w := GameState.week_index
	var kept: Array = []
	for c in GameState.candidates:
		if c.get("source", "") != "site" and int(c.get("expire_week", 0)) > w:
			kept.append(c)
	GameState.candidates = kept
	for i in applicant_count():
		GameState.candidates.append(_make_candidate("apply"))
	_gen_site()
	GameState.recruit["refresh_used"] = 0


func _gen_site() -> void:
	GameState.candidates = GameState.candidates.filter(func(c): return c.get("source", "") != "site")
	for i in _bi("recruit.site_count"):
		GameState.candidates.append(_make_candidate("site"))


## 人数 = clamp(1 + floor(知名度/25) + floor(企业风评/40) + 社交达人, 1, 6)
func applicant_count() -> int:
	var n := _bi("recruit.apply_base") + floori(_c("fame") / _bf("recruit.apply_fame_div")) \
		+ floori(_c("corp_rating") / _bf("recruit.apply_corp_div"))
	for e in GameState.employees:
		n += int(_tr().resolve(e, "apply_bonus", 0.0))
	return clampi(n, _bi("recruit.apply_min"), _bi("recruit.apply_max"))


func _make_candidate(source: String) -> Dictionary:
	var c := create_employee(_roll_role(), _roll_rarity())
	var err := maxf(_bf("recruit.error_min"), _bf("recruit.error_base") - hr_total() / _bf("recruit.error_hr_div"))
	c["shown_ability"] = clampi(int(c["shown_ability"]) + Rng.randi_range(-int(err), int(err), "shown_err"), 1, 100)
	c["source"] = source
	c["will"] = willingness(source)
	c["expire_week"] = GameState.week_index + _bi("recruit.candidate_keep_weeks")
	return c


## M03 §4.5 意愿 = 基础 + (风评-50)×0.4 + (知名度-10)×0.2，clamp 5..95
func willingness(source: String) -> float:
	var base := _bf("recruit.will_apply") if source == "apply" else _bf("recruit.will_site")
	var v := base + (_c("corp_rating") - _bf("recruit.will_corp_ref")) * _bf("recruit.will_corp_k") \
		+ (_c("fame") - _bf("recruit.will_fame_ref")) * _bf("recruit.will_fame_k")
	return clampf(v, _bf("recruit.will_min"), _bf("recruit.will_max"))


## M03 §4.3 稀有度概率（品质偏移 q）。
func _roll_rarity() -> String:
	var qs: Dictionary = Config.get_value("rarity.quality_shift", {})
	var ref := float(qs.get("ref", 50.0))
	var q := (_c("corp_rating") - ref) / float(qs["corp_div"]) + (_c("reputation") - ref) / float(qs["rep_div"]) \
		+ hr_total() / float(qs["hr_div"])
	q = clampf(q, float(qs["min"]), float(qs["max"]))
	var k := float(qs["mult"])
	var p := float(Config.get_value("rarity.purple.prob")) + q * k
	var b := float(Config.get_value("rarity.blue.prob")) + q * k
	var o := float(Config.get_value("rarity.orange.prob"))
	var w := {"white": maxf(1.0 - p - b - o, 0.0), "blue": b, "purple": p, "orange": o}
	return str(Rng.weighted_pick(w, "weight", "rarity"))


## 职业均匀，现有人数为 0 的职业权重 ×2。
func _roll_role() -> String:
	var w := {}
	for r in Config.get_value("balance.recruit.roles", []):
		w[r] = _bf("recruit.empty_role_weight") if _role_count(str(r)) == 0 else 1.0
	return str(Rng.weighted_pick(w, "weight", "role"))


func _role_count(role: String) -> int:
	var n := 0
	for e in GameState.employees:
		if e["role"] == role:
			n += 1
	return n


func hr_total() -> int:
	return _role_total("hr")


func market_total() -> int:
	return _role_total("market")


func _role_total(role: String) -> int:
	var s := 0
	for e in GameState.employees:
		if e["role"] == role:
			s += int(e["ability"])
	return s


# ================= 命令 =================
## M03 §4.5 录用：工位、现金校验；成功率 = 意愿%；同一候选人只能尝试一次。
func cmd_hire(cand_id: int, raise: bool) -> Dictionary:
	var c := _find(GameState.candidates, cand_id)
	if c.is_empty():
		return _fail("候选人不存在或已过期")
	if not bool(c.get("recruitable", true)):
		return _fail("该候选人不可招聘")
	var seats := int(GameState.company["office"]["seats"])
	if GameState.employees.size() >= seats:
		return _fail("工位已满（%d/%d）" % [GameState.employees.size(), seats])
	var salary := float(c["salary"]) * ((1.0 + _bf("recruit.raise_salary")) if raise else 1.0)
	var need := salary * _bf("recruit.min_cash_weeks")
	if _c("cash") < need:
		return _fail("现金不足：至少需要 %.2f 万" % need)
	var will := minf(float(c["will"]) + (_bf("recruit.raise_will") if raise else 0.0), 100.0)
	GameState.candidates.erase(c)
	if not Rng.chance(will / 100.0, "hire_%d" % cand_id):
		WeekLog.add("recruit", "%s 拒绝了 offer" % c["name"], will, "成功率 = 意愿%")
		return _fail("%s 拒绝了 offer（成功率 %.0f%%）" % [c["name"], will])
	for k in ["source", "will", "expire_week"]:
		c.erase(k)
	c["salary"] = salary
	c["familiar_weeks"] = 0
	c["hire_week"] = GameState.week_index
	GameState.employees.append(c)
	WeekLog.add("recruit", "%s 入职，周薪 %.2f 万" % [c["name"], salary], cand_id)
	GameState.tutorial_trigger.emit("familiar")
	return _ok({"emp_id": cand_id})


## M03 §7 解雇：立即扣 2 周工资，风评 -1，全员压力 +2。
func cmd_fire(emp_id: int) -> Dictionary:
	var e := _find(GameState.employees, emp_id)
	if e.is_empty():
		return _fail("员工不存在")
	var cost := float(e["salary"]) * _bf("fire.severance_weeks")
	if _c("cash") < cost:
		return _fail("现金不足以支付遣散费 %.2f 万" % cost)
	Systems.economy.add("expense", "severance", cost, emp_id, str(e["name"]))
	_remove(e, "被解雇")
	Systems.reputation.change("corp_rating", _bf("fire.corp_rating"), "解雇员工")
	for o in GameState.employees:
		o["stress"] = clampf(float(o["stress"]) + _bf("fire.team_stress"), 0.0, 100.0)
	return _ok()


func cmd_set_outsource(emp_id: int, on: bool) -> Dictionary:
	var e := _find(GameState.employees, emp_id)
	if e.is_empty():
		return _fail("员工不存在")
	if on:
		if e.get("assignment") != null:
			return _fail("已分配项目的员工不能外包")
		if not _can_outsource(e):
			return _fail("熟悉期内不可外包")
	e["outsourcing"] = on
	return _ok()


## M03 §5 外包专家：雇佣即扣款，当周进入项目，不占工位，结算后移除（week_actions 重置）。
func cmd_hire_expert(role: String, tier: String, project_id: int) -> Dictionary:
	var cfg: Dictionary = Config.get_value("balance.expert", {})
	if not (role in cfg.get("roles", [])):
		return _fail("外包专家只限开发/美术/测试")
	var tiers: Dictionary = cfg.get("tiers", {})
	if not tiers.has(tier):
		return _fail("未知专家档位：%s" % tier)
	var p := _find(GameState.projects, project_id)
	if p.is_empty() or not (str(p.get("phase", "")) in cfg.get("phases", [])):
		return _fail("项目不存在或不在开发/测试阶段")
	var cost := float(tiers[tier]["cost"])
	if _c("cash") < cost:
		return _fail("现金不足：需要 %.2f 万" % cost)
	Systems.economy.add("expense", "expert", cost, project_id, "%s/%s" % [role, tier])
	GameState.week_actions["experts"].append({"role": role, "tier": tier,
		"ability": int(tiers[tier]["ability"]), "project_id": project_id})
	return _ok()


## M03 §4.2 手动刷新：2/4/8 万，第 4 次起封顶，下周重置。
func cmd_refresh_site() -> Dictionary:
	var costs: Array = Config.get_value("balance.recruit.refresh_costs", [])
	if costs.is_empty():
		return _fail("刷新费用未配置")
	var used := int(GameState.recruit.get("refresh_used", 0))
	var cost := float(costs[mini(used, costs.size() - 1)])
	if _c("cash") < cost:
		return _fail("现金不足：刷新需要 %.2f 万" % cost)
	Systems.economy.add("expense", "recruit", cost, 0, "招聘网站刷新")
	_gen_site()
	GameState.recruit["refresh_used"] = used + 1
	return _ok({"cost": cost})
