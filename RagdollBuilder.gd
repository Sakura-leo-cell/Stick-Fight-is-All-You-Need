extends Node2D
class_name RagdollBuilder
## 程序化混合火柴人生成器。[br]
## 1 CharacterBody2D 躯干 + 1 RigidBody2D 头 + 8 RigidBody2D 四肢[br]
## PinJoint2D 连接，四肢挂载 ActiveJoint2D PID，躯干挂载 TorsoController。

signal player_died


# ============================================================
# 角色配置
# ============================================================

@export var player_id: int = 1
@export var player_color: Color = Color(1.0, 0.25, 0.25, 1.0)
@export var input_left: String   = "p1_left"
@export var input_right: String  = "p1_right"
@export var input_jump: String   = "p1_jump"
@export var use_mouse_ik: bool   = true
@export var death_y: float = 500.0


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

const NECK_Y       : float = -TORSO_H * 0.5
const HIP_Y        : float =  TORSO_H * 0.5
const SHOULDER_X   : float =  TORSO_W * 0.5 + 2.0
const SHOULDER_Y   : float = -TORSO_H * 0.5 + 4.0
const HIP_X        : float =  TORSO_W * 0.4


# ============================================================
# 运行时引用
# ============================================================

var head_b       : RigidBody2D
var torso_b      : TorsoController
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
# 创建刚体
# ============================================================

func _create_all_bodies() -> void:
	torso_b = _create_torso()

	var head_pos := global_position + Vector2(0, NECK_Y - HEAD_R)
	head_b = _body("Head", head_pos,
			CircleShape2D.new(), Vector2(HEAD_R + 1, 0), 0.5)

	upper_arm_r = _limb("UpperArm_R",
			global_position + Vector2(SHOULDER_X, SHOULDER_Y))
	forearm_r   = _limb("Forearm_R",
			global_position + Vector2(SHOULDER_X + UPPER_ARM, SHOULDER_Y))
	upper_arm_l = _limb("UpperArm_L",
			global_position + Vector2(-SHOULDER_X, SHOULDER_Y))
	forearm_l   = _limb("Forearm_L",
			global_position + Vector2(-SHOULDER_X - UPPER_ARM, SHOULDER_Y))
	upper_leg_r = _limb("UpperLeg_R",
			global_position + Vector2(HIP_X, HIP_Y))
	lower_leg_r = _limb("LowerLeg_R",
			global_position + Vector2(HIP_X, HIP_Y + UPPER_LEG))
	upper_leg_l = _limb("UpperLeg_L",
			global_position + Vector2(-HIP_X, HIP_Y))
	lower_leg_l = _limb("LowerLeg_L",
			global_position + Vector2(-HIP_X, HIP_Y + UPPER_LEG))


func _create_torso() -> TorsoController:
	var torso := TorsoController.new()
	torso.name = "Torso"
	add_child(torso)
	torso.global_position = global_position

	var col := CollisionShape2D.new()
	col.name = "Collision"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(TORSO_W, TORSO_H)
	col.shape = rect
	torso.add_child(col)
	return torso


func _body(p_name: String, pos: Vector2, shape: Shape2D,
		size_hint: Vector2, mass: float) -> RigidBody2D:
	var b := RigidBody2D.new()
	b.name = p_name
	add_child(b)
	b.global_position = pos
	b.mass = mass
	b.gravity_scale = 0.0
	b.collision_mask = 0
	b.add_to_group("ragdoll_" + str(player_id))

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
	add_child(b)
	b.global_position = pos
	b.mass = 0.3
	b.gravity_scale = 0.0
	b.collision_mask = 0
	b.angular_damp = 8.0
	b.linear_damp = 4.0
	b.add_to_group("ragdoll_" + str(player_id))

	var col := CollisionShape2D.new()
	col.name = "Collision"
	var cap := CapsuleShape2D.new()
	cap.radius = LIMB_THICK * 0.6
	cap.height = LIMB_THICK * 2.0
	col.shape = cap
	b.add_child(col)
	return b


# ============================================================
# PinJoint2D
# ============================================================

