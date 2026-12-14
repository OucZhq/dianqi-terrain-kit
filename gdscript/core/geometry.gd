## 棋盘几何生成（移植自 自定义棋盘_demo_v1.0 引擎段）
## 正方形 3~49（4 邻接）；三角形 2~28 层（6 邻接）；六边形 1~19 层（3 邻接）
class_name BoardGeometry
extends RefCounted

const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvw"
const SECTORS := "ABCDEF"
const SQ3 := sqrt(3.0)

static func clamp_int(v: int, a: int, b: int) -> int:
	return int(round(clampf(float(v), float(a), float(b))))

static func min2(a: int, b: int) -> int:
	return min(a, b)

static func min4(a: int, b: int, c: int, d: int) -> int:
	return min(min(a, b), min(c, d))

static func maxi(a: int, b: int) -> int:
	return max(a, b)

static func absi(v: int) -> int:
	return abs(v)

# ---------------- 正方形（4 邻接，交叉点） ----------------
static func build_square(n: int) -> Dictionary:
	n = clamp_int(n, 3, 49)
	var pts: Array = []
	var edges: Array = []
	for r in range(n):
		for c in range(n):
			var id := r * n + c
			pts.append({
				"id": id, "x": float(c), "y": float(-r),
				"c": c, "r": r,
				"ring": min4(c, r, n - 1 - c, n - 1 - r),
				"label": LETTERS[c] + str(r),
			})
			if c > 0:
				edges.append([id - 1, id])
			if r > 0:
				edges.append([id - n, id])
	return {"type": "square", "size": n, "points": pts, "edges": edges, "unit": 1.0}

# ---------------- 三角形（三角网格，六邻接） ----------------
static func build_triangle(L: int) -> Dictionary:
	L = clamp_int(L, 2, 28)
	var U: Array = [[1, 0], [0, 1], [-1, 1], [-1, 0], [0, -1], [1, -1]]
	var pts: Array = []
	var map := {}
	pts.append({"id": 0, "m": 0, "n": 0, "x": 0.0, "y": 0.0, "ring": 0,
		"sector": null, "index": null, "label": "000"})
	map["0,0"] = 0
	for r in range(1, L + 1):
		for s in range(6):
			var a: Array = U[s]
			var b: Array = U[(s + 1) % 6]
			for i in range(r):
				var m: int = r * int(a[0]) + i * (int(b[0]) - int(a[0]))
				var nn: int = r * int(a[1]) + i * (int(b[1]) - int(a[1]))
				var id := pts.size()
				pts.append({
					"id": id, "m": m, "n": nn,
					"x": m + nn * 0.5, "y": nn * SQ3 / 2.0,
					"ring": r, "sector": s, "index": i,
					"label": str(r) + SECTORS[s] + str(i),
				})
				map[str(m) + "," + str(nn)] = id
	var edges: Array = []
	var seen := {}
	for p in pts:
		for d in U:
			var q = map.get(str(p["m"] + d[0]) + "," + str(p["n"] + d[1]), -1)
			if q == -1:
				continue
			var lo: int = min2(p["id"], q)
			var hi: int = maxi(p["id"], q)
			var k := str(lo) + "_" + str(hi)
			if not seen.has(k):
				seen[k] = true
				edges.append([lo, hi])
	# 分区线：6 条从中心出发、经过各扇区序号 0 的射线
	var spokes: Array = []
	for s in range(6):
		var prev := 0
		for r in range(1, L + 1):
			var id = map.get(str(r * U[s][0]) + "," + str(r * U[s][1]), -1)
			if id == -1:
				continue
			spokes.append([prev, id])
			prev = id
	return {"type": "triangle", "size": L, "points": pts, "edges": edges, "spokes": spokes, "unit": 1.0}

