extends Node2D
## 大地图场景控制器。
##
## 只读取 WorldContext 的权威数据并生成表现节点；
## 移动、时间、存档操作全部通过管理器/GameManager 接口完成。

const TextureRegion = preload("res://Scripts/Core/World/texture_region_utils.gd")
const MoveTargetGuideScript = preload("res://Scripts/Systems/WorldMap/move_target_guide.gd")
const EventCenterPanelScript = preload("res://Scripts/UI/WorldMap/event_center_panel.gd")
const FamilyPanelScript = preload("res://Scripts/UI/WorldMap/family_panel.gd")
const KingdomPanelScript = preload("res://Scripts/UI/WorldMap/kingdom_panel.gd")
const EventFeedScript = preload("res://Scripts/UI/WorldMap/event_feed.gd")
const CameraZoomIndicatorScript = preload(
	"res://Scripts/UI/WorldMap/camera_zoom_indicator.gd"
)
const EventDetailDialogScript = preload("res://Scripts/UI/WorldMap/event_detail_dialog.gd")
const DayNightClockScript = preload("res://Scripts/UI/WorldMap/day_night_clock.gd")
const DayNightOverlayScript = preload("res://Scripts/UI/WorldMap/day_night_overlay.gd")
const GarrisonManagementPanelScript = preload(
	"res://Scripts/UI/WorldMap/garrison_management_panel.gd"
)
const EncounterPortraitScript = preload(
	"res://Scripts/UI/WorldMap/encounter_portrait.gd"
)
const MapOverlayRegistryScript = preload("res://Scripts/UI/WorldMap/map_overlay_registry.gd")
const MapUiKitScript = preload("res://Scripts/UI/WorldMap/map_ui_kit.gd")
const WorldMapSavePanelScript = preload(
	"res://Scripts/UI/WorldMap/world_map_save_panel.gd"
)
const WorldMapEncyclopediaScript = preload(
	"res://Scripts/UI/WorldMap/world_map_encyclopedia.gd"
)
const EncounterDialoguePanelScript = preload(
	"res://Scripts/UI/WorldMap/encounter_dialogue_panel.gd"
)
const DialoguePanelScript = preload(
	"res://Scripts/UI/Dialogue/dialogue_panel.gd"
)
const EncounterDialogueControllerScript = preload(
	"res://Scripts/Systems/Dialogue/encounter_dialogue_controller.gd"
)
const WorldMapDebugPanelScript = preload(
	"res://Scripts/UI/WorldMap/world_map_debug_panel.gd"
)
const WorldMapSettingsPanelScript = preload(
	"res://Scripts/UI/WorldMap/world_map_settings_panel.gd"
)
const VisionRadiusIndicatorScript = preload(
	"res://Scripts/Systems/WorldMap/vision_radius_indicator.gd"
)
const CultureCatalogScript = preload("res://Scripts/Config/culture_catalog.gd")
## 保存并退出且没有既有存档时使用的槽位名。
const DEFAULT_QUICK_SAVE_SLOT: String = "quicksave"

const PARTY_INTERACTION_RADIUS: float = 40.0
const PARTY_INTERACTION_EXIT_RADIUS: float = 64.0
## 点击部队图标的判定半径（世界像素）。
const PARTY_CLICK_RADIUS: float = 26.0
## 点击地点的判定半径（世界像素）；点击只设置前往目标，不代表已经抵达。
const SETTLEMENT_CLICK_RADIUS: float = 45.0
## 玩家部队到达地点、允许打开面板的交互半径（世界像素）。
const SETTLEMENT_INTERACTION_RADIUS: float = 40.0
## 鼠标悬浮部队图标的判定半径；略大于点击半径便于触发。
const PARTY_HOVER_RADIUS: float = 30.0
## 观测半径缺失或非法时使用的 UI 兜底值；正常配置位置为
## Data/WorldMap/world_map_definition.tres 的 observation_radius。
## 与资源配置保持一致：玩家基础视野已扩大为原来的 2 倍。
const PARTY_OBSERVATION_RADIUS_FALLBACK: float = 600.0
## 部队图标淡入/淡出时长（秒）。使用 UI 表现时间，不推进世界时间。
const PARTY_VISIBILITY_FADE_SECONDS: float = 0.28
const HOVER_PANEL_WIDTH: float = 320.0
const HOVER_PANEL_LINE_HEIGHT: float = 22.0
## 建筑信息面板驻扎部队：单格缩小后配合加宽面板，一行可容纳 4 支部队。
## 士兵角色贴图仍按外框约 2 倍尺寸绘制并裁剪，整体上移 34px；
## 旗帜贴图随外框缩小并保持居中、不位移。
const STATIONED_PANEL_SIZE := Vector2(80.0, 80.0)
const STATIONED_SOLDIER_ICON_SIZE := Vector2(152.0, 152.0)
## 在原先上移 60px、下移 30px 的基础上再上移 4px，净上移 34px。
const STATIONED_SOLDIER_ICON_OFFSET := Vector2(0.0, -34.0)
const STATIONED_BANNER_ICON_SIZE := Vector2(72.0, 72.0)
## 左上角驻军/村民身份标识：按 PNG 非透明主体缩放，避免透明留白造成偏移。
const STATIONED_BADGE_SIZE := Vector2(24.0, 24.0)
const STATIONED_BADGE_MARGIN := Vector2(3.0, 3.0)
## 驻扎部队条目横向间距；与 80px 单格一起保证 4 格（338px）可放入内容区。
const STATIONED_ENTRY_SEPARATION: int = 6
## 建筑信息面板宽度：内容区约 360px，4 格一行后第 5 格自动换行。
const SETTLEMENT_PANEL_SIZE := Vector2(400.0, 500.0)
## 地点面板距离视口顶部的最小边距。
const SETTLEMENT_PANEL_TOP_MARGIN: float = 56.0
const STATIONED_TOOLTIP_WIDTH: float = 320.0
## 建筑信息面板人口/繁荣度图标：按 PNG 非透明区域缩放到该方形尺寸，
## 避免画布透明留白导致图标主体视觉偏小。
const SETTLEMENT_STAT_ICON_SIZE: float = 28.0
## 人口/繁荣度独立悬浮提示宽度；风格与左上角顶部信息提示一致。
const SETTLEMENT_STAT_TOOLTIP_WIDTH: float = 300.0
## 户数/繁荣度/存粮悬浮统一使用同一条分割线，区分来源明细与最终净变化。
const SETTLEMENT_STAT_DIVIDER: String = "————————————————"
## 所有支持 ALT 详细信息的 Tooltip 共用同一行底部操作提示。
const ALT_HINT_TEXT: String = "按住 ALT 查看详细信息"
const ALT_HINT_FONT_SIZE: int = 12
const ALT_HINT_HEIGHT: float = 18.0
const BATTLE_SUMMARY_WIDTH: float = 360.0
## 每个战斗侧一列；出现第三侧时面板横向扩展。
const BATTLE_SUMMARY_COLUMN_WIDTH: float = 168.0
const BATTLE_SUMMARY_COLUMN_GAP: int = 14
## 鼠标与战斗标记中心的悬浮判定半径（世界像素）；与标记视觉半径解耦。
const BATTLE_MARKER_HOVER_RADIUS: float = 34.0
const BATTLE_SUMMARY_SEPARATOR: String = "────────────"
const CAMERA_FOLLOW_SPEED: float = 8.0
const CAMERA_PAN_SPEED: float = 650.0
## 缩放上下限同时约束滚轮缩放与右侧指示条，二者不得各自维护范围。
## 缩放范围 0.35–1.4，默认 1.2；最大放大较原上限明显降低，
## 同时保留少量滚轮放大余量，避免建筑/部队被过度放大。
const CAMERA_ZOOM_MIN: float = 0.35
const CAMERA_ZOOM_MAX: float = 1.4
## 1920×1080 下保持与旧 1152×648 接近的大地图视野/图标比例。
const CAMERA_DEFAULT_ZOOM: float = 1.2
## 圆形部队标记样式集中配置。
const PARTY_MARKER_STYLE_PATH: String = "res://Data/WorldMap/party_marker_style.tres"
## 遭遇对话文本配置；缺失时使用脚本默认文本，不把对白写死在 UI 中。
const ENCOUNTER_TEXT_CONFIG_PATH: String = "res://Data/Encounters/encounter_text_config.tres"
## 村民部队统一旗帜；移动图标与地点驻留旗帜共用，不再读取所属村庄家族旗帜。
const VILLAGER_BANNER_PATH: String = \
	"res://art/正式人物美术/村民相关美术/村民通用旗帜.png"
## 地点面板驻扎条目左上角身份标识；普通停留部队两种都不显示。
const STATIONED_GARRISON_BADGE_PATH: String = \
	"res://art/我的骑砍临时美术/正式美术_其他/UI美术/UI_驻军标识.png"
const STATIONED_VILLAGER_BADGE_PATH: String = \
	"res://art/我的骑砍临时美术/正式美术_其他/UI美术/UI_村民标识.png"
## 底部 NPC 对话面板尺寸与边距（1920×1080 设计分辨率）。
const NPC_DIALOGUE_PANEL_WIDTH: float = 960.0
const NPC_DIALOGUE_PANEL_HEIGHT: float = 290.0
## 普通部队/村民对话：按钮竖向排列并带内层分组边框，需要更高面板容纳内容。
const PARTY_DIALOGUE_PANEL_HEIGHT: float = 350.0
const NPC_DIALOGUE_BOTTOM_MARGIN: float = 48.0
const NPC_DIALOGUE_PORTRAIT_SIZE := Vector2(180.0, 220.0)
## 大地图部队对话领队头像与小地图 NPC 对话一致的半身像上移量。
## 只移动画框内角色，不改变头像控件尺寸或对话框布局。
const PARTY_PORTRAIT_CONTENT_OFFSET_Y: float = -100.0
## 固定屏幕地点名称与圆形标记顶部之间的屏幕间距（像素）。
const SETTLEMENT_NAME_GAP_ABOVE_MARKER: float = 10.0
## 停留部队旗帜条与建筑美术之间的屏幕间距。
const STATIONED_BAR_GAP: float = 8.0

## 地图单击/双击判定窗口与位置容差；双击只下达一次移动指令并直接切 2 倍速。
const MAP_CLICK_DOUBLE_WINDOW: float = 0.28
const MAP_CLICK_DOUBLE_DISTANCE: float = 18.0

## 顶栏金币/移速/部队人数使用同一套图标 + 数值表现。
const TOP_INFO_ICON_GOLD_PATH: String = \
	"res://art/我的骑砍临时美术/正式美术_其他/UI美术/UI_金币.png"
const TOP_INFO_ICON_SPEED_PATH: String = \
	"res://art/我的骑砍临时美术/正式美术_其他/UI美术/UI_移速.png"
const TOP_INFO_ICON_TROOP_PATH: String = \
	"res://art/我的骑砍临时美术/正式美术_其他/UI美术/UI_人数.png"
## 左上角玩家信息面板沿用现有声望/生命值美术，不另造图标。
const TOP_INFO_ICON_PRESTIGE_PATH: String = \
	"res://art/我的骑砍临时美术/正式美术_其他/UI美术/UI_声望.png"
const TOP_INFO_ICON_HP_PATH: String = \
	"res://art/我的骑砍临时美术/正式美术_其他/UI美术/UI_玩家角色生命值.png"
## 视野范围状态项图标；用户提供资源，缺失时退回占位空贴图。
const TOP_INFO_ICON_VISION_PATH: String = \
	"res://art/我的骑砍临时美术/正式美术_其他/UI美术/UI_视野.png"
## 宽屏保持 40×40；窄屏压缩为 30×30。
const TOP_INFO_ICON_SIZE := Vector2(40.0, 40.0)
const TOP_INFO_ICON_SIZE_COMPACT := Vector2(30.0, 30.0)
const TOP_INFO_FONT_SIZE: int = 15
const TOP_INFO_FONT_SIZE_COMPACT: int = 12
const TOP_INFO_ICON_TEXT_GAP: int = 4
const TOP_INFO_ICON_TEXT_GAP_COMPACT: int = 2
const TOP_INFO_ENTRY_SEPARATION: int = 8
const TOP_INFO_ENTRY_SEPARATION_COMPACT: int = 4
## 状态区为两行四列；列数固定，保证两行状态项逐列对齐。
const TOP_INFO_COLUMNS: int = 4
const TOP_INFO_ROW_SEPARATION: int = 4
const TOP_INFO_ROW_SEPARATION_COMPACT: int = 2
## 低于该宽度改用 30×30 紧凑图标与更小字号。
const TOP_INFO_WIDE_MIN_WIDTH: float = 1700.0
## 左上角动态数值变化提示：增加绿色、减少红色，0.5 秒后恢复默认颜色。
## 只改变发生变化的单个数值文本颜色，不触发整行或面板动画。
const VALUE_FLASH_DURATION_MS: int = 500
const VALUE_FLASH_INCREASE_COLOR := Color(0.45, 0.92, 0.5)
const VALUE_FLASH_DECREASE_COLOR := Color(0.96, 0.38, 0.38)
## 左上角两行状态面板紧贴屏幕顶部，只保留必要安全边距；
## 面板与顶栏左侧重叠，但中央世界时间与右侧入口不受影响。
const TOP_INFO_PANEL_OFFSET := Vector2(12.0, 6.0)
## 中上方时间控制按钮：世界时间/昼夜窗口正下方、暂停提示上方。
## 按钮增高时同步上移顶部，保持整组垂直中心不变。
const TIME_CONTROLS_TOP: float = 52.0
const TIME_CONTROLS_HEIGHT: float = 34.0
const PAUSE_TIP_TOP: float = 90.0
const PAUSE_TIP_HEIGHT: float = 30.0
## 顶栏正中的昼夜窗口边长；取顶栏内容高度（48 - 上下 6 边距）以保持正方形。
const TOP_BAR_CLOCK_SIZE: float = 36.0
## 昼夜窗口与世界时间文本之间的间距。
const TOP_BAR_CLOCK_TEXT_GAP: float = 6.0
## 昼夜遮罩独立 CanvasLayer：位于世界美术/标记之上、大地图 UI 之下，
## 因此只压暗地图，不影响名称、旗帜条与任何交互面板。
const DAY_NIGHT_CANVAS_LAYER: int = 1
## 原有大地图 UI 提升到遮罩之上的层，相对顺序与原默认层一致。
const UI_CANVAS_LAYER: int = 2

## 大地图镜头模式：默认平滑跟随玩家；按 WASD 后自由移动，直到玩家重新下达移动/跟随指令。
enum CameraMode {
	FOLLOW_PLAYER,
	FREE_CAMERA,
}

@onready var map_background: MapBackground = $MapBackground
@onready var world_entities: Node2D = $WorldEntities
@onready var camera: Camera2D = $Camera2D

var _context: WorldContext = null
var _player_party: PartyData = null
var _player_icon: PartyIcon = null
## 移动目标点标记与动态虚线；只表现 PartyData.target_position，不参与移动结算。
var _move_target_guide: MoveTargetGuideScript = null
var _camera_mode: CameraMode = CameraMode.FOLLOW_PLAYER
var _last_player_position := Vector2.ZERO
var _settlement_latch_id: String = ""
## 玩家主动点击、正在前往的地点；仅大地图运行时状态，不进入存档。
var _pending_settlement_interaction_id: String = ""
## 地图左键双击判定：第一次点击先等待窗口结束，再按单击执行。
var _pending_map_click_timer: float = -1.0
var _pending_map_click_position: Vector2 = Vector2.ZERO

var _ui_root: Control = null
## 覆盖层可见性与暂停登记；面板显隐仍由各自控制。
var _overlays = MapOverlayRegistryScript.new()
var _world_time_label: Label = null
## 顶栏正中的昼夜窗口；位置只由 TimeManager 的世界累计时间换算。
var _day_night_clock = null
## 大地图昼夜暗色遮罩；只读取世界时间，鼠标事件全部穿透。
var _day_night_overlay: ColorRect = null
## 昼夜窗口右侧的时间段文本（清晨/深夜等），只读 TimeManager。
var _day_night_period_label: Label = null
## 世界时间为 0（基础暂停或任意 UI 暂停）时显示的琥珀色提示。
var _pause_tip_label: Label = null
var _money_label: Label = null
var _party_speed_label: Label = null
## 左上角两行状态面板及其四列网格；所有状态项共用同一套图标/字号规则。
var _top_info_panel: PanelContainer = null
var _top_info_grid: GridContainer = null
## 顶栏部队人数；与底部部队对话面板的 `_party_troop_label` 相互独立。
var _top_party_troop_label: Label = null
## 视野范围状态项；数据来自 get_observation_radius()。
var _vision_label: Label = null
## 中上方时间控制按钮，与世界时间、暂停提示分离。
var _time_controls: HBoxContainer = null
var _pause_button: Button = null
var _speed_one_button: Button = null
var _speed_two_button: Button = null
var _time_buttons: Array[Button] = []

## 顶部信息栏的自定义悬浮提示；Alt 按住时展示完整构成。
var _top_info_tooltip: PanelContainer = null
var _top_info_content: VBoxContainer = null
var _top_info_hover_kind: String = ""
var _top_info_signature: String = ""

## 建筑信息面板中驻扎部队的自定义悬浮提示；Alt 按住时展示兵种构成。
var _stationed_tooltip: PanelContainer = null
var _stationed_tooltip_content: VBoxContainer = null
var _stationed_hover_entry: Dictionary = {}
var _stationed_signature: String = ""

## 主界面事件中心：只读聚合任务/待处理事项。
var _event_center_panel = null
## 家族面板：只读展示玩家家族贵族与封地，不建立独立政治数据。
var _family_panel = null

## 右侧可操作事件框与详情弹窗；只展示 EventCenter 当前有效事件。
var _event_feed = null
## 右侧竖向镜头缩放指示条；只读取 Camera2D.zoom，不拦截鼠标输入。
var _camera_zoom_indicator = null
## 屏幕上方中央的重要外交/战争/领地提示；只订阅 EventBus 事实。
var _important_event_banner = null
var _event_detail_dialog = null
## 独立出售俘虏覆盖层；复用 TavernPanel 的出售逻辑，不嵌套在城镇面板中。
var _prisoner_sale_panel = null

var _settlement_panel: PanelContainer = null
## 地点面板内部的两种内容视图：城镇信息与酒馆内容在同一窗口内切换。
## 信息视图直接占据面板内容区，面板按内容增高且不使用滚动条。
var _settlement_info_view: VBoxContainer = null
var _settlement_tavern_host: Control = null
## 地点名称上方的驻扎部队图标行；内容来自 WorldContext 只读查询。
var _settlement_stationed_box: HFlowContainer = null
var _settlement_stationed_signature: String = ""
var _settlement_name_label: Label = null
var _settlement_type_label: Label = null
var _settlement_population_label: Label = null
var _settlement_prosperity_label: Label = null
## 城镇/城堡存粮行；村庄没有存粮，整行隐藏。
var _settlement_food_row: Control = null
var _settlement_food_label: Label = null
## 人口/繁荣度/存粮使用独立悬浮提示，不在地点面板内部展开说明文本。
var _settlement_stat_tooltip: PanelContainer = null
var _settlement_stat_content: VBoxContainer = null
var _settlement_stat_hover_row: Control = null
var _settlement_stat_hover_kind: String = ""
var _settlement_stat_signature: String = ""
var _settlement_tax_label: Label = null
var _settlement_fief_label: Label = null
var _settlement_recruit_button: Button = null
var _settlement_garrison_button: Button = null
var _settlement_garrison_panel = null
var _settlement_recruit_status_label: Label = null
var _settlement_enter_button: Button = null
var _settlement_market_button: Button = null
var _settlement_tavern_button: Button = null
var _settlement_entry_pending: bool = false

var _party_panel: PanelContainer = null
var _party_name_label: Label = null
var _party_faction_label: Label = null
var _party_troop_label: Label = null
var _party_status_label: Label = null
var _party_fight_button: Button = null
var _party_latch_id: String = ""
## 当前对话的“发起战斗”实际会加入已有友军战斗，而不是主动攻击。
var _party_fight_joins_battle: bool = false
var _battle_transition_started: bool = false

## 玩家主动攻击前的二次确认；取消不产生任何战斗副作用。
var _attack_confirm_panel: PanelContainer = null
var _attack_confirm_label: Label = null
var _attack_confirm_target_id: String = ""
var _attack_confirm_in_progress: bool = false

var _party_manage_panel: PartyPanel = null

## 玩家背包（只读）与城镇交易市场；都由大地图统一管理暂停原因。
var _inventory_panel: InventoryPanel = null
var _market_panel: MarketPanel = null
## 阶段 13：城镇酒馆二级界面。
var _tavern_panel: TavernPanel = null
## 独立的雇佣兵招募界面（酒馆入口发起意图后由大地图打开）。
var _mercenary_recruit_panel: MercenaryRecruitPanel = null
## 玩家被俘状态栏与顶栏生命值；只读取 CaptivityManager 与真实 UnitData。
var _captive_panel: PanelContainer = null
var _captive_title_label: Label = null
var _captive_captor_label: Label = null
var _captive_hp_label: Label = null
var _player_hp_label: Label = null
var _player_prestige_label: Label = null
## 左上角横向信息栏：食物与草料数量只读取 SupplyManager。
var _food_label: Label = null
var _fodder_label: Label = null
## 动态数值变化提示的上一帧数值、到期时间与方向；只保存 UI 运行时状态。
## 以文本节点名称为键，避免为每个数值单独维护计时器或动画对象。
var _last_dynamic_values: Dictionary = {}
var _value_flash_until_ms: Dictionary = {}
var _value_flash_direction: Dictionary = {}

var _encounter_panel: PanelContainer = null
var _encounter_portrait: EncounterPortrait = null
var _encounter_name_label: Label = null
var _encounter_faction_label: Label = null
var _encounter_troop_label: Label = null
var _encounter_description_label: Label = null
var _encounter_status_label: Label = null
var _encounter_fight_button: Button = null
var _encounter_leave_button: Button = null
var _encounter_id: String = ""
## 本次遭遇是否允许离开；ENEMY_PURSUIT 时为 false。
var _encounter_leave_allowed: bool = true
var _encounter_text_config: EncounterTextConfig = null
## 通用部队交互对话（劫匪/家族领主）；与旧遭遇面板共用底部布局与暂停原因。
var _encounter_dialogue_panel = null
var _encounter_dialogue_controller = null
## "encounter" 表示来自 EncounterManager；"lord" 表示玩家主动接近领主。
var _encounter_dialogue_source: String = ""

## 普通部队对话（玩家主动接近）同样使用底部 NPC 对话布局。
var _party_portrait: EncounterPortrait = null
var _party_dialogue_label: Label = null

var _battle_interaction_panel: PanelContainer = null
var _battle_interaction_summary_label: Label = null
var _battle_interaction_status_label: Label = null
var _battle_join_button: Button = null
var _battle_leave_button: Button = null
var _battle_interaction_id: String = ""
var _battle_interaction_battle_id: String = ""

var _hover_panel: PanelContainer = null
var _hover_content: VBoxContainer = null
var _hover_party_id: String = ""
var _hover_signature: String = ""
## 按住左 Alt 时悬浮面板显示详细构成；默认只显示部队名称。
var _alt_detail_active: bool = false

## 同一场战斗只显示一个标记；参战部队图标暂时隐藏。
var _party_icons: Dictionary = {}
## 每支部队是否允许显示（战斗/停留/被俘等既有规则）；视野只在此基础上叠加。
var _party_base_visible: Dictionary = {}
## 每支部队当前淡入淡出透明度：{ party_id: float }。
var _party_vision_alpha: Dictionary = {}
## DEBUG 面板与运行时开关；不写入存档。
var _debug_panel = null
var _debug_full_vision: bool = false
var _debug_teleport_enabled: bool = false
## 地点图标：{ settlement_id: SettlementIcon }，供悬浮描边统一切换。
var _settlement_icons: Dictionary = {}
## 当前悬浮描边目标；同一时刻最多一个部队或一个建筑。
var _hover_outline_party_id: String = ""
var _hover_outline_settlement_id: String = ""
## 每帧递增的扫描序号；悬浮面板与描边共用同一次鼠标命中结果。
var _scan_frame_id: int = 0
var _party_find_cache_frame: int = -1
var _party_find_cache_position: Vector2 = Vector2.INF
var _party_find_cache_radius: float = -1.0
var _party_find_cache_skip_stationed: bool = false
var _party_find_cache_result: PartyData = null
var _settlement_find_cache_frame: int = -1
var _settlement_find_cache_position: Vector2 = Vector2.INF
var _settlement_find_cache_result: SettlementData = null
## 部队圆形标记样式；缺失资源时使用脚本默认值。
var _party_marker_style: PartyMarkerStyle = null
## 路径 → 纹理缓存；旗帜等静态资源不随运行变化。
var _texture_cache: Dictionary = {}
## 驻留旗帜条目缓存：{ party_id: { "signature": String, "entry": Dictionary } }。
## 家族/旗帜/名称未变化时不每帧重建纹理与颜色。
var _stationed_entry_cache: Dictionary = {}
## 固定屏幕层的地点名称标签：{ settlement_id: SettlementNameTag }。
var _settlement_name_layer: Control = null
var _settlement_name_tags: Dictionary = {}
## settlement_id → 村庄特产图标路径。特产来自静态配置，运行时不变化；
## 只在地点名称标签重建时计算一次，避免每帧做资源存在性检查。
var _specialty_icon_paths: Dictionary = {}
## 地点名称底板尺寸只需在内容/字体布局稳定后校正；
## 每帧对全部地点重新计算最小尺寸会随摄像机移动产生固定开销。
## 这里每 30 帧校正一次，其余帧只更新位置。
var _settlement_layout_tick: int = 0
## 地点下方的停留部队旗帜条：{ settlement_id: SettlementStationedBar }。
var _stationed_bars: Dictionary = {}
## 本帧停留在建筑上的部队：{ party_id: settlement_id }。用于隐藏普通圆形图标。
var _stationed_party_ids: Dictionary = {}
## 每场战斗独立的标记：{ battle_id: BattleMarker }。
var _battle_markers: Dictionary = {}
var _battle_summary_panel: PanelContainer = null
var _battle_summary_title: Label = null
var _battle_summary_content: HBoxContainer = null
var _battle_summary_text: String = ""
var _battle_summary_signature: String = ""
## 当前鼠标悬浮的战斗；只有悬浮时才显示该场战斗信息面板。
var _hovered_battle_id: String = ""
## 测试是否允许由真实鼠标位置自动触发战斗悬浮；生产环境保持 true。
var _battle_mouse_hover_enabled: bool = true

## 固定在大地图左下角的世界日志面板；与村庄共用同一组件。
var _world_log_panel: WorldLogPanel = null

## 存档覆盖层：面板显隐与槽位列表由组件负责，写盘仍走 GameManager。
var _save_panel = null
## 右上角设置弹窗；各选项通过信号交给大地图处理。
var _settings_panel = null
## 防止“保存并且退出”在一次写盘尚未返回时被重复触发。
var _save_and_quit_in_progress: bool = false
## 防止“保存并且退回主菜单”在一次写盘尚未返回时被重复触发。
var _save_and_return_to_menu_in_progress: bool = false
## 鼠标悬浮视野状态项时显示的世界坐标圆形边界。
var _vision_radius_indicator = null

## 百科覆盖层：只读取政治管理器，不复制静态数据。
var _encyclopedia_panel = null
## 王国系统覆盖层：家族 / 王国政策 / 外交。
var _kingdom_panel = null
## 顶栏王国入口；玩家没有有效王国时禁用。
var _kingdom_button: Button = null


func _ready() -> void:
	_context = GameManager.world_context
	if _context == null or not _context.is_valid_world():
		push_error("大地图场景缺少有效的 WorldContext")
		call_deferred("_return_to_main_menu")
		return

	_player_party = _context.get_player_party()
	if _player_party == null:
		push_error("大地图场景找不到玩家部队")
		call_deferred("_return_to_main_menu")
		return

	map_background.set_world_size(_context.world_size)
	# 布局定义与地形由 WorldContext 统一装载；旧存档尺寸不匹配时背景层
	# 会自动回退到旧草地绘制，地点坐标仍按存档恢复。
	map_background.set_map_definition(
		_context.world_map_definition, _context.world_terrain
	)
	_context.world_map_manager.world_bounds = Rect2(Vector2.ZERO, _context.world_size)

	# 从小场景返回时记录当前站在村口的村庄，供地点面板的进入按钮使用；
	# 地点面板不再因为玩家靠近而自动打开，只有主动点击才会显示。
	_settlement_latch_id = GameManager.pending_settlement_latch_id
	GameManager.pending_settlement_latch_id = ""

	_build_ui()
	_register_overlays()
	_build_world_entities()
	_build_move_target_guide()
	_build_vision_radius_indicator()
	_build_settlement_name_tags()
	_connect_time_signals()
	if not EventBus.battle_started.is_connected(_on_battle_started):
		EventBus.battle_started.connect(_on_battle_started)
	if not EventBus.player_encounter_requested.is_connected(_on_player_encounter_requested):
		EventBus.player_encounter_requested.connect(_on_player_encounter_requested)
	if not EventBus.player_battle_interaction_requested.is_connected(
		_on_player_battle_interaction_requested
	):
		EventBus.player_battle_interaction_requested.connect(
			_on_player_battle_interaction_requested
		)
	if not EventBus.battle_participants_updated.is_connected(
		_on_battle_participants_updated
	):
		EventBus.battle_participants_updated.connect(_on_battle_participants_updated)
	if not EventBus.fief_recruited.is_connected(_on_fief_recruited):
		EventBus.fief_recruited.connect(_on_fief_recruited)
	if not EventBus.adventurers_recruited.is_connected(_on_adventurers_recruited):
		EventBus.adventurers_recruited.connect(_on_adventurers_recruited)
	if not EventBus.npc_supply_purchased.is_connected(_on_npc_supply_purchased):
		EventBus.npc_supply_purchased.connect(_on_npc_supply_purchased)
	if not EventBus.villager_trade_completed.is_connected(
		_on_villager_trade_completed
	):
		EventBus.villager_trade_completed.connect(
			_on_villager_trade_completed
		)
	if not EventBus.faction_relations_changed.is_connected(_on_faction_relations_changed):
		EventBus.faction_relations_changed.connect(_on_faction_relations_changed)
	if not EventBus.settlement_economy_settled.is_connected(
		_on_settlement_economy_settled
	):
		EventBus.settlement_economy_settled.connect(
			_on_settlement_economy_settled
		)
	if not EventBus.party_arrived.is_connected(_on_party_arrived):
		EventBus.party_arrived.connect(_on_party_arrived)
	if not EventBus.party_follow_target_entered_settlement.is_connected(
		_on_follow_target_entered_settlement
	):
		EventBus.party_follow_target_entered_settlement.connect(
			_on_follow_target_entered_settlement
		)
	# 村庄视觉家族变化后，村民队伍的图标旗帜需要立即跟随新家族。
	if not EventBus.settlement_ownership_changed.is_connected(
		_on_settlement_ownership_changed
	):
		EventBus.settlement_ownership_changed.connect(
			_on_settlement_ownership_changed
		)

	camera.position = _player_party.world_position
	_set_camera_zoom(CAMERA_DEFAULT_ZOOM)
	_last_player_position = _player_party.world_position
	_update_time_ui()
	_rebuild_world_log()

	# 若世界 tick 在大地图加载前已产生待处理遭遇，补一次 UI 呈现。
	var pending: Dictionary = _context.encounter_manager.get_pending_player_encounter()
	if not pending.is_empty():
		call_deferred(
			"_on_player_encounter_requested",
			str(pending.get("encounter_id", "")),
			str(pending.get("attacker_party_id", "")),
			str(pending.get("target_party_id", ""))
		)
	var pending_interaction: Dictionary = (
		_context.encounter_manager.get_pending_battle_interaction()
	)
	if not pending_interaction.is_empty():
		call_deferred(
			"_on_player_battle_interaction_requested",
			str(pending_interaction.get("interaction_id", "")),
			str(pending_interaction.get("battle_id", ""))
		)


func _exit_tree() -> void:
	# 离开大地图时取消未完成的地点交互，避免返回后误弹面板。
	_pending_settlement_interaction_id = ""
	if EventBus.settlement_ownership_changed.is_connected(
		_on_settlement_ownership_changed
	):
		EventBus.settlement_ownership_changed.disconnect(
			_on_settlement_ownership_changed
		)
	# 场景异常退出时清理本次交互暂停，避免世界永久暂停。
	_overlays.release_all()
	if _context != null:
		_context.encounter_manager.clear_pending_player_encounter()
		_context.encounter_manager.clear_pending_battle_interaction()
		_context.encounter_manager.clear_battle_interaction_latch()


func _process(delta: float) -> void:
	if _player_party == null:
		return

	_scan_frame_id += 1
	_update_pending_map_click(delta)
	_update_camera(delta)
	_update_move_target_guide()
	_update_vision_radius_indicator()
	_update_settlement_name_tags()
	# 先计算停留部队，再更新战斗/图标显示，保证同一支部队不会同时出现在两处。
	_update_stationed_parties()
	_refresh_settlement_stationed_if_needed()
	_update_top_info()
	_update_kingdom_entry_state()
	_update_captive_ui()
	_update_battle_display()
	# 战斗/停留规则先决定基础可见性，视野淡入淡出最后叠加。
	_update_party_visibility(delta)
	_update_focus_state()
	_validate_battle_interaction()
	_check_pending_settlement_interaction()
	_check_party_interaction()
	_update_party_hover()
	_update_hover_outline()
	_refresh_encyclopedia_if_needed()
	_refresh_event_center_if_needed()
	_refresh_family_panel_if_needed()
	_refresh_kingdom_panel_if_needed()
	_refresh_event_feed_if_needed()
	_last_player_position = _player_party.world_position


## 集中处理左 Alt 的按住/松开，不标记事件已处理，不影响点击与快捷键。
func _input(event: InputEvent) -> void:
	# 日志展开后，点击其矩形之外的任何位置都恢复折叠；不消费事件，
	# 因此其他 UI/地图仍按原样处理本次点击。
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT \
				and _world_log_panel != null \
				and _world_log_panel.is_collapsible() \
				and _world_log_panel.is_interaction_enabled() \
				and _world_log_panel.is_expanded() \
				and not _world_log_panel.get_global_rect().has_point(
					mouse_event.position
				):
			_world_log_panel.collapse()
		return
	if not event is InputEventKey:
		return
	var key_event := event as InputEventKey
	if key_event.keycode != KEY_ALT and key_event.physical_keycode != KEY_ALT:
		return
	# 只响应左 Alt；右 Alt（含 AltGr）不切换详细模式。
	if key_event.location == KEY_LOCATION_RIGHT:
		return
	if key_event.pressed:
		if not key_event.echo:
			set_alt_detail_active(true)
	else:
		set_alt_detail_active(false)


func _unhandled_input(event: InputEvent) -> void:
	# ESC：先关闭当前打开的信息面板；没有可关闭层级时再沿用原有的
	# “设置弹窗关闭时打开、打开时关闭”行为。同一次按键只处理一个层级。
	if event is InputEventKey:
		var esc_event := event as InputEventKey
		if esc_event.pressed and not esc_event.echo \
				and esc_event.keycode == KEY_ESCAPE:
			if _handle_escape_ui():
				get_viewport().set_input_as_handled()
				return
			if _context != null and _player_party != null \
					and not _battle_transition_started \
					and not _has_open_modal(false):
				_open_settings_panel()
				get_viewport().set_input_as_handled()
				return

	if _context == null or _player_party == null \
			or _battle_transition_started or _is_input_blocked():
		return

	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo:
			match key_event.keycode:
				KEY_1:
					_set_world_speed(TimeManager.SPEED_PAUSED)
					get_viewport().set_input_as_handled()
					return
				KEY_2:
					_set_world_speed(TimeManager.SPEED_NORMAL)
					get_viewport().set_input_as_handled()
					return
				KEY_3:
					_set_world_speed(TimeManager.SPEED_DOUBLE)
					get_viewport().set_input_as_handled()
					return
				_:
					pass

	if event is InputEventMouseButton:
		# 鼠标位于大地图 UI 上时，地图不响应点击/滚轮；
		# 悬浮类交互另由各轮询入口通过 _is_pointer_over_ui() 拦截。
		if _is_pointer_over_ui():
			return
		var mouse_event := event as InputEventMouseButton
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			# 折叠日志只显示事件文本；点击文本区域展开完整面板，且不触发地图移动。
			if _world_log_panel != null \
					and _world_log_panel.is_interaction_enabled() \
					and _world_log_panel.is_collapsed() \
					and _world_log_panel.get_collapsed_interaction_rect().has_point(
						mouse_event.position
					):
				_world_log_panel.expand()
				get_viewport().set_input_as_handled()
				return
			# DEBUG 瞬移优先于普通地图点击；非法目标同样消费本次点击，
			# 避免瞬移失败后继续按普通移动处理。
			if _debug_teleport_enabled and mouse_event.ctrl_pressed:
				debug_teleport_player(get_global_mouse_position())
				get_viewport().set_input_as_handled()
				return
			_queue_map_click(get_global_mouse_position())
			get_viewport().set_input_as_handled()
			return

		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_camera_and_notify(camera.zoom.x * 1.1)
			get_viewport().set_input_as_handled()
			return

		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_camera_and_notify(camera.zoom.x / 1.1)
			get_viewport().set_input_as_handled()
			return


## 鼠标左键输入入口：第一次点击延迟到双击窗口结束后按单击执行；
## 窗口内同位置再次点击视为双击，只下达一次移动并直接切 2 倍速。
func _queue_map_click(world_position: Vector2) -> void:
	if _pending_map_click_timer > 0.0:
		if _pending_map_click_position.distance_to(world_position) \
				<= MAP_CLICK_DOUBLE_DISTANCE:
			_pending_map_click_timer = -1.0
			_execute_map_click(world_position, TimeManager.SPEED_DOUBLE)
			return
		# 第二次点击位置不同：先补发第一次单击，再开始新的判定窗口。
		var first_position := _pending_map_click_position
		_pending_map_click_timer = -1.0
		_execute_map_click(first_position, TimeManager.SPEED_NORMAL)
	_pending_map_click_position = world_position
	_pending_map_click_timer = MAP_CLICK_DOUBLE_WINDOW


