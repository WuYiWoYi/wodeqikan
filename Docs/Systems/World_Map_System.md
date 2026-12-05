# 大地图系统

**所属层：** 玩法逻辑 / 表现
**核心脚本：** `Scripts/Systems/WorldMap/world_map_manager.gd`、`Scripts/UI/WorldMap/world_map.gd`
**大地图 UI 组件：** `map_overlay_registry.gd`（覆盖层登记与暂停计数）、`world_map_encyclopedia.gd`（百科）、`world_map_save_panel.gd`（存档）、`map_ui_kit.gd`（控件辅助）；由 `world_map.gd` 装配，控件名称与根公开方法保持兼容。
**场景：** `Scenes/WorldMap/world_map.tscn`
**状态：** 基础移动、NPC 自主商队/巡逻/强盗/治安队（商队与强盗/劫匪暂不生成，规则保留）、统一 Party 数据、恢复原尺寸的圆形部队标记、放大的村庄圆形标记与位于上方的固定屏幕名称、部队跟随、视野查询、地点交互与村庄入口、底部 NPC 遭遇对话（领袖头像/对白/动态选项）、遭遇原因与敌对追击禁离开、玩家追击接触、追逐焦点保护、人数图标与悬浮信息、日期/时间段 UI、顶栏昼夜滚动窗口、按战斗 ID 独立的多战斗标记与多方战斗汇总、世界日志面板、封地信息与采邑征召入口、部队浮动提示、`WorldMapDefinition` 驱动的 7780×6615 重建地图（不规则边界/湖泊/山脉/道路、绿陆/蓝海/深蓝湖地表配色）与城镇图标、百科入口、地点区域化布局与部队内部旗帜放大、阶段 13 地点家族旗帜与停留部队旗帜条、统一最终移动速度显示、玩家移动目标标记与动态虚线、右侧纵向事件框与可操作事件详情弹窗、家族入口与家族面板、冒险者招募浮动提示、顶栏信息图标 2 倍放大、左上角横向信息栏（生命值/荣誉/金币/移速/食物/草料及食物/草料 ALT 提示）、目标进入建筑后自动结束跟随并暂停、部队黑色基础描边与部队/建筑悬浮白色描边、玩家阵营部队绿/红外环与建筑名称绿/红半透明底板、玩家圆形观测范围与淡入淡出、右侧可折叠 DEBUG 面板（全图视野 / Ctrl+左键瞬移）、村民队伍通用旗帜、敌对/友好外圈与悬浮、村民队伍地点停留/每日行程与交易 TIPS、地点面板存粮/户数/繁荣度日变化与明细悬浮、玩家进入战斗即宣战、信息面板统一 ESC 退出与事件提示抑制、大地图 UI 鼠标穿透拦截、缩放条贴右与事件框避让、行为 TIPS 与部队图标略微放大已实现

---

## 1. 职责

- 维护大地图坐标系与世界边界。
- 处理部队的目标设置、移动推进、跟随与到达判定。
- 向表现层提供可读取的部队位置。

不负责：图标节点、UI、战斗、AI 决策、视野关系判定（由 `VisionManager` 提供）、地形可通行性与路径求解（由 `WorldTerrain` 提供）。

相关公共系统：

- `FactionManager`：阵营注册与友好/中立/敌对查询的唯一入口。
- `VisionManager`：基于 `PartyData.sight_range` 的可见部队查询唯一入口。
- `EncounterManager`：统一遭遇判定、玩家中途参战交互与战斗创建/加入委托。
- `AIManager`：只使用上述查询结果选择目标，不重复实现阵营、视野或遭遇逻辑。

## 2. 坐标与单位

| 项 | 规则 |
|---|---|
| 坐标系 | 2D 世界坐标，原点左上，+X 向右，+Y 向下 |
| 位置字段 | `PartyData.world_position`、`target_position`，单位：像素 |
| 速度 | 统一公式实时计算（基础 30 ± 规模/骑兵/空闲马/俘虏，夜间 ×0.75），单位：世界像素 / 游戏秒；`movement_speed` 仅存档兼容 |
| 地图范围 | `WorldContext.world_size`；`WorldMapManager.world_bounds` 为同尺寸的矩形外框，仅用于传送/极端坐标兜底 |
| 可通行区域 | `WorldTerrain`：不规则边界内、湖泊与山脉之外（含 6 像素安全边距） |
| 存档格式 | `Vector2` 序列化为 `[x, y]`；`world_size` 随存档保存 |

新世界尺寸为 7780×6615（`WorldContext.DEFAULT_WORLD_SIZE`），由 `Data/WorldMap/world_map_definition.tres` 的参考尺寸 1556×1323 按 `reference_scale = 5` 推导。地图几何、地点参考坐标、道路与山脉全部保存在该 Resource 中；`WorldMapDefinition` 只做参考坐标 → 世界坐标换算，不保存运行时状态。旧存档的 `world_size`（如 5000×3000）继续按存档值读取，尺寸与定义不一致时不启用新地形，回退为矩形边界与直线移动（见第 20 节）。

摄像机支持跟随、方向键/WASD 平移和滚轮缩放（0.35x–1.4x）；缩放只改变表现层，数据坐标不变。上下限统一由 `WorldMap.CAMERA_ZOOM_MIN/MAX` 维护，滚轮与右侧缩放指示条共用同一范围。1920×1080 下默认缩放为 1.2x；UI 位于 CanvasLayer，不受相机缩放影响。

## 3. 部队移动

### 3.1 目标设置

```text
玩家点击地图
  → 大地图输入控制器
  → WorldMapManager.set_party_target(party_id, world_position)
      ├── 校验部队存在且 battle_state == AVAILABLE
      ├── 将目标点限制在地图边界内
      ├── target_position = 目标
      ├── current_order = MOVE
      └── movement_state = MOVING
```

AI 部队由 `AIManager` 调用同一接口设置目标，不直接改字段：

- 商队：`TRADE_ROUTE`，在巴里与墨西西之间往返；
- 治安队：`GUARD`，无威胁时按围绕驻地的四个 `ai_patrol_points` 循环，发现强盗后追击/拦截；
- 强盗：`BANDIT`，无目标时沿配置路线游荡，发现敌对目标后追击；
- AI 每 1 世界秒决策一次；移动仍由 `WorldMapManager` 执行。
- 村民队伍不属于 `AIManager`：由 `VillageCaravanManager` 按日循环调用 `set_party_target()`，详见 3.2。
- **当前暂不进入大地图**：商队与强盗/劫匪（同一类无家族敌对部队）不再由新游戏、世界刷新或读档生成；旧存档读档时由 `WorldContext.remove_retired_map_parties()` 移除其队伍/成员单位，并清理其他部队指向它们的追击、跟随与焦点引用。上述 AI 规则与数据结构保留，供未来重新设计后复用；村民队伍、普通 NPC 领主与玩家部队不受影响。若旧存档中玩家正被商队/强盗/劫匪关押，押送部队移除后由 `CaptivityManager.validate_after_load()` 自动释放玩家并恢复部队控制。

### 3.2 村民队伍（2026-12-04 新增，2026-12-04 行程优化）

- **范围**：每个未毁村庄恰好一支，`PartyKind.VILLAGER`、阵营 `FACTION_VILLAGER`；身份是普通村民外出运送货物，不是商业组织。UI/日志/悬浮统一称“村民队伍”，旧存档中的“村民商队”名称在读档时迁移。全体村民队伍统一使用 `村民通用旗帜.png`（移动图标与驻留旗帜同源），不再读取所属村庄家族旗帜；底座色与外圈敌我颜色仍按所属村庄政治归属表现（见 §16.2）。
- **数据**：`PartyData.village_id`、`caravan_phase`、`caravan_target_settlement_id`、`caravan_last_depart_day`、`caravan_loaded`、`caravan_arrive_seconds`、`caravan_trade_seconds`、`caravan_depart_seconds`、`caravan_traded_day` 随存档持久化；仍使用 `PartyManager` / `IdGenerator` 的稳定 ID。
- **初始生成**：新世界创建时直接生成在所属村庄坐标（`village.world_position`），处于 `AT_VILLAGE` 待命阶段，因此按 §16.2 在地点名称下方显示村民通用驻留旗帜，不显示普通圆形图标。初始成员人数一次性随机 5–10（`caravan_member_min` / `caravan_member_max`），写入真实队员列表并随存档保存；刷新 UI、AI 决策或读档均不重新随机。旧存档已有队伍保持原位置与阶段，不重新散布；只有清晨按日程出发后才离开村庄。
- **速度**：村民队伍与其他部队一样使用统一移速公式；`caravan_move_speed` 等旧专属基础速度不再参与实际移动。
- **日循环（2026-12-05：贸易/巡逻两日循环）**：按世界总天数奇偶交替，偶数日为贸易日、奇数日为巡逻日；使用绝对游戏日，暂停/加速不改变周期，读档后无需额外持久化字段即可恢复。
  - **贸易日**：清晨（默认 6:00）从村庄市场实际库存按 `caravan_load_ratio`（30%）补货到 `caravan_capacity`；目的地固定为村庄 `parent_settlement_id` 指向的城镇/城堡，绝不按距离改选；傍晚返村过夜。
  - **巡逻日**：清晨不装货、不设定贸易目的地；在所属村庄附近 `caravan_patrol_radius`（默认 220 世界像素）的固定巡逻点之间循环，傍晚按返程耗时提前返回村庄过夜。巡逻复用 `VillageCaravanManager` 阶段机与 `WorldMapManager.set_party_target()`，不新建独立 AI；返村时不会结算出售，避免意外交易。
  - 阶段 `PATROLLING` 持久化在 `caravan_phase`；旧存档读到 `AT_VILLAGE` 后按当日奇偶自然进入贸易或巡逻，不重置队伍、货物或交易记录。
- **地点停留**：抵达后立即停止移动，先等待 `caravan_trade_delay_hours`（默认 2 游戏小时）再实际交易；交易完成后至少等待 `caravan_post_trade_stay_hours`（默认 1 游戏小时），且正常交易日不早于 `caravan_earliest_depart_hour`（15:00）离开。
- **返程时间**：离开时刻 = `max(交易时刻 + 交易后停留, 当日 15:00, 当日 caravan_return_hour - 实际返程耗时)`；短途队伍接近 18:00 回村，长途队伍允许 15:00 后出发并晚归，绝不瞬移。`caravan_return_hour` 不再作为“未到达就放弃”的硬截止。
- **到达交易**：粮食按 1:1 转入地点存粮（受容量限制）；城镇与城堡均通过现有 `MarketManager.execute_npc_trade()` 出售剩余商品，金币进入队伍，货物进入对应城镇/城堡的独立市场库存。
- **TIPS**：实际发生交付/出售后由 `EventBus.villager_trade_completed` 通知大地图；文本只使用实际地点、数量与货物名，交易为 0 时不显示。进入所属城镇/城堡并处于 `TRADING`、或返村后处于 `AT_VILLAGE` 时圆形图标隐藏、建筑下方显示村民通用旗帜（§16.2），TIPS 改为在建筑位置浮出，确保提示仍可见；尚未进入地点时沿用 `PartyIcon.show_floating_text()`。
- **敌对识别**：村民自身没有政治身份，但 `FactionManager.get_party_relation()` 会按所属村庄 `owner_house_id` 解析家族/王国战争关系；敌对 NPC 领主、逃兵等据此进入 `VisionManager` 的可见敌对列表。村民不会因数量更多而主动攻击或追击任何部队。
- **逃离**：每 tick 查询视野内可见敌对部队，按统一加权兵力（1/2/3 级 = 1/2/4，只计存活非俘虏）比较；只有当某支敌军兵力 `> 自身 + 8` 时，选择**最强**的那支（同兵力取更近）逃跑，向远离方向或村庄移动；威胁解除后只有仍在地点附近才继续停留，否则放弃本次交易返村。不主动追击，不直接写坐标。
- **异常与存档**：停留期间目标被毁或所属关系变化时放弃交易；被消灭后不再执行交易并记录 `PARTY_ELIMINATED` 日志，货物不返还；读档按绝对世界时间恢复剩余停留，`caravan_traded_day` 防止同日重复交易。
- **重建**：仅在原队伍永久消失后，由 `SettlementData.villager_caravan_eliminated` / `villager_caravan_rebuild_at` 记录等待状态；随机 24–48 游戏小时后扣除所属村庄 4 户并生成新的 5–10 人队伍。每村最多一支，读档不重新随机等待时间、不重复扣户；已有队伍时只清理残留排期。
- **表现**：圆形标记尺寸与点击区域不变，圆内统一绘制村民通用旗帜；外圈敌我颜色由 `FactionManager.get_player_relation_for_party()` 按所属村庄 `owner_house_id` 解析（自己家族/所在王国绿色、敌对红色、中立无外圈），与 NPC 领主一致，关系变化后由统一关系刷新入口更新。悬浮信息与普通 NPC 部队完全一致：只显示名称、移动速度、统领贵族/家族（有则显示）、行动、兵力构成、俘虏与 ALT 明细，不显示所属村庄、目的地、阶段、预计返程、载货等村民专属字段。返村休息（`AT_VILLAGE` 且位于自家村庄）或进入所属城镇/城堡（`TRADING` 且位于目标）时按 §16.2 切换为建筑下方同一面村民通用旗帜；此时驻留旗帜不提供悬浮面板，点击/悬浮让位于建筑。其他位置（离开村庄后的行程）与普通 NPC 一样显示图标并正常响应悬浮/点击。

### 3.2.1 城镇要人商队（2026-12-05 新增）

- **生成**：每个未毁城镇的存活商人、铁匠各一支，共 `PartyKind.CARAVAN`、`CaravanType.TOWN_NOTABLE`；名称固定为“<要人姓名>的商队”。`TownCaravanManager.ensure_caravans()` 以 `caravan_owner_notable_id` 幂等补建，新世界与读档不会重复生成；旧存档缺少商队时安全补建。
- **数据**：`caravan_owner_notable_id`、`caravan_home_settlement_id`、`caravan_type` 持久化；成员 10–20 人，使用村民外观与 `caravan_unit_config_id`，初始资金 `town_caravan_initial_gold`，与要人个人金币、玩家金币、家族金库完全分离。家族商队只预留 `CaravanType.FAMILY`、`caravan_owner_family_id` 等字段，本次不创建、不结算、不提供 UI。
- **归属**：队伍阵营使用 `FACTION_LOCAL`；家庭/王国关系由 `FactionManager` 按 `caravan_home_settlement_id` 对应城镇当前 `owner_house_id` 动态解析，城镇易主后无需改写商队。
- **移动与状态**：复用 `WorldMapManager.set_party_target()` 与现有大地图移动；`AI_Manager` 跳过 `CARAVAN`，由 `TownCaravanManager` 驱动 `AT_VILLAGE → TO_DESTINATION` 状态。到达后停止并执行买入或卖出；决策按 `town_caravan_decision_min_seconds` / `max_seconds` 低频触发，行进中不重复选点，避免抖动。
- **贸易**：在村庄（产地）与城镇/城堡（消费地）之间低买高卖。商队结算使用 `MarketManager.PriceProfile.CARAVAN`：目的地收购价按库存紧缺度折算，玩家与村民价格不变；城镇/城堡作为商队目的地可收购村庄货物（不改变玩家市场商品范围）。优先非食物货物（战马、猪、盐、木材、铁）；面包/草料只在货源库存 ≥ `town_caravan_food_min_source_stock` 时买入，卖出时始终保留成员/坐骑生存所需储备。
- **逃离**：每 tick 检查视野内可见敌对部队，按统一加权兵力比较；强于自身 +8 时向远离威胁方向移动，威胁解除后恢复原贸易目标。商队不主动追击。
- **表现**：使用普通大地图队伍图标与悬浮信息；家庭旗帜/外圈颜色按所属城镇统治家族解析；驻留时遵守 §16.2 旗帜条规则。

