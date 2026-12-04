@tool
class_name Conversation
extends Reply
## One conversation of a customer: the lines they say, one at a time, and the player's choices
## after them (see Reply). Game plays the first conversation whose trigger and condition match.

## The moment a conversation can play. More triggers come with their moments.
enum Trigger {
	ARRIVE, ## The customer brings a computer to the counter.
	PICKUP, ## The customer comes back for a finished computer. With no match, they take it and go.
	PHONE, ## The player calls the customer: what they say when they answer. With no match, a short hello.
	EVENT, ## The customer pops up behind the counter while their errand's computer is on the counter and not yet done (docs/dialogue.md). Plays once.
	SKIP, ## The player clicks Skip tutorial while the visitor who came before opening talks: plays in place of that talk, which goes on where it was unless a choice with [member Choice.ends] ended this one (docs/dialogue.md).
}

## What the conversation must get across, for people; the game doesn't show it.
@export_multiline var brief: String = ""
## Unique within its customer, for example &"arrive". A story file names it <code>/<trigger>/<n>.
@export var id: StringName = &""
@export var trigger: Trigger = Trigger.ARRIVE
## Plays only the first time it matches.
@export var once: bool = false
## Plays only in this daypart of the day (one of [constant CallOuts.DAYPARTS]); empty for any.
@export var daypart: StringName = &""
## The customer stands in front of the player in every view beside the counter too (Shop.follow_views),
## and talks in the dialogue box there; when the conversation ends, the view turns back to Main.
@export var follow: bool = false
## When the conversation ends, the customer dissolves into pixels that fall to the floor instead of
## walking out.
@export var dissolve: bool = false
## The voice effect of every line, the replies' included, unless the line has its own; null for none.
@export var effect: VoiceEffect
## The last button of the player's first list of choices, unless a choice there ends the
## conversation: it lets the customer go.
@export var leave_text: String = "That's all, thanks."
## The last button of each deeper list of choices, unless a choice there ends the conversation: it
## goes back to the list above.
@export var back_text: String = "Something else..."
## An EVENT's line that the customer calls out as they pop up, before the dialogue box opens; null
## for none.
@export var pop_up: DialogueLine
## An EVENT pops up only while the player works on this customer's computer in the Workview: while
## it is on the counter and not done, or this customer still comes in today. Otherwise, and when
## null, it pops up on any computer.
@export var works_on: Customer


## Every line, [member pop_up] first.
func all_lines() -> Array[DialogueLine]:
	var found := super()
	if pop_up != null:
		found.push_front(pop_up)
	return found
