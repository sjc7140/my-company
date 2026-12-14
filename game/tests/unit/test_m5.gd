extends SceneTree
## M5 验收：无头加载 main.tscn 无解析错误；场景结构完整（TopBar + 6 页签 + 弹窗）；
## 顶栏数值与 GameState 一致；结束本周后结算弹窗出现。
## godot --headless --path game -s res://tests/unit/test_m5.gd
## 注：-s 脚本中 autoload 不是全局标识符，须用 root.get_node()。

var _fails := 0
var _gs: Node
var _cmds: Node


func _process(_d: float) -> bool:
	_gs = root.get_node("GameState")
	_cmds = root.get_node("Commands")
	_run()
	quit(1 if _fails > 0 else 0)
	return true


func _eq(n: String, got: Variant, want: Variant) -> void:
	if got != want:
		_fails += 1
		printerr("FAIL %s: got=%s want=%s" % [n, str(got), str(want)])


func _run() -> void:
	var scene: PackedScene = load("res://ui/main.tscn")
	var inst: Node = scene.instantiate()
	root.add_child(inst)
	var top_bar: Node = _find_by_class(inst, "Control", "top_bar")
	_eq("top_bar_exists", top_bar != null, true)
	# state_changed 可能在信号连接前已触发，显式刷新一次
	top_bar.call("refresh")
	var tabs: Node = _find_by_class(inst, "TabContainer")
	_eq("tabs_count", tabs.get_child_count() if tabs else -1, 6)
	# 顶栏资金与 GameState 一致
	var cash_label: Label = _find_label(top_bar, "资金")
	_eq("cash_consistent", cash_label.text, "资金 %.1f 万" % float(_gs.company["cash"]))
	# 结束本周：结算弹窗出现
	var r: Dictionary = _cmds.end_week()
	_eq("end_week_ok", bool(r["ok"]), true)
	var ws: Node = _find_by_class(inst, "PanelContainer")
	_eq("summary_shown", ws.visible, true)
	# 页签 refresh 可用
	for i in 6:
		tabs.get_child(i).call("refresh")
	print("OK: M5 UI 无头加载通过")


func _find_by_class(node: Node, want_class: String, name_contains: String = "") -> Node:
	for c in node.get_children():
		if c.get_class() == want_class:
			if name_contains == "" or str(c.name).contains(name_contains):
				return c
	return null


func _find_label(node: Node, prefix: String) -> Label:
	var best: Label = null
	for c in node.get_children():
		if c is Label and str(c.text).contains(prefix):
			best = c
		if best == null:
			best = _find_label(c, prefix)
	return best
