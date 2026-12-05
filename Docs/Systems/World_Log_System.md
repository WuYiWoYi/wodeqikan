# 世界日志系统

**核心数据：** `Scripts/Entities/Log/world_log_entry.gd`
**核心管理：** `Scripts/Core/World/world_log_manager.gd`
**UI：** `Scripts/UI/WorldMap/world_log_panel.gd`（大地图与村庄/城镇/城堡左下角共用）
**状态：** 数据生成、事件类型、时间、数量上限（20 条）、共享面板、滚动、自动刷新、大地图默认折叠/点击展开、村庄/城镇/城堡只读日志、村庄/城镇玩家交易日志、玩家相关性过滤、事件性质字体颜色与存档恢复已实现；2026-12-04 新增王国宣战、无王国玩家被宣战、玩家领地受攻/失守日志，并与屏幕重要事件提示共用同一组 `EventBus` 事实；2026-12-05 新增人物首次发现日志；NPC 补给采购只显示部队浮字，不写日志

---

## 1. 职责边界

```text
EventBus / 管理器事实
        ↓
WorldLogManager（格式化、限长、序列化预留）
        ↓ entry_added
WorldMap / Village WorldLogPanel（只读展示、滚动）
```

- 业务脚本不直接操作日志面板。
- `WorldLogManager` 只监听已经发生的事实，不创建战斗、不修改部队或地点。
- UI 只读取 `WorldLogEntry`，不修改日志数据。
- 日志历史保存在 `WorldContext.world_log_manager` 中，跨大地图/村庄/城镇/城堡场景存在。

## 2. 数据模型

### WorldLogEntry

| 字段 | 说明 |
|---|---|
| `event_type` | `OTHER` / `BATTLE_STARTED` / `BATTLE_FINISHED` / `PARTY_ELIMINATED` / `PLAYER_ENCOUNTER` / `SETTLEMENT_ENTERED` / `SETTLEMENT_EXITED` / `FIEF_RECRUITED` / `ADVENTURER_RECRUITED` / `NOBLE_DIED` / `HOUSE_LEADER_CHANGED` / `KINGDOM_PENDING` / `PLAYER_TRADE` / 外交系列 / `PLAYER_SUPPLY_LOW` / `PLAYER_CAPTURED` / `PLAYER_ESCAPED` / `KINGDOM_POLICY_CHANGED` / `KINGDOM_SETTLEMENT_CAPTURED` / `PLAYER_WAR_DECLARED` / `PLAYER_SETTLEMENT_UNDER_ATTACK` / `CHARACTER_DISCOVERED`（新类型只追加在枚举末尾，保持旧存档整数映射） |
| `category` | `PUBLIC`（公共重大事件）/ `PLAYER`（玩家个人）/ `FAMILY`（玩家家族）/ `KINGDOM`（玩家所属王国） |
| `tone` | `NEUTRAL`（中性，米白）/ `POSITIVE`（有利，绿色）/ `NEGATIVE`（不利，红色） |
| `world_time_seconds` | 事件发生时的世界累计秒数 |
| `time_text` | 生成时保存的世界时间文本（日期 + 时间段） |
| `text` | 显示文本 |
| `metadata` | 可选扩展数据（battle_id、party_id、settlement_id、house_id、kingdom_id 等） |

- `to_dict()` / `from_dict()` 已实现；日志通过 `SaveData.world_log` 持久化（Schema v3 起）。
- `category` / `tone` 随条目序列化；旧存档缺失时按 `event_type` 恢复默认值，不阻止读档。
- 读档后恢复最近最多 20 条历史；UI 滚动位置不保存。

### WorldLogManager

- `MAX_ENTRIES = 20`；底层、`to_dict()` 与 `load_from_dict()` 都按该上限裁剪，UI 只读取处理后的数据。
- 新日志进入后若超过 20 条，从最早记录开始删除；不采用“底层无限保存、只限制 UI”的做法。
- `add_event(type, text, metadata, category = -1, tone = -1)` 是其他世界事件的统一扩展入口；不传分类/性质时按事件类型取默认值。
- `set_political_context(noble_manager, house_manager, kingdom_manager, unit_manager)` 注入只读政治身份查询；未注入时（独立数据层测试）不启用过滤，避免硬依赖。
- `entry_added` 信号用于 UI 自动刷新。
- `to_dict()` / `load_from_dict()` 由 `WorldContext` 在保存/读档时调用。

