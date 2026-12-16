extends PanelContainer
## M09 失败/通关弹窗：GameState.game_over / game_won 时弹出（M06 §6/§7）。
## 重启不由本弹窗执行，只发射 restart 信号，由 main.gd 处理。

signal restart()

const GRADE_TEXT := {"S": "S 级 · 神作", "A": "A 级 · 佳作", "B": "B 级 · 良好",
	"C": "C 级 · 平庸", "D": "D 级 · 遗憾"}
const ENDING_TEXT := {"both": "商业与口碑双收", "commercial": "商业上的成功",
	"quality": "口碑上的佳作", "none": "平凡收场"}

var _overlay := PanelContainer.new()
var _box := VBoxContainer.new()
var _title := Label.new()
var _rows := VBoxContainer.new()


func _ready() -> void:
	_build_shell()
	_overlay.visible = false


func show_over(reason: String) -> void:
	_rebuild_body()
	_title.text = "经营失败"
	_add_line(_lose_text(reason))
	_add_line("父亲：「%s」" % TextDB.pick_stable("father", "ending_bad", GameState.week_index))
	_add_line("别灰心：下一局先稳住现金流，再谈扩张。")
	_add_buttons()


func show_victory(result: Dictionary) -> void:
	_rebuild_body()
	_title.text = "通关结算"
	_add_line("父亲：「%s」" % TextDB.pick_stable("father", "ending_good", GameState.week_index))
	_add_line("总分：%.1f" % float(result.get("score", 0.0)))
	_add_line("评级：%s" % _grade_text(str(result.get("grade", "D"))))
	_add_line("结局：%s" % _ending_text(str(result.get("ending_tag", "none"))))
	_add_line("通过审核：%d 次；累计获奖：%d 款" % [
		int(result.get("audits_passed", 0)), int(result.get("awards", 0))])
	_add_buttons()


func _lose_text(reason: String) -> String:
	match reason:
		"bankrupt":
			return "资金链断裂，公司破产清算。"
		"audit_fail":
			return "连续 %d 次审核未通过，父亲不再信任你。" % int(Config.get_value("father.max_fails", 3))
		"father_zero":
			return "父亲好感归零，你们彻底决裂。"
	return "经营失败：%s" % reason


func _grade_text(grade: String) -> String:
	return str(GRADE_TEXT.get(grade, grade))


func _ending_text(tag: String) -> String:
	return str(ENDING_TEXT.get(tag, tag))


func _add_buttons() -> void:
	var again := Button.new()
	again.text = "重新开始"
	again.custom_minimum_size = Vector2(140, 0)
	again.pressed.connect(_on_restart)
	_box.add_child(again)
	var close := Button.new()
	close.text = "关闭"
	close.custom_minimum_size = Vector2(140, 0)
	close.pressed.connect(_close)
	_box.add_child(close)


func _on_restart() -> void:
	_overlay.visible = false
	restart.emit()


func _close() -> void:
	_overlay.visible = false


func _add_line(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color(0.85, 0.90, 1.0))
	_rows.add_child(label)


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
	_box.offset_left = -300.0
	_box.offset_top = -220.0
	_box.offset_right = 300.0
	_box.offset_bottom = 220.0
	_box.add_theme_constant_override("separation", 8)
	var holder := PanelContainer.new()
	holder.add_theme_stylebox_override("panel", _panel_style())
	holder.add_child(_box)
	_overlay.add_child(holder)
	add_child(_overlay)
	_title.add_theme_font_size_override("font_size", 20)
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
