## 地形模板编辑器：左侧可交互棋盘（设中心 / 加点 / 摆子试算） + 右侧配置表单
class_name TemplateEditor
extends PanelContainer

signal saved(template: Dictionary)
signal closed

const DIR_LABELS := {"right": "右", "downRight": "右下", "down": "下", "downLeft": "左下", "left": "左", "upLeft": "左上", "up": "上", "upRight": "右上"}
const CUT_LABELS := {"none": "无截取", "empty": "无子点", "own": "己方子", "enemy": "异方子", "anyStone": "任意子"}
const COND_LABELS := {"empty": "无子", "own": "己方子", "enemy": "异方子"}
const POINT_COMBINE_LABELS := {"OR": "任一满足（OR）", "AND": "全部满足（AND）"}
const RAY_COMBINE_LABELS := {"OR": "射线之间：任一满足（OR）", "AND": "射线之间：全部满足（AND）"}
const CONDITION_MODE_LABELS := {"allow": "匹配即可落子（允许）", "forbid": "匹配则禁落（禁止）"}
const REVERSE_STATE_LABELS := {"none": "无子", "own": "己方", "enemy": "敌方", "any": "任意子"}

const BOARD_N := 19
const DEFAULT_CX := 9
const DEFAULT_CY := 9

## 标记形状的图形单元格：按钮里放这个控件，直接用画法显示形状
class MarkerGlyph:
	extends Control
	var shape := "dot"
	var color := Color("#7b7163")

	func _init(p_shape: String = "dot", p_color: Color = Color("#7b7163")) -> void:
		shape = p_shape
		color = p_color
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _draw() -> void:
		var r: float = maxf(3.0, minf(size.x, size.y) * 0.32)
		MarkerShapes.paint(self, size * 0.5, r, color, shape, 1.0)

var _draft: Dictionary = {}
var _existing: Array = []
var _center := Vector2i(DEFAULT_CX, DEFAULT_CY)
var _board_size := BOARD_N
var _editor_mode := "center"
var _seg_buttons: Dictionary = {}
var _seg_group: ButtonGroup

var _name_edit: LineEdit
var _note_edit: LineEdit
var _mode_opt: OptionButton
var _preview_size_opt: OptionButton
var _color_row: HBoxContainer
var _shape_btn: Button
var _shape_glyph: MarkerGlyph
var _shape_popup: PopupPanel
var _shape_cells: Dictionary = {}
var _cb_supply: CheckBox

var _point_group: PanelContainer
var _point_rows: VBoxContainer
var _point_combine: OptionButton
var _ray_group: PanelContainer
var _ray_rows: VBoxContainer
var _ray_combine: OptionButton
var _ray_title: Label
var _ray_hint: Label
var _ray_combine_row: HBoxContainer
var _cond_group: PanelContainer
var _cond_mode: OptionButton
var _controlled_group: PanelContainer
var _controlled_rows: VBoxContainer
var _reverse_group: PanelContainer
var _rev_title: Label
var _rev_hint: Label
var _rev_state: OptionButton

var _board: BoardCanvas
var _right_panel: VBoxContainer
var _hint: Label
var _info: Label
var _status: Label
var _try_label: Label

func setup(draft: Dictionary, existing_ids: Array) -> void:
	_draft = draft.duplicate(true)
	_existing = existing_ids
	var c: Dictionary = _draft.get("center", {})
	var cx := int(c.get("x", DEFAULT_CX))
	var cy := int(c.get("y", DEFAULT_CY))
	# 默认 19 路；中心或任意邻点超出 19 路时自动用 49 路预览盘
	var need_49 := cx > 18 or cy > 18 or cx < 0 or cy < 0
	for p in _draft.get("points", []):
		var px := cx + int(p.get("dx", 0))
		var py := cy + int(p.get("dy", 0))
		if px < 0 or py < 0 or px > 18 or py > 18:
			need_49 = true
			break
	_board_size = 49 if need_49 else BOARD_N
	_center = Vector2i(clampi(cx, 0, _board_size - 1), clampi(cy, 0, _board_size - 1))
	_draft["center"] = {"x": _center.x, "y": _center.y}
	if not TerrainCore.MARKER_SHAPES.has(str(_draft.get("marker", "dot"))):
		_draft["marker"] = "dot"
	_editor_mode = "center"
	_build_ui()
	_fill_form()
	_apply_mode_visibility()
	_refresh_seg()
	_sync_preview()
	_update_status()

