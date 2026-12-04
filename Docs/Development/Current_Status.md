# 当前开发状态

**更新日期：** 2026-12-04
**当前阶段：** 城堡人口与驻军系统、城镇巡逻守军、城堡/城镇外围城墙与部署空地、四角塔楼与两处连续楼梯、场景碰撞收缩、骑兵场景下马、角色整体深度排序、和平状态四边出口、大地图日期/昼夜与金币提示、王国家族封地/兵力图标、城堡/城镇独立小场景、战斗地图 3600×2048 扩容已接入；围城、攻城器械与封地占领仍未实现
**整体状态：** 阶段 0–14 及 2026-11-27 大地图重建均已交付；阶段 2/3/4/7 的长期路线仍有明确未做项。存档 Schema v14（城堡人口/驻军初始化标记；玩家/AI 个人声望；外交容器、家族/王国财政；金币小数、商品实例、村庄经济字段）。正式世界为 61 个地点（59 处有家族所有者）；默认贵族身份（埃克托次子）替代一名预设骑士后为 51 名贵族（50 NPC + 玩家）、55 支部队；平民身份为 51 名 NPC 贵族、56 支部队；17 个正式家族。
**最近变更：** 城堡驻军家族罩袍与大地图昼夜遮罩（2026-12-04）。城堡小场景展示的驻军按 `owner_house_id → HouseData.banner_id → FamilyRegistry` 解析当前所有者家族，仅通过 `UnitVisual` 表现层覆盖罩袍贴图/回退色，保留主副罩袍差异，不写入士兵外观、家族、装备或驻军数据；所有者变化后重新进入城堡即更新，无主城堡保留单位自身外观。大地图新增独立 CanvasLayer 昼夜暗色遮罩（世界美术/标记之上、UI 之下），06–08 黎明、08–17 白天、17–19 黄昏、19–06 夜晚，`smoothstep` 平滑过渡，夜晚最大不透明度 0.42；只读世界累计时间，暂停/倍速/读档同步，鼠标事件穿透。士兵颜色审计未发现全角色滤镜：受击白闪材质静止时为恒等采样，躯干颜色差异来自既有家族/阵营罩袍层。新增 `day_night_overlay_test`、`castle_guard_tabard_test`，扩展 `main_map_info_test`。
**读取提示：** 只有任务涉及“当前进度、已有实现、下一步”时才读本文件。系统规则读 `Docs/Systems/*.md`；历史细节读 [Archive/Status_History.md](../Archive/Status_History.md) 或 [04_Change_Log.md](../04_Change_Log.md)。

**状态标记：**

- `已实现`：代码当前存在，且至少有自动化测试或系统文档支撑。
- `部分实现`：主链路可用，但存在明确缺口。
- `未实现`：只有设计、占位或接口。
- `已确认 / 暂定 / 待确认`：只用于设计规则；本文件不把“代码当前如此”自动写成用户已确认。

> 本页是**当前状态快照**，采用覆盖式更新。阶段实现细节、历史测试清单与手动验收步骤已归档，不在此累积。

---

## 1. 阶段状态

