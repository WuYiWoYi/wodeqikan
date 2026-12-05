# AI 系统

**核心调度：** `Scripts/Systems/AI/ai_manager.gd`
**状态：** 商队/巡逻、强盗动态目标评分、治安队拦截（商队与强盗/劫匪暂不生成，相关 AI 保留待复用）、统一大地图遭遇、遭遇原因与选项规则、底部 NPC 遭遇对话、离屏多方战斗、领主征召（封地与普通冒险者，受剩余容量限制并按安全关系选择地点）、领主低补给采购、领主战略优先级（撤退/防御/支援/进攻/征召/补给/巡逻）、目标保持与占用分散、性格权重、加权兵力 +8 追击/逃跑、12 小时追击超时与逃兵 AI 已实现；真正围城、封地占领、军团集结与领主间统一指挥未实现

---

## 1. 分层

| 层级 | 决策者 | 频率 | 输出 |
|---|---|---|---|
| 单位实时行为 | `UnitAI` | 小场景物理帧 | 移动、攻击、防御、撤退 |
| 部队战术 | `PartyAI` | 1 世界秒 | 移动、攻击、防守、撤退命令 |
| 领主战略 | `LordAI` | 30 世界秒 | 招募、参战、撤退、驻防 |

原则：

- 高层下达命令，低层负责执行。
- AI 不直接操作场景节点与 UI。
- AI 只通过管理器接口修改数据。
- 不同层级使用不同更新频率，禁止每帧全量扫描。
- 部队层只调度 `control_type == AI` 的部队；玩家部队不因为没有 NPC AI 而脱离 Party 系统。
- 部队差异来自 `ai_type`（行为策略）与 `party_kind`（配置/表现），不按部队类型复制移动、成员或战斗流程。

## 2. 单位 AI

初期 FSM：

```text
Idle
├── Move
├── Attack
├── Defend
└── Retreat
```

后续扩展：Shield、Pursue、Protect、FormationMove、Charge。

### 目标选择

- 只在攻击范围/感知范围内选择敌人。
- 多目标时随机或按威胁值选择（阶段 3 先随机）。
- 大地图敌对关系来自 `FactionManager`；战斗场景按 `BattleSession` 的战斗侧划分敌我。
- 玩家单位与 AI 单位共用 `UnitController`，AI 只替换决策输入。

### 2.1 战斗控制模式与队形

- `UnitController` 有两种模式：
  - AI：搜索目标 → 接近 → 攻击 → 目标失效后重新搜索；
  - 玩家控制：WASD 移动 + 左键攻击，不执行 AI。
- AI 状态对外暴露为 `AIState.SEEK / APPROACH / ATTACK`：
  - `SEEK`：没有有效目标；有队形槽位时向槽位移动；
  - `APPROACH`：目标在攻击矩形外，沿“目标外围 + 自身槽位方向”的进攻点接近；
  - `ATTACK`：目标在有效攻击矩形内；冷却结束立即攻击，冷却中保持位置。
- “重新选择目标”是一次状态转换动作：目标死亡/失效时在同一 tick 重新执行搜索；没有新目标则进入 `SEEK`。不额外维护第四种持续状态。
- **360°定向矩形判定与玩家共用 `CombatRules`**：AI 方向取攻击者→目标；目标必须在矩形前向长度/横向宽度内。AI 不会在区域外执行攻击；目标离开区域后自动回到 `APPROACH`。
- 每次攻击最多命中一个目标；AI 的当前目标作为唯一候选，其他目标不受伤害。
- 攻击动画方向与伤害方向一致；攻击开始后锁定方向/目标，动画期间不因目标移动而突然转向。
- 战斗移动速度使用与玩家相同的 `× 0.6` 系数；实体碰撞最小间距 28 与局部避让协同，AI 被挤开后继续向队形/攻击位置移动。
- AI 在区域外不会停在自己的队形槽位上无限空刀：进攻点位于目标外围，而不是只依赖两军质心中点。
- 同一时间只有 `BattleScene._controlled_unit_id` 对应一个玩家控制单位；其余友军继续 AI。
- 玩家角色被击败后，控制权可转移给其他存活友军或进入观战；观战时所有单位由 AI 控制。
- 队形槽位仍由 `BattleScene` 周期性分配：
  - 队形由 `FormationManager` 计算（LINE / DEPTH / LOOSE）；
  - 同侧多支部队使用 party lane 分区；
  - 存在骑乘单位时队形间距加宽；
  - 单位层只做局部分离与向进攻点/槽位移动。
- 邻居查询由 `BattleScene` 每 0.3 秒构建局部缓存，避免每个单位每帧遍历全场。
- 部队移动目标可通过 `BattleScene.set_party_move_order()` 覆盖，为后续键盘指挥预留。
- 当前 AI 没有寻路、地形阻挡、显式攻击槽位分配、复杂包围与士气。

### 2.2 远程单位 AI（阶段 6 后续）

`UnitController.tick()` 对 `UnitData.is_ranged_attacker()` 为真的单位进入 `_tick_ranged`，其余保持近战流程：

