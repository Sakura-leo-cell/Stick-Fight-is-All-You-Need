extends RagdollBody

# ============================================================
# 双层主动布娃娃控制器
# 动画层 (Ghost)  →  物理层 (PD Tracker)
# ============================================================

# ============================================================
# 动画层参数
# ============================================================
const GHOST_MOVE_SPEED  = 400.0
const GHOST_GROUND_Y    = -130.0    # 幽灵站立时的地面高度
const GRAVITY           = 300.0

# 行走动画
const WALK_FREQ         = 8.0
const WALK_LEG_AMP      = 0.5
const WALK_ARM_AMP      = 0.3
const IDLE_BREATHE_AMP  = 0.03
const IDLE_BREATHE_FREQ = 3.0

# 空中姿态
const AIR_LEG_BEND      = 0.5
const AIR_ARM_UP        = -1.0

# ============================================================
# 物理跟踪参数
# ============================================================

# 躯干 → 幽灵位置 弹簧-阻尼
const TORSO_POSITION_KP  = 800.0
const TORSO_POSITION_KD  = 160.0

# 躯干旋转 PD（保持直立）
const TORSO_BALANCE_KP   = 250.0
const TORSO_BALANCE_KD   = 250.0

# 关节旋转 PD
const JOINT_KP           = 4000.0
const JOINT_KD           = 400.0
const MAX_JOINT_TORQUE   = 12000.0

# ============================================================
# 动作参数
# ============================================================
const JUMP_VELOCITY      = -200.0
const PUNCH_IMPULSE      = 1000.0
const ATTACK_DURATION    = 0.15
const ATTACK_COOLDOWN    = 0.4
const DEATH_Y            = 800.0

# ============================================================
# 导出变量
# ============================================================
@export var input_prefix: String = "p1"
@export var use_mouse_aim: bool = true

# ============================================================
# 动画层状态
# ============================================================
enum AnimState { IDLE, WALK, AIR, ATTACK, HITSTUN }

var anim_state: AnimState = AnimState.IDLE
var ghost_position: Vector2 = Vector2.ZERO
var ghost_velocity: Vector2 = Vector2.ZERO
var is_ghost_grounded: bool = true
var walk_phase: float = 0.0
var facing_dir: float = 1.0

# ============================================================
# 物理层状态（仅本层新增，基础属性继承自 body.gd）
# ============================================================
var cooldown_timer: float = 0.0

# ============================================================
# 站姿定义 —— 各关节相对父节点的目标角度（弧度）
# 正值 = 顺时针旋转（Godot 坐标系）
# ============================================================
const REST_POSE = {
	"ArmR":  -2.2,   # 右上臂下垂
	"ArmR2":  0.0,   # 右前臂伸直
	"ArmL":   2.2,   # 左上臂下垂
	"ArmL2":  0.0,   # 左前臂伸直
	"LegL":   0.15,  # 左大腿微前倾
	"LegL2":  0.0,   # 左小腿伸直
	"LegR":  -0.15,  # 右大腿微前倾
	"LegR2":  0.0,   # 右小腿伸直
	"Head":   0.0,   # 头竖直
}


# ============================================================
# 初始化
# ============================================================
func _ready():
	super._ready()

	# 躯干物理属性
	mass = 10.0
	linear_damp = 2.0
	angular_damp = 5.0

	# 各肢体物理属性
	_set_limb_physics($ArmR,      2.0, 1.0, 3.0)
	_set_limb_physics($ArmR/ArmR2, 1.0, 1.0, 2.0)
	_set_limb_physics($ArmL,      2.0, 1.0, 3.0)
	_set_limb_physics($ArmL/ArmL2, 1.0, 1.0, 2.0)
	_set_limb_physics($LegL,      3.0, 1.0, 3.0)
	_set_limb_physics($LegL/LegL2, 2.0, 1.0, 2.0)
	_set_limb_physics($LegR,      3.0, 1.0, 3.0)
	_set_limb_physics($LegR/LegR2, 2.0, 1.0, 2.0)
	_set_limb_physics($Head,      1.0, 1.0, 2.0)

	# 幽灵初始位置 = 物理躯干初始位置
	ghost_position = global_position


func _set_limb_physics(limb: RigidBody2D, m: float, ld: float, ad: float):
	if not limb:
		return
	limb.mass = m
	limb.linear_damp = ld
	limb.angular_damp = ad


