# 村庄、城镇与城堡系统

**核心数据：** `Scripts/Entities/Settlement/settlement_data.gd`
**核心逻辑：** `Scripts/Core/World/settlement_manager.gd`
**状态：** 数据仓储、地图图标、基础交互面板、村庄/城镇/城堡独立小场景入口、封地归属、采邑储备、冒险者候选人、村庄头人人物数据、城镇要人（商人/铁匠）与文化字段、村庄/城镇市场入口、村庄特产/户数/经济状态、全地点户数初始化、按繁荣度统一税收、城镇/城堡存粮与户数/繁荣度每日动态、城镇酒馆入口、城堡人口与驻军初始化、城镇巡逻守军与双向调动已实现

---

## 1. SettlementData

| 字段 | 说明 |
|---|---|
| `settlement_id` | `SETTLEMENT_000001` |
| `display_name` | 显示名 |
| `settlement_type` | VILLAGE / TOWN / CASTLE |
| `world_position` | 大地图坐标（像素） |
| `faction_id` | 所属阵营 |
| `family_id` | 视觉家族 `FAMILY_*`；用于徽章、名称与外观 |
| `culture_id` | 地点文化 `CULTURE_*`；初始地图创建时按视觉家族文化确定一次并持久化，之后不因领地易主或所属家族变化重算；空字符串是合法状态（两个未定文化城堡） |
| `owner_house_id` | 政治家族 `HOUSE_*`；封地归属与征召授权的唯一权威，空字符串表示无主 |
| `scene_path` | 该地点小场景路径；新游戏按类型写入村庄/城镇/城堡模板，旧存档为空时按类型回退 |
| `population` | 旧字段；仅作采邑征召成本与补充周期因子。城堡新档/旧档初始化一次为 80–120。地点人口统计与 UI 不读取该字段，统一使用 `households` |
| `population_initialized` | 城堡人口是否已完成一次性初始化；持久化，避免读档重复随机 |
| `garrison_initialized` | 城堡驻军是否已完成一次性初始化；持久化，避免读档重复生成 |
| `prosperity` | 繁荣度（浮点）；税收、粮食消耗、采邑补充周期与高/低繁荣户数规则的输入。新世界初始化：城镇 1000–2000、城堡 200–400，每座独立随机一次（含端点）；村庄与户数处于同一数量级（约 1 户 ≈ 1 点繁荣度，含稳定 key 的 ±5% 差异）。读档沿用存档值，不覆盖、不重新随机 |
| `households` | 户数；粮食产出、缺粮/低繁荣损失与 UI 人口口径；不再直接决定税收 |
| `food_stock` / `food_stock_capacity` | 城镇/城堡存粮与容量（默认 500）；村庄固定为 0 |
| `food_stock_daily_change` / `food_report` | 当日存粮净变化与来源明细 |
| `last_food_settled_day` / `food_shortage_days` / `food_procurement_active` | 最近结算日、连续缺粮天数、城镇市场采购状态 |
| `pending_caravan_deliveries` | 上次结算以来已入库的村民队伍粮食明细 `{村庄 ID: 数量}`（旧存档可能仍为 `{村庄名: 数量}`）；粮食已计入 `food_stock`，该字段只用于追溯并随存档保存 |
| `household_daily_change` / `household_report` | 最近一次结算的户数日变化与来源明细 |
| `pending_household_changes` / `pending_prosperity_changes` | 上次结算以来由采邑征召等外部系统追加的待结算明细；结算时并入日报后清空，避免跨日累计 |
| `prosperity_daily_change` / `prosperity_report` | 最近一次结算的繁荣度日变化与来源明细 |
| `tax_base` | 兼容保留字段；当前税收计算已不使用 |
| `tax_income_per_day` | `TaxCalculator` 按繁荣度 × 税率计算后的每日税收缓存（浮点，两位小数） |
| `fief_recruitment_stock` | 当前可征召采邑组数 |
| `fief_recruitment_capacity` | 采邑储备上限；城镇/城堡为 0 |
| `fief_recruitment_elapsed` | 距离下一组储备补充的累计世界秒 |
| `adventurer_candidates` | 村庄冒险者候选人列表 |
| `adventurer_refresh_elapsed` | 距离下一名候选人的累计世界秒 |
| `village_elder` | 村庄头人 `VillageElderData`；仅村庄使用，稳定 `ELDER_*` ID，由 `SettlementManager.ensure_village_elders()` 创建/补齐；姓名按村庄文化姓名池首次分配并持久化，头人个人关系独立保存 |
| `town_merchant` / `town_blacksmith` | 城镇要人 `SettlementNotableData`；仅城镇使用，稳定 `NOTABLE_*` ID，由 `SettlementManager.ensure_town_notables()` 创建/补齐；姓名按城镇文化姓名池首次分配并持久化。商人是现有市场入口人物，铁匠本阶段只作为可交谈的城镇要人，不提供锻造功能 |
| `garrison_unit_ids` | 驻军单位 ID |
| `is_under_siege` | 是否被围城 |
| `map_key` | 大地图定义的稳定地点 key；用于匹配村庄特产配置，旧存档缺失时按显示名回退 |
| `parent_settlement_id` | 村庄所属城堡/城镇的运行时 `settlement_id`；由 `SettlementManager` 依据地图虚线唯一推导，仅村庄使用，空表示未确定 |
| `households` | 地点户数；决定村庄动态库存上限、粮食产出与缺粮/低繁荣损失。村庄/城镇/城堡均使用，新世界按类型随机一次并持久化，不因进出场景或读档重掷 |
| `households_initialized` | 户数是否已完成一次性初始化；持久化，旧存档缺失时只补一次 |
| `village_specialty_item_ids` | 村庄特产物品 ID 列表；由 `VillageSpecialtyConfig` 按 `map_key` 配置，旧存档自动补齐 |
| `economic_state` | `NORMAL` / `DESTROYED`；破坏村庄停止产出与补货但保留库存 |