func _execute_map_click(world_position: Vector2, speed: float) -> void:
	handle_left_click(world_position, speed)


## 双击窗口结束时才把第一次点击按单击执行；期间打开面板则直接丢弃。
func _update_pending_map_click(delta: float) -> void:
	if _pending_map_click_timer < 0.0:
		return
	_pending_map_click_timer -= delta
	if _pending_map_click_timer >= 0.0:
		return
	var click_position := _pending_map_click_position
	_pending_map_click_timer = -1.0
	if _is_input_blocked() or _battle_transition_started:
		return
	_execute_map_click(click_position, TimeManager.SPEED_NORMAL)


## 鼠标左键统一入口：点击地点表示“前往该地点”，到达后才打开面板。
## 地点面板不会由普通移动、追逐或路径经过自动打开。
## speed_override < 0 时保持旧行为（移动成功切 1x），供测试直接调用。
func handle_left_click(
	world_position: Vector2, speed_override: float = -1.0
) -> bool:
	if _context == null or _player_party == null \
			or _battle_transition_started or _is_input_blocked():
		return false

	var clicked_party := _find_party_at(world_position)
	var clicked_settlement := _find_settlement_at(world_position)
	if clicked_settlement != null:
		# 地点与部队重叠时，以点击位置更近的对象为准。
		var settlement_distance := world_position.distance_to(
			clicked_settlement.world_position
		)
		# 玩家自己的图标不参与地点优先级比较，避免站在地点上时无法点击地点。
		var party_distance: float = INF
		if clicked_party != null \
				and clicked_party.party_id != _context.player_party_id:
			party_distance = world_position.distance_to(clicked_party.world_position)
		if party_distance >= settlement_distance:
			if _request_settlement_interaction(
				clicked_settlement, speed_override
			):
				return true

	if clicked_party != null \
			and clicked_party.party_id != _context.player_party_id \
			and request_party_command(clicked_party.party_id, speed_override):
		return true
	return request_player_move(world_position, speed_override)


## 点击地点：已在交互半径内则直接打开；否则记录待交互地点并开始移动。
## 移动途中绝不打开面板或压入 ui_panel 暂停。
func _request_settlement_interaction(
	settlement: SettlementData, speed_override: float = -1.0
) -> bool:
	if _context == null or _player_party == null or settlement == null:
		return false
	if _battle_transition_started or _is_input_blocked():
		return false
	var target := _context.settlement_manager.get_settlement(settlement.settlement_id)
	if target == null:
		return false

	var distance: float = _player_party.world_position.distance_to(
		target.world_position
	)
	if distance <= SETTLEMENT_INTERACTION_RADIUS:
		_pending_settlement_interaction_id = ""
		_open_settlement(target)
		return true

	if not _player_party.is_available_for_world():
		return false
	# 点击另一个地点时直接替换待交互目标，不留下空档状态。
	_pending_settlement_interaction_id = ""
	if not request_player_move(target.world_position, speed_override):
		return false
	_pending_settlement_interaction_id = target.settlement_id
	return true


## 地图点击速度：未指定时保持旧的单机 1x 行为；双击显式传 2x。
func _resolve_click_speed(speed_override: float) -> float:
	if is_equal_approx(speed_override, TimeManager.SPEED_PAUSED) \
			or is_equal_approx(speed_override, TimeManager.SPEED_NORMAL) \
			or is_equal_approx(speed_override, TimeManager.SPEED_DOUBLE):
		return speed_override
	return TimeManager.SPEED_NORMAL


## 设置玩家移动目标；成功时把基础倍率切回 1x。
## 只改基础倍率，不清除任何暂停原因；失败时完全不改变时间状态。
func request_player_move(
	target: Vector2, speed_override: float = -1.0
) -> bool:
	if _context == null or _player_party == null \
			or _battle_transition_started or _is_input_blocked():
		return false
	if not Rect2(Vector2.ZERO, _context.world_size).has_point(target):
		return false
	# 点击海洋/湖泊/山脉等不可通行区域时不产生任何移动反馈：
	# 不设置新目标、不显示目标标记，也不清空已有的合法移动目标。
	if not _context.world_map_manager.is_passable_position(target):
		return false
	if not _context.world_map_manager.set_party_target(_context.player_party_id, target):
		return false

	# 普通地图移动取消“主动追逐”语义与旧的地点待交互状态。
	_player_party.focus_party_id = ""
	_pending_settlement_interaction_id = ""
	# 玩家重新下达地图移动指令后，镜头恢复跟随玩家部队。
	_camera_mode = CameraMode.FOLLOW_PLAYER
	_set_world_speed(_resolve_click_speed(speed_override))
	return true


## 让玩家部队持续跟随目标部队；失败时不改变当前指令。
func request_player_follow(
	target_party_id: String, speed_override: float = -1.0
) -> bool:
	if _context == null or _player_party == null \
			or _battle_transition_started or _is_input_blocked():
		return false
	if not _context.world_map_manager.set_party_follow(
		_context.player_party_id, target_party_id
	):
		return false

	_player_party.focus_party_id = target_party_id
	_pending_settlement_interaction_id = ""
	# 点击部队开始跟随时同样退出自由镜头，重新跟随玩家部队。
	_camera_mode = CameraMode.FOLLOW_PLAYER
	_set_world_speed(_resolve_click_speed(speed_override))
	return true


## 点击部队时：有效部队一律进入主动跟随。
## 静止部队也可能在玩家接近途中开始巡逻，只记录当前位置会让追击丢失目标；
## 跟随同时覆盖远距离点击（目标不在视野内）的情况。
func request_party_command(
	target_party_id: String, speed_override: float = -1.0
) -> bool:
	if _context == null or _player_party == null or target_party_id.is_empty():
		return false
	if target_party_id == _context.player_party_id:
		return false
	var target := _context.party_manager.get_party(target_party_id)
	if target == null:
		return false

	var can_follow: bool = (
		target.is_available_for_world()
		and not target.member_unit_ids.is_empty()
	)
	if can_follow and request_player_follow(target_party_id, speed_override):
		return true
	if request_player_move(target.world_position, speed_override):
		# 战斗中/失效部队无法跟随，只前往其当前位置。
		_player_party.focus_party_id = target_party_id
		return true
	return false


## 清理失效或已经远离的追逐焦点。
## 到达主动点击的部队附近时保留焦点，用于只对该目标打开对话。
func _update_focus_state() -> void:
	if _player_party.focus_party_id.is_empty():
		return
	var focus := _context.party_manager.get_party(_player_party.focus_party_id)
	if focus == null \
			or focus.party_id == _context.player_party_id \
			or focus.member_unit_ids.is_empty():
		_player_party.focus_party_id = ""
		return
	# 目标正在离屏战斗中：保留焦点并等待战斗结束，不能把追击关系清掉。
	if not focus.is_available_for_world():
		if focus.battle_state == PartyData.BattleState.IN_BATTLE:
			return
		_player_party.focus_party_id = ""
		return
	if _battle_transition_started:
		_player_party.focus_party_id = ""
		return
	# 移动停止后不要立刻清除焦点：主动点击部队后会在到达/靠近时据此打开对话。
	# 交互距离与统一遭遇半径保持一致，避免停在 45 像素时焦点被提前清除。
	if _player_party.movement_state != PartyData.MovementState.MOVING \
			and _player_party.world_position.distance_to(focus.world_position) \
			> EncounterManager.AI_ENCOUNTER_RADIUS + 4.0:
		_player_party.focus_party_id = ""


func _is_focusing_party() -> bool:
	return _player_party != null and not _player_party.focus_party_id.is_empty()


func _find_party_at(world_position: Vector2) -> PartyData:
	var party := _find_party_within(world_position, PARTY_CLICK_RADIUS)
	# 停留部队的圆形图标已隐藏，点击时让位给建筑本身。
	if party != null and _stationed_party_ids.has(party.party_id):
		return null
	return party


## 返回点击位置附近最近的地点；只用于主动点击判定，不做逐帧自动检测。
func _find_settlement_at(world_position: Vector2) -> SettlementData:
	if _context == null:
		return null
	# 悬浮面板与描边在同一帧使用同一个鼠标坐标，只扫描一次地点集合。
	if _settlement_find_cache_frame == _scan_frame_id \
			and _settlement_find_cache_position == world_position:
		return _settlement_find_cache_result
	var nearest: SettlementData = null
	var nearest_distance: float = SETTLEMENT_CLICK_RADIUS
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement == null:
			continue
		var distance := settlement.world_position.distance_to(world_position)
		if distance <= nearest_distance:
			nearest_distance = distance
			nearest = settlement
	_settlement_find_cache_frame = _scan_frame_id
	_settlement_find_cache_position = world_position
	_settlement_find_cache_result = nearest
	return nearest


func _find_party_within(
	world_position: Vector2, radius: float, skip_stationed: bool = false
) -> PartyData:
	if _context == null or radius <= 0.0:
		return null
	# 悬浮面板与描边共用同一帧、同一坐标与半径的命中结果。
	if _party_find_cache_frame == _scan_frame_id \
			and _party_find_cache_position == world_position \
			and is_equal_approx(_party_find_cache_radius, radius) \
			and _party_find_cache_skip_stationed == skip_stationed:
		return _party_find_cache_result
	var nearest: PartyData = null
	var nearest_distance: float = radius
	for party: PartyData in _context.party_manager.get_all_parties():
		if party == null:
			continue
		# 视野外部队在输入/命中检测层直接排除：不悬浮、不显示信息、不可点击。
		# 玩家部队与 DEBUG 全图视野由 _is_party_in_observation 统一放行。
		if not _is_party_in_observation(party.party_id):
			continue
		# 悬浮/描边直接跳过停留部队，避免村内村民挡住同坐标的玩家或建筑。
		if skip_stationed and _stationed_party_ids.has(party.party_id):
			continue
		# 村民在野地休息时也与普通 NPC 一样可以悬浮/点击。
		var distance := party.world_position.distance_to(world_position)
		if distance <= nearest_distance:
			nearest_distance = distance
			nearest = party
	_party_find_cache_frame = _scan_frame_id
	_party_find_cache_position = world_position
	_party_find_cache_radius = radius
	_party_find_cache_skip_stationed = skip_stationed
	_party_find_cache_result = nearest
	return nearest


func _build_world_entities() -> void:
	for child: Node in world_entities.get_children():
		world_entities.remove_child(child)
		child.queue_free()
	_party_icons.clear()
	_party_base_visible.clear()
	_party_vision_alpha.clear()
	_settlement_icons.clear()
	_hover_outline_party_id = ""
	_hover_outline_settlement_id = ""

	for party: PartyData in _context.party_manager.get_all_parties():
		var party_icon: PartyIcon = PartyIcon.new()
		party_icon.name = "PartyIcon_%s" % party.party_id
		world_entities.add_child(party_icon)
		var family := _resolve_party_family_config(party)
		# 村民队伍统一使用村民通用旗帜；其他部队优先自身旗帜，其次家族旗帜。
		var banner_path: String = _resolve_party_banner_path(party)
		if party.party_kind != PartyData.PartyKind.VILLAGER \
				and banner_path.is_empty() and family != null:
			banner_path = family.banner_texture_path
		party_icon.setup(
			party,
			party.party_id == _context.player_party_id,
			_load_texture(banner_path),
			family.primary_color if family != null else Color(0.0, 0.0, 0.0, 0.0),
			_get_party_marker_style(),
			_get_party_display_count_callable()
		)
		_party_icons[party.party_id] = party_icon
		if party.party_id == _context.player_party_id:
			_player_icon = party_icon
	_refresh_party_relations()

	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		var settlement_icon: SettlementIcon = SettlementIcon.new()
		settlement_icon.name = "SettlementIcon_%s" % settlement.settlement_id
		world_entities.add_child(settlement_icon)
		# 世界层只绘制地点原有美术；家族徽章属于屏幕名称组合。
		settlement_icon.setup(settlement)
		_settlement_icons[settlement.settlement_id] = settlement_icon

	world_entities.y_sort_enabled = true
	# 初始状态直接按当前观测范围落位，避免读档/进场瞬间闪现视野外部队。
	_snap_party_visibility()


## 目标标记与虚线独立于 y 排序的部队/地点层，始终绘制在地图内容之上。
func _build_move_target_guide() -> void:
	_move_target_guide = MoveTargetGuideScript.new()
	_move_target_guide.name = "MoveTargetGuide"
	_move_target_guide.z_index = 20
	add_child(_move_target_guide)


## 只读取玩家现有移动状态，不新增第二套移动目标数据。
## MOVING 时显示；抵达（IDLE）、停止、战斗切换或部队不可用时清除。
func _update_move_target_guide() -> void:
	if _move_target_guide == null:
		return
	if _context == null or _player_party == null \
			or _battle_transition_started \
			or _player_party.movement_state != PartyData.MovementState.MOVING \
			or not _player_party.is_available_for_world():
		_move_target_guide.clear()
		return
	var start: Vector2 = _player_party.world_position
	# 连线起点贴合实际显示的部队图标，避免图标插值滞后造成脱节。
	if _player_icon != null and is_instance_valid(_player_icon):
		start = _player_icon.position
	_move_target_guide.set_guide(
		start, _resolve_move_guide_target(), camera.zoom.x
	)


## 普通移动直接使用 target_position；跟随部队时终点取目标的最新位置。
func _resolve_move_guide_target() -> Vector2:
	if _player_party.current_order == PartyData.OrderType.FOLLOW_PARTY \
			and not _player_party.current_target_id.is_empty():
		var focus := _context.party_manager.get_party(
			_player_party.current_target_id
		)
		if focus != null:
			return focus.world_position
	return _player_party.target_position


## 供自动化测试读取目标标记表现节点；正常运行时不使用。
func get_move_target_guide() -> MoveTargetGuideScript:
	return _move_target_guide


func _get_family_config(family_id: String) -> FamilyConfig:
	if _context == null or family_id.is_empty():
		return null
	return _context.family_registry.get_config(family_id)


## 部队旗帜所用的家族：村民队伍不读取自身（其为空），
## 而是读取所属村庄当前所有者的家族，保证移动图标与驻留旗帜同源。
func _resolve_party_family_config(party: PartyData) -> FamilyConfig:
	if party == null:
		return null
	if party.party_kind == PartyData.PartyKind.VILLAGER:
		return _get_villager_family_config(party)
	if party.party_kind == PartyData.PartyKind.CARAVAN:
		return _get_caravan_family_config(party)
	return _get_family_config(party.family_id)


## 部队旗帜路径：村民统一使用村民通用旗帜；其他部队使用自身旗帜。
func _resolve_party_banner_path(party: PartyData) -> String:
	if party == null:
		return ""
	if party.party_kind == PartyData.PartyKind.VILLAGER:
		return VILLAGER_BANNER_PATH
	return party.banner_texture_path


## 村民队伍 → 所属村庄 → 村庄视觉家族 → 家族旗帜资源。
## 不使用名称匹配，也不读取目的地/当前所在建筑的家族。
## 仅用于图标底色与政治归属表现；村民旗帜已改为通用旗帜。
func _get_villager_family_config(party: PartyData) -> FamilyConfig:
	if _context == null or party == null or party.village_id.is_empty():
		return null
	var village := _context.settlement_manager.get_settlement(party.village_id)
	if village == null:
		return null
	return _get_family_config(village.family_id)


## 城镇要人商队 → 所属城镇 → 当前视觉家族；城镇易主后自动跟随。
func _get_caravan_family_config(party: PartyData) -> FamilyConfig:
	if _context == null or party == null \
			or party.caravan_home_settlement_id.is_empty():
		return null
	var town := _context.settlement_manager.get_settlement(
		party.caravan_home_settlement_id
	)
	if town == null:
		return null
	return _get_family_config(town.family_id)


func _load_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	# 旗帜纹理在运行期不变；驻留旗帜每帧构建条目时避免重复 exists/load。
	if _texture_cache.has(path):
		return _texture_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		_texture_cache[path] = null
		return null
	var texture := load(path) as Texture2D
	_texture_cache[path] = texture
	return texture


func _get_party_marker_style() -> PartyMarkerStyle:
	if _party_marker_style == null:
		if ResourceLoader.exists(PARTY_MARKER_STYLE_PATH):
			_party_marker_style = load(PARTY_MARKER_STYLE_PATH) as PartyMarkerStyle
		if _party_marker_style == null:
			_party_marker_style = PartyMarkerStyle.create_default()
	return _party_marker_style


## 玩家阵营关系变化后统一刷新大地图表现。
## 关系本身由 FactionManager 维护；这里只重新读取并写入图标/名称标签。
func _refresh_faction_visuals() -> void:
	_refresh_party_relations()
	_refresh_settlement_relations()


func _refresh_party_relations() -> void:
	if _context == null:
		return
	for party_id: Variant in _party_icons:
		var icon := _party_icons.get(party_id) as PartyIcon
		if icon == null or not is_instance_valid(icon):
			continue
		icon.set_player_relation(
			_context.faction_manager.get_player_relation_for_party(str(party_id))
		)


## 观测范围与淡入淡出：只读写表现层，不影响 PartyData、AI 或世界模拟。
## 基础可见性由战斗/停留/被俘规则决定；这里只在此基础上叠加玩家圆形观测范围。
func _update_party_visibility(delta: float) -> void:
	if _context == null or _player_party == null:
		return
	var step: float = 1.0
	if PARTY_VISIBILITY_FADE_SECONDS > 0.0:
		step = clampf(delta / PARTY_VISIBILITY_FADE_SECONDS, 0.0, 1.0)
	for party_id_value: Variant in _party_icons.keys():
		var party_id: String = str(party_id_value)
		var icon := _party_icons.get(party_id) as PartyIcon
		if icon == null or not is_instance_valid(icon):
			_forget_party_visibility(party_id)
			continue
		# 基础不可见（参战/停留/被俘）：立即清理，不能留下半透明残影。
		if not bool(_party_base_visible.get(party_id, true)):
			_party_vision_alpha[party_id] = 0.0
			if not is_zero_approx(icon.modulate.a):
				icon.modulate.a = 0.0
			if icon.visible:
				icon.visible = false
			continue
		var alpha: float = float(_party_vision_alpha.get(party_id, 1.0))
		var in_observation: bool = _is_party_in_observation(party_id)
		if in_observation:
			alpha = minf(1.0, alpha + step)
		else:
			alpha = maxf(0.0, alpha - step)
		# 稳态（全透明/全不透明）下不重复写 CanvasItem 属性。
		if not is_equal_approx(icon.modulate.a, alpha):
			icon.modulate.a = alpha
		var should_be_visible: bool = in_observation or alpha > 0.0
		if icon.visible != should_be_visible:
			icon.visible = should_be_visible
		_party_vision_alpha[party_id] = alpha


## 初始化时确定起点：视野外直接隐藏；视野内 NPC 从透明开始淡入，
## 玩家部队立即正常显示。避免读档/进场瞬间闪现视野外部队。
func _snap_party_visibility() -> void:
	for party_id_value: Variant in _party_icons.keys():
		var party_id: String = str(party_id_value)
		var icon := _party_icons.get(party_id) as PartyIcon
		if icon == null or not is_instance_valid(icon):
			continue
		var in_range: bool = _is_party_in_observation(party_id)
		var start_alpha: float = 1.0 if (
			in_range and party_id == _context.player_party_id
		) else 0.0
		_party_vision_alpha[party_id] = start_alpha
		icon.modulate.a = start_alpha
		icon.visible = in_range


## 通用观测判断：只使用世界坐标，与摄像机位置、缩放和窗口分辨率无关。
## 部队图标与建筑驻军标识共用这一入口，DEBUG 全图视野同样在此生效。
func is_world_position_in_observation(world_position: Vector2) -> bool:
	if _context == null or _player_party == null:
		return true
	if _debug_full_vision:
		return true
	var radius: float = get_observation_radius()
	return _player_party.world_position.distance_squared_to(world_position) \
		<= radius * radius


## 判断部队是否处于玩家观测圆形内。玩家部队始终可见。
func _is_party_in_observation(party_id: String) -> bool:
	if _context == null or _player_party == null:
		return true
	if party_id == _context.player_party_id:
		return true
	var party := _context.party_manager.get_party(party_id)
	if party == null:
		return false
	return is_world_position_in_observation(party.world_position)


func _forget_party_visibility(party_id: String) -> void:
	_party_base_visible.erase(party_id)
	_party_vision_alpha.erase(party_id)


## 基础视野统一取自地图定义资源；资源缺失或配置非法时使用兜底值。
## 调整基础视野只需修改该资源（当前为原来 300 的 2 倍 = 600）。
func get_base_vision_radius() -> float:
	if _context != null and _context.world_map_definition != null \
			and _context.world_map_definition.observation_radius > 0.0:
		return _context.world_map_definition.observation_radius
	return PARTY_OBSERVATION_RADIUS_FALLBACK


## 当前玩家部队实际生效的斥候视野加成。
## 项目目前没有斥候/侦察加成系统，因此返回 0；后续接入时只改这里，
## 地图可见性、圆形边界与 Tooltip 会同时读取新值。
func get_scout_vision_bonus() -> float:
	return 0.0


## 视野数值与表现共用的唯一最终半径：基础视野 + 有效加成。
func get_observation_radius() -> float:
	return maxf(get_base_vision_radius() + get_scout_vision_bonus(), 0.0)


## 视野 Tooltip 的唯一数据来源，保证显示与地图实际判断一致。
func get_player_vision_breakdown() -> Dictionary:
	var base: float = get_base_vision_radius()
	var scout: float = get_scout_vision_bonus()
	return {
		"base": base,
		"scout": scout,
		"total": maxf(base + scout, 0.0),
	}


## 世界坐标圆形边界：位于部队层级之上、UI CanvasLayer 之下。
func _build_vision_radius_indicator() -> void:
	_vision_radius_indicator = VisionRadiusIndicatorScript.new()
	_vision_radius_indicator.name = "VisionRadiusIndicator"
	add_child(_vision_radius_indicator)


## 仅在鼠标悬浮视野状态项时显示；圆心与半径每帧读取真实数据。
func _update_vision_radius_indicator() -> void:
	if _vision_radius_indicator == null or not is_instance_valid(_vision_radius_indicator):
		return
	if not _vision_radius_indicator.visible \
			or _player_party == null or _context == null:
		return
	_vision_radius_indicator.position = _player_party.world_position
	_vision_radius_indicator.set_radius(get_observation_radius())
	_vision_radius_indicator.set_camera_zoom(camera.zoom.x)
	_vision_radius_indicator.queue_redraw()


func set_vision_circle_visible(visible_state: bool) -> void:
	if _vision_radius_indicator == null or not is_instance_valid(_vision_radius_indicator):
		return
	_vision_radius_indicator.visible = visible_state
	if visible_state:
		_update_vision_radius_indicator()


func is_vision_circle_visible() -> bool:
	return _vision_radius_indicator != null \
		and is_instance_valid(_vision_radius_indicator) \
		and _vision_radius_indicator.visible


func get_vision_circle_radius() -> float:
	if _vision_radius_indicator == null or not is_instance_valid(_vision_radius_indicator):
		return 0.0
	return _vision_radius_indicator.get_radius()


func get_party_visibility_alpha(party_id: String) -> float:
	return float(_party_vision_alpha.get(party_id, 0.0))


## DEBUG：临时显示全图 NPC 部队，不改变实际观测半径或任何世界数据。
func set_full_vision_enabled(enabled: bool) -> void:
	_debug_full_vision = enabled
	if _debug_panel != null and is_instance_valid(_debug_panel):
		_debug_panel.set_full_vision_enabled(enabled)


func is_full_vision_enabled() -> bool:
	return _debug_full_vision


## DEBUG：Ctrl + 左键瞬移开关。关闭时原有地图点击行为完全不变。
func set_debug_teleport_enabled(enabled: bool) -> void:
	_debug_teleport_enabled = enabled
	if _debug_panel != null and is_instance_valid(_debug_panel):
		_debug_panel.set_teleport_enabled(enabled)


func is_debug_teleport_enabled() -> bool:
	return _debug_teleport_enabled


## DEBUG 瞬移：直接放置玩家部队，不经过寻路、移动耗时或普通接敌流程。
## 非法位置（地图外/水域/山脉）沿用 WorldMapManager 的可通行判定并拒绝；
## 不改变当前时间倍率与任何暂停原因。
func debug_teleport_player(world_position: Vector2) -> bool:
	if _context == null or _player_party == null:
		return false
	if _battle_transition_started or _is_input_blocked():
		return false
	if not Rect2(Vector2.ZERO, _context.world_size).has_point(world_position):
		return false
	if not _context.world_map_manager.is_passable_position(world_position):
		return false

	# 丢弃尚未执行的单击判定，避免瞬移后补发一次普通移动。
	_pending_map_click_timer = -1.0
	_pending_map_click_position = Vector2.ZERO
	_pending_settlement_interaction_id = ""
	_player_party.world_position = world_position
	_player_party.target_position = world_position
	_player_party.movement_state = PartyData.MovementState.IDLE
	_player_party.current_order = PartyData.OrderType.NONE
	_player_party.current_target_id = ""
	_player_party.focus_party_id = ""
	_camera_mode = CameraMode.FOLLOW_PLAYER
	if _player_icon != null and is_instance_valid(_player_icon):
		_player_icon.position = world_position
	camera.position = _clamp_camera_position(world_position)
	_last_player_position = world_position
	EventBus.party_position_changed.emit(_context.player_party_id)
	return true


func _refresh_settlement_relations() -> void:
	if _context == null:
		return
	for settlement_id: Variant in _settlement_name_tags:
		var tag := _settlement_name_tags.get(settlement_id) as SettlementNameTag
		if tag == null or not is_instance_valid(tag):
			continue
		tag.set_player_relation(
			_context.faction_manager.get_player_relation_for_settlement(
				str(settlement_id)
			)
		)


func _on_faction_relations_changed() -> void:
	_refresh_faction_visuals()
	if _family_panel != null and _family_panel.visible:
		_family_panel.refresh()
	_update_kingdom_entry_state()
	if _kingdom_panel != null and _kingdom_panel.visible:
		_kingdom_panel.refresh()


## 经济日结算只刷新当前正在查看的地点，避免打断其他面板操作。
func _on_settlement_economy_settled(settlement_id: String) -> void:
	if _context == null:
		return
	if _settlement_panel != null and _settlement_panel.visible \
			and _settlement_latch_id == settlement_id:
		var settlement := _context.settlement_manager.get_settlement(
			settlement_id
		)
		if settlement != null:
			_refresh_settlement_info(settlement)
	if _settlement_stat_tooltip != null \
			and _settlement_stat_tooltip.visible \
			and _settlement_latch_id == settlement_id:
		_refresh_settlement_stat_tooltip()


## 村庄视觉家族变化后，刷新该村所有村民队伍的大地图图标底色。
## 村民旗帜固定为通用旗帜；驻留旗帜条每帧按当前家族重建条目签名。
func _on_settlement_ownership_changed(
	settlement_id: String, _old_house_id: String, _new_house_id: String
) -> void:
	if _context == null:
		return
	var settlement := _context.settlement_manager.get_settlement(settlement_id)
	if settlement == null \
			or settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
		return
	for party: PartyData in _context.party_manager.get_all_parties():
		if party == null or party.party_kind != PartyData.PartyKind.VILLAGER:
			continue
		if party.village_id != settlement_id:
			continue
		_refresh_villager_party_icon(party)


func _refresh_villager_party_icon(party: PartyData) -> void:
	var icon := _party_icons.get(party.party_id) as PartyIcon
	if icon == null or not is_instance_valid(icon):
		return
	var family := _get_villager_family_config(party)
	icon.set_family_appearance(
		_load_texture(VILLAGER_BANNER_PATH),
		family.primary_color if family != null else Color(0.0, 0.0, 0.0, 0.0)
	)
	# 村庄易主可能改变所属家族/王国关系，外圈颜色同步刷新。
	icon.set_player_relation(
		_context.faction_manager.get_player_relation_for_party(party.party_id)
	)


## 供自动化测试/调试读取当前关系对应的大地图表现。
func get_party_player_relation(party_id: String) -> int:
	if _context == null:
		return FactionManager.PlayerRelation.NEUTRAL
	return _context.faction_manager.get_player_relation_for_party(party_id)


func get_settlement_player_relation(settlement_id: String) -> int:
	if _context == null:
		return FactionManager.PlayerRelation.NEUTRAL
	return _context.faction_manager.get_player_relation_for_settlement(settlement_id)


## 地点名称位于固定屏幕 UI 层；世界坐标每帧转换为屏幕坐标，
## 因而文字大小不受相机缩放影响，但位置仍跟随建筑。
func _build_settlement_name_tags() -> void:
	if _ui_root == null or _context == null:
		return
	_settlement_name_layer = Control.new()
	_settlement_name_layer.name = "SettlementNameLayer"
	_settlement_name_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_full_rect(_settlement_name_layer)
	_ui_root.add_child(_settlement_name_layer)
	_settlement_name_tags.clear()
	_specialty_icon_paths.clear()
	_stationed_bars.clear()
	_stationed_party_ids.clear()

	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		var tag := SettlementNameTag.new()
		tag.name = "SettlementNameTag_%s" % settlement.settlement_id
		_settlement_name_layer.add_child(tag)
		# 徽章读取地点实际家族归属；无家族时仅显示名称。
		var specialty_icon_path: String = _get_specialty_icon_path(settlement)
		_specialty_icon_paths[settlement.settlement_id] = specialty_icon_path
		tag.setup(
			settlement,
			_get_family_config(settlement.family_id),
			specialty_icon_path,
			_get_specialty_icon_texture(settlement)
		)
		_settlement_name_tags[settlement.settlement_id] = tag

		# 每个地点独立的停留部队旗帜条；初始为空且隐藏。
		var bar := SettlementStationedBar.new()
		bar.name = "StationedPartyBar_%s" % settlement.settlement_id
		_settlement_name_layer.add_child(bar)
		_stationed_bars[settlement.settlement_id] = bar
	# 名称层放在 UI 最底层，避免覆盖地点/部队/日志面板。
	_ui_root.move_child(_settlement_name_layer, 0)
	_refresh_settlement_relations()
	_update_settlement_name_tags()


func _update_settlement_name_tags() -> void:
	if _settlement_name_layer == null or camera == null \
			or _context == null:
		return
	var canvas_transform := get_viewport().get_canvas_transform()
	var visible_rect := get_viewport_rect().grow(80.0)
	_settlement_layout_tick += 1
	var refresh_background: bool = _settlement_layout_tick % 30 == 1
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		var tag := _settlement_name_tags.get(
			settlement.settlement_id
		) as SettlementNameTag
		if tag == null:
			continue
		# 建筑所属家族或村庄特产变化时重建，避免继续显示旧旗帜/图标。
		var specialty_icon_path: String = str(
			_specialty_icon_paths.get(settlement.settlement_id, "")
		)
		if tag.get_bound_family_id() != settlement.family_id \
				or tag.get_specialty_icon_path() != specialty_icon_path:
			tag.setup(
				settlement,
				_get_family_config(settlement.family_id),
				specialty_icon_path,
				_get_specialty_icon_texture(settlement)
			)
		# 名称文本/徽章尺寸变化后同步半透明底板；内容未变化时无需每帧重算。
		if refresh_background:
			tag.update_background_layout()
		var screen_position: Vector2 = (
			canvas_transform * settlement.world_position
		)
		var on_screen: bool = visible_rect.has_point(screen_position)
		if tag.visible != on_screen:
			tag.visible = on_screen
		# 名称始终位于圆形标记正上方；半径按相机缩放换算，
		# 文字本身保持固定屏幕尺寸。
		var marker_radius: float = SettlementIcon.get_name_anchor_radius(
			settlement.settlement_type
		)
		var anchor := screen_position - Vector2(
			0.0,
			marker_radius * camera.zoom.y + SETTLEMENT_NAME_GAP_ABOVE_MARKER
		)
		tag.set_screen_position(anchor)


## 村庄特产图标路径来自商品配置；城镇/城堡或没有特产时返回空字符串。
func _get_specialty_icon_path(settlement: SettlementData) -> String:
	if settlement == null or _context == null \
			or _context.market_manager == null:
		return ""
	if settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
		return ""
	for item_id: String in settlement.village_specialty_item_ids:
		var path: String = _context.market_manager.get_item_icon_path(item_id)
		if not path.is_empty() and ResourceLoader.exists(path):
			return path
	return ""


## 村庄特产实际图标：马匹使用现有部件合成图标，其他特产沿用商品贴图路径。
## 组合只在 UI 内存中生成并缓存，不新增美术资源，也不改动商品数据。
func _get_specialty_icon_texture(settlement: SettlementData) -> Texture2D:
	if settlement == null or _context == null \
			or _context.market_manager == null:
		return null
	if settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
		return null
	for item_id: String in settlement.village_specialty_item_ids:
		if _context.market_manager.is_mount_item(item_id):
			var mount_icon: Texture2D = MountThumbnail.build_icon_texture(
				MountInstanceData.DEFAULT_COAT,
				MountInstanceData.DEFAULT_SADDLE,
				int(SettlementNameTag.SPECIALTY_ICON_SIZE)
			)
			if mount_icon != null:
				return mount_icon
		var path: String = _context.market_manager.get_item_icon_path(item_id)
		if not path.is_empty() and ResourceLoader.exists(path):
			return load(path) as Texture2D
	return null


## 每帧重新计算“停留在地点上”的部队。
## 判定只看部队当前世界坐标与建筑的距离；移动中的部队不算停留。
## 停留部队隐藏普通圆形图标，改为在对应建筑下方显示家族旗帜。
func _update_stationed_parties() -> void:
	_stationed_party_ids.clear()
	if _context == null or _settlement_name_layer == null:
		return

	var groups: Dictionary = {}
	# 先做一次廉价的停留判定，只收集真正停留的部队。
	# 若对全部部队按 party_id 排序，排序开销会随部队总数增长；
	# 停留部队通常很少，只对这部分排序即可保证旗帜顺序可复现。
	var stationed: Array[PartyData] = []
	for party: PartyData in _context.party_manager.get_all_parties():
		if party == null:
			continue
		var settlement_id: String = _stationed_settlement_id(party)
		if settlement_id.is_empty():
			continue
		_stationed_party_ids[party.party_id] = settlement_id
		stationed.append(party)
	stationed.sort_custom(
		func(a: PartyData, b: PartyData) -> bool:
			return a.party_id < b.party_id
	)

	for party: PartyData in stationed:
		var settlement_id: String = str(
			_stationed_party_ids.get(party.party_id, "")
		)
		if settlement_id.is_empty():
			continue
		if not groups.has(settlement_id):
			groups[settlement_id] = []
		(groups[settlement_id] as Array).append(
			_build_stationed_banner_entry(party)
		)

	var canvas_transform := get_viewport().get_canvas_transform()
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		var bar := _stationed_bars.get(settlement.settlement_id) as SettlementStationedBar
		if bar == null:
			continue
		var entries: Array[Dictionary] = []
		if groups.has(settlement.settlement_id):
			for entry: Variant in groups[settlement.settlement_id]:
				entries.append(entry as Dictionary)
		bar.set_entries(entries)
		# 驻军标识与部队图标共用玩家观测范围；建筑本身仍独立显示。
		var in_observation: bool = is_world_position_in_observation(
			settlement.world_position
		)
		if entries.is_empty() or not in_observation:
			bar.visible = false
			continue
		var screen_position: Vector2 = (
			canvas_transform * settlement.world_position
		)
		var marker_radius: float = SettlementIcon.get_name_anchor_radius(
			settlement.settlement_type
		) * camera.zoom.y
		bar.position = screen_position + Vector2(
			-bar.size.x * 0.5, marker_radius + STATIONED_BAR_GAP
		)
		# 可见性由“是否有停留部队 + 建筑是否在观测范围”共同决定；
		# 离开屏幕的旗帜仍由引擎自然裁掉。set_entries 复用签名缓存，不每帧重建。
		bar.visible = true


## 停留判定：成员非空、未参与战斗、当前不在移动、且坐标贴近某个建筑。
func _is_party_stationed(party: PartyData) -> bool:
	return not _stationed_settlement_id(party).is_empty()


## 停留部队所属建筑 ID；不满足停留条件时返回空字符串。
## 村民队伍与玩家/NPC 领主共用同一套进入地点判定：
## 抵达后停止移动，即视为已进入建筑，普通图标隐藏并由建筑下方旗帜表示。
func _stationed_settlement_id(party: PartyData) -> String:
	if party == null or party.member_unit_ids.is_empty():
		return ""
	if party.movement_state == PartyData.MovementState.MOVING:
		return ""
	if not party.is_available_for_world():
		return ""
	if _context == null or _context.battle_manager == null:
		return ""
	if _context.battle_manager.get_battle_for_party(party.party_id) != null:
		return ""
	var settlement_id: String = _context.world_map_manager.get_party_settlement_id(
		party
	)
	if settlement_id.is_empty():
		return ""
	# 村民的“成功进入”以村民管理器的权威驻留阶段为准：
	# - TRADING 且所在建筑就是本次目标：抵达城镇/城堡并进入交易停留；
	# - AT_VILLAGE 且所在建筑就是自家村庄：返村后真实停留。
	# 正在前往、抵达但尚未进入、遇敌离开时都仍显示普通图标；
	# 其余阶段即使靠近建筑也不能判定为已进入。
	if party.party_kind == PartyData.PartyKind.VILLAGER:
		var trading_at_target: bool = (
			party.caravan_phase == PartyData.CaravanPhase.TRADING
			and settlement_id == party.caravan_target_settlement_id
		)
		var staying_home: bool = (
			party.caravan_phase == PartyData.CaravanPhase.AT_VILLAGE
			and not party.village_id.is_empty()
			and settlement_id == party.village_id
		)
		if not trading_at_target and not staying_home:
			return ""
	return settlement_id


