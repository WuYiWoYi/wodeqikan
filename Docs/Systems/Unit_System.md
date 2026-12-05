# 士兵与角色系统

**核心数据：** `Scripts/Entities/Unit/unit_data.gd`、`Scripts/Config/unit_config.gd`
**核心逻辑：** `Scripts/Core/World/unit_manager.gd`、`Scripts/Core/Gameplay/stat_calculator.gd`
**战斗表现：** `Scripts/Systems/Combat/unit_actor.gd`、`unit_controller.gd`
**状态：** 数据层、三级兵种与工资、等级成长、消耗物品晋升、武器攻击距离、马匹骑乘状态、伤兵/俘虏/售出状态、部队查看 UI 待机动画、克制步兵步态、跃马式马腿动画、自由攻击、360°攻击、长矛前后摇与攻击后保持、实体碰撞、左右手武器独立层级、人物头部/头盔分离、满血隐藏生命条、临时部件美术、玩家家族外观与三级玩家角色完成；装备获取、正式头盔/盾牌美术与复杂状态机未实现

---

## 1. 设计目标

- 玩家角色、普通士兵、AI 士兵共用同一套 `UnitData` 与基础表现架构。
- 玩家与 AI 的差异只在“输入来源”和“决策来源”。
- 数据与场景节点分离：单位消失时，`UnitData` 仍然存在。

## 2. UnitData

| 字段 | 类型 | 说明 | 权威写入者 |
|---|---|---|---|
| `unit_id` | String | 唯一 ID，`UNIT_000001` | `UnitManager` |
| `config_id` | String | 兵种配置 ID | `UnitManager` |
| `display_name` | String | 士兵实例名称（兵种名 + 编号，如“民兵 01”） | `UnitManager` |
| `level` / `exp` | int | 经验等级与经验，持久化 | `UnitManager.add_exp()` |
| `wage` | int | 每日工资，持久化；创建时来自兵种等级，晋升时切换；上下马不变 | `UnitManager` |
| `max_hp` / `current_hp` | int | 生命值 | `UnitManager`（重算时只 clamp）；战斗期间由 `BattleManager` |
| `attack` | int | 攻击力缓存 | `StatCalculator` 经 `UnitManager` |
| `attack_interval` | float | 攻击间隔（秒） | 配置 |
| `move_speed` | float | 小场景移动速度（像素/秒） | 配置 + 等级成长 + 装备 |
| `attack_range` | float | 攻击距离（像素） | 配置 + 等级成长 + 装备 |
| `attack_type` | int | 攻击方式：`MELEE` / `RANGED`；由 WEAPON 的 `attack_type` 派生 | `StatCalculator` |
| `body_height` | float | 受击判定身高（像素）；弓/箭命中判定使用 | 配置 + 骑乘加成 |
| `projectile_texture_path` | String | 箭矢贴图路径；仅远程武器有效 | 装备配置 |
| `projectile_speed` | float | 箭矢飞行速度（像素/秒） | 装备配置 |
| `projectile_arc_height` | float | 箭矢抛物线视觉高度 | 装备配置 |
| `faction_id` | String | 所属阵营 | `UnitManager` |
| `status` | `Status` | `ACTIVE` / `WOUNDED` / `DEAD`；伤兵仍保留成员身份 | `BattleManager` / `UnitManager` |
| `current_party_id` | String | 当前所属部队 | `PartyManager` |
| `prisoner_owner_party_id` | String | 俘虏归属部队；非空表示被该部队关押 | `PartyManager` |
| `sold_to_settlement_id` | String | 已出售给的地点；非空表示退出玩家控制 | `PrisonerTradeManager` |
| `equipment` | Dictionary | 槽位字符串（`WEAPON` 等）→ 装备 ID | `UnitManager.equip_item()` / `unequip_slot()` |
| `is_mounted` | bool | 是否处于骑乘状态；由 `equipment` 是否存在 `MOUNT` 派生，不是独立兵种 | `UnitManager`（装备/重算时同步） |
| `is_player_character` | bool | 玩家角色身份（持久化）；与控制权无关 | 配置 / `UnitManager` |
| `is_mercenary` | bool | 雇佣兵身份（持久化）；`can_manage_equipment()` 据此返回 false | `MercenaryManager` 创建时 |
| `joined_at_game_time` | float | 加入队伍的世界时间 | `PartyManager` |
| `recruit_source` | String | 招募方式（村庄/任务等） | `PartyManager` |
| `recruit_settlement_id` | String | 招募地点 ID | `PartyManager` |
| `origin_faction_id` | String | 原始阵营 | `UnitManager` |
| `battles_participated` | int | 已结算战斗的累计参战场次；每场结算各 +1，持久化 | `BattleManager._settle_session()` |
| `kills` | int | 战斗中击杀敌方士兵的累计数；结算时累加本场击杀，持久化 | `BattleManager._settle_session()` |

## 3. 静态配置与运行时实例

- `UnitConfig`（`.tres`）：兵种模板，只读。
- `UnitData`（`RefCounted`）：单个士兵的持久化状态。
- `UnitData.config_id` 只引用配置，不复制整份配置。
- 最终属性 = 等级基础属性 + 装备加成 + 其他加成。
- 最终属性可以缓存在 `UnitData` 中，但必须能通过 `StatCalculator` 重算。
- 不允许把最终属性写回 `UnitConfig`。

### 3.1 三级兵种与示例配置

士兵按训练程度分为三级，与是否骑马无关：

| tier | 定位 | 基础攻击 | 基础生命 | 每日工资 |
|---:|---|---:|---:|---:|
| 1 | 一般部队 | 10 | 50 | 1 |
| 2 | 受过训练的军士 | 20 | 100 | 3 |
| 3 | 训练有素的小贵族 | 25 | 180 | 7 |

| 文件 | `config_id` | 名称 | tier | HP | 攻击 | 攻击间隔 | 移速 | 射程 | 工资 |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| `Data/Units/infantry_militia.tres` | `infantry_militia` | 民兵 | 1 | 50 | 10 | 1.2 | 60 | 20 | 1 |
| `Data/Units/infantry_trained.tres` | `infantry_trained` | 职业步兵 | 2 | 100 | 20 | 1.0 | 55 | 20 | 3 |
| `Data/Units/infantry_veteran.tres` | `infantry_veteran` | 小贵族 | 3 | 180 | 25 | 1.0 | 55 | 20 | 7 |
| `Data/Units/player_hero.tres` | `player_hero` | 玩家角色 | 1 | 80 | 10 | 0.8 | 75 | 30 | 0 |

- 雇佣兵工资单独由 `mercenary_*.tres` 配置：tier 2 统一 4，无赖骑士（tier 3）为 9；详见 [Mercenary_System.md](Mercenary_System.md)。

- `tier` 与 `level` 是两个维度：tier 决定基础值与工资，level 决定经验成长。
- 骑马只改变 MOUNT 装备状态与移速/移动攻击加成，不改变 tier、基础 HP、基础攻击或工资。
- 晋升链路：民兵 → 职业步兵 → 小贵族；晋升字段见 `UnitConfig.promotion_*`。

### 3.1.1 玩家角色

- 玩家角色是一个普通 `UnitData`，由 `UnitConfig.is_player_character` 标记身份。
- 与普通士兵共用 `UnitManager`、`StatCalculator`、等级/经验、装备、HP 与战斗伤害规则。
- `is_player_character` 持久化；旧存档缺失时默认 false。
- “玩家角色身份”与“当前控制权”分离：
  - 身份由 `is_player_character` 表示；
  - 当前控制权由 `BattleScene._controlled_unit_id` 运行时表示，可切换到其他存活友军。
- 新游戏玩家部队：5 民兵 + 6 职业步兵（其中 4 名装备马匹）+ 3 弓箭手 + 1 玩家角色，共 15 人；玩家角色最后加入。人数由 `WorldInitializer` 的玩家编制常量集中配置。
- 骑乘职业步兵仍然使用 `infantry_trained` 配置，不新增骑兵 `config_id`；其 `is_mounted` 只表示 MOUNT 装备状态。
- `UnitController` 同时支持 AI 与玩家控制模式；玩家控制不影响 UnitData 本身。
- 阶段 7 起玩家角色配置为三级：`base_max_hp = 180`、`base_attack = 25`、`daily_wage = 0`；不装备默认武器，最终属性保持 180/25。
- 玩家角色使用玩家家族 `FAMILY_PLAYER` 的旗帜/罩袍/缨饰/长矛美术；家族只影响外观，不改变阵营或控制权。
- 玩家角色与玩家领主是两个独立 ID：`UnitData.unit_id` vs `LordData.lord_id`，不可互相替代。
- 招募得到的采邑单位与冒险者同样走 `UnitManager.create_unit()`；骑乘采邑通过真实 `MOUNT` 装备表示。