- **射程**：使用 `UnitData.attack_range`，弓配置为 360；射程独立于近战攻击矩形，判定为双方地面中心距离 ≤ 射程。
- **射程内**：站定并面向目标，冷却结束立即发射；冷却中保持位置，不冲入近战。
- **射程外**：向目标外围的站定点移动，站定距离 = 射程 × `RANGED_STANDOFF_FACTOR(0.82)`，避免贴脸。
- **敌方过近**：距离 < `RANGED_MIN_RANGE = 110` 时后撤，同时保持面向目标，避免被近战单位贴身。
- **换目标**：目标死亡/失效时在同一 tick 重新索敌；新的有效目标必须在射程内才会立即开火。
- **发射**：与玩家共用 `_fire_ranged_at`，冻结目标当前地面坐标后生成箭矢；发射后进入 `attack_interval`（弓为 3 秒）冷却。
- **队形**：`BattleScene` 分配槽位时把远程单位排在队形后列，AI 因此更倾向在己方后排活动。
- 当前没有提前量计算、弹道预判、齐射/集火指令、弹药管理或“无箭线时停火”策略。

## 3. 部队 AI

### 3.1 当前实现（大地图固定路线）

`AIManager._tick_party_tactical()` 每 1 世界秒执行一次，遍历部队：

- 跳过玩家控制部队（`control_type == PLAYER`，旧数据回退 `player_party_id`）。
- 跳过 `battle_state != AVAILABLE` 的部队（战斗中 / 返回中 / 失效）。
- `TRADE_ROUTE` / `PATROL` 在移动中跳过，避免重复写入相同目标；
  `BANDIT` / `GUARD` 在移动中仍会更新追击目标或响应附近战斗。
- 按 `PartyData.ai_type` 分派，不通过部队名称判断行为。

| 类型 | 行为 |
|---|---|
| `NONE` | 不自动移动 |
| `TRADE_ROUTE` | 按 `ai_route_settlement_ids` 中的地点 ID 往返 |
| `PATROL` | 按 `AIManager.PATROL_POINTS` 的固定四点多点循环 |
| `BANDIT` | 视野内选择敌对目标追击；无目标时沿路线游荡 |
| `GUARD` | 优先拦截威胁友军的强盗，其次追击视野内强盗；无目标时巡逻 |

`ai_route_index` 表示“下一步要前往的路线点索引”。到达当前路线点后，在下一次 1 秒决策推进到下一个点并下达新目标；最后一站回到索引 0。

### 3.1.1 阵营与视野公共系统

- `FactionManager` 是唯一关系查询入口：
  - 默认阵营：玩家 / 商队 / 强盗 / 治安队 / 本地势力。
  - 阶段 8 起，部队关系优先按政治身份解析：`leader_noble_id` → 家族 → 王国；无家族时回退阵营。
  - 关系：友好、中立、敌对；同阵营且无政治冲突时友好；未知组合默认中立。
  - `is_party_hostile()` / `is_party_friendly()` / `is_party_neutral()` 供 AI、视野与遭遇统一使用；`is_hostile()` 保留阵营级查询。
  - 玩家未加入王国时默认中立；贵族身份会因所属家族与王国自动同阵营，王国开战会传播到双方成员家族。
- `VisionManager` 是唯一视野查询入口：
  - 距离 `<= observer.sight_range` 即可见；
  - 观察者必须 `AVAILABLE` 且有存活士兵；
  - 目标必须可用、有存活士兵；空部队和 `IN_BATTLE` 部队不可被选为目标；
  - 提供可见全部/敌对/友方/中立列表与最近敌对目标。
- AI 不维护独立的敌人识别逻辑，也不直接遍历、硬编码阵营 ID。
- 视野是即时查询；目标离开视野后，AI 在下一次决策清除 `current_target_id`。

### 3.2 商队往返

- 本节描述测试/调试入口 `WorldInitializer.spawn_transient_map_parties()` 显式创建的旧式路线商队；正式新游戏的城镇要人商队由 `TownCaravanManager` 独立驱动，`AIManager` 跳过 `PartyKind.CARAVAN` 与 `PartyKind.VILLAGER`。
- 路线由 `WorldInitializer` 写入巴里与墨西西的 `settlement_id`（`["bari", "moxixi"]`）。旧式商队仍按固定路线往返；城镇要人商队的买/卖目标由真实市场库存与价格决定（见 `World_Map_System.md` §3.2.1）。
- 商队初始化在巴里，`ai_route_index = 0`；首次决策前往下一个路线地点，之后在巴里与墨西西之间持续往返。
- `AIManager` 通过 `SettlementManager.get_settlement(id)` 读取真实地点坐标（来自 `WorldMapDefinition`），不使用数组下标或硬编码坐标。
- 两个地点之间持续循环，无额外等待。
- 路线地点缺失时停止该部队的移动并输出警告。

### 3.3 巡逻循环

- 新世界不再预置北境巡逻队；家族骑士拥有围绕家族驻地的 4 个专属巡逻点（`_patrol_points_around()`，全部收敛到可通行区域）。
- `AIManager` 优先读取 `party.ai_patrol_points`；`AIManager.PATROL_POINTS` 只作为旧存档/无专属巡逻点治安部队的回退数组，新世界不依赖其旧坐标。
- 到达目标后按顺序前进，不随机改变目标。
- 目标仍由 `WorldMapManager.set_party_target()` 进行边界限制；新地图再由 `WorldTerrain` 绕开湖泊/山脉。

### 3.4 职责边界

