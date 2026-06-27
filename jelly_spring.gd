extends RefCounted
class_name JellySpring
## 弹簧 —— 连接两个粒子，驱动软体形变

enum Type {
	STRUCTURAL,  # 水平/垂直相邻 —— 主要形状保持
	SHEAR,       # 对角线相邻 —— 抗剪切
	BEND,        # 隔一个粒子 —— 抗折叠
}

# 连接的粒子索引（指向 JellyPhysics.particles 数组）
var particle_a: int
var particle_b: int
# 弹簧静止长度
var rest_length: float
# 刚度系数
var stiffness: float
# 阻尼系数
var damping: float
# 弹簧类型
var type: Type
# 是否为内部弹簧（非边缘——用于渲染过滤）
var is_internal: bool = true


func _init(a: int, b: int, rest: float, stiff: float, damp: float, t: Type) -> void:
	particle_a = a
	particle_b = b
	rest_length = rest
	stiffness = stiff
	damping = damp
	type = t
