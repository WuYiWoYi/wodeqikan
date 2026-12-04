class_name WorldLogManager
extends RefCounted
## 世界日志的统一数据入口。
##
## 通过监听 EventBus 已发生的事实生成日志，业务脚本与 UI 不直接写入日志面板。
## 条目包含事件类型、世界时间与显示文本；同时保留 to_dict/from_dict 供后续持久化。

signal entry_added(entry: WorldLogEntry)

## 底层只保留最新 20 条；UI 显示数量与持久化都以该上限为准。
const MAX_ENTRIES: int = 20

var _entries: Array[WorldLogEntry] = []
var _battle_sessions: Dictionary = {}

var _battle_manager: BattleManager = null
var _party_manager: PartyManager = null
var _settlement_manager: SettlementManager = null
## 玩家身份查询只读引用；用于过滤家族/王国事件，不保存玩家数据副本。
var _noble_manager: NobleManager = null
var _house_manager: HouseManager = null
var _kingdom_manager: KingdomManager = null
var _unit_manager: UnitManager = null
var _connected: bool = false


func setup(
	battle_manager: BattleManager,
	party_manager: PartyManager,
	settlement_manager: SettlementManager
) -> void:
	dispose()
	_battle_manager = battle_manager
	_party_manager = party_manager
	_settlement_manager = settlement_manager
	_connect_events()


## 注入只读政治/单位上下文；用于判断家族事件与王国事件的玩家相关性。
## 未注入时（独立测试）保持事件可见，不把日志过滤器变成硬依赖。
func set_political_context(
	noble_manager: NobleManager,
	house_manager: HouseManager,
	kingdom_manager: KingdomManager,
	unit_manager: UnitManager = null
) -> void:
	_noble_manager = noble_manager
	_house_manager = house_manager
	_kingdom_manager = kingdom_manager
	_unit_manager = unit_manager


func dispose() -> void:
	if not _connected:
		return
	if EventBus.battle_started.is_connected(_on_battle_started):
		EventBus.battle_started.disconnect(_on_battle_started)
	if EventBus.battle_finished.is_connected(_on_battle_finished):
		EventBus.battle_finished.disconnect(_on_battle_finished)
	if EventBus.player_encounter_requested.is_connected(_on_player_encounter_requested):
		EventBus.player_encounter_requested.disconnect(_on_player_encounter_requested)
	if EventBus.settlement_entered.is_connected(_on_settlement_entered):
		EventBus.settlement_entered.disconnect(_on_settlement_entered)
	if EventBus.settlement_exited.is_connected(_on_settlement_exited):
		EventBus.settlement_exited.disconnect(_on_settlement_exited)
	if EventBus.fief_recruited.is_connected(_on_fief_recruited):
		EventBus.fief_recruited.disconnect(_on_fief_recruited)
	if EventBus.adventurer_recruited.is_connected(_on_adventurer_recruited):
		EventBus.adventurer_recruited.disconnect(_on_adventurer_recruited)
	if EventBus.party_supply_changed.is_connected(_on_party_supply_changed):
		EventBus.party_supply_changed.disconnect(_on_party_supply_changed)
	if EventBus.player_captured.is_connected(_on_player_captured):
		EventBus.player_captured.disconnect(_on_player_captured)
	if EventBus.player_escaped.is_connected(_on_player_escaped):
		EventBus.player_escaped.disconnect(_on_player_escaped)
	if EventBus.kingdom_policy_changed.is_connected(_on_kingdom_policy_changed):
		EventBus.kingdom_policy_changed.disconnect(_on_kingdom_policy_changed)
	if EventBus.kingdom_war_declared.is_connected(_on_kingdom_war_declared):
		EventBus.kingdom_war_declared.disconnect(_on_kingdom_war_declared)
	if EventBus.player_war_declared.is_connected(_on_player_war_declared):
		EventBus.player_war_declared.disconnect(_on_player_war_declared)
	if EventBus.settlement_under_attack.is_connected(_on_settlement_under_attack):
		EventBus.settlement_under_attack.disconnect(_on_settlement_under_attack)
	if EventBus.settlement_ownership_changed.is_connected(
		_on_settlement_ownership_changed
	):
		EventBus.settlement_ownership_changed.disconnect(
			_on_settlement_ownership_changed
		)
	_connected = false
	_battle_sessions.clear()