### 3.1.1 玩家速度、输入与跟随

- 新游戏玩家部队使用统一公式：基础 30 + 空闲马/骑兵等修正，当前初始编制约为 30.1 世界像素/游戏秒（夜间 ×0.75）。
- 治安队：原始 300（有效 24）；强盗：250（有效 20）；城镇要人商队/村民队伍：315（有效 25.2）。速度关系为城镇要人商队=村民队伍 > 治安队 > 强盗。
- 旧存档通过 `PartyData.movement_speed` 保留原速度，读档不会按新常量重置。
- 顶部数字键 `1` / `2` / `3` 分别暂停 / 1x / 2x；小键盘不响应，echo 不重复触发。
- UI 面板打开时快捷键和地图点击都被屏蔽；地图点击只经 `_unhandled_input`，UI 控件自行消费的点击不会落到地图。
- 地图左键采用单击/双击判定：第一次点击先等待 `MAP_CLICK_DOUBLE_WINDOW`（0.28 秒）；
  - 窗口内、`MAP_CLICK_DOUBLE_DISTANCE`（18 像素）内再次点击：视为双击，只下达一次移动/跟随指令，并把基础倍率切为 2x；
  - 窗口内点击不同位置：先补发第一次单击，再开始新的判定窗口；
  - 窗口结束仍未双击：按单击执行，成功后基础倍率切为 1x；
  - 两种操作都不清除任何暂停原因；窗口期间打开面板或进入战斗转换时，待处理单击直接丢弃。
- 点击地图外区域或部队不可用时，不改变时间倍率。

玩家点击其他部队：

| 点击目标 | 行为 |
|---|---|
| 有效部队（移动中或静止） | `FOLLOW_PARTY`：记录目标 `party_id`，持续更新目标位置 |
| 战斗中 / 失效 / 空部队 | 普通 `MOVE` 到其当前位置，不进入跟随 |

跟随规则：

```text
set_party_follow(follower, target)
  → 校验双方可用、目标有存活成员
  → current_order = FOLLOW_PARTY
  → current_target_id = target_party_id

每 0.5 世界秒（WorldTime tick 内）刷新：
  → 目标不存在/不可用/空/进入战斗 → 取消跟随
  → 目标已进入建筑（停止移动且位于建筑范围内）→ 立即取消跟随并广播
  → 与目标距离 <= 14 像素           → 视为追上，取消跟随
  → 否则 target_position = 目标最新位置

普通移动指令会覆盖 FOLLOW_PARTY 并清除 current_target_id。
```

- 跟随只由玩家主动点击部队图标触发。地图图标始终可见，因此不要求目标处于 `sight_range` 内，也不因目标离开视野而取消。否则远距离点击巡逻部队只会走向点击瞬间的旧坐标，目标继续巡逻后玩家停在原地，永远无法接触中立家族骑士等不会主动接近玩家的部队。
- 静止部队同样进入跟随：目标在玩家接近途中开始巡逻时仍能继续追赶。
- `VisionManager` 的视野规则继续约束 AI 选择目标，不改变 AI 行为。

- 跟随更新只在 `WorldSimulation.on_world_tick` 中执行；世界暂停时不会刷新或移动。
- 目标进入村庄/城镇/城堡时（以真实当前位置判定“已停止移动并位于建筑范围内”，不读取移动目标），`WorldMapManager` 每个世界 tick 检查并立即结束跟随、清除 `current_target_id`，广播 `party_follow_target_entered_settlement`；大地图据此清除玩家 `focus_party_id` 并把基础倍率设为暂停。
- 已经在建筑内的部队不会被新建立为跟随目标；调用方退回普通移动。
- `current_order` 与 `current_target_id` 已在存档中，读档后可继续跟随；目标失效时自动清理。
- 不直接修改位置，也不每帧重新寻路。

### 3.1.2 追逐焦点与自动交互保护

玩家点击部队后，`PartyData.focus_party_id` 记录当前主动追逐/接近目标：

- 有效的移动中或静止目标：`FOLLOW_PARTY`，持续跟随其最新位置；
- 只有战斗中/失效/空部队退回普通 `MOVE`；
- 普通地图点击、目标失效或到达后清理焦点。
- 中立部队（家族骑士、商队、治安队）不会主动接近玩家，必须由玩家点击图标发起接近。

焦点非空期间：

- 路过村庄不自动打开地点面板；
- 路过其他无关部队不打开部队对话，不打断当前追逐；
- 不因接近 NPC 离屏战斗而弹出加入/离开面板；
- **敌对 AI 主动追击玩家**的遭遇仍按原有规则触发，可以打断玩家行动。

到达目标后焦点清除；普通部队对话仍只对主动点击的目标打开，地点面板仍必须由鼠标点击地点打开。
焦点是运行时字段，不进入存档。

### 3.1.3 玩家到达自动暂停

- `WorldMapManager` 在部队真正到达移动/跟随目标时广播 `EventBus.party_arrived(party_id)`；该信号只表示“到达事实”，不直接修改时间。
- `WorldMap` 只对玩家部队响应：把基础倍率设为暂停（`SPEED_PAUSED`）。NPC 到达不会暂停世界。
- 只在到达时暂停，不会在设置目标或移动途中暂停。
- 重新下达移动/跟随指令后，旧目标不再产生到达事件，因此不会误触发暂停；到达地点后仍按第 5 节打开地点面板。
- 暂停原因栈中的其他暂停保持不变；玩家从暂停/1x/2x 任一状态出发，到达后都进入暂停。

### 3.1.4 暂停提示

- 顶栏下方居中显示琥珀色（`#D97706`）半粗体 `WorldPausedTip`（文本“已暂停”），带深色描边保证浅色地图可读。
- 可见性直接读取 `TimeManager.get_effective_world_scale()`：实际有效倍率为 0 时显示，任意暂停原因（基础暂停、UI 面板、遭遇对话、战斗等）都算；恢复 1x/2x 后隐藏。
- 提示只读，不提供按钮，不改变时间状态。

### 3.2 推进

- 只有 `WorldSimulation.on_world_tick` 调用 `update_party_movement(fixed_delta)`。
- 已绑定 `WorldTerrain`（新地图）时沿 A* 折线逐段移动；直线本身可通行时折线只有首尾两点，表现与旧版直线移动一致。
- 路径按 `PATH_REFRESH_DISTANCE = 32` 世界像素的终点变化重新求解；路径是运行时缓存，不进入存档。
- 目标点位于湖泊/山脉/边界外时，先收敛到最近可通行点；完全无路可走时原地停止，绝不退化为穿山直线。
- 到达阈值 2 像素；到达后精确对齐目标，置 `IDLE`，清理 `current_order`。
- 每 tick 移动距离 = `get_effective_movement_speed(party) * fixed_delta`；速度由统一公式实时计算，所有部队类型共用。
- 大地图暂停或倍率变化时，tick 本身被 `TimeManager` 控制，移动逻辑不感知倍率。
- 未绑定地形的旧存档/测试世界保持直线移动，目标点和每 tick 的下一位置经过矩形 `world_bounds` clamp。

### 3.3 玩家操作与摄像机

- 鼠标左键点击地图 → `request_player_move()` 预检 → `set_party_target()`。
- 绑定地形时，点击海洋/湖泊/山脉等不可通行区域不会生成移动目标、不会替换已有目标、
  不会显示新的目标标记或路线反馈；判定统一使用 `WorldMapManager.is_passable_position()`
  背后的 `WorldTerrain.is_passable()`，不通过地图颜色判断。
- 方向键平移摄像机；滚轮缩放；摄像机平滑跟随玩家。
- 点击移动时会清除摄像机手动偏移，重新跟随玩家。
- 地图点击在 `_unhandled_input` 中处理，UI 面板会拦截自己的区域。

### 3.4 战斗锁定

`battle_state != AVAILABLE` 的部队：

- 不接受新目标；
- 不推进位置；
- 图标仍可显示，但进入战斗/返回中的状态由 UI 表现。

### 3.5 目标点标记与动态虚线（纯表现）

实现：`Scripts/Systems/WorldMap/move_target_guide.gd`（`MoveTargetGuide`），由 `world_map.gd` 的 `MoveTargetGuide` 子节点承载。

- 不新增移动状态：只读取 `PartyData.target_position`、`current_order`、`movement_state` 与 `current_target_id`。
- `movement_state == MOVING` 时显示；抵达（`IDLE`）、`stop_party()`、战斗切换或部队不可用时清除。
- 普通移动的终点为 `target_position`；`FOLLOW_PARTY` 时终点取被跟随部队的最新位置。
- 连线起点使用玩家图标的显示位置（`_player_icon.position`），因此与图标插值同步；目标点保持世界坐标。
- 节点固定在世界原点，绘制使用世界坐标，镜头平移/缩放不会改变目标点数据坐标。
- 虚线、线宽、标记半径与滚动速度按 `camera.zoom` 换算，保持稳定的屏幕视觉尺寸与速度。
- 反复点击地图只更新同一个表现节点，不累积旧标记。

## 4. 表现同步

```text
WorldSimulation 更新 PartyData.world_position
  → EventBus.party_position_changed(party_id)
  → 大地图图标读取最新坐标
  → _process 中插值到显示位置（只写视觉）
```

- 表现层允许插值，禁止把插值后的坐标写回 `PartyData`。
- 图标不保存权威坐标；场景重载时从数据重建。
- 图标节点是 `PartyData` 的展示载体，不是实体本身。
- 当前实现中 `PartyIcon._process` 每帧把显示位置 lerp 到 `PartyData.world_position`。
- 部队图标只显示当前人数，不再显示部队名称；人数变化时同步更新 `CountLabel`。人数口径为当前具备战斗能力的成员数（与左上角 `PartySizeLabel` 共用同一入口），伤员/失去战斗资格者不计入，真实成员列表与存档不变。

### 4.1 鼠标悬浮信息

鼠标悬浮在部队图标 30 像素范围内时显示紧凑信息面板：

- 第一部分：部队名称、行动意图（来自 `_party_activity_text()` 的现有 AI/移动字段）与现实生效移速
  （`WorldMapManager.get_effective_movement_speed()`，不显示固定示例值）；
- 第二部分：兵力构成，按 `UnitConfig.unit_class` 统计“步兵 / 远程 / 骑兵”；
  只统计仍属于该部队且存活的成员，玩家角色按其兵种配置计入；
  不通过名称、贴图、等级或骑乘状态推断兵种类别；类别数量为 0 时统一隐藏，
  全部为 0 时显示“无士兵”；
- 第三部分：俘虏数量（`PartyData.prisoner_unit_ids`），为 0 时整段隐藏，且不计入兵力构成；
- 按住左 Alt 额外展开总人数与逐兵种明细（例如“民兵（3）”“骑马职业步兵（2）”
  “玩家角色（1）”）；松开后立即恢复紧凑模式；
- 普通模式底部固定显示小字“按住 ALT 查看详细信息”；ALT 模式隐藏该提示，鼠标无需重新移入；
- 鼠标离开图标后关闭；悬浮部队或建筑时同时显示白色描边，见 11.6；
- 面板及子控件 `mouse_filter = IGNORE`，不拦截地图点击、移动或时间按钮；
- 面板打开期间如果弹出保存/地点/部队等模态 UI，悬浮面板自动隐藏；
- 名称、行动意图、移速、兵种构成、俘虏数量变化时通过轻量签名比较刷新，不在每帧重建节点。

### 4.2 战斗中图标与战斗标记

大地图按 `battle_id` 独立管理每场战斗的标记：`_battle_markers: { battle_id: BattleMarker }`。

- 每场进行中的 `BattleSession` 各自显示一个 `BattleMarker`，位置为该场 `session.world_position`；
- 每次刷新读取 `BattleManager.get_active_battles()`：为新战斗创建标记、更新现有标记位置与存活人数、删除已结束战斗的标记；删除一场不清理其他标记；
- 参战部队原有 `PartyIcon` 按“是否参与任意进行中战斗”隐藏；未参战部队保持正常显示；
- 一场战斗结束时只恢复该场仍存活部队的图标，其他战斗的参战图标保持隐藏；
- 战斗标记下方显示该场战斗自己的总存活人数；
- 屏幕空间显示单个 `BattleSummaryPanel`，目标为 `current_battle`，否则为战斗 ID 最小的一场：
  - 每次显示只对应一场战斗的数据，不得把战斗 A 的参战信息显示到战斗 B；
  - 按 `side_index` 分组；同一战斗侧的多个部队并列展示，不使用阵营代替战斗侧；
  - 每支部队先列出名称，再按兵种 + 骑乘状态合并存活人数，例如「民兵（3）」「骑马职业步兵（2）」；
  - 不同战斗侧之间显示分隔线；
  - 只读取 `BattleUnitState`，不修改战斗或部队数据；
- 每次离屏小时结算、部队加入或战斗结束时，标记与汇总自动刷新；
- 无进行中的战斗时移除全部标记、清空汇总并恢复所有普通部队图标。
- 测试接口：`get_battle_marker()`（汇总目标标记）、`get_battle_marker_for(battle_id)`、`get_battle_marker_count()`。

### 4.3 世界日志面板

- 大地图左下角固定显示共享 `WorldLogPanel`，不随摄像机移动；村庄/城镇/城堡左下角复用同一组件，位置、尺寸、字体、颜色与折叠规则一致，但小场景只读且鼠标穿透。原先横贯地图底部的玩家信息栏已移除，父容器不再保留占位高度。
- 面板只读取 `WorldContext.world_log_manager` 的 `WorldLogEntry` 列表：
  - 标题「世界日志」；
  - 时间 + 事件文本；
  - `ScrollContainer` 支持历史记录滚动；
  - 新事件通过 `entry_added` 自动刷新并滚动到最新。
- 面板与滚动区域使用 `MOUSE_FILTER_PASS`，日志文本不拦截输入，不影响地图点击和移动。
- 左侧地点信息面板打开期间，日志通过 `set_interaction_enabled(false)` 整体关闭鼠标交互，并跳过地图层对日志的展开/收起判定；关闭地点面板后恢复原有交互，日志内容与折叠状态逻辑不变。
- 大地图默认折叠：折叠态显示最近 10 条日志文本，点击任一日志文本展开完整面板；折叠高度按实际条数动态计算。详细规则见 [World_Log_System.md](World_Log_System.md) 4.1。
- 详细事件来源、上限与存档恢复见 [World_Log_System.md](World_Log_System.md)。

### 4.4 时间显示

