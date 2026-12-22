class_name WimiMatchmaker
extends Node
## Finds a partner over Steam by lobby tags, for a WimiNetSession: it looks
## for an open public lobby whose tags fit this player's and joins it, or opens
## a public lobby of its own (tagged, so others find it) and keeps looking
## while it waits, until someone joins it, it joins someone, or it is
## cancelled. What fits is the game's: `stages`, each a set of tag pairings,
## the later ones reached after a while (wider matches once the narrow ones
## found nobody).
##
##   var mm := WimiMatchmaker.new()
##   mm.session = net                                  # a WimiNetSession
##   mm.stages = [
##       {"match": {"offer": "want", "want": "offer"}},   # from the start
##       {"after": 25.0, "match": {"offer": "want"}},     # then also these
##   ]
##   add_child(mm)
##   mm.matched.connect(func(role: int) -> void: ...)  # WimiNetSession.Role
##   mm.start({"offer": "ja", "want": "pt"})
##   mm.cancel()
##
## A stage's "match" pairs a key of the other lobby's tags with a key of this
## player's: {"offer": "want"} wants a lobby whose "offer" is this player's
## "want". It is reached "after" seconds into the search (0 by default). Each
## round searches every stage reached so far, in order, and the first with a
## lobby to join wins: an earlier stage is always preferred.
##
## The lobby this player opens carries its tags, KEY_OPEN = OPEN while it waits
## for a partner, and KEY_STAGE, the stage it has reached (so others can tell
## whether it would find them too). Searches ask Steam only for lobbies with
## KEY_OPEN = OPEN, this game and protocol (the session's own filters) and a
## free place; once a partner is in, the lobby's KEY_OPEN is cleared, so no
## search finds it again.
##
## Two searchers who start at once both find nothing and both open a lobby;
## each then finds the other. The tie-break: when the lobby found would find
## this player's too (its stage pairs it with this player's tags), only the
## host of the higher lobby id gives way (leaves its lobby and joins the
## other); the lower one waits for it. Ids never change, so the two never swap
## places and never both leave. A lobby that would never find this player's is
## joined whatever its id: its host isn't coming. Nor is one the lower host
## has waited patience_rounds rounds for (its host's searches failing, say):
## it goes there all the same, so a host that should come and doesn't never
## keeps the two apart.
##
## A later stage needs both sides to have waited (with `both_waited`, the
## default): it joins only a lobby whose host has reached that stage too (its
## KEY_STAGE), so the wider match never takes a host who has just opened. The
## host's own door can check the same with accepts(the joiner's tags), turning
## away one who fits none of the stages it has reached.
##
## While its lobby has someone on the way in (a lobby member not on the roster
## yet, a peer at the door), a waiting host never leaves it: not to give way,
## not after patience_rounds, not for a later stage. It skips its rounds until
## that guest is in (a match) or gone (and searches on).
##
## A join that fails (the lobby gone, full, closed, refused at the door, or
## another version) goes back to searching, and that lobby isn't tried again
## in this search. Hand it `open_lobby` / `join_lobby` / `leave` when the game
## wraps the session's own calls (its names, its statuses); by default they
## are the session's host_steam(true), join_steam(id) and leave_session().
## While it runs, the session's lobby list (lobbies_listed) is its own: don't
## ask for another list on the same session meanwhile.

## The state changed (State).
signal state_changed(state: int)
## The search reached stage `stage` (0 as it starts or restarts).
signal stage_reached(stage: int)
## This player's own lobby is open and waiting.
signal lobby_opened(lobby_id: int)
## Joining a lobby found.
signal joining(lobby_id: int)
## A lobby couldn't be joined (or, with `lobby_id` 0, this player's own couldn't
## be opened): back to searching.
signal join_failed(lobby_id: int, reason: String)
## A partner: someone joined this player's lobby (role HOST), or this player
## is in someone's session (role GUEST). The search is over; the session goes
## on as any other.
signal matched(role: int)
## cancel() ended the search.
signal stopped

enum State { IDLE, SEARCHING, OPENING, WAITING, JOINING, MATCHED }

## Lobby tag: OPEN while its host waits for a partner, "" once one is in.
const KEY_OPEN := "match"
const OPEN := "open"
## Lobby tag: the stage its host's search has reached ("0", "1"...).
const KEY_STAGE := "match_stage"
## How soon a host with a guest on the way in looks again (ms).
const COMING_RECHECK_MS := 250

