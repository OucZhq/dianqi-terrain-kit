## 地形主玩法场景：模板库 / 布阵与对局 / 规则与验收
## 主玩法为正方形可调盘（3–49）＋ 地形模板系统
extends Control

const PLAY_MODES := ["围棋", "五子棋"]
const MODE_GO := 0
const MODE_GOMOKU := 1
const CONFIRM_DIALOG := preload("res://scripts/ui/confirm_dialog.gd")

var templates: Array = []
var instances: Array = []
var board_size := 13
var play_mode := MODE_GO  # 0 围棋 / 1 五子棋：五子棋只判空点与地形，不提子 / 劫 / 自杀，也没有终局
var phase := "setup"  # setup / play

var game: TerrainCore.TerrainGame
var game_terrain: TerrainCore.TerrainEngine
var frozen_templates: Array = []
var frozen_instances: Array = []

var selected_template_id := ""
var ko_points: Array = []
var last_attempt: Dictionary = {}
var inspect_point = null
var hover = null
var show_overlays := true

var _content: Control
var _page_buttons: Dictionary = {}
var _page_panels: Dictionary = {}

# 布阵 / 对局棋盘
var canvas: BoardCanvas
var _side_panel: VBoxContainer
var _message: Label
var _toast: Label
var _toast_seq := 0
var _chain: Label
var _setup_panel: PanelContainer
var _play_panel: PanelContainer
var _size_spin: SpinBox
var _mode_select: OptionButton
var _cb_qi: CheckBox
var _cb_ko: CheckBox
var _tpl_select: OptionButton
var _tpl_desc: Label
var _setup_list: VBoxContainer
var _play_log: VBoxContainer
var _play_hover: Label
var _play_stats: Label
var _play_info: Label
var setup_geom: Dictionary = {}
var setup_terrain: TerrainCore.TerrainEngine

# 模板库 / 编辑器 / 规则页引用（回填）
var _library_grid: GridContainer
var _btn_export_set: Button
var _editor_page: PanelContainer
var _editor: TemplateEditor
var _rules_body: VBoxContainer
var _selftest_box: VBoxContainer = null

# 局域网联机：房主执黑、客机执白；房主持有权威盘面，客机只上报操作
var _lan_chip: Label
var _lan_panel: LanPanel
var _wait_panel: PanelContainer
var _wait_layer: Control
var _btn_back_setup: Button
var _wait_text := "已连接房主，等待房主开局…"
var lan_match := false
var my_color := TerrainCore.BLACK
var _peer_ready := false
var _exiting := false
# 悔棋：只能悔自己刚下的一手；联机时必须对方同意
var _awaiting_undo := false
var _undo_pending_serial := 0
var _undo_dialog: Control = null

const LAN_MODE := "terrain"

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	var moved_io := TerrainIO.migrate_root_files()
	var saved := TemplateStore.load_data()
	templates = TemplateStore.build_library(saved.get("templates", []), bool(saved.get("ok", false)))
	board_size = clampi(int(saved.get("boardSize", 13)), 3, 49)
	instances = TemplateStore.restore_instances(saved.get("instances", []), templates, board_size)
	if not templates.is_empty():
		selected_template_id = templates[0]["id"]
	_build_frame()
	LanNet.changed.connect(_on_lan_changed)
	LanNet.peer_joined.connect(_on_lan_peer_joined)
	LanNet.peer_left.connect(_on_lan_peer_left)
	LanNet.connected_ok.connect(_on_lan_connected_ok)
	LanNet.connect_failed.connect(_on_lan_connect_failed)
	LanNet.host_left.connect(_on_lan_host_left)
	LanNet.message.connect(_on_lan_message)
	_show_page("library")
	if LanEntry.consume():
		_show_page("game")
		_open_lan_panel()
	if moved_io > 0:
		_toast_msg("已把 " + str(moved_io) + " 个旧导出文件按四类归入子文件夹。")
	if LanNet.active():
		call_deferred("_resume_room")

func _exit_tree() -> void:
	# 房间不随页面关闭：只通知对方「这一桌先散了」，ENet 连接留给 LanNet（全局）继续持有
	_exiting = true
	_awaiting_undo = false
	if _undo_dialog != null and is_instance_valid(_undo_dialog):
		_undo_dialog.queue_free()
		_undo_dialog = null
	if LanNet.active() and LanNet.linked() and lan_match:
		if LanNet.is_host():
			LanNet.send("terrain.stop", {})
		else:
			LanNet.send("lan.bye", {"mode": LAN_MODE})
	lan_match = false

## 回到页面时房间还在：重新和对手确认玩法，等房主开局即可，不必重新开房 / 加入
func _resume_room() -> void:
	if _exiting or not is_inside_tree() or not LanNet.active():
		return
	_update_lan_ui()
	if LanNet.is_host():
		if LanNet.linked():
			LanNet.send("lan.hello", {"mode": LAN_MODE})
			_toast_msg("联机房间仍在，正在和对手重新确认玩法…")
		else:
			_toast_msg("联机房间仍在（端口 " + str(LanNet.port) + "），等对手加入。")
		return
	if LanNet.is_client():
		LanNet.send("lan.hello", {"mode": LAN_MODE})
		_toast_msg("联机房间仍在，等待房主开局（房主开局后会自动落座）。")

