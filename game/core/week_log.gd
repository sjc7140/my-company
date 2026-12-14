extends Node
## 全局约定 §7：WeekLog.add(category, text, value, formula)，写入 GameState.log。


func add(category: String, text: String, value: Variant = null, formula: String = "") -> void:
	GameState.log.append({
		"week": GameState.week_index,
		"category": category,
		"text": text,
		"value": value,
		"formula": formula,
	})
