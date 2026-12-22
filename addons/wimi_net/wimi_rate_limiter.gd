class_name WimiRateLimiter
extends RefCounted
## A token bucket per key (a peer id, say): `rate` requests a second on
## average, `burst` at once. Far more than a player clicks, far less than a
## script flooding the host.
##
##   var limiter := WimiRateLimiter.new(20.0, 40.0)
##   if not limiter.allow(sender): return     # dropped: asking too fast
##   limiter.forget(peer_id)                  # when the peer leaves

var rate: float = 20.0
var burst: float = 40.0
## key -> [tokens, msec of the last refill].
var _buckets: Dictionary = {}


func _init(p_rate: float = 20.0, p_burst: float = 40.0) -> void:
	rate = maxf(0.0, p_rate)
	burst = maxf(1.0, p_burst)


## Whether `key` may spend `cost` tokens now (and spends them if so). `now_msec`
## defaults to Time.get_ticks_msec(); tests pass their own clock.
func allow(key: Variant, cost: float = 1.0, now_msec: int = -1) -> bool:
	var now := now_msec if now_msec >= 0 else Time.get_ticks_msec()
	var bucket: Array = _buckets.get(key, [burst, now])
	var elapsed := maxi(0, now - int(bucket[1]))
	var tokens := minf(burst, float(bucket[0]) + float(elapsed) / 1000.0 * rate)
	if tokens < cost:
		_buckets[key] = [tokens, now]
		return false
	_buckets[key] = [tokens - cost, now]
	return true


## Tokens `key` has as of its last request (burst for a key never seen).
func tokens(key: Variant) -> float:
	var bucket: Array = _buckets.get(key, [burst, 0])
	return float(bucket[0])


func forget(key: Variant) -> void:
	_buckets.erase(key)


func clear() -> void:
	_buckets.clear()
