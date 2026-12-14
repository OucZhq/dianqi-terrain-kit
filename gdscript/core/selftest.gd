## 自动自检：棋盘几何/规则 + 地形 37 项（移植自两套 demo 的 selfTests / selftest.js）
## 注意：GDScript 无异常机制，用例以 {ok, message} 返回失败信息。
class_name SelfTests
extends RefCounted

# ---------------- 棋盘几何与规则自检 ----------------
static func run_board_tests() -> Dictionary:
	var results: Array = []

	var s3 := BoardGeometry.build_board("square", 3)
	_add(results, "正方形 3×3：9 个交叉点", s3["n"] == 9)
	_add(results, "正方形角点 2 邻接", s3["adj"][s3["byLabel"]["A0"]].size() == 2)
	_add(results, "(B,1) 为 4 邻接", s3["adj"][s3["byLabel"]["B1"]].size() == 4)
	_add(results, "正方形 49×49：2401 点", BoardGeometry.build_board("square", 49)["n"] == 2401)

	var t2 := BoardGeometry.build_board("triangle", 2)
	_add(results, "三角形 2 层：19 点", t2["n"] == 19)
	_add(results, "三角形中心 6 邻接", t2["adj"][t2["byLabel"]["000"]].size() == 6)
	var nb: Array = t2["adj"][t2["byLabel"]["000"]].map(func(i): return t2["points"][i]["label"])
	nb.sort()
	_add(results, "中心邻接恰为 1A0~1F0", _join_arr(nb, ",") == "1A0,1B0,1C0,1D0,1E0,1F0", _join_arr(nb, ","))
	var ring1: int = t2["points"].filter(func(p): return p["ring"] == 1).size()
	var ring2: int = t2["points"].filter(func(p): return p["ring"] == 2).size()
	_add(results, "三角形 1 层 6 点 / 2 层 12 点", ring1 == 6 and ring2 == 12)
	var t24 := BoardGeometry.build_board("triangle", 24)
	_add(results, "三角形 24 层：1801 点", t24["n"] == 1801)
	var sec24: int = t24["points"].filter(func(p): return p["ring"] == 24 and p["sector"] == 5).size()
	_add(results, "「24F23」存在且该扇区 24 点", t24["byLabel"].has("24F23") and sec24 == 24)
	var t28 := BoardGeometry.build_board("triangle", 28)
	_add(results, "三角形 28 层（上限）：2437 点", t28["n"] == 2437)
	var spokesOk: bool = t28["spokes"].size() == 6 * 28
	for sp in t28["spokes"]:
		if not t28["adj"][sp[0]].has(sp[1]):
			spokesOk = false
	_add(results, "三角形分区线 = 6×L 段且都落在格线上", spokesOk, str(t28["spokes"].size()) + " 段")

	var h1 := BoardGeometry.build_board("hex", 1)
	_add(results, "六边形 1 层：24 点", h1["n"] == 24)
	var ring0all3: bool = h1["points"].filter(func(p): return p["ring"] == 0).all(func(p): return h1["adj"][p["id"]].size() == 3)
	_add(results, "中心六边形 6 点均为 3 邻接", ring0all3)
	var h1sec0: int = h1["points"].filter(func(p): return p["ring"] == 1 and p["sector"] == 0).size()
	_add(results, "每层每扇区 2r+1：1 层 3 点", h1sec0 == 3)
	_add(results, "「0A0」存在", h1["byLabel"].has("0A0"))
	var h12 := BoardGeometry.build_board("hex", 12)
	_add(results, "六边形 12 层：1014 点", h12["n"] == 1014)
	var h12sec5: int = h12["points"].filter(func(p): return p["ring"] == 12 and p["sector"] == 5).size()
	_add(results, "「12F24」存在且该扇区 25 点", h12["byLabel"].has("12F24") and h12sec5 == 25)
	var h12chk := _hex_ring_check(h12)
	_add(results, "六边形各环点数 = 6(2r+1)", h12chk["ok"], h12chk["detail"])
	var h19 := BoardGeometry.build_board("hex", 19)
	_add(results, "六边形 19 层（上限）：2400 点", h19["n"] == 2400)
	_add(results, "六边形分区线 = 6 条（0°/60°… 射线）", h19["guides"].size() == 6)
	_add(results, "六边形 19 层各环点数 = 6(2r+1)", _hex_ring_check(h19)["ok"])

	# 规则用例（5×5 正方形）
	var b5 := BoardGeometry.build_board("square", 5)
	var g := BoardGame.new(b5)
	_put(g, {"2": ["C2"], "1": ["B2", "D2", "C3"]}, b5)
	var r := g.play_at(b5["byLabel"]["C1"])
	_add(results, "提子：1 手提 1 子", r["ok"] and r["captured"] == 1)
	_add(results, "提子后该点清空", g.board[b5["byLabel"]["C2"]] == 0)
	_add(results, "提子计数入账", g.caps[1] == 1)

	g = BoardGame.new(b5)
	_put(g, {"2": ["B0", "A1", "C1", "B2"]}, b5)
	r = g.play_at(b5["byLabel"]["B1"])
	_add(results, "禁自杀：不提子且自身无气 → 非法", not r["ok"] and r["stage"] == "suicide")
	_add(results, "非法手后盘面不变", g.board[b5["byLabel"]["B1"]] == 0 and g.board[b5["byLabel"]["B0"]] == 2)

	g = BoardGame.new(b5)
	_put(g, {"1": ["A2", "B1", "B3", "C3"], "2": ["B2", "D2", "C1"]}, b5)
	r = g.play_at(b5["byLabel"]["C2"])
	_add(results, "先提子后验自杀：提子可解围", r["ok"] and r["captured"] == 1)

	g = BoardGame.new(b5)
	_put(g, {"1": ["B1", "D1", "C0"], "2": ["C1", "B2", "C3", "D2"]}, b5)
	var r1 := g.play_at(b5["byLabel"]["C2"])
	_add(results, "劫形：黑提 1 子", r1["ok"] and r1["captured"] == 1)
	var r2 := g.play_at(b5["byLabel"]["C1"])
	_add(results, "立即回提被禁（KO）", not r2["ok"] and r2["stage"] == "ko")
	_add(results, "回提被禁后盘面复原", g.board[b5["byLabel"]["C2"]] == 1 and g.board[b5["byLabel"]["C1"]] == 0)
	var ko_hint := g.find_ko_points()
	_add(results, "劫点提示：黑提子后 C1 被标为劫点", ko_hint.any(func(p): return int(p["index"]) == b5["byLabel"]["C1"]))
	var kHash: String = g.ko_hash
	g.do_pass()
	_add(results, "虚着不重置劫基准", g.ko_hash == kHash)
	var r3 := g.play_at(b5["byLabel"]["A4"])
	var r4 := g.play_at(b5["byLabel"]["C1"])
	_add(results, "他处落子后回提解禁", r3["ok"] and r4["ok"] and r4["captured"] == 1)
	_add(results, "盘面指纹格式保持逗号分隔", BoardGame.join_arr([1, 2, 0, -1], ",") == "1,2,0,-1")
	var g_no_cap := BoardGame.new(b5)
	g_no_cap.play_at(b5["byLabel"]["A2"])
	_add(results, "普通落子（未提子）不应有劫点", g_no_cap.find_ko_points().is_empty())

	g = BoardGame.new(b5)
	g.do_pass()
	g.do_pass()
	_add(results, "双虚着终局", g.ended)

	g = BoardGame.new(b5)
	_put(g, {"2": ["C2"], "1": ["B2", "D2", "C3"]}, b5)
	r = g.play_at(b5["byLabel"]["C1"])
	var ok1: bool = r["ok"]
	g.undo()
	_add(results, "悔棋恢复盘面与提子数", ok1 and g.board[b5["byLabel"]["C2"]] == 2 and g.caps[1] == 0)

	var bt := BoardGeometry.build_board("triangle", 2)
	var gt := BoardGame.new(bt)
	gt.play_at(bt["byLabel"]["000"])
	_add(results, "三角形中心落子后 6 气", gt.group_at(bt["byLabel"]["000"])["liberties"].size() == 6)

	var bh := BoardGeometry.build_board("hex", 1)
	var gh := BoardGame.new(bh)
	gh.play_at(bh["byLabel"]["0A0"])
	_add(results, "六边形层 0 落子后 3 气", gh.group_at(bh["byLabel"]["0A0"])["liberties"].size() == 3)

	# 五子棋：复用棋盘 / 轮换 / 虚着 / 悔棋，但不提子、不判自杀、不判劫、不终局
	g = BoardGame.new(b5, BoardGame.RULESET_GOMOKU)
	_put(g, {"2": ["B0", "A1", "C1", "B2"]}, b5)
	var gp := g.probe(b5["byLabel"]["B1"])
	_add(results, "五子棋：探针不因无气 / 劫被拒", gp["ok"])
	r = g.play_at(b5["byLabel"]["B1"])
	_add(results, "五子棋：被围死的点仍可落子（不判自杀）", r["ok"] and g.board[b5["byLabel"]["B1"]] == 1)

	g = BoardGame.new(b5, BoardGame.RULESET_GOMOKU)
	_put(g, {"2": ["C2"], "1": ["B2", "D2", "C3"]}, b5)
	r = g.play_at(b5["byLabel"]["C1"])
	_add(results, "五子棋：围住不提子，白子留在盘上", r["ok"] and r["captured"] == 0 and g.board[b5["byLabel"]["C2"]] == 2)
	_add(results, "五子棋：提子计数保持 0", g.caps[1] == 0)

	g = BoardGame.new(b5, BoardGame.RULESET_GOMOKU)
	_put(g, {"1": ["B1", "D1", "C0"], "2": ["C1", "B2", "C3", "D2"]}, b5)
	r1 = g.play_at(b5["byLabel"]["C2"])
	_add(results, "五子棋：劫形不提子，白子不消失", r1["ok"] and g.board[b5["byLabel"]["C1"]] == 2)
	_add(results, "五子棋：没有劫禁着，落子后照常换手", g.turn == 2)

	g = BoardGame.new(b5, BoardGame.RULESET_GOMOKU)
	for c in ["A0", "A1", "A2", "A3", "A4"]:
		g.board[b5["byLabel"][c]] = 1
	g.do_pass()
	g.do_pass()
	_add(results, "五子棋：双虚着不终局", not g.ended)
	r = g.play_at(b5["byLabel"]["B0"])
	_add(results, "五子棋：连成五子也不终局，仍可继续落子", r["ok"] and not g.ended)

	return _finish(results)

