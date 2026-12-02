class_name SideScrollFormationModel
extends RefCounted
## 单侧战前编队模型：8 个槽位、真实成员分配与稳定人数重分配。
##
## 规则：
## - 同角色编队共享该角色的全部士兵，任一时刻总数等于该侧该角色士兵数；
## - 调整一个编队人数时，其余同角色编队按槽位顺序均匀分摊剩余人数；
## - 混合编队分别记录步兵与远程，骑兵不能进入混合编队；
## - 新编队初始 0 人，只能通过滑动条从既有同角色编队转移士兵。
##
## 本类不修改 UnitData 的任何属性，只维护 unit_id 的归属关系。

const MAX_SLOTS: int = 8

var side_index: int = 0
var formations: Array[BattleFormationData] = []
var locked: bool = false

## 角色 → 该侧全部 unit_id（稳定顺序，用于整数分配）。
var _role_pool: Dictionary = {}
var _unit_role: Dictionary = {}


func setup(
	side: int,
	unit_ids: Array[String],
	unit_manager: UnitManager
) -> void:
	side_index = side
	formations.clear()
	_role_pool.clear()
	_unit_role.clear()
	for index: int in range(MAX_SLOTS):
		formations.append(null)

	for unit_id: String in unit_ids:
		var unit: UnitData = unit_manager.get_unit(unit_id) if unit_manager != null else null
		if unit == null or not unit.is_alive():
			continue
		var role: int = classify_unit(unit)
		_unit_role[unit_id] = role
		if not _role_pool.has(role):
			_role_pool[role] = [] as Array[String]
		var pool := _role_pool[role] as Array[String]
		pool.append(unit_id)

	_auto_create_initial_formations()


static func classify_unit(unit: UnitData) -> int:
	if unit == null:
		return BattleFormationData.Role.INFANTRY
	if unit.is_mounted:
		return BattleFormationData.Role.CAVALRY
	if unit.is_ranged_attacker():
		return BattleFormationData.Role.RANGED
	return BattleFormationData.Role.INFANTRY


func _auto_create_initial_formations() -> void:
	var next_slot: int = 0
	for role: int in [
		BattleFormationData.Role.INFANTRY,
		BattleFormationData.Role.RANGED,
		BattleFormationData.Role.CAVALRY,
	]:
		if role_total(role) <= 0:
			continue
		var formation := BattleFormationData.new()
		formation.slot_index = next_slot
		formation.side_index = side_index
		formation.formation_type = _role_to_type(role)
		formation.display_name = _next_display_name(formation.formation_type)
		formations[next_slot] = formation
		next_slot += 1
		if next_slot >= MAX_SLOTS:
			break
	# 初始编队各自拿走本角色全部士兵；总数与部队完全一致。
	for role: int in [
		BattleFormationData.Role.INFANTRY,
		BattleFormationData.Role.RANGED,
		BattleFormationData.Role.CAVALRY,
	]:
		var slots := accepting_slots(role)
		if slots.is_empty():
			continue
		var counts: Dictionary = {}
		for slot: int in slots:
			counts[slot] = 0
		counts[slots[0]] = role_total(role)
		_assign_role(role, counts)


func _role_to_type(role: int) -> BattleFormationData.FormationType:
	match role:
		BattleFormationData.Role.RANGED:
			return BattleFormationData.FormationType.RANGED
		BattleFormationData.Role.CAVALRY:
			return BattleFormationData.FormationType.CAVALRY
		_:
			return BattleFormationData.FormationType.INFANTRY


func role_total(role: int) -> int:
	if not _role_pool.has(role):
		return 0
	var pool := _role_pool[role] as Array[String]
	return pool.size()


func role_pool(role: int) -> Array[String]:
	if not _role_pool.has(role):
		return [] as Array[String]
	var pool := _role_pool[role] as Array[String]
	return pool.duplicate()


func role_of_unit(unit_id: String) -> int:
	return int(_unit_role.get(unit_id, BattleFormationData.Role.INFANTRY))


func formation_at(slot_index: int) -> BattleFormationData:
	if slot_index < 0 or slot_index >= formations.size():
		return null
	return formations[slot_index]


func get_active_formations() -> Array[BattleFormationData]:
	var result: Array[BattleFormationData] = []
	for formation: BattleFormationData in formations:
		if formation != null:
			result.append(formation)
	return result


func accepting_slots(role: int) -> Array[int]:
	var result: Array[int] = []
	for index: int in range(formations.size()):
		var formation := formations[index]
		if formation != null and formation.accepts_role(role):
			result.append(index)
	return result