# ============================================================
# 每帧物理更新
# ============================================================
func _physics_process(delta):
	if is_dead:
		return

	# ---- 计时器 ----
	if cooldown_timer > 0.0:
		cooldown_timer -= delta

	if is_attacking:
		attack_timer -= delta
		if attack_timer <= 0.0:
			is_attacking = false

	if hitstun_timer > 0.0:
		hitstun_timer -= delta
		anim_state = AnimState.HITSTUN
		_apply_pose_control({})   # 硬直：只用默认站姿
		_apply_torso_tracking()   # 仍然跟踪幽灵位置（用于击退后恢复）
		return

	# ---- 摔落死亡 ----
	if global_position.y > DEATH_Y:
		is_dead = true
		died.emit()
		return

	# ---- 动画层 ----
	_update_ghost_movement(delta)
	_update_animation_state()
	var targets = _compute_ghost_poses(delta)

	# ---- 物理层 ----
	_apply_torso_tracking()
	_apply_pose_control(targets)

	# ---- 攻击 ----
	_handle_attack()


# ============================================================
# 动画层：幽灵移动
# ============================================================
func _update_ghost_movement(delta):
	var direction = Input.get_axis(
		input_prefix + "_left",
		input_prefix + "_right"
	)

	# 水平移动
	if direction != 0:
		ghost_position.x += direction * GHOST_MOVE_SPEED * delta
		facing_dir = direction

	# 跳跃
	if Input.is_action_just_pressed(input_prefix + "_jump") and is_ghost_grounded:
		ghost_velocity.y = JUMP_VELOCITY
		is_ghost_grounded = false

	# 重力
	if not is_ghost_grounded:
		ghost_velocity.y += GRAVITY * delta
		ghost_position += ghost_velocity * delta

	# 着地
	if ghost_position.y >= GHOST_GROUND_Y:
		ghost_position.y = GHOST_GROUND_Y
		ghost_velocity.y = 0.0
		is_ghost_grounded = true


# ============================================================
# 动画层：状态机
# ============================================================
func _update_animation_state():
	var has_input = abs(Input.get_axis(input_prefix + "_left", input_prefix + "_right")) > 0.1

	if not is_ghost_grounded:
		anim_state = AnimState.AIR
	elif is_attacking:
		anim_state = AnimState.ATTACK
	elif has_input:
		anim_state = AnimState.WALK
	else:
		anim_state = AnimState.IDLE


# ============================================================
# 动画层：计算目标姿态
# 返回 {node_path: target_joint_angle} 字典
# ============================================================
func _compute_ghost_poses(delta) -> Dictionary:
	var targets = REST_POSE.duplicate()

	match anim_state:
		AnimState.IDLE:
			_compute_idle_pose(targets, delta)
		AnimState.WALK:
			_compute_walk_pose(targets, delta)
		AnimState.AIR:
			_compute_air_pose(targets)
		AnimState.ATTACK:
			_compute_walk_pose(targets, delta)  # 攻击时保留行走
		AnimState.HITSTUN:
			pass  # 使用默认 REST_POSE

	return targets


# ---- 待机：微小呼吸运动 ----
func _compute_idle_pose(targets: Dictionary, delta: float):
	walk_phase = move_toward(walk_phase, 0.0, delta * WALK_FREQ * 0.5)
	var breathe = sin(Time.get_ticks_msec() * 0.001 * IDLE_BREATHE_FREQ) * IDLE_BREATHE_AMP
	targets["ArmR"]  += breathe
	targets["ArmL"]  -= breathe
	targets["ArmR2"] += breathe * 0.5
	targets["ArmL2"] -= breathe * 0.5


# ---- 行走：正弦摆动 ----
func _compute_walk_pose(targets: Dictionary, delta: float):
	var direction = Input.get_axis(input_prefix + "_left", input_prefix + "_right")
	walk_phase += delta * WALK_FREQ * direction

	var leg_swing = WALK_LEG_AMP * sin(walk_phase)
	var arm_swing = WALK_ARM_AMP * sin(walk_phase)

	# 腿：交替摆动
	targets["LegL"]  += leg_swing      # sin(phase)  → 左腿前/右腿后
	targets["LegR"]  -= leg_swing      # -sin(phase) → 右腿前/左腿后

	# 手臂：与同侧腿反向
	targets["ArmL"]  -= arm_swing      # 左臂与右腿同步
	targets["ArmR"]  += arm_swing      # 右臂与左腿同步

	# 小腿微屈（摆动腿的膝盖自然弯曲）
	var knee_bend = abs(leg_swing) * 0.4
	targets["LegL2"] = knee_bend * sign(leg_swing)
	targets["LegR2"] = knee_bend * sign(-leg_swing)