# ---------------- 界面 ----------------
func _build_ui() -> void:
	# 编辑器实例会被反复 setup，先清掉上一轮界面，避免叠加
	for c in get_children():
		c.queue_free()
	_seg_buttons.clear()
	_shape_cells.clear()
	var outer := UiKit.mk_hbox(12)
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(outer)

	# 左：可交互棋盘
	var left := UiKit.mk_vbox(8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(left)

	var board_panel := PanelContainer.new()
	board_panel.theme_type_variation = "BoardPanel"
	board_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(board_panel)
	_board = BoardCanvas.new()
	_board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_panel.add_child(_board)
	_board.setup(BoardGeometry.build_board("square", _board_size))
	_board.clicked.connect(_on_board_clicked)
	_board.right_clicked.connect(_on_board_right)
	_board.hover_changed.connect(_on_board_hover)

	_seg_group = ButtonGroup.new()
	var seg := UiKit.mk_hbox(8)
	left.add_child(seg)
	# 预览盘尺寸：默认 19，49 用于画大尺度邻域点集
	seg.add_child(UiKit.mk_muted("预览盘", 12))
	_preview_size_opt = OptionButton.new()
	_preview_size_opt.custom_minimum_size = Vector2(92, 0)
	_add_opt(_preview_size_opt, "19 路", str(BOARD_N))
	_add_opt(_preview_size_opt, "49 路", "49")
	_select_opt(_preview_size_opt, str(_board_size))
	_preview_size_opt.item_selected.connect(func(_i):
		_set_board_size(int(_preview_size_opt.get_item_metadata(_preview_size_opt.selected)))
	)
	seg.add_child(_preview_size_opt)
	var seg_defs := [["center", "设中心"], ["point", "加点"], ["stone", "摆子试算"]]
	for d in seg_defs:
		var key: String = d[0]
		var b := UiKit.mk_button(d[1], func(): _set_editor_mode(key), "tab")
		b.toggle_mode = true
		b.button_group = _seg_group
		_seg_buttons[key] = b
		seg.add_child(b)

	_hint = UiKit.mk_muted("", 12)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_hint)
	_info = UiKit.mk_label("", 12, UiKit.MUTED)
	left.add_child(_info)

	# 右：配置表单
	# 固定右栏宽度，避免切换玩法模式时被不同长度的提示语撑宽 / 收窄。
	var right := UiKit.mk_vbox(8)
	_right_panel = right
	right.custom_minimum_size = Vector2(440, 0)
	right.size_flags_horizontal = Control.SIZE_SHRINK_END
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(right)

	var scroll := UiKit.mk_scroll(UiKit.mk_vbox(10))
	right.add_child(scroll)
	var form: VBoxContainer = scroll.get_child(0) as VBoxContainer

	# 基础信息
	var base := UiKit.mk_group("基础信息", form)
	var name_row := UiKit.mk_hbox(8)
	name_row.add_child(UiKit.mk_muted("名称", 13))
	_name_edit = LineEdit.new()
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_changed.connect(func(_t): _update_status())
	name_row.add_child(_name_edit)
	base.add_child(name_row)
	base.add_child(UiKit.mk_muted("说明", 13))
	_note_edit = LineEdit.new()
	_note_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	base.add_child(_note_edit)
	var mode_row := UiKit.mk_hbox(8)
	mode_row.add_child(UiKit.mk_muted("玩法模式", 13))
	_mode_opt = OptionButton.new()
	_mode_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for m in TerrainCore.CONTROL_MODES:
		_add_opt(_mode_opt, TerrainCore.CONTROL_MODE_LABELS[m], m)
	_mode_opt.item_selected.connect(func(_i): _on_mode_changed())
	mode_row.add_child(_mode_opt)
	base.add_child(mode_row)

	var color_label_row := UiKit.mk_hbox(8)
	color_label_row.add_child(UiKit.mk_muted("标记颜色", 13))
	_color_row = UiKit.mk_hbox(6)
	var picker := ColorPickerButton.new()
	picker.custom_minimum_size = Vector2(150, 30)
	picker.edit_alpha = false
	picker.color = BoardCanvas.color_of(str(_draft.get("color", TerrainCore.MARKER_PALETTE[0])))
	picker.color_changed.connect(func(c: Color):
		_draft["color"] = "#" + c.to_html(false)
		_refresh_shape_button()
		_sync_preview()
	)
	_color_row.add_child(picker)
	var hint_color := UiKit.mk_muted("点色块开色环", 11)
	_color_row.add_child(hint_color)
	color_label_row.add_child(_color_row)
	base.add_child(color_label_row)
	# 常用色快选（色环之外的快捷入口）
	var quick_row := UiKit.mk_hbox(6)
	for hex in TerrainCore.MARKER_PALETTE:
		var b := Button.new()
		b.custom_minimum_size = Vector2(24, 24)
		b.tooltip_text = hex
		var sb := StyleBoxFlat.new()
		sb.bg_color = BoardCanvas.color_of(hex)
		sb.set_corner_radius_all(6)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.pressed.connect(func():
			_draft["color"] = hex
			picker.color = BoardCanvas.color_of(hex)
			_refresh_shape_button()
			_sync_preview()
		)
		quick_row.add_child(b)
	base.add_child(quick_row)

	_build_shape_picker(base)

	# 中心属性
	var attr := UiKit.mk_group("中心属性", form)
	_cb_supply = CheckBox.new()
	_cb_supply.text = "中心点供气（关闭后该点空着时不计作气）"
	_cb_supply.toggled.connect(func(_p): _update_status())
	attr.add_child(_cb_supply)
	attr.add_child(UiKit.mk_muted("永禁着只由内置「山」提供；玩家模板统一按条件准入。", 11))

	# 配置中心状态（中心 → 点集 / 射线）：条件卡放最上面，下面紧跟对应的受控卡片
	_reverse_group = PanelContainer.new()
	_reverse_group.theme_type_variation = "GroupPanel"
	form.add_child(_reverse_group)
	var dv := UiKit.mk_vbox(8)
	_reverse_group.add_child(dv)
	_rev_title = UiKit.mk_label("配置中心状态（中心 → 点集 / 射线）", 14, UiKit.GREEN)
	dv.add_child(_rev_title)
	_rev_hint = UiKit.mk_muted("", 12)
	_rev_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rev_hint.custom_minimum_size.x = 0
	dv.add_child(_rev_hint)
	var rev_state_row := UiKit.mk_hbox(8)
	rev_state_row.add_child(UiKit.mk_muted("中心状态", 12))
	_rev_state = OptionButton.new()
	for k in REVERSE_STATE_LABELS:
		_add_opt(_rev_state, REVERSE_STATE_LABELS[k], k)
	_rev_state.item_selected.connect(func(_i): _sync_preview(); _update_status())
	rev_state_row.add_child(_rev_state)
	dv.add_child(rev_state_row)

	# 点集 → 中心
	_point_group = PanelContainer.new()
	_point_group.theme_type_variation = "GroupPanel"
	form.add_child(_point_group)
	var pv := UiKit.mk_vbox(8)
	_point_group.add_child(pv)
	pv.add_child(UiKit.mk_label("点集 → 中心：邻点需要满足的条件", 14, UiKit.GREEN))
	var point_hint := UiKit.mk_muted("在左侧棋盘切到「加点」后点选位置；点错右键删除，或点行尾 ✕。", 12)
	point_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	point_hint.custom_minimum_size.x = 0
	pv.add_child(point_hint)
	_point_rows = UiKit.mk_vbox(6)
	pv.add_child(_point_rows)
	var point_comb_row := UiKit.mk_hbox(8)
	point_comb_row.add_child(UiKit.mk_muted("点集之间", 12))
	_point_combine = OptionButton.new()
	for k in POINT_COMBINE_LABELS:
		_add_opt(_point_combine, POINT_COMBINE_LABELS[k], k)
	_point_combine.item_selected.connect(func(_i): _sync_preview(); _update_status())
	point_comb_row.add_child(_point_combine)
	pv.add_child(point_comb_row)

	# 中心控制点集：每个受控点单独设结果
	_controlled_group = PanelContainer.new()
	_controlled_group.theme_type_variation = "GroupPanel"
	form.add_child(_controlled_group)
	var cv := UiKit.mk_vbox(8)
	_controlled_group.add_child(cv)
	cv.add_child(UiKit.mk_label("中心控制点集：邻点点集与结果", 14, UiKit.GREEN))
	cv.add_child(UiKit.mk_muted("每点单独设结果：无子＝禁落；己方子 / 异方子只许一方；任意子＝不限（不匹配时己方 / 异方互换）。", 12))
	_controlled_rows = UiKit.mk_vbox(6)
	cv.add_child(_controlled_rows)

	# 射线（射线 → 中心 / 中心 → 射线）
	_ray_group = PanelContainer.new()
	_ray_group.theme_type_variation = "GroupPanel"
	form.add_child(_ray_group)
	var rv := UiKit.mk_vbox(8)
	_ray_group.add_child(rv)
	_ray_title = UiKit.mk_label("射线 → 中心：方向扫描条件", 14, UiKit.GREEN)
	rv.add_child(_ray_title)
	_ray_hint = UiKit.mk_muted("每条射线单独成卡，避免多条件时看混行。", 12)
	_ray_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ray_hint.custom_minimum_size.x = 0
	rv.add_child(_ray_hint)
	_ray_rows = UiKit.mk_vbox(8)
	rv.add_child(_ray_rows)
	rv.add_child(UiKit.mk_button("＋ 加射线", func(): _add_ray_row({}), "mini"))
	var ray_comb_row := UiKit.mk_hbox(8)
	_ray_combine_row = ray_comb_row
	ray_comb_row.add_child(UiKit.mk_muted("射线之间", 12))
	_ray_combine = OptionButton.new()
	for k in RAY_COMBINE_LABELS:
		_add_opt(_ray_combine, RAY_COMBINE_LABELS[k], k)
	_ray_combine.item_selected.connect(func(_i): _sync_preview(); _update_status())
	ray_comb_row.add_child(_ray_combine)
	rv.add_child(ray_comb_row)

	# 匹配方式（点集 / 射线 → 中心）
	_cond_group = PanelContainer.new()
	_cond_group.theme_type_variation = "GroupPanel"
	form.add_child(_cond_group)
	var mv := UiKit.mk_vbox(8)
	_cond_group.add_child(mv)
	mv.add_child(UiKit.mk_label("匹配方式（点集 / 射线 → 中心）", 14, UiKit.GREEN))
	mv.add_child(UiKit.mk_muted("条件匹配时中心是否可落；不匹配时自动取反。", 12))
	_cond_mode = OptionButton.new()
	_cond_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in CONDITION_MODE_LABELS:
		_add_opt(_cond_mode, CONDITION_MODE_LABELS[k], k)
	_cond_mode.item_selected.connect(func(_i): _sync_preview(); _update_status())
	mv.add_child(_cond_mode)

	# 模板识别
	var acc := UiKit.mk_group("模板识别", form)
	acc.add_child(UiKit.mk_muted("颜色与形状只影响显示：布阵和对局时按此绘制中心标记。", 12))

	# 底部固定：校验 + 试算 + 保存/取消
	_status = UiKit.mk_label("", 12, UiKit.RED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_status)
	_try_label = UiKit.mk_label("", 12, UiKit.BLUE)
	_try_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_try_label)
	var btn_row := UiKit.mk_hbox(8)
	right.add_child(btn_row)
	btn_row.add_child(UiKit.mk_button("保存模板", _on_save, "primary"))
	btn_row.add_child(UiKit.mk_button("取消", func(): closed.emit()))
	_apply_form_wrap(form)

