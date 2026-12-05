# 贵族 / 家族 / 王国体系

**状态：** 阶段 8 已交付；2026-11-27 补全为六方势力（统治家族 + 附庸家族 + 民族），并改为家族独占领地所有权、17 家族 51 名指定贵族；2026-11-30 新增王国系统界面（家族/政策/外交）、政策静态配置与结盟关系，并完成家族整行点击、政策/外交双栏布局与系统窗口放大
**相关代码：** `Scripts/Entities/Noble/`、`Scripts/Entities/House/`、`Scripts/Entities/Kingdom/`、`Scripts/Core/World/noble_manager.gd`、`house_manager.gd`、`kingdom_manager.gd`、`faction_manager.gd`、`world_initializer.gd`
**存档：** Schema v15（政治字段自 v5 起为 `nobles` / `houses` / `kingdoms`，保留 `lords` 兼容副本；v10 追加 `people_name` 等可选字段；v11 为金币与村庄经济字段；v12 新增 `diplomacy` 双边关系、议和/贡金与家族/王国财政；v13 新增玩家/AI 贵族 `prestige`；v14 新增城堡人口/驻军初始化标记；v15 新增村庄头人与独立个人关系）

---

## 1. 层级

```text
王国 KingdomData
├── 统治家族 id（ruling_house_id）
├── 国王 noble id（king_noble_id）
├── 附庸家族 id 列表（vassal_house_ids）
├── 敌对王国 id 列表（enemy_kingdom_ids）
├── 结盟王国 id 列表（allied_kingdom_ids）
├── 文化 id（culture_id）
└── 政策启用状态（policy_states: { policy_id: bool }）

家族 HouseData
├── 领袖 noble id（leader_noble_id）
├── 贵族 id 列表（noble_ids）
├── 封地 id 列表（fief_ids）
├── 所属王国 id（kingdom_id）
├── 宗主家族 id（overlord_house_id）
├── 旗帜/视觉家族 id（banner_id）
├── 文化 id（culture_id）
└── 玩家家族标记（is_player_house）

贵族 NobleData（extends LordData）
├── 名称、family/house、爵位 rank
├── 宗主 noble id（liege_noble_id）
├── 家族领袖标记 is_house_leader
├── 国王标记 is_king
├── 指挥部队 party_id
├── 文化 id（culture_id）
└── 存活 is_alive
```

每个贵族独立指挥一支部队；附庸家族保留自己的领袖、贵族、部队与封地。

### 1.1 文化字段

- `HouseData.culture_id` 来源为 `banner_id → FamilyConfig.culture_id`；附庸关系不改变家族文化。
- `KingdomData.culture_id` 初始跟随统治家族文化（`ruling_house_id`）。
- `NobleData.culture_id` 初始化时与所属家族一致；玩家贵族跟随所选身份文化。
- 地点文化由 `SettlementData.culture_id` 独立保存，初始按视觉家族文化确定一次，之后不因领地易主重算。
- 文化目前只用于展示、姓名池与资料归属；不参与阵营、外交、战争、关系或玩法加成判定。
- 旧存档缺失文化字段时由 `WorldContext._backfill_political_cultures()` / `SettlementManager.ensure_cultures()` 按上述既定来源补齐一次，已有值不覆盖。

## 2. 爵位

| 值 | 名称 | 说明 |
|---|---|---|
| 1 | `KNIGHT` | 骑士；玩家初始爵位 |
| 2 | `BARON` | 男爵；巴里/墨西西等家族领袖 |
| 3 | `DUKE` | 公爵 |

## 3. 校验规则

`NobleData.validate()` / `HouseData.validate()` / `KingdomData.validate()` 与初始化器共同保证：

- ID 唯一；引用对象存在。
- 贵族不得以自己为宗主；宗主链不得成环。
- `is_house_leader` 必须与家族 `leader_noble_id` 一致。
- `is_king` 必须与王国 `king_noble_id` 一致。
- 一个家族最多属于一个王国。
- 家族/王国的领袖/国王必须存活；否则进入待定状态。

初始化失败（缺引用、重复 ID、归属不一致）会阻止新游戏创建。

## 4. 领袖死亡与选举