- 顶栏只显示年月日 + 时间段，不显示小时/分钟，例如“世界时间：1103 年 1 月 1 日 深夜”。
- 时间段文字来自 `TimeManager.get_time_period()`；具体区间集中配置。
- 顶栏水平中心是昼夜窗口 `DayNightClock`；世界时间文本紧贴其左侧显示，金币与移速在左侧独立显示，见 18.1–18.3。
- 倍率仍显示暂停 / 1x / 2x。

### 4.5 顶栏昼夜窗口

- 组件：`Scripts/UI/WorldMap/day_night_clock.gd`，在 `world_map.gd::_build_top_bar()` 中创建为 `DayNightClock`。
- 美术：直接复用 `UI_昼夜.png`（96×48，左半 48×48 白天、右半 48×48 黑夜），不修改原始文件。
- 遮罩：`Control` 正方形窗口，边长 36（顶栏 48 高、上下边距 6 后的内容高度），`clip_contents = true` 裁切越界美术；美术按 48→36 等比缩放，不拉伸变形，最近邻采样。
- 循环：以 96 像素为周期重复绘制纹理；相位 0~1 时最多两份即可覆盖窗口，离开左侧的美术从右侧立即接续，无空白与跳变。
- 时间映射：相位 = `fposmod(世界累计秒 / 48 - 0.5, 1)`（1x 下 48 世界秒 = 1 游戏日），等价于一天中从正午起算的比例。
  - 12:00 → 纹理偏移 0，完整白天；
  - 18:00 → 偏移 24，昼夜交接；
  - 次日 00:00 → 偏移 48，完整黑夜；
  - 06:00 → 偏移 72，夜昼交接；
  - 次日 12:00 → 偏移 96 折回 0，循环闭合。
- 驱动：`_update_time_ui()` 在 `world_time_changed` / `world_speed_changed` 时调用 `DayNightClock.set_world_seconds(TimeManager.world_elapsed_seconds)`；不逐帧累加、不使用现实时间计时器。暂停时世界累计秒不变，窗口自然停住；倍速与读档由同一值直接换算。
- 测试接口：`get_scroll_phase()`、`get_texture_offset_pixels()`，供 `main_map_info_test` 校验各时刻、跨午夜、暂停、倍速与读档位置。

### 4.6 大地图昼夜暗色遮罩

- 组件：`Scripts/UI/WorldMap/day_night_overlay.gd`（`ColorRect`），在 `world_map.gd::_build_day_night_overlay()` 中创建为 `DayNightMask`，位于独立 `CanvasLayer`（layer 1）；大地图 UI `CanvasLayer` 提升到 layer 2，因此遮罩压暗地图美术与场景内标记，但不会压暗地点名称、旗帜条、顶栏或任何交互面板。
- 遮罩铺满整个视口：`Control.PRESET_FULL_RECT` + `MouseFilter.IGNORE`；CanvasLayer 不受相机移动/缩放影响，始终覆盖正确且不阻挡点击、悬停、移动与建筑交互。
- 时间区间：06:00–08:00 黎明（夜晚暗度 → 0）、08:00–17:00 白天（0）、17:00–19:00 黄昏（0 → 夜晚暗度）、19:00–次日 06:00 夜晚（固定暗度）。两个过渡段使用 `smoothstep`，首尾导数为 0，不出现突然切换。
- 唯一输入：`TimeManager.world_elapsed_seconds`；`_update_time_ui()` 在 `world_time_changed` / `world_speed_changed` 时调用 `DayNightOverlay.set_world_seconds()`。暂停时没有时间信号，遮罩自然停住；倍速与读档由同一世界时间换算。
- 视觉强度：统一暗蓝色 `NIGHT_TINT`，夜晚最大不透明度 0.42；白天完全透明，不修改任何地图/建筑/士兵贴图资源。
- 测试接口：`get_day_night_overlay()`；纯曲线函数 `compute_night_alpha()` / `get_hour_of_day()` 由 `day_night_overlay_test` 校验，`main_map_info_test` 校验实际挂载与运行期接线。

## 5. 地点交互（Milestone 1，阶段 7 修订）

点击地点 = 设置移动目标；到达地点 = 停止、暂停、打开面板。两者严格分离：

```text
左键点击地图
  → 点击位置 <= 45 像素内存在地点
      ├── 玩家与地点距离 <= 40：直接停止、暂停、打开面板
      └── 否则：
          ├── 记录 _pending_settlement_interaction_id
          ├── WorldMapManager.set_party_target(玩家, 地点坐标)
          ├── 清除追逐焦点与跟随指令
          ├── 基础倍率按地图点击规则切为 1x / 2x
          └── 不打开面板、不压入 ui_panel
  → 世界继续运行，玩家部队自动移动
  → _process 检测 pending：
      地点存在 + 玩家可用 + 已停止 + 距离 <= 40 + 移动目标仍指向该地点
      → 清空 pending → _open_settlement()
      → stop_party + 基础倍率 0 + push_pause(ui_panel) + 显示面板
  → 面板关闭后保持暂停
```

- `_open_settlement()` 仍负责停止部队、暂停世界与显示面板；只有到达检测或已在地点附近时调用。
- `_pending_settlement_interaction_id` 仅属于大地图运行时状态，不进入存档。
- 玩家正常寻路、追击部队或路过任何村庄/城镇/城堡时，不会创建 pending，也不会暂停或打开地点面板。
- 点击地点与其图标附近的部队重叠时，以点击位置更近的对象为准。
- 点击普通地图位置、点击部队、点击另一个地点、外部停止、进入战斗或离开大地图时清除 pending；点击另一个地点直接替换目标 ID。
- 已停止但离目标超过 40 像素时取消本次交互，不打开面板。
- 打开面板压入 `ui_panel` 暂停原因，并设置基础倍率为 0。
- 离开面板只移除暂停原因，不恢复基础倍率；玩家需主动选择 1x / 2x。
- 村庄面板提供“进入村庄”：`WorldMap.enter_village()` 校验 `scene_path`、压入 `small_scene`、释放 `ui_panel` 并切换场景。
- 从小场景返回时，`GameManager.pending_settlement_latch_id` 记录当前村口村庄，供地点面板的进入按钮使用；返回后不会自动打开面板，也不会残留 pending。
- 城镇/城堡与村庄共用同一套点击、移动、到达规则；三者都显示对应小场景入口（进入村庄/进入城镇/进入城堡）。

### 5.1 封地信息与采邑征召（阶段 7 新增）

地点面板读取 `SettlementData` 与 `LordManager`，只读显示：

| 节点 | 内容 |
|---|---|
| 地点类型标签 | 读取 `SettlementData.culture_id`：有文化时显示“多拉曼文化的城镇”等；空文化回退为“城镇/城堡/村庄” |
| `SettlementOwnerLabel` | 归属领主显示名；无主时显示“无主” |
| `SettlementFamilyLabel` | 家族显示名 |
| `SettlementPopulationRow` / `SettlementPopulationLabel` | 人口图标 + `X 户（±N）`；图标按非透明区域缩放到 28px；悬浮显示独立提示面板 |
| `SettlementProsperityRow` / `SettlementProsperityLabel` | 繁荣度图标 + `当前值（±N）`；日变化始终显示带符号预览，零变化固定为 `（+0）`；图标按非透明区域缩放到 28px；悬浮显示独立提示面板 |
| `SettlementTaxLabel` | `tax_income_per_day`（统一由 `TaxCalculator` 按繁荣度计算）；城镇面板隐藏，村庄/城堡保留 |
| `SettlementFiefLabel` | 采邑储备/上限与补充状态；城镇/村庄/城堡均隐藏（村庄储备数据与征召按钮保留，城堡不再显示“不适用”） |
| `SettlementRecruitStatusLabel` | 上次征召结果或失败原因 |
| `SettlementRecruitFiefButton` | 仅在玩家自有村庄显示；储备为 0 时禁用；文本为 `征召采邑（剩余X组储备）`，按当前储备动态刷新 |

- 人口/繁荣度悬浮提示使用独立 `SettlementStatTooltip`，视觉结构与顶部金币/移速提示一致；鼠标离开图标即隐藏，不在地点面板内部插入说明文本，也不改变面板尺寸。
- 点击按钮调用 `FiefRecruitmentManager.recruit_group(settlement_id, player_lord_id)`；UI 不计算编制、成本或周期。
- 成功后 `EventBus.fief_recruited` 触发玩家部队图标 `show_floating_text("招募了N组采邑")`，并刷新面板。
- 非自有村庄隐藏按钮，不显示不可用入口。
- 玩家或 NPC 成功招募冒险者时，`EventBus.adventurers_recruited` 复用同一 `PartyIcon.show_floating_text()` 显示“招募了 N 个兵种”；文本由实际兵种与数量生成，只显示成功结果。
- 详细规则见 [Fief_Recruitment_System.md](Fief_Recruitment_System.md) 与 [Adventurer_Recruitment_System.md](Adventurer_Recruitment_System.md)。

## 6. 视野

**状态：** 已实现（`VisionManager`，阶段 4 Step 5）。

规则：

- 每个部队有圆形视野 `PartyData.sight_range`；由 `WorldInitializer` 按兵种配置。
- 两部队距离 `<= 观察者视野半径` 判定为发现；每次查询即时计算，不维护长期记忆。
- 观察者必须 `AVAILABLE` 且有存活士兵；`DISABLED` / `IN_BATTLE` 部队不主动发现目标。
- 目标必须可用、有存活士兵且不是空部队。
- 查询入口：
  - `get_visible_parties()`
  - `get_visible_hostile_parties()` / `get_visible_friendly_parties()` / `get_visible_neutral_parties()`
  - `can_see()`、`get_nearest_visible_hostile()`、`get_distance()`
- 目标离开视野后 `can_see()` 立即为 false；AI 负责清除过时的追击目标。玩家主动点击的 `FOLLOW_PARTY` 不受视野限制（D088）。
- 不做地形/建筑遮挡、战争迷雾或情报记忆。

## 7. 遭遇与战斗交接

**状态：** 玩家对话遭遇、AI 主动追击、离屏战斗、玩家中途加入已实现。

### 7.1 玩家与中立/友好部队

```text
每帧检查玩家主动点击/接近的目标（focus_party_id）
  → 仅在 focus_party_id 指向该部队时检查
  → 用“上一帧位置到当前位置”的线段做最近点距离
  → 敌对阵营跳过（由主动遭遇流程处理）
  → 距离 <= 40 像素：停止玩家部队、压入 ui_panel 暂停
  → 目标是家族领主：打开通用 EncounterDialoguePanel（按个人关系度问候）
  → 其他中立/友好部队：打开 PartyDialoguePanel
  → 离开面板：移除暂停原因，基础倍率落到暂停（不恢复对话前的 1x/2x）；玩家下一次主动点击按既有地图交互规则处理
  → 目标部队不在任何战斗中、玩家也不在战斗中：
      → BattleManager.start_battle([玩家], [敌方], 位置)
      → 先压入 battle 暂停，再释放 ui_panel
      → SceneManager.change_scene(BattleScene)
  → 目标部队正在某场离屏战斗、玩家可加入：
      → 按钮变为“加入战斗”
      → BattleManager.try_join_battle(玩家, 目标 battle_id)
      → 复用同一场战斗并切换 BattleScene
  → 目标部队正在屏幕战斗、玩家已在战斗、或无法加入：
      → 禁用战斗按钮并说明本场战斗的真实原因
          “对方正在屏幕战斗中，暂时无法开战”
          “对方正在战斗中，靠近战场后可加入战斗”
          “玩家部队当前正在战斗中”
```

世界其他位置存在战斗不会阻塞玩家与无关部队开战。

- 普通寻路、追击其他目标时路过中立/友方部队不会自动打开对话。
- 玩家点击部队后 `focus_party_id` 指向该部队；只有该目标会触发普通对话。
- 目标被击溃、进入战斗、离开交互范围或玩家改为普通移动后清除焦点。
- 普通部队对话只读取**被点击部队自己所在的那场战斗**（`get_battle_for_party()`）；不得使用 `current_battle` 猜测，也不得因世界其他战斗而禁用按钮。
- 目标 `IN_BATTLE` / `RETURNING` / `DISABLED` 时分别显示“对方正在战斗中”“对方正在返回途中”“该部队已无法参战”。

### 7.2 AI 主动遭遇

- 强盗/治安队通过 `VisionManager` 发现敌对目标，`AIManager` 持续更新目标位置并追击，设置 `PartyData.attack_intent`。
- `EncounterManager.update_encounters()` 是唯一遭遇判定入口（距离 50）：
  - 双方有效、阵营敌对、距离 <= `AI_ENCOUNTER_RADIUS (50)`；
  - 满足以下任一意图条件：
    - 至少一方的 `attack_intent` 明确指向对方（`current_target_id` 匹配）；
    - 玩家主动点击并持续追击该敌对部队（`player.focus_party_id == 对方 party_id`）。
- 玩家追击的接触在移动之后、AI 之前判定；即使目标继续同向移动，也会在有效距离内一次性触发，不要求目标停下。
- 接触成立后立即清除双方移动目标、追击指令、`focus_party_id` 与攻击意图，随后暂停时间并弹出底部遭遇对话；不会继续推挤、回弹或重复创建战斗。
- 遭遇创建时记录实际原因：`ENEMY_PURSUIT`（敌对 AI 主动追击成功）、`PLAYER_INITIATED`（玩家主动接近/追击）、`PASSIVE_ENCOUNTER` 与 `OTHER`（预留）。原因决定对话文本与可用选项。
- 满足条件后：
  - 双方都未参战 → `BattleManager.start_battle(..., offscreen = true)` 创建新的独立战斗；
  - 一方已在离屏战斗、另一方空闲 → 用该方自己的 `battle_id` 检查并加入；
  - 双方已分别处于不同战斗 → 跳过本次遭遇，禁止合并会话或让一方同时参战；
  - 双方已在同一场战斗 → 不重复创建或加入；
  - 玩家被主动拦截 → 停止双方并进入遭遇对话，不直接创建战斗。
- 世界其他位置已有的战斗不阻塞新遭遇；每支部队只受自己所在战斗限制。
- 普通巡逻/普通移动没有攻击意图，不会因为接近而触发战斗。
- 中立部队与玩家、或与无关敌对部队的距离接近，不会自动暂停或弹窗；必须通过 `FactionManager` 敌对判定和实际追击关系。
- 玩家追击目标 A 时，路过无关敌对部队 B 不会被打断；只有 B 自己的 `attack_intent` 指向玩家并实际追上时才会触发 AI 主动遭遇。
- 玩家主动点击并追击敌对目标是显式交互入口，不依赖目标反过来追击；普通距离接近不会触发。
- 同一追击关系只允许触发一次有效遭遇；接触后双方停止，待处理遭遇与拒绝锁避免重复触发。
- NPC 对 NPC：世界不暂停，每 1 个游戏小时结算一次伤亡，直到一方全灭/平局/48 小时上限；期间第三方可加入。
- 战斗期间参战部队 `IN_BATTLE`，不移动、不执行 AI。

### 7.2.1 玩家进入战斗即宣战（2026-12-04 新增）

