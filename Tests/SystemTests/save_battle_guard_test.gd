extends Node
## 存档战斗门槛测试：离屏 NPC 战斗不阻止保存，玩家战斗仍阻止保存。
## 覆盖：ERR_BUSY 根因修复、存档落盘、读回世界、玩家战斗保护。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/save_battle_guard_test.tscn

const TEST_SLOT: String = "__save_battle_guard__"

var _failed: bool = false


func _ready() -> void:
	await _run()
	SaveManager.delete_save(TEST_SLOT)
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""
	if _failed:
		push_error("[save_guard] 测试失败")
		get_tree().quit(1)
	else:
		print("[save_guard] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)

	var context := WorldContext.new()
	context.name = "SaveBattleGuardTestContext"
	add_child(context)
	_check(WorldInitializer.create_new_world(context), "初始化世界")
	if not context.is_valid_world():
		return
	GameManager.world_context = context
	GameManager.player_party_id = context.player_party_id
	var player := context.get_player_party()
	_check(player != null, "找到玩家部队")
	if player == null:
		return

	var npcs := _find_two_npc_parties(context, player)
	_check(npcs.size() == 2, "找到两支出战 NPC 部队")
	if npcs.size() < 2:
		return
	var left: PartyData = npcs[0]
	var right: PartyData = npcs[1]

	# 离屏 NPC 战斗：不应阻止保存。
	var offscreen := context.battle_manager.start_battle(
		[left.party_id], [right.party_id], left.world_position, true
	)
	_check(offscreen != null, "创建离屏 NPC 战斗")
	if offscreen == null:
		return
	_check(not offscreen.player_involved, "离屏战斗不包含玩家")
	_check(context.battle_manager.has_any_active_battles(), "存在进行中的战斗")
	_check(
		not context.battle_manager.has_player_involved_battle(),
		"离屏 NPC 战斗不视为玩家战斗"
	)
	var save_error: Error = GameManager.save_game(TEST_SLOT)
	_check(
		save_error == OK,
		"离屏 NPC 战斗期间可以保存（实际错误码 %s）" % save_error
	)
	_check(SaveManager.has_save(TEST_SLOT), "存档文件已实际写入")

	# 保存的数据必须可完整读回；战斗会作为临时会话被清除。
	var loaded := SaveManager.load_game(TEST_SLOT)
	_check(loaded != null, "读回刚刚保存的存档")
	if loaded != null:
		var restored := WorldContext.new()
		restored.name = "SaveBattleGuardRestoredContext"
		add_child(restored)
		_check(restored.load_from_save_data(loaded), "恢复世界数据")
		_check(restored.is_valid_world(), "恢复后的世界有效")
		_check(
			not restored.battle_manager.has_any_active_battles(),
			"读档后不存在残留战斗会话"
		)
		_check(
			restored.get_player_party() != null,
			"读档后玩家部队存在"
		)
		restored.queue_free()

	# 清理离屏战斗，再验证玩家战斗仍被保护。
	_check(
		context.battle_manager.abort_battle(offscreen.battle_id),
		"清理离屏测试战斗"
	)
	var player_session := context.battle_manager.start_battle(
		[player.party_id], [left.party_id], player.world_position, true
	)
	_check(player_session != null, "创建玩家参与的战斗")
	if player_session != null:
		_check(
			context.battle_manager.has_player_involved_battle(),
			"玩家战斗被识别"
		)
		_check(
			GameManager.save_game(TEST_SLOT) == ERR_BUSY,
			"玩家战斗期间仍禁止存档"
		)
		_check(
			context.battle_manager.abort_battle(player_session.battle_id),
			"清理玩家测试战斗"
		)

	context.queue_free()


func _find_two_npc_parties(
	context: WorldContext, player: PartyData
) -> Array[PartyData]:
	var result: Array[PartyData] = []
	for party: PartyData in context.party_manager.get_all_parties():
		if party == null or party.party_id == player.party_id:
			continue
		if not party.is_available_for_world():
			continue
		if party.member_unit_ids.is_empty():
			continue
		if context.battle_manager.get_battle_for_party(party.party_id) != null:
			continue
		result.append(party)
		if result.size() >= 2:
			break
	return result


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[save_guard] OK: %s" % message)
	else:
		_failed = true
		push_error("[save_guard] FAIL: %s" % message)
