class_name EncounterTextConfig
extends Resource
## 大地图遭遇对话文本配置。
##
## 键结构：reason_texts[reason_key][party_kind_key]。
## reason_key 来自 EncounterManager.reason_key()，部队类型键来自 PartyData.get_kind_key()。
## UI 只读取本配置，不在脚本里写死任何遭遇对白。

## 最终回退文本；任何键缺失时使用。
@export var fallback_text: String = "对方部队拦住了你的去路。"

## 通用大地图部队交互对白与选项文本。
## 模板占位符：{player} 玩家姓名；{location}/{captor}/{direction}/{x}/{y} 查询结果。
@export var dialogue_texts: Dictionary = {
	"continue_hint": "按任意键继续",
	"bandit_player_open": "我们只是路过的普通人，请不要攻击我们……",
	"bandit_player_accuse": "你觉得能够骗得了我",
	"bandit_player_accuse_reply": "那好吧，那就打一架。",
	"bandit_player_release": "那好吧，你们走你们的路",
	"bandit_player_release_reply": "谢谢你。",
	"bandit_pursuit_open": "把钱都交出来！",
	"bandit_pursuit_refuse": "你休想",
	"bandit_pursuit_refuse_reply": "你是不见棺材不落泪！",
	"deserter_player_open": "我们只是不想再为领主送命，请放我们一条生路。",
	"deserter_player_accuse": "你们已经背弃军旗，还想蒙混过去？",
	"deserter_player_accuse_reply": "那就只好动手了。",
	"deserter_player_release": "走吧，我不拦你们。",
	"deserter_player_release_reply": "多谢，我们不会忘记。",
	"deserter_pursuit_open": "把补给交出来，我们只要一条活路！",
	"deserter_pursuit_refuse": "想都别想。",
	"deserter_pursuit_refuse_reply": "那就拼命吧！",
	"lord_ask_location": "我想知道某人的位置……",
	"lord_demand_surrender": "给你一个投降的机会，否则就去死。",
	"lord_demand_surrender_enemy": "我们真正交战，你是投降还是去死？",
	"lord_goodbye": "没什么，再见。",
	"lord_location_back": "没什么",
	"lord_location_question": "你想找谁？",
	"lord_location_refuse": "我不想告诉你。",
	"lord_location_unknown": "我也不知道。",
	"lord_location_nearby": "他在{location}附近。",
	"lord_location_captured": "他目前被{captor}俘虏了。",
	"lord_location_captor_unknown": "他目前被俘虏了，但押送者不明。",
	"lord_location_direction": "他行踪不定，我只知道大概在你的{direction}方向。",
	"lord_surrender_confirm": "你认真的吗？",
	"lord_surrender_confirm_battle": "我话不说第二遍，开战！",
	"lord_surrender_confirm_cancel": "没什么，你听错了",
	"lord_surrender_battle_reply": "那就来吧。",
	"lord_surrender_hostile_reply": "我们会死战到底！",
	"lord_pursuit_last_stand": "我们会死战到底。",
	"same_kingdom_surrender_blocked": "你与对方同属一个王国，无法要求投降。",
}

## 村民队伍遭遇对白；{village} 为村民所属村庄名称。
@export var villager_greeting: String = "大人，我们是 {village} 的村民"
## 村民所属村庄当前归玩家家族所有时使用。
@export var villager_subject_greeting: String = "大人，我们是 {village} 的村民，是你的子民"

## 玩家主动接触领主时的问候；只按个人关系度选择，不受王国关系影响。
@export var lord_greetings: Dictionary = {
	"SEVERE_HOSTILE": "{player}，怎么是你，真晦气。",
	"UNFRIENDLY": "停下，别再靠近了，你要干什么？",
	"NEUTRAL": "是{player}啊，有什么事情吗？",
	"FRIENDLY": "哦，{player}，见到你很高兴。",
	"VERY_FRIENDLY": "{player}，我的朋友，有事吗？",
}

## 玩家选择结束对话时的领主回应。
@export var lord_farewells: Dictionary = {
	"SEVERE_HOSTILE": "快滚吧。",
	"UNFRIENDLY": "……",
	"NEUTRAL": "好的。",
	"FRIENDLY": "再见。",
	"VERY_FRIENDLY": "祝你一路顺风。",
}

