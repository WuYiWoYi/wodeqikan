class_name UnitDetailPanel
extends VBoxContainer
## 部队面板右侧的士兵详情。
##
## 只读取 UnitManager 中的最终属性缓存与静态配置；不计算属性、不修改数据。
## 顶部展示身份与经验，随后是战斗属性、坐骑与士兵履历。
## 主动操作仅保留“卸下坐骑”：统一经 UnitManager 返还同一匹马实例，
## 不在 UI 内改写装备或库存。

signal unit_changed

const UnitVisualScript = preload("res://Scripts/Systems/Combat/unit_visual.gd")

## 移除“美术预览”标题后，在不增加预览区域高度与面板总高度的前提下，
## 用满原有 180×200 视口：放大缩放比例并下移脚底锚点。
const PREVIEW_VIEWPORT_SIZE := Vector2i(180, 200)
const PREVIEW_SCALE: float = 2.8
const PREVIEW_FEET_POSITION := Vector2(90.0, 194.0)

var _context: WorldContext = null
var _preview_viewport: SubViewport = null
var _preview_visual: UnitVisual = null
## 当前展示的士兵 ID；坐骑操作只作用于该单位。
var _selected_unit_id: String = ""

var _prisoner_notice_label: Label = null
var _history_section: VBoxContainer = null
var _name_label: Label = null
var _class_label: Label = null
var _wage_label: Label = null
## 战斗经验称号与经验进度；与兵种等级分开显示。
var _combat_exp_label: Label = null

var _hp_label: Label = null
var _attack_label: Label = null
var _attack_interval_label: Label = null
var _move_speed_label: Label = null
var _attack_range_label: Label = null

## 坐骑区：只展示当前状态并提供装备/卸下入口，不承担装备/属性计算。
var _mount_section: VBoxContainer = null
var _mount_state_label: Label = null
var _mount_option: OptionButton = null
var _equip_mount_button: Button = null
var _unequip_mount_button: Button = null
var _mount_status_label: Label = null

var _history_label: Label = null


func setup(context: WorldContext) -> void:
	_context = context
	add_theme_constant_override("separation", 6)
	_build()
	clear()


## 展示指定士兵；单位不存在时显示空状态。
func show_unit(unit_id: String) -> void:
	if _context == null:
		clear()
		return
	var unit := _context.unit_manager.get_unit(unit_id)
	if unit == null:
		clear()
		return

	var same_unit: bool = _selected_unit_id == unit_id
	_selected_unit_id = unit_id
	var config := _context.unit_manager.get_unit_config(unit.config_id)
	var prisoner: bool = unit.is_prisoner()

	_prisoner_notice_label.visible = prisoner
	_prisoner_notice_label.text = "俘虏：仅可查看。"
	_name_label.text = unit.display_name if not unit.display_name.is_empty() else "未命名士兵"
	_class_label.text = _class_line(config)
	_wage_label.text = "每日工资：%d" % maxi(0, unit.wage)
	_combat_exp_label.text = _combat_exp_line(unit, config)

	_hp_label.text = "生命值：%d / %d" % [unit.current_hp, unit.max_hp]
	_attack_label.text = "攻击力：%d" % unit.attack
	_attack_interval_label.text = "攻击间隔：%.2f 秒" % unit.attack_interval
	_move_speed_label.text = "移动速度：%.1f" % unit.move_speed
	_attack_range_label.text = "攻击距离：%.1f" % unit.attack_range

	_refresh_mount(unit, prisoner, same_unit)
	_refresh_history(unit)
	_refresh_preview(unit)


func clear() -> void:
	if _name_label == null:
		return
	_selected_unit_id = ""
	_mount_status_label.text = ""
	_mount_section.visible = false
	if _mount_option != null:
		_mount_option.clear()
		_mount_option.add_item("背包中没有马匹")
		_mount_option.set_item_disabled(0, true)
		_mount_option.select(0)
	if _equip_mount_button != null:
		_equip_mount_button.disabled = true
	if _unequip_mount_button != null:
		_unequip_mount_button.disabled = true
	_prisoner_notice_label.visible = false
	_prisoner_notice_label.text = ""
	_name_label.text = "未选择士兵"
	_class_label.text = ""
	_wage_label.text = ""
	_combat_exp_label.text = ""
	_hp_label.text = ""
	_attack_label.text = ""
	_attack_interval_label.text = ""
	_move_speed_label.text = ""
	_attack_range_label.text = ""
	_history_section.visible = false
	_history_label.text = ""
	_clear_preview()


