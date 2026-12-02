# 百科系统

**状态：** 新增人物板块、地点类型筛选/建筑美术、界面整体放大（2026-11-30）
**相关代码：** `Scripts/UI/WorldMap/world_map_encyclopedia.gd`（覆盖层组件）、
`Scripts/UI/WorldMap/settlement_building_preview.gd`（地点建筑缩略图）、
`Scripts/UI/WorldMap/encounter_portrait.gd`（人物美术复用）、`Scripts/UI/WorldMap/world_map.gd`（装配与入口）
**数据来源：** `KingdomManager`、`HouseManager`、`NobleManager`、`SettlementManager`、
`PartyManager`、`UnitManager`、`FactionManager`、`FamilyRegistry`

---

## 1. 入口与显示

- 大地图顶栏“百科”按钮（节点名 `EncyclopediaButton`）。
- 点击后显示屏幕空间遮罩 `EncyclopediaDim` 与面板 `EncyclopediaPanel`。
- 面板按视口约 88% 宽高使用 `MapUiKit.fit_panel_size()` 放大，并保留屏幕边距；
  窗口尺寸变化时重新居中，不使用大量硬编码坐标。
- 打开时压入 `ui_panel` 暂停原因；不暂停相机、不重置相机位置。
- 关闭后移除该暂停原因，恢复关闭前的世界倍率与相机位置。
- 建筑信息面板打开时仍可打开百科；百科与其他覆盖层（部队、背包、事件、保存等）互相阻塞。
- 百科打开期间世界时间控制按钮禁用，地图输入被屏蔽。

## 2. 导航与布局

```text
一级：分类（王国 / 家族 / 地点 / 人物）
  ├── 王国 / 家族 → 条目列表 → 详情（返回逐级回退）
  ├── 地点 → 筛选栏 + 地点列表 + 详情
  └── 人物 → 人物列表 + 详情
```

- 一级只显示分类入口，不显示任何具体详情。
- `EncyclopediaBackButton` 在历史为空（一级）时隐藏，其余层级可见。
- `EncyclopediaCloseButton` 始终可关闭面板。
- 外层横向容器仍命名 `EncyclopediaList`，内部包含：
  `EncyclopediaFilterColumn`（地点筛选）、`EncyclopediaEntryScroll` +
  `EncyclopediaEntryList`（左列表）、`EncyclopediaDetailScroll` +
  `EncyclopediaDetailList`（右详情）。
- 地点与人物使用“左列表 + 右详情”；人物点击列表条目时只更新右侧详情并保留列表滚动位置。
- 所有列表使用 `ScrollContainer`，滚动时图片与文字保持同一行。

## 3. 各级内容

### 一级：分类

四个同级分类按钮：

- `EncyclopediaCategory_Kingdoms`：王国（数量）。
- `EncyclopediaCategory_Houses`：家族（数量）。
- `EncyclopediaCategory_Locations`：地点（数量）。
- `EncyclopediaCategory_People`：人物（当前存活 NPC 贵族数量）。

### 王国列表与详情

- 王国列表按钮同时显示统治家族徽章（按钮内部 `icon`）、王国名称、统治家族、国王、
  附庸数量、封地总数、对玩家关系与战争状态。
- 详情：统治家族、其他贵族、可点击的附庸家族、按家族分组的封地、敌对势力区块。

### 家族列表与详情

- 家族列表按钮把家族徽章作为按钮内部 `icon`；点击徽章、名称或空白区域都选中同一家族。
- 详情：家族旗帜、领袖、贵族、封地、敌对势力。

### 地点：筛选栏 + 列表 + 详情

- 左侧 `EncyclopediaFilterColumn` 提供三个 `CheckBox`：
  `EncyclopediaFilterTown`、`EncyclopediaFilterCastle`、`EncyclopediaFilterVillage`，
  默认全部勾选。
- 筛选只读取 `SettlementData.settlement_type` 与现有 `owner_house_id`，不通过名称、颜色或贴图判断。
- 勾选/取消后中间列表实时重建；全部取消时显示“没有符合筛选条件的地点。”空状态。
- 每个地点条目是整行可点击的 `PanelContainer` + 透明覆盖 `Button`
  （`EncyclopediaSettlement_<settlement_id>`）：建筑缩略图、名称与空白区域都属于同一交互区域。
