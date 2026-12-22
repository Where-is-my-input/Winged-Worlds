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
