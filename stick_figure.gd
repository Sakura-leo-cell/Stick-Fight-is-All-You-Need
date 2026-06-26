extends Node2D
# ============================================================
# 火柴人绘制器 —— 用 _draw() 程序化生成角色形象
# 参考：Stick Fight: The Game 的极简线条风格
# ============================================================

# 比例常量（所有尺寸以像素为单位）
const HEAD_RADIUS   = 7.0    # 头圆半径
const BODY_LENGTH   = 20.0   # 脖子到髋的长度
const ARM_LENGTH    = 28.0   # 手臂长度
const LEG_LENGTH    = 18.0   # 腿长
const LINE_WIDTH    = 2.5    # 线宽
const DARK  = Color(0.12, 0.12, 0.12, 1.0)   # 线条颜色（接近纯黑）


# ============================================================
# 状态（由 player.gd 驱动）
# ============================================================
var player_color: Color = Color.RED   # 头颜色
var arm_pivot: Marker2D               # ArmPivot 引用，读取出拳方向
var is_attacking: bool = false        # 出拳中 → 手臂加粗变白
var is_moving: bool = false           # 跑动中 → 手脚摆动
var flash_t: float = 0.0              # 受击闪白计时器
var walk_t: float = 0.0               # 行走动画相位


# ============================================================
func _process(delta: float):
	walk_t += delta
	if flash_t > 0.0:
		flash_t -= delta
	queue_redraw()   # 每帧重绘，因为手臂角度和动画在变化


# ============================================================
# 核心绘制
# ============================================================
func _draw():
	var flashing := flash_t > 0.0
	var head_fill := Color.WHITE if flashing else player_color
	var line_col := Color.WHITE if flashing else DARK

	# ---- 解剖关键点 ----
	var neck := Vector2(0, -BODY_LENGTH)
	var hip  := Vector2.ZERO
	var head_center := Vector2(0, -BODY_LENGTH - HEAD_RADIUS)

	# ---- 行走摆动 ----
	var swing := sin(walk_t * 10.0) * 0.5 if is_moving else 0.0

	# ============================================================
	# 绘制顺序：后 → 前
	# ============================================================

	# ❶ 非攻击手（身体后方，摆动与腿相反）
	var idle_angle: float
	if arm_pivot:
		# 位于攻击手的反方向，略向下垂
		var opp_x = -cos(arm_pivot.rotation)
		idle_angle = atan2(0.7 + swing * 0.5, opp_x)
	else:
		idle_angle = PI * 0.55 + swing * 0.3
	var idle_hand := neck + Vector2(cos(idle_angle), sin(idle_angle)) * ARM_LENGTH * 0.85
	draw_line(neck, idle_hand, line_col, LINE_WIDTH * 0.8)

	# ❷ 左腿 + 右腿
	var l_foot := hip + Vector2(-10 + swing * 4, LEG_LENGTH + swing * LEG_LENGTH * 0.25)
	var r_foot := hip + Vector2( 10 - swing * 4, LEG_LENGTH - swing * LEG_LENGTH * 0.25)
	draw_line(hip, l_foot, line_col, LINE_WIDTH)
	draw_line(hip, r_foot, line_col, LINE_WIDTH)

	# ❸ 躯干
	draw_line(neck, hip, line_col, LINE_WIDTH)

	# ❹ 攻击手（身体前方，跟随 ArmPivot 旋转）
	var attack_angle := 0.0
	if arm_pivot:
		attack_angle = arm_pivot.rotation
	var hand := neck + Vector2(cos(attack_angle), sin(attack_angle)) * ARM_LENGTH
	if is_attacking:
		# 出拳：白色 + 加粗
		draw_line(neck, hand, Color.WHITE, LINE_WIDTH * 1.6)
		# 拳头光晕（小圆）
		draw_circle(hand, 4.0, Color(1, 1, 1, 0.5))
	else:
		draw_line(neck, hand, line_col, LINE_WIDTH)

	# ❺ 头（最上层：底色圆 + 深色描边）
	draw_circle(head_center, HEAD_RADIUS + 1.0, DARK)     # 描边
	draw_circle(head_center, HEAD_RADIUS, head_fill)       # 填色