static func _put(g: BoardGame, map: Dictionary, b: Dictionary) -> void:
	for color_str in map:
		for label in map[color_str]:
			var id: int = b["byLabel"][label]
			g.board[id] = int(color_str)

static func _hex_ring_check(board: Dictionary) -> Dictionary:
	var cnt := {}
	for p in board["points"]:
		var k := str(p["ring"])
		cnt[k] = cnt.get(k, 0) + 1
	var ok := true
	for k in cnt:
		if cnt[k] != 6 * (2 * int(k) + 1):
			ok = false
	return {"ok": ok, "detail": JSON.stringify(cnt)}

static func _add(results: Array, name: String, cond: bool, detail: String = "") -> void:
	results.append({"name": name, "pass": cond, "detail": detail})

static func _finish(results: Array) -> Dictionary:
	var passed: int = results.filter(func(r): return r["pass"]).size()
	return {"results": results, "passed": passed, "failed": results.size() - passed}

static func _join_arr(arr: Array, sep: String) -> String:
	var s := ""
	for i in range(arr.size()):
		if i > 0:
			s += sep
		s += str(arr[i])
	return s

# ---------------- 地形 49 项自检 ----------------
static func run_terrain_tests() -> Dictionary:
	var results: Array = []
	var tests: Array = [
		["山：中心永禁着，落子被拦下", _t_case_mountain_hard],
		["山：射线扫到永禁着点停止，停止格不计入", _t_case_ray_stop_forbidden],
		["不供气：空点不充当气，棋团被提走", _t_case_no_qi_captured],
		["不供气：点上仍可落子，自身的气照常算", _t_case_no_qi_can_play],
		["不供气只作用中心，邻域点不受影响", _t_case_no_qi_scope],
		["点集 → 中心：AND 两个条件都要满足", _t_case_and],
		["点集 → 中心：OR 任一条件满足即可", _t_case_or],
		["射线：8 个方向，右上对角线从邻接点开始", _t_case_ray_diag],
		["射线：遇到棋子不停止，继续扫到盘边", _t_case_ray_through],
		["射线：截取点含/不含开关", _t_case_ray_cut],
		["射线：截取点不到这条射线就不通过", _t_case_ray_cut_missing],
		["射线：截取点默认不计入段内", _t_case_ray_cut_default],
		["射线：第一个任意子截取，三空成立/差一空失败", _t_case_ray_any_stone],
		["射线：射线内判据 AND/OR 两层", _t_case_ray_cond],
		["射线：射线组 AND/OR 外层", _t_case_ray_group],
		["射线 → 中心：条件满足时允许/禁止中心", _t_case_ray_effect],
		["点集 / 射线 → 中心：匹配则禁落反向生效", _t_case_condition_forbid],
		["中心 → 点集：中心状态控制邻域，不锁中心", _t_case_reverse_lock],
		["中心 → 点集：己方/异方按当前落子方判断", _t_case_reverse_side],
		["中心 → 点集：状态不匹配时己方子 / 异方子结果互换", _t_case_reverse_opposite],
		["中心 → 点集：任意子只要求中心有子", _t_case_reverse_any],
		["中心 → 点集：每个点单独设结果（无子 / 己方子 / 异方子 / 任意子）", _t_case_reverse_per_point],
		["中心 → 点集：进入模式即自动启用反向控制", _t_case_reverse_auto],
		["中心 → 点集：旧存档的匹配结果迁移为逐点结果", _t_case_reverse_legacy],
		["中心 → 射线：中心状态匹配时锁住截断点之前的受控段", _t_case_center_to_ray],
		["中心 → 射线：截断点丢失失效 / 山截断射线", _t_case_center_to_ray_stop],
		["模式互斥：点集模式不能夹带射线", _t_case_mutex_point],
		["模式互斥：射线模式不能夹带点集", _t_case_mutex_ray],
		["模式互斥：中心 → 点集不能夹带射线", _t_case_mutex_reverse],
		["模板校验：射线至少一条判据，截取序号必须有效", _t_case_validate_ray],
		["无控制：只提供中心属性", _t_case_plain],
		["叠加：永禁着优先于准入", _t_case_stack_hard],
		["叠加：中心 → 点集的禁落也生效", _t_case_stack_reverse],
		["提子：一次提走所有气为 0 的异色棋团", _t_case_capture_all],
		["禁自杀：被围死的点不能落子", _t_case_suicide],
		["劫：禁止立即回提", _t_case_ko],
		["虚着：不更新劫基准，双方连续虚着结束对局", _t_case_pass],
		["盘外邻域点按“无子”处理", _t_case_out_of_board],
		["模板校验：山的人工配置可通过", _t_case_mountain_valid],
		["模板校验：邻域点超出模板范围应报错", _t_case_bad_edge],
		["悔棋：恢复落子前的盘面与轮次", _t_case_undo],
		["劫点提示：黑提子后，白回提点被标记为劫点", _t_case_ko_hint],
		["五子棋：地形仍拦落子，不提子 / 不判自杀·劫 / 不终局", _t_case_gomoku_ruleset],
		["导入导出：单模板往返保真 + 四类固定子目录", _t_case_io_template_roundtrip],
		["导入导出：同 id 冲突不覆盖本地模板", _t_case_io_merge_keeps_local],
		["导入导出：模板集按 id 更新", _t_case_io_template_set],
		["导入导出：布阵盘面往返 + 模板引用重映射", _t_case_io_setup_roundtrip],
		["导入导出：实战盘面往返保留劫（基准 / 劫点 / 回提）", _t_case_io_game_ko_roundtrip],
		["导入导出：真文件写入 / 读回 / 坏 JSON 报错", _t_case_io_file_roundtrip],
	]
	for t in tests:
		var res: Dictionary = t[1].call()
		results.append({"name": t[0], "pass": res["ok"], "message": res["message"]})
	return _finish(results)

static func _t_board(n: int) -> Array:
	var b: Array = []
	b.resize(n * n)
	b.fill(0)
	return b

static func _t_attrs(over: Dictionary) -> Dictionary:
	var a := {"permanentForbidden": false, "suppliesQi": true, "vision": 0, "spread": 1, "neighborSurcharge": 0}
	for k in over:
		a[k] = over[k]
	return a

static func _t_ray(over: Dictionary) -> Dictionary:
	var r := {
		"dir": "right", "cut": {"type": "none", "ordinal": 1, "include": false},
		"conditions": [{"type": "empty", "cmp": ">=", "value": 3}], "conditionCombine": "OR",
	}
	for k in over:
		if k == "cut" or k == "conditions":
			r[k] = over[k].duplicate(true)
		else:
			r[k] = over[k]
	return r

static func _t_template(id: String, over: Dictionary) -> Dictionary:
	var base := {
		"id": id, "name": id, "controlMode": "none", "center": {"x": 9, "y": 9},
		"attrs": _t_attrs({}), "points": [], "rays": [],
		"pointCombine": "OR", "rayGroupCombine": "OR",
		"reverse": {"enabled": false, "centerState": "none"},
	}
	for k in over:
		base[k] = over[k]
	return TerrainCore.normalize_template(base)

static func _t_terrain(templates: Array, instances: Array, n: int = 9) -> TerrainCore.TerrainEngine:
	return TerrainCore.TerrainEngine.new(templates, instances, n)

static func _t_game(terrain: TerrainCore.TerrainEngine, n: int = 9, rules: String = "go") -> TerrainCore.TerrainGame:
	return TerrainCore.TerrainGame.new(terrain, n, rules)

static func _t_set_stones(game: TerrainCore.TerrainGame, stones: Array) -> void:
	for s in stones:
		game.board[TerrainCore.idx(s[0], s[1], game.n)] = s[2]

static func _t_assert(errs: Array, cond: bool, msg: String) -> void:
	if not cond:
		errs.append(msg)

static func _t_eq(errs: Array, actual, expected, msg: String) -> void:
	if actual != expected:
		errs.append(msg + " 期望 " + str(expected) + "，实际 " + str(actual))

static func _t_ok(errs: Array) -> Dictionary:
	return {"ok": errs.is_empty(), "message": _join_arr(errs, "；")}

static func _t_case_mountain_hard() -> Dictionary:
	var errs: Array = []
	var m := _t_template("mountain", {"builtin": true, "attrs": _t_attrs({"permanentForbidden": true, "suppliesQi": false, "neighborSurcharge": 255})})
	var terr := _t_terrain([m], [{"uid": "m1", "templateId": "mountain", "cx": 4, "cy": 4}])
	var g := _t_game(terr)
	var r := g.play(4, 4)
	_t_assert(errs, not r["ok"] and r["stage"] == "terrain", "应在地形环节被拦下")
	_t_assert(errs, r["admission"]["hard"], "应标记为永禁着")
	return _t_ok(errs)

static func _t_case_ray_stop_forbidden() -> Dictionary:
	var errs: Array = []
	var m := _t_template("mountain2", {"builtin": true, "attrs": _t_attrs({"permanentForbidden": true, "suppliesQi": false, "neighborSurcharge": 255})})
	var rt := _t_template("rayForbidden", {"controlMode": "rayToCenter", "rays": [_t_ray({"conditions": [{"type": "empty", "cmp": ">=", "value": 3}]})]})
	var terr := _t_terrain([m, rt], [
		{"uid": "m", "templateId": "mountain2", "cx": 7, "cy": 4},
		{"uid": "r", "templateId": "rayForbidden", "cx": 4, "cy": 4},
	])
	var g := _t_game(terr)
	var r := g.play(4, 4)
	_t_assert(errs, not r["ok"] and r["stage"] == "terrain", "山在7，空点只有2个，应被拒")
	terr.set_instances([
		{"uid": "m", "templateId": "mountain2", "cx": 8, "cy": 4},
		{"uid": "r", "templateId": "rayForbidden", "cx": 4, "cy": 4},
	])
	r = g.play(4, 4)
	_t_assert(errs, r["ok"], "山在8，空点5/6/7共3个，应通过")
	return _t_ok(errs)

static func _t_case_no_qi_captured() -> Dictionary:
	var errs: Array = []
	var w := _t_template("wetland", {"controlMode": "none", "attrs": _t_attrs({"suppliesQi": false})})
	var terr := _t_terrain([w], [{"uid": "w", "templateId": "wetland", "cx": 3, "cy": 5}])
	var g := _t_game(terr)
	_t_set_stones(g, [
		[3, 4, TerrainCore.BLACK], [2, 4, TerrainCore.WHITE],
		[4, 4, TerrainCore.WHITE], [3, 3, TerrainCore.WHITE],
	])
	var group := g.get_group(3, 4)
	_t_eq(errs, group["liberties"].size(), 0, "不供气点不应计为气")
	g.turn = TerrainCore.WHITE
	var r := g.play(5, 5)
	_t_assert(errs, r["ok"], "白应能落子")
	_t_eq(errs, r["captured"], 1, "应提走1颗黑子")
	_t_eq(errs, g.board[TerrainCore.idx(3, 4, 9)], TerrainCore.EMPTY, "黑子应被提走")
	return _t_ok(errs)