func get_entries() -> Array[WorldLogEntry]:
	return _entries.duplicate()


func get_entry_count() -> int:
	return _entries.size()


func clear() -> void:
	_entries.clear()
	_battle_sessions.clear()


## 其他世界事件的统一扩展入口；调用方只提交事实文本、分类与性质，不接触日志 UI。
## category/tone 传 -1 时按事件类型取默认值；与玩家无关的家族/王国事件不会入队。
func add_event(
	event_type: WorldLogEntry.EventType,
	text: String,
	metadata: Dictionary = {},
	category: int = -1,
	tone: int = -1
) -> WorldLogEntry:
	if text.strip_edges().is_empty():
		return null
	var resolved_category: int = category if category >= 0 \
		else int(WorldLogEntry.default_category_for(event_type))
	var resolved_tone: int = tone if tone >= 0 \
		else int(WorldLogEntry.default_tone_for(event_type))
	if not _should_record(resolved_category, metadata):
		return null
	var entry := WorldLogEntry.new()
	entry.event_type = event_type
	entry.category = resolved_category as WorldLogEntry.Category
	entry.tone = resolved_tone as WorldLogEntry.Tone
	entry.world_time_seconds = TimeManager.world_elapsed_seconds
	entry.time_text = TimeManager.get_world_time_text()
	entry.text = text
	entry.metadata = metadata.duplicate(true)
	_entries.append(entry)
	while _entries.size() > MAX_ENTRIES:
		_entries.pop_front()
	entry_added.emit(entry)
	return entry


## 持久化接口；由 WorldContext 写入 SaveData。
func to_dict() -> Dictionary:
	var entries: Array[Dictionary] = []
	# 内部已经限长；这里再次截取，兼容未来改动或手工构造的数据。
	var start: int = maxi(0, _entries.size() - MAX_ENTRIES)
	for index: int in range(start, _entries.size()):
		entries.append(_entries[index].to_dict())
	return {"entries": entries}


func load_from_dict(data: Dictionary) -> void:
	_entries.clear()
	var values: Variant = data.get("entries", [])
	if values is Array:
		for value: Variant in values:
			if value is Dictionary:
				_entries.append(WorldLogEntry.from_dict(value))
	while _entries.size() > MAX_ENTRIES:
		_entries.pop_front()


# ---------------------------------------------------------------------------
# EventBus 事实 → 日志文本
# ---------------------------------------------------------------------------


func _connect_events() -> void:
	if not EventBus.battle_started.is_connected(_on_battle_started):
		EventBus.battle_started.connect(_on_battle_started)
	if not EventBus.battle_finished.is_connected(_on_battle_finished):
		EventBus.battle_finished.connect(_on_battle_finished)
	if not EventBus.player_encounter_requested.is_connected(
		_on_player_encounter_requested
	):
		EventBus.player_encounter_requested.connect(_on_player_encounter_requested)
	if not EventBus.settlement_entered.is_connected(_on_settlement_entered):
		EventBus.settlement_entered.connect(_on_settlement_entered)
	if not EventBus.settlement_exited.is_connected(_on_settlement_exited):
		EventBus.settlement_exited.connect(_on_settlement_exited)
	if not EventBus.fief_recruited.is_connected(_on_fief_recruited):
		EventBus.fief_recruited.connect(_on_fief_recruited)
	if not EventBus.adventurer_recruited.is_connected(_on_adventurer_recruited):
		EventBus.adventurer_recruited.connect(_on_adventurer_recruited)
	if not EventBus.party_supply_changed.is_connected(_on_party_supply_changed):
		EventBus.party_supply_changed.connect(_on_party_supply_changed)
	if not EventBus.player_captured.is_connected(_on_player_captured):
		EventBus.player_captured.connect(_on_player_captured)
	if not EventBus.player_escaped.is_connected(_on_player_escaped):
		EventBus.player_escaped.connect(_on_player_escaped)
	if not EventBus.kingdom_policy_changed.is_connected(_on_kingdom_policy_changed):
		EventBus.kingdom_policy_changed.connect(_on_kingdom_policy_changed)
	if not EventBus.kingdom_war_declared.is_connected(_on_kingdom_war_declared):
		EventBus.kingdom_war_declared.connect(_on_kingdom_war_declared)
	if not EventBus.player_war_declared.is_connected(_on_player_war_declared):
		EventBus.player_war_declared.connect(_on_player_war_declared)
	if not EventBus.settlement_under_attack.is_connected(_on_settlement_under_attack):
		EventBus.settlement_under_attack.connect(_on_settlement_under_attack)
	if not EventBus.settlement_ownership_changed.is_connected(
		_on_settlement_ownership_changed
	):
		EventBus.settlement_ownership_changed.connect(
			_on_settlement_ownership_changed
		)
	_connected = true


