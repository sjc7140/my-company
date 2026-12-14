extends SceneTree


func _process(_d: float) -> bool:
	print("args=", OS.get_cmdline_args())
	print("user=", OS.get_cmdline_user_args())
	quit(0)
	return true
