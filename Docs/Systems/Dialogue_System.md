# 对话系统

**核心逻辑：** `Scripts/Systems/Dialogue/dialogue_manager.gd`
**数据配置：** `Scripts/Systems/Dialogue/dialogue_data.gd`、`Data/Dialogues/*.tres`
**状态：** 数据驱动单节点对话、村庄对话框、大地图劫匪/领主通用交互对话与选项跳转、首次对话人物发现接入已实现；条件/效果命令表与复杂对话树未实现

---

## 1. 使用范围

大地图与小场景共用同一套对话系统。

触发方式：

| 场景 | 触发 |
|---|---|
| 大地图 | 接近 NPC、接近其他部队、地点交互 |
| 小场景 | 角色接近 NPC、点击交互 |

## 2. 数据模型（当前实现）

对话由节点组成，节点可包含多个选项：

```text
DialogueData (Resource)
├── dialogue_id
├── speaker_name
├── speaker_person_id（可选：说话 NPC 的稳定人物 ID）
├── start_node_id
└── nodes: { node_id: { "text": String, "choices": Array[Dictionary] } }
```

单个选项：

| 字段 | 说明 |
|---|---|
| `text` | 显示文本 |
| `next_node_id` | 下一个节点；空字符串表示结束对话 |

当前规则：

- 对话配置使用 `DialogueData` 资源，放在 `Data/Dialogues/`。
- 每个节点保存完整文本与选项列表；UI 只渲染 `DialogueManager` 提供的数据，不硬编码文本。
- 文本支持由场景替换的占位符，例如 `{village_name}`。
- 目标节点不存在时结束对话，避免 UI 卡死。
- 条件、效果、好感度与任务跳转尚未接入；后续可在选项字典中扩展，而不改 UI 基本结构。

## 3. 条件与效果

条件示例：

- 阵营关系 >= 某值。
- 领主好感度 >= 某值。
- 玩家拥有某物品/士兵。
- 任务状态。
- 世界时间。

效果示例：

- 改变好感度。
- 触发任务。
- 招募单位。
- 给予物品。
- 改变阵营关系。
- 开始战斗。

规则：

- 条件与效果使用**受控命令表**（白名单），禁止 `Expression` / `eval` 任意执行。
- 命令注册在统一位置，新增命令必须更新本文件。
- 效果只通过管理器接口修改数据，不直接改场景节点。
- 所有条件/效果失败都要记录原因，不能静默跳过。

## 4. DialogueManager

| 方法/字段 | 说明 |
|---|---|
| `start_dialogue(data: DialogueData, start_node_id = "")` | 开始会话；校验资源与起始节点。成功开始后若 `data.speaker_person_id` 非空，调用 `CharacterDiscoveryManager.discover_character()` 统一触发百科人物首次发现；失败或取消不触发 |
| `get_speaker_name()` / `get_current_text()` / `get_choices()` | 供 UI 读取当前节点 |
| `choose(index) -> bool` | 选择选项；返回 true 表示仍在对话，false 表示结束或无效 |
| `end_dialogue()` | 结束会话并清空当前节点 |
| `is_active()` | 是否处于对话中 |
| `active_dialogue_id` / `current_node_id` | 当前对话与节点 |

职责：

- 校验并维护 `DialogueData` 会话状态。
- 提供当前文本与选项。
- 执行选项跳转；空目标或缺失目标结束对话。

不负责：UI 排版、字体、立绘、条件/效果计算（尚未实现）。

## 5. 时间规则

| 场景 | WorldTime | SceneTime |
|---|---:|---:|
| 大地图对话 | 0 | 无 |
| 小场景普通探索对话 | 0 | 1.0 |
| 小场景战斗对话 | 不支持 | — |

- 大地图对话开始时压入 `world_dialogue` 暂停原因，结束时移除。
- 小场景对话保持 `small_scene` 暂停，SceneTime 正常。
- UI 动画使用真实时间。

## 6. 数据存储

- 静态对话使用 `DialogueData` `Resource`，放在 `Data/Dialogues/`；当前示例为 `village_elder.tres`。
- 对话进度与已选分支属于运行时状态，不进入存档；本阶段的村庄对话每次从起始节点开始。
- 对话节点不保存场景节点引用。
- 后续若需要跨场景对话进度，再写入 `SaveData.world_state` 或任务数据。

## 7. UI

- 公共布局由 `Scripts/UI/Dialogue/dialogue_panel.gd`（`DialoguePanel`）提供：
  左侧人物贴图；右侧上方姓名与身份（或兵力/关系）信息；下方带独立背景、
  边框与圆角的对话文本与交互按钮区域。
- 村庄头人/冒险者、城镇商人/铁匠/奴隶贩子、大地图劫匪/领主对话共用同一
  视觉结构；各场景只提供人物、身份、文本、选项与业务动作。