| 阶段 | 状态 | 当前说明 |
|---|---|---|
| 0 工程基础架构 | 已实现 | 5 个 Autoload、数据层、主菜单、存档闭环 |
| 1 大地图基础 | 已实现 | Milestone 1 全部功能 |
| 2 世界模拟 | 部分实现 | NPC 商队/巡逻、强盗/治安队 AI、视野、追击、遭遇、离屏战斗已实现；空间索引与路线/巡逻点 `.tres` 配置未做 |
| 3 士兵与部队 | 部分实现 | 数据层、三级兵种、等级/经验、装备/骑乘、部队面板、外观动画、普通士兵换装、雇佣兵装备锁定已实现；正式美术未做 |
| 4 基础战斗 | 部分实现 | 实时/多方战斗、离屏小时结算、中途加入、增援、队形、结算已实现；士气、高级指挥、寻路、AI 撤退未做 |
| 5 战斗结算与表现 | 已实现 | BattleResult、玩家角色、攻击规则、骑乘、动画、撤退、奖励、控制权转移 |
| 6 村庄/经济/大地图 | 已实现 | 村庄小场景、对话、背包/金币/工资统计、三级兵种/晋升、世界日历、世界日志、弓箭手、大地图交互 |
| 7 封地与政治经济 | 部分实现 | 封地所有权、采邑征召、普通/贵族冒险者招募、NPC 冒险者招募、家族面板、人口/税收缓存、贵族/家族/王国、王国系统界面、自动外交/战争指数/贡金与家族税收分配已实现；任务、训练、手动宣战/议和 UI、城堡攻防、领地转让、军团未做 |
| 8 战场/增援/政治/地图/百科 | 已实现 | 3600×2048 战场、增援、Noble/House/Kingdom、三级百科、Schema v5（旧 5000×3000 地图已被 2026-11-27 重建取代） |
| 9 地点布局与旗帜 | 已实现 | 部队内部旗帜放大；旧 9 地点布局已被 2026-11-27 大地图重建取代 |
| 10 战后追击/AI 助攻/大地图交互 | 已实现 | 战后冷却与追击恢复、AI 加入既有战斗、增援部署、行动意图悬浮、二次确认 |
| 11 背包与城镇市场 | 已实现 | 只读背包 UI、城镇市场、原子交易、交易日志、20 条日志上限 |
| 12 马匹/补给/村庄市场 | 已实现 | 马匹独立实例、面包/草料、每日补给、NPC 采购、村庄市场、Schema v6 |
| 13 伤兵/俘虏/大地图展示 | 已实现 | 家族旗帜与停留部队旗帜条、伤兵判定与顺序治疗、俘虏分配/接收、酒馆出售、Schema v7 |
| 13 后续：主界面信息与百科 | 已实现 | 顶栏金币/移速与 ALT 明细、建筑面板 UI 权限、事件中心（只读聚合）、百科分类/详情/敌对势力、暂停计数 |
| 13 后续：经验/价格/赎回 | 已实现 | 五级战斗经验与 HP 成长、兵种 tier 定价、NPC 领主出售与家族赎回、右侧事件框/详情弹窗、Schema v8 |
| 13 后续：贵族/NPC 招募/家族 | 已实现 | 贵族冒险者（三级 + 战马）、拥有者权限、NPC 普通冒险者招募、冒险者招募浮动提示、家族面板部队/封地与定位 |
| 13 后续：国王盔/顶栏图标 | 已实现 | 国王身份头盔外观覆盖与动态回退、国王盔期间隐藏缨饰、多拉曼贵族专属头盔与缨饰隐藏（2026-11-27）、顶栏金币/移速/部队人数图标数值、部队人数悬浮明细 |
| 13 后续：酒馆/关押期赎买/提醒 | 已实现 | 独立出售俘虏界面、玩家关押期 3–12 小时家族赎买、拒绝与自动失效、原有 12–48 小时出售赎回、右侧待处理提醒 |
| 14 地图操作/雇佣兵/经济 | 已实现 | 单击 1x / 双击 2x、到达自动暂停与暂停提示、酒馆雇佣兵招募、全局雇佣兵池、雇佣兵装备锁定、普通士兵换装、统一招募价格/工资/初始金币、Schema v9 |
| 14 后续：雇佣兵美术/战败/被俘 | 已实现 | Tier 罩袍与无赖骑士缨饰、独立招募 UI 与真实预览、战败空部队清理、玩家被俘、俘虏恢复、逃脱与 2 小时保护、顶栏 HP/被俘面板、Schema v10 |
| 14 后续：新游戏文化/身份选择 | 已实现 | 独立全屏三级流程（文化 → 身份 → 路线预览）、左右分区详情/选项、悬浮独立预览、点击只选定、确认才推进、逐级退回保留选择、底部实时路线、瓦伊拉家族独立美术；身份已接入实际开局（出生点/家族/爵位/领袖或平民无家族）；天赋/加成仍仅展示 |
| 15 大地图重建/势力/旗帜（2026-11-27） | 已实现 | 7780×6615 定义驱动地图、63 地点、46 道路、不规则边界/湖泊/山脉不可通行与 A* 绕行、旧存档回退；六方势力与附庸/民族；17 家族旗帜命名统一 |
| 15 后续：顶栏昼夜窗口（2026-11-27） | 已实现 | 顶栏正中 36×36 正方形遮罩；`UI_昼夜` 96×48 周期滚动；12:00/18:00/00:00/06:00 映射；暂停、倍速、跨午夜与读档同步 |
| 15 后续：时间流速 2 秒/小时（2026-11-27） | 已实现 | 1x 下 2 现实秒 = 1 游戏小时、48 秒/日；只改统一换算常量，暂停/倍速/移动/经济不变；离屏战斗与伤兵/俘虏小时常量同步 |
| 15 后续：日志折叠/玩家宣战/阵营视觉（2026-11-27） | 已实现 | 大地图日志默认折叠为最新事件文本、点击展开/点击别处折叠；玩家主动攻击按家族与王国宣战并连带敌对；部队绿/红外环与建筑名称绿/红底板统一走 `FactionManager` 玩家关系接口；个人宣战记录存入已有 `factions` 容器，不升级 Schema |
| 15 后续：家族领地/贵族初始化（2026-11-27） | 已实现 | 领地只归属家族（`owner_house_id` 唯一权威），个人所有者字段删除并迁移旧档；17 家族 51 名 NPC 贵族各指挥一支部队，共 56 支部队；59 处家族领地；同家族全部成员可征召；3 处地名修正与六方势力名称核定 |
| 15 后续：村庄经济升级（2026-11-28） | 已实现 | 35 村特产；动态上限 = (保底 + 特产) × 户数；每日 00:00 补上限 25%；按库存比例四段定价；猪/肉关联与非堆叠实例；宰杀得 20 肉；小数金币；大地图特产图标；Schema v11 |
| 15 后续：部队散布与折叠日志（2026-11-30） | 已实现 | 家族部队以驻地为圆心随机散布（可通行/避开建筑/最小间距/环形兜底），不改编制与 AI；大地图折叠日志显示最近 10 条，展开态不变 |
| 15 后续：王国系统界面（2026-11-30） | 已实现 | 大地图王国入口按玩家所属有效王国动态启用；独立覆盖层含家族/王国政策/外交三板块；家族封地与兵力实时读取；3 条配置驱动政策可启用/禁用并随王国存档；结盟关系与统一外交状态接口；Schema 不升级 |
| 15 后续：系统界面布局与物品贴图（2026-11-30） | 已实现 | 家族条目整行可点击；政策/外交改为左列表右详情；王国/部队/背包/家族/事件中心/市场/酒馆/雇佣兵窗口按视口约 78–86% 放大并保留边距；物品贴图按配置 ID 关联，新增晋升凭证/铁剑图标，马匹按实例外观合成缩略图；Schema 不升级 |
| 15 后续：姓名/存档信息/关系/地图对话（2026-12-02） | 已实现 | 姓名输入与持久化；读档列表姓名/天数/真实时间；个人关系度五级；劫匪与领主通用底部对话、位置查询、投降分支、任意键继续；旧档兼容；Schema 不升级 |
| 15 后续：王国战争/外交/贡金经济（2026-12-02） | 已实现 | 每对王国一条双边记录、双向和平/战争指数；按道路接壤每日和平指数下降 1–3；<10 自动宣战；战争指数按阵亡/领主被俘/封地丢失扣减；<10 每日议和、接受阈值 50、贡金 (差值×20) 与 30 天协议；家族税收与贡金按统一经济成员平均分配、短缺/兜底处理；外交界面双方旗帜与总兵力/总封地对比条；Schema v12 |
| 15 后续：玩家政治身份/收益/声望（2026-12-02） | 已实现 | 玩家家族税收/贡金支付/贡金收入与 AI 同规则分摊，玩家金币只写 `PlayerProfile`；统一经济成员查询支持实时改换家族/王国；瓦伊拉领袖/埃克托次子/丁达尼骑士精确替代预设 NPC；玩家与 AI 独立 `prestige` 及存档；左上角生命值/声望图标数值面板；Schema v13 |
| 15 后续：NPC 自主招募/日志过滤与颜色（2026-12-02） | 已实现 | 领主按剩余容量征召采邑或普通冒险者，安全地点按家族村→同王国/友好→家族领地附近排序，目标失效重选；NPC 招募不超过剩余容量且只招普通候选人；事件中心移除逐村待招募；世界日志按公共/玩家/家族/王国过滤并按性质显示红/绿/米白字体；旧日志分类/性质按类型补齐；Schema 不升级 |
| 15 后续：NPC 领主战略决策（2026-12-02） | 已实现 | 战略优先级（战斗/撤退/防御/支援/进攻/征召/补给/巡逻）；目标保持与失效重选；派生目标占用与上限；家族留守检查；性格权重资源；进攻仅前往敌方封地附近等待，不改所有权、不建围城 |
| 16 横板卷轴改造第一阶段（2026-12-02） | 已实现 | 横板村庄/战斗场景文件、脚本与测试入口保留；普通入口不再使用，A/D 移动、TAB 离开与扩宽索敌仅保留场景直接加载时生效 |
| 15 后续：城堡人口/驻军与大地图 UI（2026-12-03） | 已实现 | 城堡 80–120 人口与 15–25 驻军一次性初始化；驻军单位留在 `UnitManager`、不建普通部队；城堡无采邑/冒险者；家族归属权限、双栏双向调动、每日工资分摊/兜底/短缺日志；驻军管理三类总览与士兵缩略图；建筑面板驻扎部队统一 96×96 Panel/80×80 贴图（家族旗帜、普通/ALT Tooltip）并移除所有者/家族文本；家族详情与家族部队页均包含真实玩家部队；ALT 提示统一操作说明；移除底部玩家信息栏；生命值/声望/金币/移速/食物/草料/人数回到顶栏单行；马匹特产组合图标；日期去前缀、昼夜状态右置；金币普通/ALT 明细；王国家族封地/部队图标；旧档只初始化一次；Schema v14 |
| 17 村庄与战场回退/编队保留/镜头过渡（2026-12-02） | 已实现 | 普通村庄恢复原有 `village.tscn` 表现与控制；普通战斗沿用 `BattleScene` 生成/绘制/默认索敌；8 编队槽位、真实成员、部署、开战校验与 AI 布阵保留；开始战斗后镜头平滑聚焦玩家角色；不改伤害、伤亡、结算、援军或存档 |
| 18 城堡/城镇独立场景与战斗地图扩容（2026-12-03） | 已实现 | 城堡独立场景：四方围墙、四角塔楼、主城门、内部楼梯、可行走城墙顶部、城墙射击加成接口、按实际弹道阻挡箭矢、真实驻军守军；城镇独立场景：入口/主街/市场广场/奴隶区/市民广场、商人复用市场、奴隶贩子复用俘虏出售、市民表现；大地图按建筑类型加载场景，旧存档空路径按类型回退；普通战斗地图由 1800×1024 扩大为 3600×2048，初始距离 1580→3160，镜头最大缩放不变 |
| 15 后续：观测范围与 DEBUG 面板（2026-12-03） | 已实现 | 玩家圆形观测半径由 `world_map_definition.tres` 的 `observation_radius`（默认 300）配置；范围外 NPC 图标淡出隐藏、进入范围淡入（0.28 秒），玩家与既有战斗/停留可见性规则不受影响；视野外世界模拟不变；右下角可折叠 DEBUG 面板提供全图视野与 Ctrl+左键瞬移（可通行校验、不改时间倍率、不入档） |
| 19 城堡/城镇场景结构、通行与守军优化（2026-12-03） | 已实现 | 城镇新增封闭外围城墙与南侧主城门，世界扩为 2600×1800；城堡世界扩为 2800×1900 并保留外围部署空地；城堡修复楼梯通行并新增东墙第二处楼梯（当时的 E 开关已被任务 20 的连续通行取代）；摊位碰撞收缩为柜台、水池碰撞收缩为池沿矩形；城镇 5–8 名真实驻军初始化并用于城内巡逻守军；城堡/城镇骑兵守军场景内下马，仅改表现不改马匹/装备数据；新增 `settlement_scenes_test` 覆盖 |
| 20 城堡/城镇通行与角色整体排序（2026-12-03） | 已实现 | 城镇四角塔楼、城堡/城镇各两处连续楼梯；地面—楼梯—城墙顶部连续行走，不传送、不改移速、不关闭整体城墙碰撞，仅挖开楼梯内侧半段；共享 `CharacterDepthSort` 按脚底 Y 分配整体 z 波段（80 间隔、48 名次上限），非影子部件整体排序，影子独立层；装备层钳制在非影子带；和平状态四边出口共用 2 秒倒计时；新增 `character_depth_sort_test`，扩展 `settlement_scenes_test` |

