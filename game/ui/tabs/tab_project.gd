extends Control
## M09 §2 项目页签：项目列表、新建项目表单、人员配置、上线入口与销售曲线。
## main.gd 以 load("res://ui/tabs/tab_project.gd").new() 挂载到 TabContainer，
## 并在 GameState.state_changed 时调用 refresh()（本函数会先清空旧子节点再重建）。
## 上线入口：main.gd 可给 launch_panel 赋值，或连接 launch_requested 信号后调用 launch_panel.show_for(id)。

signal launch_requested(project_id: int)

const WORK_KINDS: Array = ["dev", "art", "qa"]
const WORK_LABELS: Dictionary = {"dev": "开发", "art": "美术", "qa": "测试"}
const PHASE_LABELS: Dictionary = {
	"prep": "筹备", "dev": "开发", "test": "测试", "ready": "待上线", "live": "已上线", "ended": "已结束",
}
const ROLE_LABELS: Dictionary = {"dev": "开发", "art": "美术", "qa": "测试", "hr": "人事", "market": "市场"}
const WORK_PHASES: Array = ["dev", "test"]
const ENDED_PHASES: Array = ["live", "ended"]
const OVER_CAP_COLOR := Color(1.0, 0.85, 0.2)
const BAR_COLOR := Color(0.3, 0.6, 1.0)
const CHART_HEIGHT := 120.0
const BAR_WIDTH := 28.0
const BAR_MIN_HEIGHT := 4.0
const PCT_BASE := 100.0

var selected_id: int = -1
var form_open: bool = false
## main.gd 注入的上线面板（可选）；未注入时走 launch_requested 信号。
var launch_panel: PanelContainer = null
var _form_name: LineEdit = null
var _form_genre: OptionButton = null
var _form_size: OptionButton = null
var _form_director: OptionButton = null
var _err_dialog: AcceptDialog = null


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	refresh()


func refresh() -> void:
	_clear()
	var root := VBoxContainer.new()
	root.set_anchors_preset(PRESET_FULL_RECT)
	add_child(root)
	_build_top_bar(root)
	if form_open:
		_build_form(root)
	_build_project_list(root)
	_build_detail(root)


func _clear() -> void:
	for child in get_children():
		remove_child(child)
		child.free()


# ================= 顶栏与新建表单 =================
func _build_top_bar(parent: Control) -> void:
	var bar := HBoxContainer.new()
	parent.add_child(bar)
	bar.add_child(_label("项目管理"))
	bar.add_child(_spacer())
	var new_btn := Button.new()
	new_btn.text = "新建项目"
	new_btn.pressed.connect(_on_new_project_pressed)
	bar.add_child(new_btn)


func _build_form(parent: Control) -> void:
	var box := VBoxContainer.new()
	parent.add_child(box)
	box.add_child(_label("新建项目"))
	_form_name = LineEdit.new()
	_form_name.placeholder_text = "项目名称"
	box.add_child(_form_name)
	var rnd := Button.new()
	rnd.text = "随机取名"
	rnd.pressed.connect(_on_random_name)
	box.add_child(rnd)
	_form_genre = _option_button(_genre_pairs(), "")
	box.add_child(_field("类型", _form_genre))
	_form_size = _option_button(_size_pairs(), "")
	box.add_child(_field("体量", _form_size))
	_form_director = _option_button(_director_pairs(), "")
	box.add_child(_field("总监", _form_director))
	var row := HBoxContainer.new()
	box.add_child(row)
	var create := Button.new()
	create.text = "创建"
	create.pressed.connect(_on_create_pressed)
	row.add_child(create)
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.pressed.connect(_on_new_project_pressed)
	row.add_child(cancel)


func _on_new_project_pressed() -> void:
	form_open = not form_open
	refresh()


var _name_seq := 0


## 按当前类型从 project_names 取名（不消耗 Rng）。
func _on_random_name() -> void:
	_name_seq += 1
	var g := str(_form_genre.get_item_metadata(_form_genre.selected)) if _form_genre.selected >= 0 else ""
	var n: String = TextDB.pick_stable("projects", "genre." + g, GameState.week_index * 97 + _name_seq)
	if n.is_empty():
		n = TextDB.pick_stable("projects", "prefix", _name_seq) + TextDB.pick_stable("projects", "suffix", _name_seq * 7)
	_form_name.text = n


