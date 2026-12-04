class_name EncounterDialogueController
extends RefCounted
## 大地图部队交互对话的状态机与文本生成。
##
## 只维护对话节点、选项、关系分级与查询结果；UI 负责显示，
## 世界场景负责暂停、战斗初始化与场景切换。
##
## 支持对象：
## - 劫匪/盗贼等敌对部队（玩家主动接触 / 敌对追击）；
## - 家族领主等贵族部队（玩家主动接触 / 敌对追击）。
## 其他部队继续使用原有遭遇/普通部队面板。

const RelationshipManagerScript = preload(
	"res://Scripts/Core/World/relationship_manager.gd"
)

enum Kind {
	NONE,
	BANDIT,
	LORD,
	DESERTER,
}

enum State {
	INACTIVE,
	CHOICES,
	CONTINUE,
	CLOSED,
}

## 位置查询时，目标部队距最近地点不超过该世界像素值才使用“附近”描述。
const LANDMARK_NEARBY_RADIUS: float = 1400.0
const DIRECTION_TEXTS := [
	"东", "东南", "南", "西南", "西", "西北", "北", "东北",
]

var _context: WorldContext = null
var _config: EncounterTextConfig = null

var _kind: Kind = Kind.NONE
var _state: State = State.INACTIVE
var _opponent_party_id: String = ""
var _opponent_noble_id: String = ""
var _speaker_name: String = ""
var _leader_unit_id: String = ""
var _text: String = ""
var _status: String = ""
var _choices: Array[Dictionary] = []
var _continue_hint: String = ""
var _after_continue: String = ""
var _close_action: String = ""
var _battle_requested: bool = false
var _closed: bool = true


func setup(context: WorldContext, config: EncounterTextConfig) -> void:
	_context = context
	_config = config if config != null else EncounterTextConfig.create_default()


## 由 EncounterManager 的玩家遭遇流程发起。
## 只有劫匪/贵族部队会被本控制器接管；其他类型返回 false，由调用方回退。
func begin_encounter(
	attacker_party_id: String, reason: EncounterManager.EncounterReason
) -> bool:
	_reset()
	var party := _get_party(attacker_party_id)
	if party == null:
		return false
	if _is_deserter_party(party):
		_kind = Kind.DESERTER
		_closed = false
		_setup_speaker(party)
		if reason == EncounterManager.EncounterReason.ENEMY_PURSUIT:
			_show_deserter_pursuit()
		else:
			_show_deserter_player_initiated()
		return true
	if _is_bandit_party(party):
		_kind = Kind.BANDIT
		_closed = false
		_setup_speaker(party)
		if reason == EncounterManager.EncounterReason.ENEMY_PURSUIT:
			_show_bandit_pursuit()
		else:
			_show_bandit_player_initiated()
		return true
	var noble := _noble_of_party(party)
	if noble != null:
		_kind = Kind.LORD
		_closed = false
		_opponent_noble_id = noble.lord_id
		_setup_speaker(party, noble)
		if reason == EncounterManager.EncounterReason.ENEMY_PURSUIT:
			_show_lord_pursuit()
		else:
			_show_lord_greeting()
		return true
	return false


## 玩家主动接近家族领主部队时发起。
func begin_lord_interaction(party_id: String) -> bool:
	_reset()
	var party := _get_party(party_id)
	var noble := _noble_of_party(party)
	if party == null or noble == null:
		return false
	_kind = Kind.LORD
	_closed = false
	_opponent_noble_id = noble.lord_id
	_setup_speaker(party, noble)
	_show_lord_greeting()
	return true


func is_active() -> bool:
	return _state != State.INACTIVE and _state != State.CLOSED


func is_closed() -> bool:
	return _closed


func get_kind() -> Kind:
	return _kind


func get_opponent_party_id() -> String:
	return _opponent_party_id


func get_opponent_noble_id() -> String:
	return _opponent_noble_id


func get_close_action() -> String:
	return _close_action