# ---------------- 六边形（蜂窝网格，三邻接） ----------------
static func build_hex(R: int) -> Dictionary:
	R = clamp_int(R, 1, 19)
	var cells: Array = []
	for q in range(-R, R + 1):
		var lo := maxi(-R, -q - R)
		var hi := min2(R, -q + R)
		for r in range(lo, hi + 1):
			var d := maxi(absi(q), maxi(absi(r), absi(q + r)))
			cells.append({"q": q, "r": r, "d": d, "x": SQ3 * (q + r / 2.0), "y": 1.5 * r})
	var CO: Array = [
		[SQ3 / 2.0, 0.5], [0.0, 1.0], [-SQ3 / 2.0, 0.5],
		[-SQ3 / 2.0, -0.5], [0.0, -1.0], [SQ3 / 2.0, -0.5],
	]
	var vmap := {}
	var pts: Array = []
	var inc: Array = []
	var eset := {}
	var edges: Array = []
	for c in cells:
		var ids: Array = []
		for k in range(6):
			var x: float = c["x"] + CO[k][0]
			var y: float = c["y"] + CO[k][1]
			var key := str(round(x * 1e5)) + "_" + str(round(y * 1e5))
			var id: int = vmap.get(key, -1)
			if id == -1:
				id = pts.size()
				pts.append({"id": id, "x": x, "y": y, "ring": -1})
				vmap[key] = id
				inc.append([])
			ids.append(id)
			inc[id].append(c["d"])
		c["ids"] = ids
		for k in range(6):
			var a: int = ids[k]
			var b: int = ids[(k + 1) % 6]
			var lo: int = min2(a, b)
			var hi: int = maxi(a, b)
			var key := str(lo) + "_" + str(hi)
			if not eset.has(key):
				eset[key] = true
				edges.append([lo, hi])
	var adj: Array = []
	for i in range(pts.size()):
		adj.append([])
	for e in edges:
		adj[e[0]].append(e[1])
		adj[e[1]].append(e[0])

	# 层：从中心六边形的 6 个顶点（层 0）逐圈向外
	for r in range(R + 1):
		for i in range(pts.size()):
			if pts[i]["ring"] != -1:
				continue
			var cnt := 0
			for d in inc[i]:
				if d <= r:
					cnt += 1
			if cnt > 0 and cnt < 3:
				pts[i]["ring"] = r
	var ringIds: Array = []
	for p in pts:
		var rr: int = p["ring"]
		while ringIds.size() <= rr:
			ringIds.append([])
		ringIds[rr].append(p["id"])

	for r in range(R + 1):
		var ids: Array = ringIds[r]
		if ids.is_empty():
			continue
		var inRing := {}
		for id in ids:
			inRing[id] = true
		var start: int = ids[0]
		for id in ids:
			var p: Dictionary = pts[id]
			var s: Dictionary = pts[start]
			if p["x"] > s["x"] + 1e-9 or (absf(p["x"] - s["x"]) < 1e-9 and p["y"] > s["y"]):
				start = id
		var order: Array = [start]
		var prev := -1
		var cur := start
		var guard := 0
		while order.size() < ids.size() and guard < 10000:
			var ns: Array = []
			for n in adj[cur]:
				if inRing.has(n) and n != prev:
					ns.append(n)
			if ns.is_empty():
				break
			var nxt: int = ns[0]
			prev = cur
			cur = nxt
			order.append(cur)
			guard += 1
		var area := 0.0
		for i in range(order.size()):
			var a: Dictionary = pts[order[i]]
			var b: Dictionary = pts[order[(i + 1) % order.size()]]
			area += a["x"] * b["y"] - b["x"] * a["y"]
		if area < 0:
			var rest: Array = order.slice(1)
			rest.reverse()
			order.clear()
			order.append(start)
			for x in rest:
				order.append(x)
		var per := 2 * r + 1
		for k in range(order.size()):
			var p: Dictionary = pts[order[k]]
			p["sector"] = k / per
			p["index"] = k % per
			p["label"] = str(r) + SECTORS[p["sector"]] + str(p["index"])

	# 分区引导线：蜂窝在 0°/60°… 方向没有顶点也没有格线，画 6 条从中心指向轮廓的射线
	var edgeUse := {}
	for c in cells:
		for k in range(6):
			var a: int = c["ids"][k]
			var b: int = c["ids"][(k + 1) % 6]
			var key := str(min2(a, b)) + "_" + str(maxi(a, b))
			edgeUse[key] = edgeUse.get(key, 0) + 1
	var boundary: Array = []
	for key in edgeUse:
		if edgeUse[key] != 1:
			continue
		var parts: PackedStringArray = key.split("_")
		boundary.append([int(parts[0]), int(parts[1])])
	var guides: Array = []
	for s in range(6):
		var ang := s * PI / 3.0
		var dx := cos(ang)
		var dy := sin(ang)
		var tMin := INF
		for e in boundary:
			var A: Dictionary = pts[e[0]]
			var B: Dictionary = pts[e[1]]
			var ex: float = B["x"] - A["x"]
			var ey: float = B["y"] - A["y"]
			var den: float = dx * ey - dy * ex
			if absf(den) < 1e-9:
				continue
			var t: float = (A["x"] * ey - A["y"] * ex) / den
			var u: float = (A["x"] * dy - A["y"] * dx) / den
			if u >= -1e-6 and u <= 1 + 1e-6 and t > 0 and t < tMin:
				tMin = t
		if tMin < INF:
			guides.append({"x0": 0.0, "y0": 0.0, "x1": dx * tMin, "y1": dy * tMin})
	return {"type": "hex", "size": R, "points": pts, "edges": edges, "spokes": [], "guides": guides, "unit": 1.0}

# ---------------- 组装 ----------------
static func build_board(type: String, size: int) -> Dictionary:
	var raw: Dictionary
	match type:
		"square": raw = build_square(size)
		"triangle": raw = build_triangle(size)
		"hex": raw = build_hex(size)
		_: raw = build_square(size)
	var adj: Array = []
	for i in range(raw["points"].size()):
		adj.append([])
	for e in raw["edges"]:
		adj[e[0]].append(e[1])
		adj[e[1]].append(e[0])
	var byLabel := {}
	for p in raw["points"]:
		byLabel[p["label"]] = p["id"]
	return {
		"type": raw["type"], "size": raw["size"],
		"points": raw["points"], "edges": raw["edges"],
		"spokes": raw.get("spokes", []), "guides": raw.get("guides", []),
		"adj": adj, "byLabel": byLabel, "n": raw["points"].size(),
	}
