extends Node
## 全局约定 §6：所有玩家命令统一返回 {ok: bool, reason: String}。cmd_* 不推进时间。


func ok(extra: Dictionary = {}) -> Dictionary:
	var r := {"ok": true, "reason": ""}
	r.merge(extra)
	return r


func fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


func _run(fn: Callable) -> Dictionary:
	if GameState.phase != "playing":
		return fail("当前阶段不可操作：%s" % GameState.phase)
	return _normalize(fn.call())


func _normalize(r: Variant) -> Dictionary:
	if not (r is Dictionary and (r as Dictionary).has("ok")):
		push_error("[commands] 命令返回格式错误：%s" % str(r))
		return fail("命令返回格式错误")
	var out: Dictionary = (r as Dictionary).duplicate()
	out["ok"] = bool(out["ok"])
	out["reason"] = str(out.get("reason", ""))
	return out


# ---- 员工 / 招聘（M03） ----
func hire(cand_id: int, raise: bool = false) -> Dictionary:
	return _run(func(): return Systems.employee.cmd_hire(cand_id, raise))

func fire(emp_id: int) -> Dictionary:
	return _run(func(): return Systems.employee.cmd_fire(emp_id))

func set_outsource(emp_id: int, on: bool) -> Dictionary:
	return _run(func(): return Systems.employee.cmd_set_outsource(emp_id, on))

func hire_expert(role: String, tier: String, project_id: int) -> Dictionary:
	return _run(func(): return Systems.employee.cmd_hire_expert(role, tier, project_id))

func refresh_site() -> Dictionary:
	return _run(func(): return Systems.employee.cmd_refresh_site())

# ---- 项目（M04） ----
func create_project(proj_name: String, genre: String, size: String, director_id: int) -> Dictionary:
	return _run(func(): return Systems.project.cmd_create(proj_name, genre, size, director_id))

func assign(emp_id: int, project_id: int, kind: String) -> Dictionary:
	return _run(func(): return Systems.project.cmd_assign(emp_id, project_id, kind))

func set_overtime(project_id: int, on: bool) -> Dictionary:
	return _run(func(): return Systems.project.cmd_set_overtime(project_id, on))

func launch(project_id: int, price_tier: String, marketing: float, channel: String) -> Dictionary:
	return _run(func(): return Systems.project.cmd_launch(project_id, price_tier, marketing, channel))

# ---- 父亲 / 事件（M06 M07） ----
func choose_reward(id: String) -> Dictionary:
	return _run(func(): return Systems.father.cmd_choose_reward(id))

func resolve_choice(option: String) -> Dictionary:
	return _run(func(): return Systems.event.cmd_resolve_choice(option))

# ---- 时间（唯一推进入口在 TimeController） ----
func end_week() -> Dictionary:
	return _normalize(TimeController.end_week())
