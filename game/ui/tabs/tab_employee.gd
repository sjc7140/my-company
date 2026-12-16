extends Control
## M09 §2 员工页。UI 只读 GameState、只调 Commands 改状态，展示数值从 Config 读取。

const ROLE_NAMES: Dictionary = {
	"director": "总监", "dev": "开发", "art": "美术", "qa": "测试", "hr": "人事", "market": "市场",
}
const STATE_NAMES: Dictionary = {
	"happy": "开心", "normal": "正常", "down": "低落", "quitting": "想离职",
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
const STRESS_MAX := 100.0  # 压力值域 0–100（M03 §6）

var _assign_emp_id := 0
var _trait_names: Dictionary = {}


func _ready() -> void:
	_trait_names = _build_trait_names()
	refresh()


## TabContainer 在 GameState.state_changed 时调用：清空旧子节点后重建。
func refresh() -> void:
	_clear_children()
	var box := _vbox()
	for emp in GameState.employees:
		box.add_child(_card(emp))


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


func _card(emp: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.add_child(_head(emp))
	v.add_child(_stress_row(emp))
	v.add_child(_meta_line(emp))
	v.add_child(_familiar_line(emp))
	v.add_child(_assignment_line(emp))
	v.add_child(_trait_line(emp))
	v.add_child(_quote_line(emp))
	v.add_child(_button_row(emp))
	panel.add_child(v)
	return panel


## 员工台词（纯展示，按状态，每周稳定）。
func _quote_line(emp: Dictionary) -> Label:
	var key := str(emp.get("state", ""))
	if not TextDB.has_pool("employees", key):
		key = "working" if emp.get("assignment") != null else "idle"
	var l := Label.new()
	l.text = "💬 " + TextDB.pick_stable("employees", key, int(emp["id"]) * 53 + GameState.week_index, {"emp": str(emp["name"])})
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 12)
	return l


func _head(emp: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	var name := Label.new()
	name.text = str(emp["name"])
	row.add_child(name)
	row.add_child(_rarity_badge(str(emp["rarity"])))
	var role := Label.new()
	role.text = str(ROLE_NAMES.get(str(emp["role"]), str(emp["role"])))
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


func _stress_row(emp: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	var lab := Label.new()
	lab.text = "压力"
	row.add_child(lab)
	var bar := ProgressBar.new()
	bar.max_value = STRESS_MAX
	bar.value = clampf(float(emp["stress"]), 0.0, STRESS_MAX)
	bar.custom_minimum_size = Vector2(260, 18)
	row.add_child(bar)
	return row


func _meta_line(emp: Dictionary) -> Label:
	var l := Label.new()
	l.text = "能力 %d｜周薪 %.2f 万｜状态 %s" % [
		int(emp["ability"]), float(emp["salary"]),
		str(STATE_NAMES.get(str(emp["state"]), str(emp["state"]))),
	]
	return l


func _familiar_line(emp: Dictionary) -> Label:
	var need := int(Config.get_value("balance.output.familiar_weeks", 0))
	var used := int(emp.get("familiar_weeks", 0))
	var l := Label.new()
	if used >= need:
		l.text = "熟悉期：已满（%d/%d 周）" % [used, need]
	else:
		l.text = "熟悉期：剩余 %d 周（%d/%d）" % [need - used, used, need]
	return l


func _assignment_line(emp: Dictionary) -> Label:
	var l := Label.new()
	if bool(emp.get("outsourcing", false)):
		l.text = "当前安排：外包"
		return l
	var a: Variant = emp.get("assignment")
	if not (a is Dictionary):
		l.text = "当前安排：未分配"
		return l
	var ad: Dictionary = a
	var p: Dictionary = _find_project(int(ad["project_id"]))
	var kind := str(ad["role"])
	if p.is_empty():
		l.text = "当前安排：项目已不存在"
	else:
		l.text = "当前安排：%s（%s）" % [str(p["name"]), str(ROLE_NAMES.get(kind, kind))]
	return l


func _trait_line(emp: Dictionary) -> Label:
	var l := Label.new()
	var ids: Array = emp.get("traits", [])
	if ids.is_empty():
		l.text = "特质：无"
		return l
	var parts: Array = []
	for tid in ids:
		parts.append("%s(%s)" % [str(_trait_names.get(str(tid), str(tid))), str(tid)])
	l.text = "特质：" + "、".join(parts)
	return l


func _button_row(emp: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	var assigned := emp.get("assignment") is Dictionary
	var assign := _btn("撤下" if assigned else "分配", _assign_click.bind(emp))
	if str(emp["role"]) == "director":
		assign.disabled = true
		assign.tooltip_text = "总监在立项时指定，不能另行分配"
	row.add_child(assign)
	row.add_child(_outsource_btn(emp))
	row.add_child(_btn("解雇", _fire_click.bind(emp)))
	return row


func _outsource_btn(emp: Dictionary) -> Button:
	var on := bool(emp.get("outsourcing", false))
	return _btn("外包：%s" % ("开" if on else "关"), _outsource_click.bind(emp))


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(96, 34)
	b.pressed.connect(cb)
	return b


func _assign_click(emp: Dictionary) -> void:
	if emp.get("assignment") is Dictionary:
		_unassign(emp)
	else:
		_open_assign_popup(emp)


func _open_assign_popup(emp: Dictionary) -> void:
	_assign_emp_id = int(emp["id"])
	var w := Window.new()
	w.set_title("分配项目")
	w.min_size = Vector2(380, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var proj := OptionButton.new()
	proj.custom_minimum_size = Vector2(0, 34)
	for p in GameState.projects:
		if _is_assignable(p):
			proj.add_item("%s（%s）" % [str(p["name"]), str(p["phase"])], int(p["id"]))
	var kind := OptionButton.new()
	kind.custom_minimum_size = Vector2(0, 34)
	var kinds := _work_kinds()
	for i in kinds.size():
		kind.add_item(str(ROLE_NAMES.get(str(kinds[i]), str(kinds[i]))), i)
	var cur: Variant = emp.get("assignment")
	if cur is Dictionary:
		var idx := kinds.find(str((cur as Dictionary)["role"]))
		if idx >= 0:
			kind.select(idx)
	v.add_child(_labeled("项目", proj))
	v.add_child(_labeled("角色", kind))
	var row := HBoxContainer.new()
	var okb := _btn("确认分配", _confirm_assign.bind(proj, kind))
	if proj.item_count == 0:
		okb.disabled = true
		okb.tooltip_text = "暂无可分配项目（需处于开发/测试阶段）"
	row.add_child(okb)
	row.add_child(_btn("取消", w.hide))
	v.add_child(row)
	w.add_child(v)
	w.popup_centered()


func _confirm_assign(proj: OptionButton, kind: OptionButton) -> void:
	var pid := int(proj.get_item_id(proj.selected))
	var kw := str(_work_kinds()[int(kind.get_item_id(kind.selected))])
	var r: Dictionary = Commands.assign(_assign_emp_id, pid, kw)
	if not bool(r["ok"]):
		_show_message(str(r["reason"]))
	else:
		refresh()


func _unassign(emp: Dictionary) -> void:
	var kind := "dev"
	var a: Variant = emp.get("assignment")
	if a is Dictionary:
		kind = str((a as Dictionary)["role"])
	var r: Dictionary = Commands.assign(int(emp["id"]), 0, kind)
	if not bool(r["ok"]):
		_show_message(str(r["reason"]))
	else:
		refresh()


func _outsource_click(emp: Dictionary) -> void:
	var on := not bool(emp.get("outsourcing", false))
	var r: Dictionary = Commands.set_outsource(int(emp["id"]), on)
	if not bool(r["ok"]):
		_show_message(str(r["reason"]))
	else:
		refresh()


func _fire_click(emp: Dictionary) -> void:
	var w := Window.new()
	w.set_title("解雇确认")
	w.min_size = Vector2(380, 0)
	var v := VBoxContainer.new()
	var msg := Label.new()
	msg.text = _fire_message(emp)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(msg)
	var row := HBoxContainer.new()
	row.add_child(_btn("确认解雇", _do_fire.bind(emp)))
	row.add_child(_btn("取消", w.hide))
	v.add_child(row)
	w.add_child(v)
	w.popup_centered()


func _fire_message(emp: Dictionary) -> String:
	var weeks := int(Config.get_value("balance.fire.severance_weeks", 0))
	return "确认解雇 %s？遣散费 %.2f 万（%d 周工资），解雇后不可恢复。" % [
		str(emp["name"]), _severance(emp), weeks,
	]


## 遣散费 = 周薪 × balance.fire.severance_weeks，仅展示，不参与规则。
func _severance(emp: Dictionary) -> float:
	var weeks := float(Config.get_value("balance.fire.severance_weeks", 0.0))
	return float(emp["salary"]) * weeks


func _do_fire(emp: Dictionary) -> void:
	var r: Dictionary = Commands.fire(int(emp["id"]))
	if not bool(r["ok"]):
		_show_message(str(r["reason"]))
	else:
		refresh()


func _is_assignable(p: Dictionary) -> bool:
	return str(p.get("phase", "")) in _work_phases()


## 工作类型与可分配阶段复用 balance.expert 的配置键（与 project.gd 的
## WORK_KINDS / 开发测试阶段一致），避免魔法值。
func _work_kinds() -> Array:
	var cfg: Dictionary = Config.get_value("balance.expert", {})
	return cfg.get("roles", [])


func _work_phases() -> Array:
	var cfg: Dictionary = Config.get_value("balance.expert", {})
	return cfg.get("phases", [])


func _find_project(id: int) -> Dictionary:
	for p in GameState.projects:
		if int(p.get("id", -1)) == id:
			return p
	return {}


func _labeled(title: String, widget: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = title
	row.add_child(l)
	row.add_child(widget)
	return row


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


func _build_trait_names() -> Dictionary:
	var out: Dictionary = {}
	for t in Config.get_value("traits.list", []):
		out[str(t["id"])] = str(t["name"])
	return out