### 3.2 最终属性计算（阶段 3 Step 3）

`StatCalculator` 是运行时属性的唯一计算入口：

```text
最终 HP / 攻击 / 移速 =
    兵种基础值
    + (当前等级 - 1) × 每级成长值
    + 所有已装备物品的对应加成

基础射程 =
    若 WEAPON 装备的 weapon_attack_range > 0：
        武器攻击距离
    否则：兵种 attack_range
最终射程 = 基础射程 + 等级成长 + 所有装备 attack_range_bonus

最终攻击间隔 = 兵种基础攻击间隔（本次不接入装备或百分比加成）

骑乘移动攻击加成 =
    若 is_mounted 且正在移动：
        clamp(floor((最终 move_speed - 60) × 0.1), 0, 5)
    否则 0

单次攻击力 = max(1, attack + 骑乘移动攻击加成)
```

- 加成集中配置在 `StatCalculator`：`MOUNT_CHARGE_SPEED_THRESHOLD = 60`、`MOUNT_CHARGE_ATTACK_PER_SPEED = 0.1`、`MOUNT_CHARGE_MAX_BONUS = 5`。
- 使用 `UnitData.move_speed`（已包含装备与等级成长）而不是重新读取配置基础值。
- 停止移动时调用方传 `is_moving = false`，加成立即为 0；步兵即使移动也永远为 0。
- `compute_effective_attack(unit, is_moving)` 是玩家与 AI 共用的攻击力入口。

- `compute_final_stats(unit, config, equipment_configs = {})`：
  - `equipment_configs` 为 `{ equipment_id: EquipmentConfig }`，由 `UnitManager` 传入。
  - 等级被钳制在 `1..max_level`，超过上限的旧存档等级不会继续放大属性。
  - 缺失或槽位不匹配的装备被忽略；`UnitManager` 会在重算前上报并清理无效引用。
- `apply_to_unit(unit, config, equipment_configs = {})` 写入属性缓存，只对 `current_hp` 做上限 clamp，不重置当前生命。
- `UnitManager.create_unit()` 调用 `apply_to_unit()` 后显式设置 `current_hp = max_hp`，并清空 `current_party_id`。

HP 安全规则：

| 场景 | 结果 |
|---|---|
| 当前 HP 20 / 上限 30，升级后上限 35 | 当前 HP 仍为 20 |
| 当前 HP 38 / 上限 40，卸下装备后上限 30 | 当前 HP clamp 为 30 |
| 新建单位 | 显式设置为满血（唯一会自动回满的入口） |

### 3.3 战斗经验等级（五级制）

“战斗经验”指 `UnitData.level` / `exp` 的经验成长，不是兵种等级 `UnitConfig.tier`，也不是职业或装备等级。两者相互独立：经验升级不改变 tier、工资或晋升目标。

等级、名称、经验门槛与生命加成统一由 `CombatExperience`（`Scripts/Core/Gameplay/combat_experience.gd`）维护：

| 等级 | 显示名称 | 升到下一级所需经验 | 累计最大 HP 加成（相对新兵） |
|---:|---|---:|---:|
| 1 | 新兵 | 100 | +0 |
| 2 | 普通士兵 | 300 | +5 |
| 3 | 老兵 | 500 | +15 |
| 4 | 精锐 | 1000 | +30 |
| 5 | 百战精锐 | —（上限） | +50 |

- `UnitConfig.max_level` 为 5；`base_exp_to_next_level` / `exp_growth_per_level` 保留为兼容字段，但当前阈值不再由它们计算。
- 经验按“当前等级阶段”扣除；升一级后保留溢出经验，例如 1 级持有 450 经验会升到 3 级并保留 150。
- 达到 5 级后停止升级，经验归零，不再累积无效经验。
- 升级后由 `UnitManager` 立即调用 `StatCalculator` 重算；最大 HP 提升，当前 HP 保留绝对值，不自动回满。
- 生命加成只按当前经验等级派生，不累加写入 `UnitData.max_hp` 存档字段。读档、装备变化或反复重算都只会得到同一结果，不会重复叠加。
- 目前只实现最大 HP 成长；攻击、防御、移速与跨 tier 晋升数值保持现有配置，不随战斗经验改变。
- 士兵详情显示“战斗经验称号（EXP：当前/下一级门槛）”，例如“老兵（EXP：100/300）”，门槛由 `UnitConfig.exp_to_next_level()` 提供；满级显示“已满级”。士兵列表只显示战斗经验称号，不显示数值等级或内部 ID。
- 兵种等级与战斗经验等级分开展示：详情同时显示“兵种名称（兵种等级）”，列表第一行显示“姓名 - 兵种”。

履历记录：

- 所有招募入口（采邑征召、冒险者招募、酒馆雇佣兵、城堡驻军创建）统一调用 `UnitData.record_initial_recruitment(game_time, source, settlement_id, origin_faction)`，记录首次加入的世界时间、来源、地点与原阵营。
- 该方法在已有 `joined_at_game_time`、`recruit_source` 或 `recruit_settlement_id` 时保持原值；转队、调入驻军再调回或重新加入不会覆盖原始首次加入记录。
- 各入口不得自行写入不同的履历字段；新增招募方式必须复用同一初始化入口。

履历战斗统计：

- `battles_participated` 在 `BattleManager.finish_battle()` → `_settle_session()` 中按每个参战单位各累加一次；同一会话重复结算会被拒绝，不重复计数。`ABORTED`（战斗场景加载失败/无效会话清理）不计入，避免未实际交战的单位被统计。
- `kills` 由 `BattleUnitState.kills` 在本场战斗内向敌方目标造成致死伤害时 +1，结算时一次性累加到 `UnitData.kills`；敌我关系按战斗侧判断，同侧友军与环境伤害不归属个人。击杀统计不写入经验或其它战斗规则。
- 旧存档缺少这两个字段时默认 0；履历有记录的项目正常展示，缺失项目省略，完全没有记录时显示“暂无记录”，不推断或伪造历史。

属性表示例（攻击不随经验等级成长）：

| 兵种（tier） | 基础 HP / 攻击 | 1 级 | 2 级 | 3 级 | 4 级 | 5 级 |
|---|---|---:|---:|---:|---:|---:|
| 民兵（tier 1） | 50 / 10 | 50 / 10 | 55 / 10 | 65 / 10 | 80 / 10 | 100 / 10 |
| 职业步兵（tier 2） | 100 / 20 | 100 / 20 | 105 / 20 | 115 / 20 | 130 / 20 | 150 / 20 |
| 小贵族（tier 3） | 180 / 25 | 180 / 25 | 185 / 25 | 195 / 25 | 210 / 25 | 230 / 25 |

### 3.4 经验来源与升级规则

- 统一入口：`UnitManager.add_exp(unit_id, amount) -> bool`。
- 单位不存在、`amount <= 0`、兵种配置未注册或已满级时返回 `false`，不修改数据。
- 一次增加可触发多次升级，逐级扣除经验。
- 升级后自动重算最终属性；当前 HP 保留绝对值，不自动回满。

战斗内经验来源：

| 事件 | 经验归宿 | 经验值 |
|---|---|---:|
| 对敌方造成一次有效伤害（HP 实际减少） | 实际攻击者本人 | +1 |
| 该次伤害使敌人 HP 归零（击杀） | 实际攻击者本人 | 额外 +10（合计 +11） |
| 未命中、0 伤害、目标已死亡 | 不发放 | 0 |

- 近战与远程共用同一结算点：`UnitController.apply_damage(amount, source)`。
- 每名士兵独立持有经验；玩家与 NPC 士兵使用完全相同的规则。
- 同一敌人死亡后再次受到伤害会被拒绝，因此击杀经验不会重复发放。
- 既有战后存活/获胜经验仍保留，通过同一 `add_exp()` 入口写回。
- 旧存档（Schema v7 及更早）的 1–10 级在读取时按 `ceil(old_level / 2)` 折算为 1–5 级，溢出经验保留并由 `normalize_combat_progression()` 补升级。

### 3.5 装备规则

