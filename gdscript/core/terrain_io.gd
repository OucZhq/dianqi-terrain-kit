## 地形四层导入导出：单个模板 / 模板集 / 布阵盘面 / 实战盘面（含劫）
## 统一根目录：系统「文档/点棋_导入导出」，下面按四类各一个子文件夹，
## 模板 / 模板集 / 布阵 / 实战 的导入导出都固定打开自己的子文件夹。
## 文件统一是 UTF-8 JSON，顶层用 format 区分类型，version 预留升级位。
class_name TerrainIO
extends RefCounted

const FORMAT_TEMPLATE := "terrain.template"
const FORMAT_TEMPLATE_SET := "terrain.template-set"
const FORMAT_SETUP := "terrain.setup"
const FORMAT_GAME := "terrain.game"
const FORMAT_VERSION := 1

const IO_FOLDER := "点棋_导入导出"
## 旧品牌名下的导入导出根目录：首次启动时整目录改名，已有模板 / 布阵 / 实战都能继续用。
const LEGACY_IO_FOLDER := "棋盘地形_导入导出"

const KIND_TEMPLATE := "template"
const KIND_TEMPLATE_SET := "template_set"
const KIND_SETUP := "setup"
const KIND_GAME := "game"

## 根目录下按四类分文件夹：同类导入 / 导出固定打开自己的子文件夹。
const SUBDIRS := {
	KIND_TEMPLATE: "模板",
	KIND_TEMPLATE_SET: "模板集",
	KIND_SETUP: "布阵",
	KIND_GAME: "实战",
}

# ---------------- 固定目录 ----------------

## 根目录：文档 / 点棋_导入导出。首次创建时把四个子文件夹一起建好。
static func io_root() -> String:
	var base := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if base.strip_edges() == "":
		base = OS.get_user_data_dir()
	var dir := base.path_join(IO_FOLDER)
	if not DirAccess.dir_exists_absolute(dir):
		var legacy := base.path_join(LEGACY_IO_FOLDER)
		if DirAccess.dir_exists_absolute(legacy):
			DirAccess.rename_absolute(legacy, dir)
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	for sub in SUBDIRS.values():
		var child := dir.path_join(str(sub))
		if not DirAccess.dir_exists_absolute(child):
			DirAccess.make_dir_recursive_absolute(child)
	return dir

## 对应类别的固定子目录；kind 为空时返回根目录。
static func io_dir(kind: String = "") -> String:
	var root := io_root()
	var sub := folder_name(kind)
	if sub == "":
		return root
	return root.path_join(sub)

static func folder_name(kind: String) -> String:
	return str(SUBDIRS.get(kind, ""))

## 上一版把文件直接放在根目录：启动时按 format 归入对应子文件夹；同名不覆盖。
static func migrate_root_files() -> int:
	var root := io_root()
	var d := DirAccess.open(root)
	if d == null:
		return 0
	var names: Array[String] = []
	d.list_dir_begin()
	var name := d.get_next()
	while name != "":
		if not d.current_is_dir() and name.get_extension().to_lower() == "json":
			names.append(name)
		name = d.get_next()
	d.list_dir_end()
	var moved := 0
	for n in names:
		var src := root.path_join(n)
		var r := read_file(src)
		if not r["ok"]:
			continue
		var dst := io_dir(str(r["kind"])).path_join(n)
		if FileAccess.file_exists(dst):
			continue
		if DirAccess.rename_absolute(src, dst) == OK:
			moved += 1
	return moved

## 给界面看的提示：文档 / 点棋_导入导出 / 模板
static func folder_hint(kind: String) -> String:
	var sub := folder_name(kind)
	var base := "文档 / " + IO_FOLDER
	return base + (" / " + sub if sub != "" else "")

static func kind_label(kind: String) -> String:
	match kind:
		KIND_TEMPLATE: return "单个模板"
		KIND_TEMPLATE_SET: return "模板集"
		KIND_SETUP: return "布阵盘面"
		KIND_GAME: return "实战盘面"
	return "未知文件"

static func stamp() -> String:
	var t := Time.get_datetime_dict_from_system()
	return "%04d%02d%02d_%02d%02d" % [int(t["year"]), int(t["month"]), int(t["day"]), int(t["hour"]), int(t["minute"])]

