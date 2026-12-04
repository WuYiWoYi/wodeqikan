extends ColorRect
## 大地图昼夜遮罩：只用一层半透明暗色表现白天/黄昏/夜晚。
##
## 唯一输入是 TimeManager 的世界累计游戏秒数，不自行累计、不使用现实时间：
## - 06:00–08:00 黎明：夜晚遮罩平滑淡出；
## - 08:00–17:00 白天：完全透明，保留地图原色；
## - 17:00–19:00 黄昏：遮罩平滑加深；
## - 19:00–次日 06:00 夜晚：保持固定暗度。
##
## 世界暂停时没有时间信号，遮罩自然停住；倍速与读档由同一世界时间换算。
## 本层只做视觉表现，不参与地图点击、观察或任何规则结算。

## 夜晚使用的暗色；白天完全透明，不改变地图原始颜色。
const NIGHT_TINT: Color = Color(0.035, 0.055, 0.13)
## 夜晚最大不透明度：明显变暗，但仍能识别地形、道路与标记。
const NIGHT_MAX_ALPHA: float = 0.42
const DAWN_START_HOUR: float = 6.0
const DAY_START_HOUR: float = 8.0
const DUSK_START_HOUR: float = 17.0
const NIGHT_START_HOUR: float = 19.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(NIGHT_TINT, 0.0)


func _ready() -> void:
	# 顶层 Control 锚定视口；窗口尺寸变化时自动铺满整个可视区域。
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## 按世界累计秒数更新遮罩透明度；不修改任何世界时间数据。
func set_world_seconds(total_seconds: float) -> void:
	set_night_alpha(compute_night_alpha(total_seconds))


func set_night_alpha(alpha: float) -> void:
	var clamped: float = clampf(alpha, 0.0, 1.0)
	if is_equal_approx(color.a, clamped):
		return
	color = Color(NIGHT_TINT.r, NIGHT_TINT.g, NIGHT_TINT.b, clamped)


func get_night_alpha() -> float:
	return color.a


## 世界累计秒数 → 当天小时（0–24，含小数）。1 游戏小时 = 2 世界秒。
static func get_hour_of_day(total_seconds: float) -> float:
	var day_seconds: float = (
		float(TimeManager.HOURS_PER_DAY) * TimeManager.REAL_SECONDS_PER_GAME_HOUR
	)
	if day_seconds <= 0.0:
		return 0.0
	var day_fraction: float = fposmod(total_seconds, day_seconds) / day_seconds
	return day_fraction * float(TimeManager.HOURS_PER_DAY)


## 昼夜遮罩透明度曲线：白天 0，夜晚 NIGHT_MAX_ALPHA，两个过渡段用
## smoothstep 保证首尾导数为 0，不出现突然切换。
static func compute_night_alpha(total_seconds: float) -> float:
	var hour: float = get_hour_of_day(total_seconds)
	if hour >= DAWN_START_HOUR and hour < DAY_START_HOUR:
		var dawn_t: float = smoothstep(DAWN_START_HOUR, DAY_START_HOUR, hour)
		return lerpf(NIGHT_MAX_ALPHA, 0.0, dawn_t)
	if hour >= DAY_START_HOUR and hour < DUSK_START_HOUR:
		return 0.0
	if hour >= DUSK_START_HOUR and hour < NIGHT_START_HOUR:
		var dusk_t: float = smoothstep(DUSK_START_HOUR, NIGHT_START_HOUR, hour)
		return lerpf(0.0, NIGHT_MAX_ALPHA, dusk_t)
	return NIGHT_MAX_ALPHA