func can_create_formation(slot_index: int, formation_type: int) -> bool:
	if locked or slot_index < 0 or slot_index >= MAX_SLOTS:
		return false
	if formations[slot_index] != null:
		return false
	match formation_type:
		BattleFormationData.FormationType.INFANTRY:
			return role_total(BattleFormationData.Role.INFANTRY) > 0
		BattleFormationData.FormationType.RANGED:
			return role_total(BattleFormationData.Role.RANGED) > 0
		BattleFormationData.FormationType.CAVALRY:
			return role_total(BattleFormationData.Role.CAVALRY) > 0
		BattleFormationData.FormationType.MIXED:
			return (
				role_total(BattleFormationData.Role.INFANTRY) > 0
				or role_total(BattleFormationData.Role.RANGED) > 0
			)
		_:
			return false


func create_formation(slot_index: int, formation_type: int) -> bool:
	if not can_create_formation(slot_index, formation_type):
		return false
	var formation := BattleFormationData.new()
	formation.slot_index = slot_index
	formation.side_index = side_index
	formation.formation_type = formation_type
	formation.display_name = _next_display_name(formation.formation_type)
	formations[slot_index] = formation
	return true


## 设置某编队在某角色上的目标人数。该角色所有接受编队的总人数保持不变。
func set_role_count(slot_index: int, role: int, target_count: int) -> bool:
	if locked:
		return false
	var formation := formation_at(slot_index)
	if formation == null or not formation.accepts_role(role):
		return false
	var slots := accepting_slots(role)
	if slots.is_empty():
		return false
	var total: int = role_total(role)
	if slots.size() == 1:
		target_count = total
	var target: int = clampi(target_count, 0, total)
	var counts: Dictionary = {}
	counts[slot_index] = target

	var others: Array[int] = []
	for slot: int in slots:
		if slot != slot_index:
			others.append(slot)
	if not others.is_empty():
		var remaining: int = total - target
		@warning_ignore("integer_division")
		var base: int = remaining / others.size()
		var extra: int = remaining % others.size()
		for index: int in range(others.size()):
			counts[others[index]] = base + (1 if index < extra else 0)

	_assign_role(role, counts)
	return true


## 按编队槽位顺序把角色士兵切成连续片段；唯一单位不会重复或丢失。
func _assign_role(role: int, counts: Dictionary) -> void:
	var slots := accepting_slots(role)
	for slot: int in slots:
		var formation := formations[slot]
		if formation != null:
			formation.set_role_units(role, [] as Array[String])

	var pool := _role_pool.get(role, []) as Array[String]
	var cursor: int = 0
	for slot: int in slots:
		var count: int = maxi(0, int(counts.get(slot, 0)))
		var end: int = mini(pool.size(), cursor + count)
		var slice: Array[String] = []
		for index: int in range(cursor, end):
			slice.append(pool[index])
		var formation := formations[slot]
		if formation != null:
			formation.set_role_units(role, slice)
		cursor = end


func deploy_formation(slot_index: int, center: Vector2) -> bool:
	if locked:
		return false
	var formation := formation_at(slot_index)
	if formation == null or not formation.has_members():
		return false
	formation.center = center
	formation.deployed = true
	return true


func clear_deployment(slot_index: int) -> void:
	var formation := formation_at(slot_index)
	if formation != null:
		formation.deployed = false


## 所有有成员的编队是否都已获得合法部署位置。
func all_member_formations_deployed() -> bool:
	for formation: BattleFormationData in formations:
		if formation != null and formation.has_members() and not formation.deployed:
			return false
	return true


func undeployed_member_count() -> int:
	var count: int = 0
	for formation: BattleFormationData in formations:
		if formation != null and formation.has_members() and not formation.deployed:
			count += 1
	return count


func lock() -> void:
	locked = true


func _next_display_name(formation_type: int) -> String:
	var type_name: String = "编队"
	match formation_type:
		BattleFormationData.FormationType.INFANTRY:
			type_name = "步兵编队"
		BattleFormationData.FormationType.RANGED:
			type_name = "远程编队"
		BattleFormationData.FormationType.CAVALRY:
			type_name = "骑兵编队"
		BattleFormationData.FormationType.MIXED:
			type_name = "混合编队"
	var count: int = 0
	for formation: BattleFormationData in formations:
		if formation != null and formation.formation_type == formation_type:
			count += 1
	return "%s %d" % [type_name, count + 1]
