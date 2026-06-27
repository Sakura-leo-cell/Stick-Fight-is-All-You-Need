extends Node
class_name JellyPhysics
## 果冻物理引擎 —— 质量-弹簧软体系统
## 使用 Verlet 积分 + 约束求解，实现 Q弹 形变效果

# ============================================================
# 数据
# ============================================================
var particles: Array = []      # Array[JellyParticle]
var springs: Array = []        # Array[JellySpring]
var cols: int = 0
var rows: int = 0

# 质心（本地坐标，每次 recenter 后接近原点）
var center_of_mass: Vector2 = Vector2.ZERO
var center_of_mass_velocity: Vector2 = Vector2.ZERO

# 初始面积（压力计算用）
var target_area: float = 0.0

# 地面碰撞引用
var ground_node: StaticBody2D = null

# ============================================================
# 初始化
# ============================================================

func setup(p_cols: int, p_rows: int) -> void:
	cols = p_cols
	rows = p_rows
	_init_grid()
	_init_springs()
	_mark_edge_particles()
	target_area = _calculate_area()


func _init_grid() -> void:
	var spacing: float = JellyConstants.CELL_SIZE
	var offset := Vector2(
		-(cols - 1) * spacing / 2.0,
		-(rows - 1) * spacing / 2.0
	)

	for r in range(rows):
		for c in range(cols):
			var pos := offset + Vector2(c * spacing, r * spacing)
			var p := JellyParticle.new(pos, c, r)
			particles.append(p)


func _init_springs() -> void:
	var spacing: float = JellyConstants.CELL_SIZE
	var diag_len: float = spacing * sqrt(2)

	for r in range(rows):
		for c in range(cols):
			var idx := r * cols + c

			if c < cols - 1:
				_add_spring(idx, idx + 1, spacing, JellyConstants.K_STRUCTURAL,
					JellyConstants.D_STRUCTURAL, JellySpring.Type.STRUCTURAL)
			if r < rows - 1:
				_add_spring(idx, idx + cols, spacing, JellyConstants.K_STRUCTURAL,
					JellyConstants.D_STRUCTURAL, JellySpring.Type.STRUCTURAL)
			if c < cols - 1 and r < rows - 1:
				_add_spring(idx, idx + cols + 1, diag_len, JellyConstants.K_SHEAR,
					JellyConstants.D_SHEAR, JellySpring.Type.SHEAR)
			if c > 0 and r < rows - 1:
				_add_spring(idx, idx + cols - 1, diag_len, JellyConstants.K_SHEAR,
					JellyConstants.D_SHEAR, JellySpring.Type.SHEAR)
			if c < cols - 2:
				_add_spring(idx, idx + 2, spacing * 2, JellyConstants.K_BEND,
					JellyConstants.D_BEND, JellySpring.Type.BEND)
			if r < rows - 2:
				_add_spring(idx, idx + cols * 2, spacing * 2, JellyConstants.K_BEND,
					JellyConstants.D_BEND, JellySpring.Type.BEND)


func _add_spring(a: int, b: int, rest: float, stiff: float, damp: float, type: JellySpring.Type) -> void:
	springs.append(JellySpring.new(a, b, rest, stiff, damp, type))


func _mark_edge_particles() -> void:
	for r in range(rows):
		for c in range(cols):
			var idx := r * cols + c
			var p := particles[idx] as JellyParticle
			p.is_edge = (c == 0 or c == cols - 1 or r == 0 or r == rows - 1)
	for s in springs:
		var sp := s as JellySpring
		var a := particles[sp.particle_a] as JellyParticle
		var b := particles[sp.particle_b] as JellyParticle
		sp.is_internal = (not a.is_edge) and (not b.is_edge)


# ============================================================
# 主循环（由 JellyBody 显式调用）
# ============================================================

func step(delta: float) -> void:
	_accumulate_gravity()
	_accumulate_pressure()
	_verlet_integrate(delta)

	for _iter in range(JellyConstants.SOLVER_ITERATIONS):
		_solve_springs_by_type(JellySpring.Type.STRUCTURAL)
		_solve_springs_by_type(JellySpring.Type.SHEAR)
		_solve_springs_by_type(JellySpring.Type.BEND)
		_resolve_environment_collisions()

	_sanitize_particles()
	_update_center_of_mass()
	_recenter()


# ============================================================
# 力累积
# ============================================================

func _accumulate_gravity() -> void:
	var gravity := Vector2(0, JellyConstants.GRAVITY)
	for p in particles:
		var pp := p as JellyParticle
		if pp.is_active:
			pp.acceleration += gravity


func _accumulate_pressure() -> void:
	if target_area < 0.001:
		return
	var current_area := _calculate_area()
	if current_area < 0.001:
		return

	var pressure := (target_area - current_area) / target_area * JellyConstants.PRESSURE_STIFFNESS

	var edge_center := Vector2.ZERO
	var edge_count := 0
	for p in particles:
		var pp := p as JellyParticle
		if pp.is_active and pp.is_edge:
			edge_center += pp.position
			edge_count += 1
	if edge_count == 0:
		return
	edge_center /= float(edge_count)

	for p in particles:
		var pp := p as JellyParticle
		if pp.is_active and pp.is_edge:
			var to_center := pp.position - edge_center
			if to_center.length_squared() < 0.0001:
				continue
			var normal := to_center.normalized()
			pp.acceleration += normal * pressure