## Seconds between search rounds while waiting (Steam limits how often a game
## may search).
@export var search_interval: float = 4.0
## A search Steam never answers counts as empty after this long (seconds).
@export var search_timeout: float = 15.0
## Rounds this player waits for the host of a higher lobby that would find it
## too (see the tie-break) before going to that lobby all the same. Both
## leaving at once (only possible past this) costs a round: both joins fail
## and both search again.
@export var patience_rounds: int = 3
## A stage past the first is used only with a lobby whose host has reached it
## too (see the class doc). Off: a searcher at a later stage takes any lobby it
## pairs with, whatever stage its host is at.
@export var both_waited: bool = true
## The session to match with.
var session: WimiNetSession = null
## [{"match": {their key: my key}, "after": seconds}], in order of preference
## (see the class doc). Empty: one stage pairing each of the player's tags with
## the same key (lobbies tagged exactly as this player).
var stages: Array = []
## func() -> void, opens a public Steam lobby (default: session.host_steam(true)).
var open_lobby: Callable = Callable()
## func(lobby_id: int) -> void (default: session.join_steam(lobby_id)).
var join_lobby: Callable = Callable()
## func() -> void, out of the session (default: session.leave_session()).
var leave: Callable = Callable()

var state: int = State.IDLE
## The stage the search has reached.
var stage: int = 0
## This player's tags, as start() or set_tags() gave them (text values).
var tags: Dictionary = {}
## This player's open lobby while it waits, 0 for none.
var lobby_id: int = 0
## The lobby being joined, 0 for none.
var joining_id: int = 0
## Lobbies that failed to join in this search (id -> true): never tried again
## until the search restarts.
var failed: Dictionary = {}

## Rounds spent waiting for each higher lobby (see patience_rounds).
var _waited: Dictionary = {}

var _started_at: int = 0
var _next_round_at: int = 0
## The stage a round is asking about, -1 between rounds.
var _round_stage: int = -1
## A search is out (its answer is this matchmaker's); `_stale`: ignore it.
var _asking: bool = false
var _stale: bool = false
var _asked_at: int = 0
## This matchmaker's own leave() is under way: the session's ending is no news.
var _quiet: bool = false
## Whether the session's lobby_tags are this matchmaker's (cleared after).
var _tagged: bool = false
var _wired: WimiNetSession = null


func _enter_tree() -> void:
	_wire()


func _exit_tree() -> void:
	_unwire()


## Starts looking, with this player's `my_tags` (key -> text). False, and
## nothing done, without a session, without Steam, or while the session is in
## (or on its way into) a session: leave it first. The first search goes out
## after `wait` seconds: a game that starts again by itself when a partner leaves
## gives a longer one each time, so two who keep meeting and losing each other
## don't go round and round.
func start(my_tags: Dictionary, wait: float = 0.0) -> bool:
	if session == null or session.steam == null or not session.steam.available():
		return false
	if session.in_session() or session.is_connecting():
		return false
	if is_inside_tree():
		_wire()
	tags = _text_values(my_tags)
	_ensure_listed_keys()
	lobby_id = 0
	joining_id = 0
	_set_state(State.SEARCHING)
	_restart()
	_next_round_at += int(maxf(wait, 0.0) * 1000.0)
	_tag_session(false)
	return true


## New tags for this player: the search starts over (stage 0, every lobby
## tried again), and an open lobby is retagged now. A join under way is given
## up on. Outside a search it only keeps them for the next start().
func set_tags(my_tags: Dictionary) -> void:
	tags = _text_values(my_tags)
	if not is_active():
		return
	_ensure_listed_keys()
	if state == State.JOINING:
		_quietly_leave()
		joining_id = 0
		_set_state(State.SEARCHING)
	_restart()
	_tag_session(state == State.WAITING)


## Stops looking. An open lobby is closed and left, a join under way given up
## on. After a match the session is left as it is (the game ends it).
func cancel() -> void:
	var was := state
	if was == State.IDLE:
		return
	_stale = _asking
	_round_stage = -1
	if was == State.OPENING or was == State.WAITING or was == State.JOINING:
		_quietly_leave()
	if _tagged and session != null:
		session.lobby_tags = {}
		_tagged = false
	lobby_id = 0
	joining_id = 0
	_set_state(State.IDLE)
	if was != State.MATCHED:
		stopped.emit()


