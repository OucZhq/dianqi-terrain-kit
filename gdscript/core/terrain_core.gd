## 自定义地形引擎（移植自 自定义地形_demo_v2.1 engine.js）
## 五模式互斥 / 点集 AND·OR / 射线 8 向+截取点+计数判据 / 中心→点集逐点结果·中心→射线锁段 / 叠加 / 不供气 / 冻结
## 适配正方形棋盘 3~49（模板邻域越界基准取最大盘 49）
class_name TerrainCore
extends RefCounted

const EMPTY := 0
const BLACK := 1
const WHITE := -1

const DIRECTIONS := {
	"up": [0, -1], "down": [0, 1], "left": [-1, 0], "right": [1, 0],
	"upLeft": [-1, -1], "upRight": [1, -1], "downLeft": [-1, 1], "downRight": [1, 1],
}
const RAY_DIRS := ["right", "downRight", "down", "downLeft", "left", "upLeft", "up", "upRight"]

const CONTROL_MODES := ["none", "pointToCenter", "centerToPoint", "rayToCenter", "centerToRay"]
const CONTROL_MODE_LABELS := {
	"none": "无控制", "pointToCenter": "点集 → 中心",
	"centerToPoint": "中心 → 点集", "rayToCenter": "射线 → 中心",
	"centerToRay": "中心 → 射线",
}
const NEED_TYPES := ["empty", "own", "enemy", "any"]
const NEED_LABELS := {"empty": "无子", "own": "己方子", "enemy": "异方子", "any": "任意子"}
## 中心 → 点集：每个受控点自己的结果。无子＝禁落；己方子 / 异方子＝只许对应一方；任意子＝不限。
const RESULT_LABELS := {
	"empty": "无子（禁落）", "own": "己方子（只许己方）",
	"enemy": "异方子（只许异方）", "any": "任意子（不限）",
}
const CMP_TYPES := [">=", "<=", "="]
const CONDITION_TYPES := ["empty", "own", "enemy"]
const CUT_TYPES := ["none", "empty", "own", "enemy", "anyStone"]
const REVERSE_STATES := ["none", "own", "enemy", "any"]
const MAX_BOARD := 49

# 地形标记可选颜色 / 形状（模板可视化配置）
const MARKER_PALETTE := ["#b23b3b", "#3f6fa8", "#2f6b5e", "#c9a227", "#b4552d", "#7a5ea8"]
const MARKER_SHAPES := [
	"dot", "ring", "double_ring", "bullseye",
	"square", "square_ring", "diamond", "diamond_ring",
	"triangle", "triangle_ring", "triangle_down",
	"star4", "star5", "star6",
	"cross", "x", "asterisk", "chevron",
	"bar_h", "bar_v", "bar_diag", "hash",
	"dot_square", "dot_triangle", "circle_cross",
]
const MARKER_LABELS := {
	"dot": "圆点", "ring": "圆环", "double_ring": "双环", "bullseye": "靶心",
	"square": "实心方块", "square_ring": "空心方块", "diamond": "实心菱形", "diamond_ring": "空心菱形",
	"triangle": "上三角", "triangle_ring": "空心三角", "triangle_down": "下三角",
	"star4": "四角星", "star5": "五角星", "star6": "六角星",
	"cross": "十字", "x": "叉号", "asterisk": "米字", "chevron": "山形",
	"bar_h": "横杠", "bar_v": "竖杠", "bar_diag": "斜杠", "hash": "井字",
	"dot_square": "方心点", "dot_triangle": "三角心点", "circle_cross": "圆内十字",
}

# ---------------- 工具 ----------------
static func in_board(x: int, y: int, n: int) -> bool:
	return x >= 0 and y >= 0 and x < n and y < n

static func idx(x: int, y: int, n: int) -> int:
	return y * n + x

static func other_color(c: int) -> int:
	return -c

static func copy_board(b: Array) -> Array:
	return b.duplicate()

