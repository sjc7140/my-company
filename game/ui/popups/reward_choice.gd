extends PanelContainer
## M09 奖励三选一弹窗：父亲审核通过时弹出（M06 §4）。
## 只读 GameState.pending_choice，选择经 Commands.choose_reward 落地。

signal closed()

## father.json rewards 暂无 name 键时的兜底名称（数值一律读配置）。
const NAMES := {"cash": "现金资助", "talent": "人才推荐", "boost": "产能提升"}

var _overlay := PanelContainer.new()
var _box := VBoxContainer.new()
var _title := Label.new()
var _status := Label.new()
var _rows := VBoxContainer.new()


func _ready() -> void:
	_build_shell()
	_overlay.visible = false


func show_reward() -> void:
	var pc: Variant = GameState.pending_choice
	if not (pc is Dictionary and str(pc.get("type", "")) == "reward"):
		_title.text = "提示"
		_status.text = "当前没有待选择的奖励"
		_rebuild_body()
		_overlay.visible = true
		return
	_rebuild_body()
	_title.text = "父亲审核通过！请三选一"
	_status.text = "父亲：「%s」" % TextDB.pick_stable("father", "reward", GameState.week_index)
	for opt in (pc.get("options", []) as Array):
		_add_reward_button(str(opt))
	_add_close()
	_overlay.visible = true


func _add_reward_button(id: String) -> void:
	var btn := Button.new()
	btn.text = _reward_text(id)
	btn.custom_minimum_size = Vector2(320, 0)
	btn.pressed.connect(_make_choose(id))
	_rows.add_child(btn)


func _make_choose(id: String) -> Callable:
	return func():
		var r: Dictionary = Commands.choose_reward(id)
		if bool(r.get("ok", false)):
			_overlay.visible = false
			closed.emit()
		else:
			_status.text = str(r.get("reason", "选择失败"))


func _reward_text(id: String) -> String:
	var r: Dictionary = Config.get_value("father.rewards." + id, {})
	var name := str(r.get("name", NAMES.get(id, id)))
	return "%s：%s" % [name, _reward_desc(id, r)]


func _reward_desc(id: String, r: Dictionary) -> String:
	match id:
		"cash":
			return "获得 %d 万现金资助" % int(r.get("amount", 0))
		"talent":
			return "获得 %s 稀有人才一名（能力 %d–%d，%d 周内有效）" % [
				str(r.get("rarity", "white")), int(r.get("ability_min", 0)),
				int(r.get("ability_max", 0)), int(r.get("keep_weeks", 0))]
		"boost":
			return "全员产能 ×%.2f，持续 %d 周" % [float(r.get("mult", 1.0)), int(r.get("weeks", 0))]
	return "获得奖励：%s" % id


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
