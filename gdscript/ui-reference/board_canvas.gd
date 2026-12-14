## 通用棋盘自绘控件：纯盘 / 地形对局 / 布阵 / 编辑器复用
## 世界坐标 y 向上，屏幕坐标 y 向下；负责视图变换、拾取、悬停、拖拽与缩放
class_name BoardCanvas
extends Control

signal hover_changed(id: int)
signal clicked(id: int)
signal right_clicked(id: int)

## 外框留白（世界单位）与画布四周预留像素，二者一起参与自适应，保证任何格数下盘面占位一致
const PAD := 0.75
const EDGE_MARGIN := 58.0

var board: Dictionary = {}
var stones: Array = []
var hover_id := -1
var selected_id := -1
var show_labels := true
var show_libs := false
var show_ko_diff := false
var last_move = null

# 覆盖标记（idx -> true）
var forbidden: Dictionary = {}
var no_qi: Dictionary = {}
var scope: Dictionary = {}
var ko_points: Dictionary = {}
# 地形中心点（idx -> {"color": Color, "shape": String}）与受控邻域（idx -> Color）
var center_marks: Dictionary = {}
var point_marks: Dictionary = {}
# 邻点上的编号（编辑器里用来和右侧点集行对应）：idx -> 文本
var point_labels: Dictionary = {}
# 预览用射线箭头（世界坐标）：[{x0,y0,x1,y1,color}]
var arrows: Array = []
# 悬停预览：{id, color, ok}
var ghost: Dictionary = {}
# 棋团情报：{stones: Array, liberties: Array}（元素可以是点序号，也可以是 [x,y] 坐标）
var inspect_group: Dictionary = {}
# 每颗子的棋团气数：idx -> 气数
var lib_counts: Dictionary = {}

var _scale := 1.0
var _ox := 0.0
var _oy := 0.0
var _fit_scale := 1.0
var _fit_w := -1.0
var _fit_h := -1.0
var _drag = null
var _id_by_xy: Dictionary = {}

func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP

static func color_of(hex: String, fallback: Color = Color("#7b7163")) -> Color:
	var c := fallback
	if Color.from_string(hex, c) == c and not hex.begins_with("#"):
		return fallback
	return Color.from_string(hex, c)

var FONT: FontFile = UiKit.font()

func setup(geom: Dictionary) -> void:
	board = geom
	stones.clear()
	_id_by_xy.clear()
	for i in range(geom["points"].size()):
		stones.append(0)
		var p: Dictionary = geom["points"][i]
		var px: float = p["x"]
		var py: float = p["y"]
		if absf(px - roundf(px)) < 0.001 and absf(py - roundf(py)) < 0.001:
			_id_by_xy[str(int(roundf(px))) + "," + str(int(roundf(py)))] = i
	hover_id = -1
	selected_id = -1
	forbidden.clear()
	no_qi.clear()
	scope.clear()
	ko_points.clear()
	center_marks.clear()
	point_marks.clear()
	point_labels.clear()
	arrows.clear()
	ghost.clear()
	inspect_group.clear()
	lib_counts.clear()
	last_move = null
	_fit_w = -1.0
	_fit_h = -1.0
	fit_view()
	queue_redraw()

## 允许外部传点序号或 [x,y] 坐标，统一转成点序号，避免两套规则各写一套标记逻辑
func stone_ids(list: Array) -> Array:
	var out: Array = []
	for v in list:
		if typeof(v) == TYPE_INT:
			if v >= 0 and v < stones.size():
				out.append(int(v))
		elif typeof(v) == TYPE_ARRAY and v.size() >= 2:
			var key := str(int(round(float(v[0])))) + "," + str(int(round(float(v[1]))))
			if _id_by_xy.has(key):
				out.append(int(_id_by_xy[key]))
		elif typeof(v) == TYPE_VECTOR2I or typeof(v) == TYPE_VECTOR2:
			var key2 := str(int(round(v.x))) + "," + str(int(round(v.y)))
			if _id_by_xy.has(key2):
				out.append(int(_id_by_xy[key2]))
	return out

func group_view(g: Dictionary) -> Dictionary:
	return {
		"stones": stone_ids(g.get("stones", [])),
		"liberties": stone_ids(g.get("liberties", [])),
	}

