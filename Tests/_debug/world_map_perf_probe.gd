extends Node
## 大地图 WASD 摄像机性能探针（非验收测试，默认不进入测试集）。
##
## 目的：在相同地图、相同摄像机平移路径下，测量不同部队规模时
## 大地图每帧更新链路的主线程耗时，并输出各更新函数的 P95/最大值。
##
## 运行：
##   Godot_v4.6.1-stable_win64_console.exe --headless --path . \
##     res://Tests/_debug/world_map_perf_probe.tscn -- 20,50,100,200
##
## 说明：
## - headless 使用占位渲染器，只测脚本/主线程开销；GPU 绘制开销需非 headless 运行。
## - 世界时间暂停，避免世界模拟干扰测量。
## - 摄像机沿同一方向连续平移，模拟 WASD 持续移动。

const MAP_SCENE_PATH: String = "res://Scenes/WorldMap/world_map.tscn"
const FRAME_DELTA: float = 1.0 / 60.0
const SAMPLE_FRAMES: int = 120

var _failed: bool = false


func _ready() -> void:
	await _run()
	_cleanup()
	get_tree().quit(1 if _failed else 0)


func _run() -> void:
	# 非 headless：关闭垂直同步，测量真实帧时间（含渲染）；headless 无渲染。
	var headless: bool = DisplayServer.get_name() == "headless"
	if not headless:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	TimeManager.start_session()
	TimeManager.clear_pauses()
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)

	var scales: Array[int] = _parse_scales()
	var context := WorldContext.new()
	context.name = "WorldMapPerfContext"
	add_child(context)
	if not WorldInitializer.create_new_world(context):
		push_error("[perf] 创建世界失败")
		_failed = true
		return
	GameManager.world_context = context
	GameManager.player_party_id = context.player_party_id
	var player := context.get_player_party()
	if player == null:
		push_error("[perf] 缺少玩家部队")
		_failed = true
		return

	var packed := load(MAP_SCENE_PATH) as PackedScene
	var map := packed.instantiate()
	add_child(map)
	await get_tree().process_frame
	await get_tree().process_frame
	map.call("set_battle_mouse_hover_for_test", false)

	print("=== 大地图摄像机性能探针（%s）===" % (
		"headless，仅主线程脚本" if headless else "实时渲染，含绘制开销"
	))
	print("规模\t现有部队\t总帧均/ms\t总帧P95/ms\t总帧最大@帧号\t_process均/ms\t_processP95/ms")

	var spawned: int = 0
	for target_count: int in scales:
		while _party_count(context) < target_count:
			_spawn_party(context, player, spawned)
			spawned += 1
		# 重建表现节点，使新部队拥有图标；随后重新计算一次可见性。
		map.call("_build_world_entities")
		map.call("_update_stationed_parties")
		await _warmup(map)

		var frame_times: Array[float] = []
		var process_times: Array[float] = []
		# 引擎正常帧循环：包含子节点 _process、Y 排序与占位渲染。
		for _i: int in range(SAMPLE_FRAMES):
			map.call("pan_camera", Vector2(1.0, 0.0), FRAME_DELTA)
			var start: int = Time.get_ticks_usec()
			await get_tree().process_frame
			frame_times.append(float(Time.get_ticks_usec() - start) / 1000.0)

		# 关闭地图自动处理，手动计时 `_process` 本身。
		map.set_process(false)
		for _i: int in range(SAMPLE_FRAMES):
			map.call("pan_camera", Vector2(1.0, 0.0), FRAME_DELTA)
			var start: int = Time.get_ticks_usec()
			map.call("_process", FRAME_DELTA)
			process_times.append(float(Time.get_ticks_usec() - start) / 1000.0)
		map.set_process(true)

		var max_frame: float = -1.0
		var max_index: int = -1
		for index: int in range(frame_times.size()):
			if frame_times[index] > max_frame:
				max_frame = frame_times[index]
				max_index = index
		frame_times.sort()
		process_times.sort()
		print("%d\t%d\t%.3f\t%.3f\t%.3f@%d\t%.3f\t%.3f" % [
			target_count,
			_party_count(context),
			_average(frame_times),
			_percentile(frame_times, 0.95),
			max_frame,
			max_index,
			_average(process_times),
			_percentile(process_times, 0.95),
		])

	# 单函数分解：在最大规模下逐个调用，定位耗时入口。
	_report_function_breakdown(map, _party_count(context))
	_report_update_stationed_micro(context)