## 停留部队旗帜只读取部队/家族数据，不生成圆形底盘。
## 村民队伍与 NPC 一样使用家族旗帜：村民的家族由所属村庄决定，
## 因此同一支队伍在移动图标与驻留旗帜上始终显示同一面旗帜。
func _build_stationed_banner_entry(party: PartyData) -> Dictionary:
	var signature: String = _stationed_entry_signature(party)
	var cached: Variant = _stationed_entry_cache.get(party.party_id)
	if cached is Dictionary and str(cached.get("signature", "")) == signature:
		return cached.get("entry", {}) as Dictionary

	var family := _resolve_party_family_config(party)
	var texture_path: String = _resolve_party_banner_path(party)
	if party.party_kind != PartyData.PartyKind.VILLAGER \
			and texture_path.is_empty() and family != null:
		texture_path = family.banner_texture_path
	var color: Color = Color("#7a4a42")
	if family != null:
		color = family.primary_color
	else:
		color = _get_party_marker_style().get_faction_color(
			party.faction_id, color
		)
	var entry: Dictionary = {
		"party_id": party.party_id,
		"display_name": party.party_name,
		"texture": _load_texture(texture_path),
		"texture_path": texture_path,
		"color": color,
	}
	_stationed_entry_cache[party.party_id] = {
		"signature": signature,
		"entry": entry,
	}
	return entry


## 驻留旗帜的绘制要素只取决于名称、自身旗帜、阵营与最终家族；
## 这些字段不变时复用上一帧条目，避免每帧 load() 与家族查询。
func _stationed_entry_signature(party: PartyData) -> String:
	if party == null:
		return ""
	var family_key: String = party.family_id
	if party.party_kind == PartyData.PartyKind.VILLAGER \
			and not party.village_id.is_empty() and _context != null:
		var village := _context.settlement_manager.get_settlement(party.village_id)
		if village != null:
			family_key = village.family_id
	elif party.party_kind == PartyData.PartyKind.CARAVAN \
			and not party.caravan_home_settlement_id.is_empty() \
			and _context != null:
		var town := _context.settlement_manager.get_settlement(
			party.caravan_home_settlement_id
		)
		if town != null:
			family_key = town.family_id
	return "%s|%s|%s|%s" % [
		party.party_name,
		party.banner_texture_path,
		party.faction_id,
		family_key,
	]


func get_stationed_bar(settlement_id: String) -> SettlementStationedBar:
	return _stationed_bars.get(settlement_id) as SettlementStationedBar


func get_stationed_settlement_id(party_id: String) -> String:
	return str(_stationed_party_ids.get(party_id, ""))


func is_party_stationed(party_id: String) -> bool:
	return _stationed_party_ids.has(party_id)


func get_settlement_name_tag(settlement_id: String) -> SettlementNameTag:
	return _settlement_name_tags.get(settlement_id) as SettlementNameTag


## 昼夜遮罩：独立 CanvasLayer 覆盖整个视口，位于世界内容与 UI 之间。
## 相机移动/缩放不影响 CanvasLayer，因此遮罩始终铺满屏幕且不会错位。
func _build_day_night_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "DayNightLayer"
	layer.layer = DAY_NIGHT_CANVAS_LAYER
	add_child(layer)
	_day_night_overlay = DayNightOverlayScript.new()
	_day_night_overlay.name = "DayNightMask"
	layer.add_child(_day_night_overlay)


func _build_ui() -> void:
	_build_day_night_overlay()

	var canvas := CanvasLayer.new()
	canvas.name = "UI"
	canvas.layer = UI_CANVAS_LAYER
	add_child(canvas)

	_ui_root = Control.new()
	_ui_root.name = "WorldMapUI"
	_ui_root.theme = UiTheme.create()
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_full_rect(_ui_root)
	canvas.add_child(_ui_root)

	_build_top_bar()
	_build_top_info_panel()
	_build_time_controls()
	_build_pause_tip()
	_build_captive_panel()
	_build_settlement_panel()
	_build_garrison_panel()
	_build_party_dialogue_panel()
	_build_attack_confirm_panel()
	_build_player_encounter_panel()
	_build_encounter_dialogue_panel()
	_build_battle_interaction_panel()
	_build_party_manage_panel()
	_build_party_hover_panel()
	_build_battle_summary_panel()
	_build_world_log_panel()
	_build_inventory_panel()
	_build_save_panel()
	_build_settings_panel()
	_build_encyclopedia_panel()
	_build_event_center_panel()
	_build_family_panel()
	_build_kingdom_panel()
	_build_event_feed()
	_build_camera_zoom_indicator()
	# 市场是覆盖层，最后加入以保证显示在地点/背包面板之上。
	_build_market_panel()
	_build_tavern_panel()
	# 详情弹窗必须位于所有普通面板之上。
	_build_event_detail_dialog()
	# 顶部悬浮提示必须位于所有面板之上，避免被覆盖层遮住。
	_build_top_info_tooltip()
	_build_stationed_tooltip()
	# 重要事件提示最后加入，确保始终显示在其他面板之上。
	_build_important_event_banner()
	_build_settlement_stat_tooltip()
	# DEBUG 面板独立挂在右侧底部，折叠时不占用正常 UI 空间。
	_build_debug_panel()


## 覆盖层登记：显隐仍由各面板控制，这里统一输入阻塞与暂停计数。
## 市场/出售/雇佣兵招募覆盖在地点面板之上，不单独持有暂停原因。
func _register_overlays() -> void:
	_overlays.register_overlay(
		"save", _save_panel.get_panel(), GameManager.PAUSE_REASON_UI_PANEL
	)
	_overlays.register_overlay(
		"settings", _settings_panel.get_panel(), GameManager.PAUSE_REASON_UI_PANEL
	)
	_overlays.register_overlay(
		"settlement", _settlement_panel, GameManager.PAUSE_REASON_UI_PANEL, true
	)
	# 驻军管理沿用地点面板持有的 settlement 暂停，不重复压入暂停原因。
	_overlays.register_overlay(
		"garrison", _settlement_garrison_panel, &""
	)
	_overlays.register_overlay(
		"party_dialogue", _party_panel, GameManager.PAUSE_REASON_UI_PANEL
	)
	_overlays.register_overlay(
		"party_manage", _party_manage_panel, GameManager.PAUSE_REASON_UI_PANEL
	)
	_overlays.register_overlay(
		"inventory", _inventory_panel, GameManager.PAUSE_REASON_UI_PANEL
	)
	_overlays.register_overlay(
		"encounter", _encounter_panel, GameManager.PAUSE_REASON_ENCOUNTER_DIALOGUE
	)
	_overlays.register_overlay(
		"encounter_dialogue",
		_encounter_dialogue_panel,
		GameManager.PAUSE_REASON_ENCOUNTER_DIALOGUE
	)
	_overlays.register_overlay(
		"battle_interaction",
		_battle_interaction_panel,
		GameManager.PAUSE_REASON_BATTLE_INTERACTION
	)
	_overlays.register_overlay("attack_confirm", _attack_confirm_panel)
	_overlays.register_overlay(
		"encyclopedia", _encyclopedia_panel.get_panel(), GameManager.PAUSE_REASON_UI_PANEL
	)
	_overlays.register_overlay(
		"event_center", _event_center_panel, GameManager.PAUSE_REASON_UI_PANEL
	)
	_overlays.register_overlay(
		"family", _family_panel, GameManager.PAUSE_REASON_UI_PANEL
	)
	_overlays.register_overlay(
		"kingdom", _kingdom_panel, GameManager.PAUSE_REASON_UI_PANEL
	)
	_overlays.register_overlay(
		"event_detail", _event_detail_dialog, GameManager.PAUSE_REASON_UI_PANEL
	)
	_overlays.register_overlay("market", _market_panel)
	_overlays.register_overlay("prisoner_sale", _prisoner_sale_panel)
	_overlays.register_overlay("mercenary_recruit", _mercenary_recruit_panel)


## 暂停提示只读取 TimeManager 的实际有效倍率；基础暂停与 UI 暂停都会显示。
func _build_pause_tip() -> void:
	_pause_tip_label = _make_label("已暂停", 18)
	_pause_tip_label.name = "WorldPausedTip"
	_pause_tip_label.anchor_left = 0.5
	_pause_tip_label.anchor_right = 0.5
	_pause_tip_label.offset_left = -140.0
	_pause_tip_label.offset_right = 140.0
	# 时间控制按钮位于中上方 54–84；暂停提示紧随其后，仍保持水平居中。
	_pause_tip_label.offset_top = PAUSE_TIP_TOP
	_pause_tip_label.offset_bottom = PAUSE_TIP_TOP + PAUSE_TIP_HEIGHT
	_pause_tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 琥珀色 #D97706，加描边保证浅色地图上仍清晰可读。
	_pause_tip_label.add_theme_color_override("font_color", Color("#D97706"))
	_pause_tip_label.add_theme_color_override("font_outline_color", Color(0.16, 0.10, 0.02, 0.9))
	_pause_tip_label.add_theme_constant_override("outline_size", 4)
	# 系统字体无独立粗体字重，用 FontVariation 加粗到半粗体。
	var semibold := FontVariation.new()
	semibold.base_font = UiTheme.create().default_font
	semibold.variation_embolden = 0.6
	_pause_tip_label.add_theme_font_override("font", semibold)
	_pause_tip_label.visible = false
	_ui_root.add_child(_pause_tip_label)


func _build_top_bar() -> void:
	var top_bar := PanelContainer.new()
	top_bar.name = "TopBar"
	top_bar.anchor_right = 1.0
	top_bar.offset_bottom = 48.0
	_ui_root.add_child(top_bar)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	top_bar.add_child(margin)

	# 中/右独立锚定区：世界时间与昼夜窗口始终位于屏幕水平中心，
	# 不会被右侧功能按钮推离中心；状态面板独立位于顶栏下方。
	var content := Control.new()
	content.name = "TopBarContent"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(content)

	# 左上角状态区独立成面板（两行四列），不占用顶栏世界时间与设置入口的位置。
	# 昼夜窗口保持屏幕水平中心；日期区紧贴其左侧，昼夜状态区紧贴其右侧。
	# 左右两侧都使用容器承载文本，避免为单个文本写死屏幕坐标。
	var center := HBoxContainer.new()
	center.name = "TopBarCenter"
	center.anchor_left = 0.5
	center.anchor_right = 0.5
	center.anchor_bottom = 1.0
	center.offset_left = -340.0
	center.offset_right = -TOP_BAR_CLOCK_SIZE * 0.5 - TOP_BAR_CLOCK_TEXT_GAP
	center.alignment = BoxContainer.ALIGNMENT_END
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(center)

	_world_time_label = _make_label("", 15)
	_world_time_label.name = "WorldTimeLabel"
	_world_time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_world_time_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	center.add_child(_world_time_label)

	_day_night_clock = DayNightClockScript.new()
	_day_night_clock.name = "DayNightClock"
	_day_night_clock.anchor_left = 0.5
	_day_night_clock.anchor_right = 0.5
	_day_night_clock.anchor_top = 0.5
	_day_night_clock.anchor_bottom = 0.5
	_day_night_clock.offset_left = -TOP_BAR_CLOCK_SIZE * 0.5
	_day_night_clock.offset_right = TOP_BAR_CLOCK_SIZE * 0.5
	_day_night_clock.offset_top = -TOP_BAR_CLOCK_SIZE * 0.5
	_day_night_clock.offset_bottom = TOP_BAR_CLOCK_SIZE * 0.5
	content.add_child(_day_night_clock)

	# 状态区只在贴图右侧占用固定宽度，内部文本左对齐，保持与日期同一水平中线。
	var period_box := HBoxContainer.new()
	period_box.name = "DayNightPeriodBox"
	period_box.anchor_left = 0.5
	period_box.anchor_right = 0.5
	period_box.anchor_top = 0.5
	period_box.anchor_bottom = 0.5
	period_box.offset_left = TOP_BAR_CLOCK_SIZE * 0.5 + TOP_BAR_CLOCK_TEXT_GAP
	period_box.offset_right = TOP_BAR_CLOCK_SIZE * 0.5 + TOP_BAR_CLOCK_TEXT_GAP + 120.0
	period_box.offset_top = -12.0
	period_box.offset_bottom = 12.0
	period_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	period_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(period_box)

	_day_night_period_label = _make_label("", 15)
	_day_night_period_label.name = "DayNightPeriodLabel"
	_day_night_period_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_day_night_period_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_day_night_period_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	period_box.add_child(_day_night_period_label)

	var right := HBoxContainer.new()
	right.name = "TopBarRight"
	right.anchor_left = 1.0
	right.anchor_right = 1.0
	right.anchor_bottom = 1.0
	right.offset_left = -600.0
	right.alignment = BoxContainer.ALIGNMENT_END
	right.add_theme_constant_override("separation", 4)
	content.add_child(right)

	var event_button := _make_top_bar_button("事件", "EventCenterButton")
	event_button.tooltip_text = "查看已接取任务与待处理事项"
	event_button.pressed.connect(_on_event_center_pressed)
	right.add_child(event_button)

	var party_button := _make_top_bar_button("部队", "PartyButton")
	party_button.tooltip_text = "查看玩家部队与士兵详情"
	party_button.pressed.connect(_on_party_manage_pressed)
	right.add_child(party_button)

	var family_button := _make_top_bar_button("家族", "FamilyButton")
	family_button.tooltip_text = "查看家族贵族与封地"
	family_button.pressed.connect(_on_family_pressed)
	right.add_child(family_button)

	_kingdom_button = _make_top_bar_button("王国", "KingdomButton")
	_kingdom_button.tooltip_text = "尚未加入或建立王国"
	_kingdom_button.disabled = true
	_kingdom_button.pressed.connect(_on_kingdom_pressed)
	right.add_child(_kingdom_button)

	var inventory_button := _make_top_bar_button("背包", "InventoryButton")
	inventory_button.tooltip_text = "查看玩家金币与持有物品"
	inventory_button.pressed.connect(_on_inventory_pressed)
	right.add_child(inventory_button)

	var encyclopedia_button := _make_top_bar_button("百科", "EncyclopediaButton")
	encyclopedia_button.tooltip_text = "查看王国、家族、地点与敌对势力"
	encyclopedia_button.pressed.connect(_on_encyclopedia_pressed)
	right.add_child(encyclopedia_button)

	# 保存与主菜单入口合并为设置弹窗，右上角只保留一个入口。
	var settings_button := _make_top_bar_button("设置", "SettingsButton")
	settings_button.tooltip_text = "打开设置（快捷键 ESC）"
	settings_button.pressed.connect(_on_settings_pressed)
	right.add_child(settings_button)


## 左上角两行状态面板：金币/士兵/移速/视野 + 食物/草料/声望/生命。
## 使用四列 GridContainer，保证两行逐列对齐，不依赖硬编码坐标。
func _build_top_info_panel() -> void:
	_top_info_panel = PanelContainer.new()
	_top_info_panel.name = "TopInfoPanel"
	_top_info_panel.anchor_left = 0.0
	_top_info_panel.anchor_top = 0.0
	_top_info_panel.offset_left = TOP_INFO_PANEL_OFFSET.x
	_top_info_panel.offset_top = TOP_INFO_PANEL_OFFSET.y
	_ui_root.add_child(_top_info_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_top_info_panel.add_child(margin)

	_top_info_grid = GridContainer.new()
	_top_info_grid.name = "TopInfoGrid"
	_top_info_grid.columns = TOP_INFO_COLUMNS
	_top_info_grid.add_theme_constant_override(
		"h_separation", TOP_INFO_ENTRY_SEPARATION
	)
	_top_info_grid.add_theme_constant_override(
		"v_separation", TOP_INFO_ROW_SEPARATION
	)
	_top_info_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(_top_info_grid)

	# 第一行。
	_money_label = _add_top_info_entry(
		_top_info_grid, TOP_INFO_ICON_GOLD_PATH, "MoneyLabel", "0"
	)
	_top_party_troop_label = _add_top_info_entry(
		_top_info_grid, TOP_INFO_ICON_TROOP_PATH, "PartySizeLabel", "0"
	)
	_party_speed_label = _add_top_info_entry(
		_top_info_grid, TOP_INFO_ICON_SPEED_PATH, "PartySpeedLabel", "0.0"
	)
	_vision_label = _add_top_info_entry(
		_top_info_grid, TOP_INFO_ICON_VISION_PATH, "VisionLabel", "0"
	)
	# 第二行。
	_food_label = _add_top_info_entry(
		_top_info_grid, _get_item_icon_path(SupplyManager.BREAD_ID), "FoodLabel", "0"
	)
	_fodder_label = _add_top_info_entry(
		_top_info_grid, _get_item_icon_path(SupplyManager.FODDER_ID), "FodderLabel", "0"
	)
	_player_prestige_label = _add_top_info_entry(
		_top_info_grid, TOP_INFO_ICON_PRESTIGE_PATH, "PlayerPrestigeLabel", "0"
	)
	_player_hp_label = _add_top_info_entry(
		_top_info_grid, TOP_INFO_ICON_HP_PATH, "PlayerHpLabel", "—"
	)
	_apply_top_info_layout()
	_top_info_panel.reset_size()


## 中上方时间控制：三个按钮横向排列、整体水平居中，位于世界时间下方。
func _build_time_controls() -> void:
	_time_controls = HBoxContainer.new()
	_time_controls.name = "TimeControls"
	_time_controls.anchor_left = 0.5
	_time_controls.anchor_right = 0.5
	_time_controls.offset_left = -108.0
	_time_controls.offset_right = 108.0
	_time_controls.offset_top = TIME_CONTROLS_TOP
	_time_controls.offset_bottom = TIME_CONTROLS_TOP + TIME_CONTROLS_HEIGHT
	_time_controls.alignment = BoxContainer.ALIGNMENT_CENTER
	_time_controls.add_theme_constant_override("separation", 8)
	_ui_root.add_child(_time_controls)

	_pause_button = _make_top_bar_button("暂停", "PauseButton")
	_pause_button.tooltip_text = "暂停（快捷键 1）"
	_pause_button.toggle_mode = true
	_pause_button.pressed.connect(_on_pause_pressed)
	_time_controls.add_child(_pause_button)
	_time_buttons.append(_pause_button)

	_speed_one_button = _make_top_bar_button("1x", "SpeedOneButton")
	_speed_one_button.tooltip_text = "1 倍速（快捷键 2）"
	_speed_one_button.toggle_mode = true
	_speed_one_button.pressed.connect(_on_speed_one_pressed)
	_time_controls.add_child(_speed_one_button)
	_time_buttons.append(_speed_one_button)

	_speed_two_button = _make_top_bar_button("2x", "SpeedTwoButton")
	_speed_two_button.tooltip_text = "2 倍速（快捷键 3）"
	_speed_two_button.toggle_mode = true
	_speed_two_button.pressed.connect(_on_speed_two_pressed)
	_time_controls.add_child(_speed_two_button)
	_time_buttons.append(_speed_two_button)


## 顶栏状态项按视口宽度统一切换尺寸：宽屏保持 40×40，窄屏压缩为 30×30。
## 只调整图标/字号/间距，不改节点层级、数值来源或悬浮交互。
func _apply_top_info_layout() -> void:
	if _top_info_grid == null:
		return
	var wide_layout: bool = true
	if is_inside_tree():
		wide_layout = get_viewport_rect().size.x >= TOP_INFO_WIDE_MIN_WIDTH
	var icon_size: Vector2 = TOP_INFO_ICON_SIZE if wide_layout \
		else TOP_INFO_ICON_SIZE_COMPACT
	var font_size: int = TOP_INFO_FONT_SIZE if wide_layout \
		else TOP_INFO_FONT_SIZE_COMPACT
	var icon_gap: int = TOP_INFO_ICON_TEXT_GAP if wide_layout \
		else TOP_INFO_ICON_TEXT_GAP_COMPACT
	var entry_separation: int = TOP_INFO_ENTRY_SEPARATION if wide_layout \
		else TOP_INFO_ENTRY_SEPARATION_COMPACT
	var row_separation: int = TOP_INFO_ROW_SEPARATION if wide_layout \
		else TOP_INFO_ROW_SEPARATION_COMPACT
	_top_info_grid.add_theme_constant_override("h_separation", entry_separation)
	_top_info_grid.add_theme_constant_override("v_separation", row_separation)
	for child: Node in _top_info_grid.get_children():
		var entry := child as HBoxContainer
		if entry == null:
			continue
		entry.add_theme_constant_override("separation", icon_gap)
		var icon := entry.get_child(0) as TextureRect \
			if entry.get_child_count() > 0 else null
		if icon != null:
			icon.custom_minimum_size = icon_size
			icon.size = icon_size
		var label := entry.get_child(1) as Label \
			if entry.get_child_count() > 1 else null
		if label != null:
			label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(font_size))
	# 网格宽度贴合实际内容；面板尺寸随内容变化，不写死宽高。
	_top_info_grid.reset_size()
	if _top_info_panel != null:
		_top_info_panel.reset_size()


## 物品图标路径来自 Data/Items 的 ItemConfig；缺失时返回空字符串使用占位。
func _get_item_icon_path(item_id: String) -> String:
	if _context == null or _context.item_manager == null:
		return ""
	var config := _context.item_manager.get_item_config(item_id)
	return config.get_icon_path() if config != null else ""


# ---------------------------------------------------------------------------
# 主界面事件中心
# ---------------------------------------------------------------------------


func _build_event_center_panel() -> void:
	_event_center_panel = EventCenterPanelScript.new()
	_event_center_panel.name = "EventCenterOverlay"
	_event_center_panel.visible = false
	_event_center_panel.closed.connect(_on_event_center_closed)
	_ui_root.add_child(_event_center_panel)
	_event_center_panel.setup(_context)


func open_event_center() -> bool:
	if _context == null or _event_center_panel == null:
		return false
	if _event_center_panel.visible or _battle_transition_started:
		return false
	# 建筑信息面板打开时仍允许查看事件；时间控制保持禁用。
	if _has_open_modal(true):
		return false
	_overlays.acquire_pause("event_center")
	_event_center_panel.open()
	_set_time_buttons_enabled(false)
	_update_time_ui()
	return true


func close_event_center() -> void:
	if _event_center_panel != null and _event_center_panel.visible:
		_event_center_panel.close()


func _on_event_center_pressed() -> void:
	open_event_center()


func _on_event_center_closed() -> void:
	_overlays.release_pause("event_center")
	_refresh_time_buttons()
	_update_time_ui()


func _refresh_event_center_if_needed() -> void:
	if _event_center_panel != null and _event_center_panel.visible:
		_event_center_panel.refresh_if_needed()


func get_event_center_panel():
	return _event_center_panel


# ---------------------------------------------------------------------------
# 家族管理面板
# ---------------------------------------------------------------------------


func _build_family_panel() -> void:
	_family_panel = FamilyPanelScript.new()
	_family_panel.name = "FamilyOverlay"
	_family_panel.visible = false
	_family_panel.closed.connect(_on_family_closed)
	_family_panel.settlement_selected.connect(_on_family_settlement_selected)
	_ui_root.add_child(_family_panel)
	_family_panel.setup(_context)


func open_family_panel() -> bool:
	if _context == null or _family_panel == null:
		return false
	if _family_panel.visible or _battle_transition_started:
		return false
	if _has_open_modal(true):
		return false
	_overlays.acquire_pause("family")
	_family_panel.open()
	_set_time_buttons_enabled(false)
	_update_time_ui()
	return true


func close_family_panel() -> void:
	if _family_panel != null and _family_panel.visible:
		_family_panel.close()


func _on_family_pressed() -> void:
	open_family_panel()


func _on_family_closed() -> void:
	_overlays.release_pause("family")
	_refresh_time_buttons()
	_update_time_ui()


func _on_family_settlement_selected(settlement_id: String) -> void:
	if focus_settlement_on_map(settlement_id):
		close_family_panel()


func _refresh_family_panel_if_needed() -> void:
	if _family_panel != null and _family_panel.visible:
		_family_panel.refresh_if_needed()


func get_family_panel():
	return _family_panel


# ---------------------------------------------------------------------------
# 王国系统（家族 / 王国政策 / 外交）
# ---------------------------------------------------------------------------


func _build_kingdom_panel() -> void:
	_kingdom_panel = KingdomPanelScript.new()
	_kingdom_panel.name = "KingdomOverlay"
	_kingdom_panel.visible = false
	_kingdom_panel.closed.connect(_on_kingdom_closed)
	_ui_root.add_child(_kingdom_panel)
	_kingdom_panel.setup(_context)


## 入口状态只依赖玩家家族所属的有效王国，不读取按钮或 UI 状态。
func _update_kingdom_entry_state() -> void:
	if _kingdom_button == null or _context == null:
		return
	var kingdom := _context.get_player_kingdom()
	var enabled: bool = kingdom != null
	if _kingdom_button.disabled == enabled:
		_kingdom_button.disabled = not enabled
	_kingdom_button.tooltip_text = (
		"进入王国系统（%s）" % kingdom.kingdom_name if enabled
		else "尚未加入或建立王国"
	)


func open_kingdom_system() -> bool:
	if _context == null or _kingdom_panel == null:
		return false
	if _context.get_player_kingdom() == null:
		return false
	if _kingdom_panel.visible or _battle_transition_started:
		return false
	if _has_open_modal(true):
		return false
	_overlays.acquire_pause("kingdom")
	_kingdom_panel.open()
	_set_time_buttons_enabled(false)
	_update_time_ui()
	return true


func close_kingdom_system() -> void:
	if _kingdom_panel != null and _kingdom_panel.visible:
		_kingdom_panel.close()


func _on_kingdom_pressed() -> void:
	open_kingdom_system()


func _on_kingdom_closed() -> void:
	_overlays.release_pause("kingdom")
	_refresh_time_buttons()
	_update_time_ui()


func _refresh_kingdom_panel_if_needed() -> void:
	if _kingdom_panel != null and _kingdom_panel.visible:
		_kingdom_panel.refresh_if_needed()


func get_kingdom_panel():
	return _kingdom_panel


## 把镜头定位到地点；复用大地图自由镜头与边界限制，不改变玩家部队。
func focus_settlement_on_map(settlement_id: String) -> bool:
	if _context == null or settlement_id.is_empty():
		return false
	var settlement := _context.settlement_manager.get_settlement(settlement_id)
	if settlement == null:
		return false
	_camera_mode = CameraMode.FREE_CAMERA
	camera.position = _clamp_camera_position(settlement.world_position)
	return true


# ---------------------------------------------------------------------------
# 右侧可操作事件框与详情弹窗
# ---------------------------------------------------------------------------


## 右侧底部独立 DEBUG 面板；默认折叠，不登记覆盖层、不暂停世界。
func _build_debug_panel() -> void:
	_debug_panel = WorldMapDebugPanelScript.new()
	_debug_panel.name = "WorldMapDebugPanel"
	_ui_root.add_child(_debug_panel)
	_debug_panel.setup()
	_debug_panel.full_vision_toggled.connect(_on_debug_full_vision_toggled)
	_debug_panel.teleport_toggled.connect(_on_debug_teleport_toggled)
	_debug_panel.set_full_vision_enabled(_debug_full_vision)
	_debug_panel.set_teleport_enabled(_debug_teleport_enabled)


func _on_debug_full_vision_toggled(enabled: bool) -> void:
	_debug_full_vision = enabled


func _on_debug_teleport_toggled(enabled: bool) -> void:
	_debug_teleport_enabled = enabled


func _build_event_feed() -> void:
	_event_feed = EventFeedScript.new()
	_event_feed.name = "EventFeed"
	_event_feed.visible = false
	_event_feed.event_selected.connect(_on_event_feed_selected)
	_ui_root.add_child(_event_feed)
	_event_feed.setup(_context)


## 右侧镜头缩放指示条：紧贴屏幕右缘并垂直居中；右侧事件框高度已限制在
## 指示条上方，二者不重叠。鼠标事件全部穿透，不参与地图点击与悬浮。
func _build_camera_zoom_indicator() -> void:
	_camera_zoom_indicator = CameraZoomIndicatorScript.new()
	_camera_zoom_indicator.name = "CameraZoomIndicator"
	_ui_root.add_child(_camera_zoom_indicator)
	_camera_zoom_indicator.setup(
		camera,
		CAMERA_ZOOM_MIN,
		CAMERA_ZOOM_MAX
	)


## 屏幕上方中央的重要事件提示；组件自行订阅 EventBus，主脚本不堆积提示逻辑。
func _build_important_event_banner() -> void:
	_important_event_banner = ImportantEventBanner.new()
	_important_event_banner.name = "ImportantEventBanner"
	_ui_root.add_child(_important_event_banner)
	_important_event_banner.setup(_context)


func get_important_event_banner():
	return _important_event_banner


func _build_event_detail_dialog() -> void:
	_event_detail_dialog = EventDetailDialogScript.new()
	_event_detail_dialog.name = "EventDetailOverlay"
	_event_detail_dialog.visible = false
	_event_detail_dialog.closed.connect(_on_event_detail_closed)
	_ui_root.add_child(_event_detail_dialog)
	_event_detail_dialog.setup(_context)


func get_event_feed():
	return _event_feed


func get_camera_zoom_indicator():
	return _camera_zoom_indicator


func get_event_detail_dialog():
	return _event_detail_dialog


func _on_event_feed_selected(event_id: String) -> void:
	if _context == null or _event_detail_dialog == null:
		return
	if _battle_transition_started or _has_open_modal(true):
		return
	if not _event_detail_dialog.open(event_id):
		return
	_overlays.acquire_pause("event_detail")
	_set_time_buttons_enabled(false)
	_update_time_ui()


func _on_event_detail_closed() -> void:
	_overlays.release_pause("event_detail")
	_refresh_time_buttons()
	_update_time_ui()
	if _event_feed != null:
		_event_feed.refresh(true)


func _refresh_event_feed_if_needed() -> void:
	if _event_feed != null:
		# 信息面板打开期间只抑制显示，事件数据与剩余时间完全不受影响。
		_event_feed.set_suppressed(_is_any_info_panel_open())
		_event_feed.refresh_if_needed()
	if _event_detail_dialog != null:
		_event_detail_dialog.refresh_if_needed()


## 左侧被俘状态栏：只展示 CaptivityManager/UnitData 的只读状态。
## 不属于模态面板，不暂停世界，时间倍率切换仍然可用。
func _build_captive_panel() -> void:
	_captive_panel = PanelContainer.new()
	_captive_panel.name = "CaptiveStatusPanel"
	_captive_panel.visible = false
	_captive_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_captive_panel.anchor_top = 0.5
	_captive_panel.anchor_bottom = 0.5
	_captive_panel.offset_left = 20.0
	_captive_panel.offset_top = -120.0
	_captive_panel.offset_right = 360.0
	_captive_panel.offset_bottom = 120.0
	_ui_root.add_child(_captive_panel)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	_captive_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	_captive_title_label = _make_label("被俘", 22)
	_captive_title_label.name = "CaptiveTitleLabel"
	_captive_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_captive_title_label)

	column.add_child(HSeparator.new())

	_captive_captor_label = _make_label("", 14)
	_captive_captor_label.name = "CaptiveCaptorLabel"
	_captive_captor_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_captive_captor_label)

	_captive_hp_label = _make_label("", 14)
	_captive_hp_label.name = "CaptiveHpLabel"
	column.add_child(_captive_hp_label)

	var tip := _make_label("生命值按世界时间恢复；满血后将定期尝试逃脱。", 12)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.modulate = Color(1.0, 0.86, 0.55)
	column.add_child(tip)


func _build_settlement_panel() -> void:
	_settlement_panel = PanelContainer.new()
	_settlement_panel.name = "SettlementPanel"
	_settlement_panel.visible = false
	_settlement_panel.anchor_top = 0.5
	_settlement_panel.anchor_bottom = 0.5
	_settlement_panel.offset_left = 20.0
	_settlement_panel.offset_top = -SETTLEMENT_PANEL_SIZE.y * 0.5
	_settlement_panel.offset_right = 20.0 + SETTLEMENT_PANEL_SIZE.x
	_settlement_panel.offset_bottom = SETTLEMENT_PANEL_SIZE.y * 0.5
	_settlement_panel.visibility_changed.connect(
		_on_settlement_panel_visibility_changed
	)
	_ui_root.add_child(_settlement_panel)
	var viewport := get_viewport()
	if viewport != null and not viewport.size_changed.is_connected(
		_layout_settlement_panel
	):
		viewport.size_changed.connect(_layout_settlement_panel)
	_layout_settlement_panel()

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	_settlement_panel.add_child(margin)

	# 地点信息面板禁止任何滚动条：内容由面板高度完整承载，
	# 内容增多时 `_layout_settlement_panel` 增高面板。
	var column := VBoxContainer.new()
	column.name = "SettlementInfoView"
	column.add_theme_constant_override("separation", 10)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_child(column)
	_settlement_info_view = column

	# 酒馆内容与城镇信息共用同一个 PanelContainer；切换时只改可见性，
	# 不改变窗口位置、尺寸，也不创建第二个弹窗。
	_settlement_tavern_host = Control.new()
	_settlement_tavern_host.name = "SettlementTavernHost"
	_settlement_tavern_host.visible = false
	_settlement_tavern_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(_settlement_tavern_host)

	# 驻扎部队位于地点名称上方，使用流式布局自动换行，不覆盖名称。
	_settlement_stationed_box = HFlowContainer.new()
	_settlement_stationed_box.name = "SettlementStationedBox"
	_settlement_stationed_box.alignment = FlowContainer.ALIGNMENT_CENTER
	_settlement_stationed_box.add_theme_constant_override(
		"h_separation", STATIONED_ENTRY_SEPARATION
	)
	_settlement_stationed_box.add_theme_constant_override("v_separation", 6)
	_settlement_stationed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_settlement_stationed_box)

	_settlement_name_label = _make_label("", 24)
	_settlement_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_settlement_name_label)

	_settlement_type_label = _make_label("", 16)
	_settlement_type_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_settlement_type_label)

	column.add_child(HSeparator.new())

	var population_row := MapUiKitScript.make_icon_value_row(
		MapUiKitScript.ICON_POPULATION_PATH,
		"",
		SETTLEMENT_STAT_ICON_SIZE,
		15,
		"SettlementPopulationLabel"
	)
	population_row.name = "SettlementPopulationRow"
	population_row.mouse_filter = Control.MOUSE_FILTER_STOP
	population_row.mouse_default_cursor_shape = Control.CURSOR_HELP
	_apply_settlement_stat_icon(population_row)
	population_row.mouse_entered.connect(
		_on_settlement_stat_hover.bind("population", true, population_row)
	)
	population_row.mouse_exited.connect(
		_on_settlement_stat_hover.bind("population", false, population_row)
	)
	column.add_child(population_row)
	_settlement_population_label = population_row.get_meta(
		"value_label"
	) as Label

	var prosperity_row := MapUiKitScript.make_icon_value_row(
		MapUiKitScript.ICON_PROSPERITY_PATH,
		"",
		SETTLEMENT_STAT_ICON_SIZE,
		15,
		"SettlementProsperityLabel"
	)
	prosperity_row.name = "SettlementProsperityRow"
	prosperity_row.mouse_filter = Control.MOUSE_FILTER_STOP
	prosperity_row.mouse_default_cursor_shape = Control.CURSOR_HELP
	_apply_settlement_stat_icon(prosperity_row)
	prosperity_row.mouse_entered.connect(
		_on_settlement_stat_hover.bind("prosperity", true, prosperity_row)
	)
	prosperity_row.mouse_exited.connect(
		_on_settlement_stat_hover.bind("prosperity", false, prosperity_row)
	)
	column.add_child(prosperity_row)
	_settlement_prosperity_label = prosperity_row.get_meta(
		"value_label"
	) as Label

	var food_row := MapUiKitScript.make_icon_value_row(
		MapUiKitScript.ICON_FOOD_PATH,
		"",
		SETTLEMENT_STAT_ICON_SIZE,
		15,
		"SettlementFoodLabel"
	)
	food_row.name = "SettlementFoodRow"
	food_row.mouse_filter = Control.MOUSE_FILTER_STOP
	food_row.mouse_default_cursor_shape = Control.CURSOR_HELP
	_apply_settlement_stat_icon(food_row)
	food_row.mouse_entered.connect(
		_on_settlement_stat_hover.bind("food", true, food_row)
	)
	food_row.mouse_exited.connect(
		_on_settlement_stat_hover.bind("food", false, food_row)
	)
	column.add_child(food_row)
	_settlement_food_row = food_row
	_settlement_food_label = food_row.get_meta("value_label") as Label

	_settlement_tax_label = _make_label("", 15)
	_settlement_tax_label.name = "SettlementTaxLabel"
	column.add_child(_settlement_tax_label)

	_settlement_fief_label = _make_label("", 15)
	_settlement_fief_label.name = "SettlementFiefLabel"
	column.add_child(_settlement_fief_label)

	_settlement_recruit_status_label = _make_label("", 13)
	_settlement_recruit_status_label.name = "SettlementRecruitStatusLabel"
	_settlement_recruit_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_settlement_recruit_status_label.modulate = Color(1.0, 0.86, 0.55)
	column.add_child(_settlement_recruit_status_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)

	_settlement_recruit_button = _make_button(
		"征召采邑", "SettlementRecruitFiefButton"
	)
	_settlement_recruit_button.visible = false
	_settlement_recruit_button.custom_minimum_size = Vector2(0.0, 36.0)
	_settlement_recruit_button.pressed.connect(_on_settlement_recruit_pressed)
	column.add_child(_settlement_recruit_button)

	_settlement_garrison_button = _make_button(
		"管理驻军", "SettlementGarrisonButton"
	)
	_settlement_garrison_button.visible = false
	_settlement_garrison_button.custom_minimum_size = Vector2(0.0, 36.0)
	_settlement_garrison_button.pressed.connect(_on_settlement_garrison_pressed)
	column.add_child(_settlement_garrison_button)

	_settlement_market_button = _make_button("交易市场", "SettlementMarketButton")
	_settlement_market_button.custom_minimum_size = Vector2(0.0, 36.0)
	_settlement_market_button.visible = false
	_settlement_market_button.pressed.connect(_on_settlement_market_pressed)
	column.add_child(_settlement_market_button)

	_settlement_tavern_button = _make_button("进入酒馆", "SettlementTavernButton")
	_settlement_tavern_button.custom_minimum_size = Vector2(0.0, 36.0)
	_settlement_tavern_button.visible = false
	_settlement_tavern_button.pressed.connect(_on_settlement_tavern_pressed)
	column.add_child(_settlement_tavern_button)

	_settlement_enter_button = _make_button("进入村庄", "SettlementEnterButton")
	_settlement_enter_button.custom_minimum_size = Vector2(0.0, 36.0)
	_settlement_enter_button.visible = false
	_settlement_enter_button.pressed.connect(_on_settlement_enter_pressed)
	column.add_child(_settlement_enter_button)

	var leave_button := _make_button("离开地点", "SettlementLeaveButton")
	leave_button.custom_minimum_size = Vector2(0.0, 36.0)
	leave_button.pressed.connect(_on_settlement_leave_pressed)
	column.add_child(leave_button)


