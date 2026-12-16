## 토큰 사용 보고 (SETUP, 2026-11-16 도입). Claude Code 세션 기록(JSONL)을 읽어 하루치 토큰 사용을 요약한다.
## 하루 일지(/journal)의 '토큰 절약 검토'가 근거 수치로 쓴다. 게임과 무관한 도구이고 판정은 하지 않는다.
## 보통은 tools/token-report.sh로 실행한다(세션 기록 폴더를 찾아 준다).
##   godot --headless --path . --script res://tools/token_report.gd -- --dir=<기록 폴더> [--date=YYYY-MM-DD] [--tz=+540] [--top=8]
## 옵션(`--` 뒤):
##   --dir=<폴더>       필수. ~/.claude/projects/<이 저장소> 폴더. <세션>.jsonl과 <세션>/subagents/*.jsonl을 읽는다.
##   --date=YYYY-MM-DD  현지 날짜. 기본 어제.
##   --tz=+540          현지 시간대(분). 기본은 이 기기 설정.
##   --top=8            큰 도구 결과·세션 목록 줄 수.
## 출력은 한국어 몇십 줄(토큰은 천 단위 k, 글자 수는 천 글자 kc). 기록이 없으면 '기록 없음' 한 줄. 인자 오류면 종료 코드 2.
## 같은 API 호출이 여러 줄(생각·도구 호출)로 나뉘어 저장되므로 requestId로 한 번만 센다.
extends SceneTree

const TARGET_KEYS: Array[String] = ["file_path", "command", "pattern", "url", "view_url", "query", "collection", "skill", "subagent_type", "id"]

var _dir: String = ""
var _date: String = ""
var _tz_min: int = 0
var _top: int = 8

## sid → {label, first, calls, inp, cr, cw, out, first_ctx, max_ctx, sub_files, sub_calls, sub_cr, sub_cw, sub_out}
var _sessions: Dictionary = {}
## 도구 이름 → {count, chars}
var _tools: Dictionary = {}
## [{chars, name, target, sid}]
var _big: Array[Dictionary] = []


func _initialize() -> void:
	var err: String = _parse_args(OS.get_cmdline_user_args())
	if err != "":
		print("token_report: " + err)
		quit(2)
		return
	var day_start: int = Time.get_unix_time_from_datetime_string(_date + "T00:00:00") - _tz_min * 60
	var files: Array[String] = _collect_files(day_start)
	for path: String in files:
		_read_file(path)
	_print_report()
	quit(0)


func _parse_args(args: PackedStringArray) -> String:
	var tz: Dictionary = Time.get_time_zone_from_system()
	_tz_min = int(tz.get("bias", 0))
	for a: String in args:
		if a.begins_with("--dir="):
			_dir = a.substr(6)
		elif a.begins_with("--date="):
			_date = a.substr(7)
		elif a.begins_with("--tz="):
			_tz_min = int(a.substr(5))
		elif a.begins_with("--top="):
			_top = maxi(1, int(a.substr(6)))
		else:
			return "모르는 옵션 " + a
	if _dir == "" or not DirAccess.dir_exists_absolute(_dir):
		return "--dir 폴더가 없음: " + _dir
	if _date == "":
		var now_local: int = int(Time.get_unix_time_from_system()) + _tz_min * 60
		_date = Time.get_date_string_from_unix_time(now_local - 86400)
	if _date.length() != 10:
		return "--date 형식은 YYYY-MM-DD"
	return ""


## 그날 이후에 고친 파일만 읽는다(그 전 파일에는 그날 기록이 있을 수 없다).
func _collect_files(day_start: int) -> Array[String]:
	var out: Array[String] = []
	for f: String in DirAccess.get_files_at(_dir):
		var p: String = _dir.path_join(f)
		if f.ends_with(".jsonl") and FileAccess.get_modified_time(p) >= day_start:
			out.append(p)
	for d: String in DirAccess.get_directories_at(_dir):
		var sub: String = _dir.path_join(d).path_join("subagents")
		if not DirAccess.dir_exists_absolute(sub):
			continue
		for f: String in DirAccess.get_files_at(sub):
			var p: String = sub.path_join(f)
			if f.ends_with(".jsonl") and FileAccess.get_modified_time(p) >= day_start:
				out.append(p)
	return out


