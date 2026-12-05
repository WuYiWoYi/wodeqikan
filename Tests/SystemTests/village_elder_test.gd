extends Node
## 村庄头人数据测试：唯一稳定 ID、独立个人关系、存档往返与旧档补齐。
## 运行：
##   Godot_v4.6.1-stable_win64.exe --headless --path . \
##     res://Tests/SystemTests/village_elder_test.tscn

const CultureCatalogScript = preload("res://Scripts/Config/culture_catalog.gd")

var _failed: bool = false


func _ready() -> void:
	_run()
	if _failed:
		push_error("[elder] 测试失败")
		get_tree().quit(1)
	else:
		print("[elder] 全部通过")
		get_tree().quit(0)


func _run() -> void:
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_NORMAL)

	var context := WorldContext.new()
	context.name = "VillageElderTestContext"
	add_child(context)
	_check(WorldInitializer.create_new_world(context), "初始化世界")
	if not context.is_valid_world():
		return

	var villages: Array[SettlementData] = []
	for settlement: SettlementData in context.settlement_manager.get_all_settlements():
		if settlement != null \
				and settlement.settlement_type == SettlementData.SettlementType.VILLAGE:
			villages.append(settlement)
	_check(villages.size() >= 2, "世界包含至少两个村庄")
	if villages.size() < 2:
		return

	var elders: Array[VillageElderData] = context.settlement_manager.get_all_village_elders()
	_check(elders.size() == villages.size(), "每个村庄都有一个头人数据")
	if elders.size() != villages.size():
		return

	var seen_ids: Dictionary = {}
	for elder: VillageElderData in elders:
		_check(not elder.elder_id.is_empty(), "头人拥有稳定 ID")
		_check(not seen_ids.has(elder.elder_id), "头人 ID 不重复")
		seen_ids[elder.elder_id] = true
		var village := context.settlement_manager.get_settlement(elder.village_id)
		_check(village != null, "头人关联真实村庄")
		if village != null:
			var name_ok: bool = false
			if village.culture_id.is_empty():
				# 空文化地点不借用其他文化姓名池，保持村庄占位名。
				name_ok = elder.display_name == "%s头人" % village.display_name
			else:
				name_ok = elder.culture_id == village.culture_id \
					and CultureCatalogScript.shared().get_name_pool(
						village.culture_id
					).has(elder.display_name)
			_check(
				name_ok,
				"头人姓名来自所属村庄文化姓名池（空文化保持占位名）"
			)
			_check(
				context.settlement_manager.get_village_elder_for_village(
					village.settlement_id
				) == elder,
				"按村庄查询返回同一头人对象"
			)
		_check(
			context.settlement_manager.get_village_elder(elder.elder_id) == elder,
			"按稳定 ID 查询返回同一头人对象"
		)

	var ids_before: Dictionary = {}
	for elder: VillageElderData in elders:
		ids_before[elder.village_id] = elder.elder_id
	context.settlement_manager.ensure_village_elders(context.id_generator)
	var ids_after: Dictionary = {}
	for elder: VillageElderData in context.settlement_manager.get_all_village_elders():
		ids_after[elder.village_id] = elder.elder_id
	_check(ids_before == ids_after, "重复补齐不会重建或复制头人")

	var noble_id: String = _first_noble_id(context)
	_check(not noble_id.is_empty(), "世界包含用于关系隔离测试的贵族")
	if not noble_id.is_empty():
		_check(
			context.relationship_manager.set_relationship(noble_id, 23),
			"设置玩家与贵族的个人关系"
		)

	var first: VillageElderData = elders[0]
	var second: VillageElderData = elders[1]
	_check(
		context.relationship_manager.get_village_elder_relationship(first.elder_id) == 0,
		"头人个人关系默认 0"
	)
	_check(
		context.relationship_manager.get_village_elder_relationship(second.elder_id) == 0,
		"另一头人个人关系同样默认 0"
	)
	_check(
		context.relationship_manager.set_village_elder_relationship(first.elder_id, 37),
		"写入第一个头人的个人关系"
	)
	_check(
		context.relationship_manager.set_village_elder_relationship(second.elder_id, -55),
		"写入第二个头人的个人关系"
	)
	_check(
		context.relationship_manager.get_village_elder_relationship(first.elder_id) == 37,
		"第一个头人关系独立保存"
	)
	_check(
		context.relationship_manager.get_village_elder_relationship(second.elder_id) == -55,
		"第二个头人关系独立保存"
	)
	_check(
		context.relationship_manager.get_person_relationship(first.elder_id) == 37,
		"统一人物关系入口读取头人个人关系"
	)
	if not noble_id.is_empty():
		_check(
			context.relationship_manager.get_relationship(noble_id) == 23,
			"修改头人关系不影响贵族个人关系"
		)
	_check(
		context.relationship_manager.set_village_elder_relationship(first.elder_id, 250),
		"头人关系写入成功"
	)
	_check(
		context.relationship_manager.get_village_elder_relationship(first.elder_id) == 100,
		"头人关系上限钳制为 +100"
	)
	_check(
		context.relationship_manager.set_village_elder_relationship(first.elder_id, -250),
		"头人关系负值写入成功"
	)
	_check(
		context.relationship_manager.get_village_elder_relationship(first.elder_id) == -100,
		"头人关系下限钳制为 -100"
	)
	context.relationship_manager.set_village_elder_relationship(first.elder_id, 37)

	var first_id: String = first.elder_id
	var second_id: String = second.elder_id
	var first_village_id: String = first.village_id
	var second_village_id: String = second.village_id
	var first_name: String = first.display_name
	var second_name: String = second.display_name

	# 存档往返：ID、名称、归属与个人关系都必须保持不变。
	var save := context.to_save_data()
	var restored := WorldContext.new()
	restored.name = "VillageElderRestoredContext"
	add_child(restored)
	_check(restored.load_from_save_data(save), "读取包含头人的存档")
	if restored.is_valid_world():
		var restored_first := restored.settlement_manager.get_village_elder(first_id)
		var restored_second := restored.settlement_manager.get_village_elder(second_id)
		_check(restored_first != null, "读档恢复第一个头人")
		_check(restored_second != null, "读档恢复第二个头人")
		if restored_first != null:
			_check(restored_first.display_name == first_name, "读档恢复头人名称")
			_check(restored_first.village_id == first_village_id, "读档恢复头人所属村庄")
			_check(
				restored.relationship_manager.get_village_elder_relationship(first_id) == 37,
				"读档恢复第一个头人的个人关系"
			)
		if restored_second != null:
			_check(restored_second.display_name == second_name, "读档恢复第二个头人名称")
			_check(restored_second.village_id == second_village_id, "读档恢复第二个头人所属村庄")
			_check(
				restored.relationship_manager.get_village_elder_relationship(second_id) == -55,
				"读档恢复第二个头人的个人关系"
			)
		if not noble_id.is_empty():
			_check(
				restored.relationship_manager.get_relationship(noble_id) == 23,
				"读档恢复贵族个人关系且不被头人关系覆盖"
			)
	restored.queue_free()

	# 旧档兼容：地点没有 village_elder、计数器也没有 ELDER。
	var legacy_payload: Dictionary = save.to_dict()
	legacy_payload["schema_version"] = 14
	var legacy_settlements: Dictionary = legacy_payload.get("settlements", {})
	for settlement_id_value: Variant in legacy_settlements:
		var settlement_payload := legacy_settlements[settlement_id_value] as Dictionary
		if settlement_payload != null:
			settlement_payload.erase("village_elder")
	var legacy_counters: Dictionary = legacy_payload.get("id_counters", {})
	legacy_counters.erase(IdGenerator.ELDER)
	var legacy := SaveData.from_dict(legacy_payload)
	_check(legacy != null, "旧档 JSON 可读取")
	if legacy == null:
		return
	_check(
		legacy.schema_version == SaveData.CURRENT_SCHEMA_VERSION,
		"旧档读取后迁移到当前 Schema"
	)

	var upgraded := WorldContext.new()
	upgraded.name = "VillageElderLegacyContext"
	add_child(upgraded)
	var old_family_id: String = str(
		(legacy_settlements.get(first_village_id, {}) as Dictionary).get("family_id", "")
	)
	_check(upgraded.load_from_save_data(legacy), "旧档缺失头人时仍可读档")
	if upgraded.is_valid_world():
		var upgraded_elders := upgraded.settlement_manager.get_all_village_elders()
		_check(upgraded_elders.size() == villages.size(), "旧档为每个村庄补齐头人")
		var upgraded_ids: Dictionary = {}
		for elder: VillageElderData in upgraded_elders:
			_check(not elder.elder_id.is_empty(), "旧档补齐的头人拥有 ID")
			_check(not upgraded_ids.has(elder.elder_id), "旧档补齐的头人 ID 不重复")
			upgraded_ids[elder.elder_id] = true
			_check(not elder.village_id.is_empty(), "旧档补齐的头人关联村庄")
		if not noble_id.is_empty():
			_check(
				upgraded.relationship_manager.get_relationship(noble_id) == 23,
				"旧档补齐头人不重置已有贵族个人关系"
			)
		var upgraded_village := upgraded.settlement_manager.get_settlement(
			first_village_id
		)
		_check(
			upgraded_village != null and upgraded_village.family_id == old_family_id,
			"旧档补齐头人不改变地点家族归属"
		)
		var upgraded_save := upgraded.to_save_data()
		var persisted := upgraded_save.settlements.get(first_village_id, {}) as Dictionary
		var persisted_elder: Variant = persisted.get("village_elder", {})
		_check(
			persisted_elder is Dictionary
				and not (persisted_elder as Dictionary).is_empty(),
			"补齐后的头人可再次写入存档"
		)
	upgraded.queue_free()
	context.queue_free()


func _first_noble_id(context: WorldContext) -> String:
	for noble: NobleData in context.noble_manager.get_all_nobles():
		if noble != null and noble.alive and not noble.is_player_lord:
			return noble.lord_id
	return ""


func _check(condition: bool, message: String) -> void:
	if condition:
		print("[elder] OK: %s" % message)
	else:
		_failed = true
		push_error("[elder] FAIL: %s" % message)
