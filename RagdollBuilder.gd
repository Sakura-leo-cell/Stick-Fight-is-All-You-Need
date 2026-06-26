extends Node2D
class_name RagdollBuilder
## 程序化物理火柴人生成器。[br]
## 在 _ready() 时自动创建完整的 RigidBody2D ragdoll：[br]
##   1 个头 + 1 个躯干 + 4 段手臂 + 4 段腿 = 10 个刚体[br]
##   全部由 PinJoint2D 连接，四肢挂载 ActiveJoint2D PID 控制器。[br][br]
## 使用方法：在 world 下新建 RagdollBuilder 节点，配置颜色和输入映射，按 F5 即可。

# 死亡信号 —— 与 world.gd 的监听兼容
signal player_died


# ============================================================
# 角色配置（在编辑器中设置）
# ============================================================

@export var player_id: int = 1
@export var player_color: Color = Color(1.0, 0.25, 0.25, 1.0)
@export var input_left: String   = "p1_left"
@export var input_right: String  = "p1_right"
@export var input_jump: String   = "p1_jump"
@export var use_mouse_ik: bool   = true   ## true = 鼠标瞄准, false = 自动瞄敌
@export var death_y: float = 500.0        ## Y 坐标超过此值判定为摔死


# ============================================================
# 身体比例常量
# ============================================================

const HEAD_R       : float = 8.0
const TORSO_H      : float = 24.0
const TORSO_W      : float = 10.0
const UPPER_ARM    : float = 20.0
const FOREARM      : float = 18.0
const UPPER_LEG    : float = 18.0
const LOWER_LEG    : float = 16.0
const LIMB_THICK   : float = 4.0

# 相对位置（从 torso 原点出发）
const NECK_Y       : float = -TORSO_H * 0.5
const HIP_Y        : float =  TORSO_H * 0.5
const SHOULDER_X   : float =  TORSO_W * 0.5 + 2.0
const SHOULDER_Y   : float = -TORSO_H * 0.5 + 4.0
const HIP_X        : float =  TORSO_W * 0.4


# ============================================================
# 运行时引用（暴露给 _draw() 和外部分析工具）
# ============================================================

var head_b       : RigidBody2D
var torso_b      : RigidBody2D
var upper_arm_r  : RigidBody2D
var forearm_r    : RigidBody2D
var upper_arm_l  : RigidBody2D
var forearm_l    : RigidBody2D
var upper_leg_r  : RigidBody2D
var lower_leg_r  : RigidBody2D
var upper_leg_l  : RigidBody2D
var lower_leg_l  : RigidBody2D


# ============================================================
func _ready() -> void:
	_create_all_bodies()
	_create_all_joints()
	_attach_scripts()
	add_to_group("player")


# ============================================================
# ❶ 创建所有刚体
# ============================================================

func _create_all_bodies() -> void:
	# 躯干
	torso_b = _body("Torso", global_position,
			RectangleShape2D.new(), Vector2(TORSO_W, TORSO_H), 2.0)

	# 头
	var head_pos := global_position + Vector2(0, NECK_Y - HEAD_R)
	head_b = _body("Head", head_pos,
			CircleShape2D.new(), Vector2(HEAD_R + 1, 0), 0.5)

	# 右臂
	upper_arm_r = _limb("UpperArm_R",
			global_position + Vector2(SHOULDER_X, SHOULDER_Y))
	forearm_r   = _limb("Forearm_R",
			global_position + Vector2(SHOULDER_X + UPPER_ARM, SHOULDER_Y))

	# 左臂
	upper_arm_l = _limb("UpperArm_L",
			global_position + Vector2(-SHOULDER_X, SHOULDER_Y))
	forearm_l   = _limb("Forearm_L",
			global_position + Vector2(-SHOULDER_X - UPPER_ARM, SHOULDER_Y))

	# 右腿
	upper_leg_r = _limb("UpperLeg_R",
			global_position + Vector2(HIP_X, HIP_Y))
	lower_leg_r = _limb("LowerLeg_R",
			global_position + Vector2(HIP_X, HIP_Y + UPPER_LEG))

	# 左腿
	upper_leg_l = _limb("UpperLeg_L",
			global_position + Vector2(-HIP_X, HIP_Y))
	lower_leg_l = _limb("LowerLeg_L",
			global_position + Vector2(-HIP_X, HIP_Y + UPPER_LEG))