func _on_create_pressed() -> void:
	var name := _form_name.text.strip_edges()
	var genre := str(_form_genre.get_selected_metadata())
	var size := str(_form_size.get_selected_metadata())
	var director := int(_form_director.get_selected_metadata())
	var r: Dictionary = Commands.create_project(name, genre, size, director)
	if not bool(r["ok"]):
		_popup_error(str(r["reason"]))
		return
	form_open = false
	refresh()


# ================= 项目列表 =================
func _build_project_list(parent: Control) -> void:
	parent.add_child(_label("项目列表"))
	if GameState.projects.is_empty():
		parent.add_child(_label("暂无项目，点击「新建项目」开始立项"))
		return
	for p in GameState.projects:
		_build_project_row(parent, p)


func _build_project_row(parent: Control, p: Dictionary) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var b := Button.new()
	b.text = str(p["name"])
	b.toggle_mode = true
	b.button_pressed = int(p["id"]) == selected_id
	b.pressed.connect(_on_project_pressed.bind(int(p["id"])))
	row.add_child(b)
	row.add_child(_label("类型：" + _genre_label(str(p["genre"]))))
	row.add_child(_label("体量：" + str(p["size"])))
	row.add_child(_label("阶段：" + _phase_label(str(p["phase"]))))
	row.add_child(_reported_label(p))
	if _show_real_progress():
		row.add_child(_real_label(p))
	if not p.get("launch", {}).is_empty():
		row.add_child(_label("累计收入：%.1f 万" % float(p["revenue_total"])))


func _on_project_pressed(id: int) -> void:
	selected_id = id
	refresh()


func _reported_label(p: Dictionary) -> Label:
	var rp: Dictionary = p.get("reported_progress", {})
	return _label("汇报进度：开发 %.0f%% / 美术 %.0f%%" % [
		float(rp.get("dev", 0.0)) * PCT_BASE, float(rp.get("art", 0.0)) * PCT_BASE])


func _real_label(p: Dictionary) -> Label:
	var d_need := maxf(float(p.get("dev_need", 0.0)), 1.0)
	var a_need := maxf(float(p.get("art_need", 0.0)), 1.0)
	return _label("真实进度：开发 %.0f%% / 美术 %.0f%%" % [
		float(p.get("dev_done", 0.0)) / d_need * PCT_BASE,
		float(p.get("art_done", 0.0)) / a_need * PCT_BASE])


func _show_real_progress() -> bool:
	return bool(Config.get_value("debug.show_real_progress", false))


# ================= 详情：人员配置 =================
func _build_detail(parent: Control) -> void:
	var p: Dictionary = _selected_project()
	if p.is_empty():
		parent.add_child(_label("选择一个项目查看人员配置"))
		return
	var box := VBoxContainer.new()
	parent.add_child(box)
	box.add_child(_label("项目详情：" + str(p["name"])))
	box.add_child(_label("阶段：" + _phase_label(str(p["phase"]))))
	for kind in WORK_KINDS:
		_build_staff_group(box, p, str(kind))
	_build_launch_controls(box, p)
	if not p.get("launch", {}).is_empty():
		_build_sales_panel(box, p)


func _build_staff_group(parent: Control, p: Dictionary, kind: String) -> void:
	var cap_n := int(Systems.project.cap(p, kind))
	var cur := int(Systems.project.members(p, kind).size())
	var head := Label.new()
	head.text = "%s 当前 %d/%d" % [str(WORK_LABELS[kind]), cur, cap_n]
	if cur > cap_n:
		head.modulate = OVER_CAP_COLOR
	parent.add_child(head)
	var pool := _assignable_employees()
	if pool.is_empty():
		parent.add_child(_label("（无可分配员工）"))
		return
	for e in pool:
		_build_staff_row(parent, kind, e)


func _build_staff_row(parent: Control, kind: String, e: Dictionary) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	row.add_child(_label("%s（%s·能力 %d）" % [
		str(e["name"]), str(ROLE_LABELS.get(str(e["role"]), str(e["role"]))), int(e["ability"])]))
	var btn := Button.new()
	btn.text = "分配到%s" % str(WORK_LABELS[kind])
	btn.pressed.connect(_on_assign_pressed.bind(int(e["id"]), kind))
	row.add_child(btn)


func _assignable_employees() -> Array:
	var out: Array = []
	for e in GameState.employees:
		if str(e["role"]) == "director":
			continue
		if e.get("assignment") is Dictionary:
			continue
		out.append(e)
	return out


