extends Node
## M01 §2 唯一单局状态。字段严格按文档，新增字段需走变更请求。

signal state_changed()
signal game_over(reason: String)
signal game_won(result: Dictionary)
signal tutorial_trigger(key: String)

const VERSION := 1

var version: int = VERSION
var seed: int = 0
var rng: RandomNumberGenerator
var week_index: int = 1
var phase: String = "playing"
var lose_reason: String = ""
var company: Dictionary = {}
var employees: Array = []
var candidates: Array = []
var projects: Array = []
var ledger: Array = []
var weekly_summary: Array = []
var market: Dictionary = {}
var events: Dictionary = {}
var awards: Array = []
var audits: Array = []
var pending_choice: Variant = null
var tutorial_seen: Dictionary = {}
var recruit: Dictionary = {}
var week_actions: Dictionary = {}
var log: Array = []
var next_id: int = 1


func _reset_defaults() -> void:
	version = VERSION
	rng = Rng.rng
	week_index = 1
	phase = "playing"
	lose_reason = ""
	var c: Dictionary = Config.get_value("initial.company", {})
	company = {
		"cash": float(c.get("cash", 0.0)), "fame": float(c.get("fame", 0.0)),
		"reputation": float(c.get("reputation", 0.0)), "corp_rating": float(c.get("corp_rating", 0.0)),
		"father_favor": float(c.get("father_favor", 0.0)), "audit_fails": 0,
		"office": (Config.get_value("initial.office", {}) as Dictionary).duplicate(true),
		"rep_redeem_last_week": -999, "last_launch_week": 0, "buffs": [],
	}
	employees = []
	candidates = []
	projects = []
	ledger = []
	weekly_summary = []
	market = {"heat": {}}
	events = {"cooldown": {}, "neg_streak": 0, "history": []}
	awards = []
	audits = []
	pending_choice = null
	tutorial_seen = {}
	recruit = {"refresh_used": 0}
	reset_week_actions()
	log = []
	next_id = 1


func reset_week_actions() -> void:
	week_actions = {"experts": [], "overtime": {}, "launches": []}


## M01 §2：初始化新局，生成 7 名初始员工，初始化市场热度。
func new_game(game_seed: int) -> void:
	seed = game_seed
	Rng.set_seed(game_seed)
	_reset_defaults()
	var lo := int(Config.get_value("initial.staff.ability_min"))
	var hi := int(Config.get_value("initial.staff.ability_max"))
	var blue := int(Config.get_value("initial.staff.blue_threshold"))
	for role in Config.get_value("initial.staff.roles"):
		var ab := Rng.randi_range(lo, hi, "init_ability")
		var emp: Dictionary = Systems.employee.create_employee(str(role), "blue" if ab >= blue else "white", ab)
		emp["familiar_weeks"] = int(Config.get_value("balance.output.familiar_weeks"))
		emp["hire_week"] = 0
		employees.append(emp)
	Systems.market.init_heat()
	tutorial_trigger.emit("start")
	state_changed.emit()


func new_id() -> int:
	next_id += 1
	return next_id - 1


func year() -> int:
	return ceili(week_index / 52.0)


func week_of_year() -> int:
	return (week_index - 1) % 52 + 1


func to_dict() -> Dictionary:
	return {
		"version": version, "seed": str(seed), "rng": Rng.get_state_dict(),
		"week_index": week_index, "phase": phase, "lose_reason": lose_reason,
		"company": company.duplicate(true), "employees": employees.duplicate(true),
		"candidates": candidates.duplicate(true), "projects": projects.duplicate(true),
		"ledger": ledger.duplicate(true), "weekly_summary": weekly_summary.duplicate(true),
		"market": market.duplicate(true), "events": events.duplicate(true),
		"awards": awards.duplicate(true), "audits": audits.duplicate(true),
		"pending_choice": pending_choice, "tutorial_seen": tutorial_seen.duplicate(true),
		"recruit": recruit.duplicate(true), "week_actions": week_actions.duplicate(true),
		"log": log.duplicate(true), "next_id": next_id,
	}


## 缺失字段用默认值；version 迁移（migrate）由 M10 实现。
func from_dict(d: Dictionary) -> void:
	_reset_defaults()
	version = int(d.get("version", VERSION))
	seed = str(d.get("seed", "0")).to_int()
	Rng.set_state_dict(d.get("rng", {}))
	rng = Rng.rng
	week_index = int(d.get("week_index", week_index))
	phase = str(d.get("phase", phase))
	lose_reason = str(d.get("lose_reason", lose_reason))
	var c: Dictionary = d.get("company", {})
	for k in c:
		company[k] = c[k]
	company["audit_fails"] = int(company["audit_fails"])
	company["rep_redeem_last_week"] = int(company["rep_redeem_last_week"])
	company["last_launch_week"] = int(company["last_launch_week"])
	employees = d.get("employees", employees)
	candidates = d.get("candidates", candidates)
	projects = d.get("projects", projects)
	ledger = d.get("ledger", ledger)
	weekly_summary = d.get("weekly_summary", weekly_summary)
	market = d.get("market", market)
	events = d.get("events", events)
	awards = d.get("awards", awards)
	audits = d.get("audits", audits)
	pending_choice = d.get("pending_choice", null)
	tutorial_seen = d.get("tutorial_seen", tutorial_seen)
	recruit = d.get("recruit", recruit)
	week_actions = d.get("week_actions", week_actions)
	log = d.get("log", log)
	next_id = int(d.get("next_id", next_id))
	state_changed.emit()
