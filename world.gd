extends Node2D

# 世界管理脚本 —— 监听玩家死亡并重置游戏

func _ready():
	# 连接所有玩家的 player_died 信号
	for p in get_tree().get_nodes_in_group("player"):
		if p.has_signal("player_died"):
			# 同一个回调，但通过 bind 传入死亡的玩家引用，方便日后扩展
			p.player_died.connect(_on_player_died.bind(p))


func _on_player_died(who: Node2D):
	# 谁摔死了（who），现在直接重启整个场景
	# 后续可以在这里加：死亡特效、比分更新、倒计时等
	print("[World] %s 摔下平台！游戏重新开始。" % who.name)
	get_tree().reload_current_scene()
