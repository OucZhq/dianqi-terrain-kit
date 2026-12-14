## 全局视觉：中文字体 + 纸色卡片主题 + 控件工厂
class_name UiKit
extends RefCounted

const PAPER := Color("#f3ede1")
const PANEL := Color("#fbf6ec")
const CARD := Color("#fffcf6")
const INK := Color("#2b2720")
const MUTED := Color("#7b7163")
const LINE := Color("#ded2bd")
const GREEN := Color("#2f6b5e")
const GREEN_HI := Color("#3a7f70")
const GREEN_LO := Color("#285a4f")
const CLAY := Color("#b4552d")
const GOLD := Color("#c9a227")
const RED := Color("#b23b3b")
const BLUE := Color("#3f6fa8")
const BOARD_BG := Color("#ece1c8")
const BOARD_FRAME := Color("#c9b995")
const STONE_BLACK := Color("#262b33")
const STONE_WHITE := Color("#f7f5f0")

static var _font: FontFile
static var _bold: FontFile
static var _theme: Theme

static func font() -> FontFile:
	if _font == null:
		# 导出后原始 .ttc 不在 PCK 里，优先用导入后的字体资源，读原始文件只作兜底。
		_font = load("res://assets/fonts/msyh.ttc") as FontFile
		if _font == null:
			_font = FontFile.new()
			_font.load_dynamic_font("res://assets/fonts/msyh.ttc")
	return _font

static func bold_font() -> FontFile:
	if _bold == null:
		_bold = load("res://assets/fonts/msyhbd.ttc") as FontFile
		if _bold == null:
			_bold = FontFile.new()
			_bold.load_dynamic_font("res://assets/fonts/msyhbd.ttc")
	return _bold