- 通过 `NobleManager.kill_noble(lord_id)` 标记死亡。
- 若死者是家族领袖：在存活贵族中按 **爵位降序 → 稳定 ID 升序** 选举新领袖，并更新 `is_house_leader`。
- 若死者是国王：先重选家族领袖，再将该领袖设为王国国王，并同步 `is_king`。
- 没有可选举贵族时：家族 `pending_leader = true`；王国 `pending_king = true`，不崩溃、不自动灭国。
- 直接修改 `is_alive` 绕过 `kill_noble()` 不会触发选举（见 Known_Issues）。

## 5. 封地与征召

- `SettlementData.owner_house_id` 是政治所有权的唯一字段；`family_id` 只决定地点旗帜，不参与授权。个人所有者字段已删除。
- 初始世界由 `_family_specs()` 显式配置 17 家族的 59 处领地；塞洛斯要塞、巴达洛斯要塞无主。重建地图不按位置推断所有权。
- 家族领袖、男爵、骑士或称号变化都不改变所有权；所有权只随 `owner_house_id` 变化。
- 仅村庄可征召采邑。
- `FiefRecruitmentManager.is_authorized_owner(settlement, lord_id)` 是唯一授权判断，条件：
  - 请求者是存活贵族，且 `noble.house_id == settlement.owner_house_id`。
  - 同家族全部成员（领袖、男爵、骑士、普通成员）权限一致，没有个人所有者旁路。
- `can_recruit()` 先调用该授权判断；地点面板、事件中心与头人对话共用同一结果，不各自复制规则。
- 贵族冒险者招募也调用同一 `is_authorized_owner()`，不另写贵族权限规则；所有权变更立即影响下一次招募判断。
- 家族面板复用 `HouseManager.get_house_nobles()` 与 `SettlementData.owner_house_id` 实时读取部队和封地，不建立第二套家族成员或封地缓存；左上角家族旗帜按 `HouseData.banner_id` 读取现有资源，封地条目内复用地点建筑美术，人口/繁荣度使用共享图标行，不再显示“管理者”文本。

## 6. 关系与战争

`FactionManager` 提供统一查询：

| 方法 | 说明 |
|---|---|
| `get_party_relation(a, b)` | 两支部队的关系 |
| `get_house_relation(a, b)` | 两个家族的关系 |
| `are_houses_hostile(a, b)` | 家族是否敌对 |
| `is_party_hostile(a, b)` | 部队是否敌对 |
| `is_party_friendly(a, b)` | 部队是否友好 |
| `is_party_neutral(a, b)` | 部队是否中立 |
| `get_hostile_kingdoms_for_house(house_id)` | 某家族（含其所属王国）的敌对王国列表 |
| `get_hostile_independent_houses_for_kingdom(kingdom_id)` | 与某王国敌对的独立家族列表 |
| `get_hostile_independent_houses_for_house(house_id)` | 与某家族敌对的独立家族列表 |

敌对聚合查询只组合上述统一关系判定，不维护第二套敌对数据：

- 属于王国的家族，其敌对王国来自 `KingdomManager.get_enemy_kingdoms(kingdom_id)`。
- 独立家族按 `get_house_relation()` 逐一检查王国成员家族，只有明确敌对才计入。
- 结果按 ID 稳定排序，供百科等只读 UI 使用。

优先级：

1. 双方都有政治家族：以家族/王国关系为准。
2. 一方或双方无家族：回退到阵营关系。
3. 玩家未加入王国时默认中立；只有显式设置敌对方时才会敌对。贵族身份可能因所属家族而自动与王国同阵营。
4. 王国开战会把敌对关系传播到双方所有成员家族。

部队的政治身份解析：

- `PartyData.leader_noble_id` → `NobleData.house_id`。
- 若无贵族，则通过 `PartyData.family_id` → `HouseManager.get_house_by_banner_id()` 映射视觉家族到政治家族。
- 都没有时使用 `PartyData.faction_id`。

### 6.1 以玩家为中心的阵营关系（2026-11-27）

`FactionManager` 新增统一接口，返回 `PlayerRelation.ALLIED / NEUTRAL / HOSTILE`：

