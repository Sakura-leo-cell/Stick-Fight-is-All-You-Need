extends Node2D
class_name JellyBody
## 果冻角色控制器 —— 状态机 + 蓄力弹射 + 伤害系统
## 替代原 player.gd，与 camera.gd / world.gd 兼容

# ============================================================
# 信号
# ============================================================
signal player_died

# ============================================================
# 导出变量（场景中配置）
# ============================================================
@export var input_left: String = "p1_left"
@export var input_right: String = "p1_right"
@export var input_jump: String = "p1_jump"
@export var input_attack: String = "p1_attack"
@export var use_mouse_aim: bool = true
@export var player_id: int = 1
@export var death_y: float = 500.0

# ============================================================
# 状态枚举
# ============================================================
enum State {
	IDLE,        # 地面可行动
	CHARGING,    # 蓄力中
	LAUNCHING,   # 发射瞬间（一帧）
	FLYING,      # 空中（弹射后或跳跃）
	HITSTUN,     # 受击硬直
	DEAD,        # 死亡/重生中
}

var state: State = State.IDLE

# ============================================================
# 内部状态变量
# ============================================================

# 蓄力
var charge_power: float = 0.0
var is_charge_key_held: bool = false

# 生命值
var health: int = JellyConstants.MAX_HEALTH

# 计时器
var hitstun_timer: float = 0.0
var respawn_timer: float = 0.0
var invuln_timer: float = 0.0
var land_settle_timer: float = 0.0

# 着陆/接地
var was_airborne: bool = false
var air_time: float = 0.0

# 重生位置（用初始位置）
var spawn_position: Vector2

# 敌人引用（P2 自动瞄准用）
var _nearest_enemy: JellyBody = null

# 果冻-果冻碰撞冷却（防止单次碰撞多次判定）
var _collision_cooldown: Dictionary = {}  # JellyBody -> float

# ============================================================
# 子节点引用
# ============================================================
@onready var physics_engine: JellyPhysics = $JellyPhysics
@onready var renderer: JellyRenderer = $JellyRenderer


# ============================================================
# 初始化
# ============================================================

func _ready() -> void:
	add_to_group("player")
	spawn_position = global_position

	# 初始化物理引擎
	if physics_engine:
		physics_engine.setup(JellyConstants.BASE_COLS, JellyConstants.BASE_ROWS)

	# 初始化渲染器
	if renderer:
		renderer.player_id = player_id

	# 查找地面引用（方便物理引擎做碰撞检测）
	_assign_ground_reference()


func _assign_ground_reference() -> void:
	var ground := get_tree().get_first_node_in_group("ground")
	if ground == null:
		# 尝试从根节点查找
		var root := get_tree().current_scene
		if root:
			ground = root.get_node_or_null("ground")
	if ground is StaticBody2D and physics_engine:
		physics_engine.ground_node = ground as StaticBody2D


# ============================================================
# 每帧物理处理
# ============================================================

func _physics_process(delta: float) -> void:
	# 死亡坠落检测
	if global_position.y > death_y and state != State.DEAD:
		_die()
		return

	_update_timers(delta)

	# 由 jelly_body 驱动的输入处理（在物理步进之前累积力）
	match state:
		State.IDLE:
			_process_idle_input(delta)
		State.CHARGING:
			_process_charging_input(delta)
		State.FLYING:
			_process_flying_input(delta)

	# 运行物理引擎（Verlet + 约束求解 + 碰撞 + recenter）
	if physics_engine:
		physics_engine.step(delta)

	# 状态转换检查（在物理更新之后）
	match state:
		State.LAUNCHING:
			_process_launching()
		State.HITSTUN:
			_check_hitstun_end()
		State.DEAD:
			_check_respawn()

	# 果冻-果冻碰撞检测
	_check_jelly_collisions()

	# 着陆检测
	if state in [State.FLYING, State.LAUNCHING]:
		if _detect_landing():
			_on_landed()


func _update_timers(delta: float) -> void:
	if hitstun_timer > 0:
		hitstun_timer = max(hitstun_timer - delta, 0.0)
	if respawn_timer > 0:
		respawn_timer = max(respawn_timer - delta, 0.0)
	if invuln_timer > 0:
		invuln_timer = max(invuln_timer - delta, 0.0)
	if land_settle_timer > 0:
		land_settle_timer = max(land_settle_timer - delta, 0.0)

	# 碰撞冷却衰减
	var to_remove: Array = []
	for enemy in _collision_cooldown:
		_collision_cooldown[enemy] -= delta
		if _collision_cooldown[enemy] <= 0:
			to_remove.append(enemy)
	for e in to_remove:
		_collision_cooldown.erase(e)


