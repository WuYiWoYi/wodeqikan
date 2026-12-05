# 变更日志

**读取级别：** 历史记录，默认不读；只在追溯“何时改了什么”时按日期/阶段检索。

只记录重要变更、架构调整和接口变化。日常小改动由 Git 历史承担。当前实现状态以 [Development/Current_Status.md](Development/Current_Status.md) 为准；阶段内的详细实现与测试清单见 [Archive/Status_History.md](Archive/Status_History.md)。

---

## 2026-12-05 · 野外部队日薪实际扣款与部队 ALT 移速明细移除

### 变更

- **玩家部队日薪**：`FamilyEconomyManager.settle_party_wages()` 在游戏日边界按 `PartyManager.get_total_wage()` 汇总后，从 `PlayerProfile.gold` 实际扣除；不再只显示不扣款。
- **NPC 贵族部队日薪**：有独立贵族领袖的 NPC 部队从各自 `PartyData.gold` 扣除；强盗、村民、商队、驻军等无贵族薪资主体的部队不进入该结算。
- **封地税收隔离**：城镇/城堡驻军工资仍由 `FamilyEconomyManager.settle_day()` 在封地税收中先税后薪支付；野外部队日薪不读取或抵扣封地税收、家族金库。
- **日结算幂等**：`last_party_wage_settled_day` 随 `diplomacy` 容器持久化；同一游戏日暂停、加速和重复调用只扣一次；旧存档缺失该字段时沿用税收结算日，避免追溯扣款。资金不足时最多扣到 0，不新增破产/解散/负债规则。
- **每日收支预览**：`WorldContext.get_daily_balance_preview()` 重新计入玩家部队日薪（`玩家部队日薪：-N`）。
- **部队 ALT 详情**：其他部队悬浮按住 ALT 不再输出整段移速加成与计算过程（基础移速、规模、骑兵、空闲马、俘虏、夜间、最终移速明细）；普通悬浮的最终移速保留。玩家自身部队与顶栏 ALT 移速明细不变。

### 验证

- 新增 `party_wage_settlement_test`（玩家扣款、NPC 贵族分别扣款、封地税收隔离、同日幂等、存档恢复结算日）。
- 更新 `party_intent_hover_test`（其他部队 ALT 无移速明细、普通悬浮保留最终移速）、`stage13_world_map_ui_test`（NPC ALT 不再显示移速构成）、`fief_tax_wage_settlement_test`（预览测试夹具清零玩家部队工资）。
- 实际运行并通过：`party_wage_settlement_test`、`party_intent_hover_test`、`stage13_world_map_ui_test`、`fief_tax_wage_settlement_test`、`main_map_info_test`、`player_political_economy_test`、`party_economy_ui_test`、`world_map_speed_test`、`save_persistence_test`；`diplomacy_war_test` 仍在既有“存在可用于测试的接壤王国对”准备检查处失败，未进入本次相关断言。

---

## 2026-12-05 · 统一大地图实际移速、夜间惩罚、金币悬浮收支与马匹草料拆分

### 变更

- **统一移速**：`WorldMapManager.get_effective_movement_speed()` 改为所有部队共用的唯一公式 `V0 = 30 - S + C + H - P`；`S = max(0, 存活成员数 - 30) × 0.1`、`C = 骑兵数 × 0.2`、`H = min(背包马匹数, 未骑马步兵数) × 0.1`、`P = 俘虏数 × 0.1`。白天四舍五入一位小数，夜间（19:00–24:00、00:00–05:00）整体 ×0.75，最终不低于 1.0。
- **旧字段退役**：`PartyData.movement_speed` 只保留为存档兼容字段，不再参与实际移动；旧的 0.08 内部换算不再向玩家展示。
- **ALT 明细**：顶部移速提示与所有部队悬浮面板的 ALT 详情都读取同一份 `get_movement_speed_breakdown()`，显示基础移速 +30、部队规模、骑兵、空闲的马、俘虏、夜间行军与实际最终移速；UI 不再自行重算。
- **夜间刷新**：每个 world tick 实时读取世界时间，19:00/05:00 切换后移动中的部队立即使用新速度，无需重设目标。
- **金币悬浮**：普通悬浮即显示金币余额、预计每日收入、预计每日支出与净收支；ALT 追加分项。预览只统计玩家本人实际承担的封地税收/驻军工资缺口；部队工资只统计不扣除，不再计入预计支出。
- **草料拆分**：`SupplyManager` 按“实际编入部队的马匹 2/日、背包独立马匹 1/日”结算，玩家、NPC 贵族、村民队伍、商队及其他部队共用；村民队伍仍不消耗人员面包。

### 验证

- 新增 `world_map_speed_test`（38 人/20 骑兵/5 俘虏/10 未骑马步兵/15 背包马：白天 33.7、夜间 25.3；18:59/19:00/04:59/05:00 边界；五类部队同公式；实际移动距离 = ALT 最终移速；夜间切换即时生效）。
- 更新 `supply_manager_test`（骑乘 2 + 背包 1；5+3=13 验收；NPC 7 天储备 14；村民仅草料）、`main_map_info_test`（金币悬浮四项、移速 ALT 无内部系数）、`stage13_world_map_ui_test`（NPC ALT 移速构成）、`fief_tax_wage_settlement_test`（预览收入/支出/净额）、`world_map_layout_test`、`family_appearance_test`、`world_map_input_test`、`player_pursuit_encounter_test`。

---

## 2026-12-05 · 城堡采邑占位隐藏、城镇/城堡户数自然增长与对话结束保持暂停

### 变更

- **城堡信息面板**：`SettlementFiefLabel` 对城镇/村庄/城堡统一隐藏；城堡不再显示“采邑储备：不适用”，百科地点详情也只对村庄显示采邑储备。村庄储备数据与征召按钮保持不变。
- **城镇/城堡户数自然增长**：`SettlementEconomyManager._apply_household_dynamics()` 在原有“繁荣度相对户数偏差 ±1/2/3/5”之外，同日叠加 `household_natural_growth`（默认 +1），并以 `natural_growth` 独立明细记录；村庄原有自然增长/低繁荣流失规则不变。仍由 `last_food_settled_day` 按日去重，暂停、倍率、AI 更新与读档不会重复结算。
- **对话结束时间状态**：`WorldMap` 关闭部队对话、底部 NPC 遭遇对话、旧遭遇面板及异常取消时，释放本次覆盖层暂停后把基础倍率落到 `SPEED_PAUSED`，不再自动恢复对话前的 1x/2x；玩家下一次主动点击由既有地图交互规则处理（移动/跟随切 1x、双击切 2x、地点面板保持暂停）。其他 UI 面板的暂停/恢复行为不变。

### 验证

- 更新 `settlement_household_dynamics_test`（城镇/城堡实际 +1、自然增长明细、同游戏日幂等、暂停/倍率不重复、读档不补算、村庄规则回归）。
- 更新 `party_dialogue_test`、`world_map_input_test`、`player_encounter_test`、`player_pursuit_encounter_test` 的对话结束时间断言，并覆盖“下一步主动点击切 1x”。
- `main_map_info_test` 新增城堡/城镇/村庄均不显示采邑储备行与“不适用”的断言。
- 实际运行并通过：`settlement_household_dynamics_test`、`party_dialogue_test`、`world_map_input_test`、`player_encounter_test`、`player_pursuit_encounter_test`、`neutral_party_interaction_test`、`main_map_info_test`、`encyclopedia_ui_test`、`fief_adventurer_ui_test`、`encounter_dialogue_flow_test`。

---

## 2026-12-05 · 城镇驻军 50–100 与家族封地“税收→工资→成员/金库”结算

### 变更

- **城镇驻军初始化**：新游戏每座城镇通过既有 `GarrisonManager._ensure_garrison()` 一次性生成 50–100 名真实 `UnitData` 并写入 `SettlementData.garrison_unit_ids`；`garrison_initialized` 随存档持久化，读档/再次随机不再重置。旧存档已有城镇驻军保持原样；缺少驻军字段的旧档只在加载时按兼容流程补齐一次。城堡 15–25 人规则不变。
- **工资唯一入口**：删除 `GarrisonManager.update_daily()` 的独立扣款，`WorldSimulation` 不再单独调用；`GarrisonManager.get_garrison_wage()` 只提供逐名 `UnitData.wage` 的真实工资查询。
- **逐封地日结算**：`FamilyEconomyManager` 每个未毁封地每日只结算一次：税收 `tax_income_per_day` → 支付真实驻军工资 → 净收入按 `Round(R/(N+1))` 给每名有效经济成员一份、家族金库等额一份。税收不足时金库先支付 `min(余额, 差额)`，剩余由成员平均承担，成员最多扣到 0，缺口写世界日志。舍入差额只记录、不补发、不追扣。
- **玩家明细**：`WorldContext.get_daily_balance_preview()` 使用玩家实际份额；盈余显示“埃克托尼亚的税收 +20”，不足显示“埃克托尼亚驻军待支付薪资 -5”，与真实金币变化一致。
- **存档**：复用 `HouseData.last_tax_settled_day`、`FamilyEconomyManager.last_settled_day` 与 `DiplomacyManager` 的 `tax_last_settled_day` 恢复；不新增 Schema 字段，v20 存档兼容。

### 验证

- 新增 `fief_tax_wage_settlement_test`（测试 A–F：城镇驻军 50–100/存档/旧档补齐；B 盈余 120-20 四人各 +20 且金库 +20；C 缺额 20 四人各 -5；D 金库 12 后四人各 -2；E 同日幂等；F 存档恢复金币/金库/驻军工资且同日不重复结算）。
- 更新 `castle_garrison_system_test`（城镇 50–100 与统一日结算）、`player_political_economy_test`（玩家+金库等额分配）、`diplomacy_war_test`（家族税后净额）。
- 实际运行并通过：`--import`、`fief_tax_wage_settlement_test`、`castle_garrison_system_test`、`player_political_economy_test`、`main_map_info_test`、`family_panel_ui_test`、`save_persistence_test`。`diplomacy_war_test` 仍在既有“存在可用于测试的接壤王国对”准备检查处失败（与本次改动无关，未进入家族税收断言）。
- 需求正文写作 `P=Round(R/N)`，但验收示例 B（R=100、N=4、金库 +20）要求 `P=20`，与 `R/(N+1)` 一致；实现按验收示例执行。

---

## 2026-12-05 · 百科头像、村民初始驻留、城堡驻军市场与城镇要人商队

### 变更

- **百科头像**：未发现人物列表与详情不再替换为剪影，保留真实人物贴图并在展示层叠加不透明黑色 `modulate` 遮罩；玩家本人始终已发现，玩家详情读取玩家部队当前 `leader_unit_id` 的单位外观（回退 `player_unit_id`），无遮罩。不新增人物/贴图资源，不改变发现状态。
- **村民初始位置**：新游戏村民队伍直接生成在所属村庄坐标并处于待命阶段，开局即显示村庄下方驻留旗帜；旧存档保持原位置与阶段，不重新散布。
- **城堡驻军交易**：城堡信息面板新增“和城堡驻军进行交易”，复用 `MarketManager` / `MarketPanel` / `MarketData`；城堡沿用城镇零售范围并拥有独立持久库存，玩家可真实买卖，村民与商队出售的货物进入城堡库存，旧存档安全补建。
- **城镇要人商队**：新增 `TownCaravanManager` 与 `PartyKind.CARAVAN`；每名存活城镇商人/铁匠恰好一支“XXX的商队”，10–20 人、独立 `PartyData.gold`、村庄采购→城镇/城堡出售，优先非食物，食物/草料保留生存储备；按库存紧缺度使用商队专属收购价，强敌逃离，低频决策，存档幂等且旧档补建。家族商队仅预留类型/归属字段，不创建、不结算、不提供 UI。
- **市场结算**：修复 `net_gold` 负值被 `GoldUtils.normalize()` 压成 0 的问题，卖出多于买入时金币真实返还；玩家与村民价格口径不变。
- **归属与 AI**：`FactionManager` 将商队视为民用部队并按所属城镇当前 `owner_house_id` 动态解析关系；`AIManager` 跳过 `CARAVAN`，由专用管理器驱动。
- **大地图命中**：悬浮/描边跳过停留部队，避免村内村民遮挡同坐标玩家或建筑；设施进入按钮三类型均保留。

### 验证

- 新增 `town_caravan_castle_economy_test`，覆盖生成/命名/成员/资金/归属、自动规划与真实买卖、累计采购成本/销售收入/利润、食物储备、逃离、目标稳定、存档往返与旧档补建、城堡市场独立库存。
- 实际运行并通过：`town_caravan_castle_economy_test`、`encyclopedia_ui_test`、`villager_settlement_station_test`、`town_market_ui_test`、`village_caravan_economy_test`、`save_persistence_test`、`milestone1_test`、`milestone1_restart_test`（save/load）、`milestone1_flow_test`、`political_hierarchy_test`、`world_map_layout_test`、`character_discovery_test`、`party_intent_hover_test`、`world_map_milestone6_test`、`stage13_world_map_ui_test`、`settlement_interaction_test`、`faction_bandit_hostility_test`、`encounter_dialogue_flow_test`、`player_encounter_test`、`ai_encounter_flow_test`、`neutral_party_interaction_test`、`world_log_ui_test`、`world_map_observation_visibility_test`、`world_map_move_target_test`、`world_map_input_test`、`world_map_click_passability_test`、`main_map_info_test`、`party_panel_test`、`identity_startup_test`、`world_map_battle_marker_test`、`settlement_scene_flow_test`、`castle_garrison_system_test`。
- 未进行非 headless 视觉验收（商队图标、驻留旗帜、黑色遮罩观感需人工确认）。

---

## 2026-12-05 · 大地图按钮放大、驻留旗帜去底色描边与人数文本放大

### 变更

- **顶栏按钮**：`_make_top_bar_button()` 由 52×30 / 字号 13 调整为 64×34 / 字号 14，同时作用于暂停、1x、2x 与右上角事件/部队/家族/王国/背包/百科/设置入口；时间控制组顶部 54→52、高度 30→34，保持整组垂直中心 y=69 不变。
- **驻留旗帜**：`SettlementStationedBar` 移除 `BACK_COLOR` 底色矩形与按阵营主色绘制的 `BORDER_COLOR` 描边，只绘制旗帜 PNG 本身；`BANNER_SIZE`、`BANNER_GAP`、`ROW_GAP` 与 `FLAG_INSET` 不变，排列顺序/位置/间距保持原样。
- **PNG 透明通道**：运行时检查巴夫勒、村民通用、测试玩家三张 48×48 旗帜均为 RGBA，透明像素 Alpha=0（1224/2304），无色块填充；`.import` 为无损压缩、非预乘 Alpha，链路无需修改资源或导入设置。
- **人数文本**：定居点面板驻扎条目右下角 `StationedCount` 字号 13→15，文本区域向左上扩展（left -40、top -24），保持右下角锚定与完整显示。

### 验证

- 实际运行并通过：`main_map_info_test`（时间按钮/右上角 7 个入口尺寸、不重叠、不裁切、时间组垂直中心 69、1280 仍居中）、`villager_settlement_station_test`（人数文本字号与右下角锚定）。
- `stage13_world_map_ui_test` 新增的“旗帜横向间距/换行间距保持不变”通过；该测试仍失败于既有 HEAD 断言“圆形徽章绘制中心位于控件内”，与本次改动无关（见 Current_Status 已有记录）。

---

## 2026-12-05 · 大地图定居点面板去滚动条、日志交互锁定与资源/繁荣度显示

### 变更

- **地点信息面板**：移除 `SettlementInfoScroll`，`SettlementInfoView` 直接占据面板内容区；`_layout_settlement_panel()` 按内容最小高度增高面板，仅在视口放不下时约束到屏幕内。面板增高后允许与左下角日志重叠，但日志在 UI 根节点中位于面板之下。
- **日志交互**：地点面板打开期间调用 `WorldLogPanel.set_interaction_enabled(false)`，并在地图层跳过日志展开/收起判定；关闭面板后恢复。日志内容、折叠状态与正常显示逻辑不变。
- **左上角资源**：食物/草料标签去掉“食物：”“草料：”前缀，保留图标、库存与可维持天数。
- **繁荣度预览**：地点面板繁荣度改为 `当前值（±N）`，复用 `_format_signed_prosperity_delta()`；零变化固定显示 `（+0）`，户数预览不变。

### 验证

- 实际运行并通过：`settlement_stationed_layout_test`（无滚动条、面板增高、与日志重叠时面板在上且日志不拦截交互、关闭后恢复）、`world_log_ui_test`（面板打开期间点击不展开/不折叠、关闭后恢复）、`main_map_info_test`（食物/草料无前缀且数值同步）、`fief_adventurer_ui_test`（繁荣度预览与正/负/零格式）。

---

## 2026-12-05 · 文化选择配图迁移到选项按钮

### 变更

- **文化详情**：移除 `CultureDetailVisualFrame` / `CultureDetailVisualTexture` 及 `_refresh_detail_visual()` 显示逻辑，文化描述区改为占满详情面板宽度；文化名称、介绍与天赋列表不变。
- **文化选项按钮**：与身份按钮共用 `_make_option_button()` 图文混排，每个文化按钮左侧显示对应文化的 40×40 配图（`TextureRegionUtils.get_square_icon_texture()`）；无配图时使用透明占位，按钮高度与文字起点保持一致。
- **贴图映射**：`Data/Identity/identity_visual_config.tres` 补齐 `CULTURE_MONGKA` → `UI_蒙卡文化.png`；蒙卡文化仍 `enabled=false`，不新增文化选项。
- **文档与测试**：更新身份选择系统文档；`identity_selection_ui_test` 改为校验文化按钮配图逐像素一致、文化详情无放大配图，并校验四个文化映射。

### 验证

- 实际运行并通过 `Tests/SystemTests/identity_selection_ui_test.tscn`（配置/映射、文化按钮 40×40 配图、文化详情无放大配图、悬浮/点击/确认/三级退回、最终 ID 传递与进入 WorldMap）。
- 运行 `Tests/_debug/identity_select_probe.tscn` 并检查文化页与身份页截图：文化配图位于按钮左侧且与文字垂直居中，详情页无旧配图残留，身份页保持原样。
- `godot --headless --import` 无脚本解析错误。

---

## 2026-12-05 · 显示设置、地点面板 4 支部队布局与身份配图迁移

### 变更

- **显示设置**：新增 `Scripts/Config/display_settings.gd`，读写 `user://display_settings.cfg`（与存档分离）。游戏设置界面新增窗口模式（窗口化/全屏）与分辨率（1280×720、1366×768、1600×900、1920×1080、2560×1440）控件，选择后立即应用并保存；主菜单启动时恢复。窗口化使用 `window_set_mode(WINDOW_MODE_WINDOWED)` + `window_set_size()`，全屏使用独占全屏；无头环境或全屏无法应用所选分辨率时如实提示。
- **地点面板驻扎部队**：单格 88×88 → 80×80，士兵贴图 168×168 → 152×152、旗帜 80×80 → 72×72、身份标识 26×26 → 24×24；面板宽度 360 → 400，内容区一行可排列 4 支（间距 6），第 5 支起换行。信息内容改为纵向 `ScrollContainer`，低分辨率下限制面板高度并避开左下角世界日志。
- **身份选择**：移除身份详情右下角放大配图，描述区占满宽度；身份配图迁移到右侧选项按钮左侧，统一 40×40 方形槽位；缺失配图保留透明空槽位。`identity_visual_config.tres` 新增「丁达尼家族骑士」的既有贴图映射；未使用文化贴图或其他身份图片补位。

### 验证

- 实际运行并通过：`display_settings_test`（默认值、保存/读取、缺字段与非法值回退、无头 apply 失败）、`game_settings_ui_test`（两个控件、五种分辨率、1280×720 面板不越界）、`identity_selection_ui_test`（按钮配图对应/空槽位、身份详情无大图、原三级流程）、`settlement_stationed_layout_test`（1/3/4/5/6 支第一行 4 个、换行、不重叠、不越界、不遮挡世界日志）、`castle_garrison_system_test`、`villager_settlement_station_test`、`main_map_info_test`、`stage13_tavern_test`、`fief_adventurer_ui_test`。
- 真实窗口探针验证：1280×720 窗口化尺寸正确、全屏模式生效、可切回窗口化；Godot 4 独占全屏实际使用显示器原生分辨率（2560×1440），因此低分辨率选项在全屏下由界面如实提示。
- 既有失败（非本次引入）：`settlement_interaction_test` 的“城堡面板仍不提供进入入口”、`town_market_ui_test` 的“城镇不显示进入村庄入口”与当前分支已存在的地点入口行为不一致，未在本次改动。

---

## 2026-12-05 · 部队遭遇攻击权限与己方村民保护

### 变更

- **同家族/同王国领主**：`EncounterDialogueController._show_lord_greeting()` 在生成选项时直接跳过 `lord_demand_surrender`，不再生成禁用按钮，也不再显示“无法要求投降”等限制说明；移除 `same_kingdom_surrender_blocked` 文本与 `_surrender_block_reason()`。其他可执行选项保持不变。
- **己方村民保护**：`FactionManager.is_villager_party_protected_from_player()` 只读取村民所属村庄的 `owner_house_id`：村庄所有者是玩家家族，或与玩家家族同属一个王国时禁止主动攻击；不依赖旗帜、颜色、友好显示或村民阵营。
- **UI 与二次校验**：`WorldMap._open_party_dialogue()` 对受保护村民及同阵营目标不生成攻击按钮、不显示限制说明；`begin_battle_with_party()` 与攻击确认层仍二次校验，隐藏按钮之外无法攻击。加入友军既有战斗的“加入战斗”不受影响。

### 验证

- 实际运行并通过：`encounter_dialogue_flow_test`、`encounter_dialogue_ui_test`、`party_attack_confirmation_test`（新增自己家族村庄/同王国其他家族村庄/其他村民对照用例）、`party_dialogue_test`、`villager_settlement_station_test`。
- 既有失败（非本次引入）：`battle_occupancy_ui_test` 的“与墨西西骑士的对话正常打开”仍按普通部队面板断言，而当前路由会打开领主通用对话；与本次改动无关。

---

## 2026-12-05 · 文化字段、城镇要人、百科文化与半身像、左上角补给显示

### 变更

- **文化数据**：`CultureDefinition` 新增 `short_name` / `ui_texture_path` / `name_pool`；新增 `CultureCatalog` 只读目录与 `Data/Cultures/mongka.tres`（`enabled=false`，供数据与百科展示）。`HouseData` / `KingdomData` / `NobleData` / `SettlementData` / `VillageElderData` 新增持久化可选 `culture_id`；新世界按视觉家族、统治家族、玩家身份写入，旧档读档一次性补齐，地点文化不因领地易主重算，两个未定文化城堡保持空文化。
- **城镇要人**：新增 `SettlementNotableData`（商人/铁匠）与 `IdGenerator.NOTABLE`；`SettlementManager.ensure_town_notables()` 为每个城镇补齐商人与铁匠，姓名按城镇文化姓名池首次分配并持久化。`ensure_village_elders()` 同步为旧档头人按村庄文化补齐姓名；空文化地点不借用其他姓名池。
- **城镇场景**：商人使用持久化姓名并保留原有纯色外观，新增可交谈铁匠 NPC（使用稳定 ID 村民外观，无锻造结算）；奴隶贩子、市民与市场入口保持原逻辑。
- **百科**：新增“城镇要人”筛选与详情；人物/地点详情增加文化图标行；头人与铁匠使用真实村民外观（商人保持纯色外观）；人物肖像统一半身像，贵族展示层隐藏武器与马匹（不改装备/骑乘数据）。
- **大地图 UI**：左上角食物/草料改为“库存（可维持天数）”，零消耗显示“不受当前消耗限制”、零库存显示“0天”；动态数值变化时仅对应标签 0.5 秒绿/红提示后恢复；地点面板类型显示“多拉曼文化的城镇”等。身份选择的文化贴图改为 `UI_多拉曼文化.png` / `UI_布吉多文化.png` / `UI_洛里斯文化.png`；修正“泰纳伯公国”为“泰纳公国”。

### 验证

- 本次环境未找到可执行的 Godot 4.6.1，因此未运行 L1–L4 自动化测试；仅完成静态代码与资源引用检查。相关既有测试（`main_map_info_test`、`village_elder_test`、`village_scene_test`、`political_hierarchy_test`、`world_map_layout_test`）已同步更新断言，待有 Godot 环境时执行。

---

## 2026-12-05 · 城镇驻军显示、驻军粮食、地图单位移除与户数规则

### 变更

- **城镇驻军显示**：`WorldContext.get_stationed_troop_entries()` 将 CASTLE 与 TOWN 纳入同一驻扎条目分支，城镇显示“城镇驻军”与真实人数/兵种构成；沿用城堡的 96×96 Panel、80×80 旗帜与普通/ALT Tooltip，不新建驻军数据源，城堡路径不变。
- **驻军粮食**：`SettlementEconomyConfig.food_per_garrison_per_day` 默认值 2 → 1，`Data/Settlements/settlement_economy_config.tres` 同步；`SettlementEconomyManager` 新增 `compute_garrison_food_consumption()`，日报 `garrison_consumption` = 驻军人数 × 1，城堡/城镇同规则，其他粮食收支公式未改。
- **商队/强盗/劫匪暂离大地图**：`WorldInitializer.create_new_world()` 不再生成河畔商队与三支强盗，相关创建/路线函数保留为 `spawn_transient_map_parties()` 显式测试入口。`WorldContext.load_from_save_data()` 新增 `remove_retired_map_parties()`：旧存档加载后按 `PartyKind.BANDIT/MERCHANT` 或对应阵营识别并移除队伍、成员单位，清理其他部队的 `current_target_id` / `focus_party_id` / 跟随指令 / 移动状态；普通 NPC、村民队伍、玩家部队不受影响。若玩家正被被移除部队关押，由 `CaptivityManager.validate_after_load()` 自动释放并恢复玩家部队。新世界正式部队数 91 → 87。
- **城镇/城堡户数**：`SettlementEconomyManager._apply_household_dynamics()` 对 TOWN/CASTLE 改用 `compute_prosperity_household_change()`：按 `|繁荣度−户数|/户数` 的 `(0,20%]/(20%,50%]/(50%,100%]/>100%` 区间每日 ±1/±2/±3/±5，相等为 0；边界用交叉相乘，繁荣度 0 视为 -100%，户数 0 不做除法，户数最低 0。村庄保留自然增长/高繁荣/低繁荣规则；缺粮损失仍独立叠加。仍由 `last_food_settled_day` 去重，暂停/倍率/读档不重复。
- **UI**：地点面板户数悬浮新增“繁荣度变化”行（`prosperity_dynamic`），村庄继续显示“自然增长”。

### 验证

- 实际运行并通过：`settlement_household_dynamics_test`（新增，城镇/城堡边界表、村庄规则、每日一次、暂停/倍率/读档）、`castle_garrison_system_test`（城镇驻扎条目/面板、驻军粮食 0/10/50/100/200、日报等于实际人数、城堡 UI 非回归）、`save_persistence_test`（商队/强盗读档移除与引用清理）、`milestone1_test`、`milestone1_restart_test`（save/load）、`world_map_layout_test`、`political_hierarchy_test`、`battle_cluster_test`、`encounter_dialogue_flow_test`、`encounter_dialogue_ui_test`、`world_map_input_test`。
- 既有失败（非本次引入）：`party_intent_hover_test` / `world_map_milestone6_test` 的悬浮断言受“视野外部队不参与命中检测”影响；`stage13_world_map_ui_test` 仍失败于徽章绘制中心 18 的旧断言；`party_architecture_test` 因既有的 `GUARD_PARTY_NAME` 常量缺失无法解析。

---

## 2026-12-04 · 大地图移动卡顿优化与初始繁荣度修正

### 变更

- **遭遇检测**：`EncounterManager.update_encounters()` 不再对每对部队重复查询战斗与敌对关系；每个 tick 先为全部部队预计算“是否参与遭遇 / 是否处于交战冷却 / 所属战斗”，两两循环内先做距离平方筛选，再查询敌对关系。91 支部队场景下该 tick 从约 40.7 ms 降至约 1.1 ms，遭遇规则、冷却与战斗加入逻辑不变。
- **视野筛选**：`VisionManager.get_visible_parties()` 在调用 `_is_valid_target()`（含存活成员与单位查询）前先按视野半径平方过滤，减少无效目标检查；可见目标集合与原先一致。
- **AI 决策缓存**：`AIManager` 在每次战术（1 秒）与战略（30 秒）决策开始时清空并复用只读缓存：兵力、家族/部队关系、敌对部队列表、地点附近部队、可达地点、部队→领主索引。`_settlement_defense_power()` 改用按部队缓存的敌对列表；`_has_family_defense_reserve()` 先做距离判断再查领主状态；`_select_support_battle()` 在无离屏战斗时提前返回。`VillageCaravanManager.update()` 同样按 tick 缓存兵力。缓存只读、周期内世界状态不变，不改变任何决策条件。
- **大地图表现层**：`WorldMap` 增加旗帜纹理路径缓存与停留旗帜条目缓存（按名称/旗帜/家族签名复用）；部队可见性只在透明度或可见状态实际变化时写入 `CanvasItem`；地点名称标签只在可见状态变化时写入，位置仍每帧跟随相机；同一帧同一坐标的部队/地点命中只扫描一次。世界模拟、移动、AI 与战斗频率均未改动。
- **初始繁荣度**：`WorldInitializer._initial_prosperity()` 对村庄/城堡改为“约 1 户 ≈ 1 点繁荣度”，仅用稳定 key 做 ±5% 地点差异（100 户约 100，300 户约 300）；城镇维持原初始化基准，本次不调整。仅新世界初始化调用，读档不调用，不覆盖现有存档；未修改增长/衰减、税收、粮食、采邑等运行公式。

### 验证

- Headless 探针（91 支部队、61 个地点、3600 帧，同一场景对比）：`world_tick` 平均 49.06 ms → 4.52 ms，p99 9.26 ms，最大 185.9 ms → 59.0 ms；遭遇检测 40.4–40.7 ms → 1.07–1.17 ms/tick；村民队伍 5.43–5.66 ms → 2.04–2.17 ms/tick；AI 部队 tick 均值 0.94–0.96 ms → 0.42–0.43 ms；AI 领主 tick 均值 0.44–0.45 ms → 0.15–0.16 ms；战略防御 86.5 ms → 19.4 ms/30 秒，进攻 23.0 ms → 16.4 ms，招募 19.3 ms → 7.2 ms；`_process` 平均 1480.7 us → 1180.3 us，p99 2086 us → 1609 us；停留旗帜条目约 399–404 us → 289–295 us/帧。地点名称标签仍每帧跟随相机，仅省去重复 `visible` 写入，未单独计入收益。
- 初始繁荣度实跑（新世界）：村庄/城堡繁荣度与户数最大相对偏差 5.0%，无 100–300 户地点落在 1000+；城镇沿用原值。旧存档不经过该函数，不受影响。
- 实际运行并通过：`ai_encounter_flow_test`、`ai_supply_purchase_test`、`village_caravan_economy_test`、`world_map_input_test`、`world_map_observation_visibility_test`、`save_persistence_test`、`world_map_move_target_test`、`world_map_layout_test`、`world_map_click_passability_test`、`world_map_battle_marker_test`、`player_pursuit_encounter_test`、`neutral_party_interaction_test`、`faction_bandit_hostility_test`、`encounter_dialogue_flow_test`、`encounter_dialogue_ui_test`、`party_economy_ui_test`、`fief_adventurer_system_test`、`village_flow_test`、`castle_garrison_system_test`。
- 既有失败（非本次引入）：`ai_lord_strategy_test` 的战争进攻断言受随机世界生成影响间歇失败，已用未修改的 HEAD `ai_manager.gd` 复现；`stage13_world_map_ui_test` 仍失败于徽章半径 18 旧断言（现有美术已改为 20）；`world_map_milestone6_test` 的“主动点击部队打开对话”为既有已知差异；`settlement_interaction_test`、`town_market_ui_test`、`villager_settlement_station_test`、`party_intent_hover_test` 的失败分别来自工作区已有的城堡/村庄入口、视野外命中过滤与鼠标位于 UI 时隐藏悬浮等未提交改动。
- Headless 探针只测脚本 CPU，无法测渲染 FPS/帧时间；本报告不提供 FPS 数据，实际画面流畅度仍需在窗口中复验。

---

## 2026-12-04 · 领主行军 AI、村民队伍重建、战死残部与视野外交互

### 变更

- **加权兵力与追击/逃跑**：`AIManager` 与 `VillageCaravanManager` 统一按兵种等级 1/2/3 = 1/2/4 计算只能战斗的存活成员；领主/逃兵仅在本方 `≥ 目标 + 8` 时追击，同一目标 12 游戏小时未接战则放弃；视野内任意敌军高于自身 8 点立即逃跑，逃跑优先于战略任务与补给。低补给时先停止追击再采购，恢复后可重新选择目标。
- **村民敌对识别与人数**：`FactionManager` 按村民所属村庄 `owner_house_id` 解析家族/王国战争关系，村民可识别敌对 NPC 领主但从不主动攻击/追击；仅从兵力高出自身 8 点的最强敌军逃跑。初始成员人数随机 5–10 并随真实成员列表持久化，不重复随机。
- **村民重建**：原队伍永久消失后随机等待 24–48 游戏小时，扣除所属村庄 4 户并重建一支 5–10 人队伍；每村最多一支，`SettlementData.villager_caravan_eliminated` / `villager_caravan_rebuild_at` 持久化，读档不重随机、不重复扣户。
- **初始繁荣度**：新世界以实际户数为基准初始化中等繁荣区间（城镇约 1125–1375，城堡/村庄约 1055–1265，含稳定 key 差异）；只影响新世界，不改读档、增长/消耗/税收/征召公式。（该口径已过时：城堡/村庄 1000+ 的初始值已在下方 2026-12-04“大地图移动卡顿优化与初始繁荣度修正”中改为与户数同量级。）
- **视野交互**：`_find_party_within()` / `_find_battle_at()` 在命中检测层排除视野外部队与战斗；视野外战斗不创建标记，离开视野立即移除并关闭悬浮；世界模拟不受影响，DEBUG 全图视野可解除限制。
- **领主战死残部**：`BattleManager` 在最终结算中识别永久死亡的领主单位，调用 `NobleManager.kill_noble()` 并清空 `party_id`；战败方原部队移除、伤兵走既有俘虏流程、不转逃兵；获胜方残部或双方领主都战死的两方残部，分别登记为独立逃兵记录，6–12 游戏小时后在原始位置附近生成，不合并。
- **逃兵系统**：新增 `FactionManager.DESERTER_FACTION_ID`、`PartyKind.DESERTER`、`PartyAIType.DESERTER`、`DeserterManager`、遭遇对话与标记颜色；逃兵不参与外交/家族/征召/领主补给，与强盗/劫匪/其他逃兵中立，使用同一 +8 追击/逃跑规则。
- **存粮明细**：地点面板分别显示“地点内部产出”、每个附属村庄（含真实 `+0`，按稳定 ID/名称匹配）与“市场采购”；移除“其他存粮来源”，不再遗漏未实际供粮的附属村庄。
- **存档**：Schema v18 → v19，新增顶层 `deserters` 与村庄 `villager_caravan_eliminated` / `villager_caravan_rebuild_at`；旧档缺省为空/未排期，不补造历史。

### 验证

- 静态检查：`git diff --check`；未找到 Godot 可执行文件，**本次未实际运行 L1–L4 测试**。
- 已同步更新 `save_persistence_test` 的 Schema 期望 18 → 19。
- 需后续在 Godot 中复跑：`ai_lord_strategy_test`（加权兵力阈值）、`save_persistence_test` / 新增逃兵往返测试、`world_map_input_test`（视野外命中）、`stage13_world_map_ui_test`（战斗标记与存粮面板）。

---

## 2026-12-04 · 大地图 HUD 交互优化：ESC、事件提示、缩放条、输入穿透与图标尺寸

### 变更

- **统一 ESC 退出**：`WorldMap._unhandled_input()` 统一处理 ESC，优先级为设置二次确认 → 设置 → 事件详情 → 百科浏览历史 → 事件中心 → 家族 → 王国 → 部队 → 背包；一次按键只关闭一层。百科 `handle_escape()` 在有浏览历史时只返回上一级，已在主视图才关闭面板；无面板可关闭时仍沿用原有设置弹窗开关行为。
- **事件提示抑制**：`EventFeed.set_suppressed()` 在百科/家族/部队/王国/背包/事件/设置面板打开期间只隐藏显示，不删除、重置或暂停事件；面板关闭后按事件当前真实状态决定是否恢复。事件框根控件改为 `MOUSE_FILTER_STOP`。
- **输入穿透**：新增 `WorldMap._is_pointer_over_ui()`，以 `Viewport.gui_get_hovered_control()` + `_ui_root.is_ancestor_of()` 判断鼠标是否位于大地图 UI；`_unhandled_input()` 的鼠标点击/滚轮、部队悬浮面板、悬浮描边与战斗悬浮轮询均跳过 UI 区域。键盘快捷键与地图空白区域交互不受影响。
- **缩放指示条**：`CameraZoomIndicator` 改为紧贴屏幕右缘（安全边距 12）、垂直居中，轨道高度 220 → 188；`mouse_filter = IGNORE`，不拦截任何地图输入。缩放范围仍为 0.35–1.75，滚轮与指示条共用同一上下限。
- **事件框布局**：`EventFeed` 上偏移 60 → 56、最大高度 430 → 360，底框保持在缩放条上方不重叠；底框背景透明度 0.30，单条事件时仍按内容收缩。
- **行为 Tips**：部队进入地点后的浮动提示字号 15 → 17，浮字区域与内边距同步放大，购买/售出/补给/招募等同类提示统一。
- **部队图标**：`PartyMarkerStyle` 半径 18 → 20、旗帜最大边长 48 → 52、人数偏移 24 → 28、人数字号 16 → 18（默认值与 `.tres` 同步）；点击/悬浮判定、坐标、阵营规则不变。
- **重复提示修复**：删除右侧居中的 `EventReminder` 独立提醒面板，赎回/赎买事件统一只由 `EventFeed` 展示；事件数据仍只来自 `EventCenter.get_actionable_events()`。

### 验证

- 静态检查：`git diff --check` 无空白错误；当前环境未找到 Godot 可执行文件，**本次未实际运行 L1–L4 测试**。
- 已同步更新测试期望：`encounter_dialogue_ui_test` 标记半径 18 → 20；`stage13_world_map_ui_test` 半径/旗帜/描边外缘期望同步调整。
- 既有历史记录：`world_map_input_test` 曾覆盖指示条淡入淡出与范围映射；`lord_ransom_test` 曾覆盖事件框高度与透明度。因环境缺少 Godot，本次无法复跑确认。
- 未进行人工实际游玩视觉验收（缩放条贴边观感、事件框避让、UI 输入穿透与放大后的图标布局需手动确认）。

---

## 2026-12-04 · 士兵坐骑装备入口恢复与村民移速下调

### 变更

