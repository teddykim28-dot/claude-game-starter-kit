## 화면 캡처 (SETUP, 2026-11-14 도구 도입). 씬 하나를 실제로 그려 PNG로 남긴다 — 화면(view) 검토·구도 확인용.
## 자동 테스트가 아니다(판정 없음). 보통은 tools/capture.sh로 실행한다(클라우드에서는 Xvfb 가상 화면을 붙여 준다).
##   godot --path . --script res://tools/capture/capture.gd -- --scene=res://view/intro_view.tscn
## 옵션(`--` 뒤):
##   --scene=<res://…tscn>   필수. 캡처할 씬.
##   --size=WxH              창 크기(기기 화면비 흉내). 기본 405x720. 화면 맞춤은 project.godot(720x1280, keep)을 따른다.
##   --at=0.5,2              찍을 시각(초, 씬을 붙인 뒤부터). 기본 1.
##   --tap=X,Y@T;X,Y@T       T초에 기준 해상도(720x1280) 좌표 X,Y를 누르고 뗀다(InputEventScreenTouch → 마우스 흉내 포함).
##   --save-from=<경로>      시작 저장 파일. 없으면 저장 없음(새 게임)에서 시작한다.
##   --out=<폴더>            기본 res://build/capture (Git 제외 폴더).
## 저장: 메인 씬은 실제 플레이 저장 파일 대신 user://capture/save.json만 읽고 쓴다(SaveWiring.path_override — 화면 테스트와 같은 방식).
## 파일 이름: <씬 이름>_<W>x<H>_<시각>s.png. 끝나면 쓴 파일 경로를 한 줄씩 찍고 종료 코드 0, 인자 오류면 2.
extends SceneTree

const CAPTURE_SAVE_DIR: String = "user://capture"
const CAPTURE_SAVE_PATH: String = "user://capture/save.json"
const DEFAULT_SIZE: Vector2i = Vector2i(405, 720)
const DEFAULT_OUT: String = "res://build/capture"

var _scene_path: String = ""
var _size: Vector2i = DEFAULT_SIZE
var _times: Array[float] = [1.0]
## [{pos: Vector2, t: float, done: bool}]
var _taps: Array[Dictionary] = []
var _save_from: String = ""
var _out_dir: String = DEFAULT_OUT

var _started: bool = false
var _elapsed: float = 0.0
var _next_shot: int = 0
var _written: Array[String] = []


func _initialize() -> void:
	var err: String = _parse_args(OS.get_cmdline_user_args())
	if err != "":
		printerr("capture: " + err)
		quit(2)
		return
	_prepare_save()
	DisplayServer.window_set_size(_size)
	root.size = _size


func _process(delta: float) -> bool:
	if not _started:
		# _initialize에서는 root가 아직 트리 밖이라 첫 프레임에 씬을 붙인다(테스트 러너와 같은 이유).
		var packed: PackedScene = load(_scene_path) as PackedScene
		if packed == null:
			printerr("capture: 씬을 읽지 못함 " + _scene_path)
			quit(2)
			return true
		root.add_child(packed.instantiate())
		_started = true
		return false
	_elapsed += delta
	for tap: Dictionary in _taps:
		if not tap["done"] and _elapsed >= tap["t"]:
			tap["done"] = true
			_tap(tap["pos"])
	while _next_shot < _times.size() and _elapsed >= _times[_next_shot]:
		_shot(_times[_next_shot])
		_next_shot += 1
	if _next_shot >= _times.size():
		for p: String in _written:
			print(p)
		return true
	return false


func _parse_args(args: PackedStringArray) -> String:
	for a: String in args:
		if a.begins_with("--scene="):
			_scene_path = a.substr(8)
		elif a.begins_with("--size="):
			var wh: PackedStringArray = a.substr(7).split("x")
			if wh.size() != 2 or not wh[0].is_valid_int() or not wh[1].is_valid_int():
				return "--size는 WxH 형식: " + a
			_size = Vector2i(wh[0].to_int(), wh[1].to_int())
		elif a.begins_with("--at="):
			_times.clear()
			for s: String in a.substr(5).split(","):
				if not s.is_valid_float():
					return "--at 값이 숫자가 아님: " + s
				_times.append(s.to_float())
			_times.sort()
		elif a.begins_with("--tap="):
			for item: String in a.substr(6).split(";", false):
				var parts: PackedStringArray = item.split("@")
				var xy: PackedStringArray = parts[0].split(",")
				if parts.size() != 2 or xy.size() != 2 or not parts[1].is_valid_float():
					return "--tap은 X,Y@T 형식: " + item
				_taps.append({"pos": Vector2(xy[0].to_float(), xy[1].to_float()), "t": parts[1].to_float(), "done": false})
		elif a.begins_with("--save-from="):
			_save_from = a.substr(12)
		elif a.begins_with("--out="):
			_out_dir = a.substr(6)
		else:
			return "알 수 없는 옵션: " + a
	if _scene_path == "":
		return "--scene=<res://…tscn>이 필요함"
	if _times.is_empty():
		return "--at에 시각이 없음"
	return ""


func _prepare_save() -> void:
	DirAccess.make_dir_recursive_absolute(CAPTURE_SAVE_DIR)
	if FileAccess.file_exists(CAPTURE_SAVE_PATH):
		DirAccess.remove_absolute(CAPTURE_SAVE_PATH)
	if _save_from != "":
		DirAccess.copy_absolute(_save_from, CAPTURE_SAVE_PATH)
	SaveWiring.path_override = CAPTURE_SAVE_PATH


## 기준 해상도 좌표를 창 좌표로 바꿔 누르고 뗀다.
func _tap(base_pos: Vector2) -> void:
	var window_pos: Vector2 = root.get_final_transform() * base_pos
	for pressed: bool in [true, false]:
		var ev: InputEventScreenTouch = InputEventScreenTouch.new()
		ev.index = 0
		ev.position = window_pos
		ev.pressed = pressed
		Input.parse_input_event(ev)
	Input.flush_buffered_events()


## 화면 맞춤(keep)이면 뷰포트 그림은 여백을 뺀 크기다. 기기에서 보이는 그대로 창 크기 검은 바탕 가운데에 놓는다.
func _framed(content: Image) -> Image:
	if content.get_size() == _size:
		return content
	content.convert(Image.FORMAT_RGBA8)
	var framed: Image = Image.create(_size.x, _size.y, false, Image.FORMAT_RGBA8)
	framed.fill(Color.BLACK)
	var at: Vector2i = (_size - content.get_size()) / 2
	framed.blit_rect(content, Rect2i(Vector2i.ZERO, content.get_size()), at)
	return framed


func _shot(t: float) -> void:
	var dir: String = _out_dir
	if dir.begins_with("res://") or dir.begins_with("user://"):
		dir = ProjectSettings.globalize_path(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	var image: Image = _framed(root.get_texture().get_image())
	var name: String = "%s_%dx%d_%ss.png" % [_scene_path.get_file().get_basename(), _size.x, _size.y, String.num(t, 2)]
	var path: String = dir.path_join(name)
	if image.save_png(path) == OK:
		_written.append(path)
	else:
		printerr("capture: 저장 실패 " + path)
