extends PanelContainer
## M09 事件选择弹窗：随机事件带选项时弹出（M07 §3）。
## 只读 GameState.pending_choice，选择经 Commands.resolve_choice 落地。

signal closed()

## events.json 的 choice 只有效果没有文案，常见选项的兜底标签。
const OPTION_LABELS := {"raise": "加薪挽留", "release": "放手离职"}

var _overlay := PanelContainer.new()
var _box := VBoxContainer.new()
var _title := Label.new()
var _status := Label.new()
var _rows := VBoxContainer.new()


func _ready() -> void:
	_build_shell()
	_overlay.visible = false


func show_event() -> void:
	var pc: Variant = GameState.pending_choice
	if not (pc is Dictionary and str(pc.get("type", "")) == "event"):
		_title.text = "提示"
		_status.text = "当前没有待处理的事件"
		_rebuild_body()
		_overlay.visible = true
		return
	var ev_id := str(pc.get("event_id", ""))
	_rebuild_body()
	var vars := _vars(pc)
	_title.text = "突发事件：%s" % TextDB.pick("events", ev_id + ".title", vars, _event_name(ev_id))
	_status.text = TextDB.pick("events", ev_id + ".desc", vars, "")
	for opt in (pc.get("options", []) as Array):
		_add_option_button(ev_id, str(opt))
	_add_close()
	_overlay.visible = true


func _event_name(id: String) -> String:
	var ev: Dictionary = Systems.event.find_def(id)
	return str(ev.get("name", id)) if not ev.is_empty() else id


func _vars(pc: Dictionary) -> Dictionary:
	var v := {"company": str(GameState.company.get("name", "本公司"))}
	for e in GameState.employees:
		if int(e["id"]) == int(pc.get("emp_id", -1)):
			v["emp"] = str(e["name"])
	return v


func _option_label(id: String, option: String) -> String:
	var ev: Dictionary = Systems.event.find_def(id)
	var choice: Dictionary = ev.get("choice", {}) if not ev.is_empty() else {}
	var v: Variant = choice.get(option, null)
	if v is String and not str(v).is_empty():
		return str(v)
	if TextDB.has_pool("events", "%s.%s" % [id, option]):
		return TextDB.pool("events", "%s.%s" % [id, option])[0]
	return str(OPTION_LABELS.get(option, option))


func _add_option_button(id: String, option: String) -> void:
	var btn := Button.new()
	btn.text = _option_label(id, option)
	btn.custom_minimum_size = Vector2(320, 0)
	btn.pressed.connect(_make_resolve(option))
	_rows.add_child(btn)


func _make_resolve(option: String) -> Callable:
	return func():
		var r: Dictionary = Commands.resolve_choice(option)
		if bool(r.get("ok", false)):
			_overlay.visible = false
			closed.emit()
		else:
			_status.text = str(r.get("reason", "选择失败"))


func _add_close() -> void:
	var btn := Button.new()
	btn.text = "关闭"
	btn.pressed.connect(_close)
	_box.add_child(btn)


func _close() -> void:
	_overlay.visible = false
	closed.emit()


func _rebuild_body() -> void:
	for c in _rows.get_children():
		c.queue_free()
	for c in _box.get_children():
		if c != _title and c != _status and c != _rows:
			c.queue_free()


func _build_shell() -> void:
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := PanelContainer.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_theme_stylebox_override("panel", _dim_style())
	_overlay.add_child(shade)
	_box.set_anchors_preset(Control.PRESET_CENTER)
	_box.offset_left = -300.0
	_box.offset_top = -240.0
	_box.offset_right = 300.0
	_box.offset_bottom = 240.0
	_box.add_theme_constant_override("separation", 10)
	var holder := PanelContainer.new()
	holder.add_theme_stylebox_override("panel", _panel_style())
	holder.add_child(_box)
	_overlay.add_child(holder)
	add_child(_overlay)
	_title.add_theme_font_size_override("font_size", 18)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 13)
	_rows.add_theme_constant_override("separation", 8)
	_box.add_child(_title)
	_box.add_child(_status)
	_box.add_child(_rows)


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
