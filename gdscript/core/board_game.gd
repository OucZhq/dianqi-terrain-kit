## 纯棋盘规则引擎（移植自 自定义棋盘_demo_v1.0 Game 类）
## 围棋：气 / 提子 / 自杀 / 回提(劫) / 虚着 / 悔棋 / 统计；不含地形
## 五子棋：复用同一套棋盘、轮换、虚着与悔棋，不提子、不判自杀、不判劫，也不做终局判定（胜负人工）
class_name BoardGame
extends RefCounted

const EMPTY := 0
const BLACK := 1
const WHITE := 2

const RULESET_GO := "go"
const RULESET_GOMOKU := "gomoku"

var board: Array = []
var adj: Array = []
var ruleset := RULESET_GO
var turn := BLACK
var caps := {BLACK: 0, WHITE: 0}
var passes := 0
var ended := false
var ko_baseline: Array = []
var ko_hash := ""
var move_no := 0
var log: Array = []
var undo_stack: Array = []
var last_move = null
var started_at := ""
var ended_at := ""
var stats := {
	"illegal": {"terrain": 0, "occupied": 0, "ko": 0, "suicide": 0, "out": 0},
	"captures": 0, "suicides": 0, "ko_blocked": 0, "illegal_moves": 0,
}

func _init(board: Dictionary, rules := RULESET_GO) -> void:
	self.adj = board["adj"]
	self.ruleset = rules if rules == RULESET_GOMOKU else RULESET_GO
	self.board = []
	for i in range(board["points"].size()):
		self.board.append(EMPTY)
	self.started_at = Time.get_datetime_string_from_system()
	self.ko_baseline = self.board.duplicate()
	self.ko_hash = hash_board(self.ko_baseline)

func is_gomoku() -> bool:
	return ruleset == RULESET_GOMOKU

static func other(color: int) -> int:
	return 3 - color

func group_at(id: int, arr: Array = []) -> Dictionary:
	var color: int = board[id]
	if color == EMPTY:
		return {"stones": [], "liberties": []}
	var visited := {}
	var liberties := {}
	var stack: Array = [id]
	visited[id] = true
	while not stack.is_empty():
		var v: int = stack.pop_back()
		arr.append(v)
		for n in adj[v]:
			if board[n] == color:
				if not visited.has(n):
					visited[n] = true
					stack.append(n)
			elif board[n] == EMPTY:
				liberties[n] = true
	return {"stones": arr, "liberties": liberties.keys()}

func analyze(id: int) -> Dictionary:
	if board[id] == EMPTY:
		return {}
	var g := group_at(id)
	var minLib := INF
	var maxLib := -INF
	for s in g["stones"]:
		var gg := group_at(s)
		minLib = mini(minLib, gg["liberties"].size())
		maxLib = maxi(maxLib, gg["liberties"].size())
	return {
		"color": board[id], "size": g["stones"].size(),
		"liberties": g["liberties"].size(), "min_lib": minLib, "max_lib": maxLib,
	}

func snapshot() -> Dictionary:
	return {
		"board": board.duplicate(), "turn": turn, "caps": caps.duplicate(),
		"passes": passes, "ko_baseline": ko_baseline.duplicate(),
		"ko_hash": ko_hash, "move_no": move_no, "log": log.duplicate(true),
		"last_move": last_move, "stats": stats.duplicate(true),
	}

func restore(s: Dictionary) -> void:
	board = s["board"].duplicate()
	turn = s["turn"]
	caps = s["caps"].duplicate()
	passes = s["passes"]
	ko_baseline = s["ko_baseline"].duplicate()
	ko_hash = s["ko_hash"]
	move_no = s["move_no"]
	log = s["log"].duplicate(true)
	last_move = s["last_move"]
	stats = s["stats"].duplicate(true)
	ended = false

func note_illegal(stage: String, msg: String, board_state: Array = []) -> Dictionary:
	if stats["illegal"].has(stage):
		stats["illegal"][stage] += 1
	stats["illegal_moves"] += 1
	return {"ok": false, "stage": stage, "msg": msg, "board": board_state}

func play_at(id: int) -> Dictionary:
	if ended:
		return note_illegal("ended", "对局已结束")
	if id < 0 or id >= board.size():
		stats["illegal"]["out"] += 1
		stats["illegal_moves"] += 1
		return {"ok": false, "stage": "out", "msg": "盘外"}
	if board[id] != EMPTY:
		return note_illegal("occupied", "已有棋子", board)
	# 地形环节：纯盘玩法为空实现（地形玩法走 TerrainGame）
	var snap := snapshot()
	undo_stack.append(snap)
	board[id] = turn
	var captured: Array = []
	if not is_gomoku():
		# 围棋：提子 → 自杀校验 → 回提（劫）
		for n in adj[id]:
			if board[n] == other(turn):
				var g := group_at(n)
				if g["liberties"].is_empty():
					for s in g["stones"]:
						if not captured.has(s):
							captured.append(s)
		for s in captured:
			board[s] = EMPTY
		# 自杀校验：提完后按新盘面重算气
		var own := group_at(id)
		if own["liberties"].is_empty():
			restore(snap)
			undo_stack.pop_back()
			stats["suicides"] += 1
			return note_illegal("suicide", "禁自杀：落子后己方无气", board)
		# 回提（劫）
		if boards_equal(board, ko_baseline):
			restore(snap)
			undo_stack.pop_back()
			stats["ko_blocked"] += 1
			return note_illegal("ko", "回提被禁止（劫）", board)
		caps[turn] += captured.size()
		stats["captures"] += captured.size()
		ko_baseline = snap["board"].duplicate()
		ko_hash = hash_board(snap["board"])
	# 生效：五子棋只落子，不提子、不判自杀、不判劫，也没有终局
	passes = 0
	move_no += 1
	var rec := {
		"no": move_no, "color": turn, "x": id, "label": null,
		"captured": captured.size(), "type": "stone",
	}
	last_move = {"x": id, "color": turn, "captured": captured.size()}
	log.append(rec)
	turn = other(turn)
	return {"ok": true, "captured": captured.size(), "board": board.duplicate(), "move": rec}

