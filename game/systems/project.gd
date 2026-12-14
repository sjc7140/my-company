extends RefCounted
## M04 ProjectSystem（T2.1–T2.5）。数值来自 Config，随机走 Rng。

const UNLAUNCHED := ["prep", "dev", "test", "ready"]
const WORK_KINDS := ["dev", "art", "qa"]


func _ps(k: String) -> Variant:
	return Config.get_value("project_sizes." + k)


func _s(k: String) -> float:
	return float(Config.get_value("balance.sales." + k, 0.0))


func _fail(r: String) -> Dictionary:
	return {"ok": false, "reason": r}


func _ok(extra: Dictionary = {}) -> Dictionary:
	var r := {"ok": true, "reason": ""}
	r.merge(extra)
	return r


func _find(arr: Array, id: int) -> Dictionary:
	for x in arr:
		if int(x.get("id", -1)) == id:
			return x
	return {}


func find(id: int) -> Dictionary:
	return _find(GameState.projects, id)


# ================= 立项（M04 §3） =================
func cmd_create(proj_name: String, genre: String, size: String, director_id: int) -> Dictionary:
	var sz: Dictionary = Config.get_value("project_sizes." + size, {})
	if proj_name.strip_edges() == "":
		return _fail("项目名称不能为空")
	if not sz.has("dev_need"):
		return _fail("未知体量：%s" % size)
	if not (genre in Config.get_value("genres.list", [])):
		return _fail("未知类型：%s" % genre)
	var d := _find(GameState.employees, director_id)
	if d.is_empty() or d["role"] != "director":
		return _fail("请选择一名总监")
	if int(d["ability"]) < int(sz["director_min"]):
		return _fail("总监能力不足：%s 体量需要 %d，当前 %d" % [size, int(sz["director_min"]), int(d["ability"])])
	for p in GameState.projects:
		if int(p["director_id"]) == director_id and str(p["phase"]) in UNLAUNCHED:
			return _fail("该总监已在负责未上线项目：%s" % p["name"])
	if not (genre in d.get("director_genres", [])):
		return _fail("总监不擅长该类型")
	var id: int = GameState.new_id()
	GameState.projects.append(_new_project(id, proj_name, genre, size, d, sz))
	d["outsourcing"] = false
	d["assignment"] = {"project_id": id, "role": "director"}
	WeekLog.add("project", "立项：%s（%s/%s）" % [proj_name, genre, size], id)
	return _ok({"project_id": id})


func _new_project(id: int, proj_name: String, genre: String, size: String, d: Dictionary, sz: Dictionary) -> Dictionary:
	return {
		"id": id, "name": proj_name, "genre": genre, "size": size, "director_id": int(d["id"]),
		"director_ability": int(d["ability"]), "phase": "dev",
		"dev_need": float(sz["dev_need"]), "dev_done": 0.0, "art_need": float(sz["art_need"]), "art_done": 0.0,
		"bug_total": floori(float(sz["dev_need"]) * float(_ps("bug_rate"))), "bug_fixed": 0.0,
		"ability_acc": {"dev_w": 0.0, "dev_sum": 0.0, "art_w": 0.0, "art_sum": 0.0},
		"overtime": false, "launch": {}, "sales_total": 0, "revenue_total": 0.0, "invest_total": 0.0,
		"reported_progress": {"dev": 0.0, "art": 0.0}, "report_b": 0.0, "bug_est_b": 0.0,
		"award": null, "created_week": GameState.week_index, "settled_week": 0,
	}


# ================= 人员（M04 §4） =================
func cmd_assign(emp_id: int, project_id: int, kind: String) -> Dictionary:
	var e := _find(GameState.employees, emp_id)
	if e.is_empty():
		return _fail("员工不存在")
	if e["role"] == "director":
		return _fail("总监在立项时指定，不能另行分配")
	if project_id <= 0:
		e["assignment"] = null
		return _ok()
	var p := find(project_id)
	if p.is_empty() or not (str(p["phase"]) in ["dev", "test"]):
		return _fail("项目不存在或不在开发/测试阶段")
	if not (kind in WORK_KINDS):
		return _fail("未知工作类型：%s" % kind)
	e["outsourcing"] = false
	e["assignment"] = {"project_id": project_id, "role": kind}
	if Systems.trait_resolver.has_stat(e, "project_bug"):
		p["bug_total"] = floori(float(Systems.trait_resolver.resolve(e, "project_bug", float(p["bug_total"]))))
	return _ok({"over_cap": members(p, kind).size() > cap(p, kind)})


