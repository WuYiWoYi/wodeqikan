extends Node
## 统一按繁荣度税收与金额精度测试：基础税率、地点户数范围、两位小数四舍五入。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/UnitTests/tax_calculator_test.tscn

var _failed: bool = false


func _ready() -> void:
	_test_household_tax()
	_test_rounding()
	_test_config_ranges()
	if _failed:
		push_error("[tax] 测试失败")
		get_tree().quit(1)
	else:
		print("[tax] 全部通过")
		get_tree().quit(0)


func _test_household_tax() -> void:
	var cases: Array[Dictionary] = [
		{"prosperity": 100.0, "expected": 10.0},
		{"prosperity": 150.0, "expected": 15.0},
		{"prosperity": 300.0, "expected": 30.0},
		{"prosperity": 1000.0, "expected": 100.0},
		{"prosperity": 1500.0, "expected": 150.0},
		{"prosperity": 2000.0, "expected": 200.0},
	]
	for case: Dictionary in cases:
		var prosperity: float = float(case["prosperity"])
		var expected: float = float(case["expected"])
		_check(
			is_equal_approx(
				TaxCalculator.compute_daily_tax(prosperity),
				expected
			),
			"%.0f 繁荣度每日税收为 %s" % [
				prosperity, GoldUtils.format(expected)
			]
		)
	_check(
		TaxCalculator.compute_daily_tax(0.0) == 0.0,
		"0 繁荣度税收为 0"
	)
	_check(
		TaxCalculator.compute_daily_tax(-10.0) == 0.0,
		"负繁荣度税收为 0"
	)
	_check(
		is_equal_approx(
			TaxCalculator.compute_daily_tax(137, 0.1),
			13.7
		),
		"小数税收保留两位精度"
	)


func _test_rounding() -> void:
	_check(
		is_equal_approx(GoldUtils.normalize(10.004), 10.0),
		"10.004 舍入为 10.00"
	)
	_check(
		is_equal_approx(GoldUtils.normalize(10.005), 10.01),
		"10.005 四舍五入为 10.01"
	)
	_check(
		is_equal_approx(GoldUtils.normalize(10.126), 10.13),
		"10.126 四舍五入为 10.13"
	)
	_check(GoldUtils.format(10.005) == "10.01", "显示格式与舍入一致")
	_check(GoldUtils.to_cents(10.005) == 1001, "金额转整数分使用同一舍入")
	_check(
		is_equal_approx(GoldUtils.from_cents(1001), 10.01),
		"整数分还原为两位小数"
	)


func _test_config_ranges() -> void:
	var config := SettlementEconomyConfig.new()
	_check(
		config.village_households_min == 100
			and config.village_households_max == 300,
		"村庄户数范围为 100–300"
	)
	_check(
		config.town_households_min == 1000
			and config.town_households_max == 1500,
		"城镇户数范围为 1000–1500"
	)
	_check(
		config.castle_households_min == 200
			and config.castle_households_max == 400,
		"城堡户数范围为 200–400"
	)
	_check(
		config.town_prosperity_min == 1000
			and config.town_prosperity_max == 2000,
		"城镇初始繁荣度范围为 1000–2000"
	)
	_check(
		config.castle_prosperity_min == 200
			and config.castle_prosperity_max == 400,
		"城堡初始繁荣度范围为 200–400"
	)
	_check(
		is_equal_approx(config.tax_per_prosperity_per_day, 0.1),
		"基础税率为每点繁荣度每日 0.1 金币"
	)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[tax] OK: %s" % message)
	else:
		_failed = true
		push_error("[tax] FAIL: %s" % message)