| 方法 | 说明 |
|---|---|
| `get_player_relation_for_house(house_id)` | 家族与玩家的关系 |
| `get_player_relation_for_party(party_id)` | 部队与玩家的关系 |
| `get_player_relation_for_settlement(settlement_id)` | 地点与玩家的关系（权威归属 `owner_house_id`） |
| `get_player_relation_for_kingdom(kingdom_id)` | 王国与玩家的关系 |

判定顺序：

1. 玩家家族本身 → 同阵营。
2. 玩家主动宣战记录（家族或王国）→ 敌对。该记录优先于王国关系。
3. 玩家未加入王国 → 其余目标中立，不从其他王国外交推导同阵营。
4. 目标家族与玩家所属王国相同 → 同阵营。
5. 玩家所属王国与目标家族王国处于战争 → 敌对。
6. 其余中立。

- `get_house_relation()` 在任一方是玩家家族时改为委托上述接口，因此 AI、遭遇、战斗与百科自动获得同一结果。
- 玩家本人部队仍为 `PartyData.player_party_id` 特判；玩家所属家族、加入的王国与当前政治身份是三个不同概念，不互相替代。
- 玩家是国王属于“玩家家族所属王国”的特例：其成员家族与建筑通过王国归属判定为同阵营，不通过玩家个人家族 ID 推导。
- 身份配置决定玩家开局政治归属：`identity.family_id` → `HOUSE_*`，王国由 `HouseData.kingdom_id` 推导。`identity.independent_house = true` 时初始化跳过该家族对应的王国注册，家族保持 `kingdom_id` 为空，玩家只是家族领袖。
- 文化、出生地点、地点视觉旗帜 `family_id`、建筑/部队显示名称都不参与阵营判定；无政治家族或无归属时默认中立，不默认绿色。
- 地点阵营只认 `owner_house_id`；无主地点保持中立，即使其视觉旗帜属于某家族或王国。

### 6.2 玩家主动攻击宣战

- 玩家主动攻击的唯一识别入口是 `WorldMap.begin_battle_with_party()`：只有战斗会话真正创建成功后才调用 `FactionManager.declare_player_hostility_against_party(target_party_id)`，战斗内每次伤害结算不会重复触发。加入友军既有战斗属于协战，不触发宣战。
- 玩家主动攻击任何有指挥贵族的部队时，先通过 `RelationshipManager` 将被攻击贵族与玩家的个人关系降低 10 点（`FactionManager.PLAYER_ATTACK_RELATION_PENALTY`）；无贵族的强盗/商队不产生关系变化。
- 目标无政治家族（强盗、商队等）不产生家族/王国宣战，继续使用原阵营关系。
- 目标属于王国 A：玩家与目标家族敌对，同时记录王国 A 为玩家敌对王国；王国 A 所有成员家族与所属建筑敌对。
- 目标为独立家族：只有该家族敌对，不扩展到其他家族，不产生王国宣战。
- **玩家已有王国且目标属于其他王国**：调用 `KingdomManager.declare_war()` 建立正式王国战争；双方王国成员家族按既有规则互相敌对。`KingdomManager` 只在战争关系真正新增时广播 `EventBus.kingdom_war_declared`，世界日志与重要事件提示共同消费该事实。
- **玩家属于独立家族**：目标王国整体与玩家家族敌对，记录在 `player_hostile_kingdom_ids`，并通过 `EventBus.player_war_declared(..., player_has_house = true)` 广播“王国向你的家族宣战”；不创建王国间战争，也不把玩家家族加入目标王国。
- **玩家没有家族**：同样记录目标王国与目标家族敌对，通过 `player_war_declared(..., player_has_house = false)` 广播“向你宣战”；不会凭空创建玩家家族，也不改变玩家身份。
- `FactionManager.get_party_relation()` 对玩家本人部队统一委托 `get_player_relation_for_party()`，因此无家族玩家被王国宣战后，AI 与战斗系统无需另写规则即可识别敌对。
- 玩家主动宣战记录由 `FactionManager.to_dict()` / `load_from_dict()` 保存到 `SaveData.factions` 的 `player_hostile_house_ids` / `player_hostile_kingdom_ids`（增量字段，缺失时为空，不升级 Schema）。
- 关系变化后广播 `EventBus.faction_relations_changed`；大地图据此刷新部队外环与建筑名称底板，不每帧重算政治关系。
- 重要外交/战争/领地的屏幕上方短提示由独立 `ImportantEventBanner` 订阅同一组事实信号，不参与规则结算；日志与提示不会各自判定一次。
- 当前尚未实现玩家加入/退出王国、成为国王的运行时流程；这些流程落地时需广播同一事件以刷新 UI。