- 槽位：`WEAPON` / `OFFHAND` / `HEAD` / `BODY` / `MOUNT`，每个槽位最多一件。
- `UnitData.equipment` 的键统一为槽位字符串，值为 `EquipmentConfig.equipment_id`。
- 空槽位不存在于字典中，不保存空字符串。
- WEAPON 可配置 `weapon_attack_range`；>0 时覆盖 UnitConfig 基础攻击距离，0 表示不覆盖。
- 装备操作必须先通过：单位存在、装备配置已注册、槽位合法、槽位与配置匹配。
- 同槽位装备直接替换；任意校验失败不产生部分修改。
- `default_equipment` 在创建单位时逐条校验，非法条目报告错误并丢弃，不进入 `UnitData`。
- WEAPON 还可配置 `attack_type`（`MELEE` / `RANGED`）、`attack_interval_override`、`projectile_texture_path`、`projectile_speed`、`projectile_arc_height`。远程武器要求 `projectile_speed > 0`、`projectile_arc_height >= 0`、`attack_interval_override > 0`，否则 `validate()` 失败。
- 攻击方式由武器派生，不按兵种名/`unit_class` 分支：`StatCalculator` 把武器 `attack_type` 写入 `UnitData.attack_type`，战斗逻辑只读取 `UnitData.is_ranged_attacker()`。空手或未装备武器时保持 `MELEE`。
- 数据层使用 `equip_item()` / `unequip_slot()` 与持有者版本 `equip_item_from_holder()` / `unequip_slot_to_holder()`。
- 部队详情面板已提供普通士兵的逐槽位换装/卸下与 MOUNT 管理；装备只从玩法背包读取。
- 雇佣兵（`is_mercenary = true`）不能更换装备或坐骑：UI 隐藏管理区并显示锁定说明，所有 `UnitManager` 写入接口也会拒绝。普通招募与封地征召士兵不受限制。详见 [Mercenary_System.md](Mercenary_System.md) 第 7 节。
- 村庄贵族冒险者候选人在招募前不属于仓储，使用 `UnitManager.equip_detached_mount()` 装备真实马匹实例；该入口只接受未注册单位，避免绕过正式装备写入口。招募后单位由仓储持有，后续装备变化仍走 `equip_item()` / `equip_mount_instance()`。
- 本次不实现品质、耐久、随机词条、职业限制与装备获取（商店/掉落）。
- 装备视觉字段（`EquipmentConfig`）：
  - `visual_texture_path`：可选贴图；空路径表示使用槽位默认表现。
  - `visual_layer`：可选层级覆盖；0 表示槽位默认（右手 `-10` / 左手 `-45` / 头盔 `-35`）。
  - `visual_anchor`：可选素材锚点；`(-1,-1)` 使用默认锚点。
  - `UnitVisual.setup(unit, {slot_name: EquipmentConfig})` 读取对应槽位；缺少配置时：
    - 右手保持默认长矛；
    - 无头盔部件，只显示人物头部；
    - 无左手武器。
  - 当前 `helmet_iron_01` / `shield_wood_01` 尚无正式贴图，路径为空；接口已完成，填充 `.tres` 的 `visual_texture_path` 后即可显示。

示例装备（`Data/Equipment/*.tres`，仅数据层测试）：

| ID | 名称 | 槽位 | 加成 |
|---|---|---|---|
| `weapon_sword_01` | 铁剑 | WEAPON | 攻击 +2；攻击距离 14 |
| `shield_wood_01` | 木盾 | OFFHAND | 最大 HP +5 |
| `helmet_iron_01` | 铁盔 | HEAD | 最大 HP +3 |
| `armor_leather_01` | 皮甲 | BODY | 最大 HP +8 |
| `mount_horse_01` | 普通战马 | MOUNT | 移速 +25 |
| `weapon_bow_01` | 猎弓 | WEAPON | 攻击距离 360；攻击间隔固定 3 秒；远程箭矢 |

### 3.5.1 马匹与骑乘状态

- **骑兵不是独立兵种。** 普通士兵装备 `MOUNT` 后进入骑乘状态；卸下后恢复步兵状态。
- `is_mounted` 由 `UnitData.equipment["MOUNT"]` 派生，不允许与装备数据不一致。`UnitConfig.is_mounted` 仅保留为旧数据提示，不能单独创建骑兵。
- 经济路径：`UnitManager.equip_mount(unit_id, equipment_id, profile)` 从 `PlayerProfile` 消耗 1 匹马；`unequip_mount(unit_id, profile)` 把同一 `MountInstanceData`（实例 ID、外观、装备 ID 不变）原样返还库存。
- 部队面板士兵详情提供坐骑装备/卸下入口：未骑乘时从背包选择具体马匹调用 `equip_mount_instance()`，已骑乘时调用 `unequip_mount()`，同一实例在背包与士兵间唯一归属。俘虏与雇佣兵按钮禁用，数据层仍会二次拒绝。
- 库存不足、装备不是 MOUNT、单位已装备同一匹马时失败且不修改数据；替换坐骑时旧坐骑返还库存。
- 同一匹马以库存数量表示，装备时会从库存扣除，因此不会被多个单位同时使用。
- 数据层 `equip_item()` / `unequip_slot()` 仍可操作 MOUNT 槽（测试/内部使用），同样会同步 `is_mounted`。
- 骑乘不改变 tier、工资、职业、等级、经验、身份、基础 HP 与基础攻击；移速和移动攻击加成由 `StatCalculator` 统一计算。
- 旧存档没有 MOUNT 装备时，即使 `is_mounted` 标记为 true 也按步兵处理。
- 当前没有马匹品质、耐久、品种、冲锋方向/碰撞与骑枪机制。

### 3.6 静态配置注册

- `WorldContext.register_static_configs()` 扫描 `Data/Units/`、`Data/Equipment/` 与 `Data/Items/` 下的 `.tres`。
- 新游戏与读档都在 `WorldContext._ready()` 完成注册；重复调用幂等。
- `UnitManager.register_unit_config()` / `register_equipment_config()` 使用 ID 唯一索引，重复 ID 拒绝覆盖。
- Resource 不进入存档，也不在属性计算时反复从磁盘加载。
- `StatCalculator` 不直接访问资源、场景节点或 UI。

### 3.7 UnitManager 数据接口

| 接口 | 作用 |
|---|---|
| `get_unit(unit_id)` | 查询单位 |
| `get_all_units()` | 查询全部单位 |
| `get_unit_config(config_id)` | 查询兵种配置 |
| `get_equipment_config(equipment_id)` | 查询装备配置 |
| `add_exp(unit_id, amount)` | 增加经验并处理升级 |
| `equip_item(unit_id, equipment_id)` | 装备物品（同槽位替换），同步骑乘状态 |
| `unequip_slot(unit_id, slot)` | 卸下指定槽位装备，同步骑乘状态 |
| `equip_mount(unit_id, equipment_id, profile)` | 从物品栏消耗 1 匹马并装备到 MOUNT |
| `unequip_mount(unit_id, profile)` | 卸下 MOUNT 并把马匹返还物品栏 |
| `promote_tier(unit_id, profile)` | 消耗晋升物品，切换更高 tier 配置；保留等级/经验/装备 |
| `recalculate_stats(unit_id)` | 重算最终属性，只 clamp 当前 HP |
| `recalculate_all_stats()` | 读档后重算全部单位，返回失败描述 |
| `get_exp_to_next_level(unit_id)` | 查询升级所需经验（供 UI 使用） |

### 3.8 UnitManager 数据安全规则

- 每个 `UnitData` 是独立实例，ID 由 `IdGenerator` 生成。
- `add_unit()` 遇到已存在 ID 时拒绝注册并返回空字符串，不覆盖原单位。
- `remove_unit()` 在 `current_party_id` 非空时拒绝删除；必须先经 `PartyManager.remove_member()`。
- `remove_unit()` 成功返回 `true`，单位不存在或仍被部队引用返回 `false`。
- `load_from_dict()` 遇到重复单位 ID 时报告错误并跳过后续记录，避免静默覆盖。
- 单位归属只由 `PartyManager` 写入；`UnitManager` 不修改 `PartyData`。

### 3.9 弓箭手与远程武器（阶段 6 后续）

- 弓箭手不是独立 Actor/Controller：使用 `UnitConfig` / `UnitData` / `UnitManager` / `UnitActor` / `UnitController`，可否远程完全由 WEAPON 的 `attack_type` 决定。
- 三级弓箭手配置（`Data/Units/archer_*.tres`）：