## 地点面板纵向定位：面板不使用滚动条，高度随内容增长，仅受视口高度约束。
## 面板变高时可能覆盖左下角日志，但面板绘制在日志之上，且日志在面板
## 打开期间不接收鼠标交互。
func _layout_settlement_panel() -> void:
	if _settlement_panel == null:
		return
	var viewport_size: Vector2 = get_viewport_rect().size
	if viewport_size.y <= 1.0:
		return
	var content_height: float = 0.0
	if _settlement_info_view != null and _settlement_info_view.visible:
		# 上下 MarginContainer 各 18px；内容由面板高度完整承载。
		content_height = _settlement_info_view.get_combined_minimum_size().y + 36.0
	# 正常内容高度优先完整展示；只有视口本身放不下时才约束到屏幕内。
	var available_height: float = maxf(
		240.0, viewport_size.y - SETTLEMENT_PANEL_TOP_MARGIN * 2.0
	)
	var panel_height: float = minf(
		maxf(SETTLEMENT_PANEL_SIZE.y, content_height),
		available_height
	)
	var top: float = (viewport_size.y - panel_height) * 0.5
	top = maxf(top, SETTLEMENT_PANEL_TOP_MARGIN)
	var center_y: float = viewport_size.y * 0.5
	_settlement_panel.offset_top = top - center_y
	_settlement_panel.offset_bottom = top + panel_height - center_y


## 人口/繁荣度图标按 PNG 非透明区域缩放，避免透明留白压缩图标主体。
func _apply_settlement_stat_icon(row: Control) -> void:
	if row == null or row.get_child_count() == 0:
		return
	var icon := row.get_child(0) as TextureRect
	if icon == null or icon.texture == null:
		return
	var display_size: int = int(round(SETTLEMENT_STAT_ICON_SIZE))
	var texture: Texture2D = TextureRegion.get_square_icon_texture(
		icon.texture, display_size
	)
	if texture != null:
		icon.texture = texture
	icon.custom_minimum_size = Vector2(display_size, display_size)
	icon.size = icon.custom_minimum_size


func _on_settlement_panel_visibility_changed() -> void:
	var open: bool = _settlement_panel != null and _settlement_panel.visible
	if _world_log_panel != null:
		# 地点信息面板打开期间，左下日志暂时不接收鼠标交互；
		# 关闭面板后恢复原有展开/收起能力与日志内容。
		_world_log_panel.set_interaction_enabled(not open)
	if not open:
		_hide_stationed_tooltip()
		_hide_settlement_stat_tooltip()


func _build_garrison_panel() -> void:
	_settlement_garrison_panel = GarrisonManagementPanelScript.new()
	_settlement_garrison_panel.name = "GarrisonManagementOverlay"
	_settlement_garrison_panel.visible = false
	_settlement_garrison_panel.closed.connect(_on_garrison_closed)
	_settlement_garrison_panel.changed.connect(_on_garrison_changed)
	_ui_root.add_child(_settlement_garrison_panel)
	_settlement_garrison_panel.setup(_context)


## 只有城堡所属家族成员能看到“管理驻军”；权限由 GarrisonManager 统一判断。
func _on_settlement_garrison_pressed() -> void:
	if _context == null or _settlement_garrison_panel == null:
		return
	var settlement := _context.settlement_manager.get_settlement(
		_settlement_latch_id
	)
	if settlement == null:
		return
	if not _context.garrison_manager.can_manage_garrison(
		settlement, _context.player_house_id
	):
		return
	if not _settlement_garrison_panel.open(settlement):
		return
	_settlement_panel.visible = false
	_set_time_buttons_enabled(false)
	_update_time_ui()


func _on_garrison_closed() -> void:
	if _context == null:
		return
	var settlement := _context.settlement_manager.get_settlement(
		_settlement_latch_id
	)
	if settlement == null:
		_overlays.release_pause("settlement")
		_refresh_time_buttons()
		_update_time_ui()
		return
	_settlement_panel.visible = true
	_refresh_settlement_info(settlement)
	_set_time_buttons_enabled(false)
	_update_time_ui()


func _on_garrison_changed() -> void:
	# 调动由 GarrisonManager 原子完成；这里只触发下一帧只读显示刷新。
	_update_top_info()


func _build_party_dialogue_panel() -> void:
	_party_panel = PanelContainer.new()
	_party_panel.name = "PartyDialoguePanel"
	_party_panel.visible = false
	_apply_bottom_dialogue_layout(_party_panel, PARTY_DIALOGUE_PANEL_HEIGHT)
	_party_panel.add_theme_stylebox_override(
		"panel", DialoguePanelScript.make_panel_style()
	)
	_ui_root.add_child(_party_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	_party_panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	margin.add_child(row)

	_party_portrait = EncounterPortrait.new()
	_party_portrait.name = "PartyPortrait"
	_party_portrait.custom_minimum_size = NPC_DIALOGUE_PORTRAIT_SIZE
	_party_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_party_portrait.setup(_context.unit_manager)
	# 与小地图 NPC 对话一致：半身像放大只作用于画框内容。
	_party_portrait.configure_preview(
		NPC_DIALOGUE_PORTRAIT_SIZE, 0.0, true, PARTY_PORTRAIT_CONTENT_OFFSET_Y
	)
	# 对话头像隐藏武器与坐骑；只改变展示，不修改部队装备/骑乘数据。
	_party_portrait.set_hide_weapon(true)
	_party_portrait.set_hide_mount(true)
	row.add_child(_party_portrait)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)

	_party_name_label = _make_label("", 24)
	_party_name_label.name = "PartyNameLabel"
	column.add_child(_party_name_label)

	_party_faction_label = _make_label("", 15)
	_party_faction_label.name = "PartyFactionLabel"
	column.add_child(_party_faction_label)

	_party_troop_label = _make_label("", 15)
	_party_troop_label.name = "PartyTroopLabel"
	column.add_child(_party_troop_label)

	# 对话文本与交互按钮共用一个内层边框容器，明确视觉分组；
	# 容器只负责外观，点击/悬浮仍由内部按钮处理。
	var group := PanelContainer.new()
	group.name = "PartyDialogueGroup"
	group.mouse_filter = Control.MOUSE_FILTER_PASS
	group.size_flags_vertical = Control.SIZE_EXPAND_FILL
	group.add_theme_stylebox_override("panel", _make_dialogue_group_style())
	column.add_child(group)

	var group_margin := MarginContainer.new()
	group_margin.add_theme_constant_override("margin_left", 12)
	group_margin.add_theme_constant_override("margin_right", 12)
	group_margin.add_theme_constant_override("margin_top", 10)
	group_margin.add_theme_constant_override("margin_bottom", 10)
	group.add_child(group_margin)

	var group_box := VBoxContainer.new()
	group_box.name = "PartyDialogueGroupBox"
	group_box.add_theme_constant_override("separation", 6)
	group_margin.add_child(group_box)

	_party_dialogue_label = _make_label("", 16)
	_party_dialogue_label.name = "PartyDialogueTextLabel"
	_party_dialogue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_party_dialogue_label.custom_minimum_size = Vector2(0.0, 52.0)
	group_box.add_child(_party_dialogue_label)

	_party_status_label = _make_label("", 13)
	_party_status_label.name = "PartyDialogueStatus"
	_party_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_party_status_label.custom_minimum_size = Vector2(0.0, 30.0)
	group_box.add_child(_party_status_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	group_box.add_child(spacer)

	# 按钮竖向排列，与 EncounterDialoguePanel 的领主遭遇面板一致。
	var buttons := VBoxContainer.new()
	buttons.name = "PartyDialogueOptions"
	buttons.add_theme_constant_override("separation", 6)
	buttons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	group_box.add_child(buttons)

	_party_fight_button = _make_button("发起战斗", "PartyFightButton")
	_party_fight_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_party_fight_button.custom_minimum_size = Vector2(0.0, 38.0)
	_party_fight_button.pressed.connect(_on_party_fight_pressed)
	buttons.add_child(_party_fight_button)

	var leave_button := _make_button("离开", "PartyLeaveButton")
	leave_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leave_button.custom_minimum_size = Vector2(0.0, 38.0)
	leave_button.pressed.connect(_on_party_leave_pressed)
	buttons.add_child(leave_button)


## 对话文本与按钮的视觉分组边框；沿用现有大地图面板的暗底与浅金边框。
func _make_dialogue_group_style() -> StyleBoxFlat:
	return DialoguePanelScript.make_group_style()


## 主动攻击二次确认：叠加在部队对话之上，取消后直接回到原对话面板。
func _build_attack_confirm_panel() -> void:
	_attack_confirm_panel = PanelContainer.new()
	_attack_confirm_panel.name = "AttackConfirmPanel"
	_attack_confirm_panel.visible = false
	_attack_confirm_panel.anchor_left = 0.5
	_attack_confirm_panel.anchor_top = 0.5
	_attack_confirm_panel.anchor_right = 0.5
	_attack_confirm_panel.anchor_bottom = 0.5
	_attack_confirm_panel.offset_left = -280.0
	_attack_confirm_panel.offset_top = -110.0
	_attack_confirm_panel.offset_right = 280.0
	_attack_confirm_panel.offset_bottom = 110.0
	_attack_confirm_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui_root.add_child(_attack_confirm_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	_attack_confirm_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)

	_attack_confirm_label = _make_label("", 20)
	_attack_confirm_label.name = "AttackConfirmLabel"
	_attack_confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_attack_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_attack_confirm_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_attack_confirm_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	column.add_child(_attack_confirm_label)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)

	var confirm_button := _make_button("确认攻击", "ConfirmAttackButton")
	confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_button.custom_minimum_size = Vector2(0.0, 40.0)
	confirm_button.pressed.connect(_on_attack_confirm_pressed)
	buttons.add_child(confirm_button)

	var cancel_button := _make_button("取消", "CancelAttackButton")
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_button.custom_minimum_size = Vector2(0.0, 40.0)
	cancel_button.pressed.connect(_on_attack_cancel_pressed)
	buttons.add_child(cancel_button)


func _build_battle_interaction_panel() -> void:
	_battle_interaction_panel = PanelContainer.new()
	_battle_interaction_panel.name = "BattleInteractionPanel"
	_battle_interaction_panel.visible = false
	_battle_interaction_panel.anchor_top = 0.5
	_battle_interaction_panel.anchor_bottom = 0.5
	_battle_interaction_panel.offset_left = 20.0
	_battle_interaction_panel.offset_top = -150.0
	_battle_interaction_panel.offset_right = 400.0
	_battle_interaction_panel.offset_bottom = 150.0
	_ui_root.add_child(_battle_interaction_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	_battle_interaction_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var title := _make_label("遭遇战", 24)
	title.name = "BattleInteractionTitleLabel"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	_battle_interaction_summary_label = _make_label("", 15)
	_battle_interaction_summary_label.name = "BattleInteractionSummaryLabel"
	_battle_interaction_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_battle_interaction_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_battle_interaction_summary_label.custom_minimum_size = Vector2(0.0, 86.0)
	column.add_child(_battle_interaction_summary_label)

	_battle_interaction_status_label = _make_label("", 13)
	_battle_interaction_status_label.name = "BattleInteractionStatusLabel"
	_battle_interaction_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_battle_interaction_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_battle_interaction_status_label.custom_minimum_size = Vector2(0.0, 32.0)
	column.add_child(_battle_interaction_status_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	column.add_child(buttons)

	_battle_join_button = _make_button("加入战斗", "BattleJoinButton")
	_battle_join_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_battle_join_button.custom_minimum_size = Vector2(0.0, 42.0)
	_battle_join_button.pressed.connect(_on_battle_join_pressed)
	buttons.add_child(_battle_join_button)

	_battle_leave_button = _make_button("离开", "BattleLeaveButton")
	_battle_leave_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_battle_leave_button.custom_minimum_size = Vector2(0.0, 42.0)
	_battle_leave_button.pressed.connect(_on_battle_leave_pressed)
	buttons.add_child(_battle_leave_button)


## 屏幕下方的 NPC 遭遇对话：左侧领袖头像/剪影，右侧姓名、对白与动态选项。
func _build_player_encounter_panel() -> void:
	_encounter_panel = PanelContainer.new()
	_encounter_panel.name = "PlayerEncounterPanel"
	_encounter_panel.visible = false
	_apply_bottom_dialogue_layout(_encounter_panel)
	_encounter_panel.add_theme_stylebox_override(
		"panel", DialoguePanelScript.make_panel_style()
	)
	_ui_root.add_child(_encounter_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	_encounter_panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	margin.add_child(row)

	_encounter_portrait = EncounterPortrait.new()
	_encounter_portrait.name = "EncounterPortrait"
	_encounter_portrait.custom_minimum_size = NPC_DIALOGUE_PORTRAIT_SIZE
	_encounter_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_encounter_portrait.setup(_context.unit_manager)
	row.add_child(_encounter_portrait)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)

	_encounter_name_label = _make_label("", 24)
	_encounter_name_label.name = "EncounterPartyNameLabel"
	column.add_child(_encounter_name_label)

	_encounter_faction_label = _make_label("", 15)
	_encounter_faction_label.name = "EncounterFactionLabel"
	column.add_child(_encounter_faction_label)

	_encounter_troop_label = _make_label("", 15)
	_encounter_troop_label.name = "EncounterTroopLabel"
	column.add_child(_encounter_troop_label)

	_encounter_description_label = _make_label("", 17)
	_encounter_description_label.name = "EncounterDescriptionLabel"
	_encounter_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_encounter_description_label.custom_minimum_size = Vector2(0.0, 58.0)
	column.add_child(_encounter_description_label)

	_encounter_status_label = _make_label("", 13)
	_encounter_status_label.name = "EncounterStatusLabel"
	_encounter_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_encounter_status_label.custom_minimum_size = Vector2(0.0, 28.0)
	column.add_child(_encounter_status_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)

	var buttons := HBoxContainer.new()
	buttons.name = "EncounterOptions"
	buttons.add_theme_constant_override("separation", 10)
	column.add_child(buttons)

	_encounter_fight_button = _make_button("战斗", "EncounterFightButton")
	_encounter_fight_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_encounter_fight_button.custom_minimum_size = Vector2(0.0, 44.0)
	_encounter_fight_button.pressed.connect(_on_encounter_fight_pressed)
	buttons.add_child(_encounter_fight_button)

	_encounter_leave_button = _make_button("撤退", "EncounterLeaveButton")
	_encounter_leave_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_encounter_leave_button.custom_minimum_size = Vector2(0.0, 44.0)
	_encounter_leave_button.pressed.connect(_on_encounter_leave_pressed)
	buttons.add_child(_encounter_leave_button)


## 通用部队交互对话：劫匪与家族领主共用同一布局，选项由控制器动态生成。
func _build_encounter_dialogue_panel() -> void:
	_encounter_dialogue_panel = EncounterDialoguePanelScript.new()
	_encounter_dialogue_panel.name = "EncounterDialoguePanel"
	# 先完成配置再入树，避免 _ready 使用默认布局构建。
	_encounter_dialogue_panel.setup(_context.unit_manager)
	_ui_root.add_child(_encounter_dialogue_panel)
	_encounter_dialogue_panel.choice_selected.connect(_on_dialogue_choice_selected)
	_encounter_dialogue_panel.continue_requested.connect(
		_on_dialogue_continue_requested
	)


## 将所有遭遇/部队对话面板统一锚定在屏幕下方。
func _apply_bottom_dialogue_layout(
	panel: PanelContainer, panel_height: float = NPC_DIALOGUE_PANEL_HEIGHT
) -> void:
	panel.anchor_left = 0.5
	panel.anchor_top = 1.0
	panel.anchor_right = 0.5
	panel.anchor_bottom = 1.0
	panel.offset_left = -NPC_DIALOGUE_PANEL_WIDTH * 0.5
	panel.offset_right = NPC_DIALOGUE_PANEL_WIDTH * 0.5
	panel.offset_top = -NPC_DIALOGUE_BOTTOM_MARGIN - panel_height
	panel.offset_bottom = -NPC_DIALOGUE_BOTTOM_MARGIN


func _on_player_encounter_requested(
	encounter_id: String, attacker_party_id: String, target_party_id: String
) -> void:
	if _context == null or _player_party == null or _encounter_panel == null:
		if _context != null:
			_context.encounter_manager.clear_pending_player_encounter()
		return
	if target_party_id != _context.player_party_id:
		_context.encounter_manager.clear_pending_player_encounter()
		return
	if _battle_transition_started or _encounter_panel.visible \
			or (_encounter_dialogue_panel != null and _encounter_dialogue_panel.visible):
		return
	var pending_encounter: Dictionary = (
		_context.encounter_manager.get_pending_player_encounter()
	)
	if pending_encounter.is_empty() \
			or str(pending_encounter.get("encounter_id", "")) != encounter_id:
		return
	if _context.battle_manager.get_battle_for_party(_context.player_party_id) != null:
		_context.encounter_manager.clear_pending_player_encounter()
		return
	if _has_open_modal(false):
		_context.encounter_manager.clear_pending_player_encounter()
		return

	var attacker := _context.party_manager.get_party(attacker_party_id)
	if attacker == null or attacker.member_unit_ids.is_empty():
		_context.encounter_manager.clear_pending_player_encounter()
		return

	var reason := int(pending_encounter.get(
		"reason", EncounterManager.EncounterReason.OTHER
	)) as EncounterManager.EncounterReason
	# 劫匪与家族领主进入通用对话流程；其他敌对部队保留原有遭遇面板。
	if _uses_encounter_dialogue(attacker):
		_open_encounter_dialogue(encounter_id, attacker, reason)
		return

	_encounter_id = encounter_id
	# 双方在 WorldMapManager 中已停止；这里再确保一次，并清除攻击意图。
	# 待处理遭遇存在期间 WorldSimulation 不执行 AI，旧追击指令不会覆盖当前状态。
	_context.world_map_manager.stop_party(_context.player_party_id)
	_context.world_map_manager.stop_party(attacker_party_id)
	attacker.attack_intent = false

	_encounter_leave_allowed = EncounterManager.can_leave_encounter(reason)
	var leader := _context.party_manager.get_leader_unit(attacker_party_id)
	_encounter_name_label.text = _party_leader_name(attacker, leader)
	_encounter_faction_label.text = "阵营：%s" % _faction_display_name(attacker.faction_id)
	_encounter_troop_label.text = "兵力：%d" % attacker.member_unit_ids.size()
	_encounter_description_label.text = _encounter_dialogue_text(reason, attacker)
	_encounter_status_label.text = ""
	if _encounter_portrait != null:
		_encounter_portrait.show_leader(leader)
	# 敌对部队主动追击并成功拦截时，只保留战斗等敌对处理选项。
	# 隐藏并禁用离开按钮，避免通过等价按钮绕过拦截规则。
	_encounter_leave_button.visible = _encounter_leave_allowed
	_encounter_leave_button.disabled = not _encounter_leave_allowed
	_encounter_fight_button.disabled = attacker.member_unit_ids.is_empty() \
		or _player_party.member_unit_ids.is_empty()
	_encounter_panel.visible = true

	_overlays.acquire_pause("encounter")
	_set_time_buttons_enabled(false)
	_update_time_ui()


## 清理异常关闭的遭遇对话；释放本次暂停后保持暂停，等待玩家下一步主动操作。
func cancel_player_encounter() -> void:
	if _encounter_panel != null:
		_encounter_panel.visible = false
	if _encounter_portrait != null:
		_encounter_portrait.clear()
	if _encounter_dialogue_panel != null:
		_encounter_dialogue_panel.close()
	if _encounter_dialogue_controller != null:
		_encounter_dialogue_controller.close()
		_encounter_dialogue_controller = null
	_encounter_dialogue_source = ""
	_overlays.release_pause("encounter")
	_overlays.release_pause("encounter_dialogue")
	_hold_pause_after_dialogue()
	if _context != null:
		_context.encounter_manager.clear_pending_player_encounter()
	_encounter_id = ""
	_encounter_leave_allowed = true
	_refresh_time_buttons()
	_update_time_ui()


## 只有劫匪/盗贼与家族领主进入通用对话；其他敌对部队保留旧的遭遇面板。
func _uses_encounter_dialogue(party: PartyData) -> bool:
	if party == null or _context == null:
		return false
	if party.party_kind == PartyData.PartyKind.BANDIT \
			or party.faction_id == FactionManager.BANDIT_FACTION_ID:
		return true
	if party.party_kind == PartyData.PartyKind.DESERTER \
			or party.faction_id == FactionManager.DESERTER_FACTION_ID:
		return true
	return _lord_noble_of_party(party) != null


func _lord_noble_of_party(party: PartyData) -> NobleData:
	if _context == null or party == null or party.leader_noble_id.is_empty():
		return null
	var noble := _context.noble_manager.get_noble(party.leader_noble_id)
	return noble if noble != null and noble.alive else null


## EncounterManager 触发的劫匪/领主遭遇：由控制器接管文本与选项。
func _open_encounter_dialogue(
	encounter_id: String,
	attacker: PartyData,
	reason: EncounterManager.EncounterReason
) -> void:
	if _context == null or _player_party == null or _encounter_dialogue_panel == null:
		if _context != null:
			_context.encounter_manager.clear_pending_player_encounter()
		return
	_encounter_dialogue_source = "encounter"
	_encounter_id = encounter_id
	# 双方在 EncounterManager 中已停止；这里再确保一次并清除攻击意图。
	_context.world_map_manager.stop_party(_context.player_party_id)
	_context.world_map_manager.stop_party(attacker.party_id)
	attacker.attack_intent = false
	if not _prepare_encounter_dialogue():
		return
	if not _encounter_dialogue_controller.begin_encounter(attacker.party_id, reason):
		_encounter_dialogue_controller = null
		_encounter_dialogue_source = ""
		_context.encounter_manager.clear_pending_player_encounter()
		return
	_acquire_encounter_dialogue_pause()
	_refresh_encounter_dialogue()


## 玩家主动接近家族领主：问候只按个人关系度，不受王国敌对关系影响。
func _open_lord_dialogue(party: PartyData) -> void:
	if _context == null or _player_party == null or _encounter_dialogue_panel == null:
		return
	if _battle_transition_started or _encounter_dialogue_panel.visible:
		return
	if _has_open_modal(false):
		return
	var noble := _lord_noble_of_party(party)
	if noble == null:
		return
	_player_party.focus_party_id = ""
	_context.world_map_manager.stop_party(_context.player_party_id)
	_encounter_dialogue_source = "lord"
	_encounter_id = ""
	if not _prepare_encounter_dialogue():
		return
	if not _encounter_dialogue_controller.begin_lord_interaction(party.party_id):
		_encounter_dialogue_controller = null
		_encounter_dialogue_source = ""
		return
	_acquire_encounter_dialogue_pause()
	_refresh_encounter_dialogue()


func _prepare_encounter_dialogue() -> bool:
	if _encounter_dialogue_panel == null:
		return false
	if _encounter_dialogue_controller == null:
		_encounter_dialogue_controller = EncounterDialogueControllerScript.new()
	_encounter_dialogue_controller.setup(_context, _encounter_text())
	return true


func _acquire_encounter_dialogue_pause() -> void:
	_overlays.acquire_pause("encounter_dialogue")
	_set_time_buttons_enabled(false)
	_update_time_ui()


func _refresh_encounter_dialogue() -> void:
	if _encounter_dialogue_controller == null or _encounter_dialogue_panel == null:
		return
	if _encounter_dialogue_controller.is_closed():
		_finish_encounter_dialogue()
		return
	var snapshot: Dictionary = _encounter_dialogue_controller.get_snapshot()
	var leader: UnitData = null
	var leader_id: String = str(snapshot.get("leader_unit_id", ""))
	if not leader_id.is_empty() and _context != null:
		leader = _context.unit_manager.get_unit(leader_id)
	_encounter_dialogue_panel.show_snapshot(snapshot, leader)


func _on_dialogue_choice_selected(choice_id: String) -> void:
	if _encounter_dialogue_controller == null:
		return
	_encounter_dialogue_controller.choose(choice_id)
	_apply_encounter_dialogue_action()


func _on_dialogue_continue_requested() -> void:
	if _encounter_dialogue_controller == null:
		return
	_encounter_dialogue_controller.advance()
	_apply_encounter_dialogue_action()


func _apply_encounter_dialogue_action() -> void:
	if _encounter_dialogue_controller == null:
		return
	var battle_party_id: String = _encounter_dialogue_controller.take_battle_request()
	if not battle_party_id.is_empty():
		_start_battle_from_dialogue(battle_party_id)
		return
	if _encounter_dialogue_controller.is_closed():
		_finish_encounter_dialogue()
		return
	_refresh_encounter_dialogue()


## 关闭对话并清理本次暂停；时间保持暂停，放行劫匪时恢复其拦截前的行动目标。
func _finish_encounter_dialogue() -> void:
	var source: String = _encounter_dialogue_source
	var close_action: String = _encounter_dialogue_controller.get_close_action() \
		if _encounter_dialogue_controller != null else ""
	var opponent_party_id: String = _encounter_dialogue_controller.get_opponent_party_id() \
		if _encounter_dialogue_controller != null else ""
	var resume_state: Dictionary = _context.encounter_manager.get_pending_encounter_resume_state() \
		if _context != null else {}
	if _encounter_dialogue_panel != null:
		_encounter_dialogue_panel.close()
	_overlays.release_pause("encounter_dialogue")
	if _context != null:
		if source == "encounter":
			var releases_attacker: bool = (
				close_action == "release_bandit"
				or close_action == "release_attacker"
			)
			if releases_attacker and not opponent_party_id.is_empty():
				_context.encounter_manager.decline_player_encounter(opponent_party_id)
				_restore_party_resume_state(opponent_party_id, resume_state)
			# 放行遭遇不允许直接离开（如敌对追击）时，兜底清理待处理遭遇。
			_context.encounter_manager.clear_pending_player_encounter()
	if _encounter_dialogue_controller != null:
		_encounter_dialogue_controller.close()
		_encounter_dialogue_controller = null
	_encounter_dialogue_source = ""
	_encounter_id = ""
	_hold_pause_after_dialogue()
	_refresh_time_buttons()
	_update_time_ui()


## 放行劫匪：只恢复拦截前的移动目标与命令，不恢复攻击意图。
func _restore_party_resume_state(party_id: String, state: Dictionary) -> void:
	if state.is_empty() or _context == null:
		return
	var party := _context.party_manager.get_party(party_id)
	if party == null:
		return
	var position_value: Variant = state.get("target_position", [])
	if position_value is Array and (position_value as Array).size() >= 2:
		var values: Array = position_value
		party.target_position = Vector2(float(values[0]), float(values[1]))
	var movement_value: int = int(state.get("movement_state", PartyData.MovementState.IDLE))
	if movement_value >= PartyData.MovementState.IDLE \
			and movement_value <= PartyData.MovementState.MOVING:
		party.movement_state = movement_value as PartyData.MovementState
	var order_value: int = int(state.get("current_order", PartyData.OrderType.NONE))
	if order_value >= PartyData.OrderType.NONE \
			and order_value <= PartyData.OrderType.FOLLOW_PARTY:
		party.current_order = order_value as PartyData.OrderType
	party.current_target_id = str(state.get("current_target_id", ""))


## 对话确认开战后统一走现有战斗初始化与场景切换。
func _start_battle_from_dialogue(opponent_party_id: String) -> void:
	if _battle_transition_started or _context == null or _player_party == null:
		return
	var opponent := _context.party_manager.get_party(opponent_party_id)
	if opponent == null or not opponent.is_available_for_world() \
			or opponent.member_unit_ids.is_empty() \
			or _player_party.member_unit_ids.is_empty():
		_finish_encounter_dialogue()
		return
	var midpoint := (_player_party.world_position + opponent.world_position) * 0.5
	_battle_transition_started = true
	var session := _context.battle_manager.start_battle(
		[_context.player_party_id], [opponent.party_id], midpoint, false
	)
	if session == null:
		_battle_transition_started = false
		_finish_encounter_dialogue()
		return
	# 玩家真正进入战斗的瞬间才触发宣战/敌对关系，保证中途退出战斗不会回滚。
	_context.faction_manager.declare_player_hostility_against_party(opponent.party_id)
	var error: Error = SceneManager.change_scene(SceneManager.FORMATION_BATTLE_SCENE)
	if error != OK:
		_context.battle_manager.abort_battle(session.battle_id)
		_battle_transition_started = false
		_finish_encounter_dialogue()
		return

	_context.encounter_manager.clear_pending_player_encounter()
	if _encounter_dialogue_panel != null:
		_encounter_dialogue_panel.close()
	if _encounter_dialogue_controller != null:
		_encounter_dialogue_controller.close()
		_encounter_dialogue_controller = null
	_encounter_dialogue_source = ""
	_encounter_id = ""
	_overlays.release_pause("encounter_dialogue")
	_refresh_time_buttons()
	_update_time_ui()


func _on_encounter_fight_pressed() -> void:
	if _context == null or _player_party == null or _encounter_panel == null:
		return
	if not _encounter_panel.visible:
		return

	var pending: Dictionary = _context.encounter_manager.get_pending_player_encounter()
	if pending.is_empty() or str(pending.get("encounter_id", "")) != _encounter_id:
		cancel_player_encounter()
		return
	var attacker := _context.party_manager.get_party(
		str(pending.get("attacker_party_id", ""))
	)
	if attacker == null or not attacker.is_available_for_world() \
			or attacker.member_unit_ids.is_empty():
		_encounter_status_label.text = "对方已经离开"
		cancel_player_encounter()
		return
	if _player_party.member_unit_ids.is_empty():
		_encounter_status_label.text = "玩家部队没有可战士兵"
		cancel_player_encounter()
		return

	var midpoint := (_player_party.world_position + attacker.world_position) * 0.5
	# 先置位，避免 battle_started 信号重复触发场景切换。
	_battle_transition_started = true
	var session := _context.battle_manager.start_battle(
		[_context.player_party_id], [attacker.party_id], midpoint, false
	)
	if session == null:
		_battle_transition_started = false
		_encounter_status_label.text = "无法开始战斗"
		return
	# 与对话开战保持一致：进入战斗即确认敌对关系（重复调用幂等）。
	_context.faction_manager.declare_player_hostility_against_party(attacker.party_id)

	var error: Error = SceneManager.change_scene(SceneManager.FORMATION_BATTLE_SCENE)
	if error != OK:
		# 战斗场景加载失败：中止战斗，保留遭遇对话与暂停，允许玩家重试。
		_context.battle_manager.abort_battle(session.battle_id)
		_battle_transition_started = false
		_encounter_status_label.text = "战斗场景加载失败"
		return

	_context.encounter_manager.clear_pending_player_encounter()
	_encounter_id = ""
	_encounter_panel.visible = false
	_overlays.release_pause("encounter")


## 玩家选择撤退：清理待处理遭遇与本次暂停，记录拒绝触发范围；
## 双方保持当前停止位置，时间继续保持暂停，直到玩家下一步主动点击。
## 敌对追击拦截（ENEMY_PURSUIT）不允许直接离开，即使按钮被程序化触发也会被拒绝。
func _on_encounter_leave_pressed() -> void:
	if _context == null or _encounter_panel == null or not _encounter_panel.visible:
		return
	if not _encounter_leave_allowed:
		return
	var pending: Dictionary = _context.encounter_manager.get_pending_player_encounter()
	var attacker_id: String = str(pending.get("attacker_party_id", ""))
	_encounter_panel.visible = false
	_encounter_id = ""
	_overlays.release_pause("encounter")
	_hold_pause_after_dialogue()
	_context.encounter_manager.decline_player_encounter(attacker_id)
	_refresh_time_buttons()
	_update_time_ui()


func _encounter_text() -> EncounterTextConfig:
	if _encounter_text_config == null:
		if ResourceLoader.exists(ENCOUNTER_TEXT_CONFIG_PATH):
			_encounter_text_config = load(
				ENCOUNTER_TEXT_CONFIG_PATH
			) as EncounterTextConfig
		if _encounter_text_config == null:
			_encounter_text_config = EncounterTextConfig.create_default()
	return _encounter_text_config


## 对白只来自配置：reason（为何遭遇）× 部队类型（谁在说话）。
func _encounter_dialogue_text(
	reason: EncounterManager.EncounterReason, party: PartyData
) -> String:
	if party != null and party.party_kind == PartyData.PartyKind.VILLAGER:
		return _villager_encounter_text(party)
	var kind_key: String = party.get_kind_key() if party != null else "GENERIC"
	return _encounter_text().get_text(
		EncounterManager.reason_key(reason), kind_key
	)


## 村民对白只由所属村庄的当前所有者家族决定；
## 村庄所有权变化后，下一次遭遇会读取新的所有者，而不是村民队伍的阵营关系。
func _villager_encounter_text(party: PartyData) -> String:
	var village: SettlementData = null
	if _context != null and party != null and not party.village_id.is_empty():
		village = _context.settlement_manager.get_settlement(party.village_id)
	var village_name: String = village.display_name if village != null else ""
	if village_name.strip_edges().is_empty() and party != null:
		village_name = party.party_name.trim_suffix("村民队伍")
	if village_name.strip_edges().is_empty():
		village_name = "附近"
	return _encounter_text().get_villager_greeting(
		village_name, _villager_village_is_player_house(village)
	)


## 归属判定读取村庄的权威所有者家族，与队伍阵营/临时关系无关。
func _villager_village_is_player_house(village: SettlementData) -> bool:
	if _context == null or village == null or village.owner_house_id.is_empty():
		return false
	var player_house := _context.get_player_house()
	return player_house != null and not player_house.house_id.is_empty() \
		and player_house.house_id == village.owner_house_id


func _party_leader(party: PartyData) -> UnitData:
	if party == null or _context == null:
		return null
	return _context.party_manager.get_leader_unit(party.party_id)


## 显示领袖名称；没有领袖数据时回退到部队名，避免空标题。
func _party_leader_name(party: PartyData, leader: UnitData = null) -> String:
	if leader != null and not leader.display_name.strip_edges().is_empty():
		return leader.display_name
	return party.party_name if party != null else "未知部队"


func _build_party_manage_panel() -> void:
	_party_manage_panel = PartyPanel.new()
	_party_manage_panel.name = "PartyPanel"
	_party_manage_panel.visible = false
	_party_manage_panel.closed.connect(_on_party_manage_closed)
	_ui_root.add_child(_party_manage_panel)
	_party_manage_panel.setup(_context)


## 打开玩家部队管理面板；失败返回 false 且不改变时间状态。
func open_party_panel() -> bool:
	if _context == null or _player_party == null:
		return false
	if _battle_transition_started or _party_manage_panel == null:
		return false
	if _party_manage_panel.visible:
		return false
	# 地点面板打开时仍允许查看部队；世界时间控制仍由独立权限关闭。
	if _has_open_modal(true):
		return false
	# 被俘期间允许只读查看部队面板，但面板不具备夺取/恢复控制的能力。
	var captive: bool = _context.captivity_manager.is_player_captive()
	if not _player_party.is_available_for_world() and not captive:
		push_warning("当前部队状态不可用，无法打开部队面板")
		return false

	_overlays.acquire_pause("party_manage")
	_party_manage_panel.open()
	_set_time_buttons_enabled(false)
	_update_time_ui()
	return true


func close_party_panel() -> void:
	if _party_manage_panel == null or not _party_manage_panel.visible:
		return
	_party_manage_panel.close()


func _on_party_manage_pressed() -> void:
	open_party_panel()


func _on_party_manage_closed() -> void:
	_overlays.release_pause("party_manage")
	_refresh_time_buttons()
	_update_time_ui()


# ---------------------------------------------------------------------------
# 玩家背包
# ---------------------------------------------------------------------------


func _build_inventory_panel() -> void:
	_inventory_panel = InventoryPanel.new()
	_inventory_panel.name = "InventoryPanel"
	_inventory_panel.visible = false
	_inventory_panel.closed.connect(_on_inventory_closed)
	_ui_root.add_child(_inventory_panel)
	_inventory_panel.setup(_context)


## 打开只读背包面板；失败返回 false 且不改变时间状态。
func open_inventory() -> bool:
	if _context == null or _inventory_panel == null:
		return false
	if _inventory_panel.visible or _battle_transition_started:
		return false
	# 地点面板打开时仍允许打开背包；只有其他覆盖层会互相阻塞。
	if _has_open_modal(true):
		return false
	_overlays.acquire_pause("inventory")
	_inventory_panel.open()
	_set_time_buttons_enabled(false)
	_update_time_ui()
	return true


func close_inventory() -> void:
	if _inventory_panel != null and _inventory_panel.visible:
		_inventory_panel.close()


func _on_inventory_pressed() -> void:
	open_inventory()


func _on_inventory_closed() -> void:
	_overlays.release_pause("inventory")
	_refresh_time_buttons()
	_update_time_ui()


# ---------------------------------------------------------------------------
# 城镇交易市场
# ---------------------------------------------------------------------------


func _build_market_panel() -> void:
	_market_panel = MarketPanel.new()
	_market_panel.name = "MarketPanel"
	_market_panel.visible = false
	_market_panel.closed.connect(_on_market_closed)
	_market_panel.traded.connect(_on_market_traded)
	_ui_root.add_child(_market_panel)
	_market_panel.setup(_context)


func get_market_panel() -> MarketPanel:
	return _market_panel


# ---------------------------------------------------------------------------
# 城镇酒馆（阶段 13）
# ---------------------------------------------------------------------------


func _build_tavern_panel() -> void:
	if _settlement_tavern_host == null:
		return
	_tavern_panel = TavernPanel.new()
	_tavern_panel.name = "TavernPanel"
	_tavern_panel.visible = false
	_tavern_panel.closed.connect(_on_tavern_closed)
	_tavern_panel.sell_requested.connect(_on_tavern_sell_requested)
	_tavern_panel.mercenary_recruit_requested.connect(
		_on_tavern_mercenary_recruit_requested
	)
	_settlement_tavern_host.add_child(_tavern_panel)
	# 嵌入城镇信息面板；不创建遮罩或独立二级窗口。
	_tavern_panel.setup(_context, true)

	# 独立出售界面：独立遮罩 + 窗口，复用同一套出售业务与视图。
	_prisoner_sale_panel = TavernPanel.new()
	_prisoner_sale_panel.name = "PrisonerSalePanel"
	_prisoner_sale_panel.visible = false
	_prisoner_sale_panel.closed.connect(_on_prisoner_sale_closed)
	_prisoner_sale_panel.prisoners_sold.connect(_on_prisoner_sale_completed)
	_ui_root.add_child(_prisoner_sale_panel)
	_prisoner_sale_panel.setup(_context, false)

	# 独立雇佣兵招募界面：列表、详情与 UnitVisual 预览都来自真实数据。
	_mercenary_recruit_panel = MercenaryRecruitPanel.new()
	_mercenary_recruit_panel.name = "MercenaryRecruitPanel"
	_mercenary_recruit_panel.visible = false
	_mercenary_recruit_panel.closed.connect(_on_mercenary_recruit_closed)
	_ui_root.add_child(_mercenary_recruit_panel)
	_mercenary_recruit_panel.setup(_context)


func get_tavern_panel() -> TavernPanel:
	return _tavern_panel


func get_prisoner_sale_panel() -> TavernPanel:
	return _prisoner_sale_panel


func get_mercenary_recruit_panel() -> MercenaryRecruitPanel:
	return _mercenary_recruit_panel


## 嵌入酒馆的雇佣兵入口只发起意图：隐藏城镇面板并打开独立招募界面，
## 暂停原因仍由地点面板持有。
func _on_tavern_mercenary_recruit_requested(settlement_id: String) -> void:
	if _context == null or _mercenary_recruit_panel == null:
		return
	var settlement := _context.settlement_manager.get_settlement(settlement_id)
	if settlement == null:
		return
	if _tavern_panel != null:
		_tavern_panel.reset()
	_show_settlement_info_view()
	_settlement_panel.visible = false
	if not _mercenary_recruit_panel.open(settlement):
		_settlement_panel.visible = true
		_show_settlement_info_view()
		return
	_set_time_buttons_enabled(false)
	_update_time_ui()


func _on_mercenary_recruit_closed() -> void:
	if _context == null:
		return
	var settlement := _context.settlement_manager.get_settlement(_settlement_latch_id)
	if settlement == null:
		_overlays.release_pause("settlement")
		_refresh_time_buttons()
		_update_time_ui()
		return
	_show_settlement_info_view()
	_settlement_panel.visible = true
	_refresh_settlement_info(settlement)
	_set_time_buttons_enabled(false)
	_update_time_ui()


## 嵌入酒馆只负责发起意图：隐藏城镇面板并打开独立出售界面。
## 暂停原因仍由地点面板持有，关闭出售界面后回到城镇信息。
func _on_tavern_sell_requested(settlement_id: String) -> void:
	if _context == null or _prisoner_sale_panel == null:
		return
	var settlement := _context.settlement_manager.get_settlement(settlement_id)
	if settlement == null:
		return
	if _tavern_panel != null:
		_tavern_panel.reset()
	_show_settlement_info_view()
	_settlement_panel.visible = false
	if not _prisoner_sale_panel.open_sale(settlement):
		_settlement_panel.visible = true
		_show_settlement_info_view()
		return
	_set_time_buttons_enabled(false)
	_update_time_ui()


func _on_prisoner_sale_closed() -> void:
	if _inventory_panel != null:
		_inventory_panel.refresh()
	if _context == null:
		return
	var settlement := _context.settlement_manager.get_settlement(_settlement_latch_id)
	if settlement == null:
		_overlays.release_pause("settlement")
		_refresh_time_buttons()
		_update_time_ui()
		return
	_show_settlement_info_view()
	_settlement_panel.visible = true
	_refresh_settlement_info(settlement)
	_set_time_buttons_enabled(false)
	_update_time_ui()


func _on_prisoner_sale_completed(_result: Dictionary) -> void:
	# 出售已由 PrisonerTradeManager 原子结算；这里只刷新只读显示。
	if _inventory_panel != null:
		_inventory_panel.refresh()


func _on_settlement_tavern_pressed() -> void:
	if _context == null or _tavern_panel == null:
		return
	var settlement := _context.settlement_manager.get_settlement(
		_settlement_latch_id
	)
	if settlement == null or settlement.settlement_type != SettlementData.SettlementType.TOWN:
		return
	if not _tavern_panel.open(settlement):
		return
	# 同一地点面板内切换内容：保留原窗口位置/尺寸与 ui_panel 暂停原因。
	_settlement_info_view.visible = false
	_settlement_tavern_host.visible = true
	_tavern_panel.visible = true
	_layout_settlement_panel()


## 离开酒馆：原面板直接切回城镇信息，世界保持暂停。
func _on_tavern_closed() -> void:
	if _inventory_panel != null:
		_inventory_panel.refresh()
	if _context == null:
		return
	var settlement := _context.settlement_manager.get_settlement(
		_settlement_latch_id
	)
	_show_settlement_info_view()
	if settlement != null:
		_refresh_settlement_info(settlement)


func _show_settlement_info_view() -> void:
	# 切回信息视图或离开地点时关闭人口/繁荣度悬浮提示，避免残留。
	_hide_settlement_stat_tooltip()
	if _settlement_tavern_host != null:
		_settlement_tavern_host.visible = false
	if _settlement_info_view != null:
		_settlement_info_view.visible = true
	_layout_settlement_panel()


func _on_settlement_market_pressed() -> void:
	if _context == null or _market_panel == null:
		return
	var settlement := _context.settlement_manager.get_settlement(
		_settlement_latch_id
	)
	if settlement == null \
			or not _context.market_manager.is_market_settlement(settlement):
		return
	if _context.market_manager.get_market(settlement.settlement_id) == null:
		_context.market_manager.ensure_markets()
	if _context.market_manager.get_market(settlement.settlement_id) == null:
		_settlement_recruit_status_label.text = "该地点暂无可用市场。"
		return
	if not _market_panel.open(settlement):
		return
	# 市场覆盖地点面板，但沿用同一个 ui_panel 暂停原因；关闭后恢复面板。
	_settlement_panel.visible = false
	_overlays.acquire_pause("settlement")


## 关闭市场：清空交易预览，恢复地点面板，并保持世界暂停。
func _on_market_closed() -> void:
	if _inventory_panel != null:
		_inventory_panel.refresh()
	if _context == null:
		return
	var settlement := _context.settlement_manager.get_settlement(
		_settlement_latch_id
	)
	if settlement != null:
		_settlement_panel.visible = true
		_refresh_settlement_info(settlement)
		return
	# 地点已不存在时安全释放暂停原因，避免永久锁住时间。
	_settlement_panel.visible = false
	_overlays.release_pause("settlement")
	_refresh_time_buttons()
	_update_time_ui()


## 交易成功后同步刷新只读背包面板（面板可能正被其他窗口覆盖）。
func _on_market_traded(_result: Dictionary) -> void:
	if _inventory_panel != null:
		_inventory_panel.refresh()


# ---------------------------------------------------------------------------
# 部队悬浮信息
# ---------------------------------------------------------------------------


func _build_party_hover_panel() -> void:
	_hover_panel = PanelContainer.new()
	_hover_panel.name = "PartyHoverPanel"
	_hover_panel.visible = false
	_hover_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_panel.custom_minimum_size = Vector2(HOVER_PANEL_WIDTH, 0.0)
	_ui_root.add_child(_hover_panel)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_hover_panel.add_child(margin)

	_hover_content = VBoxContainer.new()
	_hover_content.name = "PartyHoverContent"
	_hover_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_content.add_theme_constant_override("separation", 2)
	margin.add_child(_hover_content)


## 同场战斗的唯一汇总面板：按战斗侧分组，同侧多支部队并列展示。
func _build_battle_summary_panel() -> void:
	_battle_summary_panel = PanelContainer.new()
	_battle_summary_panel.name = "BattleSummaryPanel"
	_battle_summary_panel.visible = false
	_battle_summary_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_battle_summary_panel.custom_minimum_size = Vector2(BATTLE_SUMMARY_WIDTH, 0.0)
	_ui_root.add_child(_battle_summary_panel)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_battle_summary_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)

	_battle_summary_title = _make_label("战斗", 17)
	_battle_summary_title.name = "BattleSummaryTitle"
	_battle_summary_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_battle_summary_title)

	var separator := HSeparator.new()
	separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(separator)

	# 每个 side_index 一列；同侧多支部队在列内纵向排列。
	_battle_summary_content = HBoxContainer.new()
	_battle_summary_content.name = "BattleSummaryContent"
	_battle_summary_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_battle_summary_content.add_theme_constant_override(
		"separation", BATTLE_SUMMARY_COLUMN_GAP
	)
	column.add_child(_battle_summary_content)


