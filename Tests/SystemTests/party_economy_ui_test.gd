extends Node
## 部队面板经济 UI 测试：金币/工资显示、坐骑装备/卸下与背包守恒；
## 逐槽位换装与兵种晋升入口不提供，数据层晋升系统保持可用。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . res://Tests/SystemTests/party_economy_ui_test.tscn

const MOUNT_ID: String = "mount_horse_01"
const TOKEN_ID: String = "promotion_rank_token"

var _failed: bool = false
var _context: WorldContext = null
var _map: Node = null
var _panel: PartyPanel = null
var _player: PartyData = null


func _ready() -> void:
	await _run()
	_cleanup()
	if _failed:
		push_error("[economyui] 测试失败")
		get_tree().quit(1)
	else:
		print("[economyui] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)

	_context = WorldContext.new()
	_context.name = "PartyEconomyUIContext"
	add_child(_context)
	_check(WorldInitializer.create_new_world(_context), "初始化世界")
	if not _context.is_valid_world():
		return
	_player = _context.get_player_party()
	GameManager.world_context = _context
	GameManager.player_party_id = _context.player_party_id

	var packed := load("res://Scenes/WorldMap/world_map.tscn") as PackedScene
	_map = packed.instantiate()
	add_child(_map)
	await get_tree().process_frame
	await get_tree().process_frame

	var button := _map.find_child("PartyButton", true, false) as Button
	_check(button != null, "大地图存在部队按钮")
	if button == null:
		return
	button.pressed.emit()
	await get_tree().process_frame
	_panel = _map.find_child("PartyPanel", true, false) as PartyPanel
	_check(_panel != null and _panel.visible, "打开部队面板")
	if _panel == null:
		return

	_test_overview()
	_test_detail_without_management_ui()
	await _test_mount_controls()
	_test_promotion_data_layer()


func _test_overview() -> void:
	var gold := _panel.find_child("PartyPanelGoldLabel", true, false) as Label
	var wage := _panel.find_child("PartyPanelWageLabel", true, false) as Label
	_check(gold == null, "概况不再重复显示金币")
	_check(wage != null and wage.text.contains("28"), "部队面板显示每日工资总额")


## 详情面板只保留身份、经验、工资、战斗属性、坐骑管理与履历，
## 不再显示逐槽位装备管理与兵种晋升入口。
func _test_detail_without_management_ui() -> void:
	var militia := _find_member_unit("infantry_militia", false)
	_check(militia != null, "找到未骑乘民兵")
	if militia == null:
		return
	_select_member(militia.unit_id)

	_check(
		_panel.find_child("DetailEquipmentManagement", true, false) == null
			and _panel.find_child("DetailEquipment_WEAPON", true, false) == null,
		"详情不再显示装备管理"
	)
	_check(
		_panel.find_child("DetailMountSection", true, false) != null
			and _panel.find_child("DetailUnequipMountButton", true, false) != null,
		"详情保留坐骑分区与卸下坐骑入口"
	)
	_check(
		_panel.find_child("DetailMountOption", true, false) != null
			and _panel.find_child("DetailEquipMountButton", true, false) != null,
		"详情恢复装备坐骑入口"
	)
	_check(
		_panel.find_child("DetailPromotionSection", true, false) == null
			and _panel.find_child("DetailPromotionButton", true, false) == null,
		"详情不再显示兵种晋升入口"
	)
	var history_section := _panel.find_child(
		"DetailHistorySection", true, false
	) as VBoxContainer
	var history_title := _panel.find_child(
		"DetailHistoryTitle", true, false
	) as Label
	_check(history_section != null and history_section.visible, "详情保留独立履历分区")
	_check(history_title != null and history_title.text == "士兵履历", "履历分区标题正确")


## UI 装备/卸下坐骑：必须同时更新士兵状态与背包马匹，且其他属性不变。
func _test_mount_controls() -> void:
	var militia := _find_member_unit("infantry_militia", false)
	_check(militia != null, "找到未骑乘民兵")
	if militia == null:
		return
	_select_member(militia.unit_id)
	await get_tree().process_frame

	var hp_before: int = militia.max_hp
	var attack_before: int = militia.attack
	var wage_before: int = militia.wage
	var stock_before: int = _context.player_profile.get_item_count(MOUNT_ID)
	_check(stock_before >= 1, "背包有可用于测试的马匹")

	var option := _panel.find_child("DetailMountOption", true, false) as OptionButton
	var equip := _panel.find_child("DetailEquipMountButton", true, false) as Button
	var unequip := _panel.find_child("DetailUnequipMountButton", true, false) as Button
	_check(option != null and option.item_count >= 1, "坐骑下拉框列出背包马匹")
	_check(equip != null and not equip.disabled, "未骑乘时可装备坐骑")
	_check(unequip != null and unequip.disabled, "未骑乘时不能卸下")
	if option == null or equip == null or unequip == null:
		return

	option.select(0)
	equip.pressed.emit()
	await get_tree().process_frame

	_check(militia.is_mounted, "点击装备后士兵进入骑乘状态")
	_check(
		_context.player_profile.get_item_count(MOUNT_ID) == stock_before - 1,
		"装备坐骑扣除背包马匹"
	)
	_check(militia.max_hp == hp_before and militia.attack == attack_before,
		"装备坐骑不改变基础生命与攻击")
	_check(militia.wage == wage_before, "装备坐骑不改变工资")
	_check(not unequip.disabled, "骑乘后可卸下坐骑")
	_check(equip.disabled, "骑乘后不能再装备第二匹马")

	unequip.pressed.emit()
	await get_tree().process_frame

	_check(not militia.is_mounted, "点击卸下后恢复步兵状态")
	_check(
		_context.player_profile.get_item_count(MOUNT_ID) == stock_before,
		"卸下坐骑返还同一匹马到背包"
	)
	_check(militia.wage == wage_before, "卸下坐骑不改变工资")
	_check(not equip.disabled and unequip.disabled, "卸下后入口恢复为可装备状态")


## 数据层晋升系统不受 UI 精简影响：仍按凭证与兵种配置正常晋升。
func _test_promotion_data_layer() -> void:
	var militia := _find_member_unit("infantry_militia", false)
	_check(militia != null, "找到用于晋升数据层测试的民兵")
	if militia == null:
		return
	var tokens_before: int = _context.player_profile.get_item_count(TOKEN_ID)
	_check(tokens_before > 0, "背包有晋升凭证")
	_check(
		_context.unit_manager.promote_tier(
			militia.unit_id, _context.player_profile
		),
		"数据层兵种晋升仍然可用"
	)
	_check(militia.config_id == "infantry_trained", "数据层晋升切换为二级兵种")
	_check(
		_context.player_profile.get_item_count(TOKEN_ID) == tokens_before - 1,
		"数据层晋升消耗 1 个凭证"
	)
	_check(militia.wage == 3, "数据层晋升后工资更新为二级工资")


func _find_member_unit(config_id: String, mounted: bool) -> UnitData:
	for unit_id: String in _player.member_unit_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit == null:
			continue
		if unit.config_id == config_id and unit.is_mounted == mounted:
			return unit
	return null


func _select_member(unit_id: String) -> void:
	var item := _panel.find_child("MemberItem_%s" % unit_id, true, false) as PartyMemberItem
	_check(item != null, "成员列表包含目标士兵")
	if item != null:
		item.pressed.emit()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[economyui] OK: %s" % message)
	else:
		_failed = true
		push_error("[economyui] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""
	if is_instance_valid(_map):
		_map.queue_free()
	if is_instance_valid(_context):
		_context.queue_free()
