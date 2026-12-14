## 分享码：把模板 / 布阵 / 实战压成一段可粘贴的短文本
## 结构：DQ1 + 类型字母 + 压缩方式 + “.” + base64url
##   类型：T 单个模板 / L 模板集 / S 布阵 / G 实战
##   方式：z = DEFLATE（zlib 格式，浏览器 DecompressionStream('deflate') 可解） / p = 原始 JSON
## 载荷格式与 JSON 文件完全一致，解码后直接复用 TerrainIO 的 parse_* 校验。
class_name ShareCode
extends RefCounted

const PREFIX := "DQ1"
const SEP := "."
const METHOD_PLAIN := "p"
const METHOD_DEFLATE := "z"
## 解码上限：防止有人贴一段压缩炸弹把内存撑爆。
const MAX_DECODED_BYTES := 4 * 1024 * 1024
## 代码超过这个长度就不建议发在聊天框里，但仍然可用。
const COMFORT_LENGTH := 3000

const KIND_CHARS := {
	TerrainIO.KIND_TEMPLATE: "T",
	TerrainIO.KIND_TEMPLATE_SET: "L",
	TerrainIO.KIND_SETUP: "S",
	TerrainIO.KIND_GAME: "G",
}
const CHAR_KINDS := {
	"T": TerrainIO.KIND_TEMPLATE,
	"L": TerrainIO.KIND_TEMPLATE_SET,
	"S": TerrainIO.KIND_SETUP,
	"G": TerrainIO.KIND_GAME,
}

# ---------------- 编码 ----------------

## payload 必须是 TerrainIO.*_payload() 产出的字典。
## 返回 {ok, code, error, kind, chars, bytes, compressed}
static func encode(payload: Dictionary) -> Dictionary:
	if typeof(payload) != TYPE_DICTIONARY:
		return _err("没有可分享的内容。")
	var kind := TerrainIO.detect_kind(payload)
	if kind == "" or not KIND_CHARS.has(kind):
		return _err("这份内容缺少类型标记，无法生成分享码。")
	var slim := _slim(payload)
	var json := JSON.stringify(slim)
	var raw := json.to_utf8_buffer()
	if raw.is_empty():
		return _err("内容为空，无法生成分享码。")
	var packed := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	var use_deflate := packed.size() + 8 < raw.size()
	var bytes: PackedByteArray = packed if use_deflate else raw
	var method := METHOD_DEFLATE if use_deflate else METHOD_PLAIN
	var code := PREFIX + str(KIND_CHARS[kind]) + method + SEP + _b64url_encode(bytes)
	return {
		"ok": true, "code": code, "kind": kind,
		"chars": code.length(), "bytes": raw.size(), "compressed": bytes.size(),
		"method": method,
	}

## 去掉与“分享”无关的字段，让码短一点；解析端对这些字段都有兜底。
static func _slim(payload: Dictionary) -> Dictionary:
	var p: Dictionary = payload.duplicate(true)
	p.erase("exportedAt")
	var kind := TerrainIO.detect_kind(p)
	match kind:
		TerrainIO.KIND_TEMPLATE:
			p["template"] = _slim_template(p.get("template", {}), true)
		TerrainIO.KIND_TEMPLATE_SET:
			var arr: Array = []
			for t in p.get("templates", []):
				if typeof(t) == TYPE_DICTIONARY:
					arr.append(_slim_template(t, false))
			p["templates"] = arr
		TerrainIO.KIND_SETUP, TerrainIO.KIND_GAME:
			var tpls: Array = []
			for t in p.get("templates", []):
				if typeof(t) == TYPE_DICTIONARY:
					tpls.append(_slim_template(t, false))
			p["templates"] = tpls
	var st = p.get("state", null)
	if typeof(st) == TYPE_DICTIONARY:
		st.erase("stats")
		if typeof(st.get("lastMove", null)) != TYPE_DICTIONARY:
			st.erase("lastMove")
		if typeof(st.get("board", null)) == TYPE_ARRAY:
			st["boardStr"] = _pack_board(st["board"])
			st.erase("board")
		if typeof(st.get("baseline", null)) == TYPE_ARRAY:
			st["baselineStr"] = _pack_board(st["baseline"])
			st.erase("baseline")
	return p

## 盘面压成 "0/1/2" 字符串（2 代表白 -1），比 JSON 数字数组短一半。
static func _pack_board(arr: Array) -> String:
	var out := ""
	for v in arr:
		var iv := int(v)
		out += "2" if iv == TerrainCore.WHITE else ("1" if iv == TerrainCore.BLACK else "0")
	return out

