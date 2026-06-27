extends Camera2D

# 摄像机跟随两个玩家的中点，并自动缩放保证两人都在视野内
const MIN_ZOOM = 0.6
const MAX_ZOOM = 1.5
const BASE_DIST = 500.0   # 当两人距离 = 500px 时保持 1x 缩放
const SMOOTH = 8.0        # 跟随平滑度（越大越丝滑）

# 屏幕震动
var shake_intensity: float = 0.0
var shake_decay: float = 4.0
var _shake_offset: Vector2 = Vector2.ZERO

func _process(delta):
	var players := get_tree().get_nodes_in_group("player")
	var valid_players: Array[Node2D] = []
	for p in players:
		if is_instance_valid(p):
			valid_players.append(p)

	if valid_players.is_empty():
		return

	# 计算所有玩家的中心点
	var midpoint := Vector2.ZERO
	for p in valid_players:
		midpoint += p.global_position
	midpoint /= valid_players.size()

	# 平滑移动到中心点
	global_position = global_position.lerp(midpoint, SMOOTH * delta)

	# 根据玩家之间的距离自动缩放
	if valid_players.size() >= 2:
		var max_dist := 0.0
		for i in valid_players.size():
			for j in range(i + 1, valid_players.size()):
				var d = valid_players[i].global_position.distance_to(valid_players[j].global_position)
				max_dist = max(max_dist, d)

		var target_zoom := clampf(BASE_DIST / max(max_dist, 200.0), MIN_ZOOM, MAX_ZOOM)
		var target_vec := Vector2(target_zoom, target_zoom)
		zoom = zoom.lerp(target_vec, SMOOTH * delta)

	# 屏幕震动
	if shake_intensity > 0.001:
		_shake_offset = Vector2(
			randf_range(-1, 1) * shake_intensity,
			randf_range(-1, 1) * shake_intensity
		)
		shake_intensity = max(shake_intensity - shake_decay * delta, 0.0)
		offset = _shake_offset
	else:
		shake_intensity = 0.0
		offset = Vector2.ZERO


func add_shake(intensity: float) -> void:
	shake_intensity = max(shake_intensity, intensity)
