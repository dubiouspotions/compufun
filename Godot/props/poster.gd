@tool
class_name Poster
extends Node3D
## A printed sheet: a poster on a wall, or a sticker on a case. Its origin is the centre of the sheet,
## which faces +Z.

## The group of the Posters that the corruption sign logo_cambion turns CambIon.
const CAMBION_GROUP: StringName = &"cambion_posters"

## The picture on the sheet, stretched to [member size].
@export var texture: Texture2D:
	set(value):
		texture = value
		_apply()
## Width and height of the sheet, in metres.
@export var size := Vector2(0.32, 0.457):
	set(value):
		size = value
		_apply()

## The picture while [member cambion] is on. A Poster in [constant CAMBION_GROUP] needs one.
@export var cambion_texture: Texture2D:
	set(value):
		cambion_texture = value
		_apply()

## On: the sheet shows [member cambion_texture] instead of [member texture].
var cambion: bool = false:
	set(value):
		cambion = value
		_apply()

@onready var _sheet: MeshInstance3D = $Sheet


## Every Poster in the group [constant CAMBION_GROUP] of [param tree]. Reports an empty group, a node
## in the group that is not a Poster, and a Poster without a [member cambion_texture].
static func every_cambion(tree: SceneTree) -> Array[Poster]:
	var posters: Array[Poster] = []
	for node: Node in tree.get_nodes_in_group(CAMBION_GROUP):
		var poster := node as Poster
		if poster == null:
			push_error("Poster: %s in the group %s is not a Poster" % [node.get_path(), CAMBION_GROUP])
		elif poster.cambion_texture == null:
			push_error("Poster %s: in the group %s without a cambion_texture" % [poster.get_path(), CAMBION_GROUP])
		else:
			posters.append(poster)
	if posters.is_empty():
		push_error("Poster: no poster in the group %s" % CAMBION_GROUP)
	return posters


func _ready() -> void:
	_apply()


func _apply() -> void:
	if not is_node_ready():
		return
	(_sheet.material_override as ShaderMaterial).set_shader_parameter(&"albedo_texture", cambion_texture if cambion else texture)
	(_sheet.mesh as QuadMesh).size = size
