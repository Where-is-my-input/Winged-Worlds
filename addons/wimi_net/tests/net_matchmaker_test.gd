extends "net_case.gd"
## WimiMatchmaker on WimiFakeSteam (its "Steam" peers localhost ENet, so the
## whole path runs: public lobbies with tags, searches with filters, the door):
## two players whose tags pair up meet, a third with other tags never sees
## them, two who press at once still end in one session (the higher lobby
## gives way), the wider stage after its wait (and only with a host who has
## waited too), a waiting host never leaving a guest on the way in, full and
## closed lobbies passed over, a failed join back to searching, cancelling and
## closing, retagging, and the session's lobby_tags and search filters underneath. From
## Understand's N15 (find a partner by language).

## Crossed languages: they offer what I want and want what I offer.
const CROSSED := [{"match": {"offer": "want", "want": "offer"}}]

var _ports: Array[int] = []


func after_each() -> void:
	_ports.clear()
	await super.after_each()


## A player searching with `tags` on its own fake Steam (`steam_id`), its
## session for two players.
func _searcher(label: String, steam_id: int, stages: Array = CROSSED) -> WimiMatchmaker:
	var config := make_config()
	config.max_players = 2
	var fake := WimiFakeSteam.new(steam_id, label)
	fake.peer_port = _port()
	var net := make_side(label, config, func(n: WimiNetSession) -> void: n.use_steam_service(fake))
	var mm := WimiMatchmaker.new()
	mm.name = "Matchmaker"
	mm.session = net
	mm.search_interval = 0.2
	mm.stages = stages.duplicate(true)
	net.add_child(mm)
	return mm


func _port() -> int:
	var port := free_port()
	while _ports.has(port):
		port += 1
	_ports.append(port)
	return port


func _fake(mm: WimiMatchmaker) -> WimiFakeSteam:
	return mm.session.steam as WimiFakeSteam


func _lobby_data(lobby: int) -> Dictionary:
	var lobbies: Dictionary = WimiFakeSteam.world.get("lobbies", {})
	if not lobbies.has(lobby):
		return {}
	return (lobbies[lobby] as Dictionary)["data"]


func _open_lobbies() -> Array:
	var out: Array = []
	var lobbies: Dictionary = WimiFakeSteam.world.get("lobbies", {})
	for id: int in lobbies:
		var lobby: Dictionary = lobbies[id]
		if bool(lobby["joinable"]) and String((lobby["data"] as Dictionary).get(WimiMatchmaker.KEY_OPEN, "")) == WimiMatchmaker.OPEN:
			out.append(id)
	return out


func _waiting(mm: WimiMatchmaker) -> bool:
	return mm.state == WimiMatchmaker.State.WAITING


func _matched(mm: WimiMatchmaker) -> bool:
	return mm.state == WimiMatchmaker.State.MATCHED


# --- Meeting ----------------------------------------------------------------------

func test_two_crossed_players_meet() -> void:
	var ana := _searcher("Ana", 1001)
	var ana_matched := record(ana.matched)
	check(ana.start({"offer": "pt", "want": "ja"}), "Ana starts")
	check(await wait_until(func() -> bool: return _waiting(ana)), "nobody yet: Ana opens a lobby and waits")
	var lobby := ana.lobby_id
	check_eq(_fake(ana).made, [[true, 2, 1]], "a public lobby for two")
	var data := _lobby_data(lobby)
	check_eq([data.get("offer"), data.get("want"), data.get(WimiMatchmaker.KEY_OPEN), data.get(WimiMatchmaker.KEY_STAGE)],
		["pt", "ja", "open", "0"], "tagged with her tags, open, stage 0")
	check_eq(data.get(WimiSteamLobbies.KEY_GAME), ana.session.config.game_tag, "and the game's own data")

	var bia := _searcher("Bia", 2002)
	var bia_matched := record(bia.matched)
	check(bia.start({"offer": "ja", "want": "pt"}), "Bia starts")
	check(await wait_until(func() -> bool: return _matched(ana) and _matched(bia)), "they meet")
	check_eq(ana_matched, [[WimiNetSession.Role.HOST]], "Ana hosts")
	check_eq(bia_matched, [[WimiNetSession.Role.GUEST]], "Bia joins")
	check_eq(_fake(bia).joined, [lobby], "Bia joined Ana's lobby")
	check_eq(_fake(bia).made, [], "without opening one of her own")
	check_eq(_fake(bia).searches[0], [true, {"match": "open", "offer": "pt", "want": "ja"}, 1],
		"her search: open lobbies offering what she wants and wanting what she offers, with a place free")
	check(await wait_until(func() -> bool: return ana.session.players.size() == 2 and bia.session.players.size() == 2),
		"both on the roster")
	check_eq(String(_lobby_data(lobby).get(WimiMatchmaker.KEY_OPEN, "?")), "", "Ana's lobby is closed to searches")
	check(_open_lobbies().is_empty(), "no lobby left open for matching")


