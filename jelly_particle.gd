extends RefCounted
class_name JellyParticle
## 果冻单个粒子 —— 纯数据，由 JellyPhysics 管理

# 位置（世界坐标）
var position: Vector2
# 上一帧位置（Verlet 积分用）
var previous: Vector2
# 累积加速度（每帧清零）
var acceleration: Vector2
# 质量
var mass: float = JellyConstants.PARTICLE_MASS
# 碰撞半径
var radius: float = JellyConstants.PARTICLE_RADIUS
# 是否在网格边缘
var is_edge: bool = false
# 是否活跃（不活跃的粒子跳过物理）
var is_active: bool = true
# 网格坐标
var grid_col: int = -1
var grid_row: int = -1
# 最近一次环境碰撞的法线（渲染凹陷用）
var collision_normal: Vector2 = Vector2.ZERO


func _init(pos: Vector2, col: int, row: int) -> void:
	position = pos
	previous = pos  # 初始静止
	acceleration = Vector2.ZERO
	grid_col = col
	grid_row = row


## 重置粒子到新位置（重生用）
func reset(pos: Vector2) -> void:
	position = pos
	previous = pos
	acceleration = Vector2.ZERO
	collision_normal = Vector2.ZERO


## 施加力（累积到 acceleration）
func apply_force(force: Vector2) -> void:
	acceleration += force / mass


## 施加冲量（直接修改 previous，立即产生速度）
func apply_impulse(impulse: Vector2) -> void:
	previous -= impulse / mass
