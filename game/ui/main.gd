extends Control
## M09 主场景：TopBar + 6 页签 + 弹窗。UI 只读 GameState、只调 Commands；
## 教程触发与弹窗调度都在这里。

const TAB_PATHS := [
	"res://ui/tabs/tab_project.gd",
	"res://ui/tabs/tab_employee.gd",
	"res://ui/tabs/tab_recruit.gd",
	"res://ui/tabs/tab_finance.gd",
	"res://ui/tabs/tab_company.gd",
	"res://ui/tabs/tab_help.gd",
]
const TAB_TITLES := ["项目", "员工", "招聘", "财务", "公司", "帮助"]
const POPUP_PATHS := [
	"res://ui/popups/week_summary.gd",
	"res://ui/popups/launch_panel.gd",
	"res://ui/popups/reward_choice.gd",
	"res://ui/popups/event_choice.gd",
	"res://ui/popups/award_popup.gd",
	"res://ui/popups/game_over.gd",
	"res://ui/popups/tutorial.gd",
]


var _seed := 7
var _top_bar: Control
var _tabs: TabContainer
var _tab_nodes: Array = []
var _popups: Dictionary = {}
var _awards_before := 0


func _ready() -> void:
	_seed = int(Config.get_value("initial.seed", 1))
	if GameState.employees.is_empty():
		GameState.new_game(_seed)
	_top_bar = load("res://ui/top_bar.gd").new()
	_top_bar.name = "top_bar"
	_top_bar.end_week_pressed.connect(_on_end_week)
	add_child(_top_bar)
	_tabs = TabContainer.new()
	_tabs.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_tabs.offset_left = 8.0
	_tabs.offset_top = 52.0
	_tabs.offset_right = -8.0
	_tabs.offset_bottom = -8.0
	add_child(_tabs)
	for i in TAB_PATHS.size():
		var node: Control = load(TAB_PATHS[i]).new()
		node.name = "Tab%d" % i
		_tabs.add_child(node)
		_tab_nodes.append(node)
		_tabs.set_tab_title(i, TAB_TITLES[i])
	for p in POPUP_PATHS:
		var popup: PanelContainer = load(p).new()
		add_child(popup)
		_popups[str(p).get_file().get_basename()] = popup
	var go: PanelContainer = _popups["game_over"]
	go.restart.connect(_on_restart)
	GameState.state_changed.connect(_on_state_changed)
	GameState.game_over.connect(_on_game_over)
	GameState.game_won.connect(_on_game_won)
	GameState.tutorial_trigger.connect(_on_tutorial_trigger)
	TimeController.week_settled.connect(_on_week_settled)
	_tabs.tab_changed.connect(_on_tab_changed)
	_tab_nodes[0].launch_requested.connect(_on_launch_requested)
	if OS.is_debug_build() or bool(Config.get_value("balance.debug.panel_always", false)):
		var dbg: Control = load("res://ui/debug/debug_panel.gd").new()
		add_child(dbg)


func _on_launch_requested(project_id: int) -> void:
	_popups["launch_panel"].show_for(project_id)


func _on_end_week() -> void:
	_awards_before = GameState.awards.size()
	var r: Dictionary = Commands.end_week()
	if not bool(r["ok"]):
		return
	_popups["week_summary"].show_summary()
	_check_awards()
	_maybe_tutorial("settle")
	_maybe_tutorial("test")
	_maybe_tutorial("cashflow")
	_maybe_tutorial("audit")


func _check_awards() -> void:
	if GameState.awards.size() > _awards_before:
		var grown: Array = GameState.awards.slice(_awards_before)
		_popups["award_popup"].show_awards(grown)


func _on_state_changed() -> void:
	_top_bar.refresh()
	for t in _tab_nodes:
		t.refresh()
	var pc: Variant = GameState.pending_choice
	if pc is Dictionary:
		var key := str(pc.get("type", ""))
		if key == "reward":
			_popups["reward_choice"].show_reward()
		elif key == "event":
			_popups["event_choice"].show_event()


func _on_week_settled(_summary: Dictionary) -> void:
	_maybe_tutorial("cashflow")


func _on_tab_changed(idx: int) -> void:
	if idx == 0:
		_maybe_tutorial("project")
	elif idx == 2:
		_maybe_tutorial("hire")


func _on_tutorial_trigger(key: String) -> void:
	_maybe_tutorial(key)


func _maybe_tutorial(key: String) -> void:
	if key == "" or GameState.tutorial_seen.has(key):
		return
	GameState.tutorial_seen[key] = true
	_popups["tutorial"].show_card(key)


func _on_game_over(reason: String) -> void:
	_popups["game_over"].show_over(reason)


func _on_game_won(result: Dictionary) -> void:
	_popups["game_over"].show_victory(result)


func _on_restart() -> void:
	GameState.new_game(_seed)
	for p in _popups.values():
		p.visible = false
	_top_bar.refresh()