# ============================================================
# Verlet 积分
# ============================================================

func _verlet_integrate(delta: float) -> void:
	var dt2 := delta * delta
	var damping := JellyConstants.VELOCITY_DAMPING

	for p in particles:
		var pp := p as JellyParticle
		if not pp.is_active:
			continue

		var velocity := (pp.position - pp.previous) * damping
		pp.previous = pp.position
		pp.position = pp.position + velocity + pp.acceleration * dt2
		pp.acceleration = Vector2.ZERO


# ============================================================
# 约束求解
# ============================================================

func _solve_springs_by_type(type: JellySpring.Type) -> void:
	var inv_iter := 1.0 / float(JellyConstants.SOLVER_ITERATIONS)

	for s in springs:
		var sp := s as JellySpring
		if sp.type != type:
			continue

		var a := particles[sp.particle_a] as JellyParticle
		var b := particles[sp.particle_b] as JellyParticle

		if not a.is_active or not b.is_active:
			continue

		var delta := b.position - a.position
		var dist := delta.length()

		if dist < 0.001:
			delta = Vector2(0.001, 0)
			dist = 0.001

		var error := dist - sp.rest_length
		var correction_magnitude := error * sp.stiffness * inv_iter

		var vel_a := a.position - a.previous
		var vel_b := b.position - b.previous
		var rel_vel := vel_b - vel_a
		var damping_force := rel_vel.dot(delta / dist) * sp.damping * inv_iter

		var total_correction := correction_magnitude + damping_force
		var correction := delta / dist * total_correction * 0.5

		var inv_mass_a := 1.0 / a.mass
		var inv_mass_b := 1.0 / b.mass
		var total_inv := inv_mass_a + inv_mass_b

		a.position += correction * (inv_mass_a / total_inv)
		b.position -= correction * (inv_mass_b / total_inv)


# ============================================================
# 环境碰撞
# ============================================================

func _resolve_environment_collisions() -> void:
	var parent_global := Vector2.ZERO
	var parent := get_parent()
	if parent is Node2D:
		parent_global = (parent as Node2D).global_position

	var ground_rect: Rect2 = Rect2()
	if ground_node:
		ground_rect = _get_ground_world_rect()

	for p in particles:
		var pp := p as JellyParticle
		if not pp.is_active or not pp.is_edge:
			continue

		var world_pos := parent_global + pp.position
		pp.collision_normal = Vector2.ZERO

		# 地面碰撞
		var use_ground_geo := ground_node != null and ground_rect.has_area()
		if not use_ground_geo:
			# 硬编码后备
			var hard_ground_top := -50.0
			var hard_ground_left := -400.0
			var hard_ground_right := 400.0
			if world_pos.y + pp.radius > hard_ground_top and world_pos.x > hard_ground_left and world_pos.x < hard_ground_right:
				var penetration := world_pos.y + pp.radius - hard_ground_top
				if penetration < pp.radius * 6:
					pp.position.y -= penetration
					pp.collision_normal = Vector2.UP
					var vel := pp.position - pp.previous
					pp.previous.y = pp.position.y - abs(vel.y) * JellyConstants.JELLY_RESTITUTION
					pp.previous.x = pp.position.x - vel.x * 0.9
		else:
			var ground_top := ground_rect.position.y
			var ground_left := ground_rect.position.x
			var ground_right := ground_rect.end.x

			if world_pos.y + pp.radius > ground_top and world_pos.x > ground_left and world_pos.x < ground_right:
				var penetration := world_pos.y + pp.radius - ground_top
				if penetration < pp.radius * 6:
					pp.position.y -= penetration
					pp.collision_normal = Vector2.UP
					var vel := pp.position - pp.previous
					pp.previous.y = pp.position.y - abs(vel.y) * JellyConstants.JELLY_RESTITUTION
					pp.previous.x = pp.position.x - vel.x * 0.9
			elif world_pos.y > ground_top - 10:
				if world_pos.x - pp.radius < ground_left and world_pos.x > ground_left - 20:
					pp.position.x += ground_left - (world_pos.x - pp.radius)
					pp.collision_normal = Vector2.RIGHT
				elif world_pos.x + pp.radius > ground_right and world_pos.x < ground_right + 20:
					pp.position.x -= (world_pos.x + pp.radius) - ground_right
					pp.collision_normal = Vector2.LEFT

		# 屏幕边界
		var wall_left := -600.0
		var wall_right := 600.0
		if world_pos.x - pp.radius < wall_left:
			pp.position.x += wall_left - (world_pos.x - pp.radius)
			pp.collision_normal = Vector2.RIGHT
			var vel := pp.position - pp.previous
			pp.previous.x = pp.position.x + abs(vel.x) * JellyConstants.JELLY_RESTITUTION
		elif world_pos.x + pp.radius > wall_right:
			pp.position.x -= (world_pos.x + pp.radius) - wall_right
			pp.collision_normal = Vector2.LEFT
			var vel := pp.position - pp.previous
			pp.previous.x = pp.position.x - abs(vel.x) * JellyConstants.JELLY_RESTITUTION


