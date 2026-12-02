extends Node
## 战前编队模型测试：最小编队、真实成员、同角色重分配、混合编队与 8 槽上限。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . res://Tests/UnitTests/side_scroll_formation_model_test.tscn

var _failed: bool = false
var _context: WorldContext = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[formation_model] 测试失败")
		get_tree().quit(1)
	else:
		print("[formation_model] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	_context = WorldContext.new()
	_context.name = "FormationModelTestContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	if not _context.is_valid_world():
		return
	var party := _context.get_player_party()
	_check(party != null and not party.member_unit_ids.is_empty(), "玩家部队存在")
	if party == null:
		return

	var model := SideScrollFormationModel.new()
	model.setup(0, party.member_unit_ids, _context.unit_manager)
	var active := model.get_active_formations()
	_check(active.size() >= 1, "自动创建最少初始编队")
	_check(active.size() <= 3, "初始编队只按兵种分类")

	# 初始编队覆盖全部士兵且不重复。
	var seen: Dictionary = {}
	var duplicate_found: bool = false
	var total: int = 0
	for formation: BattleFormationData in active:
		for unit_id: String in formation.member_unit_ids():
			if seen.has(unit_id):
				duplicate_found = true
			seen[unit_id] = true
			total += 1
	_check(not duplicate_found, "初始编队成员不重复")
	_check(
		total == party.member_unit_ids.size()
			and seen.size() == party.member_unit_ids.size(),
		"初始编队覆盖全部玩家士兵"
	)

	# 每种角色总人数与真实部队一致。
	for role: int in [
		BattleFormationData.Role.INFANTRY,
		BattleFormationData.Role.RANGED,
		BattleFormationData.Role.CAVALRY,
	]:
		var expected: int = 0
		for unit_id: String in party.member_unit_ids:
			var unit := _context.unit_manager.get_unit(unit_id)
			if unit != null and SideScrollFormationModel.classify_unit(unit) == role:
				expected += 1
		_check(
			model.role_total(role) == expected,
			"%s 总数与部队一致" % BattleFormationData.role_display_name(role)
		)

	# 同角色拆分：新增编队并从原编队转移一半人数。
	var split_role: int = BattleFormationData.Role.INFANTRY
	if model.role_total(split_role) <= 0:
		split_role = BattleFormationData.Role.RANGED
	if model.role_total(split_role) <= 0:
		split_role = BattleFormationData.Role.CAVALRY
	var split_total: int = model.role_total(split_role)
	_check(split_total >= 2, "存在可拆分的同角色士兵")
	if split_total >= 2:
		var empty_slot := _first_empty_slot(model)
		var split_type := _type_for_role(split_role)
		_check(
			model.create_formation(empty_slot, split_type),
			"可以在空槽位新增同类型编队"
		)
		var existing_slot: int = model.accepting_slots(split_role)[0]
		var target: int = split_total / 2
		_check(
			model.set_role_count(empty_slot, split_role, target),
			"可以调整新增编队人数"
		)
		var new_formation := model.formation_at(empty_slot)
		_check(
			new_formation != null and new_formation.get_role_count(split_role) == target,
			"新增编队获得目标人数"
		)
		_check(
			_assert_role_total(model, split_role, split_total),
			"拆分后角色总人数不变"
		)
		_check(
			_assert_no_duplicates(model, party.member_unit_ids),
			"拆分后没有重复或丢失士兵"
		)
		# 再次设置相同目标人数应得到稳定结果。
		var before_ids := new_formation.member_unit_ids()
		model.set_role_count(empty_slot, split_role, target)
		_check(
			new_formation.member_unit_ids() == before_ids,
			"相同人数重复调整结果稳定"
		)
		# 调用方不能把不同角色塞入该编队。
		_check(
			not model.set_role_count(empty_slot, _other_role(split_role), 1),
			"编队拒绝不符合类型的角色"
		)
		# 原编队人数自然分摊剩余人数。
		var existing := model.formation_at(existing_slot)
		_check(
			existing != null
				and existing.get_role_count(split_role) == split_total - target,
			"同类型其他编队均匀分摊剩余人数"
		)

	# 混合编队：只接受步兵与远程，且分别记录人数。
	if model.role_total(BattleFormationData.Role.INFANTRY) > 0 \
			or model.role_total(BattleFormationData.Role.RANGED) > 0:
		var mixed_slot := _first_empty_slot(model)
		_check(
			model.create_formation(
				mixed_slot, BattleFormationData.FormationType.MIXED
			),
			"可以创建混合编队"
		)
		var mixed := model.formation_at(mixed_slot)
		_check(mixed != null and mixed.total_count() == 0, "新编队初始人数为 0")
		if mixed != null:
			_check(
				not model.set_role_count(
					mixed_slot, BattleFormationData.Role.CAVALRY, 1
				),
				"混合编队拒绝骑兵"
			)
			var infantry_total: int = model.role_total(
				BattleFormationData.Role.INFANTRY
			)
			var ranged_total: int = model.role_total(
				BattleFormationData.Role.RANGED
			)
			if infantry_total > 0:
				model.set_role_count(
					mixed_slot, BattleFormationData.Role.INFANTRY,
					mini(1, infantry_total)
				)
				_check(
					mixed.get_role_count(BattleFormationData.Role.INFANTRY) == 1,
					"混合编队记录步兵人数"
				)
			if ranged_total > 0:
				model.set_role_count(
					mixed_slot, BattleFormationData.Role.RANGED,
					mini(1, ranged_total)
				)
				_check(
					mixed.get_role_count(BattleFormationData.Role.RANGED) == 1,
					"混合编队记录远程人数"
				)
			_check(
				_assert_role_total(
					model, BattleFormationData.Role.INFANTRY, infantry_total
				),
				"混合编队不重复占用步兵"
			)
			_check(
				_assert_role_total(
					model, BattleFormationData.Role.RANGED, ranged_total
				),
				"混合编队不重复占用远程"
			)

	# 最多 8 个有效编队。
	while true:
		var slot := _first_empty_slot(model)
		if slot < 0:
			break
		var created: bool = false
		for type_value: int in [
			BattleFormationData.FormationType.INFANTRY,
			BattleFormationData.FormationType.RANGED,
			BattleFormationData.FormationType.CAVALRY,
			BattleFormationData.FormationType.MIXED,
		]:
			if model.create_formation(slot, type_value):
				created = true
				break
		if not created:
			break
	_check(
		_first_empty_slot(model) < 0,
		"最多只能创建 8 个编队槽位"
	)
	_check(
		not model.create_formation(
			0, BattleFormationData.FormationType.INFANTRY
		),
		"已占用槽位不能重复创建"
	)

	# 部署：有成员的编队必须全部部署；锁定后不能再编辑。
	for formation: BattleFormationData in model.get_active_formations():
		if formation.has_members():
			_check(
				model.deploy_formation(
					formation.slot_index,
					Vector2(400.0 + float(formation.slot_index) * 200.0, 840.0)
				),
				"有成员编队可以部署"
			)
	_check(model.all_member_formations_deployed(), "全部有成员编队已部署")
	model.lock()
	_check(
		not model.create_formation(
			_first_empty_slot(model), BattleFormationData.FormationType.INFANTRY
		),
		"锁定后不能新增编队"
	)
	_check(
		not model.set_role_count(
			active[0].slot_index, split_role, 0
		),
		"锁定后不能调整人数"
	)


func _first_empty_slot(model: SideScrollFormationModel) -> int:
	for index: int in range(SideScrollFormationModel.MAX_SLOTS):
		if model.formation_at(index) == null:
			return index
	return -1


func _type_for_role(role: int) -> int:
	match role:
		BattleFormationData.Role.RANGED:
			return BattleFormationData.FormationType.RANGED
		BattleFormationData.Role.CAVALRY:
			return BattleFormationData.FormationType.CAVALRY
		_:
			return BattleFormationData.FormationType.INFANTRY


func _other_role(role: int) -> int:
	if role == BattleFormationData.Role.CAVALRY:
		return BattleFormationData.Role.INFANTRY
	return BattleFormationData.Role.CAVALRY


func _assert_role_total(
	model: SideScrollFormationModel, role: int, expected: int
) -> bool:
	var total: int = 0
	for formation: BattleFormationData in model.get_active_formations():
		if formation.accepts_role(role):
			total += formation.get_role_count(role)
	return total == expected


func _assert_no_duplicates(
	model: SideScrollFormationModel, expected_unit_ids: Array[String]
) -> bool:
	var seen: Dictionary = {}
	var count: int = 0
	for formation: BattleFormationData in model.get_active_formations():
		for unit_id: String in formation.member_unit_ids():
			if seen.has(unit_id):
				return false
			seen[unit_id] = true
			count += 1
	return count == expected_unit_ids.size()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[formation_model] OK: %s" % message)
	else:
		_failed = true
		push_error("[formation_model] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	if is_instance_valid(_context):
		_context.queue_free()
