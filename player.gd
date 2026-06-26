extends CharacterBody2D

# 死亡信号 —— 世界脚本监听此信号来重置游戏
signal player_died

# ============================================================
# 移动参数
# ============================================================
const SPEED          = 400.0   # 跑步速度
const JUMP_VELOCITY  = -600.0  # 跳跃力度（负数 = 向上）

# ============================================================
# 战斗参数
# ============================================================
const ATTACK_DAMAGE        = 10       # 每拳伤害
const ATTACK_DURATION      = 0.15     # 攻击判定持续秒数
const ATTACK_COOLDOWN      = 0.4      # 攻击冷却秒数
const KNOCKBACK_HORIZONTAL = 600.0    # 击退水平力度
const KNOCKBACK_VERTICAL   = -350.0   # 击退垂直力度（负数 = 向上弹飞）
const HITSTUN_DURATION     = 0.4      # 受击硬直秒数
const MAX_HEALTH           = 100      # 最大血量
const ARM_LENGTH           = 28.0     # 手臂长度（像素，与 stick_figure.gd 同步）

# ============================================================
# 导出变量 —— 在编辑器中为每个角色单独设置
# ============================================================
@export var input_left: String = "p1_left"
@export var input_right: String = "p1_right"
@export var input_jump: String = "p1_jump"
@export var input_attack: String = "p1_attack"
@export var use_mouse_aim: bool = true   # P1 鼠标瞄准，P2 自动瞄准
@export var player_id: int = 1
@export var death_y: float = 500.0       # Y 坐标超过此值判定为摔死

# ============================================================
# 节点引用
# ============================================================
@onready var stick_figure: Node2D           = $StickFigure
@onready var arm_pivot: Marker2D           = $ArmPivot
@onready var hitbox: Area2D                = $ArmPivot/Hitbox
@onready var hitbox_shape: CollisionShape2D = $ArmPivot/Hitbox/CollisionShape2D
@onready var health_bar: ProgressBar       = $HealthBar

# ============================================================
# 玩家状态
# ============================================================
var gravity = ProjectSettings.get_setting("physics/2d/default_gravity") * 1.5

var health: int = MAX_HEALTH
var attack_timer: float = 0.0
var cooldown_timer: float = 0.0
var hitstun_timer: float = 0.0
var respawn_timer: float = 0.0
var is_attacking: bool = false
var is_dead: bool = false
var has_fallen_off: bool = false  # 防止重复触发死亡信号
var facing_dir: float = 1.0   # 1=右, -1=左
var spawn_point: Vector2

# 玩家配色表
const COLORS = {
	1: Color(1.0, 0.25, 0.25, 1.0),  # 红色系 —— Player 1
	2: Color(0.25, 0.45, 1.0, 1.0),  # 蓝色系 —— Player 2
}

# ============================================================
# 初始化
# ============================================================
func _ready():
	# 火柴人配色 & 攻击手引用
	stick_figure.player_color = COLORS.get(player_id, Color.WHITE)
	stick_figure.arm_pivot = arm_pivot

	# 攻击判定框放在手臂末端（长度须与 stick_figure.ARM_LENGTH 一致）
	hitbox.position = Vector2(ARM_LENGTH, 0)

	# 信号连接
	hitbox.body_entered.connect(_on_hitbox_hit)
	hitbox.monitoring = false
	hitbox.monitorable = false

	# 加入玩家组
	add_to_group("player")

	# 血量条初始化
	health_bar.max_value = MAX_HEALTH
	health_bar.value = health
	health_bar.size = Vector2(60, 8)

	# 记录出生点
	spawn_point = global_position


