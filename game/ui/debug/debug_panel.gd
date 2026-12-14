extends Control
## M10 §3 调试面板（仅 debug 构建显示，F12 开关）：加资金、设置属性、跳到第 N 周、
## 生成指定品质项目并直接上线、查看真实能力/Bug、rng 日志、导出状态 JSON。

const PANEL_W := 460
const PANEL_H := 520


var _box := VBoxContainer.new()
var _cash := Label.new()
var _seed_in := LineEdit.new()
var _week_in := LineEdit.new()
var _quality_in := LineEdit.new()


func _ready() -> void:
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.4)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	_box.set_anchors_preset(Control.PRESET_CENTER)
	_box.offset_left = -PANEL_W / 2.0
	_box.offset_top = -PANEL_H / 2.0
	_box.offset_right = PANEL_W / 2.0
	_box.offset_bottom = PANEL_H / 2.0
	_box.add_theme_constant_override("separation", 4)
	var holder := PanelContainer.new()
	holder.add_theme_stylebox_override("panel", _panel_style())
	holder.add_child(_box)
	add_child(holder)
	_fields()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F12:
		visible = not visible


func _panel_style() -> StyleBox:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.15, 0.95)
	sb.set_border_width_all(2)
	sb.border_color = Color(0.35, 0.55, 0.85)
	return sb


func _label_row(text: String) -> Label:
	var l := Label.new()
	l.text = text
	_box.add_child(l)
	return l


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	_box.add_child(b)
	return b


func _fields() -> void:
	_cash = _label_row("现金：见下")
	_box.add_child(_label_row("加资金（万）"))
	var cash_in := LineEdit.new()
	cash_in.placeholder = "100"
	_box.add_child(cash_in)
	_btn("加资金", func(): _add_cash(cash_in.text))
	_box.add_child(_label_row("设置属性 fame/rep/corp/favor（逗号分隔）"))
	var attr_in := LineEdit.new()
	attr_in.placeholder = "10,50,50,60"
	_box.add_child(attr_in)
	_btn("设置属性", func(): _set_attrs(attr_in.text))
	_box.add_child(_label_row("跳到第 N 周（循环 end_week，不跳结算）"))
	_week_in.placeholder = "104"
	_box.add_child(_week_in)
	_btn("跳转", func(): _jump_week(_week_in.text))
	_box.add_child(_label_row("生成指定品质的项目并直接上线"))
	_quality_in.placeholder = "80"
	_box.add_child(_quality_in)
	_btn("生成并上线", func(): _make_quality_project(_quality_in.text))
	_btn("查看真实能力/Bug", func(): _show_truth())
	_btn("查看 rng 日志", func(): _show_rng())
	_btn("导出状态 JSON", func(): _export_json())


func _add_cash(text: String) -> void:
	GameState.company["cash"] = float(GameState.company["cash"]) + float(text)
	GameState.state_changed.emit()
	_cash.text = "现金：%.1f 万" % float(GameState.company["cash"])


func _set_attrs(text: String) -> void:
	var parts := text.split(",")
	var keys := ["fame", "reputation", "corp_rating", "father_favor"]
	for i in mini(parts.size(), keys.size()):
		GameState.company[keys[i]] = float(parts[i])
	GameState.state_changed.emit()


func _jump_week(text: String) -> void:
	var target := int(text)
	var guard := 0
	while GameState.week_index < target and GameState.phase == "playing" and guard < 600:
		var r: Dictionary = Commands.end_week()
		if not bool(r["ok"]):
			break
		guard += 1
	GameState.state_changed.emit()


func _make_quality_project(text: String) -> void:
	var q_target := float(text)
	var d: Dictionary = {}
	for e in GameState.employees:
		if e["role"] == "director":
			d = e
	if d.is_empty():
		return
	var r: Dictionary = Commands.create_project("调试之作", str(d.get("director_genres", [])[0]), "S", int(d["id"]))
	if not bool(r["ok"]):
		GameState.log.append({"week": GameState.week_index, "category": "debug", "text": "调试立项失败：%s" % str(r.get("reason", ""))})
		return
	var pid := int(r["project_id"])
	for e in GameState.employees:
		if e["role"] in ["dev", "art", "qa"] and e.get("assignment") == null:
			Commands.assign(int(e["id"]), pid, str(e["role"]))
	Commands.set_overtime(pid, true)
	var guard := 0
	while GameState.projects[GameState.projects.size() - 1]["phase"] != "ready" and guard < 600:
		var rr: Dictionary = Commands.end_week()
		if not bool(rr["ok"]):
			break
		guard += 1
	Commands.launch(pid, "standard", 0.0, "indie")
	GameState.state_changed.emit()


func _show_truth() -> void:
	var lines: Array = []
	for e in GameState.employees:
		var a: Variant = e.get("assignment")
		lines.append("%s：真实能力 %d，分配 %s" % [str(e["name"]), int(e["ability"]), str(a) if a is Dictionary else "无"])
	for p in GameState.projects:
		lines.append("%s：真实进度 %.1f%%，Bug %d/%d" % [str(p["name"]),
			float(p["dev_done"]) / float(p["dev_need"]) * 100.0, int(p["bug_fixed"]), int(p["bug_total"])])
	GameState.log.append({"week": GameState.week_index, "category": "debug", "text": "\n".join(lines)})


func _show_rng() -> void:
	var lines: Array = []
	for row in Rng.draw_log:
		lines.append(str(row))
	GameState.log.append({"week": GameState.week_index, "category": "debug", "text": "rng 日志 %d 条" % lines.size()})


func _export_json() -> void:
	var path := "user://debug_state.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(GameState.to_dict(), "  "))
	f.close()
	GameState.log.append({"week": GameState.week_index, "category": "debug", "text": "状态已导出到 %s" % path})