func cmd_set_overtime(project_id: int, on: bool) -> Dictionary:
	var p := find(project_id)
	if p.is_empty() or not (str(p["phase"]) in ["dev", "test"]):
		return _fail("项目不存在或不在开发/测试阶段")
	p["overtime"] = on
	return _ok()


func members(p: Dictionary, kind: String) -> Array:
	var out: Array = []
	for e in GameState.employees:
		var a: Variant = e.get("assignment")
		if a is Dictionary and int(a["project_id"]) == int(p["id"]) and a["role"] == kind:
			out.append(e)
	out.sort_custom(func(x, y): return int(x["ability"]) > int(y["ability"]))
	return out


func cap(p: Dictionary, kind: String) -> int:
	return int(_ps(str(p["size"]))["cap"][kind])


# ================= 产出（步骤 3） =================
func produce() -> void:
	for p in GameState.projects:
		match str(p["phase"]):
			"dev":
				_produce_kind(p, "dev", "dev_done", "dev_need")
				_produce_kind(p, "art", "art_done", "art_need")
			"test":
				var fixed := 0.0
				for w in _workers(p, "qa"):
					fixed += float(w["points"])
				p["bug_fixed"] = minf(float(p["bug_fixed"]) + fixed, float(p["bug_total"]))
		if str(p["phase"]) in ["dev", "test"]:
			_add_invest(p)


## 超编：员工与专家合并按能力降序取前 N 人，其余本周产出 0。
func _workers(p: Dictionary, kind: String) -> Array:
	var all: Array = []
	for e in members(p, kind):
		all.append({"ability": int(e["ability"]), "emp": e})
	for x in GameState.week_actions.get("experts", []):
		if int(x["project_id"]) == int(p["id"]) and x["role"] == kind:
			all.append({"ability": int(x["ability"]), "emp": null})
	all.sort_custom(func(a, b): return int(a["ability"]) > int(b["ability"]))
	var out: Array = []
	var rate := float(Config.get_value("balance.output.%s_rate" % kind))
	for i in mini(all.size(), cap(p, kind)):
		var w: Dictionary = all[i]
		var e: Variant = w["emp"]
		if e == null:
			out.append({"points": float(w["ability"]) * rate, "quality": float(w["ability"])})
		else:
			out.append({"points": float(Systems.employee.weekly_output(e, kind)),
				"quality": float(Systems.trait_resolver.resolve(e, "quality_ability", float(e["ability"])))})
	return out


func _produce_kind(p: Dictionary, kind: String, done_k: String, need_k: String) -> void:
	var room := maxf(float(p[need_k]) - float(p[done_k]), 0.0)
	var acc: Dictionary = p["ability_acc"]
	for w in _workers(p, kind):
		if room <= 0.0:
			break
		var pts := minf(float(w["points"]), room)
		if pts <= 0.0:
			continue
		room -= pts
		p[done_k] = float(p[done_k]) + pts
		acc[kind + "_sum"] = float(acc[kind + "_sum"]) + float(w["quality"]) * pts
		acc[kind + "_w"] = float(acc[kind + "_w"]) + pts


## M02 §6 项目累计投入：参与员工工资 + 外包专家。
func _add_invest(p: Dictionary) -> void:
	var s := 0.0
	for e in GameState.employees:
		var a: Variant = e.get("assignment")
		if a is Dictionary and int(a["project_id"]) == int(p["id"]):
			s += float(e["salary"])
	var tiers: Dictionary = Config.get_value("balance.expert.tiers", {})
	for x in GameState.week_actions.get("experts", []):
		if int(x["project_id"]) == int(p["id"]):
			s += float(tiers.get(x["tier"], {}).get("cost", 0.0))
	p["invest_total"] = float(p["invest_total"]) + s