# ---------------- 标记形状选择器 ----------------
func _build_shape_picker(parent: VBoxContainer) -> void:
	var shape_row := UiKit.mk_hbox(8)
	shape_row.add_child(UiKit.mk_muted("标记形状", 13))
	_shape_btn = Button.new()
	_shape_btn.custom_minimum_size = Vector2(84, 36)
	_shape_btn.tooltip_text = "点击选择标记形状"
	_shape_btn.pressed.connect(_open_shape_popup)
	shape_row.add_child(_shape_btn)
	_shape_glyph = MarkerGlyph.new()
	_shape_btn.add_child(_shape_glyph)
	_shape_glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shape_row.add_child(UiKit.mk_muted("点开图形表选择", 11))
	parent.add_child(shape_row)
	_build_shape_popup()

func _build_shape_popup() -> void:
	_shape_popup = PopupPanel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiKit.CARD
	sb.border_color = UiKit.LINE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	_shape_popup.add_theme_stylebox_override("panel", sb)
	add_child(_shape_popup)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 12)
	_shape_popup.add_child(margin)
	var v := UiKit.mk_vbox(8)
	margin.add_child(v)
	v.add_child(UiKit.mk_label("标记形状", 14, UiKit.GREEN))
	v.add_child(UiKit.mk_muted("点图形选中，共 " + str(TerrainCore.MARKER_SHAPES.size()) + " 种", 11))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	v.add_child(grid)
	var group := ButtonGroup.new()
	for s in TerrainCore.MARKER_SHAPES:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(50, 50)
		b.tooltip_text = str(TerrainCore.MARKER_LABELS.get(s, s))
		var glyph := MarkerGlyph.new(s, UiKit.INK)
		b.add_child(glyph)
		glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		b.pressed.connect(func(): _choose_marker(s))
		grid.add_child(b)
		_shape_cells[s] = b

func _apply_form_wrap(root: Node) -> void:
	for child in root.get_children():
		if child is Label:
			var l := child as Label
			# 只让分组内成段的说明文字换行；HBox 里的短标签保持自然宽度。
			if l.theme_type_variation == "MutedLabel" and l.get_parent() is VBoxContainer and l.text.length() > 18:
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				l.custom_minimum_size.x = 0
		_apply_form_wrap(child)

func _open_shape_popup() -> void:
	if _shape_popup == null:
		return
	var cur := str(_draft.get("marker", "dot"))
	for s in _shape_cells:
		(_shape_cells[s] as Button).button_pressed = (s == cur)
	var pos := Vector2i(_shape_btn.global_position + Vector2(0, _shape_btn.size.y + 4))
	_shape_popup.popup(Rect2i(pos, Vector2i(320, 360)))

func _choose_marker(shape: String) -> void:
	_draft["marker"] = shape
	if _shape_popup != null:
		_shape_popup.hide()
	_refresh_shape_button()
	_sync_preview()

