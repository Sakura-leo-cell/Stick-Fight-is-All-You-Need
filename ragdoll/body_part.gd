extends RigidBody2D

# ============================================================
# 肢体碰撞脚本 —— 战斗伤害转发 + 受伤音效
# ============================================================

const MIN_PUNCH_SPEED = 200.0  # 最小出拳速度阈值

var audio_hurt: AudioStreamPlayer2D = null


func _ready():
	contact_monitor = true
	max_contacts_reported = 1
	body_entered.connect(_on_body_entered)

	# 尝试获取 hurtSound 节点
	var hs = get_node_or_null("hurtSound")
	if hs:
		audio_hurt = hs


# ============================================================
# 碰撞回调
# ============================================================
func _on_body_entered(body: Node):
	# 跳过没有 global_position 的节点（非物理体）
	if not body.has_method("apply_central_impulse"):
		return

	# 同布娃娃内肢体碰撞忽略
	if body.is_in_group("bodyparts"):
		var my_root = _get_root_body()
		var their_root = body._get_root_body()

		if my_root == their_root:
			return  # 自己碰到自己，忽略

		# 战斗判定：对方正在攻击 → 我方被击中
		if their_root and their_root.has_method("is_currently_attacking"):
			if their_root.is_currently_attacking() and _body_is_moving_fast(body):
				_play_hurt()
				var dir = (global_position - their_root.global_position).normalized()
				my_root.take_damage(10, dir)
	else:
		# 碰到环境（地面、墙壁等）
		_play_hurt()


# ============================================================
# 查找根节点（属于 "player" group 的节点）
# ============================================================
func _get_root_body() -> Node2D:
	var node: Node = self
	while node:
		if node.is_in_group("player"):
			return node as Node2D
		node = node.get_parent()
	return null


# ============================================================
# 播放受伤音效
# ============================================================
func _play_hurt():
	if audio_hurt:
		audio_hurt.play()


# ============================================================
# 安全检测传入物理体的速度（避免静态类型检查报错）
# ============================================================
func _body_is_moving_fast(body: Node) -> bool:
	var vel = body.get("linear_velocity")
	if vel == null:
		return false
	return (vel as Vector2).length() > MIN_PUNCH_SPEED
