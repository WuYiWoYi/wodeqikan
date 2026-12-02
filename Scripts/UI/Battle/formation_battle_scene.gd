class_name FormationBattleScene
extends SideScrollBattleScene
## 旧战场表现 + 战前编队系统的衔接场景。
##
## 复用 SideScrollBattleScene 已经实现的战前编队、部署与标记，
## 但关闭横板布局：
## - 战场尺寸、出生点、绘制、AI 索敌范围沿用 BattleScene 默认实现；
## - 编队部署位置直接使用旧战场世界坐标，不做额外缩放；
## - 开始战斗时从战前自由视角平滑聚焦到玩家操控角色。
##
## 本场景不修改伤害、移动、攻击、伤亡或结算规则。

## 旧战场的可部署纵向范围；横板场景使用地面线附近的窄带。
const OLD_DEPLOY_Y_MIN: float = 120.0
const OLD_DEPLOY_Y_MAX_MARGIN: float = 120.0
const OLD_FORMATION_Y_MARGIN: float = 80.0


func _uses_side_scroll_layout() -> bool:
	return false


func _get_prebattle_camera_center() -> Vector2:
	return Vector2(battlefield_size.x * 0.25, battlefield_size.y * 0.5)


func _get_ground_y() -> float:
	return battlefield_size.y * 0.5


func _get_deploy_y_bounds() -> Vector2:
	return Vector2(
		OLD_DEPLOY_Y_MIN,
		battlefield_size.y - OLD_DEPLOY_Y_MAX_MARGIN
	)


func _get_formation_y_bounds() -> Vector2:
	return Vector2(
		OLD_FORMATION_Y_MARGIN,
		battlefield_size.y - OLD_FORMATION_Y_MARGIN
	)