func test_two_pressing_at_once_end_in_one_session() -> void:
	var ana := _searcher("Ana", 1001)
	var bia := _searcher("Bia", 2002)
	var opened := {}
	ana.lobby_opened.connect(func(id: int) -> void: opened["ana"] = id)
	bia.lobby_opened.connect(func(id: int) -> void: opened["bia"] = id)
	var ana_failures := record(ana.join_failed)
	var bia_failures := record(bia.join_failed)
	check(ana.start({"offer": "pt", "want": "ja"}) and bia.start({"offer": "ja", "want": "pt"}), "both start in one frame")
	check(await wait_until(func() -> bool: return _matched(ana) and _matched(bia), 8.0), "they still meet")
	check(opened.has("ana") and opened.has("bia"), "both had found nobody and opened a lobby (%s)" % [opened])
	var low := mini(int(opened.get("ana", 0)), int(opened.get("bia", 0)))
	var high := maxi(int(opened.get("ana", 0)), int(opened.get("bia", 0)))
	var host := ana if int(opened.get("ana", 0)) == low else bia
	var guest := bia if host == ana else ana
	check(host.session.is_host() and guest.session.is_guest(), "the lower lobby's host hosts the session")
	check_eq(_fake(guest).joined, [low], "the higher one gave way and joined the lower lobby")
	check_eq(_fake(guest).left, [high], "leaving its own")
	check_eq(_fake(host).left, [], "the lower one never left its lobby")
	check_eq([ana_failures, bia_failures], [[], []], "no join failed on the way")
	check(not (WimiFakeSteam.world["lobbies"] as Dictionary).has(high), "one lobby left, not two")


func test_a_third_with_other_tags_never_sees_them() -> void:
	var cal := _searcher("Cal", 3003)
	var cal_lists := record(cal.session.lobbies_listed)
	check(cal.start({"offer": "fr", "want": "de"}), "Cal starts")
	var ana := _searcher("Ana", 1001)
	check(ana.start({"offer": "pt", "want": "ja"}), "Ana starts")
	check(await wait_until(func() -> bool: return _waiting(ana) and _waiting(cal)), "both wait in their lobbies")
	var bia := _searcher("Bia", 2002)
	check(bia.start({"offer": "ja", "want": "pt"}), "Bia starts")
	check(await wait_until(func() -> bool: return _matched(ana) and _matched(bia)), "Ana and Bia meet")
	await wait_until(func() -> bool: return false, 0.8)
	check(_waiting(cal), "Cal is still waiting")
	check_eq(_fake(cal).joined, [], "Cal joined nobody")
	check(not _fake(bia).joined.has(cal.lobby_id) and not _fake(ana).joined.has(cal.lobby_id), "nobody joined Cal")
	var seen := 0
	for args: Array in cal_lists:
		seen += (args[0] as Array).size()
	check(cal_lists.size() >= 3, "Cal kept searching (%d searches)" % cal_lists.size())
	check_eq(seen, 0, "and never saw a lobby")


# --- Stages ------------------------------------------------------------------------