# ---- 空中：屈膝收腿 ----
func _compute_air_pose(targets: Dictionary):
	targets["LegL"]  = 0.15 + AIR_LEG_BEND
	targets["LegR"]  = -0.15 - AIR_LEG_BEND
	targets["LegL2"] = -0.6
	targets["LegR2"] = 0.6
	targets["ArmL"]  = 2.2 + AIR_ARM_UP
	targets["ArmR"]  = -2.2 - AIR_ARM_UP


# ============================================================
# 物理层：躯干弹簧跟踪幽灵位置
# ============================================================
func _apply_torso_tracking():
	# 位置弹簧-阻尼力
	var offset = ghost_position - global_position
	var force = offset * TORSO_POSITION_KP - linear_velocity * TORSO_POSITION_KD
	apply_central_force(force)

	# 旋转 PD（目标：竖直 rotation=0）
	var rot_error = _normalize_angle(0.0 - rotation)
	var torque = rot_error * TORSO_BALANCE_KP - angular_velocity * TORSO_BALANCE_KD
	apply_torque(torque)


# ============================================================
# 物理层：关节 PD 控制 —— 驱动每个肢体追赶动画层目标
# ============================================================
func _apply_pose_control(targets: Dictionary):
	_control_limb($ArmR,       targets.get("ArmR",  REST_POSE["ArmR"]))
	_control_limb($ArmR/ArmR2, targets.get("ArmR2", REST_POSE["ArmR2"]))
	_control_limb($ArmL,       targets.get("ArmL",  REST_POSE["ArmL"]))
	_control_limb($ArmL/ArmL2, targets.get("ArmL2", REST_POSE["ArmL2"]))
	_control_limb($LegL,       targets.get("LegL",  REST_POSE["LegL"]))
	_control_limb($LegL/LegL2, targets.get("LegL2", REST_POSE["LegL2"]))
	_control_limb($LegR,       targets.get("LegR",  REST_POSE["LegR"]))
	_control_limb($LegR/LegR2, targets.get("LegR2", REST_POSE["LegR2"]))
	_control_limb($Head,       targets.get("Head",  REST_POSE["Head"]))


func _control_limb(limb: RigidBody2D, target_joint_angle: float):
	if not limb:
		return
	var parent = limb.get_parent()
	if not parent is RigidBody2D:
		return

	# 当前关节角 = 子肢体世界旋转 - 父肢体世界旋转
	var current_angle = limb.global_rotation - parent.global_rotation

	# 误差（最短路径）
	var error = _normalize_angle(target_joint_angle - current_angle)

	# PD 扭矩
	var torque = error * JOINT_KP - limb.angular_velocity * JOINT_KD
	torque = clamp(torque, -MAX_JOINT_TORQUE, MAX_JOINT_TORQUE)
	limb.apply_torque(torque)


# ============================================================
# 攻击系统
# ============================================================
func _handle_attack():
	if Input.is_action_just_pressed(input_prefix + "_attack") and cooldown_timer <= 0.0:
		_punch()


func _punch():
	is_attacking = true
	attack_timer = ATTACK_DURATION
	cooldown_timer = ATTACK_COOLDOWN

	var hand = $ArmR/ArmR2
	var punch_dir = _get_aim_direction()
	hand.apply_central_impulse(punch_dir * PUNCH_IMPULSE)


func _get_aim_direction() -> Vector2:
	if use_mouse_aim:
		var mp = get_global_mouse_position()
		return (mp - $ArmR/ArmR2.global_position).normalized()
	else:
		return _find_nearest_enemy_dir()


func _find_nearest_enemy_dir() -> Vector2:
	var nearest_dist := INF
	var fallback := Vector2(facing_dir, 0.3).normalized()
	var result := fallback

	for p in get_tree().get_nodes_in_group("player"):
		if p == self or not is_instance_valid(p):
			continue
		var d = global_position.distance_squared_to(p.global_position)
		if d < nearest_dist:
			nearest_dist = d
			result = (p.global_position - $ArmR/ArmR2.global_position).normalized()

	return result


# ============================================================
# 工具：角度归一化到 [-PI, PI]
# ============================================================
func _normalize_angle(a: float) -> float:
	var r = fmod(a, TAU)
	if r > PI:
		r -= TAU
	elif r < -PI:
		r += TAU
	return r
