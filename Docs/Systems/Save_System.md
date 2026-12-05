# 存档系统

**核心脚本：** `Scripts/Autoload/save_manager.gd`、`Scripts/Core/Save/save_data.gd`
**状态：** 保存/读取闭环、成员关系校验、士兵五级战斗经验/等级折算/HP 成长、装备/骑乘/工资恢复、伤兵与俘虏归属、玩家档案与小数金币、地点场景路径、AI/跟随字段兼容、领主/封地/采邑/冒险者、贵族/家族/王国、村庄/城镇市场库存、马匹与猪实例、NPC 背包与金币、补给结算日与治疗结算小时、NPC 领主赎回/关押期赎买记录、雇佣兵池/雇佣兵身份/外观快照、玩家被俘与逃脱保护期、村庄特产/户数/经济状态/每日补货日期、王国外交双边指数/议和/贡金与家族税收结算日、玩家与 AI 贵族个人声望持久化、城堡人口/驻军初始化标记、村庄头人人物与独立个人关系、士兵履历战斗统计、全地点户数初始化标记、家族金库记录与家族税收结算日、地点存粮/户数与繁荣度日变化明细、村民队伍阶段与目的地、领主战死后待生成逃兵记录与村民队伍重建排期、百科人物发现进度已实现；Schema v20

---

## 1. 目标

- 只保存持久化数据，不保存场景节点。
- 使用唯一 ID 关联实体。
- 存档具备版本号，支持未来迁移。
- 使用 JSON，保持可读、可调试。
- 写入失败不能破坏已有有效存档。

## 2. 存档位置与格式

```text
user://saves/<slot>.json
```

Windows 下实际路径为 Godot 的 `user://` 目录，不在项目资源目录内。

## 3. 当前 Schema 结构（v20）

```json
{
  "schema_version": 20,
  "project_version": "0.2.0",
  "saved_at": "2026-11-22T22:30:00",
  "world": {
    "world_id": "WORLD_000001",
    "created_at": "2026-11-20T22:00:00",
    "size": [5000.0, 3000.0]
  },
  "time": {
    "world_elapsed_seconds": 1234.5,
    "world_base_speed": 1.0,
    "supply_last_settled_day": 8,
    "healing_last_settled_hour": 80
  },
  "id_counters": {
    "WORLD": 1, "UNIT": 5, "PARTY": 4, "SETTLEMENT": 5,
    "LORD": 3, "CANDIDATE": 2, "RANSOM": 1, "MERCENARY": 10, "ELDER": 24
  },
  "player": {
    "party_id": "PARTY_000001",
    "player_house_id": "HOUSE_EKTOR",
    "player_lord_id": "LORD_000001",
    "player_unit_id": "UNIT_000005",
    "identity_id": "IDENTITY_EKTOR_SECOND_SON",
    "identity_category_id": "NOBLE",
    "culture_id": "CULTURE_DORAMAN",
    "identity_name": "埃克托家族的次子",
    "player_name": "阿尔斯兰",
    "gold": 120.5,
    "prestige": 100,
    "inventory": ["weapon_sword_01", "bread", "pig"],
    "inventory_counts": { "weapon_sword_01": 1, "bread": 14 },
    "mount_instances": [
      { "instance_id": "MOUNT_000001", "equipment_id": "mount_horse_01",
        "coat_style_id": "brown", "saddle_style_id": "saddle_03", "display_name": "" }
    ],
    "item_instances": [
      { "instance_id": "item_123456", "item_id": "pig" }
    ]
  },
  "world_state": {},
  "scene_state": {},
  "world_log": { "entries": [] },
  "units": { "UNIT_000001": { } },
  "parties": { "PARTY_000001": { } },
  "lords": { "LORD_000001": { } },
  "nobles": { "LORD_000001": { } },
  "houses": { "HOUSE_EKTOR": {
    "treasury_gold": 0.0, "treasury_records": [], "last_tax_settled_day": -1
  } },
  "kingdoms": { "KINGDOM_BURKNANIA": { "treasury_gold": 0.0 } },
  "diplomacy": {
    "last_settled_day": 8,
    "tax_last_settled_day": 8,
    "relations": {
      "KINGDOM_BURKNANIA|KINGDOM_FRANI": {
        "kingdom_a_id": "KINGDOM_BURKNANIA",
        "kingdom_b_id": "KINGDOM_FRANI",
        "relation_state": 0,
        "a_peace_index": 37, "b_peace_index": 64,
        "a_war_index": 0.0, "b_war_index": 0.0,
        "tribute_payer_kingdom_id": "", "tribute_receiver_kingdom_id": "",
        "tribute_daily_amount": 0, "tribute_remaining_days": 0,
        "tribute_last_paid_day": -1
      }
    }
  },
  "settlements": { "SETTLEMENT_000001": { } },
  "markets": {
    "SETTLEMENT_000006": {
      "settlement_id": "SETTLEMENT_000006",
      "stock": { "bread": 150, "fodder": 75 },
      "mount_instances": [],
      "item_instances": [],
      "initialized_items": ["bread", "fodder"],
      "daily_production_day": 8
    }
  },
  "ransoms": {
    "RANSOM_000001": {
      "source": "SOLD",
      "noble_id": "LORD_000002", "noble_unit_id": "UNIT_000010",
      "house_id": "HOUSE_000001", "sold_settlement_id": "SETTLEMENT_000002",
      "sold_world_seconds": 0.0, "captured_world_seconds": -1.0,
      "due_world_seconds": 43200.0, "ransom_gold": 260, "status": 1
    }
  },
  "mercenaries": {
    "initialized": true,
    "growth_elapsed": 12.0,
    "flow_elapsed": 0.0,
    "npc_recruit_elapsed": 6.0,
    "records": [
      {
        "mercenary_id": "MERCENARY_000001",
        "config_id": "mercenary_sergeant",
        "display_name": "雇佣军士",
        "tier": 2, "level": 3, "exp": 20,
        "mounted": false, "state": 1,
        "settlement_id": "SETTLEMENT_000006",
        "destination_settlement_id": "",
        "travel_remaining": 0.0,
        "spawned_at": 0.0
      }
    ]
  },
  "captivity": {
    "is_player_captive": true,
    "captor_party_id": "PARTY_000004",
    "prisoner_healing_last_hour": 80,
    "escape_check_last_hour": 81,
    "escape_protection_until": 0.0
  },
  "factions": {
    "player_hostile_house_ids": ["HOUSE_BARI"],
    "player_hostile_kingdom_ids": ["KINGDOM_BURKNANIA"]
  },
  "deserters": {
    "pending": [],
    "processed": []
  },
  "quests": {}
}
```

| 字段 | 说明 |
|---|---|
| `schema_version` | 存档结构版本；小于等于 0 或高于当前版本直接拒绝 |
| `project_version` | 游戏版本，用于问题定位 |
| `saved_at` | 保存时间（真实时间，可排序） |
| `world` | 世界 ID、创建时间、世界尺寸 |
| `time` | 世界累计时间、基础倍率、`supply_last_settled_day`（上次补给结算日）与 `healing_last_settled_hour`（上次伤兵治疗结算小时）；基础倍率保留格式兼容但读档初始统一暂停；缺失时分别取存档时刻所在日/小时，避免读档立即重复结算 |
| `id_counters` | 各 ID 前缀的当前计数 |
| `player` | 玩家部队 ID、玩家家族/领主 ID、玩家角色单位 ID、身份/文化 ID 与身份显示名、玩家姓名、个人声望、金币与物品栏；`player_name` 为最终预览页输入的 1–16 字符姓名，旧存档缺失时从玩家角色单位/贵族显示名回退，列表回退“未知人物”；`gold` 为浮点数（两位小数）；`prestige` 为 v13 新增的非负整数个人声望，缺失时由声望配置补齐一次；`inventory` 为物品 ID 列表，`inventory_counts` 为可堆叠数量，`mount_instances` 为马匹实例数组，`item_instances` 为猪等非堆叠物品实例数组；旧存档缺失 `inventory_counts` 时每个条目按 1 件处理，缺失身份字段时保持为空 |
| `world_state` | 世界级标记（预留） |
| `scene_state` | 局部状态（初期不使用） |
| `world_log` | 最近 20 条世界日志；缺失时为空历史，超过 20 条时读档立即裁剪 |
| `discovered_characters` | 百科已发现人物稳定 ID 数组；v20 新增。缺失或旧存档为空数组，全部 NPC 按未发现处理；玩家本人不写入数组，由 `CharacterDiscoveryManager` 直接视为已发现 |
| `markets` | 村庄/城镇市场 `{ settlement_id: { settlement_id, stock, mount_instances, item_instances, initialized_items, daily_production_day } }`；缺失时按商品配置初始化，已有库存/实例不重置 |
| `ransoms` | NPC 领主赎买/赎回记录 `{ ransom_id: { source, noble_id, noble_unit_id, house_id, sold_settlement_id, sold_world_seconds, captured_world_seconds, due_world_seconds, ransom_gold, status, ... } }`；v8 新增，已结算/已失效/已拒绝记录不生成事件；`source` 缺失时按 `SOLD` 兼容 |
| `mercenaries` | 全局雇佣兵池 `{ initialized, growth_elapsed, flow_elapsed, npc_recruit_elapsed, records }`；v9 新增。`records` 每项含 `mercenary_id`、`config_id`、`tier`、`level`、`exp`、`mounted`、`state`、`settlement_id`、`destination_settlement_id`、`travel_remaining`、`spawned_at`、`appearance`；已招募雇佣兵只存在于 `units`，不回到池中 |
| `captivity` | 玩家被俘与逃脱状态 `{ is_player_captive, captor_party_id, prisoner_healing_last_hour, escape_check_last_hour, escape_protection_until }`；v10 新增。俘虏归属本身仍以 `UnitData.prisoner_owner_party_id` 为权威，读档后由 `CaptivityManager.validate_after_load()` 校正 |
| `lords` | 领主表 `{ lord_id: LordData }`；Schema v4 新增，v5 继续保留为兼容副本 |
| `nobles` | 贵族表 `{ noble_id: NobleData }`；Schema v5 新增；v13 起每名贵族含独立 `prestige`，旧档缺失时按配置补齐一次；2026-12-05 起含可选 `culture_id`，旧档按玩家身份或所属家族补齐 |
| `houses` | 家族表 `{ house_id: HouseData }`；Schema v5 新增，含 `banner_id` 映射；v17 起每个家族含 `treasury_gold`、`treasury_records`、`last_tax_settled_day`，旧档缺失时分别为 0、空数组、-1 |
| `kingdoms` | 王国表 `{ kingdom_id: KingdomData }`；Schema v5 新增；v12 起含兜底财政 `treasury_gold` |
| `diplomacy` | 王国外交容器 `{ last_settled_day, tax_last_settled_day, party_wage_last_settled_day, relations }`；v12 新增。`relations` 以 `make_key(a,b)` 为键，每对王国一条记录，双向和平/战争指数、议和请求与贡金协议字段彼此独立；`party_wage_last_settled_day` 为野外部队日薪结算日，旧存档缺失时沿用税收结算日，避免追溯扣款 |
| `factions` | 玩家个人宣战记录 `{ player_hostile_house_ids, player_hostile_kingdom_ids }`；2026-11-27 起使用，旧存档缺失时为空表，不升级 Schema |
| `deserters` | 领主战死后待生成逃兵记录 `{ pending: [...], processed: [record_id] }`；v19 新增。`pending` 每项含 `record_id`、`battle_id`、`source_party_id`、`source_noble_id`、`unit_ids`、`spawn_position`、`spawn_at`、`movement_speed`、`sight_range`、`gold`；缺失时为空，不补造战死历史 |
| `settlements` | 地点表；v14 起城堡含 `population_initialized` / `garrison_initialized` 与 `garrison_unit_ids`，缺标记时按人口是否大于 0、驻军列表是否非空推断；v17 起全地点含 `households_initialized`，缺标记时按是否有户数推断；v18 起含 `food_stock` / `food_stock_capacity` / `food_stock_daily_change` / `food_report` / `last_food_settled_day` / `food_shortage_days` / `food_procurement_active` / `household_daily_change` / `household_report` / `prosperity_daily_change` / `prosperity_report`，旧档缺存粮时城镇/城堡按满容量迁移、村庄为 0；v19 起村庄含 `villager_caravan_eliminated` / `villager_caravan_rebuild_at`，缺失时为 false / 0；2026-12-05 起全地点含可选 `culture_id`，城镇含可选 `town_merchant` / `town_blacksmith` |
| 各实体表 | `{ 实体 ID: 实体数据 }` |