func test_one_way_after_the_wait() -> void:
	var stages := [{"match": {"offer": "want", "want": "offer"}}, {"after": 1.2, "match": {"offer": "want"}}]
	var ana := _searcher("Ana", 1001, stages)
	check(ana.start({"offer": "pt", "want": "en"}), "Ana starts")
	check(await wait_until(func() -> bool: return _waiting(ana)), "Ana waits")
	var bia := _searcher("Bia", 2002, stages)
	var stage_seen := {}
	bia.stage_reached.connect(func(s: int) -> void:
		if s == 1 and bia.lobby_id > 0:
			stage_seen["tag"] = String(_lobby_data(bia.lobby_id).get(WimiMatchmaker.KEY_STAGE, "")))
	check(bia.start({"offer": "ja", "want": "pt"}), "Bia starts: Ana offers what she wants, but doesn't want hers")
	check(await wait_until(func() -> bool: return _waiting(bia)), "no crossed match: Bia opens her own lobby")
	await wait_until(func() -> bool: return false, 0.4)
	check(_waiting(bia) and _waiting(ana), "before the wait, no one-way match")
	check(await wait_until(func() -> bool: return _matched(ana) and _matched(bia), 3.0), "after it, Bia joins Ana")
	check_eq(stage_seen.get("tag", ""), "1", "her lobby said she had reached stage 1")
	check(bia.session.is_guest() and ana.session.is_host(), "Bia in Ana's session, whatever the lobby ids")

	# With only the crossed stage, a one-way pair never meets.
	var cal := _searcher("Cal", 3003)
	var dan := _searcher("Dan", 4004)
	check(cal.start({"offer": "pt", "want": "en"}) and dan.start({"offer": "ja", "want": "pt"}), "two more start")
	await wait_until(func() -> bool: return false, 1.5)
	check(_waiting(cal) and _waiting(dan), "without a one-way stage they keep waiting")


func test_a_one_way_match_needs_both_to_have_waited() -> void:
	var stages := [{"match": {"offer": "want", "want": "offer"}}, {"after": 2.0, "match": {"offer": "want"}}]
	var bia := _searcher("Bia", 2002, stages)
	check(bia.start({"offer": "ja", "want": "pt"}), "Bia starts")
	check(await wait_until(func() -> bool: return _waiting(bia) and bia.stage == 1, 4.0),
		"she waits until her search takes one-way matches")
	var ana := _searcher("Ana", 1001, stages)
	check(ana.start({"offer": "pt", "want": "en"}), "Ana, who offers what Bia wants, starts")
	check(await wait_until(func() -> bool: return _waiting(ana)), "Ana opens a lobby")
	var ana_lobby := ana.lobby_id
	await wait_until(func() -> bool: return false, 0.6)
	check(_waiting(ana) and _waiting(bia), "Ana has just opened: Bia doesn't take her yet")
	check(not _fake(bia).joined.has(ana_lobby), "Bia never tried her lobby")
	check_eq(String(_lobby_data(ana_lobby).get(WimiMatchmaker.KEY_STAGE, "")), "0", "Ana's lobby says stage 0")

	var cal := _searcher("Cal", 3003, stages)
	check(cal.start({"offer": "en", "want": "pt"}), "Cal, crossed with Ana, starts")
	check(await wait_until(func() -> bool: return _matched(ana) and _matched(cal), 3.0), "Cal still gets Ana")
	check(ana.stage == 0 or ana.state == WimiMatchmaker.State.MATCHED, "before her wait was over")
	check(_waiting(bia), "Bia waits on")

	var dan := _searcher("Dan", 4004, stages)
	var dan_reached := {}
	dan.stage_reached.connect(func(s: int) -> void:
		if s == 1:
			dan_reached["at"] = Time.get_ticks_msec())
	var bia_joining := {}
	bia.joining.connect(func(_id: int) -> void: bia_joining["at"] = Time.get_ticks_msec())
	check(dan.start({"offer": "pt", "want": "en"}), "Dan, one-way for Bia, starts")
	check(await wait_until(func() -> bool: return _matched(dan) and _matched(bia), 5.0),
		"once both have waited, the one-way pair meets")
	check(dan_reached.has("at") and bia_joining.has("at")
		and int(bia_joining.get("at", 0)) >= int(dan_reached.get("at", 0)),
		"Bia went to Dan only after his wait was over too")
	check(bia.session.is_guest() and dan.session.is_host(), "Bia in Dan's session")