func _build() -> void:
	_name_label = _make_label("", 18)
	_name_label.name = "DetailUnitName"
	add_child(_name_label)

	_build_preview()

	# 兵种名称 + 兵种等级；战斗经验等级在下一行单独显示。
	_class_label = _make_label("", 14)
	_class_label.name = "DetailUnitClass"
	add_child(_class_label)

	_prisoner_notice_label = _make_label("", 14)
	_prisoner_notice_label.name = "DetailPrisonerNotice"
	_prisoner_notice_label.visible = false
	_prisoner_notice_label.modulate = Color(0.62, 0.78, 0.95)
	add_child(_prisoner_notice_label)

	_combat_exp_label = _make_label("", 14)
	_combat_exp_label.name = "DetailCombatExperience"
	add_child(_combat_exp_label)

	_wage_label = _make_label("", 14)
	_wage_label.name = "DetailWage"
	add_child(_wage_label)

	add_child(HSeparator.new())
	add_child(_make_label("战斗属性", 16))

	_hp_label = _make_label("", 14)
	_hp_label.name = "DetailHp"
	add_child(_hp_label)

	_attack_label = _make_label("", 14)
	_attack_label.name = "DetailAttack"
	add_child(_attack_label)

	_attack_interval_label = _make_label("", 14)
	_attack_interval_label.name = "DetailAttackInterval"
	add_child(_attack_interval_label)

	_move_speed_label = _make_label("", 14)
	_move_speed_label.name = "DetailMoveSpeed"
	add_child(_move_speed_label)

	_attack_range_label = _make_label("", 14)
	_attack_range_label.name = "DetailAttackRange"
	add_child(_attack_range_label)

	# 坐骑区：只负责展示与发起装备/卸下意图，马匹写入由 UnitManager 结算。
	_mount_section = VBoxContainer.new()
	_mount_section.name = "DetailMountSection"
	_mount_section.add_theme_constant_override("separation", 6)
	add_child(_mount_section)
	_mount_section.add_child(HSeparator.new())
	_mount_section.add_child(_make_label("坐骑管理", 16))

	_mount_state_label = _make_label("", 14)
	_mount_state_label.name = "DetailMountState"
	_mount_section.add_child(_mount_state_label)

	_mount_option = OptionButton.new()
	_mount_option.name = "DetailMountOption"
	_mount_option.custom_minimum_size = Vector2(0.0, 32.0)
	_mount_option.focus_mode = Control.FOCUS_NONE
	_mount_section.add_child(_mount_option)

	var mount_buttons := HBoxContainer.new()
	mount_buttons.add_theme_constant_override("separation", 8)
	_mount_section.add_child(mount_buttons)

	_equip_mount_button = Button.new()
	_equip_mount_button.name = "DetailEquipMountButton"
	_equip_mount_button.text = "装备坐骑"
	_equip_mount_button.focus_mode = Control.FOCUS_NONE
	_equip_mount_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_equip_mount_button.pressed.connect(_on_equip_mount_pressed)
	mount_buttons.add_child(_equip_mount_button)

	_unequip_mount_button = Button.new()
	_unequip_mount_button.name = "DetailUnequipMountButton"
	_unequip_mount_button.text = "卸下坐骑"
	_unequip_mount_button.focus_mode = Control.FOCUS_NONE
	_unequip_mount_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_unequip_mount_button.pressed.connect(_on_unequip_mount_pressed)
	mount_buttons.add_child(_unequip_mount_button)

	_mount_status_label = _make_label("", 12)
	_mount_status_label.name = "DetailMountStatus"
	_mount_status_label.modulate = Color(1.0, 0.86, 0.55)
	_mount_section.add_child(_mount_status_label)

	# 履历：独立分区，只展示已持久化的真实征召/战斗统计。
	# 缺失字段省略，整段无记录时显示“暂无记录”，不伪造历史。
	_history_section = VBoxContainer.new()
	_history_section.name = "DetailHistorySection"
	_history_section.add_theme_constant_override("separation", 6)
	add_child(_history_section)
	_history_section.add_child(HSeparator.new())

	var history_title := _make_label("士兵履历", 16)
	history_title.name = "DetailHistoryTitle"
	_history_section.add_child(history_title)

	_history_label = _make_label("", 13)
	_history_label.name = "DetailHistory"
	_history_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_history_label.modulate = Color(0.86, 0.84, 0.78)
	_history_section.add_child(_history_label)


