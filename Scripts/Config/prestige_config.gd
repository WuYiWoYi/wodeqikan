class_name PrestigeConfig
extends Resource
## 玩家与 AI 贵族个人声望的静态初始值配置。
##
## 声望是个人资源，不属于家族/王国公共资源，也不等同于关系度。
## 本次只提供初始值与持久化；不实现消耗、上限或声望获取规则。

## 新游戏玩家初始声望；旧存档缺少声望字段时也用它补齐一次。
@export var player_starting_prestige: int = 100
## 新游戏每名 AI 贵族的初始声望；旧存档缺少字段时同样补齐一次。
@export var npc_lord_starting_prestige: int = 100


func sanitize() -> void:
	player_starting_prestige = maxi(0, player_starting_prestige)
	npc_lord_starting_prestige = maxi(0, npc_lord_starting_prestige)