`units` 与 `parties` 以实体 ID 为键；`PartyData.member_unit_ids` 保存成员 ID 列表，`PartyData.prisoner_unit_ids` 保存本部队关押的俘虏 ID 列表（v7）。
士兵数据层已接入，`units` 可以为空（没有士兵的部队仍然是合法状态），也可以包含任意数量的独立士兵。

士兵持久化字段（v9 只新增 `is_mercenary`；其余沿用既有字段）：

| 字段 | 说明 |
|---|---|
| `unit_id` / `config_id` / `display_name` | 身份与实例名称 |
| `is_player_character` | 玩家角色身份；旧存档缺失时默认 false |
| `level` / `exp` | 战斗经验等级（1–5）与累计经验；v8 起等级可由经验推导，读档会归一化 |
| `noble_id` | NPC 领主身份（稳定贵族 ID）；玩家单位与普通士兵为空，旧存档由部队 `leader_noble_id` 回填 |
| `is_mercenary` | 雇佣兵身份；v9 新增，旧存档缺失时按 `recruit_source == "tavern_mercenary"` 回填 |
| `wage` | 每日工资；旧存档缺失时用 -1 哨兵，读档重算按当前兵种等级配置补全 |
| `equipment` | 槽位字符串 → 装备 ID；`MOUNT` 存在即骑乘 |
| `is_mounted` | 骑乘状态缓存；读档时由 `equipment` 的 `MOUNT` 槽重新派生，旧存档缺失或没有 MOUNT 时按步兵处理 |
| `current_hp` | 当前生命；读档保留 |
| `status` | `ACTIVE` / `WOUNDED` / `DEAD`；缺失或越界时按 HP 推断，不默认为死亡 |
| `prisoner_owner_party_id` | 俘虏归属部队 ID；缺失时为空 |
| `sold_to_settlement_id` | 已出售地点 ID；缺失时为空 |
| `max_hp` / `attack` / `attack_interval` / `move_speed` / `attack_range` | 最终属性缓存；读档后按配置重算覆盖 |
| `faction_id` / `current_party_id` | 阵营与归属 |
| 招募来源字段 | `joined_at_game_time` / `recruit_source` / `recruit_settlement_id` / `origin_faction_id` |
| `battles_participated` / `kills` | 履历累计战斗统计；v16 新增，旧存档缺失时默认 0 |

`UnitConfig` / `EquipmentConfig` / `ItemConfig` 是静态模板，不进入存档；读档时由 `WorldContext.register_static_configs()` 从 `Data/Units`、`Data/Equipment`、`Data/Items` 重新注册。

`SettlementData` 新增 `scene_path` 字段（村庄小场景路径），旧存档缺失时为空；大地图对村庄回退到默认模板。该字段为增量字段，不升级 Schema。

## 4. 序列化规则

- 实体类提供 `to_dict()` / 静态 `from_dict()`。
- `Vector2` → `[x, y]`；`Color` → HTML 字符串；枚举 → `int`。
- 缺失字段使用安全默认值。
- `PartyData` 自 2026-11-21 起包含 `ai_type` / `ai_route_index` / `ai_route_settlement_ids` / `sight_range`；旧存档缺失时使用安全默认值，不升级 Schema。
- v18 起 `PartyData` 含村民队伍字段 `village_id` / `caravan_phase` / `caravan_last_depart_day` / `caravan_target_settlement_id` / `caravan_loaded` / `caravan_arrive_seconds` / `caravan_trade_seconds` / `caravan_depart_seconds` / `caravan_traded_day`；旧存档为空/默认值，读档后由 `VillageCaravanManager.ensure_caravans()` 为每个缺少村民队伍的村庄补建一支，已存在的队伍保留 ID、位置、阶段、剩余停留时间与载货。
- 阶段 4 仅扩展枚举值（`BANDIT` / `GUARD`、`FOLLOW_PARTY`），没有新增持久化字段；`current_order` 与 `current_target_id` 继续保存跟随指令。
- `PartyData.attack_intent`、待处理遭遇、遭遇/交互 ID、战斗拒绝记录与暂停原因都是运行时状态，不进入存档；读档后 AI 会在下一次决策重新建立攻击意图。
- `FactionManager` 的关系表是静态规则，不进入存档；新游戏与读档都会重建默认关系。
- `PlayerProfile`（金币 / 物品列表 / 可堆叠数量 / 马匹实例）存放在 `player` 字典中；`WorldContext` 在保存/读档时同步。
- 玩家与 NPC 背包使用同一结构：`inventory_counts` 只含可堆叠物品，`mount_instances` 逐匹保存马匹；旧存档只有 `inventory` 时每个条目按 1 件恢复，马匹数量确定性迁移为实例（D146）。
- 马匹装备保存在 `UnitData.equipment["MOUNT"]` 与 `UnitData.mount_instance`。读档重算时 `is_mounted` 由 MOUNT 装备重新派生，不信任旧存档中单独的 `is_mounted` 标记；只有装备 ID 而无实例的旧单位按 `unit_id + equipment_id` 确定性补建实例；没有 MOUNT 的旧单位按步兵恢复。
- NPC 部队的 `PartyData.gold` 与 `inventory_counts` / `mount_instances` 随部队一起保存，供补给采购使用。
- `supply_last_settled_day` 保存在 `time` 下；旧存档缺失时以 `world_elapsed_seconds` 所在游戏日为起点，避免读档立即扣粮。
- `healing_last_settled_hour` 保存在 `time` 下；旧存档缺失时以 `world_elapsed_seconds` 所在游戏小时为起点，避免读档补算或重复治疗。
- 伤兵 `status = WOUNDED` 与 HP=0 一起恢复；俘虏的 `prisoner_owner_party_id` 与部队 `prisoner_unit_ids` 双向保存。读档后 `sanitize_prisoner_ownership()` 以成员身份优先、去重并清理悬空归属，反复读档不增殖。
- 战斗中的 `BattleSession`、`BattleResultData`、控制权、当前 SceneTime 与战后临时状态不进入存档。
- 战斗经验/奖励在结算时写入 `UnitData.exp` / `PlayerProfile`，随之后的存档保存；不会保存“待领取奖励”。
- 士兵经验只保存 `exp`，`level` 同时保存但读档时由 `UnitManager.normalize_combat_progression()` 按 `CombatExperience` 阈值校正；HP 加成不写入成长字段，读档重算时由等级推导一次，不会重复叠加。
- `UnitData.noble_id` 保存为稳定贵族 ID；旧存档缺失时由所属部队的 `leader_noble_id` 回填，不依赖单位名称或节点名。
- `ransoms` 由 `LordRansomManager.to_dict()` 写入；出售赎回与关押期赎买共用该表，
  以 `source` 区分，等待到期时间使用世界累计秒数；
  出售的已完成/已失效记录保留为历史，关押期记录在关押结束后移除，均不再生成事件。
- 新增字段均使用安全默认值，未升级 Schema。
- 不保存场景节点、节点路径、资源实例引用。
- 存档聚合由 `WorldContext.to_save_data()` 完成。
- 存档恢复由 `WorldContext.load_from_save_data()` 完成。

## 5. 保存流程

```text
UI 点击保存
  → GameManager.save_game(slot)
      ├── 校验 WorldContext 有效
      └── WorldContext.to_save_data()
            ├── 世界 ID / 尺寸 / 创建时间
            ├── TimeManager 世界时间与基础倍率
            ├── IdGenerator 计数
            ├── 玩家部队 ID
            ├── UnitManager / PartyManager / SettlementManager
            └── 其他实体表
  → SaveManager.save_game(slot, save_data)
      ├── 写入 <slot>.json.tmp
      ├── 读取并校验临时 JSON 与版本
      ├── 旧存档重命名为 <slot>.json.bak
      ├── 临时文件替换为正式文件
      └── 删除备份
```

失败时返回明确错误码，UI 显示失败提示；旧存档在替换成功前不会被覆盖。

## 6. 读取流程