# ============================================================
# IDLE —— 地面可行动
# ============================================================

func _process_idle_input(delta: float) -> void:
	# 行走 —— 对粒子施加水平速度。center_of_mass_velocity 单位是 px/帧
	var direction := Input.get_axis(input_left, input_right)
	if direction != 0 and physics_engine:
		# 目标速度（px/帧）: 400 px/s ÷ 60 ≈ 6.67 px/帧
		var target_vx := direction * JellyConstants.MAX_WALK_SPEED / 60.0
		var current_vx := physics_engine.center_of_mass_velocity.x
		if abs(current_vx) < abs(target_vx) or sign(current_vx) != sign(direction):
			# 每帧施加小冲量，逐渐加速到目标速度
			var walk_impulse := Vector2(direction * 2.0, 0)
			physics_engine.apply_impulse_all(walk_impulse)

	# 跳跃
	if Input.is_action_just_pressed(input_jump):
		_jump()

	# 开始蓄力
	if Input.is_action_just_pressed(input_attack):
		_start_charging()


# ============================================================
# CHARGING —— 蓄力弹射
# ============================================================

func _start_charging() -> void:
	state = State.CHARGING
	charge_power = 0.0
	is_charge_key_held = true


func _process_charging_input(delta: float) -> void:
	if not Input.is_action_pressed(input_attack):
		# 松开发射
		_launch()
		return

	# 累积蓄力
	charge_power = minf(charge_power + delta / JellyConstants.CHARGE_TIME, 1.0)

	# 蓄力收缩效果 —— 每帧直接向质心收缩粒子位置
	if physics_engine:
		var squish := charge_power * JellyConstants.CHARGE_SQUISH
		for p in physics_engine.particles:
			var pp := p as JellyParticle
			if pp.is_active:
				# 直接移动粒子向质心靠拢（不经过物理，视觉收缩）
				pp.position = pp.position.lerp(Vector2.ZERO, squish * delta * 3.0)


func _launch() -> void:
	state = State.LAUNCHING
	is_charge_key_held = false

	if charge_power < 0.05:
		# 蓄力太少，取消
		state = State.IDLE
		charge_power = 0.0
		return

	var aim_dir := _get_aim_direction()
	var impulse := aim_dir * JellyConstants.MAX_LAUNCH_FORCE * charge_power

	if physics_engine:
		physics_engine.apply_impulse_all(impulse)

	charge_power = 0.0


func _process_launching() -> void:
	# 发射后立即进入飞行状态
	state = State.FLYING
	air_time = 0.0
	was_airborne = true


# ============================================================
# FLYING —— 空中
# ============================================================

func _process_flying_input(delta: float) -> void:
	air_time += delta

	# 微弱空中控制
	var direction := Input.get_axis(input_left, input_right)
	if direction != 0 and physics_engine:
		var target_vx := direction * JellyConstants.MAX_WALK_SPEED * JellyConstants.AIR_CONTROL / 60.0
		var current_vx := physics_engine.center_of_mass_velocity.x
		if abs(current_vx) < abs(target_vx) or sign(current_vx) != sign(direction):
			var air_impulse := Vector2(direction * 0.5, 0)
			physics_engine.apply_impulse_all(air_impulse)


# ============================================================
# HITSTUN —— 受击硬直
# ============================================================

func _check_hitstun_end() -> void:
	if hitstun_timer <= 0:
		state = State.IDLE
		# 如果在空中则进入飞行
		if not _detect_ground_contact():
			state = State.FLYING
			was_airborne = true
			air_time = 0.0


# ============================================================
# DEAD —— 死亡重生
# ============================================================

func _check_respawn() -> void:
	if respawn_timer <= 0:
		_respawn()


# ============================================================
# 跳跃
# ============================================================

func _jump() -> void:
	if not _detect_ground_contact():
		return

	var impulse := Vector2(0, JellyConstants.JUMP_IMPULSE)
	if physics_engine:
		physics_engine.apply_impulse_all(impulse)

	state = State.FLYING
	air_time = 0.0
	was_airborne = true


# ============================================================
# 着陆检测
# ============================================================

func _detect_landing() -> bool:
	## 检测条件：垂直速度向下 + 有地面接触
	if not physics_engine:
		return false

	# 质心必须在下落（velocity 单位 px/帧，> 0.5 表示以 >30px/s 下落）
	if physics_engine.center_of_mass_velocity.y < 0.5:
		return false

	# 检查是否有底部粒子接触地面
	return _detect_ground_contact()