## 敌对 AI 领主主动追上玩家时的开场；关系度只决定语气。
@export var lord_pursuit_openings: Dictionary = {
	"SEVERE_HOSTILE": "{player}，让我逮到了吧，你可以去死了。",
	"UNFRIENDLY": "{player}，你这个家伙，受死吧。",
	"NEUTRAL": "{player}，我们正在交战，你投降吧。",
	"FRIENDLY": "{player}，好久不见，你最好还是投降吧，避免伤了和气。",
	"VERY_FRIENDLY": "{player}，我的朋友，你知道的，我们双方正在交战，我不得不和你开战。",
}

## 敌对追击中玩家选择死战后的领主回应。
@export var lord_last_stand_replies: Dictionary = {
	"SEVERE_HOSTILE": "去死吧。",
	"UNFRIENDLY": "展开部队……",
	"NEUTRAL": "接招吧！",
	"FRIENDLY": "那好吧。",
	"VERY_FRIENDLY": "失礼了。",
}

@export var reason_texts: Dictionary = {
	"PASSIVE_ENCOUNTER": {
		"PLAYER": "你的部队在路边停了下来。",
		"FAMILY": "家族的巡逻队与你擦肩而过。",
		"MERCHANT": "商队与你偶然相遇，领头人向你点头致意。",
		"BANDIT": "几名强盗在路边打量着你的队伍。",
		"DESERTER": "一伙逃兵在路边警惕地看着你的队伍。",
		"GUARD": "治安巡逻队从远处经过，警惕地看了你一眼。",
		"GENERIC": "双方在大路上偶然相遇。",
	},
	"PLAYER_INITIATED": {
		"PLAYER": "你的部队停了下来。",
		"FAMILY": "家族的骑士勒住马，询问你为何靠近。",
		"MERCHANT": "商队放慢脚步，领头人客气地与你打招呼。",
		"BANDIT": "强盗们停下脚步，手按在武器上盯着你。",
		"DESERTER": "逃兵们停下脚步，手按在武器上盯着你。",
		"GUARD": "巡逻队拦住你，要求说明来意。",
		"GENERIC": "双方在路边停了下来，气氛有些微妙。",
	},
	"ENEMY_PURSUIT": {
		"PLAYER": "敌军追上了你！",
		"FAMILY": "家族的骑兵追上了你，将你团团围住。",
		"MERCHANT": "商队护卫追上了你，要求你立刻停下。",
		"BANDIT": "前面的家伙，留下你的财物！",
		"DESERTER": "前面的家伙，留下补给，否则别怪我们不客气！",
		"GUARD": "巡逻队追上了你，喝令你放下武器。",
		"GENERIC": "敌军追上了你，拦住了你的去路！",
	},
	"OTHER": {
		"PLAYER": "你的部队停了下来。",
		"FAMILY": "家族的骑士拦住了你。",
		"MERCHANT": "商队停了下来。",
		"BANDIT": "强盗拦住了你的去路。",
		"DESERTER": "逃兵拦住了你的去路。",
		"GUARD": "巡逻队拦住了你。",
		"GENERIC": "对方部队拦住了你的去路。",
	},
}


func get_text(reason_key: String, kind_key: String) -> String:
	var by_reason: Variant = reason_texts.get(reason_key)
	if by_reason is Dictionary:
		var texts: Dictionary = by_reason
		var value: Variant = texts.get(kind_key)
		if value is String and not (value as String).is_empty():
			return value
		value = texts.get("GENERIC")
		if value is String and not (value as String).is_empty():
			return value
	return fallback_text


## 按固定键读取交互对白；缺失时返回安全的兜底文本。
func get_dialogue_text(key: String, fallback: String = "") -> String:
	var value: Variant = dialogue_texts.get(key)
	if value is String and not (value as String).is_empty():
		return value
	return fallback


## 村民对白：只按村庄当前是否属于玩家家族选择两种固定文案。
func get_villager_greeting(village_name: String, is_player_subject: bool) -> String:
	var template: String = (
		villager_subject_greeting if is_player_subject else villager_greeting
	)
	return template.format({"village": village_name})


## 按关系分级键读取领主对白；缺失时返回空字符串，由调用方决定兜底。
func get_tier_text(table: Dictionary, tier_key: String) -> String:
	var value: Variant = table.get(tier_key)
	if value is String:
		return value
	value = table.get("NEUTRAL")
	return value if value is String else ""


static func create_default() -> EncounterTextConfig:
	return EncounterTextConfig.new()
