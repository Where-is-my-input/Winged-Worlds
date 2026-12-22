class_name WimiHostClock
extends RefCounted
## How a guest's clock stays the host's: for a sun, planets, traffic or a flight that each
## machine moves by itself from the time.
##
## A guest is told the clock as it comes in, and each machine then counts its own physics
## ticks. A frame longer than the engine catches up on (8 ticks) loses the rest of them, so
## whichever PC stood still is behind for good, and the sun stands in two places. So the
## guest goes on asking the host what its clock says, and runs its own a little fast or
## slow until the two agree:
##
##   # guest, each physics tick
##   var now := Time.get_ticks_usec() / 1000000.0
##   if clock.follow(world_time, delta, now):
##       world_time = clock.host_time(now)        # so far off that it is set at once
##   world_time += delta * clock.rate
##   # guest, every clock.ask_interval: ask_clock.rpc_id(1, now); the host answers with
##   # say_clock(asked_at, world_time), both unreliable; the guest:
##   clock.hear(host_time, asked_at, now)
##
## Rules only: the game sends the messages, and hands `rate` to everything that keeps time.
## `now` is always this PC's own time in seconds, which goes on while the game stands
## still, so a guest that stalled knows how far behind it is at once.
##
## **The travel time.** A reply carries when it was asked for, so how long it was
## under way is known for each: the host read its clock about half of that ago. One
## that was held up, by the connection or by either PC standing still, took longer
## than the others, and isn't believed while there is a quicker one.

## How often the guest should ask, seconds.
var ask_interval: float = 0.25
## How long a reply counts, seconds. The last ones stay until another comes.
var memory: float = 2.0
## A reply this much slower than the quickest, or less, is as good as it, seconds: the
## newest of those is believed, so a host that stood still is noticed at once.
var slack: float = 0.03
## A reply that took longer than this says too little to be used, seconds.
var longest_round_trip: float = 1.0

## A gap smaller than this is left alone, seconds: about a frame, which is as well as
## two clocks that move a tick at a time can be compared.
var dead_zone: float = 0.02
## A gap would close in this long at the rate it is given, seconds, so the rate
## comes down as it closes.
var ease_time: float = 2.0
## The most the clock runs fast or slow by: a quarter. 2 s are made up in about 10.
var max_ease: float = 0.25
## How fast the rate itself changes, a second: nothing in flight jerks.
var ease_change: float = 0.5
## A gap larger than this isn't eased but set right at once, seconds: easing would take
## most of half a minute. Once it has been that large for large_gap_wait, so that no
## single odd reply can do it.
var large_gap: float = 5.0
var large_gap_wait: float = 1.0

## How fast this clock runs, as a share of real time: never less than
## 1 - max_ease, so it never stands still or goes back but by being set.
var rate: float = 1.0

## The replies that count, oldest first: each [when it came, how long it was
## under way, the host's clock less this PC's time].
var _heard: Array[Array] = []
var _large_for: float = 0.0


## The host's clock said `host_time`, in a reply asked for at `asked_at` that
## came at `now`. Late and out of order are both fine; nonsense is dropped.
func hear(host_time: float, asked_at: float, now: float) -> void:
	var round_trip := now - asked_at
	if not is_finite(host_time) or host_time < 0.0 or round_trip < 0.0 or round_trip > longest_round_trip:
		return
	while not _heard.is_empty() and now - float(_heard[0][0]) > memory:
		_heard.pop_front()
	_heard.append([now, round_trip, host_time + round_trip * 0.5 - now])


func has_heard() -> bool:
	return not _heard.is_empty()


## What the host's clock says at `now`, as far as can be known. Only once
## something has_heard.
func host_time(now: float) -> float:
	var quickest := INF
	for reply in _heard:
		quickest = minf(quickest, float(reply[1]))
	for i in range(_heard.size() - 1, -1, -1):
		if float(_heard[i][1]) <= quickest + slack:
			return now + float(_heard[i][2])
	return now


## Once a tick of `delta`, with this world's clock at `own_time`: works out `rate`
## for the next one. True when the gap is so large that the clock should be
## set to host_time() instead.
func follow(own_time: float, delta: float, now: float) -> bool:
	if not has_heard():
		return false
	var gap := host_time(now) - own_time
	_large_for = _large_for + delta if absf(gap) > large_gap else 0.0
	if _large_for >= large_gap_wait:
		_large_for = 0.0
		rate = 1.0
		return true
	rate = move_toward(rate, rate_for(gap), ease_change * delta)
	return false


## The rate that closes a `gap` (the host's clock less this one).
func rate_for(gap: float) -> float:
	var past := signf(gap) * maxf(absf(gap) - dead_zone, 0.0)
	return 1.0 + clampf(past / ease_time, -max_ease, max_ease)