```text
Continue / Load Game
  → SaveManager.load_game(slot)
      ├── 读取 JSON
      ├── 校验 schema_version
      └── SaveData.from_dict()
  → GameManager.load_game()
      ├── 销毁旧 WorldContext
      ├── TimeManager.start_session()
      ├── 创建新 WorldContext
      ├── WorldContext.load_from_save_data()
      │     ├── 恢复 IdGenerator 计数
      │     ├── 恢复 Unit / Party / Settlement
      │     ├── 校验士兵-部队双向归属（失败则返回 false）
      │     ├── 恢复世界 ID / 尺寸 / 玩家部队
      │     └── 重建地图边界
      ├── TimeManager.restore_world_time(累计时间, 0)
      └── 进入 WorldMap（统一暂停，不继承存档倍率）
```

Continue 与 Load Game 调用同一个 `GameManager.load_game(slot)`，没有第二套恢复逻辑。

跨进程验证由 `milestone1_restart_test.tscn` 完成：一次进程保存并退出，另一次进程读取并校验位置、时间、倍率、实体数量与 ID。

### 6.1 士兵属性恢复规则

读档以当前静态配置为准，不把存档中的最终属性缓存当成唯一权威：

```text
1. UnitManager.load_from_dict() 恢复身份、等级、经验、装备、current_hp
2. UnitManager.normalize_combat_progression() 校正五级经验等级
3. WorldContext 调用 recalculate_all_stats()
4. 按 UnitConfig + CombatExperience（等级 HP 加成）+ EquipmentConfig 重算最终属性
5. current_hp 只做上限 clamp，不自动回满
```

- 旧存档缺少 `display_name` / `level` / `exp` / `equipment` 时使用安全默认值；名称缺失时回填兵种模板名称。
- 骑乘状态不单独信任 `is_mounted`：读档重算后由 `equipment["MOUNT"]` 派生；缺少 MOUNT 时恢复为步兵，但等级/经验/身份/HP 不变。
- 装备 ID 无效或槽位不匹配时：`push_error` 报告、从装备字典中清理，不参与属性计算；读档继续。
- 兵种配置未注册时：报告错误，保留存档中的属性缓存作为降级结果，不阻止读档。
- 等级超过 `max_level` 时按 `max_level` 计算成长。
- 五级战斗经验只影响 HP；`UnitConfig` 的每级攻击/HP 成长字段保持 0，避免与 `CombatExperience` 重复叠加。
- 旧存档等级高于 5 时按 `legacy_level_to_combat_level()` 折算，并在迁移时保留溢出经验。

本次未新增持久化字段，因此没有升级 Schema。

## 7. Continue 与存档列表

- `SaveManager.get_save_info(slot)`：读取存档头（时间、版本、世界 ID、是否有效），不反序列化全部实体。
- `SaveManager.list_save_infos()`：按 `saved_at` 倒序返回可解析的存档头。
- `SaveManager.get_latest_save_slot()`：返回最新有效存档，供 Continue 使用。
- 存档列表条目显示存档名、玩家姓名、游戏天数与真实保存时间；`play_days = total_days + 1`，旧存档缺失姓名时显示“未知人物”。
- 只有 `valid == true` 的存档会出现在列表中。
- 损坏 JSON 不会进入有效存档列表。

## 8. 存档限制

- 玩家参与的战斗期间禁止保存：`GameManager.save_game()` 在 `world_context.battle_manager.has_player_involved_battle()` 为真时返回 `ERR_BUSY`，避免静默丢失玩家战斗进度。纯 NPC 离屏战斗是临时会话且本就不进入存档，不阻止保存；否则世界中随时可能存在的 AI 交战会让保存持续失败。
- `BattleSession` / `BattleUnitState` / `BattleParticipant` 不进入存档；战斗期间不序列化实时 HP、位置、战斗侧与索敌目标。
- 离屏战斗是临时世界状态，读档后不会恢复；读档统一回到大地图。
- 暂停原因不存档；读档后由新的进入状态建立。
- 世界日志历史自 Schema v3 起进入存档，只保存最近 20 条；读档超过 20 条时立即裁剪；UI 滚动位置不保存。
- 村庄/城镇市场库存、马匹实例与猪实例保存在 `markets`；旧存档缺失时由 `MarketManager.ensure_markets()` 初始化一次，已有库存与 `initialized_items` 不重置。村庄只在每日 00:00 补货，读档本身不会重置库存或补发产出。
- 补给结算日 `supply_last_settled_day` 随 `time` 保存；读档后从该日继续，不会重复结算同一天。
- 读档统一回到大地图，不恢复小场景或战斗；时间统一以暂停状态进入，存档中的 `world_base_speed` 仅保留格式兼容，不决定读档初始倍率。
- 当前不支持 Schema v1 的完整恢复（旧存档缺少 `world_id`，会被判定为无效）。

## 9. 版本与迁移

- `schema_version` 每次结构不兼容变更时加 1。
- 当前版本 15；`SaveData.from_dict()` 接受 1..15。
- v3 → v4 新增 `lords` 与 `player.player_lord_id` / `player.player_unit_id`；旧存档缺失时由 `WorldContext` 补玩家领主身份，不伪造封地归属。
- v4 → v5 新增 `nobles` / `houses` / `kingdoms` 与地点 `owner_house_id` / `owner_noble_id`；旧存档缺失时由 `lords`、`family_id` 与 `banner_id` 补建最小政治视图，并通过固定 ID 去重。
- v5 → v6 新增马匹实例、NPC 背包与金币、市场马匹实例/`initialized_items`、`supply_last_settled_day`；读取 v5 及更早存档时执行一次补给初始化（只补完全没有任何补给记录的部队）与确定性马匹迁移。
- v6 → v7 新增伤兵状态、俘虏归属与列表、`healing_last_settled_hour`、村庄候选人字段；读取 v6 及更早存档时补安全默认值并执行一次俘虏归属清洗。
- v7 → v8 新增五级战斗经验（旧 1–10 级折算）、`UnitData.noble_id` 与 `ransoms`；读取 v7 及更早存档时执行一次等级折算、回填领主身份并补空赎回表。
- v8 → v9 新增 `mercenaries` 全局池与 `UnitData.is_mercenary`；读取 v8 及更早存档时 `mercenaries` 为空，由 `WorldContext` 执行一次初始雇佣兵生成（之后 `initialized = true`，不会重复补发）；`is_mercenary` 按 `recruit_source` 回填。
- v9 → v10 新增 `captivity` 与雇佣兵 `appearance`（见第 24 节）；旧存档缺失时使用安全默认值。
- v10 → v11 新增小数金币、`item_instances`（背包与市场）、地点 `map_key` / `economic_state` 与市场 `daily_production_day`（见第 25 节）；旧存档读取时补安全默认值，不重建世界、不重置已有库存。
- v11 → v12 新增根级 `diplomacy`（双边外交、议和请求、贡金协议、结算日）与 `houses[].treasury_gold` / `kingdoms[].treasury_gold`（见第 26 节）；旧存档缺失时以存档时刻作为每日结算起点，已有战争/和平由 `KingdomManager` 继承，不伪造指数或贡金。
- v12 → v13 新增玩家 `player.prestige` 与 `nobles[].prestige`（见第 27 节）；旧存档缺失时实体解析保留 `-1` 哨兵，由 `WorldContext` 按 `Data/Prestige/prestige_config.tres` 补齐一次，之后按存档值恢复，不会重复发放或重置已有声望。
- v13 → v14 新增城堡 `population_initialized` / `garrison_initialized`（见第 28 节）；旧存档缺失标记时按 `population > 0` 与 `garrison_unit_ids` 是否非空推断，随后由 `GarrisonManager` 为新档/旧档一次性补齐人口与驻军，已初始化后不会重复生成。
- v14 → v15 新增村庄 `village_elder` 人物数据与 `ELDER` ID 计数（见第 29 节）；旧存档缺失时保持 `null`，由 `WorldContext` 读档后按村庄一次性补齐，已有贵族/家族关系与地点归属不受影响。
- v15 → v16 新增士兵履历累计统计 `units[unit_id].battles_participated` 与 `units[unit_id].kills`（见第 30 节）；旧存档缺失时默认为 0，不推断或伪造参战/击杀历史。
- v16 → v17 新增地点 `households_initialized`、家族 `treasury_records` 与 `last_tax_settled_day`（见第 31 节）；旧存档缺失时按是否有户数推断初始化标记，金库记录为空数组、结算日为 -1，不补发历史税收或历史记录。
- v17 → v18 新增地点存粮/户数与繁荣度日变化明细、`last_food_settled_day`、`food_shortage_days` / `food_procurement_active`，以及村民队伍 `village_id` / `caravan_phase` / `caravan_last_depart_day` / `caravan_target_settlement_id` / `caravan_loaded` / `caravan_arrive_seconds` / `caravan_trade_seconds` / `caravan_depart_seconds` / `caravan_traded_day`。旧存档缺存粮时城镇/城堡按满容量迁移、村庄为 0；`last_food_settled_day` 缺失时以读档当天为起点；村民队伍由读档流程按村庄补建，不伪造历史运货记录；已有户数、繁荣度、市场库存与所有权保持不变。
- 身份字段 `identity_id` / `identity_category_id` / `culture_id` / `identity_name` 与 `player_house_id` 为兼容性可选追加字段，不提升 Schema；旧存档缺失时为空，平民读档不会被补成贵族。
- 2026-12-05：`houses` / `kingdoms` / `nobles` / `settlements` / `village_elder` 增加可选 `culture_id`，城镇增加 `town_merchant` / `town_blacksmith`（含稳定 `NOTABLE` ID 计数）。均为可选追加，不提升 Schema；旧档缺失时由 `SettlementManager.ensure_cultures()`、`ensure_village_elders()`、`ensure_town_notables()` 与 `WorldContext._backfill_political_cultures()` 一次性补齐，已有姓名、文化与关系原样保留。
- 2026-11-27：领地所有权改为只认 `owner_house_id`，`SettlementData` 不再写出 `owner_noble_id` / `owner_lord_id`。旧存档读取时把个人所有者解析为贵族所属家族并清空原字段；若仍为空则回退视觉家族 `family_id` → `banner_id` 映射。当时结构仍兼容 v10、不提升 Schema；该字段现随 v11 一起保留。
- 读取旧版本时执行迁移；`SaveData.from_dict()` 已保留 v1 → v2 入口，但完整字段迁移尚未完成。
- 读取高于当前版本的存档直接拒绝。
- 迁移逻辑集中在 `SaveData.from_dict()`，禁止散落。

## 10. 数据校验

当前已校验：