- 村庄 `DialogueManager` 对话仍可显示条件不满足的原因；大地图部队交互对话对不可执行选项直接隐藏，不生成禁用按钮（见第 10 节）。
- 键盘和鼠标都可操作。
- 对话 UI 不直接执行效果，只把选择交给 `DialogueManager` 或控制器。
- 城镇/城堡共用 `SettlementSceneBase.show_dialogue(..., speaker_person_id)`；
  面板成功显示并压入暂停后才调用发现入口，距离不足、面板已占用等失败路径不触发。
  村庄头人通过 `DialogueData.speaker_person_id` 走 `DialogueManager` 同一入口。

## 8. 实现状态

| 项 | 状态 |
|---|---|
| `DialogueManager` 会话与节点跳转 | 已实现 |
| `DialogueData` 数据 Resource | 已实现 |
| 村庄对话 UI（屏幕下方） | 已实现：人物贴图、姓名、身份、文本、数据驱动选项；离开选项固定在最后 |
| 城镇要人对话 UI | 已实现：商人/铁匠/奴隶贩子共用公共对话面板 |
| 村庄头人触发与距离校验 | 已实现 |
| 条件/效果命令表 | 未实现 |
| 复杂对话树、多选项分支 | 数据结构可扩展；村庄头人可追加采邑选项，候选人提供招募选项 |
| 大地图通用对话 UI | 已实现（劫匪/家族领主共用 `EncounterDialoguePanel`；其他敌对部队保留旧面板） |

## 9. 村庄业务动作（阶段 7 新增）

村庄场景在渲染选项后，由 `VillageScene._execute_dialogue_action()` 把 action 转交给管理器；`DialogueManager` 仍只负责会话与跳转：

| action | 入口 | 管理器 |
|---|---|---|
| `recruit_adventurer` | 冒险者候选人对话 | `AdventurerRecruitmentManager.recruit_candidate()` |
| `recruit_fief` | 村庄头人对话（玩家自有且有储备） | `FiefRecruitmentManager.recruit_group()` |

- 选项只携带最小参数（候选人 ID / 村庄 ID）；权限、金币、储备与回滚由管理器校验。
- 招募成功后对话关闭；失败显示管理器 `last_error`，不修改世界数据。
- 已招募冒险者再次对话不再生成 `recruit_adventurer` 选项。
- 这些动作不进入条件/效果白名单，仍属于村庄 UI 的受控业务入口。

## 10. 大地图部队交互对话（当前实现）

与 `DialogueManager` 的 `DialogueData` 分开：劫匪/领主交互由
`EncounterDialogueController` 维护状态机，`EncounterDialoguePanel` 只渲染快照。

| 模块 | 职责 |
|---|---|
| `EncounterDialogueController` | 对话节点、动态选项、关系分级、位置查询、战斗请求 |
| `EncounterDialoguePanel` | 继承公共 `DialoguePanel`；只把控制器快照映射为头像/姓名/关系/文本/选项/任意键提示，并发意图信号 |
| `EncounterTextConfig` | 全部对白、选项与关系分级模板 |
| `RelationshipManager` | 玩家与 NPC 领主关系度的唯一读写/分级入口 |

规则：

- 进入领主交互对话时，控制器以 `NobleData.lord_id` 调用 `CharacterDiscoveryManager.discover_character()`；
  劫匪对话没有百科人物词条，不触发发现。
- 状态：问候/选项、二次确认、位置列表、结果、开战确认、结束；关闭时清空状态。
- 关系度 -100..100，默认 0，五级互斥：严重敌视/不友好/中立/友好/非常友好。
- 领主对话快照包含 `personal_relation_text` / `personal_relation_value` / `personal_relation_tier`，面板显示“与玩家的关系：+30（非常友好）”；数值来自 `RelationshipManager.get_relationship(noble.lord_id)`，不使用家族关系代替。
- 不满足当前条件的选项在生成列表时直接隐藏，不显示灰色禁用按钮；`EncounterDialogueController.choose()` 仍会复核条件，防止过期选项被执行。
- 玩家主动接触领主的问候只看个人关系度，不看家族或王国敌对；要求投降另有同族/同国限制：同家族或同王国时**不生成**该选项，也不显示任何限制说明。
- 位置查询只列当前领主家族的存活成员，排除当前领主与玩家；关系 < 0 时拒绝。
- 战斗请求一次性消费；UI 不结算规则、不直接改世界字段。
- 劫匪放行或领主结束对话后，通过 `EncounterManager` 的 AI 快照恢复对方拦截前目标。

## 11. 待确认

- 对话图的编辑器工作流（手写 `.tres` 还是外部工具导出）。
- 是否支持本地化 key。
- 条件/效果的完整清单。
- 关系度变化事件与好感来源（当前只有读写/分级接口）。