func _refresh_shape_button() -> void:
	if _shape_btn == null or _shape_glyph == null:
		return
	var shape := str(_draft.get("marker", "dot"))
	_shape_glyph.shape = shape
	_shape_glyph.color = BoardCanvas.color_of(str(_draft.get("color", TerrainCore.MARKER_PALETTE[0])))
	_shape_glyph.queue_redraw()
	_shape_btn.tooltip_text = "当前：" + str(TerrainCore.MARKER_LABELS.get(shape, shape)) + "，点击选择"

# ---------------- 填表 ----------------
func _fill_form() -> void:
	_name_edit.text = str(_draft.get("name", ""))
	_note_edit.text = str(_draft.get("note", ""))
	_select_opt(_mode_opt, str(_draft.get("controlMode", "none")))
	_refresh_shape_button()
	var a: Dictionary = _draft.get("attrs", {})
	_cb_supply.button_pressed = bool(a.get("suppliesQi", true))
	var mode0 := str(_draft.get("controlMode", "none"))
	for p in _draft.get("points", []):
		if mode0 == "centerToPoint":
			_add_point_row(_controlled_rows, p, "result")
		else:
			_add_point_row(_point_rows, p, "need")
	for r in _draft.get("rays", []):
		_add_ray_row(r)
	_select_opt(_point_combine, str(_draft.get("pointCombine", "OR")))
	_select_opt(_ray_combine, str(_draft.get("rayGroupCombine", "OR")))
	_select_opt(_cond_mode, str(_draft.get("conditionMode", "allow")))
	var rv: Dictionary = _draft.get("reverse", {})
	_select_opt(_rev_state, str(rv.get("centerState", "none")))

func _select_opt(opt: OptionButton, key: String) -> void:
	for i in range(opt.item_count):
		if str(opt.get_item_metadata(i)) == key:
			opt.select(i)
			return

func _add_opt(opt: OptionButton, label: String, key: String) -> void:
	var idx := opt.item_count
	opt.add_item(label, idx)
	opt.set_item_metadata(idx, key)

# ---------------- 模式 ----------------
func _on_mode_changed() -> void:
	var mode := _selected_mode()
	if mode != "pointToCenter":
		_clear_rows(_point_rows)
	if mode != "rayToCenter" and mode != "centerToRay":
		_clear_rows(_ray_rows)
	if mode != "centerToPoint":
		_clear_rows(_controlled_rows)
	if mode != "pointToCenter" and mode != "centerToPoint" and _editor_mode == "point":
		_editor_mode = "center"
	_apply_mode_visibility()
	_refresh_seg()
	_sync_preview()
	_update_status()

func _apply_mode_visibility() -> void:
	var mode := _selected_mode()
	_point_group.visible = mode == "pointToCenter"
	_ray_group.visible = mode == "rayToCenter" or mode == "centerToRay"
	_cond_group.visible = mode == "pointToCenter" or mode == "rayToCenter"
	_controlled_group.visible = mode == "centerToPoint"
	_reverse_group.visible = mode == "centerToPoint" or mode == "centerToRay"
	if _ray_title != null:
		if mode == "centerToRay":
			_ray_title.text = "中心控制射线：放射线集（受控段）"
			_ray_hint.text = "复用射线卡的方向 / 截断 / 计数；找到截断点才控制它之前这一段，丢失失效、移动重算，无截取则整条到盘边 / 山。"
		else:
			_ray_title.text = "射线 → 中心：方向扫描条件"
			_ray_hint.text = "每条射线单独成卡，避免多条件时看混行。"
	if _rev_hint != null:
		if mode == "centerToRay":
			_rev_hint.text = "匹配时，各射线截断点之前的受控段一律禁落；不匹配不生效；射线侧不再配结果。"
		else:
			_rev_hint.text = "匹配时按各点结果执行；不匹配时己方子 / 异方子互换，无子始终禁落、任意子始终放行。"
	if _ray_combine_row != null:
		_ray_combine_row.visible = mode == "rayToCenter"
	if _seg_buttons.has("point"):
		_seg_buttons["point"].disabled = not _can_edit_points()

func _can_edit_points() -> bool:
	var m := _selected_mode()
	return m == "pointToCenter" or m == "centerToPoint"

func _selected_mode() -> String:
	if _mode_opt == null or _mode_opt.item_count == 0:
		return "none"
	return TerrainCore.CONTROL_MODES[clampi(_mode_opt.selected, 0, TerrainCore.CONTROL_MODES.size() - 1)]

func _set_editor_mode(mode: String) -> void:
	if mode == "point" and not _can_edit_points():
		_status.text = "当前玩法模式不能加点集；先切换玩法模式。"
		_refresh_seg()
		return
	_editor_mode = mode
	_board.ghost = {}
	_board.queue_redraw()
	_refresh_seg()

func _refresh_seg() -> void:
	for key in _seg_buttons:
		var b: Button = _seg_buttons[key]
		b.button_pressed = (key == _editor_mode)
	_hint.text = _mode_hint()

func _set_board_size(n: int) -> void:
	n = 49 if int(n) == 49 else BOARD_N
	if n == _board_size:
		return
	_board_size = n
	var has_points := _count_rows(_point_rows) + _count_rows(_controlled_rows) > 0
	if has_points:
		_center = Vector2i(clampi(_center.x, 0, _board_size - 1), clampi(_center.y, 0, _board_size - 1))
	else:
		_center = Vector2i(int((_board_size - 1) / 2), int((_board_size - 1) / 2))
	_draft["center"] = {"x": _center.x, "y": _center.y}
	_board.setup(BoardGeometry.build_board("square", _board_size))
	_board.ghost = {}
	_sync_preview()
	_update_status()

func _mode_hint() -> String:
	match _editor_mode:
		"center":
			return "设中心：点棋盘任意交叉点，把中心移过去；已有邻域点保持与中心的相对偏移。"
		"point":
			if _selected_mode() == "centerToPoint":
				return "加点：点棋盘把该点加入「中心控制点集」（默认结果“无子＝禁落”，可在右侧逐点改）；点错就右键移除，再到正确位置点一次。"
			return "加点：点棋盘添加一个点集邻域点（默认条件“必须无子”，可在右侧改）；点错就右键移除，再到正确位置点一次。"
		"stone":
			return "摆子试算：点交叉点循环摆 黑 / 白 / 空，用来看中心能否落子；右键清空该点。"
	return ""