static func _unpack_board(s: String) -> Array:
	var out: Array = []
	for i in range(s.length()):
		var ch := s[i]
		out.append(TerrainCore.WHITE if ch == "2" else (TerrainCore.BLACK if ch == "1" else TerrainCore.EMPTY))
	return out

## 解码后把分享用的紧凑字段还原成 TerrainIO 认识的格式。
static func _expand(payload: Dictionary) -> void:
	var st = payload.get("state", null)
	if typeof(st) != TYPE_DICTIONARY:
		return
	if typeof(st.get("board", null)) != TYPE_ARRAY and typeof(st.get("boardStr", null)) == TYPE_STRING:
		st["board"] = _unpack_board(str(st["boardStr"]))
	if typeof(st.get("baseline", null)) != TYPE_ARRAY and typeof(st.get("baselineStr", null)) == TYPE_STRING:
		st["baseline"] = _unpack_board(str(st["baselineStr"]))
	st.erase("boardStr")
	st.erase("baselineStr")

## 只保留归一化时不会被补回来的字段；默认值全部省略，解码后由 TerrainCore 还原。
## keep_note：只有单独分享一个模板时保留说明，布阵 / 实战 / 模板集里省掉，避免十份说明把码撑长。
static func _slim_template(t: Dictionary, keep_note: bool) -> Dictionary:
	var c: Dictionary = t.duplicate(true)
	for k in ["builtin", "createdAt", "updatedAt"]:
		c.erase(k)
	var attrs = c.get("attrs", null)
	if typeof(attrs) == TYPE_DICTIONARY:
		if not bool(attrs.get("permanentForbidden", false)) \
				and bool(attrs.get("suppliesQi", true)) \
				and int(attrs.get("vision", 0)) == 0 \
				and int(attrs.get("spread", 1)) == 1 \
				and int(attrs.get("neighborSurcharge", 0)) == 0:
			c.erase("attrs")
	var rv = c.get("reverse", null)
	if typeof(rv) == TYPE_DICTIONARY:
		if not bool(rv.get("enabled", false)) and str(rv.get("centerState", "none")) == "none":
			c.erase("reverse")
	if str(c.get("pointCombine", "OR")) == "OR":
		c.erase("pointCombine")
	if str(c.get("rayGroupCombine", "OR")) == "OR":
		c.erase("rayGroupCombine")
	if str(c.get("conditionMode", "allow")) == "allow":
		c.erase("conditionMode")
	if str(c.get("color2", c.get("color", ""))) == str(c.get("color", "")):
		c.erase("color2")
	if not keep_note or str(c.get("note", "")) == "":
		c.erase("note")
	var reverse_points := str(c.get("controlMode", "none")) == "centerToPoint"
	var pts: Array = []
	for p in c.get("points", []):
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var pp: Dictionary = p.duplicate(true)
		if reverse_points:
			if str(pp.get("result", "own")) == "own":
				pp.erase("result")
		else:
			if str(pp.get("need", "empty")) == "empty":
				pp.erase("need")
		pts.append(pp)
	if pts.is_empty():
		c.erase("points")
	else:
		c["points"] = pts
	var rays: Array = []
	for r in c.get("rays", []):
		if typeof(r) != TYPE_DICTIONARY:
			continue
		var rr: Dictionary = r.duplicate(true)
		var cut = rr.get("cut", null)
		if typeof(cut) == TYPE_DICTIONARY:
			if str(cut.get("type", "none")) == "none" and int(cut.get("ordinal", 1)) == 1 and not bool(cut.get("include", false)):
				rr.erase("cut")
		if typeof(rr.get("conditions", [])) == TYPE_ARRAY and rr["conditions"].is_empty():
			rr.erase("conditions")
		if str(rr.get("conditionCombine", "OR")) == "OR":
			rr.erase("conditionCombine")
		rays.append(rr)
	if rays.is_empty():
		c.erase("rays")
	else:
		c["rays"] = rays
	return c

# ---------------- 解码 ----------------