## 7. 视觉家族与政治家族

- `FAMILY_*` 是 `FamilyConfig` 的视觉配置 ID（旗帜、罩袍、缨饰、长矛）。
- `HOUSE_*` 是政治实体 ID。
- `HouseData.banner_id` 保存对应的 `FAMILY_*`。
- 读档迁移通过 `banner_id` 把旧存档中的 `FAMILY_*` 解析为现有 `HOUSE_*`，避免重复创建家族。
- 地点旗帜取自 `SettlementData.family_id`，政治归属只取自 `owner_house_id`；两者可以不同。例：灰石堡垒旗帜为伯克纳家族（`FAMILY_BURKNANIA`），所有权属于巴里家族。
- 新增家族时若不配置旗帜，关系解析会回退到阵营关系。

## 8. 初始世界（六方势力，2026-11-27）

| 王国 | 民族 | 统治家族 | 统治者 | 附庸家族 |
|---|---|---|---|---|
| 伯克纳王国 `KINGDOM_BURKNANIA` | 多拉曼人 | `HOUSE_BURKNANIA` | 奥东·德·伯克纳 | 奥德斯特、埃克托、巴夫勒、巴里 |
| 弗拉尼王国 `KINGDOM_FRANI` | 布吉多人 | `HOUSE_FRANI` | 奥利维耶 | 丁达尼、康利亚、米奇奇 |
| 洛里亚克王国 `KINGDOM_LORIAK` | 洛里斯人 | `HOUSE_LORIAK` | 菲利普 | 奥林、墨西西、罗斯维克 |
| 泰纳公国 `KINGDOM_TAINA` | 蒙卡人 | `HOUSE_TAINA` | 贝洛夫 | 无 |
| 瓦勒蒙联盟 `KINGDOM_VALEMON` | 蒙卡人 | `HOUSE_VALEMON` | 卢卡 | 克里卡 |
| 瓦伊拉伯国 `KINGDOM_VAILA` | 布吉多人 | `HOUSE_VAILA` | 瓦尔登 | 无 |

- 初始六方全部和平，`enemy_kingdom_ids` 为空；战争只由显式 `declare_war()` 产生，并传播到双方成员家族。
- 统治者的展示称号统一为“国王/统治者”，不按公国/联盟/伯国改写；爵位字段仍按配置保留（伯克纳/弗拉尼/洛里亚克/泰纳为 `DUKE`，瓦伊拉/瓦勒蒙为 `BARON`）。
- 当前共 17 个正式家族、50 名 NPC 贵族、55 支部队（50 名 NPC 贵族各 1 支 + 玩家 + 商队 + 3 支强盗）；默认贵族身份（埃克托次子）替代埃克托家族一名预设骑士，世界共 51 名贵族（含玩家）。平民身份保留 51 名 NPC 贵族与 56 支部队。
- 身份替代在数据生成阶段执行：`IdentityDefinition.replaces_noble_name` 在所属家族内精确匹配一名预设 NPC，被替代者不会创建贵族记录或独立部队；埃克托次子替代 `阿马里·德·埃克托`，丁达尼骑士替代 `戈弗雷`，瓦伊拉领袖替代 `瓦尔登`。原家族领袖保留，家族成员数不因玩家加入而增加；读档不重新执行替代。
- 每位 NPC 贵族独立指挥一支家族部队（`<简称>骑士`，非领袖使用 `<贵族名>骑士`），不再是一个家族仅一名贵族。
- 初始 59 处地点有家族所有者，塞洛斯要塞、巴达洛斯要塞无主；所有权只由 `owner_house_id` 表达，家族领袖、爵位与称号变化不影响所有权。
- 不创建 `HOUSE_PLAYER`。贵族身份复用正式家族（埃克托/丁达尼/瓦伊拉）并创建玩家贵族；平民身份不创建贵族记录，`get_player_house()` / `get_player_noble()` 返回 `null`。
- 贵族身份若 `starts_as_house_leader`，玩家接管家族领袖；`independent_house = false` 时同时成为该王国国王，`true` 时跳过该王国注册、家族保持独立（瓦伊拉领袖：世界为 5 个王国 + 独立瓦伊拉家族）。否则保留原 NPC 领袖并让玩家效忠。
- 重建地图的位置、旗帜、民族与附庸名称不会自动生成封地、战争或外交关系；所有所有权均来自 `_family_specs()` 的 Settlement ID → 家族 ID 配置。