初期只需要基础信息，其他字段逐步增加。

### 1.1 SettlementManager

`SettlementManager` 由 `WorldContext` 持有，职责：

- 依据 `IdGenerator` 创建地点，ID 格式 `SETTLEMENT_000001`。
- 按 ID 查询/删除地点。
- `to_dict()` / `load_from_dict()` 存档序列化。
- `apply_village_attachments(definition)`：依据 `WorldMapDefinition.roads` 中剩余的村庄—城堡/城镇虚线，重建 `parent_settlement_id`；0 个或多个候选端点时保持为空，不猜测。
- `get_parent_settlement(village_id)` / `get_villages_of(settlement_id)`：只读查询，城堡与城镇允许没有附属村庄。
- `ensure_cultures(family_registry)`：只有地点文化为空时，按 `family_id → FamilyConfig.culture_id` 补一次；无视觉家族的地点保持空文化。
- `ensure_village_elders(id_generator)`：为每个村庄补齐唯一 `VillageElderData`；已有有效头人原样保留，重复调用不重建，新 ID 避开全部已有 ID。旧档占位名按村庄文化姓名池一次性补齐，空文化保持占位名。
- `ensure_town_notables(id_generator)`：为每个城镇补齐商人与铁匠各一名；已有有效记录、姓名与文化原样保留，重复调用不重建。
- `get_village_elder(elder_id)` / `get_village_elder_for_village(village_id)` / `get_all_village_elders()`：只读查询，按稳定 ID 去重。
- `validate_village_attachments()` / `build_village_attachment_report()`：完整性检查与调试报告。
- 不负责地图图标、交互面板或地点模拟。

初始地点以 `Data/WorldMap/world_map_definition.tres` 为唯一来源：当前共 61 个（36 村庄、8 城镇、17 城堡），坐标由参考图像素 × 5 得到。地点 ID 由 `IdGenerator` 按创建顺序生成，不在文档中固定。

只有以下 7 个地点保留旧世界已确认的所有权，其余 54 个无主；重建地图不按位置补写归属：

| 名称 | 类型 | 世界坐标 | 旗帜家族 `family_id` | 政治归属 `owner_house_id` |
|---|---|---|---|---|
| 巴里 | 村庄 | (3606, 2286) | `FAMILY_BARI` | `HOUSE_BARI` |
| 灰石堡垒 | 城堡 | (3865, 944) | `FAMILY_BURKNANIA` | `HOUSE_BARI` |
| 墨西西 | 村庄 | (5247.5, 4949) | `FAMILY_MOXIXI` | `HOUSE_MOXIXI` |
| 伯克纳尼亚 | 城镇 | (1944, 607.5) | `FAMILY_BURKNANIA` | `HOUSE_BURKNANIA` |
| 伯克纳 | 村庄 | (2463, 973.5) | `FAMILY_BURKNANIA` | `HOUSE_BURKNANIA` |
| 奥林德斯堡 | 城堡 | (4817.5, 4233) | `FAMILY_OLIN` | `HOUSE_OLIN` |
| 奥林 | 村庄 | (5439, 4386) | `FAMILY_OLIN` | `HOUSE_OLIN` |