func fit_view() -> void:
	if board.is_empty():
		return
	var w: float = size.x
	var h: float = size.y
	if w < 40.0 or h < 40.0:
		return
	var pts: Array = board["points"]
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	for p in pts:
		min_x = minf(min_x, p["x"])
		max_x = maxf(max_x, p["x"])
		min_y = minf(min_y, p["y"])
		max_y = maxf(max_y, p["y"])
	# 关键：把外框留白算进可缩范围，否则小盘会按棋盘跨度放大后再被 0.75 格外框撑爆画布
	var bw: float = maxf(max_x - min_x, 1e-6) + PAD * 2.0
	var bh: float = maxf(max_y - min_y, 1e-6) + PAD * 2.0
	# 边距按画布尺寸收缩，缩略图这种小画布不会被固定留白挤扁
	var margin: float = clampf(minf(w, h) * 0.07, 10.0, EDGE_MARGIN)
	var avail_w: float = maxf(w - margin * 2.0, 24.0)
	var avail_h: float = maxf(h - margin * 2.0, 24.0)
	_scale = minf(avail_w / bw, avail_h / bh)
	_scale = maxf(_scale, 1.0)
	_fit_scale = _scale
	_ox = w / 2.0 - (min_x + max_x) / 2.0 * _scale
	_oy = h / 2.0 + (min_y + max_y) / 2.0 * _scale
	_fit_w = w
	_fit_h = h
	queue_redraw()

func _ensure_fit() -> void:
	if board.is_empty():
		return
	if absf(size.x - _fit_w) > 1.0 or absf(size.y - _fit_h) > 1.0:
		fit_view()

func _to_screen(x: float, y: float) -> Vector2:
	return Vector2(_ox + x * _scale, _oy - y * _scale)

func _to_world(pos: Vector2) -> Vector2:
	return Vector2((pos.x - _ox) / _scale, (_oy - pos.y) / _scale)

func _pick(px: float, py: float) -> int:
	if board.is_empty():
		return -1
	var w := _to_world(Vector2(px, py))
	var best := -1
	var best_d := INF
	for p in board["points"]:
		var d: float = (p["x"] - w.x) * (p["x"] - w.x) + (p["y"] - w.y) * (p["y"] - w.y)
		if d < best_d:
			best_d = d
			best = p["id"]
	var r: float = maxf(0.46, 7.0 / _scale)
	return best if best_d <= r * r else -1

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		if _drag != null:
			var dx: float = m.position.x - _drag["x"]
			var dy: float = m.position.y - _drag["y"]
			if not _drag["moved"] and Vector2(dx, dy).length() > 5.0:
				_drag["moved"] = true
			if _drag["moved"]:
				_ox = _drag["ox"] + dx
				_oy = _drag["oy"] + dy
				queue_redraw()
			return
		var id := _pick(m.position.x, m.position.y)
		if id != hover_id:
			hover_id = id
			hover_changed.emit(id)
			queue_redraw()
	elif event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_WHEEL_UP and b.pressed:
			_zoom_at(b.position, 1.12)
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN and b.pressed:
			_zoom_at(b.position, 0.89)
		elif b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_drag = {"x": b.position.x, "y": b.position.y, "ox": _ox, "oy": _oy, "moved": false}
			else:
				var was_drag: bool = _drag != null and _drag["moved"]
				_drag = null
				if not was_drag:
					var id := _pick(b.position.x, b.position.y)
					if id >= 0:
						clicked.emit(id)
		elif b.button_index == MOUSE_BUTTON_RIGHT and not b.pressed:
			var id := _pick(b.position.x, b.position.y)
			if id >= 0:
				right_clicked.emit(id)

func _zoom_at(pos: Vector2, factor: float) -> void:
	var w := _to_world(pos)
	_scale = clampf(_scale * factor, maxf(_fit_scale * 0.75, 2.0), 220.0)
	_ox = pos.x - w.x * _scale
	_oy = pos.y + w.y * _scale
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		fit_view()

