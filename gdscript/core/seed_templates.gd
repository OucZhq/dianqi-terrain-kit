## 内置地形模板与示例布局
## 只有「山」是内置模板：不可编辑、不可删除，也是唯一携带“永禁着”的模板。
## 其余为可改可删的示例：帅 / 仕 / 相 / 马 / 车 / 炮 / 超级兵。
class_name SeedTemplates
extends RefCounted

const BUILTIN_ID := "tpl_mountain"

static func _ray(dir: String, cut: Dictionary, conditions: Array, combine: String = "OR") -> Dictionary:
	return {
		"dir": dir,
		"cut": cut.duplicate(true),
		"conditions": conditions.duplicate(true),
		"conditionCombine": combine,
	}

static func _mountain(now: int) -> Dictionary:
	return {
		"id": BUILTIN_ID, "name": "山",
		"note": "内置模板：中心永禁着、不供气。相当于盘边，沿边摆一排就是一道墙；不可编辑或删除。",
		"controlMode": "none", "center": {"x": 9, "y": 9},
		"attrs": {"permanentForbidden": true, "suppliesQi": false, "vision": 0, "spread": 1, "neighborSurcharge": 255},
		"color": "#2f6f8f", "color2": "#4f8f6a", "marker": "mountain",
		"points": [], "rays": [], "pointCombine": "OR", "rayGroupCombine": "OR",
		"conditionMode": "allow",
		"reverse": {"enabled": false, "centerState": "none"},
		"builtin": true, "createdAt": now, "updatedAt": now,
	}

static func _example(id: String, name: String, note: String, color: String, marker: String,
		control_mode: String, points: Array, rays: Array, now: int) -> Dictionary:
	return {
		"id": id, "name": name, "note": note,
		"controlMode": control_mode, "center": {"x": 9, "y": 9},
		"attrs": {"permanentForbidden": false, "suppliesQi": true, "vision": 0, "spread": 1, "neighborSurcharge": 0},
		"color": color, "marker": marker,
		"points": points.duplicate(true), "rays": rays.duplicate(true),
		"pointCombine": "OR", "rayGroupCombine": "OR",
		"conditionMode": "allow",
		"reverse": {"enabled": false, "centerState": "none"},
		"builtin": false, "createdAt": now, "updatedAt": now,
	}

static func _raylock(now: int) -> Dictionary:
	var cut := {"type": "empty", "ordinal": 2, "include": false}
	var conds := [{"type": "empty", "cmp": ">=", "value": 1}]
	var rays: Array = []
	for d in ["up", "right", "down", "left"]:
		rays.append(_ray(d, cut, conds))
	return {
		"id": "tpl_raylock", "name": "射线锁",
		"note": "中心有敌方子时，上下左右四条射线在找到第 2 个空点后，锁住它之前的这一段；找不到截断点则该射线失效，截断点移动后按新位置重算。可编辑删除。",
		"controlMode": "centerToRay", "center": {"x": 9, "y": 9},
		"attrs": {"permanentForbidden": false, "suppliesQi": true, "vision": 0, "spread": 1, "neighborSurcharge": 0},
		"color": "#7a5ea8", "marker": "cross",
		"points": [], "rays": rays,
		"pointCombine": "OR", "rayGroupCombine": "OR", "conditionMode": "allow",
		"reverse": {"enabled": true, "centerState": "enemy"},
		"builtin": false, "createdAt": now, "updatedAt": now,
	}