## 2. 已实现能力（按系统）

- **世界与时间**：`WorldContext` + `WorldSimulation`；`WorldTime` 固定 0.1 秒 tick；暂停原因按引用计数嵌套；世界从 1103-01-01 起，1x 为 2 秒/游戏小时（48 秒/游戏日）；`WorldMapDefinition` 驱动的 7780×6615 大地图、61 个地点、36 条村庄附属道路与真实地形；旧存档按原 `world_size` 回退矩形地图。详见 [Time_System.md](../Systems/Time_System.md)、[World_Map_System.md](../Systems/World_Map_System.md)。
- **单位与部队**：`UnitData`/`PartyData` 纯数据；三级兵种（10/50、20/100、25/180）；五级战斗经验（新兵…百战精锐，阈值 100/300/500/1000，累计 HP +0/+5/+15/+30/+50）与等级独立于 tier；装备/马匹骑乘；玩家角色是普通 Unit；新游戏玩家部队 15 人（含 3 名弓箭手、4 名骑乘）；部队管理面板提供士兵/俘虏双列列表、战斗经验文本等级、坐骑与晋升操作，普通士兵可逐槽位换装，雇佣兵显示锁定提示且数据层拒绝换装；国王身份使用独立国王盔外观覆盖，不写入装备或存档。详见 [Unit_System.md](../Systems/Unit_System.md)、[Party_System.md](../Systems/Party_System.md)、[Mercenary_System.md](../Systems/Mercenary_System.md)。
- **战斗**：普通入口为 `formation_battle.tscn`（3600×2048 战场、原生成/绘制/默认索敌、战前编队与部署、8 编队槽位、真实成员重分配、按兵种 AI 布阵、编队标记、开始后约 1 秒镜头过渡；地图宽高为上一版 2 倍，士兵尺寸/移速/镜头最大缩放不变）；横板 `side_scroll_battle.tscn` 与旧 `battle.tscn` 保留；`BattleSession` 多战斗注册表；屏幕战斗与离屏 AI 战斗并行；离屏战斗每游戏小时结算；增援加入既有会话；360°定向矩形攻击、多人围攻、实体最小间距；长矛近战在戳击有效帧结算伤害（每次攻击最多一次，前摇/戳击前半无伤害），受击白闪/受击动作/0.24s 僵直，统一 `unit_attack_started`/`unit_hit`/`unit_staggered` 事件；阵亡后先倒地再按 `CorpseConfig` 留存/淡出，尸体不参与战斗与结算；每个角色按脚底 Y 获得唯一 z 波段（`rank × 72`），全部非影子部件随角色整体排序，内部部件层级保持；同屏角色超过 55 名时把名次均匀压缩到 55 个波段；有效伤害 +1 经验、击杀额外 +10；统一 `BattleResultData`；玩家撤退、控制权转移、经验/金币/战利品；按 tier 负伤、俘虏池分配；玩家侧战败时角色进入俘虏池；结算后无成员部队从世界移除，只剩伤兵的部队保留。详见 [Combat_System.md](../Systems/Combat_System.md)、[Wounded_Prisoner_System.md](../Systems/Wounded_Prisoner_System.md)。
- **大地图与 AI**：定义驱动地图、A* 折线移动（无障碍时保持直线）、边界/湖泊/山脉不可通行、跟随、视野、统一遭遇判定、玩家追击接触、战后冷却；玩家移动目标标记与动态虚线；商队/治安队/强盗/家族骑士 AI；多战斗标记与按 `side_index` 汇总；地点家族旗帜与停留部队旗帜条；WASD 自由镜头；左 Alt 详细悬浮；顶栏中央昼夜滚动窗口、紧贴其左侧的世界时间、部队人数；左上角横向信息栏（生命值/荣誉/金币/移速/食物/草料，食物与草料普通悬浮剩余天数、ALT 明细）与目标进入建筑后自动结束跟随并暂停；事件中心与家族入口；右侧事件框、小型待处理提醒与详情弹窗；建筑面板打开时仍可打开百科/部队/家族/背包/事件但禁用时间控制；驻扎部队使用统一正方形 Panel 与普通/ALT Tooltip，底部玩家信息栏已移除；采邑与冒险者招募统一浮动提示；NPC 领主战略 AI 按优先级处理战斗脱离、封地防御、友军支援、战争进攻、征召、补给与巡逻，目标保持并由当前任务派生占用，不新增 Autoload/管理器。详见 [World_Map_System.md](../Systems/World_Map_System.md)、[AI_System.md](../Systems/AI_System.md)。
- **经济与补给**：玩家/共享背包、两位小数金币、三级工资（1/3/7，**不自动扣除**）；每日收支预览复用工资与税收缓存（不结算）；马匹与猪独立实例、逐件交易；村庄基础面包/草料 + 35 村特产、动态上限随户数、每日 00:00 按上限 25% 补货、按库存比例四段定价；猪特产关联肉；背包可宰杀牲畜获得 20 肉；城镇按 `scope` 出售面包/草料/马匹；每日补给结算与 NPC 低补给采购；城镇酒馆菜单嵌入地点面板，出售俘虏打开独立界面；俘虏价格按兵种 tier（5/20/60）与 NPC 领主统一价（100）；普通招募 Tier1 = 5、Tier3 = 400，采邑征召不耗金币；雇佣兵 Tier2 基础 35 / Tier3 80，经验加价 +0/+10/+30，坐骑 +30，日薪 4/9；新游戏初始金币 10000。价格唯一来源为 `RecruitmentConfig` / `MarketGoodsConfig`，工资唯一来源为 `UnitConfig`。详见 [Inventory_Economy_System.md](../Systems/Inventory_Economy_System.md)、[Mercenary_System.md](../Systems/Mercenary_System.md)、[Mount_System.md](../Systems/Mount_System.md)、[Supply_System.md](../Systems/Supply_System.md)、[Wounded_Prisoner_System.md](../Systems/Wounded_Prisoner_System.md)。
- **政治与封地**：Noble/House/Kingdom 层级、领袖死亡选举、战争传播、统一关系查询与敌对势力聚合查询、强盗对所有政治家族敌对；以玩家为中心的统一关系接口（家族/部队/地点/王国）与玩家主动攻击宣战（王国连带、独立家族单点、无王国玩家同样生效、个人宣战记录随档保存）；封地只归属家族（`owner_house_id` 唯一权威，无个人所有者字段）、统一征召授权 `is_authorized_owner()`（请求者家族 == 所有者家族）、采邑储备/成组征召、村庄普通与贵族冒险者候选人、NPC 普通冒险者招募；17 家族 51 名 NPC 贵族按 `_family_specs()` 生成，每位贵族独立指挥一支部队；大地图家族面板只读展示家族贵族与封地；王国系统覆盖层提供家族列表/详情、配置驱动政策启用与外交关系展示，入口由 `WorldContext.get_player_kingdom()` 统一判断。外交层 `DiplomacyManager` 维护每对王国的双向和平/战争指数，按道路接壤每日下降、自动宣战、议和与贡金协议；`FamilyEconomyManager` 每日发放家族税收并按统一经济成员分摊贡金（玩家按当前家族/王国实时加入，AI 规则不变，无成员时进入家族/王国财政）。玩家与每名 AI 贵族另持有独立个人声望 `prestige`，初始值来自 `Data/Prestige/prestige_config.tres`；左上角 `TopBarLeft` 单行展示生命值、荣誉、金币、移速、食物与草料。详见 [Political_Hierarchy_System.md](../Systems/Political_Hierarchy_System.md)、[Fief_Recruitment_System.md](../Systems/Fief_Recruitment_System.md)、[Adventurer_Recruitment_System.md](../Systems/Adventurer_Recruitment_System.md)、[Inventory_Economy_System.md](../Systems/Inventory_Economy_System.md)。
- **雇佣兵**：独立于酒馆场景的全局池（初始 10、每 12 世界小时 +1、每酒馆容量 7、24 小时流转、2 小时旅行）；四类 Tier2/3 雇佣兵；独立招募界面左侧列表、右侧真实 `UnitVisual` 预览（装备/罩袍/头盔/缨饰/武器/马匹），预览单位不进入仓储；Tier2/3 使用等级罩袍，无赖骑士获得专属缨饰且雇佣兵不使用家族长矛；NPC 领主按低优先级检查、同价同薪招募；已招募雇佣兵显式标记并禁止换装。详见 [Mercenary_System.md](../Systems/Mercenary_System.md)。
- **玩家被俘与逃脱**：玩家侧战败后角色成为胜利方真实俘虏，HP/装备/数据保留，原部队禁用但保留为身份锚点；被俘期间镜头跟随押送方，左侧面板显示押送部队与 HP，部队面板只读、时间倍率仍可切换；所有俘虏按游戏小时独立恢复；满血后按配置间隔/概率逃脱，在押送方附近合法位置重建只含玩家的部队，并获得 2 游戏小时 AI 主动攻击豁免；顶栏 HP 实时读取真实 UnitData。详见 [Captivity_System.md](../Systems/Captivity_System.md)、[World_Map_System.md](../Systems/World_Map_System.md)、[AI_System.md](../Systems/AI_System.md)。
- **地点与村庄**：普通村庄入口恢复 `village.tscn`（WASD 移动、越界 5 秒倒计时返回）；横板 `side_scroll_village.tscn` 保留但不再默认；头人对话、采邑/候选人入口；贵族冒险者以步行人物+独立战马呈现，普通人选不受影响；城镇市场与酒馆；城堡/城镇使用独立场景：城堡含围墙/塔楼/城门、两处楼梯与城墙顶部、外围部署空地，城镇含封闭城墙/城门、四角塔楼、两处连续楼梯、商人/奴隶贩子/市民并复用现有市场与俘虏系统；城堡/城镇均可连续走上下城墙，和平状态四边出口共用 2 秒倒计时；两地守军均来自真实驻军，骑兵场景内下马但保留马匹数据；小场景全部角色由共享 `CharacterDepthSort` 按脚底 Y 整体排序，影子独立。详见 [Village_System.md](../Systems/Village_System.md)、[Settlement_System.md](../Systems/Settlement_System.md)、[Scene_System.md](../Systems/Scene_System.md)。
- **存档**：JSON + `schema_version`（当前 v14）、临时文件 + 校验 + `.bak` 替换、跨进程读写；保存五级经验/等级折算、领主身份、赎回记录、全局雇佣兵池/外观快照与 `is_mercenary` 身份、玩家被俘状态/恢复与逃脱计时/保护期、小数金币、猪实例、村庄 `map_key`/特产/户数/经济状态与每日补货日期、王国双边外交/议和/贡金与家族税收结算日、家族/王国财政、玩家/AI 贵族个人声望、城堡人口/驻军初始化标记与驻军成员；战斗会话与待确认俘虏份额不进入存档。详见 [Save_System.md](../Systems/Save_System.md)。
- **赎回与事件 UI**：NPC 领主出售后按世界时间等待 12–48 小时，生成可接受/取消的家族赎回请求；领主仍被玩家关押时按 3–12 小时生成可接受/拒绝的赎买请求。两种流程共用管理器与事件中心，但来源互斥、等待与拒绝规则不同。接受支付一次赎金并复用/重建领主部队；关押期请求在领主被出售、释放或转移后立即失效。大地图右侧纵向事件框与小型待处理提醒都只读取事件中心；详情弹窗逐帧校验，失效即关闭。详见 [Lord_Ransom_System.md](../Systems/Lord_Ransom_System.md)、[World_Map_System.md](../Systems/World_Map_System.md)。
- **新游戏文化/身份选择**：主菜单「新游戏」进入独立全屏场景 `Scenes/Identity/identity_select.tscn`，流程为文化选择 → 身份选择 → 最终路线预览。文化与身份均由 `Data/Cultures`、`Data/Identity/*` 配置生成；左侧展示名称/类型/可滚动背景与独立加成面板，右侧纵向选项区分悬浮与选中，点击只选定、必须点确认才推进；每级默认选中第一项，退回只回上一级并保留选择；底部路线预览实时显示「文化 → 类型 → 身份」。只有预览页「开始游戏」调用 `GameManager.start_new_game(identity_id, category_id, culture_id)`；此前不创建世界、不写存档，天赋/加成不实际生效。瓦伊拉家族新增独立旗帜/罩袍/缨饰/长矛美术并接入 `FamilyConfig`。详见 [Identity_Selection_System.md](../Systems/Identity_Selection_System.md)。
- **UI/日志/百科**：世界日志最多 20 条并随 v3 起入档，大地图默认折叠为最近 10 条事件文本、点击展开、点击其他区域折叠；百科为一级分类（王国/家族/地点/人物）→ 条目列表/左右分栏详情，并显示敌对王国/敌对独立家族；地点支持城镇/城堡/村庄筛选与建筑缩略图，人物展示真实领队美术、家族/王国、家族封地与部队；事件中心聚合封地/补给/伤兵/赎回等现有状态（逐村待招募条目已移除），任务栏暂为空；家族面板按队伍/封地只读展示并支持点击定位，部队页显示玩家与 NPC 领队美术；大地图日期/时间段、地点面板、部队面板（成员/俘虏列表与缩略图）、背包、市场、内嵌酒馆菜单与独立出售窗口等程序化 UI。大地图左键单击/双击判定、不可通行区域点击拦截、玩家到达自动暂停与“已暂停”提示也已接入。详见 [World_Log_System.md](../Systems/World_Log_System.md)、[Encyclopedia_System.md](../Systems/Encyclopedia_System.md)。