## 固定在大地图屏幕左下角的世界日志；内容只读 WorldLogManager。
func _build_world_log_panel() -> void:
	_world_log_panel = WorldLogPanel.new()
	_ui_root.add_child(_world_log_panel)
	# 日志置于 UI 根节点最底层：地点面板增高后与之重叠时，
	# 面板始终绘制在日志之上，日志也不会抢占地点的鼠标输入。
	_ui_root.move_child(_world_log_panel, 0)
	_world_log_panel.setup(_context.world_log_manager)
	# 大地图默认只显示最新事件文本；点击展开完整历史。
	_world_log_panel.set_collapsible(true)


func expand_world_log() -> void:
	if _world_log_panel != null:
		_world_log_panel.expand()


func collapse_world_log() -> void:
	if _world_log_panel != null:
		_world_log_panel.collapse()


func is_world_log_expanded() -> bool:
	return _world_log_panel != null and _world_log_panel.is_expanded()


func get_world_log_panel() -> WorldLogPanel:
	return _world_log_panel


func _rebuild_world_log() -> void:
	if _world_log_panel != null:
		_world_log_panel.rebuild()


func get_world_log_text() -> String:
	return _world_log_panel.get_log_text() if _world_log_panel != null else ""


func get_world_log_entry_count() -> int:
	return _world_log_panel.get_entry_count() if _world_log_panel != null else 0


func is_world_log_visible() -> bool:
	return _world_log_panel != null and _world_log_panel.visible


func _update_party_hover() -> void:
	if _hover_panel == null:
		return
	if _context == null or _player_party == null or _battle_transition_started \
			or _is_input_blocked() or _is_pointer_over_ui():
		_hide_party_hover()
		return
	# 停留部队没有圆形图标；驻留旗帜与 NPC 贵族旗帜一致，只作识别，
	# 不提供悬浮信息面板。鼠标悬浮建筑时仍按普通世界坐标判定处理。
	_apply_party_hover(get_global_mouse_position())


## 供输入与自动化测试共用：在给定世界坐标上显示对应部队的悬浮面板。
func _apply_party_hover(world_position: Vector2) -> void:
	var party := _find_party_within(world_position, PARTY_HOVER_RADIUS, true)
	if party == null:
		_hide_party_hover()
		return
	# 参战部队已经合并到战斗标记，不再显示原图标悬浮信息。
	if _context.battle_manager.get_battle_for_party(party.party_id) != null:
		_hide_party_hover()
		return
	_show_party_hover(party)


## 只刷新面板内容并跟随鼠标；目标与内容未变化时不做重建。
func _show_party_hover(party: PartyData) -> void:
	var signature: String = _party_composition_signature(party)
	if party.party_id != _hover_party_id or signature != _hover_signature:
		_hover_party_id = party.party_id
		_hover_signature = signature
		_rebuild_party_hover(party)
	_position_party_hover(get_viewport().get_mouse_position())


func _hide_party_hover() -> void:
	_hover_party_id = ""
	_hover_signature = ""
	if _hover_panel != null:
		_hover_panel.visible = false


## 鼠标悬浮描边：与悬浮面板共用目标识别规则，部队优先于建筑；
## 同一时刻只高亮一个目标，离开后立即清除。
func _update_hover_outline() -> void:
	if _context == null or _player_party == null or _battle_transition_started \
			or _is_input_blocked() or _is_pointer_over_ui():
		_set_hover_outline("", "")
		return
	_apply_hover_outline_at(get_global_mouse_position())


func _apply_hover_outline_at(world_position: Vector2) -> void:
	var party := _find_party_within(world_position, PARTY_HOVER_RADIUS, true)
	if party != null \
			and _context.battle_manager.get_battle_for_party(party.party_id) == null:
		_set_hover_outline(party.party_id, "")
		return
	var settlement := _find_settlement_at(world_position)
	_set_hover_outline("", settlement.settlement_id if settlement != null else "")


## 只切换描边状态，不改变图标尺寸、位置、绘制层级或点击判定。
func _set_hover_outline(party_id: String, settlement_id: String) -> void:
	if _hover_outline_party_id != party_id:
		var old_party_icon := _party_icons.get(_hover_outline_party_id) as PartyIcon
		if is_instance_valid(old_party_icon):
			old_party_icon.set_hovered(false)
		_hover_outline_party_id = party_id
		var new_party_icon := _party_icons.get(party_id) as PartyIcon
		if is_instance_valid(new_party_icon):
			new_party_icon.set_hovered(true)

	if _hover_outline_settlement_id != settlement_id:
		var old_settlement_icon := _settlement_icons.get(
			_hover_outline_settlement_id
		) as SettlementIcon
		if is_instance_valid(old_settlement_icon):
			old_settlement_icon.set_hovered(false)
		_hover_outline_settlement_id = settlement_id
		var new_settlement_icon := _settlement_icons.get(
			settlement_id
		) as SettlementIcon
		if is_instance_valid(new_settlement_icon):
			new_settlement_icon.set_hovered(true)


## 切换详细模式；鼠标不移动也立即刷新当前悬浮面板。
func set_alt_detail_active(active: bool) -> void:
	if _alt_detail_active == active:
		return
	_alt_detail_active = active
	# 顶部信息与驻扎部队提示共用同一个 Alt 状态，鼠标不动也立即切换。
	if not _top_info_hover_kind.is_empty():
		_refresh_top_info_tooltip()
		if _top_info_tooltip != null and _top_info_tooltip.visible:
			_position_top_info_tooltip(get_viewport().get_mouse_position())
	if not _stationed_hover_entry.is_empty():
		_refresh_stationed_tooltip()
		if _stationed_tooltip != null and _stationed_tooltip.visible:
			_position_stationed_tooltip(get_viewport().get_mouse_position())
	if not _settlement_stat_hover_kind.is_empty():
		_refresh_settlement_stat_tooltip()
	if _hover_party_id.is_empty() or _context == null:
		return
	var party := _context.party_manager.get_party(_hover_party_id)
	if party == null:
		_hide_party_hover()
		return
	_hover_signature = _party_composition_signature(party)
	_rebuild_party_hover(party)
	_position_party_hover(get_viewport().get_mouse_position())


func is_alt_detail_active() -> bool:
	return _alt_detail_active


## 成员构成与行动意图变化时刷新悬浮面板；只比较兵种/骑乘/身份和意图文本。
## 模式前缀保证按住/松开 Alt 时无需移动鼠标也会重建面板。
func _party_composition_signature(party: PartyData) -> String:
	# 移速构成（人数/骑兵/空闲马/俘虏/昼夜）变化时同样刷新悬浮面板。
	var speed_breakdown: Dictionary = _context.world_map_manager.get_movement_speed_breakdown(
		party
	) if _context != null else {}
	var parts: Array[String] = [
		"D" if _alt_detail_active else "S",
		_party_activity_text(party),
		party.leader_noble_id,
		party.family_id,
		"%.1f|%d|%d|%d|%d|%s" % [
			float(speed_breakdown.get("effective", 0.0)),
			int(speed_breakdown.get("member_count", 0)),
			int(speed_breakdown.get("cavalry_count", 0)),
			int(speed_breakdown.get("backpack_mount_count", 0)),
			int(speed_breakdown.get("prisoner_count", 0)),
			"night" if bool(speed_breakdown.get("is_night", false)) else "day",
		],
		# 俘虏数量变化时同步刷新。
		"p%d" % party.prisoner_unit_ids.size(),
	]
	for unit_id: String in party.member_unit_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit == null:
			parts.append("%s:missing" % unit_id)
			continue
		parts.append("%s:%s:%s:%s" % [
			unit.config_id,
			"m" if unit.is_mounted else "f",
			"p" if unit.is_player_character else "n",
			"a" if unit.is_alive() else "d",
		])
	return "|".join(parts)


## 把部队当前权威运行时字段翻译为可读行动意图。
## 只读取 PartyData / LordData / SettlementData，不修改任何 AI 状态。
func _party_activity_text(party: PartyData) -> String:
	if party == null or _context == null:
		return "暂无行动"

	# 领主战略征召优先于普通巡逻/路线，读取 LordData 的现有状态。
	if _context.lord_manager != null:
		var lord: LordData = _context.lord_manager.get_lord_by_party_id(
			party.party_id
		)
		if lord != null and lord.current_state == "RECRUITING":
			var settlement_id: String = lord.current_target_settlement_id
			var settlement := _context.settlement_manager.get_settlement(
				settlement_id
			) if not settlement_id.is_empty() else null
			if settlement != null:
				return "正在前往征召：%s" % settlement.display_name
			return "正在前往征召"

	# AI 已通过视野发现战场并开始接近。
	if not party.battle_response_id.is_empty():
		if _context.battle_manager != null \
				and _context.battle_manager.get_battle(party.battle_response_id) != null:
			return "正在前往战场"

	var target := _context.party_manager.get_party(party.current_target_id) \
		if not party.current_target_id.is_empty() else null

	# 追击：攻击意图明确指向当前目标。
	if party.attack_intent and target != null:
		return "正在追击：%s" % target.party_name

	# 玩家点击部队后的持续跟随；对敌对目标仍按追击显示。
	if party.current_order == PartyData.OrderType.FOLLOW_PARTY:
		if target != null:
			var pursuing: bool = _context.faction_manager != null \
				and _context.faction_manager.is_party_hostile(
					party.party_id, target.party_id
				)
			return "%s：%s" % [
				"正在追击" if pursuing else "正在跟随", target.party_name
			]
		return "正在跟随目标"

	if party.movement_state == PartyData.MovementState.MOVING:
		var destination := _settlement_at_position(party.target_position)
		if destination != null:
			return "正在前往：%s" % destination.display_name
		match party.ai_type:
			PartyData.PartyAIType.PATROL, PartyData.PartyAIType.GUARD:
				return "正在前往巡逻区域"
			PartyData.PartyAIType.BANDIT:
				return "正在前往巡逻区域"
			_:
				return "正在前往目的地"

	match party.ai_type:
		PartyData.PartyAIType.GUARD:
			return "正在驻守"
		PartyData.PartyAIType.PATROL:
			return "正在附近巡逻"
		_:
			return "暂无行动"


## target_position 落在某个地点上时返回该地点；用于把移动意图显示成具体地名。
func _settlement_at_position(world_position: Vector2) -> SettlementData:
	if _context == null:
		return null
	for settlement: SettlementData in _context.settlement_manager.get_all_settlements():
		if settlement != null \
				and settlement.world_position.distance_to(world_position) <= 2.0:
			return settlement
	return null


func _rebuild_party_hover(party: PartyData) -> void:
	if _hover_panel == null or _hover_content == null or party == null:
		return
	for child: Node in _hover_content.get_children():
		_hover_content.remove_child(child)
		child.queue_free()

	var title := _make_label(party.party_name, 17)
	title.name = "PartyHoverName"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_content.add_child(title)

	var height: float = 58.0

	# 所有部队（玩家与 NPC）都显示统一的最终移动速度；停止时同样保留。
	var speed_label := _make_label(
		"移动速度：%.1f" % _get_party_speed(party), 14
	)
	speed_label.name = "PartyHoverSpeed"
	speed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_content.add_child(speed_label)
	height += HOVER_PANEL_LINE_HEIGHT
	# 村民队伍与普通 NPC 部队使用完全相同的悬浮信息，不附加村庄/行程等字段。
	# 指挥贵族与家族归属始终显示；构成详情仍只在按住 Alt 时展开。
	var leader_noble := _context.noble_manager.get_noble(party.leader_noble_id) \
		if _context.noble_manager != null and not party.leader_noble_id.is_empty() \
		else null
	if leader_noble != null:
		var house := _context.house_manager.get_house(leader_noble.house_id) \
			if _context.house_manager != null else null
		var politics := "%s · %s" % [
			leader_noble.display_name, leader_noble.get_rank_text()
		]
		if house != null:
			politics += " · %s" % house.house_name
		var politics_label := _make_label(politics, 13)
		politics_label.name = "PartyHoverPolitics"
		politics_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hover_content.add_child(politics_label)
		height += HOVER_PANEL_LINE_HEIGHT

	# 行动意图由现有 AI/移动字段推导，UI 只读取展示，不修改行为。
	var activity_label := _make_label(
		"行动：%s" % _party_activity_text(party), 14
	)
	activity_label.name = "PartyHoverActivity"
	activity_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_content.add_child(activity_label)
	height += HOVER_PANEL_LINE_HEIGHT

	# 兵力构成：按 UnitConfig.unit_class 统计步兵/远程/骑兵，
	# 名称、贴图、等级与骑乘状态都不参与分类。只显示非零类别；
	# 全部为零时显示明确空状态，保证所有部队使用同一展示规则。
	var composition_separator := HSeparator.new()
	composition_separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_content.add_child(composition_separator)
	var classes := _party_class_counts(party)
	var composition_shown: bool = false
	for entry: Dictionary in classes:
		var count: int = int(entry.get("count", 0))
		if count <= 0:
			continue
		var class_label := _make_label(
			"%s（%d）" % [str(entry.get("label", "")), count], 14
		)
		class_label.name = "PartyHoverComposition_%s" % str(entry.get("key", ""))
		class_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hover_content.add_child(class_label)
		height += HOVER_PANEL_LINE_HEIGHT
		composition_shown = true
	if not composition_shown:
		var empty_label := _make_label("无士兵", 14)
		empty_label.name = "PartyHoverComposition_Empty"
		empty_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hover_content.add_child(empty_label)
		height += HOVER_PANEL_LINE_HEIGHT

	# 俘虏单独成区；数量为 0 时隐藏，且不计入上方兵力构成。
	var prisoner_count: int = party.prisoner_unit_ids.size()
	if prisoner_count > 0:
		var prisoner_separator := HSeparator.new()
		prisoner_separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hover_content.add_child(prisoner_separator)
		var prisoner_label := _make_label("俘虏（%d）" % prisoner_count, 14)
		prisoner_label.name = "PartyHoverPrisoners"
		prisoner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hover_content.add_child(prisoner_label)
		height += HOVER_PANEL_LINE_HEIGHT

	# 按住左 Alt 继续展开总人数与逐兵种明细；默认模式保持紧凑。
	if _alt_detail_active:
		var separator := HSeparator.new()
		separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hover_content.add_child(separator)

		var lines: Array[String] = ["总人数：%d" % party.member_unit_ids.size()]
		var composition := _party_composition_lines(party)
		if composition.is_empty():
			composition.append("无成员")
		lines.append_array(composition)
		# 其他部队的 ALT 详情不再展示移速加成与计算过程；
		# 玩家自身部队（与顶栏共用 breakdown）保持原有详细移速。
		if _is_player_party(party):
			lines.append_array(_party_speed_detail_lines(party))
		for line: String in lines:
			var label := _make_label(line, 14)
			label.name = "PartyHoverDetail"
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_hover_content.add_child(label)
		height += float(lines.size() + 1) * HOVER_PANEL_LINE_HEIGHT
	else:
		_hover_content.add_child(_make_alt_hint_label())
		height += ALT_HINT_HEIGHT

	_hover_panel.custom_minimum_size = Vector2(HOVER_PANEL_WIDTH, height)
	_hover_panel.size = Vector2(HOVER_PANEL_WIDTH, height)
	_hover_panel.visible = true



## 按 UnitConfig.unit_class 统计当前部队兵力构成。
## 只统计仍属于该部队且存活的成员；玩家角色遵循其兵种配置计入。
func _party_class_counts(party: PartyData) -> Array[Dictionary]:
	var counts: Dictionary = {
		UnitConfig.UnitClass.INFANTRY: 0,
		UnitConfig.UnitClass.RANGED: 0,
		UnitConfig.UnitClass.CAVALRY: 0,
	}
	for unit_id: String in party.member_unit_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit == null or not unit.is_alive():
			continue
		if unit.current_party_id != party.party_id:
			continue
		var config := _context.unit_manager.get_unit_config(unit.config_id)
		if config == null:
			continue
		var class_value: int = int(config.unit_class)
		if counts.has(class_value):
			counts[class_value] = int(counts[class_value]) + 1
	return [
		{
			"key": "Infantry",
			"label": "步兵",
			"count": int(counts[UnitConfig.UnitClass.INFANTRY]),
		},
		{
			"key": "Ranged",
			"label": "远程",
			"count": int(counts[UnitConfig.UnitClass.RANGED]),
		},
		{
			"key": "Cavalry",
			"label": "骑兵",
			"count": int(counts[UnitConfig.UnitClass.CAVALRY]),
		},
	]


## 按兵种与骑乘状态合并成员构成；玩家角色单独显示。
func _party_composition_lines(party: PartyData) -> Array[String]:
	var groups: Dictionary = {}
	var player_count: int = 0
	for unit_id: String in party.member_unit_ids:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit == null:
			continue
		if unit.is_player_character:
			player_count += 1
			continue
		var config := _context.unit_manager.get_unit_config(unit.config_id)
		var unit_class_name: String = (
			config.display_name if config != null else unit.config_id
		)
		var label: String = ("骑马" if unit.is_mounted else "") + unit_class_name
		groups[label] = int(groups.get(label, 0)) + 1

	var keys: Array[String] = []
	for key: Variant in groups.keys():
		keys.append(str(key))
	keys.sort()
	var lines: Array[String] = []
	for key: String in keys:
		lines.append("• %s（%d）" % [key, int(groups[key])])
	if player_count > 0:
		lines.append("• 玩家角色（%d）" % player_count)
	return lines


## ALT 部队详解中的移速构成：只读取 WorldMapManager 的统一结果。
func _party_speed_detail_lines(party: PartyData) -> Array[String]:
	var lines: Array[String] = []
	if _context == null or _context.world_map_manager == null:
		return lines
	var breakdown: Dictionary = _context.world_map_manager.get_movement_speed_breakdown(
		party
	)
	var effective: float = float(breakdown.get("effective", 0.0))
	lines.append("────────")
	lines.append("部队移速：%.1f" % effective)
	lines.append("────────")
	for item_value: Variant in breakdown.get("items", []):
		if not item_value is Dictionary:
			continue
		var item: Dictionary = item_value
		lines.append("%s %s" % [
			str(item.get("label", "未知因素")),
			str(item.get("display", "0")),
		])
	lines.append("最终部队移速：%.1f" % effective)
	return lines


# ---------------------------------------------------------------------------
# 大地图战斗标记与汇总 UI
# ---------------------------------------------------------------------------


func _update_battle_display() -> void:
	if _context == null:
		return
	var battles: Array[BattleSession] = _context.battle_manager.get_active_battles()
	var visible_battles: Array[BattleSession] = []
	var active_ids: Dictionary = {}
	for battle: BattleSession in battles:
		# 视野外战斗不创建标记、不显示信息、不响应悬浮/点击。
		if battle == null or not is_world_position_in_observation(
			battle.world_position
		):
			continue
		visible_battles.append(battle)
		active_ids[battle.battle_id] = true
		_ensure_battle_marker(battle)

	# 只删除已经结束、不存在或已离开视野的战斗标记，不影响其他战斗。
	for battle_id_value: Variant in _battle_markers.keys():
		var battle_id: String = str(battle_id_value)
		if active_ids.has(battle_id):
			continue
		var stale := _battle_markers.get(battle_id) as BattleMarker
		if stale != null and is_instance_valid(stale):
			stale.queue_free()
		_battle_markers.erase(battle_id)

	# 参战部队图标仍需按全部战斗隐藏；视野判断只作用于战斗标记与悬浮面板。
	_update_battle_participant_icons(battles)
	# 战斗信息面板不再自动常驻，只由鼠标悬浮对应战斗标记触发。
	if not _battle_mouse_hover_enabled or _is_input_blocked() \
			or _battle_transition_started or _is_pointer_over_ui():
		_hide_battle_hover()
	else:
		_apply_battle_hover(get_global_mouse_position(), visible_battles)


## 供输入与自动化测试共用：在给定世界坐标上检测并显示对应战斗信息。
func _apply_battle_hover(
	world_position: Vector2, battles: Array[BattleSession] = []
) -> void:
	var battle := _find_battle_at(world_position, battles)
	if battle == null:
		_hide_battle_hover()
		return
	_hovered_battle_id = battle.battle_id
	_refresh_battle_summary(battle)


## 同时命中多个标记时选择距离鼠标最近的一场。
func _find_battle_at(
	world_position: Vector2, battles: Array[BattleSession] = []
) -> BattleSession:
	var candidates: Array[BattleSession] = battles
	if candidates.is_empty() and _context != null:
		candidates = _context.battle_manager.get_active_battles()
	var best: BattleSession = null
	var best_distance: float = BATTLE_MARKER_HOVER_RADIUS
	for battle: BattleSession in candidates:
		if battle == null:
			continue
		# 命中检测层排除视野外战斗；进入视野后自动恢复可悬浮。
		if not is_world_position_in_observation(battle.world_position):
			continue
		var distance := world_position.distance_to(battle.world_position)
		if distance <= best_distance:
			best_distance = distance
			best = battle
	return best


func _hide_battle_hover() -> void:
	var already_hidden: bool = _hovered_battle_id.is_empty() \
		and (_battle_summary_panel == null or not _battle_summary_panel.visible) \
		and _battle_summary_text.is_empty()
	if already_hidden:
		return
	_hovered_battle_id = ""
	_refresh_battle_summary(null)


## 测试入口：不依赖真实鼠标位置，直接悬浮某场战斗。
func apply_battle_hover_for_test(world_position: Vector2) -> void:
	_apply_battle_hover(world_position)


func clear_battle_hover_for_test() -> void:
	_hide_battle_hover()


## 测试入口：关闭真实鼠标自动悬浮，避免无显示器/固定鼠标位置造成非确定性。
func set_battle_mouse_hover_for_test(enabled: bool) -> void:
	_battle_mouse_hover_enabled = enabled
	if not enabled:
		_hide_battle_hover()


func get_hovered_battle_id() -> String:
	return _hovered_battle_id


## 汇总面板一次只展示一场战斗：优先玩家屏幕战斗，否则取战斗 ID 最小的一场。
## 该函数仅保留给旧测试/兼容入口，不再驱动悬浮显示。
func _get_primary_battle(battles: Array[BattleSession] = []) -> BattleSession:
	if _context == null:
		return null
	if _context.battle_manager.current_battle != null:
		return _context.battle_manager.current_battle
	var active: Array[BattleSession] = battles
	if active.is_empty():
		active = _context.battle_manager.get_active_battles()
	return active[0] if not active.is_empty() else null


func _ensure_battle_marker(battle: BattleSession) -> void:
	var marker := _battle_markers.get(battle.battle_id) as BattleMarker
	if marker == null or not is_instance_valid(marker):
		marker = BattleMarker.new()
		world_entities.add_child(marker)
		marker.setup(battle.battle_id, battle.world_position)
		_battle_markers[battle.battle_id] = marker
	else:
		marker.set_battle_position(battle.world_position)
	marker.set_alive_count(_count_battle_alive(battle))


## 每场战斗只隐藏自己参战部队的图标；未参战部队始终显示。
## 停留在地点上的部队同时隐藏普通图标，避免与地点下方旗帜重复显示。
func _update_battle_participant_icons(battles: Array[BattleSession]) -> void:
	for party_id_value: Variant in _party_icons.keys():
		var party_id: String = str(party_id_value)
		var icon := _party_icons.get(party_id) as PartyIcon
		if icon == null or not is_instance_valid(icon):
			continue
		# 部队被消灭/解散后清理遗留图标，避免继续显示已不存在的部队。
		if _context.party_manager.get_party(party_id) == null:
			_forget_party_visibility(party_id)
			_party_icons.erase(party_id)
			icon.queue_free()
			continue
		# 被俘期间玩家原部队不在地图上显示；逃脱后位置更新并自动恢复。
		if party_id == _context.player_party_id \
				and _context.captivity_manager.is_player_captive():
			_party_base_visible[party_id] = false
			continue
		var involved_in_battle: bool = false
		for battle: BattleSession in battles:
			if battle.is_party_involved(party_id):
				involved_in_battle = true
				break
		# 这里只记录战斗/停留决定的“基础可见性”；
		# 实际 visible 与透明度由 _update_party_visibility 叠加观测范围后写入。
		_party_base_visible[party_id] = not involved_in_battle \
			and not _stationed_party_ids.has(party_id)


func _refresh_battle_summary(battle: BattleSession) -> void:
	if _battle_summary_panel == null:
		return
	if battle == null:
		_battle_summary_panel.visible = false
		if _battle_summary_content != null:
			for child: Node in _battle_summary_content.get_children():
				_battle_summary_content.remove_child(child)
				child.queue_free()
		_battle_summary_signature = ""
		_battle_summary_text = ""
		return
	var lines := _build_battle_summary_lines(battle)
	var text: String = "\n".join(lines)
	if text != _battle_summary_signature:
		_battle_summary_signature = text
		_battle_summary_text = text
		_rebuild_battle_summary(battle)
	_battle_summary_title.text = "战斗 · 已交战 %d 小时 · 存活 %d" % [
		battle.offscreen_settlements_done,
		_count_battle_alive(battle),
	]

	var show_panel: bool = not _is_input_blocked() and not _battle_transition_started
	if show_panel:
		show_panel = _position_battle_summary(battle)
	_battle_summary_panel.visible = show_panel


## 按 side_index 建列；列内再按该战斗侧的参战部队纵向排列。
func _rebuild_battle_summary(battle: BattleSession) -> void:
	if _battle_summary_content == null or battle == null:
		return
	for child: Node in _battle_summary_content.get_children():
		_battle_summary_content.remove_child(child)
		child.queue_free()

	var sides := battle.get_side_indices()
	var max_lines: int = 1
	for side_position: int in range(sides.size()):
		var side_index: int = sides[side_position]
		var column := VBoxContainer.new()
		column.name = "BattleSummarySide_%d" % side_index
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.custom_minimum_size = Vector2(BATTLE_SUMMARY_COLUMN_WIDTH, 0.0)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 1)
		_battle_summary_content.add_child(column)

		var header := _make_label("战斗侧 %d" % (side_position + 1), 14)
		header.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_theme_color_override("font_color", Color("#f0d8a0"))
		column.add_child(header)
		var line_count: int = 1

		var party_ids: Array[String] = battle.get_side_party_ids(side_index)
		for party_position: int in range(party_ids.size()):
			var party_id: String = party_ids[party_position]
			var party := _context.party_manager.get_party(party_id)
			var party_label := _make_label(
				party.party_name if party != null else party_id, 15
			)
			party_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if party_position > 0:
				party_label.add_theme_color_override("font_color", Color("#cfe0f0"))
			column.add_child(party_label)
			line_count += 1

			var composition := _battle_party_composition(battle, party_id)
			if composition.is_empty():
				composition.append("无存活人员")
			for entry: String in composition:
				var entry_label := _make_label("  • %s" % entry, 14)
				entry_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
				column.add_child(entry_label)
				line_count += 1

		max_lines = maxi(max_lines, line_count)

	var side_count: int = maxi(1, sides.size())
	var width: float = maxf(
		BATTLE_SUMMARY_WIDTH,
		float(side_count) * BATTLE_SUMMARY_COLUMN_WIDTH
		+ float(maxi(0, side_count - 1) * BATTLE_SUMMARY_COLUMN_GAP)
		+ 28.0
	)
	var height: float = 66.0 + float(max_lines) * 20.0
	_battle_summary_panel.custom_minimum_size = Vector2(width, height)


## 按 BattleSession 的 side_index 分组，不使用阵营代替战斗侧。
func _build_battle_summary_lines(battle: BattleSession) -> Array[String]:
	var lines: Array[String] = []
	var sides := battle.get_side_indices()
	for side_position: int in range(sides.size()):
		var side_index: int = sides[side_position]
		for party_id: String in battle.get_side_party_ids(side_index):
			var party := _context.party_manager.get_party(party_id)
			lines.append(party.party_name if party != null else party_id)
			var composition := _battle_party_composition(battle, party_id)
			if composition.is_empty():
				lines.append("  无存活人员")
			else:
				for entry: String in composition:
					lines.append("  • %s" % entry)
		if side_position < sides.size() - 1:
			lines.append(BATTLE_SUMMARY_SEPARATOR)
	return lines