# ---------------------------------------------------------------------------
# 玩家相关性过滤
# ---------------------------------------------------------------------------


## 只保留与玩家当前身份相关的事件；PUBLIC/PLAYER 由产生者保证相关，
## FAMILY/KINGDOM 在这里按事件发生时的玩家家族与王国二次校验。
func _should_record(category: int, metadata: Dictionary) -> bool:
	if category == int(WorldLogEntry.Category.PUBLIC) \
			or category == int(WorldLogEntry.Category.PLAYER):
		return true
	if _house_manager == null:
		# 独立数据层测试没有政治上下文：不把过滤器变成硬依赖。
		return true
	if category == int(WorldLogEntry.Category.FAMILY):
		return _event_house_id(metadata) == _player_house_id()
	if category == int(WorldLogEntry.Category.KINGDOM):
		var player_kingdom_id: String = _player_kingdom_id()
		if player_kingdom_id.is_empty():
			return false
		for key: String in [
			"kingdom_id", "from_kingdom_id", "to_kingdom_id",
			"declaring_kingdom_id", "target_kingdom_id",
			"payer_kingdom_id", "receiver_kingdom_id",
			"proposer_kingdom_id",
		]:
			if str(metadata.get(key, "")) == player_kingdom_id:
				return true
		return false
	return true


func _event_house_id(metadata: Dictionary) -> String:
	var house_id: String = str(metadata.get("house_id", ""))
	if not house_id.is_empty():
		return house_id
	var noble_id: String = str(metadata.get("noble_id", ""))
	if noble_id.is_empty() or _noble_manager == null:
		return ""
	var noble := _noble_manager.get_noble(noble_id)
	return noble.house_id if noble != null else ""


func _player_house_id() -> String:
	if _house_manager == null:
		return ""
	var house := _house_manager.get_player_house()
	return house.house_id if house != null else ""


func _player_kingdom_id() -> String:
	if _house_manager == null:
		return ""
	var house := _house_manager.get_player_house()
	if house == null:
		return ""
	return house.kingdom_id


func _player_party_id() -> String:
	if _battle_manager == null:
		return ""
	return _battle_manager.player_party_id


func _battle_includes_player(session: BattleSession) -> bool:
	var player_party_id: String = _player_party_id()
	if player_party_id.is_empty() or session == null:
		return false
	return session.get_all_party_ids().has(player_party_id)


func _on_battle_started(battle_id: String) -> void:
	if _battle_manager == null:
		return
	# 逐场查询：世界可同时存在多场战斗，不能读取全局唯一战斗。
	var session: BattleSession = _battle_manager.get_battle(battle_id)
	if session == null:
		return
	_battle_sessions[battle_id] = session
	# 其他王国的普通部队交战属于世界模拟细节，不写入玩家日志。
	if not _battle_includes_player(session):
		return
	add_event(
		WorldLogEntry.EventType.BATTLE_STARTED,
		"%s 发生了战斗。" % _sides_text(session),
		{"battle_id": battle_id}
	)


