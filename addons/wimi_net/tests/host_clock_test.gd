extends WimiTestCase

## WimiHostClock: how a guest's clock follows the host's. Played out on made-up time:
## a host's clock, replies that take as long as each test says, and the guest's own
## clock stepped by the rate it is given.

const TICK := 1.0 / 60.0

var _clock: WimiHostClock
## This PC's time, the host's clock and this world's.
var _now := 0.0
var _host := 0.0
var _own := 0.0
var _ask_in := 0.0
## Replies on their way: [when they come, when they were asked for, the host's clock].
var _coming: Array[Array] = []
## How long the way there and the way back take, seconds, each worked out afresh.
var _there := func() -> float: return 0.02
var _back := func() -> float: return 0.02
## Of every tick since the start: the least and the most this clock moved, as a share
## of the tick, and how often it was to be set.
var _least_step := INF
var _most_step := -INF
var _set_count := 0


func before_each() -> void:
	_clock = WimiHostClock.new()
	_now = 1000.0
	_host = 5000.0
	_own = 5000.0
	_ask_in = 0.0
	_coming.clear()
	_there = func() -> float: return 0.02
	_back = func() -> float: return 0.02
	_least_step = INF
	_most_step = -INF
	_set_count = 0


## `seconds` of play. The host's clock when a message gets there is what it is now
## and the way there on.
func _play(seconds: float) -> void:
	for i in int(round(seconds / TICK)):
		_now += TICK
		_host += TICK
		_ask_in -= TICK
		if _ask_in <= 0.0:
			_ask_in = _clock.ask_interval
			var there: float = _there.call()
			var back: float = _back.call()
			_coming.append([_now + there + back, _now, _host + there])
		for reply: Array in _coming.duplicate():
			if float(reply[0]) <= _now:
				_coming.erase(reply)
				_clock.hear(reply[2], reply[1], reply[0])
		var before := _own
		_own += TICK * _clock.rate
		_least_step = minf(_least_step, (_own - before) / TICK)
		_most_step = maxf(_most_step, (_own - before) / TICK)
		if _clock.follow(_own, TICK, _now):
			_own = _clock.host_time(_now)
			_set_count += 1


func _gap() -> float:
	return _host - _own


func test_with_nothing_heard_it_runs_on_time() -> void:
	check(not _clock.has_heard())
	check(not _clock.follow(123.0, TICK, 1.0))
	check_eq(_clock.rate, 1.0)


func test_a_clock_that_agrees_is_left_alone() -> void:
	_play(10.0)
	check_eq(_clock.rate, 1.0)
	check_near(_least_step, 1.0, 0.000001, "not a tick slower")
	check_near(_most_step, 1.0, 0.000001, "nor faster")


func test_ahead_it_runs_slow_until_they_agree() -> void:
	# A host that stood still for 2 s, less the 8 ticks it catches up on.
	_own += 1.87
	_play(5.0)
	check_lt(absf(_gap()), 1.0, "half of it gone in 5 s")
	_play(7.0)
	check_lt(absf(_gap()), 0.05, "all of it in 12 s")
	check_gt(_least_step, 1.0 - _clock.max_ease - 0.0001, "never slower than a quarter less, so never back")
	check_lt(_most_step, 1.0001, "and not too far, to come back again")
	check_eq(_set_count, 0)


func test_behind_it_runs_fast_until_they_agree() -> void:
	_own -= 1.87
	_play(12.0)
	check_lt(absf(_gap()), 0.05)
	check_lt(_most_step, 1.0 + _clock.max_ease + 0.0001)
	check_gt(_least_step, 0.9999, "and not too far")
	check_eq(_set_count, 0)


func test_the_rate_itself_changes_smoothly() -> void:
	_own += 3.0
	var last := _clock.rate
	var worst := 0.0
	for i in 900:
		_play(TICK)
		worst = maxf(worst, absf(_clock.rate - last))
		last = _clock.rate
	check_lt(worst, _clock.ease_change * TICK + 0.0001)


