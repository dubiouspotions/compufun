extends SceneTree
## The base of every test. A test is a file tests/test_<name>.gd that starts with
## `extends "res://tests/test.gd"`, overrides [method run] and asserts with [method check].
## It passes when every check holds, at least one check ran, and no script error happened.
## Run one: `godot --headless --fixed-fps 60 -s res://tests/test_<name>.gd`; run all: `res://tests/run.gd`.

## The line that a test prints when it passed; [code]run.gd[/code] looks for it, because a parse error exits 0.
const PASSED: String = "TEST PASSED"
## The frames per second that a test runs at (--fixed-fps): each frame moves time by exactly 1/FPS,
## however fast the machine is, so timers, tweens and [method now] don't depend on it.
const FPS: int = 60

## The Game autoload, in its start state, with its _process off: [method tick] moves time.
var game: Node

var _checks: int = 0
var _failures: int = 0
var _script_errors := ScriptErrors.new()
var _user_dir: String = ""


## Plays the test. May await, for example [code]await process_frame[/code].
func run() -> void:
	push_error("%s does not override run()" % get_script().resource_path)


## Fails the test, naming [param label], the caller's line, [param actual] and [param expected],
## when they differ by ==. The test goes on after a failed check.
func check(label: String, actual: Variant, expected: Variant) -> void:
	_checks += 1
	if actual == expected:
		return
	_failures += 1
	var caller: Dictionary = get_stack()[1] if get_stack().size() > 1 else {}
	printerr("FAIL %s:%s %s\n  expected: %s\n  actual:   %s" % [caller.get("source", "?"), caller.get("line", "?"), label, expected, actual])


## Day [param number] with one errand per [code][customer, problem][/code] pair in [param errands],
## in order, with the errand codes of their places; a third item is the errand's conversations, else
## it has a drop-off of one line. The first errand is morning, the second midday and the rest afternoon. The first customer comes in at
## once, and each next one a minute after the last left.
func make_day(number: int, errands: Array) -> Day:
	var d := Day.new()
	d.number = number
	for pair: Array in errands:
		var errand := Errand.new()
		errand.customer = pair[0]
		errand.problem = pair[1]
		errand.code = "%02d%02d" % [number, d.errands.size() + 1]
		errand.conversations.assign(pair[2] if pair.size() > 2 else [_hello(errand.code)])
		errand.daypart = CallOuts.DAYPARTS[mini(d.errands.size(), 2)]
		d.errands.append(errand)
	d.first_wait_seconds = Vector2.ZERO
	d.gap_seconds = Vector2(60.0, 60.0)
	return d


# A drop-off of one line, so that the customer talks until dialogue_finished().
static func _hello(code: String) -> Conversation:
	var line := DialogueLine.new()
	line.text = "Hello."
	var hello := Conversation.new()
	hello.id = StringName(code + "/drop-off/1")
	hello.lines = [line]
	return hello


## Day [param number] of the week from the story files, with only the errands that bring a computer
## to leave, so a test of walking and talking doesn't depend on who the writers put first.
func computer_day(number: int) -> Day:
	var d: Day = game.day_of(number).duplicate()
	d.errands = game.day_of(number).errands.filter(func(e: Errand) -> bool: return e.brings == Errand.Brings.LEAVES)
	return d


## A software problem that [param software_check] checks.
func software_problem(software_check: SoftwareCheck) -> Problem:
	var problem := Problem.new()
	problem.location = Problem.Location.SOFTWARE
	problem.software_check = software_check
	return problem


## An empty folder in user:// for this test's files, removed when the test ends. Every game
## process shares one user folder (every checkout and every test that runs at the same time), so the
## folder is this process's own.
func user_dir() -> String:
	if _user_dir == "":
		_user_dir = "user://tests/%s_%d/" % [get_script().resource_path.get_file().get_basename(), OS.get_process_id()]
		_remove_tree(_user_dir)
		var err := DirAccess.make_dir_recursive_absolute(_user_dir)
		if err != OK:
			push_error("Couldn't make %s: %s" % [_user_dir, error_string(err)])
	return _user_dir


## [param value] as plain data to compare, such as two running copies of a Win95 setup: a resource
## from a res:// file by its path, any other by its script fields, a picture by its pixels; a
## Win95Setup's deleted and recent files by name.
func plain(value: Variant) -> Variant:
	if value is Array:
		return value.map(plain)
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[plain(key)] = plain(value[key])
		return out
	if not value is Resource:
		return value
	var resource: Resource = value
	if resource.resource_path.begins_with("res://") and not resource.resource_path.contains("::"):
		return resource.resource_path
	var out := {}
	if resource is Texture2D:
		out["pixels"] = (resource as Texture2D).get_image().get_data()
	for property: Dictionary in resource.get_property_list():
		var name: String = property.name
		if not property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE or name in ["deleted_from", "recent_documents"]:
			continue
		if name == "wallpaper" and resource.get(&"desktop_screenshot") == resource.get(name):
			out[name] = "the screenshot"
			continue
		out[name] = plain(resource.get(name))
	if resource is Win95Setup:
		var setup := resource as Win95Setup
		out["deleted_from"] = setup.deleted_from.keys().map(func(f: Win95File) -> String: return f.name)
		out["recent_documents"] = setup.recent_documents.map(func(f: Win95File) -> String: return f.name)
	return out


## The seconds of game time since the test started: the frames so far over [constant FPS].
func now() -> float:
	return Engine.get_process_frames() / float(FPS)


## Runs Game's _process for [param seconds] of game time, in one step.
func tick(seconds: float) -> void:
	game.call("_process", seconds)


func _initialize() -> void:
	await process_frame
	if absf(root.get_process_delta_time() - 1.0 / FPS) > 1e-6:  # the engine hides --fixed-fps from get_cmdline_args
		printerr("FAIL %s: run it with --fixed-fps %d, so that its time doesn't follow the clock (docs/building-and-testing.md)" % [get_script().resource_path, FPS])
		quit(1)
		return
	OS.add_logger(_script_errors)
	game = root.get_node("Game")  # by path: a script that names the autoload doesn't compile under -s
	game.set_process(false)
	load("res://win95/win95.gd").set(&"load_scale", 0.0)  # programs open at once; test_loading turns it on
	load("res://save_game.gd").set(&"path", user_dir() + "save.res")  # never the player's checkpoint
	await run()
	if _user_dir != "":
		_remove_tree(_user_dir)
	var path: String = get_script().resource_path
	if _checks == 0:
		_failures += 1
		printerr("FAIL %s: no check ran" % path)
	if _script_errors.count > 0:
		_failures += 1
		printerr("FAIL %s: %d script errors, see above" % [path, _script_errors.count])
	print("%s: %d checks, %d failed" % [path, _checks, _failures])
	if _failures == 0:
		print(PASSED)
	quit(1 if _failures > 0 else 0)


static func _remove_tree(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub: String in DirAccess.get_directories_at(dir):
		_remove_tree(dir.path_join(sub))
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


class ScriptErrors extends Logger:
	var count: int = 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			count += 1
