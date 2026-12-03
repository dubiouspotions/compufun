extends "res://tests/test.gd"
## Display > Screen Saver: while the tab shows, its monitor plays the chosen screensaver as a miniature
## that ignores input, switches when the choice changes, and shows the desktop for (None) or when
## another tab shows.

const COMPUTER_STATE_PATH := "res://win95/computer_state.gd"  # loaded at run time: it names the Game autoload
const SCREENSAVER_PATH := "res://win95/applets/display_screensaver.gd"  # loaded at run time: it names Game


func run() -> void:
	var computer := Computer.new()
	computer.win95_setup = Win95Setup.new()
	var owner := Customer.new()
	owner.computer = computer
	var check_saver := SettingCheck.new()
	check_saver.setting = &"screensaver"
	check_saver.broken_value = ""
	var job := Job.new(owner, software_problem(check_saver), 0, 0)
	game.jobs = [job] as Array[Job]
	var state: Node = load(COMPUTER_STATE_PATH).new()
	state.job = job
	root.add_child(state)
	await process_frame
	(state.get("setup") as Win95Setup).screensaver = "Mystify Your Mind"
	var screen := Control.new()
	screen.size = Vector2(640, 480)
	root.add_child(screen)
	var desktop: Control = load("res://win95/desktop.gd").new()
	desktop.computer = state
	screen.add_child(desktop)
	var sheet: Control = (load("res://win95/applets/display.tres") as Applet).sheet.instantiate()
	desktop.add_child(sheet)
	await process_frame
	var tabs: TabContainer = sheet.get_node("%Tabs")
	var page: Control = sheet.find_child("Screen Saver", true, false)
	var list: OptionButton = page.get_node("Saver")
	var monitor: Control = page.get_node("Monitor")
	var monitor_screen: Control = monitor.get_node("%Screen")
	var monitor_desktop: Control = monitor.get_node("%Desktop")
	check("nothing plays while Background shows", monitor.call(&"playing"), null)

	tabs.current_tab = page.get_index()
	await process_frame
	var saver: Saver = monitor.call(&"playing")
	var savers: Dictionary = load(SCREENSAVER_PATH).get_script_constant_map()["SAVERS"]
	check("the tab plays the setup's saver", saver.get_script() if saver != null else null, savers["Mystify Your Mind"])
	check("over the desktop", monitor_desktop.visible, false)

	for name: String in savers:
		var row: int = Array(page.get("savers")).find(name) + 1
		list.select(row)
		list.item_selected.emit(row)
		await create_timer(0.5).timeout
		var shown: Saver = monitor.call(&"playing")
		check("choosing %s plays it on the monitor" % name, shown.get_script() if shown != null else null, savers[name])
		if shown == null:
			continue
		check("%s fills the monitor's screen" % name, [shown.get_parent() == monitor_screen, shown.size], [true, monitor_screen.size])
		check("%s is a miniature" % name, shown.preview_scale < 1.0, true)
		check("%s on the monitor ignores the mouse" % name, shown.mouse_filter, Control.MOUSE_FILTER_IGNORE)
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE
		key.pressed = true
		shown.call(&"_gui_input", key)
		await process_frame
		check("a key leaves %s on the monitor" % name, is_instance_valid(shown), true)
		check("the miniature doesn't hide the Win95 pointer", screen.get_children().any(func(c: Node) -> bool: return c is Saver), false)

	var before: Saver = monitor.call(&"playing")
	list.select(0)
	list.item_selected.emit(0)
	await process_frame
	check("(None) shows the desktop", [monitor.call(&"playing"), monitor_desktop.visible], [null, true])
	check("and frees the saver", is_instance_valid(before), false)

	list.select(1)
	list.item_selected.emit(1)
	await process_frame
	tabs.current_tab = 0
	await process_frame
	check("another tab stops the miniature", monitor.call(&"playing"), null)
	screen.queue_free()
	state.queue_free()