func _create_all_joints() -> void:
	_pin("Neck", torso_b, head_b,
			torso_b.global_position + Vector2(0, NECK_Y))
	_pin("Shoulder_R", torso_b, upper_arm_r,
			torso_b.global_position + Vector2(SHOULDER_X, SHOULDER_Y))
	_pin("Elbow_R", upper_arm_r, forearm_r,
			upper_arm_r.global_position + Vector2(UPPER_ARM, 0))
	_pin("Shoulder_L", torso_b, upper_arm_l,
			torso_b.global_position + Vector2(-SHOULDER_X, SHOULDER_Y))
	_pin("Elbow_L", upper_arm_l, forearm_l,
			upper_arm_l.global_position + Vector2(-UPPER_ARM, 0))
	_pin("Hip_R", torso_b, upper_leg_r,
			torso_b.global_position + Vector2(HIP_X, HIP_Y))
	_pin("Knee_R", upper_leg_r, lower_leg_r,
			upper_leg_r.global_position + Vector2(0, UPPER_LEG))
	_pin("Hip_L", torso_b, upper_leg_l,
			torso_b.global_position + Vector2(-HIP_X, HIP_Y))
	_pin("Knee_L", upper_leg_l, lower_leg_l,
			upper_leg_l.global_position + Vector2(0, UPPER_LEG))


func _pin(p_name: String, a: PhysicsBody2D, b: PhysicsBody2D, world_pos: Vector2) -> void:
	var pj := PinJoint2D.new()
	pj.name = p_name
	add_child(pj)
	pj.global_position = world_pos
	pj.node_a = a.get_path()
	pj.node_b = b.get_path()
	pj.softness = 0.15
	pj.bias = 0.5


# ============================================================
# 挂载控制脚本
# ============================================================

func _attach_scripts() -> void:
	# ---- 四肢: ActiveJoint2D ----
	var aj := _load_script("res://ActiveJoint2D.gd")
	for limb in [upper_arm_r, forearm_r, upper_arm_l, forearm_l,
			upper_leg_r, lower_leg_r, upper_leg_l, lower_leg_l]:
		limb.set_script(aj)

	# ---- Torso: TorsoController ----
	var tc := torso_b
	tc.input_left  = input_left
	tc.input_right = input_right
	tc.input_jump  = input_jump
	tc.left_hip    = upper_leg_l as ActiveJoint2D
	tc.left_knee   = lower_leg_l as ActiveJoint2D
	tc.right_hip   = upper_leg_r as ActiveJoint2D
	tc.right_knee  = lower_leg_r as ActiveJoint2D

	# ---- ArmIK2D: disabled for now, focus on legs ----


# ============================================================
# 视觉绘制
# ============================================================
var _shoulder_r_marker: Marker2D
var _shoulder_l_marker: Marker2D
var _dark: Color = Color(0.12, 0.12, 0.12, 1.0)

var _fallen: bool = false

func _process(_delta: float) -> void:
	if not _fallen and torso_b and torso_b.global_position.y > death_y:
		_fallen = true
		player_died.emit()
		return

	if _shoulder_r_marker and torso_b:
		_shoulder_r_marker.global_position = torso_b.global_position + \
				Vector2(SHOULDER_X, SHOULDER_Y).rotated(torso_b.rotation)
	if _shoulder_l_marker and torso_b:
		_shoulder_l_marker.global_position = torso_b.global_position + \
				Vector2(-SHOULDER_X, SHOULDER_Y).rotated(torso_b.rotation)
	queue_redraw()


func _draw() -> void:
	if not torso_b:
		return

	var line_col := _dark
	var line_w   := 2.5

	var t_pos : Vector2 = torso_b.position
	var t_rot : float   = torso_b.rotation
	var neck  : Vector2 = t_pos + Vector2(0, NECK_Y).rotated(t_rot)
	var hip   : Vector2 = t_pos + Vector2(0, HIP_Y).rotated(t_rot)

	draw_line(neck, hip, line_col, line_w)

	var head_c := neck + Vector2(0, -HEAD_R).rotated(t_rot)
	draw_circle(head_c, HEAD_R + 1.0, line_col)
	draw_circle(head_c, HEAD_R, player_color)

	_draw_limb(upper_arm_r, forearm_r, line_col, line_w)
	_draw_limb(upper_arm_l, forearm_l, line_col, line_w)
	_draw_limb(upper_leg_r, lower_leg_r, line_col, line_w)
	_draw_limb(upper_leg_l, lower_leg_l, line_col, line_w)


func _draw_limb(upper: RigidBody2D, lower: RigidBody2D,
		col: Color, width: float) -> void:
	if not upper or not lower:
		return
	var a := upper.position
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


func _load_script(p: String) -> Script:
	return load(p) as Script