| 配置 ID | 等级 | 攻击 / 生命 | 移速 | 工资 | 晋升目标 |
|---|---|---|---|---|---|
| `archer_militia` | 1 | 10 / 50 | 60 | 2 | `archer_trained` |
| `archer_trained` | 2 | 20 / 100 | 55 | 5 | `archer_veteran` |
| `archer_veteran` | 3 | 25 / 180 | 55 | 10 | 满级 |

- 三个配置的 `unit_class = RANGED`，`body_height = 48`，默认装备 `{"WEAPON": "weapon_bow_01"}`。
- `UnitConfig.body_height` 必须 > 0；`StatCalculator` 在基础身高上叠加骑乘加成（`MOUNTED_BODY_HEIGHT_BONUS = 18`）。
- `attack_interval` 由 `EquipmentConfig.attack_interval_override` 覆盖为 3 秒；玩家接管弓箭手时同样使用该间隔，不沿用原英雄的长矛冷却。
- 属性、等级、经验、工资、晋升、装备与存档走与近战兵完全相同的链路；没有弓箭手专属存档字段。

## 4. 表现层

### 4.1 当前实现：人物/马匹分组 + 统一组合

战斗场景使用 `art/我的骑砍临时美术/` 中实际存在的 48×96 PNG 部件，尚未替换为正式美术：

| 节点/类 | 职责 |
|---|---|
| `PartVisual`（Node2D） | 通用部件管理：贴图加载、Sprite2D 创建、命名、整体朝向、缺失素材一次性警告 |
| `HumanVisual`（PartVisual） | 人物影子、左右腿、身体、罩袍、头部、头盔、缨饰、左右手武器枢轴与右手攻击动画 |
| `HorseVisual`（PartVisual） | 骑马影子、四条独立马腿、马身、马鞍、马头 |
| `UnitVisual`（Node2D） | 统一组合 HumanVisual + HorseVisual，读取 UnitData 的阵营/骑乘状态与装备视觉配置 |
| `VisualLayers` | 跨人物/马匹组的最终 z 层级集中配置 |
| `UnitHealthBar`（Node2D） | 独立头顶生命条；满血/死亡隐藏，受伤显示 |
| `UnitActor`（Node2D） | 持有 UnitVisual、名称 Label 与 UnitHealthBar，绘制选中圈与攻击闪光 |
| `UnitController`（RefCounted） | AI 移动/索敌/攻击，或玩家 WASD/左键控制；队形槽位、局部避让、受伤与死亡 |

- 人物与马匹贴图分别管理，但两个组都是 `UnitVisual` 的直接子节点（z_index = 0），因此 `VisualLayers` 的相对 z 可以跨组形成最终遮挡。
- `UnitActor.z_index = 200`，高于战场背景；部件使用相对负 z，实际 canvas z = `200 + 部件 z`。这是避免“只有血条/名称/选中圈、没有士兵本体”的关键。
- 人体双腿始终创建，不因骑乘状态隐藏或删除；骑乘时由马身/马鞍按层级自然遮挡。
- 四条马腿是四个独立 Sprite2D（马前腿 1/2、马后退 1/2），可独立调整。
- 人物影子/骑马影子互斥：步行显示 `FootShadow`，骑乘显示 `MountShadow`；马匹表现组整体按骑乘状态显隐。
- 当前 `art/` 没有独立缨饰/独立罩袍贴图。罩袍层复用身体贴图的蓝色区域，由 `Shaders/faction_tabard.gdshader` 按阵营着色；`Plume` 保留独立插槽，路径为空或素材缺失时不显示。
- 任何部件缺失都只跳过该 Sprite2D；同一部件/路径只警告一次，不影响其他部件、单位创建、属性、碰撞、攻击范围与移动。
- `UnitActor` 不修改 `UnitData.current_hp`，只读取静态属性与 `BattleUnitState.battle_hp`。
- 死亡时 `UnitActor` 被场景移除，`BattleUnitState` 保留到 `BattleManager` 结算。

### 4.2 最终可见性层级

`VisualLayers` 按“越靠前数值越大”集中定义，人物/马匹组共用：

| 顺序（前→后） | 部件 | z |
|---:|---|---:|
| 1 | 右手武器（长矛枢轴） | -10 |
| 2 | 马头 | -20 |
| 3 | 缨饰（有素材时） | -30 |
| 4 | 头盔（有素材时） | -35 |
| 5 | 人头部 | -40 |
| 6 | 左手武器（盾牌等，有素材时） | -45 |
| 7 | 人身体 | -50 |
| 7.1 | 阵营罩袍层（紧贴身体前方） | -49 |
| 8 | 人右腿 | -60 |
| 9 | 马鞍 | -69 |
| 10 | 四条马腿（独立，位于马身之前） | -71 |
| 11 | 马身体 | -72 |
| 12 | 人左腿 | -80 |
| 13 | 人物影子 / 骑马影子（互斥） | -99 |

- 左右手武器使用独立层级，不能共用一个 z 值。
- 左手武器低于马头，骑兵不会用盾牌遮住马头。
- 头盔在人头之前，但不替代 Head 节点；未装备时只创建 Head。

```text
UnitActor (Node2D)
├── UnitVisual (Node2D)
│   ├── HumanVisual (Node2D, 骑乘时 position.y = -15)
│   │   ├── FootShadow
│   │   ├── LegLeft / LegRight
│   │   └── UpperBody (Node2D, 待机/跑动起伏与轻微倾斜)
│   │       ├── Body
│   │       ├── Tabard
│   │       ├── WeaponPivot → Weapon（右手）
│   │       ├── LeftHandWeaponPivot → LeftHandWeapon（有素材时）
│   │       ├── Head
│   │       ├── Helmet（有素材时）
│   │       └── Plume（素材存在时）
│   └── HorseVisual (Node2D, 仅骑乘时 visible)
│       ├── MountShadow
│       ├── MountLegFront / MountLegFront2
│       ├── MountLegBack / MountLegBack2
│       └── HorseBodyRig (Node2D, 马身/马鞍/马头一起起伏)
│           ├── MountBody
│           ├── MountSaddle
│           └── MountHead
├── NameLabel（仅玩家当前控制的单位显示）
└── HealthBar（UnitHealthBar，满血/死亡隐藏）
```

- 本阶段按需求把四条马腿移到马身体之前；马鞍保持原层级，人马其他部件关系不变。
- 马鞍与罩袍未在设计表单列：马鞍在马腿/马身之前，罩袍紧贴人身体前方。
- 名称与生命条是独立节点；选中圈由 `UnitActor` 绘制在部件之上。
- `UnitActor.set_controlled()` 同步 `NameLabel.visible`：当前控制单位显示名称，其他普通士兵隐藏；切换控制或死亡转移时即时更新。
- `HealthBar` 满血时隐藏，受伤时显示；隐藏名称不会隐藏生命条，二者互不影响。

### 4.3 骑乘偏移

- 骑乘时 `HumanVisual.position.y = -15`、`position.x = +3`，人物身体、头部、双腿、武器、缨饰和人物影子整体上移并右移 3 像素。
- 该 3 像素是在已完成的 15 像素上移基础上的追加偏移，不是从原始位置重新计算。
- `HorseVisual.position` 保持 0；马匹自身位置、动画与步行状态均不受影响。
- `UnitActor` 的世界坐标、碰撞、攻击距离、移动和队形位置完全不变。
- 步行时人物偏移恢复为 0，马匹组隐藏，人物影子显示。
- 状态切换由 `UnitVisual.set_mounted()` 原地更新显隐和偏移，不重建节点，避免跳位/闪烁。
- `UnitActor` 每帧对比 `UnitData.is_mounted` 与表现状态；装备/卸下马匹后自动切换，战斗中不会残留马匹组或错误偏移。

### 4.3.1 待机/跑动动画

`UnitActor` 根据**实际位移速度**判断视觉状态：