# ================= 阶段与汇报（M04 §6 §7，步骤 4） =================
func update_phases() -> void:
	for p in GameState.projects:
		if str(p["phase"]) == "dev" and float(p["dev_done"]) >= float(p["dev_need"]) and float(p["art_done"]) >= float(p["art_need"]):
			p["phase"] = "test"
			WeekLog.add("project", "%s 进入测试" % p["name"], p["id"])
			GameState.tutorial_trigger.emit("test")
		if str(p["phase"]) == "test" and float(p["bug_fixed"]) >= float(p["bug_total"]):
			p["phase"] = "ready"
			WeekLog.add("project", "%s 测试完成，可上线" % p["name"], p["id"])
		if str(p["phase"]) in ["dev", "test", "ready"]:
			_update_report(p)


func _update_report(p: Dictionary) -> void:
	var d := _find(GameState.employees, int(p["director_id"]))
	if not d.is_empty():
		p["director_ability"] = int(d["ability"])
	var rc: Dictionary = _ps("report")
	var e := (100.0 - float(p["director_ability"])) * float(rc["err_k"])
	p["report_b"] = float(rc["smooth_prev"]) * float(p["report_b"]) + float(rc["smooth_new"]) * Rng.randf_range(-e, e, "report_b")
	var b := float(p["report_b"])
	p["reported_progress"] = {
		"dev": clampf(float(p["dev_done"]) / maxf(float(p["dev_need"]), 1.0) * (1.0 + b), 0.0, 1.0),
		"art": clampf(float(p["art_done"]) / maxf(float(p["art_need"]), 1.0) * (1.0 + b), 0.0, 1.0),
	}
	var be: Dictionary = _ps("bug_estimate")
	var eps := maxf(float(be["eps_min"]), float(be["eps_base"]) - qa_total(p) / float(be["eps_qa_div"]))
	p["bug_est_b"] = Rng.randf_range(-eps, eps, "bug_est")


func qa_total(p: Dictionary) -> float:
	var s := 0.0
	for e in members(p, "qa"):
		s += float(e["ability"])
	return s


func residual(p: Dictionary) -> float:
	return maxf(float(p["bug_total"]) - float(p["bug_fixed"]), 0.0)


func bug_ratio(p: Dictionary) -> float:
	return residual(p) / float(p["bug_total"]) if float(p["bug_total"]) > 0.0 else 0.0


func bug_estimate(p: Dictionary) -> Dictionary:
	var r := clampf(bug_ratio(p) * (1.0 + float(p.get("bug_est_b", 0.0))), 0.0, 1.0)
	for l in _ps("bug_estimate")["labels"]:
		if r <= float(l["max"]):
			return {"ratio": r, "text": str(l["text"])}
	return {"ratio": r, "text": ""}


# ================= 品质（M04 §5） =================
func quality(p: Dictionary) -> float:
	var acc: Dictionary = p["ability_acc"]
	var dev := float(acc["dev_sum"]) / float(acc["dev_w"]) if float(acc["dev_w"]) > 0.0 else 0.0
	var art := float(acc["art_sum"]) / float(acc["art_w"]) if float(acc["art_w"]) > 0.0 else 0.0
	return quality_formula(dev, art, float(p["director_ability"]), residual(p), float(p["bug_total"]), _ps("quality"))


## M04 §5 上线品质 = clamp(0.45×开发 + 0.30×美术 + 0.15×总监 + 10 - 40×残余/总Bug, 0, 100)
static func quality_formula(dev: float, art: float, dir: float, res: float, total: float, q: Dictionary) -> float:
	var base := float(q["dev_w"]) * dev + float(q["art_w"]) * art + float(q["director_w"]) * dir + float(q["base"])
	var pen := float(q["bug_penalty"]) * res / total if total > 0.0 else 0.0
	return clampf(base - pen, 0.0, 100.0)


# ================= 上线系数（M04 §8） =================
static func fame_coef(fame: float, s: Dictionary) -> float:
	return float(s["fame_a"]) + float(s["fame_b"]) * pow(clampf(fame, 0.0, 100.0) / 100.0, float(s["fame_exp"]))


