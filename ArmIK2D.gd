extends Node2D
class_name ArmIK2D
## 2 骨骼逆向运动学控制器 —— 让火柴人的手平滑追踪鼠标。[br]
## 使用余弦定理计算上臂和前臂的目标角度，并写入两个 [ActiveJoint2D]。[br][br]
## 典型场景树结构：
##   Torso (RigidBody2D)
##   ├── ShoulderMarker (Marker2D, 标记肩膀世界位置)
##   ├── RightUpperArm (RigidBody2D + ActiveJoint2D)
##   │   └── RightForearm (RigidBody2D + ActiveJoint2D)
##   └── ArmIK2D (本脚本, 追踪鼠标)


# ============================================================
# 引用配置
# ============================================================

## 上臂的 ActiveJoint2D 引用
@export var upper_arm: ActiveJoint2D

## 前臂的 ActiveJoint2D 引用
@export var forearm: ActiveJoint2D

## 肩膀节点的世界位置标记（Marker2D 或 PinJoint2D 均可，取其 global_position）
@export var shoulder_node: Node2D

## 躯干节点引用（CharacterBody2D 或 RigidBody2D 均可，用于计算上臂相对旋转角）
@export var torso: Node2D

# ============================================================
# 骨骼参数
# ============================================================

## 上臂长度（像素）
@export var upper_length: float = 28.0

## 前臂长度（像素）
@export var forearm_length: float = 24.0

## 肘部弯曲方向 —— 1 表示肘部在 shoulder→target 线下方（屏幕 Y+ 方向），-1 反方向
@export var bend_sign: int = 1


# ============================================================
# 每帧 IK 求解 + 写入目标角度
# ============================================================

func _physics_process(_delta: float) -> void:
	if not (upper_arm and forearm and shoulder_node):
		return

	# --- 1. 获取世界空间输入 ---
	var shoulder_world: Vector2 = shoulder_node.global_position
	var target_raw: Vector2 = get_global_mouse_position()

	# --- 2. 限制目标距离到手臂可触及范围 ---
	var to_target: Vector2 = target_raw - shoulder_world
	var dist: float = to_target.length()
	var min_r: float = absf(upper_length - forearm_length) + 1.0
	var max_r: float = upper_length + forearm_length - 1.0
	dist = clampf(dist, min_r, max_r)

	# 重新构造受约束的目标点
	var constrained_target: Vector2 = shoulder_world + to_target.normalized() * dist

	# --- 3. 余弦定理计算上臂角度 ---
	#       在 shoulder(S) - elbow(E) - target(T) 三角形中：
	#          L1 = SE,  L2 = ET,  d = ST
	#        cos(α) = (L1² + d² - L2²) / (2·L1·d)
	#        α 是 shoulder→elbow 与 shoulder→target 之间的夹角
	var base_angle: float = to_target.angle()  # shoulder → target 的方向角
	var cos_alpha: float = (upper_length * upper_length + dist * dist -
			forearm_length * forearm_length) / (2.0 * upper_length * dist)
	cos_alpha = clampf(cos_alpha, -1.0, 1.0)
	var alpha: float = acos(cos_alpha)

	# 上臂世界角度 = base_angle ∓ alpha（bend_sign 控制肘弯方向）
	var upper_world: float = base_angle - float(bend_sign) * alpha

	# --- 4. 从肘位置推算前臂世界角度 ---
	var elbow_world: Vector2 = shoulder_world + \
			Vector2(cos(upper_world), sin(upper_world)) * upper_length
	var forearm_world: float = (constrained_target - elbow_world).angle()

	# --- 5. 转换为局部坐标并写入 PID 关节 ---
	var torso_rot: float = torso.rotation if torso else 0.0
	upper_arm.target_angle = upper_world - torso_rot
	forearm.target_angle = forearm_world - upper_world
