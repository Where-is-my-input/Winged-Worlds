# wimi_grid

## WimiGridMover

Add it as a child of the Node2D (or Area2D or CharacterBody2D) that should
move one tile at a time.

```gdscript
@onready var mover: WimiGridMover = $WimiGridMover
func _physics_process(_d: float) -> void:
    var dir := Vector2i(Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").round())
    mover.try_move(dir)
```

How steps work:

- **Steps** are tweened over `step_time` and snapped to `tile_size`.
- **Blocking:** physics bodies and areas on `collision_mask` block a step.
  The blocker's `interact(direction, mover)` is called, which is enough for
  pushable boxes, doors and levers, and `bumped` is emitted.
- **Vetoing:** `can_move` (`func(dir) -> bool`) can refuse a step, e.g. for a
  move budget.
- **A step taken elsewhere** (1.2): `follow_step(to)` shows one another player took
  over a network, whatever is in the way here; `moved` is emitted as usual.
- **Mirroring:** `mirror_x` mirrors horizontal input, for twin characters.

- **Trigger areas:** set `collide_with_areas` to false when spikes, keys and goals
  are areas the player steps onto: only bodies block then.
- **A level that just loaded:** walls added since the last physics step already
  block, when the parent is a physics body.
- **Checking the whole tile:** a step is checked with a ray from centre to
  centre, which can slip along the seam between two tiles smaller than a step.
  With `check_with_shapes` the parent's own collision shapes are tried on the tile
  ahead instead (make them a little smaller than the tile).
- **Sliding only the picture:** give `visual` the parent's sprite and the parent is
  on the next tile at once (its physics and the game's rules see whole tiles),
  while the sprite slides there over `step_time`.

`facing` holds the last direction for animation. Signals: `moved(from, to)`,
`bumped(collider, dir)`, `step_finished`.

Pair it with `WimiInputBuffer` (wimi_input) so presses made mid-step aren't
lost.

## WimiHexBoard and WimiHexLayout

A board of hexes, for a game whose rules run on their own:

```gdscript
var board := WimiHexBoard.new(4)                       # 61 cells round (0, 0), Vector2i(q, r)
WimiHexBoard.distance(a, b)
board.neighbors(cell); board.line(cell, direction, 3); board.within(cell, 2)
var ways := board.reachable(cell, 3, {rock: true})     # cell -> the path to it
```

Every list comes in one fixed order and `reachable()` always finds the same path of
several as short, so two machines that play the same moves agree (`order_of(cell)`
sorts by it).

`WimiHexLayout` (static) says where they are: `to_world(cell, height, size)`,
`to_cell(x, z, size)` for what the pointer is over, `corners()`, `board_rect()`,
`direction_vector()` and `direction_toward(from, to)`. Pointy-top, on the ground of a 3D
scene; in 2D use x and z.

## WimiSpatialGrid

Who is near whom, among hundreds of units, citizens or bullets, without asking everybody:
things by index in square cells, filled again each tick without allocating.

```gdscript
var grid := WimiSpatialGrid.new(Rect2(-50, -50, 100, 100), 2.0)   # bounds, the side of a cell

func tick() -> void:
    grid.fill(positions)                                  # a PackedVector2Array
    var target := grid.nearest(positions, positions[i], 8.0, i)     # -1: nobody
    for other in grid.within(positions, positions[i], 1.5, i):
        push_apart(i, other)
```

| | |
|---|---|
| `fill(positions)` | Everything filed anew. Things outside the bounds stay in the cells at the edge, and are found. |
| `clear(count)`, `put(index, at)` | The same one by one, for positions kept in objects; from the last index to the first. |
| `within(positions, at, radius, besides)` | The indexes closer than `radius`. |
| `nearest(positions, at, radius, besides)` | The closest one, or -1. Of two as close, the lower index. |
| `around(at, reach)` | All those in the cells touched: a quick first cut, some a little too far. |
| `heads`, `nexts`, `cell_of()`, `column_of()`, `row_of()`, `columns`, `rows`, `cell`, `origin` | For a loop that walks the cells itself (the class's header shows it): the thing to do where it runs thousands of times a tick. |

A cell about as wide as the usual reach is the quickest; two grids for two very different
reaches cost less than one that suits neither. The same positions give the same order on
every machine, so it can be part of a simulation that replays or stays in step.
