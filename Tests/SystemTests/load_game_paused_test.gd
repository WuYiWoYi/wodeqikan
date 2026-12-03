extends Node
## 读档时间状态测试：暂停/1x/2x 保存后读取，统一以暂停进入大地图。
## 覆盖：累计时间与玩家位置不变、暂停 UI 同步、点击 1x/2x 可恢复流动。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/load_game_paused_test.tscn

const TEST_SLOT: String = "__load_paused__"

var _failed: bool = false


func _ready() -> void:
	# 场景切换只释放 current_scene；测试节点脱离后可在多次读档间保留。
	get_tree().current_scene = null
	await get_tree().process_frame
	await _run()
	GameManager.enter_main_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	SaveManager.delete_save(TEST_SLOT)
	if _failed:
		push_error("[load_paused] 测试失败")
		get_tree().quit(1)
	else:
		print("[load_paused] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	_check(GameManager.start_new_game(), "新游戏成功")
	await _wait_frames(2)
	_check(
		is_equal_approx(
			TimeManager.get_base_world_speed(), TimeManager.SPEED_PAUSED
		),
		"新游戏初始时间行为保持原样（暂停）"
	)
	GameManager.enter_main_menu()
	await _wait_frames(2)

	var speeds: Array[float] = [
		TimeManager.SPEED_PAUSED,
		TimeManager.SPEED_NORMAL,
		TimeManager.SPEED_DOUBLE,
	]
	for index: int in range(speeds.size()):
		var saved_speed: float = speeds[index]
		_check(GameManager.start_new_game(), "创建第 %d 次测试世界" % (index + 1))
		await _wait_frames(2)
		var world_time: float = 1200.0 + float(index) * 300.0
		TimeManager.restore_world_time(world_time, saved_speed)
		var player := GameManager.world_context.get_player_party()
		_check(player != null, "测试世界存在玩家部队")
		if player == null:
			return
		var saved_position: Vector2 = player.world_position
		_check(
			GameManager.save_game(TEST_SLOT) == OK,
			"在 %s 倍率下保存成功" % _speed_name(saved_speed)
		)

		GameManager.enter_main_menu()
		await _wait_frames(2)
		_check(GameManager.load_game(TEST_SLOT), "读取 %s 存档成功" % _speed_name(saved_speed))
		await _wait_frames(2)

		var scene := get_tree().current_scene
		_check(
			scene != null and scene.name == "WorldMap",
			"读档进入 WorldMap"
		)
		_check(
			is_equal_approx(
				TimeManager.get_base_world_speed(), TimeManager.SPEED_PAUSED
			),
			"存档为 %s 时读档后基础倍率为暂停" % _speed_name(saved_speed)
		)
		_check(
			is_zero_approx(TimeManager.get_effective_world_scale()),
			"读档后有效时间流速为 0"
		)
		_check(
			is_equal_approx(TimeManager.world_elapsed_seconds, world_time),
			"读档保留世界累计时间"
		)
		var restored := GameManager.world_context.get_player_party()
		_check(
			restored != null and restored.world_position == saved_position,
			"读档保留玩家位置"
		)

		if scene == null:
			return
		var pause_button := scene.find_child("PauseButton", true, false) as Button
		var one_button := scene.find_child("SpeedOneButton", true, false) as Button
		var two_button := scene.find_child("SpeedTwoButton", true, false) as Button
		var pause_tip := scene.find_child("WorldPausedTip", true, false) as Label
		var time_label := scene.find_child("WorldTimeLabel", true, false) as Label
		_check(
			pause_button != null and pause_button.button_pressed,
			"时间控制 UI 同步显示暂停"
		)
		_check(
			pause_tip != null and pause_tip.visible,
			"大地图显示已暂停提示"
		)
		_check(
			time_label != null and time_label.text.contains("暂停"),
			"世界时间文字显示暂停"
		)

		if one_button != null:
			one_button.pressed.emit()
			await get_tree().process_frame
			_check(
				is_equal_approx(
					TimeManager.get_effective_world_scale(), TimeManager.SPEED_NORMAL
				),
				"点击 1x 后恢复时间流动"
			)
			_check(
				one_button.button_pressed and not pause_button.button_pressed,
				"点击 1x 后按钮状态同步"
			)
			_check(
				pause_tip == null or not pause_tip.visible,
				"点击 1x 后隐藏暂停提示"
			)
		if two_button != null:
			two_button.pressed.emit()
			await get_tree().process_frame
			_check(
				is_equal_approx(
					TimeManager.get_effective_world_scale(), TimeManager.SPEED_DOUBLE
				),
				"点击 2x 后恢复二倍速"
			)
			_check(
				two_button.button_pressed and not one_button.button_pressed,
				"点击 2x 后按钮状态同步"
			)

		GameManager.enter_main_menu()
		await _wait_frames(2)


func _speed_name(speed: float) -> String:
	if is_zero_approx(speed):
		return "暂停"
	if is_equal_approx(speed, TimeManager.SPEED_NORMAL):
		return "1x"
	return "2x"


func _wait_frames(count: int) -> void:
	for _index: int in range(count):
		await get_tree().process_frame


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[load_paused] OK: %s" % message)
	else:
		_failed = true
		push_error("[load_paused] FAIL: %s" % message)