- **坐骑 UI**：`UnitDetailPanel` 恢复士兵详情的背包马匹下拉框与“装备坐骑”按钮，与原有“卸下坐骑”并列。未骑乘时可选择背包中的具体马匹实例装备；已骑乘时不可再装备，可卸下并原样返还背包。装备/卸下仍分别由 `UnitManager.equip_mount_instance()` / `unequip_mount()` 结算，UI 不直接改数据；同一匹马始终只在背包或某名士兵之一。俘虏与雇佣兵禁用并保留原提示。
- **村民移速**：`SettlementEconomyConfig.caravan_move_speed` 由 630 下调 50% 至 315（有效移速 50.4 → 25.2 世界像素/游戏秒）。只影响 `PartyKind.VILLAGER`，新世界创建与读档同步均读取该配置，不修改其他部队类型。

### 验证

- `party_economy_ui_test`：UI 下拉框列出背包马匹、装备后士兵进入骑乘且背包 -1、卸下后恢复步行且背包复原、生命/攻击/工资不变；`party_panel_test`：坐骑分区与装备/卸下入口存在。
- `mounted_unit_test`：数据层装备/卸下、实例替换与存档读档保持骑乘。
- `villager_settlement_station_test`：村民生成、驻留与悬浮不受影响。
- `village_caravan_economy_test` 的“停留结束后只执行一次交易/增加存粮/触发 TIPS”仍失败，与 HEAD 既有记录一致，本次速度调整不改变该测试的抵达即定位流程。

---

## 2026-12-04 · 村民村庄驻留、初始野外生成与统一悬浮

### 变更

- **返村驻留**：`WorldMap._stationed_settlement_id()` 在原有“`TRADING` 且位于 `caravan_target_settlement_id`”之外，新增“`AT_VILLAGE` 且位于 `party.village_id`”分支。村民真实返村（`VillageCaravanManager._tick_returning()` 抵达后置 `AT_VILLAGE`）后隐藏普通图标，在所属村庄下方显示驻留旗帜；清晨 `_tick_at_village()` 按既有行程出发后旗帜移除、图标恢复。城镇/城堡的 `TRADING` 表现不变。
- **初始生成**：`VillageCaravanManager._create_caravan()` 不再把队伍放在 `village.world_position`。新增 `_initial_field_position()`，按 `SettlementEconomyConfig` 的 `caravan_spawn_min_radius` / `caravan_spawn_max_radius`（默认 120–320）、`caravan_spawn_settlement_clearance`（默认 100）、`caravan_spawn_min_spacing`（默认 70）在村庄外围野外确定性散布：要求可通行、在地图边界内、避开任意建筑占用区并与其他部队保持间距，失败时按环搜索兜底，最终回退到最近可通行点。初始 `caravan_phase` 仍为 `AT_VILLAGE` 以沿用当日装货/出发日程，但位置不在任何建筑判定半径内，因此显示普通大地图队伍图标。旧存档已有队伍不重新散布。
- **悬浮统一**：删除 `WorldMap._rebuild_party_hover()` 中的村民专属 `_append_caravan_hover()` 分支及 `_append_caravan_hover()` / `_caravan_phase_text()`。村民悬浮字段与普通 NPC 完全一致（名称、移动速度、统领贵族/家族、行动、兵力构成、俘虏、ALT 明细），不再显示所属村庄、目的地、阶段、预计返程、载货。`_find_party_within()` 不再跳过 `AT_VILLAGE` 村民，野地村民与 NPC 一样可悬浮/点击；驻留旗帜仍不接收鼠标、不弹面板。
- **配置**：`SettlementEconomyConfig` 新增上述四项初始散布参数并在 `.tres` 中显式配置；`sanitize()` 负责范围校正。

### 验证

- 扩展 `villager_settlement_station_test`：全部村民初始距村庄 ≥ 100、不在建筑判定半径内、不被判定驻留、显示普通图标；返村后村庄下方显示村庄所有者家族旗帜、图标隐藏、30 帧刷新持续、悬浮无面板；清晨出发后图标恢复、旗帜移除；村民悬浮字段结构与同构成普通 NPC 逐项一致，且不含村民专属字段；野地村民可被悬浮命中。
- 实际运行通过：`villager_settlement_station_test`、`world_map_input_test`、`world_map_observation_visibility_test`、`world_map_milestone6_test`、`stage13_world_map_ui_test`。
- `village_caravan_economy_test` 的“停留结束后只执行一次交易/增加存粮/触发 TIPS”失败：用旧生成位置复跑仍失败；`settlement_interaction_test` 的“城堡面板仍不提供进入入口”失败：恢复旧 `AT_VILLAGE` 跳过逻辑复跑仍失败。两项均为 HEAD 既有失败，与本次改动无关。
- 未进行人工实际游玩视觉验收；以上为 headless 运行时测试结果。

---

## 2026-12-04 · 村民进入地点显示与家族旗帜修复

### 变更

- **进入判定**：`WorldMap._stationed_settlement_id()` 对村民改为以 `VillageCaravanManager` 的权威驻留阶段为准：`caravan_phase == TRADING` 且所在建筑等于 `caravan_target_settlement_id`，同时满足未移动、未参战、成员非空。前往途中、抵达但尚未进入、遇敌离开时仍显示普通图标；成功进入后隐藏图标并在目标建筑下方显示驻留旗帜；离开后旗帜移除、图标恢复。不再使用“停在任意建筑附近即算进入”的宽松规则。
- **家族旗帜**：村民不再绘制货车图案。新增 `WorldMap._resolve_party_family_config()` / `_get_villager_family_config()`，按 `PartyData.village_id → SettlementData.family_id → FamilyConfig` 解析所属村庄当前家族；`_build_world_entities()` 与 `_build_stationed_banner_entry()` 共用该来源，使移动图标与驻留旗帜显示同一面家族旗帜。`PartyIcon` 删除村民货车绘制分支，新增 `set_family_appearance()`；`SettlementStationedBar` 删除 `is_villager` 条目与货车绘制。
- **家族变化**：`WorldMap` 订阅 `EventBus.settlement_ownership_changed`，村庄视觉家族变化后刷新该村村民队伍图标；驻留旗帜条目签名包含纹理路径与颜色，下一帧自动重建。
- **悬浮交互**：驻留旗帜只用于识别，不接收鼠标事件、不弹出队伍信息面板（`_find_stationed_banner_party()` 与 `get_party_id_at()` 保持移除状态）。
- **后续修订（同日）**：进入条件已扩展——返村后 `AT_VILLAGE` 且位于 `party.village_id` 也属于成功进入并显示驻留旗帜；村民悬浮专属字段已全部移除，见“村民村庄驻留、初始野外生成与统一悬浮”。

### 验证

- 扩展 `villager_settlement_station_test`：抵达未进入时图标可见且无旗帜；进入后图标隐藏、旗帜可见；移动图标与驻留旗帜均使用所属村庄家族旗帜；连续 30 帧刷新旗帜持续；悬浮不弹面板；离开后恢复；城堡流程一致；至少两支不同家族村庄的村民旗帜来源正确。
- 集成探针（真实 `update_party_movement` + `VillageCaravanManager.update` + 大地图 `_process`，36 支村民队伍）：34 支进入 `TRADING`，全部图标隐藏、目标建筑下方旗帜可见、图标与旗帜家族路径均等于所属村庄家族旗帜，失败 0；其余 2 支因遇敌逃离未进入。
- 实际运行通过：`villager_settlement_station_test`、`stage13_world_map_ui_test`、`world_map_observation_visibility_test`、`world_map_milestone6_test`。
- 未进行人工实际游玩验收；以上为 headless 运行时测试结果。

---

## 2026-12-04 · 村民驻留旗帜与悬浮交互修复

### 变更

- **停留判定统一**：`WorldMap._stationed_settlement_id()` 不再要求村民 `caravan_phase == TRADING` 且建筑等于 `caravan_target_settlement_id`；村民与 NPC 贵族一样，停在建筑半径内即隐藏普通图标并进入旗帜条。刚停下、交易前、交易中、交易后停留期间旗帜都持续显示，修复“图标已隐藏但旗帜未生成”。仅停在自家村庄（`settlement_id == party.village_id`）时仍显示普通货车图标。（该宽松判定与货车图案已在同日后续“村民进入地点显示与家族旗帜修复”中改为 `TRADING` + 目标建筑判定和所属村庄家族旗帜。）
- **悬浮交互**：移除 `WorldMap._find_stationed_banner_party()` 与 `_update_party_hover()` 中的旗帜命中分支，驻留旗帜只用于识别，与 NPC 旗帜一致，不再弹出部队信息面板；删除 `SettlementStationedBar.get_party_id_at()`。
- **测试**：扩展 `villager_settlement_station_test`，覆盖抵达目标后立即显示旗帜、连续 30 帧地图刷新后旗帜仍存在、悬浮建筑/旗帜不弹队伍面板；原有前往途中、进入、交易、离开断言保留。

### 验证

- 实际运行通过：`villager_settlement_station_test`、`stage13_world_map_ui_test`、`world_map_observation_visibility_test`。
- 未进行人工实际游玩验收；以上为 headless 运行时测试结果。

---

## 2026-12-04 · 村民进入地点表现与大地图摄像机性能

### 变更

- **村民进入地点**：`WorldMap._stationed_settlement_id()` 统一玩家/NPC 领主/村民的停留判定。村民抵达所属城镇/城堡并处于 `TRADING`、所在建筑等于 `caravan_target_settlement_id` 时，隐藏普通货车图标并在建筑下方显示停留旗帜；在自家村庄 `AT_VILLAGE` 休息时仍显示普通图标，不占用地点旗帜。进入/离开不删除或重建 `PartyData`，成员、货物、所属村庄与阶段保持。
- **村民旗帜**：`SettlementStationedBar` 条目新增 `is_villager`，用固定麦秆色 + 货车图形绘制，不读取家族旗帜；新增 `get_party_id_at()` / `get_entry_rect()` / `get_entry()`，鼠标悬浮旗帜时复用部队悬浮面板显示所属村庄、目的地与阶段。（其中的悬浮面板行为已在同日后续“村民驻留旗帜与悬浮交互修复”中移除。）
- **交易 TIPS**：村民图标因停留隐藏后，`villager_trade_completed` 的浮动文本改为在建筑世界坐标生成 `WorldFloatingText`；实际交易发生前不会提示。
- **交互让位**：村民在自家村庄休息时与建筑图标重叠，`_find_party_within()` 跳过该状态，避免村民图标阻挡村庄点击/悬浮。
- **性能**：`WorldMapManager.get_party_settlement_id()` 改为地点空间网格，按 `SettlementManager.get_revision()` 惰性重建（新增/删除/读档递增）；`_update_stationed_parties()` 只对实际停留部队排序；地点名称底板每 30 帧校正一次并缓存特产图标路径；`PartyIcon._process()` 到达目标后不再写 `position`，减少 Y 排序/变换更新。
- **文档**：同步更新 `World_Map_System.md` §3.2 / §16.2 与 `Current_Status.md`。

### 验证

- 新增 `Tests/SystemTests/villager_settlement_station_test.tscn`：覆盖前往途中、进入后图标隐藏/旗帜显示、队伍数据保留、交易时机与 TIPS 浮出、离开后恢复图标。
- 实际运行通过：`villager_settlement_station_test`、`world_map_observation_visibility_test`、`stage13_world_map_ui_test`、`world_map_input_test`、`world_map_layout_test`、`world_map_move_target_test`、`world_map_click_passability_test`、`world_map_battle_marker_test`、`world_map_milestone6_test`、`castle_garrison_system_test`、`save_persistence_test`、`party_manager_test`。
- 性能探针 `Tests/_debug/world_map_perf_probe.tscn`：Headless 200 部队 `_process` 5.10→1.78ms；实时渲染（D3D12，关闭垂直同步，40 帧预热后采样）200 部队帧均 5.46→2.73ms、P95 5.95→3.02ms；20/50 规模受现有世界影响实际为 91 支部队，帧均 4.85/4.87→2.42/2.37ms。
- 已知既有失败（与本次改动无关）：`village_caravan_economy_test` 所选村民队伍在 8:00 因遇敌未出发，手动置为 `TO_DESTINATION` 后 `caravan_last_depart_day` 仍为 -1，导致交易断言失败；`settlement_interaction_test` 的“城堡面板仍不提供进入入口”断言失败。`party_architecture_test` 运行超过 5 分钟未结束，未取得结果。

---

## 2026-12-04 · 村民队伍身份、地点停留交易与每日行程优化

### 变更

- **身份命名**：所有 UI、日志、悬浮与阵营显示将“村民商队”统一改为“村民队伍”；旧存档中的旧名称在读档时迁移。村民仍是普通村民外出运送/出售村庄货物，不是独立商业组织。
- **移动速度**：`SettlementEconomyConfig.caravan_move_speed` 由 700 降为 630（有效移速 56.0 → 50.4 世界像素/游戏秒，约 -10%）；只影响村民队伍，领主、强盗、商队与玩家速度不变。
- **地点停留**：新增 `caravan_arrive_seconds` / `caravan_trade_seconds` / `caravan_depart_seconds` / `caravan_traded_day` 并随存档保存。抵达目标后停止移动，先等待 `caravan_trade_delay_hours`（2 游戏小时）再实际交易；交易后至少停留 `caravan_post_trade_stay_hours`（1 游戏小时），正常交易日不早于 15:00 离开，短途按返程耗时倒推以接近 18:00 回村，长途允许晚归；不再在 19:00 未到达时强制放弃。
- **交易 TIPS**：新增 `EventBus.villager_trade_completed(party_id, settlement_id, settlement_name, food_delivered, sold_items)`；大地图复用 `PartyIcon.show_floating_text()` 展示实际交付/出售内容，没有实际交易时不弹出。停留期间村民圆形图标保留，便于查看阶段与 TIPS。
- **状态与异常**：`TRADING` 阶段区分“等待交易/交易完成等待返程”；遇敌逃离中断停留，威胁解除后仍在地点附近才继续，否则放弃交易返村；目标被毁或所属关系变化时放弃交易；读档按绝对世界时间恢复剩余停留，`caravan_traded_day` 防止同日重复交易。
- **UI 阶段文本**：悬浮显示在村中休息/准备出发、前往目的地、地点停留等待交易、交易完成等待返程、返回村庄与遇敌逃跑。

### 验证

- 更新 `village_caravan_economy_test`：修正小时换算（1 游戏小时 = 2 世界秒），新增抵达后不立即交易、最早 15:00 离开、交易触发一次 TIPS、交易后进入返程等断言。
- **本轮环境未找到 Godot 可执行文件，测试与 `--import` 均未实际运行**；仅完成静态诊断与调用链检查。

---

## 2026-12-04 · 村民队伍、存粮/繁荣度经济、进入战斗即宣战与卸下坐骑

### 新增

- **村民队伍**：新增 `VillageCaravanManager` 与 `PartyKind.VILLAGER` / `FACTION_VILLAGER`。每个未毁村庄恰好一支稳定商队，早晨从村庄市场实际库存按 30% 装货（载量 120），目的地固定为 `parent_settlement_id` 所属城镇/城堡；到达后粮食 1:1 转入地点存粮，城镇剩余商品通过 `MarketManager.execute_npc_trade()` 出售，城堡无市场则带回村庄出售；傍晚未到达时带货返回，遇敌对部队只逃离、不追击、不瞬移；被消灭时写 `PARTY_ELIMINATED` 日志。商队阶段/日/目的地/载货随 `PartyData` 存档，读档不重复装货或交付。该条中的“村民商队”称呼与 19:00 未到达硬截止已由上方“村民队伍身份、地点停留交易与每日行程优化”取代。
- **存粮与每日经济**：新增 `SettlementEconomyManager`，按日结算城镇/城堡存粮（容量 500）：农户产出 `户数 × 0.15`、村民队伍实际到达、城镇低于 100 时每日采购 125、驻军消耗 `人数 × 2`、繁荣度消耗 `繁荣度 × 0.1`、缺粮损失、盈余转繁荣度（`(库存−500)/50`，不保留超出部分）。户数自然 +1/天、高繁荣停止增长、低繁荣按比例流失；所有来源写入 `food_report` / `household_report` / `prosperity_report`，通过 `EventBus.settlement_economy_settled` 驱动地点面板与悬浮明细。村庄没有存粮。
- **繁荣度税收**：`TaxCalculator` 改为 `繁荣度 × 0.1`，户数不再直接决定税收；`FamilyEconomyManager` 分配规则不变。
- **进入战斗即宣战**：领主对话、遭遇面板与部队攻击确认三条入口均在 `BattleManager.start_battle()` 成功返回后调用 `FactionManager.declare_player_hostility_against_party()`；宣战是持久政治状态，中途退出/撤退/中止不回滚。保持幂等：同家族只扣一次关系 -10、只写一次宣战日志；玩家有王国时建立正式王国战争，无王国时记录个人宣战。
- **卸下坐骑**：`UnitDetailPanel` 恢复坐骑分区与“卸下坐骑”，调用 `UnitManager.unequip_mount()` 将同一 `MountInstanceData` 原样返还玩家背包；俘虏与雇佣兵按钮禁用，数据层仍二次拒绝。
- **UI**：地点面板新增存粮图标行（`MapUiKit.ICON_FOOD_PATH`）与 `存粮：20/500（+20）`；户数/繁荣度显示日变化；悬浮按来源列出农户产出、逐村商队、市场采购、驻军/繁荣度消耗、缺粮、盈余与繁荣度变化。商队圆内绘制货车而非家族旗帜，悬浮显示村庄/目的地/阶段/载货，点击区域不变。
- **Schema v18**：地点存粮/户数/繁荣度日变化明细、`last_food_settled_day`、缺粮计数/采购状态、商队字段。旧档城镇/城堡按满库存迁移、村庄为 0；`last_food_settled_day` 以读档当天为起点；读档为缺商队村庄补建，已有户数/繁荣度/库存/所有权保持不变。

### 变更

- `WorldSimulation` 每日 tick 顺序：移动/视野 → 封地/候选/补给/村庄库存 → 村民队伍 → 存粮与户数/繁荣度结算 → 外交/家族税收 → 驻军工资。商队先于经济结算，保证当日到达粮食进入当天明细。
- `WorldInitializer` 新世界在村庄/城镇/城堡与市场建立后调用 `ensure_caravans()`；旧档读档后也补建。`FiefRecruitmentManager` 的户数/繁荣度变化通过 `SettlementEconomyManager.record_*_change()` 追加到当日明细。
- 大地图位置面板的税收文案改为读取 `tax_income_per_day` 缓存；`FactionManager` 重复攻击幂等逻辑补齐。

### 验证

- 新增 `village_caravan_economy_test`；扩展 `diplomacy_incident_test`（埃克托次子攻击弗拉尼 NPC）；更新 `save_persistence_test`（v18）、`tax_calculator_test`、`fief_adventurer_system_test`、`fief_adventurer_ui_test`、`party_economy_ui_test`、`party_panel_test`、`milestone1_test`、`milestone1_restart_test`、`political_hierarchy_test`、`world_map_layout_test`。
- **本轮环境未找到 Godot 可执行文件，以上测试与 `--import` 均未实际运行**；静态检查已核对新增管理器装配、存档字段与调用接口，运行时编译/行为仍需下次启动编辑器验证。

---

## 2026-12-04 · 玩家主动攻击外交联动与重要事件提示

### 变更

- **攻击识别**：唯一入口仍是 `WorldMap.begin_battle_with_party()`；战斗成功创建后才调用 `FactionManager.declare_player_hostility_against_party()`，同一次攻击不会因伤害结算重复触发外交后果。
- **个人关系**：攻击有指挥贵族的部队时，经 `RelationshipManager` 将被攻击贵族与玩家的关系降低 10 点（`FactionManager.PLAYER_ATTACK_RELATION_PENALTY`）。
- **三种身份**：玩家已有王国且攻击他国成员 → `KingdomManager.declare_war()` 建立正式王国战争；独立家族玩家 → 目标王国整体敌对并由 `EventBus.player_war_declared(..., true)` 宣告向家族宣战；无家族玩家 → 同样记录王国敌对并广播向个人宣战，不创建虚假家族。攻击本王国 NPC 不产生王国战争；已交战不重复宣战。
- **统一关系**：`FactionManager.get_player_relation_for_house()` / `get_player_relation_for_kingdom()` 先检查玩家宣战记录，`get_party_relation()` 对玩家本人部队统一委托以玩家为中心的关系查询，AI/战斗自动识别无家族玩家被宣战后的敌对状态。
- **事件与日志**：`KingdomManager.declare_war()` 只在战争关系真正新增时广播 `EventBus.kingdom_war_declared`；`WorldLogManager` 新增 `PLAYER_WAR_DECLARED`、`PLAYER_SETTLEMENT_UNDER_ATTACK` 并统一消费宣战/领地受攻/领地易主事实。新事件类型只追加在枚举末尾，不改变旧存档整数映射。
- **屏幕提示**：新增 `ImportantEventBanner`（大地图 `UI` CanvasLayer 内，位于「已暂停」下方），订阅同一组 `EventBus` 事实，淡入 → 保持 3 秒 → 淡出；队列依次显示、相同事件 8 秒去重、不拦截鼠标、不修改时间倍率或暂停状态。领地受攻/失守的正式围城入口仍未实现，`DiplomacyManager.report_settlement_under_attack()` 为预留接入点。

### 验证

- 新增 `diplomacy_incident_test`；实际运行并通过：`diplomacy_incident_test`、`player_faction_relation_ui_test`、`political_hierarchy_test`、`world_log_manager_test`。
- `diplomacy_war_test` 在“存在可用于测试的接壤王国对”准备检查处失败，为 HEAD 既有失败，与本次无关。

---

## 2026-12-04 · 地点悬浮提示、采邑户数、补给日志与小场景返回

### 变更

- **地点人口/繁荣度图标**：大地图建筑信息面板的两个图标改为按 PNG 非透明区域缩放到 28×28，消除透明留白造成的视觉偏小；数值 Label 保持垂直居中，面板尺寸与其他内容不变。
- **独立悬浮提示**：人口与繁荣度不再在面板内展开说明文本，改用新增的 `SettlementStatTooltip`（结构与顶部金币/移速提示一致）。鼠标进入图标显示、离开隐藏，优先放在图标右侧并在屏幕边缘夹紧；地点面板关闭或切换视图时同步隐藏。
- **采邑征召户数**：`SettlementEconomyConfig` 新增 `fief_household_cost`（默认 2）。`FiefRecruitmentManager.recruit_group()` 在全部单位成功入队后与繁荣度一起扣减 `SettlementData.households`，最低为 0；失败/取消不扣，原有 `population` 与繁荣度规则保留。
- **食物不足日志**：`SupplyManager` 新增 `get_food_total()`，食物可用量统一按 `FOOD_ITEM_IDS` 合计，结算按同一列表顺序扣除；`get_status()` 新增 `is_food_empty` / `is_fodder_empty`；`party_supply_changed` 的布尔参数改为“耗尽”状态且只在耗尽状态变化时广播。`WorldLogManager` 仅在真正耗尽时写“没有东西吃了”/“缺少草料了”，剩余天数 ≤ 3 但仍有库存时不再误报。
- **和平小场景返回**：`SettlementSceneBase` 新增共享常量 `PEACEFUL_EXIT_COUNTDOWN_SECONDS = 3.0`，村庄、城镇、城堡边缘返回统一为 3 秒；村庄与城镇/城堡同时恢复长按 TAB 1 秒返回大地图（不要求站在边缘，松开取消，`_request_exit()` 防重复触发）。战斗场景不接入该逻辑。横板村庄删除重复实现，改为继承村庄的 TAB 逻辑。

### 验证

- 已运行并通过：`main_map_info_test`、`fief_adventurer_ui_test`、`fief_adventurer_system_test`、`settlement_scenes_test`、`village_scene_test`、`village_flow_test`、`side_scroll_village_test`、`world_log_manager_test`。
- `supply_manager_test`：仅既有 KI534“NPC 记录 1 份草料缺口”失败，其余断言通过。
- 未进行非 headless 人工视觉验收。

---

## 2026-12-04 · 户数、统一税收、家族金库与信息 UI

### 变更

- **地点户数**：`SettlementData.households` 扩展为村庄/城镇/城堡共用；新世界按类型一次性随机（村庄/城堡 100–300、城镇 1000–2000，整数含端点）并写入 `households_initialized = true`。村庄特产配置的非零户数仍可覆盖。旧存档缺失户数时按 `settlement_id` 稳定种子补齐一次；已有户数视为已初始化，进出场景、重开与读档均不重掷。`SettlementManager.roll_households()` / `ensure_households()` 是唯一写入入口。
- **统一税收**：`TaxCalculator.compute_daily_tax(households, rate_per_household)` 改为户数 × 每户 0.1 金币/日，村庄/城镇/城堡同率（2026-12-04 阶段 25 已改为繁荣度 × 0.1，户数不再直接参与税收）；`SettlementData.tax_income_per_day` 改为浮点缓存，`tax_base` 仅保留兼容。`GoldUtils` 统一以整数分计算并四舍五入到两位小数，10.004→10.00、10.005→10.01、10.126→10.13。
- **家族税收修复**：`FamilyEconomyManager` 按家族汇总封地税收，存在有效 NPC 贵族时在有效经济成员（NPC + 同家族玩家）间平均分配；**没有有效 NPC 贵族时，整笔进入 `HouseData.treasury_gold`，不再把全部税收发给同家族玩家**。每位成员按整数分平均，余数给第一位成员；`HouseData.last_tax_settled_day` 保证同一家族同日只结算一次。
- **家族金库**：`HouseData` 新增 `treasury_records`，与既有 `treasury_gold` 一起持久化；`FamilyEconomyManager` 新增 `get_house_treasury()` / `get_house_treasury_records()` / `add_house_treasury()` / `spend_house_treasury()`。支出先做原子余额检查，失败不扣任何金额；记录包含类型、金额、来源/用途、游戏日、日期文本与世界秒，最多 500 条。金库独立于玩家个人金币与交易记录。
- **交易面板**：右上角金币改为金币图标 + 金额；下方净额提示改为“本次交易需要支付/将得到 + 金币图标 + 金额”，零金额沿用“无需支付金币”且不显示图标/金额；“重置交易”移入操作区 CenterContainer 水平居中，取消/确认仍靠右。
- **家族面板**：左上角按 `banner_id` 显示真实家族旗帜（加载失败隐藏，等比缩放）；封地按钮内部左侧显示村庄/城镇/城堡地点美术，右侧显示名称与人口/繁荣度/税收，移除“管理者：XXX家族”；新增“金库”页签，展示余额与收入/支出记录。
- **人口/繁荣度图标**：`MapUiKit` 新增 `ICON_POPULATION_PATH` / `ICON_PROSPERITY_PATH` 与共享图文行组件；大地图地点信息、百科地点详情、家族封地详情统一使用图标 + 数值（`X 户` / 繁荣度数值），数据仍来自 `SettlementData`，不新增缓存或计算。
- **Schema**：`CURRENT_SCHEMA_VERSION = 17`；新增 `settlements[].households_initialized`、`houses[].treasury_records`、`houses[].last_tax_settled_day`，旧档缺失时分别按是否有户数推断、空数组、-1。
- **测试与文档**：新增 `tax_calculator_test`；更新 `fief_adventurer_system_test`、`fief_adventurer_ui_test`、`player_political_economy_test`、`diplomacy_war_test`、`family_panel_ui_test`、`encyclopedia_ui_test`、`town_market_ui_test`、`save_persistence_test`；同步 `Settlement_System.md`、`Inventory_Economy_System.md`、`Fief_Recruitment_System.md`、`Political_Hierarchy_System.md`、`Save_System.md`、`Current_Status.md`。

### 验证

- 已运行并通过：`tax_calculator_test`、`fief_adventurer_system_test`、`fief_adventurer_ui_test`、`player_political_economy_test`、`family_panel_ui_test`、`encyclopedia_ui_test`、`save_persistence_test`、`save_migration_test`、`castle_garrison_system_test`。
- `town_market_ui_test`：新增交易 UI 断言全部通过，仅既有“城镇不显示进入村庄入口”失败；`diplomacy_war_test`：在既有“存在可用于测试的接壤王国对”准备检查处失败。两项均已在 HEAD 基线复现，与本次改动无关。
- 未进行非 headless 人工视觉验收。

---

## 2026-12-04 · 部队信息面板精简与士兵履历

### 变更

- **左侧部队概况**：标题统一为“部队”，删除部队名称/阵营/移速/状态/移动目标/金币等重复概览；步兵、远程、骑兵数量按 `UnitConfig.unit_class` 逐成员统计并放在同一行，每日工资单独一行。士兵与俘虏标题显示实际人数，中间以分隔线区分。
- **士兵缩略信息**：`PartyMemberItem` 改为头像 + 三行（姓名-兵种、战斗经验称号、生命血条）；玩家角色第一行只显示姓名。新增 `PartyHpBar`，按当前/最大生命值比例填充，文本居中显示 `当前/最大`，生命变化时同步更新；不再显示经验值、工资、攻击/防御等详细数据。
- **右侧详情**：兵种名称与兵种等级（`UnitConfig.tier`）合并为一行，战斗经验称号与当前等级经验进度单独一行（沿用 `UnitConfig.exp_to_next_level()`），工资使用该士兵实际值；战斗属性只读取现有 `UnitData` 最终属性缓存。
- **面板精简**：右侧详情彻底移除装备槽/装备管理、坐骑管理（背包马匹数量、装备/卸下坐骑）与兵种晋升按钮及说明；本面板现在只读，只保留身份、经验、工资、实际战斗属性与履历。底层装备、坐骑、晋升数据与接口，以及其他场景原有功能均保留。
- **履历**：新增 `UnitData.battles_participated` / `kills`；`BattleUnitState.kills` 在向敌方造成致死伤害时 +1（按战斗侧判断敌我，同侧友军/环境伤害不归属个人），`BattleManager._settle_session()` 每场结算各累加一次，重复结算不重复累计，`ABORTED`（场景加载失败/无效会话清理）不计入。所有招募入口统一经 `UnitData.record_initial_recruitment()` 记录首次加入时间/地点/来源/原阵营，已有记录不被转队或重新加入覆盖。详情底部使用真实征召时间、地点、来源、跟随天数与战斗统计生成独立“士兵履历”分区；缺失项目省略，完全没有记录时显示“暂无记录”，旧档默认 0，不伪造历史。
- **排序兼容**：“按等级”改为按 `UnitConfig.tier` 兵种等级排序，与战斗经验排序独立；玩家角色仍固定首位，排序不写回成员数据，列表操作仍按 `unit_id` 绑定。
- **Schema**：`CURRENT_SCHEMA_VERSION = 16`，v15→v16 仅新增单位履历统计字段，旧档缺失时按 0 恢复。
- **测试与文档**：新增 `unit_battle_history_test`；更新 `party_panel_test`、`party_economy_ui_test`、`wounded_system_test`、`save_persistence_test`；同步 `Party_System.md`、`Unit_System.md`、`Combat_System.md`、`Save_System.md`、`Current_Status.md`。

### 验证

- 已运行：`party_panel_test`、`party_economy_ui_test`、`wounded_system_test`、`unit_battle_history_test`、`combat_experience_award_test`、`fief_adventurer_system_test`、`mercenary_system_test`、`unit_manager_test`、`mount_instance_test`、`mounted_unit_test`、`unit_tier_wage_test`、`unit_controller_test`、`battle_manager_test`、`battle_result_test`、`save_persistence_test`、`save_migration_test`、`political_hierarchy_test`、`battle_result_delay_test`、`battle_side_result_test`、`battle_retreat_test`、`battle_reinforcement_test`，全部通过。
- 未进行非 headless 人工视觉验收。

---

## 2026-12-04 · 小场景日志、百科人物、村庄头人与部队排序

### 变更

- **小场景日志复用**：村庄、城镇、城堡继续使用大地图同一个 `WorldLogPanel` 与 `WorldLogManager`，统一左下角位置、宽度、字体、颜色与折叠状态；新增 `set_interaction_enabled(false)`，把面板及全部子控件设为 `MOUSE_FILTER_IGNORE`，日志仍随 `entry_added` 更新，不隐藏内容、不阻挡 NPC/建筑交互。返回大地图后继续使用大地图实例的完整交互。
- **领主对话选项**：`EncounterDialoguePanel._rebuild_choices()` 跳过 `disabled` 选项，不再生成灰色禁用按钮；`EncounterDialogueController.choose()` 仍复核条件。对话快照增加 `personal_relation_text/value/tier`，面板显示该 NPC 的个人关系。
- **人物关系与百科**：贵族与头人详情统一通过 `RelationshipManager.get_person_relationship()` 显示“与玩家的关系”，不使用家族关系。百科一级分类改为双列网格并增加按钮内部占位插图；人物列表增加统治者/贵族/头人三选多选筛选，头人按 `SettlementData.village_elder` 稳定 ID 去重收录，支持头人详情与所属村庄跳转。修复人物筛选/选择后下一帧整页重建释放控件引用的问题，并显式区分左列表/右详情写入目标。
- **村庄头人持久化**：新增 `VillageElderData` 与 `IdGenerator.ELDER`；每个村庄由 `SettlementManager.ensure_village_elders()` 创建唯一头人，已有记录不重建；`RelationshipManager` 提供玩家-头人独立 -100..+100 关系。新旧存档均通过同一补齐路径，Schema v14→v15；生成新 ID 时避开全部已有头人 ID，旧档计数器缺失/落后也不会碰撞。
- **部队排序**：`PartyPanel` 增加按经验/按等级与独立升降序控件；玩家角色固定首位并排除排序，其余成员按真实 `exp`/`level` 排序，同值使用原成员顺序与 `unit_id` 稳定次级排序。排序不写回 `member_unit_ids`，列表项仍按 `unit_id` 绑定操作。
- **文档与测试**：同步 `World_Log_System.md`、`Dialogue_System.md`、`Encyclopedia_System.md`、`Village_System.md`、`Save_System.md`、`Party_System.md`、`World_Map_System.md`、`Adventurer_Recruitment_System.md`、`Current_Status.md`；新增 `village_elder_test`，扩展 `encyclopedia_ui_test`、`party_panel_test`、`encounter_dialogue_ui_test`、`village_scene_test`、`settlement_scenes_test`。

### 验证

- 实际运行并通过（Godot 4.6.1 headless）：`village_elder_test`、`party_panel_test`、`encyclopedia_ui_test`、`encounter_dialogue_ui_test`、`encounter_dialogue_flow_test`、`village_scene_test`、`settlement_scenes_test`、`world_log_ui_test`、`save_persistence_test`。
- 未做非 headless 人工视觉验收；窗口缩放下的分类按钮与筛选栏实际观感仍建议手动确认。

## 2026-12-04 · 城堡驻军家族罩袍与大地图昼夜遮罩

### 变更

- **城堡驻军家族罩袍**：`UnitVisual` 新增纯表现层 `set_family_tabard_override()` / `clear_family_tabard_override()`；`SettlementSceneBase` 通过 `owner_house_id → HouseData.banner_id → FamilyRegistry` 解析当前所有者家族，并只对城堡（`_should_apply_owner_family_tabard()`）替换展示中驻军的罩袍贴图与回退色。保留单位原有主/副罩袍差异，不写入 `UnitData.appearance` / `family_id`，不改变装备、属性、经验或驻军人数；无主城堡保留单位自身外观。
- **大地图昼夜遮罩**：新增 `Scripts/UI/WorldMap/day_night_overlay.gd`（`ColorRect`），独立 `CanvasLayer`（layer 1）位于世界美术/标记之上、大地图 UI（layer 2）之下；06–08 黎明、08–17 白天、17–19 黄昏、19–06 夜晚，`smoothstep` 平滑过渡，夜晚最大不透明度 0.42。只读 `TimeManager.world_elapsed_seconds`，暂停/倍速/读档由同一世界时间换算；`MouseFilter.IGNORE` 不阻挡任何交互。
- **士兵颜色审计**：未发现全角色颜色滤镜。非罩袍部件共用的受击白闪材质在 `flash_amount = 0` 时等价于默认贴图采样（`texture * COLOR`），不改变原色；躯干上可见的颜色差异来自既有家族/阵营罩袍层，且家族罩袍贴图与占位身体蓝色罩袍区域逐像素完全覆盖，无蓝色渗色。
- **文档与测试**：同步 `World_Map_System.md`、`Settlement_System.md`、`Current_Status.md`；新增 `day_night_overlay_test`、`castle_guard_tabard_test`，扩展 `main_map_info_test` 校验遮罩挂载与时间映射。

### 验证

- 实际运行并通过（Godot 4.6.1 headless）：`day_night_overlay_test`、`castle_guard_tabard_test`（所有者家族罩袍、归属变化后更新、无主默认外观、外观数据不变）、`main_map_info_test`（遮罩存在/不挡点击/白天-黄昏-夜晚）、`castle_garrison_system_test`、`world_map_layout_test`。
- `unit_visual_test` 仍只有既有的马前腿2/马后腿2 基础位置断言失败（KI557），本次改动未触及。
- 未做非 headless 人工视觉验收；夜间可读性以遮罩 0.42 上限与 UI 层级设计保证，仍建议实际观感确认。

## 2026-12-03 · 城堡/城镇通行重做与角色整体排序

### 变更

- **楼梯连续通行**：删除 `CastleScene` 的 E 键传送（`_try_walk_stair` / `_use_stair` / `_set_wall_level`）与相关冷却。`SettlementSceneBase` 统一实现连续通道：`CastleStair.get_passage_rect()` 合并基座与顶部矩形，`get_ground_opening_rect()` 只在楼梯经过的墙体内半段挖出地面开口；地面与城墙顶部各自使用可行走矩形，走到墙顶矩形/楼梯基座时切换层级，角色坐标不改变。城墙其他部分、塔楼与城门碰撞不变，城外不能从楼梯外侧绕上墙。
- **城镇塔楼与楼梯**：城镇补四角塔楼（`TOWER_SIZE = 110`）与西墙、东墙两处 `CastleStair`，与城堡共用连续通行逻辑；世界仍为 2600×1800。城堡复核四角塔楼，保留西墙、东墙两处楼梯，世界仍为 2800×1900。
- **角色整体排序**：新增 `Scripts/Systems/Combat/character_depth_sort.gd`。每个角色只占一个 z 波段：小场景使用 `rank_z(rank) = 200 + rank × 80`，战斗场景由 `World/Characters` 提供 200 并使用 `band_offset(rank) = rank × 80`；`BAND_STRIDE = 80` 大于内部非影子跨度 70，`MAX_RANK = 48`，超出时均匀压缩名次。城堡/城镇所有 `UnitVisual` 与战斗 `UnitActor` 共用同一套常量，不再各自维护排序数值。
- **影子独立层**：城堡/城镇新增 `CharacterShadows`（z = 100）；`UnitVisual.set_shadow_layer()` 把 `FootShadow` / `MountShadow` 移到该层的每角色锚点（相对 z = -99，最终 z = 1），影子不随角色整体波段排序，也不参与角色间遮挡。
- **装备层约束**：`HumanVisual` 新增 `_resolve_layer_override()`，把装备 `visual_layer` 覆盖值钳制在 `[Layers.LEG_LEFT, Layers.RIGHT_HAND_WEAPON]`，`0` 仍表示槽位默认层，防止单件装备跳出角色整体波段。
- **四边出口**：`SettlementSceneBase` 以 `EXIT_EDGE_DISTANCE = 40` 判定场景上/下/左/右边缘，复用原 `EXIT_COUNTDOWN_SECONDS = 2.0`、`_exit_timer` 与出口面板；离开边缘立即取消，城墙/城门位于场景内部不会误判。村庄与战斗场景不继承该基类，不受影响。
- **文档与测试**：同步 `Scene_System.md`、`Combat_System.md`、`Settlement_System.md`、`Current_Status.md`、`Known_Issues.md`；新增 `Tests/SystemTests/character_depth_sort_test.tscn/gd`，扩展 `settlement_scenes_test`。