## 复用战斗表现层的 UnitVisual，但放进独立 SubViewport，不创建真实单位。
## 不显示“美术预览”标题：释放出的空间用于放大图片，预览区域高度保持不变。
func _build_preview() -> void:
	var preview_panel := PanelContainer.new()
	preview_panel.name = "DetailPreviewPanel"
	preview_panel.custom_minimum_size = Vector2(200.0, 220.0)
	preview_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(preview_panel)

	var container := SubViewportContainer.new()
	container.name = "DetailPreviewViewportContainer"
	container.custom_minimum_size = Vector2(
		float(PREVIEW_VIEWPORT_SIZE.x), float(PREVIEW_VIEWPORT_SIZE.y)
	)
	container.stretch = true
	preview_panel.add_child(container)

	_preview_viewport = SubViewport.new()
	_preview_viewport.name = "DetailPreviewViewport"
	_preview_viewport.size = PREVIEW_VIEWPORT_SIZE
	_preview_viewport.transparent_bg = true
	_preview_viewport.handle_input_locally = false
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	container.add_child(_preview_viewport)

	var preview_root := Node2D.new()
	preview_root.name = "PreviewRoot"
	_preview_viewport.add_child(preview_root)

	_preview_visual = UnitVisualScript.new()
	_preview_visual.name = "PreviewUnitVisual"
	_preview_visual.position = PREVIEW_FEET_POSITION
	_preview_visual.scale = Vector2(PREVIEW_SCALE, PREVIEW_SCALE)
	preview_root.add_child(_preview_visual)


func _refresh_preview(unit: UnitData) -> void:
	if _preview_visual == null:
		return
	_preview_visual.setup(unit, _visual_equipment_configs(unit))
	_preview_visual.set_facing(-1.0)
	# 切换预览对象时从干净的待机相位开始，避免沿用上一名士兵的状态。
	_preview_visual.reset_locomotion()


func _visual_equipment_configs(unit: UnitData) -> Dictionary:
	var configs: Dictionary = {}
	if unit == null or _context == null:
		return configs
	for slot_key_value: Variant in unit.equipment.keys():
		var slot_key: String = str(slot_key_value)
		var equipment_id: String = str(unit.equipment.get(slot_key_value, ""))
		var equipment := _context.unit_manager.get_equipment_config(equipment_id)
		if equipment != null:
			configs[slot_key] = equipment
	return configs


## 复用战斗表现层的待机动画；面板不可见时不推进动画。
func _process(delta: float) -> void:
	if _preview_visual == null or _preview_visual.unit_data == null:
		return
	if not is_visible_in_tree():
		return
	_preview_visual.update_locomotion(delta, false)


func _clear_preview() -> void:
	if _preview_visual != null:
		_preview_visual.setup(null)


