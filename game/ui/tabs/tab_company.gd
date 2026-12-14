extends Control
## M09 §2 公司页：五项属性及变化原因、办公室信息、市场热度、审核分项预估与历史、获奖记录。
## UI 只读 GameState；预估分调用 Systems.father.preview_score()；不含规则计算。

const SECTION_GAP := 8  # 控件间距（像素，UI 布局常量）
const TITLE_SIZE := 16  # 区块标题字号（UI 布局常量）
const BODY_SIZE := 14  # 正文行字号（UI 布局常量）

const ATTRS := [
	{"key": "cash", "label": "现金"},
	{"key": "fame", "label": "知名度"},
	{"key": "reputation", "label": "声誉"},
	{"key": "corp_rating", "label": "风评"},
	{"key": "father_favor", "label": "父亲好感"},
]

## Systems.father.preview_score() 返回 parts 的中文标签。
const PART_LABELS := {
	"health": "现金健康", "growth": "成长", "fame": "知名度", "reputation": "声誉",
	"corp_rating": "风评", "reserve": "现金储备", "flow": "净现金流",
	"target": "年度目标", "fixed_cost": "固定支出",
}

const PART_KEYS := ["health", "growth", "fame", "reputation", "corp_rating", "reserve", "flow", "target", "fixed_cost"]


func _ready() -> void:
	refresh()


## 页签契约：main.gd 在 GameState.state_changed 时调用，重建全部内容。
func refresh() -> void:
	_clear_children()
	var box := _make_content()
	_build_attributes(box)
	_build_office(box)
	_build_market(box)
	_build_audit(box)
	_build_awards(box)


func _clear_children() -> void:
	for c in get_children():
		c.free()


func _make_content() -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", SECTION_GAP)
	scroll.add_child(box)
	add_child(scroll)
	return box


func _section(box: VBoxContainer, title: String) -> VBoxContainer:
	var head := Label.new()
	head.text = title
	head.add_theme_font_size_override("font_size", TITLE_SIZE)
	box.add_child(head)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	box.add_child(body)
	return body


func _line(text: String) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_size_override("font_size", BODY_SIZE)
	return lab


## 五项属性：数值来自 GameState.company，变化原因取 GameState.log 末尾的对应记录。
func _build_attributes(box: VBoxContainer) -> VBoxContainer:
	var body := _section(box, "公司属性")
	for a in ATTRS:
		var key := str(a["key"])
		body.add_child(_line("%s：%s（最近变化：%s）" % [str(a["label"]), _stat_value(key), _last_change_reason(key)]))
	return body


func _stat_value(key: String) -> String:
	var v := float(GameState.company.get(key, 0.0))
	if key == "cash":
		return "%.1f 万" % v
	return "%.1f" % v


## 从 GameState.log 末尾向前找该属性的最近变化记录，只显示文本。
## 现金取 economy 类记录（economy.add 写入收支文本）；其余取 reputation.change 写入的
## “stat ±x.x（原因）”文本（按 stat 前缀匹配）。
func _last_change_reason(stat: String) -> String:
	var log: Array = GameState.log
	for i in range(log.size() - 1, -1, -1):
		var e: Dictionary = log[i]
		if stat == "cash":
			if str(e.get("category", "")) == "economy":
				return str(e.get("text", ""))
		elif str(e.get("text", "")).begins_with(stat + " "):
			return str(e.get("text", ""))
	return "暂无记录"


## 办公室信息：company.office 各键直接显示（rent 等键来自 initial.office）。
func _build_office(box: VBoxContainer) -> VBoxContainer:
	var body := _section(box, "办公室信息")
	var office: Dictionary = GameState.company.get("office", {})
	var labels := {"id": "办公室", "seats": "工位", "rent": "周租金"}
	for k in office.keys():
		var key := str(k)
		body.add_child(_line("%s：%s" % [str(labels.get(key, key)), _office_value(key, office[k])]))
	return body


func _office_value(key: String, v: Variant) -> String:
	if key == "rent":
		return "%.2f 万" % float(v)
	if v is int:
		return "%d" % int(v)
	if v is float:
		return "%.1f" % float(v)
	return str(v)


## 市场热度：每类型一行显示 Systems.market.label() 标签 + 数值；mods 显示剩余周数。
func _build_market(box: VBoxContainer) -> VBoxContainer:
	var body := _section(box, "市场热度")
	var heat: Dictionary = GameState.market.get("heat", {})
	for g in Config.get_value("genres.list", []):
		var h := float(heat.get(str(g), 1.0))
		body.add_child(_line("%s：%s（%.2f）" % [str(g), Systems.market.label(h), h]))
	for m in GameState.market.get("mods", []):
		var left := maxi(int(m["until"]) - GameState.week_index, 0)
		body.add_child(_line("%s 临时修改 %+.2f，剩余 %d 周" % [str(m["genre"]), float(m["delta"]), left]))
	return body


## 审核分项预估：Systems.father.preview_score() 的 parts + weak；随后列出 audits 历史。
func _build_audit(box: VBoxContainer) -> VBoxContainer:
	var body := _section(box, "父亲审核预估")
	var s: Dictionary = Systems.father.preview_score()
	body.add_child(_line("预估总分：%.1f" % float(s["total"])))
	var parts: Dictionary = s["parts"]
	for key in PART_KEYS:
		if not parts.has(key):
			continue
		body.add_child(_line("%s：%s" % [str(PART_LABELS[key]), _part_value(str(key), float(parts[key]))]))
	body.add_child(_line("主要失分项：%s" % _weak_text(s["weak"])))
	body.add_child(_line("审核历史："))
	for a in GameState.audits:
		var passed := bool(a["passed"])
		body.add_child(_line("第 %d 周（第 %d 年）：总分 %.1f，%s，主要失分：%s" % [
			int(a["week"]), int(a["year"]), float(a["total"]),
			"通过" if passed else "未通过", _weak_text(a["weak"])]))
	return body


func _part_value(key: String, v: float) -> String:
	match key:
		"fixed_cost":
			return "%.2f 万" % v
		"target":
			return "%.1f" % v
		_:
			return "%.0f%%" % clampf(v * 100.0, 0.0, 100.0)


func _weak_text(weak: Array) -> String:
	if weak.is_empty():
		return "无"
	var out: Array = []
	for k in weak:
		out.append(str(PART_LABELS.get(str(k), str(k))))
	return "、".join(out)


## 获奖记录：GameState.awards 条目 {year,award,project_id,name,quality}（award.gd _grant）。
func _build_awards(box: VBoxContainer) -> VBoxContainer:
	var body := _section(box, "获奖记录")
	if GameState.awards.is_empty():
		body.add_child(_line("暂无获奖记录"))
		return body
	for aw in GameState.awards:
		var award := str(aw.get("award", ""))
		var label := "年度精品" if award == "best" else ("年度独立作品" if award == "indie" else award)
		body.add_child(_line("第 %d 年《%s》获%s（品质 %.1f）" % [
			int(aw["year"]), str(aw["name"]), label, float(aw["quality"])]))
	return body
