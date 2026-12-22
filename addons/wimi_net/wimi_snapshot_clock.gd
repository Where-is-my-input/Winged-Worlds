class_name WimiSnapshotClock
extends RefCounted
## When, on the authority's clock, a client draws everything it does not
## simulate itself (other players, NPCs, traffic), from snapshots stamped with
## the authority's physics tick.
##
## Snapshots leave the authority every `snapshot_ticks` ticks but land whenever
## the connection lets them: late, bunched, overtaken. Snapping to each newest
## one as it lands stops things dead when one is late and lurches them on when
## two come at once. Instead every snapshot is kept with its tick (add_sample),
## and everything is drawn where the snapshots put it at render_tick: a little
## behind the newest that could have arrived by now, by a snapshot's interval
## and as much as their arrival has lately varied (see heard), so there is
## nearly always one either side to draw between. How much they vary is
## remembered for half a minute (`buckets` of `bucket_ticks`), so one hiccup is
## ridden out by the next ones too, and the delay grows at once to cover a
## bigger one but shrinks only slowly. Past the newest (the connection
## stalled) a thing carries on along its last velocity for up to
## `extrapolate_ticks`, and the clock waits there and catches up a little
## faster than time once snapshots come again: nothing ever jumps back.
##
## The authority's game stalling for longer than its physics catches up (a
## window dragged, an autosave) puts its clock behind this peer's for good;
## when every snapshot for `rebase_ticks` has landed more than `rebase_slack`
## past the quickest on record, the record starts again from them (_rebase).
##
##   # each physics tick on a client:
##   clock.advance()
##   # as a snapshot of the authority's tick `tick` lands:
##   clock.heard(tick)
##   WimiSnapshotClock.add_sample(window, tick, pose, velocity)
##   # drawing:
##   var drawn := clock.sample(window)   # [pose, velocity, extra, angular, held, cut] or []
##
## Ported from UnsTRUCK's snapshot_clock.gd (ROADMAP N69).

## A snapshot every this many of the authority's ticks.
var snapshot_ticks: float = 3.0
## How far behind the newest snapshot that could have come things are drawn,
## ticks: never nearer than delay_min, never further than delay_max.
var delay_min: float = 4.0
var delay_max: float = 30.0
## How far past its newest snapshot a thing is carried on along its velocity
## before it waits for the next, ticks.
var extrapolate_ticks: float = 4.0
## How fast the delay follows a change in arrivals, ticks a tick: up quickly,
## down slowly.
var delay_rise: float = 0.5
var delay_fall: float = 0.01
## How long the record of arrivals covers: `buckets` of `bucket_ticks` of this
## peer's ticks. Set before the first heard().
var bucket_ticks: int = 120
var buckets: int = 15
## See the class description.
var rebase_slack: float = 6.0
var rebase_ticks: int = 60
var rebase_heard: int = 10

## The authority tick drawn this tick; -1 before the first snapshot.
var render_tick: float = -1.0
var delay: float = 4.0
## Times the record of arrivals started again, for tests.
var rebased: int = 0

var _local: int = 0
var _least: Array[float] = []
var _most: Array[float] = []
var _bucket_age: int = 0
var _newest: int = -1
var _late_since: int = -1
var _late_heard: int = 0
var _late_least: float = INF
var _late_most: float = -INF


func _init() -> void:
	delay = delay_min
	_resize()


## A snapshot taken on the authority's tick `server_tick` has just landed.
func heard(server_tick: int) -> void:
	if _least.size() != buckets:
		_resize()
	_newest = maxi(_newest, server_tick)
	var offset := float(_local - server_tick)
	if offset > _record_least() + rebase_slack:
		if _late_since < 0:
			_late_since = _local
			_late_heard = 0
			_late_least = INF
			_late_most = -INF
		_late_heard += 1
		_late_least = minf(_late_least, offset)
		_late_most = maxf(_late_most, offset)
	else:
		_late_since = -1
	_least[0] = minf(_least[0], offset)
	_most[0] = maxf(_most[0], offset)
	if render_tick < 0.0:
		render_tick = float(server_tick) - delay_min


