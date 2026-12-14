extends Control
## M09 §2 招聘页。UI 只读 GameState、只调 Commands 改状态，展示数值从 Config 读取。

const ROLE_NAMES: Dictionary = {
	"director": "总监", "dev": "开发", "art": "美术", "qa": "测试", "hr": "人事", "market": "市场",
}
const RARITY_NAMES: Dictionary = {
	"white": "普通", "blue": "稀有", "purple": "史诗", "orange": "传奇",
}
## rarity.json 未定义颜色，配色属展示层常量。
const RARITY_COLORS: Dictionary = {
	"white": Color(0.72, 0.72, 0.72),
	"blue": Color(0.30, 0.52, 0.95),
	"purple": Color(0.68, 0.36, 0.92),
	"orange": Color(1.0, 0.58, 0.16),
}


func _ready() -> void:
	refresh()


## TabContainer 在 GameState.state_changed 时调用：清空旧子节点后重建。
func refresh() -> void:
	_clear_children()
	var box := _vbox()
	box.add_child(_section("主动应聘", _filter_candidates("apply")))
	box.add_child(_section("招聘网站", _filter_candidates("site")))
	box.add_child(_expert_panel())
	box.add_child(_refresh_row())


func _clear_children() -> void:
	var kids: Array = get_children()
	for k in kids:
		remove_child(k)
		k.free()