- `WorldContext.is_valid_world()`：世界 ID、玩家部队、地点数量。
- 存档版本范围。
- 临时文件 JSON 可解析且版本一致。
- 损坏存档不进入有效列表。
- 士兵-部队成员关系（`PartyManager.validate_membership_consistency()`）：
  - 成员 ID 都能找到 `UnitData`；
  - 非空 `current_party_id` 都能找到 `PartyData`；
  - 一个士兵最多属于一支部队；
  - `current_party_id` 与成员列表双向一致；
  - 同一部队成员列表内无重复项。
- 士兵装备引用：读档重算时检查装备 ID 存在且槽位匹配；无效引用报告并清理（不降级为错误属性）。
- 领主数据（`LordManager.validate()`）：
  - `party_id` 非空时必须指向存在的部队；
  - 同一部队最多一个领主；
  - 玩家领主最多一个且 `is_player_lord == true`。
- 封地所有权（`WorldContext.validate_world_ownership()`）：
  - 每个非空 `owner_house_id` 必须指向存在的家族；
  - 旧存档的 `owner_noble_id` / `owner_lord_id` 只作为迁移输入，由 `_migrate_political_data()` 解析为贵族所属家族后清空，不参与现行校验；
  - `player_lord_id` 非空时必须存在且为玩家贵族。
- 政治层级（`NobleManager` / `HouseManager` / `KingdomManager`）：
  - 贵族/家族/王国 ID 唯一；
  - 宗主、家族、王国引用存在；宗主链无循环、无自指；
  - `is_house_leader` / `is_king` 与领袖/国王字段一致；
  - 一个家族最多属于一个王国；
  - 领袖/国王必须存活，否则标记待定。

校验失败处理：逐条 `push_error`，`load_from_save_data()` 返回 `false`，不自动修复或改写存档（D025）。

后续补充：

- 所有实体 ID 在各自仓储内唯一（读档已对重复 ID 报错并跳过）。
- 引用的阵营/地点/领主存在（统一跨实体校验入口待建立）。
- 玩家部队位置在世界边界内。

## 11. 实现状态

| 项 | 状态 |
|---|---|
| `SaveData` Schema v20 | 已实现 |
| JSON 写入/读取 | 已实现 |
| 临时文件 + 备份替换 | 已实现 |
| 槽位列表/删除 | 已实现 |
| 存档头/最新存档查询 | 已实现 |
| 聚合 `WorldContext → SaveData` | 已实现 |
| 恢复 `SaveData → WorldContext` | 已实现 |
| 版本检查 | 已实现 |
| 士兵-部队成员关系校验 | 已实现（D025） |
| 士兵等级/经验/装备往返 | 已实现（沿用现有字段） |
| 五级战斗经验与等级折算 | 已实现（v8）：旧 1–10 级按 `ceil(old/2)` 折算，溢出经验保留 |
| 等级 HP 加成 | 已实现：读档由 `CombatExperience` 重算，不重复叠加 |
| NPC 领主身份 `noble_id` | 已实现（v8）：旧存档由部队 `leader_noble_id` 回填 |
| 马匹装备 / 骑乘状态往返 | 已实现：MOUNT 随装备保存，`is_mounted` 读档重算派生；旧存档按步兵兼容 |
| 玩家物品数量 `inventory_counts` | 已实现：增量字段，旧存档每个条目按 1 件恢复，无 Schema 升级 |
| 村庄/城镇市场库存 `markets` | 已实现：按地点恢复，含马匹实例、猪实例、`initialized_items` 与 `daily_production_day` |
| 小数金币 | 已实现（v11）：`player` / `parties` 的 `gold` 为浮点，读取旧整数兼容 |
| 非堆叠商品实例 `item_instances` | 已实现（v11）：背包与市场逐件保存猪 |
| 马匹独立实例 `mount_instances` | 已实现（v6）；旧档数量确定性迁移 |
| NPC 背包与金币 | 已实现（v6）；随 `parties` 保存 |
| 补给结算日 `supply_last_settled_day` | 已实现（v6） |
| 伤兵状态与 HP | 已实现（v7）：`status` / `current_hp` 一并恢复 |
| 俘虏归属与列表 | 已实现（v7）：`prisoner_owner_party_id` ↔ `prisoner_unit_ids`，读档幂等清洗 |
| 已售出状态 `sold_to_settlement_id` | 已实现（v7） |
| 领主赎回记录 `ransoms` | 已实现（v8）：等待到期、已请求、已接受、已失效状态随档保存 |
| 雇佣兵池 `mercenaries` | 已实现（v9）：池记录、状态、旅行计时与增长/流转/NPC 计时往返；旧档初始化一次 |
| 雇佣兵身份 `UnitData.is_mercenary` | 已实现（v9）：随单位保存，旧档按 `recruit_source` 回填 |
| 雇佣兵外观快照 `MercenaryData.appearance` | 已实现（v10）：随池记录保存，缺失时按稳定 ID 重建 |
| 玩家被俘状态 `captivity` | 已实现（v10）：被俘标记、押送部队、恢复/逃脱计时与保护期随档保存 |
| 已完成/已失效赎回事件 | 不重新出现：只有 `REQUESTED` 且当前状态有效时才生成事件 |
| 治疗结算小时 `healing_last_settled_hour` | 已实现（v7）；读档不补算 |
| 村庄初始候选人 | 已实现（v7）；随候选数据表保存 |
| 士兵工资 `wage` | 已实现：增量字段，旧存档缺失时按当前兵种配置补全 |
| 地点小场景路径 `SettlementData.scene_path` | 已实现：增量字段，旧存档为空并回退默认村庄模板 |
| 物品配置 `ItemConfig` | 已实现：静态注册，不进入存档 |
| 读档属性重算与 HP 修正 | 已实现（D033）；包含骑乘移速与移动攻击加成 |
| 强盗/治安队 AI 枚举兼容 | 已实现（枚举扩展，无 Schema 升级） |
| 跟随指令往返 | 已实现（`current_order` / `current_target_id`） |
| 攻击意图 / 遭遇临时状态 | 不持久化（读档后由 AI 重新建立） |
| 玩家角色身份 `is_player_character` | 已实现（旧存档默认 false） |
| 玩家金币 / 物品栏 | 已实现（`player` 字典，旧存档默认空） |
| 战斗结果 / 控制权 / 待领取奖励 | 不持久化；结算后直接写回单位与玩家档案 |
| 领主表 `lords` / 玩家领主 ID | 已实现（Schema v4，旧存档补玩家领主） |
| 封地归属 `owner_house_id` | 已实现（读档校验家族存在；个人所有者字段只做迁移） |
| 采邑储备/补充计时/人口/繁荣度/税收缓存 | 已实现（随地点保存） |
| 冒险者候选人与刷新计时 | 已实现（随地点保存，含外观） |
| 战斗中禁止保存 | 已实现（`ERR_BUSY`，含离屏战斗） |
| v1 → v2 完整迁移 | 未完成 |
| 自动存档 | 未实现 |
| 其他跨实体引用校验 | 未实现（KI117） |

## 12. 待确认

- 自动存档频率与触发点。
- 多存档槽 UI 排序规则（当前按 `saved_at` 倒序）。
- 是否压缩/加密存档。
- 战斗、对话、场景切换中的保存限制。

## 13. 阶段 6 家族/外观增量字段（Schema 仍为 v2）

本阶段字段均为“存在则读取、缺失则安全默认”的增量字段，不提升 Schema 版本，也不需要迁移：

| 实体 | 新增字段 | 默认值 |
|---|---|---|
| `UnitData` | `family_id` | `""` |
| `UnitData` | `appearance` | `{}` |
| `PartyData` | `family_id` | `""` |
| `PartyData` | `leader_unit_id` | `""` |
| `PartyData` | `ai_patrol_points` | `[]` |
| `SettlementData` | `family_id` | `""` |

- `appearance` 内全部是字符串/整数，可直接 JSON 序列化；不保存 `Resource`、`Texture2D` 或 `Color` 对象。
- 旧存档单位没有外观时保持原有阵营外观，不会在读档时重新随机。
- 新游戏由 `WorldInitializer` 生成外观；读档路径不生成新部队，因此不会重复创建家族/新强盗。
- 家族与外观静态配置（`Data/Families`、`Data/Appearance`）不进入存档。

## 14. 统一部队架构增量字段（Schema 仍为 v2）

| 实体 | 新增字段 | 默认值 | 旧存档处理 |
|---|---|---|---|
| `PartyData` | `control_type` | `AI`（玩家为 `PLAYER`） | 按 `player_party_id` 推断，不覆盖已有值 |
| `PartyData` | `party_kind` | `GENERIC` | 按玩家 ID、家族、阵营、`ai_type` 推断 |
| `PartyData` | `banner_texture_path` | `""` | 空值回退家族旗帜/样式默认 |

- 读取顺序：`PartyManager.load_from_dict()` → `PartyManager.apply_runtime_defaults(player_party_id)` → 地点/引用校验。
- 推断只补类型/控制权字段，不修改成员、位置、路线、路线索引、领袖或战斗状态。
- `attack_intent`、`current_target_id`、`focus_party_id` 与待处理遭遇仍不存档。
- 静态遭遇对白配置 `Data/Encounters/encounter_text_config.tres` 不进入存档。

## 15. 玩家初始部队扩编（Schema 仍为 v2）

- 新游戏玩家部队为 15 人（1 玩家角色 + 5 民兵 + 6 职业步兵，其中 4 名骑乘 + 3 弓箭手）；成员数据仍走现有 `UnitData` / `PartyData` 序列化，不新增 Schema 字段。
- `WorldInitializer._populate_player_party()` 在 `party.member_unit_ids` 非空时直接返回；旧存档读档不会补兵或重复生成。
- 旧存档保留原人数、位置、装备和成员关系；扩编仅作用于新游戏。

## 16. Schema v3 与世界日志（阶段 6 后续）

- `SaveData.CURRENT_SCHEMA_VERSION = 3`；新增顶层 `world_log`，内容为 `{"entries": [...]}`。
- `WorldContext.to_save_data()` 写入 `world_log_manager.to_dict()`；`load_from_save_data()` 调用 `load_from_dict()` 恢复。
- 日志条目包含事件类型、世界时间、显示文本与元数据；上限仍为 100 条。
- 不要求兼容 Schema v2；`SaveData.from_dict()` 仍接受 1..3，v1 → v2 的浅迁移入口保留。

### 16.1 读档状态清理