- 灰石堡垒体现“旗帜家族 ≠ 政治归属”：视觉旗帜来自伯克纳家族，所有权属于巴里家族。
- 地点最短间距 ≥ 250 世界像素；全部位于不规则边界内且不在湖泊/山脉中。名称标签在默认 1.5x 缩放下不重叠，最小 0.5x 下可能重叠（KI545）。
- 旧存档保留原坐标与原所有权，不迁移到新布局。

## 2. 地点交互

```text
玩家左键点击地点（点击判定半径 45）
  ├── 玩家与地点距离 <= 40（交互半径）
  │     → WorldMapManager.stop_party(玩家)
  │     → TimeManager.set_base_world_speed(0)
  │     → TimeManager.push_pause(&"ui_panel")
  │     → 立即打开左侧交互面板
  └── 否则：
        → 记录待交互地点 ID
        → WorldMapManager.set_party_target(玩家, 地点坐标)
        → 基础倍率切回 1x，世界继续运行
        → 玩家部队自动移动
        → 到达交互半径且移动停止后：
              → 清空待交互 ID
              → stop_party + 基础倍率 0 + push_pause(ui_panel)
              → 打开左侧交互面板
  → 显示名称、类型
  → 村庄：显示“进入村庄” + “购买补给” + “离开地点”
  → 城镇：显示“进入城镇” + “交易市场” + “离开地点”
  → 城堡：显示“进入城堡” + “离开地点”
```

触发检测位于大地图场景控制器：

- 点击地点只代表“前往该地点”；远距离点击不会立即打开面板、停止部队或暂停世界。
- 只有玩家主动点击地点才创建待交互状态；普通移动、追击、跟随或路过不会创建，也不会自动触发。
- 已在地点 40 像素交互半径内时允许直接打开面板，不执行无意义移动。
- 点击普通地图位置、点击部队、点击另一个地点或外部停止时，旧待交互状态会被清除或替换；不会在未来误弹面板。
- 面板打开期间时间为 0。
- 关闭面板时移除 `ui_panel`，但基础倍率保持 0。
- 玩家必须主动选择 1x / 2x 才会继续世界推进。
- 点击另一个地点会替换待交互目标；到达后只打开最终目标的面板。
- 待交互地点 ID 是大地图运行时状态，不进入存档。

Milestone 1 只做基础面板；阶段 6 起村庄面板增加进入小场景入口；阶段 7 起所有地点统一采用“点击设置目标、到达后打开”的规则。

## 3. 后续交互

- 招募士兵。
- 城堡围城与攻防。
- 接取任务。
- NPC 对话。
- 城镇/城堡小场景内容扩展（市民日程、攻城流程）。
- 地点归属变更。

每项功能都必须：

- 通过明确的管理器接口修改数据；
- 在打开面板时正确压入暂停原因；
- 在离开时成对移除；
- 更新本文件与存档结构。

## 4. 进入小场景（已实现）

```text
交互面板选择“进入村庄/进入城镇/进入城堡”
  → WorldMap.enter_settlement(settlement_id)
      ├── 校验地点存在、解析场景路径（空路径按类型回退）
      ├── 记录 current_settlement_id / 进入前基础倍率
      ├── push_pause(small_scene) → pop_pause(ui_panel)
      └── SceneManager.change_scene(scene_path)
  → 对应小场景：WorldTime = 0，SceneTime = 1.0
```

| 地点类型 | 场景 | 控制器 |
|---|---|---|
| 村庄 | `Scenes/Village/village.tscn` | `Scripts/UI/Village/village_scene.gd` |
| 城镇 | `Scenes/Town/town.tscn` | `Scripts/UI/Town/town_scene.gd` |
| 城堡 | `Scenes/Castle/castle.tscn` | `Scripts/UI/Castle/castle_scene.gd` |