- 建筑缩略图由 `SettlementBuildingPreview` 在小型 `SubViewport` 中复用
  `SettlementIcon` 的程序化城镇/城堡/村庄美术，等比缩放、不额外创建贴图、不拉伸。
- 详情沿用原有地点数据：类型、所有者、所属家族/王国、人口、繁荣度、预计税收、村庄采邑储备。

### 人物：列表 + 详情

- 收录范围：`NobleManager.get_all_nobles()` 中当前存活且非玩家的贵族；按
  国王 → 家族领袖 → 爵位 → 姓名排序。不硬编码姓名名单。
- 列表条目：真实领队单位的人物美术（`EncounterPortrait` 复用 `UnitVisual`）、
  名称、爵位、所属家族、所属王国。
- 点击列表条目更新右侧详情：
  - 基本信息：名称、美术、身份、爵位、所属家族、所属王国、当前政治身份；
  - 所属关系：家族与王国可跳转；无家族/无王国时明确显示空状态；
  - 相关领地：显示家族封地，并明确“所有权属于家族，不归个人”；
  - 部队：读取 `PartyData` 的部队名称、当前兵力与活动状态；无部队时显示空状态；
  - 扩展信息（预留）：人物历史、关系、战斗能力、特征、任务、生平。
- 人物美术与单位绑定优先读取部队 `leader_unit_id`，缺失时按 `UnitData.noble_id` 回退；
  不使用姓名映射贴图。

## 4. 敌对势力数据

- 王国详情：敌对王国来自 `KingdomManager.get_enemy_kingdoms()`；敌对独立家族来自
  `FactionManager.get_hostile_independent_houses_for_kingdom()`。
- 家族详情：敌对王国来自 `FactionManager.get_hostile_kingdoms_for_house()`；敌对独立家族来自
  `FactionManager.get_hostile_independent_houses_for_house()`。
- 关系判定统一走 `FactionManager.get_house_relation()` 与王国成员关系，百科 UI 不维护独立敌对表。
- 无敌对项时显示明确空状态；友好/中立势力不会被误列为敌对。

## 5. 徽章与按钮交互

- 家族/王国条目统一把徽章作为 `Button.icon`，整块按钮是唯一点击区域；
  徽章不形成独立点击节点，也不会遮挡名称。
- 地点/人物条目使用整行 `PanelContainer` + 透明覆盖 `Button`，缩略图与文字均设置
  `mouse_filter = IGNORE`，点击任意区域都触发同一选中操作。
- 缺少家族旗帜时显示占位徽章 `HouseBadgePlaceholder`，不报错。
- 徽章/建筑缩略图为屏幕空间固定尺寸，不随相机缩放。

## 6. 动态刷新

- 面板打开时，`_refresh_encyclopedia_if_needed()` 在 `_process` 中比较数据签名。
- 签名包含当前视图、选中的王国/家族/地点 ID，以及王国、家族、贵族存活、
  封地归属、地点数据与部队兵力/状态等关键字段。
- 数据变化时重建当前页面；贵族死亡、封地易主、部队人数变化会自然反映。
- 无变化时不重建，避免每帧创建节点。

## 7. 暂停规则

- 打开：`TimeManager.push_pause(PAUSE_REASON_UI_PANEL)`。
- 关闭：`TimeManager.pop_pause(PAUSE_REASON_UI_PANEL)`。
- `push_pause/pop_pause` 按原因计数，支持嵌套；关闭百科不会提前解除仍在打开的建筑/部队面板暂停。
- 不改变 `base_world_speed`，因此关闭后恢复原倍率。

## 8. 数据权威

百科只读管理器数据，不直接修改：

- 不写贵族/家族/王国。
- 不分配封地。
- 不改变玩家部队或阵营。
- 不推进世界时间。

## 9. 未实现

- 搜索、排序自定义。
- 部队详情独立页。
- 战争历史、封地历史与事件时间线。
- 人物历史、关系、战斗能力、特征、任务、生平数据。
- 手柄/触屏导航与快捷键。
- 地图标记与百科条目联动。