## 3. 当前明确未实现 / 下一步

按优先级排列；判断“是否已经做了”仍须核对当前代码。

1. **阶段 7 剩余**：任务系统、训练、手动外交操作、城堡攻防、领地转让/继承、军团指挥。
2. **经济闭环**：玩家税收入账、工资定期扣除、人口/繁荣度自然变化、士气/逃兵、晋升凭证正式来源；AI 家族税收与王国贡金已按日分摊。
3. **村庄正式内容**：商店、头人作息、任务与好感度、多分支对话（普通兵员已通过冒险者招募接入）。
4. **城堡/城镇攻城系统**：攻城器械、攻城塔/梯、攻城方生成、登墙作战与城门关闭/破坏后的攻防流程；现有 `CastleGate`/`CastleWall`/`CastleTower`/`CastleStair`、城镇城墙/城门、外围部署空地以及城墙射程/箭矢阻挡接口已预留。村庄碰撞与城门出口通道仍未做。
5. **装备与物品**：装备商店/获取途径、物品使用、战利品入包（普通士兵换装 UI 已实现）。
6. **寻路与地形**：大地图地形阻挡与绕行已完成；仍需做道路移动加成；战斗寻路、更复杂阵型与冲锋。
7. **招募与旧档**：用正式招募替换临时测试兵力；旧存档补员策略。
8. **正式美术与动画**：士兵/马匹正式素材、头盔/盾牌/缨饰/罩袍、弓与箭、地图与地点图标；受击与死亡已有程序化表现，正式逐帧/骨骼动画未做。
9. **高级战斗**：玩家手动选择加入方、键盘部队指令、士气、多部队协同、AI 撤退；玩家被俘/逃脱已实现，永久死亡后的重开/继承流程仍未做。
10. **存档后续**：自动存档、v1→v2 完整迁移、跨实体引用统一校验、随机种子入档。
11. **离屏战斗平衡**：伤兵/俘虏、士气、撤退、更长时限；小时中间态展示。
12. **输入与 UI 适配**：Input Map、手柄/触屏入口、UI 缩放主题、小场景镜头缩放/边缘拖动。
13. **政治/外交**：手动宣战/议和/结盟操作 UI、战争胜负与停战、政策效果结算、附庸叛离、领地转让/继承；自动宣战、议和、贡金与战争指数已实现。
14. **百科/日志/小地图**：百科搜索与自定义排序（分类、详情跳转与地点类型筛选已实现）、日志过滤/点击定位、远离战场的小地图指示。