- 新游戏由 `WorldInitializer` 按类型写入模板路径；旧存档 `scene_path` 为空时 `enter_settlement()` 按类型回退到村庄/城镇/城堡模板，横板村庄旧路径重定向到普通村庄。
- 返回大地图时恢复进入前基础倍率，并写入一次性地点交互锁，避免玩家站在地点入口时立即重开面板。
- `enter_village()` 保留为兼容包装，仅校验 VILLAGE 后转调 `enter_settlement()`。
- 城镇场景的商人与铁匠读取 `SettlementData.town_merchant` / `town_blacksmith` 的持久化姓名与文化；商人保留原有纯色罩袍外观，新增铁匠使用以稳定 `notable_id` 为键的村民外观。点击商人仍进入现有市场，铁匠只提供无玩法结算的对话。奴隶贩子与市民保持原逻辑。
- 商人/铁匠对话使用公共 `DialoguePanel`：左侧人物贴图，姓名下方显示“城镇名 + 的商人/铁匠”，文本与按钮放入独立分组区域。
- 初始招呼只按玩家家族是否拥有该城镇切换：统治家族使用“大人，我是XXX的商人/铁匠，有何吩咐”，非统治家族或无家族商人使用“你好，要买些什么吗”、铁匠使用“你好，来找我做什么”。判断只比较玩家家族与 `SettlementData.owner_house_id`。

详见 [Village_System.md](Village_System.md) 与 [Scene_System.md](Scene_System.md)。

## 5. 驻军

- `garrison_unit_ids` 与 `PartyManager` 的成员关系类似，但驻军不随部队移动。
- 驻军单位仍使用 `UnitData`，`current_party_id` 为空；单位仍由 `UnitManager` 持有。
- `GarrisonManager` 是城堡/城镇人口与驻军成员列表的唯一写入者，由 `WorldContext` 装配。
- 新世界与旧存档加载后，缺少数据的城堡一次性补 80–120 人口、15–25 名驻军；城镇一次性补 50–100 名巡逻守军；已初始化标记为真时不再重复生成或重新随机。驻军构成为步兵 55–65%、弓手 30–40%、骑兵不超过总人数 5%。
- 只有城堡与城镇拥有驻军；村庄没有驻军，也不参与采邑征召之外的军事管理。小场景只读取这些真实单位，不创建第二套人数，进入/离开场景不增减驻军。
- 管理权限只依据 `owner_house_id == player_house_id`，不使用关系度或名称推断；仅玩家自己的部队可参与调动。
- 双向调动只改变成员关系与 `faction_id`，保留等级、经验、生命、装备和外观；不复制、不删除单位，不能存入部队领袖或俘虏。
- 驻军管理界面左右总览只展示步兵/远程/骑兵三类人数（按 `UnitConfig.unit_class` 统计，为 0 也保留）；每个士兵条目左侧复用 `PartyUnitThumbnail` 的真实角色美术，点击缩略图与勾选框命中同一调动选择。
- 建筑信息面板顶部的驻扎部队改为统一 96×96 正方形 Panel、80×80 等比图标，城堡驻军使用所属家族旗帜；普通悬浮显示名称/类型/人数，按住 ALT 显示步兵/远程/骑兵构成，鼠标离开或地点面板关闭时隐藏。
- 玩家部队的人数上限当前未实现，`GarrisonManager.get_party_member_capacity()` 保留为未来容量系统的接入点。
- 驻军每日工资由城堡/城镇当日税收先支付；税收不足时由家族金库先补差，再由家族有效经济成员平均承担，仍不足的部分写入世界日志。`GarrisonManager` 只提供真实工资查询，不再独立扣款。
- 玩家/NPC 贵族野外部队日薪不在此结算，由 `FamilyEconomyManager.settle_party_wages()` 从各自个人金币账户扣除；封地税收不得用于抵扣野外部队工资。
- 驻军管理界面与双向调动仍只对城堡开放（`can_manage_garrison()` 只接受 CASTLE）；城镇守军用于场景巡逻展示。
- 城堡小场景的驻军外观按城堡**当前真实所有者家族**显示罩袍：`SettlementData.owner_house_id → HouseData.banner_id → FamilyRegistry` 解析家族配置，保留单位自身的主/副罩袍差异；仅通过 `UnitVisual.set_family_tabard_override()` 修改本次表现层，不写入 `UnitData.appearance` / `family_id`，不改变装备、属性、经验或驻军人数。所有者变化后重新进入城堡即跟随新家族；无主城堡保留单位自身外观，不借用其他家族罩袍。城镇/村庄场景不启用该覆盖。
- 城堡攻防阶段再实现战斗与归属变更。

## 6. 地点模拟

当前已实现的时序：