# ---------------- 棋盘交互 ----------------
func _on_board_clicked(id: int) -> void:
	var x: int = id % _board_size
	var y: int = id / _board_size
	match _editor_mode:
		"center":
			_center = Vector2i(x, y)
			_draft["center"] = {"x": x, "y": y}
			_sync_preview()
			_update_status()
		"point":
			if not _can_edit_points():
				_status.text = "当前玩法模式不能加点集；先切换玩法模式。"
				return
			var dx := x - _center.x
			var dy := y - _center.y
			if dx == 0 and dy == 0:
				_status.text = "中心点不能同时当邻域点。"
				return
			var rows := _active_point_rows()
			var kind := "need" if _selected_mode() == "pointToCenter" else "result"
			if _point_exists(rows, dx, dy):
				_status.text = "这个位置已经在点集里了。"
				return
			if kind == "result":
				_add_point_row(rows, {"dx": dx, "dy": dy, "result": "empty"}, kind)
			else:
				_add_point_row(rows, {"dx": dx, "dy": dy, "need": "empty"}, kind)
			_sync_preview()
			_update_status()
		_:
			var cur: int = int(_board.stones[id])
			_board.stones[id] = 0 if cur == -1 else (1 if cur == 0 else -1)
			_sync_preview()
			_update_status()

func _on_board_right(id: int) -> void:
	match _editor_mode:
		"point":
			var x: int = id % _board_size
			var y: int = id / _board_size
			var dx := x - _center.x
			var dy := y - _center.y
			var rows := _active_point_rows()
			for row in rows.get_children():
				var m: Dictionary = row.get_meta("data")
				if int(m["dx"]) == dx and int(m["dy"]) == dy:
					row.queue_free()
					_sync_preview()
					_update_status()
					return
		"stone":
			_board.stones[id] = 0
			_sync_preview()
			_update_status()

func _on_board_hover(id: int) -> void:
	if _editor_mode == "stone" and id >= 0:
		_board.ghost = {"color": 1, "ok": true}
	else:
		_board.ghost = {}
	_board.queue_redraw()

func _active_point_rows() -> VBoxContainer:
	return _controlled_rows if _selected_mode() == "centerToPoint" else _point_rows

func _point_exists(rows: VBoxContainer, dx: int, dy: int) -> bool:
	for row in rows.get_children():
		if row.is_queued_for_deletion():
			continue
		var m: Dictionary = row.get_meta("data")
		if int(m["dx"]) == dx and int(m["dy"]) == dy:
			return true
	return false

func _clear_rows(rows: VBoxContainer) -> void:
	for c in rows.get_children():
		c.queue_free()

# ---------------- 点集行 ----------------
## kind: "need"（点集 → 中心的条件） / "result"（中心 → 点集的结果） / ""（只记位置）
func _add_point_row(rows: VBoxContainer, data: Dictionary, kind: String) -> void:
	var row := UiKit.mk_hbox(6)
	var dx := int(data.get("dx", 0))
	var dy := int(data.get("dy", 1))
	# 行号：与棋盘上该邻点的编号一一对应
	var num_lb := UiKit.mk_label("", 12, UiKit.MUTED)
	num_lb.custom_minimum_size = Vector2(22, 0)
	num_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(num_lb)
	row.tooltip_text = "相对中心 (" + str(dx) + ", " + str(dy) + ")"
	var opt: OptionButton = null
	if kind != "":
		opt = OptionButton.new()
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for n in TerrainCore.NEED_TYPES:
			if kind == "result":
				_add_opt(opt, TerrainCore.RESULT_LABELS[n], n)
			else:
				_add_opt(opt, TerrainCore.NEED_LABELS[n], n)
		if kind == "result":
			_select_opt(opt, str(data.get("result", "empty")))
		else:
			_select_opt(opt, str(data.get("need", "empty")))
		opt.item_selected.connect(func(_i): _sync_preview(); _update_status())
		row.add_child(opt)
	else:
		row.add_child(UiKit.spacer())
	var del := UiKit.mk_button("✕", func(): row.queue_free(); _sync_preview(); _update_status(), "mini")
	row.add_child(del)
	row.set_meta("data", {"dx": dx, "dy": dy, "opt": opt, "kind": kind, "num": num_lb})
	rows.add_child(row)

func _collect_points(rows: VBoxContainer, kind: String) -> Array:
	var out: Array = []
	for row in rows.get_children():
		if row.is_queued_for_deletion():
			continue
		var m: Dictionary = row.get_meta("data")
		var d := {"dx": int(m["dx"]), "dy": int(m["dy"])}
		if kind != "" and m.get("opt") != null:
			var key: String = str(TerrainCore.NEED_TYPES[clampi(m["opt"].selected, 0, TerrainCore.NEED_TYPES.size() - 1)])
			d[kind] = key
		out.append(d)
	return out

## 单点状态在编辑器预览盘上的颜色：己方蓝 / 异方橙 / 任意子绿 / 无子灰
func _state_color(state: String) -> Color:
	match state:
		"own": return Color("#3f6fa8")
		"enemy": return Color("#b4552d")
		"any": return Color("#2f6b5e")
	return Color(0.55, 0.50, 0.40)

# ---------------- 射线行 ----------------
func _ray_panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#fffdf7")
	sb.border_color = Color("#d8cbb4")
	sb.set_border_width_all(1)
	sb.border_width_left = 4
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	return sb