static func _sb(bg: Color, border: Color, radius: float, mh: float = 14.0, mv: float = 8.0, bw: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(int(radius))
	sb.content_margin_left = mh
	sb.content_margin_right = mh
	sb.content_margin_top = mv
	sb.content_margin_bottom = mv
	return sb

static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 15

	# Label 层级
	t.set_color("font_color", "Label", INK)
	t.set_type_variation("MutedLabel", "Label")
	t.set_color("font_color", "MutedLabel", MUTED)
	t.set_font_size("font_size", "MutedLabel", 13)
	t.set_type_variation("SmallLabel", "Label")
	t.set_color("font_color", "SmallLabel", MUTED)
	t.set_font_size("font_size", "SmallLabel", 12)
	t.set_type_variation("TitleLabel", "Label")
	t.set_font("font", "TitleLabel", bold_font())
	t.set_font_size("font_size", "TitleLabel", 38)
	t.set_color("font_color", "TitleLabel", INK)
	t.set_type_variation("H2Label", "Label")
	t.set_font("font", "H2Label", bold_font())
	t.set_font_size("font_size", "H2Label", 18)
	t.set_color("font_color", "H2Label", INK)
	t.set_type_variation("AccentLabel", "Label")
	t.set_font("font", "AccentLabel", bold_font())
	t.set_font_size("font_size", "AccentLabel", 15)
	t.set_color("font_color", "AccentLabel", GREEN)

	# 普通按钮
	t.set_stylebox("normal", "Button", _sb(CARD, LINE, 9, 14, 8))
	t.set_stylebox("hover", "Button", _sb(Color("#ffffff"), GREEN, 9, 14, 8))
	t.set_stylebox("pressed", "Button", _sb(Color("#e9efe9"), GREEN_LO, 9, 14, 8))
	t.set_stylebox("disabled", "Button", _sb(Color("#efe8db"), LINE, 9, 14, 8))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", GREEN_LO)
	t.set_color("font_pressed_color", "Button", GREEN_LO)
	t.set_color("font_disabled_color", "Button", MUTED)
	t.set_font_size("font_size", "Button", 14)

	# 主按钮
	t.set_type_variation("PrimaryButton", "Button")
	t.set_stylebox("normal", "PrimaryButton", _sb(GREEN, GREEN, 9, 16, 8))
	t.set_stylebox("hover", "PrimaryButton", _sb(GREEN_HI, GREEN_HI, 9, 16, 8))
	t.set_stylebox("pressed", "PrimaryButton", _sb(GREEN_LO, GREEN_LO, 9, 16, 8))
	t.set_color("font_color", "PrimaryButton", Color.WHITE)
	t.set_color("font_hover_color", "PrimaryButton", Color.WHITE)
	t.set_color("font_pressed_color", "PrimaryButton", Color.WHITE)
	t.set_font("font", "PrimaryButton", bold_font())

	# 小按钮
	t.set_type_variation("MiniButton", "Button")
	t.set_stylebox("normal", "MiniButton", _sb(CARD, LINE, 7, 10, 4))
	t.set_stylebox("hover", "MiniButton", _sb(Color("#ffffff"), GREEN, 7, 10, 4))
	t.set_stylebox("pressed", "MiniButton", _sb(Color("#e9efe9"), GREEN_LO, 7, 10, 4))
	t.set_font_size("font_size", "MiniButton", 12)

	# 页签按钮（toggle）
	t.set_type_variation("TabButton", "Button")
	t.set_stylebox("normal", "TabButton", _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 9, 16, 8, 0))
	t.set_stylebox("hover", "TabButton", _sb(Color("#ece4d4"), Color(0, 0, 0, 0), 9, 16, 8, 0))
	t.set_stylebox("pressed", "TabButton", _sb(GREEN, GREEN, 9, 16, 8, 0))
	t.set_color("font_color", "TabButton", MUTED)
	t.set_color("font_hover_color", "TabButton", INK)
	t.set_color("font_pressed_color", "TabButton", Color.WHITE)
	t.set_font("font", "TabButton", bold_font())

	# 主菜单大卡片按钮
	t.set_type_variation("MenuCard", "Button")
	t.set_stylebox("normal", "MenuCard", _sb(CARD, LINE, 14, 0, 0))
	t.set_stylebox("hover", "MenuCard", _sb(Color("#ffffff"), GREEN, 14, 0, 0, 2))
	t.set_stylebox("pressed", "MenuCard", _sb(Color("#f3ede1"), GREEN_LO, 14, 0, 0, 2))
	t.set_stylebox("focus", "MenuCard", StyleBoxEmpty.new())

	# 面板 / 卡片
	t.set_stylebox("panel", "PanelContainer", _sb(PANEL, LINE, 12, 14, 12))
	t.set_type_variation("CardPanel", "PanelContainer")
	t.set_stylebox("panel", "CardPanel", _sb(CARD, LINE, 12, 14, 12))
	t.set_type_variation("BoardPanel", "PanelContainer")
	t.set_stylebox("panel", "BoardPanel", _sb(Color("#f6efdf"), BOARD_FRAME, 12, 8, 8))
	t.set_type_variation("GroupPanel", "PanelContainer")
	t.set_stylebox("panel", "GroupPanel", _sb(Color("#f8f2e6"), LINE, 10, 12, 10))

	# 输入框
	t.set_stylebox("normal", "LineEdit", _sb(Color("#fffdf7"), LINE, 8, 10, 6))
	t.set_stylebox("focus", "LineEdit", _sb(Color("#fffdf7"), GREEN, 8, 10, 6))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", GREEN)
	t.set_color("selection_color", "LineEdit", Color(0.18, 0.42, 0.37, 0.35))
	t.set_font_size("font_size", "LineEdit", 14)

	# 多行输入 / 分享码展示
	t.set_stylebox("normal", "TextEdit", _sb(Color("#fffdf7"), LINE, 8, 10, 8))
	t.set_stylebox("focus", "TextEdit", _sb(Color("#fffdf7"), GREEN, 8, 10, 8))
	t.set_color("font_color", "TextEdit", INK)
	t.set_color("caret_color", "TextEdit", GREEN)
	t.set_color("selection_color", "TextEdit", Color(0.18, 0.42, 0.37, 0.35))
	t.set_color("font_placeholder_color", "TextEdit", MUTED)
	t.set_font_size("font_size", "TextEdit", 13)

	# 弹出菜单
	t.set_stylebox("panel", "PopupMenu", _sb(CARD, LINE, 10, 6, 6))
	t.set_stylebox("hover", "PopupMenu", _sb(Color("#e9efe9"), Color(0, 0, 0, 0), 6, 8, 4, 0))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", GREEN_LO)
	t.set_font_size("font_size", "PopupMenu", 14)

	# 勾选框
	t.set_color("font_color", "CheckBox", INK)
	t.set_color("font_hover_color", "CheckBox", GREEN_LO)
	t.set_color("font_pressed_color", "CheckBox", GREEN_LO)
	t.set_font_size("font_size", "CheckBox", 13)

	# 分隔线
	t.set_stylebox("separator", "HSeparator", _sb(LINE, Color(0, 0, 0, 0), 0, 0, 0, 0))
	t.set_stylebox("separator", "VSeparator", _sb(LINE, Color(0, 0, 0, 0), 0, 0, 0, 0))
	t.set_constant("separation", "HSeparator", 2)
	t.set_constant("separation", "VSeparator", 2)

	# 滚动条
	t.set_stylebox("scroll", "VScrollBar", _sb(Color("#e6dcc6"), Color(0, 0, 0, 0), 4, 0, 0, 0))
	t.set_stylebox("grabber", "VScrollBar", _sb(Color("#c9b995"), Color(0, 0, 0, 0), 4, 0, 0, 0))
	t.set_stylebox("grabber_highlight", "VScrollBar", _sb(GREEN, Color(0, 0, 0, 0), 4, 0, 0, 0))
	t.set_stylebox("grabber_pressed", "VScrollBar", _sb(GREEN_LO, Color(0, 0, 0, 0), 4, 0, 0, 0))
	t.set_stylebox("scroll", "HScrollBar", _sb(Color("#e6dcc6"), Color(0, 0, 0, 0), 4, 0, 0, 0))
	t.set_stylebox("grabber", "HScrollBar", _sb(Color("#c9b995"), Color(0, 0, 0, 0), 4, 0, 0, 0))

	_theme = t
	return t

