extends Control
## M09 §1 TopBar：年/周、资金（红色预警）、预计净流量、知名度、声誉、风评、父亲好感、
## 下次审核+预估分、[结束本周]。只读 GameState，预估值调 Systems 接口。

signal end_week_pressed()


var _year_week := Label.new()
var _cash := Label.new()
var _flow := Label.new()
var _fame := Label.new()
var _rep := Label.new()
var _corp := Label.new()
var _favor := Label.new()
var _audit := Label.new()
var _end_btn := Button.new()


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.13, 0.16)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8.0
	row.offset_top = 6.0
	row.offset_right = -8.0
	row.offset_bottom = -6.0
	row.add_theme_constant_override("separation", 16)
	add_child(row)
	_year_week.custom_minimum_size = Vector2(90, 0)
	_cash.custom_minimum_size = Vector2(120, 0)
	_flow.custom_minimum_size = Vector2(130, 0)
	_fame.custom_minimum_size = Vector2(90, 0)
	_rep.custom_minimum_size = Vector2(90, 0)
	_corp.custom_minimum_size = Vector2(90, 0)
	_favor.custom_minimum_size = Vector2(90, 0)
	_audit.custom_minimum_size = Vector2(200, 0)
	for l in [_year_week, _cash, _flow, _fame, _rep, _corp, _favor, _audit]:
		row.add_child(l)
	_end_btn.text = "结束本周"
	_end_btn.custom_minimum_size = Vector2(100, 0)
	_end_btn.pressed.connect(_on_end)
	row.add_child(_end_btn)
	GameState.state_changed.connect(refresh)


func _on_end() -> void:
	end_week_pressed.emit()


## M09 §5：存在 pending_choice 时禁用并 tooltip 提示。
func refresh() -> void:
	var c: Dictionary = GameState.company
	_year_week.text = "第 %d 年 第 %d 周" % [GameState.year(), GameState.week_of_year()]
	_cash.text = "资金 %.1f 万" % float(c["cash"])
	_cash.add_theme_color_override("font_color", Color(0.9, 0.2, 0.2) if _cash_is_alert() else Color(0.95, 0.95, 0.95))
	_flow.text = "预计净流量 %+.1f 万" % Systems.economy.avg_net_flow()
	_fame.text = "知名度 %.1f" % float(c["fame"])
	_rep.text = "声誉 %.1f" % float(c["reputation"])
	_corp.text = "风评 %.1f" % float(c["corp_rating"])
	_favor.text = "父亲好感 %.1f" % float(c["father_favor"])
	_audit.text = _audit_label()
	_end_btn.disabled = GameState.pending_choice != null
	_end_btn.tooltip_text = "有待处理的选择（奖励/事件），请先处理" if _end_btn.disabled else ""


func _cash_is_alert() -> bool:
	return Systems.economy.cash_warning()


func _audit_label() -> String:
	var weeks: Array = Config.get_value("father.audit_weeks", [])
	var next_w := 0
	for x in weeks:
		if int(x) > GameState.week_index:
			next_w = int(x)
			break
	if next_w == 0:
		return "下次审核：—"
	var score: Dictionary = Systems.father.preview_score()
	return "下次审核：%d 周后（预估 %.1f 分）" % [next_w - GameState.week_index, float(score["total"])]
