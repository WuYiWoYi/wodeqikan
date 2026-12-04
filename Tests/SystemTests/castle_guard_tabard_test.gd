extends Node
## 城堡驻军家族罩袍测试：
## - 驻军罩袍来自城堡真实所有者家族（owner_house_id → banner_id → FamilyConfig）；
## - 只改变本次场景表现，不修改 UnitData.appearance / family_id；
## - 所有者变化后重新进入场景，罩袍跟随新家族；
## - 无主城堡保留单位自身外观，不借用其他家族罩袍。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . res://Tests/SystemTests/castle_guard_tabard_test.tscn

var _failed: bool = false
var _context: WorldContext = null
var _castle_data: SettlementData = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[guard_tabard] 测试失败")
		get_tree().quit(1)
	else:
		print("[guard_tabard] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)

	_context = WorldContext.new()
	_context.name = "CastleGuardTabardTestContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	if not _context.is_valid_world():
		return
	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id

	_castle_data = _find_castle_with_owner_family()
	_check(_castle_data != null, "找到有所有者家族的城堡")
	if _castle_data == null:
		return

	var original_owner: String = _castle_data.owner_house_id
	var owner_family := _family_for_house(original_owner)
	_check(owner_family != null, "所有者家族配置存在")
	if owner_family == null:
		return

	var appearance_snapshot := _snapshot_garrison_appearance()
	await _test_castle_uses_owner_family(owner_family, appearance_snapshot)

	var other_house := _find_other_house_with_family(original_owner, owner_family)
	_check(other_house != null, "找到另一个可测试的所有者家族")
	if other_house != null:
		_castle_data.owner_house_id = other_house.house_id
		var other_family := _family_for_house(other_house.house_id)
		_check(other_family != null and other_family != owner_family,
			"新所有者使用不同家族配置")
		await _test_castle_uses_owner_family(other_family, appearance_snapshot)
		_castle_data.owner_house_id = original_owner

	_castle_data.owner_house_id = ""
	await _test_castle_without_owner(appearance_snapshot)
	_castle_data.owner_house_id = original_owner


## 当前所有者家族：每个展示中的驻军都必须使用该家族罩袍，且数据未被改写。
func _test_castle_uses_owner_family(
	family: FamilyConfig, appearance_snapshot: Dictionary
) -> void:
	var castle := await _create_castle_scene()
	if castle == null:
		return
	var checked: int = 0
	for visual: UnitVisual in castle.get_guard_visuals():
		if visual == null or visual.unit_data == null:
			continue
		var unit: UnitData = visual.unit_data
		var use_primary: bool = UnitAppearance.get_tabard_variant(unit) != "SECONDARY"
		_check(visual.has_family_tabard_override(),
			"驻军使用表现层家族罩袍覆盖")
		_check(
			visual.get_effective_tabard_texture_path()
				== family.get_tabard_texture_path(use_primary),
			"罩袍贴图来自所有者家族"
		)
		_check(
			visual.get_tabard_color() == family.get_tabard_color(use_primary),
			"罩袍回退色来自所有者家族"
		)
		if appearance_snapshot.has(unit.unit_id):
			var snapshot: Dictionary = appearance_snapshot[unit.unit_id]
			_check(unit.appearance == snapshot["appearance"],
				"场景表现不修改士兵外观数据")
			_check(unit.family_id == snapshot["family_id"],
				"场景表现不修改士兵家族字段")
		checked += 1
	_check(checked > 0, "城堡展示至少一名驻军")
	castle.queue_free()
	await get_tree().process_frame


## 无主城堡：不借用其他家族罩袍，保留单位自身原有外观。
func _test_castle_without_owner(appearance_snapshot: Dictionary) -> void:
	var castle := await _create_castle_scene()
	if castle == null:
		return
	var checked: int = 0
	for visual: UnitVisual in castle.get_guard_visuals():
		if visual == null or visual.unit_data == null:
			continue
		var unit: UnitData = visual.unit_data
		_check(not visual.has_family_tabard_override(),
			"无主城堡驻军不使用家族覆盖")
		var own_path: String = str(unit.appearance.get("tabard_texture_path", ""))
		_check(
			visual.get_effective_tabard_texture_path() == own_path,
			"无主城堡驻军保留自身罩袍"
		)
		if appearance_snapshot.has(unit.unit_id):
			_check(unit.appearance == appearance_snapshot[unit.unit_id]["appearance"],
				"无主分支同样不修改士兵外观数据")
		checked += 1
	_check(checked > 0, "无主城堡仍展示真实驻军")
	castle.queue_free()
	await get_tree().process_frame


func _create_castle_scene() -> CastleScene:
	GameManager.current_settlement_id = _castle_data.settlement_id
	var packed := load(SceneManager.CASTLE_SCENE) as PackedScene
	var castle := packed.instantiate() as CastleScene
	_check(castle != null, "实例化城堡场景")
	if castle == null:
		return null
	add_child(castle)
	await get_tree().process_frame
	await get_tree().process_frame
	return castle


func _snapshot_garrison_appearance() -> Dictionary:
	var snapshot: Dictionary = {}
	if _castle_data == null:
		return snapshot
	for unit: UnitData in _context.garrison_manager.get_garrison_units(
		_castle_data.settlement_id
	):
		if unit != null:
			snapshot[unit.unit_id] = {
				"appearance": unit.appearance.duplicate(true),
				"family_id": unit.family_id,
			}
	return snapshot


func _find_castle_with_owner_family() -> SettlementData:
	var fallback: SettlementData = null
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement.settlement_type != SettlementData.SettlementType.CASTLE:
			continue
		if _context.garrison_manager.get_garrison_units(
			settlement.settlement_id
		).is_empty():
			continue
		if fallback == null:
			fallback = settlement
		if _family_for_house(settlement.owner_house_id) != null:
			return settlement
	return fallback


func _family_for_house(house_id: String) -> FamilyConfig:
	if house_id.is_empty():
		return null
	var house := _context.house_manager.get_house(house_id)
	if house == null or house.banner_id.is_empty():
		return null
	return _context.family_registry.get_config(house.banner_id)


func _find_other_house_with_family(
	excluded_house_id: String, excluded_family: FamilyConfig
) -> HouseData:
	for house: HouseData in _context.house_manager.get_all_houses():
		if house == null or house.house_id == excluded_house_id:
			continue
		var family := _family_for_house(house.house_id)
		if family != null and family != excluded_family:
			return house
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[guard_tabard] OK: %s" % message)
	else:
		_failed = true
		push_error("[guard_tabard] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""
	GameManager.current_settlement_id = ""
	if is_instance_valid(_context):
		_context.queue_free()