### 验证

- 实际运行并通过（Godot 4.6.1 headless）：`character_depth_sort_test`（步兵/步兵、骑兵/骑兵、步兵/骑兵、移动、转向、攻击、倒地、20 人密集人群、影子分离与层级）、`settlement_scenes_test`（城堡/城镇四角塔楼与两处楼梯、连续上下无坐标跳变、城墙其他位置阻挡、城外无法从楼梯登墙、角色整体遮挡与影子、四边出口及取消）、`battle_corpse_visual_test`、`settlement_scene_flow_test`、`village_scene_test`、`battle_scene_test`、`formation_battle_test`、`castle_garrison_system_test`。
- `unit_visual_test` 未通过，失败项为马前腿2/马后腿2 基础位置断言（`LEG_GROUP_STAGGER = 0.12` 在待机帧带来约 0.012 像素偏移）；该失败与本次改动无关，未修改。
- 未做非 headless 人工视觉验收；完整攻城流程、攻城器械与攻城方生成仍未实现。

## 2026-12-03 · 城堡/城镇场景结构、通行与守军优化

### 变更

- **城镇外围防御**：`town_scene.gd` 增加由 `CastleWall` 描述的封闭方形城墙与南侧主城门（`CastleGate`，和平默认打开，保留耐久/破坏状态）；城墙完整阻挡地面移动，城门是城内与外围之间唯一通道。世界扩大为 2600×1800，城墙外保留 340–500 像素的部署空地。
- **城堡外围空地**：世界扩大为 2800×1900，城门南侧与两翼保留攻城部署空间；城堡本体结构与比例不变，出口移至外围空地边缘。
- **城堡楼梯**：`CastleStair` 增加 `up_direction`。修复原楼梯顶部落点与城墙顶部可行走区域的实际连接；新增东墙第二处楼梯，两处均支持 E 交互与直接朝墙体行走登墙、在墙顶朝外走下墙。新增防抖冷却，避免同一帧反复切换。
- **场景碰撞收缩**：城镇集市摊位碰撞从整张贴图矩形收缩为下方柜台；水池碰撞由 160×90 收缩为贴合池沿的 108×108；大型建筑与城墙保持完整阻挡。城堡内部主楼等实体碰撞保持不变。
- **城镇巡逻守军**：`GarrisonManager` 为城镇一次性初始化 5–8 名真实驻军（`garrison_initialized` 持久化），`update_daily()` 工资结算纳入城镇。城堡/城镇共用 `SettlementSceneBase._setup_garrison_guards()`：直接读取真实驻军单位，按槽位生成巡逻/待机表现，城堡展示上限 12、城镇 6；进入/离开场景不增减驻军。
- **骑兵下马**：场景守军表现创建后对骑兵调用 `UnitVisual.set_mounted(false)`，只切换本次表现；`UnitData.is_mounted`、装备槽与 `MountInstanceData` 完全不变，返回大地图/战斗仍按原数据骑乘。守军选择优先包含骑兵，确保下马状态可见。
- **文档**：同步 `Scene_System.md`、`Settlement_System.md`、`Current_Status.md`、`Known_Issues.md`（KI550–KI555）。

### 验证

- 实际运行并通过（Godot 4.6.1 headless）：`settlement_scenes_test`（城堡两处楼梯 E/直接行走上下、墙顶连通、外围尺寸、骑兵下马且保留马匹、城镇城墙/城门通行与阻挡、摊位/水池碰撞收缩、城镇守军来自真实驻军且不新增单位、巡逻表现、市场/俘虏入口、出口返回）、`settlement_scene_flow_test`、`castle_garrison_system_test`（城镇守军纳入工资结算）、`save_persistence_test`（城镇驻军随存档往返）。
- 未做非 headless 视觉验收；完整攻城流程、攻城器械与攻城方生成仍未实现。

## 2026-12-03 · 城堡/城镇独立场景与战斗地图扩容

### 变更

- **城堡独立场景**：新增 `Scenes/Castle/castle.tscn` / `Scripts/UI/Castle/castle_scene.gd`。四方围墙、四角塔楼、南侧主城门、内部楼梯与城墙顶部可行走区域由 `CastleWall`、`CastleTower`、`CastleGate`、`CastleStair` 数据实体描述；地面移动碰撞与城墙顶部通行分离，楼梯在两层之间切换。城门和平状态默认打开，支持状态/耐久度/破坏与碰撞切换；城墙顶部弓箭手向外射击获得 1.35 倍射程接口；箭矢按实际线段与墙/塔/关闭城门矩形求交阻挡。守军表现直接读取真实驻军单位，展示数量上限 12，不维护第二套人数。
- **城镇独立场景**：新增 `Scenes/Town/town.tscn` / `Scripts/UI/Town/town_scene.gd`。入口、主街、市场广场、奴隶区、市民广场与装饰建筑；商人打开现有 `MarketPanel`，奴隶贩子打开现有 `TavernPanel.open_sale()`，市民为运行时 `UnitData` + `UnitVisual` 表现，不进入 `UnitManager`，不影响市场或俘虏数据。
- **场景映射**：`WorldMap.enter_settlement()` 按 `SettlementData.settlement_type` / `scene_path` 加载村庄、城镇或城堡场景；旧存档 `scene_path` 为空时按类型回退，横板村庄旧路径仍重定向到原有村庄。`enter_village()` 保留为村庄兼容入口。`WorldInitializer` 为新世界写入三类默认场景路径；`SettlementEnterButton` 对三种建筑均可用并按类型显示文字。
- **共享小场景基类**：新增 `SettlementSceneBase`，统一玩家表现/移动、摄像机、通用 UI、出口倒计时、简单选项对话与暂停清理；城堡/城镇只实现各自地形、NPC 与交互。
- **战斗地图扩容**：`BattleScene.BATTLEFIELD_WIDTH/HEIGHT` 由 1800×1024 扩大为 3600×2048，`INITIAL_ARMY_DISTANCE` 由 1580 扩大为 3160（边距 220）；部署边界、增援后方基准、镜头边界随战场尺寸计算。士兵尺寸、移动速度、攻击距离/间隔、镜头最大缩放与结算规则不变。
- **文档**：同步 `Scene_System.md`、`Village_System.md`、`Combat_System.md`、`Current_Status.md`。

### 验证

- 实际运行并通过（Godot 4.6.1 headless）：`settlement_scenes_test`（城墙碰撞、城门通行、楼梯上下、城墙顶部移动、射程加成、箭矢阻挡、守军与驻军一致、城镇商人/奴隶贩子/市民、建筑阻挡、出口返回）、`settlement_scene_flow_test`（大地图进入城堡/城镇、旧存档空路径回退、返回大地图与时间倍率恢复）、`formation_battle_test`（3600×2048 战场、编队部署、镜头过渡）、`battle_scene_test`、`battle_reinforcement_test`、`world_map_milestone6_test`、`village_flow_test`。
- `world_map_milestone6_test` 的“点击部队打开对话”断言同步兼容领主对话面板（当前目标部队为领主部队，进入领主对话而非普通部队面板）；该行为来自现有领主系统，不是本次场景改动。
- 未做非 headless 视觉验收；攻城器械、攻城塔/梯与登墙作战未实现。

## 2026-12-03 · 大地图虚线修正与村庄附属关系

### 变更

- **删除错误虚线**：`Data/WorldMap/world_map_definition.tres` 的 `roads` 由 46 条减为 36 条，移除伯瓦拉斯—贝特努要塞、伯瓦拉斯—瓦勒蒙尼亚、瓦伊拉城堡—亚德里达、巴里堡垒—卡奥、丁达尼—康利亚、丁达尼—奥加维纳、罗斯维克尼亚—奥林、布拉奇—布尼斯堡、墨西西堡—洛里亚克、墨西西堡—洛里亚克尼亚。
- **村庄附属关系**：`SettlementData` 新增持久化字段 `parent_settlement_id`；`SettlementManager.apply_village_attachments()` 以剩余道路为唯一静态依据，按稳定 `map_key` 解析并写入运行时 ID。村庄必须恰好连接一个城堡/城镇；0 个或多个端点保持未分配，不猜测。
- **查询与校验**：新增 `get_parent_settlement()`、`get_villages_of()`、`validate_village_attachments()` 与 `build_village_attachment_report()`；城堡/城镇允许没有附属村庄。
- **读档兼容**：新世界与同尺寸读档后均按当前道路幂等重建关系；旧存档缺失字段自动补齐，尺寸不一致的旧地图不套用新关系。未提升 Schema（字段可选且可由地图配置回填）。

### 验证

- 实际运行并通过（Godot 4.6.1 headless）：`world_map_layout_test`（36 条道路、十组错误虚线不存在、36 个村庄各有唯一合法附属、虚线与关系逐条一致、完整性检查与关系报告）、`save_persistence_test`（存档包含并恢复村庄附属关系）、`settlement_interaction_test`。
- `save_migration_test` 仍在既有断言“旧存档升级到 v13”失败（当前 Schema 已为 v14，本次未改 Schema，属既有测试过期）。未做非 headless 视觉验收。

## 2026-12-03 · UI 细节修复（驻扎贴图/马匹特产/家族玩家部队/顶栏状态）

### 变更

- **城堡信息面板驻扎部队**：`STATIONED_PANEL_SIZE` 64→96、`STATIONED_ICON_SIZE` 48→80；图标继续等比居中，人数仍固定在 Panel 右下角，横向流式换行与悬浮/ALT 提示不变。
- **村庄马匹特产**：`SettlementNameTag` 支持传入运行时组合纹理；`WorldMap._get_specialty_icon_texture()` 对 `is_mount_item()` 特产复用 `MountThumbnail.build_icon_texture()`（棕马 + 1 号马鞍）生成整马图标，不再直接加载 `棕马马身体.png`。其他特产仍走原 `MarketGoodsConfig` 图标路径。
- **家族部队页**：`FamilyPanel._collect_troops()` 不再跳过 `is_player_lord`；玩家与 NPC 贵族同源于 `HouseManager.get_house_nobles()`，按真实 `PartyData` 显示人数与兵种构成。玩家姓名走 `WorldContext.get_player_name()`，肖像走真实 `leader_unit_id` / `get_player_unit()`，不使用名称推断。
- **王国系统家族兵力**：删除 UI 层额外插入的玩家条目，玩家是否出现完全由真实家族成员与 `party_id` 决定，避免重复统计或虚构记录。
- **大地图左上角**：删除顶栏下方独立 `PlayerInfoPanel`；生命值、声望、金币、移速、食物、草料、部队人数全部回到 `TopBarLeft` 单一横行。宽度 ≥1700 时 40×40 图标，窄屏自动压缩为 30×30 并缩小字号/间距，1280 宽度仍保持单行且不重叠。
- **顶栏状态垂直偏移修复**：`TopBarLeft` 曾同时设置 `anchor_bottom = 1.0`，`reset_size()` 又把 `offset_bottom` 改写为内容高度，导致容器高度变成“顶栏内容高度 + 条目高度”，条目被垂直居中后下移约 18px、顶部出现大空隙且底部伸出顶栏。改为不设底部锚点、由内容高度决定容器尺寸后，七项状态回到顶栏内并紧贴顶部内容区。

### 验证

- 更新断言：`family_panel_ui_test` 改为玩家与 NPC 同时出现、人数/party_id/领袖单位来自真实数据；`main_map_info_test` 检查七项状态均位于顶栏同一横行且无 `PlayerInfoPanel`，并新增每个条目完整落在顶栏高度内的断言；`world_map_milestone6_test` 增加马匹特产组合图标检查；`castle_garrison_system_test` 检查 96×96 Panel 与 ≥80 图标区；`kingdom_system_test` 使用条目 `party_id` 校验玩家部队只计一次。
- 实际运行（Godot 4.6.1 headless）：`family_panel_ui_test`、`main_map_info_test`、`castle_garrison_system_test`、`kingdom_system_test` 全部通过；`world_map_milestone6_test` 中本次相关的马匹特产/顶栏/ALT 断言通过，既有“主动点击目标部队后打开对话”仍失败（见 `Current_Status.md` 已记录的领主对话路由差异，本次未改动该流程）。未做非 headless 视觉验收。

## 2026-12-03 · 驻军/驻扎 UI 与家族玩家部队优化

### 变更

- **驻军管理界面**：左右总览改为只显示步兵/远程/骑兵三类人数（来自 `UnitConfig.unit_class`，为 0 仍显示）；每个士兵条目左侧复用 `PartyUnitThumbnail` 真实角色美术，点击缩略图与勾选框等价，领袖仍不可调动；调动后总览与列表即时刷新。
- **建筑面板驻扎部队**：改为统一 64×64 独立 Panel，图标统一 48×48；城堡驻军改用所属家族旗帜（缺失时回退通用家族旗帜，不再使用城堡建筑美术）；普通悬浮显示名称/类型/人数，ALT 显示步兵/远程/骑兵构成，ALT 切换与鼠标离开实时生效。`WorldContext.get_stationed_troop_entries()` 补充领袖、家族与兵种构成，UI 不自行计数。
- **家族兵力**：王国系统家族详情在玩家真实所属家族匹配时补充玩家自己的 `PartyData` 条目并计入总兵力；按 `party_id` 去重，不使用名称判断；NPC 领主部队与城堡驻军仍分别统计。
- **统一 ALT 提示**：顶部金币/移速/部队/食物/草料提示与地图部队悬浮面板在普通状态底部显示弱化小字“按住 ALT 查看详细信息”，ALT 状态隐藏，松开立即恢复。复用同一 ALT 状态与提示构件。
- **大地图底部**：移除横贯底部的玩家信息栏（`BottomBar` / `_player_info_label` / `_update_player_info()`），父容器不保留占位高度；左下角世界日志与时间控制不受影响。

### 验证

- 更新测试断言：`main_map_info_test` 与 `world_map_milestone6_test` 增加 ALT 操作提示显隐检查；`castle_garrison_system_test` 增加三类总览、士兵缩略图与驻扎 Tooltip 普通/ALT 切换检查；`kingdom_system_test` 增加玩家部队条目与总兵力检查。
- 本次环境未找到 Godot 可执行文件，未实际运行 headless 测试或非 headless 视觉验收；上述断言与静态诊断均未发现新增语法错误。

## 2026-12-03 · 城堡人口/驻军系统与大地图 UI 优化

### 变更

- **城堡人口/驻军**：新增 `Scripts/Core/World/garrison_manager.gd`，由 `WorldContext` 装配，作为城堡人口与驻军成员列表的唯一写入者。新世界与旧存档加载后，缺少数据的城堡一次性补 80–120 人口与 15–25 名驻军；构成为步兵 55–65%、弓手 30–40%、骑兵不超过总人数 5%。驻军单位仍是 `UnitManager` 中的真实 `UnitData`，`current_party_id` 为空，不创建普通 `Party`。城堡采邑容量与储备为 0，不生成冒险者候选人。
- **驻军管理**：新增 `Scripts/UI/WorldMap/garrison_management_panel.gd` 与建筑面板“管理驻军”入口。只有 `owner_house_id == player_house_id` 的城堡可见；左右双栏列出真实驻军与玩家部队，双向调动只改成员关系与 `faction_id`，保留等级、经验、生命、装备、外观，不复制不删除；拒绝部队领袖、俘虏、非玩家部队与空选择。
- **驻军工资**：`FamilyEconomyManager.collect_house_expense()` 按家族有效经济成员平均分摊，成员不足时依次使用家族金库、王国金库；短缺写世界日志。`GarrisonManager.update_daily()` 每游戏日结算一次，读档同步结算日，调兵当天不重复收取或返还。
- **建筑信息面板**：移除所有者/所属家族文本，数据与关系不变；地点名称上方新增驻扎部队图标行（城堡驻军、玩家/NPC 个人部队、封锁/战斗状态过滤），人数右下角，零人隐藏，实时刷新。`WorldContext.get_stationed_troop_entries()` 提供只读数据，城堡驻军不伪装成领主部队。
- **顶栏日期/昼夜**：日期去掉“世界时间”前缀并右移，昼夜状态文本放到昼夜贴图右侧，同一水平中线；时间与昼夜规则不变。
- **金币提示**：普通悬停显示金币，按住左 Alt 实时追加预计每日收入/支出/净收支与分项，松开立即恢复，无需重新移入；复用 `PlayerProfile` 与 `get_daily_balance_preview()`。
- **王国家族详情**：封地增加真实 `SettlementData` 建筑图标；部队行增加图标（NPC 领主头像、城堡驻军家族旗帜、其他个人部队标记），文本与人数保留，不按名称/关键字推断类型。
- **存档**：`SaveData.CURRENT_SCHEMA_VERSION = 14`；`SettlementData` 新增持久化 `population_initialized` / `garrison_initialized`，旧档缺失时按人口与驻军列表推断，升级后只初始化一次。

### 验证

- 新增并通过：`castle_garrison_system_test`（城堡人口/驻军初始化与构成、采邑隔离、家族权限、驻扎条目、双向调动数据保留、领袖/空选择拒绝、工资分摊与同日防重、存档往返、旧档一次性初始化、驻军管理双栏 UI 与调入）。
- 更新并通过：`fief_adventurer_ui_test`（建筑面板不再显示所有者/家族、驻扎区域存在）、`main_map_info_test`（金币普通/ALT 明细与实时恢复）、`kingdom_system_test`（封地与部队图标位于文本左侧）。
- 实际运行并通过：`settlement_interaction_test`、`kingdom_system_test`、`fief_adventurer_ui_test`、`fief_adventurer_system_test`、`main_map_info_test`。
- 更新 `world_map_milestone6_test` 的顶栏日期/昼夜断言，相关检查通过；该测试仍有一项“主动点击目标部队后打开对话”失败，已在 HEAD 复现，属于现有领主对话路由与该测试旧断言的差异，非本次改动引入。

## 2026-12-02 · 村庄/战场表现回退、保留编队系统与战斗镜头过渡

### 变更

- **村庄回退**：普通村庄入口恢复 `Scenes/Village/village.tscn` 与 `village_scene.gd`；`WorldInitializer.DEFAULT_VILLAGE_SCENE_PATH` 恢复旧路径，`WorldMap.enter_village()` 优先使用地点 `scene_path`，若旧存档保存的是横板村庄路径则重定向回原有村庄。普通流程恢复 WASD 移动、原有布局/地面/背景/NPC 呈现与越界 5 秒倒计时返回；长按 TAB 退出不再出现在普通流程。横板村庄场景/脚本保留，仍可被测试直接加载。
- **战场回退**：新增 `Scenes/Battle/formation_battle.tscn` 与 `FormationBattleScene`（继承 `SideScrollBattleScene`）。关闭横板布局，恢复旧 `BattleScene` 的 1800×1024 战场、`_spawn_position()`、`_draw()` 与默认自动索敌范围；战斗推进、攻击判定、伤害、伤亡、结算、增援和战后写回继续走原实现。
- **编队保留**：完整保留 8 个编队槽位、按兵种自动创建最小编队、真实士兵成员、人数滑动条、同兵种均匀重分配、混合编队独立步兵/远程分配、数字键 1–8、点击选择、点击旧战场左侧部署、合法位置校验、敌方按兵种自动布阵与编队标记。部署坐标直接使用旧战场世界坐标；开始后士兵从部署位置进入战斗，不会全部回到默认出生点。
- **镜头过渡**：`SceneCameraRig` 新增 `begin_focus_transition()`；点击“开始战斗”后从战前镜头位置/倍率用 smoothstep 在约 1 秒内过渡到当前玩家控制角色与默认战斗缩放倍率。过渡期间忽略 `F` 自由镜头与滚轮缩放，不修改战斗逻辑；控制权转移后继续跟随最新控制目标。
- **兼容**：不新增 Autoload/管理器/存档字段，Schema 不升级；横板场景文件与常量保留，仅从默认流程移除。

### 验证

- 新增并通过：`formation_battle_test`（旧战场尺寸、战前编队、成员唯一覆盖、旧战场左侧部署、镜头过渡不瞬移/按时间推进/结束缩放/聚焦玩家、控制权切换后继续跟随）。
- 更新并通过：`milestone2_flow_test`（进入战前后部署全部编队再开战，原有战斗结算/写回/读档断言保留）、`village_flow_test`（原有村庄与越界返回）、`side_scroll_battle_integration_test`（默认战斗路由到编队场景、横板文件保留、默认村庄恢复旧场景、100 人部署与结算）、`world_map_milestone6_test`、`side_scroll_village_test`。
- 实际运行并通过：`side_scroll_formation_model_test`、`side_scroll_battle_test`、`side_scroll_battle_ai_test`、`side_scroll_village_test`、`village_scene_test`、`battle_scene_test`、`small_scene_camera_test`、`ai_encounter_flow_test`、`player_battle_interaction_test`、`player_encounter_test`、`player_pursuit_encounter_test`。
- 未做非 headless 视觉验收；旧战场观感、镜头过渡手感与大规模部署密度仍需人工确认。

## 2026-12-02 · 横板卷轴改造第一阶段（村庄/战斗/编队/部署/AI）

### 变更

- **场景与入口**：新增 `Scenes/Village/side_scroll_village.tscn`、`Scenes/Battle/side_scroll_battle.tscn` 及对应控制器；`SceneManager` 增加 `SIDE_SCROLL_VILLAGE_SCENE` / `SIDE_SCROLL_BATTLE_SCENE`。普通村庄入口、旧存档旧村庄路径与全部大地图战斗入口改到横板场景；旧场景、旧常量与旧测试入口保留。`WorldInitializer` 默认村庄路径改为横板村庄。
- **横板村庄**：3200×1080 世界、地面线 840；玩家只响应 A/D 并固定地面高度，镜头横向跟随。头人、冒险者候选人、贵族战马与标签按真实世界坐标落在地面；基类交互通过虚函数 `get_elder_position()` 读取实际位置。长按 TAB 1 秒离开，松开取消并显示进度，满时复用原有 `_request_exit()` 与暂停/返回流程。
- **横板战斗**：继承 `BattleScene`，战场 3600×1080；`battlefield_size` 与 `camera_follow_offset` 改为运行时可配置，旧场景继续使用 1800×1024。战前生成全部单位但暂停战斗推进，WASD 自由镜头、滚轮缩放 0.5–2.5，点击“开始战斗”解除暂停。`SceneCameraRig` 新增用户缩放倍率。
- **战前编队**：新增 `BattleFormationData` 与 `SideScrollFormationModel`。每侧 8 槽、按骑乘/远程/步兵自动创建最小编队并接管全部士兵；新增编队初始 0 人，滑动条在同兵种既有编队间按槽位顺序稳定分配，余数给靠前槽位；混合编队分别记录步兵/远程并拒绝骑兵；锁定后禁止编辑。成员只引用真实 `unit_id`，不复制士兵，不改装备/经验/HP。
- **部署与标记**：数字键 1–8 或点击上方标记选择编队，点击己方半场部署；越界、越过中线或编队间距不足时保持原位置。所有有成员编队部署后才能开战。编队标记显示名称与存活/总数，友蓝敌红；战斗中只展示不可点击。
- **横板 AI**：`UnitController` 新增可配置 `auto_acquire_range`（默认值不变）；横板场景按战场宽度扩大双方及增援单位的索敌范围，避免远处原地等待。敌方按兵种自动布阵（步兵前、远程后、骑兵侧翼）。左右推进、避让、近战有效帧、远程站定/后撤与箭矢方向继续复用原控制器。
- **大规模表现**：同屏角色超过 55 名时，`_update_character_sorting()` 把排序名次均匀压缩到 55 个 z 波段，避免 55 名之后全部堆在最后一层；少量单位时行为不变。
- **兼容**：不新增 Autoload/管理器/存档字段，Schema 不升级；伤害、攻击间隔、移动速度、战后结算与俘虏/伤兵规则不变。

### 验证

- 新增并通过：`side_scroll_formation_model_test`、`side_scroll_battle_test`、`side_scroll_battle_ai_test`、`side_scroll_battle_integration_test`、`side_scroll_village_test`。
- 更新并通过：`village_flow_test`（村庄入口与 TAB 离开）。
- 回归通过：`battle_scene_test`、`village_scene_test`、`small_scene_camera_test`、`battle_reinforcement_test`、`battle_result_delay_test`、`battle_retreat_test`、`player_control_test`、`battle_formation_test`、`battle_side_result_test`、`archer_scene_test`、`fief_adventurer_ui_test`、`noble_adventurer_recruitment_test`。
- `world_map_milestone6_test` 仍失败于既有断言“主动点击目标部队后打开对话”；已在未修改的 HEAD worktree 复现，确认与本次改动无关，未修复。
- 非 headless 横板观感、正式美术与 100 人以上实际手感尚未人工验收。

## 2026-12-02 · 左上角信息栏、食物/草料提示与追踪目标入建筑

### 变更

- **左上角信息栏**：`PlayerInfoPanel` 改为单行横向布局，依次展示生命值、荣誉、金币、移速、食物、草料；金币/移速从顶栏移入，部队人数仍保留在顶栏。生命值改为图标+`当前/最大`数值，不再显示“生命”文字。金币与生命值保留悬浮交互入口但内容留空；食物/草料图标复用 `Data/Items` 的 `ItemConfig`。
- **食物/草料提示**：普通悬浮显示按真实库存与每日消耗计算的剩余天数（向下取整，处理无食物/无消耗/不足 1 天）；按住左 Alt 显示食物逐项数量、总量、每日消耗与剩余天数，以及草料按骑乘马/背包马拆分的每日消耗。UI 只读 `SupplyManager`，不另建库存或消耗规则。
- **补给查询**：`SupplyManager` 新增 `get_food_item_ids()`、`get_food_items(party)`、`get_fodder_breakdown(party)`；每日需求系数集中为 `BREAD_PER_SOLDIER` / `FODDER_PER_MOUNT`，结算行为不变。现有规则只有面包参与每日食物消耗，鱼/肉等不自动计入。
- **追踪目标进入建筑**：`WorldMapManager` 绑定 `SettlementManager`，以“已停止移动且位于建筑范围内”的真实状态判定进入建筑；每个世界 tick 检查被跟随目标，命中后立即清除跟随与 `current_target_id`，广播 `party_follow_target_entered_settlement`。大地图据此清除玩家 `focus_party_id` 并暂停时间；不改变 NPC 自身行为与其他跟随失效逻辑。已在建筑内的目标不再建立新跟随。
- **兼容**：不新增 Autoload、管理器或存档字段；暂停仍使用 `TimeManager.set_base_world_speed`。

### 验证

- 更新 `main_map_info_test`（信息栏布局、生命值文本、金币空提示、食物/草料普通与 ALT 提示）、`world_map_input_test`（目标进入建筑后停止跟随并暂停）、`supply_manager_test`（食物明细与草料来源拆分）、`captivity_escape_test`（HP 文本格式）。
- 本次环境未找到 Godot 4.6.1 可执行文件，测试未实际运行；需在有 Godot 的环境执行上述 L1/L2 测试。

## 2026-12-02 · NPC 领主战略决策与性格权重

### 变更

- **战略优先级**：`AIManager._tick_lord_strategic()` 改为统一战略调度，顺序为
  战斗/战后冷却 → 强敌追击撤退 → 封地防御 → 友军支援 → 战争进攻 → 征召 →
  补给 → 和平巡逻。高优先级任务可中断普通征召/补给；战斗与战后冷却期间不做普通决策。
- **防御与支援**：按 `owner_house_id` 与 `FactionManager` 实际关系识别自己家族/
  同王国封地威胁；防御按封地层级与距离选择，到达后驻留并响应附近敌军。
  支援只响应同家族或同王国友军参与的离屏战斗，复用 `battle_response_id`、
  `VisionManager`、`EncounterManager` 与 `BattleManager`。
- **战争进攻**：通过统一家族/王国关系筛选敌方封地，综合目标类型、距离、
  家族相邻、目标附近敌军与自身/附近友军兵力评分；保留家族领地最低留守力量。
  到达后只等待并响应附近敌军，不修改 `owner_house_id`、不创建围城、不绕过战斗系统。
- **目标保持与占用**：当前目标有效时严格保持；目标失效、所有权/外交变化、
  不可达、兵力不足或更高优先级事件才重选。占用由当前任务状态派生，不写存档、
  无永久锁；同一战略周期内新目标立即登记，配置上限分散领主。
- **性格**：新增 `LordStrategyConfig`（`Data/Lords/lord_strategy_config.tres`）与
  `LordPersonalityConfig`（`Data/Lords/Personalities/*.tres`）。好战/谨慎影响进攻与
  撤退阈值，忠诚扩大支援半径，野心提高城堡/城镇权重，稳健在低补给时避免进攻。
  新世界按领袖/爵位/顺序写入稳定默认 `personality_id`，显式配置可覆盖；旧档缺失时回退。
- **兼容**：不新增 Autoload/管理器/存档字段；`LordData` 既有 `current_goal` /
  `current_state` / `current_target_settlement_id` 继续作为唯一战略状态，
  Schema 不升级。原有征召、补给采购、商队/强盗/治安队、遭遇与离屏战斗链路保持不变。

### 验证

- 新增 `ai_lord_strategy_test`（性格权重、玩家领主不受控、战争进攻选目标与保持、
  停战清任务、封地防御与威胁解除、同家族友军支援、强敌追击撤退）。
- 已运行并通过：`ai_lord_strategy_test`、`fief_adventurer_system_test`、
  `ai_supply_purchase_test`、`ai_encounter_flow_test`、
  `noble_adventurer_recruitment_test`、`party_intent_hover_test`；`--import` 无脚本错误。
- `diplomacy_war_test` 与 `lord_ransom_test` 仍失败；已用临时 stash 对照确认这两项
  在本次改动前同样失败，属于既有问题，本次未修改相关逻辑。

## 2026-12-02 · NPC 自主招募与世界日志过滤/颜色

### 变更

- **NPC 自主招募**：`AIManager._tick_lord_strategic()` 改为按“目标兵力 − 当前人数”计算剩余容量；剩余容量不足一组采邑时不再前往封地，改在安全村庄招募普通冒险者。地点优先级为家族自有村庄 → 同王国/友好家族村庄 → 家族领地 1200 范围内非敌对村庄，同优先级取最近；敌对/交战、无控制者、地形不可通行、无普通候选人或金币不足的村庄排除。每次战略周期校验当前目标，战争/所有权/候选人/容量变化时立即重选。`AdventurerRecruitmentManager.recruit_normal_candidates_for_party()` 新增 `max_count` 与 `require_owner` 参数，招募严格限制在剩余容量内，仍只招募普通候选人。
- **事件中心**：移除逐村待招募（`TYPE_ADVENTURER`）条目及采集方法；村庄候选数据仍保留在 `SettlementData` / `AdventurerRecruitmentManager`，玩家与 NPC 招募行为不变。
- **世界日志过滤**：`WorldLogEntry` 新增 `Category`（公共/玩家/家族/王国）与 `Tone`（中性/有利/不利），`WorldLogManager.add_event()` 新增可选分类/性质并按玩家当前家族/王国过滤。战斗日志只在玩家参战且落在玩家日志时写入；NPC 征召、招募、交易、补给、无玩家参战战斗不写入。新增玩家补给不足、被俘、逃脱、王国政策、王国封地得失日志。
- **日志颜色**：`WorldLogPanel` 按 `entry.tone` 设置字体颜色（不利红、有利绿、中性米白），完整面板与折叠态共用；不按中文关键词或文本内容推断。
- **存档兼容**：`category` / `tone` 随日志条目序列化；旧存档缺失时按事件类型补齐默认值，Schema 不升级。

### 验证

- 更新 `world_log_manager_test`（玩家参战/NPC 战斗、分类与颜色、旧档默认值）、`world_log_ui_test`（三类字体颜色与折叠态颜色）、`event_center_test`（不再产生逐村招募事件）、`fief_adventurer_system_test`（剩余容量限制、封地/普通招募分流、NPC 不写日志）、`noble_adventurer_recruitment_test`（NPC 招募受剩余容量限制）。
- 已执行：上述 L1/L2 测试，以及 `save_persistence_test`、`ai_supply_purchase_test`，全部通过。

## 2026-12-02 · 玩家政治身份接入、收益分配与个人声望（Schema v13）

### 变更

- **玩家经济接入**：`FamilyEconomyManager` 新增统一经济成员查询 `get_valid_economic_lords_of_house()` / `get_valid_economic_lords_of_kingdom()`；玩家若属于该家族/王国，与 AI 同规则参与家族税收、贡金支付与贡金收入，且按 `lord_id` 只计一次。玩家份额写入 `PlayerProfile.gold`，NPC 份额仍写入 `PartyData.gold`；支付不足最多扣到 0，不扣物品、不产生负数。政治归属每次实时解析，改换家族/王国后不会同时从旧家族/王国领取。
- **身份替代**：`IdentityDefinition` 新增 `replaces_noble_name`；`WorldInitializer` 在生成贵族与部队前跳过目标预设 NPC。瓦伊拉领袖替代 `瓦尔登` 并成为唯一真实领袖；埃克托次子替代 `阿马里·德·埃克托`、丁达尼骑士替代 `戈弗雷`，均保留原领袖与其他成员，不产生孤儿部队。目标缺失/重名视为坏配置；读档不重跑替代。
- **个人声望**：`PlayerProfile.prestige` 与 `NobleData.prestige` 分别保存玩家/AI 个人声望；新增 `PrestigeConfig`（`Data/Prestige/prestige_config.tres`）集中初始值。新游戏初始化一次，旧存档缺失字段按配置补齐一次，读档不重复发放；本次无消耗/上限。
- **左上角玩家信息面板**：顶栏下方新增 `PlayerInfoPanel`，使用现有 `UI_玩家角色生命值.png` 与 `UI_声望.png`，两行图标 + 数值；生命值仍读取真实 `UnitData`，声望每帧读取 `PlayerProfile.prestige`，变化即时刷新；面板与子节点不接收鼠标事件。
- **存档**：Schema v12→v13，新增 `player.prestige` 与 `nobles[].prestige`；默认贵族身份世界计数变为 51 名贵族（50 NPC + 玩家）、55 支部队，平民身份保持 51 名 NPC 贵族、56 支部队。

### 验证

- 新增 `player_political_economy_test`；更新 `identity_startup_test`、`main_map_info_test`、`political_hierarchy_test`、`world_map_layout_test`、`milestone1_test`、`milestone1_restart_test`、`diplomacy_war_test`、`save_persistence_test`、`lord_ransom_test`、`save_migration_test`（Schema v13 与身份计数）。
- **本轮环境没有可用的 Godot 可执行文件，未执行 `--import` 与任何测试**；下次启动编辑器需先导入新增脚本/资源，再运行上述 L2 测试。

## 2026-12-02 · 王国战争、外交与贡金经济（Schema v12）

### 变更

- **双边外交数据**：新增 `KingdomDiplomacyData`，每对王国一条记录，`a_to_b` / `b_to_a` 和平指数与战争指数独立保存；战争/和平状态仍由 `KingdomManager` 对称关系权威，记录只同步现状。`DiplomacyConfig`（`Data/Kingdoms/diplomacy_config.tres`）集中和平/战争阈值、每日下降权重、贡金系数与协议天数。
- **每日外交结算**：`DiplomacyManager` 由 `WorldSimulation` 在世界 tick 跨游戏日时驱动。接壤王国每日和平指数下降 1–3（均值 2.2）；<10 自动宣战并重置双方战争指数为 100、和平指数为初始值；战争指数 <10 的一方每日掷一次议和骰，接受方自身 <50 时接受，贡金 = `(接受方指数 − 发起方指数) × 20` 向下取整，协议 30 天，首个支付日为次日。
- **战争指数**：新增 `EventBus.battle_result_finalized`；永久阵亡按系数、NPC 领主被俘、封地丢失分别扣减，同一事件内同一结果不重复扣。外部宣战会同步记录并终止旧贡金协议（写日志）。
- **家族税收与贡金分配**：新增 `FamilyEconomyManager`。家族税收汇总家族未毁封地后平均发给有效 AI 领主；贡金支付方平均扣除、接收方平均发放；玩家排除；无有效领主或余额进入 `HouseData.treasury_gold` / `KingdomData.treasury_gold`；短缺写日志且不产生负数。
- **外交界面**：王国面板外交详情改为玩家王国与目标王国双列旗帜，增加总兵力/总封地双向对比条（数值始终展示），显示双向和平/战争指数、统一状态与贡金协议信息。
- **存档**：Schema v11→v12，新增根级 `diplomacy` 容器（结算日、双边关系、议和请求、贡金协议）与家族/王国 `treasury_gold`；旧存档缺失时以存档时刻作为结算起点，已有战争/和平保持不变。

### 验证

- 新增 `diplomacy_war_test`；更新 `kingdom_system_test`、`political_hierarchy_test`、`save_persistence_test`、`lord_ransom_test`、`save_migration_test`（Schema v12）。
- **本轮环境没有可用的 Godot 可执行文件，未执行 `--import` 与任何测试**；下次启动编辑器需先导入新增脚本/资源，再运行上述 L2 测试。

## 2026-12-02 · 玩家姓名、存档列表信息、个人关系度与大地图通用对话

### 变更

- **玩家姓名**：新游戏最终预览页新增 1–16 字符姓名输入（去首尾空白、按字符计数），无效时禁用开始游戏；姓名写入 `WorldContext.player_name`、玩家贵族/角色显示名与 `SaveData.player.player_name`。旧存档缺失时回退玩家单位/贵族名，读档列表回退“未知人物”。
- **存档列表**：`SaveManager.get_save_info()` 返回 `player_name` 与 `play_days`（`total_days + 1`）；主菜单与大地图存档列表显示姓名、第 N 天与真实保存时间。
- **关系度**：新增 `RelationshipManager`，复用 `NobleData.relationships`，范围 -100..100、默认 0、五级互斥；其他系统统一读取其分级接口。存档沿用贵族关系序列化，不升级 Schema。
- **通用地图对话**：新增 `EncounterDialogueController` 与 `EncounterDialoguePanel`。劫匪/盗贼与家族领主共用底部对话，支持动态选项、任意键继续、位置查询、投降确认与防重复战斗。其他敌对部队保留原 `PlayerEncounterPanel`。
- **AI 恢复**：`EncounterManager` 记录被拦截部队的 AI 行动快照；放行劫匪或领主结束对话时恢复其拦截前移动目标/指令。

### 验证