- **触发点**：所有玩家主动开战入口（领主对话选择开战、遭遇面板“战斗”、部队面板攻击确认后的 `begin_battle_with_party()`）都在 `BattleManager.start_battle()` 成功返回后立即调用 `FactionManager.declare_player_hostility_against_party(目标 party_id)`。
- **不放在伤害/战斗结束**：宣战是持久政治状态，不依赖战斗结算。玩家中途退出、撤退、战斗被中止都不会回滚已建立的关系；伤害或结束回调可能不触发（离屏/中止），放在那里会漏宣战。
- **身份分支**：目标必须属于政治家族；无家族部队（强盗、普通商队、村民队伍）不产生宣战。玩家属于王国时调用 `KingdomManager.declare_war()` 建立正式王国战争；独立家族/无家族玩家记录在玩家个人宣战表中，目标王国及其成员家族整体敌对。
- **幂等**：同一家族只扣一次个人关系（-10）并只写一次宣战日志；重复攻击已交战目标不重复创建战争、不重复提示。玩家自己的王国、同王国成员不宣战。
- **派生表现**：`EventBus.faction_relations_changed` 触发大地图重新读取 `FactionManager` 实时关系，敌对建筑名称底板变红、敌对 NPC 部队外环变红、友方变绿；玩家自身标记不改变。
- **提示与日志**：王国间宣战写 `DIPLOMACY_WAR_DECLARED`；无王国玩家被王国宣战写 `PLAYER_WAR_DECLARED`。`ImportantEventBanner` 监听同一事件，在屏幕上方排队显示，暂停时仍可显示且不改变暂停原因。

### 7.3 底部 NPC 遭遇对话

```text
遭遇成立
  → EncounterManager 停止双方、清除追逐、记录 AI 行动快照
  → 记录 encounter_id / attacker_party_id / target_party_id / reason
  → EventBus.player_encounter_requested
  → WorldMap 压入 encounter_dialogue 暂停
  → 劫匪/盗贼、家族领主：底部 EncounterDialoguePanel
      ├── 左侧 EncounterPortrait：对方领袖 UnitVisual（无领袖时默认剪影）
      ├── 领袖名称、身份/兵力
      ├── DialogueTextLabel：EncounterTextConfig 对白
      └── 动态选项 / “按任意键继续”
  → 其他敌对部队：保留旧 PlayerEncounterPanel
  → 战斗：创建屏幕战斗，移除遭遇暂停，切换 BattleScene
```

- 统一界面锚定屏幕下方，左侧头像、右侧对白与动态选项；状态包括问候/选项、二次确认、位置列表、结果、开战确认、结束。
- 领袖头像复用 `UnitVisual`；无有效领袖时使用 `EncounterPortrait` 默认头肩剪影。
- 对话文本与关系分级文本集中在 `EncounterTextConfig`，UI 与判定脚本不硬编码对白。
- 劫匪：玩家主动接触可戳穿开战或放行；放行不改变其拦截前 AI 目标（`attacker_resume` 恢复）。劫匪主动追击只有“你休想”，任意键后开战，无和平离开。
- 家族领主：玩家主动接触的问候只按个人关系度，不受家族/王国敌对影响；选项为查询位置、要求投降、结束对话。
- 位置查询要求关系 >= 0；列表来自当前领主家族存活成员（排除当前领主与玩家），显示真实部队/俘虏位置，任意键返回领主选项。
- 要求投降在同家族/同王国时禁用；中立王国二次确认可取消；敌对王国直接死战，无返回选项。
- 结束对话按关系分级回应；任意键关闭，不启动战斗。通过遭遇入口发起的对话会恢复对方拦截前 AI 目标。
- 敌对 AI 领主主动追击按关系分级开场，仅提供“我们会死战到底。”；任意键后开战。
- 战斗请求由控制器一次性取出，配合 `_battle_transition_started` 防止重复开战。
- 在离开 `ENCOUNTER_DECLINE_EXIT_RADIUS (90)` 之前，同一敌对部队不会重复触发遭遇；离开范围后可再次触发。
- 遭遇对话只移除自身的暂停原因；关闭后基础倍率落到暂停，不自动恢复对话前的 1x/2x，其他暂停原因不受影响；玩家下一次主动点击按既有地图交互规则处理。
- 待处理遭遇非空时不会重复触发；WorldSimulation 在该 tick 跳过 AI，旧追击指令不会覆盖当前状态。
- 对话异常退出或场景销毁时清理暂停与待处理遭遇，并保持暂停状态，避免自动恢复时间或世界永久暂停。

### 7.4 玩家接近进行中的离屏战斗

```text
玩家进入离屏战斗交互范围 BATTLE_INTERACTION_RADIUS (55)
  → 玩家未参战、未 DISABLED、可以加入该战斗
  → EncounterManager 停止玩家、记录 interaction_id / battle_id
  → EventBus.player_battle_interaction_requested
  → WorldMap 压入 battle_encounter_dialogue 暂停
  → 显示“遭遇战”面板：交战方、持续时间、[加入战斗] / [离开]
```

加入：

- 移除 `battle_encounter_dialogue`；
- `BattleManager.try_join_battle(player_party_id)` 加入已有 BattleSession；
- 战斗转换为屏幕战斗，保留 `battle` 暂停；
- WorldMap 切换 `BattleScene`，玩家输入作用于实际加入的战斗侧；
- 不会创建重复战斗。

离开：

- 移除 `battle_encounter_dialogue`；
- 玩家不参战，保持在当前位置，不恢复原移动指令；
- 记录 `_declined_battle_id`，玩家仍在 `BATTLE_INTERACTION_EXIT_RADIUS (90)` 内不会重复弹出；
- NPC 战斗继续按离屏规则运行。

保护：

- 同一时间只允许一个战斗交互面板；
- 离开交互范围后再次接近可以重新触发；
- 战斗在面板打开期间结束、战斗 ID 变化或玩家已参战 → 自动关闭面板并清理暂停；
- 面板/场景异常关闭只清理 `battle_encounter_dialogue`，不影响其他暂停原因与基础倍率。

规则：

- 同一时间只有一个对话面板；离开 64 像素后才会再次触发。
- 空部队（被击溃）不再触发交互。
- 同阵营部队不能开战；任一方无兵时战斗按钮禁用。
- 战斗触发后，参战部队立即锁定，不能同时在大地图移动。
- 世界模拟层的 AI 决策可在任意时刻发起离屏战斗。

## 8. 扩展方向

- 地形速度系数与道路加成（当前道路只影响绘制，不改变移动速度）。
- 多选部队与军团移动。
- 视野遮挡与探测。
- 动态地形或可破坏障碍。

## 9. 实现状态

| 项 | 状态 |
|---|---|
| `world_bounds` 与目标 clamp | 已实现（矩形兜底；新地图实际由 `WorldTerrain` 约束） |
| `set_party_target` | 已实现 |
| `update_party_movement` | 已实现（A* 折线/到达/不可通行收敛） |
| 不规则地图边界、湖泊、山脉不可通行 | 已实现（`WorldTerrain`，玩家与 NPC 共用） |
| 显式灰色虚线道路 | 已实现（`WorldMapDefinition.roads`，绘制时经 A* 绕行） |
| 旧存档矩形地图兼容 | 已实现（尺寸不匹配时回退直线移动与旧绘制） |
| `stop_party` | 已实现 |
| `update_visibility` | 保留空实现；实际查询由 `VisionManager` 提供 |
| NPC 商队往返 / 治安队巡逻 | 已实现（AIManager） |
| 强盗游荡 / 动态目标评分 / 追击 | 已实现（AIManager + VisionManager） |
| 治安队发现/拦截强盗 | 已实现（威胁商队优先） |
| 玩家接近中立部队对话 | 已实现（底部 NPC 对话 + 领袖头像） |
| 统一 AI 遭遇判定 | 已实现（`EncounterManager`，距离 50，攻击意图） |
| 遭遇原因与选项规则 | 已实现（ENEMY_PURSUIT 不允许离开；PLAYER_INITIATED 保留离开） |
| 玩家被主动拦截遭遇对话 | 已实现（`encounter_dialogue`，底部对白 + 动态选项） |
| 劫匪/领主通用对话 | 已实现（`EncounterDialoguePanel` + `EncounterDialogueController`，动态选项/任意键继续） |
| 个人关系度分级 | 已实现（`RelationshipManager`，-100..100，五级互斥） |
| 领主位置查询/投降/告别 | 已实现（按个人关系与家族/王国归属分支） |
| 统一圆形部队标记 | 已实现（所有部队共用 PartyIcon/PartyMarkerStyle/圆形旗帜遮罩，半径 20、旗帜最大边长 52、人数字号 18） |
| 村庄圆形标记与名称 | 已实现（村庄单独放大 32/76，城堡不变；名称固定在标记正上方） |
| AI 对 AI 离屏战斗 | 已实现（每游戏小时结算伤亡，最多 48 小时） |
| 玩家追击同向移动敌军 | 已实现（`focus_party_id` 作为追击意图，接触后立即停止） |
| 玩家接近离屏战斗交互 | 已实现（加入/离开面板，独立暂停原因） |
| 多战斗标记 + 多方汇总 UI | 已实现（按 `battle_id` 独立标记，按 `side_index` 分组，实时人数） |
| 玩家中途加入离屏战斗 | 已实现（加入已有战斗，不重复创建） |
| `battle_started` 自动进入战斗场景 | 已实现（玩家参与时） |
| 玩家部队跟随目标部队 | 已实现（0.5 世界秒刷新） |
| 时间快捷键 1/2/3 | 已实现（顶部主键区） |
| 地图单击 / 双击 | 已实现（单击 1x、双击 2x，双击只下达一次指令） |
| 点击地图后切 1x | 已实现（不清除暂停原因） |
| 玩家到达自动暂停 / 已暂停提示 | 已实现（只响应玩家到达；提示读取有效倍率） |
| 表现层图标 | 已实现（程序绘制） |
| 摄像机跟随/平移/缩放 | 已实现 |
| 地点交互 | 已实现（点击设置移动目标，到达后打开；路过不触发） |
| 追逐焦点保护 | 已实现（`focus_party_id`；无关部队/离屏战斗不打断） |
| 村庄入口 | 已实现（点击地点面板进入村庄） |
| 部队图标人数 | 已实现（去掉名称，只显示人数） |
| 鼠标悬浮信息 | 已实现（名称/行动/移速 + 步兵/远程/骑兵 + 俘虏；Alt 展开明细，不拦截点击） |
| 不可通行区域点击 | 已实现（湖泊/边界/山脉点击不产生移动目标或标记，保留原目标） |
| 世界时间 UI | 已实现（年月日 + 时间段） |
| 左下角世界日志 | 已实现（`WorldLogManager` + 滚动面板，与村庄共享） |
| 地点封地信息 | 已实现（领主/家族/人口/繁荣度/税收/采邑储备） |
| 采邑征召入口 | 已实现（仅玩家自有村庄；调用统一管理器） |
| 部队上方浮动提示 | 已实现（`PartyIcon.show_floating_text`，成功后显示“招募了N组采邑”或“招募了N个兵种”） |
| 家族入口与面板 | 已实现（顶栏 `FamilyButton`；部队/封地实时只读，点击封地定位） |
| 中立/无关部队不自动弹窗 | 已实现（只对主动点击目标打开普通对话） |
| AI 主动追击才自动遭遇 | 已实现（实际追击关系 + 敌对判定 + 单次触发） |

## 10. 待确认

- 遭遇阈值是否按双方视野决定（当前统一固定 50 世界单位）。
- 离屏自动战斗的时长、平衡与随机性。
- 玩家加入离屏战斗时是否允许手动选择战斗侧（当前按阵营关系自动确定）。
- 战斗交互面板是否扩展“观察/离开并继续移动”等选项。
- 遭遇对话是否继续扩展谈判/缴赎等选项（当前为战斗 + 按原因动态生成的离开选项；ENEMY_PURSUIT 不允许离开）。
- 地点到达是否需要在移动中途显示目标高亮或路径指示（当前只显示普通移动）。
- 道路是否应提供移动速度加成（当前只影响绘制与路线观感）。

## 11. 圆形部队标记、村庄标记与统一速度（阶段 6 新增）

### 11.1 圆形部队标记（恢复原尺寸）

- `PartyIcon` 是所有部队类型唯一的圆形标记组件：圆形底盘、边框、旗帜、下方人数。
- 尺寸、边框、旗帜最大边长、人数偏移与阵营回退色集中在 `PartyMarkerStyle`（`Data/WorldMap/party_marker_style.tres`）。
- 标准半径 20、边框 2、旗帜最大边长 52（2026-12-04 由 18/48 略微放大）、人数偏移 28、人数字号 18；所有部队类型共用同一尺寸。
- 旗帜来自 `PartyData.banner_texture_path`，为空时回退 `FamilyConfig.banner_texture_path`；无家族色时按阵营读取回退色。
- 旗帜遮罩半径 = `PartyMarkerStyle.get_flag_clip_radius()` = 黑色描边内缘（`get_outline_outer_radius() - outline_width`，当前 18.25）；`PartyIcon` 将其除以旗帜精灵缩放后交给 shader 的局部像素正圆模式。旗帜因此填满圆内有效区域，但任何放大都不会盖住黑色描边。
- 玩家、家族、商队、强盗、治安队使用同一节点与同一套绘制逻辑；玩家标记额外显示外圈高亮。
- 基础黑色描边由 `PartyMarkerStyle.outline_color/outline_width` 控制（当前黑色 / 2.5）：外缘锁定为加粗前位置 `get_outline_outer_radius() = marker_radius + 0.75 = 20.75`，加粗部分全部向圆内扩展（内缘 18.25）；不改变标记最外侧轮廓、整体视觉尺寸、地图位置、点击或悬浮判定。
- 悬浮白色描边由 `hover_outline_*` 控制（当前白色 / 3.0，位于基础描边外侧 4.0）；悬浮时与黑色基础描边同时保留，由 `WorldMap._update_hover_outline()` 统一切换。
- 人数徽标与悬浮面板逻辑保持不变；图标仍不显示部队名称。

### 11.2 村庄圆形标记（放大）

- `SettlementIcon` 按 `SettlementType` 区分表现：村庄使用放大的圆形标记，城堡保留原建筑绘制，不直接放大所有建筑。
- 村庄标记半径 `32`、边框 `3`、旗帜最大边长 `76`；旗帜大于内径，由圆形边框裁掉四角。
- 旗帜来自 `SettlementData.family_id`；无家族或资源缺失时绘制默认旗帜与回退色。
- 点击判定仍由 `WorldMap.SETTLEMENT_CLICK_RADIUS = 45` 与世界坐标距离决定，不随绘制尺寸改变。

### 11.3 固定屏幕地点名称

> 阶段 6 后续已改为原始村庄美术 + 徽章/名称组合，见第 12 节。

- `SettlementIcon` 不再创建 `NameLabel`；`SettlementNameTag` 显示家族徽章、地点名称，并在村庄特产存在时于名称右侧附加小图标。
- `SettlementNameTag` 位于大地图固定 UI 层，每帧跟随地点世界坐标转换后的屏幕位置；文字大小不受缩放影响。
- 名称水平居中，整体位于圆形标记正上方；间距 = 标记半径 × 相机缩放 + 10 屏幕像素，不会显示在标记下方。
- 每个标签按 `SettlementData.settlement_id` 独立创建；同名村庄不会合并。
- 名称标签完全不拦截鼠标，不影响地图点击、地点点击或部队悬浮。

