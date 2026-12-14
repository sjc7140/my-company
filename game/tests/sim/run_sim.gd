extends SceneTree
## M10 §4 无头模拟：godot --headless -s tests/sim/run_sim.gd -- --seed=1 --strategy=quality
## 策略只通过 Commands 操作状态；输出 CSV（每周 cash/fame/rep/审核分 + 汇总结局）。

const STRATEGIES := ["quality", "greedy", "idle"]
const MAX_WEEKS := 520


var _seed := 1
var _strategy := "quality"
var _rows: Array = []


var GameState: Node
var Commands: Node
var Config: Node


func _process(_d: float) -> bool:
	GameState = root.get_node("GameState")
	Commands = root.get_node("Commands")
	Config = root.get_node("Config")
	_parse_args()
	_run()
	quit(0)
	return true


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			_seed = int(a.trim_prefix("--seed="))
		elif a.begins_with("--strategy="):
			_strategy = str(a.trim_prefix("--strategy="))
	if _strategy not in STRATEGIES:
		push_error("[sim] 未知策略：%s（可选 %s）" % [_strategy, STRATEGIES])
		_strategy = "idle"


func _run() -> void:
	GameState.new_game(_seed)
	var gs: Node = root.get_node("GameState")
	var tc: Node = root.get_node("TimeController")
	var sys: Node = root.get_node("Systems")
	_rows.append(["week", "cash", "fame", "reputation", "audit_score"])
	var guard := 0
	while gs.phase == "playing" and gs.week_index <= MAX_WEEKS and guard < MAX_WEEKS + 26:
		_step(sys)
		var r: Dictionary = tc.end_week()
		if not bool(r["ok"]):
			break
		var settled := int((r.get("summary", {}) as Dictionary).get("week", gs.week_index))
		_rows.append([settled, "%.2f" % float(gs.company["cash"]),
			"%.2f" % float(gs.company["fame"]), "%.2f" % float(gs.company["reputation"]),
			"%.2f" % float(sys.father.preview_score()["total"])])
		guard += 1
	_write_csv()
	_print_report(gs, sys)


func _print_report(gs: Node, sys: Node) -> void:
	var passed := 0
	var first_pass: bool = false
	for a in gs.audits:
		if bool(a["passed"]):
			passed += 1
		if int(a["week"]) == int(Config.get_value("father.audit_weeks", [])[0]):
			first_pass = bool(a["passed"])
	var launched: Array = []
	for p in gs.projects:
		var l: Dictionary = p.get("launch", {})
		if not l.is_empty():
			launched.append({"week": int(l["week"]), "first": int(l["first_sales"]), "q": float(l["quality"]), "size": str(p["size"])})
	launched.sort_custom(func(x, y): return int(x["week"]) < int(y["week"]))
	var first_work := int(launched[0]["first"]) if not launched.is_empty() else 0
	var late_sum := 0.0
	var late_n := 0
	var week3 := int(Config.get_value("initial.total_weeks")) / 4 * 3
	for l in launched:
		if int(l["week"]) > week3:
			late_sum += float(l["first"])
			late_n += 1
	var late_avg := late_sum / late_n if late_n > 0 else 0.0
	print("报告：%s 种子%d 结束周=%d 审核通过=%d/%d 首次审核通过=%s" % [
		_strategy, _seed, gs.week_index, passed, gs.audits.size(), first_pass])
	for l in launched:
		print("  上线 周%d %s 品质%.1f 首周%d" % [int(l["week"]), str(l["size"]), float(l["q"]), int(l["first"])])
	print("  第1作首周=%d 第3年后平均首周=%.0f（%d 作）" % [first_work, late_avg, late_n])


## 每周策略：处理 pending_choice，再按策略行动。
func _step(sys: Node) -> void:
	var pc: Variant = GameState.pending_choice
	if pc is Dictionary:
		if str(pc.get("type", "")) == "reward":
			root.get_node("Commands").choose_reward("cash")
		else:
			root.get_node("Commands").resolve_choice("raise")
	match _strategy:
		"idle":
			return
		"quality":
			_quality_step()
		"greedy":
			_greedy_step()


