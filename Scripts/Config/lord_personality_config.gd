class_name LordPersonalityConfig
extends Resource
## 领主性格权重（只读静态配置）。
##
## 性格不直接决定行为，只调整战略决策的阈值与评分：
## - aggression：更愿意主动进攻、接受更高风险；
## - caution：更倾向防守、更早脱离强敌；
## - loyalty：更积极支援同家族/同王国友军；
## - ambition：更偏好城堡/城镇等高价值目标；
## - prudence：更重视补给与兵力恢复，低补给时更保守。
##
## 所有权重范围 0..1，0.5 表示中性。实际数值由 AIManager 读取，
## 不在行为代码中按 personality_id 写死分支。

@export var personality_id: String = ""
@export var display_name: String = ""
@export_range(0.0, 1.0, 0.01) var aggression: float = 0.5
@export_range(0.0, 1.0, 0.01) var caution: float = 0.5
@export_range(0.0, 1.0, 0.01) var loyalty: float = 0.5
@export_range(0.0, 1.0, 0.01) var ambition: float = 0.5
@export_range(0.0, 1.0, 0.01) var prudence: float = 0.5


func sanitize() -> void:
	personality_id = personality_id.strip_edges()
	display_name = display_name.strip_edges()
	aggression = clampf(aggression, 0.0, 1.0)
	caution = clampf(caution, 0.0, 1.0)
	loyalty = clampf(loyalty, 0.0, 1.0)
	ambition = clampf(ambition, 0.0, 1.0)
	prudence = clampf(prudence, 0.0, 1.0)