func _detect_ground_contact() -> bool:
	## 检查是否有边缘粒子的碰撞法线朝上（表示碰到地面）
	if not physics_engine:
		return false

	for p in physics_engine.particles:
		var pp := p as JellyParticle
		if pp.is_active and pp.is_edge:
			if pp.collision_normal.y < -0.3:  # 法线大致朝上
				return true

	return false


func _on_landed() -> void:
	state = State.IDLE
	air_time = 0.0
	was_airborne = false
	land_settle_timer = 0.3  # 短暂落地稳定时间


# ============================================================
# 瞄准
# ============================================================

func _get_aim_direction() -> Vector2:
	if use_mouse_aim:
		var mouse_pos := get_global_mouse_position()
		var dir := mouse_pos - global_position
		if dir.length() < 10:
			return Vector2.UP  # 太近默认向上
		return dir.normalized()
	else:
		# 自动瞄准最近敌人
		var enemy := _find_nearest_enemy()
		if enemy:
			var dir := enemy.global_position - global_position
			if dir.length() > 0:
				return dir.normalized()
		return Vector2.UP


func _find_nearest_enemy() -> JellyBody:
	var min_dist := INF
	var nearest: JellyBody = null
	for p in get_tree().get_nodes_in_group("player"):
		if p == self or not is_instance_valid(p):
			continue
		var dist := global_position.distance_squared_to(p.global_position)
		if dist < min_dist:
			min_dist = dist
			nearest = p as JellyBody
	return nearest


# ============================================================
# 伤害系统
# ============================================================

func take_damage(amount: int, knockback_dir: Vector2, impact_world_pos: Vector2) -> void:
	## 外部调用入口 —— 被其他果冻碰撞时调用
	if state == State.DEAD:
		return
	if invuln_timer > 0:
		return
	if state == State.HITSTUN and hitstun_timer > JellyConstants.HITSTUN_DURATION * 0.5:
		return  # 不在硬直中叠加

	health = max(health - amount, 0)

	# 击退 —— 对所有粒子施加冲量
	var kb := knockback_dir * JellyConstants.KNOCKBACK_HORIZONTAL
	kb.y += JellyConstants.KNOCKBACK_VERTICAL
	if physics_engine:
		physics_engine.apply_impulse_at(impact_world_pos, kb, 40.0)

	# 进入硬直
	state = State.HITSTUN
	hitstun_timer = JellyConstants.HITSTUN_DURATION
	invuln_timer = JellyConstants.INVULN_AFTER_HIT

	# 触发视觉反馈
	if renderer:
		renderer.trigger_hit_flash()
		renderer.trigger_dent(impact_world_pos)
		# 找到最近的边缘粒子用于凹陷绘制
		var best_idx := -1
		var best_dist := INF
		var parent_global := global_position
		for i in physics_engine.particles.size():
			var pp := physics_engine.particles[i] as JellyParticle
			if pp.is_active and pp.is_edge:
				var world_p := parent_global + pp.position
				var d := world_p.distance_squared_to(impact_world_pos)
				if d < best_dist:
					best_dist = d
					best_idx = i
		renderer.dent_particle_idx = best_idx

	if health <= 0:
		_die()


# ============================================================
# 死亡 & 重生
# ============================================================

func _die() -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	respawn_timer = JellyConstants.RESPAWN_TIME
	modulate.a = 0.4

	# 禁用所有粒子（它们会随物理漂走，但我们保持在原位置）
	# 实际上让粒子继续模拟，看起来像"散架"
	# 简单起见：直接停用粒子
	if physics_engine:
		for p in physics_engine.particles:
			var pp := p as JellyParticle
			pp.is_active = false

	player_died.emit()


func _respawn() -> void:
	state = State.IDLE
	health = JellyConstants.MAX_HEALTH
	charge_power = 0.0
	hitstun_timer = 0.0
	respawn_timer = 0.0
	invuln_timer = 0.3  # 短暂重生无敌
	modulate.a = 1.0

	# 重置物理
	global_position = spawn_position
	if physics_engine:
		var spacing := JellyConstants.CELL_SIZE
		var offset := Vector2(
			-(physics_engine.cols - 1) * spacing / 2.0,
			-(physics_engine.rows - 1) * spacing / 2.0
		)
		var positions: Array[Vector2] = []
		for r in range(physics_engine.rows):
			for c in range(physics_engine.cols):
				positions.append(offset + Vector2(c * spacing, r * spacing))
		physics_engine.reset_all(positions)