func _on_assign_pressed(emp_id: int, kind: String) -> void:
	var r: Dictionary = Commands.assign(emp_id, selected_id, kind)
	if not bool(r["ok"]):
		_popup_error(str(r["reason"]))
		return
	refresh()


# ================= 详情：加班与上线 =================
func _build_launch_controls(parent: Control, p: Dictionary) -> void:
	var ot := Button.new()
	ot.text = "加班：开" if bool(p["overtime"]) else "加班：关"
	ot.disabled = not (str(p["phase"]) in WORK_PHASES)
	ot.tooltip_text = "项目需在开发或测试阶段才能设置加班" if ot.disabled else ""
	ot.pressed.connect(_on_overtime_pressed.bind(int(p["id"])))
	parent.add_child(ot)
	var lb := Button.new()
	lb.text = "上线"
	lb.disabled = str(p["phase"]) != "ready"
	lb.tooltip_text = "项目需完成测试进入 ready 阶段才能上线" if lb.disabled else ""
	lb.pressed.connect(_on_launch_pressed.bind(int(p["id"])))
	parent.add_child(lb)


func _on_overtime_pressed(project_id: int) -> void:
	var p: Dictionary = Systems.project.find(project_id)
	if p.is_empty():
		return
	var r: Dictionary = Commands.set_overtime(project_id, not bool(p["overtime"]))
	if not bool(r["ok"]):
		_popup_error(str(r["reason"]))
		return
	refresh()


func _on_launch_pressed(project_id: int) -> void:
	if launch_panel != null:
		launch_panel.show_for(project_id)
	else:
		launch_requested.emit(project_id)


# ================= 详情：已上线销售表现 =================
func _build_sales_panel(parent: Control, p: Dictionary) -> void:
	parent.add_child(_label("销售表现"))
	_build_sales_chart(parent, int(p["id"]))
	_build_finance_summary(parent, p)
	_build_launch_info(parent, p)
	_build_comments(parent, p)


## 玩家社区评论（纯展示，按品质档 + 类型稳定抽取）。
func _build_comments(parent: Control, p: Dictionary) -> void:
	var l: Dictionary = p.get("launch", {})
	var q := float(l.get("quality", 0.0))
	var id := int(p["id"])
	var keys: Array = [_comment_tier(q), _comment_tier(q), "genre." + str(p.get("genre", ""))]
	if float(l.get("bug_ratio", 0.0)) > float(Config.get_value("balance.reputation.bug_ratio_bad", 1.0)):
		keys.append("bug_many")
	parent.add_child(_label("玩家社区评论"))
	var vars := {"project": str(p.get("name", "")), "genre": _genre_label(str(p.get("genre", "")))}
	for i in keys.size():
		var txt: String = TextDB.pick_stable("comments", str(keys[i]), id * 31 + i, vars)
		if txt.is_empty():
			continue
		var nick: String = TextDB.pick_stable("comments", "nick", id * 17 + i)
		var lb := _label("「%s」%s" % [nick, txt])
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		parent.add_child(lb)


func _comment_tier(q: float) -> String:
	for row in [[85.0, "q_masterpiece"], [70.0, "q_good"], [55.0, "q_ok"], [40.0, "q_bad"]]:
		if q >= float(row[0]):
			return str(row[1])
	return "q_trash"


func _build_sales_chart(parent: Control, project_id: int) -> void:
	var data := _sales_by_week(project_id)
	if data.is_empty():
		parent.add_child(_label("暂无销售收入记录"))
		return
	var weeks: Array = data.keys()
	weeks.sort()
	var max_v := 0.0
	for w in weeks:
		max_v = maxf(max_v, float(data[w]))
	var chart := HBoxContainer.new()
	parent.add_child(chart)
	for w in weeks:
		chart.add_child(_sales_column(int(w), float(data[w]), max_v))


func _sales_column(week: int, value: float, max_v: float) -> Control:
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(0, CHART_HEIGHT)
	col.alignment = BoxContainer.ALIGNMENT_END
	var bar := ColorRect.new()
	bar.color = BAR_COLOR
	var h := maxf(BAR_MIN_HEIGHT, value / max_v * CHART_HEIGHT) if max_v > 0.0 else BAR_MIN_HEIGHT
	bar.custom_minimum_size = Vector2(BAR_WIDTH, h)
	col.add_child(bar)
	col.add_child(_label("第%d周" % week))
	return col


