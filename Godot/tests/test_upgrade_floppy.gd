extends "res://tests/test.gd"
## The young entrepreneur's boot floppy (parts/floppy.tres) is disk 1 of 13 of a pirated Win95
## upgrade: its handwritten label, its files, SETUP.INF's version 4.06.6612 and SETUPLOG.TXT's last
## line at CMBN32.DLL. Ejected and put back into the running computer, A: lists the files, SETUP.EXE
## asks for disk 2 and then says that Setup cannot continue, and SETUP.INF opens in Notepad.

const NAMES := ["SETUP.EXE", "SETUP.INF", "SETUPLOG.TXT", "PRECOPY1.CAB", "PRECOPY2.CAB"]
const FLOPPY_BYTES := 1457664


func run() -> void:
	var disk: FloppyDisk = load("res://parts/floppy.tres")
	check("the label is the handwritten one", disk.label.resource_path, "res://materials/textures/upgrade_floppy_label.png")
	check("the files", _names_of(disk.files), NAMES)
	var inf := _file(disk.files, "SETUP.INF")
	check("SETUP.INF's version line", "\nVersion=4.06.6612\n" in inf.contents, true)
	var log_lines := _file(disk.files, "SETUPLOG.TXT").contents.split("\n")
	check("SETUPLOG.TXT stops at CMBN32.DLL", log_lines[-1], "Copying CMBN32.DLL ... 63%")
	var total := 0
	for file: Win95File in disk.files:
		total += file.size_in_bytes()
	check("the CABs have sizes, and it all fits on a 1.44 MB disk", [_file(disk.files, "PRECOPY1.CAB").size_in_bytes() > 0, _file(disk.files, "PRECOPY2.CAB").size_in_bytes() > 0, total <= FLOPPY_BYTES], [true, true, true])
	check("dated in May 1996", disk.files.all(func(file: Win95File) -> bool: return file.modified.contains("May") and file.modified.contains("1996")), true)

	var job := Job.new(load("res://customers/young_entrepreneur.tres"), load("res://problems/bootfloppy.tres"), 0, 0)
	game.jobs = [job] as Array[Job]
	var setup: Win95Setup = game.setup_for(job)
	game.eject_floppy(job)
	check("the boot floppy ejects as this disk", [game.has_floppy(job), game.hand.part == disk], [false, true])

	var bench: Control = load("res://ui/bench_screen.tscn").instantiate()
	root.add_child(bench)
	await process_frame
	game.set_powered(job, true)
	game.connect_cable(job)
	await process_frame
	var win95: Control = bench._desktops.get(job)
	var desktop: Node = win95.get_node("Desktop")
	(win95.get("_boot") as Node).finished.emit()
	game.insert_floppy(job)
	check("it goes back into A: of the running computer", [game.has_floppy(job), setup.floppy_disk == disk], [true, true])
	var drive_a := _open(win95, desktop, ["My Computer", "3½ Floppy (A:)"])
	check("A: lists its files", _names(drive_a), NAMES)

	win95.call(&"_open_item", _item(drive_a, "SETUP.EXE"))
	await process_frame
	var asks := _front(desktop)
	check("SETUP.EXE asks for disk 2", [asks.get_node("%TitleBar").title, asks.get_node("%Text").text], ["Insert Disk", "Please insert the disk labeled 'Windows 95 Upgrade Disk 2', and then click OK."])
	(asks.get_node("%Buttons").get_child(0) as Button).pressed.emit()
	await process_frame
	var gives_up := _front(desktop)
	check("then it can't continue", [is_instance_valid(asks), gives_up.get_node("%TitleBar").title, gives_up.get_node("%Text").text], [false, "Windows 95 Setup", "Setup cannot continue and will now close."])
	gives_up.call(&"close")
	await process_frame

	win95.call(&"_open_item", _item(drive_a, "SETUP.INF"))
	var notepad := _front(desktop)
	check("SETUP.INF opens in Notepad", [notepad.scene_file_path, notepad.get_node("%TitleBar").title], ["res://win95/notepad.tscn", "SETUP.INF - Notepad"])
	notepad.call(&"close")
	game.jobs = [] as Array[Job]
	bench.free()


# Opens the icons named [param path] one after the other, as double-clicks do, from the desktop;
# returns the last window's icon view.
func _open(win95: Node, desktop: Node, path: Array[String]) -> Node:
	var view: Node = win95.get("_icons")
	for item_name in path:
		win95.call(&"_open_item", _item(view, item_name))
		view = _front(desktop).get(&"items")
	return view


func _file(files: Array[Win95File], file_name: String) -> Win95File:
	for file in files:
		if file.name == file_name:
			return file
	push_error("no file %s on the disk" % file_name)
	return Win95File.new()


func _names(view: Node) -> Array:
	return view.get_children().filter(func(item: Node) -> bool: return item is FileIcon and not item.is_queued_for_deletion()).map(func(item: FileIcon) -> String: return item.text)


func _names_of(files: Array) -> Array:
	return files.map(func(file: Win95File) -> String: return file.name)


func _item(view: Node, item_name: String) -> FileIcon:
	for item: Node in view.get_children():
		if item is FileIcon and (item as FileIcon).text == item_name and not item.is_queued_for_deletion():
			return item
	push_error("no icon %s in %s" % [item_name, view])
	return null


func _front(desktop: Node) -> Control:
	var windows: Array = desktop.call(&"windows")
	return windows.filter(func(w: Control) -> bool: return w.visible and not w.is_queued_for_deletion()).back()