# ---------- 控件工厂 ----------
static func mk_label(text: String, size: int = 15, color: Color = INK, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func mk_muted(text: String, size: int = 13) -> Label:
	var l := mk_label(text, size, MUTED)
	l.theme_type_variation = "MutedLabel"
	return l

static func mk_h2(text: String) -> Label:
	var l := mk_label(text, 18, INK)
	l.theme_type_variation = "H2Label"
	return l

static func mk_button(text: String, callback: Callable = Callable(), kind: String = "normal") -> Button:
	var b := Button.new()
	b.text = text
	match kind:
		"primary": b.theme_type_variation = "PrimaryButton"
		"mini": b.theme_type_variation = "MiniButton"
		"tab": b.theme_type_variation = "TabButton"
		"card": b.theme_type_variation = "MenuCard"
	if callback.is_valid():
		b.pressed.connect(func(): callback.call())
	return b

static func mk_vbox(separation: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", separation)
	return v

static func mk_hbox(separation: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", separation)
	return h

static func mk_scroll(child: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.add_child(child)
	return s

static func mk_card() -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "CardPanel"
	return p

static func mk_group(title: String, parent: Container) -> VBoxContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "GroupPanel"
	var v := mk_vbox(8)
	p.add_child(v)
	v.add_child(mk_label(title, 14, GREEN))
	parent.add_child(p)
	return v

static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func join(arr: Array, sep: String) -> String:
	var s := ""
	for i in range(arr.size()):
		if i > 0:
			s += sep
		s += str(arr[i])
	return s

static func reason_text(stage: String) -> String:
	match stage:
		"out": return "盘外"
		"occupied": return "已有棋子"
		"terrain": return "地形准入不通过"
		"suicide": return "禁自杀：落子后己方无气"
		"ko": return "回提被禁止（劫）"
		"ended": return "对局已结束"
		"turn": return "还没轮到这一方"
	return stage
