# 场景系统

**核心脚本：** `Scripts/Autoload/scene_manager.gd`
**状态：** MainMenu、WorldMap、Battle、Village、Town、Castle 已实现；普通村庄入口使用原有村庄，普通战斗入口使用“3600×2048 战场 + 战前编队”场景；横板卷轴村庄/战斗场景保留但不再作为默认入口；小场景共用摄像机视野/跟随/自由视角/滚轮缩放

---

## 1. 场景分类

| 场景 | 路径 | 用途 |
|---|---|---|
| MainMenu | `res://Scenes/MainMenu/main_menu.tscn` | 新游戏入口、读档、设置、退出 |
| IdentitySelect | `res://Scenes/Identity/identity_select.tscn` | 新游戏身份选择（独立全屏） |
| WorldMap | `res://Scenes/WorldMap/world_map.tscn` | 战略层世界模拟与部队操作 |
| FormationBattle | `res://Scenes/Battle/formation_battle.tscn` | 普通战斗入口：3600×2048 战场 + 战前编队 + 开始后镜头过渡 |
| Battle（旧） | `res://Scenes/Battle/battle.tscn` | 旧实时战斗场景，保留给旧场景与回归测试 |
| SideScrollBattle（保留） | `res://Scenes/Battle/side_scroll_battle.tscn` | 横板卷轴战斗，保留但不再作为默认入口 |
| Village | `res://Scenes/Village/village.tscn` | 普通村庄入口（原有村庄探索） |
| SideScrollVillage（保留） | `res://Scenes/Village/side_scroll_village.tscn` | 横板卷轴村庄，保留但不再作为默认入口 |
| Town | `res://Scenes/Town/town.tscn` | 城镇探索、外围城墙/城门、市场/奴隶贩子入口、市民与巡逻守军 |
| Castle | `res://Scenes/Castle/castle.tscn` | 城堡探索、围墙/城门、两处楼梯/城墙顶部、外围空地与守军 |

所有小场景统一使用 2D 横版侧视 + 纵深移动。

## 2. 职责划分

| 对象 | 负责 | 不负责 |
|---|---|---|
| `SceneManager` | 路径常量、场景切换、当前场景记录 | 世界数据、场景内容 |
| `GameManager` | 决定何时切换、创建/销毁 `WorldContext` | 节点生成细节 |
| `SceneController` | 生成本场景表现、局部交互 | 长期保存世界数据 |
| 场景节点 | 表现与输入 | 权威数据 |

## 3. 根结构

```text
GameplayScene (Node2D)
├── World
│   ├── Environment
│   ├── Characters
│   └── Interactables
├── Camera2D
├── SceneController
└── SceneUI (CanvasLayer)
```

Milestone 1 大地图实际结构：

```text
WorldMap (Node2D)
├── MapBackground (Node2D，程序绘制)
├── WorldEntities (Node2D，Y 排序)
│   ├── PartyIcon_*
│   └── SettlementIcon_*
├── Camera2D
└── UI (CanvasLayer，由脚本构建)
    └── WorldMapUI
```

大地图 UI 由 `world_map.gd` 统一装配（`WorldMapUI` 根节点），独立覆盖层可放在自己的组件脚本中（如百科、存档）；关键控件设置稳定名称以便测试。UI 根节点 `mouse_filter = IGNORE`，地图点击由 `_unhandled_input` 接收。

阶段 6 村庄实际结构：

```text
Village (Node2D，village_scene.gd)
├── Camera2D（SceneCameraRig：跟随玩家 / 自由视角）
├── PlayerVisual (UnitVisual，复用玩家 UnitData)
├── VillageElderVisual (UnitVisual，运行时 NPC 数据)
├── VillageElderNameLabel
└── UI (CanvasLayer，由脚本构建)
    ├── 村庄名称/提示
    ├── 越界倒计时
    └── 数据驱动对话面板
```

村庄/城镇/城堡由 `WorldMap.enter_settlement()` 进入：`SettlementData.scene_path` 为空或旧存档横板村庄路径时，按建筑类型回退到 `SceneManager.VILLAGE_SCENE` / `TOWN_SCENE` / `CASTLE_SCENE`；离开时恢复大地图基础倍率并写入一次性地点交互锁。`enter_village()` 保留为只接受村庄类型的兼容入口。

城堡实际结构（`castle_scene.gd`，继承 `SettlementSceneBase`）：

```text
Castle (Node2D)
├── CharacterShadows（所有角色影子的独立层，z = 100）
├── Camera2D（SceneCameraRig）
├── PlayerVisual（复用玩家 UnitData；整体按脚底 Y 获得 z 波段）
├── GarrisonVisual_*（直接使用真实驻军 UnitData 的表现）
└── UI（标题/提示/状态、出口倒计时、日志、选项对话）
```

