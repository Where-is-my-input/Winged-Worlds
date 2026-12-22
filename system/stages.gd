class_name Stages
## The game's stages, in the order they are played. Adding one is one line
## here: the order, stage select, saved progress and the tests all read this.
## (`stage_1` was made but is not in the order.) Stages 21 to 51 are drawn as maps in
## stages/maps/, and tools/build_stages.gd makes their scenes. Each new idea comes
## first in an easy stage of its own: plates in 25, slow blocks in 31, crates in 37,
## gravity in 43.

const ORDER: Array[String] = [
	"stage_2",
	"stage_3",
	"stage_21",
	"stage_4",
	"stage_22",
	"stage_5",
	"stage_23",
	"stage_6",
	"stage_24",
	"stage_7",
	"stage_25",
	"stage_26",
	"stage_8",
	"stage_27",
	"stage_28",
	"stage_9",
	"stage_29",
	"stage_30",
	"stage_10",
	"stage_11",
	"stage_31",
	"stage_32",
	"stage_33",
	"stage_12",
	"stage_34",
	"stage_13",
	"stage_35",
	"stage_36",
	"stage_14",
	"stage_37",
	"stage_38",
	"stage_39",
	"stage_15",
	"stage_40",
	"stage_41",
	"stage_16",
	"stage_42",
	"stage_17",
	"stage_43",
	"stage_44",
	"stage_45",
	"stage_18",
	"stage_46",
	"stage_47",
	"stage_19",
	"stage_48",
	"stage_49",
	"stage_50",
	"stage_51",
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