## UI 读取的当前节点快照。
func get_snapshot() -> Dictionary:
	var party := _get_party(_opponent_party_id)
	var relation: Dictionary = _personal_relation_snapshot()
	return {
		"kind": int(_kind),
		"speaker_name": _speaker_name,
		"leader_unit_id": _leader_unit_id,
		"meta_text": _meta_text(party),
		"personal_relation_text": str(relation.get("text", "")),
		"personal_relation_value": int(relation.get("value", 0)),
		"personal_relation_tier": str(relation.get("tier", "")),
		"text": _text,
		"status": _status,
		"choices": _choices.duplicate(true),
		"continue_hint": _continue_hint,
	}


func choose(choice_id: String) -> void:
	if _state != State.CHOICES:
		return
	var choice := _find_choice(choice_id)
	if choice.is_empty() or bool(choice.get("disabled", false)):
		return
	_status = ""
	match _kind:
		Kind.BANDIT:
			_choose_bandit(choice_id)
		Kind.DESERTER:
			_choose_deserter(choice_id)
		Kind.LORD:
			_choose_lord(choice_id)


## 任意键继续；只在 CONTINUE 节点生效。
func advance() -> void:
	if _state != State.CONTINUE:
		return
	match _after_continue:
		"battle":
			_battle_requested = true
			_close_action = "battle"
			_closed = true
			_state = State.CLOSED
		"close":
			_closed = true
			_state = State.CLOSED
		"close_release_bandit":
			_close_action = "release_bandit"
			_closed = true
			_state = State.CLOSED
		"close_release_attacker":
			_close_action = "release_attacker"
			_closed = true
			_state = State.CLOSED
		"lord_options":
			_show_lord_greeting()
		_:
			_closed = true
			_state = State.CLOSED


## 一次性取出战斗请求；重复读取返回空字符串，避免重复启动战斗。
func take_battle_request() -> String:
	if not _battle_requested:
		return ""
	_battle_requested = false
	return _opponent_party_id


func close() -> void:
	_reset()


# ---------------------------------------------------------------------------
# 节点构建
# ---------------------------------------------------------------------------


func _show_bandit_player_initiated() -> void:
	_text = _dialogue("bandit_player_open", "我们只是路过的普通人，请不要攻击我们……")
	_status = ""
	_choices = [
		_choice("bandit_accuse", _dialogue("bandit_player_accuse", "你觉得能够骗得了我")),
		_choice("bandit_release", _dialogue("bandit_player_release", "那好吧，你们走你们的路")),
	]
	_state = State.CHOICES
	_continue_hint = ""


func _show_bandit_pursuit() -> void:
	_text = _dialogue("bandit_pursuit_open", "把钱都交出来！")
	_status = ""
	_choices = [
		_choice("bandit_refuse", _dialogue("bandit_pursuit_refuse", "你休想")),
	]
	_state = State.CHOICES
	_continue_hint = ""


func _show_deserter_player_initiated() -> void:
	_text = _dialogue("deserter_player_open", "我们只是不想再为领主送命，请放我们一条生路。")
	_status = ""
	_choices = [
		_choice("deserter_accuse", _dialogue(
			"deserter_player_accuse", "你们已经背弃军旗，还想蒙混过去？"
		)),
		_choice("deserter_release", _dialogue(
			"deserter_player_release", "走吧，我不拦你们。"
		)),
	]
	_state = State.CHOICES
	_continue_hint = ""


func _show_deserter_pursuit() -> void:
	_text = _dialogue("deserter_pursuit_open", "把补给交出来，我们只要一条活路！")
	_status = ""
	_choices = [
		_choice("deserter_refuse", _dialogue("deserter_pursuit_refuse", "想都别想。")),
	]
	_state = State.CHOICES
	_continue_hint = ""


func _choose_deserter(choice_id: String) -> void:
	match choice_id:
		"deserter_accuse":
			_show_continue(
				_dialogue("deserter_player_accuse_reply", "那就只好动手了。"),
				"battle"
			)
		"deserter_release":
			_show_continue(
				_dialogue("deserter_player_release_reply", "多谢，我们不会忘记。"),
				"close_release_attacker"
			)
		"deserter_refuse":
			_show_continue(
				_dialogue("deserter_pursuit_refuse_reply", "那就拼命吧！"),
				"battle"
			)


