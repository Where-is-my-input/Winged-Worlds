# wimi_net

Multiplayer sessions for Godot 4.8: host and join over ENet (LAN, dedicated
servers), Steam lobbies (peer to peer through Valve's relays, via GodotSteam)
or any `MultiplayerPeer` you bring. One node, `WimiNetSession`, owns the
session's lifecycle and its door; the game's own state sync hangs off its
signals. Plus the tools that netcode needs to be testable: a fake Steam, an
in-process loopback peer, a lag-simulating UDP proxy and a snapshot
interpolation clock.

GodotSteam is **optional and not included**. This module never names a
GodotSteam class: it looks up `Engine.get_singleton("Steam")` and makes the
peer with `ClassDB.instantiate("SteamMultiplayerPeer")`, so a game compiles,
runs and passes its tests without the plugin (LAN only). Steam never starts
headless, in a `--script` run (tests and tools), on a dedicated server
(`--server`) or with `--no-steam`.

Depends on `wimi_storage` (the ban list's atomic save).

## Setup

1. Copy the module: `bash tools/wimi.sh install <project> wimi_net`.
2. Register an autoload named **`Net`**: a scene or script whose root is a
   `WimiNetSession` (or a script that `extends WimiNetSession`). Give it a
   `WimiNetConfig` (a `.tres`, or set fields in code before it enters the tree):

   ```gdscript
   extends WimiNetSession  # autoload "Net"

   func _init() -> void:
       config = preload("res://net_config.tres")  # app_id, game_tag, protocol_version...

   func _ready() -> void:
       super._ready()
       start_from_command_line.call_deferred()
   ```

3. Steam (optional): install GodotSteam (the GDExtension build) from its
   official source (godotsteam.com / its GitHub releases) into
   `res://addons/godotsteam/`. Nothing in this module ships it.
   - **"Error 127" / the plugin doesn't load in the Steam build of the Godot
     editor:** the editor's own older `steam_api64.dll` (beside the editor
     executable) is what Windows loads. Copy the plugin's
     `addons/godotsteam/win64/steam_api64.dll` over it (or use Godot from
     godotengine.org). `WimiSteamService.start()` prints this advice as a
     warning when it detects the case.
   - **Testing:** keep `config.app_id = 480` (Spacewar, Valve's shared test
     app). Any Steam account can use it; friends will see you "playing
     Spacewar". Every Steamworks developer shares 480, which is why every lobby
     carries `config.game_tag` and `config.protocol_version` and is checked
     again before it is listed or joined (`WimiSteamLobbies.refusal`).
   - For an exported build, `steam_appid.txt` beside the executable is Valve's
     fallback; `steamInitEx` is given the AppID either way.

## API

| Class | What it is |
|---|---|
| `WimiNetConfig` (Resource) | AppID, lobby game tag, protocol version, port, max players, timeouts, message limits, rate limits, public data limits (`max_info_bytes`, `max_info_text`, `info_rate`, `info_burst`), the ping (`ping_interval`, `share_pings`), `rejoin_wait`, `rejoin_check`, `prefer_typed_name`, `relay_guests`, `enet_keep_unreliable`, `enet_silence_limit`, presence strings, and every user-facing text (`texts` overrides `DEFAULT_TEXTS`; `text(key, args)` runs `tr()`, `has_text(key)`; static `fill(template, values)`). |
| `WimiNetTexts` (static) | Those texts in other languages, ready for `config.texts`: `PT_BR` (Brazilian Portuguese). The same keys and placeholders as `DEFAULT_TEXTS` (`tests/net_texts_test.gd` checks). Copy one (`PT_BR.duplicate()`), or merge a game's own words over a few keys (`PT_BR.merged({"session_full": "..."}, true)`). |
| `WimiNetSession` (Node) | `host(mode)`, `host_lan(port, bind)`, `host_server(port, bind)`, `listen_address()` (static), `hosting_port()`, `hosting_address()`, `host_steam(public)`, `host_custom(peer)`, `join_lan(addr, port)`, `join_steam(lobby)`, `join_custom(peer)`, `leave_session()`, `kick()`, `ban()`, `request_lobbies(public, filters, open_slots)`, `lobby_tags` / `set_lobby_tags()`, `guests_on_the_way()`, `is_friend(peer)` (host, over Steam: also at the door, in `join_validator`), `invite_friends()`, `send_snapshot(peer, value)`, `broadcast_snapshot(value)`, `hold_messages()` / `release_messages()` / `is_holding_messages()`, `hold_roster()` / `release_roster()` / `is_holding_roster()`, `allow_silence(seconds, peer)`, `request_sender()`, `my_id()`, `name_of()`, `set_my_info(info)` / `my_info` / `info_of(peer)`, `ping_ms(peer)`, `refusal_key` / `refusal_values` (the last refusal, guest), `last_end` (left, host left, lost), `held_places()` / `held_place(peer)` / `place_time_left(peer)` / `give_up_place(peer)` / `returned_from(peer)` (see "Coming back after a drop"), `start_from_command_line()`, `parse_command_line()` (static), `use_steam_service()`; signals `status`, `connection_failed`, `session_started`, `session_ended`, `peer_joined`, `peer_left`, `place_held`, `player_returned`, `place_ended`, `roster_changed`, `welcome_received`, `lobbies_listed`, `snapshot_received`, `snapshot_failed`; hooks `join_extra`, `join_validator`, `place_keeper`, `welcome_extra`, `welcome_validator` (may await), `key_adopter`, `lobby_world`, `legacy_refusal`, `legacy_reply`, `invite_handler`, `info_validator`. |
| `WimiSteamService` (Node) | GodotSteam behind a small API: `start()`, `available()`, `reason()`, lobbies (`create_lobby`, `join_lobby`, `leave_lobby`, `lobby_data`, `is_lobby_member`, `lobby_member_count`...), `request_lobbies(public, filters, open_slots)`, rich presence, `open_invite_dialog`, `create_host_peer`/`create_client_peer`, `peer_steam_id`, `persona_of`, `is_friend`, `filter_text`, `refuse_accounts`, `launch_lobby()`, Steam's on-screen keyboard (`has_gamepad_keyboard()`: in Big Picture or on a Steam Deck; `ask_text(text, title, max_length, done)` calls `done(accepted, text)` once, and is a `WimiKeypadDialog.external_entry` as it stands); statics `refusal_here()`, `plugin_loaded()`, `old_editor_api()`, `init_steam()`. `MAX_MESSAGE_BYTES` = 512 KB. |
| `WimiFakeSteam` (Node) | Test double of `WimiSteamService`: an in-process "Steam" shared by every fake (lobbies, members, names); with `peer_port` its peers are localhost ENet so a session's whole Steam path runs in a test. Records what it was asked. `reset_world()`, `add_lobby()`; `shift_ids` makes its joiners report another peer id than the host knows them by; `big_picture` or `deck` gives it an on-screen keyboard, `asked_texts` records what it was asked, `type_text()` answers. |
| `WimiLanFinder` (Node) | Games on the same network, found without typing an address: `session` (called out by itself while it hosts over LAN with room left), `look(on)`, `games()` ({address, port, host, world, players, max}), signal `changed`; `world`, `calls`, `port` (the one after the game's by default). See "Finding games on the network (1.16)". |
| `WimiMatchmaker` (Node) | Finds a partner over Steam by lobby tags, driven by a session: `start(tags)`, `set_tags()`, `cancel()`, `close()`, `stages` (tag pairings, wider after a wait), the higher-id-gives-way tie-break, later stages only with hosts who reached them (`both_waited`, `accepts()` for the door), never leaving a guest on the way in, failed lobbies skipped; signals `matched`, `lobby_opened`, `join_failed`, `stage_reached`, `state_changed`, `stopped`. See "Finding a partner by lobby tags". |
| `WimiSteamLobbies` (static) | Lobby metadata schema (`KEY_*`), `host_data()`, `refusal()`, `listable()` (filter, dedupe, friends first, cap), `clean_entry()`, `describe()`, `clean_text()` (drops hidden/bidi/zero-width/private-use, caps combining marks), `lobby_from_args()`, `connect_string()`. |
| `WimiNetProtocol` (static) | Handshake `encode_join`/`decode_join`/`join_refusal`/`join_refusal_message`/`encode_welcome`/`encode_refusal(reason, key, values)`/`decode_reply` (size-capped, field-checked; `WIRE`), `clean_key()` / `clean_values()` (a refusal's key and values), `clean_info()` (a player's public data made safe); snapshots `pack_variant`/`unpack_variant`, `pack_json`/`unpack_json` (zstd/deflate, decompression-bomb guard), `split()`, `message_bytes()`. |
| `WimiSnapshotAssembler` | Reassembles snapshot parts in any order; drops malformed, duplicate and stale parts. |
| `WimiRateLimiter` | Token bucket per key: `allow(key, cost)`, `forget(key)`. |
| `WimiPlayerKeys` | Host's peer -> persistent key registry: `register()` (unique `#n`, `peer-<id>` fallback), `steam_key()`, `is_valid_key()`, `adopt(saved, old, new)`. |
| `WimiSteamBans` | Bounded (1000) ban list of Steam IDs, saved atomically (`WimiStorage`); `add/has/remove/load_file/save`; `keep_backup` (a `.bak`, on by default) and `sort_keys` (byte for byte what `JSON.stringify(data, "\t")` wrote, off by default). |
| `WimiJoinCodes` (static) | Six-digit join codes: `make()`, `from_text()`, `shown()`, `is_code()`, `match_lobbies()`. |
| `WimiLoopbackPeer` | `MultiplayerPeerExtension` pair that hands packets to each other in-process: real RPCs, no socket. |
| `WimiShiftedIdPeer` | A client `MultiplayerPeerExtension` around any client peer that reports another unique id than the one its host knows it by (what Steam did in Understand's playtest): for testing that a game asks `my_id()`. |
| `WimiLagProxy` | Threaded localhost UDP relay with delay/jitter/loss/reorder/spike `PROFILES` ("lan", "home", "far", "bad"). Always `stop()` it. |
| `WimiSnapshotClock` | Render clock for interpolating snapshots with adaptive jitter delay, extrapolation and stall recovery; `heard()`, `advance()`, `add_sample()`, `sample()`, looks. |
| `WimiHostClock` | A guest's clock kept to the host's, for what each machine moves by itself from the time (a sun, planets, traffic): `hear(host_time, asked_at, now)`, `follow(own_time, delta, now)` (true: set it to `host_time(now)`), `rate`; the class's header shows the two messages it needs. |

## The door

Nobody is in a session until the host lets them in (SceneMultiplayer's auth):

1. The joiner sends its protocol, name, persistent `player_key`,
   `join_extra()` and its public data (`my_info`, see below).
2. The host refuses another protocol, a full session (`config.max_players`;
   ENet keeps one spare slot so the extra joiner hears why), and whatever its
   `join_validator` says. Names are cleaned and made unique (`Ana (2)`).
3. Over Steam the host also asks Steam who the connection is
   (`peer_steam_id`), turns away banned accounts and anyone not in its lobby
   (asking again for `config.steam_member_wait`), asks for room and
   `join_validator` once more (a game may have started during that wait, so a
   validator is called twice for a Steam joiner), files the player under
   `steam-<id>` (calling `key_adopter(old_key, new_key)` so the game can move an
   old LAN save) and shows their Steam name. A connection claiming peer id 1,
   or an id already let in, is closed (GodotSteam takes ids from the
   connection's own claim). Over ENet a claimed `steam-` key is dropped.
4. The host answers with a welcome (`welcome_extra()`: a seed, a clock; and
   the peer id it knows the joiner by, see `my_id()` below) or a
   refusal; the joiner's `welcome_validator` may still give up. It may also
   `await` (build the world behind a loading screen first): the door stays
   open meanwhile (within `config.enet_auth_timeout` / `steam_auth_timeout`),
   so the host sends nothing of the session before the joiner has somewhere to
   put it. A join given up on while it waits never goes in.

Teardown never happens inside SceneMultiplayer's poll (closing the peer there
crashes the engine): failures there are handled with `call_deferred`.

A player's key (`player_key_of`) is still known while the game handles their
leaving (`peer_left`, and a `multiplayer.peer_disconnected` connected after the
session's), so the game can save them under it; it is forgotten once that
frame is done.

## Who you are, public data and the ping (1.4)

- **`my_id()`** is this player's peer id as the host knows it: 1 on the host,
  and on a guest the id the host's welcome gave it. Ask it, never
  `multiplayer.get_unique_id()`: over Steam a guest's own peer may report
  another id than the one the host filed it under (Understand's playtest: the
  guest found no role or avatar of its own). `players`, `name_of`, RPC senders
  on the host (`request_sender`) and node authority set by the host all use the
  host's id. `is_multiplayer_authority()` compares with the peer's own id, so
  compare `get_multiplayer_authority() == Net.my_id()` instead.
  `WimiShiftedIdPeer` (or `WimiFakeSteam.shift_ids`) makes that case in a test.
- **Public data**: `set_my_info({"offer": "pt", "want": "en"})` (before or in
  a session) puts small public data on the roster: sent with the join and
  after each change, checked by the host (`WimiNetProtocol.clean_info`: text,
  numbers, bools and lists or dictionaries of them, at most
  `config.max_info_bytes`; the game's `info_validator(peer_id, info)` returns
  the Dictionary to keep, or anything else to turn it away; at most
  `config.info_rate` / `info_burst` changes per guest) and shown to everyone as
  `players[id]["info"]` (`info_of(id)`), with `roster_changed`. A guest sends
  at most `info_rate` changes a second, its latest last. A change bigger than
  `config.max_auth_bytes` as it arrives (no session sends one: `set_my_info`
  refuses it) is dropped before the host goes through it. A game that never sets
  any sees the roster it always had.
- **The ping**: every `config.ping_interval` (2 s; 0 turns it off) the host
  sends each guest a small unreliable ping and times the reply.
  `ping_ms(peer_id)` is that player's round trip to the host in ms (frames on
  both sides included; -1 until known): the host knows everyone's, a guest its
  own (`ping_ms()`, told with the next ping), and others' with
  `config.share_pings` (in the roster, at most once an interval and only when
  one changed). In a two-player game `ping_ms(the guest's id)` is the link on
  both screens.

What changed on the wire (`WimiNetProtocol.WIRE` = 1): the join request adds
`wire` and `info`; the welcome adds `wire` and `you` (the guest's id); the
roster, still `{peer id: name}`, adds the text keys `info` (`{peer id: data}`,
only when someone has some) and `ping` (with `share_pings`), which a reader
from before skips; and three RPCs on the session node: `_wimi_info` (guest to
host), `_wimi_ping` (host to guest) and `_wimi_pong`. A build on wimi_net 1.3
still joins a 1.4 host and the other way round: neither side sends the other
what it can't read (the wire each side said at the door decides), so a 1.3
guest is never pinged and a guest of a 1.3 host keeps its changes to itself.
SceneMultiplayer numbers a node's RPCs in name order, and the new ones sort
after the session's own, so those keep their numbers; a game whose `Net` script
adds RPCs of its own whose names sort after `_wimi_` (any name that doesn't
start with `_`) sees those renumbered, and bumps `config.protocol_version` with
the update.

## Typed names and refusals in the guest's words (1.5)

- **`config.prefer_typed_name`** (off by default, as before): a name the
  player typed (`fallback_name`, set before hosting or joining) stays theirs
  over Steam too; only a player who typed nothing is shown with their Steam
  name. The host's door keeps the joiner's typed name the same way. Off, the
  Steam name wins, as in 1.4.
- **Refusals carry a key and values**: the host's refusal now sends, beside
  its own words (`reason`), the text key it refused with and its values
  (`["wrong_protocol", 5, 4]`, `["session_full"]`, `["not_in_lobby"]`,
  `["steam_no_identity"]`, `["banned"]`, or the game's own). The guest words
  it with its own `config.text(key, values)` (its texts, then `tr()`), so a
  Portuguese guest of an English host reads Portuguese, and keeps it as
  `refusal_key` / `refusal_values` (cleared by its next successful join) for a
  game that shows it through its own messages. A key the guest doesn't know
  (`config.has_text(key)` false), or a host on 1.4 that sends none, shows the
  host's words as before. Keys are ASCII names of at most 64 characters, at
  most 8 values of numbers or short text (`WimiNetProtocol.clean_key`,
  `clean_values`); anything else is dropped on both sides.
- **`join_validator`** may return a String (the host's words, as before) or an
  Array `[key, values...]`, a refusal the guest words itself.
- **Another version** is now its own text, `wrong_protocol` ("That session is
  another version of this game.", values: the host's protocol, then the
  joiner's); a game's texts that still map only `lobby_wrong_version` keep
  their wording (`WimiNetConfig.TEXT_FALLBACKS`).
- **`WimiNetConfig.fill(template, values)`** fills `%s`/`%d` placeholders when
  their count and kinds match, else `{0}`-style ones, else returns the template
  as it is: a translation with other placeholders than the code expected never
  logs Godot's "String formatting error". `config.text()` uses it.

Nothing on the wire breaks: a 1.4 host's refusal has no key (the guest shows
its words), and a 1.4 guest skips the new fields.

## Finding a partner by lobby tags (1.6)

`WimiMatchmaker` (a Node driven by a session) finds a partner over Steam
without friends or codes: it looks for an open public lobby whose tags fit
this player's and joins it, or opens a public lobby of its own (tagged, so
others find it) and keeps looking while it waits, until someone joins it, it
joins someone, or it is cancelled.

```gdscript
var mm := WimiMatchmaker.new()
mm.session = Net
mm.stages = [
    {"match": {"offer": "want", "want": "offer"}},   # from the start
    {"after": 25.0, "match": {"offer": "want"}},     # then also these
]
add_child(mm)
mm.matched.connect(func(role: int) -> void: ...)    # WimiNetSession.Role
mm.start({"offer": "ja", "want": "pt"})              # false without Steam
mm.start({"offer": "ja", "want": "pt"}, 3.0)         # its first search in 3 s (1.14)
mm.set_tags({"offer": "ja", "want": "en"})           # restarts, retags the open lobby
mm.cancel()                                          # closes and leaves the open lobby
mm.close()                                           # stays, closed to searches
```

- **Stages** are the game's rule: `{"match": {their key: my key}, "after": s}`.
  `{"offer": "want"}` wants a lobby whose `offer` is this player's `want`.
  Each round (every `search_interval`, 4 s) searches every stage reached so
  far, in order; the first with a lobby to join wins. No stages: lobbies
  tagged exactly like this player.
- **The lobby** carries the tags, `match` = `open` while it waits
  (`KEY_OPEN`/`OPEN`) and `match_stage` (`KEY_STAGE`). Searches ask Steam for
  `match = open`, the stage's tags, this game and protocol, and a free place
  (`open_slots` 1). Once a partner is in, `match` is cleared: no search finds
  it again. `config.extra_lobby_keys` gets the tag keys, so searches list them
  back.
- **The race:** two who start at once both find nothing, open a lobby each,
  then find each other. When the lobby found would find this player's too (its
  `match_stage` pairs it with these tags), only the host of the **higher lobby
  id** gives way (leaves its lobby and joins the lower); the lower one waits.
  Ids don't change, so they never swap forever and never both leave. A lobby
  that would never find this one is joined whatever its id. A lower host that
  waited `patience_rounds` (3) rounds for a higher one that doesn't come goes
  there all the same.
- **A later stage needs both to have waited** (1.6.1, `both_waited`, on by
  default): a searcher at stage `i` joins only a lobby whose `match_stage` is
  `i` or more, so the wider match never takes a host who has just opened, and
  the tie-break's "would it find me" counts only stages both have reached.
  For the host's door, `accepts(joiner_tags)` says whether a joiner fits a
  stage this host has reached (a game's `join_validator` can turn the rest
  away; they go back to searching). `both_waited = false` is 1.6.0's rule.
- **A guest on the way in keeps the host** (1.6.1): while its lobby has
  someone not on the roster yet (`session.guests_on_the_way()`: a Steam lobby
  member, a peer at the door), a waiting host never leaves it, to give way, after
  `patience_rounds` or for a later stage. It skips its rounds until that guest
  is in (the match) or gone, then searches on.
- **A stale `match_stage`:** the stage read off another lobby can lag its
  host's search by a moment. With stages where a wider one finds a lobby one
  way but not the other, two hosts may then both leave or both wait for a
  round; crossed-then-one-way stages can't, and `patience_rounds` and a failed
  join's return to searching end it anyway.
- **A failed join** (gone, full, closed, refused, another version) goes back to
  searching; that lobby isn't tried again in this search (`failed`).
- **The game's own layer:** `open_lobby`, `join_lobby` and `leave` Callables
  replace the session's `host_steam(true)`, `join_steam(id)` and
  `leave_session()` (its names, statuses, a quiet leave). Its signals:
  `state_changed`, `stage_reached`, `lobby_opened`, `joining`, `join_failed`,
  `matched`, `stopped`; `elapsed()`, `stage`, `stage_starts(i)` for a screen.
  Don't list lobbies on the same session while it runs: `lobbies_listed` is
  its own.

Underneath, usable on their own:
- `WimiNetSession.lobby_tags` (key -> text on the host's Steam lobby, beyond
  `host_data`; a session key is never overwritten) and `set_lobby_tags(tags)`
  (publishes now; a key taken out is set to "").
- `request_lobbies(public, string_filters, open_slots)` on the session and
  `WimiSteamService` (Steam's `addRequestLobbyListFilterSlotsAvailable`; with
  string filters, friends' lobbies are left out, as before).
- `WimiNetSession.guests_on_the_way()` (host: peers at the door, let in and
  not connected yet, Steam lobby members beyond the roster) and
  `WimiSteamService.lobby_member_count(lobby)` (1.6.1; the fake counts its
  world's members).
- `WimiFakeSteam.request_lobbies` honours `open_slots` and, with string
  filters, leaves friends-only lobbies out, as Steam's search does; a search is
  recorded as `[public, filters]`, plus `open_slots` when it is > 0.

Nothing on the wire changes: lobby data only. A game that keeps its
`protocol_version` stays compatible with its previous build.

## Finding games on the network (1.16)

```gdscript
var finder := WimiLanFinder.new()
finder.session = Net          # calls out by itself while Net hosts over LAN
add_child(finder)
finder.changed.connect(func() -> void: fill(finder.games()))
finder.look(true)             # while the join screen is up; false when it closes
# a game picked:
Net.join_lan(game["address"], game["port"])
```

A host with room left calls out once a second, by UDP broadcast on the port after the
game's own; one not heard for 3.5 s is off the list. Only the same `game_tag` and
`protocol_version` hear each other. `wimi_app` does all of this with
`WimiAppConfig.find_lan_games`.

- **What is told:** the host's name, `world`, the port and how many play, to everybody on
  the network. A game that lets its host keep quiet sets `calls = false`.
- What is heard is checked and cleaned as a Steam lobby's data is; anybody on the network
  may call, so a listed game is only an address to try: the door decides, as ever.
- `look()` is false when another copy of the game on the same PC looks already. Networks
  that keep their devices apart (a guest Wi-Fi) carry no broadcast: keep the address field.
- A game that hosts on this PC only (every test run) is called out on this PC only.

## Unreliable messages over ENet (1.8)

ENet drops unreliable packets on purpose when the line gets worse. It compares
each round trip with what it was, sends fewer while it is longer, and sends
them all again only once it gets shorter. So one hiccup, even in the lobby,
can cost a share of them for a whole match on a line with nothing wrong: Drone
Wars lost a third of its snapshots that way.

**`config.enet_keep_unreliable`** (off by default, as before) turns that
throttle off on every connection of the session, from the moment a player
reaches the door. ENet tells the other end, so the host's setting is enough
for both ways.

- Turn it on when the unreliable messages are few and small (snapshots within
  a budget, inputs) and a late one is worth more than none.
- Leave it off when the game sends as much as it can: on a thin link the
  throttle is what keeps the queue, and everything's delay, from growing.

It is about ENet's own dropping only: packets the network loses are still
lost, and Steam or any other peer is left as it is. No message of the session
changes, so builds with and without it play together.

## Loading for long with the connection up (1.11)

A scene built over many frames behind a loading screen often has to be whole
before it hears of anything. `SceneTree.multiplayer_poll = false` keeps the
messages away, but then nobody answers the other side either. Over ENet the host
takes the guest for gone after 5 to 30 s, 5 to 9 on a fast line, and the guest
doesn't know: it plays on, alone, in a world nobody else is in.

```gdscript
Net.hold_messages()      # the scene starts to load
...                      # frames go on, for as long as it takes
Net.release_messages()   # whole: everything sent meanwhile arrives now, in order
```

- While held, the session polls the peer once a frame (`MultiplayerPeer.poll()`:
  it answers, and queues what came) and leaves SceneMultiplayer alone. Works for
  any peer. Over Steam nobody is dropped either way, but it keeps Steam's own
  receive queue, which has a limit, empty.
- What waits is in memory: some 6,000 packets, under 0.5 MB, for 40 s of
  sTRAINded. It is all handed over in one frame.
- `session_ended` still comes: at once when the host closes, after the silence
  limit when it vanishes. With `rejoin_wait`, a host's goodbye waits with the
  rest, so an ending on purpose reads as `End.LOST`.
- A host with no guests that holds lets nobody in until the release. One with
  guests is serviced for them, and whoever knocks meanwhile waits no longer than
  its own `enet_auth_timeout`.
- Leaving the session releases it.

**`config.enet_silence_limit`** (seconds; 0, the default, is ENet's own 5 to 30)
is for the frames nothing can be polled in: a scene loaded in one go, the first
draw. A single frame shorter than this loses nobody. Someone really gone is
noticed after this to twice this, as ENet looks less and less often. Each side
sets its own wait, so give every build the same.

**`allow_silence(seconds, peer_id)`** (1.12) changes that wait while in session: longer
for the time somebody loads, so a player who really vanishes is noticed late only then.
0 goes back to the config's; no `peer_id` is everyone. Each side calls it for its own
wait:

```gdscript
Net.allow_silence(20.0)            # everybody goes into a match: host and guests
Net.allow_silence(0.0, guest_id)   # the host, as each guest says it is in
Net.allow_silence(0.0)             # a guest, once in itself
```

No message changes: builds with and without it play together.

## Keeping quiet about who left (1.13)

In a game of hidden identities, that Ana's connection has just dropped can say who the figure that
stopped moving was. Two things make it the host's secret:

```gdscript
config.relay_guests = false   # guests aren't peers of each other: nothing below the session tells them
Net.hold_roster()             # host, as the game starts: no roster goes out, the log is silent
Net.release_roster()          # it is over: everyone gets the roster as it is now
```

- The host's own game hears `peer_left` at once as always; what it shows is up to it.
- A Steam lobby's player count stays too. That a *member* left the lobby is Steam's to tell, and Steam
  tells every member: the session can't hide it from a guest who asks Steam.
- For a game that takes nobody in midway (a newcomer would get no roster while it is held).
- **`config.relay_guests`** (on by default, as before) is `SceneMultiplayer.server_relay`: off, a guest's only peer is the
  host, and no guest can send another anything through it. The same on every build of the game.
- `wimi_app` does the holding by itself with `WimiAppConfig.say_who_left = false`.

## Coming back after a drop (1.9)

Off by default (`config.rejoin_wait` = 0: nothing here runs, nothing new is
sent). With it on, the host holds the place of a player whose connection
dropped, that many seconds, for the same player to come back to by joining as
usual:

```gdscript
config.rejoin_wait = 120.0
net.player_key = my_saved_profile_key              # ENet; over Steam the account is the key
net.place_keeper = func(_id: int, _info: Dictionary) -> bool: return playing
net.join_validator = func(_id: int, request: Dictionary) -> Variant:
    return [] if not playing or bool(request["returning"]) else ["already_playing"]

net.place_held.connect(func(id: int, info: Dictionary) -> void: ...)     # wait for info["name"]
net.player_returned.connect(func(id: int, was: int, info: Dictionary) -> void: ...)
net.place_ended.connect(func(id: int, info: Dictionary, ran_out: bool) -> void: ...)
```

- **Who gets the place:** over Steam the same account (Steam vouches for it),
  whatever key it claims; elsewhere whoever sends the same `player_key`. Make
  that key long and random (it is what proves who they are), keep it with the
  player's profile, and never show or log it: `join_validator`'s `request` and
  the host's `players[id]` carry it. A guest without one has no place held. A
  held place counts as taken: anyone else hears `session_full` (or the game's
  `join_validator`, when there is room besides), another version is refused
  first, and the lobby's player count includes it.
- **The host hasn't noticed yet:** a crashed guest's connection takes many
  seconds to time out. When the same player knocks meanwhile, the old
  connection is let go of there and then (`peer_left`, and `place_held` when
  the game holds it) and closed, so they aren't refused as one too many, and
  get their own name and key, not "Ana (2)". So with `rejoin_wait` on, a key is
  one guest: two guests sharing a profile push each other out, unless
  `rejoin_check` is on too (below). (A guest sharing the host's own key is
  still told apart, as `key#2`.)
- **The peer id changes.** `player_returned(id, was, info)` comes right after
  their `peer_joined`; `returned_from(id)` answers already inside it.
  `peer_left` comes for every drop, with `held_places()` already saying whether
  the place is held; `place_held` follows it.
- **The end of a wait:** `place_ended` when the time runs out (not while its
  player is at the door: whoever asked in time gets in) or on
  `give_up_place(id)`. A new drop starts a new wait. Leaving the session forgets
  every place without a signal.
- **Leaving on purpose isn't a drop.** `leave_session()` says goodbye first, on
  either side: no place is held for a guest who said it (nor one `kick()`ed
  or banned), and a guest's `last_end` in `session_ended` is `HOST_LEFT` or `LOST` (its
  reason `connection_lost`). The session is out at once and may join
  another right away; the old connection is serviced beside it until everybody
  told has closed theirs, 4 s at most (`GOODBYE_MS`, for a side that is stalled).
  Hosting again (the port may be the same) and leaving the tree (quitting, Steam
  shutting down) can't wait for that: they stand still until the other side has
  closed, 0.12 s at most (`GOODBYE_DRAIN_MS`), and over ENet the connection is
  then dropped without a disconnect, which would make the other side throw away
  a goodbye it hasn't read. A goodbye lost on the network in that time reads as a
  drop.
- **Closing the game's window** says none by itself: call `leave_session()` on
  `NOTIFICATION_WM_CLOSE_REQUEST` for it to count as leaving (a game that asks
  "quit?" first calls it on the yes). A crash or a killed process is a drop.

On the wire (`WIRE` = 2): one reliable RPC, on a child node of its own
(`WimiGoodbye`), sent only to a peer on wire 2, so 1.4 to 1.8 builds still
talk. A guest of a host that says no goodbyes always reads `HOST_LEFT`.

What the game does with the place (the role, what was held, the state to send
again) is its own: `send_snapshot` in `player_returned` is a start.

### Crashed, or a second copy? (1.15)

**`config.rejoin_check`** (seconds; 0, the default, is off) is for a game that keeps
each player's things under their key, and lets two copies on one PC, which share a
profile, play together. When somebody knocks with the key (over Steam, the account)
of a player who is still connected, the host asks that connection whether anybody
is there, for that long at most:

- **an answer:** they are two copies. The newcomer gets `key#2`, as with neither
  setting, and nobody is pushed out;
- **silence:** a crash the host hadn't noticed yet. The old connection is let go of
  there and then (`peer_left`, while `player_key_of` still knows them, so the game
  can save them), and the newcomer is in under their own key.

It works alone, with no places held and no goodbyes (`rejoin_wait` 0), or beside
`rejoin_wait`. The newcomer waits at the door meanwhile, so keep it well under
`enet_auth_timeout` (raise that one if need be), and longer than a slow PC may stand
still: a copy that doesn't answer in time is taken for a crashed one. A guest that
holds its messages answers too: it says it is there by itself, 4 times a second. No
message changes: a host or guest without it is as before.

## Moving a game onto wimi_net

A game that had a handshake of its own keeps its older builds told why they
can't join (to update), rather than "something unreadable":

- `legacy_refusal = func(data: PackedByteArray) -> PackedByteArray`: on the
  host, a join request that isn't wimi_net's is answered with the bytes this
  returns, the older build's own refusal ("update your game").
- `legacy_reply = func(data: PackedByteArray) -> String`: on a guest, an older
  host's reply (its refusal) read as the reason to give up with.

Bump `config.protocol_version` past the game's last one, so lobbies and
searches keep the builds apart too. Other hooks a game with its own menu flow
may want: `invite_handler = func(lobby_id: int) -> bool` takes a Steam invite
first (true: the game dealt with it, say back to its menu and joining from
there), and `config.texts["steam_host_no_answer"]` words a Steam connection
that never came up apart from an ENet one (`host_no_answer`). A game that sets
only `host_no_answer` gets it for the Steam case too (1.2.1; 1.2.0 showed the
module's English there); only a game with neither gets the module's default.

A game whose own handshake told each guest its id, carried each player's
settings or measured the ping moves them onto the session: its "who am I"
lookups ask `my_id()`, its per-player settings go through `set_my_info` (with
an `info_validator` that normalizes them, e.g. unknown language codes to "")
and are read back from `info_of(id)` on `roster_changed`, and its ping display
reads `ping_ms()`. Its refusals (another version, a game already started)
become text keys its guests word in their own language (`join_validator`
returning `[key, values...]`, its keys in `config.texts`), and a name typed
in its menu stays with `prefer_typed_name`. Its tests with a peer that
reports another id can use
`WimiShiftedIdPeer`.

## Usage

```gdscript
# Host side: send the newcomer the world.
Net.peer_joined.connect(func(peer_id: int, info: Dictionary) -> void:
    if Net.is_host():
        Net.send_snapshot(peer_id, game_state.to_dict()))

# Guest side: load it.
Net.snapshot_received.connect(func(state: Variant) -> void:
    game_state.from_dict(state))

# A guest's request, checked and rate-limited on the host.
@rpc("any_peer", "call_remote", "reliable")
func request_build(cell: Vector2i) -> void:
    var sender := Net.request_sender()
    if sender == 0:
        return
    ...

# Menu.
Net.host(WimiNetSession.HostMode.LAN)
Net.join_lan("192.168.0.10", 8910)
Net.request_lobbies()                       # -> lobbies_listed(entries)
Net.join_steam(entry["id"])
```

Command line (after `--`): `--host-lan`, `--join-lan=ADDR[:PORT]`,
`--name=NAME`, `--server --port=N --bind=ADDR` (dedicated, no local player),
`--no-steam`; Steam's own `+connect_lobby <id>` joins that lobby.

Without an address, `host_lan()` and `host_server()` listen on every network, and in a test run on this PC
only (`listen_address()`, 1.14): a run with `--script`, or one `wimi_test`'s bash runners started, which set
`WIMI_NET_BIND=127.0.0.1`. Otherwise Windows asks about the firewall for each test. Ask for `"*"` (`--bind=*`)
to listen on every network whatever the run. A test that opens a peer of its own calls
`peer.set_bind_ip("127.0.0.1")` before `create_server()`.

Tests run two sessions in one process, each in its own branch with its own
`SceneMultiplayer` (see `tests/net_case.gd`); RPCs need the session at the same
path under each multiplayer root. Use distinct localhost ports, or
`WimiLoopbackPeer` for no sockets at all.

Demo: `demo/net_panel_demo.tscn` hosts, lists, joins and leaves; without Steam
it still hosts over LAN and "Add a local guest" joins from a second in-process
session. It runs on a SceneMultiplayer of its own (set on its own path), so a
game that keeps its own networking on the root's multiplayer never hears it.
