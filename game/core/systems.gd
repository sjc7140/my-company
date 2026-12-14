extends Node
## AI 协作说明 §4：System 注册表。System 之间不互相持有引用，统一经 Systems.xxx 调用，测试时可替换为 mock。

var economy: RefCounted
var employee: RefCounted
var project: RefCounted
var reputation: RefCounted
var father: RefCounted
var award: RefCounted
var event: RefCounted
var market: RefCounted
var trait_resolver: RefCounted
var effect_resolver: RefCounted


func _init() -> void:
	reset()


func reset() -> void:
	economy = load("res://systems/economy.gd").new()
	employee = load("res://systems/employee.gd").new()
	project = load("res://systems/project.gd").new()
	reputation = load("res://systems/reputation.gd").new()
	father = load("res://systems/father.gd").new()
	award = load("res://systems/award.gd").new()
	event = load("res://systems/event.gd").new()
	market = load("res://systems/market.gd").new()
	trait_resolver = load("res://systems/trait_resolver.gd").new()
	effect_resolver = load("res://systems/effect_resolver.gd").new()