func _on_battle_finished(battle_id: String, _result: int) -> void:
	var session := _battle_sessions.get(battle_id) as BattleSession
	_battle_sessions.erase(battle_id)
	if session == null or session.final_result == null:
		return
	if not _battle_includes_player(session):
		return

	var data := session.final_result
	add_event(
		WorldLogEntry.EventType.BATTLE_FINISHED,
		_battle_finished_text(session, data),
		{"battle_id": battle_id, "result": int(data.result_code)},
		int(WorldLogEntry.Category.PLAYER),
		int(_player_battle_tone(data))
	)

	var player_party_id: String = _player_party_id()
	for party_id_value: Variant in data.survivors.keys():
		var party_id: String = str(party_id_value)
		if int(data.survivors[party_id]) > 0:
			continue
		if int(data.casualties.get(party_id, 0)) <= 0:
			continue
		# 同一场战斗内每个被消灭部队只记录一次；玩家方被消灭为红色，敌方为绿色。
		var eliminated_tone: WorldLogEntry.Tone = WorldLogEntry.Tone.POSITIVE \
			if party_id != player_party_id else WorldLogEntry.Tone.NEGATIVE
		add_event(
			WorldLogEntry.EventType.PARTY_ELIMINATED,
			"%s 已被消灭。" % _party_name(party_id),
			{"party_id": party_id, "battle_id": battle_id},
			int(WorldLogEntry.Category.PLAYER),
			int(eliminated_tone)
		)
	# 玩家在战斗中获得敌对贵族俘虏时单独记录一条有利事件。
	_log_player_captured_lords(data, player_party_id)


func _player_battle_tone(data: BattleResultData) -> WorldLogEntry.Tone:
	if data.result_code == int(BattleSession.BattleResult.ABORTED) \
			or data.winning_side_index < 0:
		return WorldLogEntry.Tone.NEUTRAL
	if data.retreated_side_indices.has(data.player_side_index):
		return WorldLogEntry.Tone.NEGATIVE
	return WorldLogEntry.Tone.POSITIVE if data.player_won \
		else WorldLogEntry.Tone.NEGATIVE


func _log_player_captured_lords(
	data: BattleResultData, player_party_id: String
) -> void:
	if _unit_manager == null or player_party_id.is_empty():
		return
	for unit_id: String in data.get_prisoners_for_party(player_party_id):
		var unit := _unit_manager.get_unit(unit_id)
		if unit == null or not unit.is_noble_lord():
			continue
		var noble := _noble_manager.get_noble(unit.noble_id) \
			if _noble_manager != null else null
		var noble_name: String = noble.display_name if noble != null \
			else unit.display_name
		add_event(
			WorldLogEntry.EventType.OTHER,
			"你俘获了%s。" % noble_name,
			{"noble_id": unit.noble_id, "unit_id": unit.unit_id},
			int(WorldLogEntry.Category.PLAYER),
			int(WorldLogEntry.Tone.POSITIVE)
		)


func _on_party_supply_changed(
	party_id: String, is_food_empty: bool, is_fodder_empty: bool
) -> void:
	if party_id != _player_party_id():
		return
	# “低补给”只是剩余天数偏少，背包仍有食物时不能提示“没有东西吃了”。
	# SupplyManager 只在食物/草料真正耗尽时传 true；信号本身负责状态去重。
	if not is_food_empty and not is_fodder_empty:
		return
	var text: String = "你的部队没有东西吃了！" if is_food_empty \
		else "你的部队缺少草料了！"
	add_event(
		WorldLogEntry.EventType.PLAYER_SUPPLY_LOW,
		text,
		{"party_id": party_id},
		int(WorldLogEntry.Category.PLAYER),
		int(WorldLogEntry.Tone.NEGATIVE)
	)


func _on_player_captured(captor_party_id: String) -> void:
	add_event(
		WorldLogEntry.EventType.PLAYER_CAPTURED,
		"你被俘虏了！",
		{"captor_party_id": captor_party_id},
		int(WorldLogEntry.Category.PLAYER),
		int(WorldLogEntry.Tone.NEGATIVE)
	)