func _add_ray_row(ray: Dictionary) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _ray_panel_style())
	var row := UiKit.mk_vbox(6)
	panel.add_child(row)
	var head := UiKit.mk_hbox(6)
	var title := UiKit.mk_label("射线", 13, UiKit.GREEN)
	head.add_child(title)
	var dir_opt := OptionButton.new()
	for d in TerrainCore.RAY_DIRS:
		_add_opt(dir_opt, DIR_LABELS[d], d)
	_select_opt(dir_opt, str(ray.get("dir", "right")))
	dir_opt.item_selected.connect(func(_i): _sync_preview(); _update_status())
	head.add_child(dir_opt)
	var cut_opt := OptionButton.new()
	for c in TerrainCore.CUT_TYPES:
		_add_opt(cut_opt, CUT_LABELS[c], c)
	_select_opt(cut_opt, str(ray.get("cut", {}).get("type", "none")))
	cut_opt.item_selected.connect(func(_i): _sync_preview(); _update_status())
	head.add_child(cut_opt)
	head.add_child(UiKit.spacer())
	var on_del := func() -> void:
		panel.queue_free()
		_refresh_ray_numbers()
		_sync_preview()
		_update_status()
	head.add_child(UiKit.mk_button("✕", on_del, "mini"))
	row.add_child(head)
	# 截取细节：第几个截取点、截取点是否计入段长
	var cut_extra := UiKit.mk_hbox(6)
	cut_extra.add_child(UiKit.mk_muted("第", 12))
	var ord := SpinBox.new()
	ord.min_value = 1
	ord.max_value = 18
	ord.value = int(ray.get("cut", {}).get("ordinal", 1))
	ord.custom_minimum_size = Vector2(58, 0)
	ord.value_changed.connect(func(_v): _sync_preview(); _update_status())
	cut_extra.add_child(ord)
	cut_extra.add_child(UiKit.mk_muted("个截取点", 12))
	var inc := CheckBox.new()
	inc.text = "含截取点"
	inc.button_pressed = bool(ray.get("cut", {}).get("include", false))
	inc.toggled.connect(func(_p): _sync_preview(); _update_status())
	cut_extra.add_child(inc)
	cut_extra.visible = str(ray.get("cut", {}).get("type", "none")) != "none"
	cut_opt.item_selected.connect(func(_i): cut_extra.visible = str(cut_opt.get_item_metadata(cut_opt.selected)) != "none")
	row.add_child(cut_extra)
	var cond_rows := UiKit.mk_vbox(4)
	for cond in ray.get("conditions", []):
		_add_condition_row(cond_rows, cond)
	row.add_child(cond_rows)
	# 单射线内多条件的组合方式：＋条件在左，组内条件在右
	var comb_row := UiKit.mk_hbox(6)
	var on_add_cond := func() -> void:
		_add_condition_row(cond_rows, {})
		_sync_preview()
		_update_status()
	comb_row.add_child(UiKit.mk_button("＋ 条件", on_add_cond, "mini"))
	comb_row.add_child(UiKit.mk_muted("组内条件", 12))
	var comb := OptionButton.new()
	_add_opt(comb, "任一满足（OR）", "OR")
	_add_opt(comb, "全部满足（AND）", "AND")
	_select_opt(comb, str(ray.get("conditionCombine", "OR")))
	comb.item_selected.connect(func(_i): _sync_preview(); _update_status())
	comb_row.add_child(comb)
	row.add_child(comb_row)
	panel.set_meta("data", {"dir": dir_opt, "cut": cut_opt, "ord": ord, "inc": inc, "cond_rows": cond_rows, "comb": comb, "title": title})
	_ray_rows.add_child(panel)
	_refresh_ray_numbers()

func _refresh_ray_numbers() -> void:
	var n := 0
	for p in _ray_rows.get_children():
		if p.is_queued_for_deletion():
			continue
		n += 1
		var m = p.get_meta("data")
		if m is Dictionary and m.has("title") and m["title"] != null:
			(m["title"] as Label).text = "射线 " + str(n)

func _add_condition_row(rows: VBoxContainer, cond: Dictionary) -> void:
	var row := UiKit.mk_hbox(6)
	var type_opt := OptionButton.new()
	for t in TerrainCore.CONDITION_TYPES:
		_add_opt(type_opt, COND_LABELS[t], t)
	_select_opt(type_opt, str(cond.get("type", "empty")))
	type_opt.item_selected.connect(func(_i): _sync_preview(); _update_status())
	row.add_child(type_opt)
	var cmp_opt := OptionButton.new()
	for c in TerrainCore.CMP_TYPES:
		_add_opt(cmp_opt, c, c)
	_select_opt(cmp_opt, str(cond.get("cmp", ">=")))
	cmp_opt.item_selected.connect(func(_i): _sync_preview(); _update_status())
	row.add_child(cmp_opt)
	var val := SpinBox.new()
	val.min_value = 0
	val.max_value = BOARD_N
	val.value = int(cond.get("value", 1))
	val.custom_minimum_size = Vector2(62, 0)
	val.value_changed.connect(func(_v): _sync_preview(); _update_status())
	row.add_child(val)
	row.add_child(UiKit.mk_button("✕", func(): row.queue_free(); _sync_preview(); _update_status(), "mini"))
	rows.add_child(row)
	row.set_meta("data", {"type": type_opt, "cmp": cmp_opt, "val": val})

func _collect_rays() -> Array:
	var out: Array = []
	for row in _ray_rows.get_children():
		if row.is_queued_for_deletion():
			continue
		var m: Dictionary = row.get_meta("data")
		var conds: Array = []
		for cr in m["cond_rows"].get_children():
			if cr.is_queued_for_deletion():
				continue
			var cm: Dictionary = cr.get_meta("data")
			conds.append({
				"type": TerrainCore.CONDITION_TYPES[clampi(cm["type"].selected, 0, TerrainCore.CONDITION_TYPES.size() - 1)],
				"cmp": TerrainCore.CMP_TYPES[clampi(cm["cmp"].selected, 0, TerrainCore.CMP_TYPES.size() - 1)],
				"value": int(cm["val"].value),
			})
		out.append({
			"dir": TerrainCore.RAY_DIRS[clampi(m["dir"].selected, 0, TerrainCore.RAY_DIRS.size() - 1)],
			"cut": {
				"type": TerrainCore.CUT_TYPES[clampi(m["cut"].selected, 0, TerrainCore.CUT_TYPES.size() - 1)],
				"ordinal": int(m["ord"].value),
				"include": m["inc"].button_pressed,
			},
			"conditions": conds,
			"conditionCombine": str(m["comb"].get_item_metadata(clampi(m["comb"].selected, 0, 1))),
		})
	return out