### 11.4 统一大地图实际移速

- 所有部队（玩家、NPC 贵族、村民队伍、商队、强盗、家族骑士等）都经过 `update_party_movement()` 与同一个 `get_effective_movement_speed()`。
- 统一公式：`V0 = 30 - S + C + H - P`；白天 `Round1(V0)`，夜间（19:00–24:00、00:00–05:00）`Round1(V0 × 0.75)`，最终不低于 `MIN_MAP_SPEED`（1.0）。
- `S = max(0, 存活成员数 - 30) × 0.1`，`C = 骑兵数 × 0.2`，`H = min(背包马匹数, 未骑马步兵数) × 0.1`，`P = 俘虏数 × 0.1`。
- 骑兵只按是否实际装备马匹统计（`UnitData.is_mounted` / `MOUNT` 装备槽，含玩家本人与步兵，不要求骑兵兵种）；未装备马匹的人员（包括骑兵兵种）不计入。背包马匹只统计独立马匹实例，已装备马不会重复计入空闲马。
- 移速明细只在玩家自身部队与顶栏 ALT 提示中输出；其他部队悬浮按住 ALT 不再展示移速加成与计算过程，仅保留普通悬浮中的最终移速。
- 玩家自身移速明细只输出当前实际生效的项目：`部队规模`、`骑兵`、`空闲的马`、`俘虏`、`夜间行军` 为零时整行隐藏；`基础移速` 与最终移速始终显示。
- `PartyData.movement_speed` 仅为旧存档兼容字段，不再参与实际移动；旧的 0.08 内部换算不再向玩家展示。
- 小地图/战斗中的 `UnitData.move_speed` 与 `StatCalculator` 不受影响。
- 夜间切换由每个 world tick 实时读取世界时间，移动中的部队无需重设目标即可生效。

### 11.5 新部队

- 每个 NPC 家族一支骑士部队（`<家族简称>骑士`，如巴里骑士、墨西西骑士、伯克纳骑士），由该家族领袖指挥；当前共 18 支。六方势力的统治者家族部队名称见 `Political_Hierarchy_System.md`。
- 两支强盗：东路强盗、荒野强盗，沿用 BANDIT 阵营与 AI，拥有独立出生点与路线。
- `WorldInitializer` 只在新游戏创建时生成；读档不调用初始化，不会重复生成。
- 家族部队初始位置不以固定坐标排列：以所属家族驻地地点为圆心，在 `FAMILY_PARTY_SCATTER_MIN_RADIUS..FAMILY_PARTY_SCATTER_MAX_RADIUS`（当前 120–320 世界像素）内按随机角度 + 随机距离取点；候选点必须 `WorldTerrain.is_passable()`、距任意建筑中心至少 `FAMILY_PARTY_SETTLEMENT_CLEARANCE`（100）、且与已布置部队（含玩家出生点）保持 `FAMILY_PARTY_MIN_SPACING`（70）。多次随机失败后按确定性环形搜索兜底，最终回退到可通行安全点，保证初始化不卡死。
- 散布只改变新游戏家族部队的初始 `world_position`；家族归属、编制、AI 类型、巡逻任务、移动速度与玩家出生点均不变，已有存档读取原位置。

### 11.6 悬浮描边（部队与建筑）

- 鼠标悬浮目标由 `WorldMap._update_hover_outline()` 每帧统一识别：先用 `_find_party_within(PARTY_HOVER_RADIUS = 30)`，无部队时再用 `_find_settlement_at()`（`SETTLEMENT_CLICK_RADIUS = 45`）；同一时刻最多高亮一个目标，部队优先于建筑。
- 部队：`PartyIcon.set_hovered(true)` 只增加白色描边，不改变位置、尺寸、绘制层级或点击判定；基础黑色描边保留。
- 建筑：`SettlementIcon.set_hovered(true)` 沿村庄/城镇/城堡原有几何边缘绘制 5 像素白色描边，再由建筑填充覆盖内侧一半；不改变名称标签、家族徽章、布局与点击进入功能。
- 鼠标离开目标、打开模态 UI 或战斗切换时立即清除；描边使用世界坐标绘制，随地图缩放与移动自然同步。
- 部队图标注册在 `_party_icons`，地点图标注册在 `_settlement_icons`；`_set_hover_outline()` 负责清除旧目标并设置新目标，避免多个无关目标同时高亮。

### 11.7 圆形几何一致性与图集 UV 陷阱（2026-11-27 修复）

- 圆形主体、黑色描边、玩家外圈与悬浮白色描边全部在 `PartyIcon` 的局部坐标中用 `draw_circle` / `draw_arc` 绘制；相机缩放由 `_set_camera_zoom()` 始终设置 `Vector2(z, z)`，`WorldEntities` 与图标节点没有附加缩放，因此 0.35x / 1x / 1.4x 下均保持正圆且同心。
- 旗帜遮罩使用 `map_flag_circle.gdshader` 的 `use_local_circle` 模式：`vertex()` 通过 `varying vec2 local_position` 传入画布局部像素坐标，`fragment()` 按 `circle_center = (0, 0)` 与 `circle_radius = get_flag_clip_radius() / sprite.scale` 裁剪。遮罩与主体/描边共用同一圆心和半径基准，与旗帜宽高比、父节点缩放无关。
- 根因：`TextureRegion.get_trimmed_texture()` 返回 `AtlasTexture`；canvas shader 的 `UV` 是**整张图集**坐标（实测旗帜图集归一化范围约 u=0.188–0.813、v=0.125–0.875），不是有效贴图的 0–1。旧实现直接按 `UV - 0.5` 计算圆形遮罩，把遮罩拉伸成椭圆并放大到约 52×43 世界像素，覆盖黑色描边并溢出圆形标记。修复后旗帜严格限制在半径 16.25 的正圆内。
- shader 保留原 UV 模式（默认 `use_local_circle = false`）供地点家族徽章等既有调用；本次未修改建筑徽章（KI546）。

## 12. 地点原始美术、徽章名称组合与悬浮 Alt（阶段 6 后续）

### 12.1 三个独立元素

| 元素 | 层级 | 职责 |
|---|---|---|
| `SettlementIcon` | 世界层（`world_entities`） | 原始村庄/城镇/城堡美术，统一按 `BUILDING_ART_SCALE = 1.5` 放大绘制；节点位置、节点缩放与点击判定不变 |
| `SettlementNameTag` | 屏幕 UI 层（`SettlementNameLayer`） | 固定 280×48 的徽章 + 名称组合（村庄可带 26×26 特产图标） |
| `SettlementNameTag.FamilyBadge` | 名称组合内部 | 左侧圆形家族徽章，颜色来自 `FamilyConfig` |

- 世界层不再绘制圆形村庄标记或旗帜，也不再携带名称。
- 名称组合整体位于地点世界坐标转换后的屏幕位置上方，按 `SettlementIcon.get_name_anchor_radius()` × 相机缩放 + 10 屏幕像素定位。
- 建筑美术放大 1.5 倍只作用于 `SettlementIcon` 自身绘制几何（含地面阴影与悬浮描边轮廓），贴图/名称底板/家族徽章/交互提示等 UI 尺寸不变；描边线宽保持 5 像素。名称锚点半径同步 ×1.5，保证名称仍贴在放大后的建筑顶部上方。
- 建筑世界坐标、节点 `scale`、点击/悬浮判定半径与所有权逻辑均不变。
- 徽章读取 `SettlementData.family_id`；无家族隐藏徽章，只显示名称。
- 名称组合与徽章均为 `MOUSE_FILTER_IGNORE`。

### 12.2 悬浮信息简单/详细模式

- 默认：只显示部队名称。
- 按住左 Alt：增加“总人数”与按兵种/骑乘分组的构成（玩家角色单独统计）。
- 输入集中在 `world_map._input()`：只响应 `KEY_ALT` 且 `location != KEY_LOCATION_RIGHT`；忽略 echo，不标记事件已处理。
- 模式改变时立即重建当前悬浮面板并重新定位，不需要移动鼠标；松开左 Alt 立即恢复简单模式。
- 测试钩子：`set_alt_detail_active()`、`is_alt_detail_active()`。

### 12.3 战斗汇总按战斗侧分列

- `BattleSummaryContent` 为 `HBoxContainer`；每个 `side_index` 生成一列 `VBoxContainer`。
- 列头为“战斗侧 N”；同侧部队在列内纵向排列，伤亡实时刷新。
- 第三侧起自动增加列，面板宽度按列数扩展；战斗结束移除所有列并清空文本。
- 汇总面板一次只展示一场战斗：优先玩家 `current_battle`，否则取战斗 ID 最小的一场；切换目标时整列重建，禁止混用两场战斗的数据。
- 提供 `get_battle_summary_column_count()` 与 `get_battle_summary_side_indices()` 供自动化验证。

## 13. 世界扩建、地点层级与百科（阶段 8）

### 13.1 地图与区域

- 当前 `WorldContext.DEFAULT_WORLD_SIZE = Vector2(7780, 6615)`；阶段 8 时期的 5000×3000 仅作为旧存档尺寸保留兼容。
- 阶段 8 新增伯克纳尼亚与奥林两个王国区域，阶段 9 重新聚类全部地点；2026-11-27 大地图重建后，地点布局与势力范围以 `WorldMapDefinition` 为准（见第 20 节）。
- 新地图由 `map_background.gd` 按定义绘制不规则边界、灰色虚线道路、湖泊与山脉；旧存档尺寸不匹配时继续绘制旧矩形草地、河流与道路。
- 新地点与旧地点不重叠；所有地点 ID 唯一。

### 13.2 地点层级与所有权

| 类型 | 等级 | 绘制 | 是否可征召 |
|---|---|---|---|
| `VILLAGE` | 1 | 土墙 + 红屋顶 + 门洞 | 是 |
| `CASTLE` | 2 | 石墙 + 双塔 + 旗帜 | 否 |
| `TOWN` | 3 | 更大石墙 + 双屋顶 + 侧塔 | 否 |

- `SettlementIcon` 新增 `_draw_town()` 与 `TOWN_NAME_ANCHOR_RADIUS = 44`。
- 新地点通过 `owner_house_id` 归属家族；`family_id` 只决定视觉旗帜。
- 地点面板显示所有者家族/王国，并按请求者家族是否等于 `owner_house_id` 判断征召授权。

### 13.3 百科入口

- 顶栏 `百科` 按钮（`EncyclopediaButton`）打开屏幕空间百科面板。
- 打开/关闭遵循 `ui_panel` 暂停原因栈，不改变相机。
- 详细规则见 [Encyclopedia_System.md](Encyclopedia_System.md)。

### 13.4 悬浮政治信息

- 部队悬浮签名包含 `leader_noble_id` 与 `family_id`。
- 悬浮详细模式追加 `PartyHoverPolitics`：贵族名称、爵位、家族。
- 底部玩家信息追加“身份：家族 · 爵位”。

## 14. 地点区域化布局与部队旗帜放大（阶段 9）

### 14.1 地点布局

> **已过时（2026-11-27）：** 本节的 5000×3000 世界与 9 个地点坐标已被大地图重建取代。当前世界尺寸、61 个地点坐标、道路与地形以 `Data/WorldMap/world_map_definition.tres` 为准，详见第 20 节。下表仅保留作阶段 9 历史记录，不再代表当前实现。

阶段 9 只调整坐标与表现，不改变地点 ID、名称、类型、归属、家族、交互配置或村庄征召；当时世界尺寸为 5000×3000。

| 区域 | 地点 | 坐标 |
|---|---|---|
| 伯克纳尼亚王国（上部） | 墨西西（村庄） | (2500, 700) |
| | 伯克纳尼亚（城镇） | (2900, 750) |
| | 北境村（村庄） | (2250, 1000) |
| | 伯克纳（村庄） | (3200, 1000) |
| 中立缓冲（西侧中部） | 青禾村（玩家村庄） | (1600, 1500) |
| 奥林王国（下部） | 奥林德斯堡（城堡） | (2950, 1850) |
| | 奥林（村庄） | (3250, 2050) |
| | 巴里（村庄） | (2600, 2100) |
| | 灰石城堡（城堡） | (2900, 2350) |

阶段 9 当时的布局约束（已随大地图重建失效，仅作历史记录）：

- 同王国地点最大两两距离 ≤ 1100；两王国质心间距 600–1800，保留势力间隔。
- 巴里家族封地（巴里/灰石城堡）与墨西西家族封地（墨西西/北境村）各自跨度 ≤ 500，并靠近所属王国区域。
- 任意两个地点间距 ≥ 250，避免图标、名称标签与点击判定互相干扰。
- 全部地点距地图边界 ≥ 120，摄像机 0.5x–2x 下均可到达；点击判定仍使用 `SETTLEMENT_CLICK_RADIUS = 45` 世界像素，不随布局改变。

家族骑士、国王卫队与巡逻点同步移动到对应区域；AI 行为类型和巡逻规则不变。`map_background.gd` 的清空区与道路使用同一组坐标。

### 14.2 部队内部旗帜放大

- `PartyMarkerStyle.flag_max_size` 由 30 调整为 38；`marker_radius` 仍为 18，`border_width` 仍为 2。
- 家族旗帜贴图为 48×48 画布，有效像素约 30×36；38 使等比缩放后的有效旗帜接近内圆（半径 16），同时保持原画布纵横比并居中。
- 旗帜仍由 `map_flag_circle.gdshader` 圆形遮罩裁剪（当前实现见 11.7）；圆形底盘、边框、点击/悬浮区域、地图位置与移动动画均不变。
- 无旗帜纹理时的回退三角形仍限制在内圆内（半宽不超过 `inner_radius * 0.62`），不会因旗帜放大而越出圆形。

## 15. 行动悬浮、战斗摘要、自由镜头与攻击确认（阶段 10）

### 15.1 部队悬浮“行动：XXX”

- `PartyHoverPanel` 新增 `PartyHoverActivity` 行，每次悬浮时从 `PartyData` 运行时字段推导，UI 只读。
- 优先级与文本：
  - `battle_response_id` 有效 → `行动：正在前往战场`；
  - 领主 `RECRUITING` 或前往征召地点 → `行动：正在前往征召：<地点>`；
  - 攻击意图/追击焦点 → `行动：正在追击：<部队>`；
  - `FOLLOW_PARTY` 且目标敌对 → 追击，否则 `行动：正在跟随：<部队>`；
  - 移动中前往地点 → `行动：正在前往：<地点>`；
  - `PATROL` 移动/静止 → `行动：正在前往巡逻区域` / `行动：正在附近巡逻`；
  - 其余 → `行动：暂无行动`。
- 意图变化后再次悬浮立即刷新；Alt 仍展开兵种构成，展开/收起不修改 AI 或部队状态。
- 名称缺失时回退为通用文本，不报错。

### 15.2 AI 对 AI 战斗摘要仅悬浮显示

- 战斗摘要面板默认隐藏；鼠标悬浮对应 `BattleMarker` 时显示该战斗按 `side_index` 分列的部队与兵种汇总。
- 悬浮另一场战斗时切换摘要；离开标记或战斗结束立即清空/隐藏。
- 面板不拦截地图点击、拖动与快捷键；战斗标记仍负责参战部队图标隐藏与汇总入口。