- 速度达到 `8 px/s` 进入跑动；停止后保留 `0.12s` 缓冲再回待机。
- `UnitVisual` 维护共享的 idle/run 时间轴，并以 `0.18s` 平滑混合，避免待机/跑动瞬间切换。
- 人物：
  - `UpperBody` 独立节点负责身体/头部/罩袍/武器的起伏与轻微倾斜；
  - 待机起伏幅度 `0.8`、周期 `2.4s`；跑动幅度 `2.2`、周期 `0.5s`；
  - 头部跟随身体，并有独立微摆：待机 `0.015 rad`、跑动 `0.006 rad`；
  - 武器独立摇摆：待机 `0.02 rad`、跑动 `0.055 rad`；
  - 双腿挂载在 `UpperBody` 下，先继承身体整体位移/旋转，再叠加自身局部步态；不再作为与身体并列的独立动画层。
  - 跑动时左右腿使用同一振幅、相反相位的水平步态（`RUN_LEG_SWING_X = 0.2 px`，相位差 π），抬脚 `RUN_LEG_LIFT_Y = 0 px`、局部旋转 `0.005 rad`；腿部只保留极小辅助动作。
  - 腿部旋转中心累计向下移动 `LEG_PIVOT_DROP_Y = 6.0 px`：实际历史只应用过上一轮 3 px，本轮再 +3 px，因此实际累计为 6 px 而非 9 px。`PartVisual.lower_part_pivot()` 将 Sprite `offset.y` 减少 6、节点基础位置 y 增加 6，可见位置保持不变；动画位置以 `LEG_REST_POSITION = (0, 6)` 为基准；
  - 待机时双腿平滑回到默认位置；人物影子不参与动画。
- 马匹（整体跃动为主，跃马式四肢辅助）：
  - `HorseBodyRig` 负责马身/马鞍/马头一起起伏；待机幅度 `0.9`、周期 `2.4s`；跑动幅度 `4.2`（由 `5.6` 下调，保留跃动但降低整体上下波动）、周期 `0.50s`；
  - 伸展阶段马身整体向上跃起，收缩阶段向下回落；同时产生前后俯仰 `0.028 rad`、横向拉伸 `2.8%`、纵向压缩 `1.2%`，避免橡皮式过度缩放；
  - 四条马腿挂载在 `HorseBodyRig` 下，先继承马身的整体跃动/俯仰/缩放，再叠加组内局部动作；
  - 两只前腿作为一组同步向前伸展，两只后腿作为一组同步向后伸展；随后两组同时收缩。组内保留 `0.12 rad` 极小错位；
  - 马腿局部前后伸展 `0.6 px`、旋转 `0.02 rad`，上下位移 `0 px`；比上一版更明显，但仍只做辅助表现；待机时前后位移归零；
  - 四条马腿的旋转中心累计向下移动 `LEG_PIVOT_DROP_Y = 9.0 px`（3 px + 3 px + 3 px），左右前腿规则一致、左右后腿规则一致；动画位置以 y=9 为基准，可见位置不变；
  - 马头随身体起伏，独立摆动 `0.040 rad`、独立起伏 `0.55 px`，不超过身体整体运动；待机保留原有呼吸与摆头；
  - 骑马影子：不改变资源、层级与位置；马身抬高时按抬升比例轻微缩小（最多 `4%`）并变淡（最多 `15%`），回落时恢复。使用平滑的 body offset 驱动，不产生跳动/闪烁。
  - 人物与马匹周期同步，骑手整体跟随马身垂直偏移。
- 挂载关系：人物双腿是 `UpperBody` 的子节点，马腿是 `HorseBodyRig` 的子节点；两个父节点 `z_index = 0`，因此现有 `VisualLayers` 的最终遮挡关系不变。每帧先设置父级整体变换，再设置腿部局部变换，不做 Transform 累加。
- 骑手跟随：`UnitVisual` 先推进 `HorseVisual`，再把 `get_body_offset_y()` 传给 `HumanVisual.update_locomotion()`；骑乘人物整体 `y = -15 + 马身偏移`，上半身只保留 `20%` 的独立起伏，避免双重弹跳。骑手不跟随马身的缩放/俯仰，只跟随主要垂直跃动。
- 攻击优先：前摇/戳击阶段由攻击动画控制武器旋转与前后位移；攻击后的保持阶段也不应用待机/跑动主角度，只允许在恢复完成后回到轻微摇摆。
- 人物与马匹使用同一共享时间轴，骑乘时动作协调。

### 4.4 视角、朝向与长矛旋转

- 小场景为横版侧视 + 纵深移动，按 `position.y` 进行 Y 排序。
- 默认朝左；朝右时对 `HumanVisual` / `HorseVisual` 整体设置 `scale.x = -1`，不是逐 Sprite 翻转，保证部件相对位置和武器枢轴不偏移。
- 长矛实际贴图为 48×96，设计原点左下角：
  - 长矛自身枢轴 `(24,18)` → 素材左上角坐标 `(24,78)`。
  - 设计稿身体锚点 `(33,18)`（左下角原点）映射到当前 48×96 身体画布：`(33-24, 78-92) = (9,-14)`。
  - `HumanVisual` 用独立的 `WeaponPivot` 放在 `(9,-14)`；长矛 Sprite 的 `offset = (-24,-78)`，使枢轴像素正好落在枢轴节点原点。
  - 枢轴与长矛都在 HumanVisual 内，骑乘 15 像素偏移同时作用于两者，相对锚点不变。
- 长矛动画参数集中在 `HumanVisual`：
  - 待机角度 `0`；攻击目标角度由 `UnitController` 提供的世界攻击方向换算到人物局部：
    - 朝左基准下左 `-PI/2`、右 `+PI/2`、上 `0`、下 `PI`，斜向按 `atan2(local.x, -local.y)` 计算。
    - 朝右时人物整体 `scale.x = -1`，局部方向先镜像，旋转后矛尖仍指向世界攻击方向。
  - 前摇 `0.14s`：沿攻击方向的反方向后移 `2.5 px`，同时旋转到攻击角度（例如向左攻击先向右后移）；
  - 戳击 `0.14s`：沿攻击方向前伸 `6.0 px`；任意 360°方向（含斜向）都由局部攻击方向计算前后位移；
  - 攻击后保持 `4.0s`（`SPEAR_POST_ATTACK_HOLD_TIME`，配置范围 3–5 秒）→ 平滑恢复 `0.35s`，位置与旋转同时回到握持锚点；
  - 只有前摇/戳击阶段锁定人物朝向；攻击后保持阶段允许移动与转身，移动动画不会覆盖长矛主角度或前伸位置。
- 伤害仍即时结算；动画不产生伤害、不改变冷却、攻击范围或攻击力。
- 连续攻击可在动画任意阶段（包括保持阶段）重新触发；新攻击立即衔接并重新计算保持时间，不要求先回到竖直。
- 当前没有受击硬直、正式命中动画与正式资源；腿部行走动画为程序化步态。

### 4.5 大地图部队预览

`UnitDetailPanel` 在士兵详情中增加独立 `SubViewport` 预览：

- 复用 `UnitVisual`，按选中 `UnitData` 的真实骑乘状态与阵营生成外观。
- 预览不创建 `UnitData`、不进入 BattleScene、不参与 AI/碰撞/攻击/移动，不修改装备、HP、库存或存档。
- `SubViewport` 透明背景 + 面板背景；选中士兵切换时复用同一个预览节点并重建部件，旧部件由 `clear_parts()` 释放。
- 步兵显示人物影子；骑兵显示骑马影子、四条马腿、马身/马鞍与上移 15 像素、右移 3 像素的人物。
- 详情面板不显示“美术预览”标题；在不改变预览区域尺寸与面板总高度的前提下，提高预览缩放比例并下移脚底锚点，使图片明显放大。
- 预览保持宽高比例，不拉伸、不裁切人物头部；马匹较宽时仍使用同一视口。
- `UnitDetailPanel._process()` 直接调用同一个 `UnitVisual.update_locomotion(delta, false)`，复用战斗待机动画；不建立第二套 UI 动画系统。
- 切换预览对象时调用 `UnitVisual.reset_locomotion()`，从干净的待机相位开始；面板不可见时提前返回，不推进高频动画更新。
- `SubViewport` 使用 `UPDATE_WHEN_VISIBLE`；反复切换只重建部件，不累积预览节点。

### 4.6 阴影

- 阴影独立于单位身体，跟随地面位置。
- 步行使用人物影子，骑乘使用骑马影子；两者互斥。
- 阴影不参与攻击判定。

## 5. UnitController

### 5.0 当前实现