# ---------------- 可视化 ----------------
func _sync_preview() -> void:
	if _board == null:
		return
	var mode := _selected_mode()
	var col := BoardCanvas.color_of(str(_draft.get("color", TerrainCore.MARKER_PALETTE[0])))
	var shape := str(_draft.get("marker", "dot"))
	_board.center_marks.clear()
	_board.point_marks.clear()
	_board.point_labels.clear()
	_board.arrows.clear()
	_board.center_marks[TerrainCore.idx(_center.x, _center.y, _board_size)] = {"color": col, "shape": shape}

	var points: Array = []
	var point_kind := ""
	if mode == "pointToCenter":
		points = _collect_points(_point_rows, "need")
		point_kind = "need"
	elif mode == "centerToPoint":
		points = _collect_points(_controlled_rows, "result")
		point_kind = "result"
	var shown := 0
	for i in points.size():
		var p: Dictionary = points[i]
		var sx := _center.x + int(p["dx"])
		var sy := _center.y + int(p["dy"])
		if not TerrainCore.in_board(sx, sy, _board_size):
			continue
		shown += 1
		var pc := col
		if point_kind != "":
			pc = _state_color(str(p.get(point_kind, "empty")))
		var pi := TerrainCore.idx(sx, sy, _board_size)
		_board.point_marks[pi] = pc
		_board.point_labels[pi] = str(i + 1)
	_refresh_row_numbers()

	if mode == "rayToCenter":
		for r in _collect_rays():
			var dv: Array = TerrainCore.DIRECTIONS[r["dir"]]
			var k := 1
			while TerrainCore.in_board(_center.x + int(dv[0]) * k, _center.y + int(dv[1]) * k, _board_size):
				k += 1
			k = maxi(k - 1, 1)
			var rc := col
			var label := _ray_label(r)
			var has_stones := false
			for sv in _board.stones:
				if int(sv) != 0:
					has_stones = true
					break
			if has_stones:
				var t := _current_template_loose()
				var eng := TerrainCore.TerrainEngine.new([t], [], _board_size)
				var res := eng.evaluate_ray(r, _center.x, _center.y, TerrainCore.BLACK, _board.stones)
				if res["pass"]:
					rc = Color("#2f6b5e")
					label += " ✔"
				else:
					rc = Color("#b23b3b")
					label += " ✘"
			_board.arrows.append({
				"x0": float(_center.x), "y0": float(-_center.y),
				"x1": float(_center.x + int(dv[0]) * k), "y1": float(-(_center.y + int(dv[1]) * k)),
				"color": rc, "dash": true, "label": label,
			})
	if mode == "centerToRay":
		var cr_t := _current_template_loose()
		var cr_eng := TerrainCore.TerrainEngine.new([cr_t], [], _board_size)
		for r in _collect_rays():
			var cdv: Array = TerrainCore.DIRECTIONS[r["dir"]]
			var ck := 1
			while TerrainCore.in_board(_center.x + int(cdv[0]) * ck, _center.y + int(cdv[1]) * ck, _board_size):
				ck += 1
			ck = maxi(ck - 1, 1)
			var cex := _center.x + int(cdv[0]) * ck
			var cey := _center.y + int(cdv[1]) * ck
			var crc := col
			var clabel := _ray_label(r)
			var cres := cr_eng.evaluate_ray(r, _center.x, _center.y, TerrainCore.BLACK, _board.stones)
			if cres["cutFound"]:
				cex = int(cres["cutX"])
				cey = int(cres["cutY"])
			if cres["pass"]:
				crc = Color("#2f6b5e")
				clabel += " ✔ " + str((cres["segment"] as Array).size()) + " 格"
				for c in cres["segment"]:
					_board.point_marks[TerrainCore.idx(int(c["x"]), int(c["y"]), _board_size)] = col
			else:
				crc = Color("#b23b3b")
				clabel += " ✘ " + ("截断丢失" if cres["cutMissing"] else "条件不满足")
			_board.arrows.append({
				"x0": float(_center.x), "y0": float(-_center.y),
				"x1": float(cex), "y1": float(-cey),
				"color": crc, "dash": true, "label": clabel,
			})
	var cnt := points.size()
	_info.text = "中心 " + TerrainCore.coord_label(_center.x, _center.y) + " · 邻域 " + str(cnt) + " 点"
	if cnt > shown:
		_info.text += "（" + str(cnt - shown) + " 点在当前预览盘外）"
	if mode == "rayToCenter":
		_info.text = "中心 " + TerrainCore.coord_label(_center.x, _center.y) + " · 射线 " + str(_count_rows(_ray_rows)) + " 条"
	elif mode == "centerToRay":
		_info.text = "中心 " + TerrainCore.coord_label(_center.x, _center.y) + " · 射线 " + str(_count_rows(_ray_rows)) + " 条"
	_board.queue_redraw()
	_update_try()

func _ray_label(r: Dictionary) -> String:
	var conds: Array = r.get("conditions", [])
	if conds.is_empty():
		return "无条件"
	var parts: Array = []
	for c in conds:
		var tn: String = COND_LABELS.get(str(c.get("type", "empty")), "?")
		parts.append(tn + str(c.get("cmp", ">=")) + str(c.get("value", 0)))
	return UiKit.join(parts, " | " if str(r.get("conditionCombine", "OR")) == "OR" else " & ")

# ---------------- 校验 / 试算 ----------------
func _current_draft() -> Dictionary:
	var mode := _selected_mode()
	var draft := {
		"id": str(_draft.get("id", "tpl_user_" + str(Time.get_unix_time_from_system()))),
		"name": _name_edit.text.strip_edges() if _name_edit != null else str(_draft.get("name", "")),
		"note": _note_edit.text.strip_edges() if _note_edit != null else str(_draft.get("note", "")),
		"controlMode": mode,
		"center": {"x": _center.x, "y": _center.y},
		"attrs": {
			"permanentForbidden": false,
			"suppliesQi": _cb_supply.button_pressed,
			"vision": 0, "spread": 1, "neighborSurcharge": 0,
		},
		"points": [], "rays": [],
		"pointCombine": str(_point_combine.get_item_metadata(clampi(_point_combine.selected, 0, _point_combine.item_count - 1))),
		"rayGroupCombine": str(_ray_combine.get_item_metadata(clampi(_ray_combine.selected, 0, _ray_combine.item_count - 1))),
		"conditionMode": str(_cond_mode.get_item_metadata(clampi(_cond_mode.selected, 0, _cond_mode.item_count - 1))),
		"reverse": {
			"enabled": mode == "centerToPoint" or mode == "centerToRay",
			"centerState": str(_rev_state.get_item_metadata(clampi(_rev_state.selected, 0, _rev_state.item_count - 1))),
		},
		"color": str(_draft.get("color", TerrainCore.MARKER_PALETTE[0])),
		"marker": str(_draft.get("marker", "dot")),
		"builtin": false,
		"createdAt": _draft.get("createdAt", Time.get_unix_time_from_system()),
		"updatedAt": Time.get_unix_time_from_system(),
	}
	if mode == "pointToCenter":
		draft["points"] = _collect_points(_point_rows, "need")
	elif mode == "centerToPoint":
		draft["points"] = _collect_points(_controlled_rows, "result")
	elif mode == "rayToCenter":
		draft["rays"] = _collect_rays()
	elif mode == "centerToRay":
		draft["rays"] = _collect_rays()
	return draft

