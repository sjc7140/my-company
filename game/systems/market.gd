extends RefCounted
## M07 MarketSystem（tick 在 T4.1 实现）

## M07 §2 初始热度：每类 rand(min, max)。
func init_heat() -> void:
	var lo := float(Config.get_value("balance.market.heat_init_min"))
	var hi := float(Config.get_value("balance.market.heat_init_max"))
	var heat := {}
	for g in Config.get_value("genres.list"):
		heat[g] = Rng.randf_range(lo, hi, "heat_init_" + str(g))
	GameState.market["heat"] = heat

func tick() -> void:
	pass