- `AIManager` 只选择目标、决定是否接近战斗、维护 `PartyData.attack_intent` 并调用 `WorldMapManager.set_party_target()`。
- `WorldMapManager` 负责移动、到达判定、边界与位置写入。
- `EncounterManager` 负责统一遭遇判定、玩家中途参战交互、战斗创建/加入委托与状态清理。
- `BattleManager` 负责战斗创建、加入与重复参战保护。
- AI 不直接修改 `PartyData.world_position`，不创建/操作地图图标。
- 移动与 AI 决策都使用 `WorldSimulation` 的固定 tick；顺序为移动 → 遭遇判定 → AI。
- 全员阵亡的部队在战斗结算后变为 `DISABLED`，AI 不再处理。

### 3.4.1 统一大地图遭遇判定

`EncounterManager.update_encounters()` 是唯一的大地图遭遇入口：

```text
双方有效、非 DISABLED、成员非空
且阵营敌对
且距离 <= AI_ENCOUNTER_RADIUS (50)
且满足任一意图条件：
    A. 至少一方的攻击意图明确指向对方：
       attack_intent == true 且 current_target_id == 对方 party_id
    B. 玩家主动追击该敌对部队：
       player.focus_party_id == 对方 party_id
```

- `attack_intent` 是运行时字段，不进入存档。
- 普通巡逻 / 普通移动 / 玩家跟随不会设置 AI 攻击意图；但玩家主动点击敌对部队后，`focus_party_id` 作为玩家侧的显式交互意图参与同一遭遇判定。
- 玩家追击同向移动目标时，只要双方进入 50 世界单位即触发一次接触；接触后双方立即停止，不要求目标先停下，也不继续互相推挤。
- 中立部队或与玩家无关的敌对部队仅靠近不会触发自动遭遇；自动打断必须满足“追击者的 `attack_intent` 指向玩家，并且实际追上”或“玩家主动点击并追击该目标”。
- 玩家追击 A 时路过无关敌对 B 不会被打断；B 只有在自己的攻击目标明确为玩家时才会拦截。
- 同一追击关系只触发一次；接触后清除攻击意图、移动目标与焦点。
- 强盗追击、治安队拦截会设置攻击意图。
- 满足条件后（世界可同时存在多场战斗，只检查这对部队自身所属战斗）：
  - 双方都未参战 → `BattleManager.start_battle(..., offscreen = true)` 创建新的独立战斗；
  - 一方已在离屏战斗、另一方空闲 → `try_join_battle(空闲方, 该方 battle_id)`；
  - 双方已分别处于不同战斗 → 跳过本次遭遇，不合并会话，也不让任何一方同时参战；
  - 玩家被敌对 AI 主动拦截 → 停止双方、清除意图、记录待处理遭遇并请求 WorldMap 弹出遭遇对话；
  - 双方已在同一战斗 → 不重复创建或加入。
- 遭遇距离 50 统一用于 AI 对 AI 与玩家被拦截；不在 AI 代码中各自维护。
- 玩家主动接近非敌对 AI 不会触发遭遇对话；玩家主动追击敌对 AI 时，使用同一底部遭遇界面（`PLAYER_INITIATED`，保留战斗 / 离开）。
- 离开后记录拒绝锁，离开 90 世界单位前不会重复触发同一场遭遇；世界恢复基础倍率，双方保留停止位置，AI 下一次决策可继续行动。
- 只有 `ENEMY_PURSUIT`（敌对 AI 主动追击并成功拦截）禁止离开；普通敌对遭遇与玩家主动接触沿用原规则。

### 3.4.2 玩家主动追逐时的自动交互抑制

- `PartyData.focus_party_id` 标记玩家主动追逐/接近的目标部队（运行时，不存档）。
- 焦点非空时：
  - WorldMap 跳过村庄地点自动面板；
  - 跳过无关部队的普通对话；
  - `EncounterManager.update_player_battle_interaction()` 跳过“接近离屏战斗”的加入/离开面板，避免打断追逐；
- **不抑制** `update_encounters()`：敌对 AI 主动追击玩家且攻击意图指向玩家时，仍按原规则触发遭遇，可以打断玩家行动。
- 普通寻路或追击其他目标时，路过的中立/无关部队不会打开普通对话；只有 `focus_party_id` 指向的部队才会打开主动对话。
- 焦点在主动点击目标附近保留到对话打开；目标失效、进入战斗或远离交互范围后清除。
- AI 的目标选择与攻击意图逻辑本身不因玩家追逐而改变。

### 3.5 强盗 AI

> 当前正式新游戏不生成强盗/劫匪；以下规则保留，用于未来重新启用或测试显式生成。

```text
每 1 世界秒：
  1. 附近有可加入的离屏战斗 → 先接近/加入
  2. 重新评估目标评分（当前目标有效时也重新计算）
  3. 若新目标评分 >= 当前目标评分 + 30 → 切换；否则保留当前目标
  4. 追击目标：更新位置、设置 attack_intent
  5. 没有目标 → 沿 ai_route_settlement_ids 路线游荡
```

目标评分：

```text
最终评分 = 基础优先级分 - 距离 × 0.1
商队 300 / 治安队 200 / 玩家 100 / 其他敌对 50
切换阈值 30（新目标必须明显更优）
```

- 所有目标必须可见、有效、阵营敌对；评分与阈值是 `AIManager` 常量。
- 目标离开视野、被删除、进入战斗或变为空部队时立即清除，再重新选择。
- 追击只更新目标点，真正遭遇由 `EncounterManager.update_encounters()` 统一处理。
- 强盗不会攻击中立或友方部队；敌对关系完全来自 `FactionManager`。
- 进入战斗后 `battle_state = IN_BATTLE`，AI 与世界移动均跳过。

### 3.6 治安队 AI