static func safe_name(s: String) -> String:
	var out := s.strip_edges()
	for ch in ["\\", "/", ":", "*", "?", "\"", "<", ">", "|", "\n", "\r", "\t"]:
		out = out.replace(ch, "_")
	if out == "":
		out = "未命名"
	return out

static func filename_for_template(t: Dictionary) -> String:
	return "模板_" + safe_name(str(t.get("name", "未命名"))) + "_" + stamp()

static func filename_for_template_set(count: int) -> String:
	return "模板集_" + str(count) + "个_" + stamp()

static func filename_for_setup(n: int) -> String:
	return "布阵_" + str(n) + "x" + str(n) + "_" + stamp()

static func filename_for_game(n: int, move_no: int) -> String:
	var tail := "开局" if move_no <= 0 else "第" + str(move_no) + "手"
	return "实战_" + str(n) + "x" + str(n) + "_" + tail + "_" + stamp()

# ---------------- 读写 ----------------

static func read_file(path: String) -> Dictionary:
	if path.strip_edges() == "":
		return {"ok": false, "error": "没有选择文件。"}
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "文件不存在或已被移动。"}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "error": "无法读取文件（错误码 " + str(FileAccess.get_open_error()) + "）。"}
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "error": "不是有效的 JSON 对象，可能不是本工具导出的文件。"}
	var kind := detect_kind(parsed)
	if kind == "":
		return {"ok": false, "error": "无法识别文件类型（缺少 format 标记）。"}
	return {"ok": true, "data": parsed, "kind": kind, "path": path}

static func write_payload(path: String, payload: Dictionary) -> Dictionary:
	var dir := path.get_base_dir()
	if dir != "" and DirAccess.open(dir) == null:
		var err := DirAccess.make_dir_recursive_absolute(dir)
		if err != OK and DirAccess.open(dir) == null:
			return {"ok": false, "error": "无法创建目录：" + dir + "（错误码 " + str(err) + "）。"}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "无法写入文件（错误码 " + str(FileAccess.get_open_error()) + "）。"}
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return {"ok": true, "path": path}

static func detect_kind(d: Dictionary) -> String:
	var fmt := str(d.get("format", ""))
	if fmt == FORMAT_TEMPLATE:
		return KIND_TEMPLATE
	if fmt == FORMAT_TEMPLATE_SET:
		return KIND_TEMPLATE_SET
	if fmt == FORMAT_SETUP:
		return KIND_SETUP
	if fmt == FORMAT_GAME:
		return KIND_GAME
	# 兼容没有 format 标记的手写文件
	if typeof(d.get("template", null)) == TYPE_DICTIONARY:
		return KIND_TEMPLATE
	if typeof(d.get("state", null)) == TYPE_DICTIONARY and typeof(d.get("boardSize", null)) != TYPE_NIL:
		return KIND_GAME
	if typeof(d.get("instances", null)) == TYPE_ARRAY and typeof(d.get("boardSize", null)) != TYPE_NIL:
		return KIND_SETUP
	if typeof(d.get("templates", null)) == TYPE_ARRAY:
		return KIND_TEMPLATE_SET
	if typeof(d.get("controlMode", null)) == TYPE_STRING and typeof(d.get("name", null)) == TYPE_STRING:
		return KIND_TEMPLATE
	return ""

# ---------------- 导出载荷 ----------------

static func template_payload(t: Dictionary) -> Dictionary:
	return {
		"format": FORMAT_TEMPLATE,
		"version": FORMAT_VERSION,
		"exportedAt": Time.get_datetime_string_from_system(),
		"template": t.duplicate(true),
	}

static func template_set_payload(templates: Array) -> Dictionary:
	return {
		"format": FORMAT_TEMPLATE_SET,
		"version": FORMAT_VERSION,
		"exportedAt": Time.get_datetime_string_from_system(),
		"templates": _all_user_templates(templates),
	}

static func setup_payload(board_size: int, instances: Array, templates: Array) -> Dictionary:
	return {
		"format": FORMAT_SETUP,
		"version": FORMAT_VERSION,
		"exportedAt": Time.get_datetime_string_from_system(),
		"boardSize": board_size,
		"templates": _used_templates(templates, instances),
		"instances": _pack_instances(instances),
	}