func _on_player_escaped(escaped_by_chance: bool) -> void:
	add_event(
		WorldLogEntry.EventType.PLAYER_ESCAPED,
		"你成功逃脱了！" if escaped_by_chance else "你获释了。",
		{"escaped_by_chance": escaped_by_chance},
		int(WorldLogEntry.Category.PLAYER),
		int(WorldLogEntry.Tone.POSITIVE)
	)


## 王国政策属于公共重大事件，不要求与玩家所属王国相关。
func _on_kingdom_policy_changed(
	kingdom_id: String, policy_id: String, enabled: bool
) -> void:
	if _kingdom_manager == null:
		return
	var kingdom := _kingdom_manager.get_kingdom(kingdom_id)
	var policy := _kingdom_manager.get_policy_config(policy_id)
	if kingdom == null or policy == null:
		return
	var text: String = "%s 通过了「%s」政策。" % [
		kingdom.kingdom_name, policy.policy_name
	] if enabled else "%s 废除了「%s」政策。" % [
		kingdom.kingdom_name, policy.policy_name
	]
	add_event(
		WorldLogEntry.EventType.KINGDOM_POLICY_CHANGED,
		text,
		{"kingdom_id": kingdom_id, "policy_id": policy_id, "enabled": enabled},
		int(WorldLogEntry.Category.PUBLIC),
		int(WorldLogEntry.Tone.NEUTRAL)
	)


# ---------------------------------------------------------------------------
# 战争宣战与领地事件
# ---------------------------------------------------------------------------


## 王国正式宣战：日志与屏幕提示共用这一条既成事实。
func _on_kingdom_war_declared(
	declaring_kingdom_id: String, target_kingdom_id: String
) -> void:
	if _kingdom_manager == null:
		return
	var declaring := _kingdom_manager.get_kingdom(declaring_kingdom_id)
	var target := _kingdom_manager.get_kingdom(target_kingdom_id)
	add_event(
		WorldLogEntry.EventType.DIPLOMACY_WAR_DECLARED,
		"%s 向 %s 宣战。" % [
			declaring.kingdom_name if declaring != null else "王国",
			target.kingdom_name if target != null else "王国",
		],
		{
			"declaring_kingdom_id": declaring_kingdom_id,
			"target_kingdom_id": target_kingdom_id,
		},
		int(WorldLogEntry.Category.PUBLIC),
		int(WorldLogEntry.Tone.NEGATIVE)
	)


## 非王国玩家被目标王国宣战：日志按玩家家族/个人区分文本。
func _on_player_war_declared(
	kingdom_id: String, target_house_id: String, player_has_house: bool
) -> void:
	if _kingdom_manager == null:
		return
	var kingdom := _kingdom_manager.get_kingdom(kingdom_id)
	if kingdom == null:
		return
	var text: String = "%s向你的家族宣战。" % kingdom.kingdom_name \
		if player_has_house else "%s向你宣战。" % kingdom.kingdom_name
	add_event(
		WorldLogEntry.EventType.PLAYER_WAR_DECLARED,
		text,
		{"kingdom_id": kingdom_id, "target_house_id": target_house_id},
		int(WorldLogEntry.Category.PLAYER),
		int(WorldLogEntry.Tone.NEGATIVE)
	)


