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
		_rows.append([gs.week_index, "%.2f" % float(gs.company["cash"]),
			"%.2f" % float(gs.company["fame"]), "%.2f" % float(gs.company["reputation"]),
			"%.2f" % float(sys.father.preview_score()["total"])])
		guard += 1
	_write_csv()
	print("模拟结束：%s 第 %d 周，原因 %s" % [_strategy, gs.week_index, gs.lose_reason if gs.phase == "lost" else "通关" if gs.phase == "won" else "进行中"])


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
	var d := _director()
	if d.is_empty():
		return
	var genres: Array = d.get("director_genres", [])
	if genres.is_empty():
		return
	if GameState.projects.is_empty() or _all_settled():
		var r: Dictionary = root.get_node("Commands").create_project(
			"模拟之作", str(genres[0]), "S", int(d["id"]))
		if not bool(r["ok"]):
			return
		var pid := int(r["project_id"])
		_assign_free("dev", pid)
		_assign_free("art", pid)
		_assign_free("qa", pid)
		return
	var p: Dictionary = _active_project()
	if not p.is_empty() and str(p["phase"]) == "ready":
		var sz: Dictionary = Config.get_value("project_sizes." + str(p["size"]), {})
		var ref := float(sz.get("marketing_ref", 20.0))
		_launch(p, "standard", ref)


func _greedy_step() -> void:
	var d := _director()
	if d.is_empty():
		return
	var genres: Array = d.get("director_genres", [])
	if genres.is_empty():
		return
	if GameState.projects.is_empty() or _all_settled():
		var r: Dictionary = root.get_node("Commands").create_project(
			"贪快之作", str(genres[0]), "S", int(d["id"]))
		if not bool(r["ok"]):
			return
		var pid := int(r["project_id"])
		_assign_free("dev", pid)
		_assign_free("art", pid)
		_assign_free("qa", pid)
		return
	var p: Dictionary = _active_project()
	if not p.is_empty() and str(p["phase"]) == "ready":
		var sz: Dictionary = Config.get_value("project_sizes." + str(p["size"]), {})
		var ref := float(sz.get("marketing_ref", 20.0))
		_launch(p, "high", ref * 2.0)


func _active_project() -> Dictionary:
	for p in GameState.projects:
		if str(p["phase"]) in ["dev", "test", "ready"]:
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