## Once a physics tick, on a client.
func advance() -> void:
	if _least.size() != buckets:
		_resize()
	_local += 1
	_bucket_age += 1
	if _bucket_age >= bucket_ticks:
		_bucket_age = 0
		_least.pop_back()
		_least.push_front(INF)
		_most.pop_back()
		_most.push_front(-INF)
	if render_tick < 0.0:
		return
	if _late_since >= 0 and _late_heard >= rebase_heard and _local - _late_since >= rebase_ticks:
		_rebase()
	var least := _record_least()
	var most := -INF
	for i in buckets:
		most = maxf(most, _most[i])
	if least == INF:
		render_tick += 1.0
		return
	# The quickest a snapshot has lately come is how far behind the authority
	# one taken now would land; the slowest, past that, how much they vary.
	var wanted := clampf(snapshot_ticks + (most - least) + 1.0, delay_min, delay_max)
	delay = move_toward(delay, wanted, delay_rise if wanted > delay else delay_fall)
	var target := float(_local) - least - delay
	if target - render_tick > delay_max:
		# Far behind where it should be (the first snapshots, or this peer's own
		# game stalled): there at once.
		render_tick = target
	else:
		# On a tick a tick, a little faster or slower to close on it (never
		# back), slowed to a stop as it nears extrapolate_ticks past the newest
		# snapshot, to wait there for the next.
		var room: float = float(_newest) + extrapolate_ticks - render_tick
		var step: float = 1.0 + clampf((target - render_tick) * 0.05, -0.1, 0.1)
		render_tick += step * clampf(room / extrapolate_ticks, 0.0, 1.0)
	render_tick = minf(render_tick, float(_newest) + extrapolate_ticks)


## The newest authority tick heard, -1 before the first.
func newest() -> int:
	return _newest


## Keeps a snapshot of a thing in its `window` (a Dictionary the caller keeps
## per thing): where it was on the authority's tick `tick`, how fast it was
## going (and turning: `angular`), and whatever `extra` floats the caller draws
## it with (lerped). `cut`: put there at once since the snapshot before (a
## respawn): drawn where it was until the clock gets to this one, then here,
## never slid between.
static func add_sample(window: Dictionary, tick: int, pose: Transform3D, velocity: Vector3,
		extra: Array = [], cut: bool = false, angular: Vector3 = Vector3.ZERO, keep_count: int = 12) -> void:
	var samples: Array = window.get("samples", [])
	var at: int = samples.size()
	while at > 0 and int((samples[at - 1] as Array)[0]) > tick:
		at -= 1
	if at > 0 and int((samples[at - 1] as Array)[0]) == tick:
		return
	samples.insert(at, [tick, pose, velocity, extra, cut, angular])
	while samples.size() > keep_count:
		samples.pop_front()
	window["samples"] = samples


## Forgets a window's snapshots: a thing put somewhere at once.
static func clear_samples(window: Dictionary) -> void:
	window.erase("samples")


## Keeps where a player looks (x yaw, y pitch) in their `window` as of the
## authority's tick `tick`, as add_sample keeps where a thing is.
static func add_look(window: Dictionary, tick: int, look: Vector2, keep_count: int = 12) -> void:
	if not window.has("looks"):
		window["looks"] = []
	var looks: Array = window["looks"]
	var at: int = looks.size()
	while at > 0 and int((looks[at - 1] as Array)[0]) > tick:
		at -= 1
	if at > 0 and int((looks[at - 1] as Array)[0]) == tick:
		return
	looks.insert(at, [tick, look])
	while looks.size() > keep_count:
		looks.pop_front()


## The newest look `window` has (see add_look), straight ahead with none.
static func newest_look(window: Dictionary) -> Vector2:
	var held: Variant = window.get("looks")
	if held == null or (held as Array).is_empty():
		return Vector2.ZERO
	return ((held as Array)[-1] as Array)[1] as Vector2


