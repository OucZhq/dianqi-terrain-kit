## 纯盘娱乐玩法：特殊形状棋盘（三角形 / 六边形）双人对局，无地形
## 玩法分围棋 / 五子棋：共用棋盘、轮换、虚着与悔棋；五子棋不提子、不判劫、不判自杀，也没有终局判定
extends Control

const PLAY_MODES := ["围棋", "五子棋"]
const MODE_GO := 0
const MODE_GOMOKU := 1
const TYPES := ["triangle", "hex"]
const META := {
	"triangle": {"name": "三角形", "min": 2, "max": 28, "chips": [3, 6, 12, 28], "hint": "6 邻接 · 2–28 层"},
	"hex": {"name": "六边形", "min": 1, "max": 19, "chips": [2, 4, 8, 19], "hint": "3 邻接 · 1–19 层"},
}

var board_type := "triangle"
var board_size := 6
var play_mode := MODE_GO  # 0 围棋 / 1 五子棋：切换规则并重开一局
var geom: Dictionary = {}
var game: BoardGame
var canvas: BoardCanvas

var _title: Label
var _hint: Label
var _turn_dot: Label
var _status: Label
var _hover_info: Label
var _log_box: VBoxContainer
var _stat_label: Label
var _size_spin: SpinBox
var _mode_select: OptionButton
var _type_select: OptionButton
var _chip_row: HBoxContainer
var _cfg_box: VBoxContainer
var _cb_libs: CheckBox
var _cb_ko: CheckBox
var _toast: Label

# 局域网联机：房主执黑、客机执白；棋盘规格与重开都由房主决定
var _lan_chip: Label
var _lan_panel: LanPanel
var _wait_layer: Control
var lan_match := false
var lan_wait := false
var my_color := BoardGame.BLACK
var _peer_ready := false
var _exiting := false
# 悔棋：只能悔自己刚下的一手；联机时必须对方同意
var _awaiting_undo := false
var _undo_pending_serial := 0
var _undo_dialog: Control = null

const LAN_MODE := "free"
const CONFIRM_DIALOG := preload("res://scripts/ui/confirm_dialog.gd")

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	board_type = FreeGameLauncher.board_type
	board_size = FreeGameLauncher.board_size
	_build_ui()
	_new_game()
	LanNet.changed.connect(_on_lan_changed)
	LanNet.peer_joined.connect(_on_lan_peer_joined)
	LanNet.peer_left.connect(_on_lan_peer_left)
	LanNet.connected_ok.connect(_on_lan_connected_ok)
	LanNet.connect_failed.connect(_on_lan_connect_failed)
	LanNet.host_left.connect(_on_lan_host_left)
	LanNet.message.connect(_on_lan_message)
	if LanEntry.consume():
		_open_lan_panel()
	if LanNet.active():
		call_deferred("_resume_room")

func _exit_tree() -> void:
	# 房间不随页面关闭：只通知对方「这一桌先散了」，连接留给 LanNet（全局）继续持有
	_exiting = true
	_awaiting_undo = false
	if _undo_dialog != null and is_instance_valid(_undo_dialog):
		_undo_dialog.queue_free()
		_undo_dialog = null
	if LanNet.active() and LanNet.linked() and lan_match:
		if LanNet.is_host():
			LanNet.send("lan.park", {"mode": LAN_MODE})
		else:
			LanNet.send("lan.bye", {"mode": LAN_MODE})
	lan_match = false

## 回到页面时房间还在：重新确认玩法，等房主开局
func _resume_room() -> void:
	if _exiting or not is_inside_tree() or not LanNet.active():
		return
	_update_lan_chip()
	if LanNet.is_host():
		if LanNet.linked():
			LanNet.send("lan.hello", {"mode": LAN_MODE})
			_toast.text = "联机房间仍在，正在和对手重新确认玩法…"
		else:
			_toast.text = "联机房间仍在（端口 " + str(LanNet.port) + "），等对手加入。"
		return
	if LanNet.is_client():
		LanNet.send("lan.hello", {"mode": LAN_MODE})
		if not lan_match and not lan_wait:
			lan_wait = true
			_sync_controls()
			_refresh()
		_toast.text = "联机房间仍在，等待房主开局。"