static func seed_templates() -> Array:
	var now := Time.get_unix_time_from_system()
	var four_rays: Array = []
	for d in ["right", "down", "left", "up"]:
		four_rays.append(_ray(d, {"type": "own", "ordinal": 1, "include": false}, [{"type": "enemy", "cmp": "=", "value": 0}]))
	var cannon_rays: Array = []
	for d in ["right", "down", "left", "up"]:
		cannon_rays.append(_ray(d, {"type": "own", "ordinal": 1, "include": false}, [{"type": "enemy", "cmp": ">=", "value": 1}]))
	var list: Array = [
		_mountain(now),
		_example("tpl_shuai", "帅",
			"象棋「帅」的走法：中心上下左右任一格有己方子，才可落子。四个正向邻点取 OR（点集 → 中心）。",
			"#dfa417", "cross", "pointToCenter", [
				{"dx": 1, "dy": 0, "need": "own"}, {"dx": 0, "dy": 1, "need": "own"},
				{"dx": -1, "dy": 0, "need": "own"}, {"dx": 0, "dy": -1, "need": "own"},
			], [], now),
		_example("tpl_shi", "仕",
			"象棋「仕」的走法：中心四个斜角任一格有己方子，才可落子。四个斜向邻点取 OR（点集 → 中心）。",
			"#276dad", "x", "pointToCenter", [
				{"dx": 1, "dy": 1, "need": "own"}, {"dx": -1, "dy": 1, "need": "own"},
				{"dx": -1, "dy": -1, "need": "own"}, {"dx": 1, "dy": -1, "need": "own"},
			], [], now),
		_example("tpl_xiang", "相",
			"象棋「相」的走法：中心四个田字斜角（±2, ±2）任一格有己方子，才可落子。",
			"#32841d", "diamond_ring", "pointToCenter", [
				{"dx": 2, "dy": 2, "need": "own"}, {"dx": -2, "dy": 2, "need": "own"},
				{"dx": -2, "dy": -2, "need": "own"}, {"dx": 2, "dy": -2, "need": "own"},
			], [], now),
		_example("tpl_ma", "马",
			"象棋「马」的走法：中心八个马步位置任一格有己方子，才可落子。八个邻点取 OR（点集 → 中心）。",
			"#922b2b", "triangle_down", "pointToCenter", [
				{"dx": 1, "dy": -2, "need": "own"}, {"dx": 2, "dy": -1, "need": "own"},
				{"dx": 2, "dy": 1, "need": "own"}, {"dx": 1, "dy": 2, "need": "own"},
				{"dx": -1, "dy": 2, "need": "own"}, {"dx": -2, "dy": 1, "need": "own"},
				{"dx": -2, "dy": -1, "need": "own"}, {"dx": -1, "dy": -2, "need": "own"},
			], [], now),
		_example("tpl_ju", "车",
			"象棋「车」的直线：中心四个正向任一方向，到第一颗己方子（不含）之间没有异方子，即可落子。四条射线取 OR（射线 → 中心）。",
			"#9e9b9b", "star5", "rayToCenter", [], four_rays, now),
		_example("tpl_pao", "炮",
			"象棋「炮」的炮架：中心四个正向任一方向，到第一颗己方子（不含）之间至少有 1 颗异方子，即可落子。四条射线取 OR（射线 → 中心）。",
			"#312020", "star4", "rayToCenter", [], cannon_rays, now),
		_example("tpl_superbing", "超级兵",
			"超级兵：中心周围八格任一格有己方子，即可落子。八个邻点取 OR（点集 → 中心）。",
			"#8612c9", "asterisk", "pointToCenter", [
				{"dx": 1, "dy": 1, "need": "own"}, {"dx": 0, "dy": 1, "need": "own"},
				{"dx": -1, "dy": 1, "need": "own"}, {"dx": -1, "dy": 0, "need": "own"},
				{"dx": -1, "dy": -1, "need": "own"}, {"dx": 0, "dy": -1, "need": "own"},
				{"dx": 1, "dy": -1, "need": "own"}, {"dx": 1, "dy": 0, "need": "own"},
			], [], now),
		_raylock(now),
	]
	return list.duplicate(true)

static func mountain_template() -> Dictionary:
	return _mountain(Time.get_unix_time_from_system())

static func is_builtin_id(id: String) -> bool:
	return id == BUILTIN_ID

static func example_layout() -> Array:
	return [
		{"uid": "ex_m1", "templateId": "tpl_mountain", "cx": 2, "cy": 6},
		{"uid": "ex_m2", "templateId": "tpl_mountain", "cx": 3, "cy": 6},
		{"uid": "ex_m3", "templateId": "tpl_mountain", "cx": 4, "cy": 6},
		{"uid": "ex_shuai", "templateId": "tpl_shuai", "cx": 5, "cy": 6},
		{"uid": "ex_shi", "templateId": "tpl_shi", "cx": 7, "cy": 7},
		{"uid": "ex_xiang", "templateId": "tpl_xiang", "cx": 9, "cy": 9},
		{"uid": "ex_ma", "templateId": "tpl_ma", "cx": 5, "cy": 9},
		{"uid": "ex_ju", "templateId": "tpl_ju", "cx": 11, "cy": 6},
		{"uid": "ex_pao", "templateId": "tpl_pao", "cx": 11, "cy": 9},
		{"uid": "ex_bing", "templateId": "tpl_superbing", "cx": 8, "cy": 4},
	].duplicate(true)
