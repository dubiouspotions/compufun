extends "res://win95/message_box.gd"
## Windows 95 Setup on disk 1 of a pirated upgrade set (SETUP.EXE on parts/floppy.tres). It asks for
## the next disk, as Win95's "Insert Disk" box does; whatever the player answers, no such disk
## exists, so a second box says that Setup cannot continue.

const _MESSAGE := preload("res://win95/message_box.tscn")

## The label of the disk that Setup asks for.
@export var next_disk: String = "Windows 95 Upgrade Disk 2"
@export var give_up_title: String = "Windows 95 Setup"
@export_multiline var give_up_text: String = "Setup cannot continue and will now close."


func _ready() -> void:
	super()
	closed.connect(queue_free)
	answered.connect(_give_up.unbind(1), CONNECT_ONE_SHOT)
	show_message("Insert Disk", "Please insert the disk labeled '%s', and then click OK." % next_disk)


func _give_up() -> void:
	var desktop := get_parent() as Win95Desktop
	if desktop == null:
		push_error("Windows 95 Setup %s: not on a Win95Desktop, so it can't say that it can't continue" % scene_file_path)
		return
	var box: Control = desktop.open(_MESSAGE, false)
	box.closed.connect(box.queue_free)
	box.call(&"show_message", give_up_title, give_up_text)