- AI 每 `0.3` 秒重新评估目标（1000 像素内）；已在有效攻击区域内时不因重新索敌打断攻击。
- AI 行为状态：`SEEK`（无目标）→ `APPROACH`（区域外继续接近）→ `ATTACK`（区域内，冷却中保持位置）；目标死亡/失效回到 `SEEK`。
- 攻击有效性统一由 `CombatRules` 判断：存活、敌对战斗侧、冷却结束、目标在**沿攻击方向旋转的矩形**内。
  - 矩形前向长度 = 最终 `attack_range` + 2×身体半径(26) + 武器向前加成(6)；横向半宽 22。
  - 攻击者背后的目标永远排除；矩形外的目标不被命中。
  - 玩家攻击方向来自鼠标世界坐标；AI 方向来自攻击者→当前目标。
- 每次攻击最多命中一个目标；矩形内多个目标由玩家按点击位置、AI 按当前目标选择一个。
- 伤害 = `StatCalculator.compute_effective_attack(unit, is_moving)`，包含骑乘移动加成；只写入选中目标 `BattleUnitState.battle_hp`。
- 攻击冷却属于攻击者。多名单位可以同时攻击同一目标，伤害逐次独立结算；受击状态不阻塞其他攻击者。
- 玩家左键攻击是自由攻击：无论矩形内是否有敌人，都播放完整长矛动画并进入冷却；只有选中有效目标时才结算伤害。空挥记录空目标，不虚构目标。
- 战斗移动速度：步兵 = `UnitData.move_speed × 0.6`（民兵 36 / 职业步兵 33 / 玩家角色 45）；骑乘使用 `BATTLE_MOUNTED_MOVE_SPEED_MULTIPLIER = 0.84`（民兵 71.4 / 职业步兵 67.2 / 玩家角色 84）。大地图部队速度不受影响。
- 实体碰撞：与 `nearby_controllers` 保持最小中心间距 `28`；作为最后空间约束，与局部避让协同。死亡单位不参与碰撞。
- HP 归零后停止移动、攻击与受伤；场景移除表现节点。
- `command_player_units()` 仅保留为旧测试/调试入口。
- 攻击仍为即时命中；长矛旋转动画是纯视觉表现，不是伤害前摇。尚未实现受击硬直、正式命中动画、寻路与显式攻击槽位分配。

### 5.1 规划状态机

```text
Idle
├── Accelerating
│   └── Moving
│       ├── Decelerating → Idle
│       ├── Attacking → Idle/Accelerating
│       └── Hurt → Idle
└── Dead
```

- 骑兵与步兵共用状态机，通过移动参数区分。
- `Hurt` 只做短暂硬直，不改变归属。
- `Dead` 后停止 AI、关闭碰撞，等待战斗结算移除。

### 5.2 移动

- 使用 `CharacterBody2D` 或等价 2D 物理节点。
- 加速度、减速度、最大速度来自单位属性或配置。
- 纵轴移动速度可以低于横轴（横版纵深常见），初期可保持相同，后续再调。
- 不直接读取世界 tick；小场景使用 `_physics_process`。

### 5.3 攻击流程

```text
1. 通过 CombatRules 检查存活、敌对、冷却与射程
2. AI 取当前目标；玩家取点击位置附近最近的有效敌人（一次只取一个）
3. 校验通过后立即结算伤害
4. 播放攻击闪光
5. 攻击者进入 attack_interval 冷却
```

- 攻击方向：玩家来自鼠标世界坐标，AI 来自攻击者→目标，支持 360°与斜向。
- 当前是即时命中：视觉上有前摇/戳击位移，但伤害与目标校验仍在攻击触发时完成，不会对已死亡/离开射程的目标造成伤害，也不存在前摇中断/重复结算问题。
- 伤害结算写 `BattleUnitState`，不直接写 `UnitData`。
- 受击表现与伤害结算分离；当前没有受击硬直或目标级受击锁。

### 5.3.1 远程攻击流程（弓箭手 / 玩家弓）

```text
1. AI 或玩家点击确定目标地面坐标并“冻结”
2. 播放拉弓/撒放/恢复动画
3. 发射瞬间向 ProjectileManager 请求生成箭矢，冷却开始（3 秒）
4. 箭矢沿冻结坐标飞行；目标移动不会改变终点
5. 命中或落地后箭矢销毁，每次发射最多造成一次伤害
```

- AI 在射程内站立射击；超出射程向目标外围接近，敌人过近时后撤。详见 [AI_System.md](AI_System.md)。
- 玩家接管弓箭手后，鼠标左键把鼠标世界坐标作为射击终点，与 AI 共用同一个发射入口；不改写冻结终点、高度判定与伤害结算。
- 发射时记录射手位置/身高与目标地面点；箭矢不追踪目标、不更新终点，因此移动中的敌人会自然“射空”，没有独立随机命中率。
- 箭矢在 `ProjectileManager` 中由 `BattleScene._physics_process` 推进；飞行中的箭矢是瞬时表现，不进入存档。
- 控制权从英雄转移给弓箭手时只切换输入归属，不复制单位、不重置 HP，也不继承英雄的攻击冷却；弓箭手使用自己的冷却。
- 箭矢的实际命中/高度规则见 [Combat_System.md](Combat_System.md) 第 14 节。

### 5.4 受击与死亡

- 受击进入短硬直，播放受击反馈。
- HP 归零 → `Dead`，记录死亡，等待 `BattleManager` 结算。
- 非战斗场景（如村庄）不应发生战斗死亡。

## 6. 玩家与 AI 共用

| 项目 | 玩家 | AI |
|---|---|---|
| 数据 | `UnitData` | `UnitData` |
| 表现 | `UnitVisual` | `UnitVisual` |
| 移动/攻击 | `UnitController` | `UnitController` |
| 决策 | 玩家输入 / 指令 | `UnitAI` |
| 队伍归属 | `PartyManager` | `PartyManager` |

## 7. 更新频率

| 内容 | 频率 |
|---|---|
| 单位移动、攻击、动画 | 小场景物理帧 |
| 最终属性重算 | 等级/装备变化时 |
| 世界侧单位数据 | 不参与世界 tick，除非在战斗结算中 |

## 8. 实现状态