func _sanitize_particles() -> void:
	for p in particles:
		var pp := p as JellyParticle
		if not pp.is_active:
			continue
		if not is_finite(pp.position.x) or not is_finite(pp.position.y):
			pp.position = pp.previous  # rollback
		if not is_finite(pp.previous.x) or not is_finite(pp.previous.y):
			pp.previous = pp.position
		if not is_finite(pp.acceleration.x) or not is_finite(pp.acceleration.y):
			pp.acceleration = Vector2.ZERO


func _get_ground_world_rect() -> Rect2:
	if ground_node == null:
		return Rect2()
	for child in ground_node.get_children():
		if child is CollisionShape2D:
			var shape := (child as CollisionShape2D).shape
			if shape is RectangleShape2D:
				var rect_size: Vector2 = shape.size
				var rect_global_pos := (child as CollisionShape2D).global_position
				return Rect2(rect_global_pos - rect_size * 0.5, rect_size)
	return Rect2()


# ============================================================
# 质心 & 坐标更新
# ============================================================

func _calculate_center_of_mass() -> Vector2:
	var com := Vector2.ZERO
	var total_mass := 0.0
	for p in particles:
		var pp := p as JellyParticle
		if pp.is_active:
			com += pp.position * pp.mass
			total_mass += pp.mass
	if total_mass > 0:
		com /= total_mass
	return com


func _update_center_of_mass() -> void:
	var new_com := _calculate_center_of_mass()
	center_of_mass_velocity = (new_com - center_of_mass)
	center_of_mass = new_com


func _recenter() -> void:
	var com := _calculate_center_of_mass()
	if com.length() < 0.01:
		return

	var parent := get_parent()
	if not (parent is Node2D):
		return

	parent.global_position += com

	for p in particles:
		var pp := p as JellyParticle
		pp.position -= com
		pp.previous -= com

	center_of_mass = Vector2.ZERO


# ============================================================
# 工具方法
# ============================================================

func _calculate_area() -> float:
	var edge_points: Array[Vector2] = []
	for p in particles:
		var pp := p as JellyParticle
		if pp.is_active and pp.is_edge:
			edge_points.append(pp.position)

	if edge_points.size() < 3:
		return 0.0

	var com := Vector2.ZERO
	for pt in edge_points:
		com += pt
	com /= float(edge_points.size())

	edge_points.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		var va := a - com
		var vb := b - com
		if va.length_squared() < 0.0001:
			return true
		if vb.length_squared() < 0.0001:
			return false
		return va.angle() < vb.angle()
	)

	var area := 0.0
	var n := edge_points.size()
	for i in range(n):
		var j := (i + 1) % n
		area += edge_points[i].x * edge_points[j].y
		area -= edge_points[j].x * edge_points[i].y
	return abs(area) * 0.5


func get_particle_global_pos(index: int) -> Vector2:
	var parent := get_parent()
	var global := Vector2.ZERO
	if parent is Node2D:
		global = (parent as Node2D).global_position
	return global + (particles[index] as JellyParticle).position


func get_edge_world_positions() -> Array[Vector2]:
	var parent_global := Vector2.ZERO
	var parent := get_parent()
	if parent is Node2D:
		parent_global = (parent as Node2D).global_position

	var result: Array[Vector2] = []
	for p in particles:
		var pp := p as JellyParticle
		if pp.is_active and pp.is_edge:
			result.append(parent_global + pp.position)
	return result


func get_bounding_radius() -> float:
	var max_dist := 0.0
	for p in particles:
		var pp := p as JellyParticle
		if pp.is_active:
			var d := pp.position.length_squared()
			if d > max_dist:
				max_dist = d
	return sqrt(max_dist) + JellyConstants.PARTICLE_RADIUS


func apply_impulse_all(impulse: Vector2) -> void:
	for p in particles:
		var pp := p as JellyParticle
		if pp.is_active:
			pp.apply_impulse(impulse)


func apply_impulse_at(world_pos: Vector2, impulse: Vector2, radius: float) -> void:
	var parent_global := Vector2.ZERO
	var parent := get_parent()
	if parent is Node2D:
		parent_global = (parent as Node2D).global_position

	var local_pos := world_pos - parent_global
	for p in particles:
		var pp := p as JellyParticle
		if not pp.is_active:
			continue
		var dist := pp.position.distance_to(local_pos)
		if dist < radius:
			var falloff := 1.0 - dist / radius
			pp.apply_impulse(impulse * falloff)


func reset_all(spawn_positions: Array[Vector2]) -> void:
	for i in range(min(particles.size(), spawn_positions.size())):
		var pp := particles[i] as JellyParticle
		pp.reset(spawn_positions[i])
	center_of_mass = _calculate_center_of_mass()
	center_of_mass_velocity = Vector2.ZERO