### 8.1 个人声望（2026-12-02）

- 玩家与每名 AI 贵族各自拥有独立的非负整数声望 `prestige`，不是家族/王国公共资源，也不等同于 `NobleData.relationships` 关系度。
- 玩家声望保存在 `PlayerProfile.prestige`（与玩家金币/背包同一持久化入口）；AI 贵族声望保存在 `NobleData.prestige`。二者不互相写入。
- 初始值来自静态资源 `Data/Prestige/prestige_config.tres`：`player_starting_prestige`、`npc_lord_starting_prestige`；代码不写第二套数值。
- 新游戏只初始化一次；旧存档缺少字段时由 `WorldContext` 按配置补齐一次，再次读档不会重复发放。本次不实现声望消耗、上限或获取规则。
- 左上角 `TopBarLeft` 横向状态区以现有美术展示生命值、个人声望、金币、移速、食物与草料；数值每帧读取真实数据，变化后立即刷新，不再另建下方独立面板。

## 9. 持久化

Schema v5 新增：

- `nobles: { noble_id: {...} }`
- `houses: { house_id: {...} }`
- `kingdoms: { kingdom_id: {...} }`

玩家个人宣战记录从 2026-11-27 起写入既有的 `factions` 容器：

- `factions.player_hostile_house_ids`：玩家主动攻击后保持敌对的家族 ID。
- `factions.player_hostile_kingdom_ids`：玩家个人宣战的王国 ID。
- 旧存档缺失该容器时视为空表；静态阵营关系与默认外交仍由各管理器重建。

保留 `lords` 作为兼容副本，`lord_manager` 与 `noble_manager` 指向同一实例。读档会：

1. 恢复政治实体。
2. 校验引用/循环/归属。
3. 通过 `banner_id` 解析家族。
4. 重建部队、封地与关系链接。

## 10. 王国系统界面（2026-11-30）

大地图右上角新增「王国」入口，只有玩家家族所属王国有效时启用；判断统一走 `WorldContext.get_player_kingdom()`，不读取按钮或 UI 状态。家族加入/退出、建立王国、王国失效后入口按实际数据自动更新。

主界面为独立覆盖层 `KingdomPanel`，顶部展示王国名称、统治家族旗帜、国王与成员家族数量；板块为「家族 / 王国政策 / 外交」，默认家族，切换不关闭面板。窗口尺寸按视口宽高的 86% 计算并保留边距（`MapUiKit.fit_panel_size()`），内容仍由容器与滚动区域排布。

- **家族板块**：左侧列表由 `KingdomManager.get_all_houses_of_kingdom()` 动态生成（旗帜、名称、领袖、统治/附庸身份），默认优先选中玩家家族，否则统治家族；右侧基本信息、封地（`HouseManager.get_house_settlements()`）、兵力（贵族 `party_id` → 真实 `PartyData`）与综合信息预留区均实时读取，不保存副本。空封地/空部队显示空状态，查看不修改任何数据。家族旗帜作为条目按钮自身的图标，点击旗帜、名称、空白处或简略信息均命中同一按钮，不存在独立旗帜点击逻辑。玩家真实家族归属等于当前家族时，玩家自己的 `PartyData` 也会作为独立条目展示并计入总兵力；按 `party_id` 去重，不通过名称字符串判断玩家身份，NPC 领主部队与城堡驻军仍分别统计。
- **政策板块**：左侧为政策列表（图标、名称、启用状态），右侧为选中政策详情（图标、名称、完整描述、效果描述、当前状态与启用/禁用按钮）。配置来自 `Data/Kingdoms/Policies/*.tres`（`KingdomPolicyConfig`），启用状态存入 `KingdomData.policy_states`；读取时缺失键回退到 `default_enabled`，旧存档无需迁移。启用/禁用唯一写入口是 `KingdomManager.set_policy_enabled()`，成功后广播 `EventBus.kingdom_policy_changed`，不在此结算效果；状态切换后保持当前选中政策。
- **外交板块**：左侧为其他有效王国列表（旗帜、名称、统治家族、和平/战争/结盟状态），右侧为选中王国详情。详情左列为玩家所属王国，右列为目标王国，各显示旗帜、名称、统治家族与国王；中间为总兵力/总封地双向对比条，两侧数值始终以文本展示，长条只做相对比例表现。下方显示统一外交状态（和平 / 战争 / 和平协议（贡金中））、双向和平指数、双向战争指数，以及贡金协议的支付方、接收方、每日金额、剩余天数与上次支付日。状态统一由 `DiplomacyManager.get_diplomacy_status_text()` / `KingdomManager.get_diplomatic_status()` 解释；列表不展示玩家自己的王国，也不展示失效王国。当前只读展示，无宣战/议和/结盟操作 UI。