- `FiefRecruitmentManager.tick()`：按人口/繁荣度调整的周期补充采邑储备。
- `AdventurerRecruitmentManager.tick()`：按固定周期向村庄候选人池补充冒险者。
- 驻军工资不再由独立每日入口扣款；`FamilyEconomyManager` 在每个封地的税收日结算中读取真实驻军工资并先税后薪完成。
- 以上都只由 `WorldSimulation` 调用，暂停时不推进。

仍不模拟：

- 人口自然增长/减少。
- 繁荣度自然变化。
- 地点自身的金币扣除（税收已按日结算给家族成员或家族金库，地点数据不保存金币）。
- 驻军自然补充、被围城、归属变更。

后续由 `WorldSimulation` 按较低频率推进时，频率必须低于世界 tick（例如每游戏日一次），不得每 0.1 秒计算。

## 7. 实现状态

| 项 | 状态 |
|---|---|
| `SettlementData` 与序列化 | 已实现 |
| `SettlementManager` | 已实现并接入 `WorldContext` |
| 大地图标记 | 已实现（程序绘制村庄/城堡/城镇） |
| 交互面板 | 已实现（名称/类型/离开；村庄提供进入与购买补给，城镇提供进入与交易市场，城堡提供进入与驻军交易） |
| 触发停止与暂停 | 已实现 |
| 小场景进入/返回 | 已实现（scene_path + small_scene 暂停 + 返回锁，村庄/城镇/城堡通用） |
| 村庄购买补给入口 | 已实现（大地图按钮 + 村长对话，面包/草料） |
| 市场入口 | 已实现（村庄/城镇/城堡均显示；按地点类型判断，名称不参与） |
| 村庄/城镇/城堡市场库存 | 已实现（`MarketManager`，按地点独立存档；城堡驻军库存独立） |
| 城镇/城堡小场景 | 已实现（独立场景与控制器；城镇四角塔楼/两处连续楼梯/四边出口与商人/铁匠/奴隶贩子/市民，城堡围墙/城门/两处连续楼梯/城墙顶部/四边出口与守军展示） |
| 封地归属 `owner_house_id` | 已实现（2026-11-27 起只归属家族；读档校验家族存在） |
| 地点层级 1/2/3 与仅村庄征召 | 已实现（阶段 8） |
| 采邑储备/补充/税收缓存 | 已实现（`FiefRecruitmentManager`） |
| 冒险者候选人 | 已实现（`AdventurerRecruitmentManager`） |
| 城堡人口 | 已实现（新档/旧档一次性初始化 80–120，持久化） |
| 驻军 | 已实现（`GarrisonManager`；城堡 15–25 人、城镇 50–100 人初始化，城堡双向调动，工资并入家族封地税收日结算） |
| 城堡驻军管理入口 | 已实现（仅城堡所属家族；双栏界面） |
| 户数初始化 | 已实现（村庄 100–300、城镇 1000–1500、城堡 200–400；新世界随机一次，旧存档稳定补齐一次） |
| 城镇/城堡繁荣度初始化 | 已实现（城镇 1000–2000、城堡 200–400，每座独立随机一次并持久化；读档不重掷） |
| 每日税收 | 已实现（`TaxCalculator` 按繁荣度 × 0.1 计算；`FamilyEconomyManager` 按家族结算发放） |
| 存粮（城镇/城堡） | 已实现（容量 500、每日产出/采购/消耗/缺粮/盈余结算；村庄没有存粮） |
| 户数与繁荣度日变化 | 已实现（`SettlementEconomyManager`；城镇/城堡按繁荣度相对户数偏差 ±1/2/3/5 并叠加每日自然增长 +1，村庄保留自然增长与低繁荣流失，缺粮损失叠加，盈余转繁荣度） |
| 人口自然变化（旧字段） | 未实现（`population` 仍保留，不参与存粮与户数日结算） |

## 8. 待确认

- 村庄/城镇/城堡是否共用同一交互面板（当前共用）。
- 地点交互检测是否迁移到世界模拟层。
- 进入小场景后返回大地图时的精确时间恢复规则。

## 9. 家族归属与固定屏幕名称（阶段 6 新增）