## 4. 当前风险与已知限制

> 只列仍然存在、会影响后续决策的限制；完整编号与处理状态见 [Known_Issues.md](Known_Issues.md)。

- `supply_manager_test` 有 1 条与本阶段无关的既有失败；阶段 13 未修改该测试或补给规则（KI534）。
- 离屏战斗只产生阵亡，小时中间态没有“伤兵”展示；48 小时上限按剩余战力强制判胜，没有士气/撤退（KI400/KI401）。
- 玩家加入离屏战斗后仍按阵营关系自动选边，不能手动选择加入方（KI331）。
- 大地图已有地形寻路，但道路不提供速度加成，路径缓存不持久化；战斗仍无寻路/地形阻挡，战斗单位在狭窄处可能拥挤（KI111/KI123/KI341）。
- 目标周围没有显式攻击槽位分配；大规模混战时仍可能在单一目标周围拥挤（KI348）。
- 玩家被俘/逃脱已实现，但只有玩家角色参与逃脱判定；原部队其他被俘成员不会自动归队，押送路线、赎金谈判与越狱道具未做。玩家角色永久阵亡后仍无复活/继承（KI122/KI339）。
- 大量美术仍为临时素材：头盔/盾牌贴图缺失、缨饰为空、弓/箭与部分地图图标为临时美术、马腿与长矛枢轴依赖当前素材尺寸（KI106/KI349/KI406/KI428/KI361/KI362/KI372/KI383）。
- 新游戏仍使用临时测试兵力；旧存档不会自动补员或扩编（KI121/KI127/KI405）。
- 经济未完全闭环：工资只统计不扣除；家族税收已按日发给 AI 领主，但玩家收入、家族财政与王国财政的消费出口未接入；村庄已有动态库存与按比例定价，但城镇价格仍静态，跨城贸易、商队供需、繁荣度与人口变化尚未接入（KI393/KI430/KI522）。
- 跨实体引用尚未统一校验：阵营、AI 路线、马匹实例唯一性等仍可能悬空（KI117/KI399/KI429）。
- 部分运行时状态不持久化：玩家追击焦点、战后冷却、遭遇拒绝锁、攻击意图、活动战斗会话、待确认俘虏份额（KI336/KI417/KI510/KI533）。
- 输入仍以鼠标与硬编码 WASD/数字键为主；触屏/手柄入口不足，部分确认面板没有键盘焦点（KI103/KI394/KI402/KI409/KI514/KI515）。
- 1920×1080 下 UI 使用原生像素字号，相对偏小，尚无缩放主题（KI370）。
- 61 地点布局、52 像素部队旗帜与重建地图美术仅通过自动化尺寸/数据断言验证，实际观感需非 headless 人工验收；塞洛斯要塞与巴达洛斯要塞无旗帜且无家族所有者（KI509/KI516）。
- 视觉家族 `FAMILY_*` 与政治家族 `HOUSE_*` 依赖 `banner_id` 映射，新家族漏配会回退到阵营关系（KI505）。
- 俘虏没有容量上限、守卫/忠诚、主动释放；售价按兵种 tier 与领主统一价（不按经验），城镇买家仍无经济模型（KI530/KI531/KI532）。
- 领主赎买/赎回是单一家族的固定请求：无多家族竞价、赎金谈判、额外拒绝冷却或外交影响；关押期拒绝后仅同一关押周期不再请求，接受后按现有家族模板补兵。关押登记在下一次世界 tick 完成，不是捕获瞬间的独立事件回调。
- NPC 补给采购不预留库存；多名 NPC 同时到达时按顺序扣减（KI527）。
- 贵族冒险者固定为三级 `infantry_veteran`，不做按家族/村庄的兵种或装备差异化；NPC 只招募普通冒险者，不招募贵族。
- 家族面板是只读入口，不包含成员调动、封地授予/转让、婚姻、继承或外交操作；贵族与战马分离表现仅通过 headless 尺寸/数据断言验证，实际观感需人工验收。
- 马匹实例只区分外观，不影响速度/属性/价格（KI525）。
- 雇佣兵池只有城镇酒馆可承载；当前默认世界城镇数量有限，多数雇佣兵会留在 `WAITING` 或被限制在容量上限；流转与 NPC 招募只按世界时间推进，没有大地图图标或合同期限。
- 雇佣兵装备锁定是系统规则，没有违约、解雇或合同谈判；NPC 招募不评估部队构成。
- 普通招募价格按 tier（5/400），Tier2 普通候选人的价格未定义（当前候选人生成不使用 Tier2）。
- 日历为每月 30 天的简化历法，无真实月份/闰年/季节（KI396）。
- 尚无任务系统：事件中心“已接取任务”始终为空，待处理事项只来自现有系统实时状态（KI517）。
- 事件中心不保存历史或“已处理”状态；条件消失后条目直接移除（KI518）。
- 移速 ALT 明细目前只有基础移速与大地图系数，移动结算尚无动态加成/惩罚（KI519）。
- 近战受击反馈当前只有白闪、身体后仰与僵直：没有受击位移、武器轨迹、命中音效资源；有效帧比例/僵直时长/白闪时长需结合实际观感继续调整。
- 死亡倒地/尸体留存/淡出已通过自动化状态与层级断言，但倒地重量感与淡出视觉效果无法在 headless 下验证；默认时长（倒地 0.55s / 留存 6.0s / 淡出 1.2s）仍为暂定平衡值。角色整体排序已用窗口像素探针与自动化测试验证无穿插，仍需在正式战斗与城堡/城镇中人工确认观感；共享排序名次上限 48（波段间隔 80），同屏角色更多时把名次均匀压缩到 0–48 共 49 个档位（多个角色共用少量档位），大体观感仍需人工确认。退出时 `resources still in use` 告警与既有战斗场景测试一致。
- 王国战争/外交目前只有自动流程与只读 UI：没有手动宣战/议和/结盟按钮；世界暂无攻城/封地占领流程，`DiplomacyManager.on_settlement_ownership_changed()` 只有接口与测试调用，正式占领入口接入前“失去封地”不会自动发生。贡金与家族税收只发给 AI 领主/财政，玩家个人收益与财政支出出口未接入。

## 5. 测试与验收

