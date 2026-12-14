## 地形标记形状绘制：棋盘中心标记与编辑器图形选择器共用同一套画法
class_name MarkerShapes
extends RefCounted

## 内置「山」用上三角，半径比玩家可选的「上三角」大 28%，在盘上更醒目
const MOUNTAIN_SCALE := 1.28

static func paint(host: CanvasItem, c: Vector2, r: float, col: Color, shape: String, alpha: float = 1.0, col2: Color = Color.TRANSPARENT) -> void:
	var cc := Color(col, col.a * alpha)
	var w: float = maxf(1.6, r * 0.22)
	match shape:
		"ring":
			host.draw_arc(c, r, 0, TAU, 28, cc, w)
			host.draw_circle(c, r * 0.22, cc)
		"double_ring":
			host.draw_arc(c, r, 0, TAU, 28, cc, w)
			host.draw_arc(c, r * 0.62, 0, TAU, 24, cc, w)
		"bullseye":
			host.draw_arc(c, r, 0, TAU, 28, cc, w)
			host.draw_arc(c, r * 0.55, 0, TAU, 22, cc, w)
			host.draw_circle(c, r * 0.16, cc)
		"square":
			host.draw_rect(Rect2(c - Vector2(r, r), Vector2(2 * r, 2 * r)), cc, true)
		"square_ring":
			host.draw_rect(Rect2(c - Vector2(r, r), Vector2(2 * r, 2 * r)), cc, false, w)
		"diamond":
			host.draw_colored_polygon(_regular_poly(c, r, 4, -PI / 2.0), cc)
		"diamond_ring":
			_poly_outline(host, _regular_poly(c, r, 4, -PI / 2.0), cc, w)
		"triangle":
			host.draw_colored_polygon(_regular_poly(c, r, 3, -PI / 2.0), cc)
		"triangle_ring":
			_poly_outline(host, _regular_poly(c, r, 3, -PI / 2.0), cc, w)
		"triangle_down":
			host.draw_colored_polygon(_regular_poly(c, r, 3, PI / 2.0), cc)
		"mountain":
			# 内置山：实心上三角，上石青下石绿；比玩家可选的上三角大一圈
			var tri := _regular_poly(c, r * MOUNTAIN_SCALE, 3, -PI / 2.0)
			var bottom := Color(col2, col2.a * alpha) if col2.a > 0.001 else cc
			if bottom.is_equal_approx(cc):
				host.draw_colored_polygon(tri, cc)
			else:
				host.draw_polygon(tri, PackedColorArray([cc, bottom, bottom]))
		"star4":
			host.draw_colored_polygon(_star_poly(c, r, 4, 0.36), cc)
		"star5":
			host.draw_colored_polygon(_star_poly(c, r, 5, 0.45), cc)
		"star6":
			host.draw_colored_polygon(_star_poly(c, r, 6, 0.55), cc)
		"cross":
			host.draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), cc, w)
			host.draw_line(c + Vector2(0, -r), c + Vector2(0, r), cc, w)
		"x":
			var d := r * 0.78
			host.draw_line(c + Vector2(-d, -d), c + Vector2(d, d), cc, w)
			host.draw_line(c + Vector2(-d, d), c + Vector2(d, -d), cc, w)
		"asterisk":
			for i in range(4):
				var a := PI * float(i) / 4.0
				var v := Vector2(cos(a), sin(a)) * r
				host.draw_line(c - v, c + v, cc, w)
		"chevron":
			var pts := PackedVector2Array([c + Vector2(-r * 0.85, r * 0.45), c + Vector2(0, -r * 0.55), c + Vector2(r * 0.85, r * 0.45)])
			if col2.a > 0.001:
				# 上石青、下石绿：山形两端取绿色，峰顶取青色
				var bottom := Color(col2, col2.a * alpha)
				host.draw_polyline_colors(pts, PackedColorArray([bottom, cc, bottom]), maxf(1.8, r * 0.30), true)
			else:
				host.draw_polyline(pts, cc, w, true)
		"bar_h":
			host.draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), cc, maxf(2.0, r * 0.34))
		"bar_v":
			host.draw_line(c + Vector2(0, -r), c + Vector2(0, r), cc, maxf(2.0, r * 0.34))
		"bar_diag":
			host.draw_line(c + Vector2(-r * 0.72, r * 0.72), c + Vector2(r * 0.72, -r * 0.72), cc, maxf(2.0, r * 0.34))
		"hash":
			for o in [-r * 0.42, r * 0.42]:
				host.draw_line(c + Vector2(-r, o), c + Vector2(r, o), cc, w)
				host.draw_line(c + Vector2(o, -r), c + Vector2(o, r), cc, w)
		"dot_square":
			host.draw_rect(Rect2(c - Vector2(r, r), Vector2(2 * r, 2 * r)), cc, false, w)
			host.draw_circle(c, r * 0.26, cc)
		"dot_triangle":
			_poly_outline(host, _regular_poly(c, r, 3, -PI / 2.0), cc, w)
			host.draw_circle(c, r * 0.24, cc)
		"circle_cross":
			host.draw_arc(c, r, 0, TAU, 28, cc, w)
			host.draw_line(c + Vector2(-r * 0.55, 0), c + Vector2(r * 0.55, 0), cc, w)
			host.draw_line(c + Vector2(0, -r * 0.55), c + Vector2(0, r * 0.55), cc, w)
		_:
			host.draw_circle(c, r, cc)

static func _regular_poly(c: Vector2, r: float, sides: int, rot: float = -PI / 2.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(sides):
		var a: float = rot + TAU * float(i) / float(sides)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts

static func _star_poly(c: Vector2, r: float, spikes: int, inner: float, rot: float = -PI / 2.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(spikes * 2):
		var a: float = rot + PI * float(i) / float(spikes)
		var rr: float = r if i % 2 == 0 else r * inner
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	return pts

static func _poly_outline(host: CanvasItem, pts: PackedVector2Array, col: Color, width: float) -> void:
	var closed := pts.duplicate()
	closed.append(pts[0])
	host.draw_polyline(closed, col, width, true)
