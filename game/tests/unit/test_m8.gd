extends SceneTree
## M8 文本资源：全部文件可加载、事件 E01–E30 均有标题/描述、占位符可替换。

var _fails := 0
var _done := false


func _process(_d: float) -> bool:
	if _done:
		return true
	_done = true
	_run()
	if _fails == 0:
		print("OK: M8 文本资源测试通过")
	quit(1 if _fails > 0 else 0)
	return true


func _ok(n: String, c: bool) -> void:
	if not c:
		_fails += 1
		printerr("FAIL %s" % n)


func _run() -> void:
	var tdb: Node = root.get_node("TextDB")
	var cfg: Node = root.get_node("Config")
	_ok("no_errors", tdb.errors.is_empty())
	for cat in ["events", "news", "father", "comments", "employees", "projects", "tips"]:
		_ok("cat_" + cat, tdb.pools.has(cat))
	for ev in cfg.get_value("events.list", []):
		var id := str(ev["id"])
		_ok(id + ".title", tdb.has_pool("events", id + ".title"))
		_ok(id + ".desc", tdb.has_pool("events", id + ".desc"))
	_ok("events_30", (cfg.get_value("events.list", []) as Array).size() == 30)
	var s: String = tdb.pick("events", "E04.desc", {"emp": "小王"})
	_ok("filled", not s.contains("{emp}"))
	_ok("fallback", tdb.pick("none", "x", {}, "兜底") == "兜底")
	_ok("pick_n", tdb.pick_n("comments", "q_good", 3).size() == 3)