- 新增 `encounter_dialogue_flow_test`：关系分级/钳制/序列化、劫匪主动/追击、领主问候/告别五级、位置查询（活动/俘虏/未知/负关系）、投降同族同国限制/中立确认/敌对王国、敌对领主追击与战斗请求一次性。
- 新增 `player_name_save_info_test`：姓名写入存档、列表姓名/天数/真实时间、旧存档缺失姓名兼容与加载回退。
- 更新并通过：`encounter_dialogue_ui_test`（新面板、任意键、领主点击）、`player_encounter_test`、`neutral_party_interaction_test`、`player_pursuit_encounter_test`、`identity_selection_ui_test`。
- 回归通过：`save_persistence_test`、`party_dialogue_test`、`ai_encounter_flow_test`、`identity_startup_test`、`identity_faction_relation_test`。

## 2026-11-30 · 部队悬浮信息、不可通行点击、家族领队美术与百科扩展

### 变更

- **大地图部队悬浮**：默认展示部队名称、行动意图、实际生效移速、步兵/远程/骑兵构成与俘虏数量；兵种按 `UnitConfig.unit_class` 统计，排除已死亡/不属于该部队的成员；俘虏为 0 时隐藏。按住左 Alt 仍可展开总人数与逐兵种明细。
- **不可通行区域点击**：`WorldMapManager.is_passable_position()` 复用 `WorldTerrain.is_passable()`；`request_player_move()` 在设置目标前拦截湖泊/山脉/边界外点击，不生成或替换移动目标，也不显示新的目标标记。
- **家族-部队页**：每位 NPC 贵族领队左侧新增人物美术，复用 `EncounterPortrait`/`UnitVisual`，通过部队 `leader_unit_id` 与 `UnitData.noble_id` 绑定。
- **百科-人物**：新增人物分类与“左列表 + 右详情”；收录存活 NPC 贵族，展示真实美术、身份/爵位、家族、王国、家族封地（明确家族所有）与所属部队。
- **百科-地点**：改为筛选栏 + 地点列表 + 详情三栏；城镇/城堡/村庄勾选筛选默认全选；列表条目复用 `SettlementIcon` 建筑美术，整行按钮统一交互。
- **百科-王国/家族**：徽章改为按钮内部 `icon`，点击徽章、名称或空白区域均选中同一条目。
- **百科整体尺寸**：按视口约 88% 宽高放大并保留边距，列表与详情区域同步扩大。

### 验证

- `encyclopedia_ui_test`：人物列表/详情、地点筛选与空状态、建筑缩略图、王国/家族按钮图标，全部通过。
- `world_map_click_passability_test`：湖泊/边界外点击不产生移动反馈且保留原目标，合法点击正常移动，全部通过。
- 回归通过：`party_intent_hover_test`、`world_map_milestone6_test`、`family_panel_ui_test`、`stage13_world_map_ui_test`、`main_map_info_test`、`player_pursuit_encounter_test`、`settlement_interaction_test`、`milestone1_test`。

### 文档

- 更新 `World_Map_System.md` 3.1.1/3.3/4.1 与状态表。
- 重写 `Encyclopedia_System.md`。

---

## 2026-11-30 · 大地图村庄名称底板左侧留白修复

### 变更

- **`SettlementNameTag`**：删除特产图标引入的左侧等宽占位节点（`SettlementSpecialtySpacer`）。原先该占位用于平衡右侧图标，但使底板左边缘到徽章多出“占位宽 18 + HBox 间距 8”的空白。移除后整行（徽章 + 名称 + 特产图标）由 `HBoxContainer` 居中，底板随内容收紧；有特产图标时 `set_screen_position()` 将标签右移 13px（`(图标宽 + 间距) / 2`），抵消重新居中造成的位移，使徽章、名称与图标的屏幕位置不变，仅底板左边收紧并贴合徽章。其他建筑与交互不变。

### 验证

- 待运行 `stage13_world_map_ui_test`（名称标签底板尺寸/居中、徽章与名称排列）。

### 文档

- 更新 `World_Map_System.md` 16.1。

---

## 2026-11-30 · 系统界面布局优化与背包物品贴图

### 变更

- **王国家族板块**：家族旗帜改为条目按钮自身图标，不再作为独立控件；点击旗帜、名称、简略信息或空白区域均选中同一家族。
- **王国政策板块**：改为左列表（图标、名称、启用状态）＋右详情（图标、名称、完整描述、效果、状态、启用/禁用按钮）；状态切换后保持当前选中政策。
- **王国外交板块**：改为左列表（旗帜、名称、统治家族、外交状态）＋右详情（名称、旗帜、统治家族、国王、成员家族、当前关系与预留操作区）；外交状态始终以文字展示，不依赖颜色判断。
- **系统窗口尺寸**：新增 `MapUiKit.fit_panel_size()` / `center_panel()`，王国、部队、背包、家族、事件中心、市场、酒馆、雇佣兵界面按视口约 78–86% 尺寸居中显示，并始终保留 24 像素边距；沿用容器与滚动区域布局。
- **背包物品贴图**：条目左侧显示 40×40 图标；图标按 ID 从 `EquipmentConfig.icon_texture_path` / `ItemConfig.icon_texture_path` 读取，缺失时不显示；马匹按 `MountInstanceData` 的毛色与马鞍合成缩略图；统一经 `TextureRegionUtils.get_square_icon_texture()` 等比缩放，不改变点击区域。
- **新增图标**：晋升凭证、铁剑；其余装备复用现有头盔、盾牌、罩袍、弓与马匹美术。

### 验证

- `kingdom_system_test`：家族旗帜位于按钮内、政策左右切换与状态同步、外交左右切换与状态同步、选中项不被状态刷新重置，全部通过。
- `town_market_ui_test`：背包全部显示物品均有贴图、马匹条目使用缩略图、窗口存在，全部通过。
- 回归通过：`party_panel_test`、`party_economy_ui_test`、`family_panel_ui_test`、`event_center_test`、`mercenary_system_test`、`stage13_tavern_test`、`stage13_world_map_ui_test`、`stage13_prisoner_ui_flow_test`。

### 文档

- 更新 `Political_Hierarchy_System.md`（王国三板块布局与窗口尺寸）、`Inventory_Economy_System.md`（背包贴图与图标来源）、`Current_Status.md`。

---

## 2026-11-30 · 王国系统界面：家族 / 王国政策 / 外交

### 新增

- **大地图入口**：顶栏新增「王国」按钮，仅当玩家家族所属王国有效时启用；状态由 `WorldContext.get_player_kingdom()` 实时判断，加入/退出王国、建立王国与王国失效后自动更新。
- **王国系统覆盖层** `KingdomPanel`：顶部展示王国名称、统治家族旗帜、国王与成员家族数量；「家族 / 王国政策 / 外交」三板块默认进入家族，切换不关闭面板。
- **家族板块**：成员家族列表按徽章/名称/领袖/统治或附庸身份动态生成，默认优先玩家家族；右侧实时读取基本信息、家族封地（`owner_house_id`）与各贵族部队兵力/状态，空数据有明确空状态。
- **王国政策**：新增 `KingdomPolicyConfig` 与 `Data/Kingdoms/Policies/*.tres`（3 条测试政策）；启用状态保存在 `KingdomData.policy_states`，读取缺失时回退配置默认值；`KingdomManager.set_policy_enabled()` 为唯一写入口并广播 `EventBus.kingdom_policy_changed`。
- **外交**：`KingdomData.allied_kingdom_ids` 与 `declare_alliance()` / `end_alliance()` / `are_allied()`；`get_diplomatic_status()` 统一返回和平/战争/结盟（战争优先）。外交板块只展示其他有效王国，不展示自身。

### 变更

- `KingdomData.to_dict()` / `from_dict()` 增量保存 `allied_kingdom_ids`、`policy_states`；旧存档缺失时为空表，不升级 Schema。
- `declare_war()` 解除双方既有结盟，保持战争/结盟互斥；`KingdomManager.validate()` 增加结盟对称与冲突校验。
- 顶栏右侧容器宽度调整为 600，容纳新增入口并保持 1280 宽度下不与居中昼夜窗口重叠。

### 验证

- 新增 `kingdom_system_test.tscn`：入口禁用/解锁/重新禁用/建立王国解锁、三板块数据、政策切换与序列化、外交三态、关闭不改变镜头与世界时间、旧存档字段回退，全部通过。
- 回归通过：`main_map_info_test`、`family_panel_ui_test`、`encyclopedia_ui_test`、`political_hierarchy_test`、`world_map_layout_test`、`identity_startup_test`、`milestone1_test`。

### 文档

- 更新 `Political_Hierarchy_System.md`（王国系统界面、结盟接口、持久化）、`01_Core_Architecture.md`（政策信号）、`CLAUDE.md`（任务导航）、`Current_Status.md`。

---

## 2026-11-30 · 家族部队初始随机散布与大地图折叠日志显示最近 10 条

### 变更

- **家族部队初始分布**：`WorldInitializer` 不再按固定偏移排列家族部队；以所属家族驻地地点为圆心，在 120–320 世界像素环形区域内随机角度/随机距离取点。候选点校验 `WorldTerrain.is_passable()`、距任意建筑中心 ≥ 100、与已布置部队及玩家出生点间距 ≥ 70；随机 32 次失败后走确定性环形兜底，最终回退到可通行安全点。
- **不变项**：家族归属、部队编制、AI 类型、巡逻任务、移动速度与玩家出生点均未改变；读档不调用初始化，旧存档位置保持不变。
- **折叠日志**：大地图左下角 `WorldLogPanel` 折叠态由“仅最新 1 条”改为“最近 10 条”；使用固定 10 个标签池节点（最新一条仍为 `WorldLogCollapsedText`），刷新只更新文本与可见性；折叠高度按可见条数动态计算，可展开区域为所有可见日志文本矩形的并集。展开态数量、布局与交互不变。

### 验证

- `world_map_layout_test.tscn`：新增 51 支家族部队初始位置可通行、避开建筑、保持最小间距、位于所属驻地附近的断言；连续运行 5 次通过。
- `world_log_ui_test.tscn`：新增折叠态显示最近 10 条、窗口随新日志前移、第 11 条以前不显示的断言；通过。

### 文档

- 更新 `World_Map_System.md` 4.3、11.5、20.5 与 `World_Log_System.md` 4.1、6。

---

## 2026-11-28 · 村庄经济升级：特产、动态库存、比例价格、每日补货与牲畜宰杀

### 变更

- **价格体系**：`MarketGoodsConfig` 改为村庄标准价 + 紧缺/富足区间，购买价只按“当前库存 ÷ 动态上限”四段平滑插值，钳制配置区间、不随机；城镇仍用静态 `buy_price`，收购价全局静态。面包/草料/木材/猪/肉/鱼/铁/盐/马共 9 种商品数值按需求表写入 `.tres`。
- **特产**：新增 `VillageSpecialtyConfig` 与 `Data/Settlements/village_specialties.tres`，按稳定 `map_key` 配置 35 个村庄的特产；`SettlementData` 新增 `map_key`，旧存档按显示名回退补齐。村庄商品 = 基础保底 + 本村特产 + 关联产出。
- **动态库存**：上限 = `floor((base_floor_per_100_households + stock_cap_per_100_households) × households ÷ 100)`；面包保底 100/百户、草料 50/百户；取消目标库存、户数系数、日内缓慢恢复与恢复进度。
- **每日补货**：每日 00:00 按上限 25% 补货（至少 1、不超过剩余空间、单日一次、跨日补算）；暂停与 `DESTROYED` 村庄不补，破坏后保留库存。
- **猪与肉**：猪使用通用 `ItemInstanceData` 非堆叠实例，市场/背包逐件交易；猪特产的 `associated_item_id = "meat"` 使肉独立出现在同村市场（独立库存/上限/价格/补货）。
- **牲畜宰杀**：新增 `SlaughterManager`，背包面板可宰杀猪或马，移除具体实例并获得 20 单位肉；确认文案与按钮按需求实现，失败恢复实例。
- **小数金币**：`PlayerProfile.gold` / `PartyData.gold` 改为 `float`，新增 `GoldUtils` 统一两位小数、比较与显示；交易总额、日志、UI 与存档全部改为小数。
- **交易**：`execute_player_trade()` / `execute_npc_trade()` 新增 `purchase_item_instance_ids` / `sale_item_instance_ids`；旧式数量传参会转换为实例；失败回滚覆盖商品实例。
- **大地图 UI**：村庄名称标签右侧显示特产图标（UI 层、忽略点击、左侧等宽占位保持名称/旗帜中心不变）。
- **存档**：Schema v10 → v11；市场新增 `item_instances`，地点新增 `map_key` / `economic_state`，金币改为小数；删除 `recovery_progress`。旧存档补默认值，不重置库存、不补发补货。

### 验证

- 重写 `village_stock_test`，更新 `market_manager_test`、`town_market_ui_test`、`ai_supply_purchase_test` 与 Schema v11 相关断言。
- **未运行**：本轮环境没有可用的 Godot 可执行文件，测试未实际执行。

### 文档

- 更新 `Inventory_Economy_System.md`、`Settlement_System.md`、`Save_System.md`、`Current_Status.md`。
- 同日早先的“村庄保底库存、库存上限、缓慢恢复与每日产出”条目已过时，仅作历史记录保留。

---

## 2026-11-28 · 村庄保底库存、库存上限、缓慢恢复与每日产出（已过时）

### 变更

- **村庄库存机制**：`MarketManager` 新增村庄库存目标、上限、日内缓慢恢复与每日 00:00 产出；面包目标 100、草料目标 50，由 `Data/Market/*.tres` 配置。
- **上限与户数**：`SettlementData` 新增 `households`；上限 = 目标 + ceil(户数 × 系数)。新游戏暂以人口作为户数占位，户数变化只重算上限，不清空库存。
- **恢复与产出**：`WorldSimulation` 每 tick 调用 `MarketManager.tick_village_stock()`。缓慢恢复按单位/游戏日连续累加；每日产出按缺口 30% 补充（至少 1、单日一次、跨日补算、暂停不结算）。
- **交易**：玩家购买仍受实际库存限制；出售给村庄时超出上限的部分不进入库存，玩家按原规则获得金币；交易价格查询统一走 `MarketManager.get_buy_price()` / `get_sell_price()`。
- **特产**：`SettlementData.village_specialty_item_ids` 按地点指定特产；目标/上限与购买价倍率来自 `MarketGoodsConfig`。当前默认无特产，具体数据待配置。
- **存档**：新增 `households`、`village_specialty_item_ids`、`daily_production_day`、`recovery_progress`；均为安全默认增量字段，不提升 Schema（仍为 v10）。旧存档读档后首个 tick 以当前日为产出起点，不补发历史产出。

### 验证

- 新增并通过：`village_stock_test`（初始库存/目标/上限、户数变化、购买与库存不足、缓慢恢复、每日产出与单日去重、旧存档起点、出售上限、特产价格、序列化）。
- 回归通过：`market_manager_test`、`save_migration_test`、`save_persistence_test`、`town_market_ui_test`、`settlement_interaction_test`、`ai_supply_purchase_test`。
- `--import` 无脚本错误。

### 文档

- 更新 `Inventory_Economy_System.md`、`Settlement_System.md`、`Save_System.md`、`Current_Status.md`。

---

## 2026-11-27 · 2 级头盔样式 5 停用与多拉曼贵族专属头盔

### 变更

- **2 级头盔随机池**：从 `appearance_config.tres` 移除样式 5；随机、初始化与刷新装备不再生成该样式，1/2/3 级其他样式不变。样式 5 美术资源按要求保留，不参与随机。
- **家族文化字段**：`FamilyConfig` 新增静态 `culture_id`，18 个 `Data/Families/*.tres` 按王国民族补齐（多拉曼/布吉多/洛里斯/蒙卡）；只服务外观映射，不进入存档。
- **多拉曼贵族头盔**：`AppearanceConfig` 新增 `noble_culture_helmet_texture_paths` 映射，当前 `CULTURE_DORAMAN` → `头盔_3级_多拉曼盔.png`；`WorldContext` 注册只读文化解析器，`UnitVisual` 对贵族单位替换头盔并隐藏原缨饰。
- **优先级**：国王盔 > 贵族文化盔 > 普通外观头盔 / 装备 `HEAD`；覆盖不写入 `appearance`、装备或存档，旧存档重建表现即可生效。
- **范围隔离**：多拉曼普通士兵、其他文化贵族、其他等级头盔与缨饰规则不变。

### 验证

- 新增并通过：`noble_helmet_appearance_test`（多拉曼贵族/玩家贵族/普通士兵/洛里斯贵族/国王优先级/2 级随机池）。
- 更新并通过：`family_appearance_test`、`king_helmet_appearance_test`。
- `--import` 无脚本错误。

### 文档

- 更新 `Unit_System.md` 第 10 节。

---

## 2026-11-27 · 家族领地所有权、17 家族贵族初始化与政治体系核定

### 变更

- **领地只归属家族**：`SettlementData` 删除 `owner_noble_id` / `owner_lord_id`，`owner_house_id` 成为唯一所有权权威；`has_owner()`、序列化、地点面板、百科、家族面板、阵营查询、AI 征召统一只读该字段。
- **迁移**：旧存档个人所有者读档时由 `WorldContext._migrate_political_data()` 解析为贵族所属家族并清空，仍为空时回退视觉家族 `family_id` → `banner_id`；不提升 Schema（仍为 v10）。
- **征召授权**：`FiefRecruitmentManager.is_authorized_owner()` 改为 `noble.house_id == settlement.owner_house_id`，同家族领袖、男爵、骑士与普通成员权限一致；村庄场景 UI 与 AI 只复用该接口。
- **17 家族贵族初始化**：`WorldInitializer._family_specs()` 显式声明 17 家族的贵族名单、爵位、领袖与领地，共 51 名 NPC 贵族、51 支家族部队、59 处家族领地；每位贵族独立指挥一支部队，不再一家族一贵族。
- **六方势力名称**：伯克纳王国、弗拉尼王国、洛里亚克王国、泰纳伯公国、瓦勒蒙联盟、瓦伊拉伯国；统治者统一显示为国王/统治者称号，爵位字段按配置保留。
- **地名修正（仅 3 处）**：埃克托城镇 → 埃克托尼亚、埃克托村 → 埃克托、贝特努城堡 → 贝特努要塞；Settlement ID、坐标、类型与美术不变。
- **表现与查询**：地点面板显示所有者家族；百科地点/家族详情只按家族所有者展示；部队与建筑阵营关系只由 `owner_house_id` 推导。

### 验证

- 更新并通过：`political_hierarchy_test`（6 王国、17 家族、51 NPC/52 含玩家、56 部队、59 领地、17 领袖与 6 国王姓名、同家族征召、存档 52 名贵族、领袖死亡选举）、`world_map_layout_test`（52 贵族/56 部队/117 实体、3 处改名、59 所有权）、`fief_adventurer_system_test`、`fief_adventurer_ui_test`、`noble_adventurer_recruitment_test`、`family_panel_ui_test`、`encyclopedia_ui_test`、`identity_startup_test`、`identity_faction_relation_test`、`event_center_test`、`player_faction_relation_ui_test`、`lord_ransom_test`、`milestone1_test`、`milestone1_restart_test`。
- `--import` 无脚本错误。

### 文档

- 更新 `Political_Hierarchy_System.md`、`Settlement_System.md`、`Fief_Recruitment_System.md`、`Lord_System.md`、`Adventurer_Recruitment_System.md`、`Save_System.md`、`World_Map_System.md`、`AI_System.md`、`Encyclopedia_System.md`、`01_Core_Architecture.md`、`02_Development_Roadmap.md`、`Current_Status.md`、`Known_Issues.md`。

---

## 2026-11-27 · 身份选择立绘展示优化与埃克托立绘接入

### 变更

- 移除左侧详情立绘区域的背景底色、边框与装饰轮廓，贴图直接融入描述区。
- 无立绘资源时整块隐藏立绘区域，不再显示「暂无立绘」占位文本或空白框。
- 立绘展示范围扩大至约 1.5 倍（宽 198、高 156–252），仍限制在左侧描述面板右下角、加成栏上方。
- 立绘统一按可用区域等比缩放并水平/垂直居中：超出缩小、小图放大到展示区上限，保持原始比例、不拉伸、不裁剪主体。
- `identity_visual_config.tres` 接入「埃克托家族次子」专属立绘，选择多拉曼 → 贵族 → 埃克托家族次子时展示，悬浮预览与离开恢复同步。

### 验证

- 更新 `identity_selection_ui_test`：埃克托立绘映射与切换、无立绘时隐藏整块区域且无占位节点、立绘无背景与边框、约 1.5 倍展示尺寸、等比缩放模式、位于加成栏上方且不与描述文本重叠。

### 文档

- 更新 `Identity_Selection_System.md`。

---

## 2026-11-27 · 身份选择左侧详情贴图展示

### 变更

- 新增 `IdentityVisualConfig` 与 `Data/Identity/identity_visual_config.tres`，按文化/身份 ID 映射左侧详情贴图；UI 不硬编码贴图路径。
- 身份选择左侧描述区右下角新增固定贴图区域，位于加成栏上方；描述滚动区预留右侧宽度，贴图保持原始比例，长文本不会与贴图重叠。
- 未配置贴图的选项显示统一「暂无立绘」占位；三个文化已接入现有身份选择标签贴图，身份贴图暂未提供。
- 仅调整选择界面布局与表现，不修改文化/身份加成、阵营、出生点、初始化或存档逻辑。

### 验证

- 扩展 `identity_selection_ui_test`：映射加载、文化贴图随默认/悬浮/恢复切换、身份占位、贴图位于加成栏上方且不与描述文本重叠、比例模式、1280×720 布局。
- 运行并通过 `identity_selection_ui_test`；`identity_select_probe` 截图确认文化层与身份层布局。

### 文档

- 更新 `Identity_Selection_System.md`。

---

## 2026-11-27 · 开局阵营归属规则重整与独立家族身份

### 变更

- `IdentityDefinition` 新增 `independent_house`；`validate()` 要求独立家族必须启用家族系统并由家族领袖开局。
- `vaila_leader.tres` 标记 `independent_house = true`：瓦伊拉家族领袖不再被注册为 `KINGDOM_VAILA` 国王，家族保持 `kingdom_id` 为空，世界为 5 个王国 + 独立瓦伊拉家族。
- `WorldInitializer` 在独立家族身份下跳过对应统治家族的王国注册；其余身份仍建立六方势力。
- 确认开局阵营关系统一走 `FactionManager.get_player_relation_for_house/party/settlement/kingdom`：贵族继承所属王国的成员家族、部队与有主建筑；敌国按正式战争传播；平民仅玩家本人同阵营；未知与无主默认中立，文化/出生点/名称/视觉旗帜不参与判定。
- 无主建筑保持中立（仅 `owner_house_id` 决定政治归属）；未新增阵营缓存或默认绿色兜底。

### 验证

- 新增 `Tests/SystemTests/identity_faction_relation_test.tscn`：六个身份的家族/王国/部队/建筑关系、敌国战争传播、瓦伊拉独立不卷入他国战争、文化不产生同阵营、大地图部队外环与建筑底板统一刷新。
- 更新 `identity_startup_test`：瓦伊拉领袖为独立家族、5 个王国、读档保持非国王身份。
- 运行并通过 `identity_startup_test`、`identity_faction_relation_test`。

### 文档

- 更新 `Identity_Selection_System.md`、`Political_Hierarchy_System.md`、`Current_Status.md`，新增决策 D175 并在 D174 标注瓦伊拉旧结论已修订。

---

## 2026-11-27 · 新游戏身份选择接入实际开局

### 变更

- `IdentityDefinition` 新增 `spawn_location_id`、`family_id`、`family_system_enabled`、`starts_as_house_leader`、`starting_rank`，并在 `validate()` 中约束贵族/平民配置；六个正式身份 `.tres` 补齐出生点与家族数据。
- `WorldInitializer.create_new_world(context, identity = null)` 成为唯一开局装配入口；空身份回退 `IDENTITY_EKTOR_SECOND_SON`。玩家部队在身份地点附近生成并通过 `WorldTerrain` 收敛到可通行位置。
- 贵族身份加入现有正式家族（埃克托/丁达尼/瓦伊拉），创建玩家贵族并设置爵位；非领袖身份效忠原 NPC 领袖；瓦伊拉领袖接管家族并成为瓦伊拉国王。平民身份不创建 `HOUSE_PLAYER` 与贵族记录，玩家部队无家族旗帜。
- 世界初始化不再注册测试玩家家族或北境巡逻队，彻底移除青禾村与北境村；初始地点 61、部队 22、正式家族 17，旧世界确认所有权保留 7 处。
- `WorldContext` 新增 `player_identity_id/category_id/culture_id/identity_name`，写入存档可选字段；读档恢复身份，平民不会被旧贵族兜底逻辑补成贵族。Schema 保持 v10。
- `GameManager.start_new_game()` 解析并校验身份/类型/文化，写入会话字段后传入世界初始化；读档与进入世界时同步身份字段。
- 大地图玩家信息对平民身份显示“身份：<名称>（无家族）”；家族面板与家族入口在无家族时显示空状态。

### 验证

- 新增 `identity_startup_test`；更新 `world_map_layout_test`、`political_hierarchy_test`、`fief_adventurer_system_test`、`family_panel_ui_test`、`fief_adventurer_ui_test`、`noble_adventurer_recruitment_test`、`player_faction_relation_ui_test`、`encyclopedia_ui_test`、`battle_reinforcement_test`、`milestone1_test`、`milestone1_restart_test` 及移除巡逻队后的地图/遭遇/战斗测试。
- 运行并通过上述测试以及 `identity_selection_ui_test`、`save_persistence_test`、`milestone1_flow_test`、`main_map_info_test`、`settlement_interaction_test`、`world_map_move_target_test`、`party_panel_test`、`event_center_test`、`captivity_escape_test`、`lord_ransom_test`、`mercenary_system_test`、`world_log_ui_test`、`save_migration_test`、`ai_manager_test`、`family_appearance_test`、`main_menu_ui_test`、`stage13_village_candidates_test`。

### 文档

- 重写 `Identity_Selection_System.md` 的身份配置、开局调用链、数据写入者与存档说明；同步 `Political_Hierarchy_System.md`、`World_Map_System.md`、`Settlement_System.md`、`Party_System.md`、`AI_System.md`、`Save_System.md`、`Lord_System.md`、`01_Core_Architecture.md`、`Known_Issues.md`、`Current_Status.md`，并新增决策 D174。

---

## 2026-11-27 · 新游戏文化/身份选择三级流程与瓦伊拉家族美术

### 变更

- 新游戏前置流程改为：文化选择 → 身份选择 → 最终身份路线预览 → 开始游戏；三级均在同一全屏场景内，点击选项只选定，必须点确认才推进。
- 新增 `CultureDefinition` 与 `Data/Cultures/*.tres`（多拉曼、布吉多、洛里斯），记录背景、天赋展示行与排序；`IdentityCatalog` 增加文化加载、校验与按文化过滤身份。
- `IdentityDefinition` 新增 `culture_id` 与 `bonus_lines`；身份数据改为 6 条路线（每文化贵族/平民各一），旧通用身份配置移除。
- `identity_select.gd` 重构为左右分区：左侧名称/类型/可滚动背景/独立加成面板，右侧纵向选项；悬浮只预览左侧，不改变选中项；底部路线预览实时显示「文化 → 类型 → 身份」；逐级退回保留选择。
- `GameManager.start_new_game()` 新增可选 `culture_id` 参数与 `player_culture_id` 会话字段；仍不进入存档、不改变世界初始化。
- 新增瓦伊拉家族独立美术目录 `Art/正式人物美术/瓦伊拉家族风格美术/`（旗帜、主/副罩袍、缨饰、长矛、盾牌），复制玩家家族风格但不复用路径；`family_vaila.tres` 接入资源。

### 验证

- 重写 `identity_selection_ui_test` 覆盖配置、悬浮/点击/确认/退回、路线预览、ID 传递与瓦伊拉美术路径；更新 `identity_select_probe` 覆盖三级页面与 1280×720。
- 已运行 `--import` 刷新瓦伊拉新资源，并通过：`identity_selection_ui_test`、`main_menu_ui_test`、`milestone1_flow_test`、`world_map_layout_test`、`family_panel_ui_test`。已运行 `identity_select_probe`，检查 1920×1080 与 1280×720 截图：三级页面无裁切，描述区独立滚动且加成面板固定可见，预览路线缩进对齐。

### 文档

- `Identity_Selection_System.md` 重写；`Current_Status.md` 同步当前流程与测试状态。

---

## 2026-11-27 · 大地图日志折叠、玩家宣战与阵营视觉反馈

### 变更

- `WorldLogPanel` 新增可选折叠态：大地图默认只显示最新事件文本，隐藏底板/标题/滚动条；点击文本展开，点击其他区域折叠；村庄共享面板保持完整显示。折叠态面板不拦截地图输入，展开态拦截自身区域。
- `FactionManager` 新增以玩家为中心的统一关系接口 `PlayerRelation`（`get_player_relation_for_house/party/settlement/kingdom`）与 `declare_player_hostility_against_party/house`；玩家家族关系委托该接口，AI/遭遇/战斗/百科自动获得同一结果。
- 玩家主动攻击成功创建战斗后触发宣战：目标家族敌对；目标属于王国时整个王国及其成员家族、建筑敌对；玩家未加入王国也生效。玩家已有王国时同步建立正式王国战争。
- 个人宣战记录保存到已有 `SaveData.factions`（`player_hostile_house_ids` / `player_hostile_kingdom_ids`），增量字段、不升级 Schema。
- 新增 `EventBus.faction_relations_changed`；`KingdomManager` 在宣战/停战/附庸变化时广播，大地图据此批量刷新。
- `PartyIcon` 增加持续阵营外环：玩家蓝、同阵营绿、敌对红、中立无；沿用原蓝色外环的半径/线宽/正圆绘制，不影响尺寸、旗帜、悬浮与点击。
- `SettlementNameTag` 增加阵营底板颜色：同阵营绿色半透明、敌对红色半透明、中立保持黑色半透明；不改变底板尺寸、透明度基准、文字与建筑美术。

### 验证

- 已运行并通过：`player_faction_relation_ui_test`（新增）、`world_log_ui_test`、`faction_vision_test`、`faction_bandit_hostility_test`、`political_hierarchy_test`、`party_attack_confirmation_test`、`party_dialogue_test`、`world_map_milestone6_test`、`stage13_world_map_ui_test`、`ai_encounter_flow_test`。

### 文档

- `World_Log_System.md`、`Political_Hierarchy_System.md`、`World_Map_System.md`、`01_Core_Architecture.md` 事件契约同步更新。

---

## 2026-11-27 · 大地图 UI 架构审查第一轮：覆盖层登记簿、百科与存档拆出

### 变更

- `world_map.gd` 移除 11 个 `_xxx_pause_active` 布尔与 28 处手动 `pop_pause` 调用，改为 `MapOverlayRegistry` 统一登记覆盖层可见性与暂停原因；`_has_open_modal` 改为登记簿查询，`_exit_tree` 统一 `release_all()`。
- 新增 `Scripts/UI/WorldMap/map_overlay_registry.gd`、`map_ui_kit.gd`、`world_map_encyclopedia.gd`、`world_map_save_panel.gd`。
- 百科与存档面板的实现迁入独立组件；`EncyclopediaPanel`、`SavePanel` 等节点名与根公开方法保持兼容，测试未改。
- `world_map.gd` 5562 → 4762 行；未改变存档结构、世界数据权威、UI 布局与交互规则。

### 验证

- 已运行并通过：`world_map_input_test`、`world_map_layout_test`、`world_map_battle_marker_test`、`world_map_move_target_test`、`world_map_milestone6_test`、`family_panel_ui_test`、`event_center_test`、`lord_ransom_test`、`settlement_interaction_test`、`party_dialogue_test`、`party_attack_confirmation_test`、`player_encounter_test`、`neutral_party_interaction_test`、`party_intent_hover_test`、`battle_occupancy_ui_test`、`stage13_world_map_ui_test`、`stage13_tavern_test`、`town_market_ui_test`、`party_economy_ui_test`、`world_log_ui_test`、`captivity_escape_test`、`fief_adventurer_ui_test`、`player_battle_interaction_test`、`encyclopedia_ui_test`、`main_map_info_test`、`milestone1_test`。
- 已知既有失败（与本次无关）：`party_panel_test` 断言玩家移速字符串 “150”，当前初始化为 450。

### 文档

- `Encyclopedia_System.md`、`World_Map_System.md`、`Scene_System.md` 更新代码位置；新增 D173。

---

## 2026-11-27 · 部队旗帜最长边 60 → 48

### 变更

- `PartyMarkerStyle.flag_max_size` 60 → 48：有效旗帜（30×36）等比放大到最长边 48，精灵实际尺寸 40×48（缩放 4/3）。
- 旗帜圆形遮罩仍取黑色描边内缘 16.25；局部半径随精灵缩放自动换算（12.1875），正圆、同心、无溢出等规则不变。
- `marker_radius` 18、`border_width` 2、`outline_width` 2.5、点击/悬浮区域与交互均未改变。
- `stage13_world_map_ui_test` 按需求断言 `flag_max_size == 48`；`encounter_dialogue_ui_test` 的放大上限恢复为 `marker_radius * 3.0`。

### 验证

- 已运行并通过：`stage13_world_map_ui_test`、`encounter_dialogue_ui_test`。

---

## 2026-11-27 · 修复部队标记圆形失真（AtlasTexture 图集 UV 导致旗帜遮罩变椭圆）

### 根因

- 旗帜遮罩 shader 把 canvas `UV` 当作有效贴图的 0–1 使用，但裁切后的旗帜是 `AtlasTexture`，`UV` 实际是整张图集的归一化坐标（实测 48×48 图集、30×36 有效区域：u≈0.188–0.813，v≈0.125–0.875）。
- 遮罩因此不再是半径 16.25 的正圆，而是约 52×43 世界像素的椭圆：横向覆盖整个黑色描边并溢出 36 像素圆形标记，视觉上表现为“圆形被拉伸/标记变成椭圆”。圆形底盘与描边本身一直由 `draw_circle`/`draw_arc` 在局部坐标绘制，没有被非等比缩放。

### 变更

- `map_flag_circle.gdshader` 新增 `use_local_circle` 模式：`vertex()` 用 `varying vec2 local_position` 传出画布局部像素坐标，`fragment()` 按显式 `circle_center` / `circle_radius` 裁剪；保留默认 UV 模式供地点徽章等既有调用。
- `PartyIcon` 的旗帜遮罩改用局部正圆模式：`circle_center = (0, 0)`，`circle_radius = get_flag_clip_radius() / flag_sprite.scale.x`；缩放后世界半径严格等于黑色描边内缘 16.25，与主体、黑色描边、玩家外圈、白色悬浮描边共用同一局部坐标系与圆心。
- 移除仅供旧 UV 模式使用的 `PartyMarkerStyle.get_flag_clip_uv_radius()`；`flag_max_size 60`、`outline_width 2.5`、`marker_radius 18`、点击/悬浮半径与交互逻辑均未改变。
- `stage13_world_map_ui_test` 改为断言局部正圆参数、遮罩世界半径、节点/父节点无非等比缩放，并补充 0.5x/1x/2x 相机缩放等比与半径基准检查。

### 决策

- D172：部队旗帜遮罩改用局部像素正圆；地点徽章同类问题记录为 KI546，本次不修改。

### 验证

- 窗口化像素探针（真实渲染 `PartyIcon`，透明背景，临时脚本已删除）：
  - 黑色描边包围盒：0.5x = 18×18、1x = 38×38、2x = 76×76，宽高比均为 1.000。
  - 1x 悬浮：黑色描边 38×38、白色悬浮描边 50×50，均为正圆且同心；白色描边外径约 25.8 世界像素。
  - 复现旧 UV 模式：不透明内容延伸到约 26 世界像素，黑色描边被旗帜覆盖，确认旧实现为椭圆溢出。
- 已运行并通过：`stage13_world_map_ui_test`、`encounter_dialogue_ui_test`、`main_map_info_test`、`world_map_layout_test`。
- 未修改建筑徽章，其同类图集 UV 遮罩问题记录为 KI546。

---

## 2026-11-27 · 部队旗帜放大与黑色描边向内加粗

### 变更

- `PartyMarkerStyle.flag_max_size` 52 → 60：部队圆形标记内部旗帜按裁切后有效贴图最长边等比放大，保持原始宽高比；不修改源美术文件。
- 旗帜圆形遮罩改裁到黑色描边内缘：新增 `get_flag_clip_radius()`（优先 `get_outline_outer_radius() - outline_width`，当前 16.25），`get_flag_clip_uv_radius()` 由其换算；旗帜填满圆内有效区域但不覆盖黑色描边。无描边时回退原边框内缘。
- 基础黑色描边 1.5 → 2.5，绘制圆心改为 `get_outline_outer_radius() - outline_width * 0.5`：外缘保持加粗前的 18.75（`marker_radius + BASELINE_OUTLINE_WIDTH * 0.5`），加粗只向圆内扩展；新增 `get_outline_outer_radius()` / `get_outline_inner_radius()` 作为统一几何入口。
- `marker_radius` 18、`border_width` 2、图标位置、点击半径 26、悬浮半径 30 与白色悬浮描边（3 像素，外侧 4 像素）均未改变；建筑与无关 UI 未修改。
- 无旗帜纹理的回退三角形改用 `get_flag_clip_radius()` 限制半宽。
- 测试：`stage13_world_map_ui_test` 新增外缘固定 / 向内加粗 / 旗帜裁剪不超过描边内缘 / 实际旗帜精灵等比与遮罩参数断言；`encounter_dialogue_ui_test` 的旗帜放大上限由 `marker_radius * 3.0` 放宽到 `* 3.5`（圆形底盘半径另有独立断言）。

### 决策

- D171：旗帜裁剪绑定黑色描边内缘，描边只向内加粗。

### 验证

- 已运行并通过：`stage13_world_map_ui_test`、`encounter_dialogue_ui_test`、`main_map_info_test`、`world_map_layout_test`。
- 未运行全项目测试，未做非 headless 视觉验收（旗帜放大观感与描边粗细仍需人工确认）。

---

## 2026-11-27 · 顶栏信息图标 2 倍、移速基准 30 与部队/建筑悬浮描边

### 变更

- 顶栏金币/移速/人数图标由 20×20 放大到 40×40，仍保持等比缩放与最近邻采样；文本字号不变，图标与数值间距 4→6，左侧区域加宽到 360，避免挤压时间与右侧入口。
- 大地图移速基准由 20 调整为 30：全体部队当前速度 ×1.5，NPC 原始速度统一 ×5/2（商队 200、巡逻 300、强盗 250、家族骑士 275），玩家单列为原始 450 / 有效 36；排序与统一倍率 0.08 不变。
- 部队圆形标记增加 1.5 像素黑色圆形基础描边；新增 `PartyIcon.set_hovered()` 切换 3 像素白色悬浮描边，位于基础描边外侧，两者同时保留。
- 建筑新增 `SettlementIcon.set_hovered()`：沿村庄/城镇/城堡原有几何边缘绘制 5 像素白色描边，不影响名称、家族徽章、布局与点击进入。
- 新增 `WorldMap._update_hover_outline()` 统一识别悬浮目标（部队优先，同一时刻只高亮一个），并用 `_settlement_icons` 注册地点图标；鼠标离开、模态 UI 或战斗切换时立即清除。
- `WorldMapDefinition.calibration_travel_hours` 由 8.6 改为 5.8；最近地点对行程约 5.8 游戏小时（现实约 11.5 秒）。旧存档仍按存档中的原始 `movement_speed` 读取。