## 只统计 BattleUnitState 中仍存活的人员；UI 不修改战斗数据。
func _battle_party_composition(
	battle: BattleSession, party_id: String
) -> Array[String]:
	var groups: Dictionary = {}
	var player_count: int = 0
	for unit_id: String in battle.get_party_unit_ids(party_id):
		var state := battle.get_unit_state(unit_id)
		if state == null or not state.alive or state.battle_hp <= 0:
			continue
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit == null:
			continue
		if unit.is_player_character:
			player_count += 1
			continue
		var config := _context.unit_manager.get_unit_config(unit.config_id)
		var unit_name: String = config.display_name if config != null else unit.config_id
		var label: String = ("骑马" if unit.is_mounted else "") + unit_name
		groups[label] = int(groups.get(label, 0)) + 1

	var keys: Array[String] = []
	for key: Variant in groups.keys():
		keys.append(str(key))
	keys.sort()
	var result: Array[String] = []
	for key: String in keys:
		result.append("%s（%d）" % [key, int(groups[key])])
	if player_count > 0:
		result.append("玩家角色（%d）" % player_count)
	return result


func _count_battle_alive(battle: BattleSession) -> int:
	if battle == null:
		return 0
	var count: int = 0
	for side_index: int in battle.get_side_indices():
		for unit_id: String in battle.get_side_unit_ids(side_index):
			var state := battle.get_unit_state(unit_id)
			if state != null and state.alive and state.battle_hp > 0:
				count += 1
	return count


func _position_battle_summary(battle: BattleSession) -> bool:
	if battle == null or _battle_summary_panel == null:
		return false
	var marker := _battle_markers.get(battle.battle_id) as BattleMarker
	if marker == null or not is_instance_valid(marker):
		return false
	var screen_position: Vector2 = marker.get_global_transform_with_canvas().origin
	var viewport_size := get_viewport_rect().size
	var offscreen_margin: float = 60.0
	if screen_position.x < -offscreen_margin \
			or screen_position.y < -offscreen_margin \
			or screen_position.x > viewport_size.x + offscreen_margin \
			or screen_position.y > viewport_size.y + offscreen_margin:
		return false
	var panel_size := Vector2(
		maxf(_battle_summary_panel.custom_minimum_size.x, BATTLE_SUMMARY_WIDTH),
		maxf(_battle_summary_panel.custom_minimum_size.y, 60.0)
	)
	var desired := screen_position + Vector2(26.0, 26.0)
	desired.x = clampf(desired.x, 8.0, maxf(8.0, viewport_size.x - panel_size.x - 8.0))
	desired.y = clampf(desired.y, 56.0, maxf(56.0, viewport_size.y - panel_size.y - 8.0))
	_battle_summary_panel.position = desired
	return true


## 汇总面板当前目标战斗的战斗标记（兼容旧测试入口）。
func get_battle_marker() -> BattleMarker:
	var battle := _get_primary_battle()
	if battle == null:
		return null
	return _battle_markers.get(battle.battle_id) as BattleMarker


func get_battle_marker_count() -> int:
	return _battle_markers.size()


func get_battle_marker_for(battle_id: String) -> BattleMarker:
	return _battle_markers.get(battle_id) as BattleMarker


func get_battle_summary_text() -> String:
	return _battle_summary_text


## 当前汇总面板按 side_index 生成的列数；供 UI 测试核对多侧动态分列。
func get_battle_summary_column_count() -> int:
	if _battle_summary_content == null:
		return 0
	var count: int = 0
	for child: Node in _battle_summary_content.get_children():
		if child is VBoxContainer:
			count += 1
	return count


## 返回每一列对应的 side_index（按 BattleSession.get_side_indices() 顺序）。
func get_battle_summary_side_indices() -> Array[int]:
	var result: Array[int] = []
	if _battle_summary_content == null:
		return result
	for child: Node in _battle_summary_content.get_children():
		if not child is VBoxContainer:
			continue
		var column := child as VBoxContainer
		var suffix: String = column.name.trim_prefix("BattleSummarySide_")
		result.append(int(suffix))
	return result


func is_battle_summary_visible() -> bool:
	return _battle_summary_panel != null and _battle_summary_panel.visible


func _position_party_hover(screen_position: Vector2) -> void:
	if _hover_panel == null:
		return
	var viewport_size := get_viewport_rect().size
	var panel_size := Vector2(
		HOVER_PANEL_WIDTH, maxf(_hover_panel.custom_minimum_size.y, 60.0)
	)
	var desired := screen_position + Vector2(20.0, 20.0)
	desired.x = clampf(desired.x, 8.0, maxf(8.0, viewport_size.x - panel_size.x - 8.0))
	desired.y = clampf(desired.y, 8.0, maxf(8.0, viewport_size.y - panel_size.y - 8.0))
	_hover_panel.position = desired


## 测试接口：返回悬浮面板当前文本。
func get_hover_panel_text() -> String:
	if _hover_content == null:
		return ""
	var lines: Array[String] = []
	for child: Node in _hover_content.get_children():
		var label := child as Label
		if label != null:
			lines.append(label.text)
	return "\n".join(lines)


func get_hover_party_id() -> String:
	return _hover_party_id


func get_settlement_latch_id() -> String:
	return _settlement_latch_id


## 测试与调试用：当前正在前往、尚未抵达的地点 ID。
func get_pending_settlement_interaction_id() -> String:
	return _pending_settlement_interaction_id


func apply_hover_for_test(world_position: Vector2) -> void:
	_apply_party_hover(world_position)


func clear_hover_for_test() -> void:
	_hide_party_hover()


## 测试接口：按世界坐标执行一次悬浮描边目标识别。
func apply_hover_outline_for_test(world_position: Vector2) -> void:
	_apply_hover_outline_at(world_position)


func clear_hover_outline_for_test() -> void:
	_set_hover_outline("", "")


func get_hover_outline_party_id() -> String:
	return _hover_outline_party_id


func get_hover_outline_settlement_id() -> String:
	return _hover_outline_settlement_id


func get_settlement_icon(settlement_id: String) -> SettlementIcon:
	return _settlement_icons.get(settlement_id) as SettlementIcon


func is_hover_panel_visible() -> bool:
	return _hover_panel != null and _hover_panel.visible


func _build_save_panel() -> void:
	_save_panel = WorldMapSavePanelScript.new()
	_save_panel.name = "SaveOverlay"
	_save_panel.closed.connect(_on_save_closed)
	_ui_root.add_child(_save_panel)


## 设置弹窗：显隐/暂停由覆盖层登记簿统一管理，选项交给 WorldMap 处理。
func _build_settings_panel() -> void:
	_settings_panel = WorldMapSettingsPanelScript.new()
	_settings_panel.name = "SettingsOverlay"
	_settings_panel.closed.connect(_on_settings_closed)
	_settings_panel.game_settings_requested.connect(
		_on_settings_game_settings_requested
	)
	_settings_panel.save_requested.connect(_on_settings_save_requested)
	_settings_panel.save_and_return_to_menu_requested.connect(
		_on_settings_save_and_return_to_menu_requested
	)
	_settings_panel.save_and_quit_requested.connect(
		_on_settings_save_and_quit_requested
	)
	_settings_panel.quit_without_save_requested.connect(
		_on_settings_quit_without_save_requested
	)
	_settings_panel.return_to_game_requested.connect(
		_on_settings_return_to_game_requested
	)
	_ui_root.add_child(_settings_panel)


# ---------------------------------------------------------------------------
# 百科：王国 → 家族 → 贵族/封地
# ---------------------------------------------------------------------------


func _build_encyclopedia_panel() -> void:
	_encyclopedia_panel = WorldMapEncyclopediaScript.new()
	_encyclopedia_panel.name = "EncyclopediaOverlay"
	_encyclopedia_panel.setup(_context)
	_encyclopedia_panel.closed.connect(_on_encyclopedia_closed)
	_ui_root.add_child(_encyclopedia_panel)


func _on_encyclopedia_pressed() -> void:
	if _encyclopedia_panel == null or _encyclopedia_panel.is_open():
		return
	# 建筑信息面板打开时仍可查看百科；其他覆盖层会互相阻塞。
	if _has_open_modal(true):
		return
	_encyclopedia_panel.open()
	_overlays.acquire_pause("encyclopedia")
	_set_time_buttons_enabled(false)
	_update_time_ui()


func _on_close_encyclopedia_pressed() -> void:
	if _encyclopedia_panel == null:
		return
	_encyclopedia_panel.close()


func _on_encyclopedia_closed() -> void:
	_overlays.release_pause("encyclopedia")
	_refresh_time_buttons()
	_update_time_ui()


func _refresh_encyclopedia_if_needed() -> void:
	if _encyclopedia_panel != null:
		_encyclopedia_panel.refresh_if_needed()


## 门面：既有测试按家族数据直接验证徽章生成。
func _make_house_badge(house: HouseData) -> Control:
	if _encyclopedia_panel == null:
		return null
	return _encyclopedia_panel.make_house_badge(house)


func _connect_time_signals() -> void:
	if not TimeManager.world_speed_changed.is_connected(_on_world_speed_changed):
		TimeManager.world_speed_changed.connect(_on_world_speed_changed)
	if not TimeManager.world_time_changed.is_connected(_on_world_time_changed):
		TimeManager.world_time_changed.connect(_on_world_time_changed)
	var viewport := get_viewport()
	if viewport != null and not viewport.size_changed.is_connected(_update_time_ui):
		viewport.size_changed.connect(_update_time_ui)


func _update_camera(delta: float) -> void:
	# WASD / 方向键：自由平移。UI 打开或战斗切换期间不响应。
	_apply_camera_input(delta, _read_camera_pan_input())

	var captive: bool = _context != null \
		and _context.captivity_manager.is_player_captive()
	# 被俘期间镜头必须跟随押送部队，不允许停留在自由视角。
	if _camera_mode != CameraMode.FOLLOW_PLAYER and not captive:
		# 自由镜头保持当前位置，只受地图边界限制；玩家部队继续移动也不会拉回。
		camera.position = _clamp_camera_position(camera.position)
		return

	var focus_position: Vector2 = _player_party.world_position
	if captive:
		# 被俘期间镜头跟随押送部队；逃脱后这里自动回到玩家部队。
		var captor := _context.party_manager.get_party(
			_context.captivity_manager.get_captor_party_id()
		)
		if captor != null:
			focus_position = captor.world_position
	var desired := _clamp_camera_position(focus_position)
	var weight: float = 1.0 - exp(-CAMERA_FOLLOW_SPEED * delta)
	camera.position = camera.position.lerp(desired, weight)


## 读取键盘平移输入。WASD 与方向键等价；W 向上、A 向左、S 向下、D 向右。
func _read_camera_pan_input() -> Vector2:
	var pan := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if Input.is_physical_key_pressed(KEY_W):
		pan.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		pan.y += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		pan.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		pan.x += 1.0
	return pan.limit_length(1.0)


## 把平移输入应用到镜头；返回是否实际移动。
## 归一化后按当前缩放换算，保证放大/缩小后屏幕上的平移速度接近。
func _apply_camera_input(delta: float, pan: Vector2) -> bool:
	if _context == null or _player_party == null or pan == Vector2.ZERO:
		return false
	if _is_input_blocked() or _battle_transition_started:
		return false
	pan_camera(pan, delta)
	return true


## 进入自由镜头并平移。public，供输入与自动化测试共用方向/速度验证。
func pan_camera(direction: Vector2, delta: float) -> void:
	if _context == null or direction == Vector2.ZERO or delta <= 0.0:
		return
	_camera_mode = CameraMode.FREE_CAMERA
	var zoom_scale: float = maxf(camera.zoom.x, 0.01)
	var step: Vector2 = direction.normalized() * CAMERA_PAN_SPEED * delta / zoom_scale
	camera.position = _clamp_camera_position(camera.position + step)


func is_free_camera() -> bool:
	return _camera_mode == CameraMode.FREE_CAMERA


func get_camera_mode_name() -> String:
	return "FREE_CAMERA" if _camera_mode == CameraMode.FREE_CAMERA \
		else "FOLLOW_PLAYER"


## 供测试/调试读取当前昼夜遮罩；返回 null 表示界面尚未构建。
func get_day_night_overlay() -> ColorRect:
	return _day_night_overlay


## 镜头中心限制在地图边界内；地图小于视野时居中显示。
func _clamp_camera_position(desired: Vector2) -> Vector2:
	var viewport_size := get_viewport_rect().size
	var half_view := viewport_size / (2.0 * camera.zoom.x)
	var world_size := _context.world_size
	if world_size.x > half_view.x * 2.0:
		desired.x = clampf(desired.x, half_view.x, world_size.x - half_view.x)
	else:
		desired.x = world_size.x * 0.5
	if world_size.y > half_view.y * 2.0:
		desired.y = clampf(desired.y, half_view.y, world_size.y - half_view.y)
	else:
		desired.y = world_size.y * 0.5
	return desired


func _set_camera_zoom(value: float) -> void:
	var zoom_value: float = clampf(value, CAMERA_ZOOM_MIN, CAMERA_ZOOM_MAX)
	camera.zoom = Vector2(zoom_value, zoom_value)


## 只有缩放值实际变化才触发指示条淡入；到达上下限后继续滚轮不显示。
func _zoom_camera_and_notify(value: float) -> void:
	var previous_zoom: float = camera.zoom.x
	_set_camera_zoom(value)
	if is_equal_approx(previous_zoom, camera.zoom.x):
		return
	if _camera_zoom_indicator != null:
		_camera_zoom_indicator.notify_zoom_changed()


## 只由玩家主动点击地点调用；设置当前地点并打开面板。
func _open_settlement(settlement: SettlementData) -> void:
	_pending_settlement_interaction_id = ""
	_settlement_latch_id = settlement.settlement_id
	_player_party.focus_party_id = ""
	_context.world_map_manager.stop_party(_context.player_party_id)
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)
	_overlays.acquire_pause("settlement")
	if _settlement_garrison_panel != null:
		_settlement_garrison_panel.reset()

	_settlement_name_label.text = settlement.display_name
	_settlement_type_label.text = _settlement_culture_type_text(settlement)
	var is_village: bool = (
		settlement.settlement_type == SettlementData.SettlementType.VILLAGE
	)
	var is_town: bool = (
		settlement.settlement_type == SettlementData.SettlementType.TOWN
	)
	var is_castle: bool = (
		settlement.settlement_type == SettlementData.SettlementType.CASTLE
	)
	# 三种建筑都拥有独立小场景；入口按钮按建筑类型显示对应文字。
	_settlement_enter_button.visible = true
	_settlement_enter_button.disabled = false
	_settlement_enter_button.text = _settlement_enter_text(settlement.settlement_type)
	# 村庄/城镇/城堡都提供实际市场；城堡入口文案为与驻军交易。
	var has_market: bool = is_village or is_town or is_castle
	_settlement_market_button.visible = has_market
	_settlement_market_button.disabled = not has_market
	if is_village:
		_settlement_market_button.text = "购买补给"
	elif is_town:
		_settlement_market_button.text = "交易市场"
	else:
		_settlement_market_button.text = "和城堡驻军进行交易"
	# 酒馆只存在于城镇。
	_settlement_tavern_button.visible = is_town
	_settlement_tavern_button.disabled = not is_town
	if _tavern_panel != null:
		# 打开/切换地点时清理上一次酒馆状态，避免残留出售预览或视图。
		_tavern_panel.reset()
	if _prisoner_sale_panel != null and _prisoner_sale_panel.visible:
		_prisoner_sale_panel.reset()
	if _mercenary_recruit_panel != null and _mercenary_recruit_panel.visible:
		_mercenary_recruit_panel.reset()
	_show_settlement_info_view()
	_refresh_settlement_info(settlement)
	_settlement_recruit_status_label.text = ""
	_settlement_panel.visible = true
	_layout_settlement_panel()
	_set_time_buttons_enabled(false)
	_update_time_ui()


## 地点面板只读权威数据；采邑按钮仅对“玩家拥有的村庄”显示。
func _refresh_settlement_info(settlement: SettlementData) -> void:
	if settlement == null:
		return
	# 建筑信息面板不再展示所有者与所属家族；数据归属保持不变。
	# 人口以户数展示，与税收/百科使用同一数据来源。
	_settlement_population_label.text = "%d 户（%+d）" % [
		settlement.households, settlement.household_daily_change
	]
	# 繁荣度与户数一致：始终显示带符号的日变化预览，零变化显示“（+0）”。
	_settlement_prosperity_label.text = "%s（%s）" % [
		_format_prosperity_with_change(settlement.prosperity, 0.0),
		_format_signed_prosperity_delta(settlement.prosperity_daily_change),
	]
	var is_village: bool = (
		settlement.settlement_type == SettlementData.SettlementType.VILLAGE
	)
	var is_town: bool = (
		settlement.settlement_type == SettlementData.SettlementType.TOWN
	)
	var is_castle: bool = (
		settlement.settlement_type == SettlementData.SettlementType.CASTLE
	)
	if _settlement_food_row != null:
		_settlement_food_row.visible = not is_village
	if _settlement_food_label != null:
		_settlement_food_label.text = "存粮：%.0f/%.0f（%+.0f）" % [
			settlement.food_stock,
			settlement.food_stock_capacity,
			settlement.food_stock_daily_change,
		]
	# 城镇信息面板不再展示每日税收；村庄保留，城堡沿用原规则。
	_settlement_tax_label.visible = not is_town
	_settlement_tax_label.text = "预计每日税收：%s" % GoldUtils.format(
		settlement.tax_income_per_day
	)
	# 数据刷新时关闭可能仍指向旧数值的悬浮提示，重新悬浮会读取最新数据。
	_hide_settlement_stat_tooltip()
	# 市场只通过地点类型判断：村庄只卖补给，城镇/城堡拥有完整市场。
	var has_market: bool = is_village or is_town or is_castle
	_settlement_market_button.visible = has_market
	_settlement_market_button.disabled = not has_market
	if is_village:
		_settlement_market_button.text = "购买补给"
	elif is_town:
		_settlement_market_button.text = "交易市场"
	else:
		_settlement_market_button.text = "和城堡驻军进行交易"
	# 城镇/村庄/城堡均不单独展示采邑储备行：城堡没有采邑储备，
	# 不再显示无意义的“不适用”；村庄储备数据与征召按钮保持不变。
	_settlement_fief_label.visible = false
	if is_village:
		_settlement_fief_label.text = "采邑储备：%d / %d 组" % [
			settlement.fief_recruitment_stock,
			settlement.fief_recruitment_capacity,
		]

	var player_lord: LordData = _context.get_player_lord()
	# 授权完全复用封地管理器的家族所有权判断，UI 不复制规则。
	var owns: bool = is_village and player_lord != null \
		and _context.fief_recruitment_manager != null \
		and _context.fief_recruitment_manager.is_authorized_owner(
			settlement, player_lord.lord_id
		)
	_settlement_recruit_button.visible = owns
	_settlement_recruit_button.disabled = not owns \
		or settlement.fief_recruitment_stock <= 0
	_settlement_recruit_button.text = "征召采邑（剩余%d组储备）" \
		% settlement.fief_recruitment_stock

	# 驻军管理只对“城堡 + 玩家真实所属家族”开放，不使用关系度推断。
	var can_manage_garrison: bool = _context.garrison_manager.can_manage_garrison(
		settlement, _context.player_house_id
	)
	if _settlement_garrison_button != null:
		_settlement_garrison_button.visible = can_manage_garrison
		_settlement_garrison_button.disabled = not can_manage_garrison

	_refresh_settlement_stationed(settlement)


## 繁荣度按一位小数显示；变化量非零时追加“（+2.5）”。
func _format_prosperity_with_change(value: float, delta: float) -> String:
	var value_text: String = (
		"%d" % int(roundi(value))
		if is_zero_approx(value - roundf(value))
		else "%.1f" % value
	)
	if is_zero_approx(delta):
		return value_text
	return "%s（%+.1f）" % [value_text, delta]


## 繁荣度变化带符号显示：整数不带小数位，非整数保留一位小数。
func _format_signed_prosperity_delta(value: float) -> String:
	var text: String = _format_prosperity_with_change(value, 0.0)
	if value >= 0.0:
		return "+%s" % text
	return text


## 人口/繁荣度/存粮悬浮：在图标旁独立弹出提示，不修改地点面板尺寸或内部文本。
func _on_settlement_stat_hover(
	kind: String, entered: bool, row: Control = null
) -> void:
	if entered:
		_settlement_stat_hover_kind = kind
		_settlement_stat_hover_row = row
		_settlement_stat_signature = ""
		_refresh_settlement_stat_tooltip()
		return
	if _settlement_stat_hover_kind == kind:
		_hide_settlement_stat_tooltip()


func _build_settlement_stat_tooltip() -> void:
	_settlement_stat_tooltip = PanelContainer.new()
	_settlement_stat_tooltip.name = "SettlementStatTooltip"
	_settlement_stat_tooltip.visible = false
	_settlement_stat_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settlement_stat_tooltip.custom_minimum_size = Vector2(
		SETTLEMENT_STAT_TOOLTIP_WIDTH, 0.0
	)
	_ui_root.add_child(_settlement_stat_tooltip)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_settlement_stat_tooltip.add_child(margin)

	_settlement_stat_content = VBoxContainer.new()
	_settlement_stat_content.name = "SettlementStatTooltipContent"
	_settlement_stat_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settlement_stat_content.add_theme_constant_override("separation", 3)
	margin.add_child(_settlement_stat_content)


func _hide_settlement_stat_tooltip() -> void:
	_settlement_stat_hover_kind = ""
	_settlement_stat_hover_row = null
	_settlement_stat_signature = ""
	if _settlement_stat_tooltip != null:
		_settlement_stat_tooltip.visible = false
	if _settlement_stat_content != null:
		for child: Node in _settlement_stat_content.get_children():
			_settlement_stat_content.remove_child(child)
			child.queue_free()


func _refresh_settlement_stat_tooltip() -> void:
	if _settlement_stat_tooltip == null or _settlement_stat_content == null:
		return
	if _settlement_stat_hover_kind.is_empty() or _context == null:
		_hide_settlement_stat_tooltip()
		return
	var settlement := _context.settlement_manager.get_settlement(
		_settlement_latch_id
	)
	if settlement == null:
		_hide_settlement_stat_tooltip()
		return
	var lines: Array[String] = []
	if _settlement_stat_hover_kind == "population":
		lines.append("户数：%d" % settlement.households)
		lines.append(SETTLEMENT_STAT_DIVIDER)
		_append_household_report(lines, settlement)
		lines.append(SETTLEMENT_STAT_DIVIDER)
		lines.append("变化 %+d" % settlement.household_daily_change)
	elif _settlement_stat_hover_kind == "food":
		lines.append("存粮：%.0f/%.0f" % [
			settlement.food_stock, settlement.food_stock_capacity,
		])
		lines.append(SETTLEMENT_STAT_DIVIDER)
		_append_food_report(lines, settlement)
		lines.append(SETTLEMENT_STAT_DIVIDER)
		lines.append("变化 %+.0f" % float(settlement.food_report.get(
			"net_change", settlement.food_stock_daily_change
		)))
	else:
		lines.append("繁荣度：%s" % _format_prosperity_with_change(
			settlement.prosperity, 0.0
		))
		lines.append(SETTLEMENT_STAT_DIVIDER)
		_append_prosperity_report(lines, settlement)
		lines.append(SETTLEMENT_STAT_DIVIDER)
		lines.append("变化 %s" % _format_signed_prosperity_delta(
			settlement.prosperity_daily_change
		))

	var signature: String = "%s|%s" % [
		_settlement_stat_hover_kind, "\n".join(PackedStringArray(lines))
	]
	if signature == _settlement_stat_signature \
			and _settlement_stat_tooltip.visible:
		_position_settlement_stat_tooltip()
		return
	_settlement_stat_signature = signature

	for child: Node in _settlement_stat_content.get_children():
		_settlement_stat_content.remove_child(child)
		child.queue_free()
	for line: String in lines:
		var label := _make_label(line, 14)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if line == SETTLEMENT_STAT_DIVIDER:
			label.modulate = Color(1.0, 1.0, 1.0, 0.35)
		_settlement_stat_content.add_child(label)

	var height: float = maxf(64.0, float(lines.size()) * 21.0 + 20.0)
	_settlement_stat_tooltip.custom_minimum_size = Vector2(
		SETTLEMENT_STAT_TOOLTIP_WIDTH, height
	)
	_settlement_stat_tooltip.size = Vector2(
		SETTLEMENT_STAT_TOOLTIP_WIDTH, height
	)
	_settlement_stat_tooltip.visible = true
	_position_settlement_stat_tooltip()


func _append_household_report(lines: Array[String], settlement: SettlementData) -> void:
	var report: Dictionary = settlement.household_report
	lines.append("自然增长 %+d" % int(report.get("natural_growth", 0)))
	# 城镇/城堡的繁荣度偏差与村庄低繁荣流失合并展示：
	# 正数表示高繁荣度带来增长，负数表示低繁荣度导致流失，零值固定显示“-0”。
	var prosperity_change: int = int(report.get("prosperity_dynamic", 0)) \
		+ int(report.get("low_prosperity", 0))
	if prosperity_change > 0:
		lines.append("高繁荣度 %+d" % prosperity_change)
	elif prosperity_change < 0:
		lines.append("低繁荣度 %+d" % prosperity_change)
	else:
		lines.append("低繁荣度 -0")
	# 其余来源（采邑征召、村民队伍重建、缺粮损失等）使用各自名称逐项列出。
	var external_keys: Array[String] = []
	for key_value: Variant in report.keys():
		var key: String = str(key_value)
		if key == "natural_growth" or key == "prosperity_dynamic" \
				or key == "low_prosperity":
			continue
		external_keys.append(key)
	external_keys.sort()
	for key: String in external_keys:
		var delta: int = int(report.get(key, 0))
		if delta == 0:
			continue
		lines.append("%s %+d" % [
			_settlement_change_source_label(key), delta,
		])


func _append_food_report(lines: Array[String], settlement: SettlementData) -> void:
	var report: Dictionary = settlement.food_report
	# 地点自身产出按实际定居点类型命名（城镇/城堡/村庄内部产出）。
	lines.append("%s内部产出 %+.0f" % [
		_settlement_type_text(settlement.settlement_type),
		float(report.get("household_production", 0.0)),
	])
	var details: Variant = report.get("caravan_detail", {})
	var used_keys: Dictionary = {}
	var detail_dict: Dictionary = details if details is Dictionary else {}
	# 每个附属村庄单独一行：没有实际供粮时显示真实值 0，不省略、不合并。
	var villages: Array[SettlementData] = []
	if _context != null:
		villages = _context.settlement_manager.get_villages_of(
			settlement.settlement_id
		)
	villages.sort_custom(func(a: SettlementData, b: SettlementData) -> bool:
		return a.display_name < b.display_name
	)
	for village: SettlementData in villages:
		if village == null:
			continue
		var amount: float = 0.0
		for key: String in [village.settlement_id, village.display_name]:
			if detail_dict.has(key):
				amount += float(detail_dict.get(key, 0.0))
				used_keys[key] = true
		lines.append("%s的产出 %+.0f" % [village.display_name, amount])

	# 实际供粮但当前不属于该地点的来源（旧存档按名称记录、附属关系变化等）
	# 也必须逐条展示，不能遗漏或并入其他行。
	var extra_keys: Array[String] = []
	for key: Variant in detail_dict.keys():
		var key_text: String = str(key)
		if used_keys.has(key_text):
			continue
		extra_keys.append(key_text)
	extra_keys.sort()
	for key: String in extra_keys:
		var display_name: String = key
		if _context != null:
			var source := _context.settlement_manager.get_settlement(key)
			if source != null:
				display_name = source.display_name
		lines.append("%s的产出 %+.0f" % [
			display_name, float(detail_dict.get(key, 0.0))
		])

	# 市场采购是独立来源，单独列出，不伪装成村庄供粮。
	lines.append("市场采购 %+.0f" % float(
		report.get("market_purchase", 0.0)
	))
	lines.append("驻军消耗 %+.0f" % -float(
		report.get("garrison_consumption", 0.0)
	))
	lines.append("繁荣度消耗 %+.0f" % -float(
		report.get("prosperity_consumption", 0.0)
	))
	var shortage_households: int = int(report.get("shortage_households", 0))
	if shortage_households != 0:
		lines.append("缺粮损失户数 %+d" % shortage_households)
	# 展示实际超出容量、被转化掉的存粮数量（负数），不展示繁荣度增量。
	var overflow: float = float(report.get("overflow", 0.0))
	if not is_zero_approx(overflow):
		lines.append("盈余转化繁荣度 %+.0f" % -overflow)


func _append_prosperity_report(
	lines: Array[String], settlement: SettlementData
) -> void:
	var report: Dictionary = settlement.prosperity_report
	# 多余存粮转化是固定来源，零值也显示，保证明细合计与最终变化可对照。
	lines.append("多余的存粮 %s" % _format_signed_prosperity_delta(
		float(report.get("surplus", 0.0))
	))
	# 其余来源（采邑征召等）使用各自名称逐项列出。
	var external_keys: Array[String] = []
	for key_value: Variant in report.keys():
		var key: String = str(key_value)
		if key == "surplus":
			continue
		external_keys.append(key)
	external_keys.sort()
	for key: String in external_keys:
		var delta: float = float(report.get(key, 0.0))
		if is_zero_approx(delta):
			continue
		lines.append("%s %s" % [
			_settlement_change_source_label(key),
			_format_signed_prosperity_delta(delta),
		])


## 外部变化来源键转显示名；未知来源（如未来法令）按原名称展示，
## 不合并成笼统来源。
func _settlement_change_source_label(source: String) -> String:
	match source:
		"fief_recruitment":
			return "采邑征召"
		_:
			return source


## 优先放在图标右侧；右侧空间不足时放到左侧，并夹紧到屏幕内。
func _position_settlement_stat_tooltip() -> void:
	if _settlement_stat_tooltip == null:
		return
	var viewport_size := get_viewport_rect().size
	var panel_size := Vector2(
		SETTLEMENT_STAT_TOOLTIP_WIDTH,
		maxf(_settlement_stat_tooltip.custom_minimum_size.y, 64.0)
	)
	var desired := Vector2(8.0, 8.0)
	if _settlement_stat_hover_row != null \
			and is_instance_valid(_settlement_stat_hover_row):
		var rect: Rect2 = _settlement_stat_hover_row.get_global_rect()
		desired = Vector2(rect.end.x + 10.0, rect.position.y)
		if desired.x + panel_size.x > viewport_size.x - 8.0:
			desired.x = rect.position.x - panel_size.x - 10.0
	desired.x = clampf(
		desired.x, 8.0, maxf(8.0, viewport_size.x - panel_size.x - 8.0)
	)
	desired.y = clampf(
		desired.y, 8.0, maxf(8.0, viewport_size.y - panel_size.y - 8.0)
	)
	_settlement_stat_tooltip.position = desired


## 测试接口：返回人口/繁荣度悬浮提示当前文本。
func get_settlement_stat_tooltip_text() -> String:
	if _settlement_stat_content == null:
		return ""
	var lines: Array[String] = []
	for child: Node in _settlement_stat_content.get_children():
		var label := child as Label
		if label != null:
			lines.append(label.text)
	return "\n".join(PackedStringArray(lines))


func is_settlement_stat_tooltip_visible() -> bool:
	return _settlement_stat_tooltip != null \
		and _settlement_stat_tooltip.visible


## 地点面板打开期间持续刷新驻扎部队；签名未变化时不重建控件。
func _refresh_settlement_stationed_if_needed() -> void:
	if _settlement_panel == null or not _settlement_panel.visible or _context == null:
		return
	var settlement := _context.settlement_manager.get_settlement(
		_settlement_latch_id
	)
	if settlement != null:
		_refresh_settlement_stationed(settlement)


func _refresh_settlement_stationed(settlement: SettlementData) -> void:
	if settlement == null or _context == null or _settlement_stationed_box == null:
		return
	var entries: Array[Dictionary] = _context.get_stationed_troop_entries(
		settlement.settlement_id
	)
	var signature_parts: Array[String] = [settlement.settlement_id]
	for entry: Dictionary in entries:
		var composition: Dictionary = entry.get("composition", {}) as Dictionary
		signature_parts.append("%s|%s|%d|%s|%s|%s|%s|%s|%d|%d|%d" % [
			str(entry.get("kind", "")),
			str(entry.get("party_id", "")),
			int(entry.get("count", 0)),
			str(entry.get("unit_id", "")),
			str(entry.get("name", "")),
			str(entry.get("family_id", "")),
			str(entry.get("house_id", "")),
			str(entry.get("is_villager", false)),
			int(composition.get("infantry", 0)),
			int(composition.get("ranged", 0)),
			int(composition.get("cavalry", 0)),
		])
	var signature: String = ";".join(signature_parts)
	if signature == _settlement_stationed_signature:
		return
	_settlement_stationed_signature = signature
	# 列表重建后旧 Panel 会被释放，先关闭可能仍指向旧条目的悬浮提示。
	_hide_stationed_tooltip()

	for child: Node in _settlement_stationed_box.get_children():
		_settlement_stationed_box.remove_child(child)
		child.queue_free()
	for entry: Dictionary in entries:
		_settlement_stationed_box.add_child(_make_stationed_entry(entry))
	_settlement_stationed_box.visible = not entries.is_empty()
	# 换行会改变面板内容高度，重新计算纵向位置，避免压到世界日志。
	_layout_settlement_panel()


## 单支驻扎部队：独立的近似正方形 Panel，图标与人数固定在 Panel 内。
## 普通悬浮显示名称/类型/人数，按住 ALT 切换为兵种构成。
func _make_stationed_entry(entry: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.name = "Stationed_%s" % _stationed_entry_key(entry).replace("|", "_")
	panel.custom_minimum_size = STATIONED_PANEL_SIZE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.add_theme_stylebox_override("panel", _make_stationed_panel_style())
	panel.mouse_entered.connect(_on_stationed_hover.bind(entry, true))
	panel.mouse_exited.connect(_on_stationed_hover.bind(entry, false))

	var content := Control.new()
	content.name = "StationedContent"
	content.custom_minimum_size = STATIONED_PANEL_SIZE
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 内部贴图大于可视区，由内容层裁剪；超出部分不绘制到边框外。
	content.clip_contents = true
	panel.add_child(content)

	var icon := _make_stationed_icon(entry)
	if icon != null:
		# 士兵角色贴图放大并裁剪；旗帜/通用图标保持原尺寸居中。
		var is_soldier: bool = icon is EncounterPortrait
		var icon_size: Vector2 = STATIONED_SOLDIER_ICON_SIZE \
			if is_soldier else STATIONED_BANNER_ICON_SIZE
		icon.custom_minimum_size = icon_size
		icon.size = icon_size
		icon.position = (STATIONED_PANEL_SIZE - icon_size) * 0.5
		if is_soldier:
			icon.position += STATIONED_SOLDIER_ICON_OFFSET
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(icon)

	var count_label := Label.new()
	count_label.name = "StationedCount"
	count_label.text = str(int(entry.get("count", 0)))
	count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	count_label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(15))
	count_label.add_theme_color_override("font_color", Color.WHITE)
	count_label.add_theme_color_override(
		"font_outline_color", Color(0.0, 0.0, 0.0, 0.95)
	)
	count_label.add_theme_constant_override("outline_size", 4)
	count_label.anchor_left = 1.0
	count_label.anchor_top = 1.0
	count_label.anchor_right = 1.0
	count_label.anchor_bottom = 1.0
	# 字号增大后同步扩展右下角文本区域，保持贴边且不裁切数字。
	count_label.offset_left = -40.0
	count_label.offset_top = -24.0
	count_label.offset_right = -4.0
	count_label.offset_bottom = -2.0
	content.add_child(count_label)

	# 左上角身份标识：只按真实身份数据显示；普通停留部队两种都不显示。
	var badge_path: String = _stationed_badge_path(entry)
	if not badge_path.is_empty():
		var badge := _make_stationed_badge(badge_path)
		if badge != null:
			content.add_child(badge)
	return panel


## 驻扎条目身份标识贴图：驻军优先按 kind，村民按真实部队类型。
func _stationed_badge_path(entry: Dictionary) -> String:
	if str(entry.get("kind", "")) == "garrison":
		return STATIONED_GARRISON_BADGE_PATH
	if bool(entry.get("is_villager", false)):
		return STATIONED_VILLAGER_BADGE_PATH
	return ""


## 左上角身份标识：先裁掉 PNG 透明留白再等比放入固定方框，
## 避免图标主体视觉偏移、过小或被裁切；不改变面板尺寸。
func _make_stationed_badge(texture_path: String) -> TextureRect:
	var texture := _load_texture(texture_path)
	if texture == null:
		return null
	var badge := TextureRect.new()
	badge.name = "StationedBadge"
	badge.texture = TextureRegion.get_trimmed_texture(texture)
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.position = STATIONED_BADGE_MARGIN
	badge.size = STATIONED_BADGE_SIZE
	return badge


func _make_stationed_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.10, 0.12, 0.72)
	style.border_color = Color(0.68, 0.62, 0.48, 0.65)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(0.0)
	return style


func _stationed_entry_key(entry: Dictionary) -> String:
	return "%s|%s|%s" % [
		str(entry.get("kind", "")),
		str(entry.get("party_id", "")),
		str(entry.get("settlement_id", "")),
	]


func _make_stationed_icon(entry: Dictionary) -> Control:
	# 城堡驻军使用所属家族旗帜，绝对不回退到城堡建筑贴图。
	if str(entry.get("kind", "")) == "garrison":
		var garrison_banner := _stationed_banner_texture(entry)
		if garrison_banner != null:
			return _make_texture_icon(garrison_banner)
	var unit_id: String = str(entry.get("unit_id", ""))
	if not unit_id.is_empty() and _context != null:
		var unit := _context.unit_manager.get_unit(unit_id)
		if unit != null and unit.is_alive():
			var portrait = EncounterPortraitScript.new()
			portrait.name = "StationedPortrait"
			portrait.configure_preview(STATIONED_SOLDIER_ICON_SIZE)
			portrait.setup(_context.unit_manager)
			portrait.show_leader(unit)
			portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
			return portrait
	# 其他部队同样优先使用家族旗帜，最后才回退到通用部队图标。
	var banner := _stationed_banner_texture(entry)
	if banner != null:
		return _make_texture_icon(banner)
	var fallback := _load_texture(TOP_INFO_ICON_TROOP_PATH)
	return _make_texture_icon(fallback) if fallback != null else null