- **阶段 13 测试记录**：新增 `wounded_system_test`、`wounded_healing_test`、`stage13_village_candidates_test`、`stage13_world_map_ui_test`、`stage13_prisoner_test`、`stage13_prisoner_ui_flow_test`、`stage13_tavern_test`；相关回归测试已通过。
- **阶段 13 后续测试（2026-11-22）**：新增 `main_map_info_test`（顶栏金币/移速、普通/ALT 悬浮、建筑面板 UI 权限）、`event_center_test`（数据层、列表/详情、刷新、去重）；重写 `encyclopedia_ui_test`（一级分类/二级详情/敌对势力/动态刷新）；`time_calendar_test` 增加暂停计数嵌套断言。已运行并通过：上述测试，以及 `settlement_interaction_test`、`stage13_world_map_ui_test`、`party_panel_test`、`fief_adventurer_ui_test`。
- **经验/价格/赎回测试（2026-11-24）**：新增 `combat_experience_award_test`（伤害 +1、击杀 +11、无效伤害不发经验、只发给实际攻击者）、`lord_ransom_test`（出售等待/事件/接受一次/取消保留/失效关闭/部队重建/存档往返/异常恢复）、`save_migration_test`（v7→v8 等级折算、v8 不重复折算、缺失 `ransoms`）；更新 `combat_experience_test`、`stat_calculator_test`、`unit_manager_test`、`unit_party_serialization_test`、`unit_tier_wage_test`、`stage13_tavern_test`、`save_persistence_test`、`political_hierarchy_test`。上述测试已运行并通过。
- **贵族/NPC/家族测试（2026-11-24）**：新增 `noble_adventurer_recruitment_test`（贵族三级身份与真实战马、拥有者拒绝/允许、合并招募、防重复、不复活、存档往返、村庄步行人物+独立战马、NPC 普通冒险者招募与事件）、`family_panel_ui_test`（家族入口/暂停、默认部队页与空状态、玩家排除、正常/被俘/阵亡状态、真实部队摘要、封地分组与实时归属、点击定位）。已运行并通过：上述测试、`fief_adventurer_system_test`、`fief_adventurer_ui_test`、`stage13_village_candidates_test`。
- **国王盔/顶栏图标测试（2026-11-24）**：新增 `king_helmet_appearance_test`（统治家族领袖显示国王盔、国王盔期间隐藏缨饰、身份失效后恢复普通头盔与缨饰、同家族贵族/普通成员不显示、领袖更替与王国失效/统治家族变化后重建回退、数据未被改写、无普通头盔时不添加）；更新 `main_map_info_test`（金币/移速去文字前缀、三组图标+数值、部队人数实时统计与可战斗/伤员/俘虏悬浮、图标与数值共用条目悬浮）。已运行并通过：上述测试、`family_appearance_test`。
- **酒馆/关押期赎买/提醒测试（2026-11-24）**：更新 `stage13_tavern_test`（出售俘虏打开独立界面、城镇面板隐藏、关闭后回到城镇信息、不发生重复结算、原有酒馆入口仍可用）；更新 `lord_ransom_test`（关押期 3–12 小时请求、来源标签、接受一次并移出俘虏列表、拒绝结束事件且领主继续被关押、拒绝后仍可出售、出售后关押请求立即失效、详情打开期间状态变化后不能结算、关押期存档往返、右侧提醒随事件增减）。已运行并通过：上述测试、`king_helmet_appearance_test`、`main_map_info_test`。
- **地图/雇佣兵/经济测试（2026-11-25）**：新增 `mercenary_system_test`（初始池/类型/经验/价格、玩家招募与装备锁、失败回滚、增长与容量、NPC 低优先级、流转、存档往返、旧档初始化）；更新 `world_map_input_test`（单击/双击、到达自动暂停、暂停提示）、`party_panel_test`（普通士兵换装、雇佣兵锁定与数据层拒绝）、`stage13_tavern_test`（酒馆雇佣兵列表与原子招募）、`fief_adventurer_system_test` / `noble_adventurer_recruitment_test`（统一价格、Tier3 初始 2 级、AI 预算）、`save_migration_test` / `save_persistence_test` / `unit_tier_wage_test` / `party_economy_ui_test` / `lord_ransom_test` / `political_hierarchy_test`（Schema v9、工资 1/3/7、初始金币）。已运行并通过：上述测试，以及 `unit_manager_test`、`unit_party_serialization_test`、`mount_instance_test`、`mounted_unit_test`、`ai_manager_test`、`player_party_expansion_test`、`world_map_move_target_test`、`world_map_layout_test`、`town_market_ui_test`、`event_center_test`、`stage13_prisoner_test`、`milestone1_restart_test`、`stage13_world_map_ui_test`、`world_map_milestone6_test`、`settlement_interaction_test`、`main_menu_ui_test`、`fief_adventurer_ui_test`、`main_map_info_test`。
- **已修复的既有测试偏差（2026-11-25）**：`player_control_test` 的“玩家部队全员伤亡”改为校验“阵亡 + 伤兵 = 全员且存活者为 0”，与伤兵系统一致；`milestone2_flow_test` 补上攻击确认面板与战后俘虏选择（确认不接收）流程，再进入战斗与返回大地图。
- **雇佣兵美术/被俘测试（2026-11-25）**：新增 `captivity_escape_test`（战败被俘、装备/HP 保留、原部队禁用、押送方接收、被俘 UI/顶栏 HP/时间权限、俘虏小时恢复、存档往返、满血逃脱、单成员部队重建、落点距离/边界、2 小时保护、保护期后 AI 恢复拦截）；更新 `mercenary_system_test`（Tier 罩袍、无家族长矛、无赖骑士专属缨饰、预览/招募外观一致）、`stage13_tavern_test`（独立招募界面、真实预览、原子招募、关闭恢复）、`milestone2_flow_test` / `battle_scene_test` / `save_persistence_test`（战败空部队移除）、`save_migration_test` / `save_persistence_test` / `lord_ransom_test` / `political_hierarchy_test`（Schema v10）。已运行并通过上述测试，以及 `player_control_test`、`stage13_prisoner_test`、`world_map_input_test`、`main_map_info_test`、`stage13_world_map_ui_test`、`ai_encounter_flow_test`、`player_encounter_test`。
- **新游戏文化/身份选择测试（2026-11-27）**：重写 `identity_selection_ui_test`（三文化/每文化两身份/先贵族后平民的配置校验、主菜单释放与全屏场景、文化层默认选中与悬浮独立预览、点击不跳转、确认进入身份层、身份层默认选中、悬浮不改变选中、确认进入路线预览、三级退回保留选择、路线实时更新、确认前无世界/无存档、确认后传递文化/类别/身份三个 ID 并进入 WorldMap、瓦伊拉美术文件存在且可解码且不复用玩家路径）；同步更新 `identity_select_probe` 覆盖三级页面与 1280×720。已运行 `--import` 刷新瓦伊拉新资源，并通过：`identity_selection_ui_test`、`main_menu_ui_test`、`milestone1_flow_test`、`world_map_layout_test`、`family_panel_ui_test`。已运行 `identity_select_probe` 并检查 1920×1080 与 1280×720 截图：三级页面无裁切，长描述只在描述区滚动、加成面板固定可见，预览路线树形缩进对齐。
- **近战有效帧/受击反馈测试（2026-11-26）**：新增 `melee_attack_timing_test`（前摇/戳击前半无伤害、有效帧一次结算、目标移出范围无白闪/僵直、有效帧前打断无伤害且取消动画、有效帧后伤害不撤销、僵直禁止移动/攻击并恢复、连续受击刷新不叠加、死亡优先、骑马白闪覆盖人马且材质按角色隔离、受击方向随朝向镜像、事件时序）；更新 `battle_scene_test` / `milestone2_flow_test` / `player_control_test`（手动推进到有效帧）、`combat_attack_rules_test`（僵直后反击）。已运行并通过：上述测试、`unit_controller_test`、`archer_battle_test`、`archer_scene_test`、`battle_reinforcement_test`、`battle_formation_test`、`battle_cluster_test`、`battle_retreat_test`。
- **死亡尸体/动态层级测试（2026-11-26）**：新增 `battle_corpse_visual_test`（倒地持续且明显区别于受击、留存/淡出由 `CorpseConfig` 驱动、淡出覆盖人物/武器/马匹/影子、清理无节点与影子残留、尸体留在 Characters 且位置稳定、尸体与存活角色全部非影子部件保持整体层级、前中后角色两两层级、骑乘与步兵、交叉移动翻转、波段间隔大于内部跨度、尸体不参与战斗与统计、胜利结算不受影响、朝向镜像、受击对照）；已运行并通过上述测试，以及 `battle_scene_test`、`player_control_test`、`milestone2_flow_test`、`melee_attack_timing_test`、`archer_scene_test`、`archer_battle_test`、`battle_reinforcement_test`、`battle_cluster_test`、`battle_formation_test`、`battle_result_delay_test`、`battle_retreat_test`。窗口像素探针 `Tests/_debug/sort_probe.tscn` 用真实骑乘/步兵模型验证：整体排序 0 处穿插，旧方案可复现 93 处。
- **大地图重建测试（2026-11-27）**：重写并运行 `world_map_layout_test`（7780×6615、63 地点唯一/间距 ≥250/边界内且避开地形、46 道路端点有效、边界/湖泊/山脉不可通行、山脉绕行、无障碍直线、最近地点对 6.0±0.5 小时、0.08 系数、六方势力/18 家族/18 贵族/23 部队/9 处所有权、旗帜资源与命名）。同时回归并通过：`milestone1_test`、`milestone1_flow_test`、`political_hierarchy_test`、`faction_bandit_hostility_test`、`encyclopedia_ui_test`、`king_helmet_appearance_test`、`family_appearance_test`、`settlement_interaction_test`、`world_map_milestone6_test`、`main_map_info_test`、`world_map_move_target_test`、`battle_reinforcement_test`、`battle_side_result_test`、`encounter_dialogue_ui_test`、`ai_manager_test`、`ai_supply_purchase_test`、`player_pursuit_encounter_test`、`wounded_system_test`、`lord_ransom_test`、`mercenary_system_test`。上述测试全部通过；退出时 `resources still in use` 为既有无害告警。
- **时间流速 2 秒/小时测试（2026-11-27）**：更新 `time_calendar_test`（2 秒/小时、48 秒/日、现实 1x/暂停/2x 累积实测）、`supply_manager_test`（48 秒/日）、`wounded_healing_test`、`offscreen_battle_hourly_test`、`world_map_layout_test`（行程 18 游戏小时）、`captivity_escape_test`（真实推进 1 个游戏小时）。已运行并通过：上述测试、`main_map_info_test`（昼夜 UI 同世界时间）、`world_map_milestone6_test`、`stage13_world_map_ui_test`、`lord_ransom_test`、`mercenary_system_test`、`wounded_system_test`；`supply_manager_test` 仅保留 KI534 既有失败。
- **多拉曼贵族头盔/2 级样式 5 测试（2026-11-27）**：新增 `noble_helmet_appearance_test`（多拉曼贵族与玩家贵族显示专属盔、隐藏缨饰、国王盔优先、洛里斯贵族与多拉曼普通士兵不受影响、左右朝向、外观/装备数据不被改写、2 级池移除且 500 次随机不再生成样式 5）；更新 `family_appearance_test`（2 级池数量、多拉曼领袖头盔/缨饰、装备优先级改用洛里斯贵族）、`king_helmet_appearance_test`（多拉曼出身国王失去身份后仍隐藏缨饰）。已运行并通过上述三个测试；`unit_visual_test` 运行后仍只有 4 条与本次改动无关的马腿枢轴位置断言失败（未修改马匹表现代码）。`--import` 无脚本错误。
- **身份接入开局测试（2026-11-27）**：新增 `identity_startup_test`（六个正式身份的出生点距离/可通行、贵族/平民绑定、爵位/效忠/家族领袖、瓦伊拉玩家保持独立家族领袖且不建立王国、平民无家族/无贵族记录、青禾村/北境村/北境巡逻队已移除、17 家族、身份字段存档往返、平民读档不被补成贵族）。
- **身份开局阵营关系测试（2026-11-27）**：新增 `identity_faction_relation_test`（六个身份经 `FactionManager` 统一接口判定：贵族继承所属王国、敌国战争传播、平民仅玩家本人同阵营、瓦伊拉独立家族不加入/不卷入他国、文化/无主建筑/中立默认值、大地图部队绿/红外环与建筑绿/红底板）。更新 `world_map_layout_test`（61 地点/17 家族/52 贵族/56 部队/59 处所有权）、`political_hierarchy_test`（默认身份加入埃克托、玩家骑士、存档身份字段）、`fief_adventurer_system_test`、`family_panel_ui_test`、`fief_adventurer_ui_test`、`noble_adventurer_recruitment_test`、`player_faction_relation_ui_test`、`encyclopedia_ui_test`、`battle_reinforcement_test`、`milestone1_test`、`milestone1_restart_test`，以及移除巡逻队后的地图/遭遇/战斗测试（`stage13_world_map_ui_test`、`world_map_input_test`、`world_map_milestone6_test`、`battle_occupancy_ui_test`、`faction_bandit_hostility_test`、`neutral_party_interaction_test`、`player_battle_interaction_test`、`player_encounter_test`、`world_map_battle_marker_test`、`event_center_test`）。全部通过；退出时 `resources still in use` 为既有无害告警。
- **家族领地/贵族初始化测试（2026-11-27）**：更新并通过 `political_hierarchy_test`（6 王国名称/民族/附庸、按配置的国王爵位与 6 名国王姓名、17 家族、51 名 NPC + 玩家共 52 名贵族、56 支部队、59 处家族领地、17 名领袖姓名、同家族任意成员可征召且非同家族拒绝、不再存在个人所有者字段、存档 52 名贵族、领袖死亡后选举坦雷德）、`world_map_layout_test`（52 贵族/56 部队/117 实体、埃克托尼亚/埃克托/贝特努要塞、59 处所有者、塞洛斯要塞/巴达洛斯要塞无主）、`fief_adventurer_system_test`（所有者改为家族）、`fief_adventurer_ui_test`（所有者家族文本）、`noble_adventurer_recruitment_test`（家族领袖与同家族 AI 征召）、`family_panel_ui_test`、`event_center_test`、`player_faction_relation_ui_test`、`encyclopedia_ui_test`（封地 19、国王姓名）、`identity_startup_test`（墨西西 2 处封地）、`identity_faction_relation_test`（埃克托城镇/村庄同阵营）、`lord_ransom_test`、`milestone1_test`、`milestone1_restart_test`。`--import` 无脚本错误。
- **村庄经济升级测试（2026-11-28）**：重写 `village_stock_test`（动态上限/户数缩放/特产叠加、四段价格与盐的配置悖论、小数购买、每日 25% 补货/同日去重/上限钳制/旧档不补发/破坏村庄、猪实例与关联肉、宰杀两次失败、马匹宰杀、小数金币与实例序列化）；更新 `market_manager_test`、`town_market_ui_test`、`ai_supply_purchase_test` 与 Schema v11 相关断言（`save_persistence_test`、`save_migration_test`、`lord_ransom_test`、`political_hierarchy_test`）。**本轮环境没有可用的 Godot 可执行文件，以上测试尚未实际运行**；下次启动编辑器需先 `--import` 再执行 L2 相关测试。
- **王国系统测试（2026-11-30）**：新增 `kingdom_system_test`（无家族/独立家族禁用入口、加入王国解锁、建立王国解锁、退出后重新禁用、家族列表与默认选中、封地/兵力实时数据与空状态、政策配置/启用/禁用/写王国数据、5 个他国和平/战争/结盟展示、自身不重复、关闭不改变镜头与时间、政策/结盟/战争序列化往返、旧存档缺字段回退默认）。同时回归并通过：`main_map_info_test`（新增入口后 1280 宽度顶栏仍不重叠）、`family_panel_ui_test`、`encyclopedia_ui_test`、`political_hierarchy_test`、`world_map_layout_test`、`identity_startup_test`、`milestone1_test`。
- **王国战争/外交/贡金测试（2026-12-02）**：新增 `diplomacy_war_test`（双向指数独立、道路接壤、低和平指数自动宣战与指数重置、同日幂等、阵亡/领主被俘/封地丢失扣减、议和接受与 700 贡金、首个支付日、AI 领主个人金币流向、短缺不产生负数、家族税收完整发放、同日去重、Schema v12 双向指数/贡金/结算日存档往返）；更新 `kingdom_system_test`（外交详情玩家/目标旗帜、总兵力/总封地对比条）、`political_hierarchy_test` / `save_persistence_test` / `lord_ransom_test` / `save_migration_test`（Schema v12）。**本轮环境没有可用的 Godot 可执行文件，以上测试与 `--import` 均未实际运行**；下次启动编辑器需先 `--import` 再执行 L2 验证。
- **玩家政治身份/收益/声望测试（2026-12-02）**：新增 `player_political_economy_test`（埃克托次子参与家族税收、贡金支付/收入、玩家金币只写 `PlayerProfile`、部队金币不变、金币不足不为负、改换家族后旧家族/旧王国立即排除且新家族/新王国自动加入、无玩家家族仍完整分配给 AI；瓦伊拉领袖只计一次份额、真实每日税收覆盖玩家；玩家与 AI 声望独立、存档往返、旧存档一次性补齐且再次读档不重复发放）；更新 `identity_startup_test`（埃克托/丁达尼/瓦伊拉精确替代预设 NPC、成员数减少一名、原领袖保留、读档不重复替代、玩家/NPC 声望初始化与存档）、`main_map_info_test`（左上角玩家信息面板、生命值/声望图标 40×40、声望即时刷新、面板不拦截鼠标）、`political_hierarchy_test` / `world_map_layout_test` / `milestone1_test` / `milestone1_restart_test`（默认身份计数改为 51 贵族/55 部队）与 Schema v13 断言。**本轮环境没有可用的 Godot 可执行文件，以上测试与 `--import` 均未实际运行**；下次启动编辑器需先 `--import` 再执行 L2 验证。
- **横板卷轴第一阶段测试（2026-12-02）**：新增 `side_scroll_formation_model_test`（最小编队、真实成员唯一覆盖、同兵种稳定重分配、混合编队与骑兵拒绝、8 槽上限、部署与锁定）、`side_scroll_battle_test`（横向战场、战前自由镜头/缩放、编队覆盖、未部署阻止开战、合法点击部署、开战后控制恢复）、`side_scroll_battle_ai_test`（左右推进、友方不重叠、近战接敌伤害、远程站定/后撤与箭矢方向、骑兵移动）、`side_scroll_battle_integration_test`（场景路由、100 人规模、编队唯一覆盖、战斗结束、结算写回不重复不丢兵）、`side_scroll_village_test`（横板村庄移动、NPC 位置、TAB 离开）。同时更新并通过 `village_flow_test`；回归并通过 `battle_scene_test`、`village_scene_test`、`small_scene_camera_test`、`battle_reinforcement_test`、`battle_result_delay_test`、`battle_retreat_test`、`player_control_test`、`battle_formation_test`、`battle_side_result_test`、`archer_scene_test`、`fief_adventurer_ui_test`、`noble_adventurer_recruitment_test`。`world_map_milestone6_test` 仍在“主动点击目标部队后打开对话”失败，已在 HEAD 基线 worktree 复现，确认与本次横板改动无关。
- **回退/编队保留/镜头过渡测试（2026-12-02）**：新增 `formation_battle_test`（旧 1800×1024 战场、战前编队、真实成员唯一覆盖、旧战场左侧部署、开始后镜头过渡不瞬移/按时间推进/约 1 秒结束/恢复默认缩放/聚焦玩家角色、切换操控后继续跟随）；更新 `side_scroll_battle_integration_test`（默认战斗路由到编队场景、横板场景文件仍存在、默认村庄恢复旧场景、100 人在旧战场部署与结算）、`village_flow_test`（横板旧路径重定向、进入原有村庄、越界倒计时返回）、`world_map_milestone6_test`、`side_scroll_village_test`、`milestone2_flow_test`（进入战前后先部署全部编队再开战，保留原有战斗结算/写回/读档断言）。实际运行并通过：上述测试，以及 `side_scroll_formation_model_test`、`side_scroll_battle_test`、`side_scroll_battle_ai_test`、`side_scroll_village_test`、`village_scene_test`、`battle_scene_test`、`small_scene_camera_test`、`ai_encounter_flow_test`、`player_battle_interaction_test`、`player_encounter_test`、`player_pursuit_encounter_test`。
- **城堡驻军/大地图 UI 测试（2026-12-03）**：新增 `castle_garrison_system_test`（城堡人口/驻军初始化与构成、采邑隔离、家族权限、驻扎条目、双向调动数据保留、领袖/空选择拒绝、工资分摊与同日防重、存档往返、旧档一次性初始化、双栏驻军管理 UI 调入）；更新 `fief_adventurer_ui_test`（建筑面板移除所有者/家族、驻扎区域存在）、`main_map_info_test`（金币普通/ALT 明细、ALT 操作提示与实时恢复）、`world_map_milestone6_test`（日期无前缀、昼夜状态在贴图右侧、部队 ALT 操作提示）、`kingdom_system_test`（封地/部队图标位于文本左侧、玩家部队计入家族兵力）；2026-12-03 UI 优化补充 `castle_garrison_system_test`（三类总览、士兵缩略图、驻扎 Tooltip 普通/ALT 切换）。本次环境未找到 Godot 可执行文件，新增/更新断言未实际运行。实际运行并通过：`castle_garrison_system_test`、`fief_adventurer_ui_test`、`fief_adventurer_system_test`、`settlement_interaction_test`、`kingdom_system_test`、`main_map_info_test`；`world_map_milestone6_test` 的顶栏日期/昼夜断言通过，剩余“主动点击目标部队后打开对话”失败为 HEAD 已存在的领主对话路由差异。
- **UI 细节修复测试（2026-12-03）**：`family_panel_ui_test` 改为验证玩家与 NPC 同时出现在家族部队页、玩家人数/party_id/领袖单位来自真实数据，并保留被俘/阵亡状态检查；`main_map_info_test` 改为验证七项状态全部位于 `TopBarLeft` 同一横行、无独立 `PlayerInfoPanel`，宽屏图标仍为 40×40；`world_map_milestone6_test` 新增马匹特产组合图标断言；`castle_garrison_system_test` 新增 96×96 Panel 与 ≥80 图标区断言；`kingdom_system_test` 通过条目 `party_id` 验证玩家部队只计一次。实际运行并通过：上述测试中的 `family_panel_ui_test`、`main_map_info_test`、`castle_garrison_system_test`、`kingdom_system_test`；`world_map_milestone6_test` 本次相关断言通过，仍仅有既有的“主动点击目标部队后打开对话”失败（HEAD 已复现，与本次无关）。随后修复 `TopBarLeft` 的底部锚点与 `reset_size()` 叠加导致的垂直下移问题，`main_map_info_test` 新增“每个状态条目完整落在顶栏高度内”断言并全部通过。
- **大地图观测范围/DEBUG 面板测试（2026-12-03）**：新增 `world_map_observation_visibility_test`（圆形半径内外可见性、玩家始终显示、淡入部分进度、淡入途中反向淡出、全图视野开关与半径不变、DEBUG 面板默认折叠/展开/勾选联动、非法水域瞬移拒绝、合法瞬移坐标/停止移动/时间倍率不变、瞬移后观测中心重算）。实际运行并通过：该测试、`world_map_battle_marker_test`、`world_map_input_test`、`world_map_move_target_test`、`world_map_layout_test`、`world_map_click_passability_test`、`encounter_dialogue_ui_test`、`player_faction_relation_ui_test`、`fief_adventurer_ui_test`。`stage13_world_map_ui_test` 的“底部玩家信息栏存在”、`world_map_milestone6_test` 的“主动点击目标部队后打开对话”、`identity_faction_relation_test` 的“瓦伊拉骑士不存在”均在 HEAD 基线复现，与本次改动无关。为保证既有战斗/停留断言继续验证原规则，两个测试显式开启 DEBUG 全图视野。
- **已知失败**：`Tests/UnitTests/supply_manager_test.tscn` 的“NPC 记录 1 份草料缺口”断言未通过，原因与阶段 13 无关（KI534）。`Tests/UnitTests/unit_visual_test.tscn` 的马腿枢轴/贴图可见性断言仍失败。两项本轮均未修改。
- **未完成的验收**：非 headless 视觉验收（地点布局、44 像素旗帜、动画观感）尚未记录。
- **测试策略**：默认只运行验证本次修改的最小测试集（L1–L4），规则见 [03_Design_Conventions.md §10](../03_Design_Conventions.md#10-测试规范)。运行命令见 [Test_Commands.md](Test_Commands.md)。

## 6. 历史与查阅

| 想了解 | 看这里 |
|---|---|
| 各阶段的实现细节、历史测试清单、手动验收步骤 | [Archive/Status_History.md](../Archive/Status_History.md) |
| 每次重要变更的摘要 | [04_Change_Log.md](../04_Change_Log.md) |
| 为什么这样设计 | [Technical_Decisions.md](Technical_Decisions.md)（按 D 编号检索） |
| 还有哪些未决问题 | [Known_Issues.md](Known_Issues.md) |
| 阶段规划与历史验收记录 | [02_Development_Roadmap.md](../02_Development_Roadmap.md)（规划时读取） |
