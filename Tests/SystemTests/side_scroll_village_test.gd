extends Node
## 横板村庄（阶段 1）测试：左右移动、地面站位、NPC 距离交互、长按 TAB 离开。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . res://Tests/SystemTests/side_scroll_village_test.tscn

var _failed: bool = false
var _context: WorldContext = null
var _village: SideScrollVillageScene = null
var _player_unit: UnitData = null
var _equipment_before: Dictionary = {}
var _exit_signal_received: bool = false


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[side_scroll_village] 测试失败")
		get_tree().quit(1)
	else:
		print("[side_scroll_village] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)

	_context = WorldContext.new()
	_context.name = "SideScrollVillageTestContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	if not _context.is_valid_world():
		return

	var village := _find_village()
	_check(village != null, "存在村庄")
	if village == null:
		return
	_check(
		village.scene_path == SceneManager.VILLAGE_SCENE,
		"新世界默认使用原有村庄场景（横板场景保留）"
	)
	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id
	GameManager.current_settlement_id = village.settlement_id

	var player_party := _context.get_player_party()
	for unit_id: String in player_party.member_unit_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit != null and unit.is_player_character:
			_player_unit = unit
			break
	_check(_player_unit != null, "找到玩家角色")
	if _player_unit == null:
		return
	_equipment_before = _player_unit.equipment.duplicate(true)
	var unit_count_before: int = _context.unit_manager.get_all_units().size()

	var packed := load(
		"res://Scenes/Village/side_scroll_village.tscn"
	) as PackedScene
	_village = packed.instantiate() as SideScrollVillageScene
	add_child(_village)
	await get_tree().process_frame
	await get_tree().process_frame

	_check(
		is_equal_approx(_village.get_player_position().y, SideScrollVillageScene.GROUND_Y),
		"玩家脚底固定在地面"
	)
	_check(
		is_equal_approx(_village.get_elder_position().y, SideScrollVillageScene.GROUND_Y),
		"村庄头人具有横板地面站位"
	)
	_check(
		_village.get_elder_position().x != VillageScene.ELDER_POSITION.x,
		"村庄头人使用横板村庄位置"
	)
	_check(
		_village.get_player_visual() != null
			and _village.get_player_visual().unit_data == _player_unit,
		"横板村庄复用玩家权威 UnitData"
	)
	_check(
		_village.find_child("VillageElderVisual", true, false) != null,
		"横板村庄保留村庄头人 NPC"
	)
	_check(
		_village.get_candidate_count()
			== village.adventurer_candidates.size(),
		"横板村庄保留已有冒险者候选人数"
	)

	var candidate_on_ground: bool = true
	for candidate: AdventurerCandidateData in village.get_all_adventurer_candidates():
		if candidate == null or candidate.is_noble:
			continue
		var candidate_position := _village.get_candidate_position(candidate.candidate_id)
		if not is_equal_approx(candidate_position.y, SideScrollVillageScene.GROUND_Y):
			candidate_on_ground = false
	_check(candidate_on_ground, "候选 NPC 全部站在横板地面上")

	await _test_movement()
	_test_interaction()
	_test_tab_exit()

	_check(_player_unit.equipment == _equipment_before, "横板村庄不修改玩家装备数据")
	_check(
		_context.unit_manager.get_all_units().size() == unit_count_before,
		"横板村庄不复制或删除单位"
	)
	_check(_player_unit.current_hp > 0, "横板村庄不改写玩家权威生命值")


func _test_movement() -> void:
	_village.set_player_position(Vector2(1000.0, 300.0))
	var position_before: Vector2 = _village.get_player_position()
	_check(
		is_equal_approx(position_before.y, SideScrollVillageScene.GROUND_Y),
		"测试放置位置被收敛到地面"
	)

	# 只按纵向输入不应移动横板角色。
	_village.set_test_input(Vector2(0.0, 1.0), true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(
		_village.get_player_position().is_equal_approx(position_before),
		"纵向输入不移动横板村庄角色"
	)

	# A / D 左右移动。
	_village.set_test_input(Vector2.RIGHT, true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(
		_village.get_player_position().x > position_before.x,
		"向右输入使横板村庄角色向右移动"
	)
	_check(
		is_equal_approx(
			_village.get_player_position().y, SideScrollVillageScene.GROUND_Y
		),
		"移动过程中保持地面高度"
	)
	_village.set_test_input(Vector2.ZERO, false)


func _test_interaction() -> void:
	_village.set_player_position(
		_village.get_elder_position() + Vector2(-80.0, 0.0)
	)
	_check(_village.try_interact_with_elder(), "靠近头人后可以打开对话")
	_check(_village.is_dialogue_open(), "横板村庄对话界面打开")
	if _village.is_dialogue_open():
		_village.call("_close_dialogue")


func _test_tab_exit() -> void:
	_village.set_auto_return_enabled(false)
	_village.exit_requested.connect(_on_exit_requested)

	# 短按后松开：进度清零，不离开村庄。
	_village.set_test_tab_hold(true)
	_village.advance_tab_exit(0.4)
	_village.set_test_tab_hold(false)
	_village.advance_tab_exit(0.1)
	_check(
		is_zero_approx(_village.get_tab_hold_progress()),
		"松开 TAB 后离开进度清零"
	)
	_check(not _village.is_returning_to_world(), "短按 TAB 不离开村庄")

	# 长按满 1 秒：触发返回请求。
	_village.set_test_tab_hold(true)
	_village.advance_tab_exit(0.6)
	_check(
		_village.get_tab_hold_progress() > 0.5
			and not _village.is_returning_to_world(),
		"长按过程中显示进度且尚未离开"
	)
	_village.advance_tab_exit(0.5)
	_check(_exit_signal_received, "长按 TAB 满 1 秒触发离开请求")
	_check(_village.is_returning_to_world(), "长按 TAB 后进入返回状态")
	_village.set_test_tab_hold(false)


func _on_exit_requested() -> void:
	_exit_signal_received = true


func _find_village() -> SettlementData:
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement.settlement_type == SettlementData.SettlementType.VILLAGE:
			return settlement
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[side_scroll_village] OK: %s" % message)
	else:
		_failed = true
		push_error("[side_scroll_village] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""
	GameManager.current_settlement_id = ""
	GameManager.pending_settlement_latch_id = ""
	if is_instance_valid(_village):
		_village.queue_free()
	if is_instance_valid(_context):
		_context.queue_free()