## Stops looking but keeps the session this player is in, its lobby closed to
## searches (say the game started without a partner). Half-way into a lobby,
## it is the same as cancel().
func close() -> void:
	if state == State.OPENING or state == State.JOINING or state == State.SEARCHING:
		cancel()
		return
	if state != State.WAITING:
		return
	_stale = _asking
	_round_stage = -1
	_tag_session(true, false)
	lobby_id = 0
	_set_state(State.IDLE)
	stopped.emit()


## Whether it is looking (searching, opening its lobby, waiting in it or
## joining one).
func is_active() -> bool:
	return state == State.SEARCHING or state == State.OPENING or state == State.WAITING \
		or state == State.JOINING


## Seconds since the search started (or last restarted); 0 when idle.
func elapsed() -> float:
	if state == State.IDLE:
		return 0.0
	return float(Time.get_ticks_msec() - _started_at) / 1000.0


## The stages in use (see `stages`).
func stage_list() -> Array:
	if not stages.is_empty():
		return stages
	var same := {}
	for key: Variant in tags:
		same[key] = key
	return [{"match": same}]


## The stage reached `seconds` into a search.
func stage_at(seconds: float) -> int:
	var reached := 0
	var list := stage_list()
	for i in list.size():
		if _stage_after(list[i]) <= seconds:
			reached = i
	return reached


## When stage `index` is reached (seconds into the search), -1 for no such
## stage.
func stage_starts(index: int) -> float:
	var list := stage_list()
	if index < 0 or index >= list.size():
		return -1.0
	return _stage_after(list[index])


## The Steam search for stage `index`: the lobbies it wants (see `stages`).
func filters_for(index: int) -> Dictionary:
	var list := stage_list()
	if index < 0 or index >= list.size():
		return {}
	return pairing(list[index], tags)


## What this player's lobby carries: its tags, KEY_OPEN and KEY_STAGE.
func lobby_tags_now(open: bool = true) -> Dictionary:
	var out := tags.duplicate()
	out[KEY_OPEN] = OPEN if open else ""
	out[KEY_STAGE] = str(stage)
	return out


## Whether the host of a lobby tagged `theirs` would find this player's lobby:
## one of the stages it has reached (its KEY_STAGE) pairs it with these tags
## (with both_waited, only up to the stage this player has reached: its search
## passes over a lobby whose host hasn't, as this one's does).
##
## Their stage is what their lobby said last, which can lag their search by a
## moment: with stages where a wider one makes one side find the other but not
## the other way round, both may judge on different stages for a round and
## both leave or both wait. Crossed-then-one-way stages can't, and
## patience_rounds and a failed join's return to searching end it anyway.
func would_find_me(theirs: Dictionary) -> bool:
	var list := stage_list()
	var reached := clampi(str(theirs.get(KEY_STAGE, "0")).to_int(), 0, list.size() - 1)
	if both_waited:
		reached = mini(reached, stage)
	var mine := lobby_tags_now()
	for i in reached + 1:
		if fits(mine, pairing(list[i], theirs)):
			return true
	return false


## Host, for its door: whether a joiner tagged `seeker` fits one of the stages
## this player's search has reached (its lobby is one that seeker's search
## could take with both_waited). Meant for while it waits (WAITING).
func accepts(seeker: Dictionary) -> bool:
	var list := stage_list()
	var mine := lobby_tags_now()
	for i in mini(stage, list.size() - 1) + 1:
		if fits(mine, pairing(list[i], _text_values(seeker))):
			return true
	return false


## The filters a searcher tagged `seeker` uses for `stage_def`: KEY_OPEN = OPEN
## and, for each pair, the other lobby's key = the seeker's value.
static func pairing(stage_def: Variant, seeker: Dictionary) -> Dictionary:
	var out := {KEY_OPEN: OPEN}
	var match_def: Variant = (stage_def as Dictionary).get("match", {}) if stage_def is Dictionary else {}
	if match_def is Dictionary:
		for their_key: Variant in match_def:
			out[str(their_key)] = str(seeker.get(str((match_def as Dictionary)[their_key]), ""))
	return out


## Whether a lobby tagged `lobby` passes `filters` (every value present and
## equal; an empty wanted value passes nothing).
static func fits(lobby: Dictionary, filters: Dictionary) -> bool:
	for key: Variant in filters:
		var wanted := str(filters[key])
		if wanted.is_empty() or str(lobby.get(key, "")) != wanted:
			return false
	return true


# --- Rounds ---------------------------------------------------------------------