## 3. 事件来源与文本

| 来源 | 事件类型 | 示例 |
|---|---|---|
| `EventBus.battle_started` | `BATTLE_STARTED` | 「A 部队 与 B 部队 发生了战斗。」（仅玩家参战） |
| `EventBus.battle_finished` | `BATTLE_FINISHED` | 「A 部队 击败了 B 部队。」「……平局结束。」「……撤退了。」（仅玩家参战） |
| `battle_finished` 结果中阵亡全部成员的部队 | `PARTY_ELIMINATED` | 「B 部队 已被消灭。」（仅玩家参战） |
| `EventBus.player_encounter_requested` | `PLAYER_ENCOUNTER` | 「玩家部队 与 A 部队 发生了遭遇。」 |
| `EventBus.settlement_entered` | `SETTLEMENT_ENTERED` | 「玩家进入了巴里。」 |
| `EventBus.settlement_exited` | `SETTLEMENT_EXITED` | 「玩家离开了巴里。」 |
| `EventBus.fief_recruited` | `FIEF_RECRUITED` | 「你在埃克托村征召了 1 组采邑。」（NPC 征召不写日志） |
| `EventBus.adventurer_recruited` | `ADVENTURER_RECRUITED` | 「你在埃克托村招募了冒险者阿拉丁。」（NPC 招募不写日志） |
| `MarketManager.execute_player_trade()` | `PLAYER_TRADE` | 「你在伯克纳尼亚交易市场购买了普通战马 ×1，支付 100 金币。」“你在巴里购买了面包 ×10，支付 20 金币。” |
| `EventBus.party_supply_changed` | `PLAYER_SUPPLY_LOW` | 「你的部队没有东西吃了！」「你的部队缺少草料了！」（仅玩家部队且切换到不足） |
| `EventBus.player_captured` | `PLAYER_CAPTURED` | 「你被俘虏了！」 |
| `EventBus.player_escaped` | `PLAYER_ESCAPED` | 「你成功逃脱了！」「你获释了。」 |
| `EventBus.kingdom_policy_changed` | `KINGDOM_POLICY_CHANGED` | 「伯克纳尼亚 通过了「……政策」。」（公共事件） |
| `EventBus.kingdom_war_declared` | `DIPLOMACY_WAR_DECLARED` | 「伯克纳王国 向 泰纳公国 宣战。」 |
| `EventBus.player_war_declared` | `PLAYER_WAR_DECLARED` | 「弗拉尼王国向你的家族宣战。」／「弗拉尼王国向你宣战。」 |
| `EventBus.settlement_under_attack` | `PLAYER_SETTLEMENT_UNDER_ATTACK` | 「你的家族领地埃克托村正在遭受攻击。」／「你的王国领地……正在遭受攻击。」 |
| `EventBus.settlement_ownership_changed` | `KINGDOM_SETTLEMENT_CAPTURED` / `DIPLOMACY_SETTLEMENT_LOST` | 「你的王国攻占了……」／「你的王国失去了……」／「你的家族失去了……」 |
| `CharacterDiscoveryManager.discover_character()` | `CHARACTER_DISCOVERED` | 「你新结识了伯克纳王国的国王阿尔斯兰。」「……的封臣……」「……家族的领袖……」「……家族的成员……」「……村的头人……」「……城的商人……」「……城的铁匠……」 |
| `EventBus.npc_supply_purchased` | 不写日志 | 大地图在部队图标上方显示「补给 面包+X 草料+Y」 |
| `WorldLogManager.add_event()` | `OTHER` 或扩展类型 | 预留任务、经济、外交等事件 |