### 验证

- 已运行并通过：`main_map_info_test`（三个图标 40×40、等比/最近邻、顶栏 1280/1920 不重叠、顶栏移速 36.0）、`stage13_world_map_ui_test`（黑色基础描边细于白色悬浮描边、部队/村庄/城堡悬浮与清除、单一目标、部队优先、缩放命中与点击判定不变）、`ai_manager_test`、`world_map_layout_test`（行程 5.76 游戏小时）、`world_map_move_target_test`、`world_map_input_test`（玩家原始 450）、`player_pursuit_encounter_test`、`milestone1_test`、`family_appearance_test`。

---

## 2026-11-27 · 全体部队移速基准由 12 调整为 20

### 变更

- 大地图移速基准由玩家等效 12 调整为 20。NPC 部队原有 `movement_speed` 统一乘以 5/3：商队 80→约 133.3、巡逻 120→200、强盗 100→约 166.7、家族骑士 110→约 183.3；商队 < 强盗 < 家族骑士 < 巡逻队的相对差异与排序不变。
- 玩家按需求单列：`PLAYER_MOVE_SPEED` 150→300，有效移速 12→24，不参与 5/3 换算。
- `WorldMapManager.WORLD_MAP_SPEED_SCALE` 保持 0.08；`PartyData.movement_speed` 仍保存原始速度，有效移速 = 原始速度 × 0.08。战斗/小场景 `UnitData.move_speed`、`StatCalculator`、时间流速、AI 与寻路算法均未修改。
- `WorldMapDefinition.calibration_travel_hours` 由 17.3 改为 8.6；最近地点对行程约 8.6 游戏小时（现实约 17.3 秒）。
- 旧存档按存档中的原始 `movement_speed` 读取，不按新常量重置。

### 验证

- 已运行并通过：`ai_manager_test`（速度常量与 AI 追击/巡逻/战斗行为）、`world_map_layout_test`（最近地点对行程约 8.65 游戏小时、统一倍率 0.08）、`world_map_move_target_test`、`world_map_input_test`（玩家 300 / NPC 换算后的原始速度）、`main_map_info_test`（顶栏显示 24.0 与 ALT 明细）、`player_pursuit_encounter_test`（追击接触）、`milestone1_test`（100 像素移动到达）、`family_appearance_test`（有效移速 = 原始 × 0.08）、`stage13_world_map_ui_test`（商队有效移速 10.7）、`world_map_milestone6_test`。

---

## 2026-11-27 · 大世界时间流速调整为 2 现实秒 = 1 游戏小时

### 变更

- `TimeManager.REAL_SECONDS_PER_GAME_HOUR` 由 6.0 改为 2.0；`GAME_MINUTES_PER_ELAPSED_SECOND` 由 10.0 改为 30.0。1x 下现实 2 秒 = 1 游戏小时、48 秒 = 1 游戏日；2x 仍按现有倍率翻倍，暂停仍为 0。
- 只改统一换算常量；`world_elapsed_seconds` 的 0.1 秒固定步长、暂停原因栈、倍率定义、日期/时间段显示、部队移动速度、经济系统均未修改。
- 直接依赖“1 游戏小时 = N 世界秒”的重复常量同步为 2：`CaptivityManager.SECONDS_PER_GAME_HOUR`、`WoundedHealingManager.SECONDS_PER_GAME_HOUR`、`OffscreenBattleConfig.settlement_interval_world_seconds`（默认值与 `Data/Combat/offscreen_battle_default.tres`）。
- 移动速度未改，最近地点对的现实行程不变（约 34.6 秒），游戏内行程由约 6 游戏小时变为约 17.3 游戏小时；`WorldMapDefinition.calibration_travel_hours` 同步为 17.3。
- 测试中的 6 秒/144 秒假定同步更新：`time_calendar_test`、`supply_manager_test`、`wounded_healing_test`、`offscreen_battle_hourly_test`、`world_map_layout_test`、`captivity_escape_test`。
- 跨读档仍只保存 `world_elapsed_seconds` 与倍率，日期/昼夜位置由新比例重新换算，不新增持久化字段。

### 验证

- 已运行并通过：`time_calendar_test`（含现实 1x/暂停/2x 累积实测）、`main_map_info_test`（昼夜 UI 与新比例同步、暂停/2 倍速/读档）、`world_map_layout_test`、`wounded_healing_test`、`offscreen_battle_hourly_test`、`captivity_escape_test`、`world_map_milestone6_test`、`stage13_world_map_ui_test`、`lord_ransom_test`、`mercenary_system_test`、`wounded_system_test`。
- `supply_manager_test` 仅保留既有 KI534 失败（“NPC 记录 1 份草料缺口”）；本次时间换算相关断言（跨日、跨 3 天补算）全部通过。

---

## 2026-11-27 · 顶栏昼夜滚动窗口

### 变更

- 新增 `Scripts/UI/WorldMap/day_night_clock.gd`：正方形 `Control` 遮罩（36×36，`clip_contents`），复用 `UI_昼夜.png`（96×48），以 96 像素为周期重复绘制；48→36 等比缩放、最近邻采样。
- `world_map.gd::_build_top_bar()` 在顶栏精确水平中心创建 `DayNightClock`；`WorldTimeLabel` 改为右对齐并紧贴窗口左侧，左右区域原有元素与功能不变。
- 映射唯一由 `TimeManager.world_elapsed_seconds` 换算：相位 = `fposmod(秒 / 144 - 0.5, 1)`；12:00 偏移 0、18:00 偏移 24、次日 00:00 偏移 48、06:00 偏移 72、次日 12:00 折回 0。`_update_time_ui()` 在世界时间/倍率变化与读档恢复后刷新。
- 不新增时间系统、不修改时间流速、不使用现实时间计时器；暂停时世界时间不变，窗口自然停住。
- `Docs/Systems/World_Map_System.md` 新增 4.5 节并更新 18.1 顶栏布局。

### 验证

- 已运行并通过：`main_map_info_test`（昼夜窗口正方形/居中/裁切/最近邻、12:00/18:00/00:00/06:00/次日 12:00、跨午夜连续、暂停停住、2 倍速同步、读档立即更新，以及原有顶栏与建筑面板权限用例）。

---

## 2026-11-27 · 大地图陆地/海洋/湖泊地表配色

### 变更

- `MapBackground` 新地图绘制改为三区地表：整块世界先铺海洋蓝（`#5a8fae`），再用 `WorldMapDefinition` 边界多边形覆盖草地绿（`#a8c483`），最后绘制比海洋更深的湖泊蓝（`#3c7396`）；海岸线深绿（`#2f7a4a`）、湖岸线深蓝（`#2a5675`）。
- 陆地网格纹理改为按边界多边形裁切后绘制（`Geometry2D.intersect_polyline_with_polygon`），只在陆地内部出现；海洋保持简洁。网格线段按定义/世界尺寸缓存。
- 道路颜色由浅灰调深（`#7a7469`），山脉填充/描边略微加深，保证在绿色陆地上仍清晰可辨。
- 旧存档尺寸不匹配时继续绘制原矩形草地、河流与道路，不改变旧地图观感。
- 只改绘制层：地图边界、湖泊多边形、地点坐标、道路连接、地形不可通行判定、移动与相机逻辑均未修改。

### 验证

- 已运行并通过：`world_map_layout_test`（尺寸/边界/湖泊/山脉不可通行、道路与时间标定）、`stage13_world_map_ui_test`（大地图场景加载、图标/旗帜/移速 UI）。
- 非 headless 临时探针截图核对：陆地、海洋、湖泊颜色像素分别为 `#a8c483`、`#5a8fae`、`#3c7396`；海岸线清晰、海洋无网格渗透；探针运行后已删除。

---

## 2026-11-27 · 大地图重建、六方势力与旗帜命名

### 变更

- 新增 `Data/WorldMap/world_map_definition.tres` 与 `Scripts/Config/world_map_definition.gd`：以参考图 1556×1323 为唯一依据，`reference_scale = 5` 推导 7780×6615 世界；保存 63 个地点（38 村庄/8 城镇/17 城堡）、46 条显式道路、46 点不规则边界、11 点湖泊、5 座旋转椭圆山脉、时间标定参数。
- 新增 `Scripts/Systems/WorldMap/world_terrain.gd`：40 像素 `AStarGrid2D`；边界外、湖泊、山脉不可通行（含 6 像素边距）；目标收敛、折线路径、直线通路检测、缓存与路径平滑。玩家与 NPC 共用。
- `WorldMapManager`：绑定地形后沿 A* 折线移动，终点变化超过 32 像素重算；无路时原地停止；`WORLD_MAP_SPEED_SCALE` 由 0.5 改为 0.08；旧存档/测试世界保持直线移动。
- `WorldContext`：`DEFAULT_WORLD_SIZE = 7780×6615`；按世界尺寸装配 `WorldTerrain`，尺寸与定义不一致时回退矩形边界；存档继续保存 `world_size`。
- `MapBackground`：新地图绘制浅色底、网格、绿色不规则边界与浅绿填充、灰色虚线道路、蓝色描边湖泊、灰色椭圆山脉；道路经 A* 绕行；旧尺寸继续走旧矩形草地/河流/道路绘制。
- `WorldInitializer`：地点与家族驻地按定义参考坐标生成；六方势力统治者/附庸/民族显式声明；每个 NPC 家族一名贵族、一支 `<简称>骑士` 部队；保留旧世界 9 处地点所有权，其余无主；征召/巡逻点/商队路线改用新坐标与最近可通行点。
- `KingdomData` 新增可选 `people_name`，仅读档缺失时为空，向后兼容。
- 旗帜资源统一为 `<家族>旗帜16_16.png`；新增 16 个家族的旗帜/罩袍/盾牌/缨饰/长矛正式美术目录；删除伯克纳旧 `Sprite-0002.png` 并改为 `伯克纳旗帜16_16.png`；修复伯克纳与克里卡旗帜引用；瓦伊拉暂无专属旗帜。

### 验证

- 重写 `world_map_layout_test`：世界尺寸、63 地点唯一/间距≥250/边界内且避开地形、46 道路端点有效、边界/湖泊/山脉不可通行、山脉绕行、无障碍直线、最近地点对约 6 小时、六方势力/18 家族/18 贵族/23 部队/9 处所有权、旗帜资源与命名。
- 已运行并通过：`world_map_layout_test`、`milestone1_test`、`milestone1_flow_test`、`political_hierarchy_test`、`faction_bandit_hostility_test`、`encyclopedia_ui_test`、`king_helmet_appearance_test`、`family_appearance_test`、`settlement_interaction_test`、`world_map_milestone6_test`、`main_map_info_test`、`world_map_move_target_test`、`battle_reinforcement_test`、`battle_side_result_test`、`encounter_dialogue_ui_test`、`ai_manager_test`、`ai_supply_purchase_test`、`player_pursuit_encounter_test`、`wounded_system_test`、`lord_ransom_test`、`mercenary_system_test`。

### 未决

- 道路移动加成、地图/地点实际观感的人工验收、瓦伊拉专属旗帜、塞洛斯要塞与巴达洛斯要塞旗帜。

---

## 2026-11-26 · 角色整体动态排序修正（替代 CanvasGroup 方案）

### 根因

- 画布 `z_index` 是全局排序键：同一角色内部部件使用不同负 z（右手武器 -10、身体 -50、左腿 -80），不同角色的部件会按绝对 z 交错，后排角色的武器可以压过前排角色的身体。
- YSort 只在相同 z 的节点之间按 Y 排序，无法覆盖不同相对 z 的部件；`CanvasGroup` 的子节点仍按各自 z 进入全局 z 分层，实测不能把整个角色合成一个排序单位（窗口像素探针：旧方案仍为后排武器盖住前排身体）。

### 变更

- `UnitActor`：移除 `VisualRoot` CanvasGroup，`UnitVisual` 恢复为角色根节点的直接子节点；新增 `apply_sort_rank()`、`get_sort_rank()`、`get_part_canvas_z()` 与 `SORT_Z_STRIDE = 72` / `SORT_Z_MAX_RANK = 54`。角色根节点按名次获得 `rank × 72` 的 z 波段，内部 `VisualLayers` 相对 z 完全不变。
- `BattleScene`：新增 `_update_character_sorting()`，每物理帧收集 `World/Characters` 下全部 `UnitActor`（含尸体），按权威 `BattleUnitState.battle_position.y` 升序排名；相同 Y 使用稳定节点名打破平局；初始生成与增援加入后立即重排。尸体位置冻结，但仍持续参与排序。
- 波段间隔 72 大于内部非影子层级跨度 70，保证“前排最低部件 > 后排最高部件”；不修改任何单件武器/装备的层级，也不新增逐 Sprite 排序逻辑。
- 正常移动、攻击、受击、倒地、尸体留存与淡出期间只有角色根节点 z 整体变化；淡出透明度仍只作用于完整角色子树，影子继续使用 `World/Shadows` 独立层。
- 测试：更新 `battle_corpse_visual_test`（前后/骑乘/尸体全部非影子部件两两层级断言、交叉移动翻转、波段间隔大于内部跨度、内部层级不变），并新增窗口像素探针 `Tests/_debug/sort_probe.tscn`：用真实骑乘/步兵模型比较“仅前排”和“前后同时可见”的画面，波段方案 0 处穿插，旧方案可复现 93 处穿插。

### 验证

- 已运行并通过：`battle_corpse_visual_test`（93 条断言）。
- 窗口像素探针 `sort_probe`：PASS（banded violations = 0，legacy violations = 93）。
- 已运行并通过：`battle_scene_test`、`player_control_test`、`milestone2_flow_test`、`melee_attack_timing_test`、`archer_scene_test`、`archer_battle_test`、`battle_reinforcement_test`、`battle_cluster_test`、`battle_formation_test`、`battle_result_delay_test`、`battle_retreat_test`。
- 既有失败（与本次无关）：`unit_visual_test` 的 4 条马前腿2/后腿2 idle 枢轴精确位置断言。

---

## 2026-11-26 · 死亡倒地尸体表现与完整角色动态层级

### 变更

- `UnitActor`：新增独立表现状态机 `CorpseState`（`NONE / FALLING / LINGERING / FADING`）。`play_death()` 不再立即 `queue_free`，而是播放倒地 → 留存 → 淡出后再清理；尸体期间 `_process` 只推进尸体计时，不接收移动/攻击/AI 状态；角色位置在死亡瞬间冻结，名称、生命条、选中圈隐藏，死亡叉号不再叠画在尸体上。
- `HumanVisual`：新增 `play_death_fall()` / `advance_death_animation()`，锁定死亡姿态并在 `UpperBody` 上平滑旋转/下沉；倒地期间取消攻击、受击动作与白闪，待机/跑动/受击动画不再覆盖。
- `HorseVisual`：新增 `play_death_collapse()` / `advance_death_animation()`，马身 rig 随骑手一同旋转、下沉并轻微压扁。
- `UnitVisual`：新增 `play_death_fall()`、`advance_death_animation()`、`capture_corpse_shadow_alpha()`、`set_corpse_alpha()`；淡出通过 `modulate.a` 覆盖完整视觉子树（人物、装备、武器、盾牌、马匹），独立影子按记录的基础透明度同步乘算，不使用共享材质。
- 新增 `CorpseConfig` Resource（`Data/Combat/corpse_config.tres`），集中提供倒地/留存/淡出时长；战斗场景加载一次并注入所有 `UnitActor`，避免多处硬编码。
- 完整角色动态排序：~~每个 `UnitActor` 新增 `VisualRoot`（`CanvasGroup`，z_index = 0）包裹整个 `UnitVisual` 子树，使人物、武器、装备与马匹作为一个原子绘制项按角色脚底 Y 参与 `World/Characters` 的动态排序~~。**（已过时：CanvasGroup 不会隔离子级 z，像素探针仍可复现后排武器压过前排身体；见上一条「角色整体动态排序修正」。）**
- `BattleScene`：加载尸体配置并传入 `UnitActor.setup()`；死亡处理仍只调用 `play_death()` 并从 `_actors` 移除，`get_actor_count()` 不含尸体，结算逻辑不变。
- 测试：新增 `battle_corpse_visual_test`（倒地持续且区别于受击、留存/淡出时长由配置驱动、淡出覆盖人物/武器/马匹/影子、清理无残留、尸体参与排序且位置稳定、尸体不参与战斗、结算不受影响、骑乘尸体、内部层级保持、朝向镜像、受击对照）。

### 验证

- 已运行并通过：`battle_corpse_visual_test`（88 条断言）、`battle_scene_test`、`player_control_test`、`milestone2_flow_test`、`melee_attack_timing_test`、`archer_scene_test`、`archer_battle_test`、`battle_reinforcement_test`、`battle_cluster_test`、`battle_formation_test`、`battle_result_delay_test`、`battle_retreat_test`。
- 既有失败（与本次无关）：`unit_visual_test` 的 4 条马前腿2/后腿2 idle 枢轴精确位置断言。
- 未验证：无头环境无法确认倒地重量感与淡出视觉效果；角色整体排序已由窗口像素探针验证，但正式战斗观感仍需人工验收。退出时 `resources still in use` 与既有战斗场景测试一致，仍为已知既有告警。

---

## 2026-11-26 · 近战攻击有效帧与受击反馈

### 变更

- `HumanVisual`：戳击阶段进度达到 `SPEAR_HIT_FRAME_RATIO = 0.6` 时发出一次 `attack_hit_frame`；新增受击动作（`UpperBody` 后仰/倾斜，按朝向镜像换算）、`cancel_attack_animation()` 与 `get_melee_hit_frame_time()`。
- `UnitVisual` / `UnitActor`：转发有效帧事件；`UnitActor` 新增 `play_hit_feedback()`、白闪强度衰减与 `attack_hit_callback`；`play_attack()` 返回是否成功启动动画。
- `UnitController`：近战攻击改为“出手时锁存目标/方向/伤害并进入冷却 → 有效帧回调中经 `CombatRules.is_attack_frame_valid()` 重新校验 → `apply_damage()` 结算”。每次攻击最多结算一次；有效帧前受击/死亡取消待结算攻击，有效帧后伤害不撤销；`PENDING_ATTACK_TIMEOUT = 0.6s` 兜底。
- 新增受击僵直 `STAGGER_DURATION = 0.24s` 与 `AIState.STAGGERED`：停止移动、不能启动新攻击，连续受击刷新不叠加，死亡优先；不修改基础属性。
- `apply_damage(amount, source, hit_direction)` 新增受击方向参数；只在真实扣血后触发白闪/受击动作/僵直。
- `Shaders/faction_tabard.gdshader` 扩展为统一士兵材质（`use_faction_color`、`flash_amount`）；每个 `UnitVisual` 使用独立材质实例，罩袍保留阵营材质并同步白闪，影子不参与。
- `EventBus` 新增 `unit_attack_started`、`unit_hit`、`unit_staggered`。
- 测试：新增 `melee_attack_timing_test`（前摇/戳击前半无伤害、有效帧一次结算、未命中无反馈、有效帧前后打断、僵直、连续受击、死亡优先、骑马白闪与材质隔离、受击方向、事件契约）；`battle_scene_test` / `milestone2_flow_test` / `player_control_test` 改为手动推进到有效帧；`combat_attack_rules_test` 适配受击僵直。

### 验证

- 已运行并通过：`melee_attack_timing_test`、`battle_scene_test`、`milestone2_flow_test`、`player_control_test`、`combat_attack_rules_test`、`unit_controller_test`、`archer_battle_test`、`archer_scene_test`、`battle_reinforcement_test`、`battle_formation_test`、`battle_cluster_test`、`battle_retreat_test`。
- 既有失败（与本次无关）：`unit_visual_test` 的 4 条马前腿2/后腿2 idle 枢轴精确位置断言；`battle_side_result_test` 的「玩家部队全员伤亡」与 `wounded_system_test` 的「玩家角色保持永久死亡规则」仍按玩家被俘规则接入前的语义校验。

---

## 2026-11-26 · 身份选择取消「完成选择」按钮

### 变更

- 删除二级身份页的 `CompleteSelectionButton` 及其点击处理；二级页只保留「返回」。
- 点击任意具体身份按钮立即进入最终确认页，不再经过任何中间确认按钮；流程改为：类别 → 具体身份 → 最终确认 → 开始游戏。
- 确认页「返回修改」改为回到一级类别页；类别与身份选择保留，再次点击具体身份直接重新进入确认页。
- 测试与探针同步：`identity_selection_ui_test` 新增「无完成选择/确认选择/下一步按钮」断言并改为即时确认流程；`identity_select_probe` 点击身份后直接截取确认页。

### 验证

- 已运行并通过：`identity_selection_ui_test`、`main_menu_ui_test`、`milestone1_flow_test`。
- 已运行非 headless `identity_select_probe`，检查 1920×1080 的类别/身份/确认页与 1280×720 的二级页截图：二级页无「完成选择」或「下一步」，只有身份按钮与「返回」。

---

## 2026-11-26 · 身份选择全屏化与最终确认

### 新增

- `Scenes/Identity/identity_select.tscn` + `Scripts/UI/Identity/identity_select.gd`：独立全屏身份选择场景，包含渐变/暖光背景、独立按钮样式、一级纵向类别、二级纵向身份与可滚动选项区。
- 最终确认页：按真实选择状态生成「类别 → 身份」完整路径，提供「返回修改」与「最终确认」两个纵向按钮。
- `SceneManager.IDENTITY_SELECT_SCENE`。
- 测试：重写 `identity_selection_ui_test` 覆盖全屏场景、纵向布局、确认路径与最终提交流程。

### 变更

- 主菜单「新游戏」不再在主菜单内弹出覆盖面板，而是切换场景；主菜单场景被释放，身份选择完全全屏独立。
- 删除 `Scripts/UI/MainMenu/identity_select_panel.gd`；`main_menu.gd` 只负责切换场景。
- ~~二级页「确认身份」拆分为「完成选择」与最终确认页的「最终确认」；「完成选择」只进入确认页，不创建世界或存档。~~（已被同日「身份选择取消完成选择按钮」取代：点击身份直接进入确认页。）
- 返回上下文：最终确认返回二级页并保留身份；二级返回一级时保留类别高亮，再次进入同一类别恢复身份；切换类别才清除具体身份。
- 确认路径改为由选择状态动态生成，为未来多层选择预留追加点。
- 身份 ID / 类别 ID 的会话级传递与「不改变初始化数据」保持不变，Schema 仍为 v10。

### 验证

- 已运行并通过：`identity_selection_ui_test`、`main_menu_ui_test`、`milestone1_flow_test`。
- 已运行非 headless `identity_select_probe`，检查 1920×1080 与 1280×720 下的一级/二级/确认页截图：全屏无主菜单残留、选项纵向、底部按钮未被裁切。

---

## 2026-11-26 · 新游戏身份选择

### 新增

- `IdentityDefinition`、`IdentityCategoryDefinition`（`Scripts/Config/`）与 `Data/Identity/Categories/*.tres`、`Data/Identity/Identities/*.tres`：类别/身份 ID、名称、背景故事、排序、启用开关。
- `IdentityCatalog`（`Scripts/Config/identity_catalog.gd`）：只读扫描默认目录注册配置，校验重复 ID、缺失类别与非法字段。
- `IdentitySelectPanel`（`Scripts/UI/MainMenu/identity_select_panel.gd`）：一级类别 + 二级身份的覆盖式选择面板，配置驱动生成按钮。
- `GameManager.player_identity_id` / `player_identity_category_id`：会话级身份选择结果；`start_new_game()` 新增两个可选参数。
- 测试：`identity_selection_ui_test`。

### 变更

- 主菜单「新游戏」不再直接调用 `GameManager.start_new_game()`，先进入身份选择；确认后才创建世界并进入大地图。
- 一级/二级返回、类别切换均清空具体身份选择；确认前不创建 `WorldContext`、不写存档。
- 身份选择不改变金币、装备、士兵、出生点或任何初始化数据，也不新增存档字段；`schema_version` 保持 v10。

### 验证

- 已运行并通过：`identity_selection_ui_test`、`main_menu_ui_test`。
- 未执行非 headless 视觉验收；故事区排版与长文本换行需人工确认。

---

## 2026-11-25 · 雇佣兵美术、独立招募、战败清理与玩家被俘

### 新增

- `CaptivityConfig`（`Scripts/Config/captivity_config.gd` + `Data/Combat/captivity_config.tres`）：俘虏每小时恢复点数、逃脱判定间隔/概率、逃脱保护时长。
- `CaptivityManager`（`Scripts/Core/World/captivity_manager.gd`）：玩家被俘状态、押送部队、俘虏按小时恢复、满血逃脱判定、逃脱落点、保护期、存档往返。
- `MercenaryRecruitPanel`（`Scripts/UI/WorldMap/mercenary_recruit_panel.gd`）：独立招募窗口，左侧列表 + 右侧复用 `UnitVisual` 的真实预览；预览单位 `create_detached_unit` 不进入仓储/部队。
- 大地图 `CaptiveStatusPanel`、`CaptiveTitleLabel`、`CaptiveCaptorLabel`、`CaptiveHpLabel`、`PlayerHpLabel`。
- `MercenaryData.appearance`：按 `mercenary_id` 稳定生成并持久化的外观快照。
- `AppearanceConfig` 雇佣兵字段：`mercenary_tier2_tabard_texture_path`、`mercenary_tier3_tabard_texture_path`、`mercenary_plume_config_ids`、`mercenary_plume_texture_path`。
- 测试：`captivity_escape_test`；扩展 `mercenary_system_test`、`stage13_tavern_test`。

### 变更

- 雇佣兵按 Tier 使用 `2级雇佣兵罩袍.png` / `3级雇佣兵罩袍.png`；固定 `tabard_variant = MERCENARY`、空 `family_id`、无家族长矛；仅 `mercenary_rogue_knight` 获得 `无赖骑士缨饰.png`。
- 酒馆“招募雇佣兵”不再嵌入地点面板，改为隐藏地点面板后打开独立界面；关闭后恢复城镇信息面板。价格、经验、坐骑与工资规则不变。
- 战斗结算完成后，`WorldContext` 移除无任何成员的非玩家部队，并清理目标/跟随/攻击意图引用；只剩伤兵的部队保留；玩家部队不删除。
- 玩家侧战败时，玩家角色不再按永久死亡处理，而是成为胜利方真实俘虏；原部队禁用但保留，镜头跟随押送部队，部队面板只读。
- 所有俘虏（含玩家）按世界时间独立恢复 HP，不占用伤兵治疗名额；玩家满血后按配置进行逃脱判定，成功后重建只含玩家角色的部队，并获得 2 游戏小时 AI 主动攻击豁免。
- 顶栏显示真实玩家角色 `current_hp/max_hp`；被俘/恢复/逃脱后实时刷新。
- `AIManager` 与 `EncounterManager` 接入 `CaptivityManager`，保护期内跳过 AI 主动攻击；玩家主动追击仍允许。
- `SaveData` 升至 v10，新增 `captivity`；`MercenaryData` 新增 `appearance`。

### 验证

- 已运行并通过：`captivity_escape_test`、`mercenary_system_test`、`stage13_tavern_test`、`milestone2_flow_test`、`battle_scene_test`、`player_control_test`、`save_persistence_test`、`save_migration_test`、`lord_ransom_test`、`political_hierarchy_test`。
- 未执行非 headless 视觉验收；雇佣兵预览排版、被俘面板与顶栏 HP 的实际观感需人工确认。

---

## 2026-11-25 · 地图操作、雇佣兵、装备管理与招募经济

### 新增

- `RecruitmentConfig`（`Scripts/Config/recruitment_config.gd` + `Data/Recruitment/recruitment_config.tres`）：普通招募价格、雇佣兵基础价/经验加价/坐骑加价、雇佣兵日薪来源、池增长/容量/流转/旅行、类型权重、NPC 招募参数。
- `MercenaryData`（`Scripts/Entities/Mercenary/mercenary_data.gd`）：全局雇佣兵记录与 `WAITING` / `STATIONED` / `TRAVELING` 状态。
- `MercenaryManager`（`Scripts/Core/World/mercenary_manager.gd`）：全局池初始化、每 12 世界小时增长、每酒馆 7 人容量、24 小时流转、2 小时旅行、酒馆分配、玩家与 NPC 原子招募、存档往返。
- `Data/Units/mercenary_archer.tres`、`mercenary_sergeant.tres`、`mercenary_mounted_sergeant.tres`、`mercenary_rogue_knight.tres`：Tier2/3 四类雇佣兵；无赖骑士无坐骑。
- `UnitData.is_mercenary` 与 `UnitData.can_manage_equipment()`；旧档按 `recruit_source == "tavern_mercenary"` 回填。
- `EventBus.party_arrived(party_id)`、`EventBus.mercenary_recruited(...)`。
- 大地图 `WorldPausedTip`：有效倍率为 0 时显示琥珀色“已暂停”。
- 酒馆“招募雇佣兵”列表与原子招募按钮；部队详情“装备管理”区、雇佣兵锁定提示。
- 测试：`mercenary_system_test`；扩展 `world_map_input_test`、`party_panel_test`、`stage13_tavern_test`。

### 变更

- 大地图左键改为单击/双击判定（0.28 秒、18 像素）：单击 1x、双击 2x，双击只下达一次移动/跟随；UI 控件点击不进入地图输入。
- 玩家部队真正到达移动/跟随目标时自动暂停；NPC 到达、移动途中、重新下达指令后的旧目标均不触发。
- 部队详情对普通士兵开放逐槽位换装/卸下；雇佣兵隐藏装备与坐骑管理，`UnitManager` 全部装备写入口拒绝雇佣兵。
- 普通招募统一价格：Tier1 = 5、Tier3 = 400；贵族冒险者初始战斗经验固定为 2 级。
- 工资调整为 Tier1/2/3 = 1/3/7；雇佣兵 Tier2 日薪 4、无赖骑士 9；经验与坐骑不改工资。
- 新游戏玩家金币 500 → 10000；旧存档不变、不补发。
- `WorldContext` 装配 `RecruitmentConfig` 与 `MercenaryManager`；`WorldSimulation` 每 tick 推进雇佣兵池；`SaveData` 升至 v9，新增 `mercenaries` 与 `UnitData.is_mercenary`。

### 验证

- 已运行并通过：`mercenary_system_test`、`world_map_input_test`、`party_panel_test`、`stage13_tavern_test`、`save_persistence_test`、`save_migration_test`、`unit_tier_wage_test`、`party_economy_ui_test`、`lord_ransom_test`、`political_hierarchy_test`、`fief_adventurer_system_test`、`fief_adventurer_ui_test`、`noble_adventurer_recruitment_test`、`main_map_info_test`、`unit_manager_test`、`unit_party_serialization_test`、`mount_instance_test`、`mounted_unit_test`、`ai_manager_test`、`player_party_expansion_test`、`world_map_move_target_test`、`world_map_layout_test`、`town_market_ui_test`、`event_center_test`、`stage13_prisoner_test`、`milestone1_restart_test`、`stage13_world_map_ui_test`、`world_map_milestone6_test`、`settlement_interaction_test`、`main_menu_ui_test`。
- 修复既有测试偏差：`player_control_test` 改为校验“阵亡 + 伤兵 = 全员且无存活者”；`milestone2_flow_test` 补上攻击确认与战后俘虏选择（不接收）流程。两项均已运行通过。
- 同时修复 `WorldMap._update_time_ui()` 在场景退出后收到速度信号时访问 viewport 的报错。
- 未执行非 headless 视觉验收；暂停提示、酒馆列表与装备管理区排版需人工确认。

---

## 2026-11-24 · 国王盔缨饰、酒馆独立出售与关押期赎买

### 新增

- `LordRansomConfig.captive_wait_hours_min` / `captive_wait_hours_max`（默认 3 / 12）：领主仍被玩家关押时的家族赎买等待。
- `LordRansomManager` 的 `CAPTIVE` 记录来源：扫描玩家俘虏列表登记 3–12 世界小时等待，生成 `家族赎买请求` 事件。
- `LordRansomManager.reject_captive_ransom()`：拒绝当前关押期请求，事件结束、领主继续被关押；同一关押周期不再请求。
- `EventReminder`（`Scripts/UI/WorldMap/event_reminder.gd`）：大地图右侧小型待处理提醒，只读取事件中心可操作事件数量。
- `TavernPanel.open_sale()` / `sell_requested`：嵌入酒馆点击出售时请求打开独立出售窗口。
- 测试：`lord_ransom_test` 扩展关押期接受/拒绝/出售失效/详情二次校验/存档往返/提醒；`stage13_tavern_test` 更新独立出售流程。

### 变更

- 国王盔生效时 `UnitVisual` 不创建 `Plume` 部件；身份失效后重建即恢复原缨饰，不修改外观/装备/存档数据。
- 出售俘虏改为独立 `PrisonerSalePanel`（同一 `TavernPanel` 类的独立窗口），不再嵌套在城镇左侧面板；关闭后恢复城镇信息，暂停原因不变。
- `EventDetailDialog` 根据事件 `decline_label` / `decline_ends_event` 显示“取消”或“拒绝”；关押期拒绝会结束事件。
- `EventFeed` 使用事件 `tag` 区分 `[赎回]` 与 `[赎买]`。
- 赎买/赎回事件来源互斥：出售先移除关押期记录，关押期校验要求领主仍在玩家俘虏列表；出售/释放/转移后旧事件立即消失。
- 存档 `ransoms` 新增 `source`、`captured_world_seconds`、`declined_world_seconds` 兼容字段，仍为 Schema v8；旧档缺失 `source` 按 `SOLD`。

### 验证

- 已运行并通过：`king_helmet_appearance_test`、`lord_ransom_test`、`stage13_tavern_test`、`main_map_info_test`。
- 未执行非 headless 视觉验收；独立出售窗口与右侧提醒的实际排版需人工确认。

---

## 2026-11-24 · 国王身份头盔与顶栏图标化

### 新增

- `AppearanceConfig.king_helmet_texture_path`：国王盔外观覆盖资源路径（`头盔_特殊_国王盔.png`）。
- `UnitAppearance.configure_king_helmet_override()` / `clear_king_helmet_override()` / `get_king_helmet_texture_path()`：表现层只读身份覆盖注册与查询。
- `WorldContext.is_king_unit()` / `is_king_noble()`：复用 `NobleData.is_king`、`HouseData.leader_noble_id`、`KingdomData.ruling_house_id` / `king_noble_id` / `is_active` 判断国王身份。
- 测试：`king_helmet_appearance_test`。

### 变更

- `UnitVisual` 头盔表现新增身份覆盖：仅在原本会显示头盔时替换为国王盔；不写入 `appearance`、装备、背包或存档，身份失效后重建即恢复。
- 大地图顶栏金币、移速改为“图标 + 数值”，新增部队人数条目；三者统一 20×20 图标、字号 15、间距与对齐。
- 顶栏悬浮事件改挂条目容器，图标与数值共同触发；新增部队人数悬浮明细（可战斗人数 / 伤员 / 俘虏）。
- 部队人数统计只读玩家部队成员与 `prisoner_unit_ids`，不新增缓存；`main_map_info_test` 同步更新。

### 验证

- 已运行并通过：`king_helmet_appearance_test`、`main_map_info_test`、`family_appearance_test`。
- 未执行非 headless 视觉验收；图标排版与国王盔观感目前由节点/贴图路径断言覆盖。

---

## 2026-11-24 · 贵族冒险者、NPC 冒险者招募与家族面板

### 新增

- `SettlementData.noble_adventurer_candidate` / `noble_adventurer_spawned`：每村 1 名贵族冒险者，独立于普通候选人上限。
- `AdventurerCandidateData.is_noble` / `mount_instance` / `unit_data`：贵族类型、自备战马实例与独立单位快照。
- `AdventurerRecruitmentManager.ensure_noble_candidate()`、`is_noble_recruit_authorized()`、`recruit_normal_candidates_for_party()` 与共享 `_recruit_candidate_into_party()`。
- `UnitManager.equip_detached_mount()`：为未注册候选人单位装备真实马匹实例。
- `EventBus.adventurers_recruited`：玩家/NPC 招募成功事实，携带按兵种数量。
- `Scripts/UI/WorldMap/family_panel.gd`（`FamilyPanel`）：家族入口、部队页、封地页、封地点击定位。
- `SettlementEconomyConfig.noble_adventurer_unit_config_id`（默认 `infantry_veteran`）。
- 测试：`noble_adventurer_recruitment_test`、`family_panel_ui_test`。

### 变更

- 贵族冒险者由 `FiefRecruitmentManager.is_authorized_owner()` 判断招募权限；所有权变更立即生效，非拥有者只能查看。
- 村庄场景将贵族人物按步行呈现，并单独生成 `HorseVisual`；不修改权威 `UnitData` 的骑乘关系，普通候选人接口与数量不变。
- `AIManager` 在采邑储备为 0 时转入 `ADVENTURER_RECRUIT`，通过统一管理器招募普通候选人；贵族不参与 NPC 招募。
- 大地图复用 `PartyIcon.show_floating_text()` 显示冒险者招募结果。
- 顶栏新增 `FamilyButton`，家族面板沿用 `PAUSE_REASON_UI_PANEL` 与现有暂停计数；部队/封地数据每次刷新从权威管理器实时读取。
- 存档新增兼容字段，不改变顶层结构，仍为 Schema v8；旧档不会重复生成贵族或战马。

### 验证

- 已运行并通过：`noble_adventurer_recruitment_test`、`family_panel_ui_test`、`fief_adventurer_system_test`、`fief_adventurer_ui_test`、`stage13_village_candidates_test`。
- 未执行非 headless 视觉验收；贵族人物/战马布局目前由位置与节点断言覆盖。

## 2026-11-24 · 五级战斗经验、俘虏价格与 NPC 领主赎回

### 新增

- `CombatExperience` 五级制：新兵 / 普通士兵 / 老兵 / 精锐 / 百战精锐，升级阈值 100/300/500/1000，累计最大 HP 加成 +0/+5/+15/+30/+50。
- 战斗经验来源：近战与远程有效伤害 +1，击杀额外 +10；未命中、0 伤害、目标已死亡不发放。
- `Scripts/Core/World/lord_ransom_manager.gd`（`LordRansomManager`）：出售登记、世界时间等待、赎回请求、接受/取消、失效恢复、存档。
- `Scripts/Config/lord_ransom_config.gd` 与 `Data/Lords/lord_ransom_config.tres`：等待 12–48 游戏小时、赎金 150–400 金币。
- `Scripts/UI/WorldMap/event_feed.gd`（`EventFeed`）与 `event_detail_dialog.gd`（`EventDetailDialog`）：大地图右侧纵向事件框与可操作事件详情。
- `EventCenter` 增加 `RANSOM` 类型与 `get_actionable_events()` / `get_event()`。
- `IdGenerator.RANSOM`；`UnitData.noble_id` 与 `mark_ransomed()`；`PartyData.leader_noble_id` 回填。
- 测试：`combat_experience_award_test`、`lord_ransom_test`、`save_migration_test`。

### 变更

