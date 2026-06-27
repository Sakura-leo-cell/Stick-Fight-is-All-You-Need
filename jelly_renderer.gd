extends Node2D
class_name JellyRenderer
## 果冻程序化渲染器 —— 使用 _draw() 绘制软体果冻

# 引用
var physics: JellyPhysics = null
var player_id: int = 1

# 受击视觉效果
var flash_timer: float = 0.0
var dent_timer: float = 0.0
var dent_world_pos: Vector2 = Vector2.ZERO
var dent_particle_idx: int = -1

# 颜色（每次绘制前从 JellyConstants 读取，便于运行时切换）
var body_color: Color:
	get: return JellyConstants.BODY_COLORS.get(player_id, JellyConstants.BODY_COLORS[1])
var outline_color: Color:
	get: return JellyConstants.OUTLINE_COLORS.get(player_id, JellyConstants.OUTLINE_COLORS[1])


func _ready() -> void:
	# 从父节点查找 JellyPhysics
	var parent := get_parent()
	if parent:
		for child in parent.get_children():
			if child is JellyPhysics:
				physics = child as JellyPhysics
				break


func _process(delta: float) -> void:
	# 计时器衰减
	if flash_timer > 0:
		flash_timer = max(flash_timer - delta, 0.0)
	if dent_timer > 0:
		dent_timer = max(dent_timer - delta, 0.0)

	queue_redraw()


func trigger_hit_flash(duration: float = -1) -> void:
	if duration < 0:
		duration = JellyConstants.HIT_FLASH_DURATION
	flash_timer = duration


func trigger_dent(world_pos: Vector2, duration: float = -1) -> void:
	if duration < 0:
		duration = JellyConstants.DENT_DURATION
	dent_world_pos = world_pos
	dent_timer = duration


func _draw() -> void:
	if physics == null or physics.particles.is_empty():
		return

	# 获取所有活跃粒子的本地位置
	var active_particles: Array[JellyParticle] = []
	for p in physics.particles:
		var pp := p as JellyParticle
		if pp.is_active:
			active_particles.append(pp)

	if active_particles.size() < 3:
		return

	# ---- 计算边缘 hull ----
	var hull := _compute_edge_hull(active_particles)
	if hull.size() < 3:
		return

	# 受击闪白 —— 整体颜色混合
	var draw_body_color := body_color
	var draw_outline_color := outline_color
	if flash_timer > 0:
		var t := flash_timer / JellyConstants.HIT_FLASH_DURATION
		draw_body_color = draw_body_color.lerp(JellyConstants.FLASH_COLOR, t)
		draw_outline_color = draw_outline_color.lerp(Color.WHITE, t)

	# ---- Layer 1: 填充身体 ----
	var tris := Geometry2D.triangulate_polygon(hull)
	for i in range(0, tris.size(), 3):
		var tri := PackedVector2Array([
			hull[tris[i]],
			hull[tris[i + 1]],
			hull[tris[i + 2]],
		])
		draw_colored_polygon(tri, draw_body_color)

	# ---- Layer 2: 内部网格线 ----
	for s in physics.springs:
		var sp := s as JellySpring
		if sp.type == JellySpring.Type.STRUCTURAL and sp.is_internal:
			var a := physics.particles[sp.particle_a] as JellyParticle
			var b := physics.particles[sp.particle_b] as JellyParticle
			if a.is_active and b.is_active:
				draw_line(a.position, b.position, JellyConstants.INTERNAL_GRID_COLOR, 0.5, false)

	# ---- Layer 3: 外轮廓 ----
	var hull_packed := PackedVector2Array(hull)
	# 闭合
	hull_packed.append(hull[0])
	draw_polyline(hull_packed, draw_outline_color, JellyConstants.OUTLINE_WIDTH, false)

	# ---- Layer 4: 命中凹陷 ----
	if dent_timer > 0:
		_draw_dent(hull, active_particles)

	# ---- Layer 5: 眼睛 ----
	_draw_eyes()