static func game_payload(game: TerrainCore.TerrainGame, templates: Array, instances: Array) -> Dictionary:
	return {
		"format": FORMAT_GAME,
		"version": FORMAT_VERSION,
		"exportedAt": Time.get_datetime_string_from_system(),
		"boardSize": game.n,
		"ruleset": game.ruleset,
		"startedAt": game.startedAt,
		"endedAt": game.endedAt,
		"templates": _used_templates(templates, instances),
		"instances": _pack_instances(instances),
		"state": {
			"board": _int_array(game.board),
			"turn": game.turn,
			"caps": {"black": int(game.caps.get(TerrainCore.BLACK, 0)), "white": int(game.caps.get(TerrainCore.WHITE, 0))},
			"passes": game.passes,
			"ended": game.ended,
			"baseline": _int_array(game.baseline),
			"baselineHash": game.baselineHash,
			"moveNo": game.moveNo,
			"log": game.log.duplicate(true),
			"lastMove": game.lastMove.duplicate(true) if typeof(game.lastMove) == TYPE_DICTIONARY else null,
			"stats": game.stats.duplicate(true),
			"result": game.result,
		},
	}

static func _int_array(arr: Array) -> Array:
	var out: Array = []
	for v in arr:
		out.append(int(v))
	return out

static func _all_user_templates(templates: Array) -> Array:
	var out: Array = []
	for t in templates:
		if typeof(t) != TYPE_DICTIONARY or bool(t.get("builtin", false)):
			continue
		var c: Dictionary = t.duplicate(true)
		c.erase("builtin")
		out.append(c)
	return out

## 布阵 / 实战只带用到的模板；内置「山」人人都有，不必随文件走。
static func _used_templates(templates: Array, instances: Array) -> Array:
	var used := {}
	for inst in instances:
		if typeof(inst) == TYPE_DICTIONARY:
			used[str(inst.get("templateId", ""))] = true
	var out: Array = []
	for t in templates:
		if typeof(t) != TYPE_DICTIONARY or bool(t.get("builtin", false)):
			continue
		if not used.has(str(t.get("id", ""))):
			continue
		var c: Dictionary = t.duplicate(true)
		c.erase("builtin")
		out.append(c)
	return out

static func _pack_instances(instances: Array) -> Array:
	var out: Array = []
	for inst in instances:
		if typeof(inst) != TYPE_DICTIONARY:
			continue
		out.append({
			"uid": str(inst.get("uid", "inst_exp_" + str(out.size()))),
			"templateId": str(inst.get("templateId", "")),
			"cx": int(inst.get("cx", 0)),
			"cy": int(inst.get("cy", 0)),
		})
	return out

# ---------------- 导入解析 ----------------

static func parse_template_payload(d: Dictionary) -> Dictionary:
	var raw = d.get("template", null)
	if typeof(raw) != TYPE_DICTIONARY:
		raw = d
	var res := TerrainCore.validate_template(raw)
	if not res["ok"]:
		return {"ok": false, "error": "模板无效：" + str(res["errors"][0]), "errors": res["errors"]}
	return {"ok": true, "template": res["template"]}

static func parse_template_set_payload(d: Dictionary) -> Dictionary:
	var arr = d.get("templates", null)
	if typeof(arr) != TYPE_ARRAY:
		return {"ok": false, "error": "文件里没有 templates 数组。"}
	var valid: Array = []
	var errors: Array = []
	for raw in arr:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var res := TerrainCore.validate_template(raw)
		if res["ok"]:
			valid.append(res["template"])
		else:
			errors.append("「" + str(raw.get("name", "未命名")) + "」：" + str(res["errors"][0]))
	if valid.is_empty():
		return {"ok": false, "error": "模板集里没有可用模板。" + ("首个问题：" + str(errors[0]) if not errors.is_empty() else ""), "errors": errors}
	return {"ok": true, "templates": valid, "errors": errors}

static func parse_setup_payload(d: Dictionary) -> Dictionary:
	var n := int(d.get("boardSize", 0))
	if n < 3 or n > TerrainCore.MAX_BOARD:
		return {"ok": false, "error": "棋盘边长无效：" + str(d.get("boardSize")) + "（应在 3–" + str(TerrainCore.MAX_BOARD) + "）。"}
	var raw_instances = d.get("instances", [])
	if typeof(raw_instances) != TYPE_ARRAY:
		return {"ok": false, "error": "文件里没有 instances 数组。"}
	var tpls := _parse_templates(d.get("templates", []))
	var insts := _parse_instances(raw_instances, n)
	if not insts["ok"]:
		return {"ok": false, "error": insts["error"]}
	return {
		"ok": true, "boardSize": n,
		"instances": insts["instances"],
		"templates": tpls["templates"], "templateErrors": tpls["errors"],
	}

