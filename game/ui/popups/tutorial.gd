extends PanelContainer
## M09 教程卡弹窗：GameState.tutorial_trigger(key) 时弹出对应卡片（data/tutorial.json）。

signal closed()

var _overlay := PanelContainer.new()
var _box := VBoxContainer.new()
var _title := Label.new()
var _text := Label.new()
var _current_key := ""


func _ready() -> void:
	_build_shell()
	_overlay.visible = false


func show_card(key: String) -> void:
	_current_key = key
	var card: Dictionary = _find_card(key)
	_title.text = str(card.get("title", key))
	_text.text = str(card.get("text", ""))
	_rebuild_body()
	_add_buttons()
	_overlay.visible = true


func _add_buttons() -> void:
	var again := Button.new()
	again.text = "继续"
	again.custom_minimum_size = Vector2(140, 0)
	again.pressed.connect(_on_continue)
	_box.add_child(again)
	var skip := Button.new()
	skip.text = "跳过全部教程"
	skip.pressed.connect(_on_skip_all)
	_box.add_child(skip)
	var close := Button.new()
	close.text = "关闭"
	close.pressed.connect(_close)
	_box.add_child(close)


func _on_continue() -> void:
	GameState.tutorial_seen[_current_key] = true
	_overlay.visible = false
	closed.emit()


func _on_skip_all() -> void:
	for card in _load_cards():
		if card is Dictionary:
			GameState.tutorial_seen[str(card.get("key", ""))] = true
	GameState.tutorial_seen[_current_key] = true
	_overlay.visible = false
	closed.emit()


func _close() -> void:
	_overlay.visible = false
	closed.emit()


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


func _rebuild_body() -> void:
	for c in _box.get_children():
		if c != _title and c != _text:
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
	_box.offset_top = -200.0
	_box.offset_right = 300.0
	_box.offset_bottom = 200.0
	_box.add_theme_constant_override("separation", 10)
	var holder := PanelContainer.new()
	holder.add_theme_stylebox_override("panel", _panel_style())
	holder.add_child(_box)
	_overlay.add_child(holder)
	add_child(_overlay)
	_title.add_theme_font_size_override("font_size", 18)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.add_theme_font_size_override("font_size", 14)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(520, 0)
	_box.add_child(_title)
	_box.add_child(_text)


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
