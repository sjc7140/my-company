extends RefCounted
## M03 EmployeeSystem（接口签名见 AI 协作说明 §4；业务在 T1.2–T1.5 实现）

const TODO := {"ok": false, "reason": "功能未实现（M1）"}


## M03 §1 §2：生成员工。特质生成留待 T1.6。
func create_employee(role: String, rarity: String, ability: int = -1) -> Dictionary:
	var lo := int(Config.get_value("rarity.%s.ability_min" % rarity, 1))
	var hi := int(Config.get_value("rarity.%s.ability_max" % rarity, 100))
	if ability < 0:
		ability = Rng.randi_range(lo, hi, "emp_ability")
	ability = clampi(ability, 1, 100)
	var base := float(Config.get_value("rarity.%s.base_salary" % rarity, 0.0))
	var id: int = GameState.new_id()
	var emp := {
		"id": id, "name": "员工%d" % id, "role": role, "rarity": rarity,
		"ability": ability, "shown_ability": ability,
		"salary": salary_formula(base, lo, hi, ability,
			float(Config.get_value("rarity.salary_k0")), float(Config.get_value("rarity.salary_k1"))),
		"stress": 0.0, "state": "happy", "familiar_weeks": 0, "traits": [],
		"assignment": null, "outsourcing": false, "hire_week": GameState.week_index,
		"director_genres": [],
	}
	if role == "director":
		emp["director_genres"] = _pick_director_genres(ability)
	return emp


## M03 §2 周薪 = 基础周薪 × (k0 + k1 × (能力-下限)/(上限-下限))
static func salary_formula(base: float, lo: int, hi: int, ability: int, k0: float, k1: float) -> float:
	var span := maxf(float(hi - lo), 1.0)
	return base * (k0 + k1 * clampf(float(ability - lo) / span, 0.0, 1.0))


## M04 §3 总监擅长类型数按能力档位。
func _pick_director_genres(ability: int) -> Array:
	var count := 0
	for tier in Config.get_value("balance.project.director_genres", []):
		if ability >= int(tier["min_ability"]):
			count = int(tier["count"])
	var pool: Array = (Config.get_value("genres.list") as Array).duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j := Rng.randi_range(0, i, "director_genre")
		var t: Variant = pool[i]
		pool[i] = pool[j]
		pool[j] = t
	return pool.slice(0, mini(count, pool.size()))


func weekly_output(_emp: Dictionary, _kind: String) -> float:
	return 0.0  # TODO T1.2

func update_status() -> void:
	pass  # TODO T1.4

func outsource_income() -> void:
	pass  # TODO T1.5

func refresh_candidates() -> void:
	pass  # TODO T1.3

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

func cmd_hire(_cand_id: int, _raise: bool) -> Dictionary:
	return TODO.duplicate()

func cmd_fire(_emp_id: int) -> Dictionary:
	return TODO.duplicate()

func cmd_set_outsource(_emp_id: int, _on: bool) -> Dictionary:
	return TODO.duplicate()

func cmd_hire_expert(_role: String, _tier: String, _project_id: int) -> Dictionary:
	return TODO.duplicate()

func cmd_refresh_site() -> Dictionary:
	return TODO.duplicate()