func _body(p_name: String, pos: Vector2, shape: Shape2D,
		size_hint: Vector2, mass: float) -> RigidBody2D:
	var b := RigidBody2D.new()
	b.name = p_name
	b.global_position = pos
	b.mass = mass
	b.gravity_scale = 2.0
	b.contact_monitor = true
	b.max_contacts_reported = 2
	b.add_to_group("ragdoll_" + str(player_id))
	add_child(b)

	var col := CollisionShape2D.new()
	col.name = "Collision"
	if shape is RectangleShape2D:
		shape.size = size_hint
	elif shape is CircleShape2D:
		shape.radius = size_hint.x
	col.shape = shape
	b.add_child(col)
	return b


func _limb(p_name: String, pos: Vector2) -> RigidBody2D:
	var b := RigidBody2D.new()
	b.name = p_name
	b.global_position = pos
	b.mass = 0.4
	b.gravity_scale = 2.0
	b.add_to_group("ragdoll_" + str(player_id))
	add_child(b)

	var col := CollisionShape2D.new()
	col.name = "Collision"
	var cap := CapsuleShape2D.new()
	cap.radius = LIMB_THICK * 0.6
	cap.height = LIMB_THICK * 2.0
	col.shape = cap
	b.add_child(col)
	return b


# ============================================================
# ❷ 创建所有 PinJoint2D
# ============================================================

func _create_all_joints() -> void:
	# 脖子
	_pin("Neck", torso_b, head_b,
			torso_b.global_position + Vector2(0, NECK_Y))

	# 右肩 / 右肘
	_pin("Shoulder_R", torso_b, upper_arm_r,
			torso_b.global_position + Vector2(SHOULDER_X, SHOULDER_Y))
	_pin("Elbow_R", upper_arm_r, forearm_r,
			upper_arm_r.global_position + Vector2(UPPER_ARM, 0))

	# 左肩 / 左肘
	_pin("Shoulder_L", torso_b, upper_arm_l,
			torso_b.global_position + Vector2(-SHOULDER_X, SHOULDER_Y))
	_pin("Elbow_L", upper_arm_l, forearm_l,
			upper_arm_l.global_position + Vector2(-UPPER_ARM, 0))

	# 右髋 / 右膝
	_pin("Hip_R", torso_b, upper_leg_r,
			torso_b.global_position + Vector2(HIP_X, HIP_Y))
	_pin("Knee_R", upper_leg_r, lower_leg_r,
			upper_leg_r.global_position + Vector2(0, UPPER_LEG))

	# 左髋 / 左膝
	_pin("Hip_L", torso_b, upper_leg_l,
			torso_b.global_position + Vector2(-HIP_X, HIP_Y))
	_pin("Knee_L", upper_leg_l, lower_leg_l,
			upper_leg_l.global_position + Vector2(0, UPPER_LEG))


func _pin(p_name: String, a: RigidBody2D, b: RigidBody2D, world_pos: Vector2) -> void:
	var pj := PinJoint2D.new()
	pj.name = p_name
	pj.global_position = world_pos
	pj.node_a = a.get_path()
	pj.node_b = b.get_path()
	pj.softness = 0.0
	pj.bias = 0.7
	add_child(pj)


# ============================================================
# ❸ 挂载控制脚本
# ============================================================

func _attach_scripts() -> void:
	# ---- Torso: locomotion ----
	var loc := _load_script("res://RagdollLocomotion.gd")
	torso_b.set_script(loc)
	torso_b.set("input_left",  input_left)
	torso_b.set("input_right", input_right)
	torso_b.set("input_jump",  input_jump)
	torso_b.set("left_hip",    upper_leg_l.get_path())
	torso_b.set("left_knee",   lower_leg_l.get_path())
	torso_b.set("right_hip",   upper_leg_r.get_path())
	torso_b.set("right_knee",  lower_leg_r.get_path())

	# ---- 四肢: ActiveJoint2D ----
	var aj := _load_script("res://ActiveJoint2D.gd")
	for limb in [upper_arm_r, forearm_r, upper_arm_l, forearm_l,
			upper_leg_r, lower_leg_r, upper_leg_l, lower_leg_l]:
		limb.set_script(aj)

	# ---- 右臂: ArmIK2D 瞄准 ----
	var ik_r := ArmIK2D.new()
	ik_r.name = "ArmIK_R"
	add_child(ik_r)
	ik_r.upper_arm = upper_arm_r
	ik_r.forearm   = forearm_r
	ik_r.torso     = torso_b
	# 临时用 torso 位置推算肩膀标记
	var shoulder_r_marker := Marker2D.new()
	shoulder_r_marker.name = "ShoulderMarker_R"
	add_child(shoulder_r_marker)
	ik_r.shoulder_node = shoulder_r_marker
	# 每帧更新 marker 位置
	_shoulder_r_marker = shoulder_r_marker

	ik_r.upper_length   = UPPER_ARM
	ik_r.forearm_length = FOREARM
	ik_r.bend_sign      = 1
	if not use_mouse_ik:
		# 由外部 locomotion 逻辑替代（arm IK 仍然追鼠标，但目标可改）
		pass

	# ---- 左臂: 镜像 IK 或自然下垂 ----
	var ik_l := ArmIK2D.new()
	ik_l.name = "ArmIK_L"
	add_child(ik_l)
	ik_l.upper_arm = upper_arm_l
	ik_l.forearm   = forearm_l
	ik_l.torso     = torso_b
	var shoulder_l_marker := Marker2D.new()
	shoulder_l_marker.name = "ShoulderMarker_L"
	add_child(shoulder_l_marker)
	ik_l.shoulder_node = shoulder_l_marker
	_shoulder_l_marker = shoulder_l_marker
	ik_l.upper_length   = UPPER_ARM
	ik_l.forearm_length = FOREARM
	ik_l.bend_sign      = -1  # 左臂肘部向上弯（镜像）