- 俘虏价格改为按兵种 `UnitConfig.tier`：一级 5、二级 20、三级 60；NPC 领主统一 100，不按经验等级。
- `PrisonerTradeManager` 出售领主后调用 `LordRansomManager.on_lord_sold()`；`PartyManager.add_prisoner()` 拒绝已售出单位。
- 战斗伤害结算统一在 `UnitController.apply_damage()` 写经验；箭矢经同一回调，击杀经验只发给实际完成击杀者。
- `StatCalculator` 在最终属性中叠加等级 HP 加成；`UnitConfig` 每级成长归零，避免重复叠加。
- 存档升级到 Schema v8：`ransoms`、`UnitData.noble_id`、旧 1–10 级按 `ceil(old/2)` 折算并保留溢出经验。
- 大地图事件中心聚合赎回事件；右侧事件框显示可操作事件，无事件时隐藏；事件框本身不暂停世界。

### 修复

- 同一敌人死亡后继续受到伤害不再重复发放击杀经验。
- 事件待处理期间领主被再次出售或重新关押时，事件立即失效、弹窗自动关闭且不可领取。
- 家族或据点消失时，赎回流程终止并尽量让领主回到世界，避免永久停留在已出售状态。

### 验证

- 已运行并通过：`combat_experience_award_test`、`lord_ransom_test`、`save_migration_test`、`combat_experience_test`、`stat_calculator_test`、`unit_manager_test`、`unit_party_serialization_test`、`unit_tier_wage_test`、`stage13_tavern_test`、`save_persistence_test`、`political_hierarchy_test`、`event_center_test`。
- `unit_visual_test` 的马腿枢轴/贴图可见性断言仍失败，与本次改动无关。

---

## 2026-11-22 · 主界面信息栏、事件中心与百科重构

### 新增

- `Scripts/Core/World/event_center.gd`（`EventCenter`）：只读事件聚合层，确定性事件 ID，聚合封地/补给/伤兵/冒险者状态；任务入口保留但当前为空。
- `Scripts/UI/WorldMap/event_center_panel.gd`（`EventCenterPanel`）：左侧分组事件列表 + 右侧详情，按签名刷新。
- `WorldContext.get_player_owned_settlements()` / `get_daily_balance_preview()`：复用授权与工资/税收缓存的只读查询。
- `WorldMapManager.get_movement_speed_breakdown()`：基于实际有效移速的移速分解接口。
- `FactionManager.get_hostile_kingdoms_for_house()` / `get_hostile_independent_houses_for_kingdom()` / `get_hostile_independent_houses_for_house()`：统一敌对势力聚合查询。
- `FiefRecruitmentManager.is_authorized_owner()`：征召授权唯一判断，供事件中心与 UI 复用。
- 测试：`main_map_info_test`、`event_center_test`；`time_calendar_test` 增加暂停计数嵌套断言。

### 变更

- 大地图顶栏改为 `TopBarLeft` / `TopBarCenter` / `TopBarRight`：世界时间水平居中，左侧显示金币与部队移速，右侧入口使用紧凑尺寸。
- 金币/移速悬浮支持普通简述与按住 ALT 明细；ALT 松开恢复简述，移出关闭。金币明细复用 `WorldContext.get_daily_balance_preview()`，移速明细复用 `get_movement_speed_breakdown()`。
- 建筑信息面板打开时，百科/部队/背包/事件中心等普通入口仍可使用；世界时间控制（按钮与快捷键）继续禁用。关闭覆盖层后地点面板、世界暂停与时间按钮禁用状态保持不变。
- 百科改为“一级分类（王国/家族/地点）→ 条目列表 → 二级详情”，不再在一级混入具体王国详情；王国与家族详情增加敌对王国/敌对独立家族区块与空状态，条目可跳转。
- `TimeManager.push_pause/pop_pause` 改为按原因引用计数，支持地点面板与百科/背包/部队等嵌套界面而不提前恢复世界时间。

### 修复

- 关闭嵌套 UI 时同一 `ui_panel` 暂停原因被提前释放，导致建筑面板仍打开但世界恢复运行的问题。
- 百科敌对势力直接读取统一关系查询，不再由 UI 维护第二套敌我判断。

### 验证

- 已运行并通过：`main_map_info_test`、`event_center_test`、`encyclopedia_ui_test`、`time_calendar_test`、`settlement_interaction_test`、`stage13_world_map_ui_test`、`party_panel_test`、`fief_adventurer_ui_test`。

---

## 2026-11-22 · 骑马朝向偏移、大地图目标虚线、村庄候选人可见性修复

### 新增

- 大地图玩家移动目标标记与动态虚线：`Scripts/Systems/WorldMap/move_target_guide.gd`（`MoveTargetGuide`），由 `world_map.gd` 创建并驱动。
- `Tests/SystemTests/world_map_move_target_test`：目标设置/更新、起点跟随、停止清理、镜头平移缩放不改变世界坐标、单标记节点。

### 变更

- 骑马人物贴图：朝左保持 `+3` 横向偏移；朝右在此基础上再向左 `6` 像素（净值 `-3`）。偏移按朝向在 `HumanVisual` 内统一计算，镜像只改 `scale.x`，不重复叠加。
- 大地图移动目标虚线读取既有 `PartyData` 移动状态与 `target_position`，不新增第二套移动数据；`FOLLOW_PARTY` 时终点取被跟随部队最新位置。

### 修复

- 村庄冒险者候选人 NPC 与名称标签误用场景根节点 `position`，导致全部叠在世界原点、镜头内不可见；改为使用 `candidate.world_position`。
- `Tests/SystemTests/fief_adventurer_ui_test` 增加候选人位置与互不重叠断言；`Tests/UnitTests/unit_visual_test` 增加左右朝向偏移断言。

### 验证

- 已运行 `unit_visual_test`、`world_map_move_target_test`、`fief_adventurer_ui_test`、`stage13_village_candidates_test`、`world_map_input_test`、`settlement_interaction_test`。
- 新断言全部通过；`unit_visual_test` 仍存在与本次无关的既有马腿枢轴断言失败（马前腿2/马后腿2）。

---

## 2026-11-22 · 部队面板双列布局与战斗经验文本等级

### 新增

- `CombatExperience`：战斗经验五级文本映射（新兵 / 一般士兵 / 老兵 / 精锐 / 百战精锐）与属性加成扩展入口。
- `Tests/UnitTests/combat_experience_test`：等级映射、边界与加成接口测试。

### 变更

- 部队管理面板扩大到 1280×660；士兵列表与俘虏列表改为每行两个条目的双列布局。
- 列表条目精简为头像缩略图、姓名、战斗经验与当前/最大生命值。
- 士兵详情移除“美术预览”标题、内部 ID、数值等级与经验进度条；预览图片在原有视口内放大，详情面板总高度不增加。
- 骑乘人物贴图在原有 15 像素上移基础上再向右移动 3 像素；马匹位置与步行状态不变。
- `StatCalculator.compute_final_stats()` 统一叠加战斗经验属性加成；当前五级加成为空，不改变现有数值。

### 接口

- `CombatExperience.TIER_NAMES` / `TIER_MIN_LEVELS` / `TIER_STAT_BONUSES`。
- `CombatExperience.tier_name_for_level()` / `stat_bonuses_for_level()` / `apply_stat_bonuses()`。

### 验证

- 已运行 `combat_experience_test`、`party_panel_test`、`party_economy_ui_test`、`stage13_prisoner_ui_flow_test`、`wounded_system_test`，均通过。
- 非 headless 截图确认：双列列表、详情无 ID/无预览标题、美术预览放大、骑乘预览右移。

### 未决

- 五个战斗经验级别对应的具体攻击力/生命值加成数值未确认，仅预留接口。

---

## 2026-11-22 · 大地图 UI、部队面板与小地图战斗视觉优化

### 新增

- `TextureRegionUtils`：按 PNG 非透明像素边界裁切贴图的运行时工具，带结果缓存。
- `PartyUnitThumbnail`：部队面板列表项的 48×56 `SubViewport` 士兵缩略图，复用 `UnitVisual`，无单位时绘制默认剪影。
- `SettlementTavernHost` 与酒馆内嵌模式：城镇酒馆内容复用原地点面板。
- 部队面板俘虏列表：位于成员列表下方，点击进入只读俘虏详情。

### 变更

- 地点名称标签圆形徽章恢复完整绘制：`CLIP_CHILDREN_AND_DRAW` 同时绘制底盘并裁剪旗帜；圆形遮罩支持宽高比。
- 地点徽章、部队标记、停留旗帜条、百科房屋徽章、战斗增援旗帜改用裁切后的有效区域缩放，视觉尺寸统一。
- 城镇酒馆不再打开二级弹窗；返回酒馆/离开地点/进入村庄时清理酒馆状态。
- 战斗场景改为统一伪 Z：`World/Characters` 的 YSort 负责士兵前后顺序，士兵根节点 `z_index = 0`。
- 所有士兵影子移入 `World/Shadows`（z_index = 100），始终位于全部士兵主体之下；影子动画仍由 `HumanVisual`/`HorseVisual` 驱动。
- 部队面板成员条目增加缩略图，成员与俘虏共用同一列表项与选中逻辑。

### 决策

- D158：战斗伪 Z 由 YSort 统一排序，影子独立置于角色层之下。
- D159：透明边距运行时裁切与酒馆内嵌地点面板。

### 验证

- 已运行 `battle_scene_test`、`archer_battle_test`、`unit_visual_test`、`party_panel_test`、`stage13_prisoner_ui_flow_test`、`stage13_tavern_test`、`stage13_world_map_ui_test`、`world_map_milestone6_test`，均通过。
- 非 headless 截图确认：地点圆形徽章恢复、旗帜有效区域放大、部队面板缩略图/俘虏列表、酒馆内嵌布局、战斗 Y 排序与阴影层。

---

## 2026-11-22 · 阶段 13：大地图部队展示、伤兵恢复与俘虏系统

### 新增

- `WoundedConfig`（`Data/Combat/wounded_config.tres`）：按 tier 集中配置负伤概率，默认 1/2/3 级 = 50%/60%/80%，可整体禁用。
- `HealingConfig`（`Data/Combat/healing_config.tres`）：每游戏小时基础治疗点与预留药物加成。
- `PrisonerPriceConfig`（`Data/Settlements/prisoner_price_config.tres`）：按单位等级集中配置俘虏售价，默认 10/20/30 金币。
- `WoundedHealingManager`：按 `WorldTime` 整小时结算的伤兵顺序治疗管理器，接入 `WorldContext` 与 `WorldSimulation`。
- `PrisonerTradeManager`：城镇酒馆出售俘虏的原子业务入口，校验、去重、结算与售出状态写入。
- `SettlementStationedBar`：地点下方停留部队家族旗帜条；无圆形底盘、自动换行、地点间隔离。
- `PrisonerSelectionPanel`：战后俘虏选择界面（左待接收/右已有，支持转移、撤回、重置，确认才提交）。
- `TavernPanel`：城镇酒馆菜单、出售俘虏双栏界面、雇佣兵信息占位与离开。
- `UnitData` 新增 `Status.WOUNDED`、`prisoner_owner_party_id`、`sold_to_settlement_id` 及对应状态方法。
- `PartyData.prisoner_unit_ids` 与 `PartyManager` 俘虏 API（添加/转移/移除/释放、一致性校验与幂等清洗）。
- `BattleResultData` 新增 `prisoner_pool`、`prisoner_allocations`、`participant_unit_counts`、`player_prisoners_committed`、`prisoner_allocation_degraded`。
- `BattleManager` 新增负伤判定、最大余数分配、待玩家确认份额、原子提交/回滚与未接收俘虏释放。
- `SaveData` v7：伤兵状态/HP、俘虏归属与列表、`healing_last_settled_hour`、村庄候选人字段。
- 测试：`wounded_system_test`、`wounded_healing_test`、`stage13_village_candidates_test`、`stage13_world_map_ui_test`、`stage13_prisoner_test`、`stage13_prisoner_ui_flow_test`、`stage13_tavern_test`。

### 变更

- 战斗结算把“HP≤0 即永久死亡”改为“按 tier 概率负伤，否则永久死亡”；玩家角色仍永久死亡。
- 伤兵保留原部队成员身份和数据，HP=0，不能参战/移动/攻击；治疗满血后自动恢复 `ACTIVE`。
- 战败方伤兵进入俘虏池；胜利方按实际参战单位数（含增援，非存活数）分配，玩家份额需在战后界面确认。
- 地点标记优先显示家族旗帜；家族归属变化时刷新，无家族时保留原建筑美术。
- 停留在地点交互范围内的部队隐藏圆形标记，改在地点下方显示家族旗帜条；离开/解散/转移/摧毁后恢复。
- 玩家 UI 与悬浮提示统一显示最终移动速度，静止时也显示。
- 村庄初始化时生成初始冒险者，复用既有候选人数据与招募流程。
- 城镇地点面板新增酒馆入口；出售俘虏价格不再散落在 UI 中。
- 存档 Schema 6 → 7；v6 及更早存档读取时执行幂等默认值与俘虏归属清洗。

### 决策

- D152：负伤概率只由 `WoundedConfig` 提供，战斗结算统一读取 tier 概率。
- D153：伤兵治疗只由 `WorldTime` 整小时边界驱动，暂停不推进，治疗点按成员顺序消耗并允许溢出。
- D154：俘虏池只取战败方伤兵；胜利方份额按实际参战单位数用最大余数法分配，平局按稳定 party_id。
- D155：玩家俘虏份额先挂起，确认时原子提交；取消/未接收单位释放并移出世界。
- D156：俘虏价格集中配置；酒馆出售必须一次性原子结算，售出单位进入 `sold_to_settlement_id` 非玩家状态。
- D157：存档 Schema v7 与伤兵/俘虏/治疗进度迁移；读档清洗保证成员与俘虏互斥、无重复 Unit。

### 验证

- 已运行本阶段相关测试：`wounded_system_test`、`wounded_healing_test`、`stage13_village_candidates_test`、`stage13_world_map_ui_test`、`stage13_prisoner_test`、`stage13_prisoner_ui_flow_test`、`stage13_tavern_test`，以及战斗结算、存档、政治层级、市场与部队架构回归套件，均通过。
- 已修复 `TradeSession.get_sale_counts()` 买卖方向相反导致村庄出售被当成购买的既有缺陷。
- `supply_manager_test` 仍有一条与阶段 13 无关的 NPC 草料缺口断言失败，记录于 `Known_Issues.md`。
- 未改变无关的战斗/移动/AI 架构。

---

## 2026-11-22 · 阶段 12：马匹个体、补给消耗与村庄/城镇交易

### 新增

- `MountInstanceData`：马匹独立实例（`instance_id` / `equipment_id` / `coat_style_id` / `saddle_style_id` / `display_name`），创建时随机外观并随存档持久化。
- `MountVisualConfig`：毛色（黑/白/棕）与 8 种马鞍贴图的唯一映射。
- `MountThumbnail`：交易列表中的马匹缩略图，复用 48×96 马匹画布等比缩放。
- `bread` / `fodder` 的 `ItemConfig` 与市场商品配置，支持 10 / 50 批量购买。
- `SupplyManager`：按游戏日边界结算玩家与 NPC 的面包/草料消耗、缺口记录、剩余天数与采购需求查询。
- `TradeSession`：市场打开期间的预览状态、左右直接移动、快照重置、总额计算与确认提交。
- `AIManager` NPC 补给采购：低补给时前往有库存的村庄/城镇，用自有金币补至 7 天储备。
- `EventBus.party_supply_changed`、`EventBus.npc_supply_purchased`。
- 村庄大地图“购买补给”入口与村长对话入口。
- `SaveData` v6：`supply_last_settled_day`、市场马匹实例与 NPC 背包/金币持久化。
- 测试：`mount_instance_test`、`supply_manager_test`、`ai_supply_purchase_test`；扩展 `market_manager_test`、`town_market_ui_test`。

### 变更

- `InventoryData` 统一玩家与 NPC 背包：可堆叠物品存 `stackable_counts`，马匹存 `mount_instances`；旧数量确定性迁移为实例。
- 马匹装备/卸下改为实例级接口；卸下返还同一实例与外观。
- 交易 UI 改为“左市场/右玩家”直接移动，不再使用独立购物车；“重置交易”恢复打开时快照。
- 市场地点范围由“仅城镇”扩展为“村庄（面包/草料）+ 城镇（面包/草料/马匹）”，城堡仍无市场。
- 每行加入最左侧物品图标；马匹逐匹展示与买卖。
- `WorldSimulation` 在每次世界 tick 调用 `SupplyManager.update_daily()`，位于 AI 决策之前。
- 新世界自动补给：玩家 7 天份，NPC 2 天份并给予起始资金；强盗除外。
- 存档 Schema 5 → 6；v5 及更早存档读取时执行一次补给初始化。

### 决策

- D146：普通消耗品堆叠，马匹一律独立实例。
- D147：交易预览按快照差值计算，重置恢复快照而非反向重放。
- D148：补给消耗只在 `SupplyManager`、按 `WorldTime` 日边界结算。
- D149：村庄与城镇共用 `MarketManager`，城堡不设市场。
- D150：NPC 补给采购由 `AIManager` 决策、`MarketManager` 结算，不写玩家世界日志。
- D151：存档 Schema v6 与旧档补给/马匹迁移。

### 验证

- 新增与扩展测试已写入；本轮未找到可执行的 Godot 二进制，未实际运行，需编辑器重新导入后执行。
- 测试范围按改动影响限定在交易、马匹、补给与存档相关套件。
- 未改变战斗、外交与招募核心规则。

---

## 2026-11-22 · 阶段 11：玩家背包 UI 与城镇交易市场系统

### 新增

- `MarketGoodsConfig`（`Data/Market/mount_horse_01_goods.tres`）：普通战马买入 100 / 卖出 70 / 初始库存 3。
- `MarketData`：每个城镇独立的库存字典。
- `MarketManager`：商品注册、城镇市场初始化、交易校验、原子提交/回滚、交易 ID 去重、库存序列化；接入 `WorldContext`。
- `InventoryPanel`：大地图只读背包 UI，显示金币、物品名称/类型/数量与描述。
- `MarketPanel`：左市场/右背包双栏交易界面，含购买/出售预览、实时金额、确认/取消与错误提示。
- `SaveData.markets`：城镇市场库存存档字段（向后兼容，未提升 Schema）。
- `WorldLogEntry.EventType.PLAYER_TRADE`：玩家交易日志。
- `Tests/UnitTests/market_manager_test.tscn`、`Tests/SystemTests/town_market_ui_test.tscn`。

### 变更

- `WorldLogManager.MAX_ENTRIES` 100 → 20；新增、读档、保存与 UI 显示统一按 20 条裁剪。
- 地点面板新增 `SettlementMarketButton`；仅 `SettlementType.TOWN` 显示，村庄/城堡不显示。
- 市场打开时隐藏地点面板并沿用同一 `ui_panel` 暂停原因；取消/关闭恢复地点面板，不恢复 1x/2x。
- 大地图顶栏新增“背包”按钮；打开/关闭成对维护 `ui_panel` 暂停原因。
- 新游戏玩家初始金币 500（读档以存档为准）。
- 交易成功后同步刷新背包面板数据与世界日志。

### 决策

- D143：交易预览与权威数据分离。
- D144：`MarketManager` 是交易唯一业务入口。
- D145：玩家交易写世界日志，NPC 交易不写。

### 验证

- 新增 `market_manager_test`、`town_market_ui_test` 全部通过。
- 扩展并通过：`world_log_manager_test`、`world_log_ui_test`、`save_persistence_test`。
- 回归通过：`settlement_interaction_test`、`player_character_data_test`。
- 未执行全项目战斗/AI/外交套件；未改变存档 Schema。

---

## 2026-11-22 · 阶段 10：战后追击、AI 助攻、增援部署与大地图交互完善

### 新增

- `faction_bandit_hostility_test`：强盗对国王、骑士、独立家族与玩家家族敌对；同家族/同王国友好；商队中立/治安队友好；改名后仍按类型判定。
- `party_intent_hover_test`：悬浮“行动：XXX”覆盖待命、巡逻、前往地点、追击、跟随、战场响应、征召，意图变化自动刷新，Alt 构成展开只读。
- `party_attack_confirmation_test`：主动攻击二次确认、取消零副作用、确认重校验、重复入口只建一场战斗、加入友军不弹确认。
- `WorldMapManager` 相机 `FOLLOW_PLAYER` / `FREE_CAMERA` 模式；`PartyHoverActivity` 行；战斗摘要悬浮查询与显示接口。
- `BattleManager.get_join_side()` 全侧检查与拒绝第三侧；`WorldMapManager` 攻击确认面板与统一 `begin_battle_with_party` 入口。

### 变更

- `EncounterManager.update_encounters()` 不再要求双方 `MOVING`；只按有效性、敌对关系、遭遇距离与攻击/追击意图判定。
- 玩家追击使用 `focus_party_id` + `FOLLOW_PARTY`；目标移动、转向或进入离屏战斗时保留焦点并等待，战斗结束后恢复。
- 战后冷却继续由 `BattleManager` 写入，冷却期间 AI 恢复路线/巡逻，到期后重新评估；不再永久卡死或连续开战。
- `FactionManager.get_party_relation()` 增加强盗对任何政治家族贵族（含玩家家族）一律 `HOSTILE`。
- `VisionManager` 支持 `include_in_battle` 查询；`AIManager` 要求实际看见参战方且进入接近半径才响应，并保持响应目标避免抖动。
- AI 助攻加入必须“恰好一个敌对侧 + 至少一个非敌对侧”；与所有侧敌对/全中立拒绝，不自动创建第三战斗侧；商队不响应。
- 增援后方由“当前友军质心”改为“该战斗侧初始锚点”；网格排满时在己方半场均匀扫描选择最远合法点，保证不重叠/不越界。
- 部队悬浮新增行动意图行；战斗摘要面板默认隐藏、仅悬浮对应 `BattleMarker` 时显示；WASD 进入自由镜头并按缩放换算速度、限制边界。
- 玩家主动攻击先弹二次确认；取消无副作用；确认重校验；重复确认不产生第二场战斗；加入友军不弹确认。
- `PartyMarkerStyle.flag_max_size` 38 → 44；圆形底盘、边框、点击/悬浮区域、人数显示与动画不变。

### 决策

- D131：遭遇检测与移动状态解耦，追击关系跨战斗保持。
- D132：战后冷却统一由 `BattleManager` 写入并在到期后重新评估。
- D133：玩家追击焦点在目标战斗期间保留。
- D134：强盗敌对关系统一在 `FactionManager` 解析。
- D135：AI 战场助攻以视野发现参战方为门槛。
- D136：助攻检查全部战斗侧，不自动创建第三侧。
- D137：增援按初始战斗侧锚点部署，网格排满时半场扫描。
- D138：悬浮行动文本由运行时字段派生，UI 只读。
- D139：AI 对 AI 战斗摘要仅在悬浮战斗标记时显示。
- D140：大地图相机区分跟随玩家与自由镜头。
- D141：玩家主动攻击统一二次确认并重新校验。
- D142：部队内部旗帜进一步放大到 44 像素。

### 验证

- 新增 `faction_bandit_hostility_test`、`party_intent_hover_test`、`party_attack_confirmation_test` 全部通过。
- 扩展并通过：`ai_encounter_flow_test`、`player_pursuit_encounter_test`、`battle_reinforcement_test`、`world_map_battle_marker_test`、`world_map_input_test`。
- 回归通过：`multi_party_battle_test`、`ai_manager_test`、`battle_scene_test`、`battle_cluster_test`、`save_persistence_test`、`milestone1_test`、`settlement_interaction_test`。
- 按增量要求先跑最小相关测试，再执行相关回归链；未执行全项目套件，未做非 headless 视觉验收。未改变存档 Schema。

---

## 2026-11-22 · 阶段 9：大地图地点区域化布局与部队内部旗帜放大

### 新增

- `world_map_layout_test`：9 地点、世界尺寸、名称唯一、边界余量、最小间距、家族跨度、王国跨度与质心间隔、家族靠近所属王国、圆形半径与旗帜尺寸。
- `WorldInitializer` 新增地点坐标常量：`BARI_VILLAGE_POSITION`、`MOXIXI_VILLAGE_POSITION`、`NORTH_VILLAGE_POSITION`、`GREY_CASTLE_POSITION`、`BURKNANIA_TOWN_POSITION`、`BURKNA_VILLAGE_POSITION`、`OLIN_CASTLE_POSITION`、`OLIN_VILLAGE_POSITION`。

### 变更

- 9 个地点按王国/家族重新聚类：
  - 伯克纳尼亚王国（上部）：墨西西 (2500, 700)、伯克纳尼亚 (2900, 750)、北境村 (2250, 1000)、伯克纳 (3200, 1000)；
  - 奥林王国（下部）：奥林德斯堡 (2950, 1850)、奥林 (3250, 2050)、巴里 (2600, 2100)、灰石城堡 (2900, 2350)；
  - 青禾村 (1600, 1500) 位于两区域之间的西侧中立缓冲带。
- 家族骑士、国王卫队与巡逻点同步移动到对应区域；AI 行为类型与巡逻规则不变。
- `map_background.gd` 清空区与道路改用同一组坐标。
- `PartyMarkerStyle.flag_max_size` 30 → 38；`marker_radius` 18、`border_width` 2、底盘、边框、点击/悬浮区域、地图位置与移动动画不变。
- 无旗帜纹理时的回退三角形限制在 `inner_radius * 0.62` 内。
- `encounter_dialogue_ui_test` 标记断言更新；`milestone1_test` 改为从 `WorldInitializer.BARI_VILLAGE_NAME` 动态读取巴里位置。

### 决策

- D128：保持 5000×3000 世界尺寸不变，通过坐标聚类缩短距离，避免波及世界边界、摄像机与存档尺寸。
- D129：地点 ID、名称、类型、归属与交互配置完全不变，只换坐标；旧存档仍保留自身坐标。
- D130：旗帜按贴图画布等比缩放并居中，尺寸参数化在 `PartyMarkerStyle`，圆形遮罩按实际半径裁剪。

### 验证

- 新增 `world_map_layout_test` 通过。
- 更新后通过：`milestone1_test`、`encounter_dialogue_ui_test`。
- 回归通过：`world_map_milestone6_test`、`settlement_interaction_test`、`fief_adventurer_system_test`、`world_map_input_test`。
- 按需求只运行布局/地点/图标相关测试，未执行全项目套件；未做非 headless 视觉验收。

---

## 2026-11-22 · 阶段 8：战场扩建、增援表现、贵族王国体系、世界地图扩建与百科

### 新增

- `NobleData` / `NobleManager`：贵族 ID、名称、家族、爵位（Knight/Baron/Duke）、宗主、领袖/国王标记、独立部队、存活状态；引用与循环校验、领袖死亡选举与待定状态。
- `HouseData` / `HouseManager`：领袖、贵族、封地、王国、宗主家族、旗帜 ID、玩家家族标记；视觉家族 → 政治家族 `banner_id` 映射。
- `KingdomData` / `KingdomManager`：统治家族、国王、附庸家族、敌对王国、颜色、活动状态；战争传播到成员家族。
- `EventBus.party_reinforced(battle_id, party_id, noble_id, side_index)`。
- `FactionManager.get_party_relation()`、`get_house_relation()`、`are_houses_hostile()` 统一关系查询。
- `Data/Families/family_burknania.tres`、`family_olin.tres`。
- 大地图顶栏“百科”入口与三级屏幕面板（王国列表 / 王国详情 / 家族详情）。
- 测试：`political_hierarchy_test`、`battle_reinforcement_test`、`encyclopedia_ui_test`。

### 变更

- 战场 1800×1024，初始部署距离 1580、边距 110；`battlefield_width/height`、`initial_army_distance`、`deployment_margin` 参数化。
- 新遭遇与增援分流：增援加入既有 `BattleSession`，在战斗中心后方 240 像素、3 列网格展开，不重叠、不重置既有单位与冷却。
- `BattleParticipant` / `BattleUnitState` 新增 `is_reinforcement`、`reinforcement_battle_id`、`reinforcement_arrival_time`。
- 仅 NPC 加入玩家战斗侧时显示增援提示；有旗帜显示家族旗帜文本 + 徽章，无旗帜显示纯文本；消息排队、不暂停。
- 世界尺寸 3000×2000 → 5000×3000；新增伯克纳尼亚（城镇+村庄）与奥林（城堡+村庄），墨西西附庸伯克纳尼亚、巴里附庸奥林，两王国交战，玩家中立。
- 地点层级：村庄 1 级、城堡 2 级、城镇 3 级；仅村庄可征召；新地点全部归属家族。
- 封地征召授权改为 `owner_noble_id` 本人或家族领袖。
- 存档 Schema v4 → v5：新增 `nobles`、`houses`、`kingdoms`，保留 `lords` 兼容；读档不重复创建家族。
- 地点图标新增城镇绘制；地图背景扩展清空区与道路。

### 决策

- D121：政治身份（家族/王国）优先于阵营，阵营作为无家族部队的回退。
- D122：`NobleData extends LordData`、`NobleManager extends LordManager`，`lord_manager` 指向同一实例，保持旧接口与存档兼容。
- D123：视觉家族 `FAMILY_*` 与政治家族 `HOUSE_*` 分离，通过 `HouseData.banner_id` 映射。
- D124：增援只加入既有会话，不新建战斗；侧别由统一关系查询决定。
- D125：领袖死亡按爵位降序、稳定 ID 升序选举；无候选时标记待定而非崩溃。
- D126：百科读取真实管理器，签名轮询刷新，打开暂停世界但不重置相机。
- D127：Schema v5 持久化政治层级并校验引用。

### 验证

- 新增 `political_hierarchy_test`、`battle_reinforcement_test`、`encyclopedia_ui_test` 通过。
- 更新后通过：`milestone1_test`、`milestone1_restart_test`（save/load 两阶段）、`family_appearance_test`、`battle_scene_test`、`save_persistence_test`、`unit_party_serialization_test`、`battle_cluster_test`。
- 修复 `FactionManager` 独立测试夹具：`setup_defaults(party_manager)` 允许只注入部队仓储并回退到阵营关系；`faction_vision_test`、`ai_manager_test`、`battle_result_test`、`multi_party_battle_test`、`offscreen_battle_hourly_test` 恢复通过。
- 全量 `Tests/SystemTests` + `Tests/UnitTests`（60 个场景，另含跨进程 save/load）通过。
- 仅执行 headless 自动测试，未做非 headless 视觉验收。

---

## 2026-11-22 · 修复：多场并行战斗与 AI 离屏战斗自动结束

### 变更

- `BattleManager` 改为多战斗注册表：`active_battles: { battle_id: BattleSession }`、`party_battle_lookup: { party_id: battle_id }`。
- `current_battle` 仅表示玩家当前屏幕战斗；AI 离屏战斗不再写入该字段。
- 新增 `get_battle()`、`get_battle_for_party()`、`get_active_battles()`、`has_any_active_battles()`。
- `start_battle_by_sides()` 删除“已有战斗即拒绝”的全局限制；只拒绝参战部队自身不可用或已参加其他战斗。玩家仍最多一场屏幕战斗。
- `finish_battle(battle_id, result)` 按 ID 只结算/解锁/清理本场；结束 AI 战斗不触碰玩家战斗或其他 AI 战斗。
- `tick()` 复制有效战斗快照后逐场推进；每场离屏战斗使用独立 `OffscreenBattleResolver` 与随机序列。
- 加入接口显式传 `battle_id`：`get_join_side()`、`can_party_join()`、`try_join_battle()`、`add_reinforcement()`。
- `OffscreenBattleResolver.count_living_sides()` 只统计至少有一名存活单位的战斗侧；一方全灭立即结束，双方全灭按平局。
- `EncounterManager` 按双方各自所属战斗创建/加入/跳过，禁止合并不同战斗；玩家只加入实际接近且最近的战斗。
- `AIManager._try_respond_to_battle()` 遍历全部离屏战斗，选择可加入且距离最近的一场。
- 大地图改为 `_battle_markers: { battle_id: BattleMarker }`；参战图标按“是否参与任意进行中战斗”隐藏，结束一场只恢复该场图标。
- `WorldLogManager` 按 `battle_id` 关联日志；`GameManager.save_game()` 使用 `has_any_active_battles()`。
- 暂停规则不变：AI 离屏战斗不暂停世界；玩家屏幕战斗压入 `battle`；结束 AI 战斗不改变其他暂停原因。

### 测试

- 扩展 `battle_manager_test`、`offscreen_battle_hourly_test`、`multi_party_battle_test`、`ai_manager_test`、`world_map_battle_marker_test`，覆盖两场并行战斗、同一 tick 独立推进、0 人战斗侧不计入、一方/双方全灭、双战斗标记与独立图标恢复。
- 更新 `battle_occupancy_ui_test`：其他战斗不再阻塞无关部队开战。
- 回归通过玩家战斗、场景切换、存档校验与世界日志相关测试。战斗会话仍不进入存档；进行中战斗会阻止保存。

---

## 2026-11-22 · 修复：恢复“先移动到地点、到达后再交互”

### 变更

- `WorldMap.handle_left_click()` 点击地点不再直接调用 `_open_settlement()`，改为 `_request_settlement_interaction()`。
- 新增运行时状态 `_pending_settlement_interaction_id`：记录玩家主动点击、正在前往的地点，不进入存档。
- 新增 `SETTLEMENT_INTERACTION_RADIUS = 40.0` 与 `_check_pending_settlement_interaction()`：
  - 远距离点击：设置 `WorldMapManager.set_party_target()`，基础倍率切回 1x，清除追逐/跟随，不暂停、不弹面板。
  - 已在 40 像素内：允许直接打开面板。
  - 到达检测：pending 有效、玩家可用、移动已停止、距离 ≤ 40、移动目标仍指向该地点，才消费 pending 并调用 `_open_settlement()`。
- 普通地图点击、点击部队、切换地点目标、外部停止、进入战斗或离开大地图时清除 pending；点击另一个地点直接替换目标 ID。
- `_open_settlement()` 仍统一负责停止部队、基础倍率 0、`ui_panel` 暂停与面板显示。
- 不改 `WorldMapManager` 移动/到达逻辑，不改 NPC AI、遭遇与追逐规则。

### 测试

- 修改 `world_map_milestone6_test` 中错误的“点击即打开”期望为真实移动到达流程。
- 新增 `settlement_interaction_test`：远距离点击、到达、路过、追逐、指令覆盖、切换地点、已在地点附近、中途停止、城堡/城镇、面板内容。
- `village_flow_test` 增加“从村庄返回不残留 pending、不自动重开面板”断言。
- 通过：`world_map_milestone6_test`、`settlement_interaction_test`、`world_map_input_test`、`village_flow_test`。

---

## 2026-11-22 · 阶段 7 第一步：封地所有权、采邑征召与村庄冒险者

### 新增

- `LordData` / `LordManager`：领主 ID、名称、阵营、部队、玩家领主标记、战略状态/目标、关系与存活状态；`validate()` 校验部队引用与唯一性。
- `SettlementData` 扩展：`owner_lord_id`、`population`、`prosperity`、`tax_base`、`tax_income_per_day`、`fief_recruitment_stock/capacity/elapsed`、`adventurer_candidates`、`adventurer_refresh_elapsed`。
- `SettlementEconomyConfig`（`Data/Settlements/settlement_economy_config.tres`）：采邑编制/储备/成本/周期、冒险者上限/刷新/费用、税收基数与 AI 阈值。
- `TaxCalculator.compute_daily_tax()`：统一税收公式。
- `FiefRecruitmentManager`：归属校验、储备补充、6 人成组征召、真实马匹装备、资源扣除与原子回滚。
- `AdventurerRecruitmentManager`：每村候选人池、持久化姓名/位置/外观、世界时间刷新、1 金币招募、离开清理。
- `AdventurerCandidateData`：`AVAILABLE` / `RECRUITED_PENDING_DEPARTURE` 状态机。
- `WorldLogPanel`：从大地图抽出的共享日志组件，村庄右上角复用。
- `EventBus.fief_recruited` / `adventurer_recruited` 与 `WorldLogEntry` 新事件类型。
- `Data/Families/family_player.tres`、玩家村庄“青禾村”、`PartyIcon.show_floating_text()`。
- `fief_adventurer_system_test`、`fief_adventurer_ui_test`。

### 变更

- 新游戏新增玩家领主与 NPC 家族领主，地点归属通过 `owner_lord_id` 表达；地点数量 4 → 5。
- `player_hero.tres` 改为三级：180 HP、25 攻击、0 工资；玩家角色使用玩家家族外观。
- 玩家地点面板新增领主/家族/人口/繁荣度/税收/采邑储备与征召按钮；村庄头人对话新增采邑征召选项。
- `AIManager` 新增领主征召决策：低于 12 人时前往最近自有村庄征召一组，`RECRUITING` 期间跳过战术 AI。
- `WorldSimulation` 在移动/视野后推进采邑与候选人计时。
- 存档 Schema v3 → v4：新增 `lords`、玩家领主/角色 ID、封地与候选人字段；读档新增所有权校验。
- `StatCalculator.STAT_KEYS` 补齐远程/身高派生字段。

### 决策

- D108：`owner_lord_id` 为封地归属唯一权威，玩家领主与玩家角色分离。
- D109：税收统一由 `TaxCalculator` 计算。
- D110：采邑成组征召全有或全无。
- D111：冒险者候选人状态机与外观持久化。
- D112：AI 领主征召使用 `RECRUITING` 协作状态。
- D113：Schema v4 持久化领主/封地/候选人并校验所有权。

### 验证

- 全量 `Tests/SystemTests` 与 `Tests/UnitTests` 通过，包含新增 `fief_adventurer_system_test`、`fief_adventurer_ui_test`。
- 更新期望后通过：`party_economy_ui_test`（49/57）、`milestone1_test`（13 实体）、`family_appearance_test`（3 家族）、`stat_calculator_test`、`unit_party_serialization_test`。
- 仅执行 headless 自动测试，未做非 headless 视觉验收。

---

## 2026-11-21 · 阶段 6 后续：弓箭手与远程箭矢

### 新增

- `EquipmentConfig.attack_type`（`MELEE` / `RANGED`）、`attack_interval_override`、`projectile_texture_path`、`projectile_speed`、`projectile_arc_height`、`is_ranged_weapon()`。
- `UnitConfig.body_height`；`UnitData` 派生字段 `attack_type`、`body_height`、`projectile_*` 与 `is_ranged_attacker()`，随存档往返。
- 三级弓箭手配置 `Data/Units/archer_militia.tres` / `archer_trained.tres` / `archer_veteran.tres`（10/50、20/100、25/180）。
- 弓装备 `Data/Equipment/weapon_bow_01.tres`：射程 360、攻击间隔 3 秒、临时弓/箭美术、握把锚点 `(27,36)`。
- `ArrowProjectile`：地面投影 + 抛物线视觉高度、固定终点、地面半径/身高命中、每箭最多一次伤害。
- `ProjectileManager`：创建/推进/清理箭矢，注入全部 `UnitController`。
- `CombatRules.ranged_attack_range()` / `is_in_ranged_range()` / `can_ranged_attack()`。
- `UnitController._tick_ranged()` 与 `_fire_ranged_at()`：远程 AI（接近/站定/后撤/换目标）与玩家共用发射入口。
- `HumanVisual.play_ranged_attack_animation()`：拉弓 0.18s / 撒放 0.08s / 恢复 0.30s。
- `archer_battle_test`、`archer_scene_test`。