- 战斗开始按 `BattleSession.side_index` 组合双方名称；多方战斗会列出全部战斗侧。
- 世界可同时存在多场战斗：`_on_battle_started(battle_id)` 必须通过 `BattleManager.get_battle(battle_id)` 关联本场会话，不得读取 `current_battle`。
- 战斗结束使用该场 `BattleResultData` 的获胜/失败侧与撤退侧生成文本；`_battle_sessions` 按 `battle_id` 独立保存与清理。
- 每场战斗的开始、结束与每个被消灭部队只记录一次；一场战斗的开始/结束不会关联到另一场。
- 战斗日志只在玩家部队参与该场战斗时写入；其他王国的普通部队交战、NPC 之间战斗属于世界模拟细节，不进入玩家日志。
- 玩家获胜/敌方被消灭为绿色，玩家失败/撤退/玩家部队被消灭为红色；平局或中止为中性。
- 玩家交易只在 `MarketManager` 成功提交后写入；`metadata` 保存 `settlement_id`、`purchased_items`、`sold_items`、`purchase_total`、`sale_total`、`gold_paid`、`gold_received` 与 `net_gold`。
- 玩家在村庄购买面包/草料与在城镇交易市场买卖使用同一条 `PLAYER_TRADE` 日志路径，文本按地点与商品生成。
- 交易来源由 `MarketManager.TradeSource` 区分：`PLAYER` 写入本日志；`NPC` 交易不写入世界日志。阶段 12 起 NPC 补给采购成功后只广播 `EventBus.npc_supply_purchased`，由大地图在对应部队图标上方显示一次浮字。
- 王国宣战、无王国玩家被宣战、玩家领地受攻/失守由 `EventBus` 既成事实生成日志；`ImportantEventBanner` 订阅同一组信号显示屏幕上方短提示，二者不各自判定事件。
- 人物首次发现由 `CharacterDiscoveryManager.discover_character()` 统一写入：仅在玩家首次成功进入 NPC 对话时触发，
  先更新发现状态，再写一条 `PLAYER` 类别日志并广播 `EventBus.character_discovered`；
  重复对话、玩家本人、未知人物与未存活 NPC 不写日志，也不显示屏幕提示。
  身份文本按当前贵族/家族/王国或村庄头人/城镇要人数据动态生成，不维护静态人物描述副本。

### 3.1 玩家相关性过滤与事件性质

日志只展示与玩家当前身份相关的事件，过滤在世界日志数据层完成，不影响事件源、世界模拟、外交、经济或 AI：

- `PUBLIC`：公共重大事件（王国宣战/停战/政策、重大外交）。始终展示。
- `PLAYER`：玩家个人事件（交易、补给不足、被俘/逃脱、参战胜负、玩家征召/招募、进出地点）。始终展示。
- `FAMILY`：玩家当前家族事件（家族成员被俘、被赎、逃脱、死亡、家族领袖变更等）。按事件发生时的玩家家族 `house_id` 判定；事件元数据只有 `noble_id` 时通过 `NobleManager` 解析家族。
- `KINGDOM`：玩家当前所属王国事件（所属王国封地得失、政策等）。玩家无王国时不展示；元数据中的 `kingdom_id` / `from_kingdom_id` / `to_kingdom_id` / `declaring_kingdom_id` / `target_kingdom_id` 等任一与玩家王国一致即视为相关。
- 无关王国的普通军事行动、NPC 移动/招募/交易、村庄候选池增减、无关家族领主事件不写入玩家日志。
- 分类与性质在事件产生时确定（来源可显式传入 `category` / `tone`），日志 UI 不按中文关键词或颜色推断规则。
- 事件性质的默认映射由 `WorldLogEntry.default_category_for()` / `default_tone_for()` 提供；显式传入优先。旧存档条目缺少字段时使用同一默认映射。

## 4. 大地图 / 村庄日志面板

`WorldLogPanel` 是独立共享组件，大地图、村庄、城镇与城堡场景各自实例化，读取同一个 `WorldLogManager`，不创建第二套日志数据。

- 所有场景都固定在屏幕左下角（`CanvasLayer` UI），不随摄像机移动；位置、尺寸、字体、颜色与折叠状态由同一组件决定。
- 标题「世界日志」+ `ScrollContainer` + `VBoxContainer`。
- 新日志从 `entry_added` 信号进入，自动重建条目并滚动到最新事件。
- 历史条目超过面板高度时可滚动查看。
- 大地图日志可使用鼠标展开/折叠/滚动；村庄、城镇、城堡只显示日志，不解锁鼠标交互，输入策略见 4.1。
- 面板不显示时数据仍保留在 `WorldLogManager` 中；重新进入大地图会按当前历史重建。
- 字体颜色只读取 `WorldLogEntry.tone`：`NEGATIVE` 红色、`POSITIVE` 绿色、`NEUTRAL` 米白；完整面板与折叠态共用同一映射，不按文本关键词判断。
- 过滤、颜色与内容变化不改变原有滚动、折叠/展开、标签池复用与 20 条上限行为。