static func _t_case_no_qi_can_play() -> Dictionary:
	var errs: Array = []
	var w := _t_template("wetland2", {"controlMode": "none", "attrs": _t_attrs({"suppliesQi": false})})
	var terr := _t_terrain([w], [{"uid": "w", "templateId": "wetland2", "cx": 4, "cy": 4}])
	var g := _t_game(terr)
	var r := g.play(4, 4)
	_t_assert(errs, r["ok"], "不供气点仍可落子")
	var group := g.get_group(4, 4)
	_t_assert(errs, group["liberties"].size() > 0, "落在该点的子，自身的气应从邻接空点计算")
	return _t_ok(errs)

static func _t_case_no_qi_scope() -> Dictionary:
	var errs: Array = []
	var w := _t_template("wetland3", {"controlMode": "pointToCenter", "attrs": _t_attrs({"suppliesQi": false}), "points": [{"dx": 0, "dy": 1, "need": "empty"}]})
	var terr := _t_terrain([w], [{"uid": "w", "templateId": "wetland3", "cx": 4, "cy": 4}])
	_t_assert(errs, terr.is_no_qi(4, 4), "中心应不供气")
	_t_assert(errs, not terr.is_no_qi(4, 5), "邻域点仍应供气")
	return _t_ok(errs)

static func _t_case_and() -> Dictionary:
	var errs: Array = []
	var t := _t_template("andGate", {"controlMode": "pointToCenter", "points": [
		{"dx": 0, "dy": 1, "need": "own"}, {"dx": 0, "dy": -1, "need": "own"}], "pointCombine": "AND"})
	var terr := _t_terrain([t], [{"uid": "a", "templateId": "andGate", "cx": 4, "cy": 4}])
	var g := _t_game(terr)
	_t_set_stones(g, [[4, 5, TerrainCore.BLACK]])
	var r := g.play(4, 4)
	_t_assert(errs, not r["ok"] and r["stage"] == "terrain", "只有一个己方子时不应通过")
	g.board[TerrainCore.idx(4, 3, 9)] = TerrainCore.BLACK
	r = g.play(4, 4)
	_t_assert(errs, r["ok"], "两个己方子都在时应通过")
	return _t_ok(errs)

static func _t_case_or() -> Dictionary:
	var errs: Array = []
	var t := _t_template("orGate", {"controlMode": "pointToCenter", "points": [
		{"dx": 0, "dy": 1, "need": "own"}, {"dx": 0, "dy": -1, "need": "own"}], "pointCombine": "OR"})
	var terr := _t_terrain([t], [{"uid": "o", "templateId": "orGate", "cx": 4, "cy": 4}])
	var g := _t_game(terr)
	_t_set_stones(g, [[4, 5, TerrainCore.BLACK]])
	var r := g.play(4, 4)
	_t_assert(errs, r["ok"], "OR 只要一个条件满足就应通过")
	return _t_ok(errs)

static func _t_case_ray_diag() -> Dictionary:
	var errs: Array = []
	_t_eq(errs, TerrainCore.DIRECTIONS.keys().size(), 8, "应有 8 个方向")
	var t := _t_template("rayDiag", {"controlMode": "rayToCenter", "rays": [_t_ray({"dir": "upRight", "conditions": [{"type": "empty", "cmp": ">=", "value": 3}]})]})
	var terr := _t_terrain([t], [])
	var res := terr.evaluate_ray(t["rays"][0], 4, 4, TerrainCore.BLACK, _t_board(9))
	_t_eq(errs, res["cells"][0]["x"], 5, "第一格 x 应为 5")
	_t_eq(errs, res["cells"][0]["y"], 3, "第一格 y 应为 3")
	_t_eq(errs, res["cells"].size(), 4, "19 盘内 9 盘从(4,4)右上应有 4 格")
	_t_eq(errs, res["cells"][0]["index"], 1, "序号应从 1 开始")
	_t_eq(errs, res["cells"][3]["index"], 4, "最后一格序号应为 4")
	_t_assert(errs, res["pass"], "4 个空点应满足 ≥3")
	return _t_ok(errs)

static func _t_case_ray_through() -> Dictionary:
	var errs: Array = []
	var t := _t_template("rayThrough", {"controlMode": "rayToCenter", "rays": [_t_ray({"conditions": [{"type": "own", "cmp": "=", "value": 2}]})]})
	var terr := _t_terrain([t], [])
	var board := _t_board(9)
	board[TerrainCore.idx(5, 4, 9)] = TerrainCore.BLACK
	board[TerrainCore.idx(6, 4, 9)] = TerrainCore.WHITE
	board[TerrainCore.idx(8, 4, 9)] = TerrainCore.BLACK
	var res := terr.evaluate_ray(t["rays"][0], 4, 4, TerrainCore.BLACK, board)
	_t_eq(errs, res["stopType"], "edge", "应扫到盘边")
	_t_eq(errs, res["cells"].size(), 4, "应扫过 5/6/7/8 四格")
	_t_eq(errs, res["counts"]["own"], 2, "己方子应计 2")
	_t_eq(errs, res["counts"]["enemy"], 1, "异方子应计 1")
	_t_eq(errs, res["counts"]["empty"], 1, "空点应计 1")
	_t_assert(errs, res["pass"], "己方子=2 应通过")
	return _t_ok(errs)

static func _t_case_ray_cut() -> Dictionary:
	var errs: Array = []
	var withCut := _t_template("rayCutIn", {"controlMode": "rayToCenter", "rays": [_t_ray({
		"cut": {"type": "own", "ordinal": 1, "include": true},
		"conditions": [{"type": "empty", "cmp": ">=", "value": 2}]})]})
	var withoutCut := _t_template("rayCutOut", {"controlMode": "rayToCenter", "rays": [_t_ray({
		"cut": {"type": "own", "ordinal": 1, "include": false},
		"conditions": [{"type": "empty", "cmp": ">=", "value": 2}]})]})
	var board := _t_board(9)
	board[TerrainCore.idx(7, 4, 9)] = TerrainCore.BLACK
	var terr := _t_terrain([withCut, withoutCut], [])
	var a := terr.evaluate_ray(withCut["rays"][0], 4, 4, TerrainCore.BLACK, board)
	var b := terr.evaluate_ray(withoutCut["rays"][0], 4, 4, TerrainCore.BLACK, board)
	_t_eq(errs, a["segment"].size(), 3, "含截取点：5/6/7 共 3 格")
	_t_eq(errs, a["counts"]["own"], 1, "含截取点时己方子计 1")
	_t_eq(errs, b["segment"].size(), 2, "不含截取点：5/6 共 2 格")
	_t_eq(errs, b["counts"]["own"], 0, "不含截取点时己方子计 0")
	_t_assert(errs, a["pass"] and b["pass"], "两种都应满足空点≥2")
	return _t_ok(errs)

static func _t_case_ray_cut_missing() -> Dictionary:
	var errs: Array = []
	var t := _t_template("rayCutMissing", {"controlMode": "rayToCenter", "rays": [_t_ray({
		"cut": {"type": "enemy", "ordinal": 2, "include": false},
		"conditions": [{"type": "enemy", "cmp": ">=", "value": 0}]})]})
	var board := _t_board(9)
	board[TerrainCore.idx(7, 4, 9)] = TerrainCore.WHITE
	var terr := _t_terrain([t], [])
	var res := terr.evaluate_ray(t["rays"][0], 4, 4, TerrainCore.BLACK, board)
	_t_assert(errs, not res["cutFound"], "只见到 1 个异方子，第 2 个截取点不存在")
	_t_assert(errs, res["cutMissing"], "应标记为截取点缺失")
	_t_eq(errs, res["failReason"], "cutMissing", "失败原因应是截取点缺失")
	_t_eq(errs, res["segment"].size(), 0, "截取点缺失时不应退回整条")
	_t_assert(errs, not res["pass"], "判据本身满足（异方子≥0）也必须整条不通过")
	return _t_ok(errs)

static func _t_case_ray_cut_default() -> Dictionary:
	var errs: Array = []
	var t := _t_template("rayCutDefault", {"controlMode": "rayToCenter", "rays": [{
		"dir": "right", "cut": {"type": "own", "ordinal": 1},
		"conditions": [{"type": "own", "cmp": "=", "value": 0}], "conditionCombine": "AND"}]})
	_t_eq(errs, t["rays"][0]["cut"]["include"], false, "未写 include 时应默认不含截取点")
	var board := _t_board(9)
	board[TerrainCore.idx(7, 4, 9)] = TerrainCore.BLACK
	var terr := _t_terrain([t], [])
	var res := terr.evaluate_ray(t["rays"][0], 4, 4, TerrainCore.BLACK, board)
	_t_assert(errs, res["cutFound"], "应找到截取点")
	_t_eq(errs, res["segment"].size(), 2, "不含截取点时只有 5、6 两格")
	_t_eq(errs, res["counts"]["own"], 0, "截取点本身不计入己方子")
	_t_assert(errs, res["pass"], "段内己方子 0 应通过")
	return _t_ok(errs)

static func _t_case_ray_any_stone() -> Dictionary:
	var errs: Array = []
	var t := _t_template("rayAnyStone", {"controlMode": "rayToCenter", "rays": [_t_ray({
		"cut": {"type": "anyStone", "ordinal": 1, "include": false},
		"conditions": [{"type": "empty", "cmp": ">=", "value": 3}]})]})
	var board := _t_board(9)
	board[TerrainCore.idx(8, 4, 9)] = TerrainCore.WHITE
	var terr := _t_terrain([t], [])
	var res := terr.evaluate_ray(t["rays"][0], 4, 4, TerrainCore.BLACK, board)
	_t_eq(errs, res["segment"].size(), 3, "第一个任意子在 8，段内只有 5/6/7 三格")
	_t_eq(errs, res["counts"]["empty"], 3, "前面有 3 个空点")
	_t_assert(errs, res["pass"], "空点≥3 应通过")
	board[TerrainCore.idx(7, 4, 9)] = TerrainCore.WHITE
	res = terr.evaluate_ray(t["rays"][0], 4, 4, TerrainCore.BLACK, board)
	_t_eq(errs, res["counts"]["empty"], 2, "第一个任意子在 7，前面只有 2 个空点")
	_t_assert(errs, not res["pass"], "空点不足应失败")
	return _t_ok(errs)

