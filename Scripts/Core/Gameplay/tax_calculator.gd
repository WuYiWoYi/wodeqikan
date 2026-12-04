class_name TaxCalculator
extends RefCounted
## 封地税收的唯一计算入口。
##
## 统一按“繁荣度每日基础税率”计算，村庄/城镇/城堡使用同一公式：
## 每日税收 = 繁荣度 × 每点繁荣度每日税率。
## 户数不再直接参与税收；户数只影响粮食产出与短缺损失。
## 税率来自 SettlementEconomyConfig，UI 与业务层不得自行复制公式。
## 结果统一经 GoldUtils 保留两位小数；非正数返回 0，不允许负数。

const DEFAULT_RATE_PER_PROSPERITY: float = 0.1
## 兼容旧调用点的命名；新代码应使用 DEFAULT_RATE_PER_PROSPERITY。
const DEFAULT_RATE_PER_HOUSEHOLD: float = DEFAULT_RATE_PER_PROSPERITY


static func compute_daily_tax(
	prosperity: float, rate_per_prosperity: float = DEFAULT_RATE_PER_PROSPERITY
) -> float:
	if prosperity <= 0.0 or rate_per_prosperity <= 0.0:
		return 0.0
	return GoldUtils.normalize(prosperity * rate_per_prosperity)
