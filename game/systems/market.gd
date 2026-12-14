extends RefCounted
## M07 MarketSystem（T4.1）。market.heat 为当前生效热度，market.mods 为事件临时修改 {genre, delta, until}。


func _m(k: String) -> Variant:
	return Config.get_value("balance.market." + k)


## M07 §2 初始热度：每类 rand(min, max)。
func init_heat() -> void:
	var lo := float(_m("heat_init_min"))
	var hi := float(_m("heat_init_max"))
	var heat := {}
	for g in Config.get_value("genres.list"):
		heat[g] = Rng.randf_range(lo, hi, "heat_init_" + str(g))
	GameState.market["heat"] = heat
	GameState.market["mods"] = []


## 步骤 9：临时修改到期恢复；每 heat_period 周漂移 + 回归 + clamp。
func tick() -> void:
	var w := GameState.week_index
	_expire(w)
	if w % int(_m("heat_period")) == 0:
		_shift()


func _shift() -> void:
	var heat: Dictionary = GameState.market["heat"]
	var d := float(_m("heat_drift"))
	for g in heat.keys():
		var base := float(heat[g]) - mod_sum(str(g))
		var r := Rng.randf_range(-d, d, "heat_drift_" + str(g))
		heat[g] = drift_formula(base, r, float(_m("heat_revert")), float(_m("heat_min")), float(_m("heat_max"))) + mod_sum(str(g))
	WeekLog.add("market", "类型热度周期变化", heat.duplicate())


## M07 §2 heat += r；heat += (1-heat)×k；clamp(lo, hi)
static func drift_formula(h: float, r: float, k: float, lo: float, hi: float) -> float:
	h += r
	h += (1.0 - h) * k
	return clampf(h, lo, hi)


func _mods() -> Array:
	if not GameState.market.has("mods"):
		GameState.market["mods"] = []
	return GameState.market["mods"]


func mod_sum(g: String) -> float:
	var s := 0.0
	for m in _mods():
		if str(m["genre"]) == g:
			s += float(m["delta"])
	return s


## 事件临时修改热度，duration 周后恢复。
func add_temp(genre: String, delta: float, duration: int, reason: String) -> void:
	var heat: Dictionary = GameState.market["heat"]
	if not heat.has(genre):
		push_error("[market] 未知类型：%s" % genre)
		return
	heat[genre] = float(heat[genre]) + delta
	_mods().append({"genre": genre, "delta": delta, "until": GameState.week_index + duration})
	WeekLog.add("market", "%s：%s 热度 %+.2f，持续 %d 周" % [reason, genre, delta, duration], heat[genre])


func _expire(w: int) -> void:
	var kept: Array = []
	var heat: Dictionary = GameState.market["heat"]
	for m in _mods():
		if int(m["until"]) > w:
			kept.append(m)
			continue
		var g := str(m["genre"])
		heat[g] = float(heat.get(g, 1.0)) - float(m["delta"])
		WeekLog.add("market", "%s 热度临时修改到期" % g, heat[g])
	GameState.market["mods"] = kept


func heat_of(g: String) -> float:
	return float(GameState.market["heat"].get(g, 1.0))


## M07 §2 显示标签：≥1.15 火热 / ≥0.95 正常 / ≥0.85 冷门 / 其余 低迷。
func label(h: float) -> String:
	for row in Config.get_value("balance.market.heat_labels", []):
		if h >= float(row["min"]):
			return str(row["label"])
	return ""
