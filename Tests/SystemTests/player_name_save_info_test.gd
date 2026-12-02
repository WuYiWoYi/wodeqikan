extends Node
## 玩家姓名与存档列表信息测试：
## 姓名写入存档、列表显示姓名/游戏天数/真实保存时间、旧存档缺失字段兼容。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . res://Tests/SystemTests/player_name_save_info_test.tscn

const TEST_SLOT: String = "__player_name_save_info_test"
const PLAYER_NAME: String = "存档测试者"
const SAVED_WORLD_SECONDS: float = 144.0
const EXPECTED_PLAY_DAYS: int = 4

var _failed: bool = false
var _context: WorldContext = null


func _ready() -> void:
	_run()
	_cleanup()
	if _failed:
		push_error("[namesave] 测试失败")
		get_tree().quit(1)
	else:
		print("[namesave] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.clear_pauses()
	TimeManager.stop_session()
	SaveManager.delete_save(TEST_SLOT)
	TimeManager.start_session()
	TimeManager.restore_world_time(SAVED_WORLD_SECONDS, TimeManager.SPEED_PAUSED)

	_context = WorldContext.new()
	_context.name = "PlayerNameSaveInfoTestContext"
	add_child(_context)
	_check(
		WorldInitializer.create_new_world(_context, null, PLAYER_NAME),
		"初始化世界并写入姓名"
	)
	if not _context.is_valid_world():
		return
	_check(_context.get_player_name() == PLAYER_NAME, "世界上下文显示玩家姓名")
	var player_unit := _context.get_player_unit()
	_check(
		player_unit != null and player_unit.display_name == PLAYER_NAME,
		"姓名写入玩家角色数据"
	)
	var player_noble := _context.get_player_noble()
	if player_noble != null:
		_check(
			player_noble.display_name == PLAYER_NAME,
			"姓名写入玩家贵族显示名"
		)

	var save := _context.to_save_data()
	_check(save.player.get("player_name", "") == PLAYER_NAME, "姓名写入存档玩家数据")
	_check(
		is_equal_approx(save.world_elapsed_seconds, SAVED_WORLD_SECONDS),
		"存档保存世界累计时间"
	)

	_check(SaveManager.save_game(TEST_SLOT, save) == OK, "测试存档保存成功")
	var info := SaveManager.get_save_info(TEST_SLOT)
	_check(bool(info.get("valid", false)), "存档列表信息有效")
	_check(info.get("player_name", "") == PLAYER_NAME, "存档列表显示玩家姓名")
	_check(
		int(info.get("play_days", 0)) == EXPECTED_PLAY_DAYS,
		"存档列表按世界时间显示游戏天数"
	)
	var saved_at: String = str(info.get("saved_at", ""))
	_check(not saved_at.strip_edges().is_empty(), "存档列表包含真实保存时间")

	# 模拟旧存档：删除 player_name 字段后仍可读取，列表回退为未知人物。
	var path: String = SaveManager.get_slot_path(TEST_SLOT)
	var file := FileAccess.open(path, FileAccess.READ)
	var payload: Dictionary = {}
	if file != null:
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		file.close()
		if parsed is Dictionary:
			payload = parsed
	_check(not payload.is_empty(), "读取存档 JSON 用于旧档兼容测试")
	if payload.is_empty():
		return
	var player_block: Dictionary = payload.get("player", {})
	player_block.erase("player_name")
	payload["player"] = player_block
	var writer := FileAccess.open(path, FileAccess.WRITE)
	if writer != null:
		writer.store_string(JSON.stringify(payload, "\t"))
		writer.close()

	var old_info := SaveManager.get_save_info(TEST_SLOT)
	_check(bool(old_info.get("valid", false)), "旧存档缺失姓名仍可读取")
	_check(old_info.get("player_name", "") == "未知人物", "旧存档姓名回退为未知人物")
	_check(
		int(old_info.get("play_days", 0)) == EXPECTED_PLAY_DAYS,
		"旧存档仍能显示游戏天数"
	)

	var old_save := SaveManager.load_game(TEST_SLOT)
	_check(old_save != null, "旧存档缺失姓名仍可解析为 SaveData")
	if old_save == null:
		return
	_check(
		not old_save.player.has("player_name"),
		"旧存档确实没有姓名字段"
	)
	var restored := WorldContext.new()
	restored.name = "PlayerNameSaveInfoRestoredContext"
	add_child(restored)
	_check(restored.load_from_save_data(old_save), "旧存档缺失姓名仍能加载世界")
	if restored.is_valid_world():
		_check(
			restored.get_player_name() == PLAYER_NAME,
			"旧存档从玩家身份回退姓名且不显示未知人物"
		)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[namesave] OK: %s" % message)
	else:
		_failed = true
		push_error("[namesave] FAIL: %s" % message)


func _cleanup() -> void:
	SaveManager.delete_save(TEST_SLOT)
	TimeManager.stop_session()
	TimeManager.clear_pauses()