func _choose_bandit(choice_id: String) -> void:
	match choice_id:
		"bandit_accuse":
			_show_continue(
				_dialogue("bandit_player_accuse_reply", "那好吧，那就打一架。"),
				"battle"
			)
		"bandit_release":
			_show_continue(
				_dialogue("bandit_player_release_reply", "谢谢你。"),
				"close_release_bandit"
			)
		"bandit_refuse":
			_show_continue(
				_dialogue("bandit_pursuit_refuse_reply", "你是不见棺材不落泪！"),
				"battle"
			)


func _show_lord_greeting() -> void:
	var noble := _get_noble(_opponent_noble_id)
	if noble == null:
		_close_now()
		return
	var value: int = _context.relationship_manager.get_relationship(noble.lord_id) \
		if _context.relationship_manager != null else 0
	var tier_key: String = RelationshipManagerScript.tier_key(value)
	_text = _format(
		_config.get_tier_text(_config.lord_greetings, tier_key),
		{"player": _player_name()}
	)
	_status = ""
	var surrender_blocked: bool = _is_surrender_blocked(noble)
	# 同家族时仍禁止要求投降，但不再向玩家显示解释文本。
	var block_reason: String = "" if _is_same_house_as_player(noble) \
		else _surrender_block_reason(noble)
	var enemy_kingdom: bool = _is_enemy_kingdom(noble)
	var surrender_text: String = _dialogue(
		"lord_demand_surrender_enemy" if enemy_kingdom else "lord_demand_surrender",
		"给你一个投降的机会，否则就去死。"
	)
	_choices = [
		_choice("lord_ask_location", _dialogue("lord_ask_location", "我想知道某人的位置……")),
		_choice("lord_demand_surrender", surrender_text, surrender_blocked),
		_choice("lord_goodbye", _dialogue("lord_goodbye", "没什么，再见。")),
	]
	if not block_reason.is_empty():
		_status = block_reason
	_state = State.CHOICES
	_continue_hint = ""


func _show_lord_pursuit() -> void:
	var noble := _get_noble(_opponent_noble_id)
	if noble == null:
		_close_now()
		return
	var value: int = _context.relationship_manager.get_relationship(noble.lord_id) \
		if _context.relationship_manager != null else 0
	var tier_key: String = RelationshipManagerScript.tier_key(value)
	_text = _format(
		_config.get_tier_text(_config.lord_pursuit_openings, tier_key),
		{"player": _player_name()}
	)
	_status = ""
	_choices = [
		_choice(
			"lord_pursuit_last_stand",
			_dialogue("lord_pursuit_last_stand", "我们会死战到底。")
		),
	]
	_state = State.CHOICES
	_continue_hint = ""


func _choose_lord(choice_id: String) -> void:
	if choice_id == "lord_ask_location":
		_handle_ask_location()
		return
	if choice_id == "lord_demand_surrender":
		_handle_demand_surrender()
		return
	if choice_id == "lord_goodbye":
		_show_lord_farewell()
		return
	if choice_id == "lord_surrender_confirm_battle":
		_show_continue(
			_dialogue("lord_surrender_battle_reply", "那就来吧。"), "battle"
		)
		return
	if choice_id == "lord_surrender_confirm_cancel":
		_show_lord_greeting()
		return
	if choice_id == "lord_location_back":
		_show_lord_greeting()
		return
	if choice_id == "lord_pursuit_last_stand":
		_show_lord_last_stand_reply()
		return
	if choice_id.begins_with("lord_location_"):
		_show_location_result(choice_id.trim_prefix("lord_location_"))
		return


func _handle_ask_location() -> void:
	var noble := _get_noble(_opponent_noble_id)
	if noble == null:
		_close_now()
		return
	var value: int = _context.relationship_manager.get_relationship(noble.lord_id) \
		if _context.relationship_manager != null else 0
	if value < 0:
		_show_continue(
			_dialogue("lord_location_refuse", "我不想告诉你。"),
			"lord_options"
		)
		return
	_show_location_list()


