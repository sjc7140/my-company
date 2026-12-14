extends SceneTree
## T7.4 像素占位图生成器（一次性工具）：生成 assets/pixel/ 下的统一风格占位图。
## 运行：godot --headless --path game -s res://tools/gen_pixel_art.gd

const OUT := "res://assets/pixel"
const S := 8  # 8x8 像素画布，放大 4 倍输出 32x32

const PALETTE := {
	"bg": Color(0.16, 0.18, 0.22), "fg": Color(0.92, 0.92, 0.95),
	"gold": Color(0.95, 0.78, 0.30), "green": Color(0.30, 0.78, 0.44),
	"red": Color(0.88, 0.32, 0.32), "blue": Color(0.35, 0.62, 0.92),
	"purple": Color(0.66, 0.45, 0.86), "skin": Color(0.92, 0.76, 0.60),
}


func _process(_d: float) -> bool:
	_mkdir()
	# 顶栏图标：现金（金圆环）、知名度（蓝星）、声誉（绿盾）、风评（紫条）、父亲（棕剪影）
	_icon("icon_cash", ["gold"], _ring)
	_icon("icon_fame", ["blue"], _star)
	_icon("icon_rep", ["green"], _shield)
	_icon("icon_corp", ["purple"], _bars)
	_icon("icon_father", ["skin", "bg"], _father)
	# 实体占位：员工（人形）、项目（软盘）、办公室（建筑）
	_icon("placeholder_employee", ["skin", "blue"], _person)
	_icon("placeholder_project", ["green", "bg"], _disk)
	_icon("placeholder_office", ["gold", "bg"], _building)
	_icon("logo", ["gold", "green", "blue"], _logo)
	print("OK: 像素占位图已生成到 " + OUT)
	quit(0)
	return true


func _mkdir() -> void:
	var da := DirAccess.open("res://")
	da.make_dir_recursive("assets/pixel")


## 按 8x8 图案矩阵绘制并放大 4 倍输出。
func _icon(name: String, colors: Array, painter: Callable) -> void:
	var pattern: Array = painter.call()
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	for y in S:
		for x in S:
			var c: Color = colors[0]
			var v: int = int(pattern[y * S + x])
			if v >= 0 and v < colors.size():
				c = colors[v]
			img.set_pixel(x, y, c)
	var big := Image.create(S * 4, S * 4, false, Image.FORMAT_RGBA8)
	for y in S * 4:
		for x in S * 4:
			big.set_pixel(x, y, img.get_pixel(int(x / 4), int(y / 4)))
	big.save_png(OUT + "/" + name + ".png")


# ---- 8x8 图案（-1 = 透明/背景） ----
func _ring() -> Array:
	var p: Array = []
	for i in 64:
		p.append(-1)
	for y in 8:
		for x in 8:
			var d := sqrt(pow(float(x - 3.5), 2.0) + pow(float(y - 3.5), 2.0))
			if d > 2.2 and d < 3.4:
				p[y * 8 + x] = 0
	return p


func _star() -> Array:
	var p: Array = []
	for i in 64:
		p.append(-1)
	var pts := [[3, 0], [4, 0], [2, 2], [3, 2], [4, 2], [5, 2], [1, 4], [2, 4], [3, 4], [4, 4], [5, 4], [6, 4],
		[0, 6], [1, 6], [2, 6], [3, 6], [4, 6], [5, 6], [6, 6], [7, 6], [2, 7], [3, 7], [4, 7], [5, 7]]
	for r in pts:
		p[r[1] * 8 + r[0]] = 0
	return p


func _shield() -> Array:
	var p: Array = []
	for i in 64:
		p.append(-1)
	for x in 8:
		p[2 * 8 + x] = 0
		p[3 * 8 + x] = 0
	for x in range(1, 7):
		p[4 * 8 + x] = 0
		p[5 * 8 + x] = 0
	for x in range(2, 6):
		p[6 * 8 + x] = 0
		p[7 * 8 + x] = 0
	return p


func _bars() -> Array:
	var p: Array = []
	for i in 64:
		p.append(-1)
	for x in range(1, 7):
		p[2 * 8 + x] = 0
		p[4 * 8 + x] = 0
		p[6 * 8 + x] = 0
	return p


func _father() -> Array:
	var p: Array = []
	for i in 64:
		p.append(-1)
	var head := [[3, 1], [4, 1], [2, 2], [3, 2], [4, 2], [5, 2]]
	var body := [[2, 4], [3, 4], [4, 4], [5, 4], [2, 5], [3, 5], [4, 5], [5, 5], [3, 6], [4, 6]]
	for r in head:
		p[r[1] * 8 + r[0]] = 0
	for r in body:
		p[r[1] * 8 + r[0]] = 0
	return p


func _person() -> Array:
	var p: Array = []
	for i in 64:
		p.append(-1)
	var head := [[3, 0], [4, 0], [2, 1], [3, 1], [4, 1], [5, 1]]
	var body := [[2, 3], [3, 3], [4, 3], [5, 3], [2, 4], [3, 4], [4, 4], [5, 4], [2, 5], [3, 5], [4, 5], [5, 5]]
	for r in head:
		p[r[1] * 8 + r[0]] = 0
	for r in body:
		p[r[1] * 8 + r[0]] = 1
	return p


func _disk() -> Array:
	var p: Array = []
	for i in 64:
		p.append(-1)
	for y in range(2, 6):
		for x in range(1, 7):
			p[y * 8 + x] = 0
	for x in range(2, 6):
		p[6 * 8 + x] = 0
	for x in range(3, 5):
		p[1 * 8 + x] = 0
	return p


func _building() -> Array:
	var p: Array = []
	for i in 64:
		p.append(-1)
	for y in range(2, 7):
		for x in range(1, 7):
			p[y * 8 + x] = 0
	for x in [2, 5]:
		p[1 * 8 + x] = 0
	for x in range(2, 5):
		p[4 * 8 + x] = 1
	return p


func _logo() -> Array:
	var p: Array = []
	for i in 64:
		p.append(-1)
	var pts := [[3, 0], [4, 0], [2, 1], [3, 1], [4, 1], [5, 1], [1, 2], [2, 2], [3, 2], [4, 2], [5, 2], [6, 2],
		[0, 3], [1, 3], [2, 3], [3, 3], [4, 3], [5, 3], [6, 3], [7, 3], [1, 4], [2, 4], [3, 4], [4, 4], [5, 4], [6, 4]]
	for i in range(len(pts)):
		p[pts[i][1] * 8 + pts[i][0]] = i % 3
	return p