```text
每 1 世界秒：
  1. 附近有可加入的离屏战斗 → 先接近/加入
  2. 查找可见敌对部队中“正在追击友军（商队）”的强盗 → 优先拦截
  3. 否则沿用现有追击目标，或选择最近的可见敌对部队
  4. 设置 attack_intent，交由 EncounterManager 统一遭遇判定
  5. 没有目标 → 恢复 PATROL_POINTS 巡逻
```

- 治安队与商队友好，与强盗敌对；不会攻击商队或其他友军。
- 威胁判定读取强盗的 `current_target_id`，若目标是治安队的友军阵营则优先。
- 目标消失或失去视野后放弃追击并恢复原巡逻路线。
- 战斗结束后部队解锁；若仍有存活成员则恢复 `AVAILABLE`，下一次决策重新扫描威胁。

### 3.7 离屏战斗与第三方响应

- NPC 对 NPC 战斗使用 `offscreen = true`：不暂停世界，每 1 个游戏小时（2 世界秒）结算一次伤亡，直到一方全灭、平局或达到 48 小时安全上限。
- 战斗期间参战部队锁定，其他 AI 仍正常决策。
- 世界可同时存在多场 AI 离屏战斗，互不阻塞；一场战斗不会阻止其他位置发生新战斗。
- 强盗/治安队会遍历全部有效离屏战斗，在 `BATTLE_APPROACH_RADIUS = 700` 内选择可加入且距离最近的一场接近；
  实际加入由 `EncounterManager.update_encounters()` 统一判定与执行，AI 不调用 `try_join_battle()`。
- 已处于战斗中的部队不参与响应，也不会覆盖或合并其他战斗会话。
- 是否可加入、加入哪一侧由 `BattleManager.get_join_side(party_id, battle_id)` 基于 `FactionManager` 决定：
  - 与某侧无敌对、与另一侧有敌对 → 加入该侧；
  - 与所有现有侧敌对 → 建立独立第三方；
  - 与任何一方都无敌对 → 不加入。
- 玩家接近可加入的离屏战斗时，EncounterManager 生成交互请求，WorldMap 弹出“加入/离开”面板；加入后才切换战斗场景。

### 3.8 玩家被主动拦截

当具有攻击玩家意图的敌对 AI 与玩家距离 <= 50 时：

1. `WorldMapManager` 停止双方、清除追逐与攻击意图。
2. 记录唯一 `encounter_id` 与双方 party_id，若已有待处理遭遇则不再触发。
3. 广播 `EventBus.player_encounter_requested`。
4. WorldMap 压入 `encounter_dialogue` 暂停原因，在屏幕下方显示 NPC 对话式遭遇 UI：
   - 领袖头像/默认剪影、领袖名称、阵营、兵力与配置对白；
   - 记录 `EncounterReason = ENEMY_PURSUIT`；
   - 只提供“战斗”，不显示离开/撤退选项。
5. 玩家选择战斗：
   - `BattleManager.start_battle([玩家], [敌对部队], 位置, offscreen = false)`；
   - 移除 `encounter_dialogue`，保留 `battle` 暂停；
   - 切换 `BattleScene`。
6. 敌对追击遭遇不允许直接离开：`WorldMap` 隐藏并禁用离开按钮，`EncounterManager.decline_player_encounter()` 同样拒绝清理；玩家只能进入战斗。
7. 对话异常关闭时，WorldMap 清理自身暂停原因与待处理遭遇，不触碰其他暂停原因。

玩家接近一场正在进行的离屏 NPC 战斗时，由 `EncounterManager.update_player_battle_interaction()` 生成“加入/离开”交互请求；具体 UI 与暂停由 WorldMap 处理。

- 玩家主动接近敌对 AI、或敌对 AI 正在追击其他目标时，不会弹出该对话。
- 其他敌对势力复用同一流程，仅描述文本按阵营区分。
- 遭遇期间 WorldSimulation 跳过 AI，避免重复创建战斗。

### 3.8.1 逃脱保护期

- `AIManager.set_captivity_manager()` 注入只读查询接口；目标选择统一经过 `_is_protected_player(party)`。
- 保护期内：
  - 追击目标解析与强盗目标评分跳过玩家部队，强盗不会把受保护玩家列为目标；
  - `EncounterManager.update_encounters()` 在 `ai_initiated` 分支跳过受保护玩家，不生成遭遇。
- 保护期只约束 AI 主动行为；玩家主动追击/跟随敌对部队仍会正常触发 `PLAYER_INITIATED` 遭遇。
- 保护截止时间来自 `CaptivityManager.escape_protection_until`，到期后 AI 自动恢复原有目标选择，无需额外清理。

### 3.9 仍未实现

- 威胁值、士气、外交与长期情报记忆。
- 寻路、地形避障、道路加成。
- 真正围城、封地占领、军团集结与统一指挥。
- 离屏战斗的伤兵、士气与更复杂战术；当前为阵亡 + 随机波动。

## 4. 领主 AI

- 通过 `LordData.current_goal` / `current_state` 表达长期目标。
- 决策读部队与地点数据，产出命令。
- 决策节奏远低于部队 AI，避免大量领主同时计算。

### 4.1 领主征召决策（阶段 7 实现；2026-12-02 扩展普通招募地点与容量上限）

`AIManager._tick_lord_strategic()` 对每个非玩家、存活的领主：

