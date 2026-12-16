extends Control
## M09 帮助页：已解锁教程卡（GameState.tutorial_seen）+ 固定公式说明（M04 §5/§8）。

var _content := VBoxContainer.new()


func _ready() -> void:
	_build_shell()
	refresh()


func refresh() -> void:
	for c in _content.get_children():
		c.queue_free()
	_add_heading("帮助")
	_add_cards()
	_add_formula()


func _add_cards() -> void:
	var seen: Dictionary = GameState.tutorial_seen
	var shown := 0
	for key in seen.keys():
		if not bool(seen[key]):
			continue
		var card: Dictionary = _find_card(str(key))
		if card.is_empty():
			continue
		_add_card(str(card.get("title", key)), str(card.get("text", "")))
		shown += 1
	if shown == 0:
		_add_note("暂无已解锁的教程卡，先去游戏里逛一圈吧。")


func _add_formula() -> void:
	var label := Label.new()
	label.text = _formula_text()
	label.add_theme_font_size_override("font_size", 13)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color(0.80, 0.86, 0.95))
	_content.add_child(label)


func _add_heading(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
	_content.add_child(label)


func _add_card(title: String, text: String) -> void:
	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation", 2)
	var t := Label.new()
	t.text = title
	t.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	var body := Label.new()
	body.text = text
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.add_child(t)
	card.add_child(body)
	_content.add_child(card)


func _add_note(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color(0.65, 0.65, 0.65))
	_content.add_child(label)


func _find_card(key: String) -> Dictionary:
	for card in _load_cards():
		if card is Dictionary and str(card.get("key", "")) == key:
			return card
	return {}


func _load_cards() -> Array:
	var cards: Variant = Config.get_value("tutorial.cards", [])
	if cards is Array and not (cards as Array).is_empty():
		return cards
	var path := "res://data/tutorial.json"
	if not FileAccess.file_exists(path):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary and (parsed.get("cards", []) is Array):
		return parsed["cards"]
	return []


func _formula_text() -> String:
	return (
		"【品质公式】（M04 §5）\n"
		+ "平均开发能力 = dev_sum ÷ dev_w（dev_w = 0 按 0 计）；平均美术能力 = art_sum ÷ art_w\n"
		+ "基础品质 = 0.45×平均开发 + 0.30×平均美术 + 0.15×总监能力 + 10\n"
		+ "Bug 惩罚 = 40 × 残余Bug ÷ 总Bug；上线品质 = clamp(基础品质 − Bug 惩罚, 0, 100)\n\n"
		+ "【首周销量】（M04 §8）\n"
		+ "首周销量 = floor(基础受众 × 知名度系数 × 品质系数 × 声誉系数 × 定价系数 × 渠道系数 × 市场匹配 × 营销系数 × 随机系数)\n"
		+ "知名度系数 = 0.35 + 1.15×(知名度/100)^0.75；品质系数 = 0.45 + 0.85×品质/100\n"
		+ "定价：低价 价×0.80/销量×1.25、标准 ×1.00、高价 价×1.35/销量×0.68\n"
		+ "营销系数 = 1 + 0.5×min(营销/参考, 2)；市场匹配 = market.heat[类型]，上线时锁定\n\n"
		+ "【父亲审核】（M06 §2）\n"
		+ "F = 工资 + 租金；储备 = clamp(现金÷F÷12, 0, 1)；现金流 = clamp((近12周平均净流量 + 0.2F) ÷ 0.4F, 0, 1)\n"
		+ "现金健康 = 0.6×储备 + 0.4×现金流；成长 = clamp(近52周收入 ÷ 年度目标, 0, 1)，年度目标 = 100万 × 1.55^(年份−1)\n"
		+ "总分 = 60×现金健康 + 15×成长 + 10×知名度/100 + 10×声誉/100 + 5×风评/100；≥60 通过\n\n"
		+ "【通关评价】（M06 §7）\n"
		+ "评价分 = 30×clamp(现金/5000万,0,1) + 20×声誉/100 + 20×知名度/100 + 15×通过审核数/6 + 10×min(获奖,5)/5 + 5×好感/100\n"
		+ "S ≥85 / A ≥70 / B ≥55 / C ≥40 / D 其余"
	)


func _build_shell() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.11, 0.13)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 12.0
	scroll.offset_top = 40.0
	scroll.offset_right = -12.0
	scroll.offset_bottom = -12.0
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(_content)
	add_child(scroll)
	var head := Label.new()
	head.text = "帮助"
	head.add_theme_font_size_override("font_size", 18)
	head.offset_left = 12.0
	head.offset_top = 8.0
	add_child(head)