## 11. 结盟与外交接口

- `KingdomData.allied_kingdom_ids` 与 `enemy_kingdom_ids` 一样对称保存；`declare_alliance()` / `end_alliance()` 是唯一写入入口，`are_allied()` / `get_allied_kingdoms()` 提供查询。
- 战争与结盟互斥：`declare_war()` 会解除双方既有结盟；交战状态下 `declare_alliance()` 拒绝执行。
- `get_diplomatic_status(a, b)` 返回 `PEACE / WAR / ALLIANCE`，是 UI 与后续外交系统的统一解释入口；UI 不直接读取两个 ID 列表。
- 初始六方仍然全部和平，不预置结盟。

## 12. 持久化补充

- `KingdomData.to_dict()` 新增 `allied_kingdom_ids` 与 `policy_states`；两者都是增量可选字段，缺失时按空表恢复并按配置默认值展示政策，不升级 Schema。
- 旧存档的王国、家族、领地、部队与既有战争数据不受影响。

## 13. 未实现

- 领地转让/继承；封地占领流程尚未接入 `DiplomacyManager.on_settlement_ownership_changed()`。
- 手动宣战/议和/结盟操作 UI；当前只有自动宣战与自动议和/贡金流程。
- 政策效果结算；当前只有配置、启用状态与广播接口，各系统尚未消费。
- 附庸叛离、家族外交与关系 UI。
- 玩家晋升爵位或成为国王的流程。
- 绕过 `kill_noble()` 的外部修改不会触发选举。

## 14. 王国战争、外交与贡金经济（2026-12-02）

### 14.1 权威数据与接口

- `KingdomDiplomacyData`：每对王国唯一一条双边记录，键为 `make_key(a, b)` 的字典序稳定键；`a_to_b` / `b_to_a` 的和平指数与战争指数分别独立保存，不合并、不互相推导。
- `KingdomManager.enemy_kingdom_ids` 仍是战争/和平状态的唯一权威；`KingdomDiplomacyData.relation_state` 只记录最近一次同步结果。外部（玩家 `FactionManager`）宣战/停战后，`_sync_relation_state()` 会同步记录、重置指数并清理旧议和请求/贡金。
- `DiplomacyConfig`（`Data/Kingdoms/diplomacy_config.tres`）是全部数值的唯一静态来源：和平指数范围/初始值/每日下降 1–3（权重 2:4:4，均值 2.2）、宣战阈值 <10、议和阈值 <10、接受阈值 <50、贡金 20/点、协议 30 天、各项战争指数惩罚与 troop loss 系数。
- 查询入口：`get_relation()`、`get_peace_index()`、`get_war_index()`、`get_diplomacy_status_text()`、`get_tribute_info()`、`get_kingdom_strength()`；UI 不自行统计兵力或推断状态。

### 14.2 每日结算顺序

`WorldSimulation.on_world_tick()` 在游戏日变化时先调用 `FamilyEconomyManager.update_daily_party_wages()`，再调用 `DiplomacyManager.update_daily()`；倍率变化、暂停/恢复与重复读档不会增加结算次数。`settle_day(day)` 的顺序固定为：