# ============================================================
# ❹ 视觉绘制 —— 火柴人线条
# ============================================================
var _shoulder_r_marker: Marker2D
var _shoulder_l_marker: Marker2D
var _dark: Color = Color(0.12, 0.12, 0.12, 1.0)
var _flash_t: float = 0.0

var _fallen: bool = false

func _process(_delta: float) -> void:
	# 坠落死亡检测
	if not _fallen and torso_b and torso_b.global_position.y > death_y:
		_fallen = true
		player_died.emit()
		return

	# 更新肩膀 marker 位置
	if _shoulder_r_marker:
		_shoulder_r_marker.global_position = torso_b.global_position + \
				Vector2(SHOULDER_X, SHOULDER_Y).rotated(torso_b.rotation)
	if _shoulder_l_marker:
		_shoulder_l_marker.global_position = torso_b.global_position + \
				Vector2(-SHOULDER_X, SHOULDER_Y).rotated(torso_b.rotation)
	queue_redraw()


func _draw() -> void:
	if not torso_b:
		return

	var line_col := _dark
	var line_w   := 2.5

	# 各部位世界坐标
	var t_pos : Vector2 = torso_b.global_position
	var t_rot : float   = torso_b.rotation
	var neck  : Vector2 = t_pos + Vector2(0, NECK_Y).rotated(t_rot)
	var hip   : Vector2 = t_pos + Vector2(0, HIP_Y).rotated(t_rot)

	# --- 躯干 ---
	draw_line(neck, hip, line_col, line_w)

	# --- 头 ---
	var head_c := neck + Vector2(0, -HEAD_R).rotated(t_rot)
	draw_circle(head_c, HEAD_R + 1.0, line_col)
	draw_circle(head_c, HEAD_R, player_color)

	# --- 手臂（从肩膀到肘到手）---
	_draw_limb(upper_arm_r, forearm_r, line_col, line_w)
	_draw_limb(upper_arm_l, forearm_l, line_col, line_w)

	# --- 腿（从髋到膝到脚）---
	_draw_limb(upper_leg_r, lower_leg_r, line_col, line_w)
	_draw_limb(upper_leg_l, lower_leg_l, line_col, line_w)


func _draw_limb(upper: RigidBody2D, lower: RigidBody2D,
		col: Color, width: float) -> void:
	if not upper or not lower:
		return
	# 上段起点 = 其 global_position（即关节位置）
	var a := upper.global_position
	# 肘/膝位置 ≈ 上段刚体旋转方向的末端
	var mid := a + Vector2(1, 0).rotated(upper.rotation) * _limb_length(upper)
	var end := mid + Vector2(1, 0).rotated(lower.rotation) * _limb_length(lower)
	draw_line(a, mid, col, width)
	draw_line(mid, end, col, width)


func _limb_length(body: RigidBody2D) -> float:
	var n := body.name
	if "UpperArm" in n:  return UPPER_ARM
	if "Forearm"   in n: return FOREARM
	if "UpperLeg"  in n: return UPPER_LEG
	if "LowerLeg"  in n: return LOWER_LEG
	return 16.0


# ============================================================
# 工具
# ============================================================

func _load_script(p: String) -> Script:
	return load(p) as Script
