extends Node
## 场景切换端到端测试：
## 大地图按建筑类型进入城堡/城镇独立场景，旧存档空 scene_path 按类型回退，
## 返回大地图后恢复玩家部队位置所在场景与进入前时间倍率。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . res://Tests/SystemTests/settlement_scene_flow_test.tscn

var _failed: bool = false


func _ready() -> void:
	# 测试节点主动脱离 current_scene，避免场景切换时被释放。
	get_tree().current_scene = null
	await get_tree().process_frame
	await _run()
	_cleanup()
	if _failed:
		push_error("[settlement_flow] 测试失败")
		get_tree().quit(1)
	else:
		print("[settlement_flow] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	_check(GameManager.start_new_game(), "New Game 成功")
	await get_tree().process_frame
	await get_tree().process_frame
	var context := GameManager.world_context
	_check(context != null and context.is_valid_world(), "WorldContext 有效")
	if context == null:
		return
	var map := get_tree().current_scene
	_check(map != null and map.name == "WorldMap", "新游戏进入大地图")
	if map == null or not map.has_method("enter_settlement"):
		_failed = true
		return

	await _test_enter("castle", map, context)
	map = get_tree().current_scene
	await _test_enter("town", map, context)


func _test_enter(kind: String, map: Node, context: WorldContext) -> void:
	var type: SettlementData.SettlementType = (
		SettlementData.SettlementType.CASTLE if kind == "castle"
		else SettlementData.SettlementType.TOWN
	)
	var settlement := _find_settlement(context, type)
	_check(settlement != null, "存在%s" % kind)
	if settlement == null:
		return
	# 模拟旧存档：没有保存小场景路径，仍应按建筑类型加载正确场景。
	settlement.scene_path = ""
	var player := context.get_player_party()
	player.world_position = settlement.world_position
	TimeManager.set_base_world_speed(TimeManager.SPEED_NORMAL)

	var entered: bool = bool(map.call("enter_settlement", settlement.settlement_id))
	_check(entered, "进入%s调用成功" % kind)
	await get_tree().process_frame
	await get_tree().process_frame

	var scene := get_tree().current_scene
	var expected_name := "Castle" if kind == "castle" else "Town"
	_check(scene != null and scene.name == expected_name,
		"旧存档空路径加载%s独立场景" % kind)
	_check(GameManager.current_settlement_id == settlement.settlement_id,
		"记录当前%s ID" % kind)
	_check(TimeManager.has_pause_reason(GameManager.PAUSE_REASON_SMALL_SCENE),
		"%s场景保持世界暂停" % kind)

	var scene_controller := scene as SettlementSceneBase
	_check(scene_controller != null, "%s场景控制器可用" % kind)
	if scene_controller == null:
		return
	scene_controller.call("_request_exit")
	await get_tree().process_frame
	await get_tree().process_frame

	_check(
		get_tree().current_scene != null
			and get_tree().current_scene.name == "WorldMap",
		"离开%s返回大地图" % kind
	)
	_check(not TimeManager.has_pause_reason(GameManager.PAUSE_REASON_SMALL_SCENE),
		"返回后释放小场景暂停")
	_check(
		is_equal_approx(
			TimeManager.get_base_world_speed(), TimeManager.SPEED_NORMAL
		),
		"返回后恢复进入前时间倍率"
	)
	var returned_map := get_tree().current_scene
	_check(
		returned_map != null
			and str(returned_map.call("get_settlement_latch_id"))
				== settlement.settlement_id,
		"返回后记录当前地点供再次进入"
	)


func _find_settlement(
	context: WorldContext, type: SettlementData.SettlementType
) -> SettlementData:
	for settlement: SettlementData in context.settlement_manager.get_all_settlements():
		if settlement.settlement_type == type:
			return settlement
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[settlement_flow] OK: %s" % message)
	else:
		_failed = true
		push_error("[settlement_flow] FAIL: %s" % message)


func _cleanup() -> void:
	GameManager.world_context = null
	GameManager.player_party_id = ""
	GameManager.current_settlement_id = ""
	GameManager.pending_settlement_latch_id = ""
	TimeManager.stop_session()
	TimeManager.clear_pauses()
