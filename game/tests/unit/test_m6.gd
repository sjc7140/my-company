extends SceneTree
## M6 验收 T6.1：自动存档、.bak 备份、migrate(v) 迁移、保存后读回哈希一致。
## godot --headless --path game -s res://tests/unit/test_m6.gd

var _fails := 0


func _process(_d: float) -> bool:
	_run()
	quit(1 if _fails > 0 else 0)
	return true


func _eq(n: String, got: Variant, want: Variant) -> void:
	if got != want:
		_fails += 1
		printerr("FAIL %s: got=%s want=%s" % [n, str(got), str(want)])


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	var sv: Node = root.get_node("SaveSystem")
	gs.new_game(99)
	gs.company["cash"] = 123.5
	gs.week_index = 77
	gs.company["fame"] = 33.0
	_remove_file("save_auto.json")
	_remove_file("save_auto.bak.json")
	_eq("autosave", sv.autosave(), true)
	_eq("bak_absent_first", FileAccess.file_exists("user://save_auto.bak.json"), false)
	# 第二次保存：上一份应被备份为 .bak
	gs.company["fame"] = 44.0
	_eq("autosave2", sv.autosave(), true)
	_eq("bak_exists", FileAccess.file_exists("user://save_auto.bak.json"), true)
	var before: int = int(sv.state_hash(gs.to_dict()))
	# 破坏内存状态后读档，应恢复
	gs.company["cash"] = -1.0
	gs.week_index = 1
	_eq("load_auto", sv.load_auto(), true)
	_eq("cash_restored", gs.company["cash"], 123.5)
	_eq("week_restored", gs.week_index, 77)
	# 哈希确定性：连续两次存读，状态哈希一致
	gs.company["fame"] = 55.0
	var h1: int = int(sv.state_hash(gs.to_dict()))
	_eq("autosave3", sv.autosave(), true)
	_eq("load_auto2", sv.load_auto(), true)
	_eq("hash_stable", int(sv.state_hash(gs.to_dict())), h1)
	# 损坏存档：截断文件后读档应失败
	var f := FileAccess.open("user://save_auto.json", FileAccess.WRITE)
	f.store_string('{"version":1,"week"')
	f.close()
	_eq("load_corrupt", sv.load_auto(), false)
	# migrate：旧版本号应迁移到当前版本
	var old := {"version": 1, "week_index": 5}
	var out: Dictionary = sv.migrate(old)
	_eq("migrated_version", out["version"], sv.CURRENT_VERSION)
	# rng 状态往返
	gs.new_game(5)
	var rng_before: Dictionary = gs.to_dict()["rng"]
	sv.autosave()
	sv.load_auto()
	_eq("rng_roundtrip", gs.to_dict()["rng"], rng_before)
	if _fails == 0:
		print("OK: M6 存档/迁移/哈希通过")


func _remove_file(name: String) -> void:
	var path := "user://" + name
	if not FileAccess.file_exists(path):
		return
	var da := DirAccess.open("user://")
	da.remove(name)