# ============================================================
# 每帧物理更新
# ============================================================
func _physics_process(delta):
	# -------- 坠落死亡检测（每帧最先判断）--------
	if not has_fallen_off and global_position.y > death_y:
		has_fallen_off = true
		player_died.emit()
		set_physics_process(false)
		return

	_update_timers(delta)
	_update_arm_aim()

	# -------- 死亡 / 重生冷却：无操作，等计时器跑完 --------
	if is_dead:
		move_and_slide()
		return

	# -------- 受击硬直：失去操作权 --------
	if hitstun_timer > 0.0:
		if not is_on_floor():
			velocity.y += gravity * delta
		move_and_slide()
		return

	# -------- 重力 --------
	if not is_on_floor():
		velocity.y += gravity * delta

	# -------- 跳跃 --------
	if Input.is_action_just_pressed(input_jump) and is_on_floor():
		velocity.y = JUMP_VELOCITY

	# -------- 左右移动 --------
	var direction = Input.get_axis(input_left, input_right)
	if direction:
		velocity.x = direction * SPEED
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)

	# 通知火柴人是否在移动（驱动手脚摆动动画）
	stick_figure.is_moving = direction != 0.0

	# -------- 攻击 --------
	if Input.is_action_just_pressed(input_attack) and cooldown_timer <= 0.0:
		_start_attack()

	# -------- 物理结算 --------
	move_and_slide()


# ============================================================
# 计时器更新
# ============================================================
func _update_timers(delta: float):
	# 重生冷却
	if is_dead:
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			is_dead = false
			modulate.a = 1.0
		return

	if cooldown_timer > 0.0:
		cooldown_timer -= delta

	if is_attacking:
		attack_timer -= delta
		if attack_timer <= 0.0:
			_end_attack()

	if hitstun_timer > 0.0:
		hitstun_timer -= delta


# ============================================================
# 手臂瞄准
# ============================================================
func _update_arm_aim():
	var target := Vector2.ZERO

	if use_mouse_aim:
		target = get_global_mouse_position()
	else:
		target = _find_nearest_enemy()

	arm_pivot.look_at(target)

	# 根据手臂指向更新面朝方向
	var angle = arm_pivot.rotation
	facing_dir = 1.0 if abs(angle) < PI / 2.0 else -1.0


func _find_nearest_enemy() -> Vector2:
	var nearest_dist := INF
	var fallback := global_position + Vector2(facing_dir * 200.0, 0.0)
	var nearest_pos := fallback

	for p in get_tree().get_nodes_in_group("player"):
		if p == self or not is_instance_valid(p):
			continue
		var d = global_position.distance_squared_to(p.global_position)
		if d < nearest_dist:
			nearest_dist = d
			nearest_pos = p.global_position

	return nearest_pos


# ============================================================
# 攻击系统
# ============================================================
func _start_attack():
	is_attacking = true
	attack_timer = ATTACK_DURATION
	cooldown_timer = ATTACK_COOLDOWN

	# 开启打击判定
	hitbox.monitoring = true

	# 火柴人：手臂变白变粗
	stick_figure.is_attacking = true


func _end_attack():
	is_attacking = false
	hitbox.monitoring = false
	stick_figure.is_attacking = false


func _on_hitbox_hit(body: Node2D):
	# 不打自己
	if body == self:
		return
	# 只打有 take_damage 方法的对象（其他玩家）
	if not body.has_method("take_damage"):
		return

	# 计算击退方向：从攻击者指向被击中者
	var dir := (body.global_position - global_position).normalized()
	body.take_damage(ATTACK_DAMAGE, dir)


# ============================================================
# 受击 / 击退
# ============================================================
func take_damage(amount: int, knockback_dir: Vector2):
	# 已处于硬直中则不叠加
	if hitstun_timer > 0.0:
		return

	health -= amount
	health = max(health, 0)
	health_bar.value = health

	# 击退力度
	velocity.x = knockback_dir.x * KNOCKBACK_HORIZONTAL
	velocity.y = KNOCKBACK_VERTICAL

	# 进入硬直
	hitstun_timer = HITSTUN_DURATION

	# 强制结束自身攻击
	if is_attacking:
		_end_attack()

	# 火柴人全身闪白
	stick_figure.flash_t = 0.15

	# 死亡判定
	if health <= 0:
		_respawn()


# ============================================================
# 死亡 / 重生
# ============================================================
func _respawn():
	health = MAX_HEALTH
	health_bar.value = health
	hitstun_timer = 0.0
	velocity = Vector2.ZERO

	# 回到出生点
	global_position = spawn_point

	# 恢复火柴人外观
	stick_figure.is_attacking = false
	stick_figure.flash_t = 0.0

	# 短暂闪烁表示重生（用计时器而非 await，避免卡物理帧）
	modulate.a = 0.4
	respawn_timer = 1.2
	is_dead = true