func _process(_delta: float) -> void:
	if not is_active():
		return
	var now := Time.get_ticks_msec()
	var reached := stage_at(elapsed())
	if reached != stage:
		stage = reached
		_tag_session(state == State.WAITING)
		stage_reached.emit(stage)
	if _asking and now - _asked_at > int(search_timeout * 1000.0):
		# Steam never answered: none found.
		_asking = false
		_stale = false
		_round_stage = -1
		_end_round()
		return
	if (state == State.SEARCHING or state == State.WAITING) and not _asking and _round_stage < 0 \
			and now >= _next_round_at:
		if _someone_coming():
			# A guest on the way into this lobby: it isn't left under them; the
			# rounds go on once they are in (a match) or gone.
			_next_round_at = now + COMING_RECHECK_MS
			return
		_round_stage = 0
		_ask(0)


func _ask(index: int) -> void:
	_asking = true
	_asked_at = Time.get_ticks_msec()
	session.request_lobbies(true, filters_for(index), 1)


func _on_lobbies_listed(entries: Array) -> void:
	if not _asking:
		return
	_asking = false
	if _stale:
		_stale = false
		_round_stage = -1
		return
	if _round_stage < 0 or not (state == State.SEARCHING or state == State.WAITING):
		_round_stage = -1
		return
	var choice := _choose(entries, _round_stage)
	if choice > 0 and _someone_coming():
		choice = -1
	if choice > 0:
		_round_stage = -1
		_join(choice)
		return
	if choice < 0:
		# A lobby that finds this one too will come here (see the tie-break).
		_round_stage = -1
		_next_round_at = Time.get_ticks_msec() + int(search_interval * 1000.0)
		return
	if _round_stage < stage:
		_round_stage += 1
		_ask(_round_stage)
		return
	_round_stage = -1
	_end_round()


## The round found nothing: wait for the next one, in this player's own lobby
## (opened now if there is none yet).
func _end_round() -> void:
	_next_round_at = Time.get_ticks_msec() + int(search_interval * 1000.0)
	if state == State.SEARCHING:
		_open()


## The lobby to join out of `entries` for stage `index`: its id, -1 when the
## best thing is to wait (a lobby that finds this one too, whose host gives
## way; after patience_rounds rounds of it, it is joined all the same), 0 for
## none.
func _choose(entries: Array, index: int) -> int:
	var wanted := filters_for(index)
	var best := 0
	var wait := false
	for item: Variant in entries:
		if not item is Dictionary:
			continue
		var entry: Dictionary = item
		var id := int(entry.get("id", 0))
		if id <= 0 or id == lobby_id or failed.has(id):
			continue
		var extra: Variant = entry.get("extra", {})
		var theirs: Dictionary = extra if extra is Dictionary else {}
		if not fits(theirs, wanted):
			continue
		if both_waited and index > 0 and str(theirs.get(KEY_STAGE, "0")).to_int() < index:
			# Its host hasn't waited that long yet (see both_waited).
			continue
		var most := int(entry.get("max", 0))
		if most > 0 and int(entry.get("players", 0)) >= most:
			continue
		if lobby_id > 0 and would_find_me(theirs) and id > lobby_id \
				and int(_waited.get(id, 0)) < patience_rounds:
			_waited[id] = int(_waited.get(id, 0)) + 1
			wait = true
			continue
		if best == 0 or id < best:
			best = id
	if best > 0:
		return best
	return -1 if wait else 0


## Waiting in its lobby with a guest on the way in (see the class doc).
func _someone_coming() -> bool:
	return state == State.WAITING and session != null and session.guests_on_the_way() > 0


func _join(id: int) -> void:
	if lobby_id > 0:
		_quietly_leave()
		lobby_id = 0
	joining_id = id
	_set_state(State.JOINING)
	joining.emit(id)
	if join_lobby.is_valid():
		join_lobby.call(id)
	else:
		session.join_steam(id)


func _open() -> void:
	_set_state(State.OPENING)
	_tag_session(false)
	if open_lobby.is_valid():
		open_lobby.call()
	else:
		session.host_steam(true)


func _matched(role: int) -> void:
	_stale = _asking
	_round_stage = -1
	joining_id = 0
	if role == WimiNetSession.Role.HOST:
		_tag_session(true, false)
	_set_state(State.MATCHED)
	matched.emit(role)


# --- The session ------------------------------------------------------------------