# ---------------- 框架 ----------------
func _build_frame() -> void:
	var bg := ColorRect.new()
	bg.color = UiKit.PAPER
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var root := UiKit.mk_vbox(12)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 16
	root.offset_right = -16
	root.offset_top = 14
	root.offset_bottom = -14
	add_child(root)

	var bar := UiKit.mk_card()
	root.add_child(bar)
	var top := UiKit.mk_hbox(10)
	bar.add_child(top)
	top.add_child(UiKit.mk_button("← 菜单", func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn")))
	top.add_child(VSeparator.new())
	top.add_child(UiKit.mk_h2("地形对局"))
	top.add_child(UiKit.mk_muted("正方形可调盘 3–49", 12))
	top.add_child(VSeparator.new())
	for tab in ["library", "game", "rules"]:
		var label: String = {"library": "模板库", "game": "布阵与对局", "rules": "规则与验收"}[tab]
		var b := UiKit.mk_button(label, func(): _show_page(tab), "tab")
		b.toggle_mode = true
		_page_buttons[tab] = b
		top.add_child(b)
	top.add_child(UiKit.spacer())
	_lan_chip = UiKit.mk_label("", 12, UiKit.GREEN)
	_lan_chip.visible = false
	top.add_child(_lan_chip)
	var btn_share := UiKit.mk_button("分享码", _open_import_share_dialog)
	btn_share.tooltip_text = "粘贴别人发来的分享码（模板 / 布阵 / 实战），或在卡片上生成自己的码"
	top.add_child(btn_share)
	top.add_child(UiKit.mk_button("联机", _open_lan_panel))

	_content = UiKit.mk_vbox(0)
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_content)

	_build_library_page()
	_build_game_page()
	_build_editor_page()
	_build_rules_page()

	# 底部悬浮提示：保存模板这类跨页反馈用它，避免切页后看不到
	_toast = UiKit.mk_label("", 13, Color(1, 1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER)
	_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiKit.GREEN
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_toast.add_theme_stylebox_override("normal", sb)
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.offset_left = -340
	_toast.offset_right = 340
	_toast.offset_top = -70
	_toast.offset_bottom = -24
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	add_child(_toast)

func _toast_msg(text: String, ok: bool = true) -> void:
	if _toast == null:
		return
	_toast.text = text
	var sb := _toast.get_theme_stylebox("normal") as StyleBoxFlat
	if sb != null:
		sb.bg_color = UiKit.GREEN if ok else UiKit.RED
	_toast.visible = true
	_toast_seq += 1
	var seq := _toast_seq
	await get_tree().create_timer(3.6 if not ok else 2.6).timeout
	if seq == _toast_seq:
		_toast.visible = false

func _save_data() -> void:
	if not TemplateStore.save_data(templates, instances, board_size):
		_toast_msg("本地存档写入失败，改动可能不会保留。")

func _show_page(tab: String) -> void:
	for t in _page_panels:
		_page_panels[t].visible = (t == tab)
	for t in _page_buttons:
		var b: Button = _page_buttons[t]
		b.button_pressed = (t == tab)
	if tab == "game":
		_refresh_game_page()

# ---------------- 模板库页 ----------------
func _build_library_page() -> void:
	var page := UiKit.mk_vbox(12)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_panels["library"] = page
	_content.add_child(page)

	var head := UiKit.mk_hbox(10)
	page.add_child(head)
	head.add_child(UiKit.mk_h2("模板库"))
	head.add_child(UiKit.mk_muted("点卡片「编辑」进入编辑器；内置「山」不可改删，保存前实时校验", 12))
	head.add_child(UiKit.spacer())
	head.add_child(UiKit.mk_button("＋ 新建模板", _new_template, "primary"))
	var btn_imp_t := UiKit.mk_button("导入模板…", _import_template_dialog)
	btn_imp_t.tooltip_text = "从「" + TerrainIO.folder_hint(TerrainIO.KIND_TEMPLATE) + "」读入单个模板 JSON"
	head.add_child(btn_imp_t)
	var btn_imp_set := UiKit.mk_button("导入模板集…", _import_template_set_dialog)
	btn_imp_set.tooltip_text = "从「" + TerrainIO.folder_hint(TerrainIO.KIND_TEMPLATE_SET) + "」读入整套模板库；同 id 视为更新"
	head.add_child(btn_imp_set)
	_btn_export_set = UiKit.mk_button("导出模板集", _export_template_set)
	_btn_export_set.tooltip_text = "把当前全部自建模板打成一包（内置「山」不导出），存到「" + TerrainIO.folder_hint(TerrainIO.KIND_TEMPLATE_SET) + "」"
	head.add_child(_btn_export_set)
	head.add_child(UiKit.mk_button("恢复内置示例", _restore_seed))

	var body := UiKit.mk_hbox(12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)

	var grid_scroll := UiKit.mk_scroll(GridContainer.new())
	_library_grid = grid_scroll.get_child(0) as GridContainer
	_library_grid.columns = 3
	_library_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_library_grid.add_theme_constant_override("h_separation", 12)
	_library_grid.add_theme_constant_override("v_separation", 12)
	body.add_child(grid_scroll)

	_render_library()

func _build_editor_page() -> void:
	_editor_page = UiKit.mk_card()
	_editor_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_panels["editor"] = _editor_page
	_content.add_child(_editor_page)
	var wrap := UiKit.mk_vbox(8)
	_editor_page.add_child(wrap)
	var head := UiKit.mk_hbox(10)
	wrap.add_child(head)
	head.add_child(UiKit.mk_button("← 返回模板库", func(): _on_editor_closed()))
	head.add_child(UiKit.mk_h2("模板编辑器"))
	head.add_child(UiKit.spacer())
	head.add_child(UiKit.mk_muted("左侧棋盘可直接点：设中心 / 加点 / 摆子试算", 12))
	_editor = TemplateEditor.new()
	_editor.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	wrap.add_child(_editor)
	_editor.saved.connect(_on_editor_saved)
	_editor.closed.connect(_on_editor_closed)

func _render_library() -> void:
	for c in _library_grid.get_children():
		c.queue_free()
	for t in templates:
		_library_grid.add_child(_template_card(t))
	if _btn_export_set != null:
		_btn_export_set.disabled = templates.filter(func(t): return not bool(t.get("builtin", false))).is_empty()

func _template_card(t: Dictionary) -> PanelContainer:
	var card := UiKit.mk_card()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := UiKit.mk_hbox(10)
	card.add_child(h)

	# 左侧缩略棋盘：一眼看出中心、邻域与射线
	var thumb_panel := PanelContainer.new()
	thumb_panel.theme_type_variation = "BoardPanel"
	thumb_panel.custom_minimum_size = Vector2(150, 150)
	h.add_child(thumb_panel)
	var thumb := BoardCanvas.new()
	thumb.custom_minimum_size = Vector2(150, 150)
	thumb.show_labels = false
	thumb_panel.add_child(thumb)
	thumb.setup(BoardGeometry.build_board("square", 11))
	_paint_preview(thumb, t, 11, 5, 5)

	var v := UiKit.mk_vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var name_row := UiKit.mk_hbox(8)
	v.add_child(name_row)
	var nm := UiKit.mk_label(t["name"], 16, UiKit.INK)
	nm.theme_type_variation = "H2Label"
	name_row.add_child(nm)
	var badge := UiKit.mk_label(TerrainCore.CONTROL_MODE_LABELS[t["controlMode"]], 11, UiKit.BLUE)
	name_row.add_child(badge)
	if bool(t.get("builtin", false)):
		name_row.add_child(UiKit.mk_label("内置 · 不可改删", 11, UiKit.CLAY))
	var note: String = t.get("note", "")
	var note_l := UiKit.mk_muted(note, 12)
	note_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(note_l)
	v.add_child(UiKit.spacer())
	var row := UiKit.mk_hbox(6)
	v.add_child(row)
	row.add_child(UiKit.mk_button("布阵", func(): _use_template(t["id"]), "mini"))
	if not bool(t.get("builtin", false)):
		row.add_child(UiKit.mk_button("编辑", func(): _open_editor(t["id"]), "mini"))
		var shr := UiKit.mk_button("分享", func(): _share_template(t["id"]), "mini")
		shr.tooltip_text = "生成这个模板的分享码，对方导入后就能直接布阵"
		row.add_child(shr)
	var exp := UiKit.mk_button("导出", func(): _export_template(t["id"]), "mini")
	exp.tooltip_text = "导出这个模板（JSON）→「" + TerrainIO.folder_hint(TerrainIO.KIND_TEMPLATE) + "」"
	row.add_child(exp)
	if not bool(t.get("builtin", false)):
		row.add_child(UiKit.mk_button("删除", func(): _delete_template(t["id"]), "mini"))
	return card

func _paint_preview(bc: BoardCanvas, t: Dictionary, n: int, cx: int, cy: int) -> void:
	var col := BoardCanvas.color_of(str(t.get("color", "#7b7163")))
	var col2 := BoardCanvas.color_of(str(t.get("color2", t.get("color", "#7b7163"))))
	bc.center_marks[TerrainCore.idx(cx, cy, n)] = {"color": col, "color2": col2, "shape": str(t.get("marker", "dot"))}
	for p in t.get("points", []):
		var sx := cx + int(p.get("dx", 0))
		var sy := cy + int(p.get("dy", 0))
		if TerrainCore.in_board(sx, sy, n):
			bc.point_marks[TerrainCore.idx(sx, sy, n)] = col
	for r in t.get("rays", []):
		var dv: Array = TerrainCore.DIRECTIONS.get(str(r.get("dir", "right")), [1, 0])
		var k := 1
		while TerrainCore.in_board(cx + int(dv[0]) * k, cy + int(dv[1]) * k, n):
			k += 1
		k = maxi(k - 1, 1)
		bc.arrows.append({
			"x0": float(cx), "y0": float(-cy),
			"x1": float(cx + int(dv[0]) * k), "y1": float(-(cy + int(dv[1]) * k)),
			"color": col, "dash": true,
		})
	bc.queue_redraw()

func _use_template(id: String) -> void:
	selected_template_id = id
	_show_page("game")
	_message.text = "已选中模板，点棋盘盖章。"

# ---------------- 布阵与对局页 ----------------
func _build_game_page() -> void:
	var page := UiKit.mk_vbox(8)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_panels["game"] = page
	_content.add_child(page)

	var head := UiKit.mk_hbox(10)
	page.add_child(head)
	head.add_child(UiKit.mk_h2("布阵与对局"))
	var io_hint := UiKit.mk_muted("导入导出按四类分文件夹：模板 / 模板集 / 布阵 / 实战", 12)
	var io_lines := PackedStringArray(["根目录：文档 / " + TerrainIO.IO_FOLDER])
	for k in [TerrainIO.KIND_TEMPLATE, TerrainIO.KIND_TEMPLATE_SET, TerrainIO.KIND_SETUP, TerrainIO.KIND_GAME]:
		var ks := str(k)
		io_lines.append(TerrainIO.folder_name(ks) + " " + TerrainIO.io_dir(ks).replace("\\", "/"))
	io_hint.tooltip_text = "\n".join(io_lines)
	head.add_child(io_hint)
	head.add_child(UiKit.spacer())
	var btn_in_setup := UiKit.mk_button("导入布阵…", _import_setup_dialog)
	btn_in_setup.tooltip_text = "从「" + TerrainIO.folder_hint(TerrainIO.KIND_SETUP) + "」读入布阵 JSON"
	head.add_child(btn_in_setup)
	var btn_in_game := UiKit.mk_button("导入实战…", _import_game_dialog)
	btn_in_game.tooltip_text = "从「" + TerrainIO.folder_hint(TerrainIO.KIND_GAME) + "」读入实战 JSON（含劫）"
	head.add_child(btn_in_game)

	var body := UiKit.mk_hbox(12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)

	# 左：棋盘 + 判定链
	var left := UiKit.mk_vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)

	var board_panel := PanelContainer.new()
	board_panel.theme_type_variation = "BoardPanel"
	board_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(board_panel)
	canvas = BoardCanvas.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_panel.add_child(canvas)
	canvas.clicked.connect(_on_canvas_click)
	canvas.right_clicked.connect(_on_canvas_right)
	canvas.hover_changed.connect(_on_hover)

	# 客机等待开局时盖在棋盘上的提示
	_wait_layer = CenterContainer.new()
	_wait_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wait_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait_layer.visible = false
	board_panel.add_child(_wait_layer)
	var wait_card := UiKit.mk_card()
	_wait_layer.add_child(wait_card)
	var wait_v := UiKit.mk_vbox(4)
	wait_card.add_child(wait_v)
	wait_v.add_child(UiKit.mk_h2("联机中"))
	wait_v.add_child(UiKit.mk_muted("等待房主开局…", 13))

	var chain_box := UiKit.mk_card()
	left.add_child(chain_box)
	var chain_v := UiKit.mk_vbox(6)
	chain_box.add_child(chain_v)
	_chain = UiKit.mk_muted("判定链：盘内 → 空点 → 地形 → 提子 → 自杀 → 回提", 12)
	_chain.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chain_v.add_child(_chain)
	_message = UiKit.mk_label("选一个模板，点棋盘布阵。", 14, UiKit.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	chain_v.add_child(_message)

	# 右：侧栏
	_side_panel = UiKit.mk_vbox(12)
	_side_panel.custom_minimum_size = Vector2(320, 0)
	body.add_child(_side_panel)

	_setup_panel = UiKit.mk_card()
	_side_panel.add_child(_setup_panel)
	var setup_v := UiKit.mk_vbox(10)
	_setup_panel.add_child(setup_v)
	setup_v.add_child(UiKit.mk_h2("布阵"))
	var mode_row := UiKit.mk_hbox(8)
	mode_row.add_child(UiKit.mk_muted("玩法", 13))
	_mode_select = OptionButton.new()
	_mode_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in range(PLAY_MODES.size()):
		_mode_select.add_item(PLAY_MODES[i], i)
	_mode_select.select(play_mode)
	_mode_select.item_selected.connect(_on_mode_selected)
	_mode_select.tooltip_text = "五子棋：只判空点与地形，不提子、不判劫、不判自杀，无终局判定，胜负人工。"
	mode_row.add_child(_mode_select)
	setup_v.add_child(mode_row)
	var size_row := UiKit.mk_hbox(8)
	size_row.add_child(UiKit.mk_muted("棋盘边长", 13))
	_size_spin = SpinBox.new()
	_size_spin.min_value = 3
	_size_spin.max_value = 49
	_size_spin.value = board_size
	_size_spin.custom_minimum_size = Vector2(80, 0)
	_size_spin.value_changed.connect(func(v): board_size = int(v); _rebuild_setup(); _save_data())
	_size_spin.get_line_edit().text_submitted.connect(func(_t): _size_spin.apply())
	size_row.add_child(_size_spin)
	var size_apply := UiKit.mk_button("应用", func(): _size_spin.apply(), "mini")
	size_apply.tooltip_text = "输入边长后点这里重建棋盘；按回车也可以。"
	size_row.add_child(size_apply)
	size_row.add_child(UiKit.mk_muted("3–49", 12))
	setup_v.add_child(size_row)
	var tpl_row := UiKit.mk_hbox(8)
	tpl_row.add_child(UiKit.mk_muted("盖章模板", 13))
	_tpl_select = OptionButton.new()
	_tpl_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tpl_select.item_selected.connect(_on_tpl_selected)
	tpl_row.add_child(_tpl_select)
	setup_v.add_child(tpl_row)
	var desc_card := UiKit.mk_card()
	setup_v.add_child(desc_card)
	var desc_v := UiKit.mk_vbox(6)
	desc_card.add_child(desc_v)
	_tpl_desc = UiKit.mk_label("", 12, UiKit.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	desc_v.add_child(_tpl_desc)
	setup_v.add_child(UiKit.mk_label("已盖章", 14, UiKit.GREEN))
	var setup_scroll := UiKit.mk_scroll(UiKit.mk_vbox(4))
	setup_scroll.custom_minimum_size = Vector2(0, 140)
	_setup_list = setup_scroll.get_child(0) as VBoxContainer
	setup_v.add_child(setup_scroll)
	var setup_actions := UiKit.mk_hbox(6)
	setup_v.add_child(setup_actions)
	setup_actions.add_child(UiKit.mk_button("示例布局", _load_example, "mini"))
	setup_actions.add_child(UiKit.mk_button("清空地形", _clear_instances, "mini"))
	setup_actions.add_child(UiKit.mk_button("反馈", _open_feedback, "mini"))
	var setup_io := UiKit.mk_hbox(6)
	setup_v.add_child(setup_io)
	var btn_exp_setup := UiKit.mk_button("导出布阵…", _export_setup, "mini")
	btn_exp_setup.tooltip_text = "把当前棋盘边长与全部已盖章地形存成 JSON →「" + TerrainIO.folder_hint(TerrainIO.KIND_SETUP) + "」"
	setup_io.add_child(btn_exp_setup)
	var btn_share_setup := UiKit.mk_button("分享布阵", _share_setup, "mini")
	btn_share_setup.tooltip_text = "生成一串分享码，发给对方就能还原这套布阵（自带用到的地形）"
	setup_io.add_child(btn_share_setup)
	setup_v.add_child(UiKit.mk_button("开始对局 →", _start_game, "primary"))

	_play_panel = UiKit.mk_card()
	_play_panel.visible = false
	_side_panel.add_child(_play_panel)
	var play_v := UiKit.mk_vbox(10)
	_play_panel.add_child(play_v)
	play_v.add_child(UiKit.mk_h2("对局"))
	_play_info = UiKit.mk_label("", 13, UiKit.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	play_v.add_child(_play_info)
	_play_hover = UiKit.mk_muted("悬停点位查看详情", 13)
	_play_hover.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	play_v.add_child(_play_hover)
	_play_stats = UiKit.mk_label("", 12, UiKit.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	play_v.add_child(_play_stats)
	var disp := UiKit.mk_hbox(8)
	play_v.add_child(disp)
	var cb_overlay := CheckBox.new()
	cb_overlay.text = "邻域/辅助线"
	cb_overlay.button_pressed = show_overlays
	cb_overlay.toggled.connect(func(p):
		show_overlays = p
		_fill_board_from_game()
	)
	disp.add_child(cb_overlay)
	var cb_label := CheckBox.new()
	cb_label.text = "坐标"
	cb_label.button_pressed = true
	cb_label.toggled.connect(func(p): canvas.show_labels = p; canvas.queue_redraw())
	disp.add_child(cb_label)
	_cb_qi = CheckBox.new()
	_cb_qi.text = "气数"
	_cb_qi.toggled.connect(func(p): canvas.show_libs = p and play_mode == MODE_GO; canvas.queue_redraw())
	disp.add_child(_cb_qi)
	_cb_ko = CheckBox.new()
	_cb_ko.text = "劫点"
	_cb_ko.toggled.connect(func(p): canvas.show_ko_diff = p and play_mode == MODE_GO; canvas.queue_redraw())
	disp.add_child(_cb_ko)
	play_v.add_child(UiKit.mk_label("棋谱", 14, UiKit.GREEN))
	var play_scroll := UiKit.mk_scroll(UiKit.mk_vbox(4))
	play_scroll.custom_minimum_size = Vector2(0, 220)
	_play_log = play_scroll.get_child(0) as VBoxContainer
	play_v.add_child(play_scroll)
	var play_actions := UiKit.mk_hbox(6)
	play_v.add_child(play_actions)
	play_actions.add_child(UiKit.mk_button("虚着", _on_pass, "mini"))
	play_actions.add_child(UiKit.mk_button("悔棋", _on_undo, "mini"))
	play_actions.add_child(UiKit.mk_button("再来一局", _restart_game, "mini"))
	play_actions.add_child(UiKit.mk_button("反馈", _open_feedback, "mini"))
	var play_io := UiKit.mk_hbox(6)
	play_v.add_child(play_io)
	var btn_exp_game := UiKit.mk_button("导出实战…", _export_game, "mini")
	btn_exp_game.tooltip_text = "连盘面、提子、棋谱与劫基准一起导出 →「" + TerrainIO.folder_hint(TerrainIO.KIND_GAME) + "」"
	play_io.add_child(btn_exp_game)
	var btn_share_game := UiKit.mk_button("分享实战", _share_game, "mini")
	btn_share_game.tooltip_text = "生成分享码，对方导入后能接着这一手继续下"
	play_io.add_child(btn_share_game)
	_btn_back_setup = UiKit.mk_button("← 返回布阵", _back_to_setup)
	play_v.add_child(_btn_back_setup)

	# 客机等待：布阵 / 对局两张卡都收起，只留断开入口
	_wait_panel = UiKit.mk_card()
	_wait_panel.visible = false
	_side_panel.add_child(_wait_panel)
	var wait_side := UiKit.mk_vbox(8)
	_wait_panel.add_child(wait_side)
	wait_side.add_child(UiKit.mk_h2("联机等待"))
	var wait_hint := UiKit.mk_muted("已连接房主，等待房主开局…", 13)
	wait_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wait_side.add_child(wait_hint)
	wait_side.add_child(UiKit.mk_button("断开联机", _on_lan_disconnect, "mini"))

func _refresh_game_page() -> void:
	_apply_display_switches()
	_render_chain()
	_update_lan_ui()
	if phase == "wait":
		_setup_panel.visible = false
		_play_panel.visible = false
		_wait_panel.visible = true
		_wait_layer.visible = true
		_message.text = _wait_text
		return
	_wait_panel.visible = false
	_wait_layer.visible = false
	if phase == "setup":
		_rebuild_setup()
		_setup_panel.visible = true
		_play_panel.visible = false
	else:
		_setup_panel.visible = false
		_play_panel.visible = true
		_btn_back_setup.visible = not LanNet.is_client()
		_fill_board_from_game()
		_render_play()

## 顶栏联机状态：房主 / 客机 / 对局中
func _update_lan_ui() -> void:
	if _lan_chip == null:
		return
	var text := ""
	if lan_match:
		text = "联机 · " + ("房主（黑）" if my_color == TerrainCore.BLACK else "客机（白）")
	elif LanNet.is_host():
		text = "联机 · 房主" + ("（对手已加入）" if LanNet.linked() else "（等待对手）")
	elif LanNet.is_client():
		text = "联机 · 客机（等待开局）"
	_lan_chip.text = text
	_lan_chip.visible = text != ""

## 气数 / 劫点是围棋指标：五子棋下隐藏开关并清掉盘面叠加
func _apply_display_switches() -> void:
	if _cb_qi == null or _cb_ko == null or canvas == null:
		return
	var is_go := play_mode == MODE_GO
	_cb_qi.visible = is_go
	_cb_ko.visible = is_go
	canvas.show_libs = is_go and _cb_qi.button_pressed
	canvas.show_ko_diff = is_go and _cb_ko.button_pressed
	if not is_go:
		canvas.lib_counts.clear()
		canvas.ko_points.clear()
		canvas.queue_redraw()

func _rules_name() -> String:
	return "gomoku" if play_mode == MODE_GOMOKU else "go"

func _rebuild_setup() -> void:
	board_size = clampi(board_size, 3, 49)
	# 过滤越界 / 失效引用
	instances = instances.filter(func(inst):
		return find_template(inst["templateId"]).size() > 0 and TerrainCore.in_board(int(inst["cx"]), int(inst["cy"]), board_size))
	setup_geom = BoardGeometry.build_board("square", board_size)
	setup_terrain = TerrainCore.TerrainEngine.new(templates, instances, board_size)
	canvas.setup(setup_geom)
	_apply_marks(setup_terrain, board_size)
	_refresh_tpl_select()
	_render_setup_list()
	_message.text = "选一个模板，点棋盘把它盖在中心；右键移除该点地形。改边长后按回车或点「应用」。"

func _fill_board_from_game() -> void:
	if game == null:
		return
	# 直接从别的页开局的路径（联机 / 脚本）里画布可能还没按新盘面尺寸铺好
	if canvas.stones.size() != game.board.size():
		canvas.stones.resize(game.board.size())
		canvas.stones.fill(TerrainCore.EMPTY)
	for i in range(game.board.size()):
		canvas.stones[i] = game.board[i]
	if game.lastMove != null:
		canvas.last_move = {"x": TerrainCore.idx(int(game.lastMove["x"]), int(game.lastMove["y"]), game.n), "color": game.lastMove["color"]}
	else:
		canvas.last_move = null
	_apply_marks(game_terrain, game.n, game.board, game.turn)
	ko_points = [] if play_mode == MODE_GOMOKU else game.find_ko_points()
	canvas.ko_points.clear()
	for p in ko_points:
		canvas.ko_points[TerrainCore.idx(p["x"], p["y"], game.n)] = true
	canvas.queue_redraw()

func _apply_marks(terr: TerrainCore.TerrainEngine, n: int, board: Array = [], mover: int = TerrainCore.BLACK) -> void:
	if board.is_empty():
		board = []
		board.resize(n * n)
		board.fill(TerrainCore.EMPTY)
	canvas.forbidden.clear()
	canvas.no_qi.clear()
	canvas.scope.clear()
	canvas.center_marks.clear()
	canvas.point_marks.clear()
	canvas.point_labels.clear()
	canvas.arrows.clear()
	var overlay_on: bool = phase != "play" or show_overlays
	# 先落中心：一个点位只做一个地形的中心
	var center_idx := {}
	var claims := {}  # 邻点 idx -> {"owners": {地形实例: true}, "color": 模板色}
	for inst in terr.instances:
		var t = terr.get_template(inst.get("templateId", ""))
		if t.is_empty():
			continue
		var cx := int(inst["cx"])
		var cy := int(inst["cy"])
		if not TerrainCore.in_board(cx, cy, n):
			continue
		var col := BoardCanvas.color_of(str(t.get("color", "#7b7163")))
		var col2 := BoardCanvas.color_of(str(t.get("color2", t.get("color", "#7b7163"))))
		var ci := TerrainCore.idx(cx, cy, n)
		center_idx[ci] = true
		canvas.center_marks[ci] = {"color": col, "color2": col2, "shape": str(t.get("marker", "dot"))}
		if overlay_on:
			var owner := str(cx) + "," + str(cy)
			for p in t.get("points", []):
				var sx := cx + int(p.get("dx", 0))
				var sy := cy + int(p.get("dy", 0))
				if not TerrainCore.in_board(sx, sy, n):
					continue
				_add_claim(claims, owner, col, TerrainCore.idx(sx, sy, n))
			var ctrl_mode := str(t.get("controlMode", "none"))
			if ctrl_mode == "centerToRay":
				for r in t.get("rays", []):
					var res: Dictionary = terr.evaluate_ray(r, cx, cy, mover, board)
					var ex := cx
					var ey := cy
					if res["cutFound"]:
						ex = int(res["cutX"])
						ey = int(res["cutY"])
					elif not (res["cells"] as Array).is_empty():
						var last: Dictionary = res["cells"][res["cells"].size() - 1]
						ex = int(last["x"])
						ey = int(last["y"])
					if res["pass"]:
						for c in res["segment"]:
							_add_claim(claims, owner, col, TerrainCore.idx(int(c["x"]), int(c["y"]), n))
					if ex == cx and ey == cy:
						continue
					canvas.arrows.append({
						"x0": float(cx), "y0": float(-cy),
						"x1": float(ex), "y1": float(-ey),
						"color": col, "dash": true, "label": "",
					})
			elif ctrl_mode == "rayToCenter":
				for r in t.get("rays", []):
					var dk := str(r.get("dir", ""))
					if not TerrainCore.DIRECTIONS.has(dk):
						continue
					var dv: Array = TerrainCore.DIRECTIONS[dk]
					var k := 1
					var lx := cx
					var ly := cy
					while TerrainCore.in_board(cx + int(dv[0]) * k, cy + int(dv[1]) * k, n):
						lx = cx + int(dv[0]) * k
						ly = cy + int(dv[1]) * k
						k += 1
					if lx == cx and ly == cy:
						continue
					canvas.arrows.append({
						"x0": float(cx), "y0": float(-cy),
						"x1": float(lx), "y1": float(-ly),
						"color": col, "dash": true, "label": "",
					})
	# 邻域：单个地形显示模板色；不同地形邻域重叠时统一白色；与地形中心重合的点只显示中心
	if overlay_on:
		for pi in claims:
			if center_idx.has(pi):
				continue
			var claim_data: Dictionary = claims[pi]
			var owners: Dictionary = claim_data["owners"]
			canvas.point_marks[pi] = Color.WHITE if owners.size() > 1 else claim_data["color"]
	for y in range(n):
		for x in range(n):
			var idx := TerrainCore.idx(x, y, n)
			if terr.is_permanent_forbidden(x, y):
				canvas.forbidden[idx] = true
			if terr.is_no_qi(x, y):
				canvas.no_qi[idx] = true
	canvas.queue_redraw()

func _add_claim(claims: Dictionary, owner: String, col: Color, claim_idx: int) -> void:
	var claim: Dictionary = claims.get(claim_idx, {})
	if claim.is_empty():
		claim = {"owners": {}, "color": col}
		claims[claim_idx] = claim
	claim["owners"][owner] = true

func find_template(id: String) -> Dictionary:
	for t in templates:
		if t["id"] == id:
			return t
	return {}

func _on_mode_selected(idx: int) -> void:
	if lan_match:
		if _mode_select != null:
			_mode_select.select(play_mode)
		_toast_msg("联机对局中不能切换玩法，先结束联机。", false)
		return
	var next_mode := clampi(idx, 0, PLAY_MODES.size() - 1)
	if _mode_select != null and _mode_select.selected != next_mode:
		_mode_select.select(next_mode)
	if next_mode == play_mode:
		return
	play_mode = next_mode
	if phase == "play" and game_terrain != null:
		# 规则变了，用同一套地形重开一局，避免围棋的提子 / 劫基准带进五子棋
		game = TerrainCore.TerrainGame.new(game_terrain, board_size, _rules_name())
		last_attempt = {}
		ko_points = []
		_refresh_game_page()
		_message.text = "已切换到" + PLAY_MODES[play_mode] + "规则，重新开局。"
	else:
		_apply_display_switches()
		_render_chain()

func _on_tpl_selected(idx: int) -> void:
	if idx >= 0 and idx < templates.size():
		selected_template_id = templates[idx]["id"]
	_refresh_tpl_desc()

func _refresh_tpl_desc() -> void:
	if _tpl_desc == null:
		return
	var t := find_template(selected_template_id)
	if t.is_empty():
		_tpl_desc.text = "（未选择模板）"
		return
	var mode: String = TerrainCore.CONTROL_MODE_LABELS.get(t["controlMode"], t["controlMode"])
	var note := str(t.get("note", ""))
	_tpl_desc.text = "模式：" + mode + ("\n" + note if note != "" else "")

func _refresh_tpl_select() -> void:
	if _tpl_select == null:
		return
	_tpl_select.clear()
	for i in range(templates.size()):
		_tpl_select.add_item(templates[i]["name"], i)
	var sel := -1
	for i in range(_tpl_select.item_count):
		if templates[i]["id"] == selected_template_id:
			sel = i
	if sel >= 0:
		_tpl_select.select(sel)
	elif not templates.is_empty():
		selected_template_id = templates[0]["id"]
		_tpl_select.select(0)
	_refresh_tpl_desc()

func _render_setup_list() -> void:
	for c in _setup_list.get_children():
		c.queue_free()
	if instances.is_empty():
		_setup_list.add_child(UiKit.mk_label("还没有盖章地形。", 12, UiKit.MUTED))
		return
	for inst in instances:
		var t := find_template(inst["templateId"])
		var name: String = t.get("name", inst["templateId"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.add_child(UiKit.mk_label(TerrainCore.coord_label(int(inst["cx"]), int(inst["cy"])), 12, UiKit.INK))
		row.add_child(UiKit.mk_label(name, 12, UiKit.BLUE))
		_setup_list.add_child(row)

func _load_example() -> void:
	var mapped: Array = []
	for raw in SeedTemplates.example_layout():
		var inst: Dictionary = raw.duplicate(true)
		var t := find_template(str(inst.get("templateId", "")))
		if t.is_empty():
			# 旧存档保留的是旧 id：按示例模板名称回退匹配
			var seed_name := ""
			for s in SeedTemplates.seed_templates():
				if str(s.get("id", "")) == str(inst.get("templateId", "")):
					seed_name = str(s.get("name", ""))
					break
			if seed_name != "":
				for existing in templates:
					if str(existing.get("name", "")) == seed_name:
						t = existing
						break
		if t.is_empty():
			continue
		if not TerrainCore.in_board(int(inst.get("cx", -1)), int(inst.get("cy", -1)), board_size):
			continue
		inst["templateId"] = t["id"]
		mapped.append(inst)
	instances = mapped
	_rebuild_setup()
	_save_data()
	_message.text = "已载入示例布局，可继续盖章或调整。"

func _clear_instances() -> void:
	instances.clear()
	_rebuild_setup()
	_save_data()
	_message.text = "已清空全部地形。"

func _start_game() -> void:
	if LanNet.is_client():
		_message.text = "联机对局由房主开局，请等待房主开始。"
		return
	if LanNet.is_host() and (not LanNet.linked() or not _peer_ready):
		_message.text = "房间已开但对手还没加入：等对手进来再开始，或先在「联机」面板里断开。"
		return
	var used := instances.filter(func(inst):
		return find_template(inst["templateId"]).size() > 0 and TerrainCore.in_board(int(inst["cx"]), int(inst["cy"]), board_size))
	frozen_templates = templates.duplicate(true)
	frozen_instances = used.duplicate(true)
	game_terrain = TerrainCore.TerrainEngine.new(frozen_templates, frozen_instances, board_size)
	game = TerrainCore.TerrainGame.new(game_terrain, board_size, _rules_name())
	phase = "play"
	lan_match = LanNet.is_host() and LanNet.linked()
	_reset_undo_request()
	my_color = TerrainCore.BLACK
	last_attempt = {}
	ko_points = []
	_refresh_game_page()
	_message.text = "对局开始：黑先。点空点落子；被拒时看右侧点位详情。" if play_mode == MODE_GO else "五子棋开始：黑先，自由落子；地形照样拦，胜负人工。"
	if lan_match:
		LanNet.send("terrain.start", LanPayload.terrain_start(game.n, game.ruleset, frozen_templates, frozen_instances, game.snapshot()))
		_message.text += " 已把布阵与开局同步给对手。"

func _restart_game() -> void:
	if game_terrain == null:
		_back_to_setup()
		return
	if lan_match and LanNet.is_client():
		LanNet.send("restart", {})
		return
	_do_restart()

func _do_restart() -> void:
	game = TerrainCore.TerrainGame.new(game_terrain, board_size, _rules_name())
	phase = "play"
	_reset_undo_request()
	last_attempt = {}
	ko_points = []
	_refresh_game_page()
	_message.text = "新对局开始，黑先。"
	if lan_match and LanNet.is_host():
		LanNet.send("terrain.start", LanPayload.terrain_start(game.n, game.ruleset, frozen_templates, frozen_instances, game.snapshot()))

func _back_to_setup() -> void:
	if lan_match and LanNet.is_host():
		LanNet.send("terrain.stop", {})
	_reset_undo_request()
	lan_match = false
	my_color = TerrainCore.BLACK
	phase = "setup"
	game = null
	game_terrain = null
	frozen_templates = []
	frozen_instances = []
	last_attempt = {}
	ko_points = []
	_refresh_game_page()
	_message.text = "回到布阵。可以继续盖章，或重新开始对局。"

func _on_pass() -> void:
	if game == null:
		return
	if lan_match:
		if game.turn != my_color:
			_message.text = "还没轮到你。"
			return
		if LanNet.is_client():
			LanNet.send("pass", {})
			return
	_do_pass()

func _do_pass() -> void:
	var r := game.do_pass()
	if not r["ok"]:
		_message.text = r.get("msg", "对局已结束")
		return
	last_attempt = {"ok": true, "pass": true, "result": game.result}
	_refresh_game_page()
	_message.text = "虚着。轮到" + ("黑" if game.turn == TerrainCore.BLACK else "白") + "方。"
	_broadcast_state(last_attempt)

func _on_undo() -> void:
	if game == null:
		return
	if _awaiting_undo:
		_message.text = "已发出悔棋请求，等对方回应。"
		return
	if lan_match:
		# 只能悔自己刚下的一手；对方的最后手必须先由对方发起（或经对方同意）
		if not game.owns_last_move(my_color):
			_message.text = "只能悔自己刚下的一手。" + ("" if game.move_serial() == 0 else "最后一手是对方的，不能替对方悔棋。")
			return
		_undo_pending_serial = game.move_serial()
		_awaiting_undo = true
		if LanNet.is_client():
			LanNet.send("undo", {})
			_message.text = "已请求悔棋，等房主同意。"
		else:
			LanNet.send("undo.request", {})
			_message.text = "已请求悔棋，等对手同意。"
		return
	_do_undo()

func _do_undo(local_note: String = "已悔棋，回到上一手。", remote_note: String = "") -> void:
	var r := game.undo()
	if not r["ok"]:
		_message.text = "没有可悔的棋。"
		return
	last_attempt = {}
	_refresh_game_page()
	_message.text = local_note
	_broadcast_state({}, remote_note)

## 弹一个「是否同意悔棋」的确认框；同时只允许存在一个
func _ask_undo(title: String, body: String, cb: Callable) -> void:
	if _undo_dialog != null and is_instance_valid(_undo_dialog):
		_undo_dialog.queue_free()
	_undo_dialog = CONFIRM_DIALOG.new()
	add_child(_undo_dialog)
	_undo_dialog.answered.connect(func(ok: bool):
		_undo_dialog = null
		cb.call(ok)
	)
	_undo_dialog.ask(title, body, "同意悔棋", "拒绝")

func _move_kind_text() -> String:
	if game == null:
		return ""
	return "虚着" if game.last_move_type() == "pass" else "落子"

## 新局 / 换局 / 断线时清掉未决的悔棋请求与弹窗
func _reset_undo_request() -> void:
	_awaiting_undo = false
	_undo_pending_serial = 0
	if _undo_dialog != null and is_instance_valid(_undo_dialog):
		_undo_dialog.queue_free()
		_undo_dialog = null

## 房主收到客机的悔棋请求：最后手必须是白方（客机）的，同意后才真正回退
func _host_client_undo_request() -> void:
	if game == null or not lan_match or phase != "play":
		LanNet.send("undo.reject", {"reason": "busy"})
		return
	if not game.owns_last_move(TerrainCore.WHITE):
		LanNet.send("undo.reject", {"reason": "not_yours"})
		return
	var serial := game.move_serial()
	_ask_undo("对手请求悔棋",
		"客机想撤销第 " + str(serial) + " 手（白方 · " + _move_kind_text() + "）。\n是否同意？",
		func(ok: bool):
			if not ok:
				LanNet.send("undo.reject", {"reason": "declined"})
				_message.text = "已拒绝对方的悔棋请求。"
				return
			if game == null or game.move_serial() != serial or not game.owns_last_move(TerrainCore.WHITE):
				LanNet.send("undo.reject", {"reason": "changed"})
				_message.text = "盘面已变化，悔棋请求作废。"
				return
			_do_undo("已同意对方悔棋。", "对方已同意悔棋。")
	)

## 客机收到房主的悔棋请求：最后手必须是黑方（房主）的
func _client_host_undo_request() -> void:
	if game == null or not lan_match:
		LanNet.send("undo.response", {"accept": false, "reason": "busy"})
		return
	if not game.owns_last_move(TerrainCore.BLACK):
		LanNet.send("undo.response", {"accept": false, "reason": "not_yours"})
		return
	var serial := game.move_serial()
	_ask_undo("房主请求悔棋",
		"房主想撤销第 " + str(serial) + " 手（黑方 · " + _move_kind_text() + "）。\n是否同意？",
		func(ok: bool):
			if game == null or game.move_serial() != serial or not game.owns_last_move(TerrainCore.BLACK):
				LanNet.send("undo.response", {"accept": false, "reason": "changed"})
				_message.text = "盘面已变化，悔棋请求作废。"
				return
			LanNet.send("undo.response", {"accept": ok, "reason": "" if ok else "declined"})
			_message.text = "已同意，等房主回退。" if ok else "已拒绝对方的悔棋请求。"
	)

## 房主收到客机对「房主悔棋请求」的答复
func _on_undo_response(payload: Dictionary) -> void:
	if not _awaiting_undo:
		return
	_awaiting_undo = false
	if not bool(payload.get("accept", false)):
		_message.text = "对方拒绝悔棋。"
		return
	if game == null or game.move_serial() != _undo_pending_serial or not game.owns_last_move(TerrainCore.BLACK):
		_message.text = "盘面已变化，悔棋请求作废。"
		return
	_do_undo("对方已同意，已悔一着。")

## 客机收到房主对「客机悔棋请求」的答复（拒绝时才走这里；同意由状态同步带回来）
func _on_undo_rejected(reason: String) -> void:
	_awaiting_undo = false
	match reason:
		"declined":
			_message.text = "房主拒绝悔棋。"
		"not_yours":
			_message.text = "只能悔自己刚下的一手。"
		"changed":
			_message.text = "盘面已变化，悔棋请求作废。"
		_:
			_message.text = "暂时无法悔棋，请稍后再试。"

func _render_play() -> void:
	if game == null:
		return
	var turn_name := "黑方" if game.turn == TerrainCore.BLACK else "白方"
	var is_go := play_mode == MODE_GO
	var mode_txt: String = PLAY_MODES[play_mode]
	var info_lines: Array = ["玩法：" + mode_txt]
	info_lines.append("已终局" if game.ended else turn_name + "落子")
	if lan_match:
		info_lines.append("联机：你执" + ("黑" if my_color == TerrainCore.BLACK else "白") + ("" if game.ended or game.turn == my_color else " · 等待对方"))
	if is_go:
		var ko_names: Array = ko_points.map(func(p): return TerrainCore.coord_label(p["x"], p["y"]))
		var ko_txt: String = "—" if ko_names.is_empty() else UiKit.join(ko_names, "、")
		info_lines.append("第 " + str(game.moveNo) + " 手 · 提子 黑 " + str(game.caps[TerrainCore.BLACK]) + " / 白 " + str(game.caps[TerrainCore.WHITE]))
		info_lines.append("劫点：" + ko_txt)
	else:
		info_lines.append("第 " + str(game.moveNo) + " 手")
	info_lines.append(game.result)
	_play_info.text = "\n".join(info_lines)
	var nb := 0
	var nw := 0
	for y in range(game.n):
		for x in range(game.n):
			var v: int = game.board[TerrainCore.idx(x, y, game.n)]
			if v == TerrainCore.BLACK:
				nb += 1
			elif v == TerrainCore.WHITE:
				nw += 1
	canvas.lib_counts.clear()
	if is_go:
		var visited := {}
		var groups := 0
		var singles := 0
		var lib_sum := 0.0
		for y in range(game.n):
			for x in range(game.n):
				if game.board[TerrainCore.idx(x, y, game.n)] == TerrainCore.EMPTY or visited.has(TerrainCore.idx(x, y, game.n)):
					continue
				var g := game.get_group(x, y)
				groups += 1
				lib_sum += g["liberties"].size()
				if g["stones"].size() == 1:
					singles += 1
				for s in g["stones"]:
					var sid := TerrainCore.idx(int(s[0]), int(s[1]), game.n)
					visited[sid] = true
					canvas.lib_counts[sid] = g["liberties"].size()
		var fill := 100.0 * (nb + nw) / game.board.size()
		var avg_lib: float = lib_sum / max(groups, 1)
		_play_stats.text = "黑子 / 白子：" + str(nb) + " / " + str(nw) + "\n棋团：" + str(groups) + " · 单子：" + str(singles) + " · 平均气：" + ("%.2f" % avg_lib) + "\n填盘率：" + ("%.1f" % fill) + "%"
	else:
		# 五子棋没有提子 / 棋团 / 气 / 填盘率这些围棋口径
		_play_stats.text = "黑子 / 白子：" + str(nb) + " / " + str(nw) + "\n虚着：" + str(game.passes)
	for c in _play_log.get_children():
		c.queue_free()
	for m in game.log:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		if m.get("type", "") == "pass":
			row.add_child(UiKit.mk_label("·", 12, UiKit.MUTED))
			row.add_child(UiKit.mk_label("虚着", 12, UiKit.MUTED))
		else:
			var col := UiKit.STONE_BLACK if m["color"] == TerrainCore.BLACK else UiKit.STONE_WHITE
			row.add_child(UiKit.mk_label("●", 12, col))
			var mlbl = m.get("label")
			if mlbl == null:
				mlbl = "—"
			row.add_child(UiKit.mk_label(str(mlbl), 12, UiKit.INK))
			if m.get("captured", 0) > 0:
				row.add_child(UiKit.mk_label("提 " + str(m["captured"]), 12, UiKit.GOLD))
		_play_log.add_child(row)
	_render_chain()

# ---------------- 局域网联机 ----------------

func _open_lan_panel() -> void:
	if _lan_panel != null and is_instance_valid(_lan_panel):
		return
	_lan_panel = LanPanel.new()
	_lan_panel.closed.connect(func(): _lan_panel = null)
	add_child(_lan_panel)

func _on_lan_disconnect() -> void:
	_reset_undo_request()
	LanNet.leave("已断开，回到单机布阵")

func _broadcast_state(attempt: Dictionary = {}, note: String = "") -> void:
	if not lan_match or not LanNet.is_host() or game == null:
		return
	LanNet.send("terrain.state", {
		"state": game.snapshot(),
		"note": note if note != "" else _message.text,
		"attempt": _prune_attempt(attempt),
	})

## 只把判定链和拒绝原因发给客机：完整的 admission detail 太大，也没必要
func _prune_attempt(r: Dictionary) -> Dictionary:
	if r.is_empty():
		return {}
	if bool(r.get("ok", false)):
		return {"ok": true, "pass": bool(r.get("pass", false))}
	var adm: Dictionary = {}
	if typeof(r.get("admission", null)) == TYPE_DICTIONARY:
		adm = r["admission"]
	var reasons: Array = []
	for reason in adm.get("reasons", []):
		if typeof(reason) == TYPE_DICTIONARY:
			reasons.append({
				"templateName": str(reason.get("templateName", "")),
				"message": str(reason.get("message", "")),
			})
	return {
		"ok": false, "stage": str(r.get("stage", "")),
		"admission": {"hard": bool(adm.get("hard", false)), "reasons": reasons},
	}

func _on_lan_changed() -> void:
	_update_lan_ui()
	if _exiting or not is_inside_tree():
		return
	if LanNet.active():
		return
	_peer_ready = false
	if phase == "wait":
		phase = "setup"
		_refresh_game_page()
		_message.text = "已断开联机，回到本地布阵。"
	if lan_match:
		lan_match = false
		my_color = TerrainCore.BLACK
		_message.text = "联机已断开，回到本地双人对局。"
		_refresh_game_page()

func _on_lan_peer_joined(_id: int) -> void:
	_update_lan_ui()
	if _exiting or not is_inside_tree():
		return
	# 先报自己的玩法，对方确认同一种玩法后再同步盘面，避免两个入口串线
	_peer_ready = false
	LanNet.send("lan.hello", {"mode": LAN_MODE})
	_toast_msg("对手已连上，正在确认玩法…")

func _on_lan_peer_left(_id: int) -> void:
	_reset_undo_request()
	_peer_ready = false
	_update_lan_ui()
	if lan_match:
		lan_match = false
		my_color = TerrainCore.BLACK
		_message.text = "对手已断开，回到本地双人对局。"
		_refresh_game_page()
	_toast_msg("对手已断开联机。", false)

func _on_lan_connected_ok() -> void:
	# 房主可能抢在 connected_ok 之前就把开局发过来：已经开局就不要再清空
	if lan_match and game != null:
		_update_lan_ui()
		return
	_show_page("game")
	_enter_lan_wait("已连接房主，等待房主开局…")
	_toast_msg("已连接房主，等待开场。")

func _mode_label(mode: String) -> String:
	if mode == "terrain":
		return "地形对局"
	if mode == "free":
		return "特殊形状棋盘"
	return "另一个玩法"

func _client_hello(payload: Dictionary) -> void:
	var mode := str(payload.get("mode", ""))
	if mode != LAN_MODE:
		_toast_msg("房主开的是「" + _mode_label(mode) + "」，请从那个入口加入联机。", false)
		LanNet.leave("玩法不匹配")
		return
	LanNet.send("lan.ready", {"mode": LAN_MODE})

func _host_ready(payload: Dictionary) -> void:
	var mode := str(payload.get("mode", ""))
	if mode != LAN_MODE:
		_toast_msg("对方进的是「" + _mode_label(mode) + "」，联机已断开。", false)
		LanNet.leave("玩法不匹配")
		return
	_peer_ready = true
	_update_lan_ui()
	if phase == "play" and game != null:
		lan_match = true
		my_color = TerrainCore.BLACK
		LanNet.send("terrain.start", LanPayload.terrain_start(game.n, game.ruleset, frozen_templates, frozen_instances, game.snapshot()))
		_message.text = "对手已加入，已把当前对局同步给他（对手执白）。"
		_refresh_game_page()
		_toast_msg("对手已加入，联机对局开始。")
	else:
		_toast_msg("对手已加入，点「开始对局」开局。")

func _on_lan_connect_failed(message: String) -> void:
	_toast_msg(message, false)
	if phase == "wait":
		phase = "setup"
		lan_match = false
		my_color = TerrainCore.BLACK
		_refresh_game_page()

func _on_lan_host_left(message: String) -> void:
	_reset_undo_request()
	lan_match = false
	my_color = TerrainCore.BLACK
	if phase == "play" or phase == "wait":
		phase = "setup"
		game = null
		game_terrain = null
		frozen_templates = []
		frozen_instances = []
		last_attempt = {}
		ko_points = []
		_refresh_game_page()
	_toast_msg(message, false)

func _enter_lan_wait(text: String) -> void:
	_reset_undo_request()
	_wait_text = text
	lan_match = false
	my_color = TerrainCore.BLACK
	phase = "wait"
	game = null
	game_terrain = null
	frozen_templates = []
	frozen_instances = []
	last_attempt = {}
	ko_points = []
	canvas.setup(BoardGeometry.build_board("square", board_size))
	_refresh_game_page()

func _on_lan_message(topic: String, payload: Dictionary, from_peer: int) -> void:
	if _exiting:
		return
	if LanNet.is_client() and from_peer == 1:
		match topic:
			"lan.hello":
				_client_hello(payload)
			"terrain.start":
				_client_apply_start(payload)
			"terrain.state":
				_client_apply_state(payload)
			"terrain.stop":
				_enter_lan_wait("房主已结束本局，等待下一局…")
				_toast_msg("房主回到布阵，等待下一局。")
			"undo.request":
				_client_host_undo_request()
			"undo.reject":
				_on_undo_rejected(str(payload.get("reason", "")))
		return
	if LanNet.is_host() and from_peer != 0 and from_peer != 1:
		match topic:
			"lan.ready":
				_host_ready(payload)
			"lan.hello":
				_host_hello(payload)
			"undo.response":
				_on_undo_response(payload)
			"lan.bye":
				_on_peer_parked()
			_:
				_on_client_intent(topic, payload)

## 客机也发 hello 时，房主回一个 hello；客机收到后回 lan.ready，握手不会成环
func _host_hello(payload: Dictionary) -> void:
	var mode := str(payload.get("mode", ""))
	if mode != LAN_MODE:
		_toast_msg("对方进的是「" + _mode_label(mode) + "」，联机已断开。", false)
		LanNet.leave("玩法不匹配")
		return
	LanNet.send("lan.hello", {"mode": LAN_MODE})

## 对方回到菜单但房间还在：本局作废，等对方回来再开
func _on_peer_parked() -> void:
	_peer_ready = false
	lan_match = false
	my_color = TerrainCore.BLACK
	if phase == "play":
		phase = "setup"
		game = null
		game_terrain = null
		frozen_templates = []
		frozen_instances = []
		last_attempt = {}
		ko_points = []
		_refresh_game_page()
	_toast_msg("对手回到菜单，联机房间保留，等他回来即可继续。")

func _on_client_intent(topic: String, payload: Dictionary) -> void:
	if not lan_match or game == null or phase != "play":
		# 悔棋/重开这类请求在非对局态也要回话，避免对方干等
		if topic == "undo":
			LanNet.send("undo.reject", {"reason": "busy"})
		elif topic == "restart":
			_do_restart()
		return
	match topic:
		"play":
			# 客机执白：只有轮到白方时这一手才成立
			if game.turn != my_color:
				_do_play(int(payload.get("x", -1)), int(payload.get("y", -1)))
		"pass":
			if game.turn != my_color:
				_do_pass()
		"undo":
			_host_client_undo_request()
		"restart":
			_do_restart()

func _client_apply_start(payload: Dictionary) -> void:
	_reset_undo_request()
	var builtins: Array = []
	for t in templates:
		if bool(t.get("builtin", false)):
			builtins.append(t.duplicate(true))
	var parsed := LanPayload.terrain_parse(payload, builtins)
	if not parsed["ok"]:
		_toast_msg("联机开局同步失败：" + str(parsed["error"]), false)
		return
	play_mode = MODE_GOMOKU if str(parsed["ruleset"]) == "gomoku" else MODE_GO
	frozen_templates = (parsed["templates"] as Array).duplicate(true)
	frozen_instances = (parsed["instances"] as Array).duplicate(true)
	game_terrain = TerrainCore.TerrainEngine.new(frozen_templates, frozen_instances, int(parsed["boardSize"]))
	game = TerrainCore.TerrainGame.new(game_terrain, int(parsed["boardSize"]), str(parsed["ruleset"]))
	game.restore(parsed["state"])
	game.undoStack = []
	lan_match = true
	my_color = TerrainCore.WHITE
	phase = "play"
	last_attempt = {}
	ko_points = []
	if _mode_select != null:
		_mode_select.select(play_mode)
	canvas.setup(BoardGeometry.build_board("square", int(parsed["boardSize"])))
	_show_page("game")
	_message.text = "房主的布阵已同步，对局开始：你执白，等黑方落子。"

func _client_apply_state(payload: Dictionary) -> void:
	if game == null:
		return
	var st := TerrainIO.normalize_state(payload.get("state", {}), game.n)
	if not st["ok"]:
		_message.text = "联机同步失败：" + str(st["error"])
		return
	var was_awaiting := _awaiting_undo
	_awaiting_undo = false
	game.restore(st["state"])
	game.undoStack = []
	last_attempt = payload.get("attempt", {}) if typeof(payload.get("attempt", {})) == TYPE_DICTIONARY else {}
	_refresh_game_page()
	_message.text = "房主已同意悔棋。" if was_awaiting else str(payload.get("note", ""))

# ---------------- 导入 / 导出（四层：模板 / 模板集 / 布阵 / 实战含劫） ----------------

## 导入导出共用一个 FileDialog 入口：按类别固定打开各自的子文件夹。
func _make_io_dialog(kind: String, save: bool, title: String, default_name: String, on_pick: Callable) -> FileDialog:
	var d := FileDialog.new()
	d.theme = theme
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	d.use_native_dialog = true
	d.filters = PackedStringArray(["*.json ; 地形 JSON"])
	d.current_dir = TerrainIO.io_dir(kind)
	d.title = title
	d.size = Vector2i(940, 660)
	if save:
		d.current_file = default_name if default_name.to_lower().ends_with(".json") else default_name + ".json"
	d.file_selected.connect(func(path: String):
		d.queue_free()
		var final_path := path
		if save and final_path.get_extension().to_lower() != "json":
			final_path += ".json"
		on_pick.call(final_path)
	)
	d.canceled.connect(func(): d.queue_free())
	return d

func _io_dialog(kind: String, save: bool, title: String, default_name: String, on_pick: Callable) -> void:
	var d := _make_io_dialog(kind, save, title, default_name, on_pick)
	add_child(d)
	d.popup_centered()

## 覆盖确认用页内遮罩，不另开 Window，避免和纸色主题打架。
func _confirm(text: String, on_yes: Callable) -> void:
	var layer := ColorRect.new()
	layer.color = Color(0.09, 0.08, 0.06, 0.45)
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(layer)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center)
	var card := UiKit.mk_card()
	card.custom_minimum_size = Vector2(470, 0)
	center.add_child(card)
	var v := UiKit.mk_vbox(12)
	card.add_child(v)
	v.add_child(UiKit.mk_h2("确认导入"))
	var msg := UiKit.mk_label(text, 13, UiKit.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	v.add_child(msg)
	var row := UiKit.mk_hbox(8)
	v.add_child(row)
	row.add_child(UiKit.spacer())
	row.add_child(UiKit.mk_button("取消", func(): layer.queue_free()))
	var ok_btn := UiKit.mk_button("继续导入", Callable(), "primary")
	ok_btn.pressed.connect(func():
		layer.queue_free()
		on_yes.call()
	)
	row.add_child(ok_btn)

# ---- 单模板 ----

func _export_template(id: String) -> void:
	var t := find_template(id)
	if t.is_empty():
		return
	var payload := TerrainIO.template_payload(t)
	_io_dialog(TerrainIO.KIND_TEMPLATE, true, "导出单个模板", TerrainIO.filename_for_template(t), func(path: String):
		var r := TerrainIO.write_payload(path, payload)
		if r["ok"]:
			_toast_msg("已导出模板「" + str(t.get("name", "")) + "」→ " + path.get_file())
		else:
			_toast_msg("导出失败：" + str(r["error"]), false)
	)

func _import_template_dialog() -> void:
	_io_dialog(TerrainIO.KIND_TEMPLATE, false, "导入单个模板", "", func(path: String): _import_template_file(path))

func _import_template_file(path: String) -> void:
	var file := TerrainIO.read_file(path)
	if not file["ok"]:
		_toast_msg("导入失败：" + str(file["error"]), false)
		return
	if file["kind"] != TerrainIO.KIND_TEMPLATE:
		_toast_msg("这是" + TerrainIO.kind_label(file["kind"]) + "，请用「导入模板集」或盘面导入。", false)
		return
	_apply_template_data(file["data"])

func _apply_template_data(data: Dictionary) -> bool:
	var parsed := TerrainIO.parse_template_payload(data)
	if not parsed["ok"]:
		_toast_msg("导入失败：" + str(parsed["error"]), false)
		return false
	var t: Dictionary = parsed["template"]
	var merged := TerrainIO.merge_templates(templates, [t], false)
	templates = merged["templates"]
	_save_data()
	_render_library()
	_refresh_tpl_select()
	if int(merged["reused"]) > 0:
		_toast_msg("模板「" + str(t.get("name", "")) + "」已在库中，无需重复导入。")
	else:
		_toast_msg("已导入模板「" + str(t.get("name", "")) + "」。")
	return true

# ---- 模板集 ----

func _export_template_set() -> void:
	var count := templates.filter(func(t): return not bool(t.get("builtin", false))).size()
	if count == 0:
		_toast_msg("模板库里还没有自建模板，没有可导出的模板集。", false)
		return
	var payload := TerrainIO.template_set_payload(templates)
	_io_dialog(TerrainIO.KIND_TEMPLATE_SET, true, "导出模板集", TerrainIO.filename_for_template_set(count), func(path: String):
		var r := TerrainIO.write_payload(path, payload)
		if r["ok"]:
			_toast_msg("已导出 " + str(count) + " 个模板 → " + path.get_file())
		else:
			_toast_msg("导出失败：" + str(r["error"]), false)
	)

func _import_template_set_dialog() -> void:
	_io_dialog(TerrainIO.KIND_TEMPLATE_SET, false, "导入模板集", "", func(path: String): _import_template_set_file(path))

func _import_template_set_file(path: String) -> void:
	var file := TerrainIO.read_file(path)
	if not file["ok"]:
		_toast_msg("导入失败：" + str(file["error"]), false)
		return
	if file["kind"] != TerrainIO.KIND_TEMPLATE_SET:
		_toast_msg("这是" + TerrainIO.kind_label(file["kind"]) + "，请用「导入模板」。", false)
		return
	_apply_template_set_data(file["data"])

func _apply_template_set_data(data: Dictionary, quiet: bool = false) -> bool:
	var parsed := TerrainIO.parse_template_set_payload(data)
	if not parsed["ok"]:
		_toast_msg("导入失败：" + str(parsed["error"]), false)
		return false
	var merged := TerrainIO.merge_templates(templates, parsed["templates"], true)
	templates = merged["templates"]
	_save_data()
	_render_library()
	_refresh_tpl_select()
	if phase == "setup":
		_rebuild_setup()
	var msg := "模板集已导入：新增 " + str(merged["added"]) + "，更新 " + str(merged["updated"]) + "，已存在 " + str(merged["reused"]) + "。"
	if not merged["errors"].is_empty() or not parsed["errors"].is_empty():
		msg += " 有 " + str(merged["errors"].size() + parsed["errors"].size()) + " 个模板未通过校验。"
	if not quiet:
		_toast_msg(msg)
	return true

# ---- 布阵盘面 ----

func _export_setup() -> void:
	var payload := TerrainIO.setup_payload(board_size, instances, templates)
	_io_dialog(TerrainIO.KIND_SETUP, true, "导出布阵盘面", TerrainIO.filename_for_setup(board_size), func(path: String):
		var r := TerrainIO.write_payload(path, payload)
		if r["ok"]:
			_toast_msg("已导出布阵（" + str(board_size) + "×" + str(board_size) + " · " + str(instances.size()) + " 个地形）→ " + path.get_file())
		else:
			_toast_msg("导出失败：" + str(r["error"]), false)
	)

func _import_setup_dialog() -> void:
	if lan_match:
		_toast_msg("联机对局中不能导入布阵，先断开联机。", false)
		return
	_io_dialog(TerrainIO.KIND_SETUP, false, "导入布阵盘面", "", func(path: String):
		if phase == "play" and game != null and game.moveNo > 0:
			_confirm("当前对局已走到第 " + str(game.moveNo) + " 手，导入布阵会结束这一局并回到布阵。继续？", func(): _import_setup_file(path))
		else:
			_import_setup_file(path)
	)

func _import_setup_file(path: String) -> void:
	var file := TerrainIO.read_file(path)
	if not file["ok"]:
		_toast_msg("导入失败：" + str(file["error"]), false)
		return
	if file["kind"] != TerrainIO.KIND_SETUP:
		_toast_msg("这是" + TerrainIO.kind_label(file["kind"]) + "，请用「导入实战」或模板导入。", false)
		return
	_apply_setup_data(file["data"])

func _apply_setup_data(data: Dictionary, quiet: bool = false) -> bool:
	var parsed := TerrainIO.parse_setup_payload(data)
	if not parsed["ok"]:
		_toast_msg("导入失败：" + str(parsed["error"]), false)
		return false
	var merged := TerrainIO.merge_templates(templates, parsed["templates"], false)
	var resolved := TerrainIO.resolve_instances(parsed["instances"], merged["templates"], merged["id_map"], parsed["boardSize"])
	if not resolved["ok"]:
		_toast_msg("导入失败：" + str(resolved["errors"][0]), false)
		return false
	_apply_setup(parsed["boardSize"], resolved["instances"], merged["templates"])
	_save_data()
	if not quiet:
		_toast_msg("已导入布阵（" + str(parsed["boardSize"]) + "×" + str(parsed["boardSize"]) + " · " + str(resolved["instances"].size()) + " 个地形）。")
	return true

func _apply_setup(n: int, insts: Array, tpls: Array) -> void:
	templates = tpls
	board_size = clampi(n, 3, 49)
	instances = insts
	phase = "setup"
	game = null
	game_terrain = null
	frozen_templates = []
	frozen_instances = []
	last_attempt = {}
	ko_points = []
	if _size_spin != null:
		_size_spin.set_value_no_signal(board_size)
	if _mode_select != null:
		_mode_select.select(play_mode)
	_show_page("game")
	_message.text = "已导入布阵：可以直接开始对局，或继续盖章调整。"

# ---- 实战盘面（含劫） ----

func _export_game() -> void:
	if game == null:
		_toast_msg("当前没有对局可导出。", false)
		return
	var payload := TerrainIO.game_payload(game, frozen_templates, frozen_instances)
	_io_dialog(TerrainIO.KIND_GAME, true, "导出实战盘面", TerrainIO.filename_for_game(game.n, game.moveNo), func(path: String):
		var r := TerrainIO.write_payload(path, payload)
		if r["ok"]:
			var ko_txt := " · 劫点 " + str(game.find_ko_points().size()) if play_mode == MODE_GO else ""
			_toast_msg("已导出实战（第 " + str(game.moveNo) + " 手" + ko_txt + "）→ " + path.get_file())
		else:
			_toast_msg("导出失败：" + str(r["error"]), false)
	)

func _import_game_dialog() -> void:
	if lan_match:
		_toast_msg("联机对局中不能导入实战盘面，先断开联机。", false)
		return
	_io_dialog(TerrainIO.KIND_GAME, false, "导入实战盘面", "", func(path: String):
		if phase == "play" and game != null and game.moveNo > 0:
			_confirm("当前对局已走到第 " + str(game.moveNo) + " 手，导入会直接覆盖这一局。继续？", func(): _import_game_file(path))
		else:
			_import_game_file(path)
	)

func _import_game_file(path: String) -> void:
	var file := TerrainIO.read_file(path)
	if not file["ok"]:
		_toast_msg("导入失败：" + str(file["error"]), false)
		return
	if file["kind"] != TerrainIO.KIND_GAME:
		_toast_msg("这是" + TerrainIO.kind_label(file["kind"]) + "，请用「导入布阵」或模板导入。", false)
		return
	_apply_game_data(file["data"])

func _apply_game_data(data: Dictionary, quiet: bool = false) -> bool:
	var parsed := TerrainIO.parse_game_payload(data)
	if not parsed["ok"]:
		_toast_msg("导入失败：" + str(parsed["error"]), false)
		return false
	var merged := TerrainIO.merge_templates(templates, parsed["templates"], false)
	var resolved := TerrainIO.resolve_instances(parsed["instances"], merged["templates"], merged["id_map"], parsed["boardSize"])
	if not resolved["ok"]:
		_toast_msg("导入失败：" + str(resolved["errors"][0]), false)
		return false
	_apply_game(parsed, resolved, merged)
	_save_data()
	if not quiet:
		var turn_name := "黑" if game.turn == TerrainCore.BLACK else "白"
		var msg := "已导入实战：第 " + str(game.moveNo) + " 手 · " + turn_name + "方落子"
		if play_mode == MODE_GO:
			msg += " · 劫点 " + ("—" if ko_points.is_empty() else str(ko_points.size()) + " 个")
		_toast_msg(msg)
	return true

func _apply_game(parsed: Dictionary, resolved: Dictionary, merged: Dictionary) -> void:
	templates = merged["templates"]
	board_size = clampi(int(parsed["boardSize"]), 3, 49)
	play_mode = MODE_GOMOKU if str(parsed.get("ruleset", "go")) == "gomoku" else MODE_GO
	instances = resolved["instances"]
	frozen_templates = templates.duplicate(true)
	frozen_instances = instances.duplicate(true)
	game_terrain = TerrainCore.TerrainEngine.new(frozen_templates, frozen_instances, board_size)
	game = TerrainCore.TerrainGame.new(game_terrain, board_size, str(parsed.get("ruleset", "go")))
	game.restore(parsed["state"])
	if str(parsed.get("startedAt", "")) != "":
		game.startedAt = str(parsed["startedAt"])
	game.endedAt = str(parsed.get("endedAt", ""))
	game.undoStack = []
	phase = "play"
	last_attempt = {}
	ko_points = []
	if _size_spin != null:
		_size_spin.set_value_no_signal(board_size)
	if _mode_select != null:
		_mode_select.select(play_mode)
	canvas.setup(BoardGeometry.build_board("square", board_size))
	_show_page("game")
	_message.text = "已载入实战盘面（第 " + str(game.moveNo) + " 手）：可以接着下、悔棋或导出。"

# ---------------- 分享码（模板 / 布阵 / 实战） ----------------

func _open_feedback() -> void:
	var payload := {}
	var label := "布阵"
	if phase == "play" and game != null:
		label = "对局（第 " + str(game.moveNo) + " 手 · " + ("围棋" if play_mode == MODE_GO else "五子棋") + "）"
		payload = TerrainIO.game_payload(game, frozen_templates, frozen_instances)
	elif phase == "setup" and not instances.is_empty():
		payload = TerrainIO.setup_payload(board_size, instances, templates)
	Feedback.open(self, label, payload)

func _share_template(id: String) -> void:
	var t := find_template(id)
	if t.is_empty():
		return
	_share_payload(TerrainIO.template_payload(t), "分享模板")

func _share_setup() -> void:
	_share_payload(TerrainIO.setup_payload(board_size, instances, templates), "分享布阵")

func _share_game() -> void:
	if game == null:
		_toast_msg("当前没有对局可分享。", false)
		return
	_share_payload(TerrainIO.game_payload(game, frozen_templates, frozen_instances), "分享实战")

func _share_payload(payload: Dictionary, title: String) -> void:
	var enc := ShareCode.encode(payload)
	if not bool(enc["ok"]):
		_toast_msg("生成分享码失败：" + str(enc.get("error", "")), false)
		return
	_open_share_dialog(title, str(enc["code"]), _share_summary(str(enc["kind"]), payload), int(enc["chars"]))

func _share_summary(kind: String, payload: Dictionary) -> String:
	match kind:
		TerrainIO.KIND_SETUP:
			return "布阵 · " + str(payload.get("boardSize", 0)) + "×" + str(payload.get("boardSize", 0)) + " · " + str((payload.get("instances", []) as Array).size()) + " 个地形"
		TerrainIO.KIND_GAME:
			var st: Dictionary = payload.get("state", {})
			return "实战 · 第 " + str(st.get("moveNo", 0)) + " 手 · " + str(payload.get("boardSize", 0)) + "×" + str(payload.get("boardSize", 0))
		TerrainIO.KIND_TEMPLATE:
			var t: Dictionary = payload.get("template", {})
			return "模板「" + str(t.get("name", "")) + "」"
		TerrainIO.KIND_TEMPLATE_SET:
			return "模板集 · " + str((payload.get("templates", []) as Array).size()) + " 个模板"
	return "分享码"

func _open_share_dialog(title: String, code: String, summary: String, chars: int) -> void:
	var layer := ColorRect.new()
	layer.color = Color(0.09, 0.08, 0.06, 0.45)
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(layer)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center)
	var card := UiKit.mk_card()
	card.custom_minimum_size = Vector2(660, 0)
	center.add_child(card)
	var v := UiKit.mk_vbox(10)
	card.add_child(v)
	v.add_child(UiKit.mk_h2(title))
	var tip := UiKit.mk_label("把下面这段发给对方，让对方点顶栏「分享码」→ 粘贴导入。码里已经带上了用到的自定义地形。", 13, UiKit.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	v.add_child(tip)

	var code_edit := TextEdit.new()
	code_edit.text = code
	code_edit.editable = false
	code_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	code_edit.custom_minimum_size = Vector2(0, 110)
	code_edit.add_theme_font_size_override("font_size", 12)
	v.add_child(code_edit)

	var foot := UiKit.mk_hbox(8)
	v.add_child(foot)
	foot.add_child(UiKit.mk_muted(summary + " · " + str(chars) + " 字符", 12))
	if chars > ShareCode.COMFORT_LENGTH:
		var warn := UiKit.mk_label("偏长，聊天软件可能截断", 12, UiKit.CLAY)
		foot.add_child(warn)
	foot.add_child(UiKit.spacer())
	var copy_btn := UiKit.mk_button("复制分享码", Callable(), "primary")
	copy_btn.pressed.connect(func():
		DisplayServer.clipboard_set(code)
		_toast_msg("分享码已复制，直接发给对方即可。")
	)
	foot.add_child(copy_btn)
	foot.add_child(UiKit.mk_button("关闭", func(): layer.queue_free()))

	# 同一个弹窗里也能直接粘贴对方的码，省得来回找入口
	v.add_child(HSeparator.new())
	v.add_child(UiKit.mk_label("也可以直接粘贴别人的码", 13, UiKit.GREEN))
	var paste := TextEdit.new()
	paste.placeholder_text = "把 DQ1… 开头的分享码或带 #code= 的链接粘贴到这里"
	paste.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	paste.custom_minimum_size = Vector2(0, 64)
	paste.add_theme_font_size_override("font_size", 12)
	v.add_child(paste)
	var row := UiKit.mk_hbox(8)
	v.add_child(row)
	row.add_child(UiKit.spacer())
	var do_import := UiKit.mk_button("导入这段码", Callable())
	do_import.pressed.connect(func():
		if _import_share_text(paste.text):
			layer.queue_free()
	)
	row.add_child(do_import)
	row.add_child(UiKit.mk_button("取消", func(): layer.queue_free()))

func _open_import_share_dialog() -> void:
	var layer := ColorRect.new()
	layer.color = Color(0.09, 0.08, 0.06, 0.45)
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(layer)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center)
	var card := UiKit.mk_card()
	card.custom_minimum_size = Vector2(620, 0)
	center.add_child(card)
	var v := UiKit.mk_vbox(10)
	card.add_child(v)
	v.add_child(UiKit.mk_h2("粘贴分享码"))
	var tip := UiKit.mk_label("支持单个模板 / 模板集 / 布阵 / 实战。带 #code= 的链接也能直接粘。", 13, UiKit.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	v.add_child(tip)
	var edit := TextEdit.new()
	edit.placeholder_text = "DQ1S… / DQ1G… / DQ1T… / DQ1L…"
	edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit.custom_minimum_size = Vector2(0, 110)
	edit.add_theme_font_size_override("font_size", 12)
	v.add_child(edit)
	var row := UiKit.mk_hbox(8)
	v.add_child(row)
	row.add_child(UiKit.spacer())
	var go := UiKit.mk_button("导入", Callable(), "primary")
	go.pressed.connect(func():
		if _import_share_text(edit.text):
			layer.queue_free()
	)
	row.add_child(go)
	row.add_child(UiKit.mk_button("取消", func(): layer.queue_free()))

## 统一入口：按码里的类型分派到已有的四类导入逻辑。
func _import_share_text(text: String) -> bool:
	var dec := ShareCode.decode(text)
	if not bool(dec["ok"]):
		_toast_msg("导入失败：" + str(dec.get("error", "")), false)
		return false
	var kind := str(dec["kind"])
	var data: Dictionary = dec["data"]
	match kind:
		TerrainIO.KIND_TEMPLATE:
			return _apply_template_data(data)
		TerrainIO.KIND_TEMPLATE_SET:
			return _apply_template_set_data(data)
		TerrainIO.KIND_SETUP:
			if lan_match:
				_toast_msg("联机对局中不能导入布阵，先断开联机。", false)
				return false
			if phase == "play" and game != null and game.moveNo > 0:
				_confirm("当前对局已走到第 " + str(game.moveNo) + " 手，导入布阵会结束这一局并回到布阵。继续？", func(): _apply_setup_data(data))
			else:
				return _apply_setup_data(data)
			return true
		TerrainIO.KIND_GAME:
			if lan_match:
				_toast_msg("联机对局中不能导入实战盘面，先断开联机。", false)
				return false
			if phase == "play" and game != null and game.moveNo > 0:
				_confirm("当前对局已走到第 " + str(game.moveNo) + " 手，导入会直接覆盖这一局。继续？", func(): _apply_game_data(data))
			else:
				return _apply_game_data(data)
			return true
	_toast_msg("不认识的分享码类型。", false)
	return false

# ---------------- 规则页 ----------------
func _build_rules_page() -> void:
	var page := UiKit.mk_vbox(12)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page_panels["rules"] = page
	_content.add_child(page)
	var head := UiKit.mk_hbox(10)
	page.add_child(head)
	head.add_child(UiKit.mk_h2("规则与验收"))
	head.add_child(UiKit.spacer())
	head.add_child(UiKit.mk_button("运行自检", _run_selftest, "primary"))
	_rules_body = UiKit.mk_vbox(12)
	_rules_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := UiKit.mk_scroll(_rules_body)
	page.add_child(scroll)
	_render_rules_intro()

func _render_rules_intro() -> void:
	for c in _rules_body.get_children():
		c.queue_free()
	var cards := [
		["这一轮做什么", "在正方形可调盘（3–49）上编辑地形模板：中心属性 + 一种控制玩法；模板入库后可在布阵界面反复盖章；开局后地形冻结，参与落子判定。围棋再判提子、自杀与劫；五子棋只判空点与地形。"],
		["五种玩法模式（互斥）", "无控制：只配中心属性。点集 → 中心：邻域点写状态条件，默认 OR，也可切 AND，结果决定中心可落/禁落。中心 → 点集：先配中心状态，再给每个受控点单独设结果（无子＝禁落；己方子 / 异方子只许对应一方；任意子＝不限），中心状态不匹配时己方 / 异方互换；中心自身不被锁。射线 → 中心：8 向扫段计数判据，组内默认 OR、也可切 AND，结果决定中心效果。中心 → 射线：复用射线的方向/截断/计数卡，条件只算截断点之前的段，找到截断点后按中心状态把这一段禁落，截断点丢失则失效，位置变化按新位置重算；射线侧不再单独配结果，中心自身不被锁。"],
		["落子判定链", "盘内 → 空点 → 地形 → 提子 → 自杀校验 → 回提（五子棋到「地形」为止）；任一环节不通过，棋盘回到落子前。叠加时永禁着 > 准入，任一禁落都生效。"],
		["气 / 不供气 / 山", "围棋下同色四邻接连通为棋团，气为空着且地形非不供气的邻点并集；五子棋不算气。不供气对双方一视同仁，只影响空点充气、不影响落子。只有内置「山」= 中心永禁着 + 不供气，且不可编辑或删除。"],
	]
	for c in cards:
		var p := UiKit.mk_card()
		var v := UiKit.mk_vbox(6)
		p.add_child(v)
		v.add_child(UiKit.mk_label(c[0], 15, UiKit.GREEN))
		v.add_child(UiKit.mk_label(c[1], 13, UiKit.INK, HORIZONTAL_ALIGNMENT_LEFT, true))
		_rules_body.add_child(p)

func _run_selftest() -> void:
	var res := SelfTests.run_terrain_tests()
	# 结果整块替换，重复点击不堆积
	if _selftest_box == null or not is_instance_valid(_selftest_box):
		_selftest_box = UiKit.mk_vbox(4)
		_rules_body.add_child(_selftest_box)
	for c in _selftest_box.get_children():
		_selftest_box.remove_child(c)
		c.queue_free()
	var line := UiKit.mk_label("地形自检：通过 " + str(res["passed"]) + " / " + str(res["results"].size()) + "，失败 " + str(res["failed"]), 14, UiKit.GREEN if res["failed"] == 0 else UiKit.RED)
	_selftest_box.add_child(line)
	for r in res["results"]:
		var t := UiKit.mk_label(("✔ " if r["pass"] else "✘ ") + r["name"] + (" — " + r["message"] if not r["pass"] else ""), 12, UiKit.INK if r["pass"] else UiKit.RED)
		_selftest_box.add_child(t)
	var sc := _rules_body.get_parent()
	if sc is ScrollContainer:
		(sc as ScrollContainer).ensure_control_visible(_selftest_box)

# ---------------- 模板库操作（占位，编辑器回填） ----------------
func _blank_draft() -> Dictionary:
	var now := Time.get_unix_time_from_system()
	return {
		"id": "tpl_user_" + str(now), "name": "新模板", "note": "",
		"controlMode": "none", "center": {"x": 9, "y": 9},
		"attrs": {"permanentForbidden": false, "suppliesQi": true, "vision": 0, "spread": 1, "neighborSurcharge": 0},
		"points": [], "rays": [], "pointCombine": "OR", "rayGroupCombine": "OR",
		"conditionMode": "allow",
		"reverse": {"enabled": false, "centerState": "none"},
		"color": TerrainCore.MARKER_PALETTE[0], "marker": "dot",
		"builtin": false, "createdAt": now, "updatedAt": now,
	}

func _new_template() -> void:
	_open_editor_panel(_blank_draft())

func _restore_seed() -> void:
	var seeds := SeedTemplates.seed_templates()
	var seed_by_name := {}
	for s in seeds:
		seed_by_name[str(s["name"])] = s
	var merged: Array = []
	var used_names := {}
	for t in templates:
		var nm := str(t.get("name", ""))
		if seed_by_name.has(nm) and not used_names.has(nm):
			var copy: Dictionary = seed_by_name[nm].duplicate(true)
			# 保留原 id，避免已经盖在盘上的同名地形实例失效
			copy["id"] = t["id"]
			merged.append(copy)
			used_names[nm] = true
		elif seed_by_name.has(nm):
			continue
		else:
			merged.append(t)
	for s in seeds:
		if not used_names.has(str(s["name"])):
			merged.append(s)
	templates = merged
	if find_template(selected_template_id).is_empty() and not templates.is_empty():
		selected_template_id = templates[0]["id"]
	_render_library()
	_refresh_tpl_select()
	_save_data()
	_toast_msg("内置示例已恢复；自建模板保留。")

func _delete_template(id: String) -> void:
	var t := find_template(id)
	if t.is_empty():
		return
	if bool(t.get("builtin", false)):
		_toast_msg("内置模板「" + str(t.get("name", "山")) + "」不可删除。")
		return
	for i in range(templates.size() - 1, -1, -1):
		if templates[i]["id"] == id:
			templates.remove_at(i)
	instances = instances.filter(func(inst): return inst["templateId"] != id)
	if selected_template_id == id and not templates.is_empty():
		selected_template_id = templates[0]["id"]
	_render_library()
	_refresh_tpl_select()
	_save_data()

func _open_editor(id: String) -> void:
	var t := find_template(id)
	if t.is_empty():
		return
	if bool(t.get("builtin", false)):
		_toast_msg("内置模板「" + str(t.get("name", "山")) + "」不可编辑。")
		return
	_open_editor_panel(t.duplicate(true))

func _open_editor_panel(draft: Dictionary) -> void:
	_editor.setup(draft, templates.map(func(t): return t["id"]))
	_show_page("editor")

func _on_editor_closed() -> void:
	_show_page("library")

func _on_editor_saved(draft: Dictionary) -> void:
	var idx := -1
	for i in range(templates.size()):
		if templates[i]["id"] == draft["id"]:
			idx = i
			break
	if idx >= 0 and bool(templates[idx].get("builtin", false)):
		_toast_msg("内置模板不可修改。")
		_show_page("library")
		return
	draft["builtin"] = false
	draft["updatedAt"] = Time.get_unix_time_from_system()
	var stored := TerrainCore.normalize_template(draft)
	if idx >= 0:
		templates[idx] = stored
	else:
		templates.append(stored)
	selected_template_id = stored["id"]
	_render_library()
	_refresh_tpl_select()
	_show_page("library")
	_save_data()
	_toast_msg("模板「" + stored["name"] + "」已保存。")

# ---------------- 棋盘交互（占位，闭环回填） ----------------
func _xy_of(id: int) -> Array:
	var n: int = board_size
	if phase == "play" and game != null:
		n = game.n
	return [id % n, id / n]

func _on_canvas_click(id: int) -> void:
	var xy := _xy_of(id)
	var x: int = xy[0]
	var y: int = xy[1]
	if phase == "setup":
		var t := find_template(selected_template_id)
		if t.is_empty():
			_message.text = "先在模板库选一个模板。"
			return
		var occupied := instances.any(func(inst): return int(inst["cx"]) == x and int(inst["cy"]) == y)
		if occupied:
			_message.text = "这个点已经有一个地形中心了；一个点只能是一个地形的中心（可以落在别的地形邻域上）。"
			return
		instances.append({"uid": "inst_" + str(Time.get_unix_time_from_system()) + "_" + str(instances.size()), "templateId": t["id"], "cx": x, "cy": y})
		_rebuild_setup()
		_save_data()
		_message.text = "已把「" + t["name"] + "」盖在 " + TerrainCore.coord_label(x, y) + "。"
		return
	if phase == "wait":
		_message.text = "等待房主开局…"
		return
	if game == null or game.ended:
		_message.text = "对局已经结束，点“再来一局”或“返回布阵”。"
		return
	if lan_match and game.turn != my_color:
		_message.text = "还没轮到你落子（你执" + ("黑" if my_color == TerrainCore.BLACK else "白") + "）。"
		return
	if lan_match and LanNet.is_client():
		LanNet.send("play", {"x": x, "y": y})
		return
	_do_play(x, y)

func _do_play(x: int, y: int) -> void:
	var r := game.play(x, y)
	last_attempt = r
	if r["ok"]:
		var color_name := "白" if r["move"]["color"] == TerrainCore.WHITE else "黑"
		_message.text = color_name + " " + str(r["move"].get("label", "—")) + " 落子" + ("，提 " + str(r["captured"]) + " 子" if r["captured"] > 0 else "") + "。"
	else:
		_message.text = _describe_failure(r)
	_refresh_game_page()
	_broadcast_state(r)

func _on_canvas_right(id: int) -> void:
	if phase != "setup":
		return
	var xy := _xy_of(id)
	var x: int = xy[0]
	var y: int = xy[1]
	var idx := -1
	for i in range(instances.size() - 1, -1, -1):
		if int(instances[i]["cx"]) == x and int(instances[i]["cy"]) == y:
			idx = i
			break
	if idx < 0:
		_message.text = "这个点没有可以移除的地形。"
		return
	var inst: Dictionary = instances[idx]
	var t := find_template(inst["templateId"])
	instances.remove_at(idx)
	_rebuild_setup()
	_save_data()
	_message.text = "已移除 " + TerrainCore.coord_label(x, y) + " 上的「" + t.get("name", "地形") + "」。"

func _on_hover(id: int) -> void:
	if id < 0:
		canvas.ghost = {}
		canvas.inspect_group = {}
		hover = null
		if _play_hover != null:
			_play_hover.text = "悬停点位查看详情"
		return
	hover = {"x": id % board_size, "y": id / board_size}
	if phase == "play" and game != null:
		hover = {"x": id % game.n, "y": id / game.n}
	if phase == "setup":
		var t := find_template(selected_template_id)
		if not t.is_empty():
			# 所见即所得：悬浮显示选中模板的颜色、中心标记、邻点与射线
			var points: Array = []
			for p in t.get("points", []):
				var nx := int(hover["x"]) + int(p.get("dx", 0))
				var ny := int(hover["y"]) + int(p.get("dy", 0))
				if TerrainCore.in_board(nx, ny, board_size):
					points.append({"dx": int(p.get("dx", 0)), "dy": int(p.get("dy", 0))})
			var ray_dirs: Array = []
			for r in t.get("rays", []):
				ray_dirs.append(str(r.get("dir", "")))
			canvas.ghost = {
				"template": true,
				"color": str(t.get("color", "#ffffff")),
				"color2": str(t.get("color2", t.get("color", "#ffffff"))),
				"marker": str(t.get("marker", "dot")),
				"points": points,
				"rays": ray_dirs,
				"ok": true,
			}
		else:
			canvas.ghost = {}
		canvas.queue_redraw()
		return
	if game == null:
		return
	var xy := _xy_of(id)
	var x: int = xy[0]
	var y: int = xy[1]
	var i := TerrainCore.idx(x, y, game.n)
	var lbl := TerrainCore.coord_label(x, y)
	if game.board[i] != TerrainCore.EMPTY:
		var col_name := "黑" if game.board[i] == TerrainCore.BLACK else "白"
		canvas.ghost = {}
		if play_mode == MODE_GOMOKU:
			# 五子棋不看棋团与气，只报颜色
			canvas.inspect_group = {}
			_play_hover.text = lbl + " · " + col_name + "子（已落子）"
			canvas.queue_redraw()
			return
		var g := game.get_group(x, y)
		canvas.inspect_group = canvas.group_view(g)
		_play_hover.text = lbl + " · " + col_name + "棋团 " + str(g["stones"].size()) + " 子 · 气 " + str(g["liberties"].size())
		canvas.queue_redraw()
		return
	var probe := game.probe(x, y)
	canvas.inspect_group = {}
	if probe["ok"]:
		canvas.ghost = {"color": game.turn, "ok": true}
		_play_hover.text = lbl + " · 空点 · 可落子"
	else:
		canvas.ghost = {"color": game.turn, "ok": false}
		_play_hover.text = lbl + " · " + UiKit.reason_text(probe.get("stage", ""))
	canvas.queue_redraw()

func _describe_failure(r: Dictionary) -> String:
	match r.get("stage", ""):
		"terrain":
			var adm: Dictionary = r.get("admission", {})
			if adm.is_empty():
				return "地形准入未通过。整手作废。"
			if adm.get("hard", false):
				return "地形永禁着。整手作废，棋盘没有变化。"
			return "地形准入未通过：" + _admission_reasons(adm) + "。整手作废。"
		"suicide": return "禁自杀：落子后己方无气。整手作废。"
		"ko": return "禁回提：盘面与劫基准相同。整手作废。"
		"occupied": return "这个点已经有棋子了。"
		"out": return "落子点在棋盘外。"
		"ended": return "对局已经结束。"
	return r.get("msg", "落子没有通过。")

func _admission_reasons(adm: Dictionary) -> String:
	var parts: Array = []
	for reason in adm.get("reasons", []):
		parts.append("「" + reason.get("templateName", "") + "」" + reason.get("message", ""))
	return UiKit.join(parts.slice(0, 2), "；")

func _chain_steps() -> Array:
	if play_mode == MODE_GOMOKU:
		# 五子棋只判盘内 / 空点 / 地形；提子、自杀、回提都不参与
		return ["盘内", "空点", "地形"]
	return ["盘内", "空点", "地形", "提子", "自杀", "回提"]

func _render_chain() -> void:
	var steps := _chain_steps()
	if last_attempt.is_empty():
		_chain.text = "判定链：" + UiKit.join(steps, " → ")
		return
	if last_attempt.get("ok", false):
		_chain.text = "判定链：" + UiKit.join(steps, " → ") + "  ✓ 全部通过"
		return
	var stage: String = last_attempt.get("stage", "terrain")
	var map := {"out": 0, "occupied": 1, "terrain": 2}
	if play_mode == MODE_GO:
		map["suicide"] = 4
		map["ko"] = 5
	var fail_idx: int = map.get(stage, 2)
	var parts: Array = []
	for i in range(steps.size()):
		var mark := "·"
		if i < fail_idx:
			mark = "✓"
		elif i == fail_idx:
			mark = "✗"
		parts.append(steps[i] + mark)
	_chain.text = "判定链：" + UiKit.join(parts, " → ")
