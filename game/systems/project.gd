extends RefCounted
## M04 ProjectSystem（stub，T2.* 实现）

const TODO := {"ok": false, "reason": "功能未实现（M2）"}

func cmd_create(_name: String, _genre: String, _size: String, _director_id: int) -> Dictionary:
	return TODO.duplicate()

func cmd_assign(_emp_id: int, _project_id: int, _kind: String) -> Dictionary:
	return TODO.duplicate()

func cmd_set_overtime(_project_id: int, _on: bool) -> Dictionary:
	return TODO.duplicate()

func preview_launch(_project_id: int, _price_tier: String, _marketing: float, _channel: String) -> Dictionary:
	return {}

func cmd_launch(_project_id: int, _price_tier: String, _marketing: float, _channel: String) -> Dictionary:
	return TODO.duplicate()

func produce() -> void:
	pass

func update_phases() -> void:
	pass

func process_launches() -> void:
	pass

func settle_sales() -> void:
	pass

func quality(_p: Dictionary) -> float:
	return 0.0