# ============================================================
# 果冻-果冻碰撞
# ============================================================

func _check_jelly_collisions() -> void:
	if physics_engine == null:
		return

	var my_radius := physics_engine.get_bounding_radius()

	for p in get_tree().get_nodes_in_group("player"):
		if p == self or not is_instance_valid(p):
			continue
		var other := p as JellyBody
		if other == null or other.physics_engine == null:
			continue
		if other.state == State.DEAD or state == State.DEAD:
			continue

		# 冷却检查
		if _collision_cooldown.has(other):
			continue

		var other_radius := other.physics_engine.get_bounding_radius()
		var distance := global_position.distance_to(other.global_position)

		if distance < my_radius + other_radius:
			# 检测边缘粒子级碰撞
			var contacts := _find_particle_contacts(other)
			if contacts.size() > 0:
				_resolve_jelly_collision(other, contacts)


func _find_particle_contacts(other: JellyBody) -> Array:
	var contacts: Array = []
	var my_global := global_position
	var other_global := other.global_position

	for p in physics_engine.particles:
		var pp := p as JellyParticle
		if not pp.is_active or not pp.is_edge:
			continue
		var world_a := my_global + pp.position

		for op in other.physics_engine.particles:
			var opp := op as JellyParticle
			if not opp.is_active or not opp.is_edge:
				continue
			var world_b := other_global + opp.position

			var dist := world_a.distance_to(world_b)
			var min_dist := pp.radius + opp.radius
			if dist < min_dist:
				var normal := (world_b - world_a).normalized()
				if normal.length() < 0.01:
					normal = Vector2.UP
				contacts.append({
					"my_particle": pp,
					"other_particle": opp,
					"normal": normal,
					"penetration": min_dist - dist,
					"world_pos": (world_a + world_b) * 0.5,
				})

	return contacts


func _resolve_jelly_collision(other: JellyBody, contacts: Array) -> void:
	# 计算相对速度决定伤害
	var rel_vel := physics_engine.center_of_mass_velocity - other.physics_engine.center_of_mass_velocity
	var impact_speed := rel_vel.length()

	# 从第一个接触点取碰撞位置
	var impact_pos: Vector2 = contacts[0].get("world_pos", global_position)
	var impact_normal: Vector2 = contacts[0].get("normal", Vector2.UP)

	# 分离两个果冻 —— 对接触粒子做位置修正
	for contact in contacts:
		var pp_a := contact["my_particle"] as JellyParticle
		var pp_b := contact["other_particle"] as JellyParticle
		var normal: Vector2 = contact["normal"]
		var penetration: float = contact["penetration"]
		var correction := normal * penetration * 0.5
		pp_a.position -= correction
		pp_b.position += correction
		# 速度反射
		var vel_a := pp_a.position - pp_a.previous
		var vel_b := pp_b.position - pp_b.previous
		var bounce_correction := (vel_a - vel_b) * JellyConstants.JELLY_RESTITUTION * 0.5
		pp_a.previous += bounce_correction
		pp_b.previous -= bounce_correction

	# 伤害判定
	if impact_speed > JellyConstants.MIN_DAMAGE_SPEED:
		var damage := int(impact_speed / JellyConstants.DAMAGE_SPEED_RATIO)
		damage = clampi(damage, 1, 50)

		# 屏幕震动（伤害越大震动越强）
		var shake_amount := impact_speed * 0.1
		var camera := get_viewport().get_camera_2d()
		if camera and camera.has_method("add_shake"):
			camera.add_shake(shake_amount)

		# 速度更快的造成伤害
		var my_speed := physics_engine.center_of_mass_velocity.length()
		var other_speed := other.physics_engine.center_of_mass_velocity.length()

		if my_speed > other_speed:
			# 我是攻击方
			other.take_damage(damage, -impact_normal, impact_pos)
			# 反伤
			take_damage(int(damage * JellyConstants.RECOIL_DAMAGE_RATIO), impact_normal, impact_pos)
		else:
			# 对方是攻击方
			take_damage(damage, impact_normal, impact_pos)
			other.take_damage(int(damage * JellyConstants.RECOIL_DAMAGE_RATIO), -impact_normal, impact_pos)

	# 设置碰撞冷却
	_collision_cooldown[other] = 0.2
	other._collision_cooldown[self] = 0.2