- `SettlementData.family_id`：地点所属家族，持久化；只决定地图名称旁的家族旗帜，不改变 `faction_id` 或外交。
- 新游戏地点坐标见第 1.1 节当前表；巴里、墨西西、灰石堡垒等全部由 `WorldMapDefinition` 提供，不再在 `Settlement` 文档或脚本中维护旧坐标。
- 地点名称不再由 `SettlementIcon` 在世界空间绘制；改为固定屏幕 UI 层 `SettlementNameTag`：
  - 每帧用 `get_viewport().get_canvas_transform() * settlement.world_position` 更新位置；
  - 字体与标签尺寸不随相机缩放；
  - 名称左侧绘制圆形家族旗帜，旗帜等比缩放；
  - 整个标签 `MOUSE_FILTER_IGNORE`，不参与地点点击、选择或悬浮判定。
- 地点点击判定仍使用 `SettlementData.world_position` 与固定世界像素半径，不依赖名称标签。

## 10. 封地归属、税收与征召入口（阶段 7 新增）

- 现行规则：`owner_house_id` 是封地归属的唯一权威；`family_id` 仅用于视觉家族，`faction_id` 不参与权限判断。没有个人所有者字段，也没有兼容副本。
- 地点面板读取并显示：
  - 名称、类型；
  - 所有者家族显示名（无主时显示“无主”）；
  - 家族显示名；
  - 人口、繁荣度（图 + 数值）；
  - 户数（图 + “X 户”）；
  - 城镇/城堡存粮（图 + “存粮：当前/容量（日变化）”；村庄不显示）；
  - `TaxCalculator` 按繁荣度计算后的每日税收缓存；
  - 采邑储备与补充状态。
- 只要玩家贵族所属家族等于 `owner_house_id` 即可显示“征召采邑”按钮；家族领袖、男爵、骑士与普通成员一致。按钮在储备为 0 或地点非村庄时禁用。
- 村庄头人对话只在玩家家族拥有该村庄且有储备时追加同一征召动作。
- 两个入口都调用 `FiefRecruitmentManager.recruit_group()`，UI 不计算编制、成本或周期。
- 税收公式、人口/繁荣度成本和储备补充参数集中在 `SettlementEconomyConfig`；UI 与 `SettlementData` 不重复实现。
- 读档时每个非空 `owner_house_id` 必须指向存在的家族；旧存档个人所有者由 `WorldContext` 解析为贵族所属家族后清空。
- 详细流程见 [Fief_Recruitment_System.md](Fief_Recruitment_System.md)，候选人见 [Adventurer_Recruitment_System.md](Adventurer_Recruitment_System.md)。

## 11. 村庄/城镇市场入口（阶段 11 新增，阶段 12 扩展）

- 入口按钮：`SettlementMarketButton`，按 `MarketManager.is_market_settlement()` 判断，村庄、城镇与城堡均显示；不通过地点名称判断。
- 按钮文本：村庄为“购买补给”，城镇为“交易市场”，城堡为“和城堡驻军进行交易”。
- 村庄另有村长对话入口“购买补给（面包、草料）”，与大地图按钮共用同一库存与结算入口。
- 点击入口：
  1. 重新读取 `_settlement_latch_id` 对应地点并校验地点类型；
  2. 确认 `MarketManager` 已为该地点初始化库存，缺失时调用 `ensure_markets()`；
  3. 打开独立 `MarketPanel`，隐藏地点面板；
  4. 继续持有同一个 `PAUSE_REASON_UI_PANEL` 暂停原因，世界保持暂停。
- 市场关闭/取消后恢复地点面板，不擅自恢复 1x/2x；只有玩家离开地点时才成对释放 `ui_panel`。
- 市场面板是屏幕覆盖层，在市场入口调用时不切换 Town 场景；城镇小场景内的商人仍是同一 `MarketPanel` 的场景入口。
- 村庄市场出售基础面包/草料与本村特产（猪特产同时出售肉）；城镇与城堡市场按 `scope` 出售面包/草料/马匹。库存按地点独立持久化，读档不会补满已售罄商品，村庄只在每日 00:00 按动态上限补货。
- 市场库存与交易规则见 [Inventory_Economy_System.md](Inventory_Economy_System.md) 第 4.3 节。

## 12. 城镇酒馆入口（阶段 13 新增）

- 地点面板新增按钮 `SettlementTavernButton`：仅 `SettlementType.TOWN` 可见，村庄与城堡隐藏并禁用。
- 点击后打开 `TavernPanel` 并隐藏地点面板，继续持有一个 `PAUSE_REASON_UI_PANEL`；关闭酒馆时恢复地点面板或成对释放暂停原因。
- 酒馆菜单：
  - “出售俘虏”：进入左买家（当前城镇）/右玩家俘虏的双栏界面；
  - “招募雇佣兵”：列出当前酒馆驻留雇佣兵（名称/类型/tier/战斗经验/价格/日薪）并执行原子招募，详见 [Mercenary_System.md](Mercenary_System.md)；
  - “离开酒馆”：返回地点面板。