static func quality_coef(q: float, s: Dictionary) -> float:
	return float(s["quality_a"]) + float(s["quality_b"]) * q / 100.0


static func rep_coef(rep: float, s: Dictionary) -> float:
	for row in s["rep_table"]:
		if rep >= float(row["min"]):
			return float(row["mult"])
	return 0.0


static func marketing_coef(m: float, ref: float, s: Dictionary) -> float:
	return 1.0 + float(s["marketing_k"]) * minf(m / maxf(ref, 1.0), float(s["marketing_cap"]))


func first_sales(p: Dictionary, tier: String, marketing: float, channel: String, q: float, rnd: float) -> int:
	var sz: Dictionary = _ps(str(p["size"]))
	var ch: Dictionary = Config.get_value("channels." + channel)
	var pr: Dictionary = Config.get_value("pricing." + tier)
	var s: Dictionary = Config.get_value("balance.sales")
	var c: Dictionary = GameState.company
	var heat := float(GameState.market["heat"].get(str(p["genre"]), 1.0))
	var v := float(sz["audience"]) * fame_coef(float(c["fame"]), s) * quality_coef(q, s) \
		* rep_coef(float(c["reputation"]), s) * float(pr["sales_mult"]) * float(ch["mult"]) \
		* float(ch["size_fit"].get(str(p["size"]), 1.0)) * heat \
		* marketing_coef(marketing, float(sz["marketing_ref"]), s) * rnd
	return maxi(floori(v), 0)


func _launch_error(p: Dictionary, tier: String, marketing: float, channel: String) -> String:
	if p.is_empty():
		return "项目不存在"
	if not (str(p["phase"]) in ["test", "ready"]):
		return "开发和美术完成后才能上线"
	if p.get("pending_launch", false):
		return "本周已确认上线"
	if not Config.has_value("pricing." + tier):
		return "未知定价档：%s" % tier
	if not Config.has_value("channels." + channel):
		return "未知渠道：%s" % channel
	var need := int(Config.get_value("channels.%s.unlock_market" % channel))
	if Systems.employee.market_total() < need:
		return "渠道未解锁：需要市场总能力 %d" % need
	var maxm := float(_ps(str(p["size"]))["marketing_ref"]) * float(_ps("marketing_max_mult"))
	if marketing < 0.0 or marketing > maxm:
		return "营销预算需在 0—%.0f 万" % maxm
	if absf(fmod(marketing, float(_ps("marketing_step")))) > 0.0001:
		return "营销预算步进为 %d 万" % int(_ps("marketing_step"))
	return ""


func preview_launch(project_id: int, price_tier: String, marketing: float, channel: String) -> Dictionary:
	var p := find(project_id)
	var err := _launch_error(p, price_tier, marketing, channel)
	if err != "":
		return _fail(err)
	var q_est := clampf(quality(p) * (1.0 + float(p["report_b"])), 0.0, 100.0)
	var mid := first_sales(p, price_tier, marketing, channel, q_est, 1.0)
	var half := maxf(_s("preview_half_min"), _s("preview_half_base") - Systems.employee.market_total() * _s("preview_half_k"))
	for e in GameState.employees:
		half += float(Systems.trait_resolver.resolve(e, "estimate_width", 0.0))
	half = maxf(half, 0.0)
	return _ok({"quality_est": q_est, "bug": bug_estimate(p), "mid": mid,
		"low": floori(mid * (1.0 - half)), "high": floori(mid * (1.0 + half))})


## M04 §8：确认时校验现金并立即扣营销费，写入 week_actions.launches，步骤 4 处理。
func cmd_launch(project_id: int, price_tier: String, marketing: float, channel: String) -> Dictionary:
	var p := find(project_id)
	var err := _launch_error(p, price_tier, marketing, channel)
	if err != "":
		return _fail(err)
	if float(GameState.company["cash"]) < marketing:
		return _fail("现金不足以支付营销 %.0f 万" % marketing)
	if marketing > 0.0:
		Systems.economy.add("expense", "marketing", marketing, project_id, str(p["name"]))
		p["invest_total"] = float(p["invest_total"]) + marketing
	p["pending_launch"] = true
	GameState.week_actions["launches"].append({"project_id": project_id, "price_tier": price_tier,
		"marketing": marketing, "channel": channel})
	GameState.tutorial_trigger.emit("launch")
	return _ok()


