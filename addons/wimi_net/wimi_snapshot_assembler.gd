class_name WimiSnapshotAssembler
extends RefCounted
## Puts snapshots sent in parts (WimiNetProtocol.split) back together on the
## receiving end, whatever the order parts arrive in, and drops what can't be
## trusted: a part count over `max_parts`, a part over `max_part_bytes`, a total
## that doesn't match the first part's, an index twice, and anything of a
## snapshot older than the newest completed (so an unreliable stream never goes
## back in time). At most `keep` snapshots are pieced together at once.
##
##   var assembler := WimiSnapshotAssembler.new()
##   @rpc func _part(id: int, index: int, total: int, bytes: PackedByteArray) -> void:
##       var whole := assembler.add(id, index, total, bytes)
##       if not whole.is_empty():
##           var state: Variant = WimiNetProtocol.unpack_variant(whole)
##
## Snapshot ids must grow (a counter, or the authority's tick).

var max_parts: int = 400
var max_part_bytes: int = WimiNetProtocol.PART_BYTES_RELIABLE
## Snapshots being pieced together at once; past it the oldest is dropped.
var keep: int = 4
## The id of the newest snapshot completed, -1 before the first.
var last_completed: int = -1
## Parts thrown away (malformed, duplicate, stale), for tests and stats.
var dropped: int = 0
## id -> {total, got, parts: Array}.
var _pending: Dictionary = {}


func _init(p_max_parts: int = 400, p_max_part_bytes: int = WimiNetProtocol.PART_BYTES_RELIABLE, p_keep: int = 4) -> void:
	max_parts = maxi(1, p_max_parts)
	max_part_bytes = maxi(1, p_max_part_bytes)
	keep = maxi(1, p_keep)


## Takes one part. Returns the whole snapshot once its last part is in (and
## forgets it), else an empty array. A snapshot packed by WimiNetProtocol is
## never empty.
func add(id: int, index: int, total: int, part: PackedByteArray) -> PackedByteArray:
	if total <= 0 or total > max_parts or index < 0 or index >= total or part.size() > max_part_bytes \
			or id <= last_completed:
		dropped += 1
		return PackedByteArray()
	if not _pending.has(id):
		# Full of newer ones: an older snapshot never pushes them out.
		if _pending.size() >= keep and id < int(_pending.keys().min()):
			dropped += 1
			return PackedByteArray()
		var fresh: Array = []
		fresh.resize(total)
		_pending[id] = {"total": total, "got": 0, "parts": fresh}
		_trim()
	var entry: Dictionary = _pending[id]
	var parts: Array = entry["parts"]
	if int(entry["total"]) != total or parts[index] != null:
		dropped += 1
		return PackedByteArray()
	parts[index] = part
	entry["got"] = int(entry["got"]) + 1
	if int(entry["got"]) < total:
		return PackedByteArray()
	var whole := PackedByteArray()
	for bytes: PackedByteArray in parts:
		whole.append_array(bytes)
	last_completed = id
	for other: int in _pending.keys():
		if other <= id:
			_pending.erase(other)
	return whole


## Snapshots being pieced together.
func pending() -> int:
	return _pending.size()


func clear() -> void:
	_pending.clear()
	last_completed = -1


func _trim() -> void:
	while _pending.size() > keep:
		var oldest: int = _pending.keys().min()
		_pending.erase(oldest)
		dropped += 1