func _on_session_started(role: int) -> void:
	if state == State.OPENING and role == WimiNetSession.Role.HOST:
		lobby_id = session.steam_lobby
		_set_state(State.WAITING)
		_next_round_at = Time.get_ticks_msec() + int(search_interval * 1000.0)
		lobby_opened.emit(lobby_id)
	elif state == State.JOINING and role == WimiNetSession.Role.GUEST:
		_matched(role)


func _on_peer_joined(peer_id: int, _info: Dictionary) -> void:
	if state == State.WAITING and peer_id != 1 and session.is_host():
		_matched(WimiNetSession.Role.HOST)


func _on_connection_failed(reason: String) -> void:
	if _quiet:
		return
	match state:
		State.OPENING:
			_set_state(State.SEARCHING)
			_next_round_at = Time.get_ticks_msec() + int(search_interval * 1000.0)
			join_failed.emit(0, reason)
		State.JOINING:
			_join_gave_out(reason)


func _on_session_ended(reason: String) -> void:
	if _quiet:
		return
	match state:
		State.JOINING:
			_join_gave_out(reason)
		State.OPENING, State.WAITING:
			lobby_id = 0
			_set_state(State.SEARCHING)
			_next_round_at = Time.get_ticks_msec()
		_:
			if _tagged and not is_active():
				session.lobby_tags = {}
				_tagged = false
			if state == State.MATCHED:
				_set_state(State.IDLE)


func _join_gave_out(reason: String) -> void:
	var id := joining_id
	if id > 0:
		failed[id] = true
	joining_id = 0
	_set_state(State.SEARCHING)
	_next_round_at = Time.get_ticks_msec()
	join_failed.emit(id, reason)


# --- Helpers ----------------------------------------------------------------------

func _restart() -> void:
	failed.clear()
	_waited.clear()
	stage = 0
	_started_at = Time.get_ticks_msec()
	_next_round_at = _started_at
	_stale = _asking
	_round_stage = -1
	stage_reached.emit(0)


## The session's lobby tags become this player's (published now with
## `publish`, on its open lobby).
func _tag_session(publish: bool, open: bool = true) -> void:
	if session == null:
		return
	_tagged = true
	if publish:
		session.set_lobby_tags(lobby_tags_now(open))
	else:
		session.lobby_tags = lobby_tags_now(open)


func _quietly_leave() -> void:
	_quiet = true
	if leave.is_valid():
		leave.call()
	else:
		session.leave_session()
	_quiet = false


## A search lists only config.extra_lobby_keys back: the tags must be there.
func _ensure_listed_keys() -> void:
	if session == null or session.config == null:
		return
	var keys := session.config.extra_lobby_keys
	var wanted: Array = tags.keys()
	wanted.append_array([KEY_OPEN, KEY_STAGE])
	for stage_def: Variant in stage_list():
		if stage_def is Dictionary and (stage_def as Dictionary).get("match", {}) is Dictionary:
			var match_def: Dictionary = (stage_def as Dictionary)["match"]
			wanted.append_array(match_def.keys())
			wanted.append_array(match_def.values())
	for key: Variant in wanted:
		var name := str(key)
		if not name.is_empty() and not keys.has(name):
			keys.append(name)
	session.config.extra_lobby_keys = keys


func _set_state(value: int) -> void:
	if value == state:
		return
	state = value
	state_changed.emit(value)


func _wire() -> void:
	if session == _wired:
		return
	_unwire()
	if session == null:
		return
	_wired = session
	for wire: Array in _wires(session):
		(wire[0] as Signal).connect(wire[1] as Callable)


func _unwire() -> void:
	if _wired != null and is_instance_valid(_wired):
		for wire: Array in _wires(_wired):
			if (wire[0] as Signal).is_connected(wire[1] as Callable):
				(wire[0] as Signal).disconnect(wire[1] as Callable)
	_wired = null


func _wires(on: WimiNetSession) -> Array:
	return [[on.session_started, _on_session_started], [on.session_ended, _on_session_ended],
		[on.connection_failed, _on_connection_failed], [on.peer_joined, _on_peer_joined],
		[on.lobbies_listed, _on_lobbies_listed]]


static func _stage_after(stage_def: Variant) -> float:
	if stage_def is Dictionary:
		var after: Variant = (stage_def as Dictionary).get("after", 0.0)
		if after is float or after is int:
			return float(after)
	return 0.0


static func _text_values(raw: Dictionary) -> Dictionary:
	var out := {}
	for key: Variant in raw:
		out[str(key)] = str(raw[key])
	return out