| 项 | 状态 |
|---|---|
| `UnitData` 与序列化 | 已实现 |
| `UnitConfig` | 已实现：tier、工资、晋升链路 |
| 三种示例兵种 `.tres` | 已实现：民兵 / 职业步兵 / 小贵族 |
| 三级兵种基础属性 | 已实现：10/50、20/100、25/180 |
| 士兵工资 | 已实现：配置 + `UnitData.wage` + 部队总额；玩家/NPC 贵族野外部队按日扣除 |
| 消耗物品晋升 | 已实现：`promote_tier()` + 部队面板按钮 |
| `UnitManager` 生成单位 | 已实现：独立实例、唯一 ID、满血出生 |
| 重复 ID 防护 | 已实现：`add_unit` 拒绝覆盖，读档跳过重复并报错 |
| 删除归属约束 | 已实现：已归属单位禁止直接删除 |
| `StatCalculator` | 已实现：兵种基础 + 等级成长 + 装备加成，HP 安全 clamp；骑乘移动攻击加成 |
| 等级与经验 | 已实现：`add_exp` 多级升级、满级停止、持久化 |
| 装备配置与槽位 | 已实现：5 个槽位、注册/查询、装备/卸下、默认装备校验 |
| 马匹库存与骑乘 | 已实现：`equip_mount` 消耗、`unequip_mount` 返还、库存不足失败、MOUNT 派生 `is_mounted` |
| 骑兵兵种 ID | 不新增；普通兵种 + MOUNT 装备 |
| 配置注册 | 已实现：`WorldContext` 扫描 `Data/Units` 与 `Data/Equipment` |
| 部队管理 UI | 已实现查看 + 上马/下马 + 晋升，见 [Party_System.md](Party_System.md) |
| 完整装备更换 UI | 未实现（KI327）；当前只提供 MOUNT 与晋升操作 |
| 战斗经验来源 | 已实现：战斗存活/获胜经验，经 `add_exp()` 升级 |
| 成员归属 | 由 `PartyManager` 维护，见 [Party_System.md](Party_System.md) |
| `UnitActor` | 已实现：`UnitVisual` 部件、独立 `UnitHealthBar`、仅控制单位显示的名称、玩家控制金圈、攻击闪光；`z_index = 200` 高于战场背景 |
| `PartVisual` / `HumanVisual` / `HorseVisual` | 已实现：人物与马匹分组管理；`VisualLayers` 统一最终层级；人体双腿始终创建 |
| 左右手武器独立层级 | 已实现：右手 `-10`、左手 `-45`；左手低于马头 |
| 人物头部与头盔分离 | 已实现：独立 `Head` / `Helmet` 部件；装备视觉由 `EquipmentConfig` 注入 |
| 头顶名称与生命条 | 已实现：名称只对玩家当前控制单位显示；生命条满血/死亡隐藏；二者独立控制 |
| `UnitVisual` | 已实现：临时 PNG 组合、骑乘 15 像素偏移、影子互斥、四条独立马腿、阵营罩袍着色、整体朝向、缺失素材回退 |
| 长矛枢轴/动画 | 已实现：48×96 素材、枢轴 (24,18)、360°方向旋转、前后摇位移、4 秒保持、平滑恢复；伤害仍即时 |
| 步兵/骑兵待机与移动动画 | 已实现：双腿挂载并继承身体整体运动；马身整体跃动（幅度已下调）为主、马腿局部动作适度增大、骑手跟随；骑马影子随抬升轻微缩小/变淡；人物腿枢轴 6 px、马腿枢轴 9 px |
| 部队 UI 预览动画 | 已实现：复用 UnitVisual.update_locomotion，步兵/骑兵分别播放待机动画，不可见时停止更新 |
| 360°定向矩形攻击 | 已实现：鼠标/目标方向、旋转矩形、背后排除、单次单目标 |
| 武器决定攻击距离 | 已实现：`EquipmentConfig.weapon_attack_range` 覆盖单位基础射程，空手/默认长矛使用 UnitConfig |
| 实体碰撞 | 已实现：最小中心间距 28 + 局部避让；死亡单位不阻挡 |
| 部队面板美术预览 | 已实现：SubViewport 复用 UnitVisual，按真实 UnitData 生成步兵/骑兵外观；无标题、放大显示、预览区域尺寸不变 |
| 战斗经验等级 | 已实现：五级制（新兵/普通士兵/老兵/精锐/百战精锐），阈值 100/300/500/1000 |
| 战斗经验生命加成 | 已实现：累计 +0/+5/+15/+30/+50，由 `StatCalculator` 派生，不重复叠加 |
| 战斗伤害经验 | 已实现：有效伤害 +1、击杀额外 +10；近战与远程共用 `apply_damage` |
| `UnitController` | 已实现 AI 与玩家双模式、统一攻击规则、攻击冷却、队形槽位与局部避让 |
| 多人围攻 / 独立冷却 | 已实现；攻击者拥有冷却与目标，无目标级攻击锁 |
| WASD 移动 / 左键攻击 | 已实现；斜向归一化、攻击间隔与范围校验；空点击不消耗冷却 |
| AI 搜索/接近/攻击/重新索敌 | 已实现（`AIState`）；射程外不空刀，外围进攻点分散站位 |
| 玩家角色身份 | 已实现 `is_player_character`，参与存档 |
| 控制权切换 / 观战 | 已实现，见 [Combat_System.md](Combat_System.md) |
| 部件视觉与动画 | 临时部件、待机/跑动动画、长矛 360°攻击/恢复动画已接入；受击动画与正式资源 TODO |
| 受击硬直 / 命中动画 | 未实现（KI124）；长矛动画不改变即时命中规则 |
| 三级弓箭手配置 | 已实现：`archer_militia` / `archer_trained` / `archer_veteran`，10/50、20/100、25/180 |
| 远程武器与攻击方式 | 已实现：WEAPON `attack_type` / 弹道参数派生到 `UnitData`；不按兵种名分支 |
| 弓表现与箭矢 | 已实现：弓默认朝左、方向旋转；箭矢独立飞行、抛物线视觉高度、地面投影参与 Y 排序 |
| 远程 AI / 玩家射箭 | 已实现：AI 接近/站定/后撤/换目标；玩家鼠标世界坐标、固定终点、独立 3 秒冷却 |
| 初始世界/招募生成士兵 | 已用临时测试兵力打通；玩家部队共 15 人（含 3 名弓箭手），其中 4 名骑乘职业步兵；招募系统 TODO |
| 伤兵状态 | 已实现：`Status.WOUNDED`、HP=0、保留身份/装备/经验；治愈后恢复 `ACTIVE` |
| 俘虏/售出状态 | 已实现：`prisoner_owner_party_id`、`sold_to_settlement_id`，与成员身份互斥 |

## 9. 待确认

- 攻击距离现为 360°定向矩形：前向 `attack_range + 26 + 6`，横向半宽 22；后续可按武器配置不同矩形宽度/形状。
- 战斗移动速度：步兵 `0.6`、骑乘 `0.84`；初始部署边距 `160`。后续仍可能按兵种/武器继续平衡。
- 实体碰撞为“最小间距推开”而非物理刚体；后续可在不破坏队形/攻击判定的前提下替换为物理层。
- 待机/跑动动画的幅度、周期、武器摇摆、马身压缩与跃马四肢伸展仍需实际手感微调。
- 弓的待机/移动姿态、拉弓节奏（0.18s 拉弓 / 0.08s 撒放 / 0.30s 恢复）与正式弓素材仍需实机微调。
- 箭矢当前无弹药、穿透、回收、暴击/爆头、风力与命中音效；见 [Combat_System.md](Combat_System.md) 第 14 节。
- 纵向移动速度是否低于横向。
- 单位碰撞层与阵营过滤的具体配置。
- 大量单位时是否使用对象池。
- 各兵种成长曲线的最终平衡值；是否引入百分比加成与攻击间隔装备加成。
- 跨阵营招募、俘虏与叛变的单位归属规则（KI119）。
- `joined_at_game_time` / 招募来源字段的实际写入时机。
- 伤害公式（当前直接使用 `attack`，无防御/护甲）。
- 阵亡单位永久删除是否合适，何时引入伤兵/俘虏数据。
- 马匹品质/耐久/品种、骑枪冲锋与移动攻击加成的最终平衡值。
- 独立缨饰与独立阵营罩袍贴图的来源；当前使用身体贴图蓝色区域着色。
- 设计稿人物身体为 96×32，当前临时素材实际为 48×96；长矛枢轴按实际素材映射为画布 `(9,-14)`，后续正式素材需重新核对锚点。
- 长矛前摇/戳击/保持/恢复时长、位移距离与最终美术的平衡；马腿已改为前后成组跃马，但仍非骨骼/逐帧动画。
- 部队预览区域尺寸、缩放与装备差异化外观（当前所有武器都显示长矛占位）。
- 战斗经验当前只影响最大 HP；攻击、防御、移速等后续是否加成、加成多少仍待确认。
- 战斗经验是否还应影响工资、招募或士气等非战斗属性。
- 玩家移动命令是否改为选中单位、阵型站位或拖拽框选。

## 10. 家族身份与一次性外观（阶段 6 新增）

### 10.1 数据字段

`UnitData` 追加以下持久化字段（旧存档缺失时使用安全默认值）：

| 字段 | 类型 | 说明 |
|---|---|---|
| `family_id` | `String` | 所属家族；空字符串表示无家族 |
| `appearance` | `Dictionary` | 创建时一次性生成的外观选择 |

`appearance` 只包含字符串/简单值，可直接 JSON 序列化：

- `version`
- `family_id`
- `tabard_variant`：`PRIMARY` / `SECONDARY` / `MERCENARY` / `VILLAGER`
- `tabard_texture_path`
- `tabard_color`：HTML 颜色字符串，作为缺失贴图时的回退色
- `helmet_texture_path`
- `plume_texture_path`：仅家族领袖
- `spear_texture_path`：家族配置存在时

### 10.2 配置与生成

- `FamilyConfig`（`Data/Families/*.tres`）：`family_id`、名称、`culture_id`、主/副色、旗帜、主/副罩袍、领袖缨饰、可选家族长矛。`culture_id` 只服务静态外观映射，不进入存档。
- `AppearanceConfig`（`Data/Appearance/appearance_config.tres`）：1/2/3 级头盔池、主罩袍概率、贵族文化头盔映射、雇佣兵罩袍与村民罩袍池。
- 2 级头盔样式 5 已从随机池移除，但美术资源保留；随机、初始化与刷新装备都不会再生成该样式。
- `FamilyRegistry`：只读注册家族配置，不进入存档；家族不是阵营，也不承担外交。
- `UnitAppearance.ensure_random()`：单位首次创建时生成外观；已有 `appearance` 时直接返回，不重新随机。
- 头盔按兵种 `tier` 从对应池随机；`level` 与 `tier` 分离。
- 罩袍规则：
  - 领袖与三级兵始终主罩袍；
  - 二级兵 50% 主 / 50% 副；
  - 一级兵 20% 主 / 80% 副；
  - 未配置副罩袍时使用主罩袍。
