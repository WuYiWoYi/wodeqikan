# 部队补给系统

**核心逻辑：** `Scripts/Core/World/supply_manager.gd`
**调度入口：** `Scripts/Core/World/world_simulation.gd`（`WorldTime` 日边界）
**数据持有：** 玩家 = `PlayerProfile`；NPC = `PartyData.inventory_data`
**状态：** 每日面包/草料消耗、玩家与 NPC 统一结算、缺口记录、采购需求查询已实现

---

## 1. 职责边界

| 负责 | 不负责 |
|---|---|
| 统计士兵与马匹每日需求 | 市场定价与库存 |
| 按游戏日边界扣除补给 | 决定“去哪里买、买多少” |
| 记录缺口（不会产生负数） | 修改部队移动目标 |
| 提供剩余天数与目标储备需求量 | UI 表现 |

`AIManager` 只使用 `SupplyManager` 的查询结果，再调用 `MarketManager` 完成采购；
`SupplyManager` 不包含任何市场或路线逻辑。

## 2. 消耗规则

| 对象 | 每日消耗 |
|---|---|
| 存活士兵（`current_hp > 0`） | 1 面包 |
| 已装备/实际编入部队的马匹 | 2 草料 |
| 背包中的独立马匹实例 | 1 草料 |
| 市场中待售马匹 | 不消耗 |

- 玩家部队的物品从 `PlayerProfile` 扣除；
- NPC 部队从自己的 `PartyData` 背包扣除；
- 玩家、NPC 贵族、村民队伍、商队及其他普通部队使用完全相同的字段、消耗量与缺口规则；
- 村民队伍仍不消耗人员面包（其背包是待交付货物），但马匹草料按同一拆分结算；
- 已装备马匹在士兵装备中、背包马匹在物品持有者中，两类马天然互不重复。

库存不足时：

```text
消耗量 = min(需求量, 当前库存)
库存   = max(0, 库存 - 消耗量)
缺口   = 需求量 - 消耗量
```

缺口写入 `PartyData.supply_bread_shortage` / `supply_fodder_shortage`，供 UI 与 AI 查询。

## 3. 时间驱动

`WorldSimulation.on_world_tick()` 每 tick 调用 `SupplyManager.update_daily()`：

- 读取 `TimeManager.get_date_parts()["total_days"]`；
- 与 `last_settled_day` 比较，只有跨日才结算；
- 暂停时 `world_tick` 不发出，因此不会消耗；
- 2 倍速只改变到达日边界的现实时间，不会重复结算；
- 一次跨越多个游戏日时按天补算（有上限保护）；
- 同一天多次 tick 不会重复扣粮。

`last_settled_day` 随存档保存。读档后：

- 有记录：从记录日继续；
- 旧存档无记录：以存档时刻所在游戏日作为起点，避免读档立即扣粮或重复扣同一天。

## 4. 关键查询

| 接口 | 说明 |
|---|---|
| `get_status(party)` | 面包/草料数量、食物合计、每日需求、剩余天数、低补给/耗尽标记、上次缺口 |
| `get_food_items(party)` | 当前参与每日消耗且持有的食物明细（目前只有面包） |
| `get_food_total(party)` | 按 `FOOD_ITEM_IDS` 汇总的实际可用食物数量；缺粮判断与结算统一使用该值 |
| `get_food_item_ids()` | 食物消耗分类的唯一来源；UI 不得另建食物列表 |
| `get_fodder_breakdown(party)` | 骑乘马/背包马数量与各自每日草料消耗（2/1）、总消耗 |
| `get_daily_fodder_consumption(party)` | 每日草料总需求，所有部队共用 |
| `settle_fodder(party)` | 仅结算草料（村民队伍等不消耗人员口粮的部队） |
| `has_low_supply(party)` | 剩余天数 ≤ 3 天（或需求为 0 时不算低） |
| `get_purchase_needs(party)` | 补到 7 天储备所需数量 |
| `settle_party(party)` | 单支部队结算一次（测试/特殊流程） |

`EventBus.party_supply_changed(party_id, is_food_empty, is_fodder_empty)` 只在“食物/草料真正耗尽”状态切换时广播，避免每 tick 刷提示；低补给状态仍由 `has_low_supply()` 供 AI 查询。世界日志只在 `is_food_empty` / `is_fodder_empty` 为真时写入“没有东西吃了”/“缺少草料了”；剩余天数 ≤ 3 但仍有库存时不报缺粮日志。

## 5. NPC 采购

`AIManager` 在每个 1 秒战术周期检查：

1. 非玩家、非强盗、有成员、未在战斗/追击/战后冷却；
2. `SupplyManager.has_low_supply()` 为真；
3. 在村庄/城镇（绝不选城堡）中找最近且仍有对应库存的市场；
4. 用部队自有金币购买，最多补到 7 天储备；
5. 通过 `MarketManager.execute_npc_trade()` 结算；
6. 成功后广播一次 `EventBus.npc_supply_purchased`，大地图在部队图标上方浮字。

NPC 采购不写玩家世界日志；只有玩家来源的交易产生 `PLAYER_TRADE` 日志。

## 6. 新世界初始补给

- 玩家：7 天份面包/草料；
- NPC：2 天份，并给予少量起始资金；
- 强盗不初始化市场补给；
- 旧存档升级 v6 时，只为完全没有补给记录的部队补 3 天起步物资，已管理过补给的部队不补发。

## 7. 边界

- 补给消耗只能在 `SupplyManager` 中发生，其他系统不得自行按天扣物品。
- 市场库存变化必须经过 `MarketManager`，AI 不直接改 `MarketData`。
- 马匹是否消耗草料只看“是否属于部队”，不看是否在场景中骑乘；实际编入部队的马匹 2/日，背包中的独立马匹 1/日。