### 变更

- `StatCalculator` 从 WEAPON 派生攻击方式、攻击间隔与弹道参数，并按骑乘叠加身高。
- `BattleScene` 创建并推进 `ProjectileManager`；队形槽位分配将近战排前、远程排后；左键提示改为“攻击/射箭”。
- `WorldInitializer` 新游戏玩家部队扩编到 15 人：5 民兵 + 6 职业步兵（4 骑乘）+ 2 一级弓 + 1 二级弓 + 1 玩家角色。
- 玩家接管弓箭手后使用弓的 3 秒冷却，不继承原控制单位冷却。
- `player_party_expansion_test`、`unit_tier_wage_test` 更新到 15 人编制与新增工资。

### 决策

- D103：攻击方式由武器派生，不按兵种名分支。
- D104：箭矢地面投影与视觉高度分离，高度不参与 Y 排序。
- D105：固定终点 + 身高判定，无随机命中率，每箭最多一次伤害。
- D106：AI/玩家共用发射入口，冷却绑定发射者。
- D107：远程单位优先分配后排队形槽位。

### 验证

- 通过：`archer_battle_test`、`archer_scene_test`、`battle_scene_test`、`combat_attack_rules_test`、`battle_formation_test`、`player_control_test`、`battle_retreat_test`、`battle_side_result_test`、`milestone2_flow_test`、`save_persistence_test`、`battle_result_delay_test`、`player_party_expansion_test`、`unit_tier_wage_test`、`unit_visual_test`。
- 未执行与经济/大地图无关且不受本次改动影响的全量套件。

---

## 2026-11-21 · 阶段 6 后续：大地图表现、AI 战后恢复、存档与战斗 UI

### 新增

- `PartyData.engagement_cooldown_until`：战斗结束后的运行时交战冷却（30 世界秒，不进入存档）。
- `PartyManager.sanitize_loaded_runtime_state()`：读档清理攻击意图、焦点、冷却、失效战斗/追击状态。
- `SaveData.world_log` 与 Schema v3：世界日志进入存档。
- `BattleScene.VICTORY_RESULT_DELAY = 3.0` 与结果延迟状态；测试钩子 `set_result_delay_enabled()`、`skip_result_delay()`、`get_result_data()`。
- 大地图战斗汇总按 `side_index` 多列显示；`get_battle_summary_column_count()` / `get_battle_summary_side_indices()`。
- 悬浮信息左 Alt 详细模式与测试钩子 `set_alt_detail_active()` / `is_alt_detail_active()`。
- `save_persistence_test`、`battle_result_delay_test`。

### 变更

- `SettlementIcon` 恢复原始村庄/城堡世界美术；名称与家族徽章迁移到 `SettlementNameTag` 的固定 240×36 组合（徽章在左）。
- `BattleManager._unlock_session_parties()` 不再把存活部队移动目标重置到当前位置；清除战斗指令并施加交战冷却。
- `AIManager` 强盗/治安队在冷却期间恢复游荡/巡逻；`EncounterManager` 跳过冷却中的敌对组合。
- `WorldContext` 保存/恢复世界日志，并在读档后执行运行时清理与领袖/成员校验。
- `PartyData.from_dict()` 增加枚举范围校验；`validate_membership_consistency()` 校验领袖归属。
- 胜利结果面板延迟展示；失败、撤退、平局保持即时。
- 战斗汇总按战斗侧分列，第三侧自动扩列；战斗结束移除列。
- 悬浮默认为名称，按住左 Alt 显示总人数与兵种/骑乘构成。

### 决策

- D097：村庄美术与名称/徽章分层。
- D098：战后冷却而非重置移动目标。
- D099：Schema v3 世界日志与读档清理。
- D100：胜利面板物理时间延迟、数据即时。
- D101：汇总按 side_index 分列。
- D102：左 Alt 悬浮输入集中在 `world_map._input()`。

### 验证

- 通过：`save_persistence_test`、`battle_result_delay_test`、`world_map_milestone6_test`、`world_map_battle_marker_test`、`battle_scene_test`、`milestone2_flow_test`、`multi_party_battle_test`、`milestone1_restart_test`（save/load）及相关单元/系统回归。
- 存档 Schema：v2 → v3（新增 `world_log`，不要求旧档兼容）。

---

## 2026-11-21 · 修复：已有战斗时普通部队对话显示真实原因

### 新增

- 普通部队对话在已有战斗时区分三种情况：参战方可加入、参战方但无法加入、与当前战斗无关。
- 新增 `battle_occupancy_ui_test`：禁用原因、绕过按钮拒绝、参战方加入已有战斗。

### 变更

- `_open_party_dialogue()` 读取 `BattleManager.current_battle`：可加入时按钮变为“加入战斗”，否则禁用并显示具体原因。
- `begin_battle_with_party()` 使用同一套判断；已有战斗且无法加入时不再显示笼统的“无法开始战斗”。
- 目标 `IN_BATTLE` / `RETURNING` / `DISABLED` 与玩家自身不可参战分别显示对应状态。
- 加入路径复用 `try_join_battle()`，不新建战斗；暂停顺序保持“先 battle，后 ui_panel”。

### 决策

- D096：保留单一战斗会话规则，只修复入口判断与提示。

### 验证

- 通过：`battle_occupancy_ui_test`、`party_dialogue_test`、`encounter_dialogue_ui_test`、`world_map_milestone6_test`、`player_encounter_test`、`ai_encounter_flow_test`。
- 未改变存档 Schema 或战斗结算逻辑。

---

## 2026-11-21 · 阶段 6 后续：村庄标记、玩家扩编与小地图战斗集群优化

### 新增

- 玩家初始部队扩编为 12 人：1 玩家角色 + 5 民兵 + 6 职业步兵（4 名骑乘）；人数集中在 `WorldInitializer` 常量。
- `SettlementIcon` 村庄圆形标记：半径 32、旗帜最大边长 76，旗帜按圆形边框裁剪；城堡保留原建筑绘制。
- 村庄名称固定显示在圆形标记正上方，使用独立屏幕 UI 层，文字尺寸不随相机缩放。
- `BattleScene.INITIAL_DEPLOYMENT_DISTANCE = 1100`，双方初始阵线分居左右两侧。
- `UnitController` 目标占用统计与“距离 + 占用惩罚”目标选择；近距离包围角度与切向偏移。
- 测试 `player_party_expansion_test`、`battle_cluster_test`。

### 变更

- `PartyMarkerStyle` 恢复扩编前尺寸：半径 18、边框 2、旗帜 30、人数偏移 24；所有部队类型共用。
- `BattleScene` 队形改为双方半场列阵：前排保留 `SIDE_LINE_GAP = 90`，接敌距离 220 内队形放松。
- 队形间距调整为步行 40、骑乘 56；邻居半径 56；友军分离半径 44、敌军 34。
- 村庄名称不再带左侧小旗帜；旗帜改由放大的村庄圆形标记显示。
- `SettlementNameTag.set_screen_position()` 改为以标记上方锚点定位，标签整体位于标记上方。
- 更新大量玩家人数硬编码测试为 `WorldInitializer.PLAYER_TOTAL_MEMBER_COUNT`。

### 决策

- D092：恢复部队标记原尺寸，村庄使用独立放大标记。
- D093：玩家初始部队扩编为 12 人并集中配置。
- D094：屏幕战斗初始部署统一拉开距离。
- D095：半场列阵 + 目标占用 + 局部分离优化集群。

### 验证

- 通过：`player_party_expansion_test`、`battle_cluster_test`、`battle_scene_test`、`battle_formation_test`。
- 通过：`battle_retreat_test`、`battle_side_result_test`、`milestone2_flow_test`、`party_panel_test`、`party_dialogue_test`、`player_control_test`。
- 通过：`world_map_milestone6_test`、`encounter_dialogue_ui_test`、`player_encounter_test`、`neutral_party_interaction_test`、`player_pursuit_encounter_test`、`ai_encounter_flow_test`。
- 通过：`milestone1_test`、`milestone1_flow_test`、`world_map_input_test`、`village_flow_test`、`village_scene_test`、`party_architecture_test`、`unit_party_serialization_test`、`ai_manager_test`、`faction_vision_test`、`world_map_battle_marker_test`、`world_log_ui_test`、`mounted_unit_test`、`unit_tier_wage_test`、`player_character_data_test`、`unit_controller_test`、`formation_manager_test`。
- 未改变存档 Schema；玩家扩编只影响新游戏，旧存档不补兵。

---

## 2026-11-21 · 阶段 6 后续：统一部队架构、底部遭遇对话与敌对追击拦截

### 新增

- `PartyData.control_type`（PLAYER / AI）、`party_kind`（GENERIC / PLAYER / FAMILY / MERCHANT / BANDIT / GUARD）与 `banner_texture_path`，均进入存档并提供旧存档安全默认值。
- `PartyData.apply_runtime_defaults()` / `PartyManager.apply_runtime_defaults()`：读档后按 `player_party_id`、阵营、家族与 `ai_type` 补齐类型；不修改成员、位置或路线。
- `EncounterManager.EncounterReason`：`PASSIVE_ENCOUNTER` / `PLAYER_INITIATED` / `ENEMY_PURSUIT` / `OTHER`；待处理遭遇记录实际原因。
- `EncounterManager.can_leave_encounter()`：仅 `ENEMY_PURSUIT` 禁止离开；`decline_player_encounter()` 同步拒绝该类遭遇。
- `EncounterTextConfig` + `Data/Encounters/encounter_text_config.tres`：按遭遇原因与部队类型配置对白，UI 不再硬编码文本。
- `EncounterPortrait`：复用 `UnitVisual` 的领袖头像/剪影组件；无有效领袖时绘制默认头肩剪影。
- 普通 NPC 部队在初始化时获得 `leader_unit_id`，领袖名称沿用部队名。
- 测试 `party_architecture_test`、`encounter_dialogue_ui_test`。

### 变更

- 圆形部队标记标准半径 18 → 26，旗帜最大边长 30 → 56，边框/阴影/人数位置同步放大。
- `map_flag_circle.gdshader` 新增 `uv_radius`，旗帜可大于内径并在边框内缘裁剪，不再覆盖外圈边框。
- `PartyIcon` 无家族色时按 `PartyMarkerStyle.faction_colors` 读取阵营回退色；玩家、家族、商队、强盗、治安队共用同一标记组件。
- `PartyDialoguePanel` 与 `PlayerEncounterPanel` 从屏幕右侧迁移到屏幕下方，改为“左侧领袖头像 + 右侧姓名/对白/选项”的 NPC 对话布局。
- 敌对 AI 主动追击并成功追上玩家（`ENEMY_PURSUIT`）时不再显示离开按钮；玩家主动接近（`PLAYER_INITIATED`）仍保留离开选项。
- `AIManager` 按 `control_type == PLAYER` 跳过玩家部队，保留 `player_party_id` 作为旧数据回退。
- 更新 `player_encounter_test`、`neutral_party_interaction_test` 的选项与面板布局预期。

### 决策

- D089：统一 Party 控制类型、部队类型标识与旧存档推断。
- D090：遭遇原因驱动底部 NPC 对话与离开选项。
- D091：统一放大圆形标记与圆形旗帜遮罩半径参数。

### 验证

- 通过：`party_architecture_test`、`encounter_dialogue_ui_test`。
- 通过：`player_encounter_test`、`neutral_party_interaction_test`、`player_pursuit_encounter_test`、`party_dialogue_test`。
- 通过：`party_manager_test`、`unit_party_serialization_test`、`ai_manager_test`、`ai_encounter_flow_test`。
- 通过：`world_map_milestone6_test`、`world_map_input_test`、`milestone1_test`、`milestone2_flow_test`。
- 未改变存档 Schema 版本；新增字段均有安全默认值。

---

## 2026-11-21 · 修复中立家族骑士无法被玩家接近与交战

### 变更

- 玩家点击有效部队（移动中或静止）统一进入 `FOLLOW_PARTY`，不再因点击瞬间目标静止而只记录一次性坐标。
- 玩家主动点击的跟随不再要求目标在 `sight_range` 内，也不再因目标离开视野而取消；目标进入战斗、失效或距离 <= 14 像素时仍正常结束。
- 修复「远距离点击巡逻中的巴里/墨西西骑士 → 玩家走向旧坐标 → 骑士继续移动 → 焦点清除 → 永远无法开战」的问题。家族骑士为中立方，不会主动接近玩家，必须由玩家点击追击。
- `VisionManager` 只继续约束 AI 选敌，AI 行为不变。
- 同步更新 `world_map_input_test` 中“离开视野取消跟随”“静止部队普通移动”的旧预期。

### 决策

- D088：玩家点击部队一律主动跟随且不因离开视野中断，修订 D037、D073。

### 验证

- 通过：`world_map_input_test`、`party_dialogue_test`。
- 临时诊断验证：近距离点击静止的巴里骑士、远距离（视野外）点击巡逻中的墨西西骑士，均能持续追至 40 像素内打开部队对话，“发起战斗”可用；诊断脚本已删除。
- 未改变存档 Schema；未修改移动速度、战斗规则或阵营关系。

---

## 2026-11-21 · 阶段 6 家族领袖、NPC 部队与地图表现系统

### 新增

- `FamilyConfig` + `FamilyRegistry` + `Data/Families/*.tres`：巴里家族、墨西西家族，含旗帜、主/副色、主/副罩袍、领袖缨饰与家族长矛。
- `AppearanceConfig` + `Data/Appearance/appearance_config.tres`：1/2/3 级头盔池、罩袍主/副概率。
- `UnitAppearance`：创建时一次性生成头盔/罩袍/缨饰/长矛选择并写入 `UnitData.appearance`。
- `PartyMarkerStyle` + `Data/WorldMap/party_marker_style.tres`：圆形部队标记的尺寸、边框、旗帜缩放与人数位置集中配置。
- `SettlementNameTag`：固定屏幕地点名称层，名称左侧显示圆形家族旗帜。
- 两支家族骑士：巴里骑士、墨西西骑士（各 10 人，`FACTION_LOCAL`，专属巡逻）。
- 两支新强盗：东路强盗、荒野强盗（独立出生点与路线）。
- 测试 `family_appearance_test`。

### 变更

- `UnitData` 增加 `family_id` / `appearance`；`PartyData` 增加 `family_id` / `leader_unit_id` / `ai_patrol_points`；`SettlementData` 增加 `family_id`。
- `PartyManager` 增加 `get_leader_unit()` / `is_party_leader()`；移除领袖成员时清空 `leader_unit_id`。
- 玩家身份、当前控制、部队领袖、部队归属保持四个独立概念；玩家部队领袖指向 `player_hero`。
- 村庄「橡木村」「河畔村」重命名为「巴里」「墨西西」，并分别归属两个家族。
- `PartyIcon` 改为圆形标记，家族旗帜等比缩放放入圆内；人数与悬浮面板保持。
- 地点名称迁移到固定屏幕 UI 层，不再随相机缩放，也不参与点击判定。
- `WorldMapManager.update_party_movement()` 统一将大地图实际速度乘以 0.5；不修改 `PartyData.movement_speed` 或战斗移动速度。
- `AIManager` 支持部队专属巡逻点；家族骑士与全局巡逻队互不共享路线。
- 新游戏部队数从 4 增至 8：玩家、商队、治安队、3 支强盗、2 支家族骑士。
- 更新 `milestone1_test`、`milestone1_restart_test`、`milestone2_flow_test`、`unit_party_serialization_test`、`world_map_milestone6_test` 的数量、名称与速度预期。
- 未改变存档 Schema；新增字段均为带安全默认值的增量字段。

### 决策

- D086：家族仅承担视觉身份，领袖复用 `PartyData.leader_unit_id` 与现有 `UnitData`，不新增 LeaderManager。
- D087：大地图速度在统一移动入口乘一次 0.5；地点名称使用固定屏幕 UI 层。

### 验证

- 新增 `family_appearance_test` 全部通过：家族配置、改名村庄、两队 10 人编制、领袖/成员、头盔池、罩袍概率、装备优先级、序列化、旧存档默认值、速度倍率。
- 回归通过：`unit_visual_test`、`milestone1_test`、`milestone1_restart_test`（save/load）、`milestone2_flow_test`、`world_map_input_test`、`world_map_milestone6_test`、`party_dialogue_test`、`neutral_party_interaction_test`、`ai_manager_test`、`unit_party_serialization_test`。
- 未执行与本改动无关的全量测试；未做非 headless 截图验收。
- 明确未实现：家族外交/战争、领袖关系/任务、招募 UI、玩家家族创建/编辑、家族盾牌、家族领地、NPC 领袖管理 UI。

---

## 2026-11-21 · 阶段 6 地点点击交互与战斗名称显隐修复

### 变更

- 大地图地点交互改为**仅由鼠标左键点击地点触发**：点击 45 像素内的村庄/城镇/城堡打开地点面板；正常移动、追击或路过任何地点不再暂停、弹窗或打断行动。
- 新增 `WorldMap.handle_left_click()` 统一左键入口：地点点击优先，其次部队指令/地图移动；地点与部队重叠时按点击位置更近者判定。
- 移除 `WorldMap._check_settlement_interaction()` 的逐帧线段距离检测及相关 `INTERACTION_RADIUS` / `INTERACTION_EXIT_RADIUS` 常量。
- `GameManager.pending_settlement_latch_id` 返回大地图后仅记录当前村口村庄；不再用于自动打开面板。
- `UnitActor.NameLabel` 改为只对玩家当前控制的单位显示；普通士兵（含友军/敌军）默认隐藏，`set_controlled()` 在控制权转移时即时同步。
- 名称与生命条独立控制：隐藏名称不影响受伤生命条显示与满血隐藏规则。
- 更新 `milestone1_test`、`world_map_milestone6_test`、`unit_visual_test` 以覆盖点击打开、路过不弹窗及名称/生命条独立显隐。

### 验证

- 通过：`unit_visual_test`、`world_map_milestone6_test`、`world_map_input_test`、`party_dialogue_test`、`village_flow_test`、`milestone1_test`（地点面板已改为主动点击入口）、`battle_scene_test`、`neutral_party_interaction_test`。
- 未改变存档 Schema；地点面板、部队遭遇、追击与村庄进入流程保持原有数据与暂停语义。

---

## 2026-11-21 · 阶段 6 世界日志、美术层级与战斗表现优化

### 新增

- `WorldLogEntry` + `WorldLogManager`：监听战斗/遭遇/地点事实，生成带类型、世界时间与文本的日志；最多 100 条；预留 `to_dict/from_dict`。
- `EventBus.settlement_entered` / `settlement_exited`：玩家实际进入/离开村庄的事实。
- 大地图左下角 `WorldLogPanel`：固定 UI、滚动历史、自动刷新、`MOUSE_FILTER_PASS` 不阻挡地图操作。
- `UnitHealthBar`：独立头顶生命条；满血/死亡隐藏，受伤显示，恢复满血重新隐藏。
- `VisualLayers.RIGHT_HAND_WEAPON` / `LEFT_HAND_WEAPON` / `HELMET`：左右手武器与头盔独立层级。
- `HumanVisual` 左手武器枢轴、头盔部件、装备视觉注入接口。
- `EquipmentConfig.visual_texture_path` / `visual_layer` / `visual_anchor`。
- 测试：`world_log_manager_test`、`world_log_ui_test`、`neutral_party_interaction_test`；扩展 `unit_visual_test`。

### 变更

- 普通大地图对话只对 `focus_party_id` 的主动点击目标打开；普通寻路/追击路过中立或无关部队不再自动弹窗或暂停。
- 敌对 AI 自动遭遇仅在实际追击并追上玩家时触发；玩家主动点击追击属于显式交互入口，仍可接触。
- 左手武器层级 `-45`，低于马头 `-20`；右手长矛保持 `-10` 及原攻击动画。
- 人物 `Head` 与 `Helmet` 分离；当前无正式头盔/盾牌贴图，路径为空时安全跳过。
- `UnitActor` 名称与生命条拆为独立节点；不再在 `_draw()` 中绘制血条。
- 更新 `party_dialogue_test`、`world_map_input_test`、`world_map_milestone6_test`、`milestone2_flow_test` 以模拟主动点击动作。
- 未改变存档 Schema；日志历史不写入存档。

### 决策

- D082：世界日志由 `WorldLogManager` 监听事实并生成。
- D083：左右手武器独立层级与头部/头盔分离。
- D084：只有实际追击关系才触发自动遭遇。
- D085：单位名称与生命条使用独立节点。

### 验证

- 新增测试全部通过：`world_log_manager_test`、`world_log_ui_test`、`neutral_party_interaction_test`。
- 扩展 `unit_visual_test` 通过：左右手层级、头部/头盔独立、装备视觉注入、名称/生命条独立与满血隐藏。
- 回归通过：`party_dialogue_test`、`world_map_input_test`、`world_map_milestone6_test`、`milestone2_flow_test`、`battle_scene_test`、`player_control_test`、`party_panel_test`、`village_scene_test`、`village_flow_test`、`player_encounter_test`、`player_battle_interaction_test`、`player_pursuit_encounter_test`、`ai_encounter_flow_test`、`battle_retreat_test`、`world_map_battle_marker_test`、`multi_party_battle_test`、`offscreen_battle_hourly_test`。
- 未执行非 headless 视觉截图与跨进程重启测试。
- 明确未实现：日志存档/过滤/点击跳转、正式头盔与盾牌贴图、生命条样式主题。

---

## 2026-11-21 · 阶段 6 大地图战斗与小地图视角优化

### 新增

- `Scripts/Systems/Scene/scene_camera_rig.gd`：村庄与战斗共用摄像机；统一视野 `960×540`、跟随当前控制角色、`F` 自由视角、边界限制。
- `OffscreenBattleConfig` + `OffscreenBattleResolver` + `Data/Combat/offscreen_battle_default.tres`：离屏战斗按游戏小时结算战力/等级/骑乘/剩余生命与随机伤亡。
- `BattleMarker`：同一场 `BattleSession` 只显示一个战斗标记；战斗期间隐藏参战部队图标。
- `BattleSummaryPanel`：按 `side_index` 分组、同侧多部队并列、兵种/骑乘合并人数、伤亡实时刷新。
- `EventBus.battle_participants_updated`：每次离屏小时结算后通知 UI。
- 测试：`offscreen_battle_hourly_test`、`small_scene_camera_test`、`player_pursuit_encounter_test`、`world_map_battle_marker_test`。

### 变更

- 离屏战斗从“10 世界秒后一次性确定性结算”改为“每 1 游戏小时结算一次，最多 48 小时”；玩家加入保留已有伤亡与 HP，转换后不再进行离屏结算。
- `EncounterManager` 的遭遇意图增加玩家主动追击（`focus_party_id`）；同向移动目标也能在 50 世界单位内接触，接触后立即停止双方并清除旧目标，修复回弹/无法开战。
- 玩家遭遇面板新增“撤退”；撤退后恢复基础倍率并记录 90 世界单位拒绝锁，双方保留停止位置。
- 村庄摄像机从固定整图改为与战斗一致的跟随/自由视角；战斗摄像机保持 2 倍整数像素缩放。
- `battle_scene_test` 改为验证统一视野缩放；`player_control_test` 增加摄像机跟随与自由视角断言；`player_encounter_test` 更新为战斗/撤退两个选项。
- 未改变存档 Schema；摄像机、离屏计时、玩家追击焦点与战斗汇总均为运行时数据。

### 决策

- D078：村庄与战斗共用 `SceneCameraRig` 与统一视野。
- D079：离屏战斗按游戏小时结算伤亡。
- D080：玩家追击意图参与统一遭遇判定，遭遇面板提供撤退。
- D081：大地图同场战斗合并为一个标记与按战斗侧分组的汇总面板。

### 验证

- 新增测试全部通过：`offscreen_battle_hourly_test`、`small_scene_camera_test`、`player_pursuit_encounter_test`、`world_map_battle_marker_test`。
- 回归通过：`multi_party_battle_test`、`battle_result_test`、`ai_manager_test`、`battle_scene_test`、`player_control_test`、`player_encounter_test`、`player_battle_interaction_test`、`world_map_milestone6_test`、`world_map_input_test`、`party_dialogue_test`、`village_scene_test`、`village_flow_test`、`milestone2_flow_test`。
- 未执行非 headless 视觉截图与跨进程重启测试。
- 明确未实现：自由视角缩放/边缘拖动/手柄、伤兵/俘虏/士气、战斗标记点击详情与旁观模式。

---

## 2026-11-21 · 阶段 6 村庄场景、交互与部队管理

### 新增

- 村庄小场景 `Scenes/Village/village.tscn` + `Scripts/UI/Village/village_scene.gd`：玩家复用 `UnitData`/`UnitVisual`，村庄头人、距离交互、屏幕下方对话、5 秒越界倒计时与返回大地图。
- `SettlementData.scene_path`：村庄关联小场景；大地图地点面板增加“进入村庄”。
- `WorldMap.enter_village()`、`GameManager.current_settlement_id` / `pending_settlement_latch_id` / `small_scene_return_base_speed`：进入/返回及一次性地点交互锁。
- `UnitVisual.set_weapon_visible()` / `HumanVisual.set_weapon_visible()`：村庄仅隐藏武器表现，不修改装备数据。
- `DialogueData` + `DialogueManager` 数据驱动会话；`Data/Dialogues/village_elder.tres`。
- `PartyData.focus_party_id`：玩家追逐焦点；追逐中跳过村庄/无关部队/离屏战斗自动交互，敌对 AI 主动追击仍可遭遇。
- `PartyIcon` 只显示人数；`PartyHoverPanel` 显示部队名称与兵种/骑乘合并构成，不拦截地图操作。
- `ItemConfig` + `ItemManager`（`Data/Items/`）；晋升凭证 `promotion_rank_token`。
- `PlayerProfile.can_afford()` / `spend_gold()`；`PartyManager.get_total_wage()`。
- `UnitConfig.tier` / `daily_wage` / `promotion_*`；`UnitData.wage`；`UnitManager.promote_tier()`。
- 三级兵种配置：民兵 10/50、职业步兵 20/100、新增小贵族 25/180；工资 2/5/10。
- 部队面板：金币/工资、tier、坐骑下拉与装备/卸下、晋升按钮。
- 世界日历：1103-01-01 起点、6 秒 = 1 小时、144 秒 = 1 天、30 天/月、12 月/年、时间段；大地图显示年月日 + 时间段。
- 测试：`unit_tier_wage_test`、`time_calendar_test`、`village_scene_test`、`village_flow_test`、`world_map_milestone6_test`、`party_economy_ui_test`。

### 变更

- 新游戏玩家部队仍为 7 人；测试马匹库存 3 → 4（1 匹留在背包）；新增 2 个晋升凭证测试库存。
- 大地图地点自动交互在玩家追逐目标时跳过；返回村庄后使用一次性锁避免立即重开。
- 大地图时间 UI 从“第 N 天 HH:MM:SS”改为“年月日 + 时间段”。
- 部队图标去掉名称标签，只显示人数；悬浮面板负责简要构成。
- 三级基础属性调整导致 `unit_manager_test`、`stat_calculator_test`、`unit_party_serialization_test`、`mounted_unit_test`、`battle_result_test`、`party_panel_test`、`combat_attack_rules_test`、`unit_controller_test`、`battle_manager_test` 的预期数值同步更新。
- 未改变存档 Schema；`wage` / `scene_path` / `inventory_counts` 均为带安全默认值的增量字段。

### 决策

- D071：三级兵种与经验等级分离，工资绑定兵种等级。
- D072：晋升通过配置链路 + 消耗品，保留等级/经验/装备。
- D073：玩家追逐焦点抑制无关自动交互。
- D074：村庄作为只读小场景，进入/返回使用暂停栈与一次性交互锁。
- D075：世界日历由累计秒数换算，采用 30 天简化历法。
- D076：部队图标只显示人数，悬浮面板负责详情。
- D077：新游戏测试库存调整为 4 匹马与 2 个晋升凭证。

### 验证

- 新增测试全部通过：`unit_tier_wage_test`、`time_calendar_test`、`village_scene_test`、`village_flow_test`、`world_map_milestone6_test`、`party_economy_ui_test`。
- 回归通过：`unit_manager_test`、`stat_calculator_test`、`unit_party_serialization_test`、`mounted_unit_test`、`battle_result_test`、`party_panel_test`、`combat_attack_rules_test`、`unit_controller_test`、`battle_manager_test`、`battle_scene_test`、`player_control_test`、`battle_formation_test`、`battle_side_result_test`、`battle_retreat_test`、`ai_manager_test`、`faction_vision_test`、`multi_party_battle_test`、`party_dialogue_test`、`player_encounter_test`、`player_battle_interaction_test`、`ai_encounter_flow_test`、`world_map_input_test`、`milestone2_flow_test`、`skeleton_smoke_test`、`milestone1_test`、`milestone1_flow_test`、`main_menu_ui_test`。
- 未执行非 headless 村庄截图与跨进程重启测试。
- 明确未实现：村庄商店/招募/任务/好感度、城镇/城堡小场景、工资扣除、完整背包 UI、复杂对话树、正式美术。

---

## 2026-11-21 · 骑兵动画幅度调整与影子优化

### 变更

- 马腿局部动作：前后伸展 `0.25 → 0.6 px`、旋转 `0.01 → 0.02 rad`、上下位移保持 `0 px`；前/后腿组关系与 `0.12 rad` 错位不变。
- 骑兵整体跑动起伏：`RUN_BOB_AMPLITUDE 5.6 → 4.2`；马身俯仰、拉伸/压缩、骑手跟随与腿部挂载关系不变。
- 骑马影子：新增基于马身垂直偏移的平滑响应；抬高时最多缩小 `4%`、变淡 `15%`，回落时恢复；位置、资源与层级不变。
- 人物腿部局部参数、人物/马腿 Pivot、战斗规则、单位属性与存档均未修改。

### 验证

- 自动化通过：`unit_visual_test`、`mounted_unit_test`、`party_panel_test`。
- 新增断言：骑兵整体起伏上限降低；马腿局部伸展 ≥ `0.45 px`；影子抬高时缩小/变淡、回落恢复；影子位置不变。
- 非 headless：`locomotion/run_1..4` / `idle`、`visual_probe_party_foot*` / `mounted*` 重新渲染检查。

---

## 2026-11-21 · 人马腿部挂载关系与局部动画优化

### 变更

- 人物双腿从 `HumanVisual` 直接子节点改为 `UpperBody` 的子节点；马腿从 `HorseVisual` 直接子节点改为 `HorseBodyRig` 的子节点。
- 两个父节点 `z_index = 0`，`VisualLayers` 的最终遮挡关系保持不变；影子仍不参与身体变换。
- 每帧先设置父级整体变换，再设置腿部局部变换；不做 Transform 累加。
- 人物腿部旋转中心：实际历史为 3 px，本轮再 +3 px → `LEG_PIVOT_DROP_Y = 6.0`。
- 马腿旋转中心：实际历史为 6 px，本轮再 +3 px → `LEG_PIVOT_DROP_Y = 9.0`。
- 人物局部步态：`0.2 px / 0 px / 0.005 rad`。
- 马腿局部动作：前后伸展 `0.25 px`、旋转 `0.01 rad`、上下位移 `0 px`；前/后组关系与 `0.12 rad` 错位保留。
- 腿部挂载调整不改变人物/马匹其他锚点、骑手跟随、攻击动画或 UI 预览架构。

### 验证

- 自动化通过：`unit_visual_test`、`mounted_unit_test`、`party_panel_test`。
- 新增断言：人物双腿父节点为 `UpperBody`、马腿父节点为 `HorseBodyRig`；人物/马腿 global position 随身体整体运动；枢轴 6/9 px 与可见位置不变；局部摆幅上限。
- 非 headless：`locomotion/run_1..4` / `idle`、`visual_probe_party_foot*` / `mounted*` 重新渲染。
- 未改变存档 Schema、战斗规则、单位属性、装备或部件层级。

---

## 2026-11-21 · 人马腿部动画幅度与战马整体跃动优化

### 变更

- 马腿旋转中心：`HorseVisual.LEG_PIVOT_DROP_Y 3.0 → 6.0`（累计，含上一轮 3 px）；`offset.y` 与基础位置按 6 px 补偿，可见位置不变。
- 马腿幅度：前后伸展 `3.5 → 1.5 px`、旋转 `0.09 → 0.04 rad`、上下位移 `0.25 → 0.10 px`；组内 `0.12 rad` 错位保留。
- 马身整体跃动：跑动起伏 `4.5 → 5.6`（约 +24%），伸展阶段向上、收缩阶段向下；俯仰 `0.022 → 0.028 rad`，横向拉伸 `2% → 2.8%`，纵向压缩 `0.8% → 1.2%`。
- 马头：独立摆动 `0.05 → 0.04 rad`、独立起伏 `0.8 → 0.55 px`。
- 骑手跟随：`UnitVisual` 先更新马匹，再把 `get_body_offset_y()` 传给 `HumanVisual`；骑乘人物整体 y = -15 + 马身偏移，上半身独立起伏缩为 20%。
- 步兵腿部：`RUN_LEG_SWING_X 1.5 → 0.8`、`RUN_LEG_LIFT_Y 0.6 → 0.25`、`RUN_LEG_ROTATION 0.04 → 0.02`。

### 验证

- 自动化通过：`unit_visual_test`、`mounted_unit_test`、`party_panel_test`。
- 新增断言：马腿枢轴 6 px 与可见位置不变；骑手跟随马身、同步误差 `< 0.001`；骑手上半身独立起伏不超过 `0.6 px`；UI 骑兵预览骑手跟随。
- 非 headless：`locomotion/run_1..4` / `idle`、`visual_probe_party_foot*` / `mounted*` 重新渲染检查。
- 未改变存档 Schema、战斗规则、单位属性、装备或部件层级。

---

## 2026-11-21 · 人物与战马腿部旋转中心修正

### 变更

- `PartVisual` 新增 `lower_part_pivot(part_name, drop_y)`：`offset.y -= drop_y`、`position.y += drop_y`，使旋转中心在素材坐标中下移而贴图可见位置不变。
- 人物左右腿：`LEG_PIVOT_DROP_Y = 3.0`，`LEG_REST_POSITION = (0, 3)`；左右腿使用相同规则。
- 四条马腿：`LEG_PIVOT_DROP_Y = 3.0`，全部腿使用相同规则；`_apply_leg_pose()` 以 y=3 作为动画基准。
- 未修改腿部动画幅度、周期、相位、马腿前后分组、伸展距离、旋转角度、上下位移、其他部件锚点、层级或骑乘偏移。

### 验证

- `unit_visual_test`：新增人物左右腿与四条马腿的枢轴断言，验证基础位置补偿 3 px、贴图可见位置不变、`offset.y` 下移 3 px。
- `party_panel_test`：通过，部队 UI 步兵/骑兵预览动画正常。
- 非 headless：`locomotion/run_1..4` / `idle`、`visual_probe_party_foot*` / `mounted*` 重新渲染。
- 未改变存档 Schema、战斗规则或单位属性。

---

## 2026-11-21 · 士兵待机与战斗动作表现二次优化

### 新增

- 部队 UI 预览待机动画：`UnitDetailPanel._process()` 复用 `UnitVisual.update_locomotion(delta, false)`；步兵播放人物待机，骑兵播放马匹/骑手待机；面板不可见时不推进，切换单位时 `reset_locomotion()`。
- 步兵待机头部独立微摆 `IDLE_HEAD_SWAY = 0.015`（跑动 `0.006`）。
- 战马跃马式四肢：两只前腿成组前伸、两只后腿成组后伸，随后同步收缩；组内错位 `0.12 rad`。
- 长矛方向性前摇/戳击：前摇沿攻击反方向后移 `2.5 px`，戳击沿攻击方向前伸 `6.0 px`；保持/恢复沿用 4 秒/0.35 秒。

### 变更

- 步兵腿部振幅：`RUN_LEG_SWING_X 4.0→1.5`、`RUN_LEG_LIFT_Y 1.8→0.6`、`RUN_LEG_ROTATION 0.10→0.04`；等幅反相关系不变。
- 马腿不再使用 0 / π / π/2 / 3π/2 的独立正弦；改为前腿组/后腿组相反相位，前后伸展 `3.5 px`、旋转 `0.09 rad`、上下位移 `0.25 px`。
- 马身增加伸展/收缩：跑动起伏 `4.5`、俯仰 `0.022 rad`、横向拉伸 `2%`、纵向压缩 `0.8%`。
- 长矛时间：前摇 `0.10→0.14s`、戳击 `0.12→0.14s`；戳击阶段从旋转保持改为位置前伸，保持阶段同时维持角度与位置。
- 伤害仍即时结算；没有将伤害延后到戳击阶段。

### 决策

- D067：待机动画复用、跃马式马腿与长矛前后摇。

### 验证

- 自动化通过：`unit_visual_test`、`combat_attack_rules_test`、`unit_controller_test`、`battle_scene_test`、`party_panel_test`、`player_control_test`、`mounted_unit_test`。
- 非 headless：`locomotion/run_1..4` / `idle`、`visual_probe_attack_windup/thrust/hold/recover`、`visual_probe_party_foot*` / `mounted*`。
- 未改变存档 Schema、战斗规则、单位属性或装备数据。

---

## 2026-11-21 · 战斗动作表现与攻击操作体验优化

### 新增

- 玩家自由攻击：左键在无敌人/空白处也会播放完整长矛动画并进入冷却，有有效目标时才结算伤害；`player_attack_at()` 返回值改为“攻击动作是否释放”。
- 长矛攻击后保持 `4.0s`（`SPEAR_POST_ATTACK_HOLD_TIME`，可按 3–5 秒配置），再以 `0.35s` 平滑恢复；连续攻击立即重新开始并重置保持时间。
- 骑乘战斗速度系数 `BATTLE_MOUNTED_MOVE_SPEED_MULTIPLIER = 0.84`：民兵 85→71.4、职业步兵 80→67.2、玩家角色 100→84；步兵仍为 0.6，大地图速度不变。
- `is_attack_pose_locked()`：只有旋转准备/戳击阶段锁定朝向，保持/恢复阶段允许移动与转身。
- `Tests/_debug/locomotion_probe`：5 倍比例输出步兵/骑兵跑步四相位与待机截图，用于人工检查动画。

### 变更

- 步兵双腿：改为等幅反相水平步态（`RUN_LEG_SWING_X=4.0`、`RUN_LEG_LIFT_Y=1.8`、`RUN_LEG_ROTATION=0.10`）；前摆腿抬起、后摆腿接地，待机平滑复位。
- 马匹：跑动身体起伏 `2.8→4.5`、周期 `0.48→0.50` 与人物同步；新增俯仰 `0.022 rad` 与压缩/伸展 `0.018`；马腿上下位移 `2.2→0.55`，改为水平 `1.8 px` + 旋转 `0.06 rad`；待机马腿位移降至 `0.10 px`。
- 初始部署边距 `SPAWN_MARGIN_X 220→160`，双方质心间距约 `786→906`；不改变队形结构与 Party Lane。
- `_unhandled_input` 不再拒绝战场边界外的鼠标点击，边界外点击按鼠标方向空挥。
- 玩家攻击动画期间朝向锁定缩小到挥动/刺出阶段。

