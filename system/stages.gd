class_name Stages
## The game's stages, in the order they are played. Adding one is one line
## here: the order, stage select, saved progress and the tests all read this.
## (`stage_1` was made but is not in the order.)

const ORDER: Array[String] = [
	"stage_2",
	"stage_3",
	"stage_4",
	"stage_5",
	"stage_6",
	"stage_7",
	"stage_8",
	"stage_9",
	"stage_10",
	"stage_11",
	"stage_12",
	"stage_13",
	"stage_14",
	"stage_15",
	"stage_16",
	"stage_17",
	"stage_18",
	"stage_19",
	"stage_20",
]


## The scene of the stage at `index` (0 is the first); "" past the last one.
static func path(index: int) -> String:
	return "res://stages/%s.tscn" % ORDER[index] if index >= 0 and index < ORDER.size() else ""


## Whether the stage at `index` has the grid on the left half.
static func grid_left(index: int) -> bool:
	var file := path(index)
	if file.is_empty():
		return false
	var state := (load(file) as PackedScene).get_state()
	for i in state.get_node_property_count(0):
		if state.get_node_property_name(0, i) == &"platformer":
			return (state.get_node_property_value(0, i) as PackedScene).resource_path.contains("/topdow/")
	return false
