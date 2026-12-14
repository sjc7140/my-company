extends Control
## M09 §2 财务页：本周明细、近 12 周柱状图、固定支出构成、项目回报表。
## UI 只读 GameState；合计/预估值调用 Systems 接口；不含规则计算。

const WEEKS_SHOWN := 12  # 柱状图窗口周数（Config 无对应键，本地常量）
const CHART_BASELINE := 1.0  # Config 无图表缩放键：归一化基准兜底，避免除零（纯显示）
const CHART_MAX_HEIGHT := 96.0  # 柱状图最大柱高（像素，UI 布局常量）
const CHART_BAR_WIDTH := 24.0  # 柱宽（像素，UI 布局常量）
const SECTION_GAP := 8  # 控件间距（像素，UI 布局常量）
const TITLE_SIZE := 16  # 区块标题字号（UI 布局常量）
const BODY_SIZE := 14  # 正文行字号（UI 布局常量）
const INCOME_COLOR := Color(0.20, 0.75, 0.30)  # 收入柱颜色（绿）
const EXPENSE_COLOR := Color(0.85, 0.20, 0.20)  # 支出柱颜色（红）


func _ready() -> void:
	refresh()


## 页签契约：main.gd 在 GameState.state_changed 时调用，重建全部内容。
func refresh() -> void:
	_clear_children()
	var box := _make_content()
	_build_weekly_detail(box)
	_build_chart(box)
	_build_fixed_cost(box)
	_build_project_returns(box)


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


## 本周明细：weekly_summary 最后一项的 week 为最近已结算周
## （economy.close_week 写入的 weekly_summary 为周汇总，逐笔行在 ledger），
## 该周收支行每行显示 category + amount。
func _build_weekly_detail(box: VBoxContainer) -> VBoxContainer:
	var body := _section(box, "本周明细")
	var rows := _ledger_rows_of(_last_settled_week())
	if rows.is_empty():
		body.add_child(_line("暂无收支记录"))
		return body
	for r in rows:
		var sign := "收入" if str(r["type"]) == "income" else "支出"
		body.add_child(_line("%s %s：%.2f 万" % [sign, str(r["category"]), float(r["amount"])]))
	return body


## weekly_summary 每项为 economy.close_week 写入的周汇总
## （{week,income,expense,net,fixed_cost,cash,bankrupt_risk}）；
## 取最后一项的 week 作为最近已结算周；尚无汇总时退回当前周。
func _last_settled_week() -> int:
	var ws: Array = GameState.weekly_summary
	if not ws.is_empty():
		return int((ws[ws.size() - 1] as Dictionary)["week"])
	return GameState.week_index


func _ledger_rows_of(week: int) -> Array:
	var out: Array = []
	for e in GameState.ledger:
		if int(e["week"]) == week:
			out.append(e)
	return out


## 近 12 周柱状图：柱高按窗口内最大值归一（纯显示归一化）。
func _build_chart(box: VBoxContainer) -> VBoxContainer:
	var body := _section(box, "近 %d 周收支" % WEEKS_SHOWN)
	var weeks := _recent_week_totals()
	if weeks.is_empty():
		body.add_child(_line("暂无已结算周数据"))
		return body
	var scale := CHART_BASELINE
	for w in weeks:
		scale = maxf(scale, maxf(float(w["income"]), float(w["expense"])))
	body.add_child(_line("近 %d 周平均净流量：%.2f 万" % [WEEKS_SHOWN, Systems.economy.avg_net_flow(WEEKS_SHOWN)]))
	for w in weeks:
		body.add_child(_chart_row(w, scale))
	return body


## 从 ledger 按 week+type 汇总近 WEEKS_SHOWN 周的收入/支出。
func _recent_week_totals() -> Array:
	var seen := {}
	for e in GameState.ledger:
		seen[int(e["week"])] = true
	var ws: Array = seen.keys()
	ws.sort()
	if ws.size() > WEEKS_SHOWN:
		ws = ws.slice(ws.size() - WEEKS_SHOWN)
	var out: Array = []
	for wk in ws:
		var income := 0.0
		var expense := 0.0
		for e in GameState.ledger:
			if int(e["week"]) != int(wk):
				continue
			if str(e["type"]) == "income":
				income += float(e["amount"])
			else:
				expense += float(e["amount"])
		out.append({"week": int(wk), "income": income, "expense": expense})
	return out


func _chart_row(w: Dictionary, scale: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	var head := Label.new()
	head.text = "第 %d 周" % int(w["week"])
	head.add_theme_font_size_override("font_size", BODY_SIZE)
	row.add_child(head)
	row.add_child(_bar(float(w["income"]), scale, INCOME_COLOR))
	row.add_child(_bar(float(w["expense"]), scale, EXPENSE_COLOR))
	return row


## 柱高 = 值 / 窗口最大值 × 最大柱高；scale 兜底见 CHART_BASELINE（纯显示）。
func _bar(value: float, scale: float, color: Color) -> ColorRect:
	var h := maxf(value / scale, 0.0) * CHART_MAX_HEIGHT
	var bar := ColorRect.new()
	bar.color = color
	bar.custom_minimum_size = Vector2(CHART_BAR_WIDTH, h)
	bar.size_flags_horizontal = SIZE_SHRINK_CENTER
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	return bar


## 固定支出构成： Systems.economy.fixed_cost() = 工资 + 办公室租金。
func _build_fixed_cost(box: VBoxContainer) -> VBoxContainer:
	var body := _section(box, "固定支出构成")
	body.add_child(_line("工资合计：%.2f 万" % Systems.economy.salary_total()))
	body.add_child(_line("办公室租金：%.2f 万" % _office_rent()))
	body.add_child(_line("固定支出合计：%.2f 万" % Systems.economy.fixed_cost()))
	return body


func _office_rent() -> float:
	var office: Dictionary = GameState.company.get("office", {})
	return float(office.get("rent", 0.0))


## 项目回报表：launch 非空的项目的投入/收入/回报率。
func _build_project_returns(box: VBoxContainer) -> VBoxContainer:
	var body := _section(box, "项目回报表")
	var rows := _launched_projects()
	if rows.is_empty():
		body.add_child(_line("暂无已上线项目"))
		return body
	for p in rows:
		var invest := float(p["invest_total"])
		var revenue := float(p["revenue_total"])
		# 回报率仅显示用（显示除法）：字典无现成字段，UI 不做规则计算。
		var roi: String = "—" if invest <= 0.0 else "%.1f%%" % ((revenue - invest) / invest * 100.0)
		body.add_child(_line("%s：投入 %.2f 万，收入 %.2f 万，回报率 %s" % [str(p["name"]), invest, revenue, roi]))
	return body


func _launched_projects() -> Array:
	var out: Array = []
	for p in GameState.projects:
		var l: Variant = p.get("launch")
		if l is Dictionary and not (l as Dictionary).is_empty():
			out.append(p)
	return out
