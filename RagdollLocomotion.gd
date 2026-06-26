## DEPRECATED — Replaced by TorsoController.gd (CharacterBody2D hybrid architecture).
## This file is kept for reference. It is not loaded by any scene or script.
## Remove after confirming TorsoController works correctly.
extends RigidBody2D
class_name RagdollLocomotion
## 躯干移动控制器 —— 挂载在骨盆/躯干刚体上。[br]
## A/D 键盘 → [method apply_central_impulse] 水平推力，自动限速。[br]
## 双腿通过 [ActiveJoint2D] 接收正弦目标角度，实现物理摆动行走。[br]
## 接地检测、跳跃也在本脚本处理。


# ============================================================
# 移动参数
# ============================================================

## 水平推力（牛顿·秒/帧）
@export var move_force: float = 1200.0

## 水平最大速度（像素/秒）
@export var max_speed: float = 500.0

## 跳跃冲量（牛顿·秒）
@export var jump_impulse: float = 550.0

## 空中水平控制系数（0~1，低于 1 则空中更难变向）
@export var air_control: float = 0.4


# ============================================================
# 行走动画参数
# ============================================================

## 行走频率系数（值越大，腿蹬得越快）
@export var walk_freq: float = 8.0

## 大腿摆动幅度（弧度）
@export var walk_amp: float = 0.55

## 膝盖静止弯曲弧度（>0 = 微屈，防止反关节）
@export var knee_rest_angle: float = 0.25

## 空中膝盖收缩弧度（落地时膝盖更弯）
@export var knee_air_angle: float = 0.6


# ============================================================
# 输入映射
# ============================================================

@export var input_left: String = "p1_left"
@export var input_right: String = "p1_right"
@export var input_jump: String = "p1_jump"


# ============================================================
# 关节引用
# ============================================================

@export var left_hip: ActiveJoint2D     ## 左大腿
@export var left_knee: ActiveJoint2D    ## 左小腿
@export var right_hip: ActiveJoint2D    ## 右大腿
@export var right_knee: ActiveJoint2D   ## 右小腿


# ============================================================
# 运行时状态
# ============================================================

var _walk_t: float = 0.0       # 行走动画相位
var _is_grounded: bool = false # 是否着地


# ============================================================
func _ready() -> void:
	# 启用接触监控 —— 用于接地检测
	contact_monitor = true
	max_contacts_reported = 6


# ============================================================
func _physics_process(delta: float) -> void:
	# ---- 1. 接地检测 ----
	_is_grounded = _check_grounded()

	# ---- 2. 水平移动 ----
	var direction: float = Input.get_axis(input_left, input_right)
	if direction != 0.0:
		var force_mult: float = 1.0 if _is_grounded else air_control
		apply_central_impulse(Vector2(direction * move_force * force_mult * delta, 0.0))

	# 速度限制
	_apply_speed_limit()

	# ---- 3. 跳跃 ----
	if Input.is_action_just_pressed(input_jump) and _is_grounded:
		apply_central_impulse(Vector2(0.0, -jump_impulse))

	# ---- 4. 行走动画 —— 更新正弦相位 ----
	var speed_frac: float = clampf(absf(linear_velocity.x) / max(1.0, max_speed), 0.0, 1.0)
	if _is_grounded and speed_frac > 0.05:
		_walk_t += delta * walk_freq * speed_frac
	else:
		# 静止或空中：缓慢回到中立
		_walk_t = move_toward(_walk_t, 0.0, delta * walk_freq * 0.5)

	# ---- 5. 行走动画 —— 写入腿关节目标角度 ----
	# 左腿 / 右腿反相（π 相位差）
	var left_target: float = sin(_walk_t) * walk_amp * speed_frac
	var right_target: float = sin(_walk_t + PI) * walk_amp * speed_frac

	if left_hip:
		left_hip.target_angle = left_target
	if right_hip:
		right_hip.target_angle = right_target

	# 膝盖微屈：空中更弯，着地更直
	var knee_angle: float = knee_air_angle if not _is_grounded else knee_rest_angle
	if left_knee:
		left_knee.target_angle = -knee_angle
	if right_knee:
		right_knee.target_angle = -knee_angle


# ============================================================
# 内部方法
# ============================================================

## 检测是否着地：向下射线检测（Godot 4.7 RigidBody2D 无 get_contact_local_* 方法）
func _check_grounded() -> bool:
	# 若当前有任何物理接触则视为着地（简化方案）
	if get_contact_count() > 0:
		return true
	# 备用：向下短射线检测
	var space_state := get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(
		global_position,
		global_position + Vector2(0, 22.0)
	)
	query.exclude = [self]
	var result := space_state.intersect_ray(query)
	return not result.is_empty()


## 限制水平速度不超过 [member max_speed]
func _apply_speed_limit() -> void:
	var vx: float = linear_velocity.x
	if absf(vx) > max_speed:
		linear_velocity.x = signf(vx) * max_speed