1. 取领主 `party_id` 对应的部队；无效或不可用则跳过。
2. 计算剩余容量 `ai_lord_recruit_threshold`（默认 12）− 当前成员数；剩余容量 ≤ 0 时清除征召状态并跳过。
3. 每个战略周期先校验当前目标：目标村庄仍存在、仍为村庄、未被敌对/战争方控制、类别/储备/候选人仍满足、剩余容量仍足够；失效则清空并重新选择。战争、所有权变化或候选耗尽后不会继续前往无效村庄。
4. 剩余容量 ≥ `fief_group_size`（默认 6）时，优先查找最近的、`owner_house_id` 等于该领主所属家族、采邑储备 > 0 的村庄；设置 `current_goal = "FIEF_RECRUIT"` 并前往，抵达后调用 `FiefRecruitmentManager.recruit_group()`。
5. 否则选择普通冒险者招募地点，按优先级：
   - 家族自有村庄（`owner_house_id` 等于领主家族）；
   - 同王国/友好家族控制、且非敌对的村庄（`FactionManager.get_house_relation` 为 `FRIENDLY`）；
   - 家族领地 `NPC_RECRUIT_FAMILY_RADIUS`（1200）范围内、非敌对的村庄。
   同一优先级内按部队当前位置距离取最近；敌对/交战、无实际控制者、目标地形不可通行、没有普通候选人或金币不足的村庄一律排除。
6. 设置 `current_goal = "ADVENTURER_RECRUIT"` 并前往；抵达后调用 `AdventurerRecruitmentManager.recruit_normal_candidates_for_party(settlement_id, party_id, lord_id, remaining, false)`，只招募普通候选人，最多招募至剩余容量，不招募贵族冒险者、不获得采邑兵或特殊单位。
7. 招募结束后清除征召状态和目标，恢复普通 AI；`RECRUITING` 期间 `_tick_party_tactical()` 跳过该部队，避免巡逻/追击覆盖征召目标。

- 征召使用与玩家完全相同的管理器接口、村庄候选池和资源扣除；NPC 与玩家竞争同一村庄候选人。
- 成功事实通过 `EventBus.fief_recruited` / `EventBus.adventurers_recruited` 广播；NPC 招募不写入玩家世界日志（见 [World_Log_System.md](World_Log_System.md)）。
- 找不到可征召目标、储备/候选人为 0、金币不足或部队不可用时不做任何修改，下一次分频重新判断。
- 不修改玩家招募规则、家族封地征召规则、村庄人口/繁荣度/税收/补充公式，也不改变战争、外交与领地规则。
- 雇佣兵补充由 `MercenaryManager` 自己按世界时间检查（默认每 6 小时、25% 概率），不经过 `AIManager` 的领主战略链路；条件为存活非玩家贵族、部队人数低于阈值、位于城镇范围内、金币满足“价格 + 预留”，并跳过玩家正在查看的酒馆。详见 [Mercenary_System.md](Mercenary_System.md)。

详见 [Lord_System.md](Lord_System.md) 与 [Fief_Recruitment_System.md](Fief_Recruitment_System.md)。

### 4.2 领主补给采购（阶段 12 实现）

`AIManager._tick_party_tactical()` 在领主征召判断之后，对每支非玩家部队调用 `_try_handle_supply_purchase()`：

1. 排除玩家、强盗、空部队与不可用部队；
2. 排除攻击意图、战场响应、正在战斗与战后冷却中的部队；
3. `SupplyManager.has_low_supply(party)` 为假时不做任何事；
4. 已有采购目标时沿用；目标失效或补给已足时重新选择最近的、有对应商品库存的村庄或城镇（**绝不选择城堡**）；
5. 设置 `supply_purchase_active` / `supply_purchase_settlement_id` 并移动；抵达后在市场库存与自有金币范围内购买；
6. 结算统一调用 `MarketManager.execute_npc_trade()`，成功一次即广播 `EventBus.npc_supply_purchased`，大地图在部队图标上方显示浮字；
7. 金币不足时设置 20 秒重试间隔，避免每 tick 反复计算。

- 购买量由 `SupplyManager.get_purchase_needs()`（补到 7 天储备）与市场库存、余额共同取小。
- 采购期间不写玩家世界日志；`AIManager` 不直接修改 `MarketData`、不自行扣除补给。
- 部队进入战斗、追击或战后冷却时，采购状态立即清理，战斗优先。
- 该行为属于部队战术层，不占用 30 秒领主战略分频。

详见 [Supply_System.md](Supply_System.md) 与 [Inventory_Economy_System.md](Inventory_Economy_System.md)。

### 4.3 战略状态与决策优先级（2026-12-02 实现）

继续使用 `LordData.current_goal` / `current_state` / `current_target_settlement_id`，
不建立第二套战略状态存量。字符串常量集中在 `AIManager`：

- 状态：`IDLE`、`RECRUITING`、`RESUPPLYING`、`DEFENDING`、`SUPPORTING`、
  `ATTACKING`、`RETREATING`、`PATROLLING`、`RESPONDING`。
- 目标：`FIEF_RECRUIT`、`ADVENTURER_RECRUIT`、`DEFEND_SETTLEMENT`、
  `SUPPORT_ALLY`、`ATTACK_SETTLEMENT`、`RESPOND_TO_THREAT`、`RETREAT`、
  `RESUPPLY`、`PATROL`。

`AIManager._tick_lord_strategic()` 对每个存活、非玩家、部队可用的领主按下列顺序决策；
高优先级任务可以中断低优先级任务：