`WorldContext.load_from_save_data()` 在 `apply_runtime_defaults()` 之后调用 `PartyManager.sanitize_loaded_runtime_state()`：

| 情况 | 处理 |
|---|---|
| `battle_state == IN_BATTLE / RETURNING` 且无活动战斗 | 无成员 → `DISABLED`；否则 `AVAILABLE` |
| `attack_intent` / `focus_party_id` / `engagement_cooldown_until` | 清零 |
| `current_order == BATTLE` | 改为 `NONE` |
| `current_target_id` 指向不存在部队 | 清空；`FOLLOW_PARTY` 指令清除，移动停止 |
| 领袖不属于本部队或单位不存在 | 成员关系校验失败，拒绝读档 |

### 16.2 仍不持久化

- 活动 `BattleSession`（`active_battles` 中任意一场，含 AI 离屏战斗）；有战斗时 `GameManager.save_game()` 直接拒绝。
- 战斗中的临时 `BattleUnitState`、站位、追逐焦点与遭遇拒绝锁。
- 静态家族/外观/遭遇对白配置。

## 17. 弓箭手与远程派生字段（Schema 仍为 v3）

- 弓箭手没有独立实体或存档类型：`unit_id`、`config_id`、等级/经验/属性、装备、部队归属与控制权状态全部走现有 `UnitData` / `PartyData` 序列化。
- `UnitData.to_dict()` / `from_dict()` 持久化 `attack_type`、`body_height`、`projectile_texture_path`、`projectile_speed`、`projectile_arc_height`；旧存档缺失时使用安全默认值（近战、48 身高、默认弹道参数），读档后由 `UnitManager.recalculate_all_stats()` 按当前武器配置重算校正。
- 弓装备本身以 `equipment["WEAPON"] = "weapon_bow_01"` 保存，不复制武器 Resource。
- 飞行中的 `ArrowProjectile`、`ProjectileManager` 与攻击冷却均为战斗场景瞬时状态，不进入存档；战斗中禁止保存。
- 新游戏只在 `party.member_unit_ids` 为空时创建 3 名弓箭手；读档不会补兵、不会重复生成，也不向已有存档额外发放弓箭手。
- 阵亡弓箭手与其他阵亡成员一样由战斗结算移出部队，读档不会恢复。

## 18. Schema v4：领主、封地与冒险者（阶段 7）

### 18.1 新增/扩展字段

| 位置 | 字段 | 说明 |
|---|---|---|
| 顶层 | `lords` | `{ lord_id: LordData }` |
| `player` | `player_house_id` | 玩家所属政治家族 ID；平民为空 |
| `player` | `player_lord_id` | 玩家领主 ID；与玩家角色分离；平民为空 |
| `player` | `player_unit_id` | 玩家角色单位 ID |
| `player` | `identity_id` | 身份选择结果 ID（可选追加字段） |
| `player` | `identity_category_id` | `NOBLE` / `COMMONER`（可选追加字段） |
| `player` | `culture_id` | 所选文化 ID（可选追加字段） |
| `player` | `identity_name` | 身份显示名；用于玩家贵族名与 UI（可选追加字段） |
| `SettlementData` | `owner_house_id` | 封地归属家族（唯一所有权字段） |
| `SettlementData` | `population` / `prosperity` | 采邑成本与补充周期因子 |
| `SettlementData` | `tax_base` / `tax_income_per_day` | 税收基数与缓存 |
| `SettlementData` | `fief_recruitment_stock/capacity/elapsed` | 采邑储备与补充计时 |
| `SettlementData` | `adventurer_candidates` | 候选人数组（含外观、状态、关联单位） |
| `SettlementData` | `adventurer_refresh_elapsed` | 候选人刷新计时 |
| `SettlementData` | `noble_adventurer_candidate` | 贵族冒险者候选人；独立字段，不占普通候选人数组 |
| `SettlementData` | `noble_adventurer_spawned` | 该村贵族是否已生成；旧存档缺省为 `candidate != null` |
| `AdventurerCandidateData` | `is_noble` / `mount_instance` | 贵族类型与自备战马实例字典；普通候选人为 false / 空 |
| `LordData` | `is_player_lord` / `current_target_settlement_id` | 玩家身份与战略目标 |

- 以上为兼容性新增字段，不改变顶层结构；后续 v9 仅新增雇佣兵相关字段。旧存档按默认值安全恢复。

### 18.2 读档顺序与兼容

1. 单位 → 部队 → `apply_runtime_defaults()` → 运行时状态清理。
2. `lord_manager.load_from_dict(save.lords)`。
3. `settlement_manager.load_from_dict(save.settlements)`。
4. 旧存档缺少玩家领主时补建；不伪造地点归属。
5. 对每个地点调用采邑/候选人 `initialize_settlement()`：修正容量/边界，保留存档中的储备与计时。
6. 重算单位属性与税收缓存。
7. 成员关系校验 → 领主校验 → 封地所有权校验；任一失败拒绝读档。

### 18.3 不持久化

- AI 的 `RECRUITING` 状态与移动目标是运行时战略状态，读档后由 `AIManager` 重新决策。
- 候选人被招募但尚未离开村庄的状态可以持久化（`RECRUITED_PENDING_DEPARTURE`）；如果存档发生在离开村庄前，读档后仍会显示“已招募”记录，离开时再清理。
- 贵族冒险者的 `noble_adventurer_spawned` 为 true 时，读档只恢复既有候选人，不会重新生成第二名贵族或第二匹战马；已招募并清理的村庄保持不再生成。
- 征集过程中的临时创建单位若事务失败会被立即回滚，不会进入存档。
- 静态经济配置 `Data/Settlements/settlement_economy_config.tres` 不进入存档。

## 19. Schema v5：贵族、家族与王国（阶段 8）

### 19.1 新增字段

| 位置 | 字段 | 说明 |
|---|---|---|
| 顶层 | `nobles` | `{ noble_id: NobleData }`；贵族、爵位、宗主、领袖/国王、部队与存活 |
| 顶层 | `houses` | `{ house_id: HouseData }`；领袖、贵族、封地、王国、宗主、`banner_id`、玩家家族 |
| 顶层 | `kingdoms` | `{ kingdom_id: KingdomData }`；统治家族、国王、附庸、敌对、颜色、活动、可选 `people_name`（旧档缺失为空） |
| `SettlementData` | `owner_house_id` | 政治家族归属；唯一所有权字段 |
| `PartyData` | `leader_noble_id` | 指挥该部队的贵族 |
| 世界 | `world.size` | 新游戏为 7780×6615；旧存档保留原尺寸，读档按尺寸回退矩形地图 |

### 19.2 读档顺序与兼容

1. 单位 → 部队 → `apply_runtime_defaults()`。
2. `house_manager.load_from_dict(save.houses)`。
3. `noble_manager.load_from_dict(save.nobles)`；`lord_manager` 指向同一实例。
4. `kingdom_manager.load_from_dict(save.kingdoms)`。
5. 旧存档只有 `lords` 且无政治表时，按旧领主补建最小家族/贵族视图，不伪造王国。
6. 旧存档个人所有者 `owner_noble_id` / `owner_lord_id` 解析为贵族所属家族后清空；`owner_house_id` 仍为空时由 `family_id` → `banner_id` 解析现有家族。
7. 校验贵族/家族/王国引用、循环、爵位、领袖/国王标记与封地归属；失败拒绝读档。
8. 重建部队 → 贵族 → 家族 → 王国的链接，并刷新地块归属。

### 19.3 不持久化

- 战斗中的增援标记（`is_reinforcement` 等）属于 `BattleUnitState` 运行时字段，不进入存档；战斗进行中禁止保存。
- 百科面板层级、滚动位置、选中王国/家族均为 UI 状态。
- 增援提示队列与淡入淡出计时不持久化。
- 固定 ID 家族/王国（`HOUSE_*`、`KINGDOM_*`）由初始化器显式注册，不消耗 `IdGenerator` 计数。

## 20. Schema v6：马匹个体、NPC 补给与市场扩展（阶段 12）

### 20.1 新增/扩展字段

| 位置 | 字段 | 说明 |
|---|---|---|
| `time` | `supply_last_settled_day` | 上次补给结算的游戏日；-1/缺失表示尚未结算 |
| `player` | `mount_instances` | 玩家背包中的马匹实例数组 |
| `player` | `inventory_counts` | 只保存可堆叠物品；马匹不再写入 |
| `PartyData` | `inventory_counts` / `mount_instances` | NPC 自有背包 |
| `PartyData` | `gold` | NPC 自有金币，补给采购使用 |
| `PartyData` | `supply_bread_shortage` / `supply_fodder_shortage` | 上次结算缺口（只读展示） |
| `markets` | `mount_instances` | 市场待售马匹实例 |
| `markets` | `initialized_items` | 已初始化商品，防止售罄后补满 |
| `UnitData` | `mount_instance` | 已装备马匹实例（外观随实例） |

### 20.2 读档顺序与兼容

1. 恢复单位与部队，包括 NPC 金币、背包与马匹实例。
2. `MarketManager.ensure_markets()` 按地点补齐缺失商品，保留已有库存/实例/`initialized_items`。
3. `schema_version < 6` 时执行一次 `_migrate_party_supplies()`：只为完全没有补给记录的部队补起步物资与少量金币，已管理过补给的部队不补发。
4. 解析 `supply_last_settled_day`；缺失时使用 `world_elapsed_seconds` 所在游戏日。
5. `SupplyManager.set_player_party_id()` 后从该日继续，避免读档立即扣粮或重复扣同一天。
6. 旧档马匹数量（玩家、市场、单位装备）使用 `create_deterministic()` 迁移，反复读取结果一致。

### 20.3 不持久化

- 未确认的交易预览（`TradeSession`）不进入存档。
- NPC 采购的临时目标、重试计时与采购状态为运行时字段，读档后由 `AIManager` 重新决策。
- 低补给提示浮字、`EventBus` 订阅关系与暂停原因不持久化。

## 21. Schema v7：伤兵、俘虏与治疗进度（阶段 13）

### 21.1 新增/扩展字段

