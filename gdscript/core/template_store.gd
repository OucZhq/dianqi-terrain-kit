## 地形模板库本地存档：模板、布阵与盘面尺寸写入 user://，启动时恢复
## 「山」始终由内置定义兜底：即使存档里缺失或被改坏，也会恢复成不可编辑的内置版本。
class_name TemplateStore
extends RefCounted

const SAVE_PATH := "user://terrain_library.json"
const VERSION := 1
## 改名前 Godot 的 user:// 目录名；首次启动把旧存档复制过来，模板与布阵不丢。
const LEGACY_PROJECT_NAME := "棋盘地形合并验证台"

## Godot 的 user:// 跟着 project.godot 的 config/name 走，改名后旧目录不会自动搬。
## 只复制存档文件，不搬日志 / 缓存；新存档已存在时不做任何事。
static func _migrate_legacy_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		return
	var current := OS.get_user_data_dir()
	var legacy_dir := current.get_base_dir().path_join(LEGACY_PROJECT_NAME)
	if not DirAccess.dir_exists_absolute(legacy_dir):
		return
	var legacy_save := legacy_dir.path_join("terrain_library.json")
	if not FileAccess.file_exists(legacy_save):
		return
	var bytes := FileAccess.get_file_as_bytes(legacy_save)
	if bytes.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(current)
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("旧存档迁移失败：" + str(FileAccess.get_open_error()))
		return
	f.store_buffer(bytes)
	f.close()

static func load_data() -> Dictionary:
	var out := {"ok": false, "templates": [], "instances": [], "boardSize": 13}
	_migrate_legacy_save()
	if not FileAccess.file_exists(SAVE_PATH):
		return out
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		push_warning("地形存档读取失败：" + str(FileAccess.get_open_error()))
		return out
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("地形存档格式无效，本次使用内置示例。")
		return out
	out["ok"] = true
	if typeof(parsed.get("templates", null)) == TYPE_ARRAY:
		out["templates"] = parsed["templates"]
	if typeof(parsed.get("instances", null)) == TYPE_ARRAY:
		out["instances"] = parsed["instances"]
	out["boardSize"] = clampi(int(parsed.get("boardSize", 13)), 3, 49)
	return out

static func save_data(templates: Array, instances: Array, board_size: int) -> bool:
	var payload := {
		"version": VERSION,
		"templates": templates,
		"instances": instances,
		"boardSize": clampi(board_size, 3, 49),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("地形存档写入失败：" + str(FileAccess.get_open_error()))
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true

## 内置「山」永远排第一且不可改；其余模板按存档顺序恢复。
## 没有存档时用全套内置示例；存档为空也按首次运行处理。
static func build_library(saved_templates: Array, has_save: bool) -> Array:
	var out: Array = [SeedTemplates.mountain_template()]
	var seen := {SeedTemplates.BUILTIN_ID: true}
	var seed_notes := {}
	for s in SeedTemplates.seed_templates():
		seed_notes[str(s.get("name", ""))] = str(s.get("note", ""))
	var source: Array = saved_templates if has_save and not saved_templates.is_empty() else SeedTemplates.seed_templates()
	for raw in source:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var id := str(raw.get("id", "")).strip_edges()
		if id == "" or seen.has(id) or SeedTemplates.is_builtin_id(id):
			continue
		var src: Dictionary = raw.duplicate(true)
		src["builtin"] = false
		var t := TerrainCore.normalize_template(src)
		if String(t.get("name", "")).strip_edges() == "":
			t["name"] = "未命名模板"
		# 旧存档里示例模板没有说明：按名称补上，不覆盖玩家自己写过的说明。
		if String(t.get("note", "")).strip_edges() == "" and seed_notes.has(str(t["name"])):
			t["note"] = seed_notes[str(t["name"])]
		out.append(t)
		seen[id] = true
	return out

## 布阵只恢复仍然存在、未越界、且没有两个中心叠在同一点上的实例。
static func restore_instances(saved_instances: Array, templates: Array, board_size: int) -> Array:
	var ids := {}
	for t in templates:
		ids[str(t.get("id", ""))] = true
	var out: Array = []
	var used := {}
	for raw in saved_instances:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var tid := str(raw.get("templateId", ""))
		if not ids.has(tid):
			continue
		var cx := int(raw.get("cx", -1))
		var cy := int(raw.get("cy", -1))
		if not TerrainCore.in_board(cx, cy, board_size):
			continue
		var key := str(cx) + "," + str(cy)
		if used.has(key):
			continue
		used[key] = true
		var uid := str(raw.get("uid", ""))
		if uid == "":
			uid = "inst_saved_" + str(out.size())
		out.append({"uid": uid, "templateId": tid, "cx": cx, "cy": cy})
	return out