- 领袖仅生成家族缨饰；家族长矛是全家族可选表现。
- **村民外观（2026-12-05）**：`UnitAppearance.ensure_villager_random()` 只对村民单位使用；从 `AppearanceConfig.villager_tabard_texture_paths`（6 种）随机取一种罩袍，`tabard_variant = "VILLAGER"`，不生成家族罩袍颜色、头盔、缨饰或家族长矛。已有 `VILLAGER` 样式的单位直接保留，不重新随机。
- 城镇市民与村庄头人等纯表现村民使用 `UnitAppearance.build_villager_appearance_for_key()`，以稳定 `unit_id` 为种子取样式，重进场景外观不变，不写入存档。
- 随机最终结果写入 `appearance`；读档直接使用持久化路径，不依赖随机种子复现。

### 10.3 表现层优先级

`UnitVisual` 只读取最终 `appearance`，不包含具体家族判断：

1. 罩袍：`tabard_texture_path` 直接绘制；缺失时回退原阵营色着色。
2. 头盔：装备 `HEAD` 的视觉路径优先；未装备时才显示 `appearance.helmet_texture_path`。
3. 右手武器：`WEAPON` 装备视觉优先；无武器装备时使用家族长矛；再缺失时回退默认长矛。
4. 缨饰：家族配置存在且为领袖时显示；`set_plume_texture()` 仍可覆盖。
5. 左手装备、攻击动画、属性、装备数据与碰撞规则均不受家族外观影响。
6. 国王身份头盔覆盖：在“原本会显示头盔”时用 `AppearanceConfig.king_helmet_texture_path` 替换贴图；没有普通头盔时不凭空添加。见 10.5。
7. 贵族文化头盔覆盖：国王盔之后、普通头盔/装备 `HEAD` 之前生效；多拉曼贵族使用专属盔并隐藏缨饰。见 10.6。

### 10.4 旧存档兼容

- 旧单位没有 `family_id` / `appearance` 时保持原有阵营外观，不自动补随机头盔或家族服装。
- 旧存档中的村民队伍成员若缺少村民罩袍记录，由 `VillageCaravanManager.ensure_caravans()` 在首次读档时调用 `ensure_villager_random()` 补充分配；结果随 `UnitData.appearance` 持久化，之后读档不再变化。
- 新游戏创建的士兵（包括玩家起始部队）在 `WorldInitializer` 统一生成外观。
- 外观资源缺失时 `PartVisual` 只跳过对应部件并记录一次警告，不阻止单位生成。

### 10.5 国王身份头盔覆盖

- 配置：`AppearanceConfig.king_helmet_texture_path` 指向 `头盔_特殊_国王盔.png`；资源缺失时覆盖自动禁用，回退普通头盔。
- 身份来源：`WorldContext.is_king_unit(unit)` 只读查询现有政治数据，要求同时满足：
  - 单位对应贵族（`UnitData.noble_id`；玩家角色回退到 `player_lord_id`）存活且 `NobleData.is_king`；
  - 该贵族是其家族 `HouseData.leader_noble_id`；
  - 家族所属王国 `KingdomData.ruling_house_id` 指向该家族；
  - `KingdomData.king_noble_id` 指向该贵族且 `is_active` 为真。
- 装配：`WorldContext._ready()` 把解析器与资源路径注册到 `UnitAppearance`；`_exit_tree()` 清理。注册是只读表现层解析，不新增 Autoload。
- 表现：`UnitVisual` 每次重建时查询当前身份；只有原本会显示头盔（`HEAD` 装备视觉或 `appearance.helmet_texture_path`）时才替换为国王盔，层级/锚点沿用默认头盔处理。
- 缨饰联动：国王盔生效时，本次重建不创建 `Plume` 部件，保证国王盔与普通头盔缨饰不同时显示；
  身份失效后下一次重建按 `appearance.plume_texture_path` 恢复原缨饰，但该单位同时命中贵族文化头盔覆盖时继续隐藏缨饰（见 10.6）。
- 数据隔离：国王盔与缨饰隐藏都只作用于表现层，不写入 `appearance`、装备、背包或存档；身份失效后重建 `UnitVisual` 即恢复原头盔与缨饰。已显示的表现节点调用 `rebuild()` 即可响应身份变化，无需重新生成单位。

### 10.6 贵族文化专属头盔

- 配置：`AppearanceConfig.noble_culture_helmet_texture_paths`，键为 `CultureDefinition.culture_id`，值为头盔贴图路径；当前 `CULTURE_DORAMAN` → `头盔_3级_多拉曼盔.png`。
- 文化来源：`WorldContext.get_noble_culture_id()` 只读查询。玩家角色优先使用身份选择保存的 `player_culture_id`；其他贵族优先读取持久化的 `NobleData.culture_id`，缺失时回退所属家族的 `FamilyConfig.culture_id`（`family_id` 缺失时回退贵族 → 家族 `banner_id`）。
- 贵族判定：`WorldContext.is_noble_unit()` 要求单位 `noble_id` 有效，或玩家角色对应玩家贵族记录；普通士兵、雇佣兵和冒险者不会命中。
- 装配：`WorldContext._ready()` 注册解析器与“文化 → 贴图”映射，`_exit_tree()` 清理；映射中路径不存在时自动跳过并回退普通头盔。该机制沿用国王盔的只读表现覆盖模式，不新增 Autoload。
- 表现：`UnitVisual._apply_helmet_visual()` 只在原本会显示头盔时替换贴图，优先级为国王盔 > 贵族文化盔 > 普通外观头盔 / 装备 `HEAD` 视觉；层级、朝向、翻转、遮挡与锚点沿用普通头盔。
- 缨饰联动：贵族文化盔生效时本次重建不创建 `Plume`，不读写 `appearance.plume_texture_path`；覆盖结果不写入 `appearance`、装备或存档。
- 范围：其他文化的贵族、所有文化的普通士兵保持原头盔与缨饰规则；多拉曼士兵的三级头盔仍来自随机等级池。

## 11. 伤兵、俘虏与售出状态（阶段 13 新增）

### 11.1 状态枚举

```gdscript
enum Status { ACTIVE, WOUNDED, DEAD }
```

- `ACTIVE`：正常单位，可战斗、移动、被招募/分配。
- `WOUNDED`：HP=0 的伤兵，仍属于原部队成员列表，保留等级、经验、装备与全部身份数据；不能参战、移动或攻击。
- `DEAD`：永久死亡，由结算清理；不再存在于部队成员列表，通常随后从 `UnitManager` 删除。

### 11.2 状态转换

| 入口 | 结果 |
|---|---|
| 战斗结算 HP≤0 且负伤判定成功 | `mark_wounded()` → `WOUNDED`，HP=0，保留 `current_party_id` |
| 战斗结算 HP≤0 且负伤判定失败 | `mark_dead()` → `DEAD`，经 `PartyManager` 移除成员并删除 UnitData |
| 玩家角色 HP≤0 | 永久死亡，不参与负伤判定 |
| 治疗使 HP>0 | `clamp_hp()` 将 `WOUNDED` 恢复为 `ACTIVE` |
| `mark_prisoner(owner)` | 清除 `current_party_id`，`ACTIVE` → `WOUNDED`，写入 `prisoner_owner_party_id` |
| `mark_sold(settlement_id)` | 清除俘虏归属与成员归属，写入 `sold_to_settlement_id` |

### 11.3 互斥约束

- 一个 Unit 不能同时是某部队成员与俘虏：`PartyManager.add_member()` 拒绝 `is_prisoner()` 或已售出单位，`add_prisoner()` 拒绝任何部队成员。
- 俘虏同一时间只能属于一个关押部队；转移必须先移除旧归属。
- `sold_to_settlement_id` 非空后，单位退出玩家控制与俘虏列表，不再参与战斗、治疗或工资。
- 读档时 `PartyManager.sanitize_prisoner_ownership()` 以成员身份优先，去重并清理悬空归属。

### 11.4 表现与查询

- 成员列表通过 `is_wounded()` / `status` 区分伤兵，不删除条目；伤兵仍计入部队人数与工资。
- 伤兵不生成可战斗的 `UnitController`；战斗开始只取 `ACTIVE` 成员。
- 详细治疗与俘虏流程见 [Wounded_Prisoner_System.md](Wounded_Prisoner_System.md)。