| 位置 | 字段 | 说明 |
|---|---|---|
| `UnitData` | `status` | `ACTIVE` / `WOUNDED` / `DEAD`；伤兵 HP=0 且保留成员身份 |
| `UnitData` | `prisoner_owner_party_id` | 俘虏归属部队；与 `current_party_id` 互斥 |
| `UnitData` | `sold_to_settlement_id` | 已出售地点；非空表示退出玩家控制 |
| `PartyData` | `prisoner_unit_ids` | 本部队关押的俘虏 ID 列表；读档去重 |
| `time` | `healing_last_settled_hour` | 上次伤兵治疗结算的游戏小时；-1/缺失表示尚未结算 |
| 村庄候选数据 | 身份/归属/状态 | 初始候选人与刷新候选共用现有字段，v7 存档完整保留 |

### 21.2 读档顺序与兼容

1. 恢复 `UnitData`，读取 `status` / `current_hp` / 俘虏与售出字段；缺失字段按 HP 与空字符串补齐。
2. 恢复 `PartyData`，包括 `member_unit_ids` 与 `prisoner_unit_ids`；重复 ID 去重。
3. 调用 `PartyManager.sanitize_prisoner_ownership()`：
   - 同时是成员的单位以成员身份为准，从俘虏列表移除；
   - 清理不存在单位/部队的引用；
   - 同一单位被多个部队关押时保留稳定顺序中的第一个；
   - 重复调用结果一致。
4. 解析 `healing_last_settled_hour`；缺失时使用 `world_elapsed_seconds` 所在游戏小时，不补算离线小时。
5. 恢复村庄候选人并校验其归属村庄存在；不重新随机生成，避免读档增殖。
6. `schema_version < 7` 时只补默认值，不重建任何 Unit，不重复发放俘虏。

### 21.3 不持久化

- `BattleSession`、`BattleResultData`、待玩家确认的俘虏挂起记录与结算预览属于运行时状态；任何战斗期间禁止存档（KI533）。
- `PrisonerSelectionPanel` / `TavernPanel` 的预览选择、UI 层级与暂停原因为运行时状态。
- `WoundedConfig` / `HealingConfig` / `PrisonerPriceConfig` / `LordRansomConfig` 是静态 `.tres` 配置，不进入存档。

## 22. Schema v8：五级战斗经验与领主赎回（阶段 13 后续）

### 22.1 新增/扩展字段

| 位置 | 字段 | 说明 |
|---|---|---|
| `UnitData` | `level` | 战斗经验等级 1–5；旧存档 1–10 级折算 |
| `UnitData` | `exp` | 累计战斗经验；达到阈值时提升等级，溢出保留 |
| `UnitData` | `noble_id` | NPC 领主身份；稳定贵族 ID，不是显示名 |
| 顶层 | `ransoms` | `{ ransom_id: { source, noble_id, noble_unit_id, house_id, sold_settlement_id, sold_world_seconds, captured_world_seconds, due_world_seconds, ransom_gold, status, declined_world_seconds, ... } }`；`source` 为 `SOLD` / `CAPTIVE`，缺失时按 `SOLD` |
| `id_counters` | `RANSOM` | 赎回记录计数器，随存档保存，永不复用 |

### 22.2 读档顺序与兼容

1. `SaveData.from_dict()` 对 `schema_version < 8` 的 `units` 执行一次等级折算：`level > 5` 时取 `ceil(level / 2)`，并 clamp 到 1–5；`exp` 保持非负。
2. `UnitManager.load_from_dict()` 恢复 `exp` / `level` / `noble_id`；随后 `normalize_combat_progression()` 按阈值补升级、截断最高级多余经验。
3. `WorldContext._backfill_noble_unit_ids()` 为非玩家部队领袖回填 `UnitData.noble_id`，不覆盖已有值。
4. `LordRansomManager.load_from_dict(save.ransoms)` 恢复记录并按“贵族 + 来源”去重；缺失时为空表；旧记录缺失 `source` 时按 `SOLD`。
5. `sanitize_after_load()` 重新校验单位、贵族、家族、出售状态、玩家俘虏列表与据点；
   `SOLD` 异常记录尽量让领主回到世界；`CAPTIVE` 记录在领主已不在玩家俘虏列表时直接丢弃；
   已完成/已失效/已拒绝记录不产生事件。
6. `recalculate_all_stats()` 按五级经验重算 HP，等级加成只应用一次。

### 22.3 不持久化

- 事件中心列表、右侧事件框、右侧待处理提醒、详情弹窗与选中项均为派生 UI 状态，不进入存档；读档后由 `ransoms` 与当前世界状态重新生成。
- 赎买/赎回请求的 UI 缓存（旧事件副本、提醒显示状态、弹窗打开状态、暂停原因）不进入存档。
- `LordRansomConfig` 是静态 `.tres` 配置，不进入存档。

## 23. Schema v9：雇佣兵池与身份（2026-11-25）

### 23.1 新增字段

| 位置 | 字段 | 说明 |
|---|---|---|
| 顶层 | `mercenaries` | `{ initialized, growth_elapsed, flow_elapsed, npc_recruit_elapsed, records }` |
| `mercenaries.records[]` | `mercenary_id` / `config_id` / `display_name` / `tier` / `level` / `exp` / `mounted` | 雇佣兵身份与战斗经验 |
| `mercenaries.records[]` | `state` / `settlement_id` / `destination_settlement_id` / `travel_remaining` / `spawned_at` | 池状态与旅行进度 |
| `UnitData` | `is_mercenary` | 已招募雇佣兵的显式身份 |
| `id_counters` | `MERCENARY` | 池记录 ID 计数器，随存档保存，永不复用 |

### 23.2 读档顺序与兼容

1. `SaveData.from_dict()` 读取 `mercenaries`；缺失或 `schema_version < 9` 时为空载荷。
2. `UnitData.from_dict()` 读取 `is_mercenary`；缺失且 `recruit_source == "tavern_mercenary"` 时回填 true。
3. `WorldContext.load_from_save_data()` 先恢复玩家部队 ID，再调用 `MercenaryManager.load_from_dict()`。
4. `MercenaryManager.load_from_dict()` 去重 `mercenary_id`，恢复计时器；无效配置、无效城镇、超出酒馆容量的记录回退为 `WAITING` 并重新分配。
5. 若 `initialized == false`（v8 及更早存档或新档），执行一次 `initialize_world(true)`；此后 `initialized = true`，重复读档不会再次生成。
6. 已招募的雇佣兵只按普通 `UnitData` 恢复，不会回到池中；同一 `mercenary_id` 不会同时出现在池与部队中。

### 23.3 不持久化

- 酒馆 UI 列表、当前查看的城镇标记、招募失败提示与暂停原因为运行时状态。
- `RecruitmentConfig` 是静态 `.tres` 配置，不进入存档。

## 24. Schema v10：玩家被俘与逃脱保护（2026-11-25）

### 24.1 新增/扩展字段

| 位置 | 字段 | 说明 |
|---|---|---|
| 顶层 | `captivity` | `{ is_player_captive, captor_party_id, prisoner_healing_last_hour, escape_check_last_hour, escape_protection_until }` |
| `mercenaries.records[]` | `appearance` | 雇佣兵入选时生成的外观快照；旧记录缺失时由 `MercenaryManager.get_mercenary_appearance()` 按稳定 `mercenary_id` 重建 |

玩家角色本身仍是普通 `UnitData`：`prisoner_owner_party_id` 记录押送部队，`status` / `current_hp` / `equipment` 按既有字段保存。`captivity` 只保存管理器计时与保护期，不复制角色数据。

### 24.2 读档顺序与兼容

1. `SaveData.from_dict()` 读取 `captivity`；`schema_version < 10` 或缺失时为空字典，按“未被俘”处理。
2. 恢复 `units` / `parties` 后，`PartyManager.sanitize_prisoner_ownership()` 仍负责俘虏归属双向校正；玩家角色是否被俘以实际 `prisoner_owner_party_id` 为准。
3. `CaptivityManager.load_from_dict(save.captivity, save.world_elapsed_seconds)` 恢复计时：
   - `prisoner_healing_last_hour` / `escape_check_last_hour` 缺失或为 -1 时取读档时刻所在游戏小时，不补发离线治疗/判定；
   - `escape_protection_until` 为绝对世界秒，直接恢复；已过期自然失效。
4. `CaptivityManager.validate_after_load()` 调用 `sync_player_capture()`：
   - 玩家角色被有效部队关押 → 进入被俘状态并禁用原部队；
   - 押送部队不存在或归属已清除 → 视为获释，按当前 HP 重建单成员玩家部队；
   - 不因读档重复创建玩家部队或复制玩家角色。
5. 雇佣兵外观快照缺失时按 `mercenary_id` 的稳定种子重建，保证读档前后酒馆预览与已招募单位一致。

### 24.3 不持久化

- 左侧被俘面板、顶栏 HP 文本、镜头跟随目标、事件提醒与速度按钮状态均为派生 UI 状态。
- `CaptivityConfig` 是静态 `.tres` 配置（治疗速度、逃脱概率/间隔、保护时长），不进入存档。

## 25. Schema v11：村庄经济、非堆叠商品与小数金币（2026-11-28）

### 25.1 结构变化

| 位置 | 字段 | 默认值 / 旧存档处理 |
|---|---|---|
| `player` / `parties[]` | `gold` | 类型由整数改为浮点；旧整数直接读取，写入统一 `GoldUtils.normalize` |
| `player` / `parties[]` | `item_instances` | 猪等非堆叠物品实例；缺失时为空数组 |
| `markets[settlement_id]` | `item_instances` | 市场待售猪实例；缺失时为空数组 |
| `markets[settlement_id]` | `daily_production_day` | 缺失时为 -1；首个世界 tick 以当前游戏日为起点，不补发历史每日补货 |
| `settlements[settlement_id]` | `map_key` | 缺失时为空；由 `VillageSpecialtyConfig` 按显示名回退 |
| `settlements[settlement_id]` | `households` | 缺失时按 `settlement_id` 稳定种子一次性补齐并持久化；已有户数不重掷 |
| `settlements[settlement_id]` | `households_initialized` | 户数初始化标记；缺失时按 `households > 0` 推断 |
| `settlements[settlement_id]` | `village_specialty_item_ids` | 缺失时由特产配置按 `map_key` / 名称补齐；已有列表权威 |
| `settlements[settlement_id]` | `economic_state` | 缺失时为 `NORMAL` |

- 已删除 `markets[].recovery_progress`；旧存档中的该字段读取时忽略，不再有缓慢恢复进度。
- 旧存档中已有的市场库存、马匹数量与时间字段原样保留；新商品只补初始值，不重置旧库存。

### 25.2 迁移规则