static func _t_case_ray_cond() -> Dictionary:
	var errs: Array = []
	var board := _t_board(9)
	board[TerrainCore.idx(7, 4, 9)] = TerrainCore.BLACK
	var t := _t_template("rayCond", {"controlMode": "rayToCenter", "rays": [_t_ray({
		"conditionCombine": "AND",
		"conditions": [{"type": "empty", "cmp": ">=", "value": 3}, {"type": "own", "cmp": "=", "value": 1}]})]})
	var terr := _t_terrain([t], [])
	var res := terr.evaluate_ray(t["rays"][0], 4, 4, TerrainCore.BLACK, board)
	_t_assert(errs, res["pass"], "空3且己1，AND 应通过")
	var t2 := _t_template("rayCond2", {"controlMode": "rayToCenter", "rays": [_t_ray({
		"conditionCombine": "OR",
		"conditions": [{"type": "empty", "cmp": ">=", "value": 99}, {"type": "own", "cmp": "=", "value": 1}]})]})
	var terr2 := _t_terrain([t2], [])
	var res2 := terr2.evaluate_ray(t2["rays"][0], 4, 4, TerrainCore.BLACK, board)
	_t_assert(errs, res2["pass"], "空99失败但己1成立，OR 应通过")
	return _t_ok(errs)

static func _t_case_ray_group() -> Dictionary:
	var errs: Array = []
	var board := _t_board(9)
	for x in [1, 2, 3]:
		board[TerrainCore.idx(x, 4, 9)] = TerrainCore.WHITE
	var t := _t_template("rayGroup", {"controlMode": "rayToCenter", "rayGroupCombine": "AND", "rays": [
		_t_ray({"dir": "left", "conditions": [{"type": "empty", "cmp": ">=", "value": 2}]}),
		_t_ray({"dir": "right", "conditions": [{"type": "empty", "cmp": ">=", "value": 2}]})]})
	var terr := _t_terrain([t], [])
	var set := terr.evaluate_ray_set(t, 4, 4, TerrainCore.BLACK, board)
	_t_assert(errs, not set["pass"], "左边被堵，AND 应失败")
	t["rayGroupCombine"] = "OR"
	set = terr.evaluate_ray_set(t, 4, 4, TerrainCore.BLACK, board)
	_t_assert(errs, set["pass"], "右边空≥2，OR 应通过")
	return _t_ok(errs)

static func _t_case_ray_effect() -> Dictionary:
	var errs: Array = []
	var t := _t_template("rayEffect", {"controlMode": "rayToCenter", "rays": [_t_ray({"conditions": [{"type": "empty", "cmp": ">=", "value": 3}]})]})
	var terr := _t_terrain([t], [{"uid": "r", "templateId": "rayEffect", "cx": 4, "cy": 4}])
	var board := _t_board(9)
	var adm := terr.evaluate_admission(4, 4, TerrainCore.BLACK, board)
	_t_assert(errs, adm["allowed"], "空盘条件满足，允许中心")
	for x in [5, 6, 7, 8]:
		board[TerrainCore.idx(x, 4, 9)] = TerrainCore.WHITE
	adm = terr.evaluate_admission(4, 4, TerrainCore.BLACK, board)
	_t_assert(errs, not adm["allowed"], "右侧被堵，应拒绝中心")
	return _t_ok(errs)

static func _t_case_condition_forbid() -> Dictionary:
	var errs: Array = []
	var pt := _t_template("ptForbid", {"controlMode": "pointToCenter", "conditionMode": "forbid",
		"points": [{"dx": 0, "dy": 1, "need": "own"}]})
	var def := _t_template("ptDefaultMode", {"controlMode": "pointToCenter", "points": []})
	_t_assert(errs, def["conditionMode"] == "allow", "缺省匹配方式应为允许")
	var terr := _t_terrain([pt], [{"uid": "pf", "templateId": "ptForbid", "cx": 4, "cy": 4}])
	var board := _t_board(9)
	var adm := terr.evaluate_admission(4, 4, TerrainCore.BLACK, board)
	_t_assert(errs, adm["allowed"], "点集：条件不匹配时反向放行")
	board[TerrainCore.idx(4, 5, 9)] = TerrainCore.BLACK
	adm = terr.evaluate_admission(4, 4, TerrainCore.BLACK, board)
	_t_assert(errs, not adm["allowed"], "点集：条件匹配且设为禁落时应拒绝")
	var rt := _t_template("rayForbid", {"controlMode": "rayToCenter", "conditionMode": "forbid",
		"rays": [_t_ray({"conditions": [{"type": "empty", "cmp": ">=", "value": 3}]})]})
	var terr2 := _t_terrain([rt], [{"uid": "rf", "templateId": "rayForbid", "cx": 4, "cy": 4}])
	adm = terr2.evaluate_admission(4, 4, TerrainCore.BLACK, _t_board(9))
	_t_assert(errs, not adm["allowed"], "射线：空盘条件通过，禁落模式应拒绝")
	return _t_ok(errs)

static func _t_case_center_to_ray() -> Dictionary:
	var errs: Array = []
	var cut2 := {"type": "empty", "ordinal": 2, "include": false}
	var cond1 := [{"type": "empty", "cmp": ">=", "value": 1}]
	var t := _t_template("rayLock", {"controlMode": "centerToRay", "rays": [_t_ray({"cut": cut2, "conditions": cond1})],
		"reverse": {"enabled": false, "centerState": "own"}})
	_t_assert(errs, t["reverse"]["enabled"], "中心 → 射线应自动启用中心状态分支")
	var terr := _t_terrain([t], [{"uid": "rl", "templateId": "rayLock", "cx": 4, "cy": 4}])
	var board := _t_board(9)
	board[TerrainCore.idx(4, 4, 9)] = TerrainCore.BLACK
	_t_assert(errs, not terr.evaluate_admission(5, 4, TerrainCore.BLACK, board)["allowed"], "中心己方子：第 2 个空点之前的受控段应禁落")
	_t_assert(errs, terr.evaluate_admission(6, 4, TerrainCore.BLACK, board)["allowed"], "截断点默认不含，第 2 个空点本身不应被锁")
	_t_assert(errs, terr.evaluate_admission(8, 4, TerrainCore.BLACK, board)["allowed"], "截断点之后的射线不应受控")
	_t_assert(errs, terr.evaluate_admission(4, 3, TerrainCore.BLACK, board)["allowed"], "射线外上方不受控制")
	_t_assert(errs, terr.evaluate_admission(5, 4, TerrainCore.WHITE, board)["allowed"], "白方看中心不是己方子，不匹配则不受控")
	board[TerrainCore.idx(4, 4, 9)] = TerrainCore.EMPTY
	_t_assert(errs, terr.evaluate_admission(5, 4, TerrainCore.BLACK, board)["allowed"], "中心无子，不匹配则不受控")

	var include_cut := _t_template("rayInclude", {"controlMode": "centerToRay",
		"rays": [_t_ray({"cut": {"type": "empty", "ordinal": 2, "include": true}, "conditions": cond1})],
		"reverse": {"enabled": true, "centerState": "own"}})
	var terr_i := _t_terrain([include_cut], [{"uid": "ri", "templateId": "rayInclude", "cx": 4, "cy": 4}])
	board[TerrainCore.idx(4, 4, 9)] = TerrainCore.BLACK
	_t_assert(errs, not terr_i.evaluate_admission(6, 4, TerrainCore.BLACK, board)["allowed"], "勾选包含截断点时，截断点本身也应落入受控段")

	var missing := _t_template("rayMissing", {"controlMode": "centerToRay",
		"rays": [_t_ray({"cut": {"type": "own", "ordinal": 1, "include": false}, "conditions": cond1})],
		"reverse": {"enabled": true, "centerState": "own"}})
	var terr_m := _t_terrain([missing], [{"uid": "rm", "templateId": "rayMissing", "cx": 4, "cy": 4}])
	board[TerrainCore.idx(4, 4, 9)] = TerrainCore.BLACK
	board[TerrainCore.idx(6, 4, 9)] = TerrainCore.EMPTY
	_t_assert(errs, terr_m.evaluate_admission(5, 4, TerrainCore.BLACK, board)["allowed"], "截断点丢失时整条射线失效，受控段不应禁落")

	var moving := _t_template("rayMoving", {"controlMode": "centerToRay",
		"rays": [_t_ray({"cut": {"type": "anyStone", "ordinal": 1, "include": false}, "conditions": cond1})],
		"reverse": {"enabled": true, "centerState": "own"}})
	var terr_v := _t_terrain([moving], [{"uid": "rv", "templateId": "rayMoving", "cx": 4, "cy": 4}])
	board[TerrainCore.idx(4, 4, 9)] = TerrainCore.BLACK
	board[TerrainCore.idx(6, 4, 9)] = TerrainCore.WHITE
	_t_assert(errs, not terr_v.evaluate_admission(5, 4, TerrainCore.BLACK, board)["allowed"], "截断点在 6 时，5 应落入受控段")
	_t_assert(errs, terr_v.evaluate_admission(7, 4, TerrainCore.BLACK, board)["allowed"], "截断点在 6 时，7 不应受控")
	board[TerrainCore.idx(6, 4, 9)] = TerrainCore.EMPTY
	board[TerrainCore.idx(7, 4, 9)] = TerrainCore.WHITE
	_t_assert(errs, not terr_v.evaluate_admission(6, 4, TerrainCore.BLACK, board)["allowed"], "截断点移到 7 后，6 应按新位置落入受控段")
	_t_assert(errs, terr_v.evaluate_admission(7, 4, TerrainCore.BLACK, board)["allowed"], "截断点移到 7 后，7 本身仍不在受控段")

	var v := TerrainCore.validate_template({"id": "crv", "name": "crv", "controlMode": "centerToRay",
		"center": {"x": 9, "y": 9}, "rays": [{"dir": "right", "conditions": []}]})
	_t_assert(errs, not v["ok"], "中心 → 射线复用射线扫描卡，也应要求至少 1 条计数判据")
	var v_ok := TerrainCore.validate_template({"id": "crv2", "name": "crv2", "controlMode": "centerToRay",
		"center": {"x": 9, "y": 9}, "rays": [_t_ray({"cut": cut2, "conditions": cond1})]})
	_t_assert(errs, v_ok["ok"], "中心 → 射线配置完整的射线卡应通过校验：" + _join_arr(v_ok["errors"], "；"))
	var bad := TerrainCore.validate_template({"id": "crbad", "name": "crbad", "controlMode": "centerToRay",
		"center": {"x": 9, "y": 9}, "points": [{"dx": 0, "dy": 1, "need": "empty"}], "rays": []})
	_t_assert(errs, not bad["ok"], "中心 → 射线缺射线或夹带点集应报错")
	return _t_ok(errs)

