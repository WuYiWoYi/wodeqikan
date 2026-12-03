class_name CharacterDepthSort
extends RefCounted
## 角色整体深度排序的唯一实现。
##
## 每个角色（人物、马匹、武器、装备、缨饰）在场景中只占一个 z 波段：
## 角色根节点按脚底 Y 获得 `CHARACTER_BASE_Z + rank × BAND_STRIDE`，
## 内部部件继续使用 VisualLayers 的相对负 z，不在角色之间单独参与排序。
## 因此任一角色的全部非影子贴图要么整体高于、要么整体低于另一个角色。
##
## 影子是唯一允许脱离角色整体排序的部分：场景把影子移到独立影子层，
## 影子层 z = SHADOW_LAYER_Z，影子部件相对 z = -99，最终恒为 1，
## 位于地形（z = 0）之上、所有角色波段（最低 200）之下。
##
## 战斗场景的 Characters 容器 z = 200；城堡/城镇小场景的角色直接挂在
## 场景根节点（z = 0）下，因此前者使用 band_offset()，后者使用 rank_z()。

const Layers = preload("res://Scripts/Systems/Combat/visual_layers.gd")

## 相邻角色波段的间隔。必须严格大于角色内部非影子层级跨度，
## 否则前排最低部件仍可能低于后排最高部件。
const BAND_STRIDE: int = 80
## 内部非影子层级范围：-80（人左腿）到 -10（右手武器），跨度 70。
const PART_BOTTOM_Z: int = Layers.LEG_LEFT
const PART_TOP_Z: int = Layers.RIGHT_HAND_WEAPON
const PART_SPAN: int = PART_TOP_Z - PART_BOTTOM_Z
## 小场景中第一个角色波段的基准 z（战斗场景由 Characters 容器提供 200）。
const CHARACTER_BASE_Z: int = 200
## 独立影子层 z；配合影子部件相对 z = -99 得到最终 z = 1。
const SHADOW_LAYER_Z: int = 100
## 引擎 z_index 上限 4096：CHARACTER_BASE_Z + rank × BAND_STRIDE ≤ 4096。
const MAX_RANK: int = 48


## 容器已提供 CHARACTER_BASE_Z 时，角色根节点相对容器的 z。
static func band_offset(rank: int) -> int:
	return clampi(rank, 0, MAX_RANK) * BAND_STRIDE


## 角色直接挂在 z = 0 的场景根节点下时的绝对 z。
static func rank_z(rank: int) -> int:
	return CHARACTER_BASE_Z + band_offset(rank)


## 按脚底 Y 升序分配唯一波段；同 Y 时用稳定节点名排序，避免每帧抖动。
## 角色数量超过可用波段时把名次均匀压缩到完整范围，绝不留下重叠波段。
static func apply_to_visuals(visuals: Array) -> void:
	var characters: Array[UnitVisual] = []
	for item: Variant in visuals:
		if item is UnitVisual and is_instance_valid(item):
			characters.append(item as UnitVisual)
	if characters.is_empty():
		return
	characters.sort_custom(_sort_before)
	var count: int = characters.size()
	for index: int in range(count):
		var rank: int = index
		if count > MAX_RANK + 1:
			rank = int(round(
				float(index) * float(MAX_RANK) / float(count - 1)
			))
		characters[index].z_index = rank_z(rank)


static func _sort_before(a: UnitVisual, b: UnitVisual) -> bool:
	if not is_equal_approx(a.position.y, b.position.y):
		return a.position.y < b.position.y
	return String(a.name) < String(b.name)
