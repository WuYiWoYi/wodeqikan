extends Node
## 百科人物迷雾、首次发现、身份日志、玩家收录、排序与存档隔离测试。
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/SystemTests/character_discovery_test.tscn

const CHARACTER_DISCOVERY_MANAGER = preload(
	"res://Scripts/Core/World/character_discovery_manager.gd"
)
const EncyclopediaScript = preload(
	"res://Scripts/UI/WorldMap/world_map_encyclopedia.gd"
)
const NOBLE_IDENTITY_ID: String = "IDENTITY_EKTOR_SECOND_SON"
const COMMONER_IDENTITY_ID: String = "IDENTITY_DORAMAN_MERCENARY"

var _failed: bool = false
var _catalog: IdentityCatalog = null


func _ready() -> void:
	await _run()
	_cleanup_globals()
	if _failed:
		push_error("[discovery] 测试失败")
		get_tree().quit(1)
	else:
		print("[discovery] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)
	_catalog = IdentityCatalog.load_default()
	_check(_catalog != null, "身份配置可加载")
	if _catalog == null:
		return

	await _test_noble_start()
	await _test_commoner_start()


# ---------------------------------------------------------------------------
# 贵族开局：玩家本人收录、迷雾、日志、排序、幂等与存档。
# ---------------------------------------------------------------------------


func _test_noble_start() -> void:
	var context := _create_world(NOBLE_IDENTITY_ID)
	if context == null:
		return
	var manager: CharacterDiscoveryManager = \
		context.character_discovery_manager
	_check(manager != null, "世界装配人物发现管理器")
	if manager == null:
		_destroy_world(context)
		return

	var player_id: String = context.player_lord_id
	_check(not player_id.is_empty(), "贵族开局存在玩家贵族 ID")
	_check(manager.is_discovered(player_id), "玩家本人始终视为已发现")
	var log_before: int = context.world_log_manager.get_entry_count()
	_check(
		not manager.discover_character(player_id),
		"玩家本人不参与首次发现"
	)
	_check(
		context.world_log_manager.get_entry_count() == log_before,
		"玩家本人不写发现日志"
	)

	var subjects := _find_subjects(context)
	_check(subjects.get("king") != null, "找到国王 NPC")
	_check(subjects.get("vassal") != null, "找到封臣 NPC")
	_check(subjects.get("elder") != null, "找到村庄头人")
	_check(subjects.get("merchant") != null, "找到城镇商人")
	_check(subjects.get("blacksmith") != null, "找到城镇铁匠")

	_test_encyclopedia_entries_and_sort(context, player_id, subjects)
	_test_identity_logs(context, manager, subjects)
	_test_idempotency(context, manager, subjects)
	_test_persistence(context, player_id, subjects)
	_destroy_world(context)
	await get_tree().process_frame


func _test_encyclopedia_entries_and_sort(
	context: WorldContext,
	player_id: String,
	subjects: Dictionary
) -> void:
	var panel = EncyclopediaScript.new()
	panel._context = context
	var base: Array[Dictionary] = panel._collect_person_entries()
	_check(not base.is_empty(), "百科人物列表包含词条")
	var player_entry: Dictionary = {}
	for entry: Dictionary in base:
		if str(entry.get("id", "")) == player_id:
			player_entry = entry
			break
	_check(not player_entry.is_empty(), "贵族开局玩家本人被收录进人物列表")
	_check(
		bool(player_entry.get("discovered", false)),
		"玩家本人词条标记为已发现"
	)

	# 初始仅玩家已发现：排序后玩家必须排在所有未发现 NPC 之前。
	base.sort_custom(Callable(panel, "_person_entry_sort"))
	_check(
		not base.is_empty() and str(base[0].get("id", "")) == player_id,
		"初始排序时已发现的玩家排在首位"
	)

	# 只发现国王，验证“已发现优先、组内继续沿用原有排序规则”。
	var king: NobleData = subjects.get("king") as NobleData
	_check(
		context.character_discovery_manager.discover_character(king.lord_id),
		"发现国王 NPC"
	)
	var sorted_entries: Array[Dictionary] = panel._collect_person_entries()
	sorted_entries.sort_custom(Callable(panel, "_person_entry_sort"))
	var seen_undiscovered: bool = false
	var sorted_discovered_ids: Array[String] = []
	var discovered_set: Dictionary = {}
	var order_ok: bool = true
	for entry: Dictionary in sorted_entries:
		var discovered: bool = bool(entry.get("discovered", false))
		if discovered:
			discovered_set[str(entry.get("id", ""))] = true
			sorted_discovered_ids.append(str(entry.get("id", "")))
			if seen_undiscovered:
				order_ok = false
		else:
			seen_undiscovered = true
	_check(order_ok, "已发现人物全部排在未发现人物之前")
	# 将所有条目视作已发现后排序，过滤出本组，验证组内仍按原优先级/爵位/姓名规则。
	var reference: Array[Dictionary] = panel._collect_person_entries()
	for entry: Dictionary in reference:
		entry["discovered"] = true
	reference.sort_custom(Callable(panel, "_person_entry_sort"))
	var expected_discovered_ids: Array[String] = []
	for entry: Dictionary in reference:
		var entry_id: String = str(entry.get("id", ""))
		if discovered_set.has(entry_id):
			expected_discovered_ids.append(entry_id)
	_check(
		sorted_discovered_ids == expected_discovered_ids,
		"已发现组内继续沿用原有排序规则"
	)
	_check(
		_count_undiscovered(sorted_entries) > 0,
		"未发现人物仍保留在列表中"
	)
	panel.free()


func _test_identity_logs(
	context: WorldContext,
	manager: CharacterDiscoveryManager,
	subjects: Dictionary
) -> void:
	var king: NobleData = subjects.get("king") as NobleData
	var vassal: NobleData = subjects.get("vassal") as NobleData
	var elder: VillageElderData = subjects.get("elder") as VillageElderData
	var merchant: SettlementNotableData = \
		subjects.get("merchant") as SettlementNotableData
	var blacksmith: SettlementNotableData = \
		subjects.get("blacksmith") as SettlementNotableData
	var elder_village: SettlementData = \
		subjects.get("elder_village") as SettlementData
	var merchant_town: SettlementData = \
		subjects.get("merchant_town") as SettlementData
	var blacksmith_town: SettlementData = \
		subjects.get("blacksmith_town") as SettlementData

	var king_kingdom: String = _kingdom_name_for(context, king)
	_check(
		_check_discovery_log(
			context, manager, king.lord_id,
			"你新结识了%s的国王%s" % [king_kingdom, king.display_name]
		),
		"国王身份日志文本"
	)
	var vassal_kingdom: String = _kingdom_name_for(context, vassal)
	_check(
		_check_discovery_log(
			context, manager, vassal.lord_id,
			"你新结识了%s的封臣%s" % [vassal_kingdom, vassal.display_name]
		),
		"封臣身份日志文本"
	)
	_check(
		_check_discovery_log(
			context, manager, elder.elder_id,
			"你新结识了%s的头人%s"
				% [elder_village.display_name, elder.display_name]
		),
		"村庄头人身份日志文本"
	)
	_check(
		_check_discovery_log(
			context, manager, merchant.notable_id,
			"你新结识了%s的商人%s"
				% [merchant_town.display_name, merchant.display_name]
		),
		"城镇商人身份日志文本"
	)
	_check(
		_check_discovery_log(
			context, manager, blacksmith.notable_id,
			"你新结识了%s的铁匠%s"
				% [blacksmith_town.display_name, blacksmith.display_name]
		),
		"城镇铁匠身份日志文本"
	)


func _test_idempotency(
	context: WorldContext,
	manager: CharacterDiscoveryManager,
	subjects: Dictionary
) -> void:
	var king: NobleData = subjects.get("king") as NobleData
	var count_before: int = context.world_log_manager.get_entry_count()
	_check(
		not manager.discover_character(king.lord_id),
		"同一人物重复发现被拒绝"
	)
	_check(
		context.world_log_manager.get_entry_count() == count_before,
		"重复发现不重复写日志"
	)
	_check(
		not manager.discover_character("UNKNOWN_PERSON_ID"),
		"未知人物不会被发现"
	)
	_check(
		context.world_log_manager.get_entry_count() == count_before,
		"未知人物不写日志"
	)


func _test_persistence(
	context: WorldContext,
	player_id: String,
	subjects: Dictionary
) -> void:
	var king: NobleData = subjects.get("king") as NobleData
	var elder: VillageElderData = subjects.get("elder") as VillageElderData
	var saved: SaveData = context.to_save_data()
	_check(
		saved.schema_version == SaveData.CURRENT_SCHEMA_VERSION,
		"存档写入当前 Schema"
	)
	_check(
		saved.discovered_characters.has(king.lord_id)
			and saved.discovered_characters.has(elder.elder_id),
		"存档包含已发现人物 ID"
	)

	var restored := WorldContext.new()
	restored.name = "CharacterDiscoveryRestoredContext"
	add_child(restored)
	_check(restored.load_from_save_data(saved), "读取包含发现状态的存档")
	_check(
		restored.character_discovery_manager.is_discovered(king.lord_id)
			and restored.character_discovery_manager.is_discovered(
				elder.elder_id
			),
		"读档恢复已发现状态"
	)
	_check(
		restored.character_discovery_manager.is_discovered(player_id),
		"读档后玩家本人仍视为已发现"
	)

	# 旧存档：没有 discovered_characters 字段时全部按未发现处理。
	var legacy_payload: Dictionary = saved.to_dict()
	legacy_payload.erase("discovered_characters")
	legacy_payload["schema_version"] = 19
	var legacy: SaveData = SaveData.from_dict(legacy_payload)
	_check(legacy != null, "旧版存档可迁移")
	if legacy != null:
		_check(
			legacy.schema_version == SaveData.CURRENT_SCHEMA_VERSION,
			"旧版存档迁移到当前 Schema"
		)
		_check(
			legacy.discovered_characters.is_empty(),
			"旧版存档默认没有已发现人物"
		)
		var legacy_context := WorldContext.new()
		legacy_context.name = "CharacterDiscoveryLegacyContext"
		add_child(legacy_context)
		_check(
			legacy_context.load_from_save_data(legacy),
			"旧版存档读取成功"
		)
		_check(
			not legacy_context.character_discovery_manager.is_discovered(
				king.lord_id
			),
			"旧版存档不自动发现 NPC"
		)
		_check(
			legacy_context.character_discovery_manager.is_discovered(
				legacy_context.player_lord_id
			),
			"旧版存档中玩家本人仍为已发现"
		)
		_destroy_world(legacy_context)

	# 不同存档的发现集合互不影响。
	var other_save: SaveData = restored.to_save_data()
	other_save.discovered_characters = []
	_check(
		restored.load_from_save_data(other_save),
		"读取另一份无发现记录的存档"
	)
	_check(
		not restored.character_discovery_manager.is_discovered(king.lord_id),
		"另一份存档不继承已发现状态"
	)
	_check(
		restored.character_discovery_manager.is_discovered(player_id),
		"另一份存档中玩家本人仍为已发现"
	)
	_destroy_world(restored)


# ---------------------------------------------------------------------------
# 平民开局：玩家没有贵族词条，不应收录玩家本人。
# ---------------------------------------------------------------------------


func _test_commoner_start() -> void:
	var context := _create_world(COMMONER_IDENTITY_ID)
	if context == null:
		return
	_check(context.player_lord_id.is_empty(), "平民开局没有玩家贵族 ID")
	var panel = EncyclopediaScript.new()
	panel._context = context
	var entries: Array[Dictionary] = panel._collect_person_entries()
	var has_player_noble: bool = false
	for entry: Dictionary in entries:
		var noble: NobleData = entry.get("noble") as NobleData
		if noble != null and noble.is_player_lord:
			has_player_noble = true
			break
	_check(not has_player_noble, "平民开局不收录玩家本人词条")
	_check(
		not context.character_discovery_manager.is_discovered(""),
		"空人物 ID 不视为已发现"
	)
	panel.free()
	_destroy_world(context)


# ---------------------------------------------------------------------------
# 夹具
# ---------------------------------------------------------------------------


func _create_world(identity_id: String) -> WorldContext:
	var identity := _catalog.get_identity(identity_id)
	_check(identity != null, "身份配置存在: %s" % identity_id)
	if identity == null:
		return null
	var context := WorldContext.new()
	context.name = "CharacterDiscoveryContext_%s" % identity_id
	add_child(context)
	if not WorldInitializer.create_new_world(context, identity):
		_check(false, "创建世界: %s" % identity_id)
		_destroy_world(context)
		return null
	_check(context.is_valid_world(), "世界有效: %s" % identity_id)
	return context


func _find_subjects(context: WorldContext) -> Dictionary:
	var result: Dictionary = {}
	var king: NobleData = null
	var vassal: NobleData = null
	for noble: NobleData in context.noble_manager.get_all_nobles():
		if noble == null or not noble.alive or noble.is_player_lord:
			continue
		if king == null and noble.is_king:
			king = noble
		if vassal == null and not noble.is_king \
				and not _kingdom_name_for(context, noble).is_empty():
			vassal = noble
	result["king"] = king
	result["vassal"] = vassal

	for settlement: SettlementData in context.settlement_manager.get_all_settlements():
		if settlement == null:
			continue
		if settlement.settlement_type == SettlementData.SettlementType.VILLAGE:
			var elder := settlement.village_elder
			if not result.has("elder") and elder != null and elder.alive:
				result["elder"] = elder
				result["elder_village"] = settlement
		elif settlement.settlement_type == SettlementData.SettlementType.TOWN:
			var merchant := settlement.town_merchant
			if not result.has("merchant") and merchant != null and merchant.alive:
				result["merchant"] = merchant
				result["merchant_town"] = settlement
			var blacksmith := settlement.town_blacksmith
			if not result.has("blacksmith") and blacksmith != null \
					and blacksmith.alive:
				result["blacksmith"] = blacksmith
				result["blacksmith_town"] = settlement
	return result


func _kingdom_name_for(context: WorldContext, noble: NobleData) -> String:
	if context == null or noble == null or noble.house_id.is_empty():
		return ""
	var house := context.house_manager.get_house(noble.house_id)
	if house == null:
		return ""
	var kingdom := context.kingdom_manager.get_kingdom(house.kingdom_id)
	return kingdom.kingdom_name if kingdom != null else ""


## 已发现人物（如排序测试中的国王）只核对既有日志，不重复写入。
func _check_discovery_log(
	context: WorldContext,
	manager: CharacterDiscoveryManager,
	person_id: String,
	expected_text: String
) -> bool:
	var count_before: int = context.world_log_manager.get_entry_count()
	var already_discovered: bool = manager.is_discovered(person_id)
	if not already_discovered:
		if not manager.discover_character(person_id):
			push_error("[discovery] 无法发现人物: %s" % person_id)
			return false
		if context.world_log_manager.get_entry_count() != count_before + 1:
			push_error("[discovery] 发现日志数量不正确: %s" % person_id)
			return false
	var matches: int = 0
	for entry: WorldLogEntry in context.world_log_manager.get_entries():
		if entry != null and entry.text == expected_text:
			matches += 1
	if matches != 1:
		push_error(
			"[discovery] 身份日志文本不唯一或缺失: %s（%d）"
				% [person_id, matches]
		)
		return false
	if already_discovered \
			and context.world_log_manager.get_entry_count() != count_before:
		push_error("[discovery] 已发现人物重复写入日志: %s" % person_id)
		return false
	return true


func _count_undiscovered(entries: Array[Dictionary]) -> int:
	var count: int = 0
	for entry: Dictionary in entries:
		if not bool(entry.get("discovered", false)):
			count += 1
	return count


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[discovery] OK: %s" % message)
	else:
		_failed = true
		push_error("[discovery] FAIL: %s" % message)


func _cleanup_globals() -> void:
	TimeManager.stop_session()
	TimeManager.clear_pauses()
	GameManager.world_context = null
	GameManager.player_party_id = ""


func _destroy_world(context: WorldContext) -> void:
	if context == null or not is_instance_valid(context):
		return
	GameManager.world_context = null
	GameManager.player_party_id = ""
	if context.get_parent() == self:
		remove_child(context)
	context.free()