func _show_location_list() -> void:
	var noble := _get_noble(_opponent_noble_id)
	if noble == null:
		_close_now()
		return
	_text = _dialogue("lord_location_question", "你想找谁？")
	_status = ""
	_choices = []
	if not noble.house_id.is_empty() and _context.noble_manager != null:
		for member: NobleData in _context.noble_manager.get_alive_nobles_of_house(
			noble.house_id
		):
			if member == null or not member.alive:
				continue
			if member.lord_id == noble.lord_id or member.is_player_lord:
				continue
			if member.display_name.strip_edges().is_empty():
				continue
			_choices.append({
				"id": "lord_location_%s" % member.lord_id,
				"text": member.display_name,
				"disabled": false,
			})
	_choices.append(_choice(
		"lord_location_back", _dialogue("lord_location_back", "没什么")
	))
	_state = State.CHOICES
	_continue_hint = ""


func _handle_demand_surrender() -> void:
	var noble := _get_noble(_opponent_noble_id)
	if noble == null:
		_close_now()
		return
	if _is_surrender_blocked(noble):
		return
	if _is_enemy_kingdom(noble):
		_show_continue(
			_dialogue("lord_surrender_hostile_reply", "我们会死战到底！"), "battle"
		)
		return
	_text = _dialogue("lord_surrender_confirm", "你认真的吗？")
	_status = ""
	_choices = [
		_choice(
			"lord_surrender_confirm_battle",
			_dialogue("lord_surrender_confirm_battle", "我话不说第二遍，开战！")
		),
		_choice(
			"lord_surrender_confirm_cancel",
			_dialogue("lord_surrender_confirm_cancel", "没什么，你听错了")
		),
	]
	_state = State.CHOICES
	_continue_hint = ""


func _show_lord_farewell() -> void:
	var noble := _get_noble(_opponent_noble_id)
	if noble == null:
		_close_now()
		return
	var value: int = _context.relationship_manager.get_relationship(noble.lord_id) \
		if _context.relationship_manager != null else 0
	var tier_key: String = RelationshipManagerScript.tier_key(value)
	_show_continue(
		_config.get_tier_text(_config.lord_farewells, tier_key),
		"close_release_attacker"
	)


func _show_lord_last_stand_reply() -> void:
	var noble := _get_noble(_opponent_noble_id)
	if noble == null:
		_close_now()
		return
	var value: int = _context.relationship_manager.get_relationship(noble.lord_id) \
		if _context.relationship_manager != null else 0
	var tier_key: String = RelationshipManagerScript.tier_key(value)
	_show_continue(
		_config.get_tier_text(_config.lord_last_stand_replies, tier_key),
		"battle"
	)


func _show_location_result(target_noble_id: String) -> void:
	var target := _get_noble(target_noble_id)
	if target == null:
		_show_continue(
			_dialogue("lord_location_unknown", "我也不知道。"), "lord_options"
		)
		return
	var result: String = _build_location_result(target)
	_show_continue(result, "lord_options")


func _show_continue(text: String, after_continue: String) -> void:
	_text = text
	_status = ""
	_choices = []
	_continue_hint = _dialogue("continue_hint", "按任意键继续")
	_after_continue = after_continue
	_state = State.CONTINUE


func _close_now() -> void:
	_closed = true
	_state = State.CLOSED


# ---------------------------------------------------------------------------
# 查询与判定
# ---------------------------------------------------------------------------


func _build_location_result(target: NobleData) -> String:
	var captive_text: String = _captive_location_text(target)
	if not captive_text.is_empty():
		return captive_text
	var active_party := _active_party_of_noble(target)
	if active_party == null:
		return _dialogue("lord_location_unknown", "我也不知道。")
	return _nearby_location_text(active_party.world_position)


func _captive_location_text(target: NobleData) -> String:
	if _context == null or _context.unit_manager == null:
		return ""
	for unit: UnitData in _context.unit_manager.get_all_units():
		if unit == null or unit.noble_id != target.lord_id or not unit.is_prisoner():
			continue
		var owner_id: String = unit.prisoner_owner_party_id
		if owner_id.is_empty():
			return _dialogue(
				"lord_location_captor_unknown", "他目前被俘虏了，但押送者不明。"
			)
		var captor := _get_party(owner_id)
		var captor_name: String = _party_display_name(captor) if captor != null \
			else "某支部队"
		return _format(
			_dialogue("lord_location_captured", "他目前被{captor}俘虏了。"),
			{"captor": captor_name}
		)
	return ""


