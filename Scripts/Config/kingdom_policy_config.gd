class_name KingdomPolicyConfig
extends Resource
## 王国政策静态配置。
##
## 只描述政策身份与展示/效果接口，不保存某个王国是否启用；
## 启用状态属于 KingdomData.policy_states，由 KingdomManager 统一读写。
## effect_id 预留给后续统一政策效果系统，当前不在这里结算数值。

@export var policy_id: String = ""
@export var policy_name: String = ""
@export_multiline var description: String = ""
@export_multiline var effect_description: String = ""
@export var icon_path: String = ""
@export var default_enabled: bool = false
## 预留：统一政策效果系统按此 ID 查找效果实现。
@export var effect_id: String = ""


func validate() -> bool:
	if policy_id.strip_edges().is_empty():
		push_error("王国政策缺少 policy_id")
		return false
	if policy_name.strip_edges().is_empty():
		push_error("王国政策 %s 缺少名称" % policy_id)
		return false
	return true
