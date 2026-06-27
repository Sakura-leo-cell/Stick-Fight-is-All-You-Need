extends Node
## 果冻大乱斗 —— 全局可调参数
## 所有物理、渲染、游戏性常量集中管理

# ============================================================
# 粒子网格
# ============================================================
const BASE_COLS: int = 5
const BASE_ROWS: int = 7
const CELL_SIZE: float = 10.0       # 粒子间距 (增大使变形更可见)
const PARTICLE_RADIUS: float = 3.0  # 碰撞半径

# ============================================================
# 弹簧刚度
# ============================================================
const K_STRUCTURAL: float = 300.0   # 结构弹簧 (略软 = 更Q弹)
const K_SHEAR: float = 60.0         # 剪切弹簧
const K_BEND: float = 20.0          # 弯曲弹簧

# 弹簧阻尼
const D_STRUCTURAL: float = 6.0
const D_SHEAR: float = 3.0
const D_BEND: float = 1.5

# ============================================================
# 求解器
# ============================================================
const SOLVER_ITERATIONS: int = 10   # 更多迭代 = 更稳定、更有弹性
const VELOCITY_DAMPING: float = 0.998  # 略多阻尼 = 更快稳定
const PARTICLE_MASS: float = 1.0

# ============================================================
# 物理
# ============================================================
const GRAVITY: float = 1200.0       # 重力 (比默认稍快)
const PRESSURE_STIFFNESS: float = 300.0  # 压力强度 (更高 = 更Q弹)
const TARGET_VOLUME_FACTOR: float = 1.0  # 目标体积系数

# ============================================================
# 蓄力弹射（冲量单位 = px/帧，60fps 下 1 px/帧 = 60 px/s）
# ============================================================
const CHARGE_TIME: float = 1.5      # 蓄满所需秒数
const MAX_LAUNCH_FORCE: float = 30.0    # 满力时每个粒子的冲量 (px/帧，≈ 1800 px/s)
const CHARGE_SQUISH: float = 0.3    # 蓄力最大收缩比例 (30%)
const MIN_DAMAGE_SPEED: float = 3.0     # 造成伤害所需最低碰撞速度 (px/帧)
const DAMAGE_SPEED_RATIO: float = 0.5   # 伤害 = 碰撞速度 / 此值
const RECOIL_DAMAGE_RATIO: float = 0.2  # 攻击者承受的反伤比例

# ============================================================
# 移动（冲量单位 = px/帧）
# ============================================================
const WALK_FORCE: float = 2.0       # 每帧行走冲量 (px/帧)
const MAX_WALK_SPEED: float = 400.0 # 行走速度上限 (px/s，仅用于显示/比较)
const JUMP_IMPULSE: float = -8.0    # 跳跃时对每个粒子的向上冲量 (px/帧，≈ 480 px/s)
const AIR_CONTROL: float = 0.3      # 空中水平控制力倍率

# ============================================================
# 战斗（冲量单位 = px/帧）
# ============================================================
const MAX_HEALTH: int = 100
const KNOCKBACK_HORIZONTAL: float = 12.0   # 受击水平击退 (px/帧)
const KNOCKBACK_VERTICAL: float = -8.0     # 受击垂直击退 (px/帧)
const HITSTUN_DURATION: float = 0.4        # 受击硬直时间
const HIT_FLASH_DURATION: float = 0.15     # 闪白时间
const DENT_DURATION: float = 0.3           # 凹陷持续时间
const DENT_STRENGTH: float = 15.0          # 凹陷深度
const RESPAWN_TIME: float = 1.2            # 重生无敌时间
const DEATH_Y: float = 500.0               # 坠落死亡阈值
const INVULN_AFTER_HIT: float = 0.1        # 受击后短暂无敌，防止连击叠加

# ============================================================
# 果冻-果冻碰撞
# ============================================================
const JELLY_RESTITUTION: float = 0.3       # 果冻间碰撞弹性系数
const JELLY_FRICTION: float = 0.1          # 果冻间摩擦

# ============================================================
# 渲染
# ============================================================
const BODY_COLORS: Dictionary = {
	1: Color(1.0, 0.3, 0.3, 0.85),   # P1 半透明红
	2: Color(0.3, 0.5, 1.0, 0.85),   # P2 半透明蓝
}
const OUTLINE_COLORS: Dictionary = {
	1: Color(0.7, 0.1, 0.1, 1.0),
	2: Color(0.1, 0.3, 0.7, 1.0),
}
const INTERNAL_GRID_COLOR: Color = Color(0.0, 0.0, 0.0, 0.15)
const FLASH_COLOR: Color = Color(1.0, 1.0, 1.0, 0.6)
const OUTLINE_WIDTH: float = 2.0
const EYE_RADIUS: float = 3.0
const PUPIL_RADIUS: float = 1.5