static func parse_game_payload(d: Dictionary) -> Dictionary:
	var n := int(d.get("boardSize", 0))
	if n < 3 or n > TerrainCore.MAX_BOARD:
		return {"ok": false, "error": "棋盘边长无效：" + str(d.get("boardSize")) + "（应在 3–" + str(TerrainCore.MAX_BOARD) + "）。"}
	var raw_instances = d.get("instances", [])
	if typeof(raw_instances) != TYPE_ARRAY:
		return {"ok": false, "error": "文件里没有 instances 数组。"}
	var tpls := _parse_templates(d.get("templates", []))
	var insts := _parse_instances(raw_instances, n)
	if not insts["ok"]:
		return {"ok": false, "error": insts["error"]}
	var st := normalize_state(d.get("state", {}), n)
	if not st["ok"]:
		return {"ok": false, "error": st["error"]}
	var ruleset := "gomoku" if str(d.get("ruleset", "go")) == "gomoku" else "go"
	return {
		"ok": true, "boardSize": n, "ruleset": ruleset,
		"instances": insts["instances"],
		"templates": tpls["templates"], "templateErrors": tpls["errors"],
		"state": st["state"],
		"startedAt": str(d.get("startedAt", "")), "endedAt": str(d.get("endedAt", "")),
	}

static func _parse_templates(raw) -> Dictionary:
	var valid: Array = []
	var errors: Array = []
	if typeof(raw) == TYPE_ARRAY:
		for t in raw:
			if typeof(t) != TYPE_DICTIONARY:
				continue
			var res := TerrainCore.validate_template(t)
			if res["ok"]:
				valid.append(res["template"])
			else:
				errors.append("「" + str(t.get("name", "未命名")) + "」：" + str(res["errors"][0]))
	return {"templates": valid, "errors": errors}

static func _parse_instances(raw: Array, n: int) -> Dictionary:
	var out: Array = []
	var seen := {}
	for i in range(raw.size()):
		var inst = raw[i]
		if typeof(inst) != TYPE_DICTIONARY:
			return {"ok": false, "error": "第 " + str(i + 1) + " 个地形不是对象。"}
		var tid := str(inst.get("templateId", "")).strip_edges()
		if tid == "":
			return {"ok": false, "error": "第 " + str(i + 1) + " 个地形缺少 templateId。"}
		var cx := int(inst.get("cx", -1))
		var cy := int(inst.get("cy", -1))
		if not TerrainCore.in_board(cx, cy, n):
			return {"ok": false, "error": "地形中心 (" + str(cx) + ", " + str(cy) + ") 超出 " + str(n) + "×" + str(n) + " 盘面。"}
		var key := str(cx) + "," + str(cy)
		if seen.has(key):
			return {"ok": false, "error": "同一个中心点 (" + str(cx) + ", " + str(cy) + ") 被两个地形占用。"}
		seen[key] = true
		var uid := str(inst.get("uid", ""))
		if uid == "":
			uid = "inst_imp_" + str(out.size())
		out.append({"uid": uid, "templateId": tid, "cx": cx, "cy": cy})
	return {"ok": true, "instances": out}

## 把文件里的模板 id 映射到导入后的库；引用不到就整份拒绝，避免盘面少地形。
static func resolve_instances(instances: Array, templates: Array, id_map: Dictionary, board_size: int) -> Dictionary:
	var ids := {}
	for t in templates:
		ids[str(t.get("id", ""))] = true
	var out: Array = []
	var errors: Array = []
	for inst in instances:
		var tid := str(inst.get("templateId", ""))
		var mapped := str(id_map.get(tid, tid))
		if not ids.has(mapped):
			errors.append("缺少模板「" + tid + "」，请先导入该模板（或模板集）后重试。")
			continue
		var cx := int(inst.get("cx", -1))
		var cy := int(inst.get("cy", -1))
		if not TerrainCore.in_board(cx, cy, board_size):
			errors.append("地形中心 (" + str(cx) + ", " + str(cy) + ") 超出盘面。")
			continue
		out.append({"uid": str(inst.get("uid", "inst_imp_" + str(out.size()))), "templateId": mapped, "cx": cx, "cy": cy})
	return {"ok": errors.is_empty(), "instances": out, "errors": errors}