static func _t_case_center_to_ray_stop() -> Dictionary:
	var errs: Array = []
	var mtn := SeedTemplates.mountain_template()
	var t := _t_template("rayStop", {"controlMode": "centerToRay", "rays": [
		_t_ray({"dir": "right", "cut": {"type": "none", "ordinal": 1, "include": false},
			"conditions": [{"type": "empty", "cmp": ">=", "value": 1}]})],
		"reverse": {"enabled": true, "centerState": "own"}})
	var terr := _t_terrain([mtn, t], [
		{"uid": "m", "templateId": mtn["id"], "cx": 6, "cy": 4},
		{"uid": "r", "templateId": "rayStop", "cx": 4, "cy": 4},
	])
	var board := _t_board(9)
	board[TerrainCore.idx(4, 4, 9)] = TerrainCore.BLACK
	_t_assert(errs, not terr.evaluate_admission(5, 4, TerrainCore.BLACK, board)["allowed"], "山前仍在射线控制内")
	_t_assert(errs, terr.evaluate_admission(7, 4, TerrainCore.BLACK, board)["allowed"], "山后应被截断，不再受控")
	return _t_ok(errs)

static func _t_case_reverse_auto() -> Dictionary:
	var errs: Array = []
	var t := _t_template("autoReverse", {"controlMode": "centerToPoint",
		"points": [{"dx": 0, "dy": 1, "result": "enemy"}],
		"reverse": {"enabled": false, "centerState": "none"}})
	_t_assert(errs, t["reverse"]["enabled"], "选择中心 → 点集后应自动启用反向控制")
	var terr := _t_terrain([t], [{"uid": "ar", "templateId": "autoReverse", "cx": 4, "cy": 4}])
	var adm := terr.evaluate_admission(4, 5, TerrainCore.BLACK, _t_board(9))
	_t_assert(errs, not adm["allowed"], "自动启用后，中心无子时邻域应禁落")
	var plain := _t_template("noReverse", {"controlMode": "none",
		"reverse": {"enabled": true, "centerState": "own"}})
	_t_assert(errs, not plain["reverse"]["enabled"], "非中心 → 点集模式不应启用反向控制")
	return _t_ok(errs)

static func _t_case_reverse_lock() -> Dictionary:
	var errs: Array = []
	var t := _t_template("camp", {"controlMode": "centerToPoint", "points": [{"dx": 0, "dy": 1, "result": "enemy"}],
		"reverse": {"enabled": true, "centerState": "none"}})
	var terr := _t_terrain([t], [{"uid": "c", "templateId": "camp", "cx": 4, "cy": 4}])
	var board := _t_board(9)
	var centerAdm := terr.evaluate_admission(4, 4, TerrainCore.BLACK, board)
	_t_assert(errs, centerAdm["allowed"], "中心自身不受控制")
	var scopeAdm := terr.evaluate_admission(4, 5, TerrainCore.BLACK, board)
	_t_assert(errs, not scopeAdm["allowed"], "中心无子，下方邻域应禁落")
	return _t_ok(errs)

static func _t_case_reverse_side() -> Dictionary:
	var errs: Array = []
	var t := _t_template("camp2", {"controlMode": "centerToPoint", "points": [{"dx": 0, "dy": 1, "result": "enemy"}],
		"reverse": {"enabled": true, "centerState": "own"}})
	var terr := _t_terrain([t], [{"uid": "c2", "templateId": "camp2", "cx": 4, "cy": 4}])
	var board := _t_board(9)
	board[TerrainCore.idx(4, 4, 9)] = TerrainCore.BLACK
	_t_assert(errs, not terr.evaluate_admission(4, 5, TerrainCore.BLACK, board)["allowed"], "黑方看中心是己方子，邻域禁落")
	_t_assert(errs, terr.evaluate_admission(4, 5, TerrainCore.WHITE, board)["allowed"], "白方看中心是异方子，不匹配，己方子结果翻为异方子，可落")
	return _t_ok(errs)

static func _t_case_reverse_opposite() -> Dictionary:
	var errs: Array = []
	var t := _t_template("bing", {"controlMode": "centerToPoint", "points": [{"dx": 0, "dy": 1, "result": "own"}],
		"reverse": {"enabled": true, "centerState": "own"}})
	var terr := _t_terrain([t], [{"uid": "b", "templateId": "bing", "cx": 4, "cy": 4}])
	var board := _t_board(9)
	var empty := terr.evaluate_admission(4, 5, TerrainCore.BLACK, board)
	_t_assert(errs, not empty["allowed"], "中心无子：不匹配，己方子结果翻为异方子，应禁落")
	board[TerrainCore.idx(4, 4, 9)] = TerrainCore.BLACK
	_t_assert(errs, terr.evaluate_admission(4, 5, TerrainCore.BLACK, board)["allowed"], "中心有己方子：符合设定，邻点可落")
	board[TerrainCore.idx(4, 4, 9)] = TerrainCore.WHITE
	_t_assert(errs, not terr.evaluate_admission(4, 5, TerrainCore.BLACK, board)["allowed"], "中心是异方子：对黑方不匹配，己方子结果翻为异方子，应禁落")
	_t_assert(errs, terr.evaluate_admission(4, 5, TerrainCore.WHITE, board)["allowed"], "同一个中心，对白方符合“有己方子”，邻点可落")
	return _t_ok(errs)

static func _t_case_reverse_any() -> Dictionary:
	var errs: Array = []
	var t := _t_template("anyCenter", {"controlMode": "centerToPoint", "points": [{"dx": 0, "dy": 1, "result": "enemy"}],
		"reverse": {"enabled": true, "centerState": "any"}})
	var terr := _t_terrain([t], [{"uid": "ac", "templateId": "anyCenter", "cx": 4, "cy": 4}])
	var board := _t_board(9)
	_t_assert(errs, terr.evaluate_admission(4, 5, TerrainCore.BLACK, board)["allowed"], "中心无子：不匹配，异方子结果翻为己方子，邻点可落")
	board[TerrainCore.idx(4, 4, 9)] = TerrainCore.BLACK
	_t_assert(errs, not terr.evaluate_admission(4, 5, TerrainCore.BLACK, board)["allowed"], "中心是黑子：满足任意子，邻域对黑方禁落")
	board[TerrainCore.idx(4, 4, 9)] = TerrainCore.WHITE
	_t_assert(errs, not terr.evaluate_admission(4, 5, TerrainCore.BLACK, board)["allowed"], "中心是白子：任意子不分敌我，邻域对黑方也禁落")
	_t_assert(errs, not terr.evaluate_admission(4, 5, TerrainCore.WHITE, board)["allowed"], "任意子对白方同样生效")
	return _t_ok(errs)

static func _t_case_reverse_per_point() -> Dictionary:
	var errs: Array = []
	var t := _t_template("perPoint", {"controlMode": "centerToPoint", "points": [
		{"dx": 0, "dy": 1, "result": "empty"}, {"dx": 1, "dy": 0, "result": "own"},
		{"dx": 0, "dy": -1, "result": "enemy"}, {"dx": -1, "dy": 0, "result": "any"},
	], "reverse": {"enabled": true, "centerState": "own"}})
	var terr := _t_terrain([t], [{"uid": "pp", "templateId": "perPoint", "cx": 4, "cy": 4}])
	var board := _t_board(9)
	# 中心无子：不匹配。无子始终禁落；己方子禁落、异方子放行、任意子放行
	_t_assert(errs, not terr.evaluate_admission(4, 5, TerrainCore.BLACK, board)["allowed"], "无子点应始终禁落")
	_t_assert(errs, not terr.evaluate_admission(5, 4, TerrainCore.BLACK, board)["allowed"], "中心状态不匹配时己方子点应禁落")
	_t_assert(errs, terr.evaluate_admission(4, 3, TerrainCore.BLACK, board)["allowed"], "中心状态不匹配时异方子点应放行")
	_t_assert(errs, terr.evaluate_admission(3, 4, TerrainCore.BLACK, board)["allowed"], "任意子点应始终放行")
	# 中心是黑子：黑方匹配。己方子放行、异方子禁落
	board[TerrainCore.idx(4, 4, 9)] = TerrainCore.BLACK
	_t_assert(errs, not terr.evaluate_admission(4, 5, TerrainCore.BLACK, board)["allowed"], "无子点不受中心状态影响")
	_t_assert(errs, terr.evaluate_admission(5, 4, TerrainCore.BLACK, board)["allowed"], "中心状态匹配时己方子点应放行")
	_t_assert(errs, not terr.evaluate_admission(4, 3, TerrainCore.BLACK, board)["allowed"], "中心状态匹配时异方子点应禁落")
	_t_assert(errs, terr.evaluate_admission(3, 4, TerrainCore.BLACK, board)["allowed"], "任意子点不受中心状态影响")
	return _t_ok(errs)

static func _t_case_reverse_legacy() -> Dictionary:
	var errs: Array = []
	var legacy := {
		"id": "legacy", "name": "legacy", "controlMode": "centerToPoint", "center": {"x": 4, "y": 4},
		"points": [{"dx": 0, "dy": 1, "need": "empty"}],
		"reverse": {"enabled": true, "centerState": "own", "outcome": "allow"},
	}
	var t := TerrainCore.normalize_template(legacy)
	_t_assert(errs, str((t["points"][0] as Dictionary).get("result", "")) == "own", "旧存档「允许落」应迁移为逐点「己方子」")
	_t_assert(errs, not (t["reverse"] as Dictionary).has("outcome"), "新数据不应再写 outcome 字段")
	var terr := _t_terrain([t], [{"uid": "lg", "templateId": "legacy", "cx": 4, "cy": 4}])
	var board := _t_board(9)
	_t_assert(errs, not terr.evaluate_admission(4, 5, TerrainCore.BLACK, board)["allowed"], "旧存档迁移后中心无子应禁落")
	board[TerrainCore.idx(4, 4, 9)] = TerrainCore.BLACK
	_t_assert(errs, terr.evaluate_admission(4, 5, TerrainCore.BLACK, board)["allowed"], "旧存档迁移后中心有己方子应放行")
	return _t_ok(errs)