### 15.3 WASD 自由镜头

- 相机模式分为 `FOLLOW_PLAYER` 与 `FREE_CAMERA`；WASD 或方向键平移时进入自由镜头。
- 平移速度按当前缩放换算为世界距离，并 clamp 到世界边界，避免移出地图。
- 新的玩家移动指令、点击跟随玩家或重新锁定玩家时切回 `FOLLOW_PLAYER`。
- 缩放与数字键 1/2/3 行为不变；UI 面板打开时 WASD 被屏蔽。
- 战斗场景相机不受影响；镜头模式为运行时状态，不进入存档（KI515）。

### 15.4 玩家主动攻击二次确认

- 玩家点击敌对部队“发起战斗”时只打开确认面板，文本包含目标部队名，不立即创建战斗。
- 取消关闭确认并返回原对话，不改变世界时间、暂停倍率、部队状态或战斗注册表。
- 确认时重新校验玩家/目标有效性、战斗占用、关系与距离；条件失效则显示原因并关闭确认。
- 加入友军既有战斗显示“加入战斗”，不弹主动攻击确认。
- 所有创建/加入仍走 `BattleManager` 统一入口，重复确认不会产生第二场战斗。
- **村民攻击保护（2026-12-05）**：村民队伍所属村庄的 `owner_house_id` 为玩家家族，或该家族与玩家家族同属一个王国时，部队面板**不生成**攻击按钮，也不显示不可攻击说明；判定由 `FactionManager.is_villager_party_protected_from_player()` 只读村庄政治归属完成，不依赖旗帜、颜色或友好显示。`begin_battle_with_party()` 与攻击确认层仍会二次校验，隐藏按钮之外无法绕过。玩家无家族/无王国时不套用该保护，其他村民队伍保持原有规则。

### 15.5 部队旗帜进一步放大

- `PartyMarkerStyle.flag_max_size` 38 → 44 → 52 → 60 → 48 → 52（2026-12-04 略微放大）；`marker_radius` 20、`border_width` 2、人数字号 18。当前值以 `Data/WorldMap/party_marker_style.tres` 为准。
- 仍按贴图画布等比缩放并居中，圆形遮罩裁剪四角；点击/悬浮判定、人数显示与移动动画不变。
- 旗帜遮罩改裁到黑色描边内缘（当前半径 18.25），黑色描边由 1.5 加粗到 2.5 且只向圆内扩展；描边外缘保持 20.75，标记最外侧轮廓、位置与点击区域不受影响。
- 视觉可读性与边框比例需非 headless 人工验收（KI516）。

## 16. 地点家族旗帜与停留部队旗帜条（阶段 13）

### 16.1 地点标记家族旗帜

- `SettlementNameTag` 的圆形徽章优先读取 `SettlementData.family_id` 对应的 `FamilyConfig`：存在家族时显示家族旗帜与主色。
- 地点没有家族归属时，继续使用原有建筑美术与名称，不生成空白徽章。
- 每帧检查 `tag.get_bound_family_id()` 与当前 `settlement.family_id`，归属变化后重建徽章，避免继续显示旧家族旗帜。
- 名称标签整体忽略鼠标；底板包裹“徽章 + 名称 + 可选特产图标”，尺寸随内容变化，左右留白统一为 `BACKGROUND_PADDING`，不改变地点点击/悬浮判定。特产图标直接排在名称右侧，徽章左侧不放占位节点；有图标时标签在 `set_screen_position()` 中右移 `(SPECIALTY_ICON_SIZE + BADGE_GAP) / 2`，使徽章、名称与图标保持原屏幕位置，底板左边缘贴合徽章。
- 圆形徽章使用 `CLIP_CHILDREN_AND_DRAW`：父节点自身的圆形底盘与边框必须绘制，同时把旗帜裁进圆内；使用 `CLIP_CHILDREN_ONLY` 会隐藏底盘，只剩图标与名称。

### 16.2 地点下方停留部队旗帜条

- `SettlementStationedBar` 位于地点名称层，按地点独立创建、独立显隐。
- 每支停留部队只绘制旗帜 PNG 本身，**不绘制圆形底盘、底色矩形或阵营色描边**；PNG 的 Alpha 透明区域保持透明。多个旗帜从左到右排列，单行超过 `MAX_ROW_WIDTH` 后自动换行并居中，排列间距仍为 `BANNER_GAP` / `ROW_GAP`。
- 停留判定只看**当前世界坐标**与建筑距离（`WorldMapManager.PARTY_SETTLEMENT_RADIUS`），不看移动目标；移动中、战斗中、无成员或不可用部队不算停留。`WorldMapManager.get_party_settlement_id()` 是与追踪失效共用的权威判定。
- 停留部队从大地图普通圆形标记中隐藏，旗帜条出现；离开范围、解散、转移、被摧毁或恢复可移动后，圆形标记恢复、旗帜条对应条目移除。
- 村民队伍与玩家/NPC 领主共用同一套停留判定与旗帜条，但“成功进入”以村民管理器的权威驻留阶段为准：`VillageCaravanManager._begin_stay()` 只有真实抵达目标建筑后才把 `caravan_phase` 置为 `TRADING`，`_tick_returning()` 只有真实返村后才置为 `AT_VILLAGE`。因此前往途中、抵达但尚未进入、遇敌离开时仍显示普通图标且不生成旗帜；只有以下两种情况才隐藏普通图标并在建筑下方显示驻留旗帜：① `TRADING` 且所在建筑等于 `caravan_target_settlement_id`；② `AT_VILLAGE` 且所在建筑等于 `party.village_id`。该判定同时要求未移动、未参战、成员非空。新世界初始位置直接位于所属村庄坐标，满足地点判定，因此开局即在村庄下方显示驻留旗帜。
- 驻留旗帜与 NPC 贵族旗帜使用同一 `SettlementStationedBar` 与同一条目结构，位置、尺寸、显隐规则一致；旗帜只用于识别，不接收鼠标事件，也不弹出部队信息面板（与 NPC 驻留旗帜一致）。
- **旗帜来源**：村民不使用独立货车图案或家族旗帜。全体村民队伍统一使用 `art/正式人物美术/村民相关美术/村民通用旗帜.png`；移动图标与驻留旗帜使用同一面通用旗帜。底座色与敌我外圈仍按所属村庄当前所有者家族/王国政治关系显示，但不改变旗帜。村庄视觉家族或政治归属变化时由 `EventBus.settlement_ownership_changed` 刷新该村村民队伍图标的底色、外圈与通用旗帜，驻留旗帜按条目签名在下一帧重建。
- 驻军旗帜条同时受玩家观测范围限制：以玩家 `world_position` 为圆心、`get_observation_radius()` 为半径，建筑在范围外时隐藏旗帜条，建筑图标与地点数据不受影响；DEBUG 全图视野开启时覆盖该限制。判定复用 `is_world_position_in_observation()`，不维护第二套半径，也不每帧重建旗帜节点。
- 多支部队按 `party_id` 稳定排序，保证旗帜顺序可复现；排序只作用于真正停留的少数部队，不对全部部队做全量排序；不同地点的旗帜条互不合并。
- 旗帜纹理：村民队伍固定取 `WorldMap.VILLAGER_BANNER_PATH`；其他部队优先取 `PartyData.banner_texture_path`，否则回退家族旗帜；缺失纹理时该条目不绘制内容，也不绘制底色或描边。
- 只读表现层：`WorldMap` 每帧根据 `PartyManager` 与 `BattleManager` 数据重建条目，不修改权威部队状态。
- **性能（2026-12-04）**：`WorldMapManager.get_party_settlement_id()` 使用以 `SettlementManager.get_revision()` 为失效条件的空间网格，只检查部队所在格与相邻格，避免每帧对全部部队 × 全部地点做距离遍历；地点坐标创建后不变，新增/删除/读档时版本号递增并惰性重建。地点名称底板的最小尺寸校正降为每 30 帧一次，特产图标路径在地点标签重建时缓存；`PartyIcon` 到达目标位置后不再每帧写 `position`，减少无意义的变换更新与 Y 排序。驻军旗帜与鼠标悬浮仍按原有语义工作。

### 16.3 旗帜非透明区域裁切（阶段 13 后续）

- 地点家族徽章、部队圆形标记、停留部队旗帜条、百科房屋徽章与战斗增援旗帜统一通过 `TextureRegionUtils.get_trimmed_texture()` 在运行时按 PNG 非透明像素边界裁切，不改动源美术。
- 旗帜缩放、圆形遮罩与布局尺寸基于裁切后的有效区域计算；`map_flag_circle.gdshader` 的 `uv_aspect` 按有效宽高比设置，保证圆形徽章不变形、不丢边缘像素。
- 裁切结果按资源路径缓存；同一贴图只在首次使用时计算一次。

### 16.4 城镇酒馆与独立出售界面（阶段 13 后续）

- 酒馆菜单嵌入原 `SettlementPanel` 的 `SettlementTavernHost`，切换时只改变 `SettlementInfoView` 与酒馆内容的可见性；窗口位置、尺寸与 `ui_panel` 暂停原因保持不变。
- 嵌入的 `TavernPanel` 只负责菜单与意图转发；点击“招募雇佣兵”发出 `mercenary_recruit_requested`，点击“出售俘虏”发出 `sell_requested`，都不在城镇面板内部展开子视图。
- `WorldMap` 收到雇佣兵请求后隐藏城镇面板，打开独立的 `MercenaryRecruitPanel`（列表 + 真实 `UnitVisual` 预览）；关闭后恢复城镇信息面板，不重新嵌入酒馆。
- `WorldMap` 收到请求后隐藏城镇面板，打开独立的 `PrisonerSalePanel`（`TavernPanel` 的独立窗口 + 遮罩，`open_sale()` 直接进入出售视图）。
- 独立界面复用同一套俘虏列表、价格和 `PrisonerTradeManager` 结算；关闭后恢复城镇信息面板并刷新金币/背包显示，世界保持暂停。
- 关闭地点、进入村庄或切换地点时调用两个面板的 `reset()` 清理出售预览与选中状态；`reset()` 不广播 `closed`，避免收尾阶段误切视图。

### 16.5 建筑信息面板驻扎部队 Panel 与 ALT 提示（2026-12-03）

- 地点名称上方每支驻扎部队使用独立 `PanelContainer`，统一 80×80、近似正方形；士兵角色贴图按 152×152 绘制，水平居中并净上移 34px（上移 60px、下移 30px 后再上移 4px），由 `StationedContent.clip_contents` 裁剪为 80×80 的中央部分，超出部分不绘制到边框外；旗帜/通用图标为 72×72 居中且不位移。人数固定在 Panel 右下角，字号 15、带深色描边，数字区域向右下贴边扩展以避免裁切。`HFlowContainer` 自动换行，不压缩任何 Panel；地点面板宽度 400，内容区可在一行排列 4 支（80 + 6 间距），第 5 支起自动换行。`EncounterPortrait.configure_preview()` 按士兵贴图尺寸同步缩放角色组合，保持宽高比例。
- **身份标识（2026-12-05）**：实际登记为该地点驻军的条目（`get_stationed_troop_entries()` 的 `kind = "garrison"`）在左上角显示 `UI_驻军标识.png`；真实 `PartyKind.VILLAGER` 的停留村民队伍（条目字段 `is_villager = true`）显示 `UI_村民标识.png`。普通停留部队两种标识都不显示。标识按 PNG 非透明区域裁切后等比放入 24×24 方框，位于左上角 3px 内边距处，与右下角人数互不重叠；不根据停留地点、停留状态或家族推断身份。
- **面板高度与滚动条（2026-12-05）**：地点信息视图（`SettlementInfoView`）禁止使用任何垂直/水平滚动条，不通过隐藏滚动条或禁用交互规避；内容直接占据面板内容区，`_layout_settlement_panel()` 按内容最小高度增高面板，只有视口本身放不下时才约束到屏幕内。酒馆等同一窗口内的其他内容视图保持原状。面板增高后允许与左下角世界日志区域重叠，但日志在 UI 根节点中位于面板之下，且面板打开期间日志不接收鼠标交互，因此不会遮挡面板内容或拦截面板操作。
- 城堡驻军使用城堡所属家族旗帜（优先 `owner_house_id` 对应家族，缺失时回退 `SettlementData.family_id`）；不再使用城堡建筑美术。旗帜资源缺失时使用项目现有通用家族旗帜，最后才回退通用部队图标。
- NPC 领主/玩家/其他个人部队使用真实 `PartyData.leader_unit_id` 对应 `UnitVisual` 肖像；找不到有效单位时回退家族旗帜。
- 普通悬浮显示名称、类型与当前人数；驻军额外显示所属城堡与家族。按住 ALT 立即切换为步兵/远程/骑兵人数，松开立即恢复普通提示，无需鼠标重新移入。
- 驻扎数据统一由 `WorldContext.get_stationed_troop_entries()` 提供（人数、领袖、家族、兵种构成），UI 不自行计数；列表签名包含兵种构成，数据变化后实时重建。
- 提示使用 `StationedTooltip` 独立浮层，鼠标离开 Panel 后隐藏；地点面板隐藏或列表重建时同步关闭，避免指向已释放节点。

## 17. 统一最终移动速度显示（阶段 13）

- `WorldMapManager.get_effective_movement_speed(party)` 是大地图最终速度的唯一读取入口，返回统一公式的最终结果。
- 玩家信息栏与所有部队（玩家/NPC）的悬浮面板都调用该入口，显示格式统一为 `移动速度：%.1f`。
- 显示与实际移动使用同一数据来源；部队停止、待命或战斗中仍显示当前最终速度，不显示 0 或隐藏该行。
- 悬浮内容为只读，不修改移动速度、装备或 AI 状态；速度相关配置变化后悬浮面板自动刷新。
- 新节点名：悬浮行 `PartyHoverSpeed`，供自动化测试读取。

## 18. 顶栏金币/移速、事件中心与建筑面板权限（阶段 13 后续）

### 18.1 顶栏布局

