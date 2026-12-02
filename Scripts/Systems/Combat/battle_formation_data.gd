class_name BattleFormationData
extends RefCounted
## 战前编队数据：一个槽位内的编队类型、真实成员与部署位置。
##
## 编队只引用真实 UnitData 的 unit_id，不复制士兵、不修改装备/经验/生命值。
## 混合编队分别保存步兵与远程成员；骑兵永远不能进入混合编队。
## 人数变化由 SideScrollFormationModel 统一重分配，UI 只发起意图。

enum FormationType {
	INFANTRY,
	RANGED,
	CAVALRY,
	MIXED,
}

## 成员角色。与 UnitData 的派生兵种一致，不通过名称推断。
enum Role {
	INFANTRY,
	RANGED,
	CAVALRY,
}

var slot_index: int = 0
var side_index: int = 0
var formation_type: FormationType = FormationType.INFANTRY
var display_name: String = ""
var center: Vector2 = Vector2.ZERO
var deployed: bool = false

## 真实成员 unit_id；每个成员只能出现在一个编队中。
var infantry_unit_ids: Array[String] = []
var ranged_unit_ids: Array[String] = []
var cavalry_unit_ids: Array[String] = []


func total_count() -> int:
	return (
		infantry_unit_ids.size()
		+ ranged_unit_ids.size()
		+ cavalry_unit_ids.size()
	)


func member_unit_ids() -> Array[String]:
	var result: Array[String] = []
	result.append_array(infantry_unit_ids)
	result.append_array(ranged_unit_ids)
	result.append_array(cavalry_unit_ids)
	return result


## 编队是否接受该角色。混合编队只接受步兵与远程。
func accepts_role(role: int) -> bool:
	match formation_type:
		FormationType.INFANTRY:
			return role == Role.INFANTRY
		FormationType.RANGED:
			return role == Role.RANGED
		FormationType.CAVALRY:
			return role == Role.CAVALRY
		FormationType.MIXED:
			return role == Role.INFANTRY or role == Role.RANGED
		_:
			return false


func get_role_units(role: int) -> Array[String]:
	match role:
		Role.INFANTRY:
			return infantry_unit_ids
		Role.RANGED:
			return ranged_unit_ids
		Role.CAVALRY:
			return cavalry_unit_ids
		_:
			return [] as Array[String]


func get_role_count(role: int) -> int:
	return get_role_units(role).size()


func set_role_units(role: int, unit_ids: Array[String]) -> void:
	match role:
		Role.INFANTRY:
			infantry_unit_ids = unit_ids.duplicate()
		Role.RANGED:
			ranged_unit_ids = unit_ids.duplicate()
		Role.CAVALRY:
			cavalry_unit_ids = unit_ids.duplicate()


func has_members() -> bool:
	return total_count() > 0


func type_display_name() -> String:
	match formation_type:
		FormationType.INFANTRY:
			return "步兵编队"
		FormationType.RANGED:
			return "远程编队"
		FormationType.CAVALRY:
			return "骑兵编队"
		FormationType.MIXED:
			return "混合编队"
		_:
			return "编队"


func composition_text() -> String:
	var parts: Array[String] = []
	if not infantry_unit_ids.is_empty():
		parts.append("步兵 %d" % infantry_unit_ids.size())
	if not ranged_unit_ids.is_empty():
		parts.append("远程 %d" % ranged_unit_ids.size())
	if not cavalry_unit_ids.is_empty():
		parts.append("骑兵 %d" % cavalry_unit_ids.size())
	return " · ".join(parts) if not parts.is_empty() else "无成员"


static func role_display_name(role: int) -> String:
	match role:
		Role.INFANTRY:
			return "步兵"
		Role.RANGED:
			return "远程"
		Role.CAVALRY:
			return "骑兵"
		_:
			return "未知"