static func _t_case_mutex_point() -> Dictionary:
	var errs: Array = []
	var t := _t_template("badMix1", {"controlMode": "pointToCenter", "points": [{"dx": 1, "dy": 0, "need": "empty"}], "rays": [_t_ray({})]})
	var v := TerrainCore.validate_template(t)
	_t_assert(errs, not v["ok"], "点集模式带射线应报错")
	_t_assert(errs, _join_arr(v["errors"], "；").find("互斥") >= 0, "错误里应说明互斥")
	return _t_ok(errs)

static func _t_case_mutex_ray() -> Dictionary:
	var errs: Array = []
	var t := _t_template("badMix2", {"controlMode": "rayToCenter", "points": [{"dx": 1, "dy": 0, "need": "empty"}], "rays": [_t_ray({})]})
	var v := TerrainCore.validate_template(t)
	_t_assert(errs, not v["ok"], "射线模式带点集应报错")
	return _t_ok(errs)

static func _t_case_mutex_reverse() -> Dictionary:
	var errs: Array = []
	var t := _t_template("badMix3", {"controlMode": "centerToPoint", "points": [{"dx": 1, "dy": 0, "need": "empty"}],
		"rays": [_t_ray({})], "reverse": {"enabled": true, "centerState": "own"}})
	var v := TerrainCore.validate_template(t)
	_t_assert(errs, not v["ok"], "中心 → 点集带射线应报错")
	return _t_ok(errs)

static func _t_case_validate_ray() -> Dictionary:
	var errs: Array = []
	var noCond := _t_template("noCond", {"controlMode": "rayToCenter", "rays": [_t_ray({"conditions": []})]})
	var v1 := TerrainCore.validate_template(noCond)
	_t_assert(errs, not v1["ok"], "没有判据应报错")
	var badOrdinal := _t_template("badOrdinal", {"controlMode": "rayToCenter", "rays": [_t_ray({"cut": {"type": "own", "ordinal": 19, "include": true}})]})
	var v2 := TerrainCore.validate_template(badOrdinal)
	_t_assert(errs, not v2["ok"], "截取序号 19 应报错")
	var dup := _t_template("dupCond", {"controlMode": "rayToCenter", "rays": [_t_ray({"conditions": [
		{"type": "empty", "cmp": ">=", "value": 1}, {"type": "empty", "cmp": "<=", "value": 1}]})]})
	var v3 := TerrainCore.validate_template(dup)
	_t_assert(errs, not v3["ok"], "同一条射线重复计数类型应报错")
	return _t_ok(errs)

static func _t_case_plain() -> Dictionary:
	var errs: Array = []
	var t := _t_template("plain", {"controlMode": "none"})
	var v := TerrainCore.validate_template(t)
	_t_assert(errs, v["ok"], "无控制模板应通过校验：" + _join_arr(v["errors"], "；"))
	var terr := _t_terrain([t], [{"uid": "p", "templateId": "plain", "cx": 4, "cy": 4}])
	var adm := terr.evaluate_admission(4, 4, TerrainCore.BLACK, _t_board(9))
	_t_assert(errs, adm["allowed"], "无控制模板不应限制落子")
	return _t_ok(errs)

static func _t_case_stack_hard() -> Dictionary:
	var errs: Array = []
	var allow := _t_template("allowAll", {"controlMode": "none"})
	var mountain := _t_template("mountain3", {"controlMode": "none", "builtin": true, "attrs": _t_attrs({"permanentForbidden": true, "suppliesQi": false, "neighborSurcharge": 255})})
	var terr := _t_terrain([allow, mountain], [
		{"uid": "a", "templateId": "allowAll", "cx": 4, "cy": 4},
		{"uid": "m", "templateId": "mountain3", "cx": 4, "cy": 4}])
	var g := _t_game(terr)
	var r := g.play(4, 4)
	_t_assert(errs, not r["ok"] and r["stage"] == "terrain", "永禁着应压过准入")
	_t_assert(errs, r["admission"]["hard"], "应标记为永禁着")
	return _t_ok(errs)

static func _t_case_stack_reverse() -> Dictionary:
	var errs: Array = []
	var allow := _t_template("allowAll2", {"controlMode": "none"})
	var gate := _t_template("gate", {"controlMode": "centerToPoint", "points": [{"dx": 1, "dy": 0, "result": "enemy"}],
		"reverse": {"enabled": true, "centerState": "none"}})
	var terr := _t_terrain([allow, gate], [
		{"uid": "a", "templateId": "allowAll2", "cx": 4, "cy": 4},
		{"uid": "g", "templateId": "gate", "cx": 3, "cy": 4}])
	var g := _t_game(terr)
	var r := g.play(4, 4)
	_t_assert(errs, not r["ok"] and r["stage"] == "terrain", "中心 → 点集应禁止这个邻域点")
	return _t_ok(errs)

static func _t_case_capture_all() -> Dictionary:
	var errs: Array = []
	var terr := _t_terrain([], [])
	var g := _t_game(terr)
	_t_set_stones(g, [
		[2, 3, TerrainCore.BLACK], [4, 3, TerrainCore.BLACK], [3, 2, TerrainCore.BLACK],
		[2, 5, TerrainCore.BLACK], [4, 5, TerrainCore.BLACK], [3, 6, TerrainCore.BLACK],
		[3, 3, TerrainCore.WHITE], [3, 5, TerrainCore.WHITE]])
	var r := g.play(3, 4)
	_t_assert(errs, r["ok"], "黑应能落子")
	_t_eq(errs, r["captured"], 2, "应一次提走2颗白子")
	_t_eq(errs, g.board[TerrainCore.idx(3, 3, 9)], TerrainCore.EMPTY, "白(3,3)应被提")
	_t_eq(errs, g.board[TerrainCore.idx(3, 5, 9)], TerrainCore.EMPTY, "白(3,5)应被提")
	return _t_ok(errs)

static func _t_case_suicide() -> Dictionary:
	var errs: Array = []
	var terr := _t_terrain([], [])
	var g := _t_game(terr)
	_t_set_stones(g, [
		[3, 4, TerrainCore.WHITE], [5, 4, TerrainCore.WHITE],
		[4, 3, TerrainCore.WHITE], [4, 5, TerrainCore.WHITE]])
	var r := g.play(4, 4)
	_t_assert(errs, not r["ok"] and r["stage"] == "suicide", "应判自杀")
	_t_eq(errs, g.board[TerrainCore.idx(4, 4, 9)], TerrainCore.EMPTY, "棋盘应回到落子前")
	return _t_ok(errs)

static func _t_case_ko() -> Dictionary:
	var errs: Array = []
	var terr := _t_terrain([], [])
	var g := _t_game(terr)
	_t_set_stones(g, [
		[4, 4, TerrainCore.WHITE], [3, 5, TerrainCore.WHITE], [5, 5, TerrainCore.WHITE], [4, 6, TerrainCore.WHITE],
		[3, 4, TerrainCore.BLACK], [5, 4, TerrainCore.BLACK], [4, 3, TerrainCore.BLACK]])
	var r := g.play(4, 5)
	_t_assert(errs, r["ok"], "黑提白应成功")
	_t_eq(errs, r["captured"], 1, "黑应提1子")
	r = g.play(4, 4)
	_t_assert(errs, not r["ok"] and r["stage"] == "ko", "白立即回提应被禁止")
	_t_eq(errs, g.board[TerrainCore.idx(4, 4, 9)], TerrainCore.EMPTY, "回提被拒后，棋盘应保持黑提子后的样子")
	_t_eq(errs, g.board[TerrainCore.idx(4, 5, 9)], TerrainCore.BLACK, "黑子应还在(4,5)")
	return _t_ok(errs)

static func _t_case_pass() -> Dictionary:
	var errs: Array = []
	var terr := _t_terrain([], [])
	var g := _t_game(terr)
	_t_set_stones(g, [
		[4, 4, TerrainCore.WHITE], [3, 5, TerrainCore.WHITE], [5, 5, TerrainCore.WHITE], [4, 6, TerrainCore.WHITE],
		[3, 4, TerrainCore.BLACK], [5, 4, TerrainCore.BLACK], [4, 3, TerrainCore.BLACK]])
	var r := g.play(4, 5)
	_t_assert(errs, r["ok"], "黑提白应成功")
	var baselineBefore := TerrainCore.copy_board(g.baseline)
	r = g.do_pass()
	_t_assert(errs, r["ok"], "白应能虚着")
	_t_assert(errs, TerrainCore.boards_equal(g.baseline, baselineBefore), "虚着不应更新劫基准")
	r = g.do_pass()
	_t_assert(errs, r["ok"] and g.ended, "双方连续虚着应结束对局")
	_t_assert(errs, g.result.find("未计分") >= 0, "结果应注明未计分")
	return _t_ok(errs)

static func _t_case_out_of_board() -> Dictionary:
	var errs: Array = []
	var t := _t_template("edgeEmpty", {"controlMode": "pointToCenter", "center": {"x": 9, "y": 9},
		"points": [{"dx": -3, "dy": 0, "need": "empty"}]})
	var terr := _t_terrain([t], [{"uid": "e", "templateId": "edgeEmpty", "cx": 1, "cy": 4}])
	var g := _t_game(terr)
	var r := g.play(1, 4)
	_t_assert(errs, r["ok"], "盘外邻域点视为无子，empty 条件应通过")
	var t2 := _t_template("edgeOwn", {"controlMode": "pointToCenter", "center": {"x": 9, "y": 9},
		"points": [{"dx": -3, "dy": 0, "need": "own"}]})
	var terr2 := _t_terrain([t2], [{"uid": "e2", "templateId": "edgeOwn", "cx": 1, "cy": 4}])
	var g2 := _t_game(terr2)
	r = g2.play(1, 4)
	_t_assert(errs, not r["ok"] and r["stage"] == "terrain", "盘外没有己方子，own 条件应失败")
	return _t_ok(errs)

