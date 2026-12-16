## 테스트 러너 (외부 애드온 없음). 실행:
##   <godot console exe> --headless --path __PROJECT_DIR__ --script res://tests/run_tests.gd
## tests/ 아래 test_*.gd 파일을 모두 찾아 test_로 시작하는 메서드를 실행한다.
## 실패가 하나라도 있으면 종료 코드 1. 테스트 파일은 tests/suite.gd의 TestSuite를 상속한다.
## 출력: 기본은 실패한 테스트(파일 머리줄·FAIL·이유)와 마지막 요약만 찍는다.
##   옵션은 `--` 뒤에 준다. 예: ... --script res://tests/run_tests.gd -- --only=btl,evt --verbose
##   --verbose          예전처럼 파일마다 `== 파일`과 테스트마다 PASS 줄도 찍는다.
##   --only=a,b         tests/ 아래 파일 경로에 a 또는 b가 들어간 테스트 파일만 실행한다(고치는 중 빠른 확인용).
##                      맞는 파일이 없으면 실패(종료 코드 1). 요약 줄에 `일부만`을 붙여 전체 실행과 구분한다.
## 테스트 도중 엔진/스크립트 오류가 나면(Logger로 감지) 그 테스트는 FAIL이다.
## 실행 시점: _initialize()에서는 root가 아직 트리 밖이라 root에 붙인 노드의
## _ready가 돌지 않는다. 그래서 첫 프레임의 _process에서 한 번만 실행한다. 각 테스트 메서드는 동기로 부르고,
## 모두 끝나면 추가 프레임 없이 종료해(그 프레임에서 true를 돌려줌) 테스트가 만든 화면 타이머가 돌지 않게 한다.
extends SceneTree

const TESTS_ROOT: String = "res://tests"

var _ran: bool = false


class ErrorCounter:
	extends Logger

	var _mutex: Mutex = Mutex.new()
	var _count: int = 0
	var _last: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_WARNING:
			return
		_mutex.lock()
		_count += 1
		var text: String = rationale if rationale != "" else code
		_last.append("%s (%s:%d %s)" % [text, file, line, function])
		_mutex.unlock()

	func take() -> Array[String]:
		_mutex.lock()
		var out: Array[String] = _last.duplicate()
		_last.clear()
		_count = 0
		_mutex.unlock()
		return out


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	var code: int = _run_all()
	quit(code)
	return true


func _run_all() -> int:
	var counter: ErrorCounter = ErrorCounter.new()
	OS.add_logger(counter)

	var verbose: bool = false
	var only: Array[String] = []
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--verbose":
			verbose = true
		elif arg.begins_with("--only="):
			for part: String in arg.substr(7).split(",", false):
				only.append(part.strip_edges())

	var files: Array[String] = []
	_collect(TESTS_ROOT, files)
	files.sort()
	if not only.is_empty():
		var picked: Array[String] = []
		for path: String in files:
			for key: String in only:
				if path.substr(TESTS_ROOT.length()).contains(key):
					picked.append(path)
					break
		files = picked
		if files.is_empty():
			print("FAIL --only=%s 에 맞는 테스트 파일이 없음" % ",".join(only))
			OS.remove_logger(counter)
			return 1

	var passed: int = 0
	var failed: int = 0
	for path: String in files:
		var script: Script = load(path) as Script
		counter.take()
		if script == null or not script.can_instantiate():
			print("FAIL %s (스크립트를 불러올 수 없음)" % path)
			failed += 1
			continue
		var suite: Object = script.new()
		var methods: Array[String] = []
		for m: Dictionary in script.get_script_method_list():
			var mname: String = m["name"]
			if mname.begins_with("test_") and not methods.has(mname):
				methods.append(mname)
		if verbose:
			print("== %s (%d개)" % [path, methods.size()])
		var header_printed: bool = verbose
		for mname: String in methods:
			suite.call("before_each")
			counter.take()
			suite.call(mname)
			var engine_errors: Array[String] = counter.take()
			suite.call("after_each")
			var failures: Array[String] = suite.call("get_failures")
			var checks: int = suite.call("get_check_count")
			var reasons: Array[String] = failures.duplicate()
			for e: String in engine_errors:
				reasons.append("엔진 오류: " + e)
			if checks == 0:
				reasons.append("검사가 하나도 실행되지 않음")
			if reasons.is_empty():
				passed += 1
				if verbose:
					print("PASS %s" % mname)
			else:
				failed += 1
				if not header_printed:
					print("== %s" % path)
					header_printed = true
				print("FAIL %s" % mname)
				for r: String in reasons:
					print("    - " + r)
		suite = null

	OS.remove_logger(counter)
	if verbose or failed > 0:
		print("")
	var scope: String = "" if only.is_empty() else " — 일부만(--only=%s, 파일 %d개)" % [",".join(only), files.size()]
	print("결과: %d개 통과 / %d개 실패 (총 %d개)%s" % [passed, failed, passed + failed, scope])
	return 1 if failed > 0 else 0


func _collect(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		var full: String = dir_path.path_join(entry)
		if dir.current_is_dir():
			if not entry.begins_with("."):
				_collect(full, out)
		elif entry.begins_with("test_") and entry.ends_with(".gd"):
			out.append(full)
		entry = dir.get_next()
	dir.list_dir_end()