### 4.1 折叠态与只读模式（2026-11-27，2026-11-30 扩展为最近 10 条，2026-12-04 扩展到小场景）

- 大地图实例调用 `WorldLogPanel.set_collapsible(true)`，默认折叠并可用鼠标展开。
- 村庄、城镇、城堡实例同样调用 `set_collapsible(true)` 与 `set_interaction_enabled(false)`：折叠规则、字体、颜色、底板与位置和大地图一致，但整块面板及全部子控件使用 `MOUSE_FILTER_IGNORE`。
- 只读模式不改变日志文本、可见性、折叠状态或数据源；日志继续通过 `entry_added` 自动更新，不阻挡场景 NPC、建筑与角色交互。
- 折叠态显示最近 `COLLAPSED_ENTRY_LIMIT = 10` 条事件文本，按现有日志顺序排列（最新在下方）；不足 10 条时显示实际条数，空历史显示「暂无世界事件」。
- 折叠态固定使用 10 个标签池节点：最新一条始终是 `WorldLogCollapsedText`，其余为 `WorldLogCollapsedEntry_0..8`；刷新只更新文本与可见性，不重建节点。隐藏 Panel 底板、标题、分隔线、滚动区域与滚动条。
- 折叠面板高度按可见条目数动态计算（单行截断文本 + 内边距），不超过完整面板高度；面板仍锚定左下角，不改变原有位置。
- 折叠时面板 `mouse_filter = IGNORE`，不拦截地图点击；可展开区域为所有可见事件文本矩形的并集，空白区域不参与交互。
- 点击任一日志文本展开完整面板；展开态 `mouse_filter = STOP`，面板自身区域内的点击与滚动不再落到地图；展开态日志数量与布局不变。
- 日志展开后，点击其矩形之外任意位置（地图或其他 UI）都会折叠。折叠/展开判断在 `WorldMap._input`/`_unhandled_input` 中完成，不改变其他交互本身。
- 折叠状态不属于永久状态；事件新增只更新文本与历史，不改变当前展开/折叠状态；折叠窗口随新日志前移，始终只保留最新 10 条。
- 折叠/展开不销毁任何节点；`WorldLogEntry_*`、标题与滚动区域始终存在，仅切换可见性。

## 5. 持久化

- Schema v3 起 `SaveData.world_log` 保存 `world_log_manager.to_dict()`。
- 只保存最近 `MAX_ENTRIES`（20）条；不保存 UI 滚动位置、节点或未读状态。
- 读档数据超过 20 条时立即裁剪为最新 20 条；保存时也只写入最新 20 条。
- `WorldContext.load_from_save_data()` 在恢复地点后调用 `world_log_manager.load_from_dict()`。
- 旧存档缺少 `world_log` 时历史为空，不阻止读档。

## 6. 测试

- `Tests/UnitTests/world_log_manager_test.tscn`：事件类型、玩家参战战斗文本与性质、NPC 战斗不写日志、遭遇/地点/征召/冒险者文本、扩展事件、旧存档分类/性质补齐、20 条上限/第 21 条淘汰/100 条读档裁剪、`PLAYER_TRADE` 序列化。
- `Tests/SystemTests/world_log_ui_test.tscn`：左下角固定面板、自动刷新、滚动区域、20 条显示上限、不阻挡地图移动；默认折叠显示最近 10 条（含新增后窗口前移）、点击文本展开、点击其他区域折叠、折叠面板不拦截输入；有利/不利/中性字体颜色与折叠态颜色。
- `Tests/SystemTests/village_scene_test.tscn` / `settlement_scenes_test.tscn`：小场景复用同一面板，位置/宽度/字体/颜色/折叠状态一致；日志持续更新，全部控件鼠标穿透，不阻挡 NPC 交互。
- `Tests/UnitTests/market_manager_test.tscn`：玩家交易写日志、失败不写日志、NPC 来源不写日志。
- `Tests/SystemTests/town_market_ui_test.tscn`：成功确认后新增一条交易日志。
- `Tests/SystemTests/fief_adventurer_system_test.tscn`：采邑/冒险者日志文本与去重。
- `Tests/SystemTests/fief_adventurer_ui_test.tscn`：村庄共享日志面板。

## 7. 未实现

- 按事件类型筛选与未读计数。
- 点击日志跳转到部队/地点。
- 战报详情与更长历史。