func _active_party_of_noble(target: NobleData) -> PartyData:
	if target == null or target.party_id.is_empty():
		return null
	var party := _get_party(target.party_id)
	if party == null or party.member_unit_ids.is_empty():
		return null
	if party.battle_state == PartyData.BattleState.DISABLED:
		return null
	return party


func _nearby_location_text(position: Vector2) -> String:
	var best: SettlementData = null
	var best_distance: float = INF
	if _context != null and _context.settlement_manager != null:
		for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
			if settlement == null:
				continue
			var distance: float = position.distance_to(settlement.world_position)
			if distance < best_distance:
				best_distance = distance
				best = settlement
	if best != null and best_distance <= LANDMARK_NEARBY_RADIUS:
		return _format(
			_dialogue("lord_location_nearby", "他在{location}附近。"),
			{"location": best.display_name}
		)
	var player := _context.get_player_party() if _context != null else null
	var origin: Vector2 = player.world_position if player != null else Vector2.ZERO
	return _format(
		_dialogue("lord_location_direction", "他行踪不定，我只知道大概在你的{direction}方向。"),
		{"direction": _direction_text(position - origin)}
	)


func _direction_text(delta: Vector2) -> String:
	if delta.is_zero_approx():
		return "附近"
	var index: int = posmod(
		int(round(delta.angle() / (PI / 4.0))), DIRECTION_TEXTS.size()
	)
	return DIRECTION_TEXTS[index]


## 同家族或同王国均不可要求投降；只有同王国需要向玩家显示原因。
func _is_surrender_blocked(noble: NobleData) -> bool:
	if _is_same_house_as_player(noble):
		return true
	return not _surrender_block_reason(noble).is_empty()


func _is_same_house_as_player(noble: NobleData) -> bool:
	if _context == null or noble == null:
		return false
	var player_house := _context.get_player_house()
	return player_house != null and not player_house.house_id.is_empty() \
		and player_house.house_id == noble.house_id


func _surrender_block_reason(noble: NobleData) -> String:
	if _context == null or noble == null:
		return ""
	var player_kingdom := _context.get_player_kingdom()
	var target_kingdom := _target_kingdom(noble)
	if player_kingdom != null and target_kingdom != null \
			and player_kingdom.kingdom_id == target_kingdom.kingdom_id:
		return _dialogue(
			"same_kingdom_surrender_blocked", "你与对方同属一个王国，无法要求投降。"
		)
	return ""


func _is_enemy_kingdom(noble: NobleData) -> bool:
	if _context == null or noble == null:
		return false
	var player_kingdom := _context.get_player_kingdom()
	var target_kingdom := _target_kingdom(noble)
	if player_kingdom == null or target_kingdom == null:
		return false
	if player_kingdom.kingdom_id == target_kingdom.kingdom_id:
		return false
	return _context.kingdom_manager.are_at_war(
		player_kingdom.kingdom_id, target_kingdom.kingdom_id
	)


func _target_kingdom(noble: NobleData) -> KingdomData:
	if _context == null or noble == null or noble.house_id.is_empty():
		return null
	return _context.kingdom_manager.get_kingdom_for_house(noble.house_id)


# ---------------------------------------------------------------------------
# 基础辅助
# ---------------------------------------------------------------------------


func _reset() -> void:
	_kind = Kind.NONE
	_state = State.INACTIVE
	_opponent_party_id = ""
	_opponent_noble_id = ""
	_speaker_name = ""
	_leader_unit_id = ""
	_text = ""
	_status = ""
	_choices = []
	_continue_hint = ""
	_after_continue = ""
	_close_action = ""
	_battle_requested = false
	_closed = true


