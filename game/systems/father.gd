extends RefCounted
## M06 FatherSystem（stub，T3.* 实现）

func preview_score() -> Dictionary:
	return {"total": 0.0, "parts": {}, "weak": []}

func audit() -> void:
	pass

func cmd_choose_reward(_id: String) -> Dictionary:
	return {"ok": false, "reason": "功能未实现（M3）"}

func check_lose() -> void:
	pass

func final_result() -> Dictionary:
	return {"score": 0.0, "grade": "D", "ending_tag": "none"}