## 背包中的马匹从 PlayerProfile 读取；装备/卸下统一经过 UnitManager，
## 保证“背包 + 装备”总数守恒，不会重复或丢失。
## 俘虏与雇佣兵不可操作；普通士兵按当前状态启用装备或卸下入口。
func _refresh_mount(
	unit: UnitData, prisoner: bool, keep_status: bool = false
) -> void:
	if _mount_section == null:
		return
	_mount_section.visible = true
	if not keep_status:
		_mount_status_label.text = ""
	_mount_state_label.text = _mounted_state_text(unit)
	_mount_option.clear()
	_equip_mount_button.disabled = true
	_unequip_mount_button.disabled = true

	if prisoner:
		_mount_option.add_item("俘虏不可操作")
		_mount_option.set_item_disabled(0, true)
		_mount_option.select(0)
		_equip_mount_button.tooltip_text = "俘虏仅可查看"
		_unequip_mount_button.tooltip_text = "俘虏仅可查看"
		return
	if not unit.can_manage_equipment():
		_mount_option.add_item("雇佣兵坐骑由契约锁定")
		_mount_option.set_item_disabled(0, true)
		_mount_option.select(0)
		_equip_mount_button.tooltip_text = "雇佣兵坐骑由契约锁定"
		_unequip_mount_button.tooltip_text = "雇佣兵坐骑由契约锁定"
		return

	# 每匹马都是独立实例：按具体个体列出外观，而不是按装备 ID 合并。
	var instances: Array[MountInstanceData] = \
		_context.player_profile.get_all_mount_instances()
	instances.sort_custom(func(a: MountInstanceData, b: MountInstanceData) -> bool:
		if a.equipment_id == b.equipment_id:
			return a.instance_id < b.instance_id
		return a.equipment_id < b.equipment_id
	)
	if instances.is_empty():
		_mount_option.add_item("背包中没有马匹")
		_mount_option.set_item_disabled(0, true)
		_mount_option.select(0)
	else:
		for instance: MountInstanceData in instances:
			if instance == null:
				continue
			var equipment := _context.unit_manager.get_equipment_config(
				instance.equipment_id
			)
			var display_name: String = (
				equipment.display_name if equipment != null else instance.equipment_id
			)
			var index: int = _mount_option.item_count
			_mount_option.add_item(
				"%s · %s" % [display_name, instance.appearance_text()]
			)
			_mount_option.set_item_metadata(index, instance.instance_id)
		if _mount_option.item_count > 0:
			_mount_option.select(0)

	_equip_mount_button.disabled = instances.is_empty() or unit.is_mounted
	_unequip_mount_button.disabled = not unit.is_mounted
	_equip_mount_button.tooltip_text = (
		"" if not _equip_mount_button.disabled else "当前没有可装备的马匹"
	)
	_unequip_mount_button.tooltip_text = (
		"" if not _unequip_mount_button.disabled else "当前没有坐骑"
	)


func _get_selected_mount_instance_id() -> String:
	if _mount_option == null or _mount_option.selected < 0:
		return ""
	var metadata: Variant = _mount_option.get_item_metadata(_mount_option.selected)
	return str(metadata) if metadata is String else ""


## 从背包取一匹具体马装备给当前士兵；同一实例只能归属一个持有者。
func _on_equip_mount_pressed() -> void:
	if _selected_unit_id.is_empty() or _context == null:
		return
	var instance_id: String = _get_selected_mount_instance_id()
	if instance_id.is_empty():
		_mount_status_label.text = "背包中没有可装备的马匹"
		return
	if _context.unit_manager.equip_mount_instance(
		_selected_unit_id, instance_id, _context.player_profile
	):
		unit_changed.emit()
		show_unit(_selected_unit_id)
		if _mount_status_label != null:
			_mount_status_label.text = "已装备坐骑"
	else:
		_mount_status_label.text = "无法装备：库存不足或单位状态不允许"


func _mounted_state_text(unit: UnitData) -> String:
	if not unit.is_mounted:
		return "状态：步行"
	var mount_id: String = str(unit.equipment.get("MOUNT", ""))
	var mount := _context.unit_manager.get_equipment_config(mount_id)
	if mount == null:
		return "状态：骑乘"
	return "状态：骑乘（%s）" % mount.display_name


func _on_unequip_mount_pressed() -> void:
	if _selected_unit_id.is_empty() or _context == null:
		return
	# 同一匹马以实例 ID 原样返还玩家背包；失败时不改动任何数据。
	if _context.unit_manager.unequip_mount(
		_selected_unit_id, _context.player_profile
	):
		unit_changed.emit()
		show_unit(_selected_unit_id)
		if _mount_status_label != null:
			_mount_status_label.text = "已卸下坐骑，马匹已返回背包"
	else:
		if _mount_status_label != null:
			_mount_status_label.text = "无法卸下：该单位当前没有坐骑"


## 兵种名称 + 兵种等级（UnitConfig.tier），例如“军士（二级）”。
func _class_line(config: UnitConfig) -> String:
	if config == null:
		return "兵种：未知"
	return "%s（%s）" % [
		config.display_name, UnitConfig.tier_rank_name(config.tier)
	]


## 战斗经验称号 + 当前等级内的经验进度，例如“老兵（EXP：100/300）”。
## 经验门槛完全沿用 UnitConfig / CombatExperience，不在此另设规则。
func _combat_exp_line(unit: UnitData, config: UnitConfig) -> String:
	var tier_name: String = CombatExperience.tier_name_for_level(unit.level)
	if config == null:
		return tier_name
	var required: int = config.exp_to_next_level(unit.level)
	if required <= 0:
		return "%s（EXP：已满级）" % tier_name
	return "%s（EXP：%d/%d）" % [tier_name, maxi(0, unit.exp), required]