# ---------------- 对局状态（含劫） ----------------

## JSON 里的数字都会变成 float、caps 的键会变成字符串，这里统一还原成内核要的 int。
static func normalize_state(raw, n: int) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {"ok": false, "error": "文件里没有 state 对象。"}
	var board := _read_board(raw.get("board", []), n)
	if board.is_empty():
		return {"ok": false, "error": "盘面数据缺失，或长度不是 " + str(n * n) + "。"}
	var turn := int(raw.get("turn", TerrainCore.BLACK))
	if turn != TerrainCore.BLACK and turn != TerrainCore.WHITE:
		return {"ok": false, "error": "轮到方无效：" + str(raw.get("turn")) + "。"}
	var caps_raw = raw.get("caps", {})
	var caps := {TerrainCore.BLACK: 0, TerrainCore.WHITE: 0}
	if typeof(caps_raw) == TYPE_DICTIONARY:
		caps[TerrainCore.BLACK] = int(caps_raw.get("black", caps_raw.get("1", 0)))
		caps[TerrainCore.WHITE] = int(caps_raw.get("white", caps_raw.get("-1", 0)))
	var baseline := _read_board(raw.get("baseline", []), n)
	if baseline.is_empty():
		# 旧文件或五子棋没有劫基准：退化成当前盘面，至少不会误判回提
		baseline = board.duplicate()
	return {
		"ok": true,
		"state": {
			"board": board,
			"turn": turn,
			"caps": caps,
			"passes": maxi(int(raw.get("passes", 0)), 0),
			"baseline": baseline,
			"baselineHash": board_hash(baseline),
			"moveNo": maxi(int(raw.get("moveNo", 0)), 0),
			"log": _normalize_log(raw.get("log", [])),
			"lastMove": _normalize_last(raw.get("lastMove", null)),
			"stats": _normalize_stats(raw.get("stats", {})),
			"ended": bool(raw.get("ended", false)),
			"result": str(raw.get("result", "对局进行中")),
		},
	}

static func _read_board(raw, n: int) -> Array:
	if typeof(raw) != TYPE_ARRAY or raw.size() != n * n:
		return []
	var out: Array = []
	for v in raw:
		var iv := int(v)
		if iv != TerrainCore.EMPTY and iv != TerrainCore.BLACK and iv != TerrainCore.WHITE:
			return []
		out.append(iv)
	return out

static func _normalize_log(raw) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for i in range(raw.size()):
		var m = raw[i]
		if typeof(m) != TYPE_DICTIONARY:
			continue
		var rec := {
			"no": int(m.get("no", out.size() + 1)),
			"color": int(m.get("color", TerrainCore.BLACK)),
			"type": str(m.get("type", "stone")),
			"captured": int(m.get("captured", 0)),
		}
		if rec["type"] == "stone":
			rec["x"] = int(m.get("x", 0))
			rec["y"] = int(m.get("y", 0))
			rec["label"] = str(m.get("label", ""))
		out.append(rec)
	return out

static func _normalize_last(raw) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return null
	return {
		"x": int(raw.get("x", 0)), "y": int(raw.get("y", 0)),
		"color": int(raw.get("color", TerrainCore.BLACK)), "captured": int(raw.get("captured", 0)),
	}

static func _normalize_stats(raw) -> Dictionary:
	var stats := {
		"illegal": {"terrain": 0, "occupied": 0, "ko": 0, "suicide": 0, "out": 0},
		"captures": 0, "suicides": 0, "koBlocked": 0, "illegalMoves": 0,
	}
	if typeof(raw) != TYPE_DICTIONARY:
		return stats
	var ill = raw.get("illegal", {})
	if typeof(ill) == TYPE_DICTIONARY:
		for k in stats["illegal"].keys():
			stats["illegal"][k] = int(ill.get(k, 0))
	for k in ["captures", "suicides", "koBlocked", "illegalMoves"]:
		stats[k] = int(raw.get(k, 0))
	return stats

static func board_hash(b: Array) -> String:
	return TerrainCore.hash_board(b)

# ---------------- 模板合并 ----------------

