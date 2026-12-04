extends Node
## 玩家主动攻击引发外交后果与重要事件提示测试。
## 覆盖：无家族/独立家族/王国成员三种身份、个人关系 -10、
## 王国正式宣战、屏幕提示队列与去重、暂停状态、领地受攻/失守提示。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . \
##     res://Tests/SystemTests/diplomacy_incident_test.tscn

const HOUSE_OLIN: String = "HOUSE_OLIN"
const HOUSE_VAILA: String = "HOUSE_VAILA"
const HOUSE_TAINA: String = "HOUSE_TAINA"
const HOUSE_BURKNANIA: String = "HOUSE_BURKNANIA"
const KINGDOM_FRANI: String = "KINGDOM_FRANI"
const KINGDOM_LORIAK: String = "KINGDOM_LORIAK"
const KINGDOM_TAINA: String = "KINGDOM_TAINA"
const KINGDOM_VALEMON: String = "KINGDOM_VALEMON"
const KINGDOM_BURKNANIA: String = "KINGDOM_BURKNANIA"

var _failed: bool = false
var _context: WorldContext = null
var _banner: ImportantEventBanner = null


func _ready() -> void:
	_run()
	_cleanup()
	if _failed:
		push_error("[incident] 测试失败")
		get_tree().quit(1)
	else:
		print("[incident] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)

	_context = WorldContext.new()
	_context.name = "DiplomacyIncidentTestContext"
	add_child(_context)
	var catalog := IdentityCatalog.load_default()
	var commoner := catalog.get_identity("IDENTITY_DORAMAN_MERCENARY") \
		if catalog != null else null
	_check(commoner != null, "加载平民身份配置")
	_check(WorldInitializer.create_new_world(_context, commoner), "初始化世界")
	if not _context.is_valid_world():
		return

	_test_ektor_second_son_vs_frani()
	_test_no_house_attack()
	_test_independent_house_attack()
	_test_kingdom_member_attack()
	_test_same_kingdom_attack()
	_test_notifications()


# ---------------------------------------------------------------------------
# 指定验收身份：埃克托家族次子（伯克纳王国）攻击弗拉尼 NPC
# ---------------------------------------------------------------------------


func _test_ektor_second_son_vs_frani() -> void:
	var context := WorldContext.new()
	context.name = "EktorSecondSonIncidentContext"
	add_child(context)
	_check(
		WorldInitializer.create_new_world(context),
		"以默认身份（埃克托家族次子）初始化世界"
	)
	if not context.is_valid_world():
		context.queue_free()
		return

	var player_house := context.get_player_house()
	var player_kingdom := context.get_player_kingdom()
	_check(player_house != null, "埃克托次子拥有玩家家族")
	_check(
		player_kingdom != null
			and player_kingdom.kingdom_id == KINGDOM_BURKNANIA,
		"埃克托次子属于伯克纳王国"
	)
	var target := _first_party_of_kingdom(context, KINGDOM_FRANI)
	_check(target != null, "找到弗拉尼王国 NPC 部队")
	if player_house == null or player_kingdom == null or target == null:
		context.queue_free()
		return

	var noble_id: String = target.leader_noble_id
	var before: int = context.relationship_manager.get_relationship(noble_id)
	_check(
		not context.kingdom_manager.are_at_war(
			player_kingdom.kingdom_id, KINGDOM_FRANI
		),
		"攻击前伯克纳与弗拉尼和平"
	)
	_check(
		context.faction_manager.declare_player_hostility_against_party(
			target.party_id
		),
		"埃克托次子攻击弗拉尼 NPC 触发敌对"
	)
	_check(
		context.kingdom_manager.are_at_war(
			player_kingdom.kingdom_id, KINGDOM_FRANI
		),
		"伯克纳王国与弗拉尼王国正式进入战争"
	)
	_check(
		context.relationship_manager.get_relationship(noble_id) == before - 10,
		"被攻击弗拉尼贵族个人关系 -10"
	)
	_check(
		context.faction_manager.get_player_relation_for_kingdom(KINGDOM_FRANI)
			== FactionManager.PlayerRelation.HOSTILE,
		"大地图/建筑颜色派生将弗拉尼视为敌对"
	)

	# 重复攻击不叠加惩罚、不重复写入宣战日志。
	var war_logs: int = _count_logs_of(
		WorldLogEntry.EventType.DIPLOMACY_WAR_DECLARED, context
	)
	context.faction_manager.declare_player_hostility_against_party(
		target.party_id
	)
	_check(
		_count_logs_of(WorldLogEntry.EventType.DIPLOMACY_WAR_DECLARED, context)
			== war_logs,
		"重复攻击不重复产生王国宣战日志"
	)
	_check(
		context.relationship_manager.get_relationship(noble_id) == before - 10,
		"重复攻击不重复扣减个人关系"
	)

	context.queue_free()


# ---------------------------------------------------------------------------
# 三种玩家身份
# ---------------------------------------------------------------------------


func _test_no_house_attack() -> void:
	var factions := _context.faction_manager
	var target := _first_party_of_house(HOUSE_OLIN)
	_check(target != null, "找到洛里亚克王国成员部队")
	if target == null:
		return
	_check(_context.get_player_house() == null, "平民玩家没有家族")
	var noble_id: String = target.leader_noble_id
	_check(not noble_id.is_empty(), "目标部队有指挥贵族")
	var before: int = _context.relationship_manager.get_relationship(noble_id)
	var kingdom := _context.kingdom_manager.get_kingdom_for_house(HOUSE_OLIN)
	_check(kingdom != null, "目标家族属于有效王国")
	if kingdom == null:
		return

	_check(
		factions.declare_player_hostility_against_party(target.party_id),
		"无家族玩家攻击王国 NPC 触发敌对"
	)
	_check(
		factions.get_player_relation_for_kingdom(kingdom.kingdom_id)
			== FactionManager.PlayerRelation.HOSTILE,
		"无家族玩家被目标王国视为敌对对象"
	)
	_check(
		factions.get_party_relation(_context.player_party_id, target.party_id)
			== FactionManager.Relation.HOSTILE,
		"部队级统一关系识别无家族玩家为敌对"
	)
	_check(
		_context.relationship_manager.get_relationship(noble_id) == before - 10,
		"主动攻击使被攻击贵族个人关系 -10"
	)
	_check(_context.get_player_house() == null, "未凭空创建玩家家族")
	_check(_context.get_player_kingdom() == null, "未改变玩家个人身份")
	_check(
		_last_log_text_of(WorldLogEntry.EventType.PLAYER_WAR_DECLARED)
			.contains("向你宣战"),
		"世界日志记录王国向玩家个人宣战"
	)
	factions.clear_player_hostilities()


func _test_independent_house_attack() -> void:
	var factions := _context.faction_manager
	var house := _context.house_manager.register_house(
		WorldInitializer.HOUSE_PLAYER_ID,
		WorldInitializer.PLAYER_HOUSE_NAME,
		WorldInitializer.FAMILY_PLAYER_ID,
		true
	)
	_check(house != null, "注册独立玩家家族")
	if house == null:
		return
	_context.player_house_id = house.house_id
	_context.get_player_party().family_id = house.house_id

	var target := _first_party_of_house(HOUSE_VAILA)
	_check(target != null, "找到瓦伊拉伯国部队")
	if target == null:
		return
	var kingdom := _context.kingdom_manager.get_kingdom_for_house(HOUSE_VAILA)
	_check(kingdom != null, "瓦伊拉家族属于有效王国")
	if kingdom == null:
		return
	var enemy_before: Array[KingdomData] = \
		_context.kingdom_manager.get_enemy_kingdoms(kingdom.kingdom_id)

	_check(
		factions.declare_player_hostility_against_party(target.party_id),
		"独立家族玩家攻击王国 NPC 触发敌对"
	)
	_check(
		factions.get_player_relation_for_house(HOUSE_VAILA)
			== FactionManager.PlayerRelation.HOSTILE,
		"被攻击家族敌对"
	)
	_check(
		factions.get_player_relation_for_kingdom(kingdom.kingdom_id)
			== FactionManager.PlayerRelation.HOSTILE,
		"目标王国整体敌对"
	)
	_check(
		_context.get_player_kingdom() == null,
		"未把玩家家族错误加入目标王国"
	)
	_check(
		_context.kingdom_manager.get_enemy_kingdoms(kingdom.kingdom_id).size()
			== enemy_before.size(),
		"独立家族宣战不凭空创建王国间战争"
	)
	_check(
		_last_log_text_of(WorldLogEntry.EventType.PLAYER_WAR_DECLARED)
			.contains("向你的家族宣战"),
		"世界日志记录王国向玩家家族宣战"
	)
	factions.clear_player_hostilities()


func _test_kingdom_member_attack() -> void:
	var factions := _context.faction_manager
	var house := _context.get_player_house()
	_check(house != null, "玩家家族存在")
	if house == null:
		return
	_check(
		_context.kingdom_manager.add_vassal_house(
			KINGDOM_BURKNANIA, house.house_id
		),
		"玩家家族加入伯克纳王国"
	)
	var target := _first_party_of_house(HOUSE_TAINA)
	_check(target != null, "找到泰纳公国部队")
	if target == null:
		return
	var noble_id: String = target.leader_noble_id
	var before: int = _context.relationship_manager.get_relationship(noble_id)
	_check(
		not _context.kingdom_manager.are_at_war(
			KINGDOM_BURKNANIA, KINGDOM_TAINA
		),
		"攻击前两国和平"
	)

	_check(
		factions.declare_player_hostility_against_party(target.party_id),
		"王国成员玩家攻击他国 NPC 触发宣战"
	)
	_check(
		_context.kingdom_manager.are_at_war(
			KINGDOM_BURKNANIA, KINGDOM_TAINA
		),
		"玩家王国与目标王国正式进入战争"
	)
	_check(
		_context.relationship_manager.get_relationship(noble_id) == before - 10,
		"王国成员攻击同样使个人关系 -10"
	)
	_check(
		_last_log_text_of(WorldLogEntry.EventType.DIPLOMACY_WAR_DECLARED)
			.contains("向") and _last_log_text_of(
				WorldLogEntry.EventType.DIPLOMACY_WAR_DECLARED
			).contains("宣战"),
		"世界日志记录王国间宣战"
	)

	# 重复攻击已交战目标：不重复创建战争，也不重复写入宣战日志。
	var war_logs: int = _count_logs_of(
		WorldLogEntry.EventType.DIPLOMACY_WAR_DECLARED
	)
	factions.declare_player_hostility_against_party(target.party_id)
	_check(
		_count_logs_of(WorldLogEntry.EventType.DIPLOMACY_WAR_DECLARED) == war_logs,
		"已交战时不重复产生宣战日志"
	)
	_check(
		_context.kingdom_manager.are_at_war(
			KINGDOM_BURKNANIA, KINGDOM_TAINA
		),
		"战争状态保持有效"
	)


func _test_same_kingdom_attack() -> void:
	var factions := _context.faction_manager
	var target := _first_party_of_house(HOUSE_BURKNANIA)
	_check(target != null, "找到本王国部队")
	if target == null:
		return
	var war_logs: int = _count_logs_of(
		WorldLogEntry.EventType.DIPLOMACY_WAR_DECLARED
	)
	factions.declare_player_hostility_against_party(target.party_id)
	_check(
		_count_logs_of(WorldLogEntry.EventType.DIPLOMACY_WAR_DECLARED) == war_logs,
		"攻击本王国 NPC 不产生宣战日志"
	)
	_check(
		factions.get_player_relation_for_house(HOUSE_BURKNANIA)
			== FactionManager.PlayerRelation.ALLIED,
		"本王国成员仍为同阵营"
	)
	_check(
		not _context.kingdom_manager.are_at_war(
			KINGDOM_BURKNANIA, KINGDOM_BURKNANIA
		),
		"未创建王国对自身宣战"
	)


# ---------------------------------------------------------------------------
# 重要事件提示
# ---------------------------------------------------------------------------


func _test_notifications() -> void:
	_banner = ImportantEventBanner.new()
	_banner.name = "TestImportantEventBanner"
	add_child(_banner)
	_banner.setup(_context)

	# 1) 与玩家无关的王国战争也会提示，但不改变玩家外交状态。
	_context.kingdom_manager.declare_war(KINGDOM_FRANI, KINGDOM_VALEMON)
	_check(
		_banner.get_display_text().contains("进入战争状态"),
		"王国间宣战立即显示屏幕提示"
	)

	# 2) 连续事件进入队列，不同时重叠。
	_context.kingdom_manager.declare_war(KINGDOM_LORIAK, KINGDOM_VALEMON)
	_check(_banner.get_pending_count() == 1, "后续事件进入提示队列")
	_check(
		_banner.get_display_text().contains("弗拉尼王国"),
		"当前仍显示第一条提示"
	)
	_banner.advance_for_test(4.0)
	_check(
		_banner.get_display_text().contains("洛里亚克王国"),
		"当前提示结束后依次显示队列中的下一条"
	)

	# 3) 相同事件在冷却内去重，不会刷屏。
	var pending_before: int = _banner.get_pending_count()
	EventBus.kingdom_war_declared.emit(KINGDOM_FRANI, KINGDOM_VALEMON)
	EventBus.kingdom_war_declared.emit(KINGDOM_FRANI, KINGDOM_VALEMON)
	_check(
		_banner.get_pending_count() == pending_before,
		"短时间内重复宣战被提示去重"
	)

	# 4) 暂停状态下提示仍可显示，且不改变暂停原因。
	_banner.advance_for_test(4.0)
	TimeManager.push_pause(&"incident_test")
	_context.kingdom_manager.declare_war(KINGDOM_TAINA, KINGDOM_VALEMON)
	_banner.advance_for_test(0.5)
	_check(
		not _banner.get_display_text().is_empty(),
		"暂停状态下提示正常显示"
	)
	_check(
		TimeManager.has_pause_reason(&"incident_test"),
		"提示不改变游戏暂停状态"
	)
	TimeManager.pop_pause(&"incident_test")

	# 5) 玩家领地遭到攻击 / 失去：日志与提示来自同一事件。
	_banner.advance_for_test(4.0)
	var settlement := _first_settlement_of_player_house()
	_check(settlement != null, "找到可测试的玩家家族领地")
	if settlement == null:
		return
	_context.diplomacy_manager.report_settlement_under_attack(
		settlement.settlement_id, HOUSE_TAINA
	)
	_check(
		_last_log_text_of(
			WorldLogEntry.EventType.PLAYER_SETTLEMENT_UNDER_ATTACK
		).contains(settlement.display_name),
		"世界日志记录家族领地遭到攻击"
	)
	_check(
		_banner.get_display_text().contains(settlement.display_name),
		"屏幕提示显示家族领地遭到攻击"
	)

	_banner.advance_for_test(4.0)
	_context.diplomacy_manager.on_settlement_ownership_changed(
		settlement.settlement_id, settlement.owner_house_id, HOUSE_TAINA
	)
	_check(
		_last_log_text_of(
			WorldLogEntry.EventType.DIPLOMACY_SETTLEMENT_LOST
		).contains("你的家族失去了"),
		"世界日志记录家族失去领地"
	)
	_check(
		_banner.get_display_text().contains("你的家族失去了"),
		"屏幕提示显示家族失去领地"
	)


# ---------------------------------------------------------------------------
# 辅助
# ---------------------------------------------------------------------------


func _first_party_of_house(house_id: String) -> PartyData:
	return _first_party_of_house_in(_context, house_id)


func _first_party_of_house_in(
	context: WorldContext, house_id: String
) -> PartyData:
	for party: PartyData in context.party_manager.get_all_parties():
		if party == null or party.party_id == context.player_party_id:
			continue
		if party.member_unit_ids.is_empty():
			continue
		if context.faction_manager.get_party_house_id(party.party_id) == house_id:
			return party
	return null


## 按王国查找一支部队；用于“默认身份攻击指定王国”的验收场景。
func _first_party_of_kingdom(
	context: WorldContext, kingdom_id: String
) -> PartyData:
	for party: PartyData in context.party_manager.get_all_parties():
		if party == null or party.party_id == context.player_party_id:
			continue
		if party.member_unit_ids.is_empty():
			continue
		var house_id: String = context.faction_manager.get_party_house_id(
			party.party_id
		)
		if house_id.is_empty():
			continue
		var kingdom := context.kingdom_manager.get_kingdom_for_house(house_id)
		if kingdom != null and kingdom.kingdom_id == kingdom_id:
			return party
	return null


func _first_settlement_of_player_house() -> SettlementData:
	var player_house := _context.get_player_house()
	if player_house == null:
		return null
	for settlement: SettlementData in \
			_context.settlement_manager.get_all_settlements():
		if settlement != null:
			settlement.owner_house_id = player_house.house_id
			return settlement
	return null


func _logs_of(
	event_type: WorldLogEntry.EventType,
	context: WorldContext = null
) -> Array[WorldLogEntry]:
	var result: Array[WorldLogEntry] = []
	var source := context if context != null else _context
	if source == null:
		return result
	for entry: WorldLogEntry in source.world_log_manager.get_entries():
		if entry.event_type == event_type:
			result.append(entry)
	return result


func _count_logs_of(
	event_type: WorldLogEntry.EventType,
	context: WorldContext = null
) -> int:
	return _logs_of(event_type, context).size()


func _last_log_text_of(
	event_type: WorldLogEntry.EventType,
	context: WorldContext = null
) -> String:
	var entries := _logs_of(event_type, context)
	return entries[entries.size() - 1].text if not entries.is_empty() else ""


func _cleanup() -> void:
	if _banner != null:
		_banner.queue_free()
		_banner = null
	if _context != null:
		_context.queue_free()
		_context = null


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[incident] OK: %s" % message)
	else:
		_failed = true
		push_error("[incident] FAIL: %s" % message)