- 顶栏内容分为 `TopBarLeft`、`TopBarCenter`、`TopBarRight` 三个锚定区域。
- `DayNightClock` 固定在顶栏精确水平中心（36×36）；`WorldTimeLabel` 位于 `TopBarCenter` 内、右对齐并紧贴昼夜窗口左侧，左右区域新增内容不会推离中心。
- 左侧 `TopBarLeft` 在同一横行显示七项“图标 + 数值”：`PlayerHpLabel`（生命值）、`PlayerPrestigeLabel`（声望）、`MoneyLabel`（金币）、`PartySpeedLabel`（移速）、`FoodLabel`（面包）、`FodderLabel`（草料）、`PartySizeLabel`（部队人数）；右侧保留事件、部队、家族、王国、背包、百科、设置入口；暂停/1x/2x 独立位于世界时间下方并整体水平居中。
- 不再创建顶栏下方的 `PlayerInfoPanel` 或第二列；所有状态项直接属于 `TopBarLeft` 的 `HBoxContainer`，与顶栏同高。`PlayerHpLabel` 节点名保持不变，数据源仍是真实 `UnitData`。
- 每个条目由 `<标签名>Entry` 容器、`<标签名>Icon` 与 `<标签名>` 数值标签组成。视口宽度 ≥1700 时图标 40×40、字号 15；窄屏自动压缩为 30×30、字号 12，并同步缩小条目间距，保证 1280 宽度下仍为单行且不与居中时间或右侧入口重叠。
- 数值不再带“金币：/部队移速：/部队人数：/食物：/草料：”文字前缀，只显示数量；食物与草料依靠现有物品图标区分，格式为“100（3天）”，括号内为按当前库存与实际每日消耗计算的整数天数。
- 食物/草料天数只做展示换算：`daily <= 0` 显示“不受当前消耗限制”，`库存 <= 0` 显示“0天”，其余为 `floor(库存 / 每日消耗)` 天；消耗量仍取 `SupplyManager.get_status()`，UI 不另写经济公式。
- 顶栏功能入口与暂停/1x/2x 按钮统一为 64×34、字号 14；时间按钮组顶部同步上移 2px，保持原垂直中心。1280 宽度下右侧入口仍不与居中时间区域重叠。
- 视口宽度小于 1400 时，居中时间文本降到字号 11；时间与倍率文本保持完整。视口尺寸变化通过 `size_changed` 立即重排。

### 18.2 金币、移速与部队人数实时显示

- 金币每帧读取 `PlayerProfile.gold`；购买、征召、工资与税收变化后下一帧更新。
- 移速每帧调用 `WorldMapManager.get_effective_movement_speed(party)`，与其他悬浮/移动结算共用同一入口。
- 顶栏 `PartySizeLabel` 只显示当前可战斗人数（`UnitData.is_alive()`，即未死亡且生命值 > 0），与大地图部队标记人数共用 `UnitManager.get_combat_ready_member_count()`；伤员、永久死亡与俘虏不计入。悬浮提示仍分别列出 `可战斗人数`、`伤员` 与 `俘虏`。
- 生命值每帧读取 `WorldContext.get_player_unit()` 的真实 `UnitData`，显示 `生命 <current>/<max>`；被俘恢复与逃脱后同一帧刷新，不读取 UI 缓存或占位值。
- 声望每帧读取 `WorldContext.get_player_prestige()`（内部为 `PlayerProfile.prestige`）；家族税收/贡金或未来任何写入后下一帧立即更新，无需重开面板。
- 使用图标：`UI_金币.png`、`UI_移速.png`、`UI_人数.png`、`UI_声望.png`、`UI_玩家角色生命值.png`，路径集中在 `world_map.gd` 顶部常量；新图标与顶栏图标同为 40×40、等比缩放与最近邻采样。
- 动态数值变化提示：金币、食物、草料、部队人数、移速、视野、声望、生命值在数值实际变化时，仅对应标签变为绿色（增加）或红色（减少），0.5 秒后移除颜色覆盖恢复默认白色；连续变化覆盖同一定时器并立即按最新方向换色。实现按上一帧数值比较触发，不新增逐帧重复动画，也不针对购买等具体行为写特例。

### 18.3 悬浮提示与 ALT 明细

- 悬浮事件挂在每个 `<标签名>Entry` 容器上，图标与数值子节点忽略鼠标；移入图标或数值任意位置都显示同一提示，移出条目关闭。
- 普通悬浮金币提示即显示余额与 `预计每日收入：+…`、`预计每日支出：-…`、`预计净收支：±…`，数据来自 `WorldContext.get_daily_balance_preview()`；按住 ALT 追加分项明细。
- `get_daily_balance_preview()` 复用现有规则：玩家部队日薪、玩家封地的税收缓存与真实驻军工资，并按 `FamilyEconomyManager.preview_player_settlement_items()` 只展示玩家本人实际获得/承担的份额（例如 `玩家部队日薪：-28`、`埃克托尼亚的税收：+20`、`埃克托尼亚驻军待支付薪资：-5`），不直接展示封地税收总额。
- 明细逐项使用 `标签 + 带符号金额`；收入为正、支出为负，净额允许显示负号；无项目时只保留汇总行。
- 悬浮移速简述显示 `当前部队移速：%.1f`；玩家自身部队与顶栏的 ALT 明细来自 `WorldMapManager.get_movement_speed_breakdown(party)`，显示 `基础移速 +30`、`部队规模`、`部队中的骑兵`、`空闲的马`、`俘虏`（夜间追加 `夜间行军`）与 `最终部队移速`，最终值复用实际有效移速，不再显示内部大地图移动系数。
- 其他部队悬浮面板按住 ALT 只展开兵力构成，不再重复展示移速加成与计算过程；普通悬浮中的最终移速保留。
- 悬浮部队人数显示标题 `部队`，随后为 `可战斗人数`、`伤员`、`俘虏`；数据分别来自成员真实状态与 `PartyData.prisoner_unit_ids`，互不重复统计。
- 所有支持 ALT 的顶部信息提示在普通状态最下方左对齐显示“按住 ALT 查看详细信息”，字号小于正文且使用弱化颜色；ALT 状态隐藏，松开后无需移动鼠标立即恢复。
- ALT 松开立即恢复简述；鼠标移出关闭提示。ALT 处理集中在 `world_map._input()`，与地点悬浮 Alt 共用 `set_alt_detail_active()`。

### 18.4 主界面事件中心

- 顶栏 `EventCenterButton` 打开 `EventCenterOverlay`（`EventCenterPanel`）。
- `WorldContext.event_center` 是只读聚合层，事件来自现有系统状态：
  - 任务：当前无任务系统，保留 `QUEST` 入口并返回空；
  - 封地：玩家授权封地且采邑储备 > 0；
  - 补给：玩家部队面包/草料不足；
  - 伤兵：玩家部队存在伤兵；
  - 冒险者：村庄存在可招募候选人；
  - 赎回：`LordRansomManager` 中存在当前有效的家族赎回请求。
- 事件 ID 按“类型:来源 ID”确定性生成，重复打开不会创建重复事件；状态消失后事件自动从列表移除。
- 左侧按“已接取任务 / 待处理事项”分组，右侧显示与所选事件同源详情；面板不生成、不结算、不保存事件副本。

### 18.5 建筑信息面板打开时的 UI 权限

- 建筑信息面板（地点面板）打开时，仍可使用百科、部队、家族、背包、事件中心等普通功能入口。
- 这些入口使用 `_has_open_modal(true)` 判断，忽略地点面板自身的阻塞；其他覆盖层之间仍互相阻塞。
- 世界时间控制使用 `_has_open_modal(false)`：地点面板或任意覆盖层打开时，暂停/1x/2x 按钮与快捷键均不可用。
- 关闭百科/部队/背包/事件后，地点面板保持打开、世界保持暂停、时间按钮保持禁用；离开地点后按钮恢复可用。
- `TimeManager.push_pause/pop_pause` 按暂停原因计数，嵌套界面关闭不会提前恢复世界时间。

### 18.6 右侧纵向事件框与详情弹窗（阶段 13 后续）

- `EventFeed` 固定在大地图右侧（宽 280、上偏移 56），是待处理事件的唯一展示入口；根控件 `mouse_filter = STOP`，面板矩形内不再把鼠标事件传给背后地图。
- 底框高度按实际内容动态计算：只有一条事件时收缩到内容高度，事件增多时随之增长；达到 `MAX_HEIGHT = 360` 后固定高度，超出条目通过 `ScrollContainer` 滚动查看。最大高度还会按视口高度收缩（`BOTTOM_CLEARANCE = 120`），保证底框始终停在垂直居中的缩放指示条上方，二者不重叠。
- 百科/家族/部队/王国/背包/事件/设置信息面板打开期间，事件框调用 `set_suppressed(true)` 仅隐藏显示；面板关闭后按事件当前真实状态决定是否恢复，不删除、不重置、不暂停事件计时。
- 底框背景透明度为 0.30，地图明显透出；边框与事件文字保持清晰可读。
- 只展示 `EventCenter.get_actionable_events()`；当前可操作事件为家族赎回/赎买请求，后续类型可复用同一入口。
- 有事件时显示“待处理事件”、数量与条目摘要（`[赎回]` 或 `[赎买]` + 标题 / 领主 · 家族 · 赎金）；没有可操作事件时整体隐藏，不占地图空间。
- 事件框出现在顶栏下方，避开右侧顶栏按钮与地点面板；显示与滚动不暂停世界时间。
- 点击条目发出 `event_selected(event_id)`，由 `WorldMap` 打开 `EventDetailDialog`；事件框本身不结算规则。
- 不再创建独立的居中提醒面板：同一事件只在该事件框中显示一次，避免赎回/赎买事件重复提示。
- 详情弹窗显示标题、领主、家族、赎金与正文；出售赎回提供“取消/接受赎金”，关押期赎买提供“拒绝/接受赎金”。
- “取消”只关闭弹窗；“拒绝”调用 `LordRansomManager.reject_captive_ransom()` 结束当前事件。
- 弹窗打开时压入暂停原因并禁用时间控制；每帧重新读取事件中心，事件失效时立即关闭，事件框与详情同一帧刷新。
- 弹窗与事件框都只读取当前世界状态，不缓存创建时的事件副本。

### 18.7 右侧镜头缩放指示条（2026-12-04）

- `CameraZoomIndicator` 紧贴屏幕右缘（安全边距 12）、垂直方向居中，轨道高度 188；事件框最大高度已收缩到其上方，二者不重叠。`mouse_filter = IGNORE`，不拦截地图点击、悬浮或滚轮。
- 每帧读取 `Camera2D.zoom.x`，按 `WorldMap.CAMERA_ZOOM_MIN/MAX` 映射滑块：最大缩放在轨道顶部，最小缩放在底部；其他缩放入口改变相机时同步更新。
- 鼠标滚轮实际改变缩放时淡入并重置 0.8 秒等待；停止后 0.2 秒淡出，再次滚动立即恢复显示。到达上下限后继续滚动不触发显示。
- 淡出期间仍持续同步滑块位置，下次出现时直接显示正确状态。

### 18.7.1 信息面板 ESC 与鼠标穿透（2026-12-04）

- `WorldMap._unhandled_input()` 统一处理 ESC，优先级：设置二次确认 → 设置 → 事件详情 → 百科浏览历史 → 事件中心 → 家族 → 王国 → 部队 → 背包；一次按键只处理一层，不会同时关闭多个窗口。
- 百科 `handle_escape()`：存在浏览历史时只返回上一级；已在主视图时关闭整个面板。
- 没有面板可关闭且无其他模态覆盖层时，ESC 仍沿用原有“打开/关闭设置”行为；其他场景的 ESC 不受影响。
- 鼠标位于 `WorldMapUI` 内的可交互控件上时，`_unhandled_input()` 不处理地图点击/滚轮；部队悬浮面板、悬浮描边与战斗悬浮通过 `_is_pointer_over_ui()` 同步跳过轮询，避免 UI 背后仍按世界坐标响应。
- 判定使用 `Viewport.gui_get_hovered_control()` 与 `_ui_root.is_ancestor_of()`，只拦截大地图自身 UI；地图空白区域、建筑与部队点击/悬浮保持不变。

### 18.7 家族入口与家族面板

- 顶栏 `FamilyButton` 打开 `FamilyOverlay`（`FamilyPanel`），与事件中心一样是屏幕空间覆盖层。
- 打开时压入 `GameManager.PAUSE_REASON_UI_PANEL` 并禁用时间控制；关闭或点击封地后弹出同一暂停原因，恢复原时间倍率，不修改时间逻辑。
- 面板标题显示玩家家族名；没有家族时显示“暂无家族”与空状态。
- 部队页（默认）：每次刷新从 `HouseManager.get_house_nobles()` 读取家族全部贵族（含玩家本人，玩家不因 `is_player_lord` 被过滤）；状态按实时单位与部队数据推导为正常/被俘/战斗中/已阵亡；被俘或无部队时显示“暂无部队”，不展示过期部队信息。玩家条目姓名走 `WorldContext.get_player_name()`，肖像走真实 `PartyData.leader_unit_id` / `get_player_unit()`，人数与步兵/远程/骑兵构成读取真实成员与 `UnitConfig.unit_class`，不按姓名或 UI 缓存生成。
- 封地页：按村庄/城镇/城堡分组，数据来自 `SettlementData.owner_house_id == 玩家家族`；不包含其他家族或盟友的封地，所有权变更后下一帧刷新。
- 点击封地条目调用 `focus_settlement_on_map()`：进入自由镜头并对准该地点，同时关闭面板；不修改地点数据。
- 面板只读实时实体状态，不在 UI 内缓存成员或封地列表；详细字段来源见 [Political_Hierarchy_System.md](Political_Hierarchy_System.md)。

## 19. 玩家被俘状态与镜头（2026-11-25）

### 19.1 左侧被俘面板

- 节点：`CaptiveStatusPanel`（PanelContainer），包含 `CaptiveTitleLabel`、`CaptiveCaptorLabel`、`CaptiveHpLabel` 与提示文本。
- 可见性只读取 `WorldContext.captivity_manager.is_player_captive()`；普通状态隐藏，不占地图空间。
- 押送部队名称来自 `captivity_manager.get_captor_party_id()` → `PartyManager.get_party()`；HP 来自真实玩家 `UnitData`。
- 面板不是模态窗口，不压入暂停原因；被俘期间暂停/1x/2x 仍可切换。

### 19.2 镜头与地图表现

- 被俘期间 `_update_camera()` 强制跟随押送部队，忽略自由镜头；逃脱后 `is_player_captive()` 为 false，镜头自动回到玩家部队。
- 玩家部队战斗图标在被俘期间隐藏；押送部队正常显示。
- 玩家部队处于 `DISABLED`，但 `open_party_panel()` 允许在被俘时查看，面板只读，不能重新获得控制权。
- `_update_player_info()` 在玩家状态栏显示“被俘中”。

### 19.3 输入与 UI 权限

- 被俘时玩家不能在大地图下达移动/攻击指令；`_has_open_modal()` 不因被俘面板而阻塞普通入口。
- 部队/家族/背包/百科/事件中心等普通入口保持可用；时间按钮只在真正的模态面板打开时禁用。
- 所有显示只读取 `CaptivityManager` 与实体数据，不在 UI 内结算恢复或逃脱。

## 20. 大地图重建与地形寻路（2026-11-27）

### 20.1 唯一数据源

| 内容 | 位置 |
|---|---|
| 参考图尺寸与缩放 | `Data/WorldMap/world_map_definition.tres`：`reference_size = (1556, 1323)`、`reference_scale = 5.0` |
| 世界尺寸 | `WorldMapDefinition.get_world_size()` = 7780×6615；`WorldContext.DEFAULT_WORLD_SIZE` 与之一致 |
| 地点（61 个） | `settlements`：`key`、中文名、类型、参考像素坐标、视觉家族 |
| 道路（36 条） | `roads`：只保存显式端点对；不自动补边。每条剩余道路均为村庄—城堡/城镇连接，同时作为村庄附属关系的唯一静态来源 |
| 不规则边界（46 点） | `boundary_points` |
| 湖泊（11 点） | `lake_points` |
| 山脉（5 座） | `mountains`：中心、长短半轴、旋转角 |
| 时间标定 | `calibration_reference_distance = 86.2`、`calibration_travel_hours = 5.8`（1x 下 2 世界秒/游戏小时、统一基础移速 30）；旧 `world_map_speed_scale = 0.08` 已停用 |

