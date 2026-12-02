class_name LordStrategyConfig
extends Resource
## NPC 领主战略决策参数（只读静态配置，不进入存档）。
##
## 只保存“阈值、评分权重与上限”，不保存运行时目标、占用或部队状态。
## 目标占用由 AIManager 根据领主当前 current_state/current_target 派生，
## 不写回本资源，因此读档或领主失效后不会留下永久锁定。

@export_category("General")
## 关闭后回退到旧的“仅征召”领主行为，便于排查。
@export var enabled: bool = true
## 预留给后续“评分切换”策略；当前实现严格保持仍然有效的目标，不主动改道。
@export var target_switch_margin: float = 60.0

@export_category("Combat Power")
## 主动进攻所需的最低可战斗人数。
@export var attack_min_combat_strength: int = 8
## 自身+附近友军 对 目标守军+附近敌军 的基础优势比例。
## 实际比例再按性格调整，由 AIManager 计算。
@export var attack_advantage_ratio: float = 1.25
## 计算目标附近敌军时的半径。
@export var attack_enemy_radius: float = 600.0
## 计算自身附近可支援友军时的半径。
@export var attack_support_radius: float = 600.0
## 敌军总兵力达到自身该倍数且正在追击/我方处于进攻时，进入撤退。
@export var retreat_power_ratio: float = 1.6
## 撤退时认为“附近已无威胁、可以重新决策”的半径。
@export var retreat_safe_radius: float = 500.0

@export_category("Defense")
## 发现封地威胁的半径：敌方部队进入封地该范围内即视为威胁。
@export var defense_threat_radius: float = 450.0
## 驻防封地后主动迎击附近敌军的半径。
@export var defense_engage_radius: float = 500.0
## 领主愿意前往防御的最大距离。
@export var defense_max_distance: float = 3500.0
## 同一封地最多同时吸引的防御领主数量。
@export var max_defenders_per_settlement: int = 2
## 防御所需的最低兵力比（自身/威胁）；低于该值视为无力支援。
@export var min_defense_ratio: float = 0.35
## 封地附近敌军总兵力低于该值时视为零星骚扰，不打断招募/巡逻。
@export var defense_min_threat_power: float = 8.0

@export_category("Support")
## 发现友军战斗并前往支援的半径。
@export var support_radius: float = 900.0
## 同一场战斗最多同时吸引的支援领主数量。
@export var max_supporters_per_battle: int = 3

@export_category("Attack")
## 主动进攻目标的最大距离。
@export var attack_max_distance: float = 3500.0
## 同一敌方目标最多同时吸引的进攻领主数量。
@export var max_attackers_per_target: int = 2
## “与家族领地相邻”的判定半径，用于目标评分。
@export var family_adjacency_radius: float = 900.0
## 目标类型基础分。
@export var attack_score_town: float = 320.0
@export var attack_score_castle: float = 260.0
@export var attack_score_village: float = 100.0
## 距离惩罚（每世界单位）。
@export var attack_distance_weight: float = 0.06
## 每个其他领主的占用罚分。
@export var attack_claim_penalty: float = 80.0
## 目标附近敌军兵力的评分惩罚（每点兵力）。
@export var attack_enemy_power_weight: float = 6.0
## 家族领地保留防御力量：至少保留的有兵友军数量与判定半径。
@export var min_family_defenders: int = 1
@export var family_reserve_radius: float = 900.0

@export_category("Personality")
## 性格权重资源路径；由 AIManager 启动时加载为 personality_id → 配置。
@export var personality_config_paths: Array[String] = []
## 找不到/未配置性格时使用的 ID；仍缺失时使用中性权重。
@export var fallback_personality_id: String = "PRUDENT"


func sanitize() -> void:
	attack_min_combat_strength = maxi(1, attack_min_combat_strength)
	attack_advantage_ratio = clampf(attack_advantage_ratio, 0.5, 5.0)
	attack_enemy_radius = maxf(0.0, attack_enemy_radius)
	attack_support_radius = maxf(0.0, attack_support_radius)
	retreat_power_ratio = clampf(retreat_power_ratio, 1.0, 10.0)
	retreat_safe_radius = maxf(0.0, retreat_safe_radius)
	defense_threat_radius = maxf(0.0, defense_threat_radius)
	defense_engage_radius = maxf(0.0, defense_engage_radius)
	defense_max_distance = maxf(0.0, defense_max_distance)
	max_defenders_per_settlement = maxi(1, max_defenders_per_settlement)
	min_defense_ratio = clampf(min_defense_ratio, 0.0, 5.0)
	defense_min_threat_power = maxf(0.0, defense_min_threat_power)
	support_radius = maxf(0.0, support_radius)
	max_supporters_per_battle = maxi(1, max_supporters_per_battle)
	attack_max_distance = maxf(0.0, attack_max_distance)
	max_attackers_per_target = maxi(1, max_attackers_per_target)
	family_adjacency_radius = maxf(0.0, family_adjacency_radius)
	attack_distance_weight = maxf(0.0, attack_distance_weight)
	attack_claim_penalty = maxf(0.0, attack_claim_penalty)
	attack_enemy_power_weight = maxf(0.0, attack_enemy_power_weight)
	min_family_defenders = maxi(0, min_family_defenders)
	family_reserve_radius = maxf(0.0, family_reserve_radius)
	fallback_personality_id = fallback_personality_id.strip_edges()