func _vbox() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.set_anchors_preset(PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	return box


func _filter_candidates(source: String) -> Array:
	var out: Array = []
	for c in GameState.candidates:
		if str(c.get("source", "")) == source:
			out.append(c)
	return out


func _section(title: String, items: Array) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var head := Label.new()
	head.text = "%s（%d 人）" % [title, items.size()]
	box.add_child(head)
	if items.is_empty():
		var empty := Label.new()
		empty.text = "暂无候选人"
		box.add_child(empty)
		return box
	for c in items:
		box.add_child(_cand_card(c))
	return box


func _cand_card(cand: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.add_child(_head(cand))
	v.add_child(_meta_line(cand))
	v.add_child(_expire_line(cand))
	v.add_child(_button_row(cand))
	panel.add_child(v)
	return panel


func _head(cand: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	var name := Label.new()
	name.text = str(cand["name"])
	row.add_child(name)
	row.add_child(_rarity_badge(str(cand["rarity"])))
	var role := Label.new()
	role.text = str(ROLE_NAMES.get(str(cand["role"]), str(cand["role"])))
	row.add_child(role)
	return row


func _rarity_badge(rarity: String) -> PanelContainer:
	var badge := PanelContainer.new()
	var c: Color = RARITY_COLORS.get(rarity, Color.WHITE)
	var st := StyleBoxFlat.new()
	st.bg_color = c
	st.set_corner_radius_all(4)
	badge.add_theme_stylebox_override("panel", st)
	var l := Label.new()
	l.text = str(RARITY_NAMES.get(rarity, rarity))
	badge.add_child(l)
	badge.custom_minimum_size = Vector2(64, 26)
	return badge


func _meta_line(cand: Dictionary) -> Label:
	var l := Label.new()
	l.text = "显示能力 %d｜意愿 %.0f%%｜周薪 %.2f 万" % [
		int(cand["shown_ability"]), float(cand["will"]), float(cand["salary"]),
	]
	return l


func _expire_line(cand: Dictionary) -> Label:
	var left := int(cand.get("expire_week", 0)) - GameState.week_index
	var l := Label.new()
	l.text = "有效期 %d 周" % max(left, 0)
	return l


func _button_row(cand: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_child(_hire_btn(cand, false))
	row.add_child(_hire_btn(cand, true))
	return row


func _hire_btn(cand: Dictionary, raise: bool) -> Button:
	var b := _btn("加薪录用" if raise else "录用", _hire_click.bind(cand, raise))
	if _seats_full():
		b.disabled = true
		b.tooltip_text = _seat_reason()
	return b


func _seats_full() -> bool:
	var seats := int(GameState.company["office"]["seats"])
	return GameState.employees.size() >= seats


func _seat_reason() -> String:
	var seats := int(GameState.company["office"]["seats"])
	return "工位已满（%d/%d）" % [GameState.employees.size(), seats]


func _hire_click(cand: Dictionary, raise: bool) -> void:
	var r: Dictionary = Commands.hire(int(cand["id"]), raise)
	if not bool(r["ok"]):
		_show_message(str(r["reason"]))
	else:
		refresh()


func _refresh_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	var b := Button.new()
	b.text = "刷新网站（%.2f 万）" % _refresh_cost()
	b.custom_minimum_size = Vector2(160, 34)
	if _refresh_too_expensive():
		b.disabled = true
		b.tooltip_text = _refresh_reason()
	b.pressed.connect(_refresh_click)
	row.add_child(b)
	return row


## 刷新费用 = balance.recruit.refresh_costs[min(已用次数, 末位)]，仅展示。
func _refresh_cost() -> float:
	var costs: Array = Config.get_value("balance.recruit.refresh_costs", [])
	if costs.is_empty():
		return 0.0
	var used := int(GameState.recruit.get("refresh_used", 0))
	return float(costs[min(used, costs.size() - 1)])


func _refresh_too_expensive() -> bool:
	var cost := _refresh_cost()
	return cost > 0.0 and float(GameState.company["cash"]) < cost


func _refresh_reason() -> String:
	return "现金不足：刷新需要 %.2f 万" % _refresh_cost()


func _refresh_click() -> void:
	var r: Dictionary = Commands.refresh_site()
	if not bool(r["ok"]):
		_show_message(str(r["reason"]))
	else:
		refresh()


func _expert_panel() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var head := Label.new()
	head.text = "雇佣外包专家（本周有效，不占工位）"
	box.add_child(head)
	var roles := _expert_roles()
	var role_btn := OptionButton.new()
	role_btn.custom_minimum_size = Vector2(120, 34)
	for r in roles:
		role_btn.add_item(str(ROLE_NAMES.get(str(r), str(r))), 0)
	var tier_btn := OptionButton.new()
	tier_btn.custom_minimum_size = Vector2(180, 34)
	for t in _expert_tiers():
		tier_btn.add_item(_tier_label(str(t)), 0)
	var proj_btn := OptionButton.new()
	proj_btn.custom_minimum_size = Vector2(220, 34)
	for p in _assignable_projects():
		proj_btn.add_item(str(p["name"]), int(p["id"]))
	var row := HBoxContainer.new()
	row.add_child(_labeled("职业", role_btn))
	row.add_child(_labeled("档位", tier_btn))
	row.add_child(_labeled("项目", proj_btn))
	box.add_child(row)
	var hire := _btn("雇佣专家", _expert_click.bind(role_btn, tier_btn, proj_btn))
	hire.disabled = true
	hire.tooltip_text = "请选择项目"
	box.add_child(hire)
	role_btn.item_selected.connect(_sync_expert.bind(role_btn, tier_btn, proj_btn, hire))
	tier_btn.item_selected.connect(_sync_expert.bind(role_btn, tier_btn, proj_btn, hire))
	proj_btn.item_selected.connect(_sync_expert.bind(role_btn, tier_btn, proj_btn, hire))
	return box


func _sync_expert(role_btn: OptionButton, tier_btn: OptionButton,
		proj_btn: OptionButton, hire: Button) -> void:
	if proj_btn.item_count == 0 or proj_btn.selected < 0:
		hire.disabled = true
		hire.tooltip_text = "请选择项目"
		return
	var tier := str(_expert_tiers()[tier_btn.selected])
	var cost := _tier_cost(tier)
	if float(GameState.company["cash"]) < cost:
		hire.disabled = true
		hire.tooltip_text = "现金不足：需要 %.2f 万" % cost
	else:
		hire.disabled = false
		hire.tooltip_text = ""


func _expert_click(role_btn: OptionButton, tier_btn: OptionButton,
		proj_btn: OptionButton) -> void:
	var role := str(_expert_roles()[role_btn.selected])
	var tier := str(_expert_tiers()[tier_btn.selected])
	var pid := int(proj_btn.get_item_id(proj_btn.selected))
	var r: Dictionary = Commands.hire_expert(role, tier, pid)
	if not bool(r["ok"]):
		_show_message(str(r["reason"]))
	else:
		refresh()


func _expert_roles() -> Array:
	var cfg: Dictionary = Config.get_value("balance.expert", {})
	return cfg.get("roles", [])


func _expert_tiers() -> Array:
	var cfg: Dictionary = Config.get_value("balance.expert", {})
	return cfg.get("tiers", {}).keys()


func _tier_label(tier: String) -> String:
	var t: Dictionary = Config.get_value("balance.expert", {}).get("tiers", {}).get(tier, {})
	return "%s（能力 %d，费用 %.2f 万）" % [
		tier, int(t.get("ability", 0)), float(t.get("cost", 0.0)),
	]


func _tier_cost(tier: String) -> float:
	var t: Dictionary = Config.get_value("balance.expert", {}).get("tiers", {}).get(tier, {})
	return float(t.get("cost", 0.0))


func _assignable_projects() -> Array:
	var phases: Array = Config.get_value("balance.expert", {}).get("phases", [])
	var out: Array = []
	for p in GameState.projects:
		if str(p.get("phase", "")) in phases:
			out.append(p)
	return out


func _labeled(title: String, widget: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = title
	row.add_child(l)
	row.add_child(widget)
	return row


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(96, 34)
	b.pressed.connect(cb)
	return b


func _show_message(text: String) -> void:
	var w := Window.new()
	w.set_title("提示")
	w.min_size = Vector2(320, 0)
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	w.add_child(l)
	w.popup_centered()
	get_tree().create_timer(3.0).timeout.connect(w.queue_free)
