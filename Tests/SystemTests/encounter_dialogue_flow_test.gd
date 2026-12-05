extends Node
## 大地图部队交互与对话系统：关系、劫匪、领主与位置查询流程测试。
## 覆盖：关系区间/钳制/持久化、劫匪主动/追击、领主问候/告别/位置查询、
## 投降前置条件/中立确认/敌对王国、敌对领主追击与战斗请求防重复。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . res://Tests/SystemTests/encounter_dialogue_flow_test.tscn

const ControllerScript = preload(
	"res://Scripts/Systems/Dialogue/encounter_dialogue_controller.gd"
)
const RelationshipManagerScript = preload(
	"res://Scripts/Core/World/relationship_manager.gd"
)
const MILITIA_PATH: String = "res://Data/Units/infantry_militia.tres"

const PLAYER_NAME: String = "测试者"

var _failed: bool = false
var _context: WorldContext = null
var _controller: EncounterDialogueController = null
var _config: EncounterTextConfig = null
var _target: NobleData = null
var _target_party: PartyData = null
var _bandit: PartyData = null
var _militia: UnitConfig = null
var _member: NobleData = null
var _member_party: PartyData = null
var _member_unit: UnitData = null
var _original_player_lord_id: String = ""


func _ready() -> void:
	_run()
	_cleanup()
	if _failed:
		push_error("[dlgflow] 测试失败")
		get_tree().quit(1)
	else:
		print("[dlgflow] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.clear_pauses()
	TimeManager.stop_session()
	_context = WorldContext.new()
	_context.name = "EncounterDialogueFlowTestContext"
	add_child(_context)
	_check(
		WorldInitializer.create_new_world(_context, null, PLAYER_NAME),
		"初始化世界并写入玩家姓名"
	)
	if not _context.is_valid_world():
		return
	WorldInitializer.spawn_transient_map_parties(_context)
	_check(_context.get_player_name() == PLAYER_NAME, "玩家姓名由世界上下文提供")
	_config = EncounterTextConfig.create_default()
	_controller = ControllerScript.new()
	_controller.setup(_context, _config)
	_militia = load(MILITIA_PATH) as UnitConfig
	_target = _pick_target_noble()
	_bandit = _find_party(WorldInitializer.BANDIT_PARTY_NAME)
	_check(
		_target != null and _bandit != null and _militia != null,
		"找到可交互领主、劫匪与民兵配置"
	)
	if _target == null or _bandit == null or _militia == null:
		return
	_target_party = _context.party_manager.get_party(_target.party_id)
	_original_player_lord_id = _context.player_lord_id
	_create_house_member()

	_test_relationship_tiers()
	_test_relationship_persistence()
	_test_bandit_flows()
	_test_lord_greetings_and_farewells()
	_test_location_query()
	_test_surrender_flows()
	_test_lord_pursuit()


# ---------------------------------------------------------------------------
# 关系度
# ---------------------------------------------------------------------------


func _test_relationship_tiers() -> void:
	var boundaries: Array = [
		[-100, "SEVERE_HOSTILE"],
		[-30, "SEVERE_HOSTILE"],
		[-29, "UNFRIENDLY"],
		[-10, "UNFRIENDLY"],
		[-9, "NEUTRAL"],
		[0, "NEUTRAL"],
		[9, "NEUTRAL"],
		[10, "FRIENDLY"],
		[29, "FRIENDLY"],
		[30, "VERY_FRIENDLY"],
		[100, "VERY_FRIENDLY"],
	]
	for entry: Array in boundaries:
		var value: int = int(entry[0])
		var key: String = str(entry[1])
		_check(
			RelationshipManagerScript.tier_key(value) == key,
			"关系 %d 分级为 %s" % [value, key]
		)
	_check(
		_context.relationship_manager.set_relationship(_target.lord_id, 250),
		"可以写入领主关系"
	)
	_check(
		_context.relationship_manager.get_relationship(_target.lord_id) == 100,
		"关系上限钳制为 100"
	)
	_context.relationship_manager.set_relationship(_target.lord_id, -250)
	_check(
		_context.relationship_manager.get_relationship(_target.lord_id) == -100,
		"关系下限钳制为 -100"
	)
	_context.relationship_manager.set_relationship(_target.lord_id, 0)
	_check(
		_context.relationship_manager.get_relationship(_target.lord_id) == 0,
		"缺失关系默认可用并恢复为 0"
	)


func _test_relationship_persistence() -> void:
	_context.relationship_manager.set_relationship(_target.lord_id, 37)
	var payload: Dictionary = _target.to_dict()
	var restored := NobleData.from_dict(payload)
	_check(
		restored.get_relationship(_relationship_key()) == 37,
		"关系度随贵族数据序列化与恢复"
	)
	_context.relationship_manager.set_relationship(_target.lord_id, 0)


# ---------------------------------------------------------------------------
# 劫匪
# ---------------------------------------------------------------------------


func _test_bandit_flows() -> void:
	_check(
		_controller.begin_encounter(
			_bandit.party_id, EncounterManager.EncounterReason.PLAYER_INITIATED
		),
		"玩家主动接触劫匪进入对话"
	)
	var snapshot := _controller.get_snapshot()
	_check(
		snapshot["text"] == _dialogue("bandit_player_open"),
		"劫匪主动接触开场文本正确"
	)
	_check(_choice_count(snapshot) == 2, "劫匪提供两个选项")
	_check(
		_has_choice_text(snapshot, _dialogue("bandit_player_accuse"))
		and _has_choice_text(snapshot, _dialogue("bandit_player_release")),
		"劫匪选项文本来自配置"
	)

	_controller.choose("bandit_accuse")
	snapshot = _controller.get_snapshot()
	_check(
		snapshot["text"] == _dialogue("bandit_player_accuse_reply"),
		"戳穿劫匪后显示开战回应"
	)
	_check(
		not str(snapshot["continue_hint"]).is_empty(),
		"开战回应需要任意键继续"
	)
	_check(_controller.take_battle_request().is_empty(), "确认前不启动战斗")
	_controller.advance()
	_check(
		_controller.take_battle_request() == _bandit.party_id,
		"任意键后启动与劫匪的战斗"
	)
	_check(_controller.take_battle_request().is_empty(), "战斗请求只能取用一次")

	_check(
		_controller.begin_encounter(
			_bandit.party_id, EncounterManager.EncounterReason.PLAYER_INITIATED
		),
		"可再次进入劫匪对话"
	)
	_controller.choose("bandit_release")
	snapshot = _controller.get_snapshot()
	_check(
		snapshot["text"] == _dialogue("bandit_player_release_reply"),
		"放行劫匪后显示道谢回应"
	)
	_controller.advance()
	_check(
		_controller.is_closed()
		and _controller.get_close_action() == "release_bandit",
		"放行劫匪关闭对话且不启动战斗"
	)
	_check(_controller.take_battle_request().is_empty(), "放行后没有战斗请求")

	_check(
		_controller.begin_encounter(
			_bandit.party_id, EncounterManager.EncounterReason.ENEMY_PURSUIT
		),
		"劫匪追击玩家进入对话"
	)
	snapshot = _controller.get_snapshot()
	_check(
		snapshot["text"] == _dialogue("bandit_pursuit_open"),
		"劫匪追击开场文本正确"
	)
	_check(
		_choice_count(snapshot) == 1
		and _has_choice_text(snapshot, _dialogue("bandit_pursuit_refuse")),
		"劫匪追击只提供拒绝选项"
	)
	_controller.choose("bandit_refuse")
	_check(
		_controller.get_snapshot()["text"]
		== _dialogue("bandit_pursuit_refuse_reply"),
		"拒绝交出财物后显示开战回应"
	)
	_controller.advance()
	_check(
		_controller.take_battle_request() == _bandit.party_id,
		"劫匪追击任意键后进入战斗"
	)
	_controller.close()


# ---------------------------------------------------------------------------
# 领主问候与告别
# ---------------------------------------------------------------------------


func _test_lord_greetings_and_farewells() -> void:
	var discovery = _context.character_discovery_manager
	var log_count_before: int = _context.world_log_manager.get_entry_count()
	_check(
		not discovery.is_discovered(_target.lord_id),
		"大地图领主对话前尚未被发现"
	)
	var tiers: Array = [
		[-100, "SEVERE_HOSTILE"],
		[-29, "UNFRIENDLY"],
		[0, "NEUTRAL"],
		[10, "FRIENDLY"],
		[30, "VERY_FRIENDLY"],
	]
	for entry: Array in tiers:
		var value: int = int(entry[0])
		var key: String = str(entry[1])
		_set_relationship(value)
		_check(
			_controller.begin_lord_interaction(_target_party.party_id),
			"关系 %d 时可主动接触领主" % value
		)
		var snapshot := _controller.get_snapshot()
		_check(
			snapshot["text"] == _greeting_text(key),
			"关系 %d 使用 %s 问候" % [value, key]
		)
		var can_demand_surrender: bool = _can_demand_surrender(_target)
		_check(
			_has_choice_text(snapshot, _dialogue("lord_ask_location"))
			and _has_choice_text(snapshot, _dialogue("lord_goodbye")),
			"领主对话提供查询位置与结束选项"
		)
		_check(
			_choice_count(snapshot) == (3 if can_demand_surrender else 2),
			"领主初始对话按投降权限生成选项"
		)
		_check(
			_has_choice(snapshot, "lord_demand_surrender") == can_demand_surrender,
			"同家族/同王国不生成要求投降选项"
		)

		_controller.choose("lord_goodbye")
		snapshot = _controller.get_snapshot()
		_check(
			snapshot["text"] == _farewell_text(key),
			"关系 %d 使用 %s 告别回应" % [value, key]
		)
		_controller.advance()
		_check(_controller.is_closed(), "告别任意键后关闭对话")
		_check(_controller.take_battle_request().is_empty(), "告别不会启动战斗")
	_check(discovery.is_discovered(_target.lord_id), "大地图领主对话后发现人物")
	_check(
		_context.world_log_manager.get_entry_count() == log_count_before + 1,
		"多次领主对话只写入一条发现日志"
	)
	var found_log: bool = false
	for entry: WorldLogEntry in _context.world_log_manager.get_entries():
		if entry.text.contains("你新结识了") \
				and entry.text.contains(_target.display_name):
			found_log = true
			break
	_check(found_log, "大地图发现写入身份日志")


# ---------------------------------------------------------------------------
# 位置查询
# ---------------------------------------------------------------------------


func _test_location_query() -> void:
	var settlement: SettlementData = _context.settlement_manager.get_all_settlements()[0]
	_member_party.world_position = settlement.world_position
	_member.party_id = _member_party.party_id
	_set_relationship(10)

	_check(
		_controller.begin_lord_interaction(_target_party.party_id),
		"进入领主对话以查询位置"
	)
	_controller.choose("lord_ask_location")
	var snapshot := _controller.get_snapshot()
	_check(
		snapshot["text"] == _dialogue("lord_location_question"),
		"位置查询先询问目标"
	)
	var location_choice: String = "lord_location_%s" % _member.lord_id
	_check(_has_choice(snapshot, location_choice), "同家族成员出现在查询列表")
	_check(
		_has_choice_text(snapshot, _dialogue("lord_location_back")),
		"位置列表提供返回选项"
	)
	_check(
		not _has_choice(snapshot, "lord_location_%s" % _target.lord_id),
		"查询列表排除当前领主"
	)
	var player_noble := _context.get_player_noble()
	if player_noble != null:
		_check(
			not _has_choice(snapshot, "lord_location_%s" % player_noble.lord_id),
			"查询列表排除玩家"
		)

	_controller.choose(location_choice)
	snapshot = _controller.get_snapshot()
	_check(
		str(snapshot["text"]).contains(settlement.display_name),
		"活动部队查询返回真实位置附近地点"
	)
	_controller.advance()
	_check(
		_controller.get_snapshot()["text"] == _greeting_text("FRIENDLY"),
		"查询结果任意键返回领主初始选项"
	)

	# 关系为负时拒绝提供位置。
	_set_relationship(-1)
	_controller.choose("lord_ask_location")
	_check(
		_controller.get_snapshot()["text"] == _dialogue("lord_location_refuse"),
		"关系为负时领主拒绝告知位置"
	)
	_controller.advance()
	_check(
		_controller.get_snapshot()["text"] == _greeting_text("NEUTRAL"),
		"拒绝后任意键返回领主初始选项"
	)

	# 俘虏状态优先返回真实押送者。
	_set_relationship(10)
	_member_unit.prisoner_owner_party_id = _target_party.party_id
	_controller.choose("lord_ask_location")
	_controller.choose(location_choice)
	snapshot = _controller.get_snapshot()
	_check(
		str(snapshot["text"]).contains("俘虏")
		and str(snapshot["text"]).contains(_party_display_name(_target_party)),
		"俘虏成员返回真实押送者"
	)
	_controller.advance()
	_member_unit.prisoner_owner_party_id = ""

	# 没有有效部队时返回未知。
	_controller.choose("lord_ask_location")
	_member.party_id = ""
	_controller.choose(location_choice)
	_check(
		_controller.get_snapshot()["text"] == _dialogue("lord_location_unknown"),
		"没有有效部队时返回未知"
	)
	_controller.advance()
	_member.party_id = _member_party.party_id


# ---------------------------------------------------------------------------
# 要求投降
# ---------------------------------------------------------------------------


func _test_surrender_flows() -> void:
	# 同家族：不生成选项，也不显示限制说明。
	_set_player_lord(_member.lord_id)
	_check(
		_controller.begin_lord_interaction(_target_party.party_id),
		"同家族时仍可进入领主对话"
	)
	var snapshot := _controller.get_snapshot()
	var surrender: Dictionary = {}
	_check(
		not _has_choice(snapshot, "lord_demand_surrender"),
		"同家族时不生成要求投降选项"
	)
	_check(
		str(snapshot.get("status", "")).is_empty(),
		"同家族时不显示投降限制说明"
	)

	# 同王国、不同家族：不生成选项，也不显示限制说明。
	var same_kingdom := _find_noble_in_same_kingdom(_target)
	if same_kingdom != null:
		_set_player_lord(same_kingdom.lord_id)
		_controller.begin_lord_interaction(_target_party.party_id)
		snapshot = _controller.get_snapshot()
		_check(
			not _has_choice(snapshot, "lord_demand_surrender"),
			"同王国不同家族时不生成要求投降选项"
		)
		_check(
			str(snapshot.get("status", "")).is_empty(),
			"同王国不同家族时不显示投降限制说明"
		)
	else:
		_check(false, "找到同王国其他家族贵族用于投降限制测试")

	# 中立王国：二次确认，可取消，确认后进入战斗。
	var other_kingdom := _find_noble_in_other_kingdom(_target)
	if other_kingdom != null:
		_set_player_lord(other_kingdom.lord_id)
		var target_kingdom := _context.kingdom_manager.get_kingdom_for_house(
			_target.house_id
		)
		var player_kingdom := _context.kingdom_manager.get_kingdom_for_house(
			other_kingdom.house_id
		)
		if target_kingdom != null and player_kingdom != null:
			_context.kingdom_manager.end_war(
				player_kingdom.kingdom_id, target_kingdom.kingdom_id
			)
		_set_relationship(0)
		_controller.begin_lord_interaction(_target_party.party_id)
		_check(
			_controller.get_snapshot()["text"] == _greeting_text("NEUTRAL"),
			"敌对王国前问候仍只按个人关系"
		)
		surrender = _choice_by_id(
			_controller.get_snapshot(), "lord_demand_surrender"
		)
		_check(
			not surrender.is_empty() and not bool(surrender.get("disabled", false)),
			"非同族同国时要求投降可用"
		)
		_check(
			str(surrender.get("text", "")) == _dialogue("lord_demand_surrender"),
			"中立王国使用普通投降选项文本"
		)
		_controller.choose("lord_demand_surrender")
		_check(
			_controller.get_snapshot()["text"] == _dialogue("lord_surrender_confirm"),
			"中立王国要求投降先二次确认"
		)
		_controller.choose("lord_surrender_confirm_cancel")
		_check(
			_controller.get_snapshot()["text"] == _greeting_text("NEUTRAL"),
			"取消投降返回领主初始选项"
		)
		_controller.choose("lord_demand_surrender")
		_controller.choose("lord_surrender_confirm_battle")
		_check(
			not str(_controller.get_snapshot()["continue_hint"]).is_empty(),
			"确认开战后进入任意键节点"
		)
		_controller.advance()
		_check(
			_controller.take_battle_request() == _target_party.party_id,
			"中立王国确认后启动战斗"
		)

		# 敌对王国：直接死战，无取消。
		if target_kingdom != null and player_kingdom != null:
			_context.kingdom_manager.declare_war(
				player_kingdom.kingdom_id, target_kingdom.kingdom_id
			)
			_controller.begin_lord_interaction(_target_party.party_id)
			surrender = _choice_by_id(
				_controller.get_snapshot(), "lord_demand_surrender"
			)
			_check(
				str(surrender.get("text", ""))
				== _dialogue("lord_demand_surrender_enemy"),
				"敌对王国使用交战投降选项文本"
			)
			_controller.choose("lord_demand_surrender")
			snapshot = _controller.get_snapshot()
			_check(
				snapshot["text"] == _dialogue("lord_surrender_hostile_reply"),
				"敌对王国领主拒绝投降并死战"
			)
			_check(_choice_count(snapshot) == 0, "敌对王国死战节点没有返回选项")
			_controller.advance()
			_check(
				_controller.take_battle_request() == _target_party.party_id,
				"敌对王国任意键后启动战斗"
			)
			_context.kingdom_manager.end_war(
				player_kingdom.kingdom_id, target_kingdom.kingdom_id
			)
	else:
		_check(false, "找到其他王国贵族用于投降流程测试")
	_set_player_lord(_original_player_lord_id)


# ---------------------------------------------------------------------------
# 敌对领主追击
# ---------------------------------------------------------------------------


func _test_lord_pursuit() -> void:
	_set_player_lord(_original_player_lord_id)
	var tiers: Array = [
		[-40, "SEVERE_HOSTILE"],
		[-20, "UNFRIENDLY"],
		[0, "NEUTRAL"],
		[20, "FRIENDLY"],
		[40, "VERY_FRIENDLY"],
	]
	for entry: Array in tiers:
		var value: int = int(entry[0])
		var key: String = str(entry[1])
		_set_relationship(value)
		_check(
			_controller.begin_encounter(
				_target_party.party_id, EncounterManager.EncounterReason.ENEMY_PURSUIT
			),
			"敌对领主追击进入对话"
		)
		var snapshot := _controller.get_snapshot()
		_check(
			snapshot["text"] == _pursuit_text(key),
			"关系 %d 使用 %s 追击开场" % [value, key]
		)
		_check(
			_choice_count(snapshot) == 1
			and _has_choice_text(snapshot, _dialogue("lord_pursuit_last_stand")),
			"敌对领主追击只提供死战选项"
		)
		_controller.choose("lord_pursuit_last_stand")
		_check(
			_controller.get_snapshot()["text"] == _last_stand_text(key),
			"关系 %d 使用 %s 死战回应" % [value, key]
		)
		_controller.advance()
		_check(
			_controller.take_battle_request() == _target_party.party_id,
			"敌对领主追击任意键后启动战斗"
		)
		_check(_controller.take_battle_request().is_empty(), "追击战斗请求不会重复")
	_controller.close()


# ---------------------------------------------------------------------------
# 数据准备与辅助
# ---------------------------------------------------------------------------


func _pick_target_noble() -> NobleData:
	for noble: NobleData in _context.noble_manager.get_all_nobles():
		if noble == null or not noble.alive or noble.is_player_lord:
			continue
		if noble.party_id.is_empty() or noble.house_id.is_empty():
			continue
		if noble.display_name.strip_edges().is_empty():
			continue
		var party := _context.party_manager.get_party(noble.party_id)
		if party == null or party.member_unit_ids.is_empty():
			continue
		if party.leader_noble_id != noble.lord_id:
			continue
		return noble
	return null


func _create_house_member() -> void:
	var settlement: SettlementData = _context.settlement_manager.get_all_settlements()[0]
	_member_party = _context.party_manager.create_party(
		_target.faction_id,
		settlement.world_position,
		"测试家族成员部队",
		PartyData.PartyKind.FAMILY
	)
	_member_unit = _context.unit_manager.create_unit(_militia, _target.faction_id)
	if _member_party != null and _member_unit != null:
		_context.party_manager.add_member(_member_party.party_id, _member_unit.unit_id)
	_member = _context.noble_manager.create_noble(
		"测试家族成员",
		_target.faction_id,
		_member_party.party_id if _member_party != null else "",
		_target.house_id,
		NobleData.Rank.KNIGHT
	)
	if _member != null and _member_unit != null:
		_member_unit.noble_id = _member.lord_id
	_check(
		_member != null and _member_party != null and _member_unit != null,
		"创建同家族测试成员与部队"
	)


func _find_noble_in_same_kingdom(reference: NobleData) -> NobleData:
	var target_kingdom := _context.kingdom_manager.get_kingdom_for_house(
		reference.house_id
	)
	if target_kingdom == null:
		return null
	for noble: NobleData in _context.noble_manager.get_all_nobles():
		if noble == null or not noble.alive or noble.is_player_lord:
			continue
		if noble.house_id == reference.house_id or noble.house_id.is_empty():
			continue
		var kingdom := _context.kingdom_manager.get_kingdom_for_house(noble.house_id)
		if kingdom != null and kingdom.kingdom_id == target_kingdom.kingdom_id:
			return noble
	return null


func _find_noble_in_other_kingdom(reference: NobleData) -> NobleData:
	var target_kingdom := _context.kingdom_manager.get_kingdom_for_house(
		reference.house_id
	)
	if target_kingdom == null:
		return null
	for noble: NobleData in _context.noble_manager.get_all_nobles():
		if noble == null or not noble.alive or noble.is_player_lord:
			continue
		if noble.house_id == reference.house_id or noble.house_id.is_empty():
			continue
		var kingdom := _context.kingdom_manager.get_kingdom_for_house(noble.house_id)
		if kingdom != null and kingdom.kingdom_id != target_kingdom.kingdom_id:
			return noble
	return null


## 测试侧复述规则：同家族或同王国时不生成要求投降选项。
func _can_demand_surrender(noble: NobleData) -> bool:
	if noble == null:
		return false
	var player_house := _context.get_player_house()
	if player_house != null and player_house.house_id == noble.house_id:
		return false
	var player_kingdom := _context.get_player_kingdom()
	var target_kingdom := _context.kingdom_manager.get_kingdom_for_house(
		noble.house_id
	)
	return not (
		player_kingdom != null and target_kingdom != null
		and player_kingdom.kingdom_id == target_kingdom.kingdom_id
	)


func _set_player_lord(lord_id: String) -> void:
	_context.player_lord_id = lord_id


func _relationship_key() -> String:
	return _context.relationship_manager.get_player_relation_key()


func _set_relationship(value: int) -> void:
	_context.relationship_manager.set_relationship(_target.lord_id, value)


func _greeting_text(tier_key: String) -> String:
	return _format(
		_config.get_tier_text(_config.lord_greetings, tier_key)
	)


func _farewell_text(tier_key: String) -> String:
	return _format(
		_config.get_tier_text(_config.lord_farewells, tier_key)
	)


func _pursuit_text(tier_key: String) -> String:
	return _format(
		_config.get_tier_text(_config.lord_pursuit_openings, tier_key)
	)


func _last_stand_text(tier_key: String) -> String:
	return _format(
		_config.get_tier_text(_config.lord_last_stand_replies, tier_key)
	)


func _format(template: String) -> String:
	return template.format({"player": PLAYER_NAME})


func _dialogue(key: String) -> String:
	return _config.get_dialogue_text(key)


func _choice_by_id(snapshot: Dictionary, choice_id: String) -> Dictionary:
	var choices: Array = snapshot.get("choices", [])
	for value: Variant in choices:
		if value is Dictionary:
			var choice: Dictionary = value
			if str(choice.get("id", "")) == choice_id:
				return choice
	return {}


func _has_choice(snapshot: Dictionary, choice_id: String) -> bool:
	return not _choice_by_id(snapshot, choice_id).is_empty()


func _has_choice_text(snapshot: Dictionary, text: String) -> bool:
	var choices: Array = snapshot.get("choices", [])
	for value: Variant in choices:
		if value is Dictionary and str((value as Dictionary).get("text", "")) == text:
			return true
	return false


func _choice_count(snapshot: Dictionary) -> int:
	var choices: Array = snapshot.get("choices", [])
	return choices.size()


func _party_display_name(party: PartyData) -> String:
	var leader := _context.party_manager.get_leader_unit(party.party_id)
	if leader != null and not leader.display_name.strip_edges().is_empty():
		return leader.display_name
	return party.party_name


func _find_party(party_name: String) -> PartyData:
	for party: PartyData in _context.party_manager.get_all_parties():
		if party.party_name == party_name:
			return party
	return null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[dlgflow] OK: %s" % message)
	else:
		_failed = true
		push_error("[dlgflow] FAIL: %s" % message)


func _cleanup() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
