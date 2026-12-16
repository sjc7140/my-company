extends PanelContainer
## M09 §3 结算弹窗：项目进展、销售收入、支出明细、事件、属性变化五区；
## 每行可展开查看公式（取自日志的 formula 字段）。

signal closed()


var _overlay := PanelContainer.new()
var _box := VBoxContainer.new()
var _title := Label.new()
var _scroll := ScrollContainer.new()


func _ready() -> void:
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := PanelContainer.new()
	shade.add_theme_stylebox_override("panel", _dim_style())
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(shade)
	_box.set_anchors_preset(Control.PRESET_CENTER)
	_box.offset_left = -280.0
	_box.offset_top = -260.0
	_box.offset_right = 280.0
	_box.offset_bottom = 260.0
	_box.add_theme_constant_override("separation", 4)
	var holder := PanelContainer.new()
	holder.add_theme_stylebox_override("panel", _panel_style())
	holder.add_child(_box)
	_overlay.add_child(holder)
	add_child(_overlay)
	_overlay.visible = false
	_title.add_theme_font_size_override("font_size", 16)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_box.add_child(_title)
	_box.add_child(_scroll)
	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.pressed.connect(_close)
	_box.add_child(close_btn)


func show_summary() -> void:
	_title.text = "第 %d 年 第 %d 周 结算" % [GameState.year(), GameState.week_of_year()]
	for c in _scroll.get_children():
		c.queue_free()
	_build_section("project", "项目进展")
	_build_section("economy_income", "销售收入")
	_build_section("economy_expense", "支出明细")
	_build_section("event", "事件")
	_build_section("attribute", "属性变化")
	_build_flavor()
	_overlay.visible = true


## 纯展示：本周新闻 + 结算小语（不消耗 Rng）。
func _build_flavor() -> void:
	var w := GameState.week_index
	var gl: Array = Config.get_value("genres.list", [])
	var g := str(gl[posmod(w, gl.size())]) if not gl.is_empty() else ""
	var vars := {"genre": str(Config.get_value("genres.names." + g, g)), "company": str(GameState.company.get("name", "本公司"))}
	for line in ["【行业快讯】" + TextDB.pick_stable("news", "industry", w, vars),
			"【市场】" + TextDB.pick_stable("news", "genre_hot" if Systems.market.heat_of(g) >= 1.0 else "genre_cold", w, vars),
			TextDB.pick_stable("tips", "week_end", w, vars)]:
		var l := Label.new()
		l.text = str(line)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_scroll.add_child(l)


func _build_section(cat: String, heading: String) -> void:
	var h := Label.new()
	h.text = heading
	h.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	_scroll.add_child(h)
	var rows := 0
	for entry in _entries_of(cat):
		rows += _add_row(entry)
	if rows == 0:
		rows += _add_row({"text": "（无）", "formula": ""})
		rows -= 1


func _add_row(entry: Dictionary) -> int:
	var btn := Button.new()
	btn.text = "%s：%s" % [entry.get("category", ""), str(entry.get("text", ""))]
	var value: Variant = entry.get("value", null)
	if value != null:
		btn.text += "（%s）" % str(value)
	var formula_label := Label.new()
	formula_label.text = str(entry.get("formula", ""))
	formula_label.visible = false
	var expand := btn.text.contains("（")
	btn.disabled = not expand
	btn.pressed.connect(_make_toggle(formula_label, expand))
	_scroll.add_child(btn)
	_scroll.add_child(formula_label)
	return 1


func _make_toggle(label: Label, enabled: bool) -> Callable:
	return func():
		if not enabled:
			return
		label.visible = not label.visible


func _entries_of(cat: String) -> Array:
	var w := GameState.weekly_summary.size() - 1
	var settled: int = int(GameState.weekly_summary[w].get("week", 0)) if w >= 0 else 0
	var out: Array = []
	for entry in GameState.log:
		if int(entry.get("week", 0)) != settled or int(entry.get("week", 0)) <= 0:
			continue
		var category := str(entry.get("category", ""))
		match cat:
			"project":
				if category == "project":
					out.append(entry)
			"economy_income":
				if category == "economy" and str(entry.get("text", "")).contains("收入"):
					out.append(entry)
			"economy_expense":
				if category == "economy" and not str(entry.get("text", "")).contains("收入"):
					out.append(entry)
			"event":
				if category == "event" or category == "award":
					out.append(entry)
			"attribute":
				if category == "reputation" or category == "audit" or category == "market":
					out.append(entry)
	return out


func _add_close() -> void:
	var btn := Button.new()
	btn.text = "关闭"
	btn.pressed.connect(_close)
	_box.add_child(btn)


func _close() -> void:
	_overlay.visible = false
	closed.emit()


func _panel_style() -> StyleBox:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.17, 0.20)
	sb.set_border_width_all(2)
	sb.border_color = Color(0.45, 0.55, 0.70)
	return sb


func _dim_style() -> StyleBox:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.55)
	return sb
