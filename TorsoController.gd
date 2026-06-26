extends CharacterBody2D
class_name TorsoController
## 混合驱动方案的躯干运动根。[br]
## CharacterBody2D 提供标准平台物理（重力、移动、跳跃、move_and_slide），[br]
## 通过 ActiveJoint2D 驱动双腿 PID 关节实现摆腿行走动画。


# ============================================================
# 移动参数
# ============================================================

@export var move_speed: float = 400.0
@export var jump_impulse: float = -600.0
@export var gravity_multiplier: float = 1.0


# ============================================================
# 行走动画参数
# ============================================================

@export var walk_freq: float = 8.0
@export var walk_amp: float = 0.5
@export var hip_rest_angle: float = 1.57   # PI/2，大腿自然下垂
@export var knee_rest_angle: float = 0.3
@export var knee_air_angle: float = 0.7


# ============================================================
# 输入映射
# ============================================================

@export var input_left: String = "p1_left"
@export var input_right: String = "p1_right"
@export var input_jump: String = "p1_jump"


# ============================================================
# 关节引用
# ============================================================

@export var left_hip: ActiveJoint2D
@export var left_knee: ActiveJoint2D
@export var right_hip: ActiveJoint2D
@export var right_knee: ActiveJoint2D


# ============================================================
# 运行时状态
# ============================================================

var _gravity: float
var _walk_t: float = 0.0
var _smooth_speed: float = 0.0   # 平滑速度系数，防止目标角度跳变


# ============================================================
func _ready() -> void:
	_gravity = ProjectSettings.get_setting("physics/2d/default_gravity") * gravity_multiplier


# ============================================================
func _physics_process(delta: float) -> void:
	# ---- 1. 重力 ----
	if not is_on_floor():
		velocity.y += _gravity * delta

	# ---- 2. 跳跃 ----
	if Input.is_action_just_pressed(input_jump) and is_on_floor():
		velocity.y = jump_impulse

	# ---- 3. 水平移动 ----
	var direction := Input.get_axis(input_left, input_right)
	if direction != 0.0:
		velocity.x = direction * move_speed
	else:
		velocity.x = move_toward(velocity.x, 0, move_speed)

	# ---- 4. 碰撞结算 ----
	move_and_slide()

	# ---- 5. 行走动画 ----
	_update_walk_animation(delta)


# ============================================================
# 行走动画
# ============================================================

func _update_walk_animation(delta: float) -> void:
	var grounded := is_on_floor()

	# 瞬时速度系数 → 平滑追赶，防止停下时目标角度跳变弹飞人物
	var target_speed := clampf(absf(velocity.x) / max(1.0, move_speed), 0.0, 1.0)
	_smooth_speed = move_toward(_smooth_speed, target_speed, delta * 4.0)

	# 更新相位：有速度时推进，静止时缓慢回到中立
	if grounded and _smooth_speed > 0.02:
		_walk_t += delta * walk_freq * _smooth_speed
	else:
		_walk_t = move_toward(_walk_t, 0.0, delta * walk_freq * 0.5)

	# 髋关节：自然下垂角 ± 平滑摆幅，左右反相
	var swing := sin(_walk_t) * walk_amp * _smooth_speed
	if left_hip:
		left_hip.target_angle = hip_rest_angle + swing
	if right_hip:
		right_hip.target_angle = hip_rest_angle - swing

	# 膝关节：微屈
	var knee := knee_air_angle if not grounded else knee_rest_angle
	if left_knee:
		left_knee.target_angle = -knee
	if right_knee:
		right_knee.target_angle = -knee