- 出售界面逐名显示俘虏名称、等级与身份；右侧行操作“卖出”，左侧行操作“撤回”；“重置出售”恢复打开时快照；只有“确认出售”调用 `PrisonerTradeManager.sell_prisoners()` 一次性原子结算。
- 售价只取 `PrisonerPriceConfig`（按兵种 tier：一级 5、二级 20、三级 60；NPC 领主统一 100），UI 不写死价格，也不按装备、伤势或经验等级改价。
- 成功出售后金币进入 `PlayerProfile`，Unit 退出玩家控制并写入 `sold_to_settlement_id`；失败不改任何金币或归属。
- 详细规则见 [Wounded_Prisoner_System.md](Wounded_Prisoner_System.md)。

## 13. 村庄特产、户数与库存（2026-11-28 升级）

- `SettlementData.map_key`：大地图定义的稳定 key，持久化。新游戏由 `WorldInitializer` 写入；旧存档缺失时由 `VillageSpecialtyConfig` 按显示名回退。
- `SettlementData.households`：地点户数，持久化。新世界按类型随机一次：村庄 100–300、城镇 1000–1500、城堡 200–400（含端点，整数）；城镇/城堡的初始繁荣度另按 1000–2000 / 200–400 独立随机一次（含端点）。村庄特产配置中的可选户数仍可覆盖。旧存档缺失户数时按稳定种子补齐一次并写入 `households_initialized`；已有户数视为已初始化，进出场景与读档不重掷，已有繁荣度原样保留。户数变化只重算库存上限与粮食产出，不清空现有库存。
- `SettlementData.village_specialty_item_ids`：村庄特产列表，持久化；由 `Data/Settlements/village_specialties.tres` 按 `map_key` 写入 35 个村庄的特产。旧存档缺失时自动补齐，已有列表视为权威。
- `SettlementData.economic_state`：`NORMAL` / `DESTROYED`；破坏村庄停止每日产出与补货，但保留现有库存。当前没有玩家可触发的破坏入口。
- 价格区间、每百户上限、基础保底、初始库存比例与每日补货比例属于商品静态配置（`MarketGoodsConfig`），不写入 `SettlementData`；`SettlementData` 只提供户数、特产身份与经济状态。
- 村庄库存的完整规则（动态上限、每日 25% 补货、按库存比例定价、猪/肉关联、大地图特产图标）见 [Inventory_Economy_System.md](Inventory_Economy_System.md) 第 4.4 节。
- 城镇不参与村庄库存机制；城堡仍然没有市场。

## 14. 存粮、户数与繁荣度每日模拟（2026-12-04 新增）

**权威入口：** `SettlementEconomyManager`（由 `WorldContext` 装配，`WorldSimulation` 每日驱动）。它只写 `SettlementData` 的存粮/户数/繁荣度字段、税收缓存与明细，不修改所有权、驻军成员或市场库存归属。

**每日顺序（每个地点每天一次，按 `last_food_settled_day` 去重）：**

1. 村民队伍已完成的当日行动与到达交付（`VillageCaravanManager` 先于本结算执行，粮食已即时入库）；
2. 农户产出：`户数 × food_per_household_per_day`（默认 0.15）；
3. 城镇市场短缺采购：仅城镇，存粮低于 `food_shortage_threshold`（默认 100）时每天买入 `food_purchase_per_day`（默认 125，约 4 天补满 500）；城堡永不采购；
4. 驻军消耗：`驻军人数 × food_per_garrison_per_day`（默认 1，城堡与城镇同规则）；
5. 繁荣度消耗：`繁荣度 × food_per_prosperity_per_day`（默认 0.1）；
6. 缺粮：净存粮小于 0 时钳制到 0，户数损失 `max(1, round(户数 × 1%))`，并累计 `food_shortage_days`；补足后计数清零；
7. 盈余转繁荣度：存粮超过容量时，`繁荣度 += (库存 − 容量) / 50`（一位小数），存粮本身不保留超出部分；
8. 户数变化：
   - 城镇/城堡：先按繁荣度相对**当前户数**的偏差每日增减。偏差比率 `|繁荣度 − 户数| / 户数 × 100%`，区间为 `(0,20%]` → ±1、`(20%,50%]` → ±2、`(50%,100%]` → ±3、`>100%` → ±5；繁荣度高时增长，低时流失，相等时不变。边界用交叉相乘比较，避免浮点误差；繁荣度为 0 视为低于户数 100%，户数为 0 时不做除法（有繁荣度按 +5，否则不变），户数最低钳制为 0。同日再叠加自然增长 `household_natural_growth`（默认 +1），作为独立明细来源 `natural_growth` 记录。
   - 村庄：保持原有规则——和平且非高繁荣地点自然 +1/天；低于全局平均繁荣度一半的地点额外流失 `max(1, round(户数 × 0.5%))`；高繁荣（> 平均 × 1.5）停止自然增长；围城停止自然增长；
   - 缺粮损失仍作为独立来源叠加，不改变上述规则；
