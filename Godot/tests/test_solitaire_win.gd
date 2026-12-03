extends "res://tests/test.gd"
## Winning Solitaire asks "You win! Deal again?" in one message box with its title, text and buttons.

# Loaded at run time: their scripts name the Game autoload.
const WIN95 := "res://win95/win95.tscn"
const SOLITAIRE := "res://win95/solitaire/solitaire.tscn"
const MESSAGE := "res://win95/message_box.tscn"


func run() -> void:
	var computer := Computer.new()
	computer.win95_setup = Win95Setup.new()
	var customer := Customer.new()
	customer.computer = computer
	var job := Job.new(customer, Problem.new(), 0, 0)
	job.powered = true
	game.jobs = [job] as Array[Job]
	game.connected = job
	var win95: Control = (load(WIN95) as PackedScene).instantiate()
	win95.get_node("ComputerState").job = job
	root.add_child(win95)
	await process_frame
	var desktop: Node = win95.get_node("Desktop")
	var solitaire: Node = desktop.open(load(SOLITAIRE))
	await process_frame
	var table: Control = solitaire.get_node("%Table")

	# All but the King of Spades is home; it waits on the waste.
	var foundations: Array = []
	for suit in 4:
		var pile: Array = []
		for rank in range(1, Klondike.KING + (0 if suit == Klondike.Suit.SPADES else 1)):
			pile.append(suit * 13 + rank - 1)
		foundations.append(pile)
	var king_of_spades := Klondike.Suit.SPADES * 13 + Klondike.KING - 1
	table.get("_game").set_piles([], [king_of_spades], foundations, [], [])
	await process_frame
	var waste := Rect2(table.call("_pile_origin", Klondike.WASTE), table.card_size)
	_double_click(table, waste.get_center())
	await process_frame
	await process_frame

	var boxes := desktop.get_children().filter(func(child: Node) -> bool: return child.scene_file_path == MESSAGE)
	check("the win opens one message box", boxes.size(), 1)
	if boxes.size() != 1:
		return
	var box: Control = boxes[0]
	check("its title", box.get_node("%TitleBar").title, "Solitaire")
	check("its text", (box.get_node("%Text") as Label).text, "You win! Deal again?")
	check("its buttons", box.get_node("%Buttons").get_children().map(func(b: Button) -> String: return b.text), ["Yes", "No"])
	check("it shows", box.is_visible_in_tree(), true)
	check("it is on top of Solitaire", box.get_index() > solitaire.get_index(), true)

	# A click on the won table doesn't ask again.
	_double_click(table, Rect2(table.call("_pile_origin", Klondike.FOUNDATION), table.card_size).get_center())
	await process_frame
	check("a click after the win opens no second box", desktop.get_children().filter(func(child: Node) -> bool: return child.scene_file_path == MESSAGE).size(), 1)

	(box.get_node("%Buttons").get_child(0) as Button).pressed.emit()
	await process_frame
	check("Yes deals again", table.get("_game").is_won(), false)
	win95.queue_free()


func _double_click(table: Control, at: Vector2) -> void:
	for double in [false, true]:
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = at
			click.pressed = pressed
			click.double_click = double and pressed
			table.call("_gui_input", click)