static func _t_case_mountain_valid() -> Dictionary:
	var errs: Array = []
	var mountain := _t_template("mountainX", {"controlMode": "none", "builtin": true, "attrs": _t_attrs({
		"permanentForbidden": true, "suppliesQi": false, "vision": 0, "spread": 1, "neighborSurcharge": 255})})
	var v := TerrainCore.validate_template(mountain)
	_t_assert(errs, v["ok"], "山应通过校验：" + _join_arr(v["errors"], "；"))
	_t_eq(errs, v["template"]["attrs"]["neighborSurcharge"], 255, "加价应为255")
	var seed_m := SeedTemplates.mountain_template()
	_t_eq(errs, str(seed_m.get("marker", "")), "mountain", "内置山应为专用上三角图形")
	var norm_m := TerrainCore.normalize_template(seed_m)
	_t_eq(errs, str(norm_m.get("marker", "")), "mountain", "内置山上三角应能通过归一化")
	var raw_user := {"id": "u", "name": "u", "controlMode": "none", "center": {"x": 9, "y": 9},
		"attrs": _t_attrs({}), "points": [], "rays": [], "marker": "mountain"}
	_t_eq(errs, str(TerrainCore.normalize_template(raw_user).get("marker", "")), "dot", "玩家模板不能用内置山专用图形")
	var fake := _t_template("fakeMountain", {"controlMode": "none", "attrs": _t_attrs({"permanentForbidden": true, "suppliesQi": false})})
	_t_assert(errs, not fake["attrs"]["permanentForbidden"], "只有内置模板才能携带永禁着")
	return _t_ok(errs)

static func _t_case_bad_edge() -> Dictionary:
	var errs: Array = []
	var t := _t_template("badEdge", {"controlMode": "pointToCenter", "center": {"x": 0, "y": 0},
		"points": [{"dx": -1, "dy": 0, "need": "empty"}]})
	var v := TerrainCore.validate_template(t)
	_t_assert(errs, not v["ok"], "应报错")
	return _t_ok(errs)

static func _t_case_undo() -> Dictionary:
	var errs: Array = []
	var terr := _t_terrain([], [])
	var g := _t_game(terr)
	var r := g.play(4, 4)
	_t_assert(errs, r["ok"], "黑应能落子")
	_t_eq(errs, g.turn, TerrainCore.WHITE, "落子后应轮到白")
	var u := g.undo()
	_t_assert(errs, u["ok"], "应能悔棋")
	_t_eq(errs, g.turn, TerrainCore.BLACK, "悔棋后应回到黑方")
	_t_eq(errs, g.moveNo, 0, "悔棋后手数应回到0")
	_t_eq(errs, g.board[TerrainCore.idx(4, 4, 9)], TerrainCore.EMPTY, "悔棋后棋子应消失")
	return _t_ok(errs)

static func _t_case_ko_hint() -> Dictionary:
	var errs: Array = []
	var terr := _t_terrain([], [])
	var g := _t_game(terr)
	_t_set_stones(g, [
		[4, 4, TerrainCore.WHITE], [3, 5, TerrainCore.WHITE], [5, 5, TerrainCore.WHITE], [4, 6, TerrainCore.WHITE],
		[3, 4, TerrainCore.BLACK], [5, 4, TerrainCore.BLACK], [4, 3, TerrainCore.BLACK]])
	var r := g.play(4, 5)
	_t_assert(errs, r["ok"], "黑提白应成功")
	var kos := g.find_ko_points()
	_t_assert(errs, kos.any(func(p): return p["x"] == 4 and p["y"] == 4), "应提示(4,4)是劫点")
	# 普通落子（未提子）不应产生劫点，覆盖快速路径的 added=1/removed=0 分支
	var g2 := _t_game(terr)
	var r2 := g2.play(0, 0)
	_t_assert(errs, r2["ok"] and g2.find_ko_points().is_empty(), "普通落子不应有劫点")
	_t_eq(errs, TerrainCore.hash_board([0, 1, -1, 0]), "0,1,-1,0", "地形盘面指纹格式")
	return _t_ok(errs)

static func _t_case_gomoku_ruleset() -> Dictionary:
	var errs: Array = []
	# 地形准入仍然生效：山中心禁落
	var m := _t_template("mountainG", {"builtin": true, "attrs": _t_attrs({"permanentForbidden": true, "suppliesQi": false, "neighborSurcharge": 255})})
	var terr := _t_terrain([m], [{"uid": "mg", "templateId": "mountainG", "cx": 4, "cy": 4}])
	var g := _t_game(terr, 9, "gomoku")
	var r := g.play(4, 4)
	_t_assert(errs, not r["ok"] and r["stage"] == "terrain", "五子棋仍受地形准入限制：山中心应禁落")
	_t_assert(errs, g.find_ko_points().is_empty(), "五子棋不应给出劫点")

	# 无气点可落：围棋里这是自杀
	var terr2 := _t_terrain([], [])
	var g2 := _t_game(terr2, 9, "gomoku")
	_t_set_stones(g2, [[3, 4, TerrainCore.WHITE], [5, 4, TerrainCore.WHITE],
		[4, 3, TerrainCore.WHITE], [4, 5, TerrainCore.WHITE]])
	var probe := g2.probe(4, 4)
	_t_assert(errs, probe["ok"], "五子棋探针不应因无气被拒")
	r = g2.play(4, 4)
	_t_assert(errs, r["ok"] and g2.board[TerrainCore.idx(4, 4, 9)] == TerrainCore.BLACK, "五子棋：无气点仍可落子")

	# 围住不提子
	var g3 := _t_game(terr2, 9, "gomoku")
	_t_set_stones(g3, [[4, 4, TerrainCore.BLACK], [3, 4, TerrainCore.WHITE],
		[5, 4, TerrainCore.WHITE], [4, 3, TerrainCore.WHITE]])
	g3.turn = TerrainCore.WHITE
	r = g3.play(4, 5)
	_t_assert(errs, r["ok"] and r["captured"] == 0, "五子棋不应提子")
	_t_eq(errs, g3.board[TerrainCore.idx(4, 4, 9)], TerrainCore.BLACK, "被围的黑子应留在盘上")

	# 双虚着不终局；五连不终局
	g3.do_pass()
	g3.do_pass()
	_t_assert(errs, not g3.ended, "五子棋双虚着不应终局")
	for i in range(5):
		g3.board[TerrainCore.idx(i, 0, 9)] = TerrainCore.BLACK
	_t_assert(errs, not g3.ended, "五子棋连成五子也不应终局")
	return _t_ok(errs)

# ---------------- 四层导入导出 ----------------

static func _t_case_io_template_roundtrip() -> Dictionary:
	var errs: Array = []
	var t := _t_template("tpl_cp", {
		"name": "中心点集", "controlMode": "centerToPoint",
		"center": {"x": 9, "y": 9},
		"points": [
			{"dx": 0, "dy": 1, "result": "empty"}, {"dx": 1, "dy": 0, "result": "own"},
			{"dx": 0, "dy": -1, "result": "enemy"}, {"dx": -1, "dy": 0, "result": "any"},
		],
		"reverse": {"enabled": true, "centerState": "enemy"},
		"color": "#3f6fa8", "marker": "star5", "note": "导出说明",
	})
	var payload := TerrainIO.template_payload(t)
	_t_eq(errs, str(payload.get("format", "")), TerrainIO.FORMAT_TEMPLATE, "format 标记")
	_t_eq(errs, int(payload.get("version", 0)), TerrainIO.FORMAT_VERSION, "version")
	_t_eq(errs, TerrainIO.io_dir().get_file(), TerrainIO.IO_FOLDER, "根目录应为「点棋_导入导出」")
	var seen_dirs := {}
	for pair in [[TerrainIO.KIND_TEMPLATE, "模板"], [TerrainIO.KIND_TEMPLATE_SET, "模板集"],
			[TerrainIO.KIND_SETUP, "布阵"], [TerrainIO.KIND_GAME, "实战"]]:
		var d := TerrainIO.io_dir(str(pair[0]))
		_t_assert(errs, DirAccess.dir_exists_absolute(d), "固定子目录应存在：" + d)
		_t_eq(errs, d.get_file(), str(pair[1]), "子目录名")
		seen_dirs[d] = true
	_t_eq(errs, seen_dirs.size(), 4, "四层应各有一个固定子文件夹")
	# 旧版直接放在根目录的文件，启动迁移应归入对应子目录
	var legacy_name := "_t_legacy_io.json"
	var legacy_dst := TerrainIO.io_dir(TerrainIO.KIND_TEMPLATE).path_join(legacy_name)
	DirAccess.remove_absolute(legacy_dst)
	var legacy_src := TerrainIO.io_root().path_join(legacy_name)
	var w_legacy := TerrainIO.write_payload(legacy_src, payload)
	_t_assert(errs, w_legacy["ok"], "旧文件写入应成功：" + str(w_legacy.get("error", "")))
	_t_assert(errs, TerrainIO.migrate_root_files() >= 1, "根目录旧文件应被迁移")
	_t_assert(errs, FileAccess.file_exists(legacy_dst), "旧模板应落到模板子目录")
	_t_assert(errs, not FileAccess.file_exists(legacy_src), "根目录旧文件应已移走")
	DirAccess.remove_absolute(legacy_dst)
	var back = JSON.parse_string(JSON.stringify(payload))
	if typeof(back) != TYPE_DICTIONARY:
		errs.append("单模板 JSON 往返失败")
		return _t_ok(errs)
	var res := TerrainIO.parse_template_payload(back)
	_t_assert(errs, res["ok"], "单模板应能解析：" + str(res.get("error", "")))
	var t2: Dictionary = res.get("template", {})
	_t_eq(errs, str(t2.get("name", "")), "中心点集", "名称应保留")
	_t_eq(errs, str(t2.get("note", "")), "导出说明", "说明应保留")
	var pts: Array = t2.get("points", [])
	_t_eq(errs, pts.size(), 4, "受控点数")
	if pts.size() == 4:
		_t_eq(errs, str(pts[3].get("result", "")), "any", "逐点结果应保留")
	_t_eq(errs, str((t2.get("reverse", {}) as Dictionary).get("centerState", "")), "enemy", "中心状态应保留")
	_t_eq(errs, TerrainIO.fingerprint(t2), TerrainIO.fingerprint(t), "配置指纹应一致")
	return _t_ok(errs)