- 围墙/塔楼/城门/楼梯分别由 `CastleWall`、`CastleTower`、`CastleGate`、`CastleStair` 数据实体描述；场景依据这些矩形生成地面移动碰撞与城墙顶部可行走区域。
- 世界 2800×1900：城门南侧与两翼保留攻城军队/器械部署空地，出口位于外围空地边缘。
- 两处楼梯（西墙、东墙）都连接地面与对应城墙顶部；楼梯是连续可行走通道，沿楼梯方向直接行走即可上下城，不再按 E 传送。层级切换只发生在跨过墙体内缘/楼梯基座时，角色坐标不变。
- 地面碰撞只在楼梯经过的墙体内半段挖出开口，外墙半段仍阻挡，城外不能从楼梯登墙；楼梯之外的城墙仍然完整阻挡。
- 地面移动与箭矢阻挡是两套独立判断：箭矢按线段与墙/塔/关闭城门矩形求交，不使用随机命中概率。
- 四边出口共用同一个 3 秒倒计时（`SettlementSceneBase.PEACEFUL_EXIT_COUNTDOWN_SECONDS`）：场景上/下/左/右边缘均为和平离开区域，离开即取消；城墙与城门位于场景内部，不会被判定为出口。
- 长按 TAB 满 1 秒也可直接返回大地图，不要求站在边缘；松开立即取消。该逻辑只在和平小场景启用，战斗场景不响应。

城镇实际结构（`town_scene.gd`，继承 `SettlementSceneBase`）：

```text
Town (Node2D)
├── CharacterShadows（所有角色影子的独立层，z = 100）
├── Camera2D（SceneCameraRig）
├── PlayerVisual（复用玩家 UnitData；整体按脚底 Y 获得 z 波段）
├── TownMerchantVisual / TownSlaveTraderVisual / TownCitizenVisual_*
└── UI（标题/提示/状态、出口倒计时、日志、选项对话、MarketPanel、TavernPanel 出售视图）
```

- 商人只作为 `MarketPanel` 的场景入口；奴隶贩子只作为 `TavernPanel.open_sale()` 的场景入口，交易/库存/价格仍由现有管理器结算。
- 市民是运行时 `UnitData` + `UnitVisual` 表现，不注册进 `UnitManager`，不参与市场或俘虏数据。
- 世界 2600×1800：方形城墙包围城内区域，南侧主城门是城内/城外的地面通道；城墙外保留攻城部署空地。
- 四角各有一座塔楼，西墙与东墙各有一处可用楼梯；楼梯与城堡共用同一套连续通行逻辑，可直接走上城墙顶部并原路返回。
- 巡逻守军由 `SettlementSceneBase._setup_garrison_guards()` 从对应城镇真实驻军读取，城内展示上限 6 人；进入/离开场景不增减驻军。
- 摊位碰撞只覆盖下方柜台，水池碰撞按实际池沿矩形；建筑、城墙、塔楼仍完整阻挡。
- 城堡/城镇所有角色（玩家、守军、NPC、市民）统一由 `CharacterDepthSort` 按脚底 Y 分配角色整体 z 波段；影子移到独立影子层，不参与角色间整体排序。

当前默认战斗入口实际结构：

```text
Battle (Node2D，formation_battle_scene.gd，继承 SideScrollBattleScene)
├── World/Shadows
├── World/Characters（士兵，Y 排序）
├── Camera2D（SceneCameraRig）
└── UI（战前编队槽位、开始按钮、编队标记、原有战斗 UI）
```

- `FormationBattleScene` 关闭横板布局，沿用 `BattleScene` 的 3600×2048 战场、生成位置、绘制与索敌范围；士兵尺寸、移动速度与镜头最大缩放不变。
- 战前编队/部署逻辑继续复用 `SideScrollBattleScene`；确认开始后生成并放置双方士兵，镜头从战前视角平滑过渡到玩家控制角色。
- 横板村庄 `side_scroll_village.tscn` 与横板战斗 `side_scroll_battle.tscn` 文件及脚本保留，仍可被测试直接实例化，但普通入口不再使用。
- 旧场景文件不删除；横板场景复用旧场景的数据读取、单位生成、交互、战斗驱动与结算。

## 4. 生命周期

### 4.1 进入小场景

1. 记录来源（大地图位置、返回方式）。
2. 压入 `small_scene` 暂停原因（WorldTime = 0）。
3. 切换场景。
4. 场景控制器从 `WorldContext` 读取地点、部队、NPC 数据。
5. 生成表现节点，绑定局部逻辑。
6. `SceneTime` 在 `_physics_process` 中正常推进。

### 4.2 离开小场景

1. 收集本场景需要保留的变化（例：地点状态、NPC 状态）。
2. 通过管理器接口写回数据。
3. 释放表现节点。
4. 移除 `small_scene` 暂停原因。
5. 返回大地图，恢复进入前的时间倍率。

进入前的大地图倍率由 `GameManager` 保存/恢复，不由场景自己决定。

Milestone 1 已验证：

- New Game 创建 `WorldContext` 后进入 WorldMap。
- 返回主菜单会销毁 `WorldContext`，不残留旧场景节点。
- 读档会重建 `WorldContext` 并进入 WorldMap。
- 场景切换不会重复创建 Autoload。

### 4.3 场景切换与 WorldContext

- `WorldContext` 不随场景切换销毁。
- 场景切换期间世界 tick 可以继续（战斗场景），也可以暂停（小场景探索）。
- 任何场景都不得创建自己的 `WorldContext`。