func test_a_large_gap_is_set_at_once() -> void:
	_own += _clock.large_gap + 3.0
	_play(_clock.large_gap_wait + 0.5)
	check_eq(_set_count, 1, "once")
	check_lt(absf(_gap()), 0.03)
	_play(5.0)
	check_eq(_set_count, 1, "and that is that")
	_own -= _clock.large_gap + 3.0
	_play(_clock.large_gap_wait + 0.5)
	check_eq(_set_count, 2, "behind as well as ahead")


func test_just_under_a_large_gap_is_eased() -> void:
	_own += _clock.large_gap - 0.1
	_play(30.0)
	check_eq(_set_count, 0)
	check_lt(absf(_gap()), 0.05)


func test_the_travel_time_is_allowed_for() -> void:
	_there = func() -> float: return 0.15
	_back = func() -> float: return 0.15
	_play(20.0)
	check_lt(absf(_gap()), 0.05, "300 ms there and back")


func test_jitter_hardly_moves_it() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 712
	# 30 to 60 ms each way, and one in five held up by as much as 0.4 s, which also
	# has later replies overtake it.
	_there = func() -> float: return rng.randf_range(0.03, 0.06) + (rng.randf_range(0.0, 0.4) if rng.randf() < 0.2 else 0.0)
	_back = func() -> float: return rng.randf_range(0.03, 0.06) + (rng.randf_range(0.0, 0.4) if rng.randf() < 0.2 else 0.0)
	var worst := 0.0
	for i in 60:
		_play(1.0)
		worst = maxf(worst, absf(_gap()))
	check_lt(worst, 0.06, "in a minute")
	check_gt(_least_step, 0.95)
	check_lt(_most_step, 1.05)
	check_eq(_set_count, 0)


func test_a_reply_held_up_is_not_believed_over_a_quicker_one() -> void:
	_clock.hear(5000.0, 9.96, 10.0)
	_clock.hear(5000.25, 9.4, 10.3)
	check_near(_clock.host_time(10.3), 5000.32, 0.001, "0.9 s on the way says little")
	_clock.hear(4998.5, 10.26, 10.32)
	check_near(_clock.host_time(10.32), 4998.53, 0.001, "one as quick, and newer, does: the host stood still")


func test_an_older_reply_that_comes_late_changes_nothing() -> void:
	_clock.hear(5001.0, 10.98, 11.0)
	_clock.hear(5000.5, 10.48, 11.02)
	check_near(_clock.host_time(11.02), 5001.03, 0.001)


func test_only_slow_replies_are_better_than_none_but_not_too_slow() -> void:
	_clock.hear(5000.0, 9.2, 10.0)
	check_near(_clock.host_time(10.0), 5000.4, 0.001)
	var deaf := WimiHostClock.new()
	deaf.hear(5000.0, 8.9, 10.0)
	check(not deaf.has_heard(), "more than a second under way")


func test_nonsense_is_dropped() -> void:
	for bad: Array in [[NAN, 9.9], [INF, 9.9], [-1.0, 9.9], [5000.0, 10.5]]:
		_clock.hear(bad[0], bad[1], 10.0)
	check(not _clock.has_heard())


func test_a_guest_that_stood_still_knows_at_once() -> void:
	_play(5.0)
	# 3 s in which nothing here ran, and nothing was asked.
	_now += 3.0
	_host += 3.0
	check(not _clock.follow(_own, TICK, _now))
	check_gt(_clock.rate, 1.0, "before any reply")
	_play(16.0)
	check_lt(absf(_gap()), 0.05)
	check_eq(_set_count, 0)


func test_a_silent_host_is_taken_to_run_on() -> void:
	_play(5.0)
	_there = func() -> float: return 1000.0
	_play(8.0)
	check_lt(absf(_gap()), 0.03)