func _compute_edge_hull(active_particles: Array) -> Array[Vector2]:
	## 从活跃的边缘粒子按角度排序生成 hull 多边形
	var edge_positions: Array[Vector2] = []
	for p in active_particles:
		var pp := p as JellyParticle
		if pp.is_active and pp.is_edge:
			edge_positions.append(pp.position)

	if edge_positions.size() < 3:
		return edge_positions

	# 计算质心
	var com := Vector2.ZERO
	for pt in edge_positions:
		com += pt
	com /= float(edge_positions.size())

	# 按角度排序（guard against zero-length vectors）
	edge_positions.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		var va := a - com
		var vb := b - com
		if va.length_squared() < 0.0001:
			return true
		if vb.length_squared() < 0.0001:
			return false
		return va.angle() < vb.angle()
	)

	return edge_positions


func _draw_dent(hull: Array[Vector2], active_particles: Array[JellyParticle]) -> void:
	## 在命中位置绘制凹陷效果
	if dent_particle_idx < 0 or dent_particle_idx >= physics.particles.size():
		return

	var hit_particle := physics.particles[dent_particle_idx] as JellyParticle
	if not hit_particle.is_active:
		return

	var dent_center := hit_particle.position
	var dent_radius := JellyConstants.DENT_STRENGTH
	var dent_alpha := dent_timer / JellyConstants.DENT_DURATION

	# 绘制一个半透明白色凹陷圈
	draw_circle(dent_center, dent_radius * dent_alpha, Color(1.0, 1.0, 1.0, 0.3 * dent_alpha), false, 2.0)

	# 绘制从命中点向内的放射线
	for i in range(4):
		var angle := float(i) * TAU / 4.0 + dent_timer * 2.0  # 旋转
		var end := dent_center + Vector2.RIGHT.rotated(angle) * dent_radius * dent_alpha
		draw_line(dent_center, end, Color(1.0, 1.0, 1.0, 0.2 * dent_alpha), 1.0, false)


func _draw_eyes() -> void:
	## 眼睛位置由附近粒子插值 —— 随形变自然挤压拉伸
	if physics.cols < 3 or physics.rows < 3:
		return

	var cols := physics.cols
	var rows := physics.rows

	# 左眼：列 1 附近，行 1-2 之间
	var left_eye := _interpolate_eye_position(1, 1.5, cols, rows)
	# 右眼：列 cols-2 附近，行 1-2 之间
	var right_eye := _interpolate_eye_position(cols - 2, 1.5, cols, rows)

	var eye_r := JellyConstants.EYE_RADIUS
	var pupil_r := JellyConstants.PUPIL_RADIUS

	# 瞳孔偏移（始终朝下/朝前，轻微的随机感）
	var pupil_offset := Vector2(0.5, 0.5) * pupil_r

	# 左眼
	draw_circle(left_eye, eye_r + 1.0, Color.BLACK)  # outline
	draw_circle(left_eye, eye_r, Color.WHITE)
	draw_circle(left_eye + pupil_offset, pupil_r, Color.BLACK)

	# 右眼
	draw_circle(right_eye, eye_r + 1.0, Color.BLACK)  # outline
	draw_circle(right_eye, eye_r, Color.WHITE)
	draw_circle(right_eye + pupil_offset, pupil_r, Color.BLACK)


func _interpolate_eye_position(col: float, row: float, cols: int, rows: int) -> Vector2:
	## 双线性插值 —— 从周围 4 个粒子计算眼睛位置
	var c0 := clampi(floori(col), 0, cols - 1)
	var c1 := clampi(floori(col) + 1, 0, cols - 1)
	var r0 := clampi(floori(row), 0, rows - 1)
	var r1 := clampi(floori(row) + 1, 0, rows - 1)

	var frac_c := col - float(c0)
	var frac_r := row - float(r0)

	var idx00 := r0 * cols + c0
	var idx10 := r0 * cols + c1
	var idx01 := r1 * cols + c0
	var idx11 := r1 * cols + c1

	var p00 := _get_particle_pos(idx00)
	var p10 := _get_particle_pos(idx10)
	var p01 := _get_particle_pos(idx01)
	var p11 := _get_particle_pos(idx11)

	var top := p00.lerp(p10, frac_c)
	var bottom := p01.lerp(p11, frac_c)
	return top.lerp(bottom, frac_r)


func _get_particle_pos(index: int) -> Vector2:
	if index >= 0 and index < physics.particles.size():
		var pp := physics.particles[index] as JellyParticle
		if pp.is_active:
			return pp.position
	return Vector2.ZERO
