extends Node2D

# ============================================================
# 世界管理脚本 —— 监听玩家死亡并重置游戏
# ============================================================

func _ready():
	# 连接所有玩家的 died 信号
	for p in get_tree().get_nodes_in_group("player"):
		if p.has_signal("died"):
			p.died.connect(_on_player_died.bind(p))


func _on_player_died(who: Node2D):
	print("[World] %s died! Restarting..." % who.name)
	get_tree().reload_current_scene()