## 盘面导入用 replace_same_id=false：同 id 但内容不同就换新 id，绝不覆盖本地模板。
## 模板集导入用 replace_same_id=true：同 id 视为同一条模板的更新。
static func merge_templates(existing: Array, incoming: Array, replace_same_id: bool = false) -> Dictionary:
	var out: Array = []
	for t in existing:
		if typeof(t) == TYPE_DICTIONARY:
			out.append(t.duplicate(true))
	var by_id := {}
	var by_fp := {}
	for i in range(out.size()):
		var id := str(out[i].get("id", ""))
		by_id[id] = i
		by_fp[fingerprint(out[i])] = id
	var id_map := {}
	var added := 0
	var updated := 0
	var reused := 0
	var errors: Array = []
	for raw in incoming:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var res := TerrainCore.validate_template(raw)
		if not res["ok"]:
			errors.append("「" + str(raw.get("name", "未命名")) + "」：" + str(res["errors"][0]))
			continue
		var t: Dictionary = res["template"]
		var src_id := str(t.get("id", "")).strip_edges()
		var name := str(t.get("name", "")).strip_edges()
		if name == "":
			name = "未命名模板"
		t["name"] = name
		t["builtin"] = false
		if SeedTemplates.is_builtin_id(src_id):
			id_map[src_id] = SeedTemplates.BUILTIN_ID
			reused += 1
			continue
		var fp := fingerprint(t)
		if by_fp.has(fp):
			var same_id := str(by_fp[fp])
			if src_id != "":
				id_map[src_id] = same_id
			reused += 1
			continue
		var target_id := src_id
		if target_id == "":
			target_id = _fresh_id(by_id)
		elif by_id.has(target_id):
			if replace_same_id:
				var idx: int = by_id[target_id]
				var old_fp := fingerprint(out[idx])
				if str(by_fp.get(old_fp, "")) == target_id:
					by_fp.erase(old_fp)
				t["id"] = target_id
				t["createdAt"] = int(out[idx].get("createdAt", t.get("createdAt", 0)))
				t["updatedAt"] = int(t.get("updatedAt", 0))
				out[idx] = t
				by_fp[fp] = target_id
				id_map[src_id] = target_id
				updated += 1
				continue
			target_id = _fresh_id(by_id)
		t["name"] = _unique_name(out, name)
		t["id"] = target_id
		t["createdAt"] = int(t.get("createdAt", 0))
		t["updatedAt"] = int(t.get("updatedAt", 0))
		by_id[target_id] = out.size()
		by_fp[fp] = target_id
		if src_id != "":
			id_map[src_id] = target_id
		out.append(t)
		added += 1
	return {"templates": out, "id_map": id_map, "added": added, "updated": updated, "reused": reused, "errors": errors}

## 忽略 id / 时间戳 / 说明，只比玩法配置；用于判断「同一个模板」而不是重复导入。
static func fingerprint(t: Dictionary) -> String:
	var c := TerrainCore.normalize_template(t)
	for k in ["id", "createdAt", "updatedAt", "builtin", "note"]:
		c.erase(k)
	return _canon(c)

static func _canon(v) -> String:
	match typeof(v):
		TYPE_DICTIONARY:
			var keys: Array = v.keys()
			keys.sort()
			var parts: Array = []
			for k in keys:
				parts.append(str(k) + ":" + _canon(v[k]))
			return "{" + ",".join(parts) + "}"
		TYPE_ARRAY:
			var items: Array = []
			for it in v:
				items.append(_canon(it))
			return "[" + ",".join(items) + "]"
		TYPE_FLOAT:
			var f := float(v)
			if f == floor(f):
				return str(int(f))
			return str(f)
		TYPE_INT:
			return str(v)
		TYPE_BOOL:
			return "true" if bool(v) else "false"
		TYPE_NIL:
			return "null"
	return str(v)

static func _fresh_id(by_id: Dictionary) -> String:
	var base := "tpl_imp_" + str(int(Time.get_unix_time_from_system())) + "_" + str(by_id.size())
	var id := base
	var i := 2
	while by_id.has(id):
		id = base + "_" + str(i)
		i += 1
	return id

static func _unique_name(templates: Array, name: String) -> String:
	var names := {}
	for t in templates:
		names[str(t.get("name", ""))] = true
	if not names.has(name):
		return name
	var base := name + "（导入）"
	if not names.has(base):
		return base
	var i := 2
	while names.has(name + "（导入 " + str(i) + "）"):
		i += 1
	return name + "（导入 " + str(i) + "）"