func _build_ui() -> void:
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

	# 顶栏：只留导航与对局动作
	var bar := UiKit.mk_card()
	root.add_child(bar)
	var top := UiKit.mk_hbox(10)
	bar.add_child(top)
	top.add_child(UiKit.mk_button("← 菜单", func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn")))
	top.add_child(VSeparator.new())
	_title = UiKit.mk_h2("特殊形状棋盘")
	top.add_child(_title)
	_hint = UiKit.mk_muted(META[board_type]["hint"], 12)
	top.add_child(_hint)
	top.add_child(UiKit.spacer())
	_lan_chip = UiKit.mk_label("", 12, UiKit.GREEN)
	_lan_chip.visible = false
	top.add_child(_lan_chip)
	top.add_child(UiKit.mk_button("联机", _open_lan_panel))
	top.add_child(VSeparator.new())
	top.add_child(UiKit.mk_button("虚着", _on_pass))
	top.add_child(UiKit.mk_button("悔棋", _on_undo))
	top.add_child(UiKit.mk_button("新局", _on_new_click, "primary"))

	# 主体
	var body := UiKit.mk_hbox(12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	var board_panel := PanelContainer.new()
	board_panel.theme_type_variation = "BoardPanel"
	board_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(board_panel)
	canvas = BoardCanvas.new()
	canvas.show_labels = false
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_panel.add_child(canvas)
	canvas.clicked.connect(_on_board_click)
	canvas.hover_changed.connect(_on_hover)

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

	# 侧栏：棋盘规格放在右侧
	var side := UiKit.mk_vbox(10)
	side.custom_minimum_size = Vector2(340, 0)
	body.add_child(side)

	var cfg_card := UiKit.mk_card()
	side.add_child(cfg_card)
	var cfg := UiKit.mk_vbox(8)
	_cfg_box = cfg
	cfg_card.add_child(cfg)
	cfg.add_child(UiKit.mk_label("对局设置", 14, UiKit.GREEN))
	# 玩法排在棋盘形状之前，和地形对局「布阵」卡的顺序保持一致
	var mode_row := UiKit.mk_hbox(8)
	mode_row.add_child(UiKit.mk_muted("玩法", 13))
	_mode_select = OptionButton.new()
	_mode_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in range(PLAY_MODES.size()):
		_mode_select.add_item(PLAY_MODES[i], i)
	_mode_select.select(play_mode)
	_mode_select.item_selected.connect(_on_mode_selected)
	_mode_select.tooltip_text = "五子棋：只判空点，不提子、不判劫、不判自杀，无终局判定，胜负人工。"
	mode_row.add_child(_mode_select)
	cfg.add_child(mode_row)
	var type_row := UiKit.mk_hbox(8)
	type_row.add_child(UiKit.mk_muted("形状", 13))
	_type_select = OptionButton.new()
	_type_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for t in TYPES:
		_type_select.add_item(META[t]["name"], TYPES.find(t))
	_type_select.select(TYPES.find(board_type))
	_type_select.item_selected.connect(_on_type_selected)
	type_row.add_child(_type_select)
	cfg.add_child(type_row)
	var size_row := UiKit.mk_hbox(8)
	size_row.add_child(UiKit.mk_muted("层数", 13))
	_size_spin = SpinBox.new()
	_size_spin.min_value = META[board_type]["min"]
	_size_spin.max_value = META[board_type]["max"]
	_size_spin.value = board_size
	_size_spin.custom_minimum_size = Vector2(86, 0)
	_size_spin.value_changed.connect(func(v): board_size = int(v); _new_game())
	_size_spin.get_line_edit().text_submitted.connect(func(_t): _size_spin.apply())
	size_row.add_child(_size_spin)
	var size_apply := UiKit.mk_button("应用", func(): _size_spin.apply(), "mini")
	size_apply.tooltip_text = "输入层数后点这里刷新棋盘；按回车也可以。"
	size_row.add_child(size_apply)
	cfg.add_child(size_row)
	var chip_line := UiKit.mk_hbox(8)
	chip_line.add_child(UiKit.mk_muted("快捷", 13))
	_chip_row = UiKit.mk_hbox(6)
	chip_line.add_child(_chip_row)
	cfg.add_child(chip_line)
	_rebuild_chips()

	var status_card := UiKit.mk_card()
	side.add_child(status_card)
	var status_row := UiKit.mk_hbox(10)
	status_card.add_child(status_row)
	_turn_dot = UiKit.mk_label("●", 20, UiKit.STONE_BLACK)
	status_row.add_child(_turn_dot)
	_status = UiKit.mk_label("", 15, UiKit.INK)
	_status.theme_type_variation = "H2Label"
	status_row.add_child(_status)

	var hover_card := UiKit.mk_card()
	side.add_child(hover_card)
	_hover_info = UiKit.mk_muted("悬停点位查看详情", 13)
	_hover_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hover_card.add_child(_hover_info)

	var log_card := UiKit.mk_card()
	log_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(log_card)
	var log_v := UiKit.mk_vbox(6)
	log_card.add_child(log_v)
	log_v.add_child(UiKit.mk_label("棋谱", 14, UiKit.GREEN))
	var log_scroll := UiKit.mk_scroll(UiKit.mk_vbox(4))
	log_scroll.custom_minimum_size = Vector2(0, 120)
	_log_box = log_scroll.get_child(0) as VBoxContainer
	log_v.add_child(log_scroll)

	var stat_card := UiKit.mk_card()
	side.add_child(stat_card)
	var stat_v := UiKit.mk_vbox(6)
	stat_card.add_child(stat_v)
	stat_v.add_child(UiKit.mk_label("统计", 14, UiKit.GREEN))
	_stat_label = UiKit.mk_label("", 12, UiKit.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	stat_v.add_child(_stat_label)

	var disp := UiKit.mk_hbox(10)
	side.add_child(disp)
	var cb_label := CheckBox.new()
	cb_label.text = "坐标"
	cb_label.button_pressed = false
	cb_label.toggled.connect(func(p): canvas.show_labels = p; canvas.queue_redraw())
	disp.add_child(cb_label)
	_cb_libs = CheckBox.new()
	_cb_libs.text = "气数"
	_cb_libs.toggled.connect(func(p): canvas.show_libs = p and play_mode == MODE_GO; canvas.queue_redraw())
	disp.add_child(_cb_libs)
	_cb_ko = CheckBox.new()
	_cb_ko.text = "劫点"
	_cb_ko.toggled.connect(func(p): canvas.show_ko_diff = p and play_mode == MODE_GO; _refresh_ko_points(); canvas.queue_redraw())
	disp.add_child(_cb_ko)

	_toast = UiKit.mk_label("", 13, UiKit.CLAY, HORIZONTAL_ALIGNMENT_CENTER)
	root.add_child(_toast)

func _on_mode_selected(idx: int) -> void:
	var next_mode := clampi(idx, 0, PLAY_MODES.size() - 1)
	if _mode_select != null and _mode_select.selected != next_mode:
		_mode_select.select(next_mode)
	if next_mode == play_mode:
		return
	play_mode = next_mode
	# 玩法换了规则：重新开局，避免围棋的提子 / 劫基准带进五子棋
	_new_game()
	_toast.text = "已切换到" + PLAY_MODES[play_mode] + (
		"：自由落子，不提子、不判劫、不判自杀，胜负人工。"
		if play_mode == MODE_GOMOKU else "：恢复气、提子与劫的判定。"
	)

func _on_type_selected(idx: int) -> void:
	board_type = TYPES[idx]
	if _type_select != null and _type_select.selected != idx:
		_type_select.select(idx)
	board_size = clampi(board_size, META[board_type]["min"], META[board_type]["max"])
	_size_spin.min_value = META[board_type]["min"]
	_size_spin.max_value = META[board_type]["max"]
	_size_spin.value = board_size
	_rebuild_chips()
	_new_game()

func _rebuild_chips() -> void:
	for c in _chip_row.get_children():
		c.queue_free()
	for v in META[board_type]["chips"]:
		var b := UiKit.mk_button(str(v), func(): _size_spin.value = v, "mini")
		_chip_row.add_child(b)

func _new_game() -> void:
	_reset_undo_request()
	board_size = clampi(board_size, META[board_type]["min"], META[board_type]["max"])
	_size_spin.min_value = META[board_type]["min"]
	_size_spin.max_value = META[board_type]["max"]
	_size_spin.value = board_size
	_title.text = META[board_type]["name"] + "纯盘"
	_hint.text = META[board_type]["hint"]
	geom = BoardGeometry.build_board(board_type, board_size)
	game = BoardGame.new(geom, BoardGame.RULESET_GOMOKU if play_mode == MODE_GOMOKU else BoardGame.RULESET_GO)
	canvas.setup(geom)
	_sync_controls()
	_refresh()
	if lan_match and LanNet.is_host():
		LanNet.send("free.start", LanPayload.free_start(board_type, board_size, game.ruleset, _free_state()))

## 房主锁：客机的玩法 / 形状 / 层数 / 快捷全部只读，由房主决定
func _sync_controls() -> void:
	var lock := LanNet.is_client() and (lan_match or lan_wait)
	if _mode_select != null:
		_mode_select.select(play_mode)
		_mode_select.disabled = lock
	if _type_select != null:
		_type_select.select(TYPES.find(board_type))
		_type_select.disabled = lock
	if _size_spin != null:
		_size_spin.min_value = META[board_type]["min"]
		_size_spin.max_value = META[board_type]["max"]
		_size_spin.set_value_no_signal(board_size)
		_size_spin.editable = not lock
	if _chip_row != null:
		for c in _chip_row.get_children():
			if c is Button:
				(c as Button).disabled = lock

func _free_state() -> Dictionary:
	var s := game.snapshot()
	s["ended"] = game.ended
	s["ended_at"] = game.ended_at
	return s

func _on_board_click(id: int) -> void:
	if lan_wait:
		_toast.text = "等待房主开局…"
		return
	if game.ended:
		_toast.text = "对局已结束"
		return
	if lan_match and game.turn != my_color:
		_toast.text = "还没轮到你落子（你执" + ("黑" if my_color == BoardGame.BLACK else "白") + "）。"
		return
	if lan_match and LanNet.is_client():
		LanNet.send("play", {"id": id})
		return
	_do_play(id)

func _do_play(id: int) -> void:
	var r := game.play_at(id)
	if not r["ok"]:
		_toast.text = UiKit.reason_text(r.get("stage", ""))
	else:
		_toast.text = ""
		canvas.last_move = game.last_move
	_refresh()
	_broadcast()

func _on_pass() -> void:
	if lan_wait:
		return
	if lan_match:
		if game.turn != my_color:
			_toast.text = "还没轮到你。"
			return
		if LanNet.is_client():
			LanNet.send("pass", {})
			return
	_do_pass()

func _do_pass() -> void:
	var r := game.do_pass()
	if not r["ok"]:
		_toast.text = "对局已结束"
	else:
		_toast.text = ""
	_refresh()
	_broadcast()

func _on_undo() -> void:
	if lan_wait:
		return
	if _awaiting_undo:
		_toast.text = "已发出悔棋请求，等对方回应"
		return
	if lan_match:
		if not game.owns_last_move(my_color):
			_toast.text = "只能悔自己刚下的一手"
			return
		_undo_pending_serial = game.move_serial()
		_awaiting_undo = true
		if LanNet.is_client():
			LanNet.send("undo", {})
			_toast.text = "已请求悔棋，等房主同意"
		else:
			LanNet.send("undo.request", {})
			_toast.text = "已请求悔棋，等对手同意"
		return
	_do_undo()

func _do_undo(local_note: String = "", remote_note: String = "") -> void:
	var r := game.undo()
	if not r["ok"]:
		_toast.text = "没有可悔的棋"
		return
	_toast.text = local_note
	canvas.last_move = game.last_move
	_refresh()
	_broadcast(remote_note)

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

func _reset_undo_request() -> void:
	_awaiting_undo = false
	_undo_pending_serial = 0
	if _undo_dialog != null and is_instance_valid(_undo_dialog):
		_undo_dialog.queue_free()
		_undo_dialog = null

## 房主收到客机的悔棋请求：最后手必须是白方（客机）的，同意后才真正回退
func _host_client_undo_request() -> void:
	if game == null or not lan_match:
		LanNet.send("undo.reject", {"reason": "busy"})
		return
	if not game.owns_last_move(BoardGame.WHITE):
		LanNet.send("undo.reject", {"reason": "not_yours"})
		return
	var serial := game.move_serial()
	_ask_undo("对手请求悔棋",
		"客机想撤销第 " + str(serial) + " 手（白方 · " + _move_kind_text() + "）。\n是否同意？",
		func(ok: bool):
			if not ok:
				LanNet.send("undo.reject", {"reason": "declined"})
				_toast.text = "已拒绝对方的悔棋请求"
				return
			if game == null or game.move_serial() != serial or not game.owns_last_move(BoardGame.WHITE):
				LanNet.send("undo.reject", {"reason": "changed"})
				_toast.text = "盘面已变化，悔棋请求作废"
				return
			_do_undo("已同意对方悔棋", "对方已同意悔棋")
	)

## 客机收到房主的悔棋请求：最后手必须是黑方（房主）的
func _client_host_undo_request() -> void:
	if game == null or not lan_match:
		LanNet.send("undo.response", {"accept": false, "reason": "busy"})
		return
	if not game.owns_last_move(BoardGame.BLACK):
		LanNet.send("undo.response", {"accept": false, "reason": "not_yours"})
		return
	var serial := game.move_serial()
	_ask_undo("房主请求悔棋",
		"房主想撤销第 " + str(serial) + " 手（黑方 · " + _move_kind_text() + "）。\n是否同意？",
		func(ok: bool):
			if game == null or game.move_serial() != serial or not game.owns_last_move(BoardGame.BLACK):
				LanNet.send("undo.response", {"accept": false, "reason": "changed"})
				_toast.text = "盘面已变化，悔棋请求作废"
				return
			LanNet.send("undo.response", {"accept": ok, "reason": "" if ok else "declined"})
			_toast.text = "已同意，等房主回退" if ok else "已拒绝对方的悔棋请求"
	)

func _on_undo_response(payload: Dictionary) -> void:
	if not _awaiting_undo:
		return
	_awaiting_undo = false
	if not bool(payload.get("accept", false)):
		_toast.text = "对方拒绝悔棋"
		return
	if game == null or game.move_serial() != _undo_pending_serial or not game.owns_last_move(BoardGame.BLACK):
		_toast.text = "盘面已变化，悔棋请求作废"
		return
	_do_undo("对方已同意，已悔一着")

func _on_undo_rejected(reason: String) -> void:
	_awaiting_undo = false
	match reason:
		"declined":
			_toast.text = "房主拒绝悔棋"
		"not_yours":
			_toast.text = "只能悔自己刚下的一手"
		"changed":
			_toast.text = "盘面已变化，悔棋请求作废"
		_:
			_toast.text = "暂时无法悔棋，请稍后再试"

func _on_new_click() -> void:
	if lan_wait:
		return
	if lan_match and LanNet.is_client():
		LanNet.send("restart", {})
		return
	_new_game()

func _broadcast(note: String = "") -> void:
	if lan_match and LanNet.is_host():
		LanNet.send("free.state", {"state": _free_state(), "note": note if note != "" else _toast.text})

# ---------------- 局域网联机 ----------------

func _open_lan_panel() -> void:
	if _lan_panel != null and is_instance_valid(_lan_panel):
		return
	_lan_panel = LanPanel.new()
	_lan_panel.closed.connect(func(): _lan_panel = null)
	add_child(_lan_panel)

func _update_lan_chip() -> void:
	if _lan_chip == null:
		return
	var text := ""
	if lan_match:
		text = "联机 · " + ("房主（黑）" if my_color == BoardGame.BLACK else "客机（白）")
	elif LanNet.is_host():
		text = "联机 · 房主" + ("（对手已加入）" if LanNet.linked() else "（等待对手）")
	elif LanNet.is_client():
		text = "联机 · 客机（等待开局）"
	_lan_chip.text = text
	_lan_chip.visible = text != ""

func _on_lan_changed() -> void:
	_update_lan_chip()
	if _exiting or not is_inside_tree():
		return
	if LanNet.active():
		return
	_peer_ready = false
	if lan_wait:
		lan_wait = false
		_sync_controls()
		_toast.text = "已断开联机。"
		_refresh()
	if lan_match:
		lan_match = false
		my_color = BoardGame.BLACK
		_sync_controls()
		_toast.text = "联机已断开，可以本地继续。"
		_refresh()

func _on_lan_peer_joined(_id: int) -> void:
	_update_lan_chip()
	if _exiting or not is_inside_tree() or game == null:
		return
	# 先确认玩法一致，再同步棋盘
	_peer_ready = false
	LanNet.send("lan.hello", {"mode": LAN_MODE})
	_toast.text = "对手已连上，正在确认玩法…"

func _on_lan_peer_left(_id: int) -> void:
	_reset_undo_request()
	_peer_ready = false
	_update_lan_chip()
	if lan_match:
		lan_match = false
		my_color = BoardGame.BLACK
		_sync_controls()
		_toast.text = "对手已断开，回到本地双人对局。"
		_refresh()
	else:
		_toast.text = "对手已断开联机。"

func _mode_label(mode: String) -> String:
	if mode == "terrain":
		return "地形对局"
	if mode == "free":
		return "特殊形状棋盘"
	return "另一个玩法"

func _client_hello(payload: Dictionary) -> void:
	var mode := str(payload.get("mode", ""))
	if mode != LAN_MODE:
		_toast.text = "房主开的是「" + _mode_label(mode) + "」，请从那个入口加入联机。"
		LanNet.leave("玩法不匹配")
		return
	LanNet.send("lan.ready", {"mode": LAN_MODE})

func _host_ready(payload: Dictionary) -> void:
	var mode := str(payload.get("mode", ""))
	if mode != LAN_MODE:
		_toast.text = "对方进的是「" + _mode_label(mode) + "」，联机已断开。"
		LanNet.leave("玩法不匹配")
		return
	_peer_ready = true
	lan_match = true
	my_color = BoardGame.BLACK
	_sync_controls()
	LanNet.send("free.start", LanPayload.free_start(board_type, board_size, game.ruleset, _free_state()))
	_toast.text = "对手已加入，已同步当前棋盘（你执黑）。"
	_refresh()

func _on_lan_connected_ok() -> void:
	# 房主可能抢在 connected_ok 之前就把棋盘发过来：已经开局就不要再进等待态
	if lan_match and game != null:
		_update_lan_chip()
		return
	lan_wait = true
	lan_match = false
	_sync_controls()
	_refresh()
	_toast.text = "已连接房主，等待开局。"

func _on_lan_connect_failed(message: String) -> void:
	lan_wait = false
	_sync_controls()
	_refresh()
	_toast.text = message

func _on_lan_host_left(message: String) -> void:
	_reset_undo_request()
	lan_wait = false
	lan_match = false
	my_color = BoardGame.BLACK
	_sync_controls()
	_refresh()
	_toast.text = message

func _on_lan_message(topic: String, payload: Dictionary, from_peer: int) -> void:
	if _exiting:
		return
	if LanNet.is_client() and from_peer == 1:
		match topic:
			"lan.hello":
				_client_hello(payload)
			"free.start":
				_client_apply_start(payload)
			"free.state":
				_client_apply_state(payload)
			"lan.park":
				_on_host_parked()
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
		_toast.text = "对方进的是「" + _mode_label(mode) + "」，联机已断开。"
		LanNet.leave("玩法不匹配")
		return
	LanNet.send("lan.hello", {"mode": LAN_MODE})

## 对方回到菜单但房间还在：本局作废，等对方回来再开
func _on_peer_parked() -> void:
	_reset_undo_request()
	_peer_ready = false
	lan_match = false
	lan_wait = false
	my_color = BoardGame.BLACK
	_sync_controls()
	_refresh()
	_toast.text = "对手回到菜单，联机房间保留，等他回来即可继续。"

## 客机收到房主「回到菜单」：停在等待态，房间还在
func _on_host_parked() -> void:
	_reset_undo_request()
	_peer_ready = false
	lan_match = false
	lan_wait = true
	my_color = BoardGame.BLACK
	_sync_controls()
	_refresh()
	_toast.text = "房主回到菜单，房间保留，等待下一局。"

func _on_client_intent(topic: String, payload: Dictionary) -> void:
	if not lan_match or game == null:
		if topic == "undo":
			LanNet.send("undo.reject", {"reason": "busy"})
		return
	match topic:
		"play":
			# 客机执白：只有轮到白方时这一手才成立
			if game.turn != my_color:
				_do_play(int(payload.get("id", -1)))
		"pass":
			if game.turn != my_color:
				_do_pass()
		"undo":
			_host_client_undo_request()
		"restart":
			_new_game()

func _client_apply_start(payload: Dictionary) -> void:
	_reset_undo_request()
	var parsed := LanPayload.free_parse(payload)
	if not parsed["ok"]:
		_toast.text = "联机开局同步失败：" + str(parsed["error"])
		return
	board_type = str(parsed["boardType"])
	board_size = int(parsed["boardSize"])
	play_mode = MODE_GOMOKU if str(parsed["ruleset"]) == "gomoku" else MODE_GO
	geom = parsed["geom"]
	game = BoardGame.new(geom, str(parsed["ruleset"]))
	game.restore(parsed["state"])
	game.ended = bool((parsed["state"] as Dictionary).get("ended", false))
	game.ended_at = str((parsed["state"] as Dictionary).get("ended_at", ""))
	game.undo_stack = []
	lan_wait = false
	lan_match = true
	my_color = BoardGame.WHITE
	_sync_controls()
	canvas.setup(geom)
	_refresh()
	_toast.text = "房主的棋盘已同步：你执白。"

func _client_apply_state(payload: Dictionary) -> void:
	if game == null:
		return
	var st := LanPayload.normalize_board_state(payload.get("state", {}), game.board.size())
	if not st["ok"]:
		_toast.text = "联机同步失败：" + str(st["error"])
		return
	game.restore(st["state"])
	game.ended = bool((st["state"] as Dictionary).get("ended", false))
	game.ended_at = str((st["state"] as Dictionary).get("ended_at", ""))
	game.undo_stack = []
	var was_awaiting := _awaiting_undo
	_awaiting_undo = false
	_refresh()
	_toast.text = "房主已同意悔棋" if was_awaiting else str(payload.get("note", ""))

func _on_hover(id: int) -> void:
	if id < 0:
		canvas.ghost = {}
		canvas.inspect_group = {}
		_hover_info.text = "悬停点位查看详情"
		canvas.queue_redraw()
		return
	var p: Dictionary = geom["points"][id]
	if game.board[id] != BoardGame.EMPTY:
		if play_mode == MODE_GOMOKU:
			# 五子棋不看棋团与气，只报颜色
			canvas.inspect_group = {}
			canvas.ghost = {}
			_hover_info.text = p["label"] + " · " + ("黑子" if game.board[id] == BoardGame.BLACK else "白子") + "（已落子）"
			canvas.queue_redraw()
			return
		var g := game.group_at(id)
		canvas.inspect_group = canvas.group_view(g)
		_hover_info.text = p["label"] + " · 棋团 " + str(g["stones"].size()) + " 子 · 气 " + str(g["liberties"].size())
		canvas.ghost = {}
		canvas.queue_redraw()
		return
	var probe := game.probe(id)
	canvas.inspect_group = {}
	if probe["ok"]:
		canvas.ghost = {"color": game.turn, "ok": true}
		var cap_txt := ""
		if play_mode == MODE_GO and int(probe.get("captured", 0)) > 0:
			cap_txt = " · 将提 " + str(probe["captured"]) + " 子"
		_hover_info.text = p["label"] + " · 空点 · 可落子" + cap_txt
	else:
		canvas.ghost = {"color": game.turn, "ok": false}
		_hover_info.text = p["label"] + " · " + UiKit.reason_text(probe["stage"])
	canvas.queue_redraw()

func _refresh() -> void:
	if game == null:
		return
	if _wait_layer != null:
		_wait_layer.visible = lan_wait
	if lan_wait:
		_status.text = "已连接房主，等待开局…"
		_turn_dot.text = "●"
		_turn_dot.add_theme_color_override("font_color", UiKit.MUTED)
		return
	var turn_name := "黑方" if game.turn == BoardGame.BLACK else "白方"
	var mode_name: String = PLAY_MODES[play_mode]
	if play_mode == MODE_GOMOKU:
		_status.text = mode_name + " · " + turn_name + "落子 · 第 " + str(game.move_no) + " 手"
		_hint.text = str(META[board_type]["hint"]) + " · 自由落子 · 胜负人工"
	else:
		_status.text = mode_name + " · " + (("已终局" if game.ended else turn_name + "落子") + " · 第 " + str(game.move_no) + " 手")
		_hint.text = str(META[board_type]["hint"])
	if lan_match:
		_status.text += " · 联机（你执" + ("黑" if my_color == BoardGame.BLACK else "白") + "）"
		if game.turn != my_color:
			_status.text += " · 等待对方"
	_turn_dot.text = "■" if game.ended else "●"
	_turn_dot.add_theme_color_override("font_color", UiKit.MUTED if game.ended else (UiKit.STONE_BLACK if game.turn == BoardGame.BLACK else UiKit.STONE_WHITE))
	for i in range(game.board.size()):
		canvas.stones[i] = game.board[i]
	canvas.last_move = game.last_move
	_apply_display_switches()
	_refresh_lib_counts()
	_refresh_ko_points()
	_render_log()
	_render_stats()
	canvas.queue_redraw()

## 气数 / 劫点是围棋指标：五子棋下隐藏开关并关闭盘面叠加
func _apply_display_switches() -> void:
	var is_go := play_mode == MODE_GO
	if _cb_libs != null:
		_cb_libs.visible = is_go
		canvas.show_libs = is_go and _cb_libs.button_pressed
	if _cb_ko != null:
		_cb_ko.visible = is_go
		canvas.show_ko_diff = is_go and _cb_ko.button_pressed

func _refresh_ko_points() -> void:
	canvas.ko_points.clear()
	# 劫点计算要遍历全部空点，默认不勾选就不算，避免大盘每次落子都重算
	if play_mode != MODE_GO or not canvas.show_ko_diff:
		return
	for p in game.find_ko_points():
		var idx := int(p.get("index", -1))
		if idx >= 0:
			canvas.ko_points[idx] = true

func _refresh_lib_counts() -> void:
	canvas.lib_counts.clear()
	if play_mode == MODE_GOMOKU:
		return
	var seen := {}
	for i in range(game.board.size()):
		if game.board[i] == BoardGame.EMPTY or seen.has(i):
			continue
		var g := game.group_at(i)
		var n_lib: int = g["liberties"].size()
		for sid in g["stones"]:
			seen[sid] = true
			canvas.lib_counts[sid] = n_lib

func _render_log() -> void:
	for c in _log_box.get_children():
		c.queue_free()
	if game.log.is_empty():
		_log_box.add_child(UiKit.mk_muted("还没有落子。在棋盘上点第一手，或直接虚着。", 12))
		return
	for e in game.log:
		var row := UiKit.mk_hbox(6)
		if e.get("type", "") == "pass":
			row.add_child(UiKit.mk_label("·", 13, UiKit.MUTED))
			row.add_child(UiKit.mk_muted("虚着", 12))
		else:
			row.add_child(UiKit.mk_label("●", 13, UiKit.STONE_BLACK if e["color"] == 1 else UiKit.STONE_WHITE))
			var lbl = e.get("label")
			if lbl == null:
				lbl = _label_of(e["x"])
			row.add_child(UiKit.mk_label(str(lbl), 13, UiKit.INK))
			if e.get("captured", 0) > 0:
				row.add_child(UiKit.mk_label("提 " + str(e["captured"]), 12, UiKit.GOLD))
		_log_box.add_child(row)

func _label_of(id: int) -> String:
	if id >= 0 and id < geom["points"].size():
		return geom["points"][id]["label"]
	return "—"

func _render_stats() -> void:
	var s := game.summary()
	if play_mode == MODE_GOMOKU:
		# 五子棋只看手数、黑白子与虚着；提子 / 填盘率 / 棋团 / 单子 / 平均气都是围棋指标
		_stat_label.text = "\n".join([
			"手数：" + str(s["moves"]) + "　虚着：" + str(s["passes"]),
			"黑子 / 白子：" + str(s["black"]) + " / " + str(s["white"]),
			"结果：" + s["result"],
		])
		return
	var seen := {}
	var groups := 0
	var singles := 0
	var libs: Array = []
	for i in range(game.board.size()):
		if game.board[i] == BoardGame.EMPTY or seen.has(i):
			continue
		var g := game.group_at(i)
		for sid in g["stones"]:
			seen[sid] = true
		groups += 1
		if g["stones"].size() == 1:
			singles += 1
		libs.append(g["liberties"].size())
	var fill := float(s["black"] + s["white"]) / float(geom["n"]) * 100.0
	var avg_lib := 0.0
	if not libs.is_empty():
		for v in libs:
			avg_lib += v
		avg_lib /= libs.size()
	var lines := [
		"手数：" + str(s["moves"]) + "　虚着：" + str(s["passes"]),
		"黑子 / 白子：" + str(s["black"]) + " / " + str(s["white"]),
		"提子（黑/白）：" + str(s["caps"][1]) + " / " + str(s["caps"][2]),
		"填盘率：" + ("%.1f" % fill) + "%",
		"棋团数：" + str(groups) + " · 单子：" + str(singles),
		"平均气：" + ("%.2f" % avg_lib),
		"结果：" + s["result"],
	]
	_stat_label.text = "\n".join(lines)
