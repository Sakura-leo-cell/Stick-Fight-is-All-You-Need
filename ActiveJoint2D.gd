extends RigidBody2D
class_name ActiveJoint2D
## PID 主动关节控制器 —— 用物理扭矩驱动刚体旋转到目标角度。[br]
## 挂载在火柴人的四肢 RigidBody2D 上。[br]
## 父级逻辑每帧设置 [member target_angle]，本脚本用 PID 算法实时施加 [method RigidBody2D.apply_torque]。[br][br]
## 使用方式：
##   1. 将四肢 RigidBody2D 的类型改为 ActiveJoint2D
##   2. 在父级脚本中获取引用：@onready var upper_arm: ActiveJoint2D = $UpperArm
##   3. 每帧设置：upper_arm.target_angle = computed_ik_angle


# ============================================================
# PID 参数（在编辑器中微调手感）
# ============================================================

## 比例增益 —— 越高越"有力"，越低越"软绵绵"
@export var kp: float = 200.0

## 积分增益 —— 消除稳态误差。0 表示不使用积分项（推荐初始为 0）
@export var ki: float = 0.0

## 微分增益 —— 阻尼系数，防止震荡和过冲
@export var kd: float = 15.0

## 最大扭矩绝对值。防止数值爆炸导致模型飞出去
@export var max_torque: float = 1500.0

## 积分饱和上限（自动从 max_torque / ki 推导，仅在 ki != 0 时有效）
@export var integral_limit: float = 100.0


# ============================================================
# 运行时状态
# ============================================================

## 目标角度（弧度）。由父级逻辑每帧写入
var target_angle: float = 0.0

## PID 积分累积项（内部使用，可通过 [method reset] 清零）
var _integral: float = 0.0

## 上一帧误差（用于微分项计算，仅在需要完整 PID 时使用）
var _prev_error: float = 0.0


# ============================================================
# 公共方法
# ============================================================

## 重置积分累积和微分历史（角色重生时调用）
func reset() -> void:
	_integral = 0.0
	_prev_error = 0.0


## 直接跳到目标角度（瞬间旋转 + 清空角速度 + 重置 PID）
func snap_to_target() -> void:
	rotation = target_angle
	angular_velocity = 0.0
	reset()


# ============================================================
# 初始化
# ============================================================

func _ready() -> void:
	# 初始化目标角度为当前角度，避免 PID 在首帧产生力矩爆炸
	target_angle = rotation


# ============================================================
# 物理帧回调
# ============================================================

func _physics_process(delta: float) -> void:
	# 1. 当前角度
	var current: float = rotation

	# 2. 角度误差 —— 处理 ±π 环绕
	var error: float = _angle_difference(target_angle, current)

	# 3. 积分（proportional + integral）
	if ki > 0.0:
		_integral += error * delta
		#  anti-windup：限制积分累积
		var limit: float = integral_limit if integral_limit > 0.0 else max_torque / ki
		_integral = clampf(_integral, -limit, limit)
	else:
		_integral = 0.0

	# 4. 微分 —— 使用角速度的负值（稳定、无导数噪声）
	var derivative: float = -angular_velocity

	# 5. PID 输出
	var torque: float = kp * error + ki * _integral + kd * derivative

	# 6. 限幅后施加扭矩
	torque = clampf(torque, -max_torque, max_torque)
	apply_torque(torque)

	# 7. 存储误差供下一帧（备用）
	_prev_error = error


# ============================================================
# 内部工具
# ============================================================

## 计算两个角度之间的最短差值（弧度），结果始终在 [-PI, PI]。
static func _angle_difference(target: float, current: float) -> float:
	var diff: float = fmod(target - current, TAU)
	if diff > PI:
		diff -= TAU
	elif diff < -PI:
		diff += TAU
	return diff