1. **战斗/战后冷却**：部队已参战或处于 `engagement_cooldown_until` 时不做普通战略决策；
   冷却结束后的下一个战略周期重新评估，旧任务已被清除。
2. **紧急脱离（RETREATING）**：视野内任意敌对部队的加权兵力高于自身 8 点以上时立即触发，
   不论是否正在被追击/锁敌；清除追击/战场响应并向远离**最强**威胁的方向撤退。
   威胁离开 `retreat_safe_radius` 或不再满足 8 点优势后结束撤退，回到正常决策。
3. **防御（DEFENDING）**：自己家族封地优先，其次同王国/友好家族封地；
   按“城堡城镇 → 村庄 → 同王国城堡城镇 → 同王国村庄”分层，再按距离选择。
4. **支援（SUPPORTING）**：附近离屏战斗中若有同家族或同王国友军，
   通过既有 `battle_response_id` 前往；实际加入仍由 `EncounterManager` / `BattleManager` 完成。
5. **进攻（ATTACKING）**：所属家族处于战争状态且满足兵力、补给与家族留守条件时，
   选择敌方城镇/城堡/村庄并前往附近等待，不直接攻城或改所有权。
6. **征召（RECRUITING）**：保留原有“封地采邑 → 普通冒险者”规则与剩余容量限制。
7. **补给（RESUPPLYING）**：低补给时只维护状态，实际采购仍由部队战术层
   `_try_handle_supply_purchase()` 执行。
8. **和平（PATROLLING/RESPONDING）**：继续使用家族专属 `ai_patrol_points`；
   有战场响应目标时标记为 `RESPONDING`。

### 4.4 目标保持、失效与占用分散

- 当前目标仍有效时直接沿用，不因评分变化改道；只有目标失效或更高优先级事件才重选。
- 失效条件包括：地点不存在/已毁、所有权或外交关系变化、地形不可达、
  兵力低于任务要求、家族留守不足、部队进入战斗/不可用、领主死亡或被俘。
- 目标占用不写回存档，也不维护永久锁：每个战略周期从领主当前
  `current_state` + 目标派生占用计数；参战/不可用领主不计入。
- 同一战略周期内新选中的目标会立即登记占用，后续领主能看到并避开。
- 上限来自 `LordStrategyConfig`：`max_defenders_per_settlement`、
  `max_attackers_per_target`、`max_supporters_per_battle`。
- 战略任务期间 `_tick_party_tactical()` 跳过普通巡逻/路线与补给移动：
  - `DEFENDING` / `ATTACKING`：只处理目标附近可见敌军遭遇，不因远处战场放弃任务；
  - `SUPPORTING` / `RESPONDING`：沿用既有战场响应保持逻辑；
  - `RETREATING`：不主动加入新战斗。

### 4.5 战争进攻与防御判定

- 敌我关系只来自 `FactionManager` / `KingdomManager`，不维护 AI 敌对王国列表；
  目标必须 `SettlementData.owner_house_id` 与领主家族关系为 `HOSTILE`。
- 进攻评分由 `LordStrategyConfig` 集中配置：目标类型基础分（城镇 > 城堡 > 村庄）、
  与家族领地相邻加分、距离惩罚、目标附近敌军兵力惩罚、其他领主占用惩罚；
  野心性格提高城堡/城镇权重。
- 进攻前比较“自身 + 附近友军”与“目标守军 + 目标附近敌军”；
  低于性格调整后的优势比例、低于最低可战斗人数或家族领地无留守友军时不进攻。
- 防御威胁只统计真实敌对、可用、有兵的部队；低于
  `defense_min_threat_power` 的零星骚扰不打断征召/巡逻，`is_under_siege`
  始终视为威胁。
- 到达目标地点后只驻留/等待，并对附近敌军按既有视野与遭遇规则响应；
  **不修改 `owner_house_id`、不生成围城战斗、不绕过 `BattleManager`**。

### 4.6 性格权重与配置资源

- 新增 `LordStrategyConfig`（`Data/Lords/lord_strategy_config.tres`，只读，不进入存档），
  集中保存决策阈值、评分权重、占用上限、性格资源路径与回退性格。
- 新增 `LordPersonalityConfig`（`Data/Lords/Personalities/*.tres`）：
  `AGGRESSIVE`、`CAUTIOUS`、`LOYAL`、`AMBITIOUS`、`PRUDENT`，
  权重为 0..1；实际数值由 `AIManager` 读取，不在行为代码中按 ID 分支。
- 性格影响：
  - 好战降低进攻优势要求、提高撤退阈值；
  - 谨慎提高进攻/防御所需兵力优势、更早撤退；
  - 忠诚扩大友军支援半径；
  - 野心提高城堡/城镇目标评分；
  - 稳健在低补给时避免主动进攻。
- 任何性格都不会攻击友军、进入敌对封地招募、忽略战斗状态、修改封地所有权
  或绕过金币/兵源限制。
- `WorldInitializer` 为新世界 NPC 贵族写入稳定默认性格：
  领袖 `AMBITIOUS`、公爵 `AGGRESSIVE`、男爵 `PRUDENT`、
  骑士按顺序 `LOYAL` / `CAUTIOUS`；贵族配置可用 `personality` 显式覆盖。
  旧存档缺失性格时使用配置回退值，不重复初始化已有值。

### 4.7 行军兵力比较、追击/逃跑与逃兵（2026-12-04）