func test_a_waiting_host_stays_for_a_guest_on_the_way_in() -> void:
	var config := make_config()
	var data := WimiSteamLobbies.host_data(config, "Lower", "", 1, 2)
	# Crossed with Ana and lower than hers, but closed for now.
	data.merge({"offer": "ja", "want": "pt", WimiMatchmaker.KEY_OPEN: "", WimiMatchmaker.KEY_STAGE: "0"})
	var lower := WimiFakeSteam.add_lobby(9009, data, true, true, 2)
	var ana := _searcher("Ana", 1001)
	ana.session.config.steam_member_wait = 2.0
	# Her Steam is slow to see who is in her lobby: a joiner stays at her door.
	_fake(ana).hide_members = true
	var ana_failed := record(ana.join_failed)
	check(ana.start({"offer": "pt", "want": "ja"}), "Ana starts")
	check(await wait_until(func() -> bool: return _waiting(ana)), "Ana waits in her lobby")
	var lobby := ana.lobby_id
	check(lobby > lower, "her lobby is the higher one")
	check_eq(ana.session.guests_on_the_way(), 0, "nobody on the way in yet")
	# Someone in her Steam lobby, not connected yet, counts.
	var lurker := WimiFakeSteam.new(3003, "Cal")
	add_node(lurker)
	lurker.join_lobby(lobby)
	check(await wait_until(func() -> bool: return ana.session.guests_on_the_way() == 1), "a lobby member counts")
	lurker.leave_lobby(lobby)
	check_eq(ana.session.guests_on_the_way(), 0, "gone, they don't")

	var guest := make_side("Guest", make_config(), func(n: WimiNetSession) -> void:
		n.use_steam_service(WimiFakeSteam.new(2002, "Bia")))
	guest.join_steam(lobby)
	var sm := ana.session.multiplayer as SceneMultiplayer
	check(await wait_until(func() -> bool: return not sm.get_authenticating_peers().is_empty()), "a guest is at her door")
	# Her Steam hasn't seen the guest in the lobby yet (as real Steam can lag):
	# the peer at the door is all she knows of them.
	(((WimiFakeSteam.world["lobbies"] as Dictionary)[lobby] as Dictionary)["members"] as Array).erase(2002)
	check_eq(ana.session.guests_on_the_way(), 1, "the peer at the door counts")
	_lobby_data(lower)[WimiMatchmaker.KEY_OPEN] = WimiMatchmaker.OPEN
	await wait_until(func() -> bool: return false, 1.0)
	check(_waiting(ana) and ana.lobby_id == lobby, "a lower lobby that would find her opens: she stays")
	check(not _fake(ana).joined.has(lower), "never going there under her guest")
	check_eq(_fake(ana).left, [], "nor leaving her lobby")
	check(ana.session.guests_on_the_way() > 0 or guest.is_connecting(), "the guest still on the way in")
	check(await wait_until(func() -> bool: return not guest.in_session() and not guest.is_connecting(), 4.0),
		"the guest is turned away (not seen in the lobby)")
	check(await wait_until(func() -> bool: return _fake(ana).joined.has(lower), 3.0),
		"with nobody on the way in, she gives way to the lower lobby after all")
	check(ana_failed.size() <= 1, "(its host isn't there: that join fails and she searches on)")


func test_full_closed_and_ended_lobbies_are_passed_over() -> void:
	var config := make_config()
	var tags := {"offer": "pt", "want": "ja", WimiMatchmaker.KEY_OPEN: WimiMatchmaker.OPEN, WimiMatchmaker.KEY_STAGE: "0"}
	var full_data := WimiSteamLobbies.host_data(config, "Full", "", 2, 2)
	full_data.merge(tags)
	var full := WimiFakeSteam.add_lobby(7001, full_data, true, true, 1)
	var closed_data := WimiSteamLobbies.host_data(config, "Matched", "", 1, 2)
	closed_data.merge(tags)
	closed_data[WimiMatchmaker.KEY_OPEN] = ""
	var closed := WimiFakeSteam.add_lobby(7002, closed_data, true, true, 2)
	var ended_data := WimiSteamLobbies.host_data(config, "Ended", "", 1, 2, false)
	ended_data.merge(tags)
	var ended := WimiFakeSteam.add_lobby(7003, ended_data, true, true, 2)
	var bia := _searcher("Bia", 2002)
	check(bia.start({"offer": "ja", "want": "pt"}), "Bia starts")
	check(await wait_until(func() -> bool: return _waiting(bia)), "she opens her own lobby")
	check_eq(_fake(bia).joined, [], "joining none of them (%d full, %d closed, %d ended)" % [full, closed, ended])
	# A list that still shows a full lobby (Steam's count late): passed over too.
	var entry := {"id": 9, "players": 2, "max": 2, "extra": tags}
	check_eq(bia._choose([entry], 0), 0, "a full lobby in the list isn't chosen")
	entry["players"] = 1
	check_eq(bia._choose([entry], 0), 9, "with a place free it is")