## 履历只使用已持久化的征召信息与真实战斗统计；缺失字段省略，
## 全部缺失时显示“暂无记录”，不根据名称、当前所在地或猜测补写。
func _refresh_history(unit: UnitData) -> void:
	_history_label.text = _build_history_text(unit)
	_history_section.visible = true


func _build_history_text(unit: UnitData) -> String:
	var display_name: String = (
		unit.display_name if not unit.display_name.is_empty() else "无名士兵"
	)
	var time_text: String = _join_time_text(unit)
	var place_text: String = _recruit_place_text(unit)
	var source_label: String = _recruit_source_label(unit.recruit_source)
	var source_verb: String = _recruit_source_verb(unit.recruit_source)

	var origin_parts: Array[String] = []
	if not time_text.is_empty():
		origin_parts.append("于%s" % time_text)
	if not place_text.is_empty():
		origin_parts.append("在%s" % place_text)
	var origin_line: String = ""
	if not origin_parts.is_empty() or not source_verb.is_empty():
		var verb: String = source_verb
		if verb.is_empty():
			verb = "加入部队"
		origin_line = display_name + "".join(origin_parts) + verb

	var lines: Array[String] = []
	if not origin_line.is_empty():
		lines.append(origin_line + ("，" if not source_label.is_empty() else "。"))
	if not source_label.is_empty():
		lines.append("来源：%s。" % source_label)

	var stats: Array[String] = []
	if unit.joined_at_game_time > 0.0:
		stats.append("已经跟随你%d天" % _days_followed(unit))
	if unit.battles_participated > 0:
		stats.append("参与战斗%d场" % unit.battles_participated)
	if unit.kills > 0:
		stats.append("击杀敌方士兵%d人" % unit.kills)

	if lines.is_empty() and stats.is_empty():
		return "暂无记录。"

	var text: String = "\n".join(lines)
	if not stats.is_empty():
		if not text.is_empty():
			text += "\n\n"
		text += "，\n".join(stats) + "。"
	return text


func _join_time_text(unit: UnitData) -> String:
	if unit.joined_at_game_time <= 0.0:
		return ""
	var parts := TimeManager.get_date_parts(unit.joined_at_game_time)
	return "%d年%d月%d日%s" % [
		int(parts.get("year", 0)),
		int(parts.get("month", 0)),
		int(parts.get("day", 0)),
		TimeManager.get_time_period(unit.joined_at_game_time),
	]


## 地点只通过稳定 ID 查询，不把内部 ID 直接暴露给玩家。
func _recruit_place_text(unit: UnitData) -> String:
	if unit.recruit_settlement_id.is_empty() or _context == null:
		return ""
	var settlement := _context.settlement_manager.get_settlement(
		unit.recruit_settlement_id
	)
	return settlement.display_name if settlement != null else ""


## 只映射已经存在的招募来源；未知来源不显示来源信息。
func _recruit_source_label(source: String) -> String:
	if source == "fief_recruitment":
		return "采邑士兵"
	if source == "adventurer_recruitment":
		return "冒险者"
	if source == UnitData.MERCENARY_RECRUIT_SOURCE:
		return "雇佣兵"
	if source == "castle_garrison":
		return "驻军士兵"
	return ""


func _recruit_source_verb(source: String) -> String:
	if source == "fief_recruitment":
		return "被征召"
	if source == "adventurer_recruitment":
		return "被招募"
	if source == UnitData.MERCENARY_RECRUIT_SOURCE:
		return "被雇佣"
	if source == "castle_garrison":
		return "被征召"
	return ""


## 跟随天数按世界日期差计算；加入当天为 0 天，不按小时四舍五入。
func _days_followed(unit: UnitData) -> int:
	if unit.joined_at_game_time <= 0.0:
		return 0
	var joined_days: int = int(
		TimeManager.get_date_parts(unit.joined_at_game_time).get("total_days", 0)
	)
	var current_days: int = int(TimeManager.get_date_parts().get("total_days", 0))
	return maxi(0, current_days - joined_days)


func _make_label(label_text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = label_text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(font_size))
	return label