## 玩家家族或所属王国的领地遭到攻击。
func _on_settlement_under_attack(
	settlement_id: String, attacker_house_id: String
) -> void:
	if _settlement_manager == null or _house_manager == null:
		return
	var settlement := _settlement_manager.get_settlement(settlement_id)
	if settlement == null or settlement.owner_house_id.is_empty():
		return
	if settlement.owner_house_id == _player_house_id():
		add_event(
			WorldLogEntry.EventType.PLAYER_SETTLEMENT_UNDER_ATTACK,
			"你的家族领地%s正在遭受攻击。" % settlement.display_name,
			{
				"settlement_id": settlement_id,
				"house_id": settlement.owner_house_id,
				"attacker_house_id": attacker_house_id,
			},
			int(WorldLogEntry.Category.FAMILY),
			int(WorldLogEntry.Tone.NEGATIVE)
		)
		return
	var player_kingdom_id: String = _player_kingdom_id()
	if player_kingdom_id.is_empty():
		return
	var owner_kingdom := _kingdom_manager.get_kingdom_for_house(
		settlement.owner_house_id
	)
	if owner_kingdom == null or owner_kingdom.kingdom_id != player_kingdom_id:
		return
	add_event(
		WorldLogEntry.EventType.PLAYER_SETTLEMENT_UNDER_ATTACK,
		"你的王国领地%s正在遭受攻击。" % settlement.display_name,
		{
			"settlement_id": settlement_id,
			"kingdom_id": player_kingdom_id,
			"attacker_house_id": attacker_house_id,
		},
		int(WorldLogEntry.Category.KINGDOM),
		int(WorldLogEntry.Tone.NEGATIVE)
	)


## 地点所有权已写入新归属；只记录与玩家家族/王国相关的得失。
func _on_settlement_ownership_changed(
	settlement_id: String, old_house_id: String, new_house_id: String
) -> void:
	if _settlement_manager == null or _house_manager == null \
			or _kingdom_manager == null:
		return
	var settlement := _settlement_manager.get_settlement(settlement_id)
	if settlement == null:
		return
	var old_kingdom := _kingdom_manager.get_kingdom_for_house(old_house_id)
	var new_kingdom := _kingdom_manager.get_kingdom_for_house(new_house_id)
	# 同王国内部的封地转移不属于战争得失。
	if old_kingdom != null and new_kingdom != null \
			and old_kingdom.kingdom_id == new_kingdom.kingdom_id:
		return
	var metadata: Dictionary = {
		"settlement_id": settlement_id,
		"from_house_id": old_house_id,
		"to_house_id": new_house_id,
	}
	if not _player_house_id().is_empty() and old_house_id == _player_house_id():
		metadata["house_id"] = old_house_id
		add_event(
			WorldLogEntry.EventType.DIPLOMACY_SETTLEMENT_LOST,
			"你的家族失去了%s。" % settlement.display_name,
			metadata,
			int(WorldLogEntry.Category.FAMILY),
			int(WorldLogEntry.Tone.NEGATIVE)
		)
		return
	var player_kingdom_id: String = _player_kingdom_id()
	if player_kingdom_id.is_empty():
		return
	if old_kingdom != null and old_kingdom.kingdom_id == player_kingdom_id:
		metadata["from_kingdom_id"] = old_kingdom.kingdom_id
		if new_kingdom != null:
			metadata["to_kingdom_id"] = new_kingdom.kingdom_id
		add_event(
			WorldLogEntry.EventType.DIPLOMACY_SETTLEMENT_LOST,
			"你的王国失去了%s。" % settlement.display_name,
			metadata,
			int(WorldLogEntry.Category.KINGDOM),
			int(WorldLogEntry.Tone.NEGATIVE)
		)
		return
	if new_kingdom != null and new_kingdom.kingdom_id == player_kingdom_id:
		if old_kingdom != null:
			metadata["from_kingdom_id"] = old_kingdom.kingdom_id
		metadata["to_kingdom_id"] = new_kingdom.kingdom_id
		add_event(
			WorldLogEntry.EventType.KINGDOM_SETTLEMENT_CAPTURED,
			"你的王国攻占了%s。" % settlement.display_name,
			metadata,
			int(WorldLogEntry.Category.KINGDOM),
			int(WorldLogEntry.Tone.POSITIVE)
		)


func _on_player_encounter_requested(
	_encounter_id: String, attacker_party_id: String, _target_party_id: String
) -> void:
	var player_name: String = _player_party_name()
	add_event(
		WorldLogEntry.EventType.PLAYER_ENCOUNTER,
		"%s 与 %s 发生了遭遇。" % [player_name, _party_name(attacker_party_id)],
		{"attacker_party_id": attacker_party_id}
	)