func test_a_failed_join_goes_back_to_searching() -> void:
	var config := make_config()
	var data := WimiSteamLobbies.host_data(config, "Ghost", "", 1, 2)
	data.merge({"offer": "pt", "want": "ja", WimiMatchmaker.KEY_OPEN: WimiMatchmaker.OPEN, WimiMatchmaker.KEY_STAGE: "0"})
	# Its owner hosts no peer: joining it fails after entering the lobby.
	var ghost := WimiFakeSteam.add_lobby(9009, data, true, true, 2)
	var bia := _searcher("Bia", 2002)
	var failed := record(bia.join_failed)
	check(bia.start({"offer": "ja", "want": "pt"}), "Bia starts")
	check(await wait_until(func() -> bool: return not failed.is_empty()), "the join fails")
	check_eq(failed[0][0] if not failed.is_empty() else 0, ghost, "for that lobby")
	check(await wait_until(func() -> bool: return _waiting(bia)), "back to searching: she opens her own lobby")
	await wait_until(func() -> bool: return false, 0.8)
	check_eq(_fake(bia).joined.count(ghost), 1, "and never tries that lobby again")
	check(_fake(bia).searches.size() >= 3, "while she keeps searching")


# --- Cancel, close, retag -----------------------------------------------------------

func test_cancel_closes_the_open_lobby() -> void:
	var ana := _searcher("Ana", 1001)
	var stopped := record(ana.stopped)
	check(ana.start({"offer": "pt", "want": "ja"}), "Ana starts")
	check(await wait_until(func() -> bool: return _waiting(ana)), "Ana waits")
	var lobby := ana.lobby_id
	ana.cancel()
	check_eq(ana.state, WimiMatchmaker.State.IDLE, "idle")
	check_eq(stopped.size(), 1, "stopped said")
	check(not ana.session.in_session() and not ana.session.is_connecting(), "out of the session")
	check(not (WimiFakeSteam.world["lobbies"] as Dictionary).has(lobby), "her lobby is gone")
	check_eq(ana.session.lobby_tags, {}, "the session's lobby tags are cleared")
	var bia := _searcher("Bia", 2002)
	check(bia.start({"offer": "ja", "want": "pt"}), "Bia starts")
	check(await wait_until(func() -> bool: return _waiting(bia)), "Bia finds nobody and waits")
	check_eq(_fake(bia).joined, [], "she never joined the cancelled lobby")
	var count := _fake(ana).searches.size()
	await wait_until(func() -> bool: return false, 0.6)
	check_eq(_fake(ana).searches.size(), count, "Ana searches no more")


func test_close_keeps_the_session_out_of_searches() -> void:
	var ana := _searcher("Ana", 1001)
	check(ana.start({"offer": "pt", "want": "ja"}), "Ana starts")
	check(await wait_until(func() -> bool: return _waiting(ana)), "Ana waits")
	var lobby := ana.lobby_id
	ana.close()
	check(ana.session.is_host() and ana.session.steam_lobby == lobby, "still hosting her lobby")
	check_eq(String(_lobby_data(lobby).get(WimiMatchmaker.KEY_OPEN, "?")), "", "closed to searches")
	var bia := _searcher("Bia", 2002)
	check(bia.start({"offer": "ja", "want": "pt"}), "Bia starts")
	check(await wait_until(func() -> bool: return _waiting(bia)), "Bia waits in her own")
	check_eq(_fake(bia).joined, [], "never joining Ana's")