## 唯一旗帜来源：驻军所属家族旗帜；村民使用村民通用旗帜。
## 缺失时使用通用家族旗帜回退。
func _stationed_banner_texture(entry: Dictionary) -> Texture2D:
	# 村民队伍不读取家族旗帜，统一使用村民通用旗帜。
	if bool(entry.get("is_villager", false)):
		return _load_texture(VILLAGER_BANNER_PATH)
	# 先取真实所属家族的旗帜，再回退到地点视觉家族旗帜。
	var house_id: String = str(entry.get("house_id", ""))
	if not house_id.is_empty() and _context != null \
			and _context.house_manager != null:
		var house := _context.house_manager.get_house(house_id)
		if house != null:
			var house_banner := _load_family_banner(house.banner_id)
			if house_banner != null:
				return house_banner
	var family_id: String = str(entry.get("family_id", ""))
	var banner := _load_family_banner(family_id)
	if banner != null:
		return banner
	# 通用回退：按 family_id 稳定排序后取第一个存在的家族旗帜资源。
	if _context == null or _context.family_registry == null:
		return null
	var configs: Array[FamilyConfig] = _context.family_registry.get_all_configs()
	configs.sort_custom(func(a: FamilyConfig, b: FamilyConfig) -> bool:
		return a.family_id < b.family_id
	)
	for config: FamilyConfig in configs:
		if config == null or config.banner_texture_path.is_empty():
			continue
		banner = _load_family_banner(config.family_id)
		if banner != null:
			return banner
	return null


func _load_family_banner(family_id: String) -> Texture2D:
	var family := _get_family_config(family_id)
	if family == null or family.banner_texture_path.is_empty():
		return null
	var texture := _load_texture(family.banner_texture_path)
	if texture == null:
		return null
	var trimmed: Texture2D = TextureRegion.get_trimmed_texture(texture)
	return trimmed if trimmed != null else texture


func _make_texture_icon(texture: Texture2D) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


# ---------------------------------------------------------------------------
# 驻扎部队悬浮提示（普通 / ALT 详情）
# ---------------------------------------------------------------------------


func _build_stationed_tooltip() -> void:
	_stationed_tooltip = PanelContainer.new()
	_stationed_tooltip.name = "StationedTooltip"
	_stationed_tooltip.visible = false
	_stationed_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stationed_tooltip.custom_minimum_size = Vector2(
		STATIONED_TOOLTIP_WIDTH, 0.0
	)
	_ui_root.add_child(_stationed_tooltip)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_stationed_tooltip.add_child(margin)

	_stationed_tooltip_content = VBoxContainer.new()
	_stationed_tooltip_content.name = "StationedTooltipContent"
	_stationed_tooltip_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stationed_tooltip_content.add_theme_constant_override("separation", 3)
	margin.add_child(_stationed_tooltip_content)


func _on_stationed_hover(entry: Dictionary, entered: bool) -> void:
	if entered:
		_stationed_hover_entry = entry.duplicate(true)
		_stationed_signature = ""
		_refresh_stationed_tooltip()
		_position_stationed_tooltip(get_viewport().get_mouse_position())
		return
	if _stationed_entry_key(entry) == _stationed_entry_key(
		_stationed_hover_entry
	):
		_hide_stationed_tooltip()


func _hide_stationed_tooltip() -> void:
	_stationed_hover_entry = {}
	_stationed_signature = ""
	if _stationed_tooltip != null:
		_stationed_tooltip.visible = false
	if _stationed_tooltip_content != null:
		for child: Node in _stationed_tooltip_content.get_children():
			_stationed_tooltip_content.remove_child(child)
			child.queue_free()


func _refresh_stationed_tooltip() -> void:
	if _stationed_tooltip == null or _stationed_tooltip_content == null:
		return
	if _stationed_hover_entry.is_empty() or _context == null:
		_hide_stationed_tooltip()
		return
	var lines: Array[String] = _stationed_tooltip_lines()
	if lines.is_empty():
		_hide_stationed_tooltip()
		return
	var signature: String = "%s|%s|%s" % [
		"ALT" if _alt_detail_active else "NORMAL",
		_stationed_entry_key(_stationed_hover_entry),
		"\n".join(PackedStringArray(lines)),
	]
	if signature == _stationed_signature:
		_stationed_tooltip.visible = true
		return
	_stationed_signature = signature

	for child: Node in _stationed_tooltip_content.get_children():
		_stationed_tooltip_content.remove_child(child)
		child.queue_free()
	for line: String in lines:
		var label := _make_label(line, 14)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stationed_tooltip_content.add_child(label)
	var hint_height: float = 0.0
	if not _alt_detail_active:
		_stationed_tooltip_content.add_child(_make_alt_hint_label())
		hint_height = ALT_HINT_HEIGHT

	var height: float = maxf(
		72.0, float(lines.size()) * 21.0 + 20.0 + hint_height
	)
	_stationed_tooltip.custom_minimum_size = Vector2(
		STATIONED_TOOLTIP_WIDTH, height
	)
	_stationed_tooltip.size = Vector2(STATIONED_TOOLTIP_WIDTH, height)
	_stationed_tooltip.visible = true


func _stationed_tooltip_lines() -> Array[String]:
	var lines: Array[String] = []
	var entry: Dictionary = _stationed_hover_entry
	var count: int = int(entry.get("count", 0))
	if str(entry.get("kind", "")) == "garrison":
		lines.append("城堡驻军")
		lines.append("类型：城堡驻军")
		var settlement_name: String = str(entry.get("settlement_name", ""))
		var family_name: String = str(entry.get("family_name", ""))
		if not settlement_name.is_empty() or not family_name.is_empty():
			lines.append("所属：%s · %s" % [
				settlement_name if not settlement_name.is_empty() else "未知城堡",
				family_name if not family_name.is_empty() else "未知家族",
			])
		lines.append("驻军人数：%d" % count)
	else:
		lines.append(str(entry.get("name", "部队")))
		lines.append("类型：%s" % str(entry.get("type_text", "个人部队")))
		var leader_name: String = str(entry.get("leader_name", ""))
		if not leader_name.is_empty():
			lines.append("领袖：%s" % leader_name)
		lines.append("人数：%d" % count)

	if _alt_detail_active:
		var composition: Dictionary = entry.get("composition", {}) as Dictionary
		lines.append("────────")
		lines.append("步兵：%d    远程：%d    骑兵：%d" % [
			int(composition.get("infantry", 0)),
			int(composition.get("ranged", 0)),
			int(composition.get("cavalry", 0)),
		])
	return lines


func _position_stationed_tooltip(screen_position: Vector2) -> void:
	if _stationed_tooltip == null:
		return
	var viewport_size := get_viewport_rect().size
	var panel_size := Vector2(
		STATIONED_TOOLTIP_WIDTH,
		maxf(_stationed_tooltip.custom_minimum_size.y, 72.0)
	)
	var desired := screen_position + Vector2(18.0, 22.0)
	desired.x = clampf(
		desired.x, 8.0, maxf(8.0, viewport_size.x - panel_size.x - 8.0)
	)
	desired.y = clampf(
		desired.y, 8.0, maxf(8.0, viewport_size.y - panel_size.y - 8.0)
	)
	_stationed_tooltip.position = desired


## 测试接口：返回驻扎部队悬浮提示当前文本。
func get_stationed_tooltip_text() -> String:
	if _stationed_tooltip_content == null:
		return ""
	var lines: Array[String] = []
	for child: Node in _stationed_tooltip_content.get_children():
		var label := child as Label
		if label != null:
			lines.append(label.text)
	return "\n".join(PackedStringArray(lines))


func is_stationed_tooltip_visible() -> bool:
	return _stationed_tooltip != null and _stationed_tooltip.visible


func set_stationed_hover_for_test(entry: Dictionary, entered: bool) -> void:
	_on_stationed_hover(entry, entered)


## 所有 ALT Tooltip 的普通状态共用同一行弱化操作提示。
func _make_alt_hint_label() -> Label:
	var label := _make_label(ALT_HINT_TEXT, ALT_HINT_FONT_SIZE)
	label.name = "AltDetailHint"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.modulate = Color(1.0, 1.0, 1.0, 0.55)
	return label


func _on_settlement_recruit_pressed() -> void:
	var settlement := _context.settlement_manager.get_settlement(
		_settlement_latch_id
	)
	if settlement == null:
		return
	var player_lord: LordData = _context.get_player_lord()
	if player_lord == null:
		_settlement_recruit_status_label.text = "没有有效的玩家领主身份"
		return
	var success: bool = _context.fief_recruitment_manager.recruit_group(
		settlement.settlement_id, player_lord.lord_id
	)
	if success:
		_settlement_recruit_status_label.text = "已征召 1 组采邑，共 6 人。"
	else:
		_settlement_recruit_status_label.text = \
			_context.fief_recruitment_manager.last_error
	# 无论成功失败都以当前权威数据刷新，重复点击不会产生额外单位。
	_refresh_settlement_info(settlement)


func _on_settlement_leave_pressed() -> void:
	# 市场打开时正常流程不可见地点面板；这里兜底，避免残留覆盖层。
	if _market_panel != null and _market_panel.visible:
		_market_panel.close()
	if _settlement_garrison_panel != null:
		_settlement_garrison_panel.reset()
	if _tavern_panel != null:
		_tavern_panel.reset()
	if _prisoner_sale_panel != null and _prisoner_sale_panel.visible:
		_prisoner_sale_panel.reset()
	if _mercenary_recruit_panel != null and _mercenary_recruit_panel.visible:
		_mercenary_recruit_panel.reset()
	_show_settlement_info_view()
	_settlement_panel.visible = false
	_overlays.release_pause("settlement")
	# 不恢复时间：离开地点后仍保持暂停，玩家需主动选择 1x / 2x。
	_refresh_time_buttons()
	_update_time_ui()


func _on_settlement_enter_pressed() -> void:
	if _settlement_latch_id.is_empty():
		return
	enter_settlement(_settlement_latch_id)


## 兼容旧调用：村庄入口只接受村庄类型，内部走统一的地点场景入口。
func enter_village(settlement_id: String) -> bool:
	if _context == null:
		return false
	var settlement := _context.settlement_manager.get_settlement(settlement_id)
	if settlement == null \
			or settlement.settlement_type != SettlementData.SettlementType.VILLAGE:
		return false
	return enter_settlement(settlement_id)


## 进入地点小场景：村庄/城镇/城堡按建筑类型加载各自场景。
## 只切换表现场景，不复制或修改玩家部队权威数据。
func enter_settlement(settlement_id: String) -> bool:
	if _context == null or _settlement_entry_pending:
		return false
	var settlement := _context.settlement_manager.get_settlement(settlement_id)
	if settlement == null:
		return false
	var scene_path: String = _resolve_settlement_scene_path(settlement)
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		push_error("地点场景不存在: %s" % scene_path)
		return false

	_settlement_entry_pending = true
	_pending_settlement_interaction_id = ""
	GameManager.current_settlement_id = settlement_id
	GameManager.small_scene_return_base_speed = TimeManager.get_base_world_speed()

	# 先压入 small_scene 暂停，再释放地点面板暂停，保证切换期间世界不恢复运行。
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)
	TimeManager.push_pause(GameManager.PAUSE_REASON_SMALL_SCENE)
	if _settlement_garrison_panel != null:
		_settlement_garrison_panel.reset()
	if _tavern_panel != null:
		_tavern_panel.reset()
	if _prisoner_sale_panel != null and _prisoner_sale_panel.visible:
		_prisoner_sale_panel.reset()
	if _mercenary_recruit_panel != null and _mercenary_recruit_panel.visible:
		_mercenary_recruit_panel.reset()
	_show_settlement_info_view()
	_settlement_panel.visible = false
	_overlays.release_pause("settlement")

	var error: Error = SceneManager.change_scene(scene_path)
	if error != OK:
		TimeManager.pop_pause(GameManager.PAUSE_REASON_SMALL_SCENE)
		_overlays.acquire_pause("settlement")
		_settlement_panel.visible = true
		_settlement_entry_pending = false
		push_error("无法进入地点场景（错误码 %s）" % error)
		return false

	_settlement_entry_pending = false
	EventBus.settlement_entered.emit(settlement_id, _context.player_party_id)
	return true


## 地点场景路径：自定义路径优先；村庄旧存档的横板路径统一回到原有村庄；
## 城镇/城堡旧存档缺失路径时按建筑类型回退到默认模板。
func _resolve_settlement_scene_path(settlement: SettlementData) -> String:
	var scene_path: String = settlement.scene_path
	match settlement.settlement_type:
		SettlementData.SettlementType.VILLAGE:
			if scene_path.is_empty() \
					or scene_path == SceneManager.SIDE_SCROLL_VILLAGE_SCENE:
				return SceneManager.VILLAGE_SCENE
			return scene_path
		SettlementData.SettlementType.TOWN:
			return SceneManager.TOWN_SCENE if scene_path.is_empty() else scene_path
		SettlementData.SettlementType.CASTLE:
			return SceneManager.CASTLE_SCENE if scene_path.is_empty() else scene_path
		_:
			return scene_path


## 只有玩家主动点击地点后创建的 pending 状态才会在真正抵达时打开面板。
## 普通移动、追逐或途径村庄不会创建该状态。
func _check_pending_settlement_interaction() -> void:
	if _pending_settlement_interaction_id.is_empty():
		return
	if _context == null or _player_party == null or _battle_transition_started:
		_pending_settlement_interaction_id = ""
		return
	var settlement := _context.settlement_manager.get_settlement(
		_pending_settlement_interaction_id
	)
	if settlement == null or not _player_party.is_available_for_world():
		_pending_settlement_interaction_id = ""
		return
	# 其他面板（存档/部队/遭遇等）打开时不消费 pending，避免误触发。
	if _is_input_blocked():
		return

	var distance: float = _player_party.world_position.distance_to(
		settlement.world_position
	)
	# 移动目标仍必须是该地点；被其他系统改写目标后不得继续等待。
	var target_matches: bool = (
		_player_party.target_position.distance_to(settlement.world_position)
		<= SETTLEMENT_INTERACTION_RADIUS
	)
	if _player_party.movement_state == PartyData.MovementState.MOVING:
		if not target_matches:
			_pending_settlement_interaction_id = ""
		return

	if distance <= SETTLEMENT_INTERACTION_RADIUS and target_matches:
		_pending_settlement_interaction_id = ""
		_open_settlement(settlement)
		return
	# 已停止但不在目标地点附近：取消本次地点交互。
	_pending_settlement_interaction_id = ""


func _check_party_interaction() -> void:
	if _battle_transition_started or _context == null or _player_party == null:
		return
	if _has_open_modal(false):
		return

	if _party_latch_id.is_empty():
		# 只有玩家主动点击过的目标才允许自动打开普通部队对话。
		# 普通寻路或追击途中路过的中立/无关部队不再按距离强制弹窗。
		if not _is_focusing_party():
			return
		var focus := _context.party_manager.get_party(_player_party.focus_party_id)
		if focus == null or focus.party_id == _context.player_party_id:
			_player_party.focus_party_id = ""
			return
		if focus.member_unit_ids.is_empty():
			_player_party.focus_party_id = ""
			return
		# 目标正在战斗：追击关系保留，等战斗结束后重新判断，不打开普通对话。
		if not focus.is_available_for_world():
			if focus.battle_state != PartyData.BattleState.IN_BATTLE:
				_player_party.focus_party_id = ""
			return
		# 敌对目标由 EncounterManager 的主动遭遇流程处理，不在普通对话入口开战。
		if _context.faction_manager.is_party_hostile(
			_player_party.party_id, focus.party_id
		):
			return
		var closest := Geometry2D.get_closest_point_to_segment(
			focus.world_position, _last_player_position, _player_party.world_position
		)
		if closest.distance_to(focus.world_position) > PARTY_INTERACTION_RADIUS:
			return
		# 抵达后：家族领主使用通用对话；其他部队保留普通部队对话面板。
		if _lord_noble_of_party(focus) != null:
			_open_lord_dialogue(focus)
			return
		_open_party_dialogue(focus)
	else:
		var active := _context.party_manager.get_party(_party_latch_id)
		if active == null \
				or _player_party.world_position.distance_to(active.world_position) \
				> PARTY_INTERACTION_EXIT_RADIUS:
			_party_latch_id = ""


## 离屏战斗期间玩家接近战场时，按阵营关系自动加入并切换到战斗场景。
## 玩家接近进行中的离屏战斗交互面板。
func _on_player_battle_interaction_requested(
	interaction_id: String, battle_id: String
) -> void:
	if _context == null or _player_party == null or _battle_interaction_panel == null:
		if _context != null:
			_context.encounter_manager.clear_pending_battle_interaction()
		return
	if _battle_interaction_panel.visible:
		return
	var pending_interaction: Dictionary = (
		_context.encounter_manager.get_pending_battle_interaction()
	)
	if pending_interaction.is_empty() \
			or str(pending_interaction.get("interaction_id", "")) != interaction_id:
		return
	if _battle_transition_started or _encounter_panel.visible \
			or (_encounter_dialogue_panel != null and _encounter_dialogue_panel.visible) \
			or _save_panel.is_open() or _settlement_panel.visible \
			or _party_panel.visible or _party_manage_panel.visible \
			or (_encyclopedia_panel != null and _encyclopedia_panel.is_open()):
		_context.encounter_manager.clear_pending_battle_interaction()
		return

	var battle: BattleSession = _context.battle_manager.get_battle(battle_id)
	if battle == null or not battle.offscreen \
			or battle.is_party_involved(_context.player_party_id):
		_context.encounter_manager.clear_pending_battle_interaction()
		return
	if not _player_party.is_available_for_world() \
			or _player_party.member_unit_ids.is_empty():
		_context.encounter_manager.clear_pending_battle_interaction()
		return
	if _context.battle_manager.get_join_side(
		_context.player_party_id, battle_id
	) < 0:
		_context.encounter_manager.clear_pending_battle_interaction()
		return

	_battle_interaction_id = interaction_id
	_battle_interaction_battle_id = battle_id
	_context.world_map_manager.stop_party(_context.player_party_id)
	_battle_interaction_summary_label.text = _battle_interaction_summary(battle)
	_battle_interaction_status_label.text = ""
	_battle_interaction_panel.visible = true

	_overlays.acquire_pause("battle_interaction")
	_set_time_buttons_enabled(false)
	_update_time_ui()


func _on_battle_join_pressed() -> void:
	if _context == null or _player_party == null or _battle_interaction_panel == null:
		return
	if not _battle_interaction_panel.visible:
		return
	var pending: Dictionary = _context.encounter_manager.get_pending_battle_interaction()
	if pending.is_empty() \
			or str(pending.get("interaction_id", "")) != _battle_interaction_id:
		cancel_battle_interaction()
		return

	var battle_id: String = str(pending.get("battle_id", ""))
	var battle: BattleSession = _context.battle_manager.get_battle(battle_id)
	if battle == null or not battle.offscreen \
			or battle.is_party_involved(_context.player_party_id):
		_battle_interaction_status_label.text = "战斗已经结束"
		cancel_battle_interaction()
		return
	if not _player_party.is_available_for_world() \
			or _player_party.member_unit_ids.is_empty():
		_battle_interaction_status_label.text = "玩家部队无法参战"
		cancel_battle_interaction()
		return

	_context.world_map_manager.stop_party(_context.player_party_id)
	# 先置位，避免其他流程在场景切换前重复触发。
	_battle_transition_started = true
	if not _context.battle_manager.try_join_battle(
		_context.player_party_id, battle_id
	):
		_battle_transition_started = false
		_battle_interaction_status_label.text = "无法加入该战斗"
		return

	var error: Error = SceneManager.change_scene(SceneManager.FORMATION_BATTLE_SCENE)
	if error != OK:
		_context.battle_manager.abort_battle(battle_id)
		_battle_transition_started = false
		_battle_interaction_status_label.text = "战斗场景加载失败"
		cancel_battle_interaction()
		return

	_context.encounter_manager.clear_pending_battle_interaction()
	_battle_interaction_id = ""
	_battle_interaction_battle_id = ""
	_battle_interaction_panel.visible = false
	_overlays.release_pause("battle_interaction")


func _on_battle_leave_pressed() -> void:
	if _context == null or _battle_interaction_panel == null:
		return
	if not _battle_interaction_panel.visible:
		return
	var pending: Dictionary = _context.encounter_manager.get_pending_battle_interaction()
	var battle_id: String = str(pending.get("battle_id", _battle_interaction_battle_id))

	_battle_interaction_panel.visible = false
	_overlays.release_pause("battle_interaction")
	if not battle_id.is_empty():
		# 记录拒绝，避免玩家停留在交互范围内时反复弹出。
		_context.encounter_manager.decline_battle_interaction(battle_id)
	else:
		_context.encounter_manager.clear_pending_battle_interaction()
	_battle_interaction_id = ""
	_battle_interaction_battle_id = ""
	_refresh_time_buttons()
	_update_time_ui()


## 对话/战斗状态变化时关闭面板，清理本次交互暂停与待处理请求。
func cancel_battle_interaction() -> void:
	if _battle_interaction_panel != null:
		_battle_interaction_panel.visible = false
	_overlays.release_pause("battle_interaction")
	if _context != null:
		_context.encounter_manager.clear_pending_battle_interaction()
	_battle_interaction_id = ""
	_battle_interaction_battle_id = ""
	_refresh_time_buttons()
	_update_time_ui()


## 面板打开期间检查战斗是否仍然有效；无效时关闭并清理暂停。
func _validate_battle_interaction() -> void:
	if _battle_interaction_panel == null or not _battle_interaction_panel.visible:
		return
	if _context == null:
		return
	var pending: Dictionary = _context.encounter_manager.get_pending_battle_interaction()
	if pending.is_empty():
		cancel_battle_interaction()
		return
	var battle: BattleSession = _context.battle_manager.get_battle(
		str(pending.get("battle_id", ""))
	)
	if battle == null or not battle.offscreen:
		cancel_battle_interaction()
		return
	if battle.is_party_involved(_context.player_party_id):
		cancel_battle_interaction()


func _battle_interaction_summary(battle: BattleSession) -> String:
	if battle == null:
		return "战斗信息不可用"
	var side_texts: Array[String] = []
	for side_index: int in battle.get_side_indices():
		var names: Array[String] = []
		for party_id: String in battle.get_side_party_ids(side_index):
			var party := _context.party_manager.get_party(party_id)
			if party != null:
				names.append(party.party_name)
		if names.is_empty():
			names.append("未知部队")
		side_texts.append("、".join(names))
	return "交战方：%s\n已持续：%.1f 秒" % [
		"  VS  ".join(side_texts), battle.elapsed_world_seconds
	]


func _on_battle_participants_updated(_battle_id: String) -> void:
	_update_battle_display()


## 封地征召成功：在对应部队图标上方浮出提示；日志由 WorldLogManager 独立处理。
func _on_fief_recruited(
	recruiter_party_id: String,
	_settlement_id: String,
	groups: int,
	_is_player_recruiter: bool
) -> void:
	var icon := _party_icons.get(recruiter_party_id) as PartyIcon
	if icon == null or not is_instance_valid(icon):
		return
	icon.show_floating_text("招募了%d组采邑" % maxi(1, groups))


## 玩家或 NPC 在村庄招募冒险者成功：复用部队图标浮动提示。
## 文本由实际招募到的兵种与数量生成，不在 UI 内推断招募结果。
func _on_adventurers_recruited(
	party_id: String,
	_settlement_id: String,
	counts: Dictionary,
	_total: int,
	_is_player_recruiter: bool
) -> void:
	var icon := _party_icons.get(party_id) as PartyIcon
	if icon == null or not is_instance_valid(icon):
		return
	var parts: Array[String] = []
	for config_id_value: Variant in counts:
		var count: int = int(counts[config_id_value])
		if count <= 0:
			continue
		var config_id: String = str(config_id_value)
		var config: UnitConfig = _context.unit_manager.get_unit_config(config_id) \
			if _context != null else null
		var unit_name: String = config.display_name if config != null else config_id
		parts.append("%d 个%s" % [count, unit_name])
	if parts.is_empty():
		return
	icon.show_floating_text("招募了%s" % "、".join(parts))


## NPC 补给采购成功：在部队图标上方浮出一次简要提示，不写玩家世界日志。
func _on_npc_supply_purchased(
	party_id: String, bread_count: int, fodder_count: int
) -> void:
	var icon := _party_icons.get(party_id) as PartyIcon
	if icon == null or not is_instance_valid(icon):
		return
	var parts: Array[String] = []
	if bread_count > 0:
		parts.append("面包+%d" % bread_count)
	if fodder_count > 0:
		parts.append("草料+%d" % fodder_count)
	if parts.is_empty():
		return
	icon.show_floating_text("补给 %s" % " ".join(parts))


## 村民队伍在目标地点完成实际交付/出售：复用部队图标的浮动 TIPS。
## 文本只使用事件携带的实际数量与地点名，没有交易时不会收到该信号。
func _on_villager_trade_completed(
	party_id: String,
	settlement_id: String,
	settlement_name: String,
	food_delivered: int,
	sold_items: Dictionary
) -> void:
	var icon := _party_icons.get(party_id) as PartyIcon
	var icon_available: bool = icon != null and is_instance_valid(icon)
	var sold_parts: Array[String] = []
	var sold_total: int = 0
	for item_id_value: Variant in sold_items.keys():
		var count: int = int(sold_items[item_id_value])
		if count <= 0:
			continue
		var item_id: String = str(item_id_value)
		var item_name: String = item_id
		if _context != null and _context.item_manager != null:
			var display_name: String = _context.item_manager.get_display_name(
				item_id
			)
			if not display_name.strip_edges().is_empty():
				item_name = display_name
		sold_parts.append("%s×%d" % [item_name, count])
		sold_total += count
	var text: String = ""
	if food_delivered > 0 and sold_total > 0:
		text = "村民向%s提供%d存粮，出售%s" % [
			settlement_name, food_delivered, "、".join(sold_parts)
		]
	elif food_delivered > 0:
		text = "村民向%s提供%d存粮" % [settlement_name, food_delivered]
	elif sold_total > 0:
		text = "村民在%s出售%s" % [
			settlement_name, "、".join(sold_parts)
		]
	if text.is_empty():
		return
	# 村民进入地点后普通图标已隐藏，TIPS 改为在建筑位置浮出，
	# 保证“实际交易发生时才提示”仍然可见。
	if icon_available and icon.visible and not _stationed_party_ids.has(party_id):
		icon.show_floating_text(text)
		return
	var anchor := Vector2.ZERO
	if _context != null:
		var settlement := _context.settlement_manager.get_settlement(settlement_id)
		if settlement != null:
			anchor = settlement.world_position
		elif icon_available:
			anchor = icon.position
	_show_world_floating_text(anchor + Vector2(0.0, -30.0), text)


## 世界坐标浮动提示：与部队图标浮字同风格，用于图标隐藏（停留/交易）时。
## 纯表现，不进入存档。
func _show_world_floating_text(world_position: Vector2, text: String) -> void:
	if world_entities == null or text.strip_edges().is_empty():
		return
	var label := Label.new()
	label.name = "WorldFloatingText"
	label.text = text
	label.position = world_position - Vector2(180.0, 26.0)
	label.size = Vector2(360.0, 30.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 40
	label.theme = UiTheme.create()
	label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(17))
	label.add_theme_color_override("font_color", Color("#ffe6a8"))
	label.add_theme_color_override(
		"font_shadow_color", Color(0.0, 0.0, 0.0, 0.9)
	)
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	world_entities.add_child(label)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 34.0, 2.2)
	tween.tween_property(label, "modulate:a", 0.0, 2.2).set_delay(0.77)
	tween.chain().tween_callback(label.queue_free)


func get_party_icon(party_id: String) -> PartyIcon:
	return _party_icons.get(party_id) as PartyIcon


func _on_battle_started(battle_id: String) -> void:
	if _battle_transition_started or _context == null:
		return
	var battle: BattleSession = _context.battle_manager.get_battle(battle_id)
	if battle == null or battle.offscreen or not battle.player_involved:
		return
	_pending_settlement_interaction_id = ""
	_battle_transition_started = true
	call_deferred("_enter_battle_scene")


func _enter_battle_scene() -> void:
	var error: Error = SceneManager.change_scene(SceneManager.FORMATION_BATTLE_SCENE)
	if error == OK:
		return
	if _context != null and _context.battle_manager.current_battle != null:
		_context.battle_manager.abort_battle(_context.battle_manager.current_battle.battle_id)
	_battle_transition_started = false
	push_error("无法进入战斗场景（错误码 %s）" % error)


func _open_party_dialogue(party: PartyData) -> void:
	if _party_panel.visible or party == null:
		return
	if party.party_id == _context.player_party_id:
		return

	_party_latch_id = party.party_id
	_battle_transition_started = false
	_hide_attack_confirm()
	_attack_confirm_target_id = ""
	_player_party.focus_party_id = ""
	_context.world_map_manager.stop_party(_context.player_party_id)

	_overlays.acquire_pause("party_dialogue")

	var leader := _party_leader(party)
	_party_name_label.text = _party_leader_name(party, leader)
	_party_faction_label.text = "阵营：%s" % _faction_display_name(party.faction_id)
	_party_troop_label.text = "兵力：%d" % party.member_unit_ids.size()
	_party_dialogue_label.text = _encounter_dialogue_text(
		EncounterManager.EncounterReason.PLAYER_INITIATED, party
	)
	if _party_portrait != null:
		_party_portrait.show_leader(leader)
	_party_status_label.text = ""
	# 只针对“被点击部队所在的那一场战斗”判断加入；
	# 世界上其他位置的战斗不影响本次对话。
	var target_battle: BattleSession = _context.battle_manager.get_battle_for_party(
		party.party_id
	)
	var player_battle: BattleSession = _context.battle_manager.get_battle_for_party(
		_context.player_party_id
	)
	var can_join_active: bool = target_battle != null and target_battle.offscreen \
		and _context.battle_manager.can_party_join(
			_context.player_party_id, target_battle.battle_id
		)
	# 加入友军正在进行的战斗是协战，不算“同阵营开战”。
	var same_faction: bool = party.faction_id == _player_party.faction_id \
		and not can_join_active
	var protected_villager: bool = _is_party_protected_from_attack(party)
	var battle_block: String = ""
	if player_battle != null and not can_join_active:
		battle_block = "玩家部队当前正在战斗中"
	elif target_battle != null and not can_join_active:
		battle_block = _active_battle_block_reason(party)
	var unavailable_reason: String = ""
	if not can_join_active and player_battle == null:
		unavailable_reason = _party_unavailable_reason(party)
	if not _player_party.is_available_for_world():
		unavailable_reason = "玩家部队当前无法参战"

	_party_fight_joins_battle = can_join_active
	var attack_blocked: bool = same_faction or protected_villager
	_party_fight_button.text = "加入战斗" if can_join_active else "发起战斗"
	# 权限不允许主动攻击时直接不生成按钮，也不显示限制说明。
	# 加入友军正在进行的战斗属于协战，不受主动攻击权限影响。
	_party_fight_button.visible = can_join_active or not attack_blocked
	_party_fight_button.disabled = (
		same_faction
		or party.member_unit_ids.is_empty()
		or _player_party.member_unit_ids.is_empty()
		or not battle_block.is_empty()
		or not unavailable_reason.is_empty()
	)
	if attack_blocked:
		_party_status_label.text = ""
	elif not battle_block.is_empty():
		_party_status_label.text = battle_block
	elif not unavailable_reason.is_empty():
		_party_status_label.text = unavailable_reason
	elif _party_fight_button.disabled:
		_party_status_label.text = "双方都需要至少一名士兵才能开战"

	_party_panel.visible = true
	_set_time_buttons_enabled(false)
	_update_time_ui()


func _on_party_leave_pressed() -> void:
	_close_party_dialogue()
	_refresh_time_buttons()
	_update_time_ui()


func _close_party_dialogue() -> void:
	_party_panel.visible = false
	_hide_attack_confirm()
	_attack_confirm_target_id = ""
	_attack_confirm_in_progress = false
	if _party_portrait != null:
		_party_portrait.clear()
	_overlays.release_pause("party_dialogue")
	_hold_pause_after_dialogue()


## 目标部队所在战斗无法加入时返回原因；空字符串表示可以正常开始/加入。
## 只检查目标部队自己参与的那场战斗，世界其他战斗不会阻塞本次开战。
func _active_battle_block_reason(enemy: PartyData) -> String:
	if _context == null or enemy == null:
		return ""
	var battle: BattleSession = _context.battle_manager.get_battle_for_party(
		enemy.party_id
	)
	if battle == null:
		return ""
	if _context.battle_manager.get_battle_for_party(_context.player_party_id) != null:
		return "玩家部队当前正在战斗中"
	if not battle.offscreen:
		return "对方正在屏幕战斗中，暂时无法开战"
	if _context.battle_manager.get_join_side(
		_context.player_party_id, battle.battle_id
	) < 0:
		return "对方正在战斗中，靠近战场后可加入战斗"
	return ""


## 权限判定：村民队伍所属村庄归玩家家族或玩家所在王国时禁止主动攻击。
## 政治归属只由 FactionManager 按村庄 owner_house_id 解析，UI 不自行推断。
func _is_party_protected_from_attack(party: PartyData) -> bool:
	if _context == null or party == null or _context.faction_manager == null:
		return false
	return _context.faction_manager.is_villager_party_protected_from_player(
		party.party_id
	)


## 目标部队当前是否无法作为新的独立战斗对手；返回空字符串表示可用。
func _party_unavailable_reason(party: PartyData) -> String:
	if party == null:
		return "对方已经离开"
	match party.battle_state:
		PartyData.BattleState.DISABLED:
			return "该部队已无法参战"
		PartyData.BattleState.IN_BATTLE:
			return "对方正在战斗中"
		PartyData.BattleState.RETURNING:
			return "对方正在返回途中"
		_:
			return ""


## 加入当前战斗；成功后由调用方切换到战斗场景。
func _join_active_battle(battle: BattleSession) -> BattleSession:
	if battle == null or _context == null or _player_party == null:
		return null
	_context.world_map_manager.stop_party(_context.player_party_id)
	_battle_transition_started = true
	if not _context.battle_manager.try_join_battle(
		_context.player_party_id, battle.battle_id
	):
		_battle_transition_started = false
		_party_status_label.text = "无法加入该战斗"
		return null
	# try_join_battle 已压入战斗暂停；随后再释放对话暂停，避免中间帧恢复世界时间。
	_overlays.release_pause("party_dialogue")
	_party_panel.visible = false
	return _context.battle_manager.current_battle


## 只创建/加入战斗会话并锁定部队，不切换场景；供 UI 与自动化测试共用。
func begin_battle_with_party() -> BattleSession:
	if _battle_transition_started or _context == null or _player_party == null:
		return null
	var enemy := _context.party_manager.get_party(_party_latch_id)
	if enemy == null or enemy.party_id == _context.player_party_id:
		return null
	# 二次权限校验：即使绕过隐藏按钮直接调用统一入口，也不能攻击受保护村民。
	if _is_party_protected_from_attack(enemy):
		return null
	if not _player_party.is_available_for_world() \
			or _player_party.member_unit_ids.is_empty():
		_party_status_label.text = "玩家部队当前无法参战"
		return null

	# 玩家已在战斗中时不能再开新战斗。
	var player_battle: BattleSession = _context.battle_manager.get_battle_for_party(
		_context.player_party_id
	)
	if player_battle != null:
		_party_status_label.text = "玩家部队当前正在战斗中"
		return null

	# 目标部队所在战斗：允许加入该场；其他位置的战斗不阻塞开战。
	# 加入友军战斗属于协战，因此先于“同阵营”检查。
	var target_battle: BattleSession = _context.battle_manager.get_battle_for_party(
		enemy.party_id
	)
	var can_join_active: bool = target_battle != null and target_battle.offscreen \
		and _context.battle_manager.can_party_join(
			_context.player_party_id, target_battle.battle_id
		)
	if enemy.faction_id == _player_party.faction_id and not can_join_active:
		_party_status_label.text = "同一阵营无法开战"
		return null
	if target_battle != null:
		if can_join_active:
			return _join_active_battle(target_battle)
		_party_status_label.text = _active_battle_block_reason(enemy)
		return null

	var unavailable_reason := _party_unavailable_reason(enemy)
	if not unavailable_reason.is_empty():
		_party_status_label.text = unavailable_reason
		return null
	if enemy.member_unit_ids.is_empty():
		_party_status_label.text = "双方都需要至少一名士兵才能开战"
		return null

	var attacker_ids: Array[String] = [_context.player_party_id]
	var defender_ids: Array[String] = [enemy.party_id]
	# 先置位，避免 battle_started 信号再次触发场景切换。
	_battle_transition_started = true
	var session := _context.battle_manager.start_battle(
		attacker_ids, defender_ids, enemy.world_position
	)
	if session == null:
		_battle_transition_started = false
		_party_status_label.text = "无法开始战斗"
		return null

	# 玩家主动攻击已成功创建战斗：按目标家族与所属王国建立持续敌对关系。
	# 关系维护与派生全部由 FactionManager 负责，UI 不解读政治数据。
	_context.faction_manager.declare_player_hostility_against_party(enemy.party_id)

	# 先由 start_battle 压入战斗暂停，再释放对话暂停，避免中间帧恢复世界时间。
	_overlays.release_pause("party_dialogue")
	_party_panel.visible = false
	return session