func _read_file(path: String) -> void:
	var is_sub: bool = path.get_base_dir().get_file() == "subagents"
	var sid: String = path.get_base_dir().get_base_dir().get_file() if is_sub else path.get_file().get_basename()
	var fa: FileAccess = FileAccess.open(path, FileAccess.READ)
	if fa == null:
		return
	var seen: Dictionary = {}
	## tool_use id → [이름, 대상]
	var uses: Dictionary = {}
	var touched: bool = false
	while not fa.eof_reached():
		var line: String = fa.get_line()
		if line.length() < 2:
			continue
		var v: Variant = JSON.parse_string(line)
		if typeof(v) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = v as Dictionary
		var ts: String = str(e.get("timestamp", ""))
		if ts.length() < 19:
			continue
		var unix: int = Time.get_unix_time_from_datetime_string(ts.substr(0, 19)) + _tz_min * 60
		if Time.get_date_string_from_unix_time(unix) != _date:
			continue
		var s: Dictionary = _session(sid, Time.get_time_string_from_unix_time(unix).substr(0, 5))
		var kind: String = str(e.get("type", ""))
		var msg: Dictionary = e.get("message", {}) as Dictionary if typeof(e.get("message")) == TYPE_DICTIONARY else {}
		if kind == "assistant":
			touched = true
			_note_uses(msg, uses)
			var rid: String = str(e.get("requestId", ""))
			if rid != "" and seen.has(rid):
				continue
			seen[rid] = true
			_add_usage(s, msg.get("usage", {}) as Dictionary if typeof(msg.get("usage")) == TYPE_DICTIONARY else {}, is_sub)
		elif kind == "user":
			if not is_sub and str(s["label"]) == "" and typeof(msg.get("content")) == TYPE_STRING and not bool(e.get("isMeta", false)):
				s["label"] = _label(str(msg["content"]))
			if typeof(msg.get("content")) == TYPE_ARRAY:
				_note_results(msg["content"] as Array, uses, sid)
	if is_sub and touched:
		_sessions[sid]["sub_files"] = int(_sessions[sid]["sub_files"]) + 1


func _session(sid: String, hhmm: String) -> Dictionary:
	if not _sessions.has(sid):
		_sessions[sid] = {
			"label": "", "first": hhmm, "calls": 0, "inp": 0, "cr": 0, "cw": 0, "out": 0, "first_ctx": 0, "max_ctx": 0,
			"sub_files": 0, "sub_calls": 0, "sub_cr": 0, "sub_cw": 0, "sub_out": 0,
		}
	var s: Dictionary = _sessions[sid]
	if hhmm < str(s["first"]):
		s["first"] = hhmm
	return s


func _add_usage(s: Dictionary, u: Dictionary, is_sub: bool) -> void:
	var inp: int = int(u.get("input_tokens", 0))
	var cr: int = int(u.get("cache_read_input_tokens", 0))
	var cw: int = int(u.get("cache_creation_input_tokens", 0))
	var out: int = int(u.get("output_tokens", 0))
	if is_sub:
		s["sub_calls"] = int(s["sub_calls"]) + 1
		s["sub_cr"] = int(s["sub_cr"]) + cr + inp
		s["sub_cw"] = int(s["sub_cw"]) + cw
		s["sub_out"] = int(s["sub_out"]) + out
		return
	var ctx: int = inp + cr + cw
	s["calls"] = int(s["calls"]) + 1
	s["inp"] = int(s["inp"]) + inp
	s["cr"] = int(s["cr"]) + cr
	s["cw"] = int(s["cw"]) + cw
	s["out"] = int(s["out"]) + out
	if int(s["first_ctx"]) == 0:
		s["first_ctx"] = ctx
	s["max_ctx"] = maxi(int(s["max_ctx"]), ctx)


func _note_uses(msg: Dictionary, uses: Dictionary) -> void:
	if typeof(msg.get("content")) != TYPE_ARRAY:
		return
	for c: Variant in msg["content"] as Array:
		if typeof(c) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = c as Dictionary
		if str(item.get("type", "")) != "tool_use":
			continue
		var target: String = ""
		var input: Dictionary = item.get("input", {}) as Dictionary if typeof(item.get("input")) == TYPE_DICTIONARY else {}
		for k: String in TARGET_KEYS:
			if input.has(k):
				target = str(input[k]).replace("\n", " ").substr(0, 50)
				break
		uses[str(item.get("id", ""))] = [str(item.get("name", "?")), target]


func _note_results(content: Array, uses: Dictionary, sid: String) -> void:
	for c: Variant in content:
		if typeof(c) != TYPE_DICTIONARY:
			continue
		var item: Dictionary = c as Dictionary
		if str(item.get("type", "")) != "tool_result":
			continue
		var chars: int = _text_len(item.get("content"))
		var use: Array = uses.get(str(item.get("tool_use_id", "")), ["?", ""]) as Array
		var name: String = str(use[0])
		if not _tools.has(name):
			_tools[name] = {"count": 0, "chars": 0}
		_tools[name]["count"] = int(_tools[name]["count"]) + 1
		_tools[name]["chars"] = int(_tools[name]["chars"]) + chars
		_big.append({"chars": chars, "name": name, "target": str(use[1]), "sid": sid})
		if _big.size() > _top * 4:
			_big.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["chars"]) > int(b["chars"]))
			_big.resize(_top)


func _text_len(v: Variant) -> int:
	if typeof(v) == TYPE_STRING:
		return str(v).length()
	var n: int = 0
	if typeof(v) == TYPE_ARRAY:
		for c: Variant in v as Array:
			if typeof(c) == TYPE_DICTIONARY and (c as Dictionary).has("text"):
				n += str((c as Dictionary)["text"]).length()
	return n