## 逐个更新入口计时；部分函数依赖上下文，调用顺序与 `_process` 保持一致。
func _report_function_breakdown(map: Node, party_count: int) -> void:
	print("=== 单函数耗时（部队 %d，每项 %d 帧）===" % [party_count, SAMPLE_FRAMES])
	var functions: Array[String] = [
		"_update_settlement_name_tags",
		"_update_stationed_parties",
		"_refresh_settlement_stationed_if_needed",
		"_update_top_info",
		"_update_battle_display",
		"_update_party_visibility",
		"_update_hover_outline",
		"_update_party_hover",
		"_check_party_interaction",
	]
	for function_name: String in functions:
		var samples: Array[float] = []
		for _i: int in range(SAMPLE_FRAMES):
			map.call("pan_camera", Vector2(1.0, 0.0), FRAME_DELTA)
			var start: int = Time.get_ticks_usec()
			if function_name == "_update_party_visibility":
				map.call(function_name, FRAME_DELTA)
			else:
				map.call(function_name)
			samples.append(float(Time.get_ticks_usec() - start) / 1000.0)
		samples.sort()
		print("%-44s 均 %.3f  P95 %.3f  最大 %.3f ms" % [
			function_name,
			_average(samples),
			_percentile(samples, 0.95),
			samples[samples.size() - 1],
		])


## 把 `_update_stationed_parties` 拆成“取数组、排序、逐部队判定、逐地点更新”。
func _report_update_stationed_micro(context: WorldContext) -> void:
	print("=== _update_stationed_parties 内部拆分 ===")
	var samples: Array[Array] = [[], [], [], []]
	for _i: int in range(SAMPLE_FRAMES):
		var start: int = Time.get_ticks_usec()
		var parties: Array[PartyData] = context.party_manager.get_all_parties()
		samples[0].append(float(Time.get_ticks_usec() - start) / 1000.0)
		var sorted := parties.duplicate()
		start = Time.get_ticks_usec()
		sorted.sort_custom(
			func(a: PartyData, b: PartyData) -> bool:
				return a.party_id < b.party_id
		)
		samples[1].append(float(Time.get_ticks_usec() - start) / 1000.0)
		start = Time.get_ticks_usec()
		for party: PartyData in parties:
			context.world_map_manager.get_party_settlement_id(party)
		samples[2].append(float(Time.get_ticks_usec() - start) / 1000.0)
		start = Time.get_ticks_usec()
		for party: PartyData in parties:
			if party.movement_state == PartyData.MovementState.MOVING:
				continue
			context.world_map_manager.get_party_settlement_id(party)
		samples[3].append(float(Time.get_ticks_usec() - start) / 1000.0)
	var labels: Array[String] = [
		"get_all_parties() 分配",
		"全量 sort_custom(按 party_id)",
		"全部部队 get_party_settlement_id",
		"仅非移动部队 get_party_settlement_id",
	]
	for index: int in range(labels.size()):
		var values: Array[float] = []
		for sample: Variant in samples[index]:
			values.append(float(sample))
		values.sort()
		print("%-40s 均 %.3f  P95 %.3f  最大 %.3f ms" % [
			labels[index],
			_average(values),
			_percentile(values, 0.95),
			values[values.size() - 1],
		])


func _warmup(map: Node) -> void:
	# 重建表现节点后的前几十帧包含资源/管线准备，不属于摄像机平移稳态；
	# 先跑足够帧再开始采样，避免把初始化尖峰计入优化结论。
	for _i: int in range(40):
		map.call("pan_camera", Vector2(0.3, 0.2), FRAME_DELTA)
		map.call("_process", FRAME_DELTA)
		await get_tree().process_frame


func _spawn_party(context: WorldContext, player: PartyData, index: int) -> void:
	# 围绕玩家分布，保证大量部队进入观测范围，覆盖图标/悬浮/淡入路径。
	var angle: float = float(index) * 2.399963
	var radius: float = 120.0 + float(index % 40) * 22.0
	var position: Vector2 = player.world_position + Vector2(
		cos(angle), sin(angle)
	) * radius
	var party := context.party_manager.create_party(
		player.faction_id,
		position,
		"性能部队%d" % index,
		PartyData.PartyKind.GENERIC
	)
	if party != null:
		party.movement_speed = 150.0
		party.sight_range = 300.0


func _party_count(context: WorldContext) -> int:
	return context.party_manager.get_all_parties().size()


func _parse_scales() -> Array[int]:
	var scales: Array[int] = [20, 50, 100, 200]
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split(",")
		if parts.size() <= 1:
			continue
		var parsed: Array[int] = []
		for part: String in parts:
			var value: int = int(part.strip_edges())
			if value > 0:
				parsed.append(value)
		if not parsed.is_empty():
			scales = parsed
	return scales


func _average(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total: float = 0.0
	for value: float in values:
		total += value
	return total / float(values.size())


func _percentile(values: Array[float], percentile: float) -> float:
	if values.is_empty():
		return 0.0
	var index: int = clampi(
		int(ceil(float(values.size()) * percentile)) - 1,
		0,
		values.size() - 1
	)
	return values[index]


func _cleanup() -> void:
	GameManager.world_context = null
	GameManager.player_party_id = ""