func _on_party_fight_pressed() -> void:
	if _attack_confirm_in_progress:
		return
	# 加入友军正在进行的战斗属于协战，不是主动攻击，不弹确认。
	if _party_fight_joins_battle:
		_execute_party_fight()
		return
	_show_attack_confirm()


## 显示主动攻击确认；目标名称来自当前交互部队，取消不会修改任何状态。
func _show_attack_confirm() -> void:
	if _context == null or _attack_confirm_panel == null:
		return
	var enemy := _context.party_manager.get_party(_party_latch_id)
	if enemy == null or enemy.party_id == _context.player_party_id:
		return
	_attack_confirm_target_id = enemy.party_id
	_attack_confirm_label.text = "是否确定向 %s 发起攻击？" % enemy.party_name
	_attack_confirm_panel.visible = true


func _hide_attack_confirm() -> void:
	if _attack_confirm_panel != null:
		_attack_confirm_panel.visible = false


func _on_attack_cancel_pressed() -> void:
	_hide_attack_confirm()
	_attack_confirm_target_id = ""
	_attack_confirm_in_progress = false
	# 返回原部队交互面板；双方状态、HP、成员与阵营关系均未改变。
	if _party_status_label != null:
		_party_status_label.text = ""


func _on_attack_confirm_pressed() -> void:
	if _attack_confirm_in_progress or _attack_confirm_target_id.is_empty():
		return
	var enemy := _context.party_manager.get_party(_attack_confirm_target_id) \
		if _context != null else null
	var invalid_reason := _attack_confirmation_block_reason(enemy)
	if not invalid_reason.is_empty():
		_hide_attack_confirm()
		_party_status_label.text = invalid_reason
		return
	# 立即隐藏并置位，防止连续点击确认创建两场战斗。
	_attack_confirm_in_progress = true
	_hide_attack_confirm()
	var session := begin_battle_with_party()
	if session == null:
		_attack_confirm_in_progress = false
		_attack_confirm_target_id = ""
		return
	_attack_confirm_in_progress = false
	_attack_confirm_target_id = ""
	_enter_battle_after_confirmed_attack(session)


## 确认时重新校验所有可能已经变化的条件，不依赖打开面板时的旧状态。
func _attack_confirmation_block_reason(enemy: PartyData) -> String:
	if _context == null or _player_party == null:
		return "当前无法发起攻击"
	if _battle_transition_started:
		return "战斗正在切换中"
	if enemy == null:
		return "对方已经离开"
	if enemy.party_id == _context.player_party_id:
		return "无法攻击自己的部队"
	# 确认层再次校验权限，隐藏按钮之外的其他入口也不能攻击受保护村民。
	if _is_party_protected_from_attack(enemy):
		return "无法攻击该村民队伍"
	if not _player_party.is_available_for_world():
		return "玩家部队当前无法参战"
	if _player_party.member_unit_ids.is_empty():
		return "玩家部队需要至少一名士兵"
	if _context.battle_manager.get_battle_for_party(_context.player_party_id) != null:
		return "玩家部队当前正在战斗中"
	if not enemy.is_available_for_world():
		return _party_unavailable_reason(enemy)
	if enemy.member_unit_ids.is_empty():
		return "对方已经没有可参战士兵"
	if _context.battle_manager.get_battle_for_party(enemy.party_id) != null:
		return "对方正在战斗中，暂时无法发起攻击"
	if _context.faction_manager.is_party_friendly(
		_context.player_party_id, enemy.party_id
	):
		return "对方已成为友军，无法发起攻击"
	return ""


## 主动攻击确认通过后的统一入口：创建/加入战斗并切换场景。
func _execute_party_fight() -> void:
	var session := begin_battle_with_party()
	if session == null:
		return
	_enter_battle_after_confirmed_attack(session)


func _enter_battle_after_confirmed_attack(session: BattleSession) -> void:
	var error: Error = SceneManager.change_scene(SceneManager.FORMATION_BATTLE_SCENE)
	if error != OK:
		_context.battle_manager.finish_battle(
			session.battle_id, BattleSession.BattleResult.ABORTED
		)
		_battle_transition_started = false
		_overlays.acquire_pause("party_dialogue")
		_party_panel.visible = true
		_party_status_label.text = "战斗场景加载失败"
		_set_time_buttons_enabled(false)
		_update_time_ui()


## 对话/部队交互面板关闭后保持暂停。
## 覆盖层暂停释放后不会自动恢复对话前的 1x/2x 基线倍率；
## 这里把基础倍率落到暂停，玩家下一次主动点击再由现有地图交互规则
## （移动/跟随切 1x、双击切 2x、打开地点面板保持暂停）决定时间状态。
func _hold_pause_after_dialogue() -> void:
	TimeManager.set_base_world_speed(TimeManager.SPEED_PAUSED)


func _set_world_speed(speed: float) -> void:
	TimeManager.set_base_world_speed(speed)
	_update_time_ui()


func _on_pause_pressed() -> void:
	_set_world_speed(TimeManager.SPEED_PAUSED)


func _on_speed_one_pressed() -> void:
	_set_world_speed(TimeManager.SPEED_NORMAL)


func _on_speed_two_pressed() -> void:
	_set_world_speed(TimeManager.SPEED_DOUBLE)


func _on_save_pressed() -> void:
	if _save_panel.is_open() or _has_open_modal(true):
		return
	_save_panel.open()
	_overlays.acquire_pause("save")
	_set_time_buttons_enabled(false)
	_update_time_ui()


func _on_save_closed() -> void:
	_overlays.release_pause("save")
	_refresh_time_buttons()
	_update_time_ui()


## 右上角设置入口与 ESC 共用同一打开路径，保证不会创建多个弹窗。
func _on_settings_pressed() -> void:
	_open_settings_panel()


func _open_settings_panel() -> void:
	if _settings_panel == null or _settings_panel.is_open():
		return
	if _battle_transition_started or _has_open_modal(true):
		return
	_settings_panel.open()
	_overlays.acquire_pause("settings")
	_set_time_buttons_enabled(false)
	_update_time_ui()


func _close_settings_panel() -> void:
	if _settings_panel == null or not _settings_panel.is_open():
		return
	_settings_panel.close()


func _on_settings_closed() -> void:
	_overlays.release_pause("settings")
	_refresh_time_buttons()
	_update_time_ui()


## 游戏设置：进入独立场景；大地图场景退出时会释放自身暂停登记。
func _on_settings_game_settings_requested() -> void:
	_close_settings_panel()
	SceneManager.change_scene(SceneManager.GAME_SETTINGS_SCENE)


## 保存：复用现有保存面板与 GameManager/SaveManager 流程，不新建存档入口。
func _on_settings_save_requested() -> void:
	_close_settings_panel()
	_on_save_pressed()


## 保存并且退回主菜单：复用 GameManager/SaveManager 的正常保存流程。
## 只有写盘返回 OK 后才销毁当前世界并切换主菜单；失败时停留在游戏内。
func _on_settings_save_and_return_to_menu_requested() -> void:
	if _save_and_return_to_menu_in_progress:
		return
	_save_and_return_to_menu_in_progress = true
	var slot_name: String = _settings_save_slot()
	# 与“保存并且退出”一致：返回 OK 表示存档文件已完成写盘与校验。
	var error: Error = GameManager.save_game(slot_name)
	if error != OK:
		_save_and_return_to_menu_in_progress = false
		push_error(
			"保存并且退回主菜单失败：槽位=%s，错误码=%s（%s）"
			% [slot_name, error, error_string(error)]
		)
		_settings_panel.show_status(
			"保存失败（错误码 %s），未返回主菜单" % error
		)
		return
	_settings_panel.show_status("保存成功：%s，正在返回主菜单…" % slot_name)
	_return_to_main_menu()


## 返回游戏：只关闭设置弹窗并释放暂停，不保存、不重载场景、不重置世界。
func _on_settings_return_to_game_requested() -> void:
	_close_settings_panel()


## 设置流程使用的存档槽位：优先最近存档，没有存档时使用固定快速槽位。
func _settings_save_slot() -> String:
	var slot_name: String = SaveManager.get_latest_save_slot()
	if slot_name.is_empty():
		slot_name = DEFAULT_QUICK_SAVE_SLOT
	return slot_name


## 保存并且退出：沿用当前最近存档槽位；没有存档时使用固定快速槽位。
## 保存失败时保留游戏并显示原因，绝不退出。
func _on_settings_save_and_quit_requested() -> void:
	if _save_and_quit_in_progress:
		return
	_save_and_quit_in_progress = true
	var slot_name: String = SaveManager.get_latest_save_slot()
	if slot_name.is_empty():
		slot_name = DEFAULT_QUICK_SAVE_SLOT
	# GameManager -> SaveManager 为同步写盘并在返回前完成临时文件校验；
	# 返回 OK 表示文件已经落盘，此时才允许退出。
	var error: Error = GameManager.save_game(slot_name)
	if error != OK:
		_save_and_quit_in_progress = false
		push_error(
			"保存并且退出失败：槽位=%s，错误码=%s（%s）"
			% [slot_name, error, error_string(error)]
		)
		_settings_panel.show_status(
			"保存失败（错误码 %s），未退出" % error
		)
		return
	_settings_panel.show_status("保存成功：%s，正在退出…" % slot_name)
	GameManager.quit_game()


func _on_settings_quit_without_save_requested() -> void:
	# 二次确认已在设置弹窗内完成，这里只执行退出。
	GameManager.quit_game()


func _on_world_speed_changed(_effective_scale: float) -> void:
	_update_time_ui()


func _on_world_time_changed(_total_seconds: float) -> void:
	_update_time_ui()


## 只有玩家部队真正到达当前移动/跟随目标时自动暂停；NPC 到达不触发。
## 重新下达指令后旧目标不会产生 party_arrived，因此无需额外失效判断。
func _on_party_arrived(party_id: String) -> void:
	if _context == null or _player_party == null \
			or party_id != _context.player_party_id:
		return
	if _battle_transition_started:
		return
	_set_world_speed(TimeManager.SPEED_PAUSED)


## 被跟随目标进入建筑：WorldMapManager 已清除跟随指令与目标引用，
## 这里只清理玩家追逐焦点并暂停大地图时间。
func _on_follow_target_entered_settlement(
	follower_party_id: String,
	target_party_id: String,
	_settlement_id: String
) -> void:
	if _context == null or _player_party == null \
			or follower_party_id != _context.player_party_id:
		return
	if _player_party.focus_party_id == target_party_id:
		_player_party.focus_party_id = ""
	if _battle_transition_started:
		return
	_set_world_speed(TimeManager.SPEED_PAUSED)


func _update_time_ui() -> void:
	if _world_time_label == null:
		return
	# 昼夜窗口与暗色遮罩只读取世界累计时间；暂停时该值不变，表现也随之停住。
	if _day_night_clock != null:
		_day_night_clock.set_world_seconds(TimeManager.world_elapsed_seconds)
	if _day_night_overlay != null:
		_day_night_overlay.set_world_seconds(TimeManager.world_elapsed_seconds)
	var effective := TimeManager.get_effective_world_scale()
	var speed_text := "暂停"
	if is_equal_approx(effective, TimeManager.SPEED_NORMAL):
		speed_text = "1x"
	elif is_equal_approx(effective, TimeManager.SPEED_DOUBLE):
		speed_text = "2x"

	# 窄窗口下缩小居中时间字号，避免与右侧紧凑入口重叠；
	# 时间与倍率文本保持完整，按钮仍显示当前状态。
	# 场景退出时仍可能收到速度变化信号，此时没有可用 viewport。
	var wide_layout: bool = true
	if is_inside_tree():
		wide_layout = get_viewport_rect().size.x >= 1400.0
	_apply_top_info_layout()
	_world_time_label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(15 if wide_layout else 11))
	# 日期区域不再显示“世界时间：”前缀；日期本身略微右移贴近昼夜窗口。
	_world_time_label.text = "%s    倍率：%s" % [
		TimeManager.get_date_text(), speed_text
	]
	if _day_night_period_label != null:
		_day_night_period_label.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(15 if wide_layout else 11))
		_day_night_period_label.text = TimeManager.get_time_period()

	if _pause_tip_label != null:
		_pause_tip_label.visible = is_zero_approx(effective)

	if _pause_button != null:
		_pause_button.button_pressed = is_zero_approx(effective)
		_speed_one_button.button_pressed = is_equal_approx(effective, TimeManager.SPEED_NORMAL)
		_speed_two_button.button_pressed = is_equal_approx(effective, TimeManager.SPEED_DOUBLE)


## 大地图最终移动速度的唯一读取入口：调用 WorldMapManager 的统一计算，
## UI 不自行根据成员/坐骑/装备重算。显示格式与悬浮面板保持一致。
func _get_party_speed(party: PartyData) -> float:
	if party == null or _context == null or _context.world_map_manager == null:
		return 0.0
	return _context.world_map_manager.get_effective_movement_speed(party)


## 判断悬浮目标是否为玩家自身部队；玩家部队保留 ALT 移速明细，
## 其他部队只保留普通悬浮中的最终移速。
func _is_player_party(party: PartyData) -> bool:
	if party == null:
		return false
	if _player_party != null:
		return party.party_id == _player_party.party_id
	if _context != null and not _context.player_party_id.is_empty():
		return party.party_id == _context.player_party_id
	return party.is_player_controlled()


## 左侧被俘栏只展示状态：押送部队、玩家角色 HP 与恢复说明。
## 数据全部来自 CaptivityManager/UnitData，UI 不参与治疗或逃脱结算。
func _update_captive_ui() -> void:
	if _captive_panel == null or _context == null:
		return
	var captive: bool = _context.captivity_manager.is_player_captive()
	_captive_panel.visible = captive
	if not captive:
		return
	var captor := _context.party_manager.get_party(
		_context.captivity_manager.get_captor_party_id()
	)
	_captive_captor_label.text = "押送部队：%s" % (
		captor.party_name if captor != null else "未知"
	)
	var unit := _context.get_player_unit()
	if unit != null:
		_captive_hp_label.text = "生命：%d / %d" % [unit.current_hp, unit.max_hp]
	else:
		_captive_hp_label.text = "生命：未知"


# ---------------------------------------------------------------------------
# 顶部信息栏：金钱、部队移速与 Alt 详细提示
# ---------------------------------------------------------------------------


func _build_top_info_tooltip() -> void:
	_top_info_tooltip = PanelContainer.new()
	_top_info_tooltip.name = "TopInfoTooltip"
	_top_info_tooltip.visible = false
	_top_info_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_info_tooltip.custom_minimum_size = Vector2(340.0, 0.0)
	_ui_root.add_child(_top_info_tooltip)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_top_info_tooltip.add_child(margin)

	_top_info_content = VBoxContainer.new()
	_top_info_content.name = "TopInfoTooltipContent"
	_top_info_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_info_content.add_theme_constant_override("separation", 3)
	margin.add_child(_top_info_content)


## 图标与数值同属一个条目；悬浮事件挂在条目容器上，两者共同触发提示。
func _add_top_info_entry(
	parent: Control, icon_path: String, node_name: String, initial_text: String
) -> Label:
	var entry := HBoxContainer.new()
	entry.name = "%sEntry" % node_name
	entry.mouse_filter = Control.MOUSE_FILTER_STOP
	entry.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	entry.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	entry.add_theme_constant_override("separation", TOP_INFO_ICON_TEXT_GAP)
	parent.add_child(entry)

	var icon := TextureRect.new()
	icon.name = "%sIcon" % node_name
	icon.custom_minimum_size = TOP_INFO_ICON_SIZE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path) as Texture2D
	entry.add_child(icon)

	var label := _make_label(initial_text, TOP_INFO_FONT_SIZE)
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	entry.add_child(label)

	entry.mouse_entered.connect(_on_top_info_hover.bind(node_name, true))
	entry.mouse_exited.connect(_on_top_info_hover.bind(node_name, false))
	return label


func _on_top_info_hover(kind: String, entered: bool) -> void:
	if entered:
		_top_info_hover_kind = kind
		_top_info_signature = ""
		# 视野状态项悬浮时在地图上显示真实半径的圆形边界。
		set_vision_circle_visible(kind == "VisionLabel")
		_refresh_top_info_tooltip()
		_position_top_info_tooltip(get_viewport().get_mouse_position())
		return
	if _top_info_hover_kind == kind:
		_hide_top_info_tooltip()


func _hide_top_info_tooltip() -> void:
	_top_info_hover_kind = ""
	_top_info_signature = ""
	set_vision_circle_visible(false)
	if _top_info_tooltip != null:
		_top_info_tooltip.visible = false
	# 同步清空内容，避免隐藏后仍能读到上一次的旧提示文本。
	if _top_info_content != null:
		for child: Node in _top_info_content.get_children():
			_top_info_content.remove_child(child)
			child.queue_free()


## 每帧同步左上角信息栏与顶部部队人数；数据变化时悬浮提示也随之更新。
func _update_top_info() -> void:
	if _context == null or _player_party == null:
		return
	var gold: float = float(_context.player_profile.gold)
	_set_dynamic_value(
		_money_label, "MoneyLabel", GoldUtils.format(gold), gold
	)
	var party_speed: float = _get_party_speed(_player_party)
	_set_dynamic_value(
		_party_speed_label, "PartySpeedLabel", "%.1f" % party_speed, party_speed
	)
	var vision_radius: int = int(round(get_observation_radius()))
	# 与地图实际可见性、圆形边界读取同一个最终半径。
	_set_dynamic_value(
		_vision_label, "VisionLabel", str(vision_radius), float(vision_radius)
	)
	# 顶栏人数展示当前具备战斗能力的成员；伤员与俘虏通过悬浮面板查看。
	var combat_troops: int = int(_get_party_troop_counts()["combat"])
	_set_dynamic_value(
		_top_party_troop_label, "PartySizeLabel", str(combat_troops), float(combat_troops)
	)
	# 玩家信息面板的生命值始终读取“当前玩家角色”的真实 UnitData；
	# 被俘治疗与逃脱后都会在下一帧自动反映。图标已表达含义，不再显示“生命”文字。
	var unit := _context.get_player_unit()
	_set_dynamic_value(
		_player_hp_label,
		"PlayerHpLabel",
		"%d/%d" % [unit.current_hp, unit.max_hp] if unit != null else "—",
		float(unit.current_hp) if unit != null else 0.0
	)
	# 声望是玩家个人资源，变化后下一帧立即刷新，无需重开面板。
	var prestige: int = _context.get_player_prestige()
	_set_dynamic_value(
		_player_prestige_label,
		"PlayerPrestigeLabel",
		str(prestige),
		float(prestige)
	)
	var supply_status: Dictionary = _context.supply_manager.get_status(_player_party)
	var food_total: int = 0
	for item: Dictionary in _context.supply_manager.get_food_items(_player_party):
		food_total += int(item.get("count", 0))
	var fodder_total: int = int(supply_status.get("fodder_count", 0))
	var daily_food: int = int(supply_status.get("daily_bread_consumption", 0))
	var daily_fodder: int = int(supply_status.get("daily_fodder_consumption", 0))
	# 图标已区分资源类型，左上角只显示库存与可维持天数，不再重复文字前缀。
	_set_dynamic_value(
		_food_label,
		"FoodLabel",
		"%d（%s）" % [food_total, _supply_days_text(food_total, daily_food)],
		float(food_total)
	)
	_set_dynamic_value(
		_fodder_label,
		"FodderLabel",
		"%d（%s）" % [
			fodder_total, _supply_days_text(fodder_total, daily_fodder)
		],
		float(fodder_total)
	)
	# 数值位数变化时面板宽度跟随内容，避免固定宽度造成截断或空白。
	if _top_info_panel != null:
		_top_info_panel.reset_size()
	if _top_info_hover_kind.is_empty():
		return
	_refresh_top_info_tooltip()
	if _top_info_tooltip != null and _top_info_tooltip.visible:
		_position_top_info_tooltip(get_viewport().get_mouse_position())


## 更新单个动态数值：文本只在变化时写入，颜色只在数值实际变化时触发。
## 连续变化会覆盖同一键的到期时间与方向，最新一次变化重新计时并立即换色。
func _set_dynamic_value(
	label: Label, key: String, text: String, value: float
) -> void:
	if label == null:
		return
	if label.text != text:
		label.text = text
	_expire_value_flash(label, key)
	if not _last_dynamic_values.has(key):
		_last_dynamic_values[key] = value
		return
	var previous: float = float(_last_dynamic_values[key])
	# 使用绝对阈值而不是相对 is_equal_approx，避免大额金币把 1 点变化吞掉。
	if absf(previous - value) < 0.0001:
		return
	_last_dynamic_values[key] = value
	_start_value_flash(label, key, 1 if value > previous else -1)


func _start_value_flash(label: Label, key: String, direction: int) -> void:
	_value_flash_until_ms[key] = Time.get_ticks_msec() + VALUE_FLASH_DURATION_MS
	_value_flash_direction[key] = direction
	label.add_theme_color_override(
		"font_color",
		VALUE_FLASH_INCREASE_COLOR if direction > 0 else VALUE_FLASH_DECREASE_COLOR
	)


## 到期后只恢复一次默认颜色并清理计时状态，不逐帧重复触发颜色变化。
func _expire_value_flash(label: Label, key: String) -> void:
	if not _value_flash_until_ms.has(key):
		return
	if Time.get_ticks_msec() < int(_value_flash_until_ms[key]):
		return
	_value_flash_until_ms.erase(key)
	_value_flash_direction.erase(key)
	label.remove_theme_color_override("font_color")


func _refresh_top_info_tooltip() -> void:
	if _top_info_tooltip == null or _top_info_content == null:
		return
	if _top_info_hover_kind.is_empty() or _context == null or _player_party == null:
		_hide_top_info_tooltip()
		return

	var lines: Array[String] = []
	match _top_info_hover_kind:
		"MoneyLabel":
			lines = _top_info_money_lines()
		"PlayerHpLabel":
			# 生命值条目的悬浮入口保留，具体内容后续扩展。
			lines.clear()
		"PartySpeedLabel":
			lines = _top_info_speed_lines()
		"PartySizeLabel":
			lines = _top_info_troop_lines()
		"FoodLabel":
			lines = _top_info_food_lines()
		"FodderLabel":
			lines = _top_info_fodder_lines()
		"VisionLabel":
			lines = _top_info_vision_lines()
		_:
			_hide_top_info_tooltip()
			return
	if lines.is_empty():
		_hide_top_info_tooltip()
		return

	var signature: String = "%s|%s|%s" % [
		"ALT" if _alt_detail_active else "NORMAL",
		_top_info_hover_kind,
		"\n".join(PackedStringArray(lines)),
	]
	if signature == _top_info_signature:
		_top_info_tooltip.visible = true
		return
	_top_info_signature = signature

	for child: Node in _top_info_content.get_children():
		_top_info_content.remove_child(child)
		child.queue_free()
	for line: String in lines:
		var label := _make_label(line, 14)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_top_info_content.add_child(label)
	var hint_height: float = 0.0
	if not _alt_detail_active:
		_top_info_content.add_child(_make_alt_hint_label())
		hint_height = ALT_HINT_HEIGHT

	var height: float = maxf(
		60.0, float(lines.size()) * 21.0 + 20.0 + hint_height
	)
	_top_info_tooltip.custom_minimum_size = Vector2(340.0, height)
	_top_info_tooltip.size = Vector2(340.0, height)
	_top_info_tooltip.visible = true


## 金币提示只读取玩家唯一金币账户与既有每日收支预览。
## 普通悬浮即显示余额与预计每日收入/支出/净收支；按住 ALT 追加分项明细。
func _top_info_money_lines() -> Array[String]:
	var lines: Array[String] = []
	if _context == null:
		return lines
	var gold: float = float(_context.player_profile.gold)
	lines.append("金币：%s" % GoldUtils.format(gold))

	var preview: Dictionary = _context.get_daily_balance_preview()
	var income: float = float(preview.get("income_total", 0.0))
	var expense: float = float(preview.get("expense_total", 0.0))
	var net: float = float(preview.get("net", 0.0))
	lines.append("────────────────")
	lines.append("预计每日收入：+%s" % GoldUtils.format(income))
	lines.append("预计每日支出：-%s" % GoldUtils.format(expense))
	lines.append("预计净收支：%s%s" % [
		"+" if net >= 0.0 else "-",
		GoldUtils.format(absf(net)),
	])
	if not _alt_detail_active:
		return lines

	var items: Array = preview.get("items", []) as Array
	if not items.is_empty():
		lines.append("────────────────")
		for value: Variant in items:
			if not value is Dictionary:
				continue
			var item: Dictionary = value
			var amount: float = float(item.get("amount", 0.0))
			lines.append("%s：%s%s" % [
				str(item.get("label", "项目")),
				"+" if amount >= 0.0 else "-",
				GoldUtils.format(absf(amount)),
			])
	return lines


## 食物提示只读取 SupplyManager 的消耗规则与玩家真实库存。
func _top_info_food_lines() -> Array[String]:
	var status: Dictionary = _context.supply_manager.get_status(_player_party)
	var daily: int = int(status.get("daily_bread_consumption", 0))
	var items: Array[Dictionary] = _context.supply_manager.get_food_items(
		_player_party
	)
	var total: int = 0
	for item: Dictionary in items:
		total += int(item.get("count", 0))

	var lines: Array[String] = []
	if not _alt_detail_active:
		lines.append(_food_remaining_text(total, daily))
		return lines

	for item: Dictionary in items:
		lines.append("%s %d" % [
			_context.item_manager.get_display_name(str(item.get("item_id", ""))),
			int(item.get("count", 0)),
		])
	if lines.is_empty():
		lines.append("暂无食物")
	lines.append("────────────────")
	lines.append("总计 %d" % total)
	lines.append("每日消耗：%d" % daily)
	lines.append(_food_remaining_text(total, daily))
	return lines


## 视野提示与地图实际观测使用同一份 breakdown，不维护第二套数值。
## 普通悬浮显示总视野；ALT 展开基础视野、斥候加成与总计。
func _top_info_vision_lines() -> Array[String]:
	var breakdown: Dictionary = get_player_vision_breakdown()
	var base: int = int(round(float(breakdown.get("base", 0.0))))
	var scout: int = int(round(float(breakdown.get("scout", 0.0))))
	var total: int = int(round(float(breakdown.get("total", 0.0))))
	var lines: Array[String] = []
	if not _alt_detail_active:
		lines.append("视野范围：%d" % total)
		lines.append("")
		return lines
	lines.append("基本视野       %d" % base)
	lines.append("斥候加成       %d" % scout)
	lines.append("────────────────")
	lines.append("总计视野范围   %d" % total)
	return lines


func _top_info_fodder_lines() -> Array[String]:
	var status: Dictionary = _context.supply_manager.get_status(_player_party)
	var breakdown: Dictionary = _context.supply_manager.get_fodder_breakdown(
		_player_party
	)
	var count: int = int(status.get("fodder_count", 0))
	var daily: int = int(breakdown.get("total_daily_consumption", 0))

	var lines: Array[String] = []
	if not _alt_detail_active:
		lines.append(_fodder_remaining_text(count, daily))
		return lines

	lines.append("草料：%d" % count)
	lines.append("────────────────")
	var equipped_daily: int = int(
		breakdown.get("equipped_daily_consumption", 0)
	)
	var backpack_daily: int = int(
		breakdown.get("backpack_daily_consumption", 0)
	)
	if equipped_daily > 0:
		lines.append("骑乘的马每日消耗 %d" % equipped_daily)
	if backpack_daily > 0:
		lines.append("背包中的马每日消耗 %d" % backpack_daily)
	if equipped_daily <= 0 and backpack_daily <= 0:
		lines.append("当前没有需要消耗草料的马匹")
	lines.append("────────────────")
	lines.append("每日消耗 %d" % daily)
	lines.append(_fodder_remaining_text(count, daily))
	return lines


## 左上角食物/草料可维持天数：零消耗显示不受限制，零库存显示 0 天。
## 只做展示换算，消耗规则仍由 SupplyManager 提供。
func _supply_days_text(total: int, daily: int) -> String:
	if daily <= 0:
		return "不受当前消耗限制"
	if total <= 0:
		return "0天"
	return "%d天" % int(floor(float(total) / float(daily)))


func _food_remaining_text(total: int, daily: int) -> String:
	if total <= 0:
		return "没有食物"
	if daily <= 0:
		return "暂无食物消耗"
	var days: int = int(floor(float(total) / float(daily)))
	if days <= 0:
		return "剩余不足1天的食物"
	return "还有%d天的食物" % days


func _fodder_remaining_text(total: int, daily: int) -> String:
	if total <= 0:
		return "没有草料"
	if daily <= 0:
		return "暂无草料消耗"
	var days: int = int(floor(float(total) / float(daily)))
	if days <= 0:
		return "剩余不足1天的草料"
	return "还剩%d天的草料" % days


func _top_info_speed_lines() -> Array[String]:
	var lines: Array[String] = []
	var breakdown: Dictionary = _context.world_map_manager.get_movement_speed_breakdown(
		_player_party
	)
	var effective: float = float(breakdown.get("effective", 0.0))
	if not _alt_detail_active:
		lines.append("当前部队移速：%.1f" % effective)
		return lines

	lines.append("部队移速：%.1f" % effective)
	lines.append("────────────────")
	var items: Array = breakdown.get("items", [])
	for item_value: Variant in items:
		if not item_value is Dictionary:
			continue
		var item: Dictionary = item_value
		lines.append("%s %s" % [
			str(item.get("label", "未知因素")),
			str(item.get("display", "0")),
		])
	lines.append("最终部队移速：%.1f" % effective)
	return lines


## 部队标记与左上角人数共用的展示口径：当前具备战斗能力的成员数。
## 只读取现有生命值/战斗资格，不改成员列表、真实总人数或存档。
func _get_party_display_count(party: PartyData) -> int:
	if party == null:
		return 0
	if _context == null or _context.unit_manager == null:
		return party.member_unit_ids.size()
	return _context.unit_manager.get_combat_ready_member_count(party)


func _get_party_display_count_callable() -> Callable:
	return Callable(self, "_get_party_display_count")


## 玩家部队人数统计：可战斗 / 伤员 / 俘虏互斥，不把伤兵或俘虏算作可战斗。
## 总人数 = 可战斗 + 伤员（已永久死亡的单位不属于当前部队）。
func _get_party_troop_counts() -> Dictionary:
	var combat: int = _get_party_display_count(_player_party)
	var wounded: int = 0
	if _context != null and _player_party != null:
		for unit_id: String in _player_party.member_unit_ids:
			var unit := _context.unit_manager.get_unit(unit_id)
			if unit != null and unit.is_wounded() and not unit.is_alive():
				wounded += 1
	var prisoners: int = (
		_player_party.prisoner_unit_ids.size() if _player_party != null else 0
	)
	return {
		"combat": combat,
		"wounded": wounded,
		"prisoners": prisoners,
		"total": combat + wounded,
	}


func _top_info_troop_lines() -> Array[String]:
	var counts: Dictionary = _get_party_troop_counts()
	var lines: Array[String] = []
	lines.append("部队")
	lines.append("")
	lines.append("可战斗人数 %d" % int(counts.get("combat", 0)))
	lines.append("")
	lines.append("伤员 %d" % int(counts.get("wounded", 0)))
	lines.append("")
	lines.append("俘虏 %d" % int(counts.get("prisoners", 0)))
	return lines


func _position_top_info_tooltip(screen_position: Vector2) -> void:
	if _top_info_tooltip == null:
		return
	var viewport_size := get_viewport_rect().size
	var panel_size := Vector2(
		340.0, maxf(_top_info_tooltip.custom_minimum_size.y, 60.0)
	)
	var desired := screen_position + Vector2(18.0, 22.0)
	desired.x = clampf(
		desired.x, 8.0, maxf(8.0, viewport_size.x - panel_size.x - 8.0)
	)
	desired.y = clampf(
		desired.y, 8.0, maxf(8.0, viewport_size.y - panel_size.y - 8.0)
	)
	_top_info_tooltip.position = desired


## 测试接口：返回顶部信息提示当前文本。
func get_top_info_tooltip_text() -> String:
	if _top_info_content == null:
		return ""
	var lines: Array[String] = []
	for child: Node in _top_info_content.get_children():
		var label := child as Label
		if label != null:
			lines.append(label.text)
	return "\n".join(PackedStringArray(lines))


func is_top_info_tooltip_visible() -> bool:
	return _top_info_tooltip != null and _top_info_tooltip.visible


func set_top_info_hover_for_test(kind: String, entered: bool) -> void:
	_on_top_info_hover(kind, entered)


func _set_time_buttons_enabled(enabled: bool) -> void:
	for button: Button in _time_buttons:
		button.disabled = not enabled


## ESC 关闭当前最上层的信息面板/弹窗；返回 true 表示本次按键已被处理。
## 百科存在浏览历史时只返回上一级，到达主视图才关闭整个面板。
func _handle_escape_ui() -> bool:
	if _settings_panel != null and _settings_panel.is_open():
		if _settings_panel.is_confirm_open():
			_settings_panel.cancel_confirm()
		else:
			_close_settings_panel()
		return true
	if _event_detail_dialog != null and _event_detail_dialog.visible:
		_event_detail_dialog.close()
		return true
	if _encyclopedia_panel != null and _encyclopedia_panel.is_open():
		_encyclopedia_panel.handle_escape()
		return true
	if _event_center_panel != null and _event_center_panel.visible:
		close_event_center()
		return true
	if _family_panel != null and _family_panel.visible:
		close_family_panel()
		return true
	if _kingdom_panel != null and _kingdom_panel.visible:
		close_kingdom_system()
		return true
	if _party_manage_panel != null and _party_manage_panel.visible:
		close_party_panel()
		return true
	if _inventory_panel != null and _inventory_panel.visible:
		close_inventory()
		return true
	return false


## 任一信息面板打开时，右侧单个事件提示整体隐藏；
## 面板关闭后由事件当前真实状态决定是否恢复，不修改事件数据。
func _is_any_info_panel_open() -> bool:
	return _is_event_center_open() or _is_family_open() \
		or _is_kingdom_open() or _is_inventory_open() \
		or _is_party_manage_open() or _is_encyclopedia_open() \
		or _is_settings_open()


func _is_event_center_open() -> bool:
	return _event_center_panel != null and _event_center_panel.visible


func _is_family_open() -> bool:
	return _family_panel != null and _family_panel.visible


func _is_kingdom_open() -> bool:
	return _kingdom_panel != null and _kingdom_panel.visible


func _is_inventory_open() -> bool:
	return _inventory_panel != null and _inventory_panel.visible


func _is_party_manage_open() -> bool:
	return _party_manage_panel != null and _party_manage_panel.visible


func _is_encyclopedia_open() -> bool:
	return _encyclopedia_panel != null and _encyclopedia_panel.is_open()


func _is_settings_open() -> bool:
	return _settings_panel != null and _settings_panel.is_open()


## 鼠标是否位于大地图自身的可交互 UI 控件上。
## GUI 只消费输入事件，而地图的悬浮/描边/战斗提示通过轮询鼠标位置驱动，
## 因此必须显式判断悬停控件，避免 UI 背后继续响应地图交互。
func _is_pointer_over_ui() -> bool:
	if _ui_root == null:
		return false
	var viewport := get_viewport()
	if viewport == null:
		return false
	var hovered: Control = viewport.gui_get_hovered_control()
	if hovered == null or not is_instance_valid(hovered):
		return false
	return hovered == _ui_root or _ui_root.is_ancestor_of(hovered)


func _is_input_blocked() -> bool:
	return _has_open_modal(false)


## 是否有模态覆盖层。ignore_settlement=true 用于“建筑信息面板打开时仍允许
## 使用百科/部队/背包/事件等功能入口”，但不影响时间控制权限。
func _has_open_modal(ignore_settlement: bool = false) -> bool:
	return _overlays.has_blocking_overlay(ignore_settlement)


## 世界时间控制独立于普通 UI 权限：建筑信息面板或任何覆盖层打开时都禁用。
func _refresh_time_buttons() -> void:
	if _time_buttons.is_empty():
		return
	_set_time_buttons_enabled(not _has_open_modal(false))


func _set_full_rect(control: Control) -> void:
	MapUiKitScript.set_full_rect(control)


func _make_label(text: String, font_size: int) -> Label:
	return MapUiKitScript.make_label(text, font_size)


func _make_button(text: String, node_name: String) -> Button:
	return MapUiKitScript.make_button(text, node_name)


## 顶栏入口数量多且要与居中的世界时间并存，使用更紧凑的尺寸，
## 避免在 1280 宽度下挤压中间时间区域。
func _make_top_bar_button(text: String, node_name: String) -> Button:
	var button := _make_button(text, node_name)
	# 顶栏功能入口与时间控制共用：略放大按钮与字号，保持文字比例协调。
	button.custom_minimum_size = Vector2(64.0, 34.0)
	button.add_theme_font_size_override("font_size", UiTheme.scaled_font_size(14))
	return button


func _settlement_type_text(type: SettlementData.SettlementType) -> String:
	return MapUiKitScript.settlement_type_text(type)


## 地点信息面板类型文字：有文化时显示“多拉曼文化的城镇”，
## 虚空文化（两个未定文化的城堡）保持原类型文字。
func _settlement_culture_type_text(settlement: SettlementData) -> String:
	var base_text: String = _settlement_type_text(settlement.settlement_type)
	if settlement.culture_id.strip_edges().is_empty():
		return base_text
	var short_name: String = CultureCatalogScript.shared().get_short_name(
		settlement.culture_id
	)
	if short_name.is_empty():
		return base_text
	return "%s文化的%s" % [short_name, base_text]


func _settlement_enter_text(type: SettlementData.SettlementType) -> String:
	match type:
		SettlementData.SettlementType.TOWN:
			return "进入城镇"
		SettlementData.SettlementType.CASTLE:
			return "进入城堡"
		_:
			return "进入村庄"


func _faction_display_name(faction_id: String) -> String:
	if _context != null:
		return _context.faction_manager.get_display_name(faction_id)
	return faction_id if not faction_id.is_empty() else "未知"


func _return_to_main_menu() -> void:
	GameManager.enter_main_menu()