9. 应用、写入 `food_report` / `household_report` / `prosperity_report` 与当日变化量；`pending_household_changes` / `pending_prosperity_changes` 已并入当日后清空，然后 `EventBus.settlement_economy_settled` 通知 UI。

**范围与默认值：**

- 只有城镇/城堡有存粮；`food_stock_capacity` 默认 500，村庄存粮强制为 0。
- 旧存档缺少存粮字段时，城镇/城堡按满容量迁移，村庄为 0；`last_food_settled_day` 缺失时以读档当天为起点，不补算历史日期。
- 户数、繁荣度、存粮明细随 `SettlementData.to_dict()` 持久化；读档后同一天不会重复结算。
- 采邑征召等外部户数/繁荣度变化通过 `record_household_change()` / `record_prosperity_change()` 追加，结算时与自然变化合并，UI 明细不自行拼凑。

### 14.1 村民队伍重建与户数扣除（2026-12-04）

- 村庄额外持久化 `villager_caravan_eliminated` 与 `villager_caravan_rebuild_at`（绝对世界秒）；只由 `VillageCaravanManager` 排期/清理，随 `SettlementData.to_dict()` 保存。
- 原村民队伍永久消失后随机等待 24–48 游戏小时；到期且该村仍无村民队伍时，先调用 `SettlementEconomyManager.consume_households()` 扣除 4 户（写入 `pending_household_changes`，来源“村民队伍重建”），再重建一支 5–10 人村民队伍。
- 每村最多一支：已有队伍时只清理残留排期，不重复生成；生成失败时不扣户数并保留排期重试。读档保留 `rebuild_at`，不重新随机、不重复扣户。

**UI：**

- 地点面板显示 `存粮：20/500（+20）`，图标来自 `MapUiKit.ICON_FOOD_PATH`。悬浮按“当前存粮/容量 → 分割线 → 来源明细 → 分割线 → `变化 +N`”展示：首项按地点类型显示 `城镇内部产出 +N` / `城堡内部产出 +N`（`household_production`），再为**每个附属村庄单独一行** `XXX的产出 +N`（没有实际供粮时显示真实值 `+0`，不省略、不合并；按稳定地点 ID 与显示名匹配 `caravan_detail`），然后单独列出 `市场采购 +N`。实际入库但当前不属于该地点的来源（旧存档按名称记录、附属关系变化等）也逐条显示，不并入其他行；不再出现“其他存粮来源”。最后列出驻军消耗、繁荣度消耗、缺粮损失户数、`盈余转化繁荣度`（展示被转化掉的存粮数量，负数），末行为当日净变化。
- 户数显示 `120 户（+1）`，繁荣度显示 `120（+2.5）`（与户数同一数量级）。户数/繁荣度悬浮同样按“当前值 → 分割线 → 来源明细 → 分割线 → `变化 +N`”展示：户数来源显示自然增长、高繁荣度/低繁荣度（零影响固定显示 `低繁荣度 -0`）与采邑征召等外部来源；繁荣度来源显示 `多余的存粮` 与采邑征召等外部来源。外部来源按各自名称逐项展示，不合并成笼统来源。
- 地点面板：城镇不再显示“预计每日税收”，城镇/村庄/城堡均不再单独显示“采邑储备”行（村庄储备数据与征召功能保留，城堡不再显示“不适用”）；村庄征召按钮文本为 `征召采邑（剩余X组储备）`，按当前真实储备动态刷新。
- 详情只读，刷新由 `EventBus.settlement_economy_settled` 驱动，不改变时间倍率或暂停状态。
