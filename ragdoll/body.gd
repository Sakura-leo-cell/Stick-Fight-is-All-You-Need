extends RigidBody2D
class_name RagdollBody

# ============================================================
# 基础布娃娃脚本 —— 生命值 / 击退 / 死亡
# ============================================================

signal died

@export var player_id: int = 1
@export var team_color: Color = Color.RED

var max_health: int = 100
var health: int = max_health
var is_attacking: bool = false
var is_dead: bool = false
var attack_timer: float = 0.0
var hitstun_timer: float = 0.0

# ============================================================
# 初始化
# ============================================================
func _ready():
	add_to_group("player")
	add_to_group("bodyparts")
	apply_color(team_color)


# ============================================================
# 配色递归应用
# ============================================================
func apply_color(c: Color):
	for child in get_children():
		if child.get_child_count() > 0:
			_apply_color_recursive(child, c)
		else:
			if child is Sprite2D:
				child.modulate = c


func _apply_color_recursive(node: Node, c: Color):
	for child in node.get_children():
		if child.get_child_count() > 0:
			_apply_color_recursive(child, c)
		else:
			if child is Sprite2D:
				child.modulate = c


# ============================================================
# 受击
# ============================================================
func take_damage(amount: int, knockback_dir: Vector2):
	if hitstun_timer > 0.0:
		return  # 已在硬直中，不叠加

	health -= amount
	health = max(health, 0)

	# 击退冲量（水平 + 向上弹飞）
	apply_central_impulse(knockback_dir * 600.0 + Vector2(0, -350))

	hitstun_timer = 0.4

	if health <= 0:
		is_dead = true
		died.emit()


# ============================================================
# 供 body_part.gd 查询攻击状态
# ============================================================
func is_currently_attacking() -> bool:
	return is_attacking


# ============================================================
# 查找根节点（属于 "player" group 的节点）
# 根节点自己就在 "player" group 中，直接返回 self
# ============================================================
func _get_root_body() -> Node2D:
	var node: Node = self
	while node:
		if node.is_in_group("player"):
			return node as Node2D
		node = node.get_parent()
	return null