- **加权兵力**：`AIManager._party_power()` / `VillageCaravanManager._party_power()` 按兵种等级 1/2/3 = 1/2/4 求和，只统计 `is_alive()` 且非俘虏的成员；阵亡、伤兵登记为死亡、俘虏与非战斗人员不计。两处使用同一权重表，避免村民与领主判断不一致。
- **敌对来源**：只通过 `FactionManager.get_party_relation()`（家族/王国/个人宣战/特殊阵营）与 `VisionManager` 可见列表判断，不按名称、贴图或颜色推断。
- **领主野战追击**：无战略任务的领主每 `PARTY_DECISION_INTERVAL` 评估一次。只有自身加权兵力 `≥ 目标 + 8` 才追击；同一目标连续追击 12 游戏小时仍未接战则放弃，并记录 12 小时短期不再锁定该目标，随后重新评估其他目标。
- **领主逃跑**：视野内出现任意敌军 `≥ 自身 + 8` 时，立即清除追击/战场响应并远离最强敌军；该判断先于追击、战略任务（防御/支援/进攻）与补给，避免强敌贴脸时继续执行原目标。
- **补给优先**：低补给时先停止追击，再前往有库存的村庄/城镇采购（城堡除外）；若视野内已有 +8 强敌，则保命优先，交给逃跑逻辑。补给恢复后可重新选择追击目标。
- **逃兵**（`PartyKind.DESERTER` / `PartyAIType.DESERTER`）：使用同一套视野与加权兵力规则，但：
  - 不属于原家族/王国，不参与外交、家族封地管理、征召、领主巡逻与补给采购；
  - 与强盗/劫匪/其他逃兵保持中立，不互相攻击；与政治家族贵族部队、玩家、商队、治安队、村民敌对；
  - 只有 `≥ 目标 + 8` 才追击；视野内出现 `≥ 自身 + 8` 的敌军时立即逃跑；无目标时沿用简单巡逻点。
- 逃兵由 `DeserterManager` 在领主战死后延迟生成，不写入 `LordData`/`NobleData`；详见 `Combat_System.md` 与 `Save_System.md`。

## 5. 调度与性能

`AIManager` 使用时间累加器分频：

```text
每世界 tick:
    party_timer += 0.1
    lord_timer  += 0.1

    party_timer >= 1.0  → 部队战术决策，取模
    lord_timer  >= 30.0 → 领主战略决策，取模
```

- 卡顿后不补跑错过的时间桶，避免集中决策。
- 初期可接受 O(n²) 距离检查；部队数量上升后引入空间网格。
- 视野、遭遇与 AI 共享空间查询结果。
- AI 决策不得在 `_process` 中执行全量扫描。

## 6. 数据驱动参数

AI 参数应可配置：

- 决策间隔（`AIManager` 常量）。
- 视野与感知范围（`PartyData`/配置）。
- 攻击/防御/撤退兵力比、目标评分、占用上限
  （`Data/Lords/lord_strategy_config.tres`）。
- 招募阈值（`SettlementEconomyConfig`）。
- 性格权重（`Data/Lords/Personalities/*.tres`）。

领主战略参数不得散落在行为代码中；`AIManager` 只读取配置。

## 7. 随机性

- 使用统一随机源，避免不可复现。
- 后续将随机种子写入存档，保证读档后行为可复现。
- 测试中固定种子。

## 8. 实现状态

| 项 | 状态 |
|---|---|
| `AIManager` 分频调度 | 已实现 |
| 商队固定路线往返 | 已实现 |
| 治安队巡逻循环 | 已实现 |
| 玩家/战斗/失效部队跳过 | 已实现 |
| `FactionManager` 关系查询 | 已实现 |
| `VisionManager` 视野发现 | 已实现 |
| 强盗游荡 / 动态目标评分 / 追击 | 已实现（300/200/100，切换阈值 30） |
| 治安队拦截 / 保护商队优先 | 已实现 |
| 目标离开视野后清除 | 已实现 |
| 统一遭遇判定 / 攻击意图 | 已实现（`EncounterManager`，距离 50） |
| 玩家接近离屏战斗交互 | 已实现（加入/离开，独立暂停原因） |
| AI 对 AI 离屏战斗 | 已实现（每游戏小时结算伤亡，最多 48 小时） |
| 第三方响应 / 中途加入 | 已实现 |
| 玩家被主动拦截遭遇对话 | 已实现（底部 NPC 对话、领袖头像、`ENEMY_PURSUIT` 禁止离开） |
| 玩家主动追击接触 | 已实现（`focus_party_id` 作为显式交互意图，`PLAYER_INITIATED` 保留离开） |
| 中立/无关部队不自动打断 | 已实现（普通对话只对主动点击目标；自动遭遇需实际追击关系） |
| `UnitAI` | AI/玩家双模式、360°定向矩形、单次单目标、搜索/接近/攻击状态、外围进攻点、降速、实体碰撞、队形槽位与局部避让已实现；复杂战术/寻路 TODO |
| 远程单位 AI | 已实现：射程内站定射击、射程外接近、过近后撤、换目标、独立 3 秒冷却；无预判/齐射/弹药 |
| `LordAI` | 已实现战略优先级：战斗/战后冷却 → 强敌撤退 → 封地防御 → 友军支援 → 战争进攻 → 征召 → 补给 → 巡逻；目标保持/失效重选、派生占用分散、性格权重；围城/占领/军团 TODO |
| 领主战略配置 | `LordStrategyConfig` + `LordPersonalityConfig`；阈值、评分、占用上限与五种性格全部数据驱动 |
| 战略目标占用 | 由当前任务状态派生，不存档、无永久锁；参战/失效领主自动释放 |
| NPC 补给采购 | 已实现：低补给 → 最近有库存村庄/城镇 → 自有金币补至 7 天 → 浮字提示 |
| 空间查询 | TODO(阶段2) |
| 统一随机源 | TODO(阶段3) |