1. `SaveData.from_dict()` 接受 1..11；v10 及更早存档无强制结构重写，读取时按上表补默认值。
2. `WorldContext.load_from_save_data()` 恢复地点后调用 `VillageSpecialtyConfig.apply_defaults()`，补 `map_key`、特产与缺失户数；不覆盖已有特产。
3. `MarketManager.ensure_markets()` 只补缺失地点或缺失商品；`daily_production_day = -1` 的市场在首个世界 tick 记为当天，不补发历史产出。
4. 金币不因版本迁移重新取整；旧整数与新小数都按两位小数归一化，数量字段仍为整数。

### 25.3 不持久化

- 价格区间、每百户上限、基础保底、初始库存比例与每日补货比例来自 `MarketGoodsConfig` 静态 `.tres`，不进入存档。
- 村庄动态上限由存档中的 `households` 与静态配置实时计算，不保存派生上限。
- 交易预览、打开中的市场面板、宰杀确认弹窗与暂停原因均为运行时状态。

## 26. Schema v12：王国战争、外交与贡金经济（2026-12-02）

### 26.1 结构变化

| 位置 | 字段 | 默认值 / 旧存档处理 |
|---|---|---|
| 根 | `diplomacy` | 缺失时为空容器；`DiplomacyManager.load_from_dict()` 以存档时刻所在游戏日初始化 `last_settled_day` / `tax_last_settled_day` |
| `diplomacy` | `last_settled_day` | 外交日结算日；缺失或 <0 时取存档时刻所在日 |
| `diplomacy` | `tax_last_settled_day` | 家族税收结算日；缺失时沿用外交结算日 |
| `diplomacy.relations[key]` | 双向指数 | `kingdom_a_id` / `kingdom_b_id`、`a_peace_index` / `b_peace_index`、`a_war_index` / `b_war_index` 独立保存；缺失时按王国当前战争状态初始化 |
| `diplomacy.relations[key]` | `offer_*` | 议和请求提出方/目标/状态/日期；缺失时清空，不跨日补处理 |
| `diplomacy.relations[key]` | `tribute_*` | 支付方/接收方/每日金额/剩余天数/上次支付日；缺失时无协议 |
| `houses[house_id]` | `treasury_gold` | 缺失时为 0 |
| `kingdoms[kingdom_id]` | `treasury_gold` | 缺失时为 0 |

### 26.2 迁移规则

1. `SaveData.from_dict()` 接受 1..12；v11 及更早存档的 `diplomacy` 为空。
2. `WorldContext.load_from_save_data()` 在 `kingdom_manager.load_from_dict()` 后调用 `diplomacy_manager.load_from_dict(save.diplomacy, save.world_elapsed_seconds)`。
3. 旧存档缺失外交容器时：以存档时刻初始化结算日，`ensure_relations_for_kingdoms()` 只为缺失王国对补记录；`_sync_relation_state()` 继承 `KingdomManager` 已有战争/和平，不伪造指数、贡金或议和请求。
4. 读档后不追溯补发旧存档缺失日期的税收/贡金；同一天重复结算与重复读档不会重复发放。
5. 旧存档已有 `enemy_kingdom_ids` 原样保留；不会因 Schema 升级自动改为和平或宣战。

### 26.3 不持久化

- `DiplomacyConfig` 的阈值、每日下降权重、贡金系数、协议天数与分配策略是静态 `.tres`，不进入存档。
- 接壤关系由地图道路与地点所有者实时计算，不保存邻接缓存。
- 外交面板选中项、对比条绘制状态与提示文本均为运行时 UI 状态。

## 27. Schema v13：玩家/AI 贵族个人声望（2026-12-02）

### 27.1 结构变化

| 位置 | 字段 | 默认值 / 旧存档处理 |
|---|---|---|
| `player` | `prestige` | 玩家个人非负整数声望；缺失时 `PlayerProfile.from_dict()` 保留 -1，`WorldContext.load_from_save_data()` 按 `player_starting_prestige` 补齐 |
| `nobles[noble_id]` | `prestige` | AI 贵族个人非负整数声望；缺失时 `NobleData.from_dict()` 保留 -1，读档后按 `npc_lord_starting_prestige` 补齐 |

### 27.2 迁移规则

1. `SaveData.from_dict()` 按当前版本入口读取旧档；v12 及更早存档缺少声望字段。
2. 玩家与每名 AI 贵族各自独立补齐一次；已存在的值（包括 0）原样保留，不因读档重复加值。
3. 新游戏由 `WorldInitializer` 从 `Data/Prestige/prestige_config.tres` 初始化玩家与 NPC 声望；读档不经过新游戏初始化。
4. 本次不保存家族/王国公共声望，也不保存声望消耗或上限状态。

### 27.3 不持久化

- 声望初始值属于静态资源 `PrestigeConfig`，不进入存档。
- 左上角玩家信息面板的显示节点、图标尺寸与刷新状态均为运行时 UI。

## 28. Schema v14：城堡人口与驻军初始化（2026-12-03）

### 28.1 结构变化

| 位置 | 字段 | 默认值 / 旧存档处理 |
|---|---|---|
| `settlements[settlement_id]` | `population_initialized` | 城堡人口是否已完成一次性初始化；缺失时按 `population > 0` 推断 |
| `settlements[settlement_id]` | `garrison_initialized` | 城堡/城镇驻军是否已完成一次性初始化；缺失时按 `garrison_unit_ids` 是否非空推断 |
| `settlements[settlement_id]` | `garrison_unit_ids` | 驻军成员 ID；驻军单位仍在 `units` 表中，`current_party_id` 为空 |

### 28.2 迁移规则

1. 读取 v13 及更早存档时缺少两个初始化标记；当前读取范围见第 9 节。
2. 标记缺失时只做推断，不立即生成数据；`WorldContext.load_from_save_data()` 在政治与地点数据装配完成后调用 `GarrisonManager.initialize_for_world()`。
3. 未初始化城堡补一次 80–120 人口与 15–25 名驻军；未初始化城镇补一次 50–100 名驻军，并写入标记；已有标记的地点不重复随机、不重复创建单位。
4. 驻军工资已并入家族封地税收日结算；读取已升级存档时恢复 `last_tax_settled_day` 与家族税收结算日，避免读档当天重复发放税收或重复扣工资。
5. 旧存档中被清空但已标记初始化的驻军保持为空，不会被误判为缺失数据。

### 28.3 不持久化

- 驻军兵种配置、人口范围、工资规则与构成比例来自代码/`Data/Units`，不进入存档。
- 驻军管理界面的选中项、滚动位置与工资预览文本均为运行时 UI。

## 29. Schema v15：村庄头人数据（2026-12-04）

### 29.1 结构变化

| 位置 | 字段 | 默认值 / 旧存档处理 |
|---|---|---|
| `settlements[settlement_id]` | `village_elder` | 村庄头人对象；仅村庄使用，缺失时为空对象，读档后由 `SettlementManager` 补齐 |
| `settlements[settlement_id].village_elder` | `elder_id` | 稳定 `ELDER_*` ID；计数器保存在 `id_counters.ELDER`，永不复用 |
| `settlements[settlement_id].village_elder` | `display_name` / `village_id` / `house_id` / `alive` | 头人名称、所属村庄、可选家族、存活状态 |
| `settlements[settlement_id].village_elder` | `relationships` | 与其他人物的个人关系字典，玩家关系使用玩家关系键；缺失默认 0 |

### 29.2 迁移规则

1. `SaveData.from_dict()` 接受 1..15；v14 及更早存档没有 `village_elder` 字段。
2. `SettlementData.from_dict()` 缺失/空对象时保持 `null`，不伪造头人。
3. `WorldContext.load_from_save_data()` 在地点装配完成后调用
   `SettlementManager.ensure_village_elders(id_generator)`：只为缺失或无效记录的村庄创建头人，
   已有头人、玩家-头人关系、贵族个人关系、家族与地点归属均原样保留。
4. 重复读档或重复调用补齐接口不会重复创建头人；ID 计数器随存档继续递增。
5. 新世界由 `WorldInitializer` 在同一地点初始化阶段调用同一接口，因此新档与旧档路径一致。

### 29.3 不持久化

- 村庄场景中的头人 `UnitVisual`、名称标签、位置与交互状态为运行时表现。
- 头人默认名称格式来自代码；头人社交玩法、任务与关系变化事件尚未实现。

## 30. Schema v16：士兵履历战斗统计（2026-12-04）

### 30.1 结构变化

| 位置 | 字段 | 默认值 / 旧存档处理 |
|---|---|---|
| `units[unit_id]` | `battles_participated` | 已结算战斗的累计参战场次；缺失或非法值按 0 |
| `units[unit_id]` | `kills` | 战斗中击杀敌方士兵累计数；缺失或非法值按 0 |

### 30.2 写入与迁移规则

1. `BattleManager.finish_battle()` 每场结算在 `_settle_session()` 中为每个参战单位 `battles_participated += 1`，
   并把该单位本场 `BattleUnitState.kills` 一次性累加到 `UnitData.kills`；重复结算被拒绝，不重复累计。
2. `UnitData.from_dict()` 对缺失字段取非负默认值 0，不根据等级、名称或现有部队推断历史。
3. 旧档加载后单位可直接保存，新字段随 `units` 表正常持久化；不改变原有成员、装备、经验、工资或关系数据。
4. 士兵履历界面只展示已存在的时间/地点/来源与大于 0 的参战/击杀数；缺失字段省略，完全没有记录时显示“暂无记录”，不推断旧档历史。

## 31. Schema v17：户数初始化与家族金库（2026-12-04）

### 31.1 结构变化

| 位置 | 字段 | 默认值 / 旧存档处理 |
|---|---|---|
| `settlements[settlement_id]` | `households_initialized` | 户数是否已完成一次性初始化；缺失时按 `households > 0` 推断 |
| `houses[house_id]` | `treasury_records` | 家族金库收支记录数组；缺失时为空数组 |
| `houses[house_id]` | `last_tax_settled_day` | 该家族最近一次税收结算游戏日；缺失时为 -1 |

### 31.2 写入与迁移规则

