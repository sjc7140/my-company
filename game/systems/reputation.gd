extends RefCounted
## M05 ReputationSystem（stub，T2.6 实现）

## M05：所有写入先 clamp 0..100 再写日志。
func change(stat: String, delta: float, reason: String) -> void:
	var v := clampf(float(GameState.company.get(stat, 0.0)) + delta, 0.0, 100.0)
	GameState.company[stat] = v
	WeekLog.add("reputation", "%s %+.1f（%s）" % [stat, delta, reason], v)

func on_launch(_projects: Array) -> void:
	pass

func weekly_tick() -> void:
	pass