func _draw() -> void:
	if board.is_empty():
		return
	_ensure_fit()
	var s := _scale
	var stone_r: float = maxf(0.46 * s, 2.0)
	var line_w: float = clampf(0.035 * s, 0.8, 1.9)
	# 正方形棋盘内部统一用细线，仅外框保留加粗
	if board["type"] == "square":
		line_w = 1.0

	# 盘面底 + 外框
	var pts: Array = board["points"]
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	for p in pts:
		min_x = minf(min_x, p["x"])
		max_x = maxf(max_x, p["x"])
		min_y = minf(min_y, p["y"])
		max_y = maxf(max_y, p["y"])
	var tl := _to_screen(min_x - PAD, max_y + PAD)
	var br := _to_screen(max_x + PAD, min_y - PAD)
	var rect := Rect2(tl, br - tl)
	draw_rect(rect, UiKit.BOARD_BG)
	draw_rect(rect, UiKit.BOARD_FRAME, false, 2.0)

	# 地形作用域（底色，先画）
	for idx in scope:
		var p: Dictionary = pts[idx]
		draw_circle(_to_screen(p["x"], p["y"]), stone_r * 0.85, Color(0.18, 0.42, 0.37, 0.14))

	# 邻接线
	for e in board["edges"]:
		var p: Dictionary = pts[e[0]]
		var q: Dictionary = pts[e[1]]
		draw_line(_to_screen(p["x"], p["y"]), _to_screen(q["x"], q["y"]), Color(0.30, 0.26, 0.18, 0.55), line_w)

	# 分区线 / 引导线
	if board.get("spokes", []).size() > 0:
		for e in board["spokes"]:
			var p: Dictionary = pts[e[0]]
			var q: Dictionary = pts[e[1]]
			draw_line(_to_screen(p["x"], p["y"]), _to_screen(q["x"], q["y"]), Color(0.33, 0.26, 0.16, 0.6), clampf(0.10 * s, 2.0, 3.6))
	elif board.get("guides", []).size() > 0:
		for g in board["guides"]:
			draw_line(_to_screen(g["x0"], g["y0"]), _to_screen(g["x1"], g["y1"]), Color(0.33, 0.26, 0.16, 0.5), clampf(0.09 * s, 1.9, 3.0))

	# 正方形外框加粗 + 星位
	if board["type"] == "square":
		var n: int = board["size"]
		var c0: Dictionary = pts[0]
		var c1: Dictionary = pts[n - 1]
		var c2: Dictionary = pts[(n - 1) * n]
		var c3: Dictionary = pts[n * n - 1]
		var a := _to_screen(c0["x"], c0["y"])
		var b2 := _to_screen(c1["x"], c1["y"])
		var c := _to_screen(c2["x"], c2["y"])
		var d := _to_screen(c3["x"], c3["y"])
		var fr := Rect2(Vector2(minf(a.x, c.x), minf(a.y, b2.y)), Vector2(absf(b2.x - a.x), absf(c.y - a.y)))
		draw_rect(fr, Color(0.24, 0.20, 0.13, 0.8), false, clampf(0.06 * s, 1.6, 3.0))
		for st in _star_points(n):
			var sp: Dictionary = pts[st]
			draw_circle(_to_screen(sp["x"], sp["y"]), clampf(s * 0.09, 2.0, 4.5), Color(0.20, 0.17, 0.11, 0.9))

	# 坐标标签
	if show_labels and s > 7.0:
		_draw_labels(stone_r)

	# 中心标记
	_draw_center_marks(s)

	# 禁着 / 不供气 / 劫 标记
	_draw_marks(stone_r)

	# 棋团气（悬停高亮：己方棋团描边 + 气点）
	if not inspect_group.is_empty():
		var ins_stones: Array = stone_ids(inspect_group.get("stones", []))
		var ins_libs: Array = stone_ids(inspect_group.get("liberties", []))
		for sid in ins_stones:
			var p: Dictionary = pts[sid]
			draw_arc(_to_screen(p["x"], p["y"]), stone_r + 2.5, 0, TAU, 32, Color(0.79, 0.63, 0.15, 0.95), maxf(1.4, s * 0.035))
		for lid in ins_libs:
			var lp: Dictionary = pts[lid]
			draw_circle(_to_screen(lp["x"], lp["y"]), maxf(2.4, stone_r * 0.4), Color(0.79, 0.63, 0.15, 0.9))

	# 棋子
	for i in range(stones.size()):
		var cval: int = stones[i]
		if cval == 0:
			continue
		var p: Dictionary = pts[i]
		_draw_stone(_to_screen(p["x"], p["y"]), stone_r, cval)

	# 气数（每颗子的棋团气数）
	if show_libs and not lib_counts.is_empty():
		var fs: int = int(clampf(s * 0.42, 9.0, 18.0))
		for i in lib_counts:
			if i < 0 or i >= stones.size() or stones[i] == 0:
				continue
			var p: Dictionary = pts[i]
			var pos := _to_screen(p["x"], p["y"])
			var txt := str(lib_counts[i])
			var col := Color(1, 1, 1, 0.92) if stones[i] == 1 else Color(0.18, 0.15, 0.11, 0.85)
			var tw := FONT.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(FONT, Vector2(pos.x - tw * 0.5, pos.y + fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

	# 最后一手
	if last_move != null:
		var lp: Dictionary = pts[last_move["x"]]
		var col := Color(0.79, 0.63, 0.15, 1.0) if last_move["color"] == 1 else Color(0.70, 0.23, 0.23, 1.0)
		var lc := _to_screen(lp["x"], lp["y"])
		draw_arc(lc, stone_r * 0.45, 0, TAU, 20, col, maxf(1.4, stone_r * 0.14))

	# 悬停预览
	if hover_id >= 0 and hover_id < stones.size() and stones[hover_id] == 0 and not ghost.is_empty():
		var p: Dictionary = pts[hover_id]
		var ok: bool = ghost.get("ok", true)
		var hc := _to_screen(p["x"], p["y"])
		var border := Color(0.18, 0.42, 0.37, 0.95) if ok else Color(0.70, 0.23, 0.23, 0.95)
		if bool(ghost.get("template", false)):
			var gcol := Color(str(ghost.get("color", "#ffffff")))
			var n: int = int(board.get("size", 19))
			# 射线预览
			for dir_key in ghost.get("rays", []):
				if not TerrainCore.DIRECTIONS.has(str(dir_key)):
					continue
				var dv: Array = TerrainCore.DIRECTIONS[str(dir_key)]
				var k := 1
				var last := hc
				while true:
					var nx := int(p["c"]) + int(dv[0]) * k
					var ny := int(p["r"]) + int(dv[1]) * k
					if nx < 0 or ny < 0 or nx >= n or ny >= n:
						break
					last = _to_screen(float(nx), float(-ny))
					k += 1
				if last != hc:
					_draw_dashed(hc, last, Color(gcol.r, gcol.g, gcol.b, 0.55), maxf(1.2, stone_r * 0.10), stone_r * 0.34, stone_r * 0.24)
			# 邻点预览：模板色小点 + 白边
			for gp in ghost.get("points", []):
				var nx2 := int(p["c"]) + int(gp.get("dx", 0))
				var ny2 := int(p["r"]) + int(gp.get("dy", 0))
				if nx2 < 0 or ny2 < 0 or nx2 >= n or ny2 >= n:
					continue
				var np := _to_screen(float(nx2), float(-ny2))
				draw_circle(np, stone_r * 0.26, Color(gcol.r, gcol.g, gcol.b, 0.92))
				draw_arc(np, stone_r * 0.26, 0, TAU, 20, Color(1, 1, 1, 0.75), maxf(1.0, stone_r * 0.07))
			# 中心标记按模板图形绘制
			var gcol2 := Color(str(ghost.get("color2", ghost.get("color", "#ffffff"))))
			_draw_marker_shape(hc, stone_r * 0.62, gcol, str(ghost.get("marker", "dot")), 0.95, gcol2)
			draw_arc(hc, stone_r + 3.0, 0, TAU, 32, border, 2.0)
		else:
			_draw_stone(hc, stone_r, ghost.get("color", 1), 0.5)
			draw_arc(hc, stone_r + 3.0, 0, TAU, 32, border, 2.0)

func _star_points(n: int) -> Array:
	if n < 9 or n % 2 == 0:
		return []
	var coords: Array = []
	if n == 9:
		coords = [2, 4, 6]
	else:
		coords = [3, (n - 1) / 2, n - 4]
	var out: Array = []
	for r in coords:
		for c in coords:
			out.append(r * n + c)
	return out

func _draw_labels(stone_r: float) -> void:
	var n: int = board["size"]
	var fs: int = int(clampf(_scale * 0.34, 9.0, 13.0))
	var col := Color(0.24, 0.21, 0.15, 0.7)
	if board["type"] == "square":
		if _scale < 16.0:
			return
		for c in range(n):
			var p: Dictionary = board["points"][c]
			var label: String = _strip_row(p["label"])
			var pos := _to_screen(p["x"], p["y"])
			draw_string(FONT, Vector2(pos.x - fs * 0.4, pos.y - stone_r - 8), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		for r in range(n):
			var p: Dictionary = board["points"][r * n]
			var pos := _to_screen(p["x"], p["y"])
			draw_string(FONT, Vector2(pos.x - stone_r - 10 - fs * 0.7, pos.y + fs * 0.35), str(r), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	else:
		# 三角 / 六边每个顶点都有标签，格子太小时会糊成一片，宁可不画
		if _scale < 26.0:
			return
		for p in board["points"]:
			var pos := _to_screen(p["x"], p["y"])
			draw_string(FONT, Vector2(pos.x - fs, pos.y - stone_r - 6), p["label"], HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs * 0.85), Color(0.24, 0.21, 0.15, 0.55))

static func _strip_row(label: String) -> String:
	var out := ""
	for ch in label:
		if ch.is_valid_int():
			break
		out += ch
	return out

func _draw_center_marks(s: float) -> void:
	var n: int = board["size"]
	match board["type"]:
		"square":
			if n % 2 == 1:
				var c := (n - 1) / 2
				var p: Dictionary = board["points"][c * n + c]
				draw_circle(_to_screen(p["x"], p["y"]), clampf(s * 0.12, 2.4, 5.5), Color(0.16, 0.14, 0.10, 0.9))
			else:
				var c0 := n / 2 - 1
				var a: Dictionary = board["points"][c0 * n + c0]
				var d: Dictionary = board["points"][(c0 + 1) * n + (c0 + 1)]
				var pa := _to_screen(a["x"], a["y"])
				var pd := _to_screen(d["x"], d["y"])
				var w: float = absf(pd.x - pa.x)
				var h: float = absf(pd.y - pa.y)
				var center := (pa + pd) * 0.5
				var star_r: float = maxf(2.6, minf(w, h) * 0.30)
				_draw_marker_shape(center, star_r, Color(0.16, 0.14, 0.10, 0.9), "star5", 1.0)
		"triangle":
			var p: Dictionary = board["points"][0]
			draw_circle(_to_screen(p["x"], p["y"]), clampf(s * 0.12, 2.4, 5.5), Color(0.16, 0.14, 0.10, 0.9))

func _draw_marks(stone_r: float) -> void:
	var pts: Array = board["points"]
	# 内置山的渐变上三角是独立艺术标记：不再叠加永禁着红环和不供气蓝环，避免挡住山体
	var art_centers := {}
	for idx in center_marks:
		var art_mark: Dictionary = center_marks[idx]
		if str(art_mark.get("shape", "dot")) == "mountain":
			art_centers[idx] = true
	for idx in point_marks:
		if point_labels.has(idx):
			continue
		var p: Dictionary = pts[idx]
		var c := _to_screen(p["x"], p["y"])
		var col: Color = point_marks[idx]
		var rad := maxf(stone_r * 0.30, 2.4)
		draw_circle(c, rad, Color(col.r, col.g, col.b, 0.80))
		# 近白色（多个禁入条件重叠）需要描边才看得见
		if col.get_luminance() > 0.8:
			draw_arc(c, rad + 0.6, 0.0, TAU, 24, Color(0.16, 0.15, 0.13, 0.6), 1.0, true)
	# 编号优先：有编号的点只画编号，方便和配置栏逐条对应
	if not point_labels.is_empty():
		var lfs: int = int(clampf(stone_r * 0.85, 9.0, 15.0))
		for idx in point_labels:
			var p2: Dictionary = pts[idx]
			var pos := _to_screen(p2["x"], p2["y"])
			var txt := str(point_labels[idx])
			var tw := FONT.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x
			draw_circle(pos, lfs * 0.72, Color(0.97, 0.96, 0.94, 0.92))
			draw_string(FONT, Vector2(pos.x - tw * 0.5, pos.y + lfs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, UiKit.INK)
	for a in arrows:
		var p0 := _to_screen(a["x0"], a["y0"])
		var p1 := _to_screen(a["x1"], a["y1"])
		var ac := Color(a["color"], 0.72)
		if a.get("dash", false):
			_draw_dashed(p0, p1, ac, 2.0)
		else:
			draw_line(p0, p1, ac, 2.0)
		var d := p1 - p0
		if d.length() > 1.0:
			var dir := d.normalized()
			var normal := Vector2(-dir.y, dir.x)
			var head := minf(d.length() * 0.4, 11.0)
			draw_line(p1, p1 - dir * head + normal * head * 0.45, ac, 2.0)
			draw_line(p1, p1 - dir * head - normal * head * 0.45, ac, 2.0)
		var txt := str(a.get("label", ""))
		if txt != "":
			var fs: int = int(clampf(stone_r * 0.62, 10.0, 14.0))
			var off := Vector2(6, -6)
			draw_string(FONT, p1 + off, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(a["color"], 0.95))
	for idx in center_marks:
		var p: Dictionary = pts[idx]
		var m: Dictionary = center_marks[idx]
		var c := _to_screen(p["x"], p["y"])
		var col2: Color = m.get("color2", m["color"])
		_draw_marker_shape(c, stone_r * 0.62, m["color"], str(m.get("shape", "dot")), 1.0, col2)
	for idx in forbidden:
		var p: Dictionary = pts[idx]
		var c := _to_screen(p["x"], p["y"])
		if art_centers.has(idx):
			continue
		if center_marks.has(idx):
			# 其它中心标记与永禁着重叠时，用细红环提示而不遮住标记
			draw_arc(c, stone_r * 0.84, 0, TAU, 32, Color(0.70, 0.23, 0.23, 0.75), maxf(1.2, stone_r * 0.10))
			continue
		var r := stone_r * 0.55
		draw_circle(c, r, Color(0.70, 0.23, 0.23, 0.9))
		draw_line(c + Vector2(-r * 0.5, -r * 0.5), c + Vector2(r * 0.5, r * 0.5), Color(1, 1, 1, 0.9), 1.6)
		draw_line(c + Vector2(-r * 0.5, r * 0.5), c + Vector2(r * 0.5, -r * 0.5), Color(1, 1, 1, 0.9), 1.6)
	for idx in no_qi:
		if art_centers.has(idx):
			continue
		var p: Dictionary = pts[idx]
		var c := _to_screen(p["x"], p["y"])
		draw_arc(c, stone_r * 0.6, 0, TAU, 24, Color(0.25, 0.44, 0.66, 0.9), 1.8)
		draw_circle(c, stone_r * 0.18, Color(0.25, 0.44, 0.66, 0.9))
	if show_ko_diff:
		for idx in ko_points:
			var p: Dictionary = pts[idx]
			draw_arc(_to_screen(p["x"], p["y"]), maxf(stone_r * 0.9, 5.0), 0, TAU, 24, Color(0.79, 0.63, 0.15, 0.95), 1.8)

func _draw_dashed(p0: Vector2, p1: Vector2, col: Color, width: float, dash: float = 7.0, gap: float = 5.0) -> void:
	var d := p1 - p0
	var total := d.length()
	if total < 0.5:
		return
	var dir := d / total
	var t := 0.0
	while t < total:
		var e: float = minf(t + dash, total)
		draw_line(p0 + dir * t, p0 + dir * e, col, width)
		t = e + gap

func _draw_marker_shape(c: Vector2, r: float, col: Color, shape: String, alpha: float, col2: Color = Color.TRANSPARENT) -> void:
	MarkerShapes.paint(self, c, r, col, shape, alpha, col2)

func _draw_stone(center: Vector2, r: float, color: int, alpha: float = 1.0) -> void:
	# 投影
	draw_circle(center + Vector2(r * 0.10, r * 0.16), r * 1.02, Color(0.20, 0.16, 0.10, 0.20 * alpha))
	if color == 1:
		draw_circle(center, r, Color(0.15, 0.17, 0.20, alpha))
		draw_circle(center + Vector2(-r * 0.30, -r * 0.34), r * 0.42, Color(1, 1, 1, 0.16 * alpha))
		draw_arc(center, r, 0, TAU, 32, Color(0, 0, 0, 0.5 * alpha), 1.0)
	else:
		draw_circle(center, r, Color(0.97, 0.96, 0.94, alpha))
		draw_circle(center + Vector2(-r * 0.30, -r * 0.34), r * 0.40, Color(1, 1, 1, 0.75 * alpha))
		draw_arc(center, r, 0, TAU, 32, Color(0.35, 0.31, 0.24, 0.55 * alpha), 1.0)