func _director() -> Dictionary:
	for e in GameState.employees:
		if str(e["role"]) == "director" and not _has_active_project(int(e["id"])):
			return e
	return {}


func _has_active_project(director_id: int) -> bool:
	for p in GameState.projects:
		if int(p["director_id"]) == director_id and str(p["phase"]) in ["dev", "test", "ready"]:
			return true
	return false


func _assign_free(kind: String, project_id: int) -> void:
	for e in GameState.employees:
		if str(e["role"]) == kind and e.get("assignment") == null:
			root.get_node("Commands").assign(int(e["id"]), project_id, kind)


func _launch(p: Dictionary, tier: String, marketing: float) -> void:
	root.get_node("Commands").launch(int(p["id"]), tier, marketing, "indie")


func _quality_step() -> void:
	_hire_good()
	var ready: Dictionary = _ready_project()
	if not ready.is_empty():
		var sz: Dictionary = Config.get_value("project_sizes." + str(ready["size"]), {})
		var ref := float(sz.get("marketing_ref", 20.0))
		_launch(ready, "standard", ref)
		return
	var d := _director()
	if d.is_empty():
		return
	if _has_live_project():
		return
	var genres: Array = d.get("director_genres", [])
	if genres.is_empty():
		return
	var size := _pick_size(d)
	var r: Dictionary = root.get_node("Commands").create_project(
		"模拟之作", str(genres[0]), size, int(d["id"]))
	if not bool(r["ok"]):
		return
	var pid := int(r["project_id"])
	_assign_free("dev", pid)
	_assign_free("art", pid)
	_assign_free("qa", pid)


func _greedy_step() -> void:
	_hire_good()
	var ready: Dictionary = _ready_project()
	if not ready.is_empty():
		var sz: Dictionary = Config.get_value("project_sizes." + str(ready["size"]), {})
		var ref := float(sz.get("marketing_ref", 20.0))
		_launch(ready, "high", ref * 2.0)
		return
	var d := _director()
	if d.is_empty():
		return
	if _has_live_project():
		return
	var genres: Array = d.get("director_genres", [])
	if genres.is_empty():
		return
	var r: Dictionary = root.get_node("Commands").create_project(
		"贪快之作", str(genres[0]), "S", int(d["id"]))
	if not bool(r["ok"]):
		return
	var pid := int(r["project_id"])
	_assign_free("dev", pid)
	_assign_free("art", pid)
	_assign_free("qa", pid)


func _hire_good() -> void:
	var seats := int(GameState.company["office"].get("seats", 8))
	if GameState.employees.size() >= seats:
		return
	var best: Dictionary = {}
	for c in GameState.candidates:
		if str(c.get("rarity", "")) not in ["blue", "purple"]:
			continue
		if str(c.get("role", "")) not in ["dev", "art", "qa", "director"]:
			continue
		if best.is_empty() or int(c["shown_ability"]) > int(best["shown_ability"]):
			best = c
	if best.is_empty():
		return
	var r: Dictionary = root.get_node("Commands").hire(int(best["id"]))


func _pick_size(_d: Dictionary) -> String:
	# 说明：M 需要 dev_need 2400，初始 2 名开发需约 55 周开发期，节奏过慢；
	# 模拟策略用 S 快循环验证平衡（真实玩家可先招强总监再做 M）。
	return "S"


func _has_live_project() -> bool:
	for p in GameState.projects:
		if str(p["phase"]) == "live":
			return true
	return false


func _ready_project() -> Dictionary:
	for p in GameState.projects:
		if str(p["phase"]) == "ready":
			return p
	return {}


func _all_settled() -> bool:
	for p in GameState.projects:
		if str(p["phase"]) in ["dev", "test", "ready"]:
			return false
	return true


func _write_csv() -> void:
	var path := "user://sim_%s_%d.csv" % [_strategy, _seed]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("[sim] 无法写入 %s" % path)
		return
	for row in _rows:
		f.store_string(",".join(row) + "\n")
	f.close()