func _setup_speaker(party: PartyData, noble: NobleData = null) -> void:
	_opponent_party_id = party.party_id
	_leader_unit_id = party.leader_unit_id
	if noble != null:
		_speaker_name = noble.display_name
	else:
		var leader := _context.party_manager.get_leader_unit(party.party_id) \
			if _context != null else null
		_speaker_name = leader.display_name \
			if leader != null and not leader.display_name.strip_edges().is_empty() \
			else party.party_name
	if _speaker_name.strip_edges().is_empty():
		_speaker_name = "未知人物"


## 当前对话对象与玩家的个人关系；只对贵族领主提供，家族关系不参与。
func _personal_relation_snapshot() -> Dictionary:
	if _kind != Kind.LORD or _context == null \
			or _context.relationship_manager == null:
		return {}
	var noble := _get_noble(_opponent_noble_id)
	if noble == null:
		return {}
	var value: int = _context.relationship_manager.get_relationship(noble.lord_id)
	return {
		"value": value,
		"tier": RelationshipManagerScript.tier_key(value),
		"text": "与玩家的关系：%s%d（%s）" % [
			"+" if value >= 0 else "",
			value,
			RelationshipManagerScript.tier_text(value),
		],
	}


func _meta_text(party: PartyData) -> String:
	if party == null:
		return ""
	if _kind == Kind.LORD:
		var house_name: String = "独立"
		if _context != null and not _opponent_noble_id.is_empty():
			var noble := _get_noble(_opponent_noble_id)
			if noble != null:
				var house := _context.house_manager.get_house(noble.house_id) \
					if _context.house_manager != null else null
				if house != null:
					house_name = house.house_name
		return "家族：%s    兵力：%d" % [house_name, party.member_unit_ids.size()]
	var faction_name: String = party.faction_id
	if _context != null and _context.faction_manager != null:
		faction_name = _context.faction_manager.get_display_name(party.faction_id)
	return "阵营：%s    兵力：%d" % [faction_name, party.member_unit_ids.size()]


func _party_display_name(party: PartyData) -> String:
	if party == null:
		return ""
	var leader := _context.party_manager.get_leader_unit(party.party_id) \
		if _context != null else null
	if leader != null and not leader.display_name.strip_edges().is_empty():
		return leader.display_name
	return party.party_name


func _player_name() -> String:
	if _context == null:
		return "你"
	var name: String = _context.get_player_name()
	if name.strip_edges().is_empty() or name == "未知人物":
		return "你"
	return name


func _get_party(party_id: String) -> PartyData:
	if _context == null or party_id.is_empty():
		return null
	return _context.party_manager.get_party(party_id)


func _get_noble(noble_id: String) -> NobleData:
	if _context == null or noble_id.is_empty():
		return null
	return _context.noble_manager.get_noble(noble_id)


func _noble_of_party(party: PartyData) -> NobleData:
	if _context == null or party == null:
		return null
	var noble := _context.noble_manager.get_noble(party.leader_noble_id) \
		if not party.leader_noble_id.is_empty() else null
	if noble != null and noble.alive:
		return noble
	return null


func _is_bandit_party(party: PartyData) -> bool:
	if party == null:
		return false
	return party.party_kind == PartyData.PartyKind.BANDIT \
		or party.faction_id == FactionManager.BANDIT_FACTION_ID


func _is_deserter_party(party: PartyData) -> bool:
	if party == null:
		return false
	return party.party_kind == PartyData.PartyKind.DESERTER \
		or party.faction_id == FactionManager.DESERTER_FACTION_ID


func _is_lord_party(party: PartyData) -> bool:
	return _noble_of_party(party) != null


func _dialogue(key: String, fallback: String) -> String:
	return _config.get_dialogue_text(key, fallback)


func _format(template: String, values: Dictionary) -> String:
	if template.is_empty():
		return template
	return template.format(values)


func _choice(choice_id: String, text: String, disabled: bool = false) -> Dictionary:
	return {
		"id": choice_id,
		"text": text,
		"disabled": disabled,
	}


func _find_choice(choice_id: String) -> Dictionary:
	for choice: Dictionary in _choices:
		if str(choice.get("id", "")) == choice_id:
			return choice
	return {}
