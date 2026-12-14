extends PanelContainer
## M09 年度大奖弹窗：每年第 52 周在审核前展示获奖结果（M08 §2）。

signal closed()

var _overlay := PanelContainer.new()
var _box := VBoxContainer.new()
var _title := Label.new()
var _rows := VBoxContainer.new()


func _ready() -> void:
	_build_shell()
	_overlay.visible = false


func show_awards(awards: Array) -> void:
	_rebuild_body()
	_title.text = "第 %d 年度大奖揭晓" % GameState.year()
	if awards.is_empty():
		_add_line("今年没有作品入围大奖，继续努力。")
	else:
		for a in awards:
			_add_award_row(a)
	var btn := Button.new()
	btn.text = "知道了"
	btn.custom_minimum_size = Vector2(160, 0)
	btn.pressed.connect(_close)
	_box.add_child(btn)
	_overlay.visible = true


func _add_award_row(a: Dictionary) -> void:
	_add_line("%s —— %s" % [str(a.get("name", "未知项目")), _award_label(str(a.get("award", "")))])
	_add_line("　品质 %.1f；加成：%s" % [float(a.get("quality", 0.0)), _bonus_text()])


func _award_label(award: String) -> String:
	return "年度精品" if award == "best" else "年度独立作品"


func _bonus_text() -> String:
	var fa: Dictionary = Config.get_value("father.award", {})
	return "知名度 +%d、声誉 +%d、父亲好感 +%d、长尾销量 ×%.2f" % [
		int(fa.get("fame_add", 0)), int(fa.get("rep_add", 0)),
		int(fa.get("favor_add", 0)), float(fa.get("tail_mult", 1.0))]


func _add_line(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color(0.85, 0.90, 1.0))
	_rows.add_child(label)


func _close() -> void:
	_overlay.visible = false
	closed.emit()


func _rebuild_body() -> void:
	for c in _rows.get_children():
		c.queue_free()
	for c in _box.get_children():
		if c != _title and c != _rows:
			c.queue_free()


func _build_shell() -> void:
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := PanelContainer.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_theme_stylebox_override("panel", _dim_style())
	_overlay.add_child(shade)
	_box.set_anchors_preset(Control.PRESET_CENTER)
	_box.offset_left = -320.0
	_box.offset_top = -220.0
	_box.offset_right = 320.0
	_box.offset_bottom = 220.0
	_box.add_theme_constant_override("separation", 8)
	var holder := PanelContainer.new()
	holder.add_theme_stylebox_override("panel", _panel_style())
	holder.add_child(_box)
	_overlay.add_child(holder)
	add_child(_overlay)
	_title.add_theme_font_size_override("font_size", 18)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rows.add_theme_constant_override("separation", 6)
	_box.add_child(_title)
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