## 9. 待确认

- 部队 AI 是否需要“性格”影响。
- 离屏战斗的伤兵/俘虏、士气与长期平衡；当前已有按小时战力结算与随机波动。
- 大规模部队数量目标（决定空间索引与 LOD 策略）。
- 商队路线、巡逻点与强盗游荡点是否迁移到 `.tres` 配置资源（KI128）。
- NPC 追击玩家的遭遇阈值是否应按双方视野动态调整。

## 10. 专属巡逻点与家族骑士（阶段 6 新增）

- `PartyData.ai_patrol_points` 持久化每支部队的巡逻点数组。
- `AIManager._update_patrol_party()` 优先使用部队专属路线；为空时回退全局 `PATROL_POINTS`。
- 每个 NPC 家族一支 `<家族简称>骑士` 部队（当前 18 支），以 `PATROL` 类型围绕各自家族驻地巡逻，并由现有 `AIManager` 控制；不新增 NPC 管理 UI 或特殊地图逻辑。
- 东路强盗、荒野强盗沿用 `BANDIT` AI，只通过独立 `ai_route_settlement_ids` 与出生点区分。
- 家族不参与敌对判定：家族骑士属于 `FACTION_LOCAL`，与玩家中立；家族 `family_id` 仅由表现层读取。
- 大地图速度倍率在 `WorldMapManager` 统一应用，AI 仍按原始 `movement_speed` 做速度关系比较。

## 11. 战后交战冷却与恢复（阶段 6 后续）

- `PartyData.engagement_cooldown_until` 为运行时世界时间截止点，由 `BattleManager._unlock_session_parties()` 设置。
- `AIManager._is_in_post_battle_cooldown()` 在冷却期间：
  - 强盗：清除攻击意图与追击目标，恢复游荡路线；
  - 治安队：清除攻击意图与追击目标，恢复巡逻；
  - `_try_respond_to_battle()` 直接返回 false，不接近附近战斗。
- `EncounterManager.update_encounters()` 跳过任一方处于冷却的敌对组合，避免接触距离内逐 tick 重新开战。
- 冷却不写入存档；读档统一清零，AI 按当前世界状态重新决策。

## 12. 战后追击、强盗敌对与视野助攻（阶段 10）

### 12.1 追击与遭遇不再依赖移动状态

- `EncounterManager.update_encounters()` 只要求双方有效、关系敌对、距离进入遭遇半径，并且攻击意图或追击焦点成立；`MOVING` 不再是必要条件。
- 目标停下、转向或被其他战斗锁定时，AI 保留攻击意图与追击目标；战后冷却期间先脱离接触，冷却结束后重新评估。
- 玩家追击使用 `focus_party_id` + `FOLLOW_PARTY`；目标进入离屏战斗时 `WorldMapManager` 保留焦点并原地等待，战后自动恢复（详见 `World_Map_System.md`）。

### 12.2 强盗与贵族敌对

- 关系解析统一在 `FactionManager.get_party_relation()`：强盗（`party_kind == BANDIT` 或强盗阵营）对任何政治家族贵族（独立家族、统治家族、附庸家族、玩家家族）一律 `HOSTILE`。
- 不依赖名称；同家族/同王国、王国战争、商队中立与治安队友好规则不变。
- 因此强盗 AI 会将国王卫队、家族骑士、玩家部队都视为可追击目标；玩家家族也永久敌对（暂无外交/招安，KI511）。

### 12.3 视野门槛的战场助攻

- `VisionManager` 提供 `include_in_battle` 查询，使观察者能在 `sight_range` 内“看见”正在离屏战斗的参战方。
- `AIManager._try_respond_to_battle()` 仅在满足以下条件时响应：
  - 通过视野发现该战斗，且至少看见一名参战方；
  - 自身与战斗位置进入 `BATTLE_APPROACH_RADIUS`；
  - `BattleManager.get_join_side()` 返回有效侧。
- 发现后写入 `battle_response_id/until`，保持约 15 秒接近目标，避免视野抖动导致反复放弃。
- 商队不响应；家族骑士/卫队、强盗、治安队可以响应。
- 实际加入统一经 `EncounterManager`/`BattleManager`，复用既有 `BattleSession`，不新建战斗。

### 12.4 加入规则检查全部战斗侧

- 必须恰好存在一个与自身敌对的侧，且至少存在一个与自身非敌对的侧，才加入该非敌对侧。
- 与所有侧敌对时 `get_join_side()` 返回 -1，不自动生成第三战斗侧；全中立同样拒绝。
- 已处于其他战斗中的部队拒绝加入。
- 三方及以上多方战斗只能通过显式多方入口创建，不由助攻自动产生。

### 12.5 冷却与恢复

- 战后冷却仍由 `BattleManager` 统一设置；冷却期间 AI 恢复路线/巡逻或保持追击等待，任务层不反复发起遭遇。
- 冷却结束后强盗重新评分并追击，玩家追击也重新触发遭遇。
- 多场并行战斗结束后，幸存者统一回到 `AVAILABLE` 并由下一次 AI tick 恢复移动。
