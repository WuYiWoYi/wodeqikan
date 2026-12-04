extends Node
## 大地图昼夜遮罩测试：时间区间、平滑过渡、暂停/倍速/读档所依赖的
## “只读世界累计秒数”接口，以及遮罩不拦截鼠标输入。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . res://Tests/UnitTests/day_night_overlay_test.tscn

const DayNightOverlayScript = preload(
	"res://Scripts/UI/WorldMap/day_night_overlay.gd"
)

var _failed: bool = false


func _ready() -> void:
	_run()
	if _failed:
		push_error("[day_night] 测试失败")
		get_tree().quit(1)
	else:
		print("[day_night] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	var overlay := DayNightOverlayScript.new()
	add_child(overlay)
	_test_day_alpha()
	_test_transition_is_smooth(overlay)
	_test_overlay_is_input_transparent(overlay)
	overlay.queue_free()


## 08:00–17:00 完全透明；19:00–次日 06:00 保持夜晚固定暗度。
func _test_day_alpha() -> void:
	for hour_value: float in [0.0, 3.0, 6.0, 8.0, 12.0, 16.0, 19.0, 23.0]:
		var alpha := DayNightOverlayScript.compute_night_alpha(
			_seconds_for_hour(hour_value)
		)
		var expected: float = (
			0.0 if hour_value >= 8.0 and hour_value < 17.0
			else DayNightOverlayScript.NIGHT_MAX_ALPHA
		)
		_check(
			is_equal_approx(alpha, expected),
			"%.1f 时遮罩透明度为 %.2f（实际 %.2f）" % [hour_value, expected, alpha]
		)


## 黎明/黄昏内部必须严格位于 0 与夜晚暗度之间，且相邻采样连续变化。
func _test_transition_is_smooth(overlay) -> void:
	var dawn_start := DayNightOverlayScript.compute_night_alpha(
		_seconds_for_hour(DayNightOverlayScript.DAWN_START_HOUR)
	)
	var dawn_mid := DayNightOverlayScript.compute_night_alpha(
		_seconds_for_hour(DayNightOverlayScript.DAWN_START_HOUR + 1.0)
	)
	var day_start := DayNightOverlayScript.compute_night_alpha(
		_seconds_for_hour(DayNightOverlayScript.DAY_START_HOUR)
	)
	_check(
		is_equal_approx(dawn_start, DayNightOverlayScript.NIGHT_MAX_ALPHA),
		"黎明起点仍为夜晚暗度"
	)
	_check(
		dawn_mid > 0.0 and dawn_mid < DayNightOverlayScript.NIGHT_MAX_ALPHA,
		"黎明中间处于过渡状态"
	)
	_check(is_zero_approx(day_start), "白天起点完全透明")

	var previous: float = dawn_start
	var continuous: bool = true
	var samples: int = 80
	for index: int in range(1, samples + 1):
		var hour_value: float = (
			DayNightOverlayScript.DAWN_START_HOUR
			+ 2.0 * float(index) / float(samples)
		)
		var alpha := DayNightOverlayScript.compute_night_alpha(
			_seconds_for_hour(hour_value)
		)
		if alpha > previous + 0.001 or previous - alpha > 0.20:
			continuous = false
		previous = alpha
	_check(continuous, "黎明过渡单调且无突变")

	# 黄昏对称：0 → 夜晚暗度，19:00 后保持夜晚。
	var dusk_mid := DayNightOverlayScript.compute_night_alpha(
		_seconds_for_hour(DayNightOverlayScript.DUSK_START_HOUR + 1.0)
	)
	var night := DayNightOverlayScript.compute_night_alpha(
		_seconds_for_hour(DayNightOverlayScript.NIGHT_START_HOUR)
	)
	_check(
		dusk_mid > 0.0 and dusk_mid < DayNightOverlayScript.NIGHT_MAX_ALPHA,
		"黄昏中间处于过渡状态"
	)
	_check(
		is_equal_approx(night, DayNightOverlayScript.NIGHT_MAX_ALPHA),
		"夜晚起点达到固定暗度"
	)

	# 实例接口：同一世界时间重复设置不改变结果；白天自动恢复透明。
	overlay.set_world_seconds(_seconds_for_hour(12.0))
	_check(is_zero_approx(overlay.get_night_alpha()), "实例在白天完全透明")
	overlay.set_world_seconds(_seconds_for_hour(22.0))
	_check(
		is_equal_approx(overlay.get_night_alpha(), DayNightOverlayScript.NIGHT_MAX_ALPHA),
		"实例在夜晚显示暗色遮罩"
	)
	overlay.set_world_seconds(_seconds_for_hour(22.0))
	_check(
		is_equal_approx(overlay.get_night_alpha(), DayNightOverlayScript.NIGHT_MAX_ALPHA),
		"重复读取同一世界时间结果稳定"
	)


func _test_overlay_is_input_transparent(overlay) -> void:
	_check(
		overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"昼夜遮罩不拦截鼠标点击"
	)
	_check(
		overlay.anchor_right == 1.0 and overlay.anchor_bottom == 1.0,
		"昼夜遮罩铺满整个视口"
	)


func _seconds_for_hour(hour_value: float) -> float:
	return hour_value * TimeManager.REAL_SECONDS_PER_GAME_HOUR


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[day_night] OK: %s" % message)
	else:
		_failed = true
		push_error("[day_night] FAIL: %s" % message)