func process_launches() -> void:
	var launched: Array = []
	for l in GameState.week_actions.get("launches", []):
		var p := find(int(l["project_id"]))
		if p.is_empty() or not (str(p["phase"]) in ["test", "ready"]):
			continue
		var q := quality(p)
		var rnd := Rng.randf_range(_s("rand_min"), _s("rand_max"), "launch_rand")
		var sz: Dictionary = _ps(str(p["size"]))
		var tier := str(l["price_tier"])
		var ch := str(l["channel"])
		p["launch"] = {"price_tier": tier, "channel": ch, "marketing": float(l["marketing"]),
			"price": float(sz["price"]) * float(Config.get_value("pricing.%s.price_mult" % tier)),
			"cut": float(Config.get_value("channels.%s.cut" % ch)), "week": GameState.week_index,
			"quality": q, "bug_ratio": bug_ratio(p), "first_sales": first_sales(p, tier, float(l["marketing"]), ch, q, rnd),
			"rand": rnd, "match": float(GameState.market["heat"].get(str(p["genre"]), 1.0)),
			"sales_week": 0, "tail_mult": 1.0}
		p["phase"] = "live"
		p.erase("pending_launch")
		_release(p)
		WeekLog.add("project", "%s 上线，品质 %.1f，首周销量 %d" % [p["name"], q, p["launch"]["first_sales"]], q)
		launched.append(p)
	if not launched.is_empty():
		GameState.company["last_launch_week"] = GameState.week_index
		Systems.reputation.on_launch(launched)


func _release(p: Dictionary) -> void:
	for e in GameState.employees:
		var a: Variant = e.get("assignment")
		if a is Dictionary and int(a["project_id"]) == int(p["id"]):
			e["assignment"] = null


# ================= 销售（M04 §9，步骤 5） =================
static func weekly_units(first: int, tail_k: float, tail_mult: float) -> int:
	return maxi(floori(first * tail_k * tail_mult), 0)


func revenue(units: int, price: float, cut: float) -> float:
	return units * price / _s("yuan_per_wan") * (1.0 - cut)


func settle_sales() -> void:
	var w := GameState.week_index
	var tail: Array = Config.get_value("balance.sales.tail", [])
	for p in GameState.projects:
		if str(p["phase"]) != "live":
			continue
		if int(p.get("settled_week", 0)) == w:
			push_error("[project] 第 %d 周销售重复结算：%s" % [w, p["name"]])
			continue
		p["settled_week"] = w
		var l: Dictionary = p["launch"]
		var k := int(l["sales_week"])
		var units := weekly_units(int(l["first_sales"]), float(tail[k]), float(l["tail_mult"]))
		var rev := revenue(units, float(l["price"]), float(l["cut"]))
		l["sales_week"] = k + 1
		p["sales_total"] = int(p["sales_total"]) + units
		p["revenue_total"] = float(p["revenue_total"]) + rev
		if rev > 0.0:
			Systems.economy.add("income", "sales", rev, int(p["id"]), "%s 第%d周 %d 份" % [p["name"], k + 1, units])
		if k + 1 >= tail.size():
			p["phase"] = "ended"
			WeekLog.add("project", "%s 销售期结束" % p["name"], p["revenue_total"])


func forecast_sales() -> float:
	var tail: Array = Config.get_value("balance.sales.tail", [])
	var s := 0.0
	for p in GameState.projects:
		if str(p["phase"]) != "live":
			continue
		var l: Dictionary = p["launch"]
		var k := int(l["sales_week"])
		if k < tail.size():
			s += revenue(weekly_units(int(l["first_sales"]), float(tail[k]), float(l["tail_mult"])), float(l["price"]), float(l["cut"]))
	return s
