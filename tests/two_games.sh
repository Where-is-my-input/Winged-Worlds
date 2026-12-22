#!/usr/bin/env bash
# Two real games on this PC play a stage together over the network: they move,
# restart, die, finish and pause, and must end each part in the same state.
#   bash tests/two_games.sh [lan|home|far|bad]     the line between them (default: straight)
# About 40 s. Uses a port of its own; never touches the player's saves.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-/g/SteamLibrary/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe}"
OUT=build/two_games; mkdir -p "$OUT"; rm -f "$OUT"/*.txt
PORT=$((21000 + $$ % 20000)); LINE=${1:-}; TO=$PORT; PROXY=
if [ -n "$LINE" ]; then
	TO=$((PORT + 1))
	timeout 85 "$GODOT" --headless --path . --log-file "$OUT/proxy.log" --script res://tests/_two_games/line.gd -- "$LINE" "$PORT" "$TO" "$PWD/$OUT/stop.txt" > "$OUT/proxy.out" 2>&1 & PROXY=$!
fi
timeout 80 "$GODOT" --headless --path . --log-file "$OUT/host.log" --script res://tests/_two_games/player.gd -- host "$PORT" "$OUT/host.txt" > "$OUT/host.out" 2>&1 & HOST=$!
timeout 80 "$GODOT" --headless --path . --log-file "$OUT/join.log" --script res://tests/_two_games/player.gd -- join "$PORT" "$OUT/join.txt" "$TO" > "$OUT/join.out" 2>&1 & JOIN=$!
wait $HOST; H=$?; wait $JOIN; J=$?
echo stop > "$OUT/stop.txt"; [ -n "$PROXY" ] && wait $PROXY
grep -hE "SCRIPT ERROR|FAILED" -A2 "$OUT"/*.out
if [ $H -eq 0 ] && [ $J -eq 0 ] && ! grep -q "SCRIPT ERROR" "$OUT"/*.out && diff "$OUT/host.txt" "$OUT/join.txt"; then
	echo "PASS: two games agree (${LINE:-straight})"; exit 0
fi
echo "FAIL: host $H, guest $J (reports in $OUT)"; exit 1