func _sales_by_week(project_id: int) -> Dictionary:
	var out: Dictionary = {}
	for e in GameState.ledger:
		if str(e["type"]) != "income" or str(e["category"]) != "sales":
			continue
		if int(e.get("ref_id", 0)) != project_id:
			continue
		var w := int(e["week"])
		out[w] = float(out.get(w, 0.0)) + float(e["amount"])
	return out


func _build_finance_summary(parent: Control, p: Dictionary) -> void:
	var rev := float(p.get("revenue_total", 0.0))
	var inv := float(p.get("invest_total", 0.0))
	var roi := (rev - inv) / inv * PCT_BASE if inv > 0.0 else 0.0
	parent.add_child(_label("累计收入：%.1f 万" % rev))
	parent.add_child(_label("累计投入：%.1f 万" % inv))
	parent.add_child(_label("回报率：%s%.1f%%" % ["+" if roi >= 0.0 else "", roi]))


func _build_launch_info(parent: Control, p: Dictionary) -> void:
	var l: Dictionary = p.get("launch", {})
	var ch: String = str(Config.get_value("channels.%s.name" % str(l.get("channel", "")), str(l.get("channel", ""))))
	var tier: String = str(Config.get_value("pricing.%s.name" % str(l.get("price_tier", "")), str(l.get("price_tier", ""))))
	parent.add_child(_label("上线信息：%s · %s · 品质 %.1f · 首周销量 %d" % [
		str(ch), str(tier), float(l.get("quality", 0.0)), int(l.get("first_sales", 0))]))


# ================= 通用控件助手 =================
func _selected_project() -> Dictionary:
	for p in GameState.projects:
		if int(p["id"]) == selected_id:
			return p
	return {}


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _spacer() -> Control:
	var s := Control.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return s


func _field(caption: String, control: Control) -> Control:
	var row := HBoxContainer.new()
	row.add_child(_label(caption))
	row.add_child(control)
	return row


func _option_button(pairs: Array, current: String) -> OptionButton:
	var box := OptionButton.new()
	var cur_idx := -1
	for i in pairs.size():
		var pair: Array = pairs[i]
		box.add_item(str(pair[0]))
		box.set_item_metadata(i, pair[1])
		if str(pair[1]) == current:
			cur_idx = i
	if cur_idx >= 0:
		box.selected = cur_idx
	elif box.item_count > 0:
		box.selected = 0
	return box


func _genre_pairs() -> Array:
	var out: Array = []
	var names: Dictionary = Config.get_value("genres.names", {})
	for g in Config.get_value("genres.list", []):
		out.append([str(names.get(str(g), str(g))) + "（" + str(g) + "）", str(g)])
	return out


func _genre_label(genre: String) -> String:
	var names: Dictionary = Config.get_value("genres.names", {})
	return str(names.get(genre, genre))


func _size_pairs() -> Array:
	var out: Array = []
	var all: Dictionary = Config.get_value("project_sizes", {})
	for k in all.keys():
		var v: Variant = all[k]
		if v is Dictionary and (v as Dictionary).has("dev_need"):
			out.append([str(k), str(k), float((v as Dictionary)["dev_need"])])
	out.sort_custom(func(a, b): return float(a[2]) < float(b[2]))
	var plain: Array = []
	for row in out:
		plain.append([str(row[0]), str(row[1])])
	return plain


func _director_pairs() -> Array:
	var out: Array = []
	for e in GameState.employees:
		if str(e["role"]) != "director":
			continue
		var busy := false
		for p in GameState.projects:
			if int(p["director_id"]) == int(e["id"]) and str(p["phase"]) not in ENDED_PHASES:
				busy = true
		var tag := "" if not busy else "（已负责未上线项目）"
		out.append(["%s（能力 %d）%s" % [str(e["name"]), int(e["ability"]), tag], int(e["id"])])
	return out


func _phase_label(phase: String) -> String:
	return str(PHASE_LABELS.get(phase, phase))


func _popup_error(text: String) -> void:
	if _err_dialog == null or not _err_dialog.is_inside_tree():
		_err_dialog = AcceptDialog.new()
		_err_dialog.title = "操作失败"
		_err_dialog.ok_button_text = "知道了"
		add_child(_err_dialog)
	_err_dialog.dialog_text = text
	_err_dialog.popup_centered()