func _on_settlement_entered(settlement_id: String, _party_id: String) -> void:
	add_event(
		WorldLogEntry.EventType.SETTLEMENT_ENTERED,
		"玩家进入了%s。" % _settlement_name(settlement_id),
		{"settlement_id": settlement_id}
	)


func _on_settlement_exited(settlement_id: String, _party_id: String) -> void:
	add_event(
		WorldLogEntry.EventType.SETTLEMENT_EXITED,
		"玩家离开了%s。" % _settlement_name(settlement_id),
		{"settlement_id": settlement_id}
	)


func _on_fief_recruited(
	recruiter_party_id: String,
	settlement_id: String,
	groups: int,
	is_player_recruiter: bool
) -> void:
	# NPC 的封地征召属于世界模拟细节，不写入玩家日志。
	if not is_player_recruiter:
		return
	var village_name: String = _settlement_name(settlement_id)
	add_event(
		WorldLogEntry.EventType.FIEF_RECRUITED,
		"你在%s征召了 %d 组采邑。" % [village_name, maxi(1, groups)],
		{
			"party_id": recruiter_party_id,
			"settlement_id": settlement_id,
			"groups": groups,
			"is_player_recruiter": is_player_recruiter,
		}
	)


func _on_adventurer_recruited(
	settlement_id: String, unit_id: String, unit_name: String
) -> void:
	var village_name: String = _settlement_name(settlement_id)
	var recruit_name: String = unit_name if not unit_name.is_empty() else unit_id
	add_event(
		WorldLogEntry.EventType.ADVENTURER_RECRUITED,
		"你在%s招募了冒险者%s。" % [village_name, recruit_name],
		{
			"settlement_id": settlement_id,
			"unit_id": unit_id,
			"unit_name": unit_name,
		}
	)


# ---------------------------------------------------------------------------
# 文本格式化
# ---------------------------------------------------------------------------


func _sides_text(session: BattleSession) -> String:
	var side_texts: Array[String] = []
	for side_index: int in session.get_side_indices():
		side_texts.append(_side_names(session, side_index))
	return " 与 ".join(side_texts)


func _battle_finished_text(
	session: BattleSession, data: BattleResultData
) -> String:
	if data.result_code == int(BattleSession.BattleResult.ABORTED):
		return "%s 的战斗中止了。" % _sides_text(session)

	if data.result_code == int(BattleSession.BattleResult.RETREATED):
		var retreated: Array[String] = []
		for side_index: int in data.retreated_side_indices:
			retreated.append(_side_names(session, side_index))
		if retreated.is_empty():
			return "%s 的战斗结束了。" % _sides_text(session)
		return "%s 撤退了。" % "、".join(retreated)

	if data.winning_side_index < 0:
		return "%s 的战斗以平局结束。" % _sides_text(session)

	var winner: String = _side_names(session, data.winning_side_index)
	var losers: Array[String] = []
	for side_index: int in session.get_side_indices():
		if side_index != data.winning_side_index:
			losers.append(_side_names(session, side_index))
	if losers.is_empty():
		return "%s 赢得了战斗。" % winner
	return "%s 击败了 %s。" % [winner, "、".join(losers)]


func _side_names(session: BattleSession, side_index: int) -> String:
	var names: Array[String] = []
	for party_id: String in session.get_side_party_ids(side_index):
		names.append(_party_name(party_id))
	if names.is_empty():
		return "未知部队"
	return "、".join(names)


func _party_name(party_id: String) -> String:
	if _party_manager == null:
		return party_id
	var party := _party_manager.get_party(party_id)
	if party == null:
		return party_id
	return party.party_name if not party.party_name.is_empty() else party_id


func _player_party_name() -> String:
	if _battle_manager == null:
		return "玩家部队"
	return _party_name(_battle_manager.player_party_id)


func _settlement_name(settlement_id: String) -> String:
	if _settlement_manager == null:
		return settlement_id
	var settlement := _settlement_manager.get_settlement(settlement_id)
	if settlement == null:
		return settlement_id
	return settlement.display_name