func _current_template_loose() -> Dictionary:
	return TerrainCore.normalize_template(_current_draft())

func _update_status() -> void:
	if _status == null:
		return
	var v := TerrainCore.validate_template(_current_draft())
	if v["ok"]:
		_status.text = "✔ 校验通过，可以保存。"
		_status.add_theme_color_override("font_color", UiKit.GREEN)
	else:
		_status.text = "✕ " + UiKit.join(v["errors"], "；")
		_status.add_theme_color_override("font_color", UiKit.RED)
	_update_try()
	_sync_info_only()

func _sync_info_only() -> void:
	if _board == null or _info == null:
		return
	var mode := _selected_mode()
	if mode == "rayToCenter":
		_info.text = "中心 " + TerrainCore.coord_label(_center.x, _center.y) + " · 射线 " + str(_count_rows(_ray_rows)) + " 条"
	elif mode == "centerToRay":
		_info.text = "中心 " + TerrainCore.coord_label(_center.x, _center.y) + " · 射线 " + str(_count_rows(_ray_rows)) + " 条"
	elif mode == "pointToCenter":
		_info.text = "中心 " + TerrainCore.coord_label(_center.x, _center.y) + " · 邻域 " + str(_count_rows(_point_rows)) + " 点"
		var hidden := _hidden_point_count(_point_rows, "need")
		if hidden > 0:
			_info.text += "（" + str(hidden) + " 点在当前预览盘外）"
	elif mode == "centerToPoint":
		_info.text = "中心 " + TerrainCore.coord_label(_center.x, _center.y) + " · 受控点 " + str(_count_rows(_controlled_rows)) + " 个"
		var hidden2 := _hidden_point_count(_controlled_rows, "result")
		if hidden2 > 0:
			_info.text += "（" + str(hidden2) + " 点在当前预览盘外）"
	else:
		_info.text = "中心 " + TerrainCore.coord_label(_center.x, _center.y) + " · 无控制"

func _hidden_point_count(rows: VBoxContainer, kind: String) -> int:
	var n := 0
	for p in _collect_points(rows, kind):
		if not TerrainCore.in_board(_center.x + int(p["dx"]), _center.y + int(p["dy"]), _board_size):
			n += 1
	return n

func _count_rows(rows: VBoxContainer) -> int:
	var n := 0
	for r in rows.get_children():
		if not r.is_queued_for_deletion():
			n += 1
	return n

# 行号刷新：棋盘上的编号与点集栏栏头编号来自同一份顺序
func _refresh_row_numbers() -> void:
	for rows in [_point_rows, _controlled_rows]:
		var n := 0
		for r in rows.get_children():
			if r.is_queued_for_deletion():
				continue
			n += 1
			var m = r.get_meta("data")
			if m is Dictionary and m.has("num") and m["num"] != null:
				(m["num"] as Label).text = str(n)

func _try_target(eng: TerrainCore.TerrainEngine, board: Array) -> Vector2i:
	var mode := _selected_mode()
	if mode == "centerToRay":
		for r in _collect_rays():
			var res := eng.evaluate_ray(r, _center.x, _center.y, TerrainCore.BLACK, board)
			if not res["pass"]:
				continue
			for c in res["segment"]:
				var q := Vector2i(int(c["x"]), int(c["y"]))
				if TerrainCore.in_board(q.x, q.y, _board_size) and int(board[TerrainCore.idx(q.x, q.y, _board_size)]) == TerrainCore.EMPTY:
					return q
	elif mode == "centerToPoint":
		for p in _collect_points(_controlled_rows, "result"):
			var q := _center + Vector2i(int(p["dx"]), int(p["dy"]))
			if TerrainCore.in_board(q.x, q.y, _board_size):
				return q
	return _center

func _update_try() -> void:
	if _try_label == null:
		return
	var v := TerrainCore.validate_template(_current_draft())
	if not v["ok"]:
		_try_label.text = ""
		return
	var t: Dictionary = v["template"]
	var inst := {"uid": "_editor_tmp", "templateId": t["id"], "cx": _center.x, "cy": _center.y}
	var eng := TerrainCore.TerrainEngine.new([t], [inst], _board_size)
	var board: Array = []
	for i in range(_board_size * _board_size):
		board.append(int(_board.stones[i]) if i < _board.stones.size() else 0)
	var target := _try_target(eng, board)
	var target_label := "中心" if target == _center else ("落点 " + TerrainCore.coord_label(target.x, target.y))
	if int(board[TerrainCore.idx(target.x, target.y, _board_size)]) != 0:
		_try_label.text = "试算：" + target_label + " 上放了试算子。清掉它（再点一次循环，或右键清空）后才能试算准入。"
		_try_label.add_theme_color_override("font_color", UiKit.MUTED)
		return
	var adm := eng.evaluate_admission(target.x, target.y, TerrainCore.BLACK, board)
	var stone_cnt := 0
	for sv in board:
		if int(sv) != 0:
			stone_cnt += 1
	if adm["allowed"]:
		_try_label.text = "试算（黑）：" + target_label + " 可落子" + ("　·　盘上试算子 " + str(stone_cnt) if stone_cnt > 0 else "")
		_try_label.add_theme_color_override("font_color", UiKit.GREEN)
		return
	var why: Array = []
	for r in adm.get("reasons", []):
		why.append("「" + str(r.get("templateName", "")) + "」" + str(r.get("message", "")))
	_try_label.text = "试算（黑）：" + target_label + " 禁落 —— " + UiKit.join(why, "；")
	_try_label.add_theme_color_override("font_color", UiKit.RED)

# ---------------- 保存 ----------------
func _on_save() -> void:
	var draft := _current_draft()
	var v := TerrainCore.validate_template(draft)
	if not v["ok"]:
		_status.text = "校验未通过：" + UiKit.join(v["errors"], "；")
		_status.add_theme_color_override("font_color", UiKit.RED)
		return
	saved.emit(v["template"])