## Where `window`'s player looks at render_tick: between the looks either
## side, held at the newest past them and at the oldest before them.
func sample_look(window: Dictionary) -> Vector2:
	var held: Variant = window.get("looks")
	if held == null or (held as Array).is_empty():
		return Vector2.ZERO
	var looks: Array = held
	var last: Array = looks[looks.size() - 1]
	if render_tick >= float(last[0]):
		return last[1] as Vector2
	for i in range(looks.size() - 1, 0, -1):
		var a: Array = looks[i - 1]
		if render_tick >= float(a[0]):
			var b: Array = looks[i]
			var t: float = (render_tick - float(a[0])) / maxf(1.0, float(b[0]) - float(a[0]))
			return (a[1] as Vector2).lerp(b[1] as Vector2, t)
	return (looks[0] as Array)[1] as Vector2


## Where `window`'s thing is drawn at render_tick: [pose, velocity, extra,
## angular velocity, held, cut] - between the snapshots either side, or
## carried on past the newest - or [] before the clock reaches its first
## snapshot. `held`: drawn standing where it was until the clock reaches a
## `cut` snapshot (velocity zero meanwhile). `cut`: the authority tick of the
## newest cut snapshot the clock has reached, -1 for none.
func sample(window: Dictionary) -> Array:
	var samples: Array = window.get("samples", [])
	if samples.is_empty() or render_tick < float((samples[0] as Array)[0]):
		return []
	var reached: int = -1
	for each: Array in samples:
		if bool(each[4]) and float(each[0]) <= render_tick:
			reached = maxi(reached, int(each[0]))
	var last: Array = samples[samples.size() - 1]
	if render_tick >= float(last[0]):
		var past: float = minf(render_tick - float(last[0]), extrapolate_ticks)
		var pose: Transform3D = last[1]
		pose.origin += (last[2] as Vector3) * past / float(Engine.physics_ticks_per_second)
		return [pose, last[2], last[3], last[5], false, reached]
	for i in range(samples.size() - 1, 0, -1):
		var a: Array = samples[i - 1]
		if render_tick >= float(a[0]):
			var b: Array = samples[i]
			if bool(b[4]):
				return [a[1], Vector3.ZERO, a[3], Vector3.ZERO, true, reached]
			var t: float = (render_tick - float(a[0])) / maxf(1.0, float(b[0]) - float(a[0]))
			var extra_a: Array = a[3]
			var extra_b: Array = b[3]
			var extra: Array = []
			for k in mini(extra_a.size(), extra_b.size()):
				extra.append(lerpf(float(extra_a[k]), float(extra_b[k]), t))
			return [(a[1] as Transform3D).interpolate_with(b[1], t), (a[2] as Vector3).lerp(b[2], t), extra,
				(a[5] as Vector3).lerp(b[5], t), false, reached]
	var first: Array = samples[0]
	return [first[1], first[2], first[3], first[5], false, reached]


func _resize() -> void:
	_least.resize(maxi(1, buckets))
	_least.fill(INF)
	_most.resize(maxi(1, buckets))
	_most.fill(-INF)
	buckets = _least.size()


## The quickest any snapshot on record has landed: (this peer's tick - the
## snapshot's), INF before the first.
func _record_least() -> float:
	var least := INF
	for i in buckets:
		least = minf(least, _least[i])
	return least


## The authority's clock has fallen behind this peer's for good: the record of
## arrivals starts again from the snapshots since, and the delay comes down by
## as much as they moved.
func _rebase() -> void:
	var shift: float = _late_least - _record_least()
	_least.fill(INF)
	_most.fill(-INF)
	_least[0] = _late_least
	_most[0] = _late_most
	delay = maxf(delay_min, delay - shift)
	_late_since = -1
	_bucket_age = 0
	rebased += 1