static func boards_equal(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if a[i] != b[i]:
			return false
	return true

static func compare(cmp: String, actual: int, expected: int) -> bool:
	match cmp:
		">=": return actual >= expected
		"<=": return actual <= expected
		"=": return actual == expected
	return false

static func state_matches(state: String, board_val: int, mover: int) -> bool:
	match state:
		"none", "empty": return board_val == EMPTY
		"own": return board_val == mover
		"enemy": return board_val == other_color(mover)
		"any": return board_val != EMPTY
	return false

## 中心 → 点集：单个受控点的结果是否放行当前落子方。
## matches = 中心状态按“当前落子方”判断是否匹配。
## 无子＝始终禁落；任意子＝始终放行；己方子 / 异方子只许对应一方，中心状态不匹配时两者互换。
static func point_result_allows(result: String, matches: bool) -> bool:
	match result:
		"empty": return false
		"any": return true
		"own": return matches
		"enemy": return not matches
	return true

static func point_result_reason(result: String, matches: bool) -> String:
	match result:
		"empty": return "该点结果「无子」，禁落"
		"own": return "中心状态不匹配，该点结果翻为「异方子」，只许另一方落子"
		"enemy": return "中心状态匹配，该点结果「异方子」，只许另一方落子"
	return "该点禁落"

static func point_result_at(t: Dictionary, dx: int, dy: int) -> String:
	for p in t.get("points", []):
		if int(p.get("dx", 0)) == dx and int(p.get("dy", 0)) == dy:
			var r := str(p.get("result", "own"))
			return r if NEED_TYPES.has(r) else "own"
	return "empty"

static func coord_label(x: int, y: int) -> String:
	var letters := BoardGeometry.LETTERS
	return letters[x] + str(y)

# ---------------- 模板归一化 / 校验 ----------------
static func normalize_ray(ray: Dictionary) -> Dictionary:
	var r := ray.duplicate(true)
	if not DIRECTIONS.has(r.get("dir", "right")):
		r["dir"] = "right"
	r["cut"] = r.get("cut", {}).duplicate(true)
	var cut_type := str(r["cut"].get("type", "none"))
	r["cut"]["type"] = cut_type if CUT_TYPES.has(cut_type) else "none"
	r["cut"]["ordinal"] = int(r["cut"].get("ordinal", 1))
	if r["cut"]["ordinal"] < 1:
		r["cut"]["ordinal"] = 1
	r["cut"]["include"] = bool(r["cut"].get("include", false))
	var conds: Array = []
	for c in r.get("conditions", []):
		var cc: Dictionary = c.duplicate()
		if CONDITION_TYPES.has(cc.get("type", "empty")) and CMP_TYPES.has(cc.get("cmp", ">=")):
			cc["value"] = clampi(int(cc.get("value", 0)), 0, 18)
			conds.append(cc)
	r["conditions"] = conds
	r["conditionCombine"] = "OR" if r.get("conditionCombine", "OR") == "OR" else "AND"
	return r

static func normalize_template(t: Dictionary) -> Dictionary:
	var out := t.duplicate(true)
	if not CONTROL_MODES.has(out.get("controlMode", "none")):
		out["controlMode"] = "none"
	out["center"] = out.get("center", {"x": 0, "y": 0}).duplicate()
	out["center"]["x"] = clampi(int(out["center"].get("x", 0)), 0, MAX_BOARD - 1)
	out["center"]["y"] = clampi(int(out["center"].get("y", 0)), 0, MAX_BOARD - 1)
	var builtin := bool(out.get("builtin", false))
	out["builtin"] = builtin
	var a: Dictionary = out.get("attrs", {}).duplicate()
	out["attrs"] = {
		"permanentForbidden": builtin and bool(a.get("permanentForbidden", false)),
		"suppliesQi": bool(a.get("suppliesQi", true)),
		"vision": clampi(int(a.get("vision", 0)), 0, 4),
		"spread": clampi(int(a.get("spread", 1)), 1, 9),
		"neighborSurcharge": clampi(int(a.get("neighborSurcharge", 0)), 0, 255),
	}
	var rv: Dictionary = out.get("reverse", {}).duplicate()
	# 旧存档的「匹配结果」只有整体允许 / 禁止：迁移成每个受控点的结果
	# （允许 → 己方子，禁止 → 异方子，正好复现原来的双分支）。新数据不再写 outcome。
	var legacy_outcome := str(rv.get("outcome", "allow"))
	var legacy_result := "enemy" if legacy_outcome == "forbid" else "own"
	out["reverse"] = {
		"enabled": out["controlMode"] == "centerToPoint" or out["controlMode"] == "centerToRay",
		"centerState": rv.get("centerState", "none") if REVERSE_STATES.has(rv.get("centerState", "none")) else "none",
	}
	var reverse_points: bool = str(out["controlMode"]) == "centerToPoint"
	var pts: Array = []
	for p in out.get("points", []):
		var pp: Dictionary = p.duplicate()
		var dx := int(pp.get("dx", 0))
		var dy := int(pp.get("dy", 0))
		if reverse_points:
			var res := str(pp.get("result", legacy_result))
			if not NEED_TYPES.has(res):
				res = legacy_result
			pts.append({"dx": dx, "dy": dy, "result": res})
		else:
			var need := str(pp.get("need", "empty"))
			if NEED_TYPES.has(need):
				pts.append({"dx": dx, "dy": dy, "need": need})
	out["points"] = pts
	var rays: Array = []
	for r in out.get("rays", []):
		rays.append(normalize_ray(r))
	out["rays"] = rays
	out["pointCombine"] = "OR" if out.get("pointCombine", "OR") == "OR" else "AND"
	out["rayGroupCombine"] = "AND" if out.get("rayGroupCombine", "OR") == "AND" else "OR"
	# 点集 / 射线 → 中心：条件匹配后是允许还是禁止
	out["conditionMode"] = "forbid" if out.get("conditionMode", "allow") == "forbid" else "allow"
	var raw_color := str(out.get("color", MARKER_PALETTE[0])).strip_edges()
	if raw_color.length() == 6:
		raw_color = "#" + raw_color
	out["color"] = raw_color.to_lower() if Color.html_is_valid(raw_color) else MARKER_PALETTE[0]
	# 可选下色：目前只有内置「山」用它做上石青 / 下石绿的渐变；其余模板默认与主色相同。
	var raw_color2 := str(out.get("color2", out["color"])).strip_edges()
	if raw_color2.length() == 6:
		raw_color2 = "#" + raw_color2
	out["color2"] = raw_color2.to_lower() if Color.html_is_valid(raw_color2) else out["color"]
	var raw_marker := str(out.get("marker", "dot"))
	# 「mountain」是内置山专用图形，不进玩家可选形状表，但必须原样保留
	out["marker"] = raw_marker if (MARKER_SHAPES.has(raw_marker) or (builtin and raw_marker == "mountain")) else "dot"
	return out

static func validate_template(t_in: Dictionary) -> Dictionary:
	var t := normalize_template(t_in)
	var errors: Array = []
	if String(t.get("name", "")).strip_edges() == "":
		errors.append("模板需要一个名称。")
	if t["controlMode"] == "pointToCenter":
		if t["rays"].size() > 0:
			errors.append("点集 → 中心模式不能夹带射线；点集与射线互斥。")
		if t["points"].is_empty():
			errors.append("点集 → 中心模式至少需要 1 个邻域点。")
	elif t["controlMode"] == "rayToCenter":
		if t["points"].size() > 0:
			errors.append("射线 → 中心模式不能夹带点集；点集与射线互斥。")
		if t["rays"].is_empty():
			errors.append("射线 → 中心模式至少需要 1 条射线。")
	elif t["controlMode"] == "centerToPoint":
		if t["rays"].size() > 0:
			errors.append("中心 → 点集模式不能夹带射线；点集与射线互斥。")
		if t["points"].is_empty():
			errors.append("中心 → 点集模式至少需要 1 个受控邻域点。")
	elif t["controlMode"] == "centerToRay":
		if t["points"].size() > 0:
			errors.append("中心 → 射线模式不能夹带点集；点集与射线互斥。")
		if t["rays"].is_empty():
			errors.append("中心 → 射线模式至少需要 1 条射线。")
	else:
		if t["points"].size() > 0 or t["rays"].size() > 0:
			errors.append("无控制模式不能加点集或射线；要加条件请先切换玩法模式。")
	for p in t["points"]:
		var dx := int(p.get("dx", 0))
		var dy := int(p.get("dy", 0))
		var cx := int(t["center"]["x"])
		var cy := int(t["center"]["y"])
		if not in_board(cx + dx, cy + dy, MAX_BOARD):
			errors.append("邻域点 (" + str(dx) + ", " + str(dy) + ") 超出 " + str(MAX_BOARD) + "×" + str(MAX_BOARD) + " 模板范围。")
	var seen_dirs: Array = []
	for ri in range(t["rays"].size()):
		var ray: Dictionary = t["rays"][ri]
		var label := "第 " + str(ri + 1) + " 条射线"
		if not DIRECTIONS.has(str(ray["dir"])):
			errors.append(label + " 的方向无效：" + str(ray["dir"]) + "。")
		elif t["controlMode"] == "centerToRay" and seen_dirs.has(str(ray["dir"])):
			errors.append(label + " 与前面的射线方向重复：" + str(ray["dir"]) + "。")
		seen_dirs.append(str(ray["dir"]))
		if t["controlMode"] == "rayToCenter" or t["controlMode"] == "centerToRay":
			if ray["conditions"].is_empty():
				errors.append(label + " 至少需要 1 条计数判据。")
			if ray["conditions"].size() > 3:
				errors.append(label + " 最多 3 条计数判据。")
			var seen: Array = []
			for c in ray["conditions"]:
				if seen.has(c["type"]):
					errors.append(label + " 的判据类型重复：" + c["type"] + "。")
				seen.append(c["type"])
			if ray["cut"]["type"] != "none" and ray["cut"]["ordinal"] < 1:
				errors.append(label + " 的截取序号必须 ≥ 1。")
			if ray["cut"]["type"] != "none" and ray["cut"]["ordinal"] > 18:
				errors.append(label + " 的截取序号必须 ≤ 18。")
	return {"ok": errors.is_empty(), "errors": errors, "template": t}

static func clampi(v: int, a: int, b: int) -> int:
	return int(round(clampf(float(v), float(a), float(b))))

## 盘面指纹：导入导出后用它重建劫基准，必须与对局内 hash_board 完全一致。
static func hash_board(b: Array) -> String:
	var parts := PackedStringArray()
	parts.resize(b.size())
	for i in range(b.size()):
		parts[i] = str(int(b[i]))
	return ",".join(parts)

# ---------------- 地形引擎（盘面常量，开局冻结） ----------------
class TerrainEngine:
	var templates: Dictionary = {}
	var instances: Array = []
	var n: int = 19
	var center_map: Dictionary = {}
	var scope_map: Dictionary = {}
	# 中心 → 射线的控制范围依赖盘面截断点，不能开局预计算；落子时逐条射线算。
	var ray_instances: Array = []

	func _init(templates_in: Array, instances_in: Array, board_n: int) -> void:
		n = board_n
		for t in templates_in:
			templates[t["id"]] = t
		set_instances(instances_in)

	func set_instances(instances_in: Array) -> void:
		instances = instances_in.duplicate(true)
		center_map.clear()
		scope_map.clear()
		ray_instances.clear()
		for inst in instances:
			var t = get_template(inst.get("templateId", ""))
			if t.is_empty():
				continue
			var cx := int(inst["cx"])
			var cy := int(inst["cy"])
			if not TerrainCore.in_board(cx, cy, n):
				continue
			var ck := str(cx) + "," + str(cy)
			if not center_map.has(ck):
				center_map[ck] = []
			center_map[ck].append(inst)
			var ctrl := str(t.get("controlMode", "none"))
			if ctrl == "centerToRay":
				ray_instances.append(inst)
				continue
			for p in t.get("points", []):
				var sx := cx + int(p["dx"])
				var sy := cy + int(p["dy"])
				if not TerrainCore.in_board(sx, sy, n):
					continue
				_add_scope(sx, sy, inst)

	func _add_scope(sx: int, sy: int, inst: Dictionary) -> void:
		var sk := str(sx) + "," + str(sy)
		if not scope_map.has(sk):
			scope_map[sk] = []
		scope_map[sk].append(inst)

	func get_template(id: String) -> Dictionary:
		return templates.get(id, {})

	func get_center_instances(x: int, y: int) -> Array:
		return center_map.get(str(x) + "," + str(y), [])

	func get_scope_instances(x: int, y: int) -> Array:
		return scope_map.get(str(x) + "," + str(y), [])

	func is_permanent_forbidden(x: int, y: int) -> bool:
		for inst in get_center_instances(x, y):
			var t = get_template(inst["templateId"])
			if not t.is_empty() and t["attrs"]["permanentForbidden"]:
				return true
		return false

	func is_no_qi(x: int, y: int) -> bool:
		for inst in get_center_instances(x, y):
			var t = get_template(inst["templateId"])
			if not t.is_empty() and not t["attrs"]["suppliesQi"]:
				return true
		return false

	func get_merged_attrs(x: int, y: int) -> Dictionary:
		var merged := {"permanentForbidden": false, "suppliesQi": true, "vision": 0, "spread": 1, "neighborSurcharge": 0}
		for inst in get_center_instances(x, y):
			var t = get_template(inst["templateId"])
			if t.is_empty():
				continue
			var a: Dictionary = t["attrs"]
			merged["permanentForbidden"] = merged["permanentForbidden"] or a["permanentForbidden"]
			merged["suppliesQi"] = merged["suppliesQi"] and a["suppliesQi"]
			merged["vision"] = maxi(int(merged["vision"]), int(a["vision"]))
			merged["spread"] = maxi(int(merged["spread"]), int(a["spread"]))
			merged["neighborSurcharge"] = maxi(int(merged["neighborSurcharge"]), int(a["neighborSurcharge"]))
		return merged

	func evaluate_point_set(t: Dictionary, cx: int, cy: int, mover: int, board: Array) -> Dictionary:
		var results: Array = []
		var all := true
		for p in t["points"]:
			var dx := int(p["dx"])
			var dy := int(p["dy"])
			var nx := cx + dx
			var ny := cy + dy
			var state := "out"
			var matched := false
			if TerrainCore.in_board(nx, ny, n):
				var bv: int = board[TerrainCore.idx(nx, ny, n)]
				state = "empty" if bv == TerrainCore.EMPTY else ("own" if bv == mover else "enemy")
				matched = TerrainCore.state_matches(p["need"], bv, mover)
			elif p["need"] == "empty":
				# 盘外邻域点按“无子”处理：empty 条件视为满足，own/enemy 不满足
				matched = true
			results.append({"dx": dx, "dy": dy, "x": nx, "y": ny, "need": p["need"], "state": state, "match": matched})
			if not matched:
				all = false
		var passed: bool = all if t["pointCombine"] == "AND" else results.any(func(r): return r["match"])
		return {"results": results, "pass": passed, "combine": t["pointCombine"]}

	func evaluate_ray(ray: Dictionary, cx: int, cy: int, mover: int, board: Array) -> Dictionary:
		var d: Array = TerrainCore.DIRECTIONS[ray["dir"]]
		var cells: Array = []
		var x := cx
		var y := cy
		var stopType := "edge"
		var counts := {"empty": 0, "own": 0, "enemy": 0}
		var step := 0
		while true:
			x += d[0]
			y += d[1]
			if not TerrainCore.in_board(x, y, n):
				break
			if is_permanent_forbidden(x, y):
				stopType = "forbidden"
				break
			step += 1
			var bv: int = board[TerrainCore.idx(x, y, n)]
			var state := "empty" if bv == TerrainCore.EMPTY else ("own" if bv == mover else "enemy")
			cells.append({"x": x, "y": y, "index": step, "state": state, "board": bv})
			if bv == TerrainCore.EMPTY:
				counts["empty"] += 1
			elif bv == mover:
				counts["own"] += 1
			else:
				counts["enemy"] += 1
		var cut: Dictionary = ray["cut"]
		var cutFound := false
		var cutMissing := false
		var cutIndex := -1
		var cutX := -1
		var cutY := -1
		if cut["type"] != "none":
			var seen := 0
			for c in cells:
				var hit := false
				match cut["type"]:
					"empty": hit = c["state"] == "empty"
					"own": hit = c["state"] == "own"
					"enemy": hit = c["state"] == "enemy"
					"anyStone": hit = c["state"] != "empty"
				if hit:
					seen += 1
					if seen == cut["ordinal"]:
						cutFound = true
						cutIndex = c["index"]
						cutX = int(c["x"])
						cutY = int(c["y"])
						break
			if not cutFound:
				cutMissing = true
		var segment: Array = []
		if cutMissing:
			segment = []
		elif cutFound:
			for c in cells:
				if c["index"] < cutIndex:
					segment.append(c)
				elif c["index"] == cutIndex and cut["include"]:
					segment.append(c)
		else:
			segment = cells.duplicate()
		var segCounts := {"empty": 0, "own": 0, "enemy": 0}
		for c in segment:
			segCounts[c["state"]] += 1
		var condResults: Array = []
		for cond in ray["conditions"]:
			var actual: int = segCounts[cond["type"]]
			var ok := TerrainCore.compare(cond["cmp"], actual, int(cond["value"]))
			condResults.append({"type": cond["type"], "cmp": cond["cmp"], "value": cond["value"], "actual": actual, "pass": ok})
		var condPass := false
		if condResults.is_empty():
			condPass = true
		elif ray["conditionCombine"] == "AND":
			condPass = condResults.all(func(c): return c["pass"])
		else:
			condPass = condResults.any(func(c): return c["pass"])
		var passed: bool = (not cutMissing) and condPass
		var failReason := ""
		if cutMissing:
			failReason = "cutMissing"
		elif not condPass:
			failReason = "condition"
		return {
			"dir": ray["dir"], "cells": cells, "segment": segment, "counts": segCounts,
			"cutFound": cutFound, "cutMissing": cutMissing, "cutIndex": cutIndex,
			"cutX": cutX, "cutY": cutY,
			"conditions": condResults, "conditionCombine": ray["conditionCombine"],
			"pass": passed, "stopType": stopType, "failReason": failReason,
		}

	func evaluate_ray_set(t: Dictionary, cx: int, cy: int, mover: int, board: Array) -> Dictionary:
		var rays: Array = []
		for ray in t["rays"]:
			rays.append(evaluate_ray(ray, cx, cy, mover, board))
		var passed: bool = false
		if rays.is_empty():
			passed = true
		elif t["rayGroupCombine"] == "AND":
			passed = rays.all(func(r): return r["pass"])
		else:
			passed = rays.any(func(r): return r["pass"])
		return {"rays": rays, "pass": passed, "combine": t["rayGroupCombine"]}

	func evaluate_forward(t: Dictionary, cx: int, cy: int, mover: int, board: Array) -> Dictionary:
		var cond_mode := str(t.get("conditionMode", "allow"))
		match t["controlMode"]:
			"pointToCenter":
				var ps := evaluate_point_set(t, cx, cy, mover, board)
				var p_allowed: bool = ps["pass"] if cond_mode == "allow" else (not ps["pass"])
				return {"kind": "point", "detail": ps, "allowed": p_allowed, "conditionMode": cond_mode}
			"rayToCenter":
				var rs := evaluate_ray_set(t, cx, cy, mover, board)
				var r_allowed: bool = rs["pass"] if cond_mode == "allow" else (not rs["pass"])
				return {"kind": "ray", "detail": rs, "allowed": r_allowed, "conditionMode": cond_mode}
			_:
				return {"kind": "none", "detail": {}, "allowed": true, "conditionMode": cond_mode}

	func evaluate_admission(x: int, y: int, mover: int, board: Array) -> Dictionary:
		var hard := false
		var forbidden := false
		var reasons: Array = []
		var centerRefs: Array = []
		var scopeRefs: Array = []
		for inst in get_center_instances(x, y):
			var t = get_template(inst["templateId"])
			if t.is_empty():
				continue
			centerRefs.append({"instanceUid": inst["uid"], "templateId": t["id"], "templateName": t["name"]})
			if t["attrs"]["permanentForbidden"]:
				hard = true
				forbidden = true
				reasons.append({"templateId": t["id"], "templateName": t["name"], "kind": "hard", "message": "永禁着"})
			var adm := evaluate_forward(t, x, y, mover, board)
			if not adm["allowed"]:
				forbidden = true
				var msg := "准入条件不满足"
				if adm.get("conditionMode", "allow") == "forbid" and adm["kind"] != "none":
					msg = "条件匹配，按「匹配则禁落」禁止"
				reasons.append({"templateId": t["id"], "templateName": t["name"], "kind": "forward", "message": msg, "detail": adm["detail"]})
		for inst in get_scope_instances(x, y):
			var t = get_template(inst["templateId"])
			if t.is_empty():
				continue
			scopeRefs.append({"instanceUid": inst["uid"], "templateId": t["id"], "templateName": t["name"]})
			var rv: Dictionary = t["reverse"]
			if not rv["enabled"]:
				continue
			var cx := int(inst["cx"])
			var cy := int(inst["cy"])
			var centerVal: int = board[TerrainCore.idx(cx, cy, n)]
			var matches := TerrainCore.state_matches(rv["centerState"], centerVal, mover)
			# 中心 → 点集：每个受控点按自己的结果判定（无子禁落 / 己方子·异方子只许一方 / 任意子不限）
			var result := TerrainCore.point_result_at(t, x - cx, y - cy)
			if TerrainCore.point_result_allows(result, matches):
				continue
			forbidden = true
			reasons.append({
				"templateId": t["id"], "templateName": t["name"], "kind": "reverse",
				"message": "中心 → 点集：" + TerrainCore.point_result_reason(result, matches),
				"matches": matches, "result": result,
			})
		# 中心 → 射线的靶点随盘面截断点移动，必须按当前盘面逐条射线重算。
		for inst in ray_instances:
			var t = get_template(inst["templateId"])
			if t.is_empty():
				continue
			var rv: Dictionary = t["reverse"]
			if not rv["enabled"]:
				continue
			var cx := int(inst["cx"])
			var cy := int(inst["cy"])
			if not TerrainCore.in_board(cx, cy, n):
				continue
			var centerVal: int = board[TerrainCore.idx(cx, cy, n)]
			var matches := TerrainCore.state_matches(rv["centerState"], centerVal, mover)
			# 中心 → 射线不再配结果：中心状态匹配时，截断点之前的受控段一律禁落。
			if not matches:
				continue
			var hit_ray := -1
			for ri in range(t.get("rays", []).size()):
				var res := evaluate_ray(t["rays"][ri], cx, cy, mover, board)
				if not res["pass"]:
					continue
				for c in res["segment"]:
					if int(c["x"]) == x and int(c["y"]) == y:
						hit_ray = ri
						break
				if hit_ray >= 0:
					break
			if hit_ray < 0:
				continue
			forbidden = true
			scopeRefs.append({"instanceUid": inst["uid"], "templateId": t["id"], "templateName": t["name"]})
			reasons.append({
				"templateId": t["id"], "templateName": t["name"], "kind": "reverse",
				"message": "中心 → 射线：中心状态匹配，受控段禁落（第 " + str(hit_ray + 1) + " 条射线）",
				"matches": matches,
			})
		return {
			"allowed": (not hard) and (not forbidden), "hard": hard,
			"forbidden": forbidden, "reasons": reasons,
			"centerRefs": centerRefs, "scopeRefs": scopeRefs,
		}

	func get_state(x: int, y: int) -> Dictionary:
		var refs: Array = []
		for inst in get_center_instances(x, y):
			var t = get_template(inst["templateId"])
			if t.is_empty():
				continue
			refs.append({"instanceUid": inst["uid"], "templateId": t["id"], "templateName": t["name"], "attrs": t["attrs"].duplicate(true)})
		return {"centerRefs": refs, "attrs": get_merged_attrs(x, y)}

	func get_point_info(x: int, y: int) -> Dictionary:
		var info := get_state(x, y)
		info["scopeRefs"] = []
		for inst in get_scope_instances(x, y):
			var t = get_template(inst["templateId"])
			if t.is_empty():
				continue
			info["scopeRefs"].append({"instanceUid": inst["uid"], "templateId": t["id"], "templateName": t["name"]})
		return info

	static func maxi(a: int, b: int) -> int:
		return max(a, b)

# ---------------- 地形对局规则 ----------------
## 围棋与五子棋共用同一套地形准入与落子流程：
## 围棋再判提子 / 自杀 / 回提（劫）；五子棋不提子、不判自杀、不判劫，也没有终局判定（胜负人工）
class TerrainGame:
	var terrain: TerrainEngine
	var n: int
	var ruleset := "go"
	var board: Array = []
	var turn := TerrainCore.BLACK
	var caps := {TerrainCore.BLACK: 0, TerrainCore.WHITE: 0}
	var passes := 0
	var ended := false
	var baseline: Array = []
	var baselineHash := ""
	var moveNo := 0
	var log: Array = []
	var undoStack: Array = []
	var lastMove = null
	var startedAt := ""
	var endedAt := ""
	var result := "对局进行中"
	var stats := {
		"illegal": {"terrain": 0, "occupied": 0, "ko": 0, "suicide": 0, "out": 0},
		"captures": 0, "suicides": 0, "koBlocked": 0, "illegalMoves": 0,
	}

	const DIRS := [[1, 0], [-1, 0], [0, 1], [0, -1]]

	func _init(terrain_in: TerrainEngine, board_n: int, rules := "go") -> void:
		terrain = terrain_in
		n = board_n
		ruleset = "gomoku" if rules == "gomoku" else "go"
		reset()

	func is_gomoku() -> bool:
		return ruleset == "gomoku"

	func reset() -> void:
		board.clear()
		for i in range(n * n):
			board.append(TerrainCore.EMPTY)
		turn = TerrainCore.BLACK
		caps = {TerrainCore.BLACK: 0, TerrainCore.WHITE: 0}
		passes = 0
		ended = false
		moveNo = 0
		log = []
		undoStack = []
		lastMove = null
		startedAt = Time.get_datetime_string_from_system()
		endedAt = ""
		result = "对局进行中（胜负人工）" if is_gomoku() else "对局进行中"
		stats = {
			"illegal": {"terrain": 0, "occupied": 0, "ko": 0, "suicide": 0, "out": 0},
			"captures": 0, "suicides": 0, "koBlocked": 0, "illegalMoves": 0,
		}
		baseline = TerrainCore.copy_board(board)
		baselineHash = hash_board(baseline)

	func snapshot() -> Dictionary:
		return {
			"board": board.duplicate(), "turn": turn, "caps": caps.duplicate(),
			"passes": passes, "baseline": baseline.duplicate(), "baselineHash": baselineHash,
			"moveNo": moveNo, "log": log.duplicate(true), "lastMove": lastMove,
			"stats": stats.duplicate(true), "ended": ended, "result": result,
		}

	func restore(s: Dictionary) -> void:
		board = s["board"].duplicate()
		turn = s["turn"]
		caps = s["caps"].duplicate()
		passes = s["passes"]
		baseline = s["baseline"].duplicate()
		baselineHash = s["baselineHash"]
		moveNo = s["moveNo"]
		log = s["log"].duplicate(true)
		lastMove = s["lastMove"]
		stats = s["stats"].duplicate(true)
		ended = s["ended"]
		result = s.get("result", "对局进行中")

	func neighbors(x: int, y: int) -> Array:
		var out: Array = []
		for d in DIRS:
			var nx: int = x + int(d[0])
			var ny: int = y + int(d[1])
			if TerrainCore.in_board(nx, ny, n):
				out.append([nx, ny])
		return out

	func get_group_on(x: int, y: int, arr: Array, terr: TerrainEngine) -> Dictionary:
		var color: int = board[TerrainCore.idx(x, y, n)]
		if color == TerrainCore.EMPTY:
			return {"stones": [], "liberties": []}
		var visited := {}
		var liberties := {}
		var stack: Array = [[x, y]]
		visited[TerrainCore.idx(x, y, n)] = true
		while not stack.is_empty():
			var cur: Array = stack.pop_back()
			var cx: int = cur[0]
			var cy: int = cur[1]
			arr.append([cx, cy])
			for nb in neighbors(cx, cy):
				var nx: int = nb[0]
				var ny: int = nb[1]
				var bv: int = board[TerrainCore.idx(nx, ny, n)]
				if bv == color:
					var ni := TerrainCore.idx(nx, ny, n)
					if not visited.has(ni):
						visited[ni] = true
						stack.append([nx, ny])
				elif bv == TerrainCore.EMPTY:
					if terr != null and terr.is_no_qi(nx, ny):
						continue
					liberties[TerrainCore.idx(nx, ny, n)] = true
		return {"stones": arr, "liberties": liberties.keys()}

	func get_group(x: int, y: int) -> Dictionary:
		return get_group_on(x, y, [], terrain)

	func remove_zero_liberty_groups(color: int) -> Array:
		var removed: Array = []
		var visitedGroups := {}
		for y in range(n):
			for x in range(n):
				var i := TerrainCore.idx(x, y, n)
				if visitedGroups.has(i) or board[i] != color:
					continue
				var g := get_group(x, y)
				for s in g["stones"]:
					visitedGroups[TerrainCore.idx(s[0], s[1], n)] = true
				if g["liberties"].is_empty():
					for s in g["stones"]:
						board[TerrainCore.idx(s[0], s[1], n)] = TerrainCore.EMPTY
						removed.append(s)
		return removed

	func probe(x: int, y: int) -> Dictionary:
		if ended:
			return {"ok": false, "stage": "ended"}
		if not TerrainCore.in_board(x, y, n):
			return {"ok": false, "stage": "out"}
		var i := TerrainCore.idx(x, y, n)
		if board[i] != TerrainCore.EMPTY:
			return {"ok": false, "stage": "occupied"}
		var adm := terrain.evaluate_admission(x, y, turn, board)
		if not adm["allowed"]:
			return {"ok": false, "stage": "terrain", "admission": adm}
		if is_gomoku():
			# 五子棋：地形准入之外的落子都成立，不提子、不判自杀、不判劫
			return {"ok": true, "captured": 0, "admission": adm}
		var saved := board.duplicate()
		board[i] = turn
		var captured := remove_zero_liberty_groups(TerrainCore.other_color(turn))
		var own := get_group(x, y)
		var stage := ""
		if own["liberties"].is_empty():
			stage = "suicide"
		elif TerrainCore.boards_equal(board, baseline):
			stage = "ko"
		board = saved
		if stage == "":
			return {"ok": true, "captured": captured.size(), "admission": adm}
		return {"ok": false, "stage": stage, "admission": adm}

	func play(x: int, y: int) -> Dictionary:
		if ended:
			return {"ok": false, "stage": "ended", "msg": "对局已结束"}
		if not TerrainCore.in_board(x, y, n):
			stats["illegal"]["out"] += 1
			stats["illegalMoves"] += 1
			return {"ok": false, "stage": "out", "msg": "盘外"}
		var i := TerrainCore.idx(x, y, n)
		if board[i] != TerrainCore.EMPTY:
			stats["illegal"]["occupied"] += 1
			stats["illegalMoves"] += 1
			return {"ok": false, "stage": "occupied", "msg": "已有棋子", "admission": null}
		var adm := terrain.evaluate_admission(x, y, turn, board)
		if not adm["allowed"]:
			stats["illegal"]["terrain"] += 1
			stats["illegalMoves"] += 1
			return {"ok": false, "stage": "terrain", "msg": "地形准入不通过", "admission": adm}
		var snap := snapshot()
		undoStack.append(snap)
		board[i] = turn
		var captured: Array = []
		if not is_gomoku():
			captured = remove_zero_liberty_groups(TerrainCore.other_color(turn))
			var own := get_group(x, y)
			if own["liberties"].is_empty():
				restore(snap)
				undoStack.pop_back()
				stats["suicides"] += 1
				stats["illegal"]["suicide"] += 1
				stats["illegalMoves"] += 1
				return {"ok": false, "stage": "suicide", "msg": "禁自杀：落子后己方无气", "admission": adm}
			if TerrainCore.boards_equal(board, baseline):
				restore(snap)
				undoStack.pop_back()
				stats["koBlocked"] += 1
				stats["illegal"]["ko"] += 1
				stats["illegalMoves"] += 1
				return {"ok": false, "stage": "ko", "msg": "回提被禁止（劫）", "admission": adm}
			caps[turn] += captured.size()
			stats["captures"] += captured.size()
			baseline = snap["board"].duplicate()
			baselineHash = hash_board(snap["board"])
		# 五子棋到此即生效：只落子，不提子、不判自杀、不判劫，也没有终局
		passes = 0
		moveNo += 1
		var rec := {
			"no": moveNo, "color": turn, "x": x, "y": y,
			"label": TerrainCore.coord_label(x, y), "captured": captured.size(), "type": "stone",
		}
		lastMove = {"x": x, "y": y, "color": turn, "captured": captured.size()}
		log.append(rec)
		turn = TerrainCore.other_color(turn)
		return {"ok": true, "captured": captured.size(), "board": board.duplicate(), "move": rec, "admission": adm}

	func do_pass() -> Dictionary:
		if ended:
			return {"ok": false, "msg": "对局已结束"}
		# 虚着也要进悔棋栈：否则虚着后点悔棋会把对手上一手一起撤掉
		undoStack.append(snapshot())
		passes += 1
		log.append({"no": moveNo + 1, "color": turn, "type": "pass", "captured": 0})
		turn = TerrainCore.other_color(turn)
		if passes >= 2 and not is_gomoku():
			ended = true
			endedAt = Time.get_datetime_string_from_system()
			result = "双虚着终局，未计分"
		return {"ok": true, "passes": passes, "board": board.duplicate()}

	func undo() -> Dictionary:
		if undoStack.is_empty():
			return {"ok": false, "msg": "没有可悔的棋"}
		var snap: Dictionary = undoStack.pop_back()
		restore(snap)
		return {"ok": true}

	## 悔棋归属：最后一手是不是这个颜色下的（落子与虚着都算一手）
	func owns_last_move(color: int) -> bool:
		if log.is_empty():
			return false
		return int(log[-1].get("color", 0)) == color

	func last_move_type() -> String:
		if log.is_empty():
			return ""
		return str(log[-1].get("type", ""))

	## 盘面序号：落子和虚着都算，用来判断「请求发出后盘面有没有变」
	func move_serial() -> int:
		return log.size()

	## 只能悔自己刚下的一手；不是自己的最后手就拒绝，不做任何回退
	func undo_for(color: int) -> Dictionary:
		if not owns_last_move(color):
			return {"ok": false, "stage": "not_yours", "msg": "只能悔自己刚下的一手"}
		return undo()

	func get_qi_map() -> Dictionary:
		var map := {}
		for y in range(n):
			for x in range(n):
				var i := TerrainCore.idx(x, y, n)
				if board[i] == TerrainCore.EMPTY:
					continue
				if map.has(i):
					continue
				var g := get_group(x, y)
				for s in g["stones"]:
					map[TerrainCore.idx(s[0], s[1], n)] = g["liberties"].size()
		return map

	func find_ko_points() -> Array:
		if is_gomoku() or baseline.is_empty():
			return []
		if baseline.size() != board.size():
			return _find_ko_points_full()
		var added := 0
		var removed := 0
		var cand := -1
		for i in range(board.size()):
			var b: int = int(baseline[i])
			var c: int = int(board[i])
			if b == c:
				continue
			if b == TerrainCore.EMPTY:
				added += 1
			elif c == TerrainCore.EMPTY:
				removed += 1
				cand = i
			else:
				return _find_ko_points_full()
		# 正常局面：上一手只可能多一颗子；没提子就不可能有劫点。
		if added == 0:
			return [] if removed == 0 else _find_ko_points_full()
		if added != 1:
			return _find_ko_points_full()
		if removed == 0:
			return []
		# 一手只能补回一个被提点；上一手提了多颗，不可能一步回到劫基准。
		if removed > 1:
			return []
		# 唯一能一步回到劫基准的候选：上一手被提的那颗子。
		var x: int = cand % n
		var y: int = int(cand / n)
		if terrain.is_permanent_forbidden(x, y):
			return []
		var adm := terrain.evaluate_admission(x, y, turn, board)
		if not adm["allowed"]:
			return []
		var snap := snapshot()
		board[cand] = turn
		remove_zero_liberty_groups(TerrainCore.other_color(turn))
		var own := get_group(x, y)
		var isKo: bool = not own["liberties"].is_empty() and TerrainCore.boards_equal(board, baseline)
		restore(snap)
		if isKo:
			return [{"x": x, "y": y, "label": TerrainCore.coord_label(x, y)}]
		return []

	## 兜底：baseline 不是“上一手之前”的异常局面（旧导入 / 手工构造）仍按原全盘扫描。
	func _find_ko_points_full() -> Array:
		var out: Array = []
		for y in range(n):
			for x in range(n):
				var i := TerrainCore.idx(x, y, n)
				if board[i] != TerrainCore.EMPTY:
					continue
				if terrain.is_permanent_forbidden(x, y):
					continue
				var adm := terrain.evaluate_admission(x, y, turn, board)
				if not adm["allowed"]:
					continue
				var snap := snapshot()
				board[i] = turn
				remove_zero_liberty_groups(TerrainCore.other_color(turn))
				var own := get_group(x, y)
				var isKo: bool = not own["liberties"].is_empty() and TerrainCore.boards_equal(board, baseline)
				restore(snap)
				if isKo:
					out.append({"x": x, "y": y, "label": TerrainCore.coord_label(x, y)})
		return out

	func hash_board(b: Array) -> String:
		return TerrainCore.hash_board(b)