func test_new_tags_restart_the_search_and_retag_the_lobby() -> void:
	var ana := _searcher("Ana", 1001)
	check(ana.start({"offer": "pt", "want": "ja"}), "Ana starts")
	check(await wait_until(func() -> bool: return _waiting(ana)), "Ana waits")
	var lobby := ana.lobby_id
	await wait_until(func() -> bool: return false, 0.5)
	var restarted := record(ana.stage_reached)
	ana.set_tags({"offer": "en", "want": "pt"})
	check_eq(restarted, [[0]], "the search starts over")
	check(ana.elapsed() < 0.2, "its clock too (%.2f s)" % ana.elapsed())
	check_eq(ana.lobby_id, lobby, "in the same lobby")
	var data := _lobby_data(lobby)
	check_eq([data.get("offer"), data.get("want"), data.get(WimiMatchmaker.KEY_OPEN)], ["en", "pt", "open"],
		"retagged at once")
	var bia := _searcher("Bia", 2002)
	check(bia.start({"offer": "pt", "want": "en"}), "Bia, who fits the new tags, starts")
	check(await wait_until(func() -> bool: return _matched(ana) and _matched(bia)), "they meet")


func test_a_start_can_wait_before_its_first_search() -> void:
	var ana := _searcher("Ana", 1001)
	check(ana.start({"offer": "pt", "want": "ja"}, 0.6), "Ana starts")
	check(ana.is_active(), "looking already")
	await wait_until(func() -> bool: return false, 0.3)
	check_eq(_fake(ana).searches, [], "nothing asked of Steam yet")
	check(await wait_until(func() -> bool: return _waiting(ana)), "then it searches as ever")
	ana.cancel()
	check(ana.start({"offer": "pt", "want": "ja"}, 0.3), "and again")
	ana.cancel()
	var asked := _fake(ana).searches.size()
	await wait_until(func() -> bool: return false, 0.5)
	check_eq(_fake(ana).searches.size(), asked, "cancelled while it waits: it never searches")


func test_no_start_without_steam_or_in_a_session() -> void:
	var ana := _searcher("Ana", 1001)
	_fake(ana).up = false
	check(not ana.start({"offer": "pt", "want": "ja"}), "no Steam: no search")
	check_eq(ana.state, WimiMatchmaker.State.IDLE, "idle")
	_fake(ana).up = true
	ana.session.host_lan(free_port(), "127.0.0.1")
	check(not ana.start({"offer": "pt", "want": "ja"}), "in a session: no search")
	check_eq(_fake(ana).searches, [], "nothing asked of Steam")


# --- Rules and the session underneath ------------------------------------------------------