1. `SettlementManager` 是新世界户数随机与旧档补齐的唯一入口：新世界按类型范围随机一次并写入 `households_initialized = true`；旧存档只在无户数时按 `settlement_id` 稳定种子补齐一次，已有户数视为已初始化，不重掷。
2. `HouseData.treasury_records` 由 `FamilyEconomyManager` 写入，每条记录包含 `house_id`、`type`、`amount`、`reason`、`day`、`date_text`、`world_seconds`；最多保留 500 条，超出时淘汰最旧记录。
3. `HouseData.last_tax_settled_day` 防止同一家族同一天重复结算税收；读档恢复该值，不补发读档前未结算的历史日期。
4. 旧存档缺失金库记录与结算日时分别取空数组与 -1，金库余额仍取 `treasury_gold`（缺失为 0）；不补发历史税收、不重建家族。

## 32. Schema v18：地点存粮/日变化与村民队伍（2026-12-04）

### 32.1 结构变化

| 位置 | 字段 | 默认值 / 旧存档处理 |
|---|---|---|
| `settlements[settlement_id]` | `food_stock` / `food_stock_capacity` | 城镇/城堡存粮与容量；缺失时容量 500、存粮按满容量迁移；村庄存粮为 0 |
| `settlements[settlement_id]` | `food_stock_daily_change` / `food_report` | 当日净变化与来源明细；缺失时为 0 / 空字典 |
| `settlements[settlement_id]` | `last_food_settled_day` / `food_shortage_days` / `food_procurement_active` / `pending_caravan_deliveries` | 最近结算日、连续缺粮天数、城镇采购状态与待追溯的逐村村民交付；缺失时为 -1 / 0 / false / 空字典 |
| `settlements[settlement_id]` | `household_daily_change` / `household_report` | 最近一次结算的户数日变化与来源；缺失时为 0 / 空字典 |
| `settlements[settlement_id]` | `pending_household_changes` / `pending_prosperity_changes` | 上次结算以来的外部待结算明细；缺失时为空字典，结算后清空 |
| `settlements[settlement_id]` | `prosperity_daily_change` / `prosperity_report` | 最近一次结算的繁荣度日变化与来源；缺失时为 0 / 空字典 |
| `parties[party_id]` | `village_id` / `caravan_phase` / `caravan_last_depart_day` / `caravan_target_settlement_id` / `caravan_loaded` / `caravan_arrive_seconds` / `caravan_trade_seconds` / `caravan_depart_seconds` / `caravan_traded_day` | 村民队伍专用；缺失时为空/`AT_VILLAGE`/-1/空/false/-1/-1/-1/-1；读档按绝对世界时间恢复停留 |

### 32.2 写入与迁移规则

1. `SettlementEconomyManager` 是存粮、户数、繁荣度与 `tax_income_per_day` 每日结算的唯一入口；`record_caravan_delivery()` 接收村民队伍到达粮食，`record_household_change()` / `record_prosperity_change()` 接收采邑征召等外部变化。
2. `VillageCaravanManager` 是村民队伍阶段/目的地/出发日/停留时间/载货状态的唯一写入者；移动仍只调用 `WorldMapManager.set_party_target()`。
3. 旧存档缺少存粮字段时，`SettlementData.from_dict()` 对城镇/城堡按容量满库存迁移，村庄保持 0；`ensure_initialized()` 补齐容量与结算日，不补算历史日期。
4. 旧存档没有村民队伍时，读档流程调用 `ensure_caravans()` 为每个未毁村庄补建一支；已有队伍保留稳定 ID、位置、阶段、剩余停留时间与载货，不重复创建。
5. 反复保存/读取保持村民队伍 ID、目的地、阶段、剩余停留时间、存粮、户数与繁荣度一致；已有市场库存、所有权、驻军与外交关系不受影响。

## 33. Schema v19：领主战死残部与村民队伍重建排期（2026-12-04）

### 33.1 结构变化

| 位置 | 字段 | 默认值 / 旧存档处理 |
|---|---|---|
| 顶层 | `deserters` | `{ pending: [], processed: [] }`；v19 新增。`pending` 保存待生成逃兵的成员 ID、原始位置、`spawn_at`（绝对世界秒）、移速/视野/金币；`processed` 保存已处理 `record_id`，防止重复生成 |
| `settlements[settlement_id]` | `villager_caravan_eliminated` / `villager_caravan_rebuild_at` | 村庄村民队伍被永久消灭的标记与绝对重建时间；缺失时为 false / 0，旧存档不会突然进入重建等待 |

### 33.2 写入与迁移规则

1. `DeserterManager` 是 `deserters` 的唯一写入者；`BattleManager` 只在最终结算时调用其 `resolve_fallen_lords()` / `cleanup_losing_lord_parties()`，不直接写存档字段。
2. `spawn_at` 使用 `TimeManager.world_elapsed_seconds` 绝对时间；读档发生在 `TimeManager.restore_world_time()` 之前，因此保留原值，不重新随机 6–12 小时。已逾期记录在恢复世界时间后的首个 tick 生成。
3. `record_id = "battle_id|source_party_id"` 为稳定幂等键；已处理记录或仍在 `pending` 中的同 ID 记录在生成/读档时跳过，避免重复转换或重复生成。
4. `VillageCaravanManager` 是 `villager_caravan_eliminated` / `villager_caravan_rebuild_at` 的唯一写入者；`SettlementData.from_dict()` 只做非负与布尔安全恢复。
5. 旧存档缺失 `deserters` 时按空记录加载；缺失重建字段时视为未排期，由 `ensure_caravans()` 按原规则补建缺失村庄队伍，不扣除户数、不补造历史战死。
6. 反复保存/读取保持待生成成员、原始位置、预计时间与重建排期一致；同一次战死或重建只处理一次。

## 34. 显示设置：独立于游戏存档的配置文件（2026-12-05）

### 34.1 位置与字段

| 文件 | 字段 | 默认值 / 兼容处理 |
|---|---|---|
| `user://display_settings.cfg`（`ConfigFile`） | `[display] window_mode` | `"windowed"`；非法值回退窗口化 |
| 同上 | `[display] resolution_width` / `resolution_height` | 项目原分辨率 `1920×1080`；非法或缺失值回退默认；仅接受设置界面列出的常规分辨率 |

- 显示设置**不写入任何游戏存档**，不进入 `SaveData`，不随存档槽位读写。
- `Scripts/Config/display_settings.gd` 是唯一读写入口：`load_default()` / `save()` / `apply()`。
- 主菜单启动时读取并应用；游戏设置界面修改后立即保存并应用，关闭界面、返回主菜单或重启后保持。
- 无头环境 `apply()` 返回 `false`，不伪造窗口设置成功。
- 首次启动无配置文件时，桌面足够大使用 `1920×1080`，否则取能完整放入桌面的最大常规分辨率。
- Godot 4 桌面端独占全屏使用显示器原生分辨率；若所选分辨率无法在全屏应用，设置界面显示实际窗口尺寸并提示，不假装切换成功。

## 35. Schema v20：百科人物发现进度（2026-12-05）

### 35.1 结构变化

| 位置 | 字段 | 默认值 / 旧存档处理 |
|---|---|---|
| 顶层 | `discovered_characters` | `Array[String]`，保存已发现 NPC 的稳定人物 ID（贵族 `lord_id`、头人 `elder_id`、要人 `notable_id`）；v20 新增。缺失或非数组时为空数组，旧存档全部按未发现处理，不自动解锁任何人物 |

### 35.2 写入与迁移规则

1. `CharacterDiscoveryManager` 是发现集合的唯一写入者；`WorldContext.to_save_data()` 调用其 `get_discovered_ids()`，读档调用 `load_from_dict()`，百科 UI 与对话入口只读取/触发统一入口。
2. 玩家本人不写入 `discovered_characters`：`is_discovered()` 对 `player_lord_id` 直接返回 true，平民开局玩家没有贵族 ID，不产生玩家词条。
3. 发现 ID 只使用稳定人物 ID，不使用节点名、数组下标或显示名；同一存档内重复发现幂等，读档不会重新触发首次发现日志或 TIPS。
4. 不同存档的发现集合相互独立；读取另一份存档时先清空再载入，不沿用上一存档的解锁进度。
5. 旧档迁移只把 `schema_version` 提升到 20，不补造发现记录；缺失字段读取为空数组，保存后写出空数组。

## 36. 城镇要人商队与城堡驻军市场（2026-12-05，Schema 仍为 v20）

### 36.1 结构变化

| 位置 | 字段 | 默认值 / 旧存档处理 |
|---|---|---|
| `parties[party_id]` | `party_kind = CARAVAN` | 旧存档无商队时不生成，读档后由 `TownCaravanManager.ensure_caravans()` 为每名存活城镇要人补建 |
| 同上 | `caravan_type` / `caravan_owner_notable_id` / `caravan_home_settlement_id` | 缺失时为 `TOWN_NOTABLE` / 空 / 空；按要人 ID 幂等关联，不重复生成 |
| 同上 | `caravan_target_item_id` / `caravan_trade_leg` / `caravan_trip_cost` / `caravan_trade_amount` | 缺失时为空 / `BUY` / 0 / 0；只恢复商队自身贸易状态 |
| 同上 | `caravan_total_purchase_cost` / `caravan_total_sales_revenue` / `caravan_trade_profit` | 缺失时为 0 / 0 / 0；累计贸易账目只记录，不发放给要人 |
| 同上 | `caravan_initial_gold` / `caravan_owner_family_id` | 缺失时为 0 / 空；家族商队字段仅预留，不创建家族商队 |
| `markets[settlement_id]` | 城堡市场库存 | 旧存档缺失城堡市场时由 `ensure_markets()` 按配置补入初始库存；已有库存不被重置 |

### 36.2 写入与迁移规则

1. `TownCaravanManager` 是商队生成、贸易阶段、目标、成本与累计利润的唯一写入者；资金只修改商队自身 `PartyData.gold`，不写要人、家族金库或玩家金币。
2. `PartyData.to_dict()` / `from_dict()` 持久化上述字段；读档缺失时使用安全默认值，不重建商队成员、不重掷姓名与资金。
3. 新世界与读档共用 `ensure_caravans()`：按 `caravan_owner_notable_id` 查找已有商队，已存在则保留位置、资金、货物、目标与利润；只有缺失时才补建，因此反复读档不会重复生成。
4. 城堡市场沿用通用 `MarketManager` / `MarketData` 存档结构，每座城堡独立库存；旧存档没有城堡市场数据时安全补建，城镇市场行为不变。
5. 家族商队仅预留 `CaravanType.FAMILY` 与 `caravan_owner_family_id`，本次不创建、不结算、不写入收益分配。