### 决策

- D062：玩家攻击动作与命中判定解耦（自由攻击）。
- D063：长矛攻击后保持姿态并延迟恢复。
- D064：动画由马身整体动态与协调步态驱动。
- D065：骑乘战斗速度使用独立系数。
- D066：初始部署边距进一步缩短到 160。

### 验证

- 自动化通过：`unit_visual_test`、`combat_attack_rules_test`、`unit_controller_test`、`battle_scene_test`、`battle_formation_test`、`player_control_test`、`mounted_unit_test`。
- 非 headless 截图：`visual_probe_close/move/hold/recover/attack_left/attack_up/attack_down/legs_only`；`locomotion/run_1..4` 与 `idle`。
- 未改变存档 Schema；未修改 UnitConfig、坐骑装备加成、战斗结算或大地图速度。

---

## 2026-11-21 · 战斗移动、动画、实体碰撞与 360°攻击优化

### 新增

- 步兵/骑兵待机与移动动画：人物上半身起伏/倾斜、武器摇摆、双腿交替；马身/马头/四条马腿独立动画；影子稳定；实际位移驱动 + 0.12s 缓冲 + 0.18s 混合。
- 360°定向矩形攻击：鼠标/目标方向、旋转矩形、背后/横向/长度外排除、单次单目标。
- 武器攻击距离：`EquipmentConfig.weapon_attack_range`；`weapon_sword_01` 设为 14，默认长矛使用 UnitConfig。
- 实体碰撞：`MIN_BODY_DISTANCE=28` 的最小间距推开，与局部避让协同。
- 战斗移动速度系数 `0.6`；初始部署边距 `220`。
- 项目显示 1920×1080；战斗相机 2 倍整数缩放、向下偏移 30；大地图相机默认 1.5 倍。
- 玩家攻击方向来自鼠标世界坐标；攻击方向/目标锁定，武器动画与伤害同向。
- 测试：定向矩形、玩家四方向、武器距离、碰撞、待机/跑动/马匹动画、部署/相机/分辨率。

### 变更

- `VisualLayers`：四条马腿移到马身体之前（马鞍 -69、马腿 -71、马身 -72、人左腿 -80）。
- `HumanVisual` 拆出 `UpperBody`；`HorseVisual` 拆出 `HorseBodyRig`；四腿各自运动。
- 长矛动画从固定横向戳击升级为任意方向旋转；朝右由整体镜像保持矛尖方向。
- 玩家/AI 共用 `CombatRules` 矩形判定与 `UnitActor.play_attack(direction)`。
- 战斗移动速度：民兵 36 / 职业步兵 33 / 玩家角色 45；骑乘 51/48/60。大地图速度不变。
- 攻击动画与伤害独立：无有效目标不耗冷却/不播有效攻击；命中时两者同向。
- 显示：Viewport/窗口 1920×1080，Stretch 关闭；UI 原生 1920 布局。

### 决策

- D057：四条马腿显示在马身体之前。
- D058：待机/移动动画由实际位移驱动，人物/马匹 rig 分离，影子稳定。
- D059：战斗降速、部署距离与 1920×1080 显示方案。
- D060：武器攻击距离 + 360°定向矩形 + 单次单目标。
- D061：实体碰撞采用最小间距推开 + 局部避让。

### 验证

- 自动化通过：`unit_visual_test`、`combat_attack_rules_test`、`unit_controller_test`、`stat_calculator_test`、`mounted_unit_test`、`unit_manager_test`、`unit_party_serialization_test`、`battle_manager_test`、`formation_manager_test`、`battle_scene_test`、`battle_formation_test`、`player_control_test`、`party_panel_test`、`milestone2_flow_test`、`party_dialogue_test`、`player_character_data_test`、`battle_retreat_test`、`battle_side_result_test`、`ai_encounter_flow_test`、`ai_manager_test`、`faction_vision_test`、`player_encounter_test`、`player_battle_interaction_test`、`world_map_input_test`、`skeleton_smoke_test`、`milestone1_test`。
- 非 headless 实际截图：战斗/近距离、左右/上下攻击、恢复、主菜单、部队面板、结果面板；1920×1080 无裁切，士兵 2 倍整数像素放大。
- 未改变存档 Schema；未修改 BattleResult/经验/奖励/马匹库存规则。

---

## 2026-11-21 · 士兵层级、长矛动画与部队预览优化

### 新增

- `PartVisual`：通用部件贴图/Sprite2D 管理、整体朝向、缺失素材一次性警告。
- `HumanVisual`：人物影子、双腿、身体、罩袍、头部、缨饰、长矛枢轴与攻击动画。
- `HorseVisual`：骑马影子、四条独立马腿、马身、马鞍、马头。
- `VisualLayers`：跨人物/马匹组的最终 z 层级集中配置。
- 长矛四阶段动画：旋转准备 0.10s、戳击保持 0.12s、攻击后延迟 0.20s、恢复 0.20s；攻击角度 `-PI/2`。
- `UnitDetailPanel` 美术预览：独立 `SubViewport`，复用 `UnitVisual`，按真实 UnitData 显示步兵/骑兵外观。
- 玩家部队新增 2 名骑乘测试士兵（共 3 名骑乘职业步兵；玩家部队 7 人）。
- 测试：`unit_visual_test` 扩展；`party_panel_test` 增加预览；多个系统测试更新为 7 人/12 人计数。

### 变更

- 最终层级：武器 → 马头 → 缨饰 → 人头 → 人身体/罩袍 → 人右腿 → 马鞍/马身 → 人左腿 → 四条马腿 → 影子。
- 人物与马匹分组管理；人体双腿始终创建，马身/马鞍按层级自然遮挡。
- 骑乘时人物整体上移 15 像素；马匹与 UnitActor 世界坐标不变。
- 人物影子/骑马影子互斥；四条马腿为独立 Sprite2D。
- 长矛枢轴：48×96 素材左下角 `(24,18)`；身体锚点 `(33,18)` 映射到当前 48×96 画布 `(9,-14)`。
- 朝右时使用人物/马匹整体镜像，长矛动画指向目标；伤害仍即时结算。
- 新游戏马匹库存改为 3，全部由 3 名职业步兵装备，库存剩 0。

### 决策

- D052：人物/马匹分组 + VisualLayers 最终层级。
- D053：骑乘人物整体上移 15 像素。
- D054：长矛独立枢轴与四阶段动画。
- D055：SubViewport 部队预览复用 UnitVisual。
- D056：玩家部队 3 名骑乘测试单位。

### 验证

- 自动化测试通过：`unit_visual_test`、`combat_attack_rules_test`、`mounted_unit_test`、`unit_controller_test`、`battle_scene_test`、`battle_formation_test`、`player_control_test`、`party_panel_test`、`player_character_data_test`、`milestone2_flow_test`、`party_dialogue_test`、`battle_retreat_test`、`battle_side_result_test`、`ai_encounter_flow_test`、`unit_manager_test`、`unit_party_serialization_test`、`battle_manager_test`、`ai_manager_test`、`faction_vision_test`、`player_encounter_test`、`player_battle_interaction_test`、`world_map_input_test`、`skeleton_smoke_test`、`milestone1_test`。
- 非 headless 实际截图检查：
  - `visual_probe_battle/close/move/attack/attack_left/recover/legs_only`：层级、朝向、骑乘偏移、长矛横向戳击/恢复。
  - `visual_probe_party_foot/mounted`：部队详情步兵/骑兵预览。
- 未执行主菜单 UI 与跨进程重启测试（本次未触及）。
- 未改变存档 Schema；玩家部队成员数变化会随存档正常保存/读取。

---

## 2026-11-21 · 士兵美术显示与骑乘层级修复

### 根因

- `UnitVisual` 的 Sprite2D 使用相对负 `z_index`（-100～-8），而 `UnitActor.z_index` 为 0。
- `BattleScene._draw()` 在根节点 z=0 绘制整张战场背景，导致所有士兵部件落到背景之后被完全覆盖。
- `UnitActor._draw()` 的血条、名称（子节点）与选中圈在 z=0 之上，因此出现“只有 UI、没有士兵本体”的现象。
- 实际非 headless 渲染截图已复现并确认；提升 `UnitActor.z_index` 后恢复。

### 修复

- `UnitActor` 新增 `ACTOR_Z_INDEX = 200`；部件实际 canvas z = `200 + 部件相对 z`，全部高于背景。
- `UnitVisual` 层级集中配置；人体双腿始终创建，不再因骑乘状态隐藏。
- 骑乘层级调整为：影子 → 马腿 → 人体双腿 → 马身 → 马头 → 马鞍 → 身体 → 罩袍 → 武器 → 头部 → 缨饰；马身/马鞍自然遮挡人体双腿。
- 部件 Sprite2D 固定最近邻采样，像素画缩放保持清晰。
- 增加一次性资源加载失败日志（同一部件/路径只警告一次）；单个部件失败只跳过该部件。

### 验证

- 实际运行 `Tests/_debug/visual_probe.tscn`（非 headless）并检查截图：
  - 普通步兵、骑乘士兵、玩家角色均显示身体/头部/武器/影子/血条/名称/选中圈。
  - 骑乘单位保留人体双腿；隐藏马匹部件时双腿完整显示，证明没有被主动隐藏。
  - 玩家向右移动 23.75 像素，部件保持跟随；`Body` / `Head` 的 `flip_h = true`。
  - 玩家攻击命中，武器进入攻击闪光。
  - 不同阵营罩袍着色生效（玩家蓝色、商队金色），黑色描边与白色十字保留。
- 自动化测试通过：`unit_visual_test`、`battle_scene_test`、`unit_controller_test`、`mounted_unit_test`、`battle_formation_test`。
- 新增回归检查：`battle_scene_test` 验证每个士兵的身体/头部已加载、部件实际 z 高于背景、骑乘单位同时具有马匹部件与人体双腿。
- 未重复执行存档、战斗结算和大地图全量回归。

### 决策与问题

- D051：UnitActor 必须高于战场背景；人体双腿始终存在，马匹通过层级自然遮挡。
- KI358（士兵贴图完全不可见）与 KI359（骑乘隐藏人腿）已解决。
- KI349（独立缨饰/独立罩袍贴图缺失）仍保留；本次未虚构素材。

---

## 2026-11-21 · 阶段 5 后续优化：攻击判定、临时美术与骑兵系统

### 新增

- `CombatRules`：玩家与 AI 共用的攻击有效性入口（存活/敌对/冷却/射程）。
- `UnitVisual`：基于 `art/我的骑砍临时美术/` 实际 PNG 的可组合部件表现；步行/骑乘切换、阵营罩袍层、朝向翻转、攻击闪光与缺失素材回退。
- `Shaders/faction_tabard.gdshader`：临时阵营罩袍着色（只替换身体贴图的蓝色罩袍区域）。
- `UnitController.AIState`：SEEK / APPROACH / ATTACK；外围进攻点与目标失效重新索敌。
- `UnitManager.equip_mount()` / `unequip_mount()`：马匹库存消耗与返还。
- `PlayerProfile.get_item_count()` / `add_item(id, count)` / `remove_item(id, count)` 与 `inventory_counts`。
- `StatCalculator.compute_move_attack_bonus()` / `compute_effective_attack()`：骑乘移动攻击加成。
- 测试：`combat_attack_rules_test`、`mounted_unit_test`、`unit_visual_test`。

### 变更

- 攻击冷却、目标与移动状态明确属于攻击者；移除目标级攻击锁/受击阻塞，多名单位可同时攻击同一目标。
- 玩家左键攻击没有有效目标时不再消耗冷却、不播放攻击动作。
- 攻击距离统一为 `UnitData.attack_range + 2 × BODY_RADIUS`；玩家与 AI 不再分别硬编码。
- AI 在射程外继续接近，进入射程后停止移动并攻击；目标离开射程后重新追击。
- 新游戏玩家部队：3 民兵 + 1 名装备马匹的职业步兵 + 1 玩家角色（仍为 5 人）；测试马匹库存 2，消耗 1。
- `is_mounted` 改为 MOUNT 装备的派生状态；`UnitConfig.is_mounted` 仅保留兼容提示。
- 骑乘队形间距从 34 加宽到 46；局部避让半径调整为 38。
- 玩家角色与普通士兵共用 `UnitVisual` 部件架构。
- 部队面板/控制权转移列表显示“骑乘”。

### 决策

- D045：攻击冷却属于攻击者，允许多人围攻。
- D046：玩家与 AI 共用统一攻击有效性。
- D047：骑兵是 MOUNT 装备状态，不是独立兵种 ID。
- D048：骑乘属性由 StatCalculator 统一计算。
- D049：部件化临时美术与阵营罩袍着色。
- D050：物品数量采用增量字段兼容旧存档。

### 验证

- 实际执行并通过：`combat_attack_rules_test`、`mounted_unit_test`、`unit_visual_test`、`unit_controller_test`、`stat_calculator_test`、`unit_manager_test`、`unit_party_serialization_test`、`player_character_data_test`、`party_panel_test`、`battle_scene_test`、`player_control_test`、`battle_formation_test`、`milestone2_flow_test`、`battle_result_test`、`multi_party_battle_test`、`battle_retreat_test`、`battle_side_result_test`、`ai_manager_test`、`faction_vision_test`、`party_manager_test`、`formation_manager_test`、`battle_manager_test`、`milestone1_test`、`skeleton_smoke_test`。
- 未执行主菜单 UI、大地图输入/对话/遭遇交互与 Milestone 1 跨进程重启测试（本次未触及这些路径）。
- 未升级存档 Schema；旧存档缺少 MOUNT/`inventory_counts` 时按步兵与 1 件物品兼容。
- `art/` 没有独立缨饰与独立罩袍贴图；已记录 KI349，罩袍暂用身体贴图蓝色区域着色。
- 项目没有独立 `Equipment_System.md`；装备与马匹规则更新在 `Docs/Systems/Unit_System.md`，未新建重复文档。

---

## 2026-11-21 · 阶段 5 战斗结算与战后处理

### 新增

- `BattleResultData`：统一战斗结果（胜负/失败/撤退侧、参战快照、伤亡/存活、经验、金币/战利品、结束原因、finalized）。
- `PlayerProfile`：金币与物品栏，存于 `player` 字典。
- `Data/Units/player_hero.tres` 与 `UnitConfig/UnitData.is_player_character`。
- 玩家角色控制：WASD、斜向归一化、鼠标左键攻击、攻击冷却、金色控制圈与攻击闪光。
- 控制权转移面板：接管存活友军或观战；场景本地暂停。
- `FormationManager`：横向/纵深/松散/方阵站位。
- `BattleScene` 队形槽位、party lane、周期邻居缓存；`UnitController` 局部避让。
- 玩家侧撤退按钮与 `RETREATED` 结果。
- 战后经验/金币/装备战利品结算。
- 结果面板：多侧名称、伤亡/存活、经验、金币/战利品。
- 测试：`formation_manager_test`、`battle_result_test`、`player_character_data_test`、`player_control_test`、`battle_formation_test`、`battle_side_result_test`、`battle_retreat_test`。

### 变更

- 新游戏玩家部队：3 民兵 + 1 职业步兵 + 1 玩家角色（共 5 人）。
- `BattleManager.finish_battle()` 先生成/应用经验与奖励，再写回 HP、移除阵亡、解锁部队。
- 屏幕/离屏/中途加入共用同一结算入口；同一战斗只结算一次。
- `BattleScene` 按战斗侧统计存活；一支部队全灭但同侧仍有友军时继续。
- 玩家角色被击败只影响当前控制，不直接判负；可接管或观战。
- 玩家输入只控制单个单位；旧 `command_player_units()` 保留为调试入口。
- 玩家档案金币/物品与玩家角色身份进入存档；未升级 Schema。
- 结果面板显示预览；点击返回大地图时执行最终结算。

### 决策

- D041：玩家角色是普通 Unit，控制权与身份分离。
- D042：部队槽位 + 单位局部避让。
- D043：统一 BattleResultData 与战后结算。
- D044：玩家档案与奖励写入 player 字典。

### 验证

- 实际执行并通过：`formation_manager_test`、`battle_result_test`、`player_character_data_test`、`player_control_test`、`battle_formation_test`、`battle_side_result_test`、`battle_retreat_test`、`unit_controller_test`、`battle_manager_test`、`battle_scene_test`、`milestone2_flow_test`、`party_panel_test`、`unit_party_serialization_test`、`unit_manager_test`、`stat_calculator_test`、`skeleton_smoke_test`、`milestone1_test`、`milestone1_flow_test`、`milestone1_restart_test`（save + load）、`ai_manager_test`、`ai_encounter_flow_test`、`player_encounter_test`、`player_battle_interaction_test`、`party_dialogue_test`、`world_map_input_test`、`faction_vision_test`、`multi_party_battle_test`。
- 未执行 `main_menu_ui_test`（本次未改主菜单）。
- 未改变存档 Schema；旧存档缺少 `is_player_character` / 玩家金币 / 物品时使用安全默认值。

---

## 2026-11-21 · 阶段 4 AI 遭遇与玩家中途参战交互完善

### 新增

- `EncounterManager`：统一负责 AI 遭遇判定、玩家中途参战检测、停止部队与战斗创建/加入委托。
- `EncounterManager.update_player_battle_interaction()`：玩家接近进行中的离屏战斗时生成交互请求。
- 交互距离常量：`AI_ENCOUNTER_RADIUS = 50`、`BATTLE_INTERACTION_RADIUS = 55`、`BATTLE_INTERACTION_EXIT_RADIUS = 90`。
- `EventBus.player_battle_interaction_requested(interaction_id, battle_id)`。
- `GameManager.PAUSE_REASON_BATTLE_INTERACTION = &"battle_encounter_dialogue"`。
- WorldMap `BattleInteractionPanel`：显示交战方与持续时间，提供“加入战斗/离开”。
- `EncounterManager.decline_battle_interaction()` 与拒绝记录，避免离开后原地重复弹窗。
- 测试：`player_battle_interaction_test`。

### 变更

- 原先 `WorldMapManager` 中的遭遇检测迁移到 `EncounterManager`；WorldMapManager 只保留移动、跟随与边界。
- `WorldSimulation` 顺序为移动 → 统一遭遇 → 玩家中途参战检测 → AI；存在待处理交互时跳过该 tick 的 AI。
- 移除玩家接近离屏战斗时自动加入的逻辑，改为先暂停并弹出加入/离开面板。
- 加入：`try_join_battle()` 加入已有 BattleSession，不创建重复战斗；离开：NPC 战斗继续，玩家停在原地。
- `ai_encounter_flow_test` 更新为：接近离屏战斗先看到交互面板，点击“加入战斗”后进入已有战斗。
- 战斗结束、战斗 ID 变化、玩家已参战或异常关闭时自动关闭面板并清理 `battle_encounter_dialogue`。
- 不改变存档 Schema；攻击意图、交互 ID 与拒绝记录均为运行时状态。

### 决策

- D040：新增 `EncounterManager`，区分强制遭遇与玩家中途参战；D038 的实现位置迁移到新管理器。

### 验证

- 实际执行并通过：`player_battle_interaction_test`、`ai_encounter_flow_test`、`ai_manager_test`、`faction_vision_test`、`multi_party_battle_test`、`world_map_input_test`、`player_encounter_test`、`battle_manager_test`、`battle_scene_test`、`party_dialogue_test`、`milestone2_flow_test`、`milestone1_test`、`skeleton_smoke_test`。
- 未执行 `unit_controller_test`、`main_menu_ui_test`。

---

## 2026-11-21 · 阶段 4 AI 遭遇行为优化

### 新增

- `PartyData.attack_intent`：运行时攻击/拦截意图，不进入存档。
- `WorldMapManager.update_encounters()`：统一大地图遭遇判定，距离 `AI_ENCOUNTER_RADIUS = 50`（后续迁移到 `EncounterManager`，见顶部条目）。
- `WorldMapManager` 待处理玩家遭遇（唯一 `encounter_id`）、`has_pending_player_encounter()` / `clear_pending_player_encounter()`。
- `EventBus.player_encounter_requested(encounter_id, attacker_party_id, target_party_id)`。
- `GameManager.PAUSE_REASON_ENCOUNTER_DIALOGUE = &"encounter_dialogue"`。
- WorldMap `PlayerEncounterPanel`：敌对部队名称、阵营、兵力、遭遇描述与唯一“战斗”按钮。
- `WorldMap.cancel_player_encounter()`：异常关闭时清理自身暂停与待处理遭遇。
- 测试：`player_encounter_test`；扩展 `ai_manager_test`、`world_map_input_test`。

### 变更

- 遭遇判定从 AIManager 的“距离 24 直接开战”改为 WorldMapManager 统一判定：
  - 双方有效、阵营敌对、距离 <= 50、至少一方攻击意图指向对方；
  - AI 对 AI 创建/加入离屏战斗；玩家被主动拦截进入遭遇对话。
- `WorldSimulation` 顺序为移动 → 遭遇 → AI；存在待处理玩家遭遇时跳过该 tick 的 AI。
- AI 不再直接为玩家目标创建屏幕战斗；改为遭遇对话后由玩家选择战斗。
- 强盗目标选择改为动态评分：商队 300 / 治安队 200 / 玩家 100 / 其他 50，减距离 ×0.1；切换阈值 30。
- 追逐玩家时若出现评分明显更高的商队，会重新评估并切换。
- NPC 速度：治安队 120、强盗 100、商队 80；玩家 150。旧存档速度不被重置。
- 战斗场景仍按战斗侧处理；遭遇对话不创建战斗，直到玩家选择“战斗”。

### 决策

- D038：大地图遭遇由 `WorldMapManager` 统一判定，AI 只维护攻击意图。
- D039：强盗动态目标评分、切换阈值与玩家遭遇对话。

### 验证

- 实际执行并通过：`ai_manager_test`、`ai_encounter_flow_test`、`faction_vision_test`、`multi_party_battle_test`、`world_map_input_test`、`player_encounter_test`、`battle_manager_test`、`battle_scene_test`、`party_dialogue_test`、`milestone2_flow_test`、`milestone1_test`。
- 实现阶段另验证：`party_panel_test`、`stat_calculator_test`、`unit_manager_test`、`party_manager_test`、`unit_party_serialization_test`、`skeleton_smoke_test`、`milestone1_flow_test`、`milestone1_restart_test`（save + load）。
- 未执行 `unit_controller_test`、`main_menu_ui_test`。
- 未改变存档 Schema；攻击意图与遭遇状态为临时运行时数据。

---

## 2026-11-21 · 阶段 4 大地图阵营生态与动态遭遇

### 新增

- `FactionManager`：玩家 / 商队 / 强盗 / 治安队 / 本地势力注册与友好/中立/敌对查询。
- `VisionManager`：距离视野、可见部队列表、敌对/友方/中立筛选、最近敌对目标、`can_see()`。
- `PartyAIType.BANDIT` / `GUARD`；`OrderType.FOLLOW_PARTY`。
- “山道强盗”测试部队与强盗游荡路线。
- 强盗 AI：目标优先级、持续追击、失去视野后清除目标并恢复游荡。
- 治安队 AI：优先拦截威胁商队的强盗、恢复巡逻、响应附近战斗。
- `BattleParticipant` 与多战斗侧数据结构；`BattleSession` 增加 `participants` / `side_*` / `winning_side_index` / `offscreen` / `paused_world` / `player_involved`。
- `BattleManager.start_battle_by_sides()`、`get_join_side()`、`try_join_battle()`、`tick()`、`resolve_current_battle_now()`。
- 离屏 AI 对 AI 自动结算（10 世界秒）与第三方中途加入。
- 玩家接近离屏战斗自动加入并进入 `BattleScene`；`battle_started` 信号自动切换场景（后续改为加入/离开面板，见顶部条目）。
- 玩家部队跟随移动目标（0.5 世界秒刷新）。
- `EventBus.battle_participant_joined`。
- 测试：`faction_vision_test`、`multi_party_battle_test`、`ai_encounter_flow_test`；扩展 `ai_manager_test`、`world_map_input_test`。

### 变更

- 商队、治安队速度 220 → 110；强盗 135；玩家保持 150。
- 新游戏阵营划分：玩家 / 河畔商队（商队）/ 北境巡逻队（治安队）/ 山道强盗（强盗）；地点仍为本地势力。
- 玩家点击移动中的有效部队进入跟随；静止部队仍为普通移动。
- 敌对部队不再弹出对话，由 AI 主动追击并触发战斗。
- `BattleScene` 按战斗侧生成单位与敌人列表，玩家输入作用于实际所在侧；结果按获胜侧显示。
- `BattleManager.finish_battle` 解锁全部参战部队；离屏战斗不压入/移除 `battle` 暂停。
- `WorldContext` 装配 `FactionManager` / `VisionManager`；`WorldSimulation` 每 tick 推进离屏战斗计时。

### 决策

- D035：阵营关系与视野查询集中到公共管理器。
- D036：多战斗侧、离屏自动结算与中途加入。
- D037：玩家跟随使用 `FOLLOW_PARTY` + 0.5 世界秒刷新。

### 验证

- 实际执行并通过：`faction_vision_test`、`ai_manager_test`、`multi_party_battle_test`、`ai_encounter_flow_test`、`world_map_input_test`、`party_dialogue_test`、`battle_manager_test`、`battle_scene_test`、`milestone2_flow_test`、`party_panel_test`、`stat_calculator_test`、`unit_manager_test`、`party_manager_test`、`unit_party_serialization_test`、`skeleton_smoke_test`、`milestone1_test`、`milestone1_flow_test`、`milestone1_restart_test`（save + load）。
- 未执行 `unit_controller_test`、`main_menu_ui_test`。
- 未改变存档 Schema；`ai_type` / `current_order` 仅扩展枚举值，`current_target_id` / `current_order` 继续保存跟随与追击状态。

---

## 2026-11-21 · 阶段 3 Step 3 士兵成长、装备属性与部队管理面板

### 新增

- `UnitConfig` 等级成长字段：`max_level` / `base_exp_to_next_level` / `exp_growth_per_level` / `hp_per_level` / `attack_per_level` / `move_speed_per_level` / `attack_range_per_level`；新增 `exp_to_next_level()`。
- `EquipmentConfig` 校验、槽位字符串映射、显示名与属性加成文本。
- `Data/Equipment/` 五个示例装备：铁剑、木盾、铁盔、皮甲、普通战马。
- `UnitManager` 配置注册/查询、`add_exp()`、`get_exp_to_next_level()`、`equip_item()`、`unequip_slot()`、`recalculate_stats()`、`recalculate_all_stats()`。
- 士兵独立名称：创建时生成“兵种名 + 两位编号”，名称随存档保存。
- `PartyPanel` / `PartyMemberItem` / `UnitDetailPanel`：大地图部队管理面板。
- 大地图顶部“部队”按钮。
- 测试：`party_panel_test`；扩展 `stat_calculator_test`、`unit_manager_test`、`unit_party_serialization_test`。

### 变更

- `StatCalculator` 从“复制兵种基础属性”升级为完整公式：基础值 + 等级成长 + 装备加成；`current_hp` 只做上限 clamp。
- `UnitManager.create_unit()` 复制并校验默认装备、初始化等级/经验、生成独立名称。
- `WorldContext._ready()` 扫描 `Data/Units` 与 `Data/Equipment` 注册静态配置；读档后调用 `recalculate_all_stats()`。
- 读档缺失名称时回填兵种模板名称；无效装备引用报告并清理。
- 部队管理面板打开时压入 `ui_panel` 暂停原因，关闭时只移除本面板原因；基础倍率保持不变。
- 大地图交互检测与输入屏蔽包含部队管理面板。
- 职业步兵成长参数高于民兵（每级 +6 HP / +2 攻击）。

### 决策

- D033：等级成长与装备加成统一由 `StatCalculator` 计算，配置注册在 `UnitManager`。
- D034：部队管理面板只读，使用 `ui_panel` 暂停原因栈。

### 验证

- 实际执行并通过：`stat_calculator_test`、`unit_manager_test`、`unit_party_serialization_test`、`party_panel_test`、`world_map_input_test`、`party_dialogue_test`、`milestone2_flow_test`、`milestone1_test`、`milestone1_restart_test`（save/load 两阶段）。
- 未改变存档 Schema；旧存档缺失等级/经验/装备/名称时使用安全默认值。
- 未执行无关的 `unit_controller_test` / `battle_scene_test` / `ai_manager_test`（本次未改其接口语义）。

---

## 2026-11-21 · 阶段 2 Step 2 NPC 自主巡逻与大地图输入优化

### 新增

- `PartyData.PartyAIType`：`NONE` / `TRADE_ROUTE` / `PATROL`。
- `PartyData.ai_type`、`ai_route_index`、`ai_route_settlement_ids`，参与序列化并兼容旧存档。
- `AIManager` 商队往返、巡逻循环、玩家/战斗/失效部队跳过。
- `ai_manager_test`：商队/巡逻循环、跳过规则、边界、AI 字段序列化。
- `world_map_input_test`：数字键、UI 屏蔽、点击切 1x、真实 tick 下 NPC 移动。

### 变更

- 河畔商队通过 stable `settlement_id` 在橡木村与河畔村之间循环。
- 北境巡逻队按四个固定点循环，`ai_route_index` 保存进度。
- 新游戏玩家速度从 300 调整为 150；NPC 保持 220。
- 顶部主键区 `1` / `2` / `3` 对应暂停 / 1x / 2x；小键盘与 echo 不触发。
- 玩家点击有效地图并成功设置目标后，基础倍率自动切为 1x。
- 保存面板、地点面板、部队对话打开时屏蔽快捷键与地图点击。
- 全员阵亡的部队在战斗结算后设为 `DISABLED`，停止 AI 与世界模拟。
- 时间按钮与快捷键统一走 `_set_world_speed()`。

### 决策

- D031：NPC 大地图 AI 状态存放在 `PartyData`；路线使用 stable ID。
- D032：时间快捷键与点击恢复 1x 只修改基础倍率，不清除暂停原因。

### 验证

- `ai_manager_test`、`world_map_input_test`、`party_dialogue_test` 通过。
- `unit_party_serialization_test`、`battle_manager_test`、`battle_scene_test`、`milestone2_flow_test`、`skeleton_smoke_test`、`milestone1_test`、`milestone1_flow_test` 回归通过。
- 未改变存档 Schema；旧存档缺失 AI 字段时默认为无 AI。

---

## 2026-11-20 · Milestone 2 Step 2 大地图遭遇与首次实战

### 新增

- `PartyDialoguePanel`：显示部队名称、阵营、兵力，提供离开/发起战斗。
- `Scenes/Battle/battle.tscn` 与 `BattleScene`：战场、士兵生成、玩家点击命令、结果面板。
- `UnitActor`：程序绘制士兵、阵营颜色、朝向、血条与名称。
- `UnitController`：自动索敌、移动、攻击、受伤、死亡与手动移动命令。
- `BattleSession` 新增双方 `unit_id` 列表与阵营字段。
- `WorldInitializer.create_test_battle_forces()`：玩家与河畔商队各 3 民兵 + 2 职业步兵。
- 测试：`unit_controller_test`、`battle_manager_test`、`party_dialogue_test`、`battle_scene_test`、`milestone2_flow_test`。

### 变更

- `BattleManager.start_battle()`：校验部队、阵营、可用性与存活士兵，生成 `BattleUnitState`，锁定部队并压入 `battle` 暂停。
- `BattleManager.finish_battle()`：写回存活 HP，移除阵亡单位并删除 `UnitData`，解锁部队，清理会话，防止重复结算。
- `GameManager` 新增 `PAUSE_REASON_BATTLE`；战斗期间 `save_game()` 返回 `ERR_BUSY`。
- 屏幕内战斗 WorldTime 改为 0（暂停原因栈），`set_battle_mode(0.5)` 保留给未来离屏战斗。
- 大地图新增部队遭遇检测与对话 UI；离开后恢复此前时间状态。
- `unit_party_serialization_test` 开始时清理新游戏预置的测试士兵。

### 决策

- D027：战斗会话、场景与结算职责分离。
- D028：屏幕内战斗暂停世界时间，替代 D008 的屏幕内 0.5 倍速方案。
- D029：阵亡单位移除归属并删除数据；存活单位写回剩余 HP。
- D030：初始测试兵力为临时调试配置，后续由招募系统替换。

### 验证

- Step 1 四个单元测试、`unit_controller_test`、`battle_manager_test`、`party_dialogue_test`、`battle_scene_test`、`milestone2_flow_test` 全部通过。
- `skeleton_smoke_test`、`milestone1_test`、`milestone1_flow_test` 回归通过。
- 未修改存档 Schema；测试存档已清理。

---

## 2026-11-20 · Milestone 2 Step 1 士兵数据层

### 新增

- `Data/Units/infantry_militia.tres`（民兵）与 `infantry_trained.tres`（职业步兵）兵种配置。
- `StatCalculator` 基础实现：`compute_final_stats()` / `apply_to_unit()` 统一初始化 `max_hp`、`attack`、`attack_interval`、`move_speed`、`attack_range`。
- `PartyManager.transfer_member()`：转队接口，与 `add_member()` 共用底层规则。
- `PartyManager.validate_membership_consistency()`：校验成员存在、部队存在、唯一归属与双向一致。
- `Tests/UnitTests/`：`unit_manager_test`、`party_manager_test`、`stat_calculator_test`、`unit_party_serialization_test`。

### 变更

- `UnitManager.create_unit()` 通过 `StatCalculator` 初始化属性，出生满血并清空归属。
- `UnitManager.remove_unit()`、`PartyManager.remove_party()` 改为返回 `bool`。
- `UnitManager.add_unit()` / `PartyManager.add_party()` 拒绝重复 ID，失败时原实体不变。
- `PartyManager.add_member()` 支持原子转队：先从所有其他部队移除，再写入目标部队；要求阵营一致。
- `remove_member()` 只清空归属，不删除 `UnitData`；`remove_party()` 清空成员归属并保留单位。
- `WorldContext.load_from_save_data()` 在两个仓储恢复后校验成员关系，失败时报告错误并拒绝加载。
- `load_from_dict()` 遇到重复实体 ID 时报错并跳过，不再静默覆盖。

### 修复

- 一个士兵可能同时存在于两支部队成员列表（D024）。
- 重复实体 ID 静默覆盖（D024）。
- 删除已归属士兵后产生悬空成员引用（D024）。
- 读档后缺少士兵-部队关系校验（D025）。

### 验证

- 4 个新增单元测试全部通过。
- `skeleton_smoke_test`、`milestone1_test` 回归通过。
- 未修改存档 Schema；测试存档已清理。

---

## 2026-11-20 · 测试范围控制规范

### 变更

- 引入 L1–L4 测试分级：局部、关联、集成、全量。
- 默认只运行验证本次修改的最小测试集；公共接口/核心数据/跨系统改动扩大范围；重大重构与里程碑才运行全量。
- 开发前必须说明改动文件、涉及系统、接口影响、将执行与不执行的测试；完成后汇报测试结果与未验证风险。
- 更新 `Docs/03_Design_Conventions.md`、`Docs/00_Project_Index.md`、`Docs/02_Development_Roadmap.md`。

---

## 2026-11-20 · V0.4 Milestone 1 完成

### 新增

- `WorldInitializer`：生成世界 ID、3000×2000 地图、玩家部队、2 支 NPC 部队、4 个地点。
- `SettlementManager`：地点仓储、创建、查询、序列化，接入 `WorldContext`。
- `SaveData` Schema v2：世界 ID、创建时间、世界尺寸、玩家部队 ID。
- `SaveManager`：临时文件 + 校验 + `.bak` 备份替换；存档头、列表、最近有效存档。
- `WorldContext.to_save_data()` / `load_from_save_data()`。
- `GameManager.save_game()` / `continue_game()` / 完整读档流程。
- `TimeManager.get_base_world_speed()` / `restore_world_time()`。
- 大地图场景：草地/道路/河流背景、部队/地点图标、摄像机跟随/平移/缩放。
- 主菜单：新游戏、继续、读取列表、设置占位、退出。
- 大地图 UI：世界时间、暂停/1x/2x、玩家坐标、保存面板、返回主菜单。
- 地点交互：40 像素触发、线段检测、到达停止、暂停、离开仍暂停。
- `UiTheme`：中文字体主题，覆盖 UI 与地图图标标签。
- 测试：`milestone1_test.tscn`、`milestone1_flow_test.tscn`、`main_menu_ui_test.tscn`、`milestone1_restart_test.tscn`（跨进程存档）。

### 变更

- `WorldMapManager.update_party_movement()` 实现直线移动、到达判定、边界 clamp。
- `PartyIcon` / `SettlementIcon` / `MapBackground` 程序绘制表现。
- 主菜单与大地图 UI 改为程序化构建，关键控件使用稳定名称。
- 初始实体 ID 使用 `WORLD_000001` / `PARTY_000001` / `SETTLEMENT_000001`，而非需求示例中的 `settlement_001`（D019）。

### 验证

- 原有 18 项冒烟测试通过。
- Milestone 1 数据/UI 测试、端到端流程测试、主菜单 UI 测试全部通过。
- 主场景无头启动无解析错误与运行时报错。
- 测试存档已清理，`user://saves/` 无残留。

---

## 2026-11-20 · V0.3 架构基线

### 新增

- 建立 `Docs/` 项目记忆文档体系：总索引、核心架构、路线、规范、系统文档、开发状态。
- 建立工程目录骨架：`Scripts/`、`Scenes/`、`Data/`、`Tests/`。
- 注册 5 个 Autoload：`EventBus`、`TimeManager`、`SaveManager`、`SceneManager`、`GameManager`。
- 实现 `TimeManager` 固定步长世界 tick（0.1 秒，单帧最多 10 tick）。
- 实现 JSON 存档基础读写与槽位列表接口。
- 定义核心实体数据类：`UnitData`、`PartyData`、`LordData`、`SettlementData`、`FactionData`。
- 定义静态配置类：`UnitConfig`、`EquipmentConfig`、`FactionConfig`。
- 建立 `WorldContext` + `WorldSimulation` 世界会话结构。
- 建立 `BattleSession` / `BattleUnitState` / `BattleManager` 战斗会话骨架。
- 建立冒烟测试并通过全部检查。

### 决策

- 大地图采用俯视平面；小场景采用横版侧视 + 纵深移动。
- 静态配置使用 `Resource`，运行时实体使用 `RefCounted`，存档使用 JSON。
- 用 `WorldContext` + `WorldSimulation` 替代源规划中的单一 `WorldManager`。
- 暂停使用“原因栈”，而不是单一布尔值。
- 不使用 `Engine.time_scale` 或 `get_tree().paused` 实现游戏暂停。

### 版本管理

- 初始化本地 Git 仓库，默认分支 `main`。
- 创建私有远程仓库并推送首个提交：<https://github.com/WuYiWoYi/wodeqikan>。
- 仓库级代理配置为 `http://127.0.0.1:10808`。

### 未决

- 离屏 AI 对 AI 战斗是否自动结算，见 `Development/Known_Issues.md`。
- 大地图坐标尺度、缩放与地图尺寸未定。
- 渲染器是否从 Forward+ 切换到 Compatibility 待性能验证。

### 来源

- 基于《2D 中世纪沙盒战略游戏核心架构设计与开发规划 V0.2》。