## 5. 大地图与战斗

战斗场景是特殊小场景：

- 由 `BattleManager` 创建 `BattleSession` 后进入。
- 场景控制器只读取 `BattleSession` 和参战部队数据。
- 战斗临时 HP、位置、行为写 `BattleSession`，不写 `UnitData`。
- 战斗结束后由 `BattleManager` 统一结算并返回大地图。

详见 [Combat_System.md](Combat_System.md)。

普通遭遇与战斗入口使用 `SceneManager.FORMATION_BATTLE_SCENE`；`BATTLE_SCENE` 与 `SIDE_SCROLL_BATTLE_SCENE` 常量保留。编队战斗场景在 3600×2048 战场基础上增加战前编队、自由镜头与部署阶段，开始战斗后镜头平滑聚焦玩家角色，规则见 [Combat_System.md](Combat_System.md) 第 18 节。

### 5.1 小场景摄像机（`SceneCameraRig`）

村庄与战斗共用 `Scripts/Systems/Scene/scene_camera_rig.gd`：

| 项 | 规则 |
|---|---|
| 统一视野 | `VIEW_SIZE = 960×540` 世界单位；1920×1080 下缩放 2 倍 |
| 其他分辨率 | `min(viewport.x / 960, viewport.y / 540)`，至少保留统一视野区域 |
| 默认模式 | 平滑跟随当前玩家控制角色 |
| 战斗控制权切换 | 自动跟随新控制单位；观战时保持当前位置 |
| 自由视角 | `F` 切换；WASD / 方向键移动镜头，不移动角色 |
| 滚轮缩放 | 用户缩放倍率 0.5–2.5，步长 1.1；与统一视野缩放相乘 |
| 切回跟随 | 立即重新定位到当前跟随目标 |
| 战斗开始过渡 | 从战前镜头位置/倍率平滑过渡到当前玩家控制角色与默认倍率（默认约 1 秒）；过渡期间忽略滚轮与自由镜头输入 |
| 控制权切换 | 过渡结束后继续按最新控制目标跟随；玩家死亡后转移到新单位仍有效 |
| 边界 | 跟随与自由模式均限制在场景/战场边界内；场景小于视野时居中 |

- 每个小场景只有一个 `Camera2D`；`SceneCameraRig` 只操作它，不创建额外摄像机。
- 自由视角在战斗/村庄中只改变镜头位置，不写入 `UnitData`、`PartyData` 或战斗位置。

## 6. 时间规则

| 场景 | WorldTime | SceneTime |
|---|---:|---:|
| 主菜单 | 0 | 无 |
| 身份选择 | 0（仍处于主菜单暂停原因下） | 无 |
| 大地图 | 由 `TimeManager` 基础倍率决定 | 无 |
| 小场景探索 | 0 | 1.0 |
| 小场景对话 | 0 | 1.0 |
| 屏幕内战斗 | 0（`battle` 暂停） | 1.0 |

## 7. 场景状态与存档

- 场景节点不进入存档。
- 需要恢复的局部状态写入 `SaveData.scene_state` 或对应实体数据。
- 例如：玩家进入村庄时的位置可以不做精确恢复，但地点归属、NPC 状态必须保存。
- 初期读档统一回到大地图，不恢复小场景。

## 8. 实现状态

| 项 | 状态 |
|---|---|
| 场景路径常量 | 已实现 |
| `change_scene` | 已实现（无过渡动画） |
| MainMenu | 已实现（新游戏入口/继续/读取/设置/退出） |
| IdentitySelect | 已实现（全屏类别/身份/最终确认；最终确认前不建世界） |
| WorldMap | 已实现（地图/图标/时间/交互/保存/追逐焦点/悬浮信息） |
| Village | 已实现（玩家、村庄头人、对话、越界 3 秒倒计时、长按 TAB 返回） |
| SideScrollVillage | 已实现（A/D 移动、地面纵深、NPC 实际位置交互、长按 TAB 返回；保留场景） |
| Town | 已实现（外围城墙/城门、四角塔楼、两处连续楼梯、城墙顶部、主街、市场广场、奴隶区、市民广场、商人/奴隶贩子/市民、真实驻军巡逻守军、骑兵下马表现、四边出口） |
| Castle | 已实现（四方围墙、四角塔楼、主城门、两处连续楼梯、城墙顶部、外围部署空地、真实驻军守军、骑兵下马表现、四边出口） |
| BattleScene | 已实现 |
| SideScrollBattle | 已实现（3600×1080、战前自由镜头/缩放、8 编队槽位与部署；普通入口） |
| 小场景统一摄像机 | 已实现（跟随 / 自由视角 / 边界 / 统一视野 / 滚轮缩放） |
| 加载画面/过渡 | TODO |
| 异步加载 | TODO |

## 9. 扩展方向

- 异步加载与进度条。
- 场景切换淡入淡出。
- 小场景内返回大地图的统一入口。
- 场景对象池（大量单位时）。
- 大地图 UI 迁移为可编辑场景（当前为程序化构建）。