0. 野外部队日薪（`FamilyEconomyManager.settle_party_wages()`）：玩家从 `PlayerProfile.gold`、NPC 贵族从各自 `PartyData.gold` 扣除；与封地税收/驻军工资分开，同日幂等。
1. 家族税收（`FamilyEconomyManager.settle_day()`）：逐封地先用税收支付真实驻军工资，净额再分配给有效经济成员与家族金库；不足时金库先补、成员再摊。
2. 接壤王国和平指数各方向下降 1–3。
3. 任一方向和平指数 <10 → 自动宣战，双方战争指数重置为 100、和平指数重置为初始值。
4. 战争指数 <10 的一方每日掷一次议和骰；接受方自身战争指数 <50 时接受，否则拒绝。接受后按 `(接受方战争指数 − 发起方战争指数) × 20` 向下取整计算贡金，协议 30 天，首个支付日为下一个游戏日。
5. 贡金支付：从支付方有效 AI 领主个人金币平均扣除，发放给接收方有效 AI 领主；无有效领主时使用家族/王国财政兜底；不足部分记录为短缺日志，不产生负数金币。

同一天重复调用 `settle_day()` 是幂等的；读档后从存档记录的 `last_settled_day` / `tax_last_settled_day` 继续，不追溯补发旧存档缺失日期。

### 14.3 战争指数变化

- 永久阵亡：按最终 `BattleResultData.casualties` 每名阵亡 × `war_index_troop_loss_factor`，同一方向同一场战斗只结算一次。
- 领主被俘：从最终 `prisoner_allocations` 读取 NPC 贵族，同一事件同一贵族只扣一次。
- 失去封地：领地所有权写入后必须调用 `on_settlement_ownership_changed()`，失去方对占领方扣 `war_index_settlement_lost_penalty`。
- 战斗最终结果通过 `EventBus.battle_result_finalized` 广播，事件只在回调期间读取，不长期缓存。

### 14.4 邻接与兵力统计

- 邻接只由 `WorldMapDefinition.roads` 的端点地点所有者决定，不按坐标距离推断；同王国或缺失所有者的道路不构成跨王国邻接。
- 总兵力统计去重后的贵族部队、其他可解析到该王国的部队与驻军；玩家部队若政治归属该王国同样计入。总封地按村庄/城镇/城堡计数。

### 14.5 世界日志

新增 `DIPLOMACY_WAR_DECLARED / PEACE_OFFERED / PEACE_REJECTED / PEACE_TREATY / TRIBUTE_STARTED / TRIBUTE_COMPLETED / TRIBUTE_CANCELLED / TRIBUTE_SHORTAGE / LORD_CAPTURED / SETTLEMENT_LOST`；日志只记录事实与关键数值，不参与规则结算。

## 15. 家族金库（2026-12-04）

- **数据归属**：`HouseData.treasury_gold` 是家族公共金库余额，独立于玩家 `PlayerProfile.gold` 与 NPC 个人 `PartyData.gold`，按 `house_id` 归属并随存档持久化；不存在跨家族共享账户。
- **写入者**：家族金库只由 `FamilyEconomyManager` 的 `add_house_treasury()` / `spend_house_treasury()` 写入；UI 只读取余额与记录。`HouseData` 本身不发起收入或支出。
- **收入**：每个封地每日先以税收支付真实驻军工资。盈余 `R` 在 `N` 名有效经济成员与金库之间分配：每份 `Round(R / (N+1))`，成员各一份，金库另得等额一份，记录类型为 `tax`。税收不足时金库先支付差额 `min(金库余额, 工资−税收)`，剩余再由成员平均承担；没有有效经济成员时净收入全部进入金库，收入不足以支付工资时记录缺口。
- **支出**：`spend_house_treasury()` 先统一两位小数并检查余额，余额不足直接失败且不扣除任何金额；成功才写入 `expense` 记录。驻军工资缺额的兜底支付同样通过该接口写入支出记录。当前没有其他真实支出功能入口，不生成无效支出按钮。
- **记录**：每条记录包含 `house_id`、`type`（`income` / `expense` / `tax`）、`amount`、`reason`、`day`、`date_text`、`world_seconds`，按写入顺序保存，最多 500 条；与玩家个人交易记录相互独立。
- **每日去重**：`HouseData.last_tax_settled_day` 保证同一家族同一天只结算一次；读档恢复该值，不重复发放历史税收。
- **无家族**：玩家没有家族时家族面板不显示金库数据，也不应伪造空家族账户。