## 첫 사용자 입력에서 슬래시 명령(`<command-name>`·`<command-args>`)이나 앞 30자를 뽑는다.
func _label(text: String) -> String:
	var name: String = _between(text, "<command-name>", "</command-name>")
	if name != "":
		return (name + " " + _between(text, "<command-args>", "</command-args>")).strip_edges()
	return text.replace("\n", " ").strip_edges().substr(0, 30)


func _between(text: String, a: String, b: String) -> String:
	var i: int = text.find(a)
	if i < 0:
		return ""
	var j: int = text.find(b, i + a.length())
	return text.substr(i + a.length(), j - i - a.length()) if j > 0 else ""


func _group(label: String) -> String:
	for g: String in ["/next auto chain", "/next auto", "/next spec", "/next", "/journal"]:
		if label.begins_with(g):
			return g
	return "기타(직접 입력)"


func _k(n: int) -> String:
	return str(snappedf(n / 1000.0, 0.1)) + "k"


func _print_report() -> void:
	if _sessions.is_empty():
		print("토큰 보고 %s: 기록 없음" % _date)
		return
	var ids: Array = _sessions.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		return int(_sessions[a]["cr"]) + int(_sessions[a]["sub_cr"]) > int(_sessions[b]["cr"]) + int(_sessions[b]["sub_cr"]))
	var tot: Dictionary = {"cr": 0, "cw": 0, "out": 0, "subs": 0}
	var groups: Dictionary = {}
	for sid: String in ids:
		var s: Dictionary = _sessions[sid]
		tot["cr"] = int(tot["cr"]) + int(s["cr"]) + int(s["inp"]) + int(s["sub_cr"])
		tot["cw"] = int(tot["cw"]) + int(s["cw"]) + int(s["sub_cw"])
		tot["out"] = int(tot["out"]) + int(s["out"]) + int(s["sub_out"])
		tot["subs"] = int(tot["subs"]) + int(s["sub_files"])
		var g: String = _group(str(s["label"]))
		if not groups.has(g):
			groups[g] = {"n": 0, "cr": 0, "calls": 0, "first": 0}
		groups[g]["n"] = int(groups[g]["n"]) + 1
		groups[g]["cr"] = int(groups[g]["cr"]) + int(s["cr"]) + int(s["inp"]) + int(s["sub_cr"])
		groups[g]["calls"] = int(groups[g]["calls"]) + int(s["calls"])
		groups[g]["first"] = int(groups[g]["first"]) + int(s["first_ctx"])
	print("토큰 보고 %s — 세션 %d개, 하위 에이전트 %d개" % [_date, ids.size(), int(tot["subs"])])
	print("합계: 캐시 읽기(입력 포함) %s / 캐시 쓰기 %s / 출력 %s" % [_k(int(tot["cr"])), _k(int(tot["cw"])), _k(int(tot["out"]))])
	print("묶음별 (첫 명령 기준): 세션 수 · 읽기 합 · 세션당 호출 · 평균 시작 맥락")
	for g: String in groups.keys():
		var d: Dictionary = groups[g]
		var n: int = int(d["n"])
		print("  %s: %d · %s · %d · %s" % [g, n, _k(int(d["cr"])), int(d["calls"]) / n, _k(int(d["first"]) / n)])
	print("세션별 (읽기 큰 순 %d): 시작 시각 · 첫 명령 | 호출 · 시작/최대 맥락 · 읽기/쓰기/출력 | 하위 에이전트" % mini(_top, ids.size()))
	for i: int in mini(_top, ids.size()):
		var s: Dictionary = _sessions[ids[i]]
		var sub: String = "-" if int(s["sub_files"]) == 0 else "%d개 호출 %d · 읽기 %s 쓰기 %s 출력 %s" % [
			int(s["sub_files"]), int(s["sub_calls"]), _k(int(s["sub_cr"])), _k(int(s["sub_cw"])), _k(int(s["sub_out"]))]
		print("  %s %s %s | %d · %s/%s · %s/%s/%s | %s" % [
			str(ids[i]).substr(0, 8), s["first"], str(s["label"]).substr(0, 30), int(s["calls"]),
			_k(int(s["first_ctx"])), _k(int(s["max_ctx"])), _k(int(s["cr"]) + int(s["inp"])), _k(int(s["cw"])), _k(int(s["out"])), sub])
	var names: Array = _tools.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return int(_tools[a]["chars"]) > int(_tools[b]["chars"]))
	var parts: PackedStringArray = []
	for i: int in mini(_top, names.size()):
		parts.append("%s %skc(%d회)" % [names[i], str(snappedf(int(_tools[names[i]]["chars"]) / 1000.0, 0.1)), int(_tools[names[i]]["count"])])
	print("도구 결과 글자 수 (큰 순): " + ", ".join(parts))
	_big.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["chars"]) > int(b["chars"]))
	print("큰 도구 결과 %d개:" % mini(_top, _big.size()))
	for i: int in mini(_top, _big.size()):
		var b: Dictionary = _big[i]
		print("  %skc %s %s (%s)" % [str(snappedf(int(b["chars"]) / 1000.0, 0.1)), b["name"], b["target"], str(b["sid"]).substr(0, 8)])