## 接受：纯分享码 / 带空白的分享码 / 含 #code= 或 ?code= 的链接 / 前后有其他文字。
## 返回 {ok, data, kind, error, chars}
static func decode(text: String) -> Dictionary:
	var code := extract(text)
	if code == "":
		return _err("没有找到分享码。")
	if not code.to_upper().begins_with(PREFIX):
		return _err("这不是点棋分享码（应以 " + PREFIX + " 开头）。")
	if code.length() < 7:
		return _err("分享码不完整，可能复制时少了一段。")
	var kind_char := code.substr(3, 1).to_upper()
	var method := code.substr(4, 1)
	var kind := str(CHAR_KINDS.get(kind_char, ""))
	if kind == "":
		return _err("分享码类型无法识别（" + kind_char + "）。")
	if method != METHOD_DEFLATE and method != METHOD_PLAIN:
		return _err("分享码的压缩方式无法识别（" + method + "）。")
	if code.substr(5, 1) != SEP:
		return _err("分享码格式不正确，缺少分隔符。")
	var body := code.substr(6).strip_edges()
	if body == "":
		return _err("分享码内容为空。")
	var bytes := _b64url_decode(body)
	if bytes.is_empty():
		return _err("分享码里的字符不完整，可能复制时断了。")
	var raw := bytes
	if method == METHOD_DEFLATE:
		# zlib 头固定以 0x78 开头；先挡一层，避免把半截码送进解压器刷错误日志
		if bytes.size() < 8 or int(bytes[0]) != 0x78:
			return _err("分享码的压缩数据不完整，可能复制时少了一段。")
		raw = bytes.decompress(MAX_DECODED_BYTES, FileAccess.COMPRESSION_DEFLATE)
		if raw.is_empty():
			return _err("分享码解压失败，可能复制时少了一段。")
	var json := raw.get_string_from_utf8()
	if json == "":
		return _err("分享码内容不是有效的文本。")
	var parsed = JSON.parse_string(json)
	if typeof(parsed) != TYPE_DICTIONARY:
		return _err("分享码内容已损坏，无法还原。")
	_expand(parsed)
	var actual := TerrainIO.detect_kind(parsed)
	if actual == "":
		return _err("分享码里缺少类型标记。")
	if actual != kind:
		return _err("分享码类型不一致（标记为" + kind + "，内容却是" + actual + "）。")
	return {"ok": true, "data": parsed, "kind": actual, "chars": code.length()}

## 从一段文字里抠出第一个 DQ1 开头的码；支持链接里的 #code= / ?code=。
static func extract(text: String) -> String:
	var s := text.strip_edges()
	if s == "":
		return ""
	# 先处理链接参数，避免把整条 URL 当成码
	for key in ["#code=", "?code=", "&code="]:
		var at := s.find(key)
		if at >= 0:
			s = s.substr(at + key.length())
			break
	# 去掉空白与引号（聊天软件常带换行）
	var cleaned := ""
	for i in range(s.length()):
		var ch := s[i]
		if ch == " " or ch == "\n" or ch == "\r" or ch == "\t" or ch == "\"" or ch == "'":
			continue
		cleaned += ch
	var at2 := cleaned.find(PREFIX)
	if at2 < 0:
		var lower := cleaned.to_upper().find(PREFIX)
		if lower < 0:
			return ""
		at2 = lower
	cleaned = cleaned.substr(at2)
	# 允许码后面跟标点 / 中文，遇到第一个非 base64url 字符就截断
	var out := ""
	for i in range(cleaned.length()):
		var ch := cleaned[i]
		if _is_b64url_char(ch) or ch == SEP:
			out += ch
		elif i > 0:
			break
	return out

static func _is_b64url_char(ch: String) -> bool:
	if ch >= "A" and ch <= "Z":
		return true
	if ch >= "a" and ch <= "z":
		return true
	if ch >= "0" and ch <= "9":
		return true
	return ch == "-" or ch == "_"

# ---------------- 工具 ----------------

static func make_url(base_url: String, code: String) -> String:
	var base := base_url.strip_edges()
	var cut := base.find("#")
	if cut >= 0:
		base = base.substr(0, cut)
	return base + "#code=" + code

static func kind_label(kind: String) -> String:
	return TerrainIO.kind_label(kind)

static func is_comfortable(code: String) -> bool:
	return code.length() <= COMFORT_LENGTH

static func _b64url_encode(bytes: PackedByteArray) -> String:
	var s := Marshalls.raw_to_base64(bytes)
	s = s.replace("+", "-").replace("/", "_")
	while s.ends_with("="):
		s = s.substr(0, s.length() - 1)
	return s

static func _b64url_decode(body: String) -> PackedByteArray:
	for i in range(body.length()):
		if not _is_b64url_char(body[i]):
			return PackedByteArray()
	var s := body.replace("-", "+").replace("_", "/")
	var pad := (4 - s.length() % 4) % 4
	if pad > 0:
		s += "=".repeat(pad)
	return Marshalls.base64_to_raw(s)

static func _err(msg: String) -> Dictionary:
	return {"ok": false, "error": msg}
