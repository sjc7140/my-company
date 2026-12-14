extends PanelContainer
## M09 §2 上线面板弹窗：定价档位、营销投入、渠道选择与实时预览。
## main.gd 调用 show_for(project_id: int) 显示；确认成功后自身隐藏。
## 所有数值读 Config，预览只调 Systems.project.preview_launch，确认只调 Commands.launch。

const DEFAULT_TIER := "standard"

var _project_id: int = -1
var _root: VBoxContainer = null
var _tier_box: OptionButton = null
var _channel_box: OptionButton = null
var _marketing: SpinBox = null
var _preview: Label = null
var _confirm: Button = null
var _err_dialog: AcceptDialog = null


func _ready() -> void:
	visible = false


func show_for(project_id: int) -> void:
	_project_id = project_id
	_rebuild()
	visible = true


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	_root = VBoxContainer.new()
	_root.custom_minimum_size = Vector2(380, 0)
	add_child(_root)
	_build_header()
	_build_inputs()
	_build_buttons()
	_refresh_preview()


# ================= 内容构建 =================
func _build_header() -> void:
	var p: Dictionary = _project()
	_root.add_child(_label("上线：" + str(p.get("name", "（未知项目）"))))
	_root.add_child(_label("%s · %s 体量" % [_genre_name(str(p.get("genre", ""))), str(p.get("size", ""))]))
	var heat: float = float(Systems.market.heat_of(str(p.get("genre", ""))))
	var lab: String = str(Systems.market.label(heat))
	_root.add_child(_label("市场热度：%s（%.2f）" % [lab, heat]))


func _build_inputs() -> void:
	_root.add_child(_label("定价档位"))
	_tier_box = _option_button(_tier_pairs(), DEFAULT_TIER)
	_tier_box.item_selected.connect(_on_input_changed)
	_root.add_child(_tier_box)
	_root.add_child(_label("营销投入（万）"))
	_marketing = _build_marketing_spin(_project())
	_marketing.value_changed.connect(_on_input_changed)
	_root.add_child(_marketing)
	_root.add_child(_label("渠道"))
	_channel_box = _option_button(_channel_pairs(), "")
	_channel_box.item_selected.connect(_on_input_changed)
	_root.add_child(_channel_box)
	_preview = Label.new()
	_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_root.add_child(_preview)


func _build_marketing_spin(p: Dictionary) -> SpinBox:
	var sz: Dictionary = Config.get_value("project_sizes." + str(p.get("size", "")), {})
	var step := float(Config.get_value("project_sizes.marketing_step", 1.0))
	var maxm := float(sz.get("marketing_ref", 0.0)) * float(Config.get_value("project_sizes.marketing_max_mult", 1.0))
	var s := SpinBox.new()
	s.min_value = 0.0
	s.max_value = maxm
	s.step = step
	s.suffix = " 万"
	s.value = 0.0
	return s


func _build_buttons() -> void:
	var bar := HBoxContainer.new()
	_root.add_child(bar)
	_confirm = Button.new()
	_confirm.text = "确认上线"
	_confirm.pressed.connect(_on_confirm_pressed)
	bar.add_child(_confirm)
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.pressed.connect(_on_cancel_pressed)
	bar.add_child(cancel)


# ================= 实时预览 =================
func _on_input_changed(_value: Variant) -> void:
	_refresh_preview()


func _refresh_preview() -> void:
	var tier := str(_tier_box.get_selected_metadata())
	var channel := str(_channel_box.get_selected_metadata())
	var m := float(_marketing.value)
	var r: Dictionary = Systems.project.preview_launch(_project_id, tier, m, channel)
	var lines: Array = []
	var ok := bool(r.get("ok", false))
	if ok:
		var bug: Dictionary = r.get("bug", {})
		lines.append("品质预估 %.1f · Bug 评估：%s" % [
			float(r.get("quality_est", 0.0)), str(bug.get("text", ""))])
		lines.append("预计首周销量 %d – %d（中值 %d）" % [
			int(r.get("low", 0)), int(r.get("high", 0)), int(r.get("mid", 0))])
		lines.append("营销扣款：%.0f 万" % m)
	else:
		lines.append("预览失败：%s" % str(r.get("reason", "")))
	_preview.text = "\n".join(lines)
	_confirm.disabled = not ok
	_confirm.tooltip_text = "" if ok else "参数不合法或渠道未解锁，请查看上方预览"
	_update_channel_tooltip(channel)


func _update_channel_tooltip(channel: String) -> void:
	var need := int(Config.get_value("channels.%s.unlock_market" % channel, 0))
	var have: int = int(Systems.employee.market_total())
	if have < need:
		_channel_box.tooltip_text = "渠道未解锁：需要市场总能力 %d（当前 %d）" % [need, have]
	else:
		_channel_box.tooltip_text = ""


# ================= 确认与取消 =================
func _on_confirm_pressed() -> void:
	var tier := str(_tier_box.get_selected_metadata())
	var channel := str(_channel_box.get_selected_metadata())
	var m := float(_marketing.value)
	var r: Dictionary = Commands.launch(_project_id, tier, m, channel)
	if not bool(r["ok"]):
		_popup_error(str(r["reason"]))
		return
	visible = false


func _on_cancel_pressed() -> void:
	visible = false


# ================= 选项数据 =================
func _tier_pairs() -> Array:
	var out: Array = []
	var all: Dictionary = Config.get_value("pricing", {})
	for k in all.keys():
		var v: Variant = all[k]
		if v is Dictionary:
			out.append([str((v as Dictionary).get("name", k)) + "（" + str(k) + "）", str(k)])
	return out


func _channel_pairs() -> Array:
	var out: Array = []
	var all: Dictionary = Config.get_value("channels", {})
	for k in all.keys():
		var v: Variant = all[k]
		if v is Dictionary:
			out.append([str((v as Dictionary).get("name", k)) + "（" + str(k) + "）", str(k)])
	return out


func _genre_name(genre: String) -> String:
	var names: Dictionary = Config.get_value("genres.names", {})
	return str(names.get(genre, genre))


# ================= 通用 =================
func _project() -> Dictionary:
	return Systems.project.find(_project_id)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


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


func _popup_error(text: String) -> void:
	if _err_dialog == null or not _err_dialog.is_inside_tree():
		_err_dialog = AcceptDialog.new()
		_err_dialog.title = "操作失败"
		_err_dialog.ok_button_text = "知道了"
		add_child(_err_dialog)
	_err_dialog.dialog_text = text
	_err_dialog.popup_centered()
