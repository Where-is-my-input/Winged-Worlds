class_name OnlineLink
extends Node
## What two games playing together say to each other. Each plays its own
## character and tells what it did; the host decides when a stage starts,
## restarts and ends. Every try at a stage has a number, so nothing said about
## an earlier one counts.

signal heard(kind: Kind, value: Variant)
## Where the character of the side view was on its player's tick `tick`.
signal seen(tick: int, at: Vector2, velocity: Vector2, grounded: bool, facing: int)

enum Kind {
	SEATS, START, GO, RESTART, LOBBY,
	LOADED, AGAIN,
	LEAP, STEP, KEY, ARRIVED, PAUSE,
}
## What each message carries, by who may say it.
const HOST_SAYS := {
	Kind.SEATS: TYPE_INT, Kind.START: TYPE_DICTIONARY, Kind.GO: TYPE_DICTIONARY,
	Kind.RESTART: TYPE_BOOL, Kind.LOBBY: TYPE_NIL,
}
const GUEST_SAYS := {Kind.LOADED: TYPE_NIL, Kind.AGAIN: TYPE_BOOL}
const BOTH_SAY := {
	Kind.LEAP: TYPE_NIL, Kind.STEP: TYPE_VECTOR2, Kind.KEY: TYPE_STRING,
	Kind.ARRIVED: TYPE_INT, Kind.PAUSE: TYPE_BOOL,
}
## These begin the next try.
const BEGINS: Array[Kind] = [Kind.START, Kind.RESTART, Kind.LOBBY]
## Further out than any stage reaches.
const FAR := 100000.0

## The number of this try.
var attempt := 0
## The try the guest has loaded, and the one the host let start, with what it said.
var loaded := -1
var started := -1
var start_values := {}

var session: NetSession:
	get: return get_parent() as NetSession


## A new partner: the count starts again.
func reset() -> void:
	attempt = 0
	loaded = -1
	started = -1


func say(kind: Kind, value: Variant = null) -> void:
	var to := session.other()
	if to == 0 or not session.in_session():
		return
	if kind in BEGINS:
		attempt += 1
	_hear.rpc_id(to, kind, attempt, value)


func show_place(tick: int, at: Vector2, velocity: Vector2, grounded: bool, facing: int) -> void:
	var to := session.other()
	if to != 0 and session.in_session():
		_see.rpc_id(to, attempt, tick, at, velocity, grounded, facing)


@rpc("any_peer", "call_remote", "reliable")
func _hear(kind: int, number: int, value: Variant) -> void:
	if not _is_from_partner(true):
		return
	var theirs := GUEST_SAYS if session.is_host() else HOST_SAYS
	var carries: int = theirs.get(kind, BOTH_SAY.get(kind, -1))
	if carries != typeof(value):
		return
	if kind in BEGINS:
		if number <= attempt:
			return
		attempt = number
	elif kind != Kind.SEATS and number != attempt:
		return
	# What was done in the last moments of the try before carries the new number too,
	# but always comes before the other side has loaded, or let start, the new one.
	if (BOTH_SAY.has(kind) or kind == Kind.AGAIN) and (loaded if session.is_host() else started) != attempt:
		return
	match kind:
		Kind.LOADED:
			loaded = number
		Kind.GO:
			start_values = value
			started = number
	heard.emit(kind, value)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _see(number: int, tick: int, at: Vector2, velocity: Vector2, grounded: bool, facing: int) -> void:
	if _is_from_partner(false) and number == attempt and is_near(at) and is_near(velocity):
		seen.emit(tick, at, velocity, grounded, -1 if facing < 0 else 1)


static func is_near(at: Vector2) -> bool:
	return at.is_finite() and at.abs().x < FAR and at.abs().y < FAR


func _is_from_partner(counted: bool) -> bool:
	if session.is_host() and counted:
		return session.request_sender() != 0
	var sender := multiplayer.get_remote_sender_id()
	return sender == session.other() if session.is_host() else sender == 1