func test_pairing_rules() -> void:
	var stages := [{"match": {"offer": "want", "want": "offer"}}, {"after": 25.0, "match": {"offer": "want"}}]
	var mm := WimiMatchmaker.new()
	mm.stages = stages
	mm.tags = {"offer": "pt", "want": "ja"}
	check_eq(mm.filters_for(0), {"match": "open", "offer": "ja", "want": "pt"}, "crossed")
	check_eq(mm.filters_for(1), {"match": "open", "offer": "ja"}, "one way")
	check_eq(mm.filters_for(2), {}, "no such stage")
	check_eq([mm.stage_at(0.0), mm.stage_at(24.9), mm.stage_at(25.0)], [0, 0, 1], "the wider stage after its wait")
	check_eq(mm.stage_starts(1), 25.0, "when it starts")
	check(WimiMatchmaker.fits({"a": "1", "b": "2"}, {"a": "1"}), "a lobby fits its filters")
	check(not WimiMatchmaker.fits({"a": "1"}, {"a": ""}), "an empty wanted value fits nothing")
	check(mm.would_find_me({"offer": "ja", "want": "pt", "match_stage": "0"}), "a crossed searcher finds me")
	check(not mm.would_find_me({"offer": "ja", "want": "en", "match_stage": "0"}), "one wanting another language doesn't")
	check(mm.would_find_me({"offer": "ja", "want": "pt", "match_stage": "9"}), "a stage out of range is clamped")
	mm.tags = {"offer": "en", "want": "ja"}
	check(not mm.would_find_me({"offer": "ja", "want": "pt", "match_stage": "0"}), "one way, at stage 0: not me")
	check(not mm.would_find_me({"offer": "ja", "want": "pt", "match_stage": "1"}), "nor at stage 1 (they want pt)")
	mm.tags = {"offer": "pt", "want": "ko"}
	check(not mm.would_find_me({"offer": "ja", "want": "pt", "match_stage": "1"}),
		"they offer ja, want pt, at stage 1: not while I haven't waited too (my lobby says stage 0)")
	mm.stage = 1
	check(mm.would_find_me({"offer": "ja", "want": "pt", "match_stage": "1"}), "once I have, they'd take me")
	mm.stage = 0
	mm.both_waited = false
	check(mm.would_find_me({"offer": "ja", "want": "pt", "match_stage": "1"}), "without both_waited, at once")
	mm.both_waited = true

	# The door: a joiner who fits a stage this host has reached.
	mm.tags = {"offer": "pt", "want": "ja"}
	check(mm.accepts({"offer": "ja", "want": "pt"}), "a crossed joiner is let in")
	check(not mm.accepts({"offer": "en", "want": "pt"}), "a one-way joiner isn't, at stage 0")
	check(not mm.accepts({"offer": "en", "want": "ko"}), "nor one who wants another language")
	mm.stage = 1
	check(mm.accepts({"offer": "en", "want": "pt"}), "once this host has waited, the one-way joiner is")
	check(not mm.accepts({"offer": "ja", "want": "ko"}), "but never one who doesn't want what it offers")
	check(not mm.accepts({}), "nor one with no tags")
	mm.stage = 0

	# A later stage's search passes over a host who hasn't reached it.
	mm.tags = {"offer": "ko", "want": "pt"}
	var opened := {"id": 5, "players": 1, "max": 2, "extra": {"offer": "pt", "want": "en", "match": "open", "match_stage": "0"}}
	check_eq(mm._choose([opened], 1), 0, "a one-way lobby whose host is at stage 0 isn't taken")
	(opened["extra"] as Dictionary)["match_stage"] = "1"
	check_eq(mm._choose([opened], 1), 5, "at stage 1 it is")
	mm.stages = []
	mm.tags = {"mode": "duel"}
	check_eq(mm.filters_for(0), {"match": "open", "mode": "duel"}, "no stages: lobbies tagged the same")
	mm.free()


func test_session_lobby_tags_and_search_filters() -> void:
	var config := make_config()
	config.max_players = 2
	var fake := WimiFakeSteam.new(1001, "Ana")
	fake.peer_port = _port()
	var net := make_side("Tagged", config, func(n: WimiNetSession) -> void: n.use_steam_service(fake))
	net.lobby_tags = {"a": "1", "b": 2, WimiSteamLobbies.KEY_GAME: "Other"}
	net.host_steam(true)
	check(await wait_until(func() -> bool: return net.is_host()), "hosting")
	var data := _lobby_data(net.steam_lobby)
	check_eq([data.get("a"), data.get("b")], ["1", "2"], "the tags are on the lobby, as text")
	check_eq(data.get(WimiSteamLobbies.KEY_GAME), config.game_tag, "a session key is never overwritten")
	net.set_lobby_tags({"a": "3"})
	data = _lobby_data(net.steam_lobby)
	check_eq([data.get("a"), data.get("b")], ["3", ""], "set_lobby_tags publishes now; a key taken out is cleared")

	var finder := WimiFakeSteam.new(2002, "Bia")
	add_node(finder)
	var friends := WimiFakeSteam.add_lobby(3003, {"a": "3"}, false)
	var full := WimiFakeSteam.add_lobby(4004, {"a": "3"}, true, true, 1)
	var listed := record(finder.lobbies_listed)
	finder.request_lobbies(true, {"a": "3"}, 1)
	check(await wait_until(func() -> bool: return not listed.is_empty()), "answered")
	var ids: Array = []
	var found: Array = listed[0][0] if not listed.is_empty() else []
	for entry: Dictionary in found:
		ids.append(entry["id"])
	check_eq(ids, [net.steam_lobby], "only the public lobby with a free place (not %d friends-only, %d full)" % [friends, full])
	check_eq(finder.searches, [[true, {"a": "3"}, 1]], "the search recorded with its free places")
	net.leave_session()
	check_eq(net.lobby_tags, {"a": "3"}, "the tags stay for the next lobby")