static func _t_case_io_merge_keeps_local() -> Dictionary:
	var errs: Array = []
	var local := _t_template("tpl_a", {"name": "车", "controlMode": "pointToCenter",
		"points": [{"dx": 1, "dy": 0, "need": "empty"}]})
	var incoming := local.duplicate(true)
	incoming["name"] = "车（改）"
	incoming["points"] = [{"dx": 0, "dy": 1, "need": "own"}]
	var m := TerrainIO.merge_templates([local], [incoming], false)
	var arr: Array = m["templates"]
	_t_eq(errs, arr.size(), 2, "盘面导入遇到同 id 不同内容应新增，不能覆盖")
	if arr.size() == 2:
		_t_eq(errs, str(arr[0].get("name", "")), "车", "本地模板名不应变")
		_t_assert(errs, str(arr[1].get("id", "")) != "tpl_a", "新模板应换新 id")
		_t_eq(errs, str(m["id_map"].get("tpl_a", "")), str(arr[1].get("id", "")), "id 映射应指向新模板")
	var dup := TerrainIO.merge_templates(arr, [incoming], false)
	_t_eq(errs, int(dup["reused"]), 1, "内容一致应复用而不是再来一份")
	_t_eq(errs, (dup["templates"] as Array).size(), 2, "复用不应新增")
	var upd := local.duplicate(true)
	upd["name"] = "车（改）"
	upd["points"] = [{"dx": 0, "dy": 1, "need": "own"}]
	var m2 := TerrainIO.merge_templates([local], [upd], true)
	_t_eq(errs, int(m2["updated"]), 1, "模板集导入同 id 应更新")
	_t_eq(errs, (m2["templates"] as Array).size(), 1, "更新不应新增")
	_t_eq(errs, str(m2["templates"][0].get("name", "")), "车（改）", "更新后的名称")
	return _t_ok(errs)

static func _t_case_io_template_set() -> Dictionary:
	var errs: Array = []
	var mtn := SeedTemplates.mountain_template()
	var a := _t_template("tpl_a", {"name": "车", "controlMode": "pointToCenter",
		"points": [{"dx": 1, "dy": 0, "need": "empty"}]})
	var b := _t_template("tpl_b", {"name": "马", "controlMode": "centerToRay", "rays": [_t_ray({})]})
	var payload := TerrainIO.template_set_payload([mtn, a, b])
	_t_eq(errs, (payload["templates"] as Array).size(), 2, "模板集不应带内置山")
	var back = JSON.parse_string(JSON.stringify(payload))
	if typeof(back) != TYPE_DICTIONARY:
		errs.append("模板集 JSON 往返失败")
		return _t_ok(errs)
	_t_eq(errs, TerrainIO.detect_kind(back), TerrainIO.KIND_TEMPLATE_SET, "类型识别")
	var parsed := TerrainIO.parse_template_set_payload(back)
	_t_assert(errs, parsed["ok"], "模板集应能解析：" + str(parsed.get("error", "")))
	_t_eq(errs, (parsed["templates"] as Array).size(), 2, "解析出的模板数")
	var changed := a.duplicate(true)
	changed["name"] = "车（新版）"
	changed["points"] = [{"dx": 0, "dy": 1, "need": "own"}]
	var m := TerrainIO.merge_templates([mtn, a], [changed, b], true)
	_t_eq(errs, int(m["updated"]), 1, "同 id 应更新")
	_t_eq(errs, int(m["added"]), 1, "新 id 应新增")
	_t_eq(errs, (m["templates"] as Array).size(), 3, "合并后总数（含山）")
	_t_eq(errs, str(m["templates"][1].get("name", "")), "车（新版）", "更新应落在同一条模板上")
	return _t_ok(errs)

static func _t_case_io_setup_roundtrip() -> Dictionary:
	var errs: Array = []
	var mtn := SeedTemplates.mountain_template()
	var a := _t_template("tpl_a", {"name": "车", "controlMode": "pointToCenter",
		"points": [{"dx": 1, "dy": 0, "need": "empty"}]})
	var b := _t_template("tpl_b", {"name": "没用", "controlMode": "pointToCenter",
		"points": [{"dx": 1, "dy": 0, "need": "empty"}]})
	var insts := [
		{"uid": "i1", "templateId": "tpl_a", "cx": 2, "cy": 3},
		{"uid": "i2", "templateId": SeedTemplates.BUILTIN_ID, "cx": 5, "cy": 5},
	]
	var payload := TerrainIO.setup_payload(9, insts, [mtn, a, b])
	_t_eq(errs, (payload["templates"] as Array).size(), 1, "布阵只带用到的自建模板")
	var back = JSON.parse_string(JSON.stringify(payload))
	if typeof(back) != TYPE_DICTIONARY:
		errs.append("布阵 JSON 往返失败")
		return _t_ok(errs)
	_t_eq(errs, TerrainIO.detect_kind(back), TerrainIO.KIND_SETUP, "类型识别")
	var parsed := TerrainIO.parse_setup_payload(back)
	_t_assert(errs, parsed["ok"], "布阵应能解析：" + str(parsed.get("error", "")))
	_t_eq(errs, int(parsed.get("boardSize", 0)), 9, "边长")
	_t_eq(errs, (parsed["instances"] as Array).size(), 2, "地形数")
	# 本地同 id 模板已被改过：盘面导入必须换新 id，并把地形引用一起改过去
	var local := a.duplicate(true)
	local["points"] = [{"dx": 0, "dy": 1, "need": "own"}]
	var m := TerrainIO.merge_templates([mtn, local], parsed["templates"], false)
	_t_eq(errs, (m["templates"] as Array).size(), 3, "冲突模板应另存一份")
	var resolved := TerrainIO.resolve_instances(parsed["instances"], m["templates"], m["id_map"], 9)
	_t_assert(errs, resolved["ok"], "地形引用应能解析：" + str(resolved.get("errors", [])))
	var out_insts: Array = resolved["instances"]
	_t_eq(errs, out_insts.size(), 2, "重映射后地形数")
	if out_insts.size() == 2:
		_t_assert(errs, str(out_insts[0]["templateId"]) != "tpl_a", "地形应指向新 id")
		var ids := {}
		for t in m["templates"]:
			ids[str(t["id"])] = true
		_t_assert(errs, ids.has(str(out_insts[0]["templateId"])), "重映射后的模板应存在")
		_t_eq(errs, str(out_insts[1]["templateId"]), SeedTemplates.BUILTIN_ID, "内置山引用保持不变")
	# 换个盘面尺寸 / 越界中心应被拒绝
	var bad := parsed.duplicate(true)
	bad["instances"] = [{"uid": "x", "templateId": "tpl_a", "cx": 9, "cy": 0}]
	var bad_res := TerrainIO.parse_setup_payload(bad)
	_t_assert(errs, not bad_res["ok"], "越界地形应被拒绝")
	return _t_ok(errs)

static func _t_case_io_game_ko_roundtrip() -> Dictionary:
	var errs: Array = []
	var g := _t_game(_t_terrain([], []))
	_t_set_stones(g, [
		[4, 4, TerrainCore.WHITE], [3, 5, TerrainCore.WHITE], [5, 5, TerrainCore.WHITE], [4, 6, TerrainCore.WHITE],
		[3, 4, TerrainCore.BLACK], [5, 4, TerrainCore.BLACK], [4, 3, TerrainCore.BLACK]])
	var r := g.play(4, 5)
	_t_assert(errs, r["ok"] and int(r["captured"]) == 1, "先造一个黑提白的劫形")
	var ko_before: Array = g.find_ko_points()
	_t_assert(errs, not ko_before.is_empty(), "提子后应有劫点")
	var payload := TerrainIO.game_payload(g, [], [])
	_t_eq(errs, str(payload.get("format", "")), TerrainIO.FORMAT_GAME, "format 标记")
	_t_eq(errs, int(payload.get("boardSize", 0)), 9, "导出边长")
	_t_eq(errs, (payload["state"]["baseline"] as Array).size(), 81, "应导出劫基准盘")
	_t_eq(errs, str(payload["state"]["baselineHash"]), g.baselineHash, "应导出劫基准指纹")
	var back = JSON.parse_string(JSON.stringify(payload))
	if typeof(back) != TYPE_DICTIONARY:
		errs.append("实战 JSON 往返失败")
		return _t_ok(errs)
	_t_eq(errs, TerrainIO.detect_kind(back), TerrainIO.KIND_GAME, "类型识别")
	var parsed := TerrainIO.parse_game_payload(back)
	_t_assert(errs, parsed["ok"], "实战应能解析：" + str(parsed.get("error", "")))
	_t_eq(errs, str(parsed.get("ruleset", "")), "go", "规则")
	var g2 := _t_game(_t_terrain([], []))
	g2.restore(parsed["state"])
	_t_assert(errs, TerrainCore.boards_equal(g.board, g2.board), "盘面应一致")
	_t_eq(errs, g2.turn, g.turn, "轮次应一致")
	_t_eq(errs, int(g2.caps[TerrainCore.BLACK]), int(g.caps[TerrainCore.BLACK]), "黑提子数应一致")
	_t_eq(errs, int(g2.caps[TerrainCore.WHITE]), int(g.caps[TerrainCore.WHITE]), "白提子数应一致")
	_t_eq(errs, g2.moveNo, g.moveNo, "手数应一致")
	_t_eq(errs, g2.baselineHash, g.baselineHash, "劫基准指纹应一致")
	_t_assert(errs, TerrainCore.boards_equal(g2.baseline, g.baseline), "劫基准盘应一致")
	var ko_after: Array = g2.find_ko_points()
	_t_eq(errs, ko_after.size(), ko_before.size(), "劫点数应一致")
	var back_r := g2.play(4, 4)
	_t_assert(errs, not back_r["ok"] and back_r["stage"] == "ko", "还原后立即回提仍应被劫拦下")
	return _t_ok(errs)

static func _t_case_io_file_roundtrip() -> Dictionary:
	var errs: Array = []
	var dir := "user://io_selftest"
	var path := dir + "/tpl.json"
	var t := _t_template("tpl_file", {"name": "文件往返", "controlMode": "pointToCenter",
		"points": [{"dx": 1, "dy": 0, "need": "empty"}]})
	var w := TerrainIO.write_payload(path, TerrainIO.template_payload(t))
	_t_assert(errs, w["ok"], "写入文件应成功：" + str(w.get("error", "")))
	var r := TerrainIO.read_file(path)
	_t_assert(errs, r["ok"], "读回文件应成功：" + str(r.get("error", "")))
	_t_eq(errs, str(r.get("kind", "")), TerrainIO.KIND_TEMPLATE, "读回的类型")
	var p := TerrainIO.parse_template_payload(r.get("data", {}))
	_t_assert(errs, p["ok"], "读回的模板应可解析")
	if p["ok"]:
		_t_eq(errs, TerrainIO.fingerprint(p["template"]), TerrainIO.fingerprint(t), "文件往返后配置应一致")
	var bad_path := dir + "/bad.json"
	var f := FileAccess.open(bad_path, FileAccess.WRITE)
	if f != null:
		f.store_string("{ 这不是 JSON")
		f.close()
	var bad := TerrainIO.read_file(bad_path)
	_t_assert(errs, not bad["ok"], "坏 JSON 应报错而不是当成模板")
	var d := DirAccess.open(dir)
	if d != null:
		d.remove("tpl.json")
		d.remove("bad.json")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	return _t_ok(errs)