func probe(id: int) -> Dictionary:
	if ended:
		return {"ok": false, "stage": "ended"}
	if id < 0 or id >= board.size():
		return {"ok": false, "stage": "out"}
	if board[id] != EMPTY:
		return {"ok": false, "stage": "occupied"}
	if is_gomoku():
		# 五子棋只看空点，不提子、不判自杀、不判劫
		return {"ok": true, "captured": 0}
	var saved := board.duplicate()
	board[id] = turn
	var captured: Array = []
	for n in adj[id]:
		if board[n] == other(turn):
			var g := group_at(n)
			if g["liberties"].is_empty():
				for s in g["stones"]:
					if not captured.has(s):
						captured.append(s)
	for s in captured:
		board[s] = EMPTY
	var own := group_at(id)
	var stage := ""
	if own["liberties"].is_empty():
		stage = "suicide"
	elif boards_equal(board, ko_baseline):
		stage = "ko"
	board = saved
	if stage == "":
		return {"ok": true, "captured": captured.size()}
	return {"ok": false, "stage": stage}

func do_pass() -> Dictionary:
	if ended:
		return {"ok": false, "msg": "对局已结束"}
	# 虚着也要进悔棋栈：否则虚着后点悔棋会把对手上一手一起撤掉
	undo_stack.append(snapshot())
	passes += 1
	log.append({"no": move_no + 1, "color": turn, "type": "pass", "captured": 0})
	turn = other(turn)
	if passes >= 2 and not is_gomoku():
		ended = true
		ended_at = Time.get_datetime_string_from_system()
	return {"ok": true, "passes": passes, "board": board.duplicate()}

func undo() -> Dictionary:
	if undo_stack.is_empty():
		return {"ok": false, "msg": "没有可悔的棋"}
	var snap: Dictionary = undo_stack.pop_back()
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

func summary() -> Dictionary:
	var b := 0
	var w := 0
	for v in board:
		if v == BLACK:
			b += 1
		elif v == WHITE:
			w += 1
	var result_text := "对局进行中"
	if is_gomoku():
		result_text = "对局进行中（胜负人工）"
	elif ended:
		result_text = "双虚着终局，未计分"
	return {
		"turn": turn, "moves": move_no, "black": b, "white": w,
		"caps": caps.duplicate(), "passes": passes, "ended": ended,
		"result": result_text,
	}

## 围棋劫点提示：当前落子方的哪些空点会立即回到劫基准盘面；五子棋没有劫
func find_ko_points() -> Array:
	if is_gomoku() or ended or ko_baseline.is_empty():
		return []
	if ko_baseline.size() != board.size():
		return _find_ko_points_full()
	var added := 0
	var removed := 0
	var cand := -1
	for i in range(board.size()):
		var b: int = int(ko_baseline[i])
		var c: int = int(board[i])
		if b == c:
			continue
		if b == EMPTY:
			added += 1
		elif c == EMPTY:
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
	var saved := board.duplicate()
	board[cand] = turn
	var captured: Array = []
	for nb in adj[cand]:
		if board[nb] == other(turn):
			var g := group_at(nb)
			if g["liberties"].is_empty():
				for s in g["stones"]:
					if not captured.has(s):
						captured.append(s)
	for s in captured:
		board[s] = EMPTY
	var own := group_at(cand)
	var is_ko: bool = not own["liberties"].is_empty() and boards_equal(board, ko_baseline)
	board = saved
	if is_ko:
		return [{"index": cand}]
	return []

## 兜底：ko_baseline 不是“上一手之前”的异常局面（旧导入 / 手工构造）仍按原全盘扫描。
func _find_ko_points_full() -> Array:
	var out: Array = []
	for i in range(board.size()):
		if board[i] != EMPTY:
			continue
		var saved := board.duplicate()
		board[i] = turn
		var captured: Array = []
		for n in adj[i]:
			if board[n] == other(turn):
				var g := group_at(n)
				if g["liberties"].is_empty():
					for s in g["stones"]:
						if not captured.has(s):
							captured.append(s)
		for s in captured:
			board[s] = EMPTY
		var own := group_at(i)
		var is_ko: bool = not own["liberties"].is_empty() and boards_equal(board, ko_baseline)
		board = saved
		if is_ko:
			out.append({"index": i})
	return out

func hash_board(b: Array) -> String:
	return join_arr(b, ",")

static func boards_equal(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if a[i] != b[i]:
			return false
	return true

static func join_arr(arr: Array, sep: String) -> String:
	var parts := PackedStringArray()
	parts.resize(arr.size())
	for i in range(arr.size()):
		parts[i] = str(arr[i])
	return sep.join(parts)

static func mini(a: float, b: float) -> float:
	return min(a, b)

static func maxi(a: float, b: float) -> float:
	return max(a, b)