- 参考图像素坐标乘 `reference_scale` 得到世界坐标；`WorldMapDefinition` 只做换算，场景与运行时实体不保存参考图坐标。
- 世界坐标画布足够容纳全部地点与标签；不再使用阶段 9 的 5000×3000 坐标表。
- 61 个地点 = 36 村庄 + 8 城镇 + 17 城堡；地点 ID 由 `IdGenerator` 生成，存档持久化。

### 20.2 地区构成

- 地图按参考图分为西北、东北、中部、西南、东南与东南岛链等区域；六方势力分别为伯克纳王国、弗拉尼王国、洛里亚克王国、泰纳公国、瓦勒蒙联盟与瓦伊拉伯国。
- 地点视觉旗帜由 `WorldMapDefinition.settlements[].family` → `FamilyConfig` 决定；政治所有权只由 `SettlementData.owner_house_id` 决定，两者刻意分离（例如灰石堡垒旗帜为伯克纳家族，所有权属于巴里家族）。
- 重建不从地图位置推断封地、战争或外交关系；59 处所有权全部来自 `WorldInitializer._family_specs()` 的显式 Settlement ID → 家族 ID 配置，塞洛斯要塞、巴达洛斯要塞无主。

### 20.3 地形与不可通行

- `WorldTerrain` 用 40×40 世界像素的 `AStarGrid2D` 网格回答“是否可通行”和“两点折线路径”。
- 不可通行：绿线边界外、湖泊内、山脉椭圆内；湖泊/山脉额外 6 像素安全边距。
- 玩家与 NPC 共用 `WorldMapManager` + `WorldTerrain`，不存在只限制玩家的特判。
- 目标落在不可通行区域时收敛到最近可通行点；没有可行路线时原地停止并清除移动状态，不退化为穿山直线。
- 地图绘制 `map_background.gd` 只读定义：整块世界先铺蓝色海洋（`#5a8fae`），边界多边形填充草地绿（`#a8c483`）并绘制深绿海岸线；陆地网格纹理经多边形裁切，只出现在陆地内部；湖泊填充比海洋更深的蓝色（`#3c7396`）；道路为深灰虚线，山脉为灰色椭圆。道路绘制同样经 A* 绕行。
- 海洋即 `WorldTerrain` 的边界外区域，湖泊即湖泊多边形，两者仍由既有地形判定限制通行；地表配色不参与、也不改变通行规则。

### 20.4 道路与时间标定

- 道路只来自 `roads` 的 36 条显式连接；每条道路连接一个村庄与一个城堡/城镇，36 个村庄各有一条附属虚线。塞洛斯要塞与巴达洛斯要塞没有显式道路，允许没有附属村庄。
- 村庄附属关系由 `SettlementManager.apply_village_attachments()` 从同一份剩余道路推导，写入 `SettlementData.parent_settlement_id`；虚线绘制、附属关系与读档回填共用该数据，不存在只隐藏线条而保留错误底层关系的路径。0 个或多个候选端点的村庄保持未分配并由 `validate_village_attachments()` 报告，不擅自猜测。
- 最近地点对的世界距离约 415 像素；统一公式基础速度和修正决定实际速度，1x 下 1 游戏小时 = 2 世界秒。移动速度不随时间流速调整，夜间按 75% 计算。
- 道路当前不提供速度加成，只作为地图连接、村庄附属依据与视觉依据。

### 20.5 校验

`Tests/SystemTests/world_map_layout_test.gd` 自动验证：

- 世界尺寸 7780×6615、边界 ≥ 40 点、湖泊 ≥ 6 点、山脉 5 座、道路 36 条；
- 十组指定错误虚线全部不存在；每条剩余道路均为村庄—城堡/城镇连接，36 个村庄各有且只有一个附属地点，附属关系与虚线逐条一致；
- 61 个地点名称/坐标唯一，全部位于边界内且不在湖泊/山脉中，任意两点间距 ≥ 250 世界像素；
- 边界外、湖泊中心、每座山脉中心均不可通行；目标收敛到可通行点；
- 穿越山脉的路线会绕行且全程可通行，无障碍路线保持两点直线；
- 最近地点对行程按统一移速公式换算，`MAP_BASE_SPEED == 30`，夜间使用 25% 惩罚；
- 17 个正式家族、6 王国、50 名 NPC 贵族（默认贵族身份替代一名预设骑士，共 51 名贵族含玩家）、55 支部队（平民身份为 51 名 NPC、56 支部队）、59 处家族所有权；六方势力名称/民族/统治家族/附庸正确且初始无战争；
- 51 支家族部队初始位置全部可通行、避开建筑占用区、彼此保持最小间距且位于所属家族驻地附近；
- 地点引用到的家族旗帜资源存在，克里卡与伯克纳旗帜命名/引用正确。

### 20.6 旧存档兼容

- 读档以存档中的 `world_size` 为准；尺寸与当前定义不一致时不构建 `WorldTerrain`，`WorldMapManager` 回退为矩形 `world_bounds` clamp 与直线移动。
- `map_background.gd` 在尺寸不匹配时继续绘制旧矩形草地、河流与道路，避免旧地点坐标与新地形错位。
- 不重写旧存档的地点坐标、所有权或 `world_size`；迁移只在新开游戏时使用新定义。
- 同尺寸旧存档缺少 `parent_settlement_id` 时，读档后按当前 `roads` 幂等回填；尺寸不一致的旧地图不套用新地图附属关系。

## 21. 玩家阵营视觉反馈（2026-11-27）

### 21.1 部队持续阵营外环

- `PartyIcon` 通过 `set_player_relation(FactionManager.PlayerRelation)` 接收关系；不在图标内判断政治数据。
- 玩家本人部队：沿用原有蓝色外环（`PartyMarkerStyle.player_ring_color`），即使玩家加入王国也不被绿色覆盖。
- 同阵营：`allied_ring_color` 绿色；敌对：`hostile_ring_color` 红色；中立：不绘制阵营外环。
- 外环与原有蓝色外环共用同一绘制路径：半径 `marker_radius + 3`、线宽 2.5、`draw_arc` 正圆。不改变标记半径、旗帜缩放、人数位置、黑色基础描边、悬浮白色描边或点击/悬浮判定。
- 外环位于圆形主体外缘，不遮挡旗帜；悬浮只叠加原有白色描边，不删除阵营外环。

### 21.2 建筑名称底板颜色

- `SettlementNameTag.set_player_relation()` 只替换 `SettlementNameBackground` 的 `StyleBoxFlat.bg_color`。
- 中立：原 `BACKGROUND_COLOR`（黑色半透明）；同阵营：`ALLIED_BACKGROUND_COLOR` 绿色半透明；敌对：`HOSTILE_BACKGROUND_COLOR` 红色半透明。
- 透明度、圆角、边框、底板尺寸、徽章、名称字体/位置/布局与建筑美术均不变。
- 地点政治归属仍以 `SettlementData.owner_house_id` 判定，视觉旗帜 `family_id` 不参与阵营关系。

### 21.3 刷新机制

- `WorldMap` 在创建图标/名称标签时各读取一次关系。
- 订阅 `EventBus.faction_relations_changed` 后刷新全部部队与建筑，不每帧计算完整政治关系。
- 事件来源：玩家主动宣战、`KingdomManager.declare_war()/end_war()`、家族加入/离开王国。
- `_refresh_faction_visuals()` 是唯一的批量刷新入口；新增关系变化来源时应广播同一事件，而不是让 UI 自行推导。

### 21.4 测试

`Tests/SystemTests/player_faction_relation_ui_test.tscn` 覆盖：

- 初始玩家自有建筑绿色、中立建筑黑色、玩家蓝色外环、中立部队无外环；
- 玩家无王国时攻击王国 A 家族 → 家族及王国成员全部敌对、建筑红色、其他王国中立；
- 攻击独立家族 → 仅该家族敌对，不产生王国宣战；
- 玩家加入王国 → 同王国部队/建筑绿色，玩家蓝色外环保持；
- 王国战争 → 敌国成员部队红色；
- 主动攻击入口触发宣战与王国战争；
- 个人宣战记录随 `SaveData` JSON 往返恢复。

## 22. 玩家观测范围与 DEBUG 面板（2026-12-03）

### 22.1 观测范围可见性

- 玩家部队周围为**圆形**观测区域，半径由 `Data/WorldMap/world_map_definition.tres` 的 `observation_radius` 统一配置，当前为 `600.0` 世界像素（原 `300.0` 的 2 倍）；资源缺失/非法时回退到 `world_map.gd` 的 `PARTY_OBSERVATION_RADIUS_FALLBACK`（同为 `600.0`）。该半径决定部队图标可见性，并为视野 UI 与圆形边界提供同一最终数值；不写入存档。
- 视野数值的唯一入口为 `WorldMap.get_player_vision_breakdown()`：`基础视野 = observation_radius`，`斥候加成 = get_scout_vision_bonus()`（当前无斥候系统，返回 `0`，保留扩展点），`总计 = 基础 + 加成`。地图可见性、圆形边界与左上角视野 Tooltip 全部读取 `get_observation_radius()`（即总计），不维护第二套数值。
- 判定只使用 `PartyData.world_position` 的世界坐标距离：`distance² <= radius²` 可见；不受摄像机位置、缩放或窗口分辨率影响。
- 玩家部队始终显示；NPC 超出范围时隐藏图标。隐藏只改变表现节点，不停止移动、AI、交易、交战或世界模拟，也不从 `PartyManager` 删除部队。
- 既有规则优先：参战部队、停留建筑部队、被俘玩家部队仍按原逻辑隐藏；观测范围在此基础上叠加。建筑下方的停留/驻军旗帜条同样按该圆形范围显隐，但建筑图标本身独立显示；DEBUG 全图视野对旗帜条同样生效。
- 每帧由 `_update_party_visibility()` 维护 `_party_vision_alpha`，仅在目标状态变化时改变透明度，不重复创建动画。
- 淡入/淡出时长 `PARTY_VISIBILITY_FADE_SECONDS = 0.28` 秒，作用于 `PartyIcon.modulate`，覆盖圆形底盘、旗帜与人数等全部子节点。
- 淡入途中离开范围会从当前透明度反向淡出；淡出途中重新进入会反向淡入，不会闪烁或重建节点。
- 部队被移除、进入建筑或参战时立即清理透明度与可见性，不留下残影。
- 表现动画使用 UI 表现时间（`_process` 的真实帧 `delta`），世界暂停时不会因世界 tick 停止而中断既有 UI 动画规则。

### 22.2 右侧 DEBUG 面板

- 组件：`Scripts/UI/WorldMap/world_map_debug_panel.gd`，由 `WorldMap._build_debug_panel()` 装配到 `_ui_root` 右侧底部。
- 默认折叠，只保留 `DEBUG` 入口按钮；展开后显示「全图视野」与「允许 Ctrl + 左键瞬移」两个勾选框。面板不登记为覆盖层，不暂停世界。
- 状态只存在于当前运行期间（`_debug_full_vision`、`_debug_teleport_enabled`），不进入存档。
- 「全图视野」：开启时 `_is_party_in_observation()` 对所有 NPC 返回 true；关闭后立即恢复半径判断。不修改玩家实际观测半径或任何世界数据。
- 「允许 Ctrl + 左键瞬移」：仅在勾选且按住 Ctrl 时生效；`_unhandled_input` 在普通地图点击之前拦截，UI 控件消费的点击不会落到地图。
- 瞬移使用 `get_global_mouse_position()` 得到的世界坐标，复用 `WorldMapManager.is_passable_position()` 与地图边界判定；非法目标拒绝且不改变位置。
- 瞬移直接写玩家 `world_position` 并停止移动/跟随，不经过寻路、移动耗时或普通接敌流程；不改变当前基础倍率与暂停原因，随后观测中心与淡入淡出按新位置重新计算。
- 测试：`Tests/SystemTests/world_map_observation_visibility_test.tscn` 覆盖圆形边界、淡入淡出反向切换、全图视野、面板折叠/勾选联动、非法与合法瞬移。

### 22.3 视野 UI 与圆形边界提示

- 左上角状态面板为两行四列：第一行金币/士兵/移速/视野，第二行食物/草料/声望/生命；使用 `GridContainer(columns=4)` 保证逐列对齐。
- 视野状态项图标使用 `UI_视野.png`；普通悬浮显示「视野范围：总计」，按住左 Alt 显示「基本视野 / 斥候加成 / 总计视野范围」，与地图实际判断共用同一 breakdown。
- 鼠标悬浮视野状态项时，`VisionRadiusIndicator` 在世界坐标中以玩家部队为圆心绘制白色圆形描边；半径取 `get_observation_radius()`，圆心每帧跟随玩家位置。移出后隐藏，不影响地图点击与其他交互。
- 描边线宽按相机缩放换算（屏幕约 1.5 像素，略细于原 2 像素），相机移动/缩放时保持清晰；DEBUG 全图视野只覆盖可见性判断，不改变圆形边界的真实半径。
- 大地图 UI 布局（2026-12-05）：世界时间/昼夜窗口保留在顶栏；暂停/1x/2x 移至世界时间正下方并整体水平居中；「已暂停」提示位于按钮下方；右上角保存/主菜单合并为「设置」，设置弹窗提供游戏设置、保存、保存并且退回主菜单、保存并且退出、不保存并且退出、返回游戏，支持 ESC 开关，游戏设置进入独立场景 `Scenes/Settings/game_settings.tscn`。其中「保存并且退回主菜单」复用 `GameManager.save_game()`，仅在写盘成功后调用 `GameManager.enter_main_menu()`；「返回游戏」只关闭设置弹窗并释放暂停，不保存、不重载场景。

### 22.4 视野外交互限制（2026-12-04）

- 观测范围不仅控制图标可见性，还在**输入/命中检测层**排除视野外目标：`_find_party_within()` 与 `_find_battle_at()` 均先调用 `_is_party_in_observation()` / `is_world_position_in_observation()`。视野外部队不悬浮、不显示信息面板、不可点击/选中，也不保留悬浮描边；视野外战斗不创建 `BattleMarker`、不响应悬浮/点击。
- 部队图标本身只有绘制节点，没有独立 `Control`/`Area2D` 点击区；鼠标命中统一由上述函数按世界坐标判定，因此不存在“图标已隐藏但旧点击区仍可命中”的残留。进入视野后自动恢复悬浮/点击；离开视野时立即关闭当前悬浮并清除描边。
- 战斗标记按 `battle_id` 独立创建/移除：离开视野的标记立即 `queue_free()`，进入视野重新创建；参战部队图标仍按全部战斗隐藏，视野判断只作用于标记与战斗信息面板。
- 世界模拟不受视野影响：`VillageCaravanManager`、`AIManager`、`BattleManager` 与移动逻辑继续处理视野外部队；隐藏只发生在表现层与鼠标交互层。
- DEBUG 全图视野开启时 `is_world_position_in_observation()` 返回 true，上述限制一并解除；关闭后恢复圆形范围判断。
